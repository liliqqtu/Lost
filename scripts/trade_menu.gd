extends Node
class_name TradeMenu

##交换界面（阶段五 5F）：左右两侧各显示一方的物品栏 + 上方 class card
##卡片底部被物品栏遮挡（FE 原版交换界面的处理方式，物品栏贴屏幕底边）
##FE GBA 交互规则：
##  ↑↓   移动手光标（可停在空槽位上）
##  ←→   切换操作侧
##  Z    未拾取=拾取当前物品（光标跳到另一侧）/ 已拾取=放到目标行：
##       目标行有物品=交换、空槽位=转移到对方背包末尾、同侧=调换位置（整理背包）
##  X    已拾取=放回取消拾取 / 未拾取=关闭交换界面
##交换不消耗行动；装备中的武器被换走则卸下（current_weapon 置空），
##关闭后由 BattleManager 重算攻击范围并回到行动菜单
signal closed

const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const ITEM_ROW_SCENE := preload("res://scene/ui/itemrow.tscn")
##手光标场景（与物品栏/行动菜单同一实现模式）
const CURSOR_HAND_SCENE := preload("res://scene/ui/cursorhand.tscn")
##九宫格背景
const ITEMSBOX_SCENE := preload("res://scene/ui/itemsbox.tscn")
##背包槽位数（与 Unit 的 FE 上限 5 一致）
const BAG_SLOTS := Unit.BAG_LIMIT
const ROW_HEIGHT := 16.0
##列表在各自面板内的起点（左侧留手光标位）
const LIST_OFFSET := Vector2(16, 13)
##itemsbox 九宫格边距（patch_margin_*）
const PATCH_TOP := 6.0
const PATCH_BOTTOM := 6.0
const PATCH_RIGHT := 13.0
##背景最小宽度（itemsbox 纹理的最小九宫格宽度）
const MIN_WIDTH := 48.0
##两侧与屏幕左右边缘的间距
const SIDE_MARGIN := 2.0
##class card 距屏幕顶边的位置（底部被贴底的物品栏压住一截）
const CARD_TOP := 2.0
##GBA 视口
const VIEW_WIDTH := 240.0
const VIEW_HEIGHT := 160.0
##交换界面两侧并排，240 宽放不下完整名称列：压缩物品名列宽度
const NAME_COLUMN_WIDTH := 44.0

static var COLOR_SELECTED := UI.PACK.colors.selected
const COLOR_NORMAL := Color.WHITE
##拾取中的物品行（半透明黄，提示"正在搬运"）
static var COLOR_HELD := UI.PACK.colors.held

##交换双方：0=左侧（行动单位）1=右侧（友军）
var _units: Array[Unit] = []
##当前操作侧（0/1）
var _side := 0
##各侧选中行索引（可停在空槽位上，用于转移落点）
var _index: Array[int] = [0, 0]
##拾取中的物品位置（-1=未拾取）
var _held_side := -1
var _held_index := -1

var _panel: Control
##每侧的节点与几何信息：{card, bg, vbox, rows, box_x, box_w}
var _sides: Array = []
##物品栏统一贴屏幕底边（_layout 计算）
var _box_y := 0.0
var _cursor: Control


func _init() -> void:
	_build_panel()


##构建面板：Control 根 + 两侧（card + itemsbox 背景 + VBox 列表）+ 手光标
func _build_panel() -> void:
	_panel = Control.new()
	_panel.name = "Trade Menu"
	_panel.visible = false
	for i in 2:
		_sides.append(_build_side())
	_cursor = CURSOR_HAND_SCENE.instantiate()
	_panel.add_child(_cursor)
	##关键：面板必须挂到自身节点下，否则是孤儿节点（ItemRow 的 @onready 不会生效）
	add_child(_panel)


