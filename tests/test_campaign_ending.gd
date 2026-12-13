extends "res://tests/test_case.gd"

## 验证终章后段的证人撤离和封铃流程，并覆盖持刃保护与临时护送者的退场规则。

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter
const WITNESSES := preload("res://scene/level/witness_hall_rules.gd")
const BELLS := preload("res://scene/level/bell_sealing_rules.gd")
const SWORD_GUARD := preload("res://scripts/battle_sword_guard.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")

var failures := 0
var level: QUIET_CHAPTER
var bm: BattleManager
var rules: RefCounted

func _ready() -> void:
	await _load(23, {
		"save_kind": "chapter_start", "chapter_id": "level_23", "chapter_scene": SNAPSHOT.CHAPTERS.level_23.scene,
		"story_flags": {"first_bell_handed_over": true, "echo_gate_rubbing_recovered": true}, "difficulty": "困难",
	})
	bm.add_unit(ROSTER.spawn(level, "eve", Vector2i(15, 20), 0, {}))
	var next := await _witness_hall()
	await _load(24, next)
	await _seal_the_chamber()
	await _load(24, {
		"save_kind": "chapter_start", "chapter_id": "level_24", "chapter_scene": SNAPSHOT.CHAPTERS.level_24.scene,
		"story_flags": {"demon_king_released": true}, "fallen": ["haine", "daning", "eve"], "difficulty": "困难",
	})
	var deputy: Unit = rules.unit("spear_deputy")
	check(deputy != null and BattleCalculator.is_sacred_weapon(deputy.current_weapon), "a legacy party without a relic wielder can finish the campaign")
	level.queue_free()
	await get_tree().process_frame
	SaveManager.activate_game_data({})
	print("CAMPAIGN_ENDING: %d failures" % failures)
	quit(1 if failures else 0)

func _load(chapter: int, data: Dictionary) -> void:
	if is_instance_valid(level):
		level.queue_free()
		await get_tree().process_frame
	SaveManager.activate_game_data(data)
	var scene := load(SNAPSHOT.CHAPTERS["level_%d" % chapter].scene) as PackedScene
	var instance := scene.instantiate()
	instance.set_script(QUIET_CHAPTER)
	level = instance as QUIET_CHAPTER
	level.chapter = chapter
	add_child(level)
	bm = level.battle_manager
	rules = bm.chapter_rules
	bm.interaction.talk_scene = null
	check(not level.get_opening_dialogue().lines.is_empty() and not level.get_ending_dialogue().lines.is_empty(),
		"chapter %d has openings and endings" % chapter)

func _witness_hall() -> Dictionary:
	var te: Unit = rules.unit("te")
	var chief: Unit = rules.unit("chief")
	var west: Dictionary = WITNESSES.ROUTES.west_open
	var east: Dictionary = WITNESSES.ROUTES.east_open
	check(level.story_flags.get("echo_gate_rubbing_recovered", false), "chapter 22's rubbing reaches the witnesses")
	check(not level.get_boss_battle_dialogue(te, chief).lines.is_empty()
		and not level.get_boss_defeat_dialogue(chief, te).lines.is_empty(), "chapter 23 has both boss dialogues")
	check(_cost(te, WITNESSES.EAST_GATE) < 0, "the eastern gate starts locked")
	await _command(te, east.cell, "开门")
	await _load(23, SNAPSHOT.capture(level))
	te = rules.unit("te")
	chief = rules.unit("chief")
	check(_cost(te, WITNESSES.EAST_GATE) > 0 and not rules.progress.get("west_open", false),
		"the opened gate persists before the other group is contacted")
	await _command(te, west.cell, "接应")
	for actor in bm.units.duplicate():
		if actor.team == 1 and actor != chief:
			bm.remove_unit(actor)
	for turn in range(1, 8):
		await rules.end_round(turn)
	check(rules.progress.get("escaped_witness_group", false) and rules.progress.get("escaped_guard_group", false),
		"the two groups walk out on their own routes")
	check(rules.outcome() == 0, "witnesses escaping is insufficient while the commander holds the hall")
	bm.remove_unit(chief)
	check(rules.outcome() == 1, "the commander and both escorts finish the chapter")
	await level._prepare_chapter_clear()
	await level._prepare_chapter_clear()
	var daning: Unit = rules.unit("daning")
	check(daning != null and daning.rank_sword == Weapon.WeaponRank.S and daning.current_weapon.item_id == &"mingjie",
		"Daning joins with the equipped S-rank sword")
	check(daning.inventory.filter(func(item): return item.item_id == &"mingjie").size() == 1, "repeated settlement never duplicates the sword")
	check(daning.class_data.is_promoted and _has_skill(daning, &"keep_edge"), "Daning has the promoted class and its sword skill")
	var next := SNAPSHOT.next_chapter(level)
	check(next.chapter_id == "level_24" and next.story_flags.get("demon_king_released", false)
		and next.story_flags.get("daning_joined", false), "the final chapter inherits the party, weapon and release")
	return next

