extends "res://tests/content/test_campaign_integration.gd"

## Creator smoke test. Use real title and map menu actions on an untouched
## first chapter or isolated chapter trial, then reload the saved battle.
func _new_controller() -> bool:
	var scene := CAMPAIGN if OS.get_environment("LOST_MEDIA_ARCHIVE").is_empty() else "res://addons/lost_media/campaign.tscn"
	controller = load(scene).instantiate()
	controller.pack_id = OS.get_environment("LOST_CREATOR_PACK")
	controller.storage_root = storage_root
	controller.automated_test = true
	add_child(controller)
	return await _wait_until(func(): return controller.state == "title")


func _snapshot() -> Array:
	return [_battle_signature(), _bm().turn, _level().event_status,
			_level().story_event_flags, _level().chapter_event_flags].duplicate(true)


func _dispose_controller() -> void:
	await super._dispose_controller()
	# --fixed-fps advances timers faster than the audio thread mixes. Give
	# stopped Ogg streams real mixer cycles and main-thread cleanup frames.
	for frame in 12:
		OS.delay_msec(20)
		await get_tree().process_frame


func _exercise() -> bool:
	var chapter := OS.get_environment("LOST_CREATOR_CHAPTER")
	if chapter.is_empty():
		if not check(await _new_controller(), "战役标题加载成功"):
			return false
		chapter = str(controller.chapter_ids[0])
		if not check(_title_button("新游戏") and await _wait_until(func(): return _playing(chapter), 4200),
				"首章进入玩家回合 · " + chapter):
			return false
	else:
		var trial = load("res://addons/lost_creator/chapter_preview.tscn").instantiate()
		trial.automated_test = true
		add_child(trial)
		controller = trial.controller
		if not check(await _wait_until(func(): return _playing(chapter), 4200), "临时试玩进入玩家回合 · " + chapter):
			return false
		if not check(controller.storage_root == storage_root and controller.current_envelope.recruited.is_empty()
				and controller.current_envelope.roster.is_empty() and controller.current_envelope.story_flags.is_empty(),
				"独立临时目录，无前章继承"):
			return false
	var before := _snapshot()
	if not check(_map_menu_index(1) and await _wait_until(_cursor_ready), "地图菜单保存"):
		return false
	var saved: Dictionary = controller.current_envelope
	if not check(saved.get("state") == "battle" and saved.get("chapter_id") == chapter, "写入战场存档"):
		return false
	if not await _restart_and_continue(chapter):
		return false
	return check(before == _snapshot(), "重载后的单位、回合与事件状态一致")


func _run() -> void:
	var slot := OS.get_environment("LOST_CREATOR_SLOT")
	if not slot.begins_with("p8_") or not slot.is_valid_ascii_identifier() or OS.get_environment("LOST_CREATOR_PACK").is_empty():
		push_error("请通过战役工坊运行此测试。")
		get_tree().quit(1)
		return
	storage_root = "res://tests/.runtime_saves/" + slot
	legacy_original_root = SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = storage_root.path_join("legacy")
	Engine.time_scale = 6.0
	Global.map_battle_enabled = true
	deterministic_fixture = false
	var passed := await _exercise()
	await _dispose_controller()
	Engine.time_scale = 1.0
	SaveManagerClass.storage_directory = legacy_original_root
	if passed and failures == 0:
		print("CREATOR SMOKE PASSED: ", OS.get_environment("LOST_CREATOR_PACK"))
		get_tree().quit(0)
	else:
		get_tree().quit(1)
