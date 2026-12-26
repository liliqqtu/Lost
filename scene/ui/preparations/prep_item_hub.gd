class_name PrepItemHub
extends Control

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 战前准备 —— 物品整理界面（场景预布局于 prep_item_hub.tscn）。

signal closed
signal inspect_requested(unit: Unit, all_units: Array[Unit])
signal open_trade_requested(unit_a: Unit, unit_b: Unit, start_side: int, start_index: int)
signal open_convoy_requested(unit: Unit)
signal open_shop_requested(unit: Unit)
signal open_promotion_requested(unit: Unit, item: Item)

enum Mode { UNIT_PICK, ACTION_GRID, TRADE_TARGET_PICK, USE_BAG, GLOBAL_LIST }

const GRID_COLS := 3
const GRID_ROWS := 3
const CELL_W := 70.0
const CELL_H := 19.0
const GRID_ORIGIN := Vector2(12.0, 12.0)

var _roster_service: PrepRosterService
var _info_viewer: InfoViewer
var _mode := Mode.UNIT_PICK
var _unit_index := 0
var _scroll_row := 0
var _actor_index := 0
var _action_index := 0
var _bag_index := 0
var _grid_slots: Array[Dictionary] = []
var _bag_rows: Array[ItemRow] = []
var _action_labels: Array[Label] = []

@onready var _top_slots: Control = $TopBox/Slots
@onready var _grid_highlight: TextureRect = $TopBox/Highlight
@onready var _scroll_thumb: NinePatchRect = $TopBox/ScrollThumb
@onready var _portrait: TextureRect = $BagBox/Portrait
@onready var _bag_name_lbl: Label = $BagBox/BagNameLabel
@onready var _bag_rows_box: Control = $BagBox/BagRows
@onready var _prompt_panel: NinePatchRect = $PromptPanel
@onready var _prompt_label: Label = $PromptPanel/PromptLabel
@onready var _action_panel: NinePatchRect = $ActionPanel
@onready var _action_highlight: TextureRect = $ActionPanel/ActionHighlight
@onready var _actions_box: Control = $ActionPanel/Actions
@onready var _funds_label: Label = $FundsBox/FundsLabel
@onready var _cursor: Control = $Cursor
@onready var _toast_lbl: Label = $ToastLabel
@onready var _toast_timer: Timer = $ToastTimer
@onready var _item_list: PrepItemList = $ItemList


func _ready() -> void:
	visible = false
	_grid_slots = PrepUIStyle.collect_unit_slots(_top_slots)
	for row_node in _bag_rows_box.get_children():
		var row := row_node as ItemRow
		if row != null:
			PrepUIStyle.setup_item_row(row, 58.0, 8)
			_bag_rows.append(row)
	for lbl_node in _actions_box.get_children():
		var lbl := lbl_node as Label
		if lbl != null:
			PrepUIStyle.ensure_unique_label_settings(lbl)
			_action_labels.append(lbl)
	_toast_timer.timeout.connect(func() -> void: _toast_lbl.visible = false)
	_item_list.closed.connect(_on_item_list_closed)
	_item_list.trade_requested.connect(func(actor: Unit, owner: Unit, slot_idx: int) -> void:
		open_trade_requested.emit(actor, owner, 1, slot_idx)
	)


func set_info_viewer(viewer: InfoViewer) -> void:
	_info_viewer = viewer
	_item_list.set_info_viewer(viewer)


func open(roster_service: PrepRosterService) -> void:
	_roster_service = roster_service
	_mode = Mode.UNIT_PICK
	_unit_index = 0
	_scroll_row = 0
	_actor_index = 0
	_action_index = 0
	_bag_index = 0
	_item_list.close()
	visible = true
	refresh()


func close() -> void:
	if _info_viewer != null and _info_viewer.active:
		_info_viewer.close()
	_item_list.close()
	visible = false


func refresh_after_subpanel() -> void:
	if _mode == Mode.GLOBAL_LIST:
		_item_list.refresh()
	else:
		refresh()


func show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	_toast_timer.start(1.4)


