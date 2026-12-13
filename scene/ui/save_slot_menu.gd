class_name SaveSlotMenu
extends Control

##"""存档选择界面（SaveSlotMenu）
##存档列表每次显示三张卡片，上下移动时滚动查看全部槽位。
##每卡片宽阔居中显示章节名称，右下角展示当前光标选中槽位的游戏时长 (PLAY-TIME)。
##通过 SceneTransition 实现平滑黑屏淡入淡出。"""

enum State {
	SELECT_SLOT,
	ACTION_MENU,
	CONFIRM_NEW,
	CONFIRM_OVERWRITE,
	CONFIRM_DELETE,
	SELECT_DIFFICULTY,
	CONFIRM_CHAPTER_OVERWRITE,
	CONFIRM_CHAPTER_SKIP
}

const TITLE_SCREEN_PATH := "res://scene/ui/title_screen.tscn"
const PROLOGUE_SCENE_PATH := "res://scene/level/level_0/level_0.tscn"
const CHAPTER_SAVE_HINT := "Z 保存  X 跳过"

const TEX_SLOT_EMPTY := preload("res://assets/graphics/UI/save_slot_empty.png")
const TEX_SLOT_ACTIVE := preload("res://assets/graphics/UI/save_slot_active.png")
const SAVE_CARD_SHADER := preload("res://data/shader/save_slot_card.gdshader")
const ITEMSBOX_SCENE := preload("res://scene/ui/itemsbox.tscn")
const CURSOR_HAND_SCENE := preload("res://scene/ui/cursorhand.tscn")
const LABEL_SETTING_TRES := preload("res://assets/graphics/UI/label_settings.tres")

##光标在三个可见行的 Y 坐标，与场景中的卡片位置对应。
const CURSOR_SLOT_Y: Array[float] = [34.0, 68.0, 102.0]
const CURSOR_SLOT_X: float = 34.0

##二次确认框光标固定坐标（0: 确定, 1: 取消），防止首帧容器未排版导致漂移
const CONFIRM_CURSOR_X: Array[float] = [42.0, 88.0]
const CONFIRM_CURSOR_Y: float = 32.0

@onready var cursor_hand: Control = $CursorHand
@onready var fog_overlay: ColorRect = $FogGlowOverlay
@onready var slot_cards: Array[TextureRect] = [
	$Cards/Slot1,
	$Cards/Slot2,
	$Cards/Slot3
]
@onready var slot_scroll_bar: VScrollBar = $SlotScrollBar
@onready var slot_position: Label = $SlotPosition

@onready var play_time_value: Label = $PlayTimePanel/LblPlayTimeValue

##二级操作菜单面板与选项
@onready var action_panel: NinePatchRect = $ActionPanel
@onready var action_items: Array[Label] = [
	$ActionPanel/VBox/ItemContinue,
	$ActionPanel/VBox/ItemNew,
	$ActionPanel/VBox/ItemDelete,
	$ActionPanel/VBox/ItemBack
]
@onready var action_cursor: Control = $ActionPanel/ActionCursor

##确认对话框
@onready var confirm_dialog: NinePatchRect = $ConfirmDialog
@onready var confirm_prompt: Label = $ConfirmDialog/PromptLabel
@onready var confirm_btn_yes: Label = $ConfirmDialog/HBox/BtnYes
@onready var confirm_btn_no: Label = $ConfirmDialog/HBox/BtnNo
@onready var confirm_cursor: Control = $ConfirmDialog/ConfirmCursor

var current_state: State = State.SELECT_SLOT
var selected_slot_index: int = 0
var _first_visible_slot_index: int = 0
var action_menu_index: int = 0    ## 0: 继续, 1: 新建, 2: 删除, 3: 返回
var confirm_dialog_index: int = 0 ## 0: 确定, 1: 取消
var difficulty_index: int = 0     ## 0: 正常, 1: 困难
var _return_from_difficulty: State = State.SELECT_SLOT
var _difficulty_panel: NinePatchRect = null
var _difficulty_cursor: Control = null
var _difficulty_labels: Array[Label] = []
var _is_transitioning: bool = false
var _fog_time: float = 0.0
var _chapter_save: Dictionary = {}


