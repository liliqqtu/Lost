extends Node2D

## 在剧情目标格绘制闪动的地图标记。标记的显示与位置由关卡规则管理。

var rules: RefCounted
var marker := ""
var flag := ""
var required_progress := {}
var wave := 0.0

func _process(delta: float) -> void:
	visible = not rules.progress.get(flag, false)
	for key in required_progress:
		if rules.progress.get(key) != required_progress[key]:
			visible = false
			break
	if visible and marker != "boat":
		wave = fmod(wave + delta * 1.8, 1.0)
		queue_redraw()

func _draw() -> void:
	if marker == "boat":
		var hull := PackedVector2Array([Vector2(3, -12), Vector2(11, -8), Vector2(12, 10), Vector2(7, 15),
			Vector2(1, 10), Vector2(0, -8)])
		draw_colored_polygon(hull, Color("#382a2b"))
		draw_colored_polygon(PackedVector2Array([Vector2(3, -9), Vector2(9, -6), Vector2(10, 9),
			Vector2(7, 12), Vector2(3, 8), Vector2(2, -5)]), Color("#ae8250"))
		draw_line(Vector2(2, 0), Vector2(10, 0), Color("#e2ba78"), 2.0)
		draw_line(Vector2(3, 6), Vector2(10, 6), Color("#e2ba78"), 2.0)
		return
	var point := Vector2(8, 5 - roundf(sin(wave * TAU) * 2))
	var diamond := PackedVector2Array([point + Vector2(0, -4), point + Vector2(4, 0),
		point + Vector2(0, 4), point + Vector2(-4, 0)])
	draw_colored_polygon(diamond, Color("#322439"))
	draw_colored_polygon(PackedVector2Array([point + Vector2(0, -2), point + Vector2(2, 0),
		point + Vector2(0, 2), point + Vector2(-2, 0)]), Color("#ffdc8a"))
