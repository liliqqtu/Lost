extends "res://tests/test_case.gd"

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter

var failures := 0
var level: QUIET_CHAPTER
var bm: BattleManager
var rules: RefCounted


func _ready() -> void:
	await _load_chapter(16)
	await _chapter_sixteen()
	await _chapter_sixteen_fallback_archer()
	await _load_chapter(17)
	await _chapter_seventeen()
	await _load_chapter(18)
	await _chapter_eighteen()
	await _chapter_eighteen_towrope_and_clear()
	if is_instance_valid(level):
		level.queue_free()
		await get_tree().process_frame
	SaveManager.activate_game_data({})
	print("CAMPAIGN_16_18: %d failures" % failures)
	quit(1 if failures else 0)


func _load_chapter(chapter: int, data: Dictionary = {}) -> void:
	print("CAMPAIGN_16_18 load chapter %d (%s)" % [chapter, data.get("save_kind", "direct entry")])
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


func _chapter_sixteen() -> void:
	var te: Unit = rules.unit("te")
	var eve: Unit = rules.unit("eve")
	var pursuer: Unit = level.units_node.get_node_or_null("Enemy/CrackedHorn") as Unit
	check(te != null and eve != null and pursuer != null and not bm.units.has(pursuer),
		"Ch16 spawns Te, Eve, and map_only pursuer CrackedHorn")
	check(not level.get_opening_dialogue().lines.is_empty() and level.get_opening_dialogue().clips.any(func(c): return c.bg != null),
		"Ch16 opening dialogue includes imported CG backdrops")
	check(not level.get_ending_dialogue().lines.is_empty(), "Ch16 ending dialogue loads authored text")
	check(level.story.portrait("裂角将") != null, "Ch16 CrackedHorn portrait resolves cleanly")
	check(_has_item(eve, &"snapped_string_bow"), "Ch16 start ensures Eve carries snapped_string_bow")

	bm.turn = 1
	await rules.on_player_turn(1)
	check(rules.progress.get("pine_road_cue", false), "Ch16 Turn 1 cues松林里有路")

	# Use 「掩护」 at (7, 10) on Turn 1 -> CrackedHorn skips Turn 1 pursuit.
	await _command(eve, Vector2i(7, 10), "掩护")
	await rules.on_enemy_turn(1)
	check(int(rules.progress.get("pursuit_step", 0)) == 0 and pursuer.cell == Vector2i(13, 2),
		"Ch16 cover stalls CrackedHorn pursuit on covered enemy turn")

	# Turn 2 without cover -> CrackedHorn advances one step down slope.
	bm.turn = 2
	await rules.on_enemy_turn(2)
	check(int(rules.progress.get("pursuit_step", 0)) == 1 and pursuer.cell == Vector2i(12, 5),
		"Ch16 CrackedHorn advances along pursuit cells on uncovered turn")

	# Clear roadblock (7,6) and contact bannerman (20,6).
	check(Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(7, 6), te.move_table) < 0,
		"Ch16 barricade (7,6) starts impassable")
	await _command(te, Vector2i(6, 6), "清障")
	check(rules.progress.get("barricade_cleared", false)
		and Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(7, 6), te.move_table) > 0,
		"clearing barricade converts (7,6) into passable supply road")
	await _command(te, Vector2i(19, 6), "接应")
	check(rules.progress.get("met_bannerman", false), "bannerman contact flagged")

	# Evacuate villagers & bannerman via South-West apron before allies & Te escape.
	for id in ["villager_a", "villager_b", "bannerman"]:
		var npc: Unit = rules.unit(id)
		_move_fixture(npc, Vector2i(2, 16))
	await rules.end_round(2)
	check(rules.progress.get("escaped_villager_a", false) and rules.progress.get("escaped_villager_b", false)
		and rules.progress.get("escaped_bannerman", false), "evacuees exit at (2,17)")

	_move_fixture(te, Vector2i(2, 17))
	check(rules.command_at(te) == "", "Te cannot escape before other player allies depart")
	for u in bm.units.duplicate():
		if u.team == 0 and u != te:
			_move_fixture(u, Vector2i(3, 17))
			check(rules.command_at(u) == "撤离", "ally can evacuate once evacuees are safe")
			await rules.perform_command(u, "撤离")
	await _command(te, Vector2i(2, 17), "撤离")
	check(rules.outcome() == 1, "Te escaping last wins Ch16")
	await level._prepare_chapter_clear()
	check(level.story_flags.get("frostgate_first_ring_seen", false)
		and level.story_flags.get("second_bell_bound_for_echo", false), "Ch16 victory flags updated")


