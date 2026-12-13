extends Node2D
class_name BattlePrecipitation

## 战斗特写批量粒子与地表水花/雪尘绘制器。严禁为单粒雨雪创建节点，全程使用单次 _draw 批绘制。

enum LayerRole {
	FAR,
	NEAR,
	GROUND,
}

const VIEW_SIZE := Vector2(240.0, 160.0)
const HALF_VIEW := Vector2(120.0, 80.0)

var role := LayerRole.FAR
var _points := PackedVector2Array()
var _phase := PackedFloat32Array()
var _depth := PackedFloat32Array()

var _active := false
var _clock := 0.0
var _last_draw_clock := -1.0
var _last_state_sig := PackedFloat32Array()
var _camera_offset := 0.0
var _scene_top_y := -72.0
var _scene_bottom_y := 24.0
var _near_bottom_y := 36.0

# 各类天气有效权重（已结合地形环境适配）。
var _rain_far := 0.0
var _rain_near := 0.0
var _rain_splash := 0.0
var _snow_far := 0.0
var _snow_near := 0.0
var _mote_power := 0.0
var _firefly_power := 0.0
var _ember_power := 0.0
var _leaf_power := 0.0
var _wind_scale := 1.0

# 地表平台参考坐标（仅 GROUND 层使用）。
var _player_platform := Vector2(40.0, 22.0)
var _enemy_platform := Vector2(-40.0, 22.0)
var _player_splash_scale := 1.0
var _enemy_splash_scale := 1.0

# 行动溅水与落雪粉尘短时粒子池（结构字典数组，上限 48 个）。
var _bursts: Array[Dictionary] = []


## 初始化固定随机种子的基础粒子分布，确保同一时刻不同运行结果一致。
func setup(p_role: LayerRole) -> void:
	role = p_role
	var rng := RandomNumberGenerator.new()
	rng.seed = 313 + int(p_role) * 97
	var count := 130 if p_role == LayerRole.FAR else (82 if p_role == LayerRole.NEAR else 44)
	_points.clear()
	_phase.clear()
	_depth.clear()
	for i in count:
		_points.append(Vector2(rng.randf() * VIEW_SIZE.x, rng.randf() * VIEW_SIZE.y))
		_phase.append(rng.randf())
		_depth.append(rng.randf())


## 更新当前渲染状态、场景裁切边界与环境适配参数。
func update_state(render_state: Dictionary, env: Dictionary, bounds: Dictionary,
		cam_offset: float, player_env: Dictionary, enemy_env: Dictionary) -> void:
	_active = bool(render_state.get("active", false))
	_clock = float(render_state.get("clock", 0.0))
	_camera_offset = cam_offset
	_scene_top_y = float(bounds.get("top_px", 8.0)) - HALF_VIEW.y
	_scene_bottom_y = float(bounds.get("bottom_px", 104.0)) - HALF_VIEW.y
	_near_bottom_y = minf(float(bounds.get("bottom_px", 104.0)) + 12.0, 116.0) - HALF_VIEW.y

	var sky: Vector4 = render_state.get("sky", Vector4.ZERO)
	var front: Vector2 = render_state.get("front", Vector2.ZERO)
	var night: float = float(render_state.get("night", 0.0))
	var evening: float = float(render_state.get("evening", 0.0))
	var outdoor: float = float(env.get("outdoor", 1.0))

	# 雨雾下适度协调雨量，避免雾气与密雨叠加后画面发白。
	var rain_weight := sky.z + front.y * 0.72
	var rain_scale: float = float(env.get("rain_scale", 1.0))
	var snow_scale: float = float(env.get("snow_scale", 1.0))
	var splash_scale: float = float(env.get("splash_scale", 1.0))

	_rain_far = rain_weight * rain_scale
	_rain_near = rain_weight * rain_scale * (1.0 - 0.15 * front.y)
	_rain_splash = (sky.z + front.y * 0.85) * splash_scale
	_snow_far = front.x * snow_scale
	_snow_near = front.x * snow_scale
	_wind_scale = float(env.get("wind_scale", 1.0))

	var sun_presence := sky.x + 0.55 * evening * (1.0 - night)
	_mote_power = sun_presence * float(env.get("mote_scale", 1.0))
	_firefly_power = maxf(sky.y, night * (sky.x + sky.w + sky.z * 0.25 + 0.5)) * float(env.get("firefly_scale", 1.0)) * outdoor
	_ember_power = maxf(sky.y, night) * float(env.get("indoor_lamp", 0.0)) * (1.0 - outdoor)
	_leaf_power = float(env.get("leaf_drift", 0.0)) * outdoor * (sky.x + 0.65 * sky.w + 0.5 * sky.z + 0.5 * front.y)

	_player_splash_scale = float(player_env.get("splash_scale", splash_scale))
	_enemy_splash_scale = float(enemy_env.get("splash_scale", splash_scale))

	var has_content := _has_visible_particles()
	visible = _active and has_content
	if not visible:
		_last_state_sig.clear()
		queue_redraw()
		return
	var sig := PackedFloat32Array([
		_rain_far, _rain_near, _rain_splash, _snow_far, _snow_near,
		_mote_power, _firefly_power, _ember_power, _leaf_power,
		_camera_offset, _scene_top_y, _scene_bottom_y,
		_player_platform.x, _enemy_platform.x, _player_splash_scale, _enemy_splash_scale
	])
	var state_changed := sig != _last_state_sig
	var min_interval := 0.0 if (_rain_far > 0.01 or _rain_near > 0.01 or _rain_splash > 0.01 or not _bursts.is_empty()) else (1.0 / 30.0)
	if state_changed or _last_draw_clock < 0.0 or absf(_clock - _last_draw_clock) >= min_interval:
		_last_state_sig = sig
		_last_draw_clock = _clock
		queue_redraw()