func _seal_the_chamber() -> void:
	var te: Unit = rules.unit("te")
	var daning: Unit = rules.unit("daning")
	var chief: Unit = rules.unit("chief")
	var south: Dictionary = BELLS.BELL_ROUTES.south
	var north: Dictionary = BELLS.BELL_ROUTES.north
	var west: Dictionary = BELLS.BELL_ROUTES.west
	check(chief.hp < chief.max_hp and chief.get_meta("armor_intact"), "the final boss carries the king's wound")
	check(chief.current_weapon != null and chief.current_weapon.item_id == &"throne_sweep"
		and chief.current_weapon.max_range == 3, "the final boss equips his three-range attack through the runtime roster")
	check(level.story.portrait("魔王") != null and not level.get_boss_battle_dialogue(daning, chief).lines.is_empty(),
		"the final boss has a portrait and encounter dialogue")
	check(BattleCalculator.is_effective_against(daning.current_weapon, chief), "the sacred sword is effective against the final boss")
	await _command(te, BELLS.PICKUP_CELLS[0], "取铃")
	_move(te, BELLS.PICKUP_CELLS[1])
	check(rules.command_at(te).is_empty(), "a unit can carry only one bell")
	var te_cell := Vector2i(16, 22)
	var carrier := _disposable_escort()
	await _command(carrier, BELLS.PICKUP_CELLS[1], "取铃")
	var safe_cell := Vector2i(20, 18)
	_move(carrier, safe_cell)
	bm.selected_unit = carrier
	bm.finalize_action()
	_move(carrier, Vector2i(16, 15))
	check(_cost(te, carrier.cell) < 0, "the cracked center cannot hold a dropped bell")
	bm.remove_unit(carrier)
	await _load(24, SNAPSHOT.capture(level))
	te = rules.unit("te")
	daning = rules.unit("daning")
	chief = rules.unit("chief")
	check(rules.progress.get("north_drop", []) == [safe_cell.x, safe_cell.y]
		and level.tile_map.has_node("DroppedBell_north"), "a fallen carrier drops its bell on the last reachable tile and the marker persists")
	await _command(daning, safe_cell, "取铃")
	_move(daning, south.rack)
	check(rules.command_at(daning).is_empty(), "a bell cannot be placed in a different region's rack")
	await _command(daning, north.rack, "归位")
	await _command(daning, BELLS.PICKUP_CELLS[2], "取铃")
	await _command(te, south.rack, "归位")
	await _command(daning, west.rack, "归位")
	_move(te, south.rail)
	check(rules.command_at(te).is_empty() and not rules.progress.get("seals_ready", false),
		"three bells alone cannot close the gates")
	_move(te, te_cell)

	chief.hp = 1
	await _strike(te, chief, 10, 100)
	check(chief.hp == 1 and not rules.progress.get("armor_broken", false), "normal critical cannot kill or crack the boss")
	chief.hp = chief.max_hp
	var sword_guard := SWORD_GUARD.new(daning)
	await _strike(daning, chief, 9, 0, sword_guard)
	check(rules.progress.get("armor_broken", false), "the real sword strike cracks the armor")
	var before := daning.hp
	await _strike(chief, daning, 7, 0, sword_guard)
	check(daning.hp == before - 4, "the first counter loses three damage after Daning hits")
	await _strike(chief, daning, 7, 0, sword_guard)
	check(daning.hp == before - 11, "the following counter has full damage")
	chief.hp = floori(chief.max_hp * 0.5) + 1
	await rules.after_combat(daning, chief)
	check(rules.unit("chief") != null and not rules.progress.get("demon_repelled", false),
		"the broken boss holds its ground above half health")
	await _strike(te, chief, chief.max_hp * 2, 100)
	check(chief.hp == 1 and rules.unit("chief") != null, "the cracked boss also stays alive before retreat")
	await rules.after_combat(te, chief)
	check(rules.unit("chief") == null and rules.progress.get("demon_repelled", false)
		and rules.progress.get("seals_ready", false), "the wounded boss retreats before all three gates become available")
	await _command(te, north.rail, "落闸")
	await _load(24, SNAPSHOT.capture(level))
	te = rules.unit("te")
	check(rules.unit("chief") == null and rules.progress.get("north_sealed", false)
		and rules.progress.get("seals_ready", false), "retreat and sealed gates survive a battle reload")
	await _command(te, west.rail, "落闸")
	check(rules.outcome() == 0, "two gates do not end the campaign")
	await _command(te, south.rail, "落闸")
	check(rules.outcome() == 1, "the third gate wins the campaign")
	await level._prepare_chapter_clear()
	var completed := SNAPSHOT.next_chapter(level)
	SNAPSHOT.resume_legacy_campaign(completed)
	check(completed.save_kind == "cleared" and completed.chapter_id == "cleared" and completed.chapter_scene == ""
		and completed.story_flags.get("demon_king_resealed", false), "a cleared campaign remains cleared when loaded")
	check(SaveManager.advance_chapter(level, SaveManager.current_slot) and SaveManager.get_slot_meta(SaveManager.current_slot).get("save_kind") == "cleared",
		"the final checkpoint is written and reopens as a completed campaign")
	check(level.get_ending_dialogue().lines.any(func(line): return str(line).contains("战役完成")),
		"the ending includes a visible completion cue")

