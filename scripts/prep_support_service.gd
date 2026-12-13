class_name PrepSupportService
extends RefCounted

const CHAPTER_DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const MAX_RANK := 3


static func get_completion_stats() -> Dictionary:
	var total := SupportStore.PAIRS.size() * MAX_RANK
	var unlocked := 0
	for pair in SupportStore.PAIRS:
		unlocked += clampi(SupportStore.get_level(pair.unit_a, pair.unit_b), 0, MAX_RANK)
	var percent := floori(100.0 * unlocked / total) if total > 0 else 0
	return {"unlocked": unlocked, "total": total, "percent": percent}


static func get_unit_supports(unit_name: String) -> Array[Dictionary]:
	var supports := SupportStore.get_supports_of(unit_name)
	for support in supports:
		var level := clampi(support.level, 0, MAX_RANK)
		var unlocked_ranks: Array[int] = []
		for rank in range(1, level + 1):
			unlocked_ranks.append(rank)
		support["level"] = level
		support["level_text"] = SupportStore.LEVEL_TEXT[level]
		support["unlocked_ranks"] = unlocked_ranks
	return supports


static func build_replay_dialogue(unit_name: String, partner_name: String, rank: int) -> Dictionary:
	if unit_name == partner_name or rank < 1 or rank > SupportStore.get_level(unit_name, partner_name):
		return {"ok": false}
	var pair := SupportStore.find_pair(unit_name, partner_name)
	if pair == null:
		return {"ok": false}
	var lines := pair.lines_for_level(rank, SupportStore.story_flags)
	if lines.is_empty():
		return {"ok": false}
	var portraits := {
		unit_name: CHAPTER_DIALOGUE.load_portrait_texture(unit_name, pair.card_of(unit_name)),
		partner_name: CHAPTER_DIALOGUE.load_portrait_texture(partner_name, pair.card_of(partner_name)),
	}
	return {"ok": true, "lines": lines.duplicate(true), "portraits": portraits}