## 更新战斗地面平台坐标（仅 GROUND 层在战斗期间每帧同步）。
func set_platforms(player_pos: Vector2, enemy_pos: Vector2) -> void:
	_player_platform = player_pos
	_enemy_platform = enemy_pos


## 在单位脚下发射短时溅水或雪尘粒子脉冲（kind: 1=溅水, 2=雪尘）。
func emit_burst(origin: Vector2, kind: int, intensity := 1.0) -> void:
	if role != LayerRole.GROUND or not _active or kind <= 0:
		return
	var count := clampi(roundi(6.0 * intensity), 3, 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec()) ^ int(origin.x * 13.0)
	for i in count:
		if _bursts.size() >= 48:
			_bursts.pop_front()
		var side := -1.0 if (i % 2 == 0) else 1.0
		var speed_x := side * rng.randf_range(10.0, 34.0) * (0.8 + 0.3 * intensity)
		var speed_y := -rng.randf_range(24.0, 52.0) if kind == 1 else -rng.randf_range(8.0, 22.0)
		var life := rng.randf_range(0.18, 0.28) if kind == 1 else rng.randf_range(0.24, 0.38)
		_bursts.append({
			"pos": origin + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-2.0, 2.0)),
			"vel": Vector2(speed_x, speed_y),
			"kind": kind,
			"age": 0.0,
			"life": life,
			"floor_y": origin.y + rng.randf_range(-1.0, 3.0),
		})
	visible = true
	queue_redraw()


## 推进地面短时溅水与雪尘爆发动画的物理位移。
func step_bursts(delta: float, is_paused: bool) -> void:
	if role != LayerRole.GROUND or is_paused or _bursts.is_empty():
		return
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b.age = float(b.age) + delta
		if float(b.age) >= float(b.life):
			_bursts.remove_at(i)
			continue
		var pos: Vector2 = b.pos
		var vel: Vector2 = b.vel
		if int(b.kind) == 1:
			vel.y += 165.0 * delta
			pos += vel * delta
			if pos.y > float(b.floor_y):
				pos.y = float(b.floor_y)
				vel.y = 0.0
		else:
			vel *= maxf(0.0, 1.0 - 2.4 * delta)
			pos += vel * delta
		b.pos = pos
		b.vel = vel
	queue_redraw()


