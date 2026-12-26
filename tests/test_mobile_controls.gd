extends "res://tests/test_case.gd"

## 独立运行本场景并追加 -- --touch-controls，使用窗口物理坐标注入触摸。
const Pad := preload("res://scene/ui/mobile_pad.gd")
var _pad: Pad
var _failures := 0


## 经过真实 Input 管线，分别验证地图的轮询和菜单的事件分发。
func _ready() -> void:
	await get_tree().process_frame
	_pad = MobileControls._pad
	if _pad == null:
		push_error("请使用 -- --touch-controls 启动触屏测试")
		quit(1)
		return
	_check(get_window().content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP, "保持 keep")
	_check(get_viewport().get_visible_rect().size == Vector2(240, 160), "主视口保持 240×160")
	_check_layout()
	await _check_touch()
	await _check_menu()
	# 给存档菜单的短音效留出收尾时间。
	await get_tree().create_timer(0.8).timeout
	print("MOBILE CONTROLS PASSED" if not _failures else "MOBILE CONTROLS FAILED")
	quit(1 if _failures else 0)


## 以手机、平板和带有不对称安全边距的屏幕验证热区完全避开游戏画面。
func _check_layout() -> void:
	var pad := Pad.new()
	for safe: Rect2i in [Rect2i(0, 0, 2400, 1080), Rect2i(0, 0, 1280, 720),
			Rect2i(0, 0, 1024, 768), Rect2i(90, 12, 2220, 996)]:
		var frame := Pad.game_frame(safe)
		pad.arrange(frame, safe)
		_check(frame.size.x * 2 == frame.size.y * 3 and safe.encloses(frame), "游戏按 3:2 居中")
		var areas := [Rect2(pad.cross - Vector2(25, 25), Vector2(50, 50))]
		for action in pad.centers:
			var radius := Vector2(15, 15) if action in [&"yes", &"no"] else Vector2(21, 11)
			areas.append(Rect2(pad.centers[action] - radius, 2 * radius))
			_check(pad.action_at(pad.centers[action]) == action, "按钮命中 %s" % action)
		for area: Rect2 in areas:
			var rect := pad.get_transform() * area
			_check(Rect2(safe).encloses(rect) and not Rect2(frame).intersects(rect), "触区位于安全留白")
	pad.free()


## 真实地图光标需响应长按，双指同键、多键、拖出与失焦都应正确释放。
func _check_touch() -> void:
	var cursor := preload("res://scene/ui/cursor.gd").new()
	add_child(cursor)
	var right := _pad.cross + Vector2(14, 0)
	_touch(0, right, true)
	await get_tree().create_timer(0.46).timeout
	_check(cursor.cell.x >= 2, "长按方向连续移动光标")
	_touch(1, _pad.centers[&"R"], true)
	_touch(2, _pad.centers[&"R"], true)
	_touch(1, Vector2.ZERO, false)
	_check(Input.is_action_pressed("R") and Input.is_action_pressed("ui_right"), "多指共用按键")
	_drag(0, _pad.cross + Vector2(0, -14))
	_check(not Input.is_action_pressed("ui_right") and Input.is_action_pressed("ui_up"), "滑动换向")
	_drag(0, _pad.cross)
	_check(not Input.is_action_pressed("ui_up"), "十字键回中")
	_drag(0, _pad.cross - Vector2(14, 0))
	_check(Input.is_action_pressed("ui_left"), "从中心继续滑动")
	_touch(0, Vector2.ZERO, false, true)
	_check(not Input.is_action_pressed("ui_left"), "系统取消触点")
	_drag(2, _pad.centers[&"yes"])
	_check(not Input.is_action_pressed("R") and not Input.is_action_pressed("yes"), "滑出不触发确认")
	_touch(2, Vector2.ZERO, false)
	_touch(0, _pad.centers[&"start"], true)
	_check(Input.is_action_pressed("start"), "Start")
	MobileControls.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	Input.flush_buffered_events()
	_check(not Input.is_action_pressed("start"), "失焦释放")
	_touch(0, Vector2.ZERO, false)
	cursor.queue_free()
	await get_tree().process_frame


## 使用独立的空存档目录，验证方向、确认与返回只触发一次。
func _check_menu() -> void:
	var previous := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/mobile_controls"
	var menu := preload("res://scene/ui/save_slot_menu.tscn").instantiate() as SaveSlotMenu
	add_child(menu)
	await get_tree().process_frame
	_tap(_pad.cross + Vector2(0, 14))
	_check(menu.selected_slot_index == 1, "下移一个存档槽")
	_tap(_pad.centers[&"yes"])
	_check(menu.confirm_dialog.visible, "A 打开确认框")
	_tap(_pad.centers[&"no"])
	_check(not menu.confirm_dialog.visible, "B 返回")
	_check(tr("Z 确定  X 返回") == "A 确定  B 返回", "触屏提示")
	var keys: Array[String] = []
	for label in menu.get_node("BottomHint").find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.length() == 1:
			keys.append(label.text)
	_check(keys == ["A", "B"], "存档界面显示触屏键帽 A/B")
	menu.queue_free()
	SaveManagerClass.storage_directory = previous
	await get_tree().process_frame


## 按下或松开指定触点，刷新由虚拟按键二次分发的动作。
func _touch(index: int, point: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _pad.get_transform() * point
	event.pressed = pressed
	event.canceled = canceled
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## 移动已有触点。
func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _pad.get_transform() * point
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## 模拟一次快速点击。
func _tap(point: Vector2) -> void:
	_touch(0, point, true)
	_touch(0, point, false)


## 汇总所有失败，便于定位多种宽高比上的问题。
func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