##构建一侧：class card（先加，绘制在物品栏之下）+ itemsbox 背景 + VBox 物品行
func _build_side() -> Dictionary:
	var card := TextureRect.new()
	card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_panel.add_child(card)

	var bg: NinePatchRect = ITEMSBOX_SCENE.instantiate()
	##注意：custom_maximum_size "无限制"=(-1,-1)，(0,0) 是"上限 0×0"（会把背景钳没）
	bg.custom_minimum_size = Vector2(0, 0)
	bg.custom_maximum_size = Vector2(-1, -1)
	UI.frame(bg)
	_panel.add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	_panel.add_child(vbox)

	var rows: Array[ItemRow] = []
	for i in BAG_SLOTS:
		var row: ItemRow = ITEM_ROW_SCENE.instantiate()
		##两侧并排放不下完整名称列：压缩名称列宽度
		UI.item_row(row, int(NAME_COLUMN_WIDTH))
		vbox.add_child(row)
		rows.append(row)
	return {"card": card, "bg": bg, "vbox": vbox, "rows": rows, "box_x": 0.0, "box_w": MIN_WIDTH}


##打开交换界面：填充两侧列表、布局、光标停在左侧第一行
func open(unit_a: Unit, unit_b: Unit) -> void:
	open_at(unit_a, unit_b, 0, 0)


func open_at(unit_a: Unit, unit_b: Unit, start_side: int = 0, start_index: int = 0) -> void:
	_units = [unit_a, unit_b]
	_side = clampi(start_side, 0, 1)
	_index = [0, 0]
	_index[_side] = clampi(start_index, 0, BAG_SLOTS - 1)
	_held_side = -1
	_held_index = -1
	##class card：无职业数据的一侧不显示卡片
	for side in 2:
		var cd: ClassData = _units[side].class_data
		(_sides[side]["card"] as TextureRect).texture = cd.class_card if cd != null else null
	_fill_rows()
	_layout()
	_refresh()
	_panel.visible = true


##关闭交换界面（通知 BattleManager 重算攻击范围并回行动菜单）
func close() -> void:
	_panel.visible = false
	_units = []
	closed.emit()


##外部输入入口（由 BattleManager 转发）
func handle_input(event: InputEvent) -> void:
	if not event.is_pressed() or _units.is_empty():
		return
	if event.is_action_pressed("ui_up"):
		_move(-1)
	elif event.is_action_pressed("ui_down"):
		_move(1)
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		_switch_side()
	elif event.is_action_pressed("yes"):
		_confirm()
	elif event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		if _held_side >= 0:
			##放回：取消拾取，光标回到拾取侧
			_held_side = -1
			_held_index = -1
			_refresh()
		else:
			close()


##移动选择（可在全部 5 个槽位间移动，空槽位是转移落点）
func _move(dir: int) -> void:
	AudioManager.play_se(AudioCatalog.UI_MOVE)
	_index[_side] = wrapi(_index[_side] + dir, 0, BAG_SLOTS)
	_refresh()


##切换操作侧（仅两侧，左右键都是切换）
func _switch_side() -> void:
	AudioManager.play_se(AudioCatalog.UI_MOVE)
	_side = 1 - _side
	_refresh()


##确认：拾取 / 交换 / 转移 / 同侧调换
func _confirm() -> void:
	var inv := _units[_side].inventory
	var row := _index[_side]
	if _held_side < 0:
		##拾取当前物品（空槽位不可拾取），光标跳到另一侧
		if row < inv.size() and inv[row] != null:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_held_side = _side
			_held_index = row
			_side = 1 - _side
			_refresh()
		else:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
		return
	if row >= inv.size() or inv[row] == null:
		##目标空槽位：把拾取的物品转移到对方背包末尾
		if _held_side != _side:
			_transfer_append(_held_side, _held_index, _side)
		else:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
		return
	if _held_side == _side:
		##同侧：调换两件物品位置（整理背包）
		_swap_within(_side, _held_index, row)
	else:
		##跨侧落到已有物品上：交换
		_transfer_swap(_held_side, _held_index, _side, row)