## 清空瞬态水花与雪尘缓冲，在复用或关闭战斗场景时调用。
func clear_bursts() -> void:
	_bursts.clear()
	_last_draw_clock = -1.0
	_last_state_sig.clear()
	queue_redraw()


## 检查当前图层是否存在需要绘制的天气粒子。
func _has_visible_particles() -> bool:
	if role == LayerRole.FAR:
		return _rain_far > 0.01 or _snow_far > 0.01 or _mote_power > 0.01 or _firefly_power > 0.01 or _ember_power > 0.01 or _leaf_power > 0.01
	if role == LayerRole.NEAR:
		return _rain_near > 0.01 or _snow_near > 0.01 or _mote_power > 0.01 or _firefly_power > 0.01 or _leaf_power > 0.01
	return _rain_splash > 0.01 or not _bursts.is_empty()


## 批量执行对应景深图层的像素级粒子绘制。
func _draw() -> void:
	if not _active:
		return
	if role == LayerRole.GROUND:
		_draw_ground_splashes()
		_draw_bursts()
		return
	var is_far := role == LayerRole.FAR
	var bottom_y := _scene_bottom_y if is_far else _near_bottom_y
	var height := maxf(16.0, bottom_y - _scene_top_y)

	if (is_far and _rain_far > 0.01) or (not is_far and _rain_near > 0.01):
		var rp := _rain_far if is_far else _rain_near
		var count := mini(_points.size(), roundi(_points.size() * minf(rp, 1.5) * (0.78 if is_far else 0.56)))
		for i in count:
			_draw_rain_streak(_points[i], _depth[i], _phase[i], is_far, bottom_y, height, rp)

	if (is_far and _snow_far > 0.01) or (not is_far and _snow_near > 0.01):
		var sp := _snow_far if is_far else _snow_near
		var count := mini(_points.size(), roundi(_points.size() * minf(sp, 1.5) * (0.62 if is_far else 0.45)))
		for i in count:
			_draw_snowflake(_points[i], _depth[i], _phase[i], is_far, bottom_y, height, sp)

	if _mote_power > 0.01:
		var count := mini(_points.size(), roundi(_points.size() * minf(_mote_power, 1.4) * (0.14 if is_far else 0.10)))
		for i in count:
			_draw_mote(_points[i], _depth[i], _phase[i], is_far, bottom_y, height, _mote_power)

	if _firefly_power > 0.01:
		var count := mini(_points.size(), roundi(_points.size() * minf(_firefly_power, 1.4) * (0.14 if is_far else 0.09)))
		for i in count:
			_draw_firefly(_points[i], _depth[i], _phase[i], is_far, bottom_y, height, _firefly_power)

	if is_far and _ember_power > 0.01:
		var count := mini(_points.size(), roundi(_points.size() * minf(_ember_power, 1.2) * 0.10))
		for i in count:
			_draw_indoor_ember(_points[i], _depth[i], _phase[i], bottom_y, height, _ember_power)

	if _leaf_power > 0.01:
		var count := mini(_points.size(), roundi(_points.size() * minf(_leaf_power, 1.4) * (0.09 if is_far else 0.07)))
		for i in count:
			_draw_leaf(_points[i], _depth[i], _phase[i], is_far, bottom_y, height, _leaf_power)


## 将局部随机位置映射到屏幕水平坐标与场景垂直有效带内。
func _wrap_point(pos: Vector2, height: float) -> Vector2:
	var x := fposmod(pos.x + _camera_offset, VIEW_SIZE.x) - HALF_VIEW.x
	var y := _scene_top_y + fposmod(pos.y, height)
	return Vector2(floorf(x), floorf(y))


