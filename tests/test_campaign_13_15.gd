extends "res://tests/test_case.gd"

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter

var failures := 0
var level: QUIET_CHAPTER
var bm: BattleManager
var rules: RefCounted


func _ready() -> void:
	await _load_chapter(13)
	await _chapter_thirteen()
	await _load_chapter(14)
	await _chapter_fourteen()
	await _load_chapter(15)
	await _chapter_fifteen()
	print("CAMPAIGN_13_15: %d failures" % failures)
	quit(1 if failures else 0)


func _load_chapter(chapter: int, data: Dictionary = {}) -> void:
	print("CAMPAIGN_13_15 load chapter %d (%s)" % [chapter, data.get("save_kind", "direct entry")])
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


func _chapter_thirteen() -> void:
	var te: Unit = rules.unit("te")
	var modan: Unit = rules.unit("modan")
	var chief: Unit = rules.unit("chief")
	var west_ambusher: Unit = rules.unit("west_slope_beast")
	check(te != null and modan != null and chief != null and bm.fog.enabled,
		"Ch13 spawns Te, Modan, boss and enables fog")
	check(west_ambusher.ai_mode == Unit.AIMode.HOLD, "slope ambusher starts HOLD before braziers light")
	check(not bm.fog.is_cell_lit(Vector2i(4, 9)), "west brazier cell starts dark outside player vision")
	_check_dialogue(te, chief, "潜伏魔将残部")

	await _command(te, Vector2i(4, 9), "点火")
	check(rules.progress.get("west_brazier", false) and bm.fog.is_cell_lit(Vector2i(4, 9)) and bm.fog.is_cell_lit(Vector2i(6, 7)),
		"igniting west brazier permanently illuminates west mountain slope")
	check(west_ambusher.ai_mode == Unit.AIMode.HOLD, "slope ambusher waits until both braziers are lit")

	# Verify fog light source persists across battle save/reload.
	var mid_save := SNAPSHOT.capture(level)
	await _load_chapter(13, mid_save)
	check(rules.progress.get("west_brazier", false) and bm.fog.is_cell_lit(Vector2i(4, 9)),
		"west brazier fog illumination restores across battle save")
	te = rules.unit("te")
	west_ambusher = rules.unit("west_slope_beast")
	modan = rules.unit("modan")

	await _command(te, Vector2i(17, 9), "点火")
	check(rules.progress.get("horn_blown", false) and bm.fog.is_cell_lit(Vector2i(17, 9)),
		"igniting second brazier blows horn and lights east slope")
	check(west_ambusher.ai_mode == Unit.AIMode.ADVANCE,
		"blowing horn awakens remaining slope monsters to ADVANCE")

	for u in bm.units.duplicate():
		if u.team == 1:
			bm.remove_unit(u)
	check(rules.outcome() == 1, "clearing all enemies after lighting both braziers wins Ch13")
	await level._prepare_chapter_clear()
	var next_save := SNAPSHOT.next_chapter(level)
	check(next_save.chapter_scene == SNAPSHOT.CHAPTERS.level_14.scene and next_save.story_flags.get("drystone_horn_relayed", false),
		"Ch13 advances to Ch14 with drystone_horn_relayed flag")