func _ready() -> void:
	action_panel.visible = false
	confirm_dialog.visible = false
	_chapter_save = SaveManager.take_chapter_save()
	if not _chapter_save.is_empty():
		selected_slot_index = clampi(SaveManager.current_slot - 1, 0, SaveManagerClass.MAX_SLOTS - 1)
		$HeaderBar/HeaderLabel.text = "保存进度"
		$BottomHint.text = CHAPTER_SAVE_HINT
		AudioManager.play_bgm(AudioCatalog.BGM_TITLE)
	_build_difficulty_panel()
	_refresh_all_slots()
	_update_slot_cursor()


func _process(delta: float) -> void:
	_fog_time += delta
	if fog_overlay and fog_overlay.material:
		(fog_overlay.material as ShaderMaterial).set_shader_parameter("custom_time", _fog_time)


func _unhandled_input(event: InputEvent) -> void:
	if _is_transitioning or SceneTransition.is_transitioning():
		return

	if not event.is_pressed() or event.is_echo():
		return

	match current_state:
		State.SELECT_SLOT:
			_handle_input_slot_select(event)
		State.ACTION_MENU:
			_handle_input_action_menu(event)
		State.CONFIRM_NEW, State.CONFIRM_OVERWRITE, State.CONFIRM_DELETE, State.CONFIRM_CHAPTER_OVERWRITE, State.CONFIRM_CHAPTER_SKIP:
			_handle_input_confirm_dialog(event)
		State.SELECT_DIFFICULTY:
			_handle_input_difficulty(event)


##==================== 槽位选择阶段 ====================

func _handle_input_slot_select(event: InputEvent) -> void:
	if event.is_action_pressed("ui_up"):
		AudioManager.play_se(AudioCatalog.UI_SAVE_MOVE)
		selected_slot_index = posmod(selected_slot_index - 1, SaveManagerClass.MAX_SLOTS)
		_update_slot_cursor()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		AudioManager.play_se(AudioCatalog.UI_SAVE_MOVE)
		selected_slot_index = (selected_slot_index + 1) % SaveManagerClass.MAX_SLOTS
		_update_slot_cursor()
		get_viewport().set_input_as_handled()
	elif _is_cancel_action(event):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		get_viewport().set_input_as_handled()
		if _chapter_save.is_empty():
			_is_transitioning = true
			SceneTransition.change_scene(TITLE_SCREEN_PATH, 0.25, 0.25)
		else:
			_show_confirm_dialog(State.CONFIRM_CHAPTER_SKIP, "跳过本次存档？")
	elif _is_confirm_action(event):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		get_viewport().set_input_as_handled()
		_on_slot_confirmed()


func _update_slot_cursor() -> void:
	# 选中项越过可见区时才移动列表窗口，保证光标始终落在可见卡片上。
	var first_index := clampi(_first_visible_slot_index, selected_slot_index - slot_cards.size() + 1, selected_slot_index)
	if first_index != _first_visible_slot_index:
		_first_visible_slot_index = first_index
		_refresh_all_slots()
	slot_scroll_bar.max_value = SaveManagerClass.MAX_SLOTS
	slot_scroll_bar.page = slot_cards.size()
	slot_scroll_bar.value = _first_visible_slot_index
	slot_position.text = "%d／%d" % [selected_slot_index + 1, SaveManagerClass.MAX_SLOTS]
	cursor_hand.position = Vector2(CURSOR_SLOT_X, CURSOR_SLOT_Y[selected_slot_index - _first_visible_slot_index])
	_update_play_time_display()


func _update_play_time_display() -> void:
	var slot_id := selected_slot_index + 1
	var meta := SaveManager.get_slot_meta(slot_id)
	if meta.get("is_empty", true):
		play_time_value.text = "--:--"
	else:
		var seconds: int = meta.get("play_time_seconds", 0)
		play_time_value.text = SaveManager.format_play_time(seconds)


func _on_slot_confirmed() -> void:
	var slot_id := selected_slot_index + 1
	var meta := SaveManager.get_slot_meta(slot_id)

	if not _chapter_save.is_empty():
		if meta.get("is_empty", true):
			_complete_chapter_save(slot_id)
		else:
			_show_confirm_dialog(State.CONFIRM_CHAPTER_OVERWRITE, "覆盖此档案？")
	elif meta.get("is_empty", true):
		_show_confirm_dialog(State.CONFIRM_NEW, "在此档案开始新游戏？")
	else:
		_open_action_menu()


