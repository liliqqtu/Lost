class_name LevelSystemUI
extends RefCounted

## 地图菜单、保存提示与返回标题或战败后的确认框。
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const ITEMSBOX_SCENE := preload("res://scene/ui/itemsbox.tscn")
const CURSOR_HAND_SCENE := preload("res://scene/ui/cursorhand.tscn")
const MAP_MENU_SCRIPT := preload("res://scripts/map_menu.gd")
const SHOP_SCENE := preload("res://scene/ui/shop.tscn")

var _level: Node2D
var _bm: BattleManager
var _canvas_layer: CanvasLayer
var _camera: Camera2D
var _cursor_node: Node2D

var map_menu: MapMenu = null
var _confirm_dialog: NinePatchRect = null
var _confirm_index: int = 1
var _confirm_cursor: Control = null
var _confirm_btn_yes: Label = null
var _confirm_btn_no: Label = null
var _defeat_dialog := false
var _shop: ShopPanel
var _shop_traded := false
const WEATHER_PANEL := preload("res://scripts/weather/weather_panel.gd")
var weather_panel: WEATHER_PANEL


func _init(level: Node2D, bm: BattleManager, canvas: CanvasLayer, cam: Camera2D, cursor: Node2D, _font: LabelSettings) -> void:
	_level = level
	_bm = bm
	_canvas_layer = canvas
	_camera = cam
	_cursor_node = cursor
	_setup_map_menu()
	_bm.interaction.shop_opener = _open_shop

func _open_shop(unit: Unit, store: Interactable) -> void:
	if _shop == null:
		_shop = SHOP_SCENE.instantiate()
		_shop.capture_input = false
		_canvas_layer.add_child(_shop)
		_shop.transaction_completed.connect(func(_kind, _item): _shop_traded = true)
		_shop.closed.connect(_on_shop_closed)
	_bm.commands.action_menu.close()
	_bm.state = BattleManager.State.SHOP
	_cursor_node.set_process(false)
	_shop_traded = false
	_shop.open_stock_ids(unit, store.stock_ids, store.shop_type)

func _on_shop_closed() -> void:
	if _shop_traded:
		_bm.end_action()
	else:
		_bm.commands.show_action_menu()


func _setup_map_menu() -> void:
	map_menu = MAP_MENU_SCRIPT.new()
	map_menu.show_objectives = _level.has_method("chapter_objectives")
	_canvas_layer.add_child(map_menu)
	_bm.map_menu_requested.connect(_on_map_menu_requested)
	_bm.save_requested.connect(save_game)
	_bm.return_to_title_requested.connect(prompt_return_to_title)
	map_menu.end_turn_selected.connect(_on_map_menu_end_turn)
	map_menu.save_selected.connect(save_game)
	map_menu.return_to_title_selected.connect(prompt_return_to_title)
	map_menu.objectives_selected.connect(_show_chapter_objectives)
	map_menu.closed.connect(_on_map_menu_closed)
	map_menu.weather_selected.connect(_open_weather)


## 在系统菜单内截获输入，调节过程中保持地图光标静止。
func _open_weather() -> void:
	if weather_panel == null:
		weather_panel = WEATHER_PANEL.new()
		_canvas_layer.add_child(weather_panel)
		weather_panel.finished.connect(_restore_menu_context)
	_cursor_node.set_process(false)
	weather_panel.open(_level.weather)


func _show_chapter_objectives() -> void:
	var lines: Array[String] = _level.chapter_objectives()
	await _bm.open_dialogue("", lines)
	_restore_menu_context()


func _on_map_menu_requested() -> void:
	if map_menu == null or map_menu.is_active():
		return
	_cursor_node.set_process(false)
	var screen_x: float = _cursor_node.global_position.x - _camera.get_screen_center_position().x + 120.0
	var menu_x: float = 12.0 if screen_x >= 120.0 else 150.0
	map_menu.open(Vector2(menu_x, 24.0))


func _on_map_menu_closed() -> void:
	_cursor_node.set_process(true)


func _on_map_menu_end_turn() -> void:
	_cursor_node.set_process(true)
	_bm.phases.end_player_phase()


func save_game() -> bool:
	var ok := SaveManager.save_level(_level)
	AudioManager.play_se(AudioCatalog.UI_SAVE_WRITE if ok else AudioCatalog.UI_SAVE_INVALID)
	_show_save_toast("进度已保存！" if ok else "保存失败")
	_restore_menu_context()
	return ok


func _restore_menu_context() -> void:
	if _bm.state == BattleManager.State.ACTION_MENU and is_instance_valid(_bm.selected_unit):
		_bm.commands.show_action_menu()
	else:
		_cursor_node.set_process(_bm.state == BattleManager.State.CURSOR)