func _chapter_fourteen() -> void:
	var te: Unit = rules.unit("te")
	var yarui: Unit = rules.unit("yarui")
	var chief: Unit = rules.unit("chief")
	var cart_w: Unit = rules.unit("cart_west")
	var cart_e: Unit = rules.unit("cart_east")
	var east_knight: Unit = rules.unit("east_knight")
	check(yarui != null and yarui.team == 0 and bm.tactical_skills.has_skill(yarui, &"clear_insight"),
		"Yarui joins temporarily on Ch14 map with clear_insight skill")
	_check_dialogue(te, chief, "柯瑟")

	# Verify clear_insight rejects 0-terrain-avoid enemies and halves positive terrain avoid only.
	bm.tactical_skills.on_player_turn_started()
	_move_fixture(yarui, Vector2i(15, 8))
	_move_fixture(east_knight, Vector2i(16, 8)) # paved road -> 0 avoid
	check(Pathfinder.get_terrain_name(bm.tile_map, chief.cell) == "要塞", "chief stands on Fort terrain with +20 avoid")
	var cands: Array = bm.tactical_skills._clear_insight_candidates(yarui)
	check(cands.has(chief) and not cands.has(east_knight),
		"clear_insight includes Fort boss and rejects 0-avoid road knight")
	var base_hit_before := BattleCalculator.calculate_hit_rate(yarui, chief, bm.tile_map, bm.units)
	var def_before := BattleCalculator.calculate_damage(te, chief, bm.tile_map, bm.units)
	bm.selected_unit = yarui
	await bm.tactical_skills.perform_extra(yarui, "明鉴")
	var base_hit_after := BattleCalculator.calculate_hit_rate(yarui, chief, bm.tile_map, bm.units)
	var def_after := BattleCalculator.calculate_damage(te, chief, bm.tile_map, bm.units)
	check(base_hit_after > base_hit_before and def_after == def_before and bool(chief.get_meta("clear_insight_halved", false)),
		"clear_insight halves Fort terrain avoid (+20 -> +10) while keeping terrain DEF unchanged")

	var mid_save := SNAPSHOT.capture(level)
	await _load_chapter(14, mid_save)
	chief = rules.unit("chief")
	te = rules.unit("te")
	yarui = rules.unit("yarui")
	cart_w = rules.unit("cart_west")
	cart_e = rules.unit("cart_east")
	check(bool(chief.get_meta("clear_insight_halved", false)), "clear_insight debuff persists across battle save")
	bm.tactical_skills.on_player_turn_started()
	check(not chief.has_meta("clear_insight_halved"), "clear_insight expires at start of next player phase")

	await _command(te, Vector2i(4, 6), "接管")
	await _command(te, Vector2i(15, 8), "接管")
	bm.turn = 3
	await bm.phases._run_map_events()
	check(rules.unit("west_turnback_a") == null or not rules.unit("west_turnback_a").visible,
		"capturing west slope blocks Turn 3 west return wave")

	bm.remove_unit(chief)
	_move_fixture(cart_w, Vector2i(11, 4))
	_move_fixture(cart_e, Vector2i(16, 4))
	await rules.end_round(3)
	check(rules.progress.get("carts_crossing", false) and rules.outcome() == 1,
		"defeating Kose + capturing both points sends carts to unload flags for Ch14 victory")
	await level._prepare_chapter_clear()
	var next_save := SNAPSHOT.next_chapter(level)
	check(next_save.chapter_scene == SNAPSHOT.CHAPTERS.level_15.scene and next_save.story_flags.get("yarui_joined", false),
		"Ch14 clear saves Yarui and advances to Ch15")


