class_name PrepSupports
extends Control

## 战前准备 —— 支援关系浏览与已解锁对话回放界面（场景预布局于 prep_supports.tscn）。

signal closed
signal inspect_requested(unit: Unit, all_units: Array[Unit])
signal replay_dialogue_requested(lines: Array, portraits: Dictionary)

enum Mode { UNIT_GRID, PARTNER_LIST }

const COLS := 3
const VISIBLE_ROWS := 5
const CELL_W := 68.0
const CELL_H := 16.0
const GRID_ORIGIN := Vector2(10.0, 14.0)

var _roster_service: PrepRosterService
var _mode := Mode.UNIT_GRID
var _unit_index := 0
var _scroll_row := 0
var _partner_index := 0
var _rank_index := 0
var _unit_entries: Array[Dictionary] = []
var _grid_slots: Array[Dictionary] = []
var _partner_rows: Array[Dictionary] = []

@onready var _completion_lbl: Label = $CompletionBox/CompletionValue
@onready var _grid_panel: NinePatchRect = $GridPanel
@onready var _grid_highlight: TextureRect = $GridPanel/GridHighlight
@onready var _slots_container: Control = $GridPanel/Slots
@onready var _partner_panel: NinePatchRect = $PartnerPanel
@onready var _partner_title: Label = $PartnerPanel/PartnerTitle
@onready var _partner_empty: Label = $PartnerPanel/PartnerEmpty
@onready var _partner_rows_box: Control = $PartnerPanel/Rows
@onready var _prompt_label: Label = $PromptLabel
@onready var _toast_lbl: Label = $ToastLabel
@onready var _toast_timer: Timer = $ToastTimer
@onready var _cursor: Control = $Cursor


func _ready() -> void:
	visible = false
	_grid_slots = PrepUIStyle.collect_unit_slots(_slots_container)
	for row_node in _partner_rows_box.get_children():
		var icon := row_node.get_node_or_null("Icon") as TextureRect
		var pname := row_node.get_node_or_null("NameLabel") as Label
		var ranks: Array[Label] = []
		for rname in ["RankC", "RankB", "RankA"]:
			var rl := row_node.get_node_or_null(rname) as Label
			if rl != null:
				PrepUIStyle.ensure_unique_label_settings(rl)
				ranks.append(rl)
		if icon != null and pname != null:
			_partner_rows.append({"icon": icon, "name": pname, "ranks": ranks})
	_toast_timer.timeout.connect(func() -> void:
		_toast_lbl.visible = false
		_prompt_label.visible = true
	)


func open(roster_service: PrepRosterService) -> void:
	_roster_service = roster_service
	_mode = Mode.UNIT_GRID
	_unit_index = 0
	_scroll_row = 0
	_partner_index = 0
	_rank_index = 0
	visible = true
	refresh()


func close() -> void:
	visible = false


func refresh() -> void:
	if _roster_service == null:
		return
	var stats := PrepSupportService.get_completion_stats()
	_completion_lbl.text = "%d%%" % int(stats.percent)

	_grid_panel.visible = _mode == Mode.UNIT_GRID
	_partner_panel.visible = _mode == Mode.PARTNER_LIST

	var roster := _roster_service.get_roster()
	_unit_index = clampi(_unit_index, 0, maxi(roster.size() - 1, 0))
	if _mode == Mode.UNIT_GRID:
		_refresh_unit_grid(roster)
	else:
		_refresh_partner_list(roster[_unit_index] if not roster.is_empty() else null)


func _refresh_unit_grid(roster: Array[Unit]) -> void:
	var total_rows := maxi(1, ceili(float(roster.size()) / COLS))
	var cur_row := int(_unit_index / COLS)
	_scroll_row = clampi(_scroll_row, maxi(0, cur_row - VISIBLE_ROWS + 1), cur_row)
	_scroll_row = clampi(_scroll_row, 0, maxi(0, total_rows - VISIBLE_ROWS))

	for slot_idx in _grid_slots.size():
		var idx := _scroll_row * COLS + slot_idx
		var slot := _grid_slots[slot_idx]
		var sprite: AnimatedSprite2D = slot["sprite"]
		var lbl: Label = slot["label"]
		if idx >= roster.size():
			sprite.visible = false
			lbl.text = ""
			continue
		var u := roster[idx]
		var has_pairs := not PrepSupportService.get_unit_supports(u.unit_name).is_empty()
		PrepUIStyle.apply_unit_sprite(sprite, u, not has_pairs, idx == _unit_index)
		lbl.text = u.unit_name
		PrepUIStyle.set_label_color(lbl, PrepUIStyle.COLOR_TEXT if has_pairs else PrepUIStyle.COLOR_BENCHED)

	var local_idx := _unit_index - _scroll_row * COLS
	var cell_pos := GRID_ORIGIN + Vector2((local_idx % COLS) * CELL_W, int(local_idx / COLS) * CELL_H)
	_grid_highlight.visible = not roster.is_empty()
	_grid_highlight.position = cell_pos + Vector2(14, 4)
	_cursor.visible = not roster.is_empty()
	_cursor.position = _grid_panel.position + cell_pos + Vector2(-14, 1)
	_prompt_label.text = "请选择人物"