func _chapter_sixteen_fallback_archer() -> void:
	var fallback_save := {"save_kind": "chapter_start", "chapter_id": "level_16",
		"chapter_scene": SNAPSHOT.CHAPTERS["level_16"].scene, "fallen": ["eve"]}
	await _load_chapter(16, fallback_save)
	var backup: Unit = rules.unit("loting_archer")
	check(backup != null and _has_item(backup, &"snapped_string_bow") and backup.rank_bow >= Weapon.WeaponRank.S,
		"Ch16 spawns backup Loting archer carrying snapped_string_bow when Eve is absent")
	_move_fixture(backup, Vector2i(7, 10))
	check(rules.command_at(backup) == "掩护", "backup Loting archer can execute cover at (7,10)")


func _chapter_seventeen() -> void:
	var te: Unit = rules.unit("te")
	var eve: Unit = rules.unit("eve")
	var chief: Unit = rules.unit("chief")
	check(te != null and eve != null and chief != null and bool(chief.get_meta("armor_intact", false)),
		"Ch17 spawns Te, Eve, and armored Gray Marquis chief")
	check(not level.get_opening_dialogue().lines.is_empty() and level.get_opening_dialogue().clips.any(func(c): return c.bg != null),
		"Ch17 opening dialogue includes CG backdrops")
	check(Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(19, 13), te.move_table) < 0,
		"Ch17 washed-out east lower bridge (19,13) is open water")
	check(Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(10, 6), eve.move_table) > 0,
		"Ch17 stone dike railing (10,6) is walkable perch")
	check(Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(5, 6), te.move_table) > 0,
		"Ch17 west shoal (5,6) starts passable before west sluice closes")

	# Equip Reyn (silver_sword) & Eve (steel_bow / snapped_string_bow): before sluices close, BOTH throttled <= 2.
	var reyn: Unit = rules.unit("reyn")
	reyn.str = maxi(reyn.str, 18)
	reyn.rank_sword = maxi(reyn.rank_sword, Weapon.WeaponRank.A)
	reyn.weapon_xp[Weapon.WeaponType.SWORD] = maxi(int(reyn.weapon_xp.get(Weapon.WeaponType.SWORD, 0)), 181)
	var silver := (load("res://data/items/fe8/silver_sword.tres") as Item).duplicate() as Item
	reyn.add_item(silver)
	reyn.equip_item(silver)
	var steel_bow := _find_item(eve, &"steel_bow")
	var bow := _find_item(eve, &"snapped_string_bow")
	eve.equip_item(bow)
	check(BattleCalculator.calculate_damage(reyn, chief, bm.tile_map, bm.units) <= 2,
		"normal weapon throttled <= 2 before armor break")
	check(BattleCalculator.calculate_damage(eve, chief, bm.tile_map, bm.units) <= 2,
		"sacred bow still throttled <= 2 while sluices remain open")

	# Close West Sluice -> floods (5,6); East Sluice still open -> still throttled.
	await _command(te, Vector2i(4, 9), "断流")
	check(rules.progress.get("west", false) and Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(5, 6), te.move_table) < 0,
		"West Sluice floods (5,6)")
	check(BattleCalculator.calculate_damage(eve, chief, bm.tile_map, bm.units) <= 2,
		"single sluice still leaves Gray Marquis armored against sacred bow")

	# Close East Sluice -> floods (20,6); normal still throttled, sacred unlocks full dmg.
	await _command(te, Vector2i(21, 8), "断流")
	check(rules.progress.get("east", false) and Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(20, 6), te.move_table) < 0,
		"East Sluice floods (20,6) and completes drain")
	await level._run_chapter_turn(_make_event(3))
	check(rules.unit("wave_west_1") == null and rules.unit("wave_east_1") == null,
		"closed sluices suppress wave_west_1 and wave_east_1 spawns")
	check(BattleCalculator.calculate_damage(reyn, chief, bm.tile_map, bm.units) <= 2,
		"normal weapons remain throttled after sluices close prior to sacred hit")
	if steel_bow != null:
		eve.equip_item(steel_bow)
		check(BattleCalculator.calculate_damage(eve, chief, bm.tile_map, bm.units) <= 2,
			"non-S steel bow also remains throttled prior to sacred hit")
		eve.equip_item(bow)
	var pre_break_sacred := BattleCalculator.calculate_damage(eve, chief, bm.tile_map, bm.units)
	check(pre_break_sacred > 2, "sacred bow deals full %d damage once both sluices close" % pre_break_sacred)

	# Hit with sacred bow -> cracks armor cleanly so normal weapons deal full dmg too.
	rules.record_combat_hit(eve, chief, bow)
	await rules.after_combat(eve, chief)
	check(rules.progress.get("armor_broken", false) and not bool(chief.get_meta("armor_intact", false)),
		"sacred hit breaks Gray Marquis armor")
	var post_break_normal := BattleCalculator.calculate_damage(reyn, chief, bm.tile_map, bm.units)
	check(post_break_normal > 2, "normal weapon damage (%d) unlocks after armor break" % post_break_normal)

	# Verify flood + broken armor persist across battle save/reload.
	var mid_save := SNAPSHOT.capture(level)
	await _load_chapter(17, mid_save)
	chief = rules.unit("chief")
	te = rules.unit("te")
	check(rules.progress.get("armor_broken", false) and not bool(chief.get_meta("armor_intact", false))
		and Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(5, 6), te.move_table) < 0,
		"Ch17 flood water and armor break persist across battle reload")

	bm.remove_unit(chief)
	check(rules.outcome() == 1, "defeating Gray Marquis wins Ch17")
	await level._prepare_chapter_clear()
	check(level.story_flags.get("first_bell_recovered", false)
		and level.story_flags.get("first_bell_pin_removed", false), "Ch17 clear sets recovery flags")


