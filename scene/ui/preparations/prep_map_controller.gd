class_name PrepMapController
extends Control

## 战前准备 —— 进入地图分支控制器（场景预布局于 prep_map_controller.tscn，固定 3 项：查看地图 / 交换位置 / 记录）。

signal back_to_prep_requested
signal save_requested
signal inspect_requested(unit: Unit, all_units: Array[Unit])
signal start_battle_requested

enum Mode { MENU, BROWSE, SWAP_PICK, SWAP_TARGET }

const MENU_ITEMS := ["查看地图", "交换位置", "记录"]

var _level: Level
var _roster_service: PrepRosterService
var _mode := Mode.MENU
var _menu_index := 0
var _swap_origin := Unit.OFF_MAP_CELL
var _menu_labels: Array[Label] = []

@onready var _menu_panel: NinePatchRect = $MenuPanel
@onready var _menu_highlight: TextureRect = $MenuPanel/MenuHighlight
@onready var _items_box: Control = $MenuPanel/Items
@onready var _menu_cursor: Control = $MenuPanel/MenuCursor
@onready var _swap_marker: ColorRect = $SwapMarker
@onready var _hint_bar: ColorRect = $HintBar
@onready var _hint_label: Label = $HintBar/HintLabel


func _ready() -> void:
	visible = false
	for child in _items_box.get_children():
		var lbl := child as Label
		if lbl != null:
			PrepUIStyle.ensure_unique_label_settings(lbl)
			_menu_labels.append(lbl)


func open(level: Level, roster_service: PrepRosterService) -> void:
	_level = level
	_roster_service = roster_service
	_menu_index = 0
	_swap_origin = Unit.OFF_MAP_CELL
	visible = true
	_enter_menu()


func close() -> void:
	_clear_highlights()
	_set_map_cursor_active(false)
	if _level != null and _level.battle_manager != null:
		_level.battle_manager.cutscene_focus = null
	_swap_marker.visible = false
	visible = false


func _enter_menu() -> void:
	_mode = Mode.MENU
	_clear_highlights()
	_set_map_cursor_active(false)
	_swap_origin = Unit.OFF_MAP_CELL
	_swap_marker.visible = false
	_menu_panel.visible = true
	_hint_bar.visible = true
	_refresh()


func _enter_browse() -> void:
	_mode = Mode.BROWSE
	_clear_highlights()
	_swap_marker.visible = false
	_menu_panel.visible = false
	_hint_bar.visible = false
	_focus_first_deployed()
	_set_map_cursor_active(true)


func _enter_swap_pick() -> void:
	_mode = Mode.SWAP_PICK
	_swap_origin = Unit.OFF_MAP_CELL
	_swap_marker.visible = false
	_menu_panel.visible = false
	_hint_bar.visible = true
	_focus_first_deployed()
	_draw_deploy_cells()
	_set_map_cursor_active(true)
	_refresh()


func _focus_first_deployed() -> void:
	if _level == null or _roster_service == null:
		return
	var deployed := _roster_service.get_deployed_units()
	if not deployed.is_empty() and _level.cursor_node != null:
		var target := deployed[0]
		_level.cursor_node.set_cell(target.cell)
	if _level.battle_manager != null:
		_level.battle_manager.cutscene_focus = _level.cursor_node


func _set_map_cursor_active(active: bool) -> void:
	if _level != null and _level.cursor_node != null:
		_level.cursor_node.visible = active or _mode == Mode.MENU
		_level.cursor_node.set_process(active)


func _clear_highlights() -> void:
	if _level != null and _level.battle_manager != null:
		_level.battle_manager.range_inspect.clear_display()
		_level.battle_manager.range_drawer.clear_all(_level.battle_manager.high_light_layer)


func _draw_deploy_cells() -> void:
	if _level == null or _level.battle_manager == null or _roster_service == null:
		return
	var bm := _level.battle_manager
	bm.range_drawer.clear_all(bm.high_light_layer)
	for cell in _roster_service.get_deploy_cells():
		bm.high_light_layer.set_cell(cell, RangeDrawer.SOURCE_ID, RangeDrawer.MOVE_TILE)


func _draw_swap_targets(origin: Vector2i) -> void:
	if _level == null or _level.battle_manager == null or _roster_service == null:
		return
	var bm := _level.battle_manager
	bm.range_drawer.clear_all(bm.high_light_layer)
	for cell in _roster_service.get_deploy_cells():
		var tile := RangeDrawer.PATH_TILE if _roster_service.can_swap_cells(origin, cell) else RangeDrawer.MOVE_TILE
		bm.high_light_layer.set_cell(cell, RangeDrawer.SOURCE_ID, tile)


