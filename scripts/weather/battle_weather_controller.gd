extends Node
class_name BattleWeatherController

## 战斗特写视角天气控制器：同步地图天气时间源与干湿积雪状态，管理七层渲染层级、角色轮廓光与地形环境适配。

const BG_SHADER := preload("res://scripts/weather/battle_bg.gdshader")
const TERRAIN_SHADER := preload("res://scripts/weather/battle_terrain.gdshader")
const ATMOSPHERE_SHADER := preload("res://scripts/weather/battle_atmosphere.gdshader")
const CLOUDS := preload("res://data/shader/fe8_fog_noise.tres")
const PRECIPITATION := preload("res://scripts/weather/battle_precipitation.gd")
const ENV := preload("res://scripts/weather/weather_environment.gd")

const VIEW_SIZE := Vector2(240.0, 160.0)
const HALF_VIEW := Vector2(120.0, 80.0)

var _ba: Node2D
var _weather_source: Object = null
var _initialized := false
var _active_last := false

var _bg_mat := ShaderMaterial.new()
var _player_terrain_mat := ShaderMaterial.new()
var _enemy_terrain_mat := ShaderMaterial.new()
var _far_atm_mat := ShaderMaterial.new()
var _near_atm_mat := ShaderMaterial.new()

var _orig_bg_mat: Material = null
var _orig_player_terrain_mat: Material = null
var _orig_enemy_terrain_mat: Material = null

var _far_layer: Node2D
var _far_atm: ColorRect
var _far_particles: PRECIPITATION
var _ground_fx: PRECIPITATION
var _near_layer: Node2D
var _near_atm: ColorRect
var _near_particles: PRECIPITATION

var _bg_env: Dictionary = ENV.profile_for("plains")
var _player_env: Dictionary = ENV.profile_for("plains")
var _enemy_env: Dictionary = ENV.profile_for("plains")
var _scene_bounds: Dictionary = ENV.DEFAULT_BOUNDS.duplicate()
var _last_render_state: Dictionary = {}
var _action_serial := 0


## 挂载到 BattleAnimation 节点并初始化全部天气分层，重复调用保持幂等。
func setup(battle_anim: Node2D) -> void:
	_ba = battle_anim
	if _initialized or _ba == null:
		return
	_initialized = true
	name = "BattleWeatherController"
	if get_parent() != _ba:
		_ba.add_child(self)

	_orig_bg_mat = _ba.back_ground.material
	_orig_player_terrain_mat = _ba.player_terrain.material
	_orig_enemy_terrain_mat = _ba.enemy_terrain.material

	_bg_mat.shader = BG_SHADER
	_player_terrain_mat.shader = TERRAIN_SHADER
	_enemy_terrain_mat.shader = TERRAIN_SHADER
	_far_atm_mat.shader = ATMOSPHERE_SHADER
	_near_atm_mat.shader = ATMOSPHERE_SHADER
	for mat in [_bg_mat, _player_terrain_mat, _enemy_terrain_mat, _far_atm_mat, _near_atm_mat]:
		mat.set_shader_parameter("clouds", CLOUDS)
	_player_terrain_mat.set_shader_parameter("facing_sign", 1.0)
	_enemy_terrain_mat.set_shader_parameter("facing_sign", -1.0)
	_far_atm_mat.set_shader_parameter("layer_role", 0)
	_near_atm_mat.set_shader_parameter("layer_role", 1)

	# 层 2：远景大气与远景粒子（位于 BackGround 之上、BattleCamera 之下）。
	_far_layer = _ba.get_node_or_null("FarWeatherLayer") as Node2D
	if _far_layer == null:
		_far_layer = Node2D.new()
		_far_layer.name = "FarWeatherLayer"
		_ba.add_child(_far_layer)
	_ba.move_child(_far_layer, _ba.back_ground.get_index() + 1)

	_far_atm = _make_veil("FarAtmosphere", _far_atm_mat)
	_far_layer.add_child(_far_atm)
	_far_particles = PRECIPITATION.new()
	_far_particles.name = "FarParticles"
	_far_particles.setup(PRECIPITATION.LayerRole.FAR)
	_far_layer.add_child(_far_particles)

	# 层 3c：战斗地形表面雨花与动作溅水/雪尘（位于平台之上、角色之下）。
	_ground_fx = _ba.battlefield.get_node_or_null("GroundWeatherFX") as PRECIPITATION
	if _ground_fx == null:
		_ground_fx = PRECIPITATION.new()
		_ground_fx.name = "GroundWeatherFX"
		_ground_fx.setup(PRECIPITATION.LayerRole.GROUND)
		_ba.battlefield.add_child(_ground_fx)
	_ba.battlefield.move_child(_ground_fx, _ba.enemy_terrain.get_index() + 1)

	# 层 5：近景薄雾与近景雨雪微粒（位于角色之上、MagicAnimation / HitSparks / BattleScreen 之下）。
	_near_layer = _ba.battlefield.get_node_or_null("NearWeatherLayer") as Node2D
	if _near_layer == null:
		_near_layer = Node2D.new()
		_near_layer.name = "NearWeatherLayer"
		_ba.battlefield.add_child(_near_layer)
	_ba.battlefield.move_child(_near_layer, _ba.enemy_anim.get_index() + 1)

	_near_atm = _make_veil("NearAtmosphere", _near_atm_mat)
	_near_layer.add_child(_near_atm)
	_near_particles = PRECIPITATION.new()
	_near_particles.name = "NearParticles"
	_near_particles.setup(PRECIPITATION.LayerRole.NEAR)
	_near_layer.add_child(_near_particles)

	_set_layers_visible(false)


