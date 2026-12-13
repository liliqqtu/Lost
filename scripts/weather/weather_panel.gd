extends Control

## 地图菜单天气分栏。左侧看即时效果，右侧调整各项参数。
const SETTINGS := preload("res://scripts/weather/weather_settings.gd")
const BOX := preload("res://scene/ui/itemsbox.tscn")
const FONT := preload("res://assets/graphics/UI/label_settings.tres")
signal finished
var _weather
var _draft: SETTINGS
var _rows: Array[Label] = []
var _selected := 0
var _hint: Label


## 复用地图菜单的像素边框和字体。
func _ready() -> void:
	var panel := BOX.instantiate()
	panel.position = Vector2(121, 3)
	panel.size = Vector2(116, 154)
	add_child(panel)
	for i in 8:
		var row := _label(panel, 9 + i * 15, 9)
		_rows.append(row)
	_hint = _label(panel, 131, 8)
	_hint.text = "← → 调节  Z存 X退"
	hide()


## 给每一行独立字体样式，以便高亮当前值。
func _label(panel: Control, y: int, font_size: int) -> Label:
	var label := Label.new()
	label.label_settings = FONT.duplicate()
	label.label_settings.font_size = font_size
	label.position = Vector2(8, y)
	label.size = Vector2(100, 14)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	return label


## 打开时保留当前循环进度和积水状态。
func open(weather) -> void:
	_weather = weather
	_draft = weather.settings.copy()
	_selected = 0
	_hint.text = "← → 调节  Z存 X退"
	show()
	_refresh()


## 强度按 5% 步进，选中天气行时临时显示该天气以便比较。
func handle_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		_selected = wrapi(_selected + (1 if event.is_action_pressed("ui_down") else -1), 0, 8)
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var step := 1 if event.is_action_pressed("ui_right") else -1
		if _selected == 0:
			_draft.mode = wrapi(_draft.mode + step, -1, 8)
		elif _selected < 7:
			_draft.levels[_selected] = clampi(_draft.levels[_selected] + 5 * step, 0, 150)
	elif event.is_action_pressed("no") or event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.keycode == KEY_X):
		_finish(false)
		return
	elif event.is_action_pressed("yes") or event.is_action_pressed("start") or event.is_action_pressed("ui_accept") or (event is InputEventKey and event.keycode == KEY_Z):
		if _selected == 7:
			_draft = SETTINGS.new()
			_selected = 0
		elif _draft.write(_weather.settings_path) == OK:
			_weather.settings = _draft
			_finish(true)
			return
		else:
			_hint.text = "保存失败  X取消"
			return
	else:
		return
	AudioManager.play_se(AudioCatalog.UI_MOVE)
	_refresh()


## 强度行仅做预览，实际保存的模式始终以第一行为准。
func _refresh() -> void:
	var name_text: String = "随章节" if _draft.mode == -1 else SETTINGS.NAMES[_draft.mode]
	_rows[0].text = "天气    " + name_text
	for i in range(1, 7):
		_rows[i].text = "%s     %3d%%" % [SETTINGS.NAMES[i], _draft.levels[i]]
	_rows[7].text = "恢复默认"
	for i in _rows.size():
		_rows[i].label_settings.font_color = Color("#ffdc73") if i == _selected else Color.WHITE
		if i == _selected:
			_rows[i].text = "‹ " + _rows[i].text + " ›"
	_hint.text = "Z 重置   X 取消" if _selected == 7 else "← → 调节  Z存 X退"
	_weather.preview(_draft, _selected if _selected in range(1, 7) else _draft.mode)


## 关闭面板并恢复光标，丢弃未确认的草稿。
func _finish(saved: bool) -> void:
	AudioManager.play_se(AudioCatalog.UI_CONFIRM if saved else AudioCatalog.UI_CANCEL)
	_weather.end_preview(saved)
	hide()
	finished.emit()
