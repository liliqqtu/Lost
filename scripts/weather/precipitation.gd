extends Node2D

## 固定随机种子，切换天气后仍能比较同一时刻的雨滴和雪花位置。
var _extent: Vector2
var _lamps: Array[Vector2]
var _points := PackedVector2Array()
var _phase := PackedFloat32Array()
var _depth := PackedFloat32Array()
var _mode := 0
var _power := 1.0
var _time := 0.0


## 预先生成世界坐标、深度与时间偏移，不为粒子单独创建节点。
func setup(extent: Vector2, lamps: Array[Vector2]) -> void:
	_extent = extent
	_lamps = lamps
	var rng := RandomNumberGenerator.new()
	rng.seed = 147
	for i in ceili(extent.x * extent.y / 122.0):
		_points.append(Vector2(rng.randf() * extent.x, rng.randf() * extent.y))
		_phase.append(rng.randf())
		_depth.append(rng.randf())


## 切换预设时即便时钟暂停也要清空旧画面。
func set_weather(mode: int, intensity: float, clock: float) -> void:
	if mode == _mode and is_equal_approx(intensity, _power):
		advance(clock)
		return
	_mode = mode
	_power = intensity
	_time = clock
	queue_redraw()


## 雨线需要更快的刷新频率，慢速浮尘和雪花限制在每秒 30 帧。
func advance(clock: float) -> void:
	if _mode == 4:
		return
	if _mode not in [3, 6] and clock - _time < 1.0 / 30.0:
		return
	_time = clock
	queue_redraw()


## 在同一图层按天气密度绘制，不让雨雪覆盖地形面板和光标。
func _draw() -> void:
	if _mode == 0 or _mode == 4:
		return
	var density: float = [0.0, 0.12, 0.07, 0.88, 0.0, 0.58, 0.75][_mode]
	if _mode == 2:
		for lamp in _lamps:
			draw_rect(Rect2(lamp - Vector2.ONE, Vector2(3, 3)), Color(1, 0.51, 0.08, 0.42 * _power))
			draw_rect(Rect2(lamp, Vector2.ONE), Color(1, 0.97, 0.6, minf(_power, 1.0)))
	for i in mini(_points.size(), roundi(_points.size() * density * _power * 122.0 / 175.0)):
		var d := _depth[i]
		var phase := _phase[i]
		if _mode in [3, 6]:
			_rain(_points[i], d, phase)
		elif _mode == 5:
			_snow(_points[i], d, phase)
		else:
			_mote(_points[i], d, phase)


## 每滴雨共用一个落点与飞行周期。雨尾消失后在该处溅起两点水花。
func _rain(base: Vector2, d: float, phase: float) -> void:
	var cycle := _time * (1.65 + d * 1.25) + phase
	var t := fposmod(cycle, 1.0)
	var end := (base + floorf(cycle) * Vector2(73.0, 37.0)).posmodv(_extent).floor()
	var ink := Color(0.93, 0.98, 1.0, 0.23 + d * 0.59)
	if t < 0.79:
		var head := end + Vector2(21.0, -105.0) * (1.0 - t / 0.79)
		head = head.posmodv(_extent).floor()
		var length := 2 + roundi(d * 5.0)
		var tip := mini(length, 3)
		draw_rect(Rect2(head - Vector2(0, tip), Vector2(1, tip)), ink)
		if length > 3:
			ink.a *= 0.65
			draw_rect(Rect2(head + Vector2(1, -length), Vector2(1, length - 3)), ink)
	elif d > 0.45:
		var spread := roundf((t - 0.79) * 10.0)
		ink.a *= (1.0 - t) * 3.8
		for side in [-1, 1]:
			draw_rect(Rect2(end + Vector2(side * spread, -1 if spread == 1 else 0), Vector2.ONE), ink)


## 远雪缓慢下降，近雪受横风摆动，少量大雪片带一像素高光。
func _snow(base: Vector2, d: float, phase: float) -> void:
	var gust := sin(_time * 1.3 + phase * TAU)
	var offset := Vector2(-_time * (5.0 + d * 5.0) + gust * (3.0 + 5.0 * d), _time * (10.0 + 21.0 * d))
	var point := (base + offset).posmodv(_extent).floor()
	draw_rect(Rect2(point, Vector2.ONE), Color(1, 1, 1, 0.46 + d * 0.54))
	if d > 0.73:
		draw_rect(Rect2(point - Vector2.ONE, Vector2(3, 3)), Color(1, 1, 1, 0.19))
		draw_rect(Rect2(point + Vector2.LEFT, Vector2.ONE), Color(1, 1, 1, 0.65))
		draw_rect(Rect2(point + Vector2.DOWN, Vector2.ONE), Color(1, 1, 1, 0.52))


## 日光中的尘埃上浮，夜间萤光在原地盘旋。
func _mote(base: Vector2, d: float, phase: float) -> void:
	var t := _time * (0.9 + d) + phase * TAU
	var offset := Vector2(5.0 * sin(t), 3.0 * cos(t * 0.75))
	if _mode == 1:
		offset += Vector2(2, -3) * _time
	var point := (base + offset).posmodv(_extent).floor()
	var glow := Color(1, 0.98, 0.67, 0.85 * pow(0.5 + 0.5 * sin(t * 1.5), 2.0))
	draw_rect(Rect2(point, Vector2.ONE), glow)
	if _mode == 2:
		glow.a *= 0.18
		draw_rect(Rect2(point - Vector2.ONE, Vector2(3, 3)), glow)