## 绑定地图天气控制器或独立预览状态源（只读引用，绝不重复推进时间）。
func set_weather_source(source: Object) -> void:
	_weather_source = source
	if _initialized and _ba != null and _ba.visible:
		sync_now()


## 获取当前绑定的天气状态源。
func get_weather_source() -> Object:
	return _weather_source


## 统一配置战斗背景、双侧地形台纹理及对应的天气环境（供开场、治疗、再动共用）。
func apply_stage(bg_terrain := "", player_terrain_name := "", enemy_terrain_name := "", template_id := "") -> void:
	if _ba == null:
		return
	_ba.back_ground.texture = _ba.TERRAIN_BG.get(bg_terrain, _ba.DEFAULT_BG)
	_ba.player_terrain.texture = _ba.TERRAIN_SPRITE.get(player_terrain_name, _ba.DEFAULT_TERRAIN)
	_ba.enemy_terrain.texture = _ba.TERRAIN_SPRITE.get(enemy_terrain_name, _ba.DEFAULT_TERRAIN)
	if not is_instance_valid(_weather_source):
		_resolve_ancestor_weather()
	on_battle_open(bg_terrain, player_terrain_name, enemy_terrain_name, template_id)


## 当独立注入缺失时，沿场景树向上查找所属关卡的地图天气控制器。
func _resolve_ancestor_weather() -> void:
	var cursor: Node = _ba.get_parent()
	while cursor != null:
		if "weather" in cursor and cursor.weather != null:
			_weather_source = cursor.weather
			return
		cursor = cursor.get_parent()


## 根据地形名与 3D 舞台模板 ID 解析最终使用的环境档。
func _resolve_profile(terrain_name: String, tex_path: String, template_id: String, is_bg: bool) -> Dictionary:
	if template_id == "indoor":
		if is_bg or ENV.classify(terrain_name, tex_path) == "indoor":
			return ENV.PROFILES["indoor"].duplicate()
	elif template_id == "temple":
		if is_bg or ENV.classify(terrain_name, tex_path) in ["indoor", "temple"]:
			return ENV.PROFILES["temple"].duplicate()
	elif template_id == "fort":
		if is_bg or ENV.classify(terrain_name, tex_path) in ["indoor", "fort"]:
			return ENV.PROFILES["fort"].duplicate()
	elif is_bg and ENV.PROFILES.has(template_id) and template_id != "valley":
		return ENV.PROFILES[template_id].duplicate()
	return ENV.profile_for(terrain_name, tex_path)


