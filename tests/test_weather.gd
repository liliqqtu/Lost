extends "res://tests/test_case.gd"

## 使用隔离配置检查正式关卡的菜单、天气渐变、场景读档和动态遮罩。
const SETTINGS := preload("res://scripts/weather/weather_settings.gd")
const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET := preload("res://tests/test_campaign_save.gd").QuietChapter
const PATH := "res://tests/.runtime_saves/weather/check.cfg"
var failures := 0


## 输出失败上下文供测试套件定位。
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS: ", message)


## 通过输入路由测试，不直接改菜单选择。
func press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	event.pressed = false
	get_viewport().push_input(event)


## 从地图菜单进入倒数第二项天气设置。
func open_panel() -> void:
	press(&"start")
	press(&"ui_up")
	press(&"ui_up")
	press(&"yes")


## 使用实际第一章，保留启动流程以外的关卡逻辑。
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PATH.get_base_dir()))
	var level := preload("res://scene/level/level_1/level_1.tscn").instantiate() as Level
	check(level.chapter_weather == 1, "第一章默认日光")
	level.set_script(QUIET)
	level.chapter_weather = 1
	add_child(level)
	var weather := level.weather
	weather.settings = SETTINGS.new()
	weather.settings_path = PATH
	weather.select(-1, true)
	check(weather.settings.levels == [0, 85, 100, 150, 120, 150, 150], "六种天气强度")
	await get_tree().process_frame
	open_panel()
	var panel := level.system_ui.weather_panel
	check(is_instance_valid(panel) and panel.visible and not level.cursor_node.is_processing(), "地图菜单打开天气设置并冻结光标")
	if not is_instance_valid(panel):
		quit(1)
		return
	press(&"ui_down")
	press(&"ui_right")
	press(&"no")
	check(weather.settings.levels[1] == 85 and level.cursor_node.is_processing(), "取消试调恢复强度及光标")
	open_panel()
	press(&"ui_left")
	press(&"ui_down")
	press(&"ui_left")
	press(&"yes")
	var loaded := SETTINGS.new()
	loaded.read(PATH)
	check(loaded.mode == 7 and loaded.levels[1] == 80 and loaded.levels[4] == 120, "模式和独立强度可读回")
	weather._process(30.0)
	check(is_equal_approx(weather.phase, 0.25), "动态昼夜四分之一周期")
	level.set_weather(5)
	check(weather.mode == 7, "偏好优先于剧情天气")
	weather.settings = SETTINGS.new()
	weather.select(-1, true)
	level.set_weather(3, 4.0)
	weather._process(2.0)
	var sky: Vector4 = weather._ground.get_shader_parameter("sky")
	var front: Vector2 = weather._ground.get_shader_parameter("front")
	check(sky.z > 0 and front.x > 0, "剧情雨雪渐变同时保留两个天气权重")
	weather._process(12.0)
	check(weather.snow_cover == 0 and weather.wetness > 0.9, "融雪与降雨形成积水")
	level.set_weather(1, 0.0)
	weather._process(5.0)
	check(weather.wetness > 0.1 and weather.wetness < 0.9, "雨停后逐渐蒸发")
	var record := SNAPSHOT.capture(level)
	var before := weather.wetness
	weather.select(0, true)
	check(not weather.visible and level.tile_map.material == null, "关闭恢复原图")
	weather.restore(record.weather)
	check(weather.mode == 1 and is_equal_approx(weather.wetness, before), "恢复地面积水和剧情模式")
	var cart: Unit = level.get_node("Units/ConvoyA")
	var point := cart.position + Vector2(2, 10) - weather.position
	cart.position += Vector2(7, 0)
	weather._process(0.1)
	check(not weather._mask.lamps.has(point) and weather._mask.lamps.has(point + Vector2(7, 0)), "灯光跟随车队移动")
	cart.hide()
	weather._process(0.1)
	check(not weather._mask.lamps.has(point + Vector2(7, 0)), "隐藏单位不留下灯光")
	quit(1 if failures else 0)