func refresh() -> void:
	if _roster_service == null:
		return
	var roster := _roster_service.get_roster()
	_unit_index = clampi(_unit_index, 0, maxi(roster.size() - 1, 0))
	var total_rows := maxi(1, ceili(float(roster.size()) / GRID_COLS))
	var cur_row := int(_unit_index / GRID_COLS)
	_scroll_row = clampi(_scroll_row, maxi(0, cur_row - GRID_ROWS + 1), cur_row)
	_scroll_row = clampi(_scroll_row, 0, maxi(0, total_rows - GRID_ROWS))

	for slot_idx in _grid_slots.size():
		var idx := _scroll_row * GRID_COLS + slot_idx
		var slot := _grid_slots[slot_idx]
		var sprite: AnimatedSprite2D = slot["sprite"]
		var lbl: Label = slot["label"]
		if idx >= roster.size():
			sprite.visible = false
			lbl.text = ""
			continue
		var u := roster[idx]
		var deployed := _roster_service.is_deployed(u)
		var is_dimmed := (not deployed) or (_mode == Mode.TRADE_TARGET_PICK and idx == _actor_index)
		PrepUIStyle.apply_unit_sprite(sprite, u, is_dimmed, idx == _unit_index)
		lbl.text = u.unit_name
		var col := PrepUIStyle.COLOR_GOLD if (_mode in [Mode.ACTION_GRID, Mode.TRADE_TARGET_PICK, Mode.USE_BAG] and idx == _actor_index) else (
			PrepUIStyle.COLOR_TEXT if not is_dimmed else PrepUIStyle.COLOR_BENCHED
		)
		PrepUIStyle.set_label_color(lbl, col)

	var max_scroll := maxi(1, total_rows - GRID_ROWS)
	var thumb_h := clampf(54.0 * float(GRID_ROWS) / float(total_rows), 14.0, 54.0)
	_scroll_thumb.size.y = thumb_h
	_scroll_thumb.position.y = 11.0 + (54.0 - thumb_h) * (float(_scroll_row) / float(max_scroll))

	var preview_unit: Unit = null
	if not roster.is_empty():
		preview_unit = roster[_actor_index] if _mode in [Mode.ACTION_GRID, Mode.USE_BAG] else roster[_unit_index]
	_refresh_bag_preview(preview_unit)

	_prompt_panel.visible = _mode in [Mode.UNIT_PICK, Mode.TRADE_TARGET_PICK, Mode.USE_BAG]
	_action_panel.visible = _mode == Mode.ACTION_GRID
	if _mode == Mode.UNIT_PICK:
		_prompt_label.text = "请选择人物"
	elif _mode == Mode.TRADE_TARGET_PICK:
		_prompt_label.text = "选择与 %s 交换的对象" % _current_actor().unit_name
	elif _mode == Mode.USE_BAG:
		_prompt_label.text = "使用能力药 / 转职证"

	_funds_label.text = "%d G" % int(SaveManager.party_funds.get("gold", 0))
	_refresh_cursors(roster)


func _refresh_bag_preview(unit: Unit) -> void:
	if unit == null:
		_portrait.texture = null
		_bag_name_lbl.text = ""
		for row in _bag_rows:
			row.set_item(null)
		return
	_portrait.texture = PrepUIStyle.get_unit_portrait(unit)
	_bag_name_lbl.text = "%s (%d/5)" % [unit.unit_name, unit.inventory.size()]
	for i in Unit.BAG_LIMIT:
		var item: Item = unit.inventory[i] if i < unit.inventory.size() else null
		_bag_rows[i].set_item(item)
		if _mode == Mode.USE_BAG and item != null:
			var check := PrepItemService.can_use_in_prep(unit, item)
			_bag_rows[i].modulate = Color.WHITE if check.ok else UI.PACK.colors.inactive
		else:
			_bag_rows[i].modulate = Color.WHITE


func _refresh_cursors(roster: Array[Unit]) -> void:
	var local_idx := _unit_index - _scroll_row * GRID_COLS
	var local_pos := GRID_ORIGIN + Vector2((local_idx % GRID_COLS) * CELL_W, int(local_idx / GRID_COLS) * CELL_H)
	_grid_highlight.visible = _mode in [Mode.UNIT_PICK, Mode.TRADE_TARGET_PICK] and not roster.is_empty()
	_grid_highlight.position = local_pos + Vector2(14, 4)

	if _mode in [Mode.UNIT_PICK, Mode.TRADE_TARGET_PICK]:
		_cursor.visible = not roster.is_empty()
		_cursor.position = Vector2(4, 2) + local_pos + Vector2(-13, 0)
	elif _mode == Mode.ACTION_GRID:
		var c := _action_index % 2
		var r := int(_action_index / 2)
		_action_highlight.position = Vector2(14 + c * 46, 9 + r * 13)
		for i in _action_labels.size():
			PrepUIStyle.set_label_color(_action_labels[i], PrepUIStyle.COLOR_GOLD if i == _action_index else PrepUIStyle.COLOR_TEXT)
		_cursor.visible = true
		_cursor.position = Vector2(116 + c * 46, 82 + r * 13)
	elif _mode == Mode.USE_BAG:
		var actor := _current_actor()
		var cnt := actor.inventory.size() if actor != null else 0
		_bag_index = clampi(_bag_index, 0, maxi(cnt - 1, 0))
		_cursor.visible = cnt > 0
		_cursor.position = Vector2(2, 94 + _bag_index * 12)
	else:
		_cursor.visible = false


func _current_actor() -> Unit:
	var roster := _roster_service.get_roster() if _roster_service != null else []
	return roster[_actor_index] if _actor_index >= 0 and _actor_index < roster.size() else null


func handle_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if _mode == Mode.GLOBAL_LIST:
		_item_list.handle_input(event)
		return
	if _info_viewer != null and _info_viewer.active:
		_info_viewer.handle_input(event)
		return
	match _mode:
		Mode.UNIT_PICK:
			_handle_unit_pick(event, false)
		Mode.TRADE_TARGET_PICK:
			_handle_unit_pick(event, true)
		Mode.ACTION_GRID:
			_handle_action_grid(event)
		Mode.USE_BAG:
			_handle_use_bag(event)