## 进入战斗特写时更新地形环境配置、背景裁切边界并立即同步首帧天气。
func on_battle_open(bg_terrain := "", player_terrain := "", enemy_terrain := "", template_id := "") -> void:
	if not _initialized:
		return
	_action_serial += 1
	_ground_fx.clear_bursts()
	var bg_tex: Texture2D = _ba.back_ground.texture
	var p_tex: Texture2D = _ba.player_terrain.texture
	var e_tex: Texture2D = _ba.enemy_terrain.texture
	var bg_path: String = bg_tex.resource_path if bg_tex != null else ""
	var p_path: String = p_tex.resource_path if p_tex != null else ""
	var e_path: String = e_tex.resource_path if e_tex != null else ""
	_bg_env = _resolve_profile(bg_terrain, bg_path, template_id, true)
	var p_name := player_terrain if not player_terrain.is_empty() else bg_terrain
	var e_name := enemy_terrain if not enemy_terrain.is_empty() else bg_terrain
	_player_env = _resolve_profile(p_name, p_path if not p_path.is_empty() else bg_path, template_id, false)
	_enemy_env = _resolve_profile(e_name, e_path if not e_path.is_empty() else bg_path, template_id, false)
	_scene_bounds = ENV.detect_scene_bounds(bg_tex)
	sync_now()


## 退出或收尾关闭战斗画面时清理瞬态粒子并隐藏覆盖层。
func on_battle_closed() -> void:
	if not _initialized:
		return
	_action_serial += 1
	_ground_fx.clear_bursts()
	_set_layers_visible(false)


## 在攻击起手阶段触发脚下溅水或雪尘（近战突进包含起跑与途中步尘）。
func on_strike_started(attacker_is_player: bool, is_physical_melee: bool, is_ranged_throw := false) -> void:
	if not _initialized or _last_render_state.is_empty() or not bool(_last_render_state.get("active", false)):
		return
	var kind := _surface_burst_kind(attacker_is_player)
	if kind <= 0:
		return
	var anchor: Marker2D = _ba.player_hit_anchor if attacker_is_player else _ba.enemy_hit_anchor
	var terrain: Sprite2D = _ba.player_terrain if attacker_is_player else _ba.enemy_terrain
	var foot := Vector2(anchor.position.x, terrain.position.y + 1.0)
	if is_physical_melee:
		_ground_fx.emit_burst(foot, kind, 0.7)
		var serial := _action_serial
		var dir := -1.0 if attacker_is_player else 1.0
		var atk_sprite: AnimatedSprite2D = _ba.player_anim if attacker_is_player else _ba.enemy_anim
		var speed_scale := maxf(absf(atk_sprite.speed_scale), 0.25)
		get_tree().create_timer(0.14 / speed_scale).timeout.connect(func():
			if is_instance_valid(self) and is_instance_valid(_ba) and _ba.visible and serial == _action_serial:
				_ground_fx.emit_burst(foot + Vector2(dir * 22.0, 0.0), kind, 0.85))
	elif is_ranged_throw:
		_ground_fx.emit_burst(foot, kind, 0.55)


## 在打击接触或闪避瞬间于防守方脚下产生水花或雪尘。
func on_strike_impact(defender_is_player: bool, is_hit: bool, is_crit: bool) -> void:
	if not _initialized or _last_render_state.is_empty() or not bool(_last_render_state.get("active", false)):
		return
	var kind := _surface_burst_kind(defender_is_player)
	if kind <= 0:
		return
	var anchor: Marker2D = _ba.player_hit_anchor if defender_is_player else _ba.enemy_hit_anchor
	var terrain: Sprite2D = _ba.player_terrain if defender_is_player else _ba.enemy_terrain
	var foot := Vector2(anchor.position.x, terrain.position.y + 1.0)
	var intensity := 1.45 if (is_hit and is_crit) else (1.0 if is_hit else 0.75)
	_ground_fx.emit_burst(foot, kind, intensity)


## 在近战打击收招回位时触发落地水花或雪尘。
func on_attack_recover(attacker_is_player: bool, is_physical_melee: bool) -> void:
	if not is_physical_melee or not _initialized or _last_render_state.is_empty() or not bool(_last_render_state.get("active", false)):
		return
	var kind := _surface_burst_kind(attacker_is_player)
	if kind <= 0:
		return
	var anchor: Marker2D = _ba.player_hit_anchor if attacker_is_player else _ba.enemy_hit_anchor
	var terrain: Sprite2D = _ba.player_terrain if attacker_is_player else _ba.enemy_terrain
	_ground_fx.emit_burst(Vector2(anchor.position.x, terrain.position.y + 1.0), kind, 0.65)


