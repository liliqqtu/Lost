extends "res://tests/content/test_campaign_integration.gd"

## Native title/confirmation and checkpoint-controller stale-session UX.
## A second Store represents another independently loaded process without
## creating a second battle scene (native globals deliberately aren't shared
## between actual game instances). Store suite also launches real subprocess.
const STORE := preload("res://scripts/content/content_campaign_store.gd")


func _wait_real(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		var bm := _bm()
		if bm != null and bm.state == BattleManager.State.DIALOGUE:
			_press(bm, &"start")
		await get_tree().process_frame
		OS.delay_msec(1)
	return false


func _slot_files(path: String) -> Dictionary:
	var files := {}
	for name in DirAccess.get_files_at(path.get_base_dir()):
		if name.begins_with(path.get_file()):
			files[name] = FileAccess.get_file_as_string(path.get_base_dir().path_join(name))
	return files


func _menu_notice_contains(value: String) -> bool:
	for control in controller.find_children("*", "Label", true, false):
		if control.is_visible_in_tree() and value in control.text:
			return true
	return false


func _run() -> void:
	storage_root = "res://tests/.runtime_saves/p62_campaign_conflict_" + str(Time.get_ticks_usec())
	legacy_original_root = SaveManagerClass.storage_directory
	Engine.time_scale = 6.0
	var initialized: bool = await _new_controller()
	if not check(initialized, "real campaign title assembled") or not check(_title_button("新游戏") and await _wait_real(func(): return _playing(CH1)), "actual New button starts first chapter"):
		get_tree().quit(1)
		return
	var path := storage_root.path_join(PACK).path_join("slot_1.json")
	var external := STORE.new(PACK, controller.campaign_identity, controller.chapter_ids, storage_root)
	var advanced := external.load_slot(1)
	advanced.chapter_id = CH2
	advanced.gold = 77
	check(external.save_slot(1, advanced), "second session writes a newer chapter while player remains in old battle")
	var committed := _slot_files(path)
	var saved: bool = await controller.save_level(_level())
	check(not saved and "存档已在其他会话更新" in controller.last_error and _slot_files(path) == committed, "actual controller Save surfaces stale-session reload notice")
	saved = await controller.save_level(_level())
	check(not saved and _slot_files(path) == committed, "repeated controller Save does not refresh stale expectation")

	# Same finalizer as real victory, with controlled terminal flags to avoid
	# playing another entire battle after the existing natural-campaign suite.
	_bm().battle_over = true
	_level().result = 1
	controller.chapter_completed(_level())
	check(await _wait_real(func(): return controller.state == "error"), "stale chapter completion enters save-error menu")
	check(_menu_notice_contains("其他会话更新") and not _title_button("重试保存") and _slot_files(path) == committed, "stale settlement disables retry and preserves newer slot")
	check(_title_button("返回标题") and await _wait_real(func(): return controller.state == "title"), "player returns to title from stale settlement")
	check(_title_button("新游戏") and await _wait_real(func(): return controller.state == "confirm_new"), "New prompts before archiving occupied slot")
	advanced.gold = 78
	check(external.save_slot(1, advanced), "second session saves while New confirmation visible")
	committed = _slot_files(path)
	check(_title_button("确认新游戏") and await _wait_real(func(): return controller.state == "title"), "stale New confirmation returns to title instead of creating battle")
	check(_menu_notice_contains("其他会话更新") and _slot_files(path) == committed, "New confirmation conflict retains all files")
	check(_title_button("继续") and await _wait_real(func(): return _playing(CH2)), "explicit title Continue loads the latest chapter")
	check(controller.current_envelope.get("gold") == 78, "explicit Continue restores second session data")
	check(await controller.save_level(_level()), "freshly reloaded native battle can save again")

	controller.show_title()
	await get_tree().process_frame
	var damaged := FileAccess.open(path, FileAccess.WRITE)
	check(damaged != null, "prepare own isolated damaged primary")
	if damaged == null:
		get_tree().quit(1)
		return
	damaged.store_string("{P62 damaged")
	damaged.close()
	check(_title_button("继续") and await _wait_real(func(): return controller.state == "confirm_recovery"), "Continue offers actual backup recovery confirmation")
	var fallback := external.load_slot(1)
	check(not fallback.is_empty() and external.recovered_backup, "other session also observes the backup")
	fallback.gold = 91
	check(external.save_slot(1, fallback), "other session saves recovered progress during confirmation")
	committed = _slot_files(path)
	check(_title_button("继续恢复") and await _wait_real(func(): return controller.state == "title"), "stale backup recovery confirmation refuses old snapshot")
	check(_menu_notice_contains("其他会话更新") and _slot_files(path) == committed, "recovery conflict leaves repaired primary and archived bytes untouched")
	check(_title_button("继续") and await _wait_real(func(): return _playing(CH2)) and controller.current_envelope.get("gold") == 91, "explicit Continue now reads the recovered latest checkpoint")
	controller.show_title()
	await get_tree().process_frame
	check(_title_button("新游戏") and await _wait_real(func(): return controller.state == "confirm_new") and _title_button("确认新游戏") and await _wait_real(func(): return _playing(CH1)), "fresh New confirmation archives observed slot and starts chapter one")
	var preserved := false
	for bytes in _slot_files(path).values():
		preserved = preserved or bytes == committed[path.get_file()]
	check(preserved, "confirmed New preserves previously current primary bytes")

	await _dispose_controller()
	SaveManagerClass.storage_directory = legacy_original_root
	Engine.time_scale = 1.0
	print("CONTENT CAMPAIGN SESSION CONFLICT CHECKS: ", checks)
	print("CONTENT CAMPAIGN SESSION CONFLICT FAILED: ", failures)
	get_tree().quit(0 if failures == 0 else 1)
