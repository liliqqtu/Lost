class_name ShopPanel
extends Control
## 三类店铺共用的键盘交易界面。嵌入地图时可关闭 capture_input，由宿主转发。
signal closed
signal transaction_completed(kind: StringName, item: Item)
enum ShopType { ARMORY, VENDOR, SECRET }
enum Phase { CLOSED, DIALOGUE, MODE, BUY, SELL, CONFIRM_BUY, CONFIRM_SELL, CONVOY }
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
var _selection: TextureRect
const ROW_SCENE := preload("res://scene/ui/itemrow.tscn")
const ROW_COUNT := 5
const ROW_HEIGHT := 16.0
@export var capture_input := true
@export var merchant_portrait: Texture2D
@export var background_texture: Texture2D
@onready var _talk = $Talk
@onready var _cursor: Control = $Cursor
@onready var _choices: Control = $Choices
@onready var _gold: Label = $Gold
@onready var _page: Label = $Page
var info_viewer: InfoViewer
var unit: Unit
var shop_type := ShopType.ARMORY
var _stock: Array[Item] = []
var _transactions: ShopTransactions
var _phase := Phase.CLOSED
var _after_dialogue := Phase.MODE
var _index := 0
var _top := 0
var _choice := 0
var _pending: Item
var _rows: Array[ItemRow] = []
var _prices: Array[Label] = []
var _music_pushed := false

func _ready() -> void:
	if merchant_portrait != null:
		$Portrait.texture = merchant_portrait
	if background_texture != null:
		$Background.texture = background_texture
	_talk.closed.connect(_on_dialogue_closed)
	# 暗化背景保留店面原画，文字下方留出不透明的底色。
	var shade := UI.fill(self, Rect2i(0, 0, 240, 160), UI.PACK.colors.shop_shade)
	move_child(shade, 1)
	var portrait_frame := UI.panel(self, Rect2i(7, 2, 58, 51), UI.PANEL, UI.BRASS)
	move_child(portrait_frame, 2)
	UI.place($Portrait, 12, 5, 48, 45)
	UI.frame($ListPanel)
	UI.place($ListPanel, 6, 63, 228, 86)
	for i in [0, 2, 4]:
		UI.fill($ListPanel, Rect2i(4, 3 + i * 16, 220, 16), UI.PACK.colors.row)
	_selection = TextureRect.new()
	$ListPanel.add_child(_selection)
	UI.highlight(_selection)
	UI.place(_selection, 15, 3, 208, 16)
	UI.type_label($ShopTitle, 10, UI.LIGHT)
	UI.place($ShopTitle, 11, 51, 74, 13)
	UI.type_label(_gold, 10, UI.LIGHT)
	UI.place(_gold, 146, 51, 82, 13)
	UI.type_label(_page, 8, UI.PAPER)
	UI.place(_page, 4, 148, 232, 12)
	_page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for option in _choices.get_children():
		UI.type_label(option)
	_choices.position.y = 33
	_build_rows()
	info_viewer = InfoViewer.new()
	add_child(info_viewer)
	visible = false

## stock 为只读模板；空钱包使用全军资金。空 unit 可用于准备阶段直接寄存。
func open(
	p_unit: Unit,
	stock: Array[Item],
	p_shop_type: int = ShopType.ARMORY,
	wallet: Dictionary = {},
	convoy: Object = null,
	p_buy_multiplier: float = 1.0,
) -> void:
	unit = p_unit
	_stock = stock.duplicate()
	shop_type = clampi(p_shop_type, 0, 2)
	var music := AudioCatalog.BGM_ARMORY if shop_type == ShopType.ARMORY else AudioCatalog.BGM_SHOP
	if _music_pushed:
		AudioManager.play_bgm(music)
	else:
		_music_pushed = AudioManager.push_bgm(music)
	_transactions = ShopTransactions.new(
		SaveManager.party_funds if wallet.is_empty() else wallet,
		ConvoyStore if convoy == null else convoy,
		p_buy_multiplier,
	)
	_index = 0
	_top = 0
	_choice = 0
	_pending = null
	visible = true
	$ShopTitle.text = ShopCatalog.TITLES[shop_type]
	_say(ShopCatalog.dialogue("welcome", shop_type), Phase.MODE)
	_refresh()

## 地图只提供店种和商品 ID，商店负责解析商品模板及展示信息。
func open_stock_ids(p_unit: Unit, ids: Array, p_shop_type: int, p_buy_multiplier: float = 1.0) -> void:
	open(p_unit, ShopCatalog.stock_for_ids(ids), p_shop_type, {}, null, p_buy_multiplier)

func close() -> void:
	_restore_music()
	if info_viewer.active:
		info_viewer.close()
	_phase = Phase.CLOSED
	visible = false
	_talk.hide()
	unit = null
	_stock.clear()
	_pending = null
	closed.emit()