## 立即读取天气源状态并同步全部材质、粒子与角色轮廓光。
func sync_now() -> void:
	if not _initialized or _ba == null:
		return
	var rs := _read_render_state()
	_last_render_state = rs
	var active := bool(rs.get("active", false))
	if not active:
		if _active_last or _ba.back_ground.material == _bg_mat:
			_restore_original_visuals()
		_active_last = false
		return
	_active_last = true
	_set_layers_visible(true)
	_apply_materials(rs)


## 每帧随天气时间源刷新战斗画面表现，只读天气源状态并仅推进短时局部溅水物理。
func _process(delta: float) -> void:
	if not _initialized or _ba == null or not _ba.visible:
		return
	sync_now()
	if _active_last:
		var paused := bool(_last_render_state.get("paused", false))
		_ground_fx.step_bursts(delta, paused)


## 从已绑定的 MapWeather 或独立 WeatherState 读取只读渲染字典。
func _read_render_state() -> Dictionary:
	if not is_instance_valid(_weather_source):
		return {"active": false}
	if _weather_source.has_method("get_render_state"):
		return _weather_source.get_render_state()
	if "state" in _weather_source and _weather_source.state != null and _weather_source.state.has_method("get_render_state"):
		return _weather_source.state.get_render_state()
	return {"active": false}


## 将统一的渲染状态分别同步到背景、左右平台、远近大气层、粒子与两位角色。
func _apply_materials(rs: Dictionary) -> void:
	var clock_val: float = rs.clock
	var sky: Vector4 = rs.sky
	var front: Vector2 = rs.front
	var surface := Vector2(float(rs.wetness), float(rs.snow_cover))
	var sun_val: float = rs.sun
	var bounds := Vector2(float(_scene_bounds.top_uv), float(_scene_bounds.bottom_uv))
	var horizon_uv := float(_scene_bounds.horizon_uv)

	if _ba.back_ground.material != _bg_mat:
		_ba.back_ground.material = _bg_mat
	_bg_mat.set_shader_parameter("clock", clock_val)
	_bg_mat.set_shader_parameter("sky", sky)
	_bg_mat.set_shader_parameter("front", front)
	_bg_mat.set_shader_parameter("surface", surface)
	_bg_mat.set_shader_parameter("sun", sun_val)
	_bg_mat.set_shader_parameter("scene_bounds", bounds)
	_bg_mat.set_shader_parameter("horizon_uv", horizon_uv)
	_bg_mat.set_shader_parameter("env_outdoor", float(_bg_env.outdoor))
	_bg_mat.set_shader_parameter("env_mist_boost", float(_bg_env.mist_scale))
	_bg_mat.set_shader_parameter("env_snow_scale", float(_bg_env.snow_cover_scale))
	_bg_mat.set_shader_parameter("env_wet_scale", float(_bg_env.puddle_scale))
	_bg_mat.set_shader_parameter("env_rock_sheen", float(_bg_env.rock_sheen))
	_bg_mat.set_shader_parameter("env_water_ripple", float(_bg_env.water_ripple))
	_bg_mat.set_shader_parameter("env_indoor_lamp", float(_bg_env.indoor_lamp))
	_bg_mat.set_shader_parameter("env_tint_strength", float(_bg_env.tint_strength))

	_apply_terrain_mat(_ba.player_terrain, _player_terrain_mat, _player_env, rs, surface)
	_apply_terrain_mat(_ba.enemy_terrain, _enemy_terrain_mat, _enemy_env, rs, surface)

	var cam_pan: float = _ba.battle_camera.position.x
	var bf_pos: Vector2 = _ba.battlefield.position
	_near_layer.position = -(Vector2(cam_pan, _ba.battle_camera.position.y) + bf_pos)

	var player_uv := _actor_screen_uv(_ba.player_hit_anchor)
	var enemy_uv := _actor_screen_uv(_ba.enemy_hit_anchor)

	for pair in [[_far_atm_mat, cam_pan * 0.30], [_near_atm_mat, cam_pan * 0.85]]:
		var mat: ShaderMaterial = pair[0]
		mat.set_shader_parameter("clock", clock_val)
		mat.set_shader_parameter("sky", sky)
		mat.set_shader_parameter("front", front)
		mat.set_shader_parameter("sun", sun_val)
		mat.set_shader_parameter("scene_bounds", bounds)
		mat.set_shader_parameter("horizon_uv", horizon_uv)
		mat.set_shader_parameter("camera_offset", float(pair[1]))
		mat.set_shader_parameter("player_uv", player_uv)
		mat.set_shader_parameter("enemy_uv", enemy_uv)
		mat.set_shader_parameter("env_outdoor", float(_bg_env.outdoor))
		mat.set_shader_parameter("env_sunbeam_scale", float(_bg_env.sunbeam_scale))
		mat.set_shader_parameter("env_mist_scale", float(_bg_env.mist_scale))
		mat.set_shader_parameter("env_indoor_lamp", float(_bg_env.indoor_lamp))

	_far_particles.update_state(rs, _bg_env, _scene_bounds, cam_pan * 0.30, _player_env, _enemy_env)
	_near_particles.update_state(rs, _bg_env, _scene_bounds, cam_pan * 0.85, _player_env, _enemy_env)
	_ground_fx.set_platforms(_ba.player_terrain.position, _ba.enemy_terrain.position)
	_ground_fx.update_state(rs, _bg_env, _scene_bounds, 0.0, _player_env, _enemy_env)

	_apply_actor_weather(rs)


