class_name TitleScreen
extends Control

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

##"""游戏标题界面（TitleScreen）
##显示游戏标题 Logo 与闪烁的 Press Start。
##按下确认键（Z / Enter / Space / Start）后，触发确认动画并切入存档界面 (save_slot_menu.tscn)。"""

const SAVE_SLOT_MENU_PATH := "res://scene/ui/save_slot_menu.tscn"

@onready var press_start: TextureRect = $BG/PressStart

var _is_transitioning: bool = false


func _ready() -> void:
	if UI.PACK.title.is_empty():
		UI.PACK.apply_art(self)
	else:
		_build_title()
	_is_transitioning = false
	AudioManager.play_bgm(AudioCatalog.BGM_TITLE)


## 文字标题让创作者先验证名称与配色，沿用原确认节点和过场时序。
func _build_title() -> void:
	$BG.texture = preload("res://scene/ui/skin/skyline.gd").texture()
	var width := UI.face(12).get_string_size(UI.PACK.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var zoom := clampi(floori(210.0 / maxf(1.0, width)), 1, 3)
	var title := UI.caption($BG, UI.PACK.title, Rect2i(0, 74 - 8 * zoom, 240 / zoom, 16), 12, UI.LIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	title.scale = Vector2.ONE * zoom
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.label_settings.outline_size = 2
	title.label_settings.outline_color = UI.INK
	for x in [64, 127]:
		UI.fill($BG, Rect2i(x, 100, 49, 1), UI.BRASS)
	for y in range(-3, 4):
		var half := 3 - absi(y)
		UI.fill($BG, Rect2i(120 - half, 100 + y, 2 * half + 1, 1), UI.LIGHT)
	press_start.material = null
	press_start.texture = null
	var prompt := UI.caption(press_start, "PRESS START", Rect2i(0, 5, 80, 14), 10, UI.PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	var pulse := prompt.create_tween().set_loops()
	pulse.tween_property(prompt, "self_modulate:a", 0.5, 0.8)
	pulse.tween_property(prompt, "self_modulate:a", 1.0, 0.8)


func _unhandled_input(event: InputEvent) -> void:
	if _is_transitioning:
		return

	if _is_confirm_action(event):
		_on_start_pressed()


func _is_confirm_action(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if event.is_action_pressed("yes") or event.is_action_pressed("start") or event.is_action_pressed("ui_accept"):
		return true
	if event is InputEventKey and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE or event.keycode == KEY_Z):
		return true
	return false


func _on_start_pressed() -> void:
	_is_transitioning = true
	AudioManager.play_se(AudioCatalog.UI_TITLE_START)
	get_viewport().set_input_as_handled()

	##加速闪烁 3 次反馈效果
	var tween := create_tween()
	for i in range(3):
		tween.tween_property(press_start, "modulate:a", 0.0, 0.06)
		tween.tween_property(press_start, "modulate:a", 1.0, 0.06)
	tween.tween_interval(0.1)
	tween.tween_callback(_goto_save_menu)


func _goto_save_menu() -> void:
	if ResourceLoader.exists(SAVE_SLOT_MENU_PATH):
		SceneTransition.change_scene(SAVE_SLOT_MENU_PATH, 0.25, 0.25)
	else:
		push_error("SaveSlotMenu scene not found: %s" % SAVE_SLOT_MENU_PATH)
		_is_transitioning = false
