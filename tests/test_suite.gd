extends Node

## 按用例名运行指定测试，等待每个用例回报结果后汇总退出码。

const CASES := ["audio_manager", "chapter_title", "dialogue_cursors", "level_scenes", "story_maps", "story_campaign", "difficulty_and_new_features", "party_funds", "deferred_items", "fe8_item_catalog", "shop", "map_features", "prologue_and_boosters", "ch1_convoy", "ch1_garr_and_balance", "map_unit_fixes", "strike_skills", "tileset_resources", "terrain_info", "campaign_save", "regressions", "allied_turns", "runner", "item_lifecycle", "attack_range_union",
	"battle_sequence", "battle_forecast", "battle_presentation", "enemy_ai", "canto", "rescue", "phase_end", "chapter_save_menu",
	"bm_public_api", "level_system", "convoy_event", "support", "unified_skills", "save_system", "battle_animation", "battle_animation_resources", "promotion_and_supports", "campaign_finale", "campaign_late", "campaign_13_15", "campaign_16_18", "campaign_19_21", "campaign_22", "campaign_ending", "chapter_rule_lifetime", "movement_rules", "tactical_save", "weather", "battle_weather", "preparations", "preparations_ui"]

func _ready() -> void:
	var failures := 0
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/suite"
	var cases := Array(OS.get_cmdline_user_args()).filter(func(arg: String): return not arg.begins_with("--ui-theme="))
	if cases.is_empty():
		cases.assign(CASES)
	for case_name in cases:
		print("SUITE START: ", case_name)
		SaveManager.activate_game_data({})
		var script = load("res://tests/test_%s.gd" % case_name)
		if script == null or not script.can_instantiate():
			get_tree().quit(1)
			return
		var test = script.new()
		var result := [-1]
		test.set_meta("suite", true)
		test.completed.connect(func(code: int): result[0] = code)
		add_child(test)
		var started := Time.get_ticks_msec()
		var timeout_ms := 180000 if case_name in ["battle_animation_resources", "battle_presentation"] else (120000 if case_name in ["level_scenes", "story_maps"] else (90000 if case_name in ["story_campaign", "ch1_garr_and_balance", "difficulty_and_new_features", "promotion_and_supports", "campaign_finale", "campaign_late", "campaign_13_15", "campaign_16_18", "campaign_19_21", "campaign_22", "campaign_ending", "tactical_save", "chapter_save_menu", "chapter_title"] else 30000))
		while result[0] == -1 and Time.get_ticks_msec() - started < timeout_ms:
			await get_tree().process_frame
		if result[0] != 0:
			push_error("SUITE FAILED: %s (code %d)" % [case_name, result[0]])
			failures += 1
		test.queue_free()
		await get_tree().process_frame
		print("SUITE PASS: " if result[0] == 0 else "SUITE FAIL: ", case_name)
	print("SUITE ALL PASSED" if failures == 0 else "SUITE FAILURES: %d" % failures)
	get_tree().quit(1 if failures else 0)
