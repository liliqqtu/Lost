extends "res://tests/content/test_campaign_session_conflicts.gd"

class FaultStore extends "res://scripts/content/content_campaign_store.gd":
	var fail_once := true
	func _replace_file(source: String, destination: String) -> bool:
		if fail_once and source.ends_with(".json.tmp"):
			fail_once = false
			return false
		return super._replace_file(source, destination)

func _run() -> void:
	storage_root = "res://tests/.runtime_saves/p63_campaign_retry_" + str(Time.get_ticks_usec())
	legacy_original_root = SaveManagerClass.storage_directory
	Engine.time_scale = 6.0
	if not check(await _new_controller(), "real campaign title") or not check(_title_button("新游戏") and await _wait_real(func(): return _playing(CH1)), "real New starts first chapter"):
		get_tree().quit(1)
		return
	check(await controller.save_level(_level()), "first battle save creates backup")
	var path := storage_root.path_join(PACK).path_join("slot_1.json")
	var fault := FaultStore.new(PACK, controller.campaign_identity, controller.chapter_ids, storage_root)
	check(not fault.load_slot(1).is_empty(), "fault store observes same slot")
	controller.store = fault
	_bm().battle_over = true
	_level().result = 1
	controller.chapter_completed(_level())
	check(await _wait_real(func(): return controller.state == "error"), "failed settlement presents retry menu")
	check(not controller.store.slot_conflict and _menu_notice_contains("请重试保存"), "IO failure not presented as another session")
	check(_title_button("重试保存") and await _wait_real(func(): return controller.state == "chapter_complete"), "actual retry button completes settlement")
	check(_title_button("下一章") and await _wait_real(func(): return _playing(CH2)), "actual next chapter button loads chapter two")
	check(controller.current_envelope.get("chapter_id") == CH2 and await controller.save_level(_level()), "chapter two is playable and writable")
	# A different session advances after a known IO error, before retry.
	fault = FaultStore.new(PACK, controller.campaign_identity, controller.chapter_ids, storage_root)
	check(not fault.load_slot(1).is_empty(), "second fault store observes current chapter")
	controller.store = fault
	_bm().battle_over = true
	_level().result = 1
	controller.chapter_completed(_level())
	check(await _wait_real(func(): return controller.state == "error") and not fault.slot_conflict, "second settlement encounters retryable IO error")
	var other := STORE.new(PACK, controller.campaign_identity, controller.chapter_ids, storage_root)
	var newest := other.load_slot(1)
	newest.gold = 127
	check(other.save_slot(1, newest), "other session commits after failure")
	var committed := _slot_files(path)
	check(_title_button("重试保存") and await _wait_real(func(): return not controller._operation_busy), "retry requested after other session commit")
	check(controller.state == "error" and _menu_notice_contains("其他会话更新") and not _title_button("重试保存") and _slot_files(path) == committed, "late conflict disables retry and protects newer files")
	check(_title_button("返回标题") and _title_button("继续") and await _wait_real(func(): return _playing(CH2)) and controller.current_envelope.get("gold") == 127, "Continue loads other session's latest progress")
	await _dispose_controller()
	SaveManagerClass.storage_directory = legacy_original_root
	Engine.time_scale = 1.0
	print("CAMPAIGN WRITE RETRY CHECKS: ", checks)
	print("CAMPAIGN WRITE RETRY FAILED: ", failures)
	get_tree().quit(0 if failures == 0 else 1)