func _handle_unit_pick(event: InputEvent, for_trade: bool) -> void:
	var roster := _roster_service.get_roster()
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		if for_trade:
			_mode = Mode.ACTION_GRID
			refresh()
		else:
			close()
			closed.emit()
		return
	if roster.is_empty():
		return
	if event.is_action_pressed("ui_left"):
		_move_unit(-1)
	elif event.is_action_pressed("ui_right"):
		_move_unit(1)
	elif event.is_action_pressed("ui_up"):
		_move_unit(-GRID_COLS)
	elif event.is_action_pressed("ui_down"):
		_move_unit(GRID_COLS)
	elif event.is_action_pressed("R"):
		inspect_requested.emit(roster[_unit_index], roster)
	elif event.is_action_pressed("yes"):
		if for_trade:
			if _unit_index == _actor_index:
				AudioManager.play_se(AudioCatalog.UI_INVALID)
				show_toast("请选择其他人物")
				return
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_mode = Mode.ACTION_GRID
			open_trade_requested.emit(_current_actor(), roster[_unit_index], 0, 0)
		else:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_actor_index = _unit_index
			_action_index = 0
			_mode = Mode.ACTION_GRID
			refresh()


func _handle_action_grid(event: InputEvent) -> void:
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_mode = Mode.UNIT_PICK
		refresh()
		return
	var c := _action_index % 2
	var r := int(_action_index / 2)
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		_action_index = r * 2 + (1 - c)
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_up"):
		_action_index = posmod(r - 1, 3) * 2 + c
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_down"):
		_action_index = posmod(r + 1, 3) * 2 + c
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("R"):
		inspect_requested.emit(_current_actor(), _roster_service.get_roster())
	elif event.is_action_pressed("yes"):
		_run_action()


func _run_action() -> void:
	var actor := _current_actor()
	if actor == null:
		return
	var roster := _roster_service.get_roster()
	match _action_index:
		0: # 交换
			if roster.size() < 2:
				AudioManager.play_se(AudioCatalog.UI_INVALID)
				show_toast("没有可交换的同伴")
				return
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_mode = Mode.TRADE_TARGET_PICK
			refresh()
		1: # 列表
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_toast_lbl.visible = false
			_mode = Mode.GLOBAL_LIST
			_item_list.open(actor, roster)
		2: # 使用
			if actor.inventory.is_empty():
				AudioManager.play_se(AudioCatalog.UI_INVALID)
				show_toast("背包为空")
				return
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_bag_index = 0
			_mode = Mode.USE_BAG
			refresh()
		3: # 全寄存
			var res := PrepItemService.store_all(actor)
			if int(res.stored) > 0:
				AudioManager.play_se(AudioCatalog.UI_CONFIRM)
				show_toast("已寄存 %d 件物品" % int(res.stored))
			else:
				AudioManager.play_se(AudioCatalog.UI_INVALID)
				show_toast("运输队已满" if res.convoy_full else "背包为空")
			refresh()
		4: # 运输队
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			open_convoy_requested.emit(actor)
		5: # 武器店
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			open_shop_requested.emit(actor)


func _handle_use_bag(event: InputEvent) -> void:
	var actor := _current_actor()
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_mode = Mode.ACTION_GRID
		refresh()
		return
	if actor == null or actor.inventory.is_empty():
		_mode = Mode.ACTION_GRID
		refresh()
		return
	if event.is_action_pressed("ui_up"):
		_bag_index = posmod(_bag_index - 1, actor.inventory.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_down"):
		_bag_index = posmod(_bag_index + 1, actor.inventory.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("R") and _info_viewer != null:
		_info_viewer.open(_bag_rows[_bag_index], func(dir: Vector2i) -> ItemRow:
			if dir.y != 0 and not actor.inventory.is_empty():
				_bag_index = posmod(_bag_index + dir.y, actor.inventory.size())
				AudioManager.play_se(AudioCatalog.UI_MOVE)
				refresh()
				return _bag_rows[_bag_index]
			return null
		)
	elif event.is_action_pressed("yes"):
		var item: Item = actor.inventory[_bag_index]
		var check := PrepItemService.can_use_in_prep(actor, item)
		if not check.ok:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			show_toast(str(check.reason))
			return
		if check.kind == &"stat_booster":
			var res := PrepItemService.use_stat_booster(actor, item)
			if res.ok:
				AudioManager.play_se(AudioCatalog.SE_STAT_UP)
				show_toast("%s +%d！" % [res.gain.label, int(res.gain.delta)])
				if actor.inventory.is_empty():
					_mode = Mode.ACTION_GRID
				refresh()
			else:
				AudioManager.play_se(AudioCatalog.UI_INVALID)
				show_toast(str(res.reason))
		elif check.kind == &"promotion":
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			open_promotion_requested.emit(actor, item)


func _on_item_list_closed() -> void:
	_mode = Mode.ACTION_GRID
	refresh()


func _move_unit(delta: int) -> void:
	var roster := _roster_service.get_roster()
	if roster.is_empty():
		return
	var next := clampi(_unit_index + delta, 0, roster.size() - 1)
	if next != _unit_index:
		_unit_index = next
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