## 同步单侧地形平台材质与对应地形的环境适配参数。
func _apply_terrain_mat(sprite: Sprite2D, mat: ShaderMaterial, env: Dictionary, rs: Dictionary, surface: Vector2) -> void:
	if sprite.material != mat:
		sprite.material = mat
	mat.set_shader_parameter("clock", rs.clock)
	mat.set_shader_parameter("sky", rs.sky)
	mat.set_shader_parameter("front", rs.front)
	mat.set_shader_parameter("surface", surface)
	mat.set_shader_parameter("sun", rs.sun)
	mat.set_shader_parameter("env_outdoor", float(env.outdoor))
	mat.set_shader_parameter("env_puddle_scale", float(env.puddle_scale))
	mat.set_shader_parameter("env_snow_scale", float(env.snow_cover_scale))
	mat.set_shader_parameter("env_rock_sheen", float(env.rock_sheen))
	mat.set_shader_parameter("env_water_ripple", float(env.water_ripple))
	mat.set_shader_parameter("env_tint_strength", float(env.tint_strength))


## 为参战角色施加轻度环境调色与 1px 方向性轮廓光，确保阵营色与轮廓始终清晰。
func _apply_actor_weather(rs: Dictionary) -> void:
	var sky: Vector4 = rs.sky
	var front: Vector2 = rs.front
	var strength := sky.x + sky.y + sky.z + sky.w + front.x + front.y
	if strength <= 0.0001:
		return
	var night: float = float(rs.night)
	var evening: float = float(rs.evening)
	var dawn_mix: float = float(rs.dawn_mix)
	var sun_val: float = float(rs.sun)
	var sun_dir_x: float = -1.0 if sun_val < 0.0 else (-1.0 if cos(sun_val * TAU) >= 0.0 else 1.0)
	var rim_dir := -1.0 if sky.y > 0.5 or night > 0.5 else sun_dir_x

	# 各类天气的角色调色（保持阵营色差）与高光轮廓色。
	var tint_rgb := (
		Vector3(1.03, 1.01, 0.96) * sky.x +
		Vector3(0.60, 0.70, 0.92) * sky.y +
		Vector3(0.78, 0.85, 0.94) * sky.z +
		Vector3(0.86, 0.92, 0.94) * sky.w +
		Vector3(0.86, 0.91, 0.99) * front.x +
		Vector3(0.92, 0.95, 0.85) * front.y
	) / strength
	var tint_a := (0.14 * sky.x + 0.42 * sky.y + 0.30 * sky.z + 0.22 * sky.w + 0.26 * front.x + 0.22 * front.y) / strength

	var rim_rgb := (
		Vector3(1.0, 0.93, 0.64) * sky.x +
		Vector3(0.58, 0.76, 1.0) * sky.y +
		Vector3(0.76, 0.88, 0.98) * sky.z +
		Vector3(0.86, 0.95, 0.98) * sky.w +
		Vector3(0.92, 0.97, 1.0) * front.x +
		Vector3(0.90, 0.96, 0.84) * front.y
	) / strength
	var rim_a := (0.42 * sky.x + 0.48 * sky.y + 0.24 * sky.z + 0.16 * sky.w + 0.34 * front.x + 0.22 * front.y) / strength

	tint_rgb = tint_rgb.lerp(Vector3(0.60, 0.70, 0.92), night * 0.76)
	tint_a = lerpf(tint_a, 0.42, night * 0.76)
	rim_rgb = rim_rgb.lerp(Vector3(0.58, 0.76, 1.0), night * 0.76)
	rim_a = lerpf(rim_a, 0.48, night * 0.76)

	var ev_tint := Vector3(1.08, 0.83, 0.74).lerp(Vector3(0.96, 0.89, 0.96), dawn_mix)
	var ev_rim := Vector3(1.0, 0.66, 0.36).lerp(Vector3(0.94, 0.82, 0.95), dawn_mix)
	tint_rgb = tint_rgb.lerp(ev_tint, evening)
	tint_a = lerpf(tint_a, 0.34, evening)
	rim_rgb = rim_rgb.lerp(ev_rim, evening)
	rim_a = lerpf(rim_a, 0.46, evening)

	var env_tint := float(_bg_env.tint_strength)
	var env_rim := 0.25 if float(_bg_env.outdoor) < 0.5 else 1.0
	var weight := clampf(strength, 0.0, 1.05)

	for sprite: AnimatedSprite2D in [_ba.player_anim, _ba.enemy_anim]:
		var mat := sprite.material as ShaderMaterial
		if mat == null:
			continue
		mat.set_shader_parameter("weather_strength", weight)
		mat.set_shader_parameter("weather_tint", Color(tint_rgb.x, tint_rgb.y, tint_rgb.z, clampf(tint_a * weight * env_tint, 0.0, 0.55)))
		mat.set_shader_parameter("weather_rim", Color(rim_rgb.x, rim_rgb.y, rim_rgb.z, clampf(rim_a * weight * env_rim, 0.0, 0.58)))
		mat.set_shader_parameter("weather_rim_dir", rim_dir)
		mat.set_shader_parameter("facing_sign", -1.0 if sprite.flip_h else 1.0)


