extends Node2D

## 试验场用的屏幕特效。地图人物用原帧和阵营材质，交接后由战斗舞台绘制。
var units: Array[Unit]
var doubles: Array[Sprite2D] = []
var feet: Array[Vector2] = []
var view := Vector2(240, 160)
var focus := 0.0
var jump := 0.0
var waiting := false
var idle := true
var pulse := 0.0
var _glints := Node2D.new()


## 弧顶的交接光和落地烟尘覆盖离屏舞台，收幅遮罩留在舞台下面。
func _ready() -> void:
	_glints.z_index = 3
	_glints.draw.connect(_draw_glints)
	add_child(_glints)


## 标出测试中的交战双方。
func mark(pair: Array[Unit]) -> void:
	units = pair
	idle = true
	focus = 0.0
	jump = 0.0
	_glints.queue_redraw()
	queue_redraw()


## 用实时投影获取脚底位置，避免写死镜头在地图中心的假设。
func map_foot(unit: Unit) -> Vector2:
	return unit.get_global_transform_with_canvas() * Vector2(8, 15)


## 从当前地图动画复制一帧，原单位留在地图格上供天气和镜头查询。
func lift() -> void:
	idle = false
	feet.clear()
	for unit in units:
		var src := unit.get_node("MapSprite2D") as AnimatedSprite2D
		var copy := Sprite2D.new()
		copy.z_index = 2
		copy.texture = src.sprite_frames.get_frame_texture(src.animation, src.frame)
		copy.material = src.material
		copy.centered = src.centered
		copy.offset = src.offset + src.position - Vector2(8, 15)
		copy.flip_h = src.flip_h
		copy.position = map_foot(unit)
		add_child(copy)
		feet.append(copy.position)
		doubles.append(copy)
		unit.hide()


## 小跳遵循抛物线，交接点以同一条轨迹延续到战斗角色脚下。
func pose(points: Array[Vector2], zoom: float, t: float, flight: float) -> void:
	focus = t
	jump = flight
	for i in doubles.size():
		var copy := doubles[i]
		copy.visible = flight < 0.46
		copy.position = points[i].round()
		copy.scale = Vector2.ONE * zoom * (1.0 + 0.19 * flight)
		feet[i] = copy.position
	_glints.queue_redraw()
	queue_redraw()


## 还原地图显示，不修改单位 HP、库存、行动或格坐标。
func restore() -> void:
	for copy in doubles:
		copy.queue_free()
	doubles.clear()
	for unit in units:
		unit.show()
	waiting = false
	hide()


## 标记闪动以及较慢机器上等候加载时的动效。
func _process(delta: float) -> void:
	pulse += delta * 6.0
	if idle or waiting:
		queue_redraw()


## 绘制双侧选中角标。
func _brackets(point: Vector2, color: Color) -> void:
	var radius := 9 + roundi(sin(pulse))
	for x in [-1, 1]:
		for y in [-1, 1]:
			var corner := point + Vector2(x, y) * radius
			draw_line(corner, corner - Vector2(4 * x, 0), color, 1.0)
			draw_line(corner, corner - Vector2(0, 4 * y), color, 1.0)


## 暗场和收幅先压低周围地图的对比度，让双方单位保持亮色。
func _draw() -> void:
	if idle:
		for i in units.size():
			_brackets(map_foot(units[i]) - Vector2(0, 7), Color("#ffb492") if i == 0 else Color("#fff0a6"))
		return
	var curtain := focus * (1.0 - smoothstep(0.2, 0.73, jump))
	draw_rect(Rect2(Vector2.ZERO, view), Color(0.025, 0.045, 0.105, curtain * 0.60))
	var height := roundf(23.0 * curtain)
	for y in [0.0, view.y - height]:
		draw_rect(Rect2(0, y, view.x, height), Color(0.032, 0.045, 0.09, 0.95 * curtain))
	if waiting:
		for i in 3:
			draw_rect(Rect2(114 + i * 5, 138, 2, 2), Color(1, 0.9, 0.67, 0.5 + sin(pulse - i) * 0.45))


## 仅在换帧附近短暂扫过角色，落地时两组碎屑向外抛出。
func _draw_glints() -> void:
	if idle:
		return
	var glow := 1.0 - smoothstep(0.01, 0.18, absf(jump - 0.46))
	for i in feet.size():
		var center := feet[i] - Vector2(0, 14)
		if glow > 0.0:
			var ink := Color(1.0, 0.94, 0.69, glow * 0.88)
			var direction := Vector2(1 if i == 0 else -1, -0.44)
			_glints.draw_circle(center, 16, Color(1.0, 0.82, 0.45, glow * 0.25))
			_glints.draw_line(center - direction * 26 * glow, center + direction * 26 * glow, ink, 2)
			_glints.draw_line(center - Vector2(0, 13) * glow, center + Vector2(0, 13) * glow, ink, 1)
			_glints.draw_circle(center, 6.0 * glow, ink)
		if jump > 0.81:
			var t := (jump - 0.81) / 0.19
			for n in 6:
				var dx := (-1 if n % 2 else 1) * (6 + t * (7 + n))
				var dy := -4.0 * t * (1.0 - t) * (3 + n)
				var point := feet[i] + Vector2(dx, dy)
				_glints.draw_rect(Rect2(point.round(), Vector2(2, 1)), Color(1, 0.95, 0.73, 1.0 - t))
