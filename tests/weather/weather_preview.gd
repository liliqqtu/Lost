extends "res://scene/level/level_1/level_1.gd"

## F6 运行此场景。保留第一章的真实阵容、地形面板和镜头，预览期间不推进战役。
const NAMES := ["原图", "日光", "月夜", "阵雨", "山雾", "落雪", "雨雾", "动态"]
@export_enum("原图", "日光", "月夜", "阵雨", "山雾", "落雪", "雨雾", "动态") var preset := 6
var intensity := 1.5
var _previous := 6
var _badge := Label.new()
var _guide := Label.new()
var _hide_after := 0.0

## 跳过标题、开场对白和回合横幅，使用场景中的马车定位初始视野。
func _start_level_flow() -> void:
	var convoy := units_node.get_node("ConvoyA") as Unit
	var cell := convoy.cell + Vector2i(3, -2)
	cursor_node.set_cell(cell)
	camera.position = convoy.position + Vector2(-8, 16)
	camera.target_position = cursor_node.position
	weather.cycle_speed = 4.0
	_setup_hud()
	_select(preset, true)
	if "--weather-capture" in OS.get_cmdline_user_args():
		_capture.call_deferred()


## 两条提示都在几秒后自动收起，以免长时间遮挡地图。
func _setup_hud() -> void:
	for label in [_badge, _guide]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#101e32e3")
		style.border_color = Color("#e9c887")
		style.border_width_left = 1
		style.set_content_margin_all(2)
		style.content_margin_left = 4
		style.content_margin_right = 4
		label.add_theme_stylebox_override("normal", style)
		label.add_theme_font_size_override("font_size", 8)
		label.add_theme_color_override("font_color", Color("#fff4d3"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$CanvasLayer.add_child(label)
	_badge.position = Vector2(4, 4)
	_guide.text = "0 原图   1 日光   2 夜   3 雨   4 雾   5 雪   6 雨雾  7 动态"
	_guide.position = Vector2(4, 21)


## 调节后临时显示当前预设、强度和时间状态。
func _select(index: int, settled := false) -> void:
	weather.select(index, settled)
	_show_hint(index)


## 只更新提示，关闭设置时不重置已恢复的地表与循环进度。
func _show_hint(index: int) -> void:
	preset = index
	if preset != 0:
		_previous = preset
	intensity = weather.settings.levels[preset] * 0.01 if preset < 7 else 1.0
	_badge.text = NAMES[preset]
	if preset in range(1, 7):
		_badge.text += "   %d%%" % roundi(intensity * 100)
	if weather.paused:
		_badge.text += "  暂停"
	_badge.reset_size()
	_hide_after = 3.5
	_badge.show()
	_guide.show()


## 保留关卡镜头追踪，不改变天气的世界坐标。
func _process(delta: float) -> void:
	super(delta)
	if _hide_after > 0:
		_hide_after -= delta
		if _hide_after <= 0:
			_badge.hide()
			_guide.hide()


## 方向键由原光标处理。屏蔽战斗和存档指令，避免预览影响正式流程。
func _unhandled_input(event: InputEvent) -> void:
	if system_ui.weather_panel != null and system_ui.weather_panel.visible:
		system_ui.handle_input(event)
		if not system_ui.weather_panel.visible:
			_show_hint(weather.mode)
		return
	if event.is_action_pressed("start") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER):
		$CanvasLayer.show()
		cursor_node.show()
		_badge.hide()
		_guide.hide()
		system_ui._open_weather()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.keycode
	if key >= KEY_0 and key <= KEY_7:
		_select(key - KEY_0)
	elif key == KEY_SPACE:
		_select(_previous if preset == 0 else 0)
	elif key == KEY_P:
		weather.paused = not weather.paused
		_select(preset)
	elif key == KEY_H:
		$CanvasLayer.visible = not $CanvasLayer.visible
		cursor_node.visible = $CanvasLayer.visible
		_select(preset)
	elif key in [KEY_MINUS, KEY_EQUAL, KEY_PLUS, KEY_KP_SUBTRACT, KEY_KP_ADD]:
		if preset not in range(1, 7):
			return
		var step := -5 if key in [KEY_MINUS, KEY_KP_SUBTRACT] else 5
		weather.settings.levels[preset] = clampi(weather.settings.levels[preset] + step, 0, 150)
		_select(preset)


## 显式传入 --weather-capture 时输出同机位实机画面，供改动前后对照。
func _capture() -> void:
	var directory := "res://tests/.runtime_saves/weather"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	weather.paused = true
	for actor in battle_manager.units:
		actor.get_node("MapSprite2D").pause()
	var sheet := Image.create_empty(968, 976, false, Image.FORMAT_RGB8)
	sheet.fill(Color("#101826"))
	for i in 7:
		_select(i, true)
		_badge.hide()
		_guide.hide()
		for frame in 5:
			await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		if picture == null or picture.save_png(directory.path_join("%d.png" % i)) != OK:
			push_error("天气截图失败")
			get_tree().quit(1)
			return
		print("WEATHER ", i, " ", NAMES[i], " ", picture.get_size())
		if i > 0:
			picture.resize(480, 320, Image.INTERPOLATE_NEAREST)
			picture.convert(Image.FORMAT_RGB8)
			var slot := Vector2i((i - 1) % 2, (i - 1) >> 1)
			sheet.blit_rect(picture, Rect2i(0, 0, 480, 320), slot * Vector2i(488, 328))
	get_tree().quit(sheet.save_png(directory.path_join("overview.png")))
