extends Node

## 触屏只负责生成已有的 InputMap 动作。地图轮询长按，菜单和对白接收同一动作的按下事件。
const PAD_SCENE := preload("res://scene/ui/mobile_pad.tscn")
const Pad := preload("res://scene/ui/mobile_pad.gd")
const MOUSE_FINGER := -1
## 仅翻译现有的键位提示，避免误替换对白、角色名等普通文本中的字母。
const HINTS := [
	"Z 确定  X 返回", "Z 保存  X 跳过", "Z确定 X返回 R说明",
	"%d/%d   ↑↓选择  Z确定 X返回 R说明", "Z 继续    Space 跳过",
	"Z:决定   START:战斗开始", "Z:                ", "Z:播放已解锁对话  X:返回",
	"START:战斗开始  X:返回准备画面  R:说明", "选择要调整站位的人物 (X返回)",
	"选择目标高亮出击格交换 (X取消)", "← → 调节  Z存 X退", "保存失败  X取消", "Z 重置   X 取消",
]

var _surface: SubViewport
var _pad: Pad
var _fingers: Dictionary[int, StringName] = {}
var _preview := false


## 在移动端随场景常驻，桌面仅在显式预览时创建额外视口。
func _ready() -> void:
	_preview = OS.is_debug_build() and OS.get_cmdline_user_args().has("--touch-controls")
	if not OS.has_feature("mobile") and not _preview:
		set_process_input(false)
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_install_hints()
	_surface = PAD_SCENE.instantiate()
	_pad = _surface.get_node("Pad")
	add_child(_surface)
	get_window().size_changed.connect(_layout, CONNECT_DEFERRED)
	_layout()


## 动态绘制的键帽与翻译表使用同一触屏状态，含桌面预览。
func touch_layout_enabled() -> bool:
	return _pad != null


## 使用 Godot 的标签翻译机制，键盘提示仍保留在原场景，动态字符串在填充数值前翻译。
func _install_hints() -> void:
	var hints := Translation.new()
	hints.locale = TranslationServer.get_locale()
	for source: String in HINTS:
		hints.add_message(source, source.replace("Z", "A").replace("X", "B").replace("Space", "START"))
	hints.add_message("按 Z / Enter / 空格 重播", "按 A 重播")
	TranslationServer.add_translation(hints)


## keep 下只改变左右留白时，主视口尺寸不变，Godot 不一定发出 size_changed。
func _process(_delta: float) -> void:
	if _surface.size != get_window().size:
		_layout()


## 独立底层画布利用 keep 留白。只改主视口的输出矩形，保留相机、UI 和关卡的逻辑尺寸。
func _layout() -> void:
	var window := get_window()
	var bounds := Rect2i(Vector2i.ZERO, window.size)
	if not bounds.has_area():
		return
	_release_all()
	var safe := bounds
	if OS.has_feature("mobile"):
		var area := DisplayServer.get_display_safe_area()
		area.position -= window.position
		if bounds.intersects(area):
			safe = bounds.intersection(area)
	var frame := Pad.game_frame(safe)
	_surface.size = window.size
	_pad.arrange(frame, safe)
	RenderingServer.viewport_attach_to_screen(_surface.get_viewport_rid(), Rect2(bounds))
	RenderingServer.viewport_attach_to_screen(window.get_viewport_rid(), Rect2(frame))


## 还原窗口自动执行的 keep 坐标变换，留白区的触点可以位于游戏逻辑矩形之外。
func _input(event: InputEvent) -> void:
	var handled := false
	if event is InputEventScreenTouch:
		handled = _touch(event.index, event.position, event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		handled = _drag(event.index, event.position)
	elif _preview and event is InputEventMouseButton and event.device >= 0 and event.button_index == MOUSE_BUTTON_LEFT:
		handled = _touch(MOUSE_FINGER, event.position, event.pressed)
	elif _preview and event is InputEventMouseMotion and event.device >= 0 and _fingers.has(MOUSE_FINGER):
		handled = _drag(MOUSE_FINGER, event.position)
	if handled:
		get_viewport().set_input_as_handled()


## 统一使用绘制时的变换做命中检测，避免不同屏幕比例下按键与触区错位。
func _local_point(position: Vector2) -> Vector2:
	return _pad.get_transform().affine_inverse() * (get_window().get_final_transform() * position)


## 记录触点归属，抬手时即使已离开原区域也释放它。
func _touch(index: int, position: Vector2, pressed: bool) -> bool:
	if not pressed:
		if not _fingers.has(index):
			return false
		_set_action(index, &"")
		_fingers.erase(index)
		return true
	var point := _local_point(position)
	var action := _pad.action_at(point)
	if action == &"" and not _pad.on_cross(point):
		return false
	_set_action(index, action)
	return true


## 十字键允许连续滑动换向。功能键滑出后取消，避免横滑误触相邻按钮。
func _drag(index: int, position: Vector2) -> bool:
	if not _fingers.has(index):
		return false
	var old := _fingers[index]
	var next := _pad.action_at(_local_point(position))
	if old == &"" or old.begins_with("ui_"):
		_set_action(index, next if next.begins_with("ui_") else &"")
	elif old != next:
		_set_action(index, &"")
		_fingers.erase(index)
	return true


## 多指共用同一按键时，只在第一个按下和最后一个松开时分发事件。
func _set_action(index: int, action: StringName) -> void:
	var previous: StringName = _fingers.get(index, &"")
	var held := action in _fingers.values()
	_fingers[index] = action
	if previous == action:
		return
	if previous != &"" and previous not in _fingers.values():
		_dispatch(previous, false)
	if action != &"" and not held:
		_dispatch(action, true)


## 与物理按键共用 Godot 输入管线，不直接调用各菜单或战斗管理器。
func _dispatch(action: StringName, pressed: bool) -> void:
	_pad.set_pressed(action, pressed)
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


## 系统弹窗、后台切换和窗口变化可能丢失抬手事件。
func _release_all() -> void:
	for index in _fingers.keys():
		_set_action(index, &"")
	_fingers.clear()


## 失焦时立即复位，返回游戏后不继续移动光标。
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_release_all()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_surface):
		_layout.call_deferred()
