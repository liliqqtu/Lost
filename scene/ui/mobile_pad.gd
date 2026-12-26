extends Control

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 以游戏画面中心为局部原点，绘制与命中共用同一组尺寸。
const GAME := Vector2(240, 160)
const LANE := 52.0
const DIRECTIONS := [&"ui_right", &"ui_down", &"ui_left", &"ui_up"]
static var INK := UI.PACK.colors.pad_ink
static var GOLD := UI.PACK.colors.pad_gold
static var LIGHT := UI.PACK.colors.pad_light
static var STEEL := UI.PACK.colors.pad_steel
static var EDGE := UI.PACK.colors.pad_edge
static var HOT := UI.PACK.colors.pad_hot

var cross: Vector2
var centers: Dictionary[StringName, Vector2]
var _down: Dictionary[StringName, bool] = {}


## 宽屏沿用 keep 的居中画面。留白不足时等比缩小，输出宽高始终为整数 3:2。
static func game_frame(safe: Rect2i) -> Rect2i:
	var zoom := minf(safe.size.x / (GAME.x + 2.0 * LANE), safe.size.y / GAME.y)
	var extent := Vector2i(3, 2) * maxi(1, floori(zoom * GAME.y / 2.0))
	return Rect2i(safe.get_center() - extent / 2, extent)


## 让左右拇指贴近屏幕边缘，超宽屏上也不需要向画面中心伸手。
func arrange(frame: Rect2i, safe: Rect2i) -> void:
	position = Vector2(frame.get_center())
	scale = Vector2.ONE * (frame.size.y / GAME.y)
	var half_width := safe.size.x * 0.5 / scale.x
	var side := half_width - minf(34.0, (half_width - GAME.x * 0.5) * 0.5)
	cross = Vector2(-side, 26)
	centers = {
		&"start": Vector2(-side, -28), &"R": Vector2(side, -28),
		&"yes": Vector2(side + 9, 13), &"no": Vector2(side - 9, 38)
	}
	queue_redraw()


## 十字键中心留出回中区，允许先落指、再滑向需要的方向。
func on_cross(point: Vector2) -> bool:
	return point.distance_squared_to(cross) <= 25.0 * 25.0


## 方向取偏移量最大的轴，按钮的触区略大于可见轮廓。
func action_at(point: Vector2) -> StringName:
	if on_cross(point):
		var delta := point - cross
		if delta.length_squared() < 16.0:
			return &""
		if absf(delta.x) > absf(delta.y):
			return &"ui_right" if delta.x > 0 else &"ui_left"
		return &"ui_down" if delta.y > 0 else &"ui_up"
	for action in centers:
		var distance := (point - centers[action]).abs()
		if action == &"start" or action == &"R":
			if distance.x <= 21.0 and distance.y <= 11.0:
				return action
		elif distance.length_squared() <= 15.0 * 15.0:
			return action
	return &""


## 只在按键变化时重建图形，按下反馈不依赖菜单焦点。
func set_pressed(action: StringName, pressed: bool) -> void:
	_down[action] = pressed
	queue_redraw()


## 手柄使用深蓝底与金边，红色确认键和蓝色返回键与方向键分区。
func _draw() -> void:
	for side: int in [-1, 1]:
		var x := cross.x * side
		for y in [-60, 62]:
			var center := Vector2(x, y)
			draw_line(center - Vector2(16, 0), center + Vector2(16, 0), UI.PACK.colors.pad_line, 0.4, true)
			_diamond(center, 2.1, GOLD)
			_diamond(center, 1.3, INK)
	_draw_cross()
	_draw_pill(&"start", "START")
	_draw_pill(&"R", "R")
	_draw_button(&"no", "B", UI.PACK.colors.pad_b)
	_draw_button(&"yes", "A", UI.PACK.colors.pad_a)


## 绘制两侧分隔线的菱形铆钉。
func _diamond(center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for direction in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		points.append(center + direction * radius)
	draw_colored_polygon(points, color)


## 四向共用一块底座，每个方向单独高亮。
func _draw_cross() -> void:
	draw_circle(cross, 23.5, UI.PACK.colors.pad_rim, true, -1, true)
	draw_circle(cross, 23, UI.PACK.colors.pad_base, true, -1, true)
	for i in 4:
		draw_set_transform(cross, i * PI / 2.0)
		var active: bool = _down.get(DIRECTIONS[i], false)
		var face := PackedVector2Array([Vector2(6, -7), Vector2(18, -7), Vector2(20, -5),
			Vector2(20, 5), Vector2(18, 7), Vector2(6, 7)])
		draw_colored_polygon(face, HOT if active else STEEL)
		draw_polyline(face, LIGHT if active else EDGE, 0.6, true)
		draw_colored_polygon(PackedVector2Array([Vector2(16.5, 0), Vector2(11, -3.5), Vector2(11, 3.5)]), LIGHT)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(cross - Vector2(7, 7), Vector2(14, 14)), STEEL)
	draw_circle(cross, 4.7, UI.PACK.colors.pad_center, true, -1, true)
	_diamond(cross, 1.6, GOLD)


## START 与 R 使用相同的长圆形肩键，保证两边的可触宽度。
func _draw_pill(action: StringName, caption: String) -> void:
	var center := centers[action]
	var active: bool = _down.get(action, false)
	var style := StyleBoxFlat.new()
	style.bg_color = HOT if active else UI.PACK.colors.pad_key
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.anti_aliasing_size = 0.25
	draw_style_box(style, Rect2(center - Vector2(19, 9), Vector2(38, 18)))
	_caption(center, caption, 7 if action == &"start" else 10)


## A、B 按下时下沉并点亮外环，抬起后恢复。
func _draw_button(action: StringName, caption: String, color: Color) -> void:
	var center := centers[action]
	var active: bool = _down.get(action, false)
	draw_circle(center, 13.4, LIGHT if active else GOLD, true, -1, true)
	draw_circle(center, 12.7, INK, true, -1, true)
	if not active:
		center.y -= 1.0
	draw_circle(center, 11.4, color.lightened(0.3) if active else color, true, -1, true)
	draw_arc(center, 10.4, PI * 1.15, PI * 1.85, 24, Color(1, 1, 1, 0.38), 0.6, true)
	_caption(center, caption, 13)


## 使用矢量字体按物理分辨率绘制，避免项目像素字库缩放后字母模糊。
func _caption(center: Vector2, caption: String, height: int) -> void:
	var font := ThemeDB.fallback_font
	var pixels := roundi(height * scale.y)
	# 仅有大写拉丁字母，按大写字高居中，避开后备字体首次绘制时未初始化的度量值。
	var baseline := roundf(pixels * 0.36)
	draw_set_transform(center, 0.0, scale.inverse())
	draw_string(font, Vector2(-20 * scale.x, baseline), caption, HORIZONTAL_ALIGNMENT_CENTER, 40 * scale.x, pixels, LIGHT)
	draw_set_transform(Vector2.ZERO)
