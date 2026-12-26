class_name InfoViewer
extends Node
##"""信息查看系统：信息查看控制器（只管通用流程）
##职责（严格限定）：接收当前查看对象、获取描述、调用 textbox 显示、
##按方向键切换对象、处理进入/退出——不负责物品/角色/职业等具体数据逻辑，
##也不写 if item / if character 的类型判断。
##"有哪些可查看对象"与导航关系由当前界面提供：
##  open(provider, nav)：进入查看。provider 为当前对象（只需实现 get_info()）；
##  nav 为面板提供的方向回调 func(dir: Vector2i) -> provider
##  （上=(0,-1) 下=(0,1) 左=(-1,0) 右=(1,0)；返回 null 表示该方向无可切换对象，保持当前）
##输入由所属面板转发到 handle_input（各面板在 BattleManager 对应状态下持有输入权，
##InfoViewer 不自建输入监听、不改 BattleManager 状态机）：
##  方向键 → nav 切换对象；R / X → 退出查看
##描述显示复用 scene/ui/textbox.tscn（与对话系统同一文字框场景，不重复实现）"""

const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const TEXTBOX_SCENE := preload("res://scene/ui/textbox.tscn")

## 焦点变化与关闭信号（供光标手跟随及面板联动）
signal focused_changed(provider)
signal viewer_closed

##是否处于信息查看中（面板据此接管输入）
var active := false

var _provider = null
var _nav: Callable
var _textbox: TextBox


func _ready() -> void:
	_textbox = TEXTBOX_SCENE.instantiate()
	add_child(_textbox)
	# 仅给说明框实例换肤，保留剧情文本的排版与逐行滚动。
	UI.frame(_textbox, UI.PANEL, UI.BRASS)
	UI.type_label(_textbox.text_label)
	_textbox.text_label.size_flags_horizontal = Control.SIZE_FILL
	_textbox.hide_box()


##进入信息查看：provider 需实现 get_info()；返回 false 表示无可查看信息（面板不接管理由）
func open(provider, nav: Callable) -> bool:
	if provider == null or not provider.has_method("get_info"):
		return false
	_nav = nav
	# 焦点控件由 Godot 的邻居关系导航，列表则交给界面传入的回调。
	# 在激活前获取焦点，避免首次打开时重复触发文字刷新和光标信号。
	if provider.has_method("grab_focus") and provider.focus_mode == Control.FOCUS_ALL:
		provider.grab_focus()
	active = true
	_present(provider)
	AudioManager.play_se(AudioCatalog.UI_INFO_OPEN)
	return true


## 各页面只提供 get_info()。无说明的条目仍能移动焦点。
func _present(provider) -> void:
	_provider = provider
	var text: String = provider.get_info()
	if text.is_empty():
		_textbox.hide_box()
	else:
		_textbox.show_text(text)
		_update_textbox_position(provider)
	focused_changed.emit(provider)


##退出信息查看，收起文字框
func close() -> void:
	if active:
		AudioManager.play_se(AudioCatalog.UI_INFO_CLOSE)
	active = false
	_nav = Callable()
	_textbox.hide_box()
	var focused = get_viewport().gui_get_focus_owner()
	if focused != null and focused.has_method("release_focus"):
		focused.release_focus()  # 释放焦点，避免 InfoProvider 持续显示 hover 效果
	_provider = null
	viewer_closed.emit()


##外部输入入口（由当前面板在自己持有输入权时转发）
func handle_input(event: InputEvent) -> void:
	if not active or not event.is_pressed():
		return
	if event.is_action_pressed("R") or event.is_action_pressed("no"):
		close()
		return
	if get_viewport().gui_get_focus_owner() == _provider:
		return
	var dir := _direction_of(event)
	if dir != Vector2i.ZERO and _nav.is_valid():
		var next = _nav.call(dir)
		if next != null and next.has_method("get_info"):
			_present(next)
		elif next == null:
			_textbox.hide_box()
			focused_changed.emit(null)


##方向键 -> 方向向量（无方向键按下返回 ZERO）
func _direction_of(event: InputEvent) -> Vector2i:
	if event.is_action_pressed("ui_up"):
		return Vector2i(0, -1)
	if event.is_action_pressed("ui_down"):
		return Vector2i(0, 1)
	if event.is_action_pressed("ui_left"):
		return Vector2i(-1, 0)
	if event.is_action_pressed("ui_right"):
		return Vector2i(1, 0)
	return Vector2i.ZERO


## 已打开的说明窗跟随焦点移动，避免重复处理同一次方向键。
func _on_button_focus_entered(btn: Control) -> void:
	if active:
		_present(btn)


## 使用条目的屏幕矩形与可选偏移量。能换边时，优先保证说明框不压住当前行。
func _update_textbox_position(provider) -> void:
	if not provider.has_method("get_global_rect"):
		return
	var row: Rect2 = provider.get_global_rect()
	var viewport := _textbox.get_viewport_rect().size
	var size := _textbox.size
	var offset := Vector2(-12, 0)
	var prefer_above := row.position.y >= 70.0
	if "info_position" in provider:
		offset = provider.info_position
		prefer_above = offset.y < 0
	var above := row.position.y - size.y - 2.0
	var below := row.end.y + 2.0
	var max_y := viewport.y - size.y - 4.0
	var anchor := row.position + offset
	anchor.x = clampf(anchor.x, 4.0, viewport.x - size.x - 4.0)
	if (prefer_above and above >= 4.0) or below > max_y:
		anchor.y = minf(anchor.y, above)
	else:
		anchor.y = maxf(anchor.y, below)
	anchor.y = clampf(anchor.y, 4.0, max_y)
	_textbox.set_pos(anchor)