func _exit_tree() -> void:
	_restore_music()

func _restore_music() -> void:
	if _music_pushed:
		_music_pushed = false
		if is_instance_valid(AudioManager):
			AudioManager.pop_bgm()

func _unhandled_input(event: InputEvent) -> void:
	if capture_input and visible and event.is_pressed():
		handle_input(event)
		get_viewport().set_input_as_handled()

func handle_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if info_viewer.active:
		info_viewer.handle_input(event)
		return
	if _phase == Phase.DIALOGUE:
		_talk.handle_input(event)
		return
	if event.is_action_pressed("no"):
		_cancel()
		return
	if _phase == Phase.BUY or _phase == Phase.SELL:
		var direction := int(event.is_action_pressed("ui_down")) - int(event.is_action_pressed("ui_up"))
		if direction != 0:
			_move_selection(direction)
		elif event.is_action_pressed("R") and not _items().is_empty():
			info_viewer.open(_rows[_index - _top], _navigate_info)
		elif event.is_action_pressed("yes"):
			_select_item()
	else:
		var direction := int(event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down")) - int(event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"))
		if direction != 0:
			_choice = posmod(_choice + direction, 3 if _phase == Phase.MODE else 2)
			AudioManager.play_se(AudioCatalog.UI_MOVE)
			_refresh_choices()
		elif event.is_action_pressed("yes"):
			_accept_choice()

func _cancel() -> void:
	AudioManager.play_se(AudioCatalog.UI_CANCEL)
	if _phase == Phase.MODE:
		_say(ShopCatalog.dialogue("bye", shop_type), Phase.CLOSED)
	elif _phase == Phase.BUY or _phase == Phase.SELL:
		_enter(Phase.MODE)
	else:
		_enter(Phase.SELL if _phase == Phase.CONFIRM_SELL else Phase.BUY)

func _accept_choice() -> void:
	AudioManager.play_se(AudioCatalog.UI_CONFIRM)
	match _phase:
		Phase.MODE:
			_index = 0
			_top = 0
			if _choice == 2:
				_say(ShopCatalog.dialogue("bye", shop_type), Phase.CLOSED)
			elif _choice == 1 and (unit == null or unit.inventory.is_empty()):
				_say(ShopCatalog.dialogue("empty", shop_type), Phase.MODE)
			else:
				_enter(Phase.BUY if _choice == 0 else Phase.SELL)
		Phase.CONFIRM_BUY:
			if _choice == 1:
				_enter(Phase.BUY)
			elif unit == null or unit.inventory.size() >= Unit.BAG_LIMIT:
				if _transactions.convoy == null:
					_say(ShopCatalog.dialogue("no_convoy", shop_type), Phase.BUY)
				else:
					_enter(Phase.CONVOY)
			else:
				_complete_purchase(false)
		Phase.CONFIRM_SELL:
			if _choice == 1:
				_enter(Phase.SELL)
			else:
				var result := _transactions.sell(unit, _pending)
				if result == &"ok":
					AudioManager.play_se(AudioCatalog.UI_GOLD)
					transaction_completed.emit(&"sell", _pending)
				_say(ShopCatalog.dialogue("sold" if result == &"ok" else "unsellable", shop_type), Phase.SELL if not unit.inventory.is_empty() else Phase.MODE)
		Phase.CONVOY:
			if _choice == 0:
				_complete_purchase(true)
			else:
				_enter(Phase.BUY)

func _select_item() -> void:
	var items := _items()
	if items.is_empty():
		AudioManager.play_se(AudioCatalog.UI_INVALID)
		return
	_pending = items[_index]
	if _phase == Phase.SELL:
		if ShopTransactions.sell_price(_pending) <= 0:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_say(ShopCatalog.dialogue("unsellable", shop_type), Phase.SELL)
		else:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_enter(Phase.CONFIRM_SELL)
	else:
		var price := _transactions.get_buy_price(_pending)
		if price <= 0:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_say(ShopCatalog.dialogue("unavailable", shop_type), Phase.BUY)
		elif _transactions.gold() < price:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_say(ShopCatalog.dialogue("funds", shop_type), Phase.BUY)
		else:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_enter(Phase.CONFIRM_BUY)

func _complete_purchase(send_to_convoy: bool) -> void:
	var result := _transactions.purchase(unit, _pending, send_to_convoy)
	var key := String(result)
	if result == &"ok":
		key = "sent" if send_to_convoy else "bought"
		AudioManager.play_se(AudioCatalog.UI_GOLD)
		transaction_completed.emit(&"buy", _pending)
	_say(ShopCatalog.dialogue(key, shop_type), Phase.BUY)