##==================== 二级操作菜单阶段 ====================

func _open_action_menu() -> void:
	current_state = State.ACTION_MENU
	action_menu_index = 0
	var meta := SaveManager.get_slot_meta(selected_slot_index + 1)
	action_items[0].text = "已通关" if meta.get("chapter_id") == "cleared" else "继续"
	action_panel.visible = true
	var base_y: float = cursor_hand.position.y - 12.0
	action_panel.position = Vector2(170.0, clampf(base_y, 16.0, 85.0))
	_update_action_menu_cursor()


func _close_action_menu() -> void:
	action_panel.visible = false
	current_state = State.SELECT_SLOT


func _handle_input_action_menu(event: InputEvent) -> void:
	if event.is_action_pressed("ui_up"):
		AudioManager.play_se(AudioCatalog.UI_SAVE_MOVE)
		action_menu_index = (action_menu_index - 1 + action_items.size()) % action_items.size()
		_update_action_menu_cursor()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		AudioManager.play_se(AudioCatalog.UI_SAVE_MOVE)
		action_menu_index = (action_menu_index + 1) % action_items.size()
		_update_action_menu_cursor()
		get_viewport().set_input_as_handled()
	elif _is_cancel_action(event):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		get_viewport().set_input_as_handled()
		_close_action_menu()
	elif _is_confirm_action(event):
		get_viewport().set_input_as_handled()
		_execute_action_menu_choice()


func _update_action_menu_cursor() -> void:
	var target_label := action_items[action_menu_index]
	action_cursor.position = Vector2(-1.0, target_label.position.y + 5.0)


func _execute_action_menu_choice() -> void:
	if action_menu_index != 0:
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
	match action_menu_index:
		0: ##继续游戏
			var slot_id := selected_slot_index + 1
			_load_and_start_game(slot_id)
		1: ##新建游戏 (覆盖)
			_show_confirm_dialog(State.CONFIRM_OVERWRITE, "覆盖此档案开始新游戏？")
		2: ##删除存档
			_show_confirm_dialog(State.CONFIRM_DELETE, "确定删除此档案？")
		3: ##返回
			_close_action_menu()


##==================== 二次确认弹窗 ====================

func _show_confirm_dialog(new_state: State, prompt_text: String) -> void:
	current_state = new_state
	confirm_dialog_index = 1 if new_state in [State.CONFIRM_CHAPTER_OVERWRITE, State.CONFIRM_CHAPTER_SKIP] else 0
	confirm_prompt.text = prompt_text
	confirm_dialog.visible = true
	_update_confirm_cursor()


func _close_confirm_dialog() -> void:
	confirm_dialog.visible = false
	if current_state in [State.CONFIRM_NEW, State.CONFIRM_CHAPTER_OVERWRITE, State.CONFIRM_CHAPTER_SKIP]:
		current_state = State.SELECT_SLOT
	else:
		current_state = State.ACTION_MENU