func _disposable_escort() -> Unit:
	var actor := (load("res://scene/character/units/player_team/te/te.tscn") as PackedScene).instantiate() as Unit
	actor.name = "TestBellCarrier"
	actor.unit_id = &"test_bell_carrier"
	level.units_node.add_child(actor)
	_move(actor, Vector2i(17, 12))
	bm.add_unit(actor)
	return actor

func _strike(attacker: Unit, defender: Unit, damage: int, crit: int, sword_guard: SWORD_GUARD = null) -> void:
	var strike := {"weapon": attacker.current_weapon, "hit": 100, "crit": crit, "damage": damage}
	await bm.combat._resolve_strike(attacker, defender, strike, {"damage": false, "kill": false}, null, sword_guard)

func _command(actor: Unit, cell: Vector2i, command: String) -> void:
	_move(actor, cell)
	bm.selected_unit = actor
	bm.state = BattleManager.State.ACTION_MENU
	check(rules.command_at(actor) == command, "%s at %s" % [command, cell])
	await rules.perform_command(actor, command)

func _move(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.position = Vector2(cell) * Global.TILE_SIZE

func _cost(unit: Unit, cell: Vector2i) -> int:
	return Pathfinder.get_terrain_cost(bm.tile_map, cell, unit.move_table)

func _has_skill(unit: Unit, skill_id: StringName) -> bool:
	return unit.get_all_active_skills().any(func(skill): return skill.skill_id == skill_id)

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
