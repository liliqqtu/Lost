class_name PrepUnitSelect
extends Control

## 战前准备 —— 人物选择界面（场景预布局于 prep_unit_select.tscn）。

signal closed
signal inspect_requested(unit: Unit, all_units: Array[Unit])
signal start_battle_requested

const COLS := 2
const VISIBLE_ROWS := 5
const CELL_W := 60.0
const CELL_H := 17.0
const GRID_POS := Vector2(8.0, 29.0)

var _roster_service: PrepRosterService
var _chapter_subtitle := ""
var _index := 0
var _scroll_row := 0
var _slots: Array[Dictionary] = []
var _bag_rows: Array[ItemRow] = []

@onready var _portrait: TextureRect = $LeftTop/PortraitBG/Portrait
@onready var _name_label: Label = $LeftTop/NameLabel
@onready var _lv_label: Label = $LeftTop/LvLabel
@onready var _exp_label: Label = $LeftTop/ExpLabel
@onready var _bag_vbox: VBoxContainer = $LeftTop/BagVBox
@onready var _chapter_label: Label = $LeftBot/ChapterLabel
@onready var _remain_label: Label = $RightTop/RemainLabel
@onready var _count_label: Label = $RightTop/CountLabel
@onready var _slots_container: Control = $RightTop/Slots
@onready var _highlight: TextureRect = $RightTop/Highlight
@onready var _cursor: Control = $RightTop/Cursor
@onready var _scroll_thumb: NinePatchRect = $RightTop/ScrollThumb
@onready var _feedback_label: Label = $RightTop/FeedbackLabel
@onready var _feedback_timer: Timer = $FeedbackTimer


func _ready() -> void:
	visible = false
	PrepUIStyle.ensure_unique_label_settings(_name_label)
	for row_node in _bag_vbox.get_children():
		var row := row_node as ItemRow
		if row != null:
			PrepUIStyle.setup_item_row(row, 42.0, 8)
			_bag_rows.append(row)
	_slots = PrepUIStyle.collect_unit_slots(_slots_container)
	_feedback_timer.timeout.connect(func() -> void: _feedback_label.visible = false)


func open(roster_service: PrepRosterService, subtitle: String) -> void:
	_roster_service = roster_service
	_chapter_subtitle = subtitle
	_index = 0
	_scroll_row = 0
	visible = true
	refresh()


func close() -> void:
	visible = false


func refresh() -> void:
	if _roster_service == null:
		return
	var roster := _roster_service.get_roster()
	_index = clampi(_index, 0, maxi(roster.size() - 1, 0))
	var total_rows := maxi(1, ceili(float(roster.size()) / COLS))
	var cur_row := int(_index / COLS)
	_scroll_row = clampi(_scroll_row, maxi(0, cur_row - VISIBLE_ROWS + 1), cur_row)
	_scroll_row = clampi(_scroll_row, 0, maxi(0, total_rows - VISIBLE_ROWS))

	_chapter_label.text = _chapter_subtitle
	var deployed_count := _roster_service.get_deployed_units().size()
	var max_deploy := _roster_service.get_max_deploy()
	var remain := _roster_service.get_remaining_slots()
	_remain_label.text = "剩余 %d" % remain
	_count_label.text = "出击 %d/%d" % [deployed_count, max_deploy]

	for slot_idx in _slots.size():
		var roster_idx := (_scroll_row * COLS) + slot_idx
		var slot := _slots[slot_idx]
		var sprite: AnimatedSprite2D = slot["sprite"]
		var lbl: Label = slot["label"]
		if roster_idx >= roster.size():
			sprite.visible = false
			lbl.text = ""
			continue
		var u := roster[roster_idx]
		var is_dep := _roster_service.is_deployed(u)
		var is_foc := _roster_service.is_forced(u)
		PrepUIStyle.apply_unit_sprite(sprite, u, not is_dep, roster_idx == _index)
		lbl.text = u.unit_name
		var col := PrepUIStyle.COLOR_FORCED if is_foc else (PrepUIStyle.COLOR_TEXT if is_dep else PrepUIStyle.COLOR_BENCHED)
		PrepUIStyle.set_label_color(lbl, col)

	var local_idx := _index - _scroll_row * COLS
	var local_r := int(local_idx / COLS)
	var local_c := local_idx % COLS
	var cell_pos := GRID_POS + Vector2(local_c * CELL_W, local_r * CELL_H)
	_highlight.visible = not roster.is_empty()
	_highlight.position = cell_pos + Vector2(12, 4)
	_cursor.visible = not roster.is_empty()
	_cursor.position = cell_pos + Vector2(-13, 2)

	var max_scroll := maxi(1, total_rows - VISIBLE_ROWS)
	var thumb_h := clampf(86.0 * float(VISIBLE_ROWS) / float(total_rows), 16.0, 86.0)
	_scroll_thumb.size.y = thumb_h
	_scroll_thumb.position.y = 29.0 + (86.0 - thumb_h) * (float(_scroll_row) / float(max_scroll))

	_refresh_selected_preview(roster[_index] if not roster.is_empty() else null)


func _refresh_selected_preview(unit: Unit) -> void:
	if unit == null:
		_portrait.texture = null
		_name_label.text = ""
		_lv_label.text = ""
		_exp_label.text = ""
		for row in _bag_rows:
			row.set_item(null)
		return
	_portrait.texture = PrepUIStyle.get_unit_portrait(unit)
	_name_label.text = unit.unit_name
	var is_foc := _roster_service.is_forced(unit)
	PrepUIStyle.set_label_color(_name_label, PrepUIStyle.COLOR_FORCED if is_foc else PrepUIStyle.COLOR_TEXT)
	_lv_label.text = str(unit.lv)
	_exp_label.text = str(unit.exp)
	for i in _bag_rows.size():
		_bag_rows[i].set_item(unit.inventory[i] if i < unit.inventory.size() else null)


func handle_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo() or _roster_service == null:
		return
	var roster := _roster_service.get_roster()
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		close()
		closed.emit()
		return
	if event.is_action_pressed("start"):
		start_battle_requested.emit()
		return
	if roster.is_empty():
		return
	if event.is_action_pressed("ui_left"):
		_move_cursor(-1)
	elif event.is_action_pressed("ui_right"):
		_move_cursor(1)
	elif event.is_action_pressed("ui_up"):
		_move_cursor(-COLS)
	elif event.is_action_pressed("ui_down"):
		_move_cursor(COLS)
	elif event.is_action_pressed("yes"):
		var res := _roster_service.toggle_deploy(roster[_index])
		if res.ok:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			refresh()
		else:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_flash_feedback(str(res.reason))
	elif event.is_action_pressed("R"):
		inspect_requested.emit(roster[_index], roster)


func _move_cursor(delta: int) -> void:
	var roster := _roster_service.get_roster()
	if roster.is_empty():
		return
	var next := clampi(_index + delta, 0, roster.size() - 1)
	if next != _index:
		_index = next
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()


func _flash_feedback(msg: String) -> void:
	_feedback_label.text = msg
	_feedback_label.visible = true
	_feedback_timer.start(1.2)