func _handle_input_confirm_dialog(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		AudioManager.play_se(AudioCatalog.UI_SAVE_MOVE)
		confirm_dialog_index = 1 - confirm_dialog_index
		_update_confirm_cursor()
		get_viewport().set_input_as_handled()
	elif _is_cancel_action(event):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		get_viewport().set_input_as_handled()
		_close_confirm_dialog()
	elif _is_confirm_action(event):
		get_viewport().set_input_as_handled()
		_execute_confirm_choice()


func _update_confirm_cursor() -> void:
	var target_btn: Label = confirm_btn_yes if confirm_dialog_index == 0 else confirm_btn_no
	var cursor_x: float = CONFIRM_CURSOR_X[confirm_dialog_index]
	if target_btn != null and target_btn.position.x > 0:
		cursor_x = target_btn.position.x - 16.0
	confirm_cursor.position = Vector2(cursor_x, CONFIRM_CURSOR_Y)


func _execute_confirm_choice() -> void:
	var slot_id := selected_slot_index + 1

	if confirm_dialog_index == 1:
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_close_confirm_dialog()
		return

	match current_state:
		State.CONFIRM_CHAPTER_OVERWRITE:
			_complete_chapter_save(slot_id)
		State.CONFIRM_CHAPTER_SKIP:
			_complete_chapter_save(0)
		State.CONFIRM_NEW, State.CONFIRM_OVERWRITE:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_return_from_difficulty = State.SELECT_SLOT if current_state == State.CONFIRM_NEW else State.ACTION_MENU
			confirm_dialog.visible = false
			action_panel.visible = false
			_open_difficulty_panel()
		State.CONFIRM_DELETE:
			var deleted := SaveManager.delete_slot(slot_id)
			AudioManager.play_se(AudioCatalog.UI_SAVE_WRITE if deleted else AudioCatalog.UI_SAVE_INVALID)
			_refresh_all_slots()
			_update_play_time_display()
			confirm_dialog.visible = false
			action_panel.visible = false
			current_state = State.SELECT_SLOT


##==================== 难度选择面板 ====================

func _build_difficulty_panel() -> void:
	_difficulty_panel = ITEMSBOX_SCENE.instantiate()
	_difficulty_panel.name = "DifficultyPanel"
	_difficulty_panel.visible = false
	_difficulty_panel.position = Vector2(18, 42)
	_difficulty_panel.size = Vector2(204, 76)
	add_child(_difficulty_panel)

	var title := Label.new()
	title.text = "选择游戏难度"
	title.label_settings = LABEL_SETTING_TRES
	title.position = Vector2(0, 8)
	title.size = Vector2(204, 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_difficulty_panel.add_child(title)

	var entries := [
		"正常  高容错，战败同伴下章归队",
		"困难  高威胁，战败同伴永久阵亡",
	]
	for i in entries.size():
		var lbl := Label.new()
		lbl.text = entries[i]
		lbl.label_settings = LABEL_SETTING_TRES
		lbl.position = Vector2(28, 28 + i * 18)
		lbl.size = Vector2(166, 14)
		_difficulty_panel.add_child(lbl)
		_difficulty_labels.append(lbl)

	_difficulty_cursor = CURSOR_HAND_SCENE.instantiate()
	_difficulty_panel.add_child(_difficulty_cursor)


func _open_difficulty_panel() -> void:
	current_state = State.SELECT_DIFFICULTY
	difficulty_index = 0
	_difficulty_panel.visible = true
	_update_difficulty_cursor()


func _close_difficulty_panel() -> void:
	_difficulty_panel.visible = false
	if _return_from_difficulty == State.ACTION_MENU:
		_open_action_menu()
	else:
		current_state = State.SELECT_SLOT


func _handle_input_difficulty(event: InputEvent) -> void:
	if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		AudioManager.play_se(AudioCatalog.UI_SAVE_MOVE)
		difficulty_index = 1 - difficulty_index
		_update_difficulty_cursor()
		get_viewport().set_input_as_handled()
	elif _is_cancel_action(event):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		get_viewport().set_input_as_handled()
		_close_difficulty_panel()
	elif _is_confirm_action(event):
		get_viewport().set_input_as_handled()
		_difficulty_panel.visible = false
		var slot_id := selected_slot_index + 1
		var diff := SaveManagerClass.DIFFICULTY_HARD if difficulty_index == 1 else SaveManagerClass.DIFFICULTY_NORMAL
		_start_new_game_flow(slot_id, diff)


func _update_difficulty_cursor() -> void:
	_difficulty_cursor.position = Vector2(12, 27 + difficulty_index * 18)
	for i in _difficulty_labels.size():
		if i == difficulty_index:
			_difficulty_labels[i].modulate = Color(1.0, 0.55, 0.55) if i == 1 else Color(1.0, 0.95, 0.4)
		else:
			_difficulty_labels[i].modulate = Color(0.85, 0.85, 0.85)


##==================== 业务跳转与状态刷新 ====================

func _complete_chapter_save(slot_id: int) -> void:
	confirm_dialog.hide()
	current_state = State.SELECT_SLOT
	if not SaveManager.complete_chapter_save(_chapter_save, slot_id):
		AudioManager.play_se(AudioCatalog.UI_SAVE_INVALID)
		$BottomHint.text = "写入失败，请重试"
		return
	_is_transitioning = true
	var next_path: String = _chapter_save.get("chapter_scene", "")
	if next_path.is_empty() or not ResourceLoader.exists(next_path):
		next_path = TITLE_SCREEN_PATH
	AudioManager.play_se(AudioCatalog.UI_SAVE_WRITE if slot_id > 0 else AudioCatalog.UI_CONFIRM)
	AudioManager.stop_bgm(0.35)
	SceneTransition.change_scene(next_path, 0.35, 0.35)


func _start_new_game_flow(slot_id: int, p_difficulty: String = SaveManagerClass.DIFFICULTY_NORMAL) -> void:
	_is_transitioning = true
	if SaveManager.start_new_game(slot_id, p_difficulty).is_empty():
		AudioManager.play_se(AudioCatalog.UI_SAVE_INVALID)
		_is_transitioning = false
		return
	AudioManager.play_se(AudioCatalog.UI_SAVE_WRITE)
	AudioManager.stop_bgm(0.35)
	SceneTransition.change_scene(PROLOGUE_SCENE_PATH, 0.35, 0.35)


func _load_and_start_game(slot_id: int) -> void:
	_is_transitioning = true
	var data := SaveManager.load_from_slot(slot_id)
	if data.is_empty() or data.get("save_kind") == "cleared" or data.get("chapter_id") == "cleared":
		AudioManager.play_se(AudioCatalog.UI_SAVE_INVALID)
		_is_transitioning = false
		return
	var scene_path: String = data.get("chapter_scene", "res://scene/level/level_0/level_0.tscn")
	if not ResourceLoader.exists(scene_path):
		AudioManager.play_se(AudioCatalog.UI_SAVE_INVALID)
		_is_transitioning = false
		return
	AudioManager.play_se(AudioCatalog.UI_CONFIRM)
	AudioManager.stop_bgm(0.35)
	SceneTransition.change_scene(scene_path, 0.35, 0.35)


func _refresh_all_slots() -> void:
	for i in slot_cards.size():
		var slot_id := _first_visible_slot_index + i + 1
		var card := slot_cards[i]
		var meta := SaveManager.get_slot_meta(slot_id)
		var lbl_chapter: Label = card.get_node("LblChapter")
		var badge := card.get_node_or_null("LblDifficulty") as Label
		if badge == null:
			badge = Label.new()
			badge.name = "LblDifficulty"
			badge.label_settings = LABEL_SETTING_TRES
			badge.position = Vector2(88, 17)
			badge.size = Vector2(34, 11)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			card.add_child(badge)

		if meta.get("is_empty", true):
			card.texture = TEX_SLOT_EMPTY
			card.material = null
			lbl_chapter.offset_top = 2.0
			lbl_chapter.offset_bottom = -2.0
			lbl_chapter.text = "-- 没有档案 --"
			lbl_chapter.modulate = Color(0.75, 0.75, 0.75, 0.9)
			badge.visible = false
		else:
			card.texture = TEX_SLOT_ACTIVE
			var diff := SaveManagerClass.normalize_difficulty(meta.get("difficulty", SaveManagerClass.DIFFICULTY_NORMAL))
			var is_hard := diff == SaveManagerClass.DIFFICULTY_HARD
			var mat := card.material as ShaderMaterial
			if mat == null or mat.shader != SAVE_CARD_SHADER:
				mat = ShaderMaterial.new()
				mat.shader = SAVE_CARD_SHADER
				card.material = mat
			mat.set_shader_parameter("is_hard", is_hard)
			var ch_name: String = meta.get("chapter_name", "序章 一寸之遥的呼吸")
			lbl_chapter.offset_top = 1.0
			lbl_chapter.offset_bottom = -6.0
			lbl_chapter.text = ch_name
			lbl_chapter.modulate = Color(1.0, 1.0, 1.0, 1.0)
			badge.text = diff
			badge.modulate = Color(1.0, 0.75, 0.75) if is_hard else Color(0.82, 0.95, 1.0)
			badge.visible = true


func _is_confirm_action(event: InputEvent) -> bool:
	if event.is_action_pressed("yes") or event.is_action_pressed("start") or event.is_action_pressed("ui_accept"):
		return true
	if event is InputEventKey and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE or event.keycode == KEY_Z):
		return true
	return false


func _is_cancel_action(event: InputEvent) -> bool:
	if event.is_action_pressed("no") or event.is_action_pressed("ui_cancel"):
		return true
	if event is InputEventKey and (event.keycode == KEY_X or event.keycode == KEY_ESCAPE):
		return true
	return false