##跨侧转移：拾取的物品追加到目标方背包末尾（目标背包满则不动）
func _transfer_append(from_side: int, from_idx: int, to_side: int) -> void:
	if not _units[from_side].trade_item_at(from_idx, _units[to_side]):
		return
	_side = to_side
	_index[to_side] = _units[to_side].inventory.size() - 1
	_clear_held_and_refresh()


##跨侧交换：双方各取一件物品互换（装备中的武器被换走则卸下）
func _transfer_swap(from_side: int, from_idx: int, to_side: int, to_idx: int) -> void:
	if not _units[from_side].trade_item_at(from_idx, _units[to_side], to_idx):
		return
	_side = to_side
	_index[to_side] = to_idx
	_clear_held_and_refresh()


##同侧调换两件物品位置（整理背包）
func _swap_within(side: int, a: int, b: int) -> void:
	if not _units[side].trade_item_at(a, _units[side], b):
		return
	_index[side] = b
	_clear_held_and_refresh()


##结束拾取并全量刷新（物品变动后宽度可能变化，需要重新布局）
func _clear_held_and_refresh() -> void:
	AudioManager.play_se(AudioCatalog.UI_CONFIRM)
	_held_side = -1
	_held_index = -1
	_fill_rows()
	_layout()
	_refresh()


##填充两侧物品行（空槽位由 ItemRow.clear 隐藏）
func _fill_rows() -> void:
	for side in 2:
		var inv: Array[Item] = _units[side].inventory
		var rows: Array = _sides[side]["rows"]
		for i in BAG_SLOTS:
			(rows[i] as ItemRow).set_item(inv[i] if i < inv.size() else null)


##布局：物品栏贴屏幕底边、宽度按各自内容自适应、卡片居中于物品栏上方
func _layout() -> void:
	var box_h := PATCH_TOP + BAG_SLOTS * ROW_HEIGHT + PATCH_BOTTOM
	_box_y = VIEW_HEIGHT - box_h
	for side in 2:
		var s: Dictionary = _sides[side]
		var row_width := 0.0
		for row in s["rows"]:
			row_width = maxf(row_width, (row as ItemRow).get_combined_minimum_size().x)
		var box_w := maxf(LIST_OFFSET.x + row_width + PATCH_RIGHT, MIN_WIDTH)
		var box_x := SIDE_MARGIN if side == 0 else VIEW_WIDTH - box_w - SIDE_MARGIN
		(s["bg"] as NinePatchRect).position = Vector2(box_x, _box_y)
		(s["bg"] as NinePatchRect).size = Vector2(box_w, box_h)
		(s["vbox"] as VBoxContainer).position = Vector2(box_x + LIST_OFFSET.x, _box_y + PATCH_TOP)
		var card := s["card"] as TextureRect
		if card.texture != null:
			card.size = Vector2(box_w, _box_y - CARD_TOP)
			card.position = Vector2(box_x, CARD_TOP)
		s["box_x"] = box_x
		s["box_w"] = box_w


##刷新行高亮与手光标位置（拾取中的行半透明提示）
func _refresh() -> void:
	for side in 2:
		var rows: Array = _sides[side]["rows"]
		for i in BAG_SLOTS:
			var color := COLOR_NORMAL
			if side == _side and i == _index[side]:
				color = COLOR_SELECTED
			if _held_side == side and _held_index == i:
				color = COLOR_HELD
			(rows[i] as ItemRow).modulate = color
	_update_cursor()


##手光标跟随当前操作侧的选中行（行 x = 所在物品栏左缘，行 y = 上边距 + 行序*行高）
func _update_cursor() -> void:
	if _cursor == null or _sides.is_empty():
		return
	_cursor.visible = true
	var box_x: float = _sides[_side]["box_x"]
	_cursor.position = Vector2(box_x, _box_y + PATCH_TOP + _index[_side] * ROW_HEIGHT)