func _chapter_eighteen() -> void:
	var te: Unit = rules.unit("te")
	var shuluo: Unit = rules.unit("shuluo")
	var elder: Unit = rules.unit("stranded_elder")
	var chief: Unit = rules.unit("chief")
	check(te != null and shuluo != null and shuluo.team == 2 and elder != null and chief != null,
		"Ch18 spawns Te, green ally Shuluo, stranded elder, and bridge officer")
	check(not level.get_opening_dialogue().lines.is_empty() and level.get_opening_dialogue().clips.any(func(c): return c.bg != null),
		"Ch18 opening includes CG backdrop")
	check(level.story.portrait("舒洛") != null and level.story.portrait("瑟兰守桥官") != null,
		"Ch18 portraits for Shuluo and bridge officer load")
	check(shuluo.can_canto_after_non_attack(), "Shuluo return_rope skill enables non-attack Canto")
	check(Pathfinder.find_path(bm.tile_map, te.cell, Vector2i(5, 8), te.move_table, []).is_empty(),
		"Ch18 broken shoal (5,8) is unreachable on foot")

	# Recruit Shuluo via Te talk, rescue stranded elder by flier Rescue + Drop.
	var talk: Dictionary = level.get_talk_dialogue(te, shuluo)
	check(talk.get("recruit", false) and not talk.get("lines", []).is_empty(), "Te talks to recruit Shuluo")
	shuluo.team = 0
	shuluo.talk = ""
	shuluo.update_hp_bar()

	_move_fixture(shuluo, Vector2i(5, 9))
	check(bm.rescue._rescue_candidates(shuluo).has(elder),
		"player flier adjacent to broken shoal can rescue green stranded elder")
	bm.selected_unit = shuluo
	bm.rescue._execute_rescue(elder)
	check(shuluo.carried_unit == elder, "Shuluo rescues elder off shoal")
	_move_fixture(shuluo, Vector2i(5, 12))
	bm.selected_unit = shuluo
	await bm.rescue._execute_drop(Vector2i(5, 11))
	shuluo.has_acted = false
	check(rules.progress.get("stranded_safe", false) and rules.progress.get("stranded_via_flier", false),
		"dropping elder on safe bank flags stranded_safe via flier")

	# Anchor South & North moorings -> batch 1 crosses -> enemy captures north mooring -> ferry pauses!
	await _command(te, Vector2i(10, 11), "接船")
	await _command(te, Vector2i(10, 6), "接船")
	check(rules.progress.get("south_mooring", false) and rules.progress.get("north_mooring", false),
		"both south & north moorings anchored")
	await rules.end_round(1)
	check(int(rules.progress.get("ferried_batches", 0)) == 1, "first batch ferries when both moorings hold")

	var raider: Unit = rules.unit("north_moor_guard")
	_move_fixture(raider, Vector2i(10, 6))
	await rules.on_enemy_phase_end(2)
	check(not rules.progress.get("north_mooring", false), "enemy ending turn on north mooring disrupts ferry")
	await rules.end_round(2)
	check(int(rules.progress.get("ferried_batches", 0)) == 1, "ferry pauses while mooring is lost")

	bm.remove_unit(raider)
	await _command(te, Vector2i(10, 6), "接船")
	await rules.end_round(3)
	check(int(rules.progress.get("ferried_batches", 0)) == 2, "second batch ferries after reclaiming north mooring")
	await rules.end_round(4)
	check(int(rules.progress.get("ferried_batches", 0)) == 3 and rules.outcome() == 1,
		"third batch ferries (elder safe) and wins Ch18")
	await level._prepare_chapter_clear()
	check(level.story_flags.get("ferry_ledger_handed", false) and level.story_flags.get("shuluo_joined", false),
		"recruited Shuluo sets shuluo_joined clear flag")