func _process(_delta: float) -> void:
	if not visible or _mode != Mode.SWAP_TARGET or _level == null or _level.camera == null:
		_swap_marker.visible = false
		return
	var cam_center := _level.camera.get_screen_center_position()
	var top_left := Vector2(_swap_origin) * Global.TILE_SIZE - cam_center + Vector2(120, 80)
	_swap_marker.position = top_left
	_swap_marker.visible = true


func _refresh() -> void:
	for i in _menu_labels.size():
		PrepUIStyle.set_label_color(_menu_labels[i], PrepUIStyle.COLOR_GOLD if i == _menu_index else PrepUIStyle.COLOR_TEXT)
	_menu_highlight.position = Vector2(14, 11 + _menu_index * 14)
	_menu_cursor.position = Vector2(0, 9 + _menu_index * 14)
	if _mode == Mode.MENU:
		_hint_bar.position = Vector2(0, 143)
		_hint_bar.size = Vector2(240, 17)
		_hint_label.text = "START:战斗开始  X:返回准备画面  R:说明"
	elif _mode == Mode.SWAP_PICK:
		_hint_bar.position = Vector2(0, 0)
		_hint_bar.size = Vector2(240, 16)
		_hint_label.text = "选择要调整站位的人物 (X返回)"
	elif _mode == Mode.SWAP_TARGET:
		_hint_bar.position = Vector2(0, 0)
		_hint_bar.size = Vector2(240, 16)
		_hint_label.text = "选择目标高亮出击格交换 (X取消)"


func handle_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("start"):
		start_battle_requested.emit()
		return
	match _mode:
		Mode.MENU:
			_handle_menu_input(event)
		Mode.BROWSE:
			_handle_browse_input(event)
		Mode.SWAP_PICK, Mode.SWAP_TARGET:
			_handle_swap_input(event)


func _handle_menu_input(event: InputEvent) -> void:
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		close()
		back_to_prep_requested.emit()
	elif event.is_action_pressed("ui_up"):
		_menu_index = posmod(_menu_index - 1, MENU_ITEMS.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh()
	elif event.is_action_pressed("ui_down"):
		_menu_index = posmod(_menu_index + 1, MENU_ITEMS.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh()
	elif event.is_action_pressed("yes"):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		match _menu_index:
			0:
				_enter_browse()
			1:
				_enter_swap_pick()
			2:
				save_requested.emit()


func _handle_browse_input(event: InputEvent) -> void:
	if _level == null or _level.battle_manager == null or _level.cursor_node == null:
		return
	var bm := _level.battle_manager
	if event.is_action_pressed("R"):
		var u := bm.get_unit_at(_level.cursor_node.cell)
		if u != null and (bm.fog == null or bm.fog.is_unit_visible(u)):
			inspect_requested.emit(u, bm.units)
		return
	if event.is_action_pressed("yes"):
		var enemy := bm.get_unit_at(_level.cursor_node.cell)
		if enemy != null and enemy.team == 1 and enemy.carried_by == null and (bm.fog == null or bm.fog.is_unit_visible(enemy)):
			bm.range_inspect.toggle_single(enemy)
		return
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		if bm.range_inspect._inspect_enemy != null or bm.range_inspect._all_range_shown:
			bm.range_inspect.clear_display()
		else:
			_enter_menu()


func _handle_swap_input(event: InputEvent) -> void:
	if _level == null or _level.battle_manager == null or _level.cursor_node == null or _roster_service == null:
		return
	var bm := _level.battle_manager
	var cell: Vector2i = _level.cursor_node.cell
	if event.is_action_pressed("R"):
		var u := bm.get_unit_at(cell)
		if u != null and (bm.fog == null or bm.fog.is_unit_visible(u)):
			inspect_requested.emit(u, bm.units)
		return
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		if _mode == Mode.SWAP_TARGET:
			_mode = Mode.SWAP_PICK
			_swap_origin = Unit.OFF_MAP_CELL
			_draw_deploy_cells()
			_refresh()
		else:
			_enter_menu()
		return
	if event.is_action_pressed("yes"):
		if _mode == Mode.SWAP_PICK:
			var u := bm.get_unit_at(cell)
			if u != null and u.team == 0 and _roster_service.is_deployed(u):
				AudioManager.play_se(AudioCatalog.UI_CONFIRM)
				_swap_origin = cell
				_mode = Mode.SWAP_TARGET
				_draw_swap_targets(_swap_origin)
				_refresh()
			else:
				AudioManager.play_se(AudioCatalog.UI_INVALID)
		else:
			if _roster_service.swap_positions(_swap_origin, cell):
				AudioManager.play_se(AudioCatalog.UI_CONFIRM)
				_mode = Mode.SWAP_PICK
				_swap_origin = Unit.OFF_MAP_CELL
				_draw_deploy_cells()
				_refresh()
			else:
				AudioManager.play_se(AudioCatalog.UI_INVALID)