## 绘制不同景深与风偏倾角的斜向雨丝。
func _draw_rain_streak(base: Vector2, d: float, phase: float, is_far: bool,
		_bottom_y: float, height: float, power: float) -> void:
	var speed_y := (92.0 + d * 36.0) if is_far else (158.0 + d * 54.0)
	var wind_x := (-22.0 - d * 10.0 if is_far else -34.0 - d * 14.0) * _wind_scale
	var pos := _wrap_point(base + Vector2(wind_x, speed_y) * _clock + Vector2(phase * 19.0, 0.0), height)
	var length := (2 + roundi(d * 2.0)) if is_far else (4 + roundi(d * 3.0))
	var alpha := ((0.18 + d * 0.22) if is_far else (0.36 + d * 0.30)) * clampf(power, 0.25, 1.1)
	var col := Color(0.90, 0.96, 1.0, alpha)
	var dx := -1.0 if _wind_scale > 0.1 else 0.0
	var tip := mini(length, 3)
	if pos.y - float(length) < _scene_top_y:
		return
	draw_rect(Rect2(pos - Vector2(0.0, float(tip)), Vector2(1.0, float(tip))), col)
	if length > 3:
		col.a *= 0.65
		draw_rect(Rect2(pos + Vector2(-dx, -float(length)), Vector2(1.0, float(length - 3))), col)


## 绘制远景细雪与近景飘摇雪花。
func _draw_snowflake(base: Vector2, d: float, phase: float, is_far: bool,
		_bottom_y: float, height: float, power: float) -> void:
	var gust := sin(_clock * 1.4 + phase * TAU) * (2.5 + 4.5 * d) * maxf(_wind_scale, 0.25)
	var vx := -(5.0 + (4.0 if is_far else 9.0) * d) * _wind_scale
	var vy := (11.0 + 11.0 * d) if is_far else (20.0 + 18.0 * d)
	var pos := _wrap_point(base + Vector2(vx * _clock + gust, vy * _clock), height)
	var alpha := ((0.36 + d * 0.34) if is_far else (0.52 + d * 0.44)) * clampf(power, 0.3, 1.05)
	var core := Color(0.96, 0.99, 1.0, alpha)
	draw_rect(Rect2(pos, Vector2.ONE), core)
	if not is_far and d > 0.72:
		var halo := Color(0.92, 0.97, 1.0, alpha * 0.28)
		draw_rect(Rect2(pos - Vector2.ONE, Vector2(3.0, 3.0)), halo)
		draw_rect(Rect2(pos + Vector2.LEFT, Vector2.ONE), Color(1.0, 1.0, 1.0, alpha * 0.68))
		draw_rect(Rect2(pos + Vector2.DOWN, Vector2.ONE), Color(1.0, 1.0, 1.0, alpha * 0.56))


## 绘制日光下的金色浮尘。
func _draw_mote(base: Vector2, d: float, phase: float, is_far: bool,
		_bottom_y: float, height: float, power: float) -> void:
	var t := _clock * (0.8 + 0.7 * d) + phase * TAU
	var drift := Vector2(5.0 * sin(t) + _clock * 2.5, 3.0 * cos(t * 0.75) - _clock * 3.2)
	var pos := _wrap_point(base + drift, height)
	var pulse := pow(0.5 + 0.5 * sin(t * 1.6), 2.0)
	var alpha := (0.48 if is_far else 0.74) * pulse * clampf(power, 0.25, 1.1)
	draw_rect(Rect2(pos, Vector2.ONE), Color(1.0, 0.97, 0.66, alpha))


## 绘制月夜低空盘旋的萤火微光。
func _draw_firefly(base: Vector2, d: float, phase: float, is_far: bool,
		_bottom_y: float, height: float, power: float) -> void:
	var t := _clock * (0.85 + 0.65 * d) + phase * TAU
	var band_h := height * 0.56
	var local_y := height - band_h + fposmod(base.y + 4.0 * cos(t * 0.7), band_h)
	var local_x := base.x + 7.0 * sin(t) + _clock * 1.5
	var pos := _wrap_point(Vector2(local_x, local_y), height)
	var pulse := pow(0.5 + 0.5 * sin(t * 1.9), 2.0)
	var alpha := (0.65 if is_far else 0.90) * pulse * clampf(power, 0.25, 1.1)
	var core := Color(0.86, 1.0, 0.58, alpha)
	draw_rect(Rect2(pos, Vector2.ONE), core)
	draw_rect(Rect2(pos - Vector2.ONE, Vector2(3.0, 3.0)), Color(0.75, 0.96, 0.45, alpha * 0.22))


