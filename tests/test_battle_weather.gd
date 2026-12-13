extends "res://tests/test_case.gd"

## 验证战斗特写天气与地图天气的状态同步、昼夜连续性、强度调整、关闭还原、环境适配及节点生命周期。

const SETTINGS := preload("res://scripts/weather/weather_settings.gd")
const QUIET := preload("res://tests/test_campaign_save.gd").QuietChapter
const CFG_PATH := "res://tests/.runtime_saves/battle_weather/test_sync.cfg"

var failures := 0


## 记录断言结果并在失败时报告详细上下文。
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS: ", message)


## 构造轻量测试战斗单位。
func _make_unit(unit_name: String, team: int, cell: Vector2i, weapon_type: int) -> Unit:
	var unit := Unit.new()
	unit.unit_name = unit_name
	unit.team = team
	unit.cell = cell
	unit.max_hp = 24
	unit.hp = 24
	unit.battle_frames = preload("res://data/battle_animation_tres/Mercenary_M_frames.tres")
	var w := Weapon.new()
	w.display_name = "测试武器"
	w.weapon_type = weapon_type
	w.might = 5
	w.hit = 100
	unit.add_item(w)
	unit.equip_item(w)
	add_child(unit)
	return unit


## 验证正式关卡挂载、六种天气与强度同步、连续昼夜、环境适配与场景复用生命周期。
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CFG_PATH.get_base_dir()))
	var level := preload("res://scene/level/level_1/level_1.tscn").instantiate() as Level
	level.set_script(QUIET)
	level.chapter_weather = 1
	add_child(level)

	var weather := level.weather
	weather.settings = SETTINGS.new()
	weather.settings_path = CFG_PATH
	weather.select(-1, true)
	await get_tree().process_frame

	check(level.battle_manager.weather_source == weather, "Level 自动将 MapWeather 只读接入 BattleManager")
	var ba := level.battle_manager.combat.get_full_scene()
	check(ba != null and ba.weather_controller != null, "战斗动画场景初始化 BattleWeatherController")
	check(ba.weather_controller.get_weather_source() == weather, "战斗特写与地图共享同一天气源")

	var player := _make_unit("测试我方", 0, Vector2i(3, 3), Weapon.WeaponType.SWORD)
	var enemy := _make_unit("测试敌方", 1, Vector2i(4, 3), Weapon.WeaponType.AXE)
	ba.player_anim.speed_scale = 25.0
	ba.enemy_anim.speed_scale = 25.0

	# 1. 六种固定天气及玩家强度调节同步。
	for preset in range(1, 7):
		weather.select(preset, true)
		await ba.play(player, enemy, [], "平原", "平原")
		var map_rs: Dictionary = weather.get_render_state()
		var bg_mat := ba.back_ground.material as ShaderMaterial
		check(bg_mat != null, "模式 %d 下战斗背景已挂载天气材质" % preset)
		if bg_mat != null:
			var sky: Vector4 = bg_mat.get_shader_parameter("sky")
			var front: Vector2 = bg_mat.get_shader_parameter("front")
			check(sky.is_equal_approx(map_rs.sky) and front.is_equal_approx(map_rs.front),
				"模式 %d 战斗与地图天气权重完全一致" % preset)

	# 调节玩家强度后同步变化。
	weather.settings.levels[3] = 75
	weather.select(3, true)
	ba.weather_controller.sync_now()
	var rain_sky: Vector4 = (ba.back_ground.material as ShaderMaterial).get_shader_parameter("sky")
	check(is_equal_approx(rain_sky.z, 0.75), "玩家调整阵雨强度为 75% 后战斗画面同步更新")

	# 2. 动态循环连续性且不得重复推进时间（地图 -> 战斗 -> 地图）。
	weather.select(7, false)
	weather.phase = 0.25
	weather.cycle_speed = 1.0
	ba.weather_controller.sync_now()
	var phase_before := weather.phase
	var clock_before := weather._clock
	weather._process(12.0)
	ba.weather_controller._process(12.0)
	check(is_equal_approx(weather.phase, phase_before + 12.0 / 120.0), "战斗期间动态昼夜只由地图源推进一次")
	check(is_equal_approx(weather._clock, clock_before + 12.0), "战斗天气控制器不重复推进时钟")
	var sun_param: float = (ba.back_ground.material as ShaderMaterial).get_shader_parameter("sun")
	check(is_equal_approx(sun_param, weather.phase), "战斗太阳位置与地图昼夜进度完全同步")
	var phase_at_close := weather.phase
	await ba.close()
	check(weather.phase >= phase_at_close and weather.phase - phase_at_close < 0.02,
		"退出战斗返回地图后昼夜进度持续推进而不重置或跳变")

	# 3. 进行中的天气渐变、积雪融雪与雨后蒸发连续同步。
	weather.settings = SETTINGS.new()
	weather.select(-1, true)
	weather.select(5, true)
	level.set_weather(3, 4.0)
	weather._process(2.0)
	await ba.play(player, enemy, [], "平原", "平原")
	var fade_bg := ba.back_ground.material as ShaderMaterial
	var fade_sky: Vector4 = fade_bg.get_shader_parameter("sky")
	var fade_front: Vector2 = fade_bg.get_shader_parameter("front")
	var fade_surface: Vector2 = fade_bg.get_shader_parameter("surface")
	check(fade_sky.z > 0.0 and fade_front.x > 0.0, "剧情雨雪渐变同时同步到战斗画面")
	check(is_equal_approx(fade_surface.x, weather.wetness) and is_equal_approx(fade_surface.y, weather.snow_cover),
		"战斗画面继承地图当前积水与积雪状态")
	weather._process(10.0)
	level.set_weather(1, 0.0)
	weather._process(4.0)
	ba.weather_controller.sync_now()
	var evap_surface: Vector2 = (ba.player_terrain.material as ShaderMaterial).get_shader_parameter("surface")
	check(evap_surface.x > 0.1 and evap_surface.x < 0.95 and is_equal_approx(evap_surface.x, weather.wetness),
		"雨停后地面湿润与积水在战斗平台持续同步蒸发")

	# 4. 关闭天气后恢复原始战斗画面且 UI/法术保持原色。
	check(ba.battle_screen.material == null, "战斗 UI 面板未挂载天气染色材质")
	check(ba.magic_anim.material != null and ba.magic_anim.material.shader == preload("res://data/shader/magic.gdshader"),
		"法术特效保持原生材质不被天气暗化")
	weather.select(0, true)
	ba.weather_controller.sync_now()
	check(ba.back_ground.material == null and ba.player_terrain.material == null and ba.enemy_terrain.material == null,
		"关闭天气后背景与双方平台恢复原始材质")
	var actor_strength: float = (ba.player_anim.material as ShaderMaterial).get_shader_parameter("weather_strength")
	check(is_zero_approx(actor_strength), "关闭天气后角色轮廓光与调色归零")
	check(not ba.weather_controller._far_layer.visible and not ba.weather_controller._near_layer.visible,
		"关闭天气后远近大气与粒子层隐藏")

	# 5. 环境适配（室内抑雨、森林光束落叶、河流涟漪、山地山雾）。
	weather.select(3, true)
	await ba.play(player, enemy, [], "宝座", "地板")
	check(is_zero_approx(ba.weather_controller._bg_env.outdoor), "室内地形识别 outdoor = 0")
	check(not ba.weather_controller._far_particles.visible and not ba.weather_controller._near_particles.visible
		and not ba.weather_controller._ground_fx.visible, "室内战斗合理抑制室外降雨与地面溅水")
	check(ba.back_ground.material != null, "室内战斗保留环境调色材质")

	await ba.play(player, enemy, [], "森林", "森林")
	check(ba.weather_controller._bg_env.leaf_drift > 0.5 and ba.weather_controller._bg_env.sunbeam_scale > 1.0,
		"森林地形启用林间光束与树叶飘动参数")

	await ba.play(player, enemy, [], "河流", "桥梁")
	check(ba.weather_controller._bg_env.water_ripple > 0.8 and ba.weather_controller._player_env.water_ripple > 0.8,
		"河流与桥梁地形启用水面波纹与雨滴涟漪")

	await ba.play(player, enemy, [], "山地", "山地")
	check(ba.weather_controller._bg_env.mist_scale > 1.2 and ba.weather_controller._bg_env.rock_sheen > 0.8,
		"山地地形增强山间雾气与岩石反光")

	# 6. 多次复用与关闭生命周期无重复节点或瞬态粒子泄漏。
	var root_children_base: int = ba.get_child_count()
	var bf_children_base: int = ba.battlefield.get_child_count()
	for _round in range(4):
		await ba.play(player, enemy, [], "平原", "平原")
		await ba.play_strike(player, true, false, 3)
		await ba.close()
	await ba.play_staff_heal(player, enemy, player.current_weapon, 5, "森林", "森林")
	await ba.close()
	await ba.play_dance_refresh(player, enemy, "跳舞", "平原", "平原")
	await ba.close()
	check(ba.get_child_count() == root_children_base and ba.battlefield.get_child_count() == bf_children_base,
		"反复打开关闭战斗、治疗与再动后无重复天气节点")
	check(ba.weather_controller._ground_fx._bursts.is_empty(), "关闭战斗场景后瞬态水花/雪尘列表已清空")

	# 7. 独立无地图天气源场景向后兼容。
	var standalone := preload("res://scene/ui/battle_animation.tscn").instantiate()
	add_child(standalone)
	await get_tree().process_frame
	await standalone.play(player, enemy, [], "平原", "平原")
	check(standalone.back_ground.material == null, "独立战斗场景未接天气源时保持原始画面")
	await standalone.close()
	standalone.free()

	player.free()
	enemy.free()
	level.free()
	quit(1 if failures else 0)