func _show_save_toast(text: String) -> void:
	var toast: NinePatchRect = ITEMSBOX_SCENE.instantiate()
	UI.frame(toast)
	toast.size = Vector2(80, 26)
	toast.position = Vector2(80, 10)
	var lbl := Label.new()
	lbl.text = text
	UI.type_label(lbl, 10, UI.LIGHT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	toast.add_child(lbl)
	_canvas_layer.add_child(toast)

	toast.modulate.a = 0.0
	var tween := _level.create_tween()
	tween.tween_property(toast, "modulate:a", 1.0, 0.2)
	tween.tween_interval(0.8)
	tween.tween_property(toast, "modulate:a", 0.0, 0.3)
	tween.tween_callback(toast.queue_free)


func prompt_return_to_title() -> void:
	_defeat_dialog = false
	if _confirm_dialog == null:
		_build_confirm_dialog()
	_confirm_index = 1
	_confirm_dialog.visible = true
	_cursor_node.set_process(false)
	_update_confirm_cursor()

func prompt_defeat() -> void:
	prompt_return_to_title()
	_defeat_dialog = true
	_confirm_dialog.get_child(0).text = _bm.defeat_message if not _bm.defeat_message.is_empty() else "我方败北，重新挑战？"
	_confirm_btn_yes.text = "重试"
	_confirm_btn_no.text = "主菜单"

func _retry_battle() -> void:
	var data := SaveManager.load_from_slot(SaveManager.current_slot)
	var path: String = data.get("chapter_scene", "")
	if path == "" or not ResourceLoader.exists(path):
		path = _level.scene_file_path
		SaveManager.activate_game_data({})
	SceneTransition.change_scene(path, 0.35, 0.35)


func _build_confirm_dialog() -> void:
	_confirm_dialog = ITEMSBOX_SCENE.instantiate()
	_confirm_dialog.name = "ReturnToTitleDialog"
	UI.frame(_confirm_dialog, UI.PANEL, UI.BRASS)
	UI.place(_confirm_dialog, 24, 48, 192, 64)

	var lbl_prompt := Label.new()
	lbl_prompt.text = "返回开始界面？"
	UI.type_label(lbl_prompt, 10, UI.LIGHT)
	lbl_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(lbl_prompt, 8, 5, 176, 30)
	_confirm_dialog.add_child(lbl_prompt)

	var hbox := HBoxContainer.new()
	UI.place(hbox, 0, 39, 192, 16)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 24)
	_confirm_dialog.add_child(hbox)

	_confirm_btn_yes = Label.new()
	_confirm_btn_yes.text = "确定"
	UI.type_label(_confirm_btn_yes)
	hbox.add_child(_confirm_btn_yes)

	_confirm_btn_no = Label.new()
	_confirm_btn_no.text = "取消"
	UI.type_label(_confirm_btn_no)
	hbox.add_child(_confirm_btn_no)

	_confirm_cursor = CURSOR_HAND_SCENE.instantiate()
	_confirm_dialog.add_child(_confirm_cursor)

	_canvas_layer.add_child(_confirm_dialog)


const CONFIRM_CURSOR_X: Array[float] = [44.0, 88.0]
const CONFIRM_CURSOR_Y: float = 39.0


func _update_confirm_cursor() -> void:
	if _confirm_cursor == null:
		return
	var target := _confirm_btn_yes if _confirm_index == 0 else _confirm_btn_no
	var cursor_x: float = CONFIRM_CURSOR_X[_confirm_index]
	if target != null and target.position.x > 0:
		cursor_x = target.position.x - 20.0
	_confirm_btn_yes.label_settings.font_color = UI.LIGHT if _confirm_index == 0 else UI.PAPER
	_confirm_btn_no.label_settings.font_color = UI.LIGHT if _confirm_index == 1 else UI.PAPER
	_confirm_cursor.position = Vector2(cursor_x, CONFIRM_CURSOR_Y)


func handle_input(event: InputEvent) -> bool:
	if weather_panel != null and weather_panel.visible:
		weather_panel.handle_input(event)
		_level.get_viewport().set_input_as_handled()
		return true
	if _shop != null and _shop.visible:
		_shop.handle_input(event)
		_level.get_viewport().set_input_as_handled()
		return true
	if _confirm_dialog != null and _confirm_dialog.visible:
		_handle_confirm_dialog_input(event)
		return true
	if map_menu != null and map_menu.is_active():
		map_menu.handle_input(event)
		return true
	return false


func _handle_confirm_dialog_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return

	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		_confirm_index = 1 - _confirm_index
		_update_confirm_cursor()
		_level.get_viewport().set_input_as_handled()
	elif event.is_action_pressed("no") or event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.keycode == KEY_X):
		_confirm_dialog.visible = false
		if _defeat_dialog:
			SceneTransition.change_scene("res://scene/ui/title_screen.tscn", 0.35, 0.35)
		else:
			_restore_menu_context()
		_level.get_viewport().set_input_as_handled()
	elif event.is_action_pressed("yes") or event.is_action_pressed("start") or event.is_action_pressed("ui_accept") or (event is InputEventKey and (event.keycode == KEY_Z or event.keycode == KEY_ENTER)):
		_level.get_viewport().set_input_as_handled()
		if _confirm_index == 0:
			_confirm_dialog.visible = false
			if _defeat_dialog:
				_retry_battle()
			else:
				SceneTransition.change_scene("res://scene/ui/title_screen.tscn", 0.35, 0.35)
		else:
			_confirm_dialog.visible = false
			if _defeat_dialog:
				SceneTransition.change_scene("res://scene/ui/title_screen.tscn", 0.35, 0.35)
			else:
				_restore_menu_context()