func _say(text: String, next_phase: Phase) -> void:
	_phase = Phase.DIALOGUE
	_after_dialogue = next_phase
	_choices.hide()
	_cursor.hide()
	_talk.open([{"text": text}])
	_refresh()

func _on_dialogue_closed() -> void:
	if _after_dialogue == Phase.CLOSED:
		close()
	else:
		_enter(_after_dialogue)

func _enter(phase: Phase) -> void:
	_phase = phase
	_choice = 0
	var key := "again"
	if phase == Phase.BUY:
		key = "buy"
	elif phase == Phase.SELL:
		key = "sell"
	elif phase == Phase.CONVOY:
		key = "bag_full"
	var text := ShopCatalog.dialogue(key, shop_type)
	if phase == Phase.CONFIRM_BUY:
		text = "%d 金币，要买下吗？" % _transactions.get_buy_price(_pending)
	elif phase == Phase.CONFIRM_SELL:
		text = "%d 金币，确定卖出吗？" % ShopTransactions.sell_price(_pending)
	_talk.show_prompt(text)
	_refresh()

func _items() -> Array[Item]:
	if _phase == Phase.SELL or _phase == Phase.CONFIRM_SELL:
		return unit.inventory if unit != null else []
	return _stock

func _move_selection(direction: int) -> void:
	var count := _items().size()
	if count > 0:
		if count > 1:
			AudioManager.play_se(AudioCatalog.UI_MOVE)
		_index = posmod(_index + direction, count)
	_refresh()

func _navigate_info(direction: Vector2i):
	if direction.y != 0:
		_move_selection(direction.y)
	return _rows[_index - _top] if not _items().is_empty() else null

func _build_rows() -> void:
	for i in ROW_COUNT:
		var row := ROW_SCENE.instantiate() as ItemRow
		add_child(row)
		row.position = Vector2(26, 66 + i * ROW_HEIGHT)
		row.size = Vector2(142, 16)
		UI.item_row(row, 84)
		_rows.append(row)
		var price := Label.new()
		price.position = Vector2(174, 62 + i * ROW_HEIGHT)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.type_label(price, 10, UI.LIGHT)
		price.size = Vector2(48, 16)
		add_child(price)
		_prices.append(price)
	move_child(_cursor, -1)

func _refresh() -> void:
	if _transactions == null:
		return
	_gold.text = "%d G" % _transactions.gold()
	var items := _items()
	_index = clampi(_index, 0, maxi(items.size() - 1, 0))
	_top = clampi(_top, maxi(_index - ROW_COUNT + 1, 0), _index)
	for i in ROW_COUNT:
		var item: Item = items[_top + i] if _top + i < items.size() else null
		_rows[i].set_item(item)
		_prices[i].text = ""
		if item == null:
			continue
		var price := ShopTransactions.sell_price(item) if _phase == Phase.SELL or _phase == Phase.CONFIRM_SELL else _transactions.get_buy_price(item)
		_prices[i].text = str(price) if price > 0 else "—"
		var usable := unit == null or not item is Weapon or unit.can_equip(item as Weapon)
		_rows[i].modulate = Color.WHITE if usable else UI.PACK.colors.unusable
		_rows[i].get_node("ItemName").label_settings.font_color = UI.PAPER if usable else UI.MUTED
		_prices[i].label_settings.font_color = UI.LIGHT if price > 0 and (_phase in [Phase.SELL, Phase.CONFIRM_SELL] or _transactions.gold() >= price) else UI.RED
	_page.text = tr("%d/%d   ↑↓选择  Z确定 X返回 R说明") % [mini(_index + 1, items.size()), items.size()]
	_refresh_choices()

func _refresh_choices() -> void:
	_choices.visible = _phase in [Phase.MODE, Phase.CONFIRM_BUY, Phase.CONFIRM_SELL, Phase.CONVOY]
	_selection.visible = _phase in [Phase.BUY, Phase.SELL, Phase.CONFIRM_BUY, Phase.CONFIRM_SELL] and not _items().is_empty()
	_selection.position.y = 3 + (_index - _top) * ROW_HEIGHT
	for i in _choices.get_child_count():
		_choices.get_child(i).label_settings.font_color = UI.LIGHT if i == _choice else UI.PAPER
	if _choices.visible:
		_choices.get_node("First").text = "买入" if _phase == Phase.MODE else "确定"
		_choices.get_node("Second").text = "卖出" if _phase == Phase.MODE else "取消"
		_choices.get_node("Third").visible = _phase == Phase.MODE
		_cursor.position = Vector2(73 + _choice * 46, 32)
		_cursor.show()
	elif _phase == Phase.BUY or _phase == Phase.SELL:
		_cursor.position = Vector2(6, 66 + (_index - _top) * ROW_HEIGHT)
		_cursor.visible = not _items().is_empty()
	else:
		_cursor.hide()


