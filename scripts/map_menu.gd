class_name MapMenu
extends Control

##"""关卡地图系统菜单（MapMenu）
##光标停在空地或无行动单位时按确认键（Z）或菜单键（Start/Enter）唤出。
##提供：结束（回合结束）、保存（写入当前进度）、主菜单（返回标题）。"""

signal end_turn_selected
signal save_selected
signal return_to_title_selected
signal objectives_selected
signal weather_selected
signal closed

const ITEMSBOX_SCENE := preload("res://scene/ui/itemsbox.tscn")
const CURSOR_HAND_SCENE := preload("res://scene/ui/cursorhand.tscn")
const PANEL_WIDTH := 78
var _style := preload("res://scene/ui/skin/command_style.gd").new()

var _panel: NinePatchRect
var _vbox: VBoxContainer
var _hand: Control
var _labels: Array[Label] = []
var _selected: int = 0
var _is_open: bool = false
var show_objectives := false


func _ready() -> void:
	visible = false
	_build_ui()


func _build_ui() -> void:
	_panel = ITEMSBOX_SCENE.instantiate()
	_panel.name = "MapMenuPanel"
	add_child(_panel)

	_vbox = VBoxContainer.new()
	_vbox.name = "VBox"
	_panel.add_child(_vbox)
	_style.setup(_panel, PANEL_WIDTH)

	var options := ["结束", "保存", "主菜单"]
	if show_objectives:
		options.append("作战目标")
	options.append("天气设置")
	options.append(_battle_mode_text())
	for text in options:
		var lbl := Label.new()
		lbl.text = text
		_vbox.add_child(lbl)
		_labels.append(lbl)

	_hand = CURSOR_HAND_SCENE.instantiate()
	_panel.add_child(_hand)

	_style.layout(_panel, _labels, PANEL_WIDTH)


func open(screen_pos: Vector2 = Vector2(12, 24)) -> void:
	_selected = 0
	_is_open = true
	_panel.position = screen_pos
	_refresh()
	visible = true


func close() -> void:
	_is_open = false
	visible = false
	closed.emit()


func is_active() -> bool:
	return _is_open


func handle_input(event: InputEvent) -> void:
	if not _is_open:
		return

	if not event.is_pressed() or event.is_echo():
		return

	if event.is_action_pressed("ui_up"):
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_selected = (_selected - 1 + _labels.size()) % _labels.size()
		_refresh()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_selected = (_selected + 1) % _labels.size()
		_refresh()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("no") or event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.keycode == KEY_X):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("yes") or event.is_action_pressed("start") or event.is_action_pressed("ui_accept") or (event is InputEventKey and (event.keycode == KEY_Z or event.keycode == KEY_ENTER)):
		get_viewport().set_input_as_handled()
		_on_confirm()


func _on_confirm() -> void:
	AudioManager.play_se(AudioCatalog.UI_CONFIRM)
	var sel_text := _labels[_selected].text
	close()
	match sel_text:
		"结束":
			end_turn_selected.emit()
		"保存":
			save_selected.emit()
		"主菜单":
			return_to_title_selected.emit()
		"作战目标":
			objectives_selected.emit()
		"天气设置":
			weather_selected.emit()
		"战斗：特写", "战斗：地图":
			Global.map_battle_enabled = not Global.map_battle_enabled

func _battle_mode_text() -> String:
	return "战斗：地图" if Global.map_battle_enabled else "战斗：特写"


func _refresh() -> void:
	_labels[-1].text = _battle_mode_text()
	_style.select(_labels, _selected, _hand)