func _refresh_partner_list(unit: Unit) -> void:
	if unit == null:
		return
	_unit_entries = PrepSupportService.get_unit_supports(unit.unit_name)
	_partner_title.text = "%s 的支援关系" % unit.unit_name
	_partner_empty.visible = _unit_entries.is_empty()
	_partner_index = clampi(_partner_index, 0, maxi(_unit_entries.size() - 1, 0))
	_rank_index = clampi(_rank_index, 0, 2)

	for i in _partner_rows.size():
		var row := _partner_rows[i]
		var visible_row := i < _unit_entries.size()
		(row["icon"] as TextureRect).visible = visible_row
		(row["name"] as Label).visible = visible_row
		for rl: Label in row["ranks"]:
			rl.visible = visible_row
		if not visible_row:
			continue
		var entry := _unit_entries[i]
		var aff: Affinity = entry.get("affinity")
		(row["icon"] as TextureRect).texture = aff.icon if aff != null else null
		(row["name"] as Label).text = str(entry.partner)
		var lvl := int(entry.level)
		var ranks: Array = row["ranks"]
		for r in 3:
			var unlocked := (r + 1) <= lvl
			var selected := (i == _partner_index and r == _rank_index)
			var col := PrepUIStyle.COLOR_GOLD if selected and unlocked else (
				PrepUIStyle.COLOR_TEXT if unlocked else PrepUIStyle.COLOR_DIM
			)
			PrepUIStyle.set_label_color(ranks[r], col)

	_cursor.visible = not _unit_entries.is_empty()
	if _cursor.visible:
		_cursor.position = Vector2(124 + _rank_index * 26, 65 + _partner_index * 18)
	_prompt_label.text = "Z:播放已解锁对话  X:返回"


func handle_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo() or _roster_service == null:
		return
	var roster := _roster_service.get_roster()
	if _mode == Mode.UNIT_GRID:
		if event.is_action_pressed("no"):
			AudioManager.play_se(AudioCatalog.UI_CANCEL)
			close()
			closed.emit()
		elif roster.is_empty():
			return
		elif event.is_action_pressed("ui_left"):
			_move_unit(-1)
		elif event.is_action_pressed("ui_right"):
			_move_unit(1)
		elif event.is_action_pressed("ui_up"):
			_move_unit(-COLS)
		elif event.is_action_pressed("ui_down"):
			_move_unit(COLS)
		elif event.is_action_pressed("R"):
			inspect_requested.emit(roster[_unit_index], roster)
		elif event.is_action_pressed("yes"):
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_partner_index = 0
			_rank_index = 0
			_mode = Mode.PARTNER_LIST
			refresh()
		return

	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_mode = Mode.UNIT_GRID
		refresh()
	elif _unit_entries.is_empty():
		return
	elif event.is_action_pressed("ui_up"):
		_partner_index = posmod(_partner_index - 1, _unit_entries.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_down"):
		_partner_index = posmod(_partner_index + 1, _unit_entries.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_left"):
		_rank_index = posmod(_rank_index - 1, 3)
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_right"):
		_rank_index = posmod(_rank_index + 1, 3)
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("yes"):
		var u := roster[_unit_index]
		var entry := _unit_entries[_partner_index]
		var rank := _rank_index + 1
		var res := PrepSupportService.build_replay_dialogue(u.unit_name, str(entry.partner), rank)
		if res.ok:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			replay_dialogue_requested.emit(res.lines, res.portraits)
		else:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_flash_toast("该支援等级尚未解锁")


func _move_unit(delta: int) -> void:
	var roster := _roster_service.get_roster()
	if roster.is_empty():
		return
	var next := clampi(_unit_index + delta, 0, roster.size() - 1)
	if next != _unit_index:
		_unit_index = next
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()


func _flash_toast(msg: String) -> void:
	_prompt_label.visible = false
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	_toast_timer.start(1.2)
