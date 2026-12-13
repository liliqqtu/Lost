extends Control

## 手形菜单光标入树后，开始循环播放往返提示动画。

func _ready() -> void:
	var tween_cursor := create_tween()
	tween_cursor.set_loops()
	tween_cursor.tween_property($CursorTex,"position",Vector2(4,0),0.6)
	tween_cursor.tween_property($CursorTex,"position",Vector2.ZERO,0.6)
