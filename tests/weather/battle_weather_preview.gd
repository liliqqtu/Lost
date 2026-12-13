extends Node

## 独立战斗天气试验场（F6 直接运行）：复用真实战斗动画场景、真实单位动作与共享天气设置，不推进战役存档。

const SETTINGS := preload("res://scripts/weather/weather_settings.gd")
const WEATHER_STATE := preload("res://scripts/weather/weather_state.gd")
const WEATHER_PANEL := preload("res://scripts/weather/weather_panel.gd")
const GARR_FRAMES := preload("res://data/battle_animation_tres/Garr_frames.tres")
const MERC_FRAMES := preload("res://data/battle_animation_tres/Mercenary_M_frames.tres")
const ISAR_FRAMES := preload("res://data/battle_animation_tres/Isar.tres")
const PRIEST_FRAMES := preload("res://data/battle_animation_tres/Priest_M_frames.tres")
const IRON_AXE := preload("res://data/items/fe8/iron_axe.tres")
const HAND_AXE := preload("res://data/items/fe8/hand_axe.tres")
const IRON_SWORD := preload("res://data/items/fe8/iron_sword.tres")
const FIRE := preload("res://data/items/weapon_fire.tres")
const PHYSIC := preload("res://data/items/fe8/physic.tres")

const NAMES := ["原图", "日光", "月夜", "阵雨", "山雾", "落雪", "雨雾", "动态"]
const TERRAINS := ["平原", "森林", "山地", "河流", "桥梁", "室内"]
const ACTIONS := ["近战普攻", "近战必杀", "闪避受击", "远程投斧", "火炎魔法", "治愈法杖"]

@export_enum("原图", "日光", "月夜", "阵雨", "山雾", "落雪", "雨雾", "动态") var preset := 6
@export_enum("平原", "森林", "山地", "河流", "桥梁", "室内") var terrain_index := 0
@export_enum("近战普攻", "近战必杀", "闪避受击", "远程投斧", "火炎魔法", "治愈法杖") var action_index := 0

var weather_state := WEATHER_STATE.new()
var weather_panel: WEATHER_PANEL

var _garr: Unit
var _garr_ranged: Unit
var _mercenary: Unit
var _mercenary_ranged: Unit
var _isar: Unit
var _priest: Unit
var _heal_target: Unit

var _previous := 6
var _busy := false
var _hud := Control.new()
var _badge := Label.new()
var _guide := Label.new()
var _hide_after := 0.0
var _capture_mode := false

@onready var _canvas: CanvasLayer = $CanvasLayer
@onready var _battle: Node2D = $CanvasLayer/BattleAnimation


## 构建真实战斗角色、绑定共享天气状态并打开战斗预览舞台。
func _ready() -> void:
	_capture_mode = "--battle-weather-capture" in OS.get_cmdline_user_args() or "--battle-weather-video" in OS.get_cmdline_user_args()
	_garr = _make_unit("加尔", 0, Vector2i(3, 3), GARR_FRAMES, IRON_AXE)
	_garr_ranged = _make_unit("加尔", 0, Vector2i(3, 3), GARR_FRAMES, HAND_AXE)
	_mercenary = _make_unit("佣兵", 1, Vector2i(4, 3), MERC_FRAMES, IRON_SWORD)
	_mercenary_ranged = _make_unit("佣兵", 1, Vector2i(5, 3), MERC_FRAMES, IRON_SWORD)
	_isar = _make_unit("伊萨尔", 0, Vector2i(3, 3), ISAR_FRAMES, FIRE)
	_priest = _make_unit("神官", 0, Vector2i(3, 3), PRIEST_FRAMES, PHYSIC)
	_heal_target = _make_unit("佣兵", 0, Vector2i(5, 3), MERC_FRAMES, IRON_SWORD)
	_heal_target.hp = 16

	if _capture_mode:
		var isolated := "res://tests/.runtime_saves/battle_weather/preview.cfg"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(isolated.get_base_dir()))
		weather_state.settings_path = isolated
		weather_state.settings = SETTINGS.new()
		weather_state.chapter_mode = preset
		weather_state.select(preset, true)
	else:
		weather_state.setup(preset)
	weather_state.cycle_speed = 4.0
	_battle.set_weather_source(weather_state)

	_setup_hud()
	_setup_weather_panel()
	await _open_stage()
	_select(preset, true)
	if "--battle-weather-video" in OS.get_cmdline_user_args():
		_capture_video.call_deferred()
	elif _capture_mode:
		_capture.call_deferred()