func _chapter_eighteen_towrope_and_clear() -> void:
	await _load_chapter(18)
	var te: Unit = rules.unit("te")
	var shuluo: Unit = rules.unit("shuluo")
	check(shuluo.team == 2, "fresh Ch18 starts Shuluo as green ally")
	await _command(te, Vector2i(20, 11), "送小艇")
	check(rules.progress.get("stranded_safe", false) and rules.progress.get("stranded_via_towrope", false),
		"downstream towrope at (20,11) rescues stranded elder without recruiting Shuluo")
	await _command(te, Vector2i(10, 11), "接船")
	await _command(te, Vector2i(10, 6), "接船")
	await rules.end_round(1)
	await rules.end_round(2)
	await rules.end_round(3)
	check(rules.outcome() == 1, "Ch18 can be won cleanly without recruiting Shuluo")
	await level._prepare_chapter_clear()
	check(level.story_flags.get("ferry_ledger_handed", false) and not level.story_flags.get("shuluo_joined", false),
		"unrecruited Shuluo clears Ch18 without setting shuluo_joined")


func _has_item(actor: Unit, item_id: StringName) -> bool:
	return _find_item(actor, item_id) != null


func _find_item(actor: Unit, item_id: StringName) -> Item:
	for it in actor.inventory:
		if it != null and it.item_id == item_id:
			return it
	return null


func _make_event(turn: int) -> MapEvent:
	var ev := MapEvent.new()
	ev.trigger_turn = turn
	return ev


func _command(actor: Unit, cell: Vector2i, command: String) -> void:
	_move_fixture(actor, cell)
	bm.selected_unit = actor
	bm.state = BattleManager.State.ACTION_MENU
	check(rules.command_at(actor) == command, "%s is available at %s" % [command, cell])
	await rules.perform_command(actor, command)


func _move_fixture(actor: Unit, cell: Vector2i) -> void:
	actor.cell = cell
	actor.position = Vector2(cell) * Global.TILE_SIZE


func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
