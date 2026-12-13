extends "res://tests/test_campaign_late.gd"

## 在真实章节复用测试夹具，检查战术技能经过 JSON 存读后是否保留。
func _ready() -> void:
	var previous := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/tactical_save"
	SaveManager.current_slot = 1
	await _load_chapter(10)
	var te: Unit = rules.unit("te")
	var miko: Unit = rules.unit("miko")
	_move_fixture(te, Vector2i(10, 14))
	_move_fixture(miko, Vector2i(9, 14))
	bm.selected_unit = te
	bm.end_action(false)
	check(bm.tactical_skills.can_relay(miko), "存档前允许递令")
	check(SaveManager.save_level(level), "保存第十章")
	await _load_chapter(10, SaveManager.load_from_slot(1))
	miko = rules.unit("miko")
	check(bm.tactical_skills.can_relay(miko), "读档保留递令目标")
	bm.tactical_skills.on_player_turn_started()
	check(not bm.tactical_skills.can_relay(miko), "新回合清除递令目标")
	await _load_chapter(12)
	te = rules.unit("te")
	var guard: Unit = rules.unit("shuoen")
	guard.team = 0
	_move_fixture(te, Vector2i(6, 6))
	bm.selected_unit = guard
	check(bm.tactical_skills.can_bulwark(guard), "桥上允许稳阵")
	await bm.tactical_skills.perform_extra(guard, "稳阵")
	check(SaveManager.save_level(level), "保存第十二章")
	var snapshot := SaveManager.load_from_slot(1)
	await _load_chapter(12, snapshot)
	var chief: Unit = rules.unit("chief")
	te = rules.unit("te")
	_move_fixture(chief, Vector2i(6, 7))
	check(bm.tactical_skills.consume_bulwark_guard(chief, te) == rules.unit("shuoen"), "读档保留稳阵")
	check(bm.tactical_skills.consume_bulwark_guard(chief, te) == null, "护卫仅触发一次")
	_check_backup(snapshot)
	SaveManager.delete_slot(1)
	SaveManagerClass.storage_directory = previous
	quit(1 if failures else 0)


## JSON 语法正确但结构损坏时，读档和轮换备份都要跳过主档。
func _check_backup(snapshot: Dictionary) -> void:
	SaveManager.start_new_game(1)
	var file := FileAccess.open(SaveManagerClass.get_slot_path(1), FileAccess.WRITE)
	var broken := snapshot.duplicate(true)
	broken.cursor = {"_cell": [1]}
	file.store_string(JSON.stringify(broken))
	file.close()
	check(SaveManagerClass.get_slot_meta(1).cursor == snapshot.cursor, "坏光标回退到完整备份")
	SaveManager.start_new_game(1)
	var backup := FileAccess.get_file_as_string(SaveManagerClass.get_slot_path(1) + ".bak")
	check(JSON.parse_string(backup).cursor == snapshot.cursor, "坏主档不能覆盖备份")
	broken = snapshot.duplicate(true)
	broken.units[0].erase("visible")
	check(not SaveManagerClass._valid_data(broken), "拒绝缺失可见标记")
	broken = snapshot.duplicate(true)
	broken.units.append(broken.units[0])
	check(not SaveManagerClass._valid_data(broken), "拒绝重复单位 ID")