## 构造独立的测试用战斗单位并复制武器实例。
func _make_unit(unit_name: String, team: int, cell: Vector2i, frames: SpriteFrames, weapon_res: Weapon) -> Unit:
	var unit := Unit.new()
	unit.unit_name = unit_name
	unit.team = team
	unit.cell = cell
	unit.battle_frames = frames
	unit.max_hp = 30
	unit.hp = 30
	add_child(unit)
	var weapon := weapon_res.duplicate() as Weapon
	unit.add_item(weapon)
	unit.equip_item(weapon)
	return unit


## 创建风格与地图天气试验场一致的左上角提示标签。
func _setup_hud() -> void:
	_hud.name = "DebugHUD"
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_hud)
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
		_hud.add_child(label)
	_badge.position = Vector2(4, 30)
	_guide.text = "0原 1日 2夜 3雨 4雾 5雪 6雨雾 7动 | Z演 Tab地形 ←→动作 Enter设 P停 H隐"
	_guide.position = Vector2(4, 46)


## 挂载正式游戏共用的天气设置面板，保证测试场与正式设置入口一致。
func _setup_weather_panel() -> void:
	weather_panel = WEATHER_PANEL.new()
	weather_panel.name = "WeatherPanel"
	_canvas.add_child(weather_panel)
	weather_panel.finished.connect(_on_panel_closed)


## 天气面板关闭后同步刷新试验场提示角标。
func _on_panel_closed() -> void:
	_show_hint(weather_state.mode)


## 按当前选定地形和演出类型打开真实战斗舞台（不播放额外等待）。
func _open_stage(reset_hp := true) -> void:
	var pair := _current_pair()
	if reset_hp:
		pair[0].hp = pair[0].max_hp
		pair[1].hp = 16 if action_index == 5 else pair[1].max_hp
	var terrain: String = TERRAINS[terrain_index]
	var forecast := [{"attacker": pair[0], "hit": 100, "damage": 8, "crit": 0}]
	await _battle.play(pair[0], pair[1], forecast, terrain, terrain)
	_battle.weather_controller.sync_now()


## 返回当前动作模式对应的攻守双方单位。
func _current_pair() -> Array[Unit]:
	match action_index:
		3:
			return [_garr_ranged, _mercenary_ranged]
		4:
			return [_isar, _mercenary]
		5:
			return [_priest, _heal_target]
		_:
			return [_garr, _mercenary]


## 切换天气预设并显示提示信息。
func _select(index: int, settled := false) -> void:
	weather_state.select(index, settled)
	_battle.weather_controller.sync_now()
	_show_hint(index)


## 更新左上角角标（天气、强度、暂停状态、当前地形与动作模式）。
func _show_hint(index: int) -> void:
	preset = index
	if preset != 0:
		_previous = preset
	var lvl: float = float(weather_state.settings.levels[preset]) if preset in range(1, 7) else 100.0
	_badge.text = "%s" % NAMES[preset]
	if preset in range(1, 7):
		_badge.text += " %d%%" % roundi(lvl)
	_badge.text += " | %s | %s" % [TERRAINS[terrain_index], ACTIONS[action_index]]
	if weather_state.paused:
		_badge.text += " 暂停"
	_badge.reset_size()
	_hide_after = 4.0
	_badge.show()
	_guide.show()


## 推进共享天气状态并处理调试角标自动隐藏。
func _process(delta: float) -> void:
	weather_state.advance(delta)
	if _hide_after > 0.0:
		_hide_after -= delta
		if _hide_after <= 0.0 and not _capture_mode:
			_badge.hide()
			_guide.hide()


## 响应所有预览快捷键；打开设置面板期间将全部输入转发给面板。
func _unhandled_input(event: InputEvent) -> void:
	if weather_panel != null and weather_panel.visible:
		weather_panel.handle_input(event)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("start") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		_hud.show()
		_badge.hide()
		_guide.hide()
		weather_panel.open(weather_state)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.keycode
	if key >= KEY_0 and key <= KEY_7:
		_select(key - KEY_0, key != KEY_7)
	elif key == KEY_SPACE:
		_select(_previous if preset == 0 else 0)
	elif key == KEY_P:
		weather_state.paused = not weather_state.paused
		_show_hint(preset)
	elif key == KEY_H:
		_hud.visible = not _hud.visible
		if _hud.visible:
			_show_hint(preset)
	elif key in [KEY_MINUS, KEY_EQUAL, KEY_PLUS, KEY_KP_SUBTRACT, KEY_KP_ADD]:
		if preset not in range(1, 7):
			return
		var step := -5 if key in [KEY_MINUS, KEY_KP_SUBTRACT] else 5
		weather_state.settings.levels[preset] = clampi(weather_state.settings.levels[preset] + step, 0, 150)
		_select(preset)
	elif key == KEY_TAB:
		if not _busy:
			terrain_index = wrapi(terrain_index + 1, 0, TERRAINS.size())
			_busy = true
			await _open_stage(false)
			_busy = false
			_show_hint(preset)
	elif key in [KEY_LEFT, KEY_RIGHT]:
		if not _busy:
			var step := 1 if key == KEY_RIGHT else -1
			action_index = wrapi(action_index + step, 0, ACTIONS.size())
			_busy = true
			await _open_stage(true)
			_busy = false
			_show_hint(preset)
	elif key == KEY_Z:
		_play_action()


