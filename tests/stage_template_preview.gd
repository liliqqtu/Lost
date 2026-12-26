extends "res://tests/weather/battle_weather_preview.gd"

## 通用战斗背景模板预览基类：供森林、城堡外庭、荒漠等独立预览场景共用，避免重复预览脚本逻辑。
const Stage := preload("res://scene/battle/valley/valley_stage.gd")
const TEMPLATES := preload("res://scene/battle/stage_templates.gd")
const CROSS_SKY := preload("res://scene/battle/valley/crossing_sky.gdshader")
const CLOUDS := preload("res://data/shader/fe8_fog_noise.tres")

const TEMPLATE_TERRAINS := {
	"valley": "平原",
	"forest": "森林",
	"fort": "要塞",
	"desert": "沙漠",
	"temple": "神殿",
	"indoor": "室内",
}

@export var template_id := "forest"

@onready var stage: Stage = $Stage
var _started := false
var _manual_orbit := false
var _stage_sky_orig: Shader
var _mesh_path := ""
var _shader_path := ""
var _template_label := ""


## 装载当前模板对应的网格与地表着色器，初始化原图对照及自动检查/抓图流程。
func _ready() -> void:
	preset = 0
	_bind_template_stage()
	_show_stage(true)
	await super()
	_started = true
	var args := OS.get_cmdline_user_args()
	var check_flag := "--%s-check" % template_id
	var capture_flag := "--%s-capture" % template_id
	if check_flag in args or capture_flag in args:
		_started = false
		_hud.hide()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output_dir()))
		if check_flag in args:
			await _check_actions()
		else:
			await _stills()
		get_tree().quit()


## 为共用立体舞台装配指定模板的正式网格与独享材质。
func _bind_template_stage() -> void:
	var spec := TEMPLATES.get_spec(template_id)
	_mesh_path = String(spec.mesh_path)
	_shader_path = String(spec.shader_path)
	_template_label = String(spec.get("label", template_id))
	var mesh := load(_mesh_path) as Mesh
	var shader := load(_shader_path) as Shader
	assert(mesh != null and shader != null, "模板网格或着色器加载失败: %s" % template_id)
	var mat := ShaderMaterial.new()
	mat.resource_local_to_scene = true
	mat.shader = shader
	mat.set_shader_parameter("clouds", CLOUDS)
	mat.set_shader_parameter("local_scene", false)
	var params: Dictionary = spec.get("params", {})
	for param_name: String in params:
		mat.set_shader_parameter(param_name, params[param_name])
	stage.landscape.mesh = mesh
	stage.landscape.material_override = mat
	stage.surface = mat
	_stage_sky_orig = stage.sky.shader


## 返回当前模板对应的截图输出目录。
func _output_dir() -> String:
	return "res://tests/.runtime_saves/%s" % template_id


## 在原 2D 草地背景与当前 3D 模板之间切换。
func _show_stage(enabled: bool) -> void:
	stage.visible = enabled
	stage.world.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	_battle.back_ground.visible = not enabled
	_battle.player_terrain.visible = not enabled
	_battle.enemy_terrain.visible = not enabled


## 打开对应模板地形参数的真实战斗舞台。
func _open_stage(reset_hp := true) -> void:
	var pair := _current_pair()
	if reset_hp:
		pair[0].hp = pair[0].max_hp
		pair[1].hp = 16 if action_index == 5 else pair[1].max_hp
	var terrain: String = TEMPLATE_TERRAINS.get(template_id, TERRAINS[terrain_index])
	var forecast := [{"attacker": pair[0], "hit": 100, "damage": 8, "crit": 0}]
	await _battle.play(pair[0], pair[1], forecast, terrain, terrain)
	_battle.weather_controller.sync_now()


## 同步远程横移与预览天气着色器状态。
func _process(delta: float) -> void:
	super(delta)
	stage.pan = _battle.battle_camera.position.x
	stage.set_process(not _manual_orbit)
	if weather_state.mode != 0:
		_sync_weather_to_stage()


## 预览天气开启时同步天空、积水、积雪、昼夜暖色与日照方向。
func _sync_weather_to_stage() -> void:
	if stage.sky.shader != CROSS_SKY:
		stage.sky.shader = CROSS_SKY
		stage.sky.set_shader_parameter("clouds", CLOUDS)
	stage.surface.set_shader_parameter("local_scene", true)
	var biome := Vector4(
		1.0 if template_id == "forest" else 0.1,
		0.8 if template_id == "desert" else 0.1,
		0.0,
		0.8 if template_id == "fort" else 0.0
	)
	stage.surface.set_shader_parameter("west", biome)
	stage.surface.set_shader_parameter("east", biome)
	var rs := weather_state.get_render_state()
	var sky: Vector4 = rs.sky
	var front: Vector2 = rs.front
	var moon := clampf(maxf(sky.y, rs.night), 0.0, 1.0)
	var climate := Vector4(sky.x, moon, sky.z + front.y, sky.w + front.y * 0.77)
	var amber := float(rs.evening) * (1.0 - moon)
	for mat: ShaderMaterial in [stage.sky, stage.surface]:
		mat.set_shader_parameter("clock", rs.clock)
		mat.set_shader_parameter("climate", climate)
		mat.set_shader_parameter("snow", front.x)
		mat.set_shader_parameter("amber", amber)
	stage.surface.set_shader_parameter("ground_cover", Vector2(rs.wetness, rs.snow_cover))
	stage.sky.set_shader_parameter("yaw", -stage.yaw * 150.0)
	stage.sky.set_shader_parameter("horizon", maxf(-180.0, 80.0 - 150.0 * tan(0.204)))
	var lateral := -float(rs.sun_direction.x) * 10.0
	stage.sun.look_at_from_position(Vector3(lateral, 14.0 * rs.elevation, 4.3), Vector3.ZERO)
	stage.sun.light_color = Color.WHITE.lerp(Color("#ffc38d"), amber).lerp(Color("#91c5ff"), moon)
	stage.sun.light_energy = lerpf(1.0, 0.44, clampf(climate.z + climate.w * 0.6 + front.x * 0.53, 0.0, 1.0))


