extends "res://tests/test_campaign_late.gd"

## 可选计时用例。保持首发站位不变，不播放移动与演出，也不以机器耗时作为通过条件。
const RUNS := 5


## 使用实际章节夹具，记录首轮决策和五轮的整批中位耗时。
func _ready() -> void:
	for chapter in [3, 10, 16]:
		await _load_chapter(chapter, {"difficulty": SaveManagerClass.DIFFICULTY_HARD})
		var actors := bm.units.filter(func(unit):
			return unit.team == 1 and unit.hp > 0 and unit.carried_by == null and not unit.has_acted)
		check(not actors.is_empty() and SaveManager.is_hard_difficulty(), "困难模式须有首发敌军")
		_measure_chapter(chapter, actors)
		await get_tree().process_frame
	quit(1 if failures else 0)


## 累加各次决策的独立计时，排除日志和关卡加载时间。
func _measure_chapter(chapter: int, actors: Array) -> void:
	var samples: Array[int] = []
	var reference := {}
	var chapter_blockers: Array = rules.blocked_cells()
	for iteration in RUNS:
		var total := 0
		for actor in actors:
			var start := Time.get_ticks_usec()
			var plan := EnemyAI.decide(actor, bm.units, bm.tile_map, bm.interaction.enemy_targets(actor), chapter_blockers)
			total += Time.get_ticks_usec() - start
			var summary := [plan.move_to, plan.target.unit_id if plan.target else &"", plan.weapon.item_id if plan.weapon else &""]
			if iteration == 0:
				reference[actor] = summary
				print("AI PLAN ", chapter, " ", actor.unit_id, " ", summary)
			else:
				check(summary == reference[actor], "同一配置的决策发生变化 %s" % actor.unit_id)
		samples.append(total)
	samples.sort()
	print("AI BENCH chapter=", chapter, " actors=", actors.size(), " median_us=", samples[RUNS >> 1])
