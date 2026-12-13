extends "res://tests/test_case.gd"

## 经过真实换场和槽位菜单验证存档选择与跨章继承。
# 保留三个实际场景的资源引用，避免两次换场重复从磁盘加载。
const PROLOGUE := preload("res://scene/level/level_0/level_0.tscn")
const NEXT_CHAPTER := preload("res://scene/level/level_1/level_1.tscn")
const SAVE_MENU := preload("res://scene/ui/save_slot_menu.tscn")

class QuietPrologue extends "res://scene/level/level_0/level_0.gd":
	func _start_level_flow() -> void:
		pass

	func _prepare_chapter_clear() -> void:
		pass

	func get_ending_dialogue() -> Dictionary:
		return {}

var _failures := 0


func _ready() -> void:
	await get_tree().process_frame
	var suite_scene := get_tree().current_scene
	var previous_storage := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/chapter_save_menu"
	_clear_test_slots()
	await _test_manual_save()
	_restore_suite_scene(suite_scene)
	await get_tree().process_frame
	await _test_skip()
	_restore_suite_scene(suite_scene)
	_clear_test_slots()
	SaveManagerClass.storage_directory = previous_storage
	quit(1 if _failures else 0)


func _test_manual_save() -> void:
	_check(SaveManagerClass.MAX_SLOTS == 10, "存档提供十个槽位")
	_check(SaveManager.save_to_slot(9, {"version": 1, "chapter_id": "level_2"}), "准备已有记录的第 9 槽")
	_check(not SaveManager.start_new_game(1).is_empty(), "准备第 1 槽序章记录")
	var previous_slot_1 := FileAccess.get_file_as_string(SaveManager.get_slot_path(1))
	var previous_slot_9 := FileAccess.get_file_as_string(SaveManager.get_slot_path(9))
	var menu := await _open_chapter_save_menu(4)
	if menu == null:
		return
	_check(SaveManager.current_slot == 1 and menu.selected_slot_index == 0, "通关后进入手动存档并选中当前槽")
	_check(FileAccess.get_file_as_string(SaveManager.get_slot_path(1)) == previous_slot_1
		and not SaveManager.has_save(10), "等待选择时保留原记录，未创建新存档")
	var scroll_bar := menu.get_node("SlotScrollBar") as VScrollBar
	var slot_position := menu.get_node("SlotPosition") as Label
	_check(menu.slot_cards.size() == 3 and scroll_bar.visible and scroll_bar.value == 0.0,
		"界面只显示三张卡，滚动条从顶部开始")
	for step in 8:
		_press(menu, &"ui_down")
	_check(menu.selected_slot_index == 8, "方向键滚动到第 9 槽")
	_press(menu, &"yes")
	_check(menu.confirm_dialog.visible, "已有记录的槽位需要确认覆盖")
	_press(menu, &"no")
	_check(not menu.confirm_dialog.visible and FileAccess.get_file_as_string(SaveManager.get_slot_path(9)) == previous_slot_9,
		"取消覆盖保留第 9 槽原档")
	_press(menu, &"ui_down")
	_check(menu.selected_slot_index == 9 and scroll_bar.value == 7.0 and slot_position.text == "10／10",
		"第 10 槽可选，滚动条与位置提示移到列表末尾")
	_press(menu, &"yes")
	var next_chapter := await _wait_for_scene(NEXT_CHAPTER.resource_path) as Level
	var saved := SaveManager.get_slot_meta(10)
	_check(saved.get("chapter_scene") == NEXT_CHAPTER.resource_path and saved.get("save_kind") == "chapter_start"
		and SaveManager.current_slot == 10, "第 10 槽写入下一章节快照并成为当前槽")
	_check(FileAccess.get_file_as_string(SaveManager.get_slot_path(1)) == previous_slot_1,
		"选择新槽位保存后第 1 槽原档仍完整")
	_check_next_chapter(next_chapter, 4)


func _test_skip() -> void:
	_check(not SaveManager.load_from_slot(1).is_empty(), "读取序章原档以验证跳过保存")
	var previous_slot_1 := FileAccess.get_file_as_string(SaveManager.get_slot_path(1))
	var previous_slot_10 := FileAccess.get_file_as_string(SaveManager.get_slot_path(10))
	var menu := await _open_chapter_save_menu(6)
	if menu == null:
		return
	_press(menu, &"no")
	_check(menu.confirm_dialog.visible, "取消存档时先询问是否跳过")
	_press(menu, &"ui_left")
	_press(menu, &"yes")
	var next_chapter := await _wait_for_scene(NEXT_CHAPTER.resource_path) as Level
	_check(SaveManager.current_slot == 1
		and FileAccess.get_file_as_string(SaveManager.get_slot_path(1)) == previous_slot_1
		and FileAccess.get_file_as_string(SaveManager.get_slot_path(10)) == previous_slot_10,
		"跳过后不改动磁盘槽位")
	_check_next_chapter(next_chapter, 6)


func _open_chapter_save_menu(te_level: int) -> SaveSlotMenu:
	var level := PROLOGUE.instantiate()
	level.set_script(QuietPrologue)
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var te := level.get_node("Units/Te") as Unit
	te.lv = te_level
	level.battle_manager.battle_over = true
	level.battle_manager.victory_achieved.emit()
	return await _wait_for_scene(SAVE_MENU.resource_path) as SaveSlotMenu


func _check_next_chapter(level: Level, te_level: int) -> void:
	if level == null:
		return
	var te := level.get_node("Units/Te") as Unit
	_check(level._playing_chapter_title and te.lv == te_level, "离开存档界面后播放下一章标题并继承队伍")


func _wait_for_scene(path: String) -> Node:
	var elapsed := 0.0
	while elapsed < 5.0:
		await get_tree().process_frame
		var current := get_tree().current_scene
		if current != null and current.scene_file_path == path and not SceneTransition.is_transitioning():
			return current
		elapsed += get_process_delta_time()
	_check(false, "等待切换到 %s 超时" % path)
	return null


func _restore_suite_scene(suite_scene: Node) -> void:
	var current := get_tree().current_scene
	get_tree().current_scene = suite_scene
	if current != null and current != suite_scene:
		current.queue_free()


func _press(menu: SaveSlotMenu, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	menu._unhandled_input(event)


func _clear_test_slots() -> void:
	for slot_id in range(1, SaveManagerClass.MAX_SLOTS + 1):
		SaveManager.delete_slot(slot_id)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error(message)
