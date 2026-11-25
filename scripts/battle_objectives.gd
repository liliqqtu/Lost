extends RefCounted

static func check(bm) -> void:
	if bm.battle_over or bm.state == BattleManager.State.BATTLE_ANIM:
		return
	var result := 0
	if bm.chapter_rules != null:
		result = bm.chapter_rules.outcome()
	else:
		var has_player: bool = bm.units.any(func(unit): return unit.team == 0)
		var has_enemy: bool = bm.units.any(func(unit): return unit.team == 1)
		if not has_enemy:
			result = 1
		elif not has_player:
			result = -1
	if result == 0:
		return
	bm.battle_over = true
	bm.cursor.set_process(false)
	if result > 0:
		SupportStore.on_chapter_cleared()
		print("=== 我方胜利（回合 %d）===" % bm.turn)
		bm.victory_achieved.emit()
	else:
		SupportStore.on_chapter_failed()
		print("=== 我方败北（回合 %d）===" % bm.turn)
		bm.defeat_occurred.emit()