func _chapter_fifteen() -> void:
	var te: Unit = rules.unit("te")
	var eve: Unit = rules.unit("eve")
	var chief: Unit = rules.unit("chief")
	var r1: Unit = rules.unit("retainer_1")
	var r2: Unit = rules.unit("retainer_2")
	var hall_shaman: Unit = rules.unit("hall_shaman")
	check(eve != null and eve.team == 0 and eve.get_weapon_rank(Weapon.WeaponType.BOW) == Weapon.WeaponRank.S \
		and bm.tactical_skills.has_skill(eve, &"hold_string"),
		"Eve deploys in Ch15 with Rank S Bow and hold_string skill")
	_check_dialogue(te, chief, "瑟兰护卫队长")

	# Verify Hold String stationary Wait bonus, active first-bow strike hit+15, counter ignore, and consume/clear rules.
	bm.tactical_skills.on_player_turn_started()
	_move_fixture(eve, Vector2i(14, 13))
	_move_fixture(hall_shaman, Vector2i(14, 11))
	var hit_unarmed: int = BattleCalculator.generate_battle_sequence(eve, hall_shaman, bm.tile_map, bm.units)[0].hit
	bm._pre_move_cell = eve.cell
	bm.selected_unit = eve
	bm.tactical_skills.arm_hold_string(eve, bm._pre_move_cell)
	bm.end_action(false)
	check(bool(eve.get_meta("hold_string_ready", false)), "stationary Wait arms hold_string for next turn")

	var seq_armed := BattleCalculator.generate_battle_sequence(eve, hall_shaman, bm.tile_map, bm.units)
	var counter_seq := BattleCalculator.generate_battle_sequence(hall_shaman, eve, bm.tile_map, bm.units)
	check(seq_armed[0].hit >= mini(100, hit_unarmed + 15) - 1,
		"armed active bow first strike adds +15 hit")
	if counter_seq.size() > 1:
		check(not BattleCalculator.is_hold_string_ready(eve, null) and counter_seq[1].is_counter,
			"counterstrike does not get hold_string non-active bonus")

	# Consume on active strike even when shot finishes.
	bm.tactical_skills.consume_hold_string(eve)
	check(not bool(eve.get_meta("hold_string_ready", false)), "hold_string is consumed after active bow shot")

	# Arm again, then test clear when carried by rescue.
	bm._pre_move_cell = eve.cell
	bm.selected_unit = eve
	eve.has_acted = false
	bm.tactical_skills.arm_hold_string(eve, bm._pre_move_cell)
	bm.end_action(false)
	check(bool(eve.get_meta("hold_string_ready", false)), "re-armed hold_string ready prior to rescue")
	bm.selected_unit = te
	bm.rescue._execute_rescue(eve)
	check(not bool(eve.get_meta("hold_string_ready", false)), "rescuing Eve clears armed hold_string state")
	bm.selected_unit = te
	bm.rescue._execute_drop(Vector2i(14, 13))
	eve.has_acted = false

	# Side door latch -> retainer evacuation -> Turn 6 retainers -> East gate capture.
	_move_fixture(te, Vector2i(4, 13))
	check(rules.command_at(te) == "开闩", "adjacent player unit sees latch command beside West Stables side door")
	await rules.perform_command(te, "开闩")
	check(rules.progress.get("side_door", false) and Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(3, 13), te.move_table) > 0,
		"opening side door converts gate tile into passable floor")

	_move_fixture(r1, Vector2i(2, 16))
	_move_fixture(r2, Vector2i(2, 17))
	await rules.end_round(6)
	check(rules.progress.get("escaped_retainer_1", false) and rules.progress.get("escaped_retainer_2", false)
		and rules.progress.get("retainers_returned", false),
		"retainers evacuate via side street and Turn 6 unlocks main East Gate capture")

	# Check Bow Vault capture failure condition separately.
	_move_fixture(hall_shaman, Vector2i(6, 3))
	await rules.on_enemy_phase_end(6)
	check(rules.outcome() == -1, "enemy ending phase on Bow Vault entrance fails Ch15")
	rules.progress["vault_lost"] = false
	bm.remove_unit(hall_shaman)

	await _command(te, Vector2i(22, 10), "接管")
	check(rules.outcome() == 1, "capturing East Gate after family evac & Turn 6 wins Ch15")

	# Verify single-campaign Snapped String Bow reward + Monster effectiveness.
	await level._prepare_chapter_clear()
	var bow: Weapon = null
	for it in eve.inventory:
		if it != null and it.item_id == &"snapped_string_bow":
			bow = it as Weapon
			break
	check(bow != null and BattleCalculator.is_effective_against(bow, rules.unit("chief")) == false,
		"Eve receives unique snapped_string_bow on Ch15 victory")
	var beast_scene := load("res://scene/character/units/enemy/story_beast.tscn") as PackedScene
	var dummy_beast := beast_scene.instantiate() as Unit
	check(BattleCalculator.is_effective_against(bow, dummy_beast),
		"snapped_string_bow is effective against monster units")
	dummy_beast.free()
	var pre_count := eve.inventory.size()
	await level._prepare_chapter_clear()
	check(eve.inventory.size() == pre_count, "calling prepare_chapter_clear twice does not duplicate snapped_string_bow")


func _check_dialogue(te: Unit, chief: Unit, speaker_name: String) -> void:
	var opening: Dictionary = level.get_opening_dialogue()
	check(not opening.lines.is_empty() and opening.clips.any(func(clip): return clip.bg != null),
		"opening for ch %d has backdrop and authored lines" % level.chapter)
	check(not level.get_ending_dialogue().lines.is_empty(),
		"ending for ch %d has authored lines" % level.chapter)
	var first := bm.get_boss_battle_dialogue(te, chief)
	var defeat := bm.get_boss_defeat_dialogue(chief, te)
	check(first.get("lines", []).size() == 1 and defeat.get("lines", []).size() == 1
		and first.lines != defeat.lines and first.portraits.has(speaker_name),
		"boss %s has portrait and distinct encounter/defeat lines" % speaker_name)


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
