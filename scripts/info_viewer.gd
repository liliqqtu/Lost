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
	_textbox.hide_box()


##进入信息查看：provider 需实现 get_info()；返回 false 表示无可查看信息（面板不接管理由）
func open(provider, nav: Callable) -> bool:
	if provider == null or not provider.has_method("get_info"):
		return false
	_provider = provider
	active = true
	var text: String = _provider.get_info()
	if text.is_empty():
		_textbox.hide_box()
	else:
		_textbox.show_text(text)
		_update_textbox_position(_provider)
	if _provider is Control and _provider.has_method("grab_focus"):
		_provider.grab_focus()
	_nav = nav
	AudioManager.play_se(AudioCatalog.UI_INFO_OPEN)
	focused_changed.emit(_provider)
	return true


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
	if _provider is not InfoProvider:
		var dir := _direction_of(event)
		if dir != Vector2i.ZERO and _nav.is_valid():
			var next = _nav.call(dir)
			if next != null and next.has_method("get_info"):
				_provider = next
				var text: String = next.get_info()
				if text.is_empty():
					_textbox.hide_box()
				else:
					_textbox.show_text(text)
					_update_textbox_position(next)
				focused_changed.emit(next)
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


func _on_button_focus_entered(btn: InfoProvider) -> void:
	if not active:
		return
	_provider = btn
	var text: String = btn.get_info()
	if text.is_empty():
		_textbox.hide_box()
	else:
		_textbox.show_text(text)
		_update_textbox_position(btn)
	focused_changed.emit(btn)


##根据当前查看对象动态调整文字框位置（跟随物品/条目屏幕位置）
func _update_textbox_position(provider) -> void:
	if _textbox == null:
		return
	if provider is InfoProvider:
		_textbox.set_pos(provider.global_position + provider.info_position)
	elif provider is Control:
		var view_rect := provider.get_viewport_rect() as Rect2
		var view_w := view_rect.size.x
		var view_h := view_rect.size.y
		var row_pos: Vector2 = provider.global_position
		var row_size: Vector2 = provider.size
		var box_size: Vector2 = _textbox.size

		## 垂直排版：上下原则（复刻 GBA 火焰纹章）
		## 避免描述框遮挡正在查看的物品行及手光标。
		## 屏幕上半部分（row_pos.y < 70）优先向下展开；下半部分优先向上展开。
		var fits_below := (row_pos.y + row_size.y + 2.0 + box_size.y <= view_h - 4.0)
		var fits_above := (row_pos.y - 2.0 - box_size.y >= 4.0)
		var pos_y: float
		if row_pos.y < 70.0:
			if fits_below:
				pos_y = row_pos.y + row_size.y + 2.0
			elif fits_above:
				pos_y = row_pos.y - box_size.y - 2.0
			else:
				pos_y = clampf(row_pos.y + row_size.y + 2.0, 4.0, view_h - box_size.y - 4.0)
		else:
			if fits_above:
				pos_y = row_pos.y - box_size.y - 2.0
			elif fits_below:
				pos_y = row_pos.y + row_size.y + 2.0
			else:
				pos_y = clampf(row_pos.y - box_size.y - 2.0, 4.0, view_h - box_size.y - 4.0)

		## 水平排版：
		## 从物品节点左侧一点起步（对齐手光标/物品左缘），向右展开；
		## 若向右展开超出屏幕右边缘（留 4px 边距），则自动向左平移，确保完整容纳于屏幕内。
		var target_left: float = row_pos.x - 12.0
		var pos_x: float = minf(target_left, view_w - box_size.x - 4.0)
		pos_x = clampf(pos_x, 4.0, view_w - box_size.x - 4.0)

		_textbox.set_pos(Vector2(pos_x, pos_y))