## 播放当前选定的物理、远程、闪避、魔法或法杖演出以便检查动作期间的天气效果。
func _play_action() -> void:
	if _busy:
		return
	_busy = true
	await _open_stage(true)
	var pair := _current_pair()
	match action_index:
		0:
			await _battle.play_strike(pair[0], true, false, 8)
		1:
			await _battle.play_strike(pair[0], true, true, 24)
		2:
			await _battle.play_strike(pair[0], false, false, 0)
		3:
			await _battle.play_strike(pair[0], true, false, 8)
			await _battle.projectile_fx.return_to_opening(_battle)
			_battle.projectile_fx.reset(_battle)
			await _open_stage(true)
		4:
			await _battle.play_strike(pair[0], true, false, 10)
		5:
			await _battle.play_staff_heal(_priest, _heal_target, _priest.current_weapon, 12,
				TERRAINS[terrain_index], TERRAINS[terrain_index])
	_busy = false


## 传入 --battle-weather-capture 时自动生成同场景对照截图与环境/昼夜/实战特写截图。
func _capture() -> void:
	var directory := "res://tests/.runtime_saves/battle_weather"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	weather_state.paused = true
	_hud.hide()

	# 1. 六种固定天气与原图同场景对比。
	var sheet := Image.create_empty(968, 976, false, Image.FORMAT_RGB8)
	sheet.fill(Color("#101826"))
	for i in 7:
		terrain_index = 0
		action_index = 0
		await _open_stage(true)
		_select(i, true)
		_hud.hide()
		_pause_actors()
		for _f in 4:
			await RenderingServer.frame_post_draw
		var pic := await _grab_and_save(directory.path_join("%d.png" % i))
		if i > 0 and pic != null:
			pic.resize(480, 320, Image.INTERPOLATE_NEAREST)
			pic.convert(Image.FORMAT_RGB8)
			var slot := Vector2i((i - 1) % 2, (i - 1) >> 1)
			sheet.blit_rect(pic, Rect2i(0, 0, 480, 320), slot * Vector2i(488, 328))
	sheet.save_png(directory.path_join("overview.png"))

	# 2. 动态昼夜循环四时段（清晨、正午、黄昏、深夜）。
	var cycle_sheet := Image.create_empty(968, 648, false, Image.FORMAT_RGB8)
	cycle_sheet.fill(Color("#101826"))
	var phases := [["dawn", 0.0], ["noon", 0.25], ["dusk", 0.50], ["night", 0.75]]
	for idx in phases.size():
		weather_state.select(7, false)
		weather_state.phase = phases[idx][1]
		weather_state.wetness = 0.0
		weather_state.snow_cover = 0.0
		_battle.weather_controller.sync_now()
		for _f in 4:
			await RenderingServer.frame_post_draw
		var pic := await _grab_and_save(directory.path_join("cycle_%s.png" % phases[idx][0]))
		if pic != null:
			pic.resize(480, 320, Image.INTERPOLATE_NEAREST)
			pic.convert(Image.FORMAT_RGB8)
			var slot := Vector2i(idx % 2, idx >> 1)
			cycle_sheet.blit_rect(pic, Rect2i(0, 0, 480, 320), slot * Vector2i(488, 328))
	cycle_sheet.save_png(directory.path_join("cycle_overview.png"))

	# 3. 环境适配（森林日光光束与落叶、山地山雾、河流阵雨涟漪、室内抑雨）。
	var env_sheet := Image.create_empty(968, 648, false, Image.FORMAT_RGB8)
	env_sheet.fill(Color("#101826"))
	var envs := [[1, 1, "forest"], [2, 4, "mountain"], [3, 3, "river"], [5, 3, "indoor"]]
	for idx in envs.size():
		terrain_index = envs[idx][0]
		await _open_stage(true)
		_select(envs[idx][1], true)
		_hud.hide()
		_pause_actors()
		for _f in 4:
			await RenderingServer.frame_post_draw
		var pic := await _grab_and_save(directory.path_join("env_%s.png" % envs[idx][2]))
		if pic != null:
			pic.resize(480, 320, Image.INTERPOLATE_NEAREST)
			pic.convert(Image.FORMAT_RGB8)
			var slot := Vector2i(idx % 2, idx >> 1)
			env_sheet.blit_rect(pic, Rect2i(0, 0, 480, 320), slot * Vector2i(488, 328))
	env_sheet.save_png(directory.path_join("env_overview.png"))

	# 4. 夜间火炎施法演出抓拍（确认月夜下火焰清晰突出、UI 保持原色）。
	terrain_index = 0
	action_index = 4
	await _open_stage(true)
	_select(2, true)
	_hud.hide()
	weather_state.paused = false
	var spell_done := [false]
	var run_spell := func():
		await _battle.play_strike(_isar, true, false, 10)
		spell_done[0] = true
	run_spell.call()
	var waited := 0
	while not spell_done[0] and waited < 120:
		waited += 1
		await get_tree().process_frame
		if _battle.magic_anim.visible and _battle.magic_anim.frame >= 10:
			break
	await RenderingServer.frame_post_draw
	await _grab_and_save(directory.path_join("magic_night.png"))
	while not spell_done[0]:
		await get_tree().process_frame

	# 5. 雨天近战受击与溅水抓拍。
	terrain_index = 0
	action_index = 0
	await _open_stage(true)
	_select(3, true)
	_hud.hide()
	weather_state.paused = false
	var strike_done := [false]
	var run_strike := func():
		await _battle.play_strike(_garr, true, false, 8)
		strike_done[0] = true
	run_strike.call()
	for _f in 34:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await _grab_and_save(directory.path_join("combat_strike_rain.png"))
	while not strike_done[0]:
		await get_tree().process_frame

	get_tree().quit(0)