## 还原无天气叠加的独立昼夜光照模式。
func _restore_standalone_sky() -> void:
	stage.sky.shader = _stage_sky_orig
	stage.sky.set_shader_parameter("clouds", CLOUDS)
	stage.surface.set_shader_parameter("local_scene", false)
	stage.sun.light_energy = 1.0


## 展示当前模板名称、动作与快捷键。
func _show_hint(_index: int) -> void:
	var mode := "%s %d×%d" % [_template_label, stage.world.size.x, stage.world.size.y] if stage.visible else "原背景"
	_badge.text = "%s  |  %s  |  ←→ 切换  Z 演出" % [mode, ACTIONS[action_index]]
	_guide.text = "A/D 转镜  R 精度  L 光照  B 空景  空格 对照  0/2/5/6 天气"
	_badge.reset_size()
	_guide.reset_size()
	_hide_after = 3.5
	_badge.show()
	_guide.show()


## 处理预览按键操作。
func _unhandled_input(event: InputEvent) -> void:
	if not _started or not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_SPACE:
			if not _battle.visible:
				_hud.show()
			_battle.show()
			_show_stage(not stage.visible)
		KEY_B:
			if _busy:
				return
			_show_stage(true)
			_battle.visible = not _battle.visible
			_hud.visible = _battle.visible
			return
		KEY_R:
			stage.toggle_resolution()
		KEY_L:
			stage.sunset = not stage.sunset
			stage.paused = false
			return
		KEY_P:
			stage.paused = not stage.paused
			return
		KEY_H:
			_hud.visible = not _hud.visible
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
			var idx: int = int(key_event.keycode) - KEY_0
			_select(idx, idx != 7)
			if idx == 0:
				_restore_standalone_sky()
		KEY_LEFT, KEY_RIGHT, KEY_Z:
			if _battle.visible and not _busy:
				super(event)
			return
		_:
			return
	_show_hint(0)


## 复用正式俯视与下降轨道参数，便于检查天窗与穿墙。
func _set_orbit_pose(progress: float, pan := 0.0) -> void:
	_manual_orbit = true
	stage.set_process(false)
	var a := smoothstep(0.0, 1.0, progress)
	var elevation := lerpf(1.42, atan2(3.85, 10.7), a)
	var distance := lerpf(14.2, Vector2(3.85, 10.7).length(), a)
	var yaw := (1.0 - a) * 0.16
	var pitch := elevation - a * (atan2(3.85, 10.7) - 0.204)
	var radius := distance * cos(elevation)
	stage.camera.position = Vector3(sin(yaw) * radius - pan / 15.0, distance * sin(elevation), cos(yaw) * radius)
	stage.camera.rotation = Vector3(-pitch, yaw, 0.0)
	stage.sky.set_shader_parameter("yaw", -yaw * 150.0)
	stage.sky.set_shader_parameter("horizon", maxf(-180.0, 80.0 - 150.0 * tan(pitch)))


## 等待渲染稳定后输出截图。
func _snapshot(label: String) -> void:
	for i in 5:
		await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	var error := frame.save_png(_output_dir().path_join(label + ".png"))
	assert(error == OK)
	print(template_id.to_upper(), " ", label, " ", frame.get_size())


## 输出多角度与多天气验证对比图。
func _stills() -> void:
	stage.paused = true
	_restore_standalone_sky()
	await _snapshot("day")
	stage.toggle_resolution()
	await _snapshot("detail")
	stage.toggle_resolution()
	_battle.hide()
	await _snapshot("landscape")

	_set_orbit_pose(0.0)
	await _snapshot("overhead")
	_set_orbit_pose(0.45)
	await _snapshot("descent")
	_manual_orbit = false
	stage.set_process(true)
	stage._process(0.0)

	_battle.show()
	stage.yaw = -0.22
	stage.amber = 1.0
	await _snapshot("sunset")
	stage.amber = 0.0
	stage.yaw = 0.0

	action_index = 3
	await _open_stage()
	await _snapshot("ranged")

	action_index = 4
	await _open_stage()
	_select(6, true)
	_hud.hide()
	_sync_weather_to_stage()
	await _snapshot("rain_fog")

	_select(2, true)
	_hud.hide()
	_sync_weather_to_stage()
	await _snapshot("night")

	_select(5, true)
	_hud.hide()
	_sync_weather_to_stage()
	await _snapshot("snow")


## 验证当前模板下的六组战斗与辅助演出，以及网格和着色器路径断言。
func _check_actions() -> void:
	assert(stage.landscape.mesh != null and stage.landscape.mesh.resource_path == _mesh_path)
	assert(stage.surface != null and stage.surface.shader != null and stage.surface.shader.resource_path == _shader_path)
	for i in ACTIONS.size():
		action_index = i
		await _play_action()
		assert(not _busy and _battle.visible and stage.visible)
		assert(not _battle.back_ground.visible)
		assert(not _battle.player_terrain.visible and not _battle.enemy_terrain.visible)
		var expected := -preload("res://scene/ui/battle_projectile_fx.gd").PAN_POSITION if i == 3 else 0.0
		assert(is_equal_approx(_battle.battle_camera.position.x, expected))
		print(template_id.to_upper(), " PASS ", ACTIONS[i])