## 还原全部原始材质与隐藏天气图层，确保关闭天气时恢复原始战斗画面。
func _restore_original_visuals() -> void:
	_ba.back_ground.material = _orig_bg_mat
	_ba.player_terrain.material = _orig_player_terrain_mat
	_ba.enemy_terrain.material = _orig_enemy_terrain_mat
	for sprite: AnimatedSprite2D in [_ba.player_anim, _ba.enemy_anim]:
		var mat := sprite.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("weather_strength", 0.0)
			mat.set_shader_parameter("weather_tint", Color(1, 1, 1, 0))
			mat.set_shader_parameter("weather_rim", Color(1, 1, 1, 0))
	_set_layers_visible(false)


## 统一切换天气叠加节点的可见性。
func _set_layers_visible(state: bool) -> void:
	if _far_layer != null:
		_far_layer.visible = state
	if _near_layer != null:
		_near_layer.visible = state
	if _ground_fx != null and not state:
		_ground_fx.visible = false


## 根据参战方所在平台干湿与积雪状态判定是否产生水花或雪尘。
func _surface_burst_kind(is_player: bool) -> int:
	var env := _player_env if is_player else _enemy_env
	var snow := float(_last_render_state.get("snow_cover", 0.0)) * float(env.snow_cover_scale)
	var wet := float(_last_render_state.get("wetness", 0.0)) * float(env.puddle_scale)
	if wet >= 0.22 and wet >= snow:
		return 1
	if snow >= 0.22:
		return 2
	return 0


## 计算参战角色在 240×160 战斗画面中的归一化屏幕坐标。
func _actor_screen_uv(anchor: Marker2D) -> Vector2:
	var cam_pos: Vector2 = _ba.battle_camera.position
	var bf_pos: Vector2 = _ba.battlefield.position
	var local_pos: Vector2 = cam_pos + bf_pos + anchor.position
	return ((local_pos + HALF_VIEW) / VIEW_SIZE).clamp(Vector2.ZERO, Vector2.ONE)


## 构造铺满 240×160 战斗视野的鼠标穿透 ColorRect 遮罩层。
func _make_veil(node_name: String, mat: ShaderMaterial) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = node_name
	rect.position = -HALF_VIEW
	rect.size = VIEW_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = mat
	return rect
