extends RefCounted

const SUPPORTS := preload("res://scripts/prep_support_service.gd")


static func run(check: Callable) -> void:
	var original_state := SupportStore.export_state()
	SupportStore.reset_state()
	var total := SupportStore.PAIRS.size() * 3
	check.call(SUPPORTS.get_completion_stats() == {"unlocked": 0, "total": total, "percent": 0},
		"preparation support progress starts at zero and counts three ranks per pair")
	check.call(not SUPPORTS.build_replay_dialogue("忒", "伊萨尔", 1).ok,
		"preparation support replay rejects locked ranks")
	var pair := SupportStore.find_pair("忒", "伊萨尔")
	SupportStore.add_points("忒", "伊萨尔", pair.threshold_a)
	var unlocked_c := SupportStore.level_up("忒", "伊萨尔")
	var unlocked_b := SupportStore.level_up("忒", "伊萨尔")
	check.call(unlocked_c and unlocked_b and SUPPORTS.get_completion_stats() == {
		"unlocked": 2, "total": total, "percent": floori(200.0 / total),
	}, "preparation support progress counts unlocked ranks across the entire roster")
	var supports := SUPPORTS.get_unit_supports("伊萨尔")
	check.call(supports.size() == 1 and supports[0].partner == "忒"
		and supports[0].affinity == pair.affinity_of("忒") and supports[0].level == 2
		and supports[0].level_text == "B" and supports[0].unlocked_ranks == [1, 2],
		"preparation support list includes partner, affinity and attained ranks")
	var locked_supports := SUPPORTS.get_unit_supports("艾莲")
	check.call(locked_supports.size() == 1 and locked_supports[0].level == 0
		and locked_supports[0].unlocked_ranks.is_empty() and SUPPORTS.get_unit_supports("路人").is_empty(),
		"preparation support list preserves registered partners with no attained ranks")
	check.call(not SUPPORTS.build_replay_dialogue("忒", "伊萨尔", 0).ok
		and not SUPPORTS.build_replay_dialogue("忒", "伊萨尔", 3).ok
		and not SUPPORTS.build_replay_dialogue("忒", "路人", 1).ok,
		"preparation support replay rejects out-of-range ranks and unregistered pairs")

	SupportStore.set_story_flags({
		"isar_left_once": true, "te_ch12_promoted": true, "te_promotion_route": "ranger",
	})
	var unlocked_a := SupportStore.level_up("忒", "伊萨尔")
	var before_replay := SupportStore.export_state()
	var replay := SUPPORTS.build_replay_dialogue("伊萨尔", "忒", 3)
	check.call(unlocked_a and replay.ok and replay.lines == pair.a_lines_ranger
		and replay.portraits.get("忒") is Texture2D and replay.portraits.get("伊萨尔") is Texture2D,
		"preparation support replay accepts reverse pair order and loads the route dialogue and portraits")
	check.call(SupportStore.export_state() == before_replay,
		"preparation support replay leaves support progress and story flags intact")
	SupportStore.reset_state(original_state)