## 暂停双方待机动画以确保多图对比时人物姿势稳定对齐。
func _pause_actors() -> void:
	_battle.player_anim.pause()
	_battle.enemy_anim.pause()


## 读取视口图像并保存 PNG。
func _grab_and_save(path: String) -> Image:
	var pic := get_viewport().get_texture().get_image()
	if pic == null or pic.save_png(path) != OK:
		push_error("战斗天气截图失败: " + path)
		return null
	print("BATTLE_WEATHER_CAPTURE ", path.get_file(), " ", pic.get_size())
	return pic


## 录制动态演示帧序列供 ffmpeg 合成 MP4 演示视频。
func _capture_video() -> void:
	var dir := "res://tests/.runtime_saves/battle_weather/video_frames"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_hud.hide()
	weather_state.paused = false
	var frame_idx := [0]
	var record_frames := func(count: int):
		for _i in count:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if img != null:
				img.save_png(dir.path_join("f_%04d.png" % frame_idx[0]))
				frame_idx[0] += 1

	# 1. 森林日光（1.0s）
	terrain_index = 1
	action_index = 0
	await _open_stage(true)
	_select(1, true)
	_hud.hide()
	await record_frames.call(30)

	# 2. 月夜火炎施法（1.5s）
	terrain_index = 0
	action_index = 4
	await _open_stage(true)
	_select(2, true)
	_hud.hide()
	var spell_done := [false]
	var run_spell := func():
		await _battle.play_strike(_isar, true, false, 10)
		spell_done[0] = true
	run_spell.call()
	while not spell_done[0]:
		await record_frames.call(1)

	# 3. 阵雨近战打击溅水（1.5s）
	terrain_index = 0
	action_index = 0
	await _open_stage(true)
	_select(3, true)
	_hud.hide()
	var rain_done := [false]
	var run_rain := func():
		await _battle.play_strike(_garr, true, false, 8)
		rain_done[0] = true
	run_rain.call()
	while not rain_done[0]:
		await record_frames.call(1)

	# 4. 山地山雾（0.8s）-> 落雪打击（1.2s）-> 雨雾（0.8s）-> 动态黄昏过渡（1.2s）
	terrain_index = 2
	await _open_stage(true)
	_select(4, true)
	_hud.hide()
	await record_frames.call(24)

	terrain_index = 0
	await _open_stage(true)
	_select(5, true)
	_hud.hide()
	var snow_done := [false]
	var run_snow := func():
		await _battle.play_strike(_garr, true, false, 8)
		snow_done[0] = true
	run_snow.call()
	while not snow_done[0]:
		await record_frames.call(1)

	_select(6, true)
	_hud.hide()
	await record_frames.call(24)

	weather_state.select(7, false)
	weather_state.phase = 0.45
	weather_state.cycle_speed = 14.0
	_hud.hide()
	await record_frames.call(45)

	print("VIDEO_FRAMES_CAPTURED ", frame_idx[0])
	get_tree().quit(0)