## 绘制室内夜间壁炉/火把上升微粒。
func _draw_indoor_ember(base: Vector2, d: float, phase: float,
		_bottom_y: float, height: float, power: float) -> void:
	var t := _clock * (1.1 + 0.8 * d) + phase * TAU
	var pos := _wrap_point(base + Vector2(3.0 * sin(t), -_clock * (6.0 + 5.0 * d)), height)
	var pulse := 0.4 + 0.6 * pow(0.5 + 0.5 * sin(t * 2.1), 2.0)
	var col := Color(1.0, 0.74, 0.28, 0.65 * pulse * clampf(power, 0.2, 1.0))
	draw_rect(Rect2(pos, Vector2.ONE), col)


## 绘制森林环境下的微风落叶。
func _draw_leaf(base: Vector2, d: float, phase: float, is_far: bool,
		_bottom_y: float, height: float, power: float) -> void:
	var t := _clock * 1.5 + phase * TAU
	var drift := Vector2(-_clock * (14.0 + 10.0 * d) + 6.0 * sin(t), _clock * (10.0 + 7.0 * d) + 3.0 * cos(t * 1.4))
	var pos := _wrap_point(base + drift, height)
	var alpha := (0.55 if is_far else 0.82) * clampf(power, 0.3, 1.0)
	var col := Color(0.52, 0.76, 0.36, alpha) if int(phase * 10.0) % 2 == 0 else Color(0.82, 0.68, 0.32, alpha)
	draw_rect(Rect2(pos, Vector2(2.0, 1.0)), col)


## 在战斗地形平台上表面绘制周期性落雨小水花。
func _draw_ground_splashes() -> void:
	if _rain_splash <= 0.01:
		return
	for side in range(2):
		var scale := _player_splash_scale if side == 0 else _enemy_splash_scale
		if scale <= 0.01:
			continue
		var center := _player_platform if side == 0 else _enemy_platform
		var count := mini(_points.size() / 2, roundi(14.0 * clampf(_rain_splash * scale, 0.1, 1.6)))
		for i in count:
			var idx := i * 2 + side
			var cyc := _clock * (2.1 + _depth[idx] * 1.1) + _phase[idx] * 4.0
			var frac := fposmod(cyc, 1.0)
			if frac > 0.38:
				continue
			var slot := floorf(cyc)
			var rx := fposmod(_points[idx].x + slot * 31.0, 62.0) - 31.0
			var ry := fposmod(_points[idx].y + slot * 17.0, 16.0) - 10.0
			# 根据平台梯形斜边裁切，确保水花落在台面内。
			if side == 0 and rx > 10.0 + (ry + 12.0) * 0.9:
				continue
			if side == 1 and rx < -10.0 - (ry + 12.0) * 0.9:
				continue
			var p := (center + Vector2(rx, ry)).floor()
			var spread := roundf(frac * 6.0)
			var alpha := (1.0 - frac / 0.38) * 0.78 * clampf(_rain_splash * scale, 0.2, 1.0)
			var col := Color(0.90, 0.97, 1.0, alpha)
			draw_rect(Rect2(p + Vector2(-spread, -1.0 if spread >= 1.0 else 0.0), Vector2.ONE), col)
			draw_rect(Rect2(p + Vector2(spread, -1.0 if spread >= 1.0 else 0.0), Vector2.ONE), col)


## 绘制单位移动、着陆、受击或闪避激发的地面水花与雪尘爆发。
func _draw_bursts() -> void:
	for b in _bursts:
		var t := clampf(float(b.age) / maxf(float(b.life), 0.01), 0.0, 1.0)
		var alpha := (1.0 - t) * 0.92
		var p := (b.pos as Vector2).floor()
		if int(b.kind) == 1:
			draw_rect(Rect2(p, Vector2.ONE), Color(0.88, 0.97, 1.0, alpha))
		else:
			var col := Color(0.94, 0.98, 1.0, alpha * 0.85)
			draw_rect(Rect2(p, Vector2(2.0 if t < 0.5 else 1.0, 1.0)), col)
