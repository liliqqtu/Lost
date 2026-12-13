extends "res://tests/test_case.gd"

## 验证第 10—12 章的地图指令、剧情首领对话和通关标记。

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter

var failures := 0
var level: QUIET_CHAPTER
var bm: BattleManager
var rules: RefCounted


func _ready() -> void:
	await _load_chapter(10)
	await _chapter_ten()
	await _load_chapter(11)
	await _chapter_eleven()
	await _load_chapter(12)
	await _chapter_twelve()
	print("CAMPAIGN_LATE: %d failures" % failures)
	quit(1 if failures else 0)


func _load_chapter(chapter: int, data: Dictionary = {}) -> void:
	print("CAMPAIGN_LATE load chapter %d (%s)" % [chapter, data.get("save_kind", "direct entry")])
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


func _chapter_ten() -> void:
	var te: Unit = rules.unit("te")
	var miko: Unit = rules.unit("miko")
	var chief: Unit = rules.unit("chief")
	check(miko != null and miko.team == 0 and bm.tactical_skills.has_skill(miko, &"relay_order"),
		"Miko deploys in chapter ten with relay_order skill")
	_check_dialogue(te, chief)

	var dummy_village := false
	var ch10_shops := 0
	for node in get_tree().get_nodes_in_group("interactables"):
		var it := node as Interactable
		if it != null and level.is_ancestor_of(it):
			if it.kind == Interactable.Kind.VILLAGE and it.reward == null:
				dummy_village = true
			elif it.kind == Interactable.Kind.SHOP and not it.stock_ids.is_empty():
				ch10_shops += 1
	check(not dummy_village and ch10_shops == 2, "chapter ten has both market shops and no dangling empty village interactables")

	bm.tactical_skills.on_player_turn_started()
	_move_fixture(te, Vector2i(10, 14))
	bm.selected_unit = te
	bm.mark_attack_action()
	bm.end_action(false)
	_move_fixture(miko, Vector2i(9, 14))
	check(not bm.tactical_skills.can_relay(miko), "attacking ally does not trigger relay_order")

	te.has_acted = false
	bm.selected_unit = te
	bm.end_action(false)
	check(bm.tactical_skills.gather_menu_extras(miko).has("递令"),
		"relay command appears after preceding adjacent non-attack ally finishes")
	await bm.tactical_skills.start_relay(miko)
	check(rules.progress.get("relay_talk", false) and bm.state == BattleManager.State.CANTO_MOVING,
		"relay opens movement phase for preceding ally and triggers talk event once")
	bm.tactical_skills._finish_relay(Vector2i(10, 13))
	check(te.cell == Vector2i(10, 13) and te.has_acted and miko.has_acted,
		"relay moves ally without un-acting target and spends Miko turn")
	check(not bm.tactical_skills.can_relay(miko), "relay can only be used once per turn")

	var east_cell := Vector2i(16, 7)
	var west_cell := Vector2i(3, 7)
	_move_fixture(te, east_cell)
	check(rules.command_at(te).is_empty(), "east gate cannot be received while blocker stands")
	bm.remove_unit(rules.unit("east_guard"))
	await _command(te, east_cell, "接应")
	check(rules.progress.get("receipt", false), "east shed gives receipt after clearing blocker")
	bm.remove_unit(rules.unit("west_guard"))
	await _command(te, west_cell, "接应")
	check(rules.progress.get("ledger_copy", false), "west alley gives ledger copies")
	await _command(te, Vector2i(10, 3), "验印")
	check(rules.outcome() == 1, "verifying seals at garrison duty door wins chapter ten")

	miko.hp = 0
	bm.remove_unit(miko)
	check(rules.progress.get("withdrew_miko", false) and "miko" not in SaveManager.fallen_units,
		"Miko withdraws on defeat in chapter ten instead of permanent death")
	await level._prepare_chapter_clear()
	var next_save := SNAPSHOT.next_chapter(level)
	check(next_save.chapter_scene == SNAPSHOT.CHAPTERS.level_11.scene and next_save.story_flags.get("miko_joined", false),
		"chapter ten victory advances to chapter eleven with miko_joined")
	check(next_save.party.any(func(rec): return rec.id == "miko"),
		"withdrawn Miko is restored and saved into next chapter party")


func _chapter_eleven() -> void:
	var te: Unit = rules.unit("te")
	var cade: Unit = rules.unit("cade")
	var sergeant: Unit = rules.unit("sergeant")
	var chief: Unit = rules.unit("chief")
	var qm: Unit = rules.unit("quartermaster")
	var carter: Unit = rules.unit("carter")
	_check_dialogue(te, chief)
	check(qm != null and carter != null and sergeant != null and sergeant.team == 2,
		"chapter eleven spawns witnesses and sentry sergeant")

	var chest_found := false
	var wall_found: Interactable = null
	for node in get_tree().get_nodes_in_group("interactables"):
		var it := node as Interactable
		if it == null or not level.is_ancestor_of(it):
			continue
		if it.kind == Interactable.Kind.CHEST and it.cell == Vector2i(2, 8):
			chest_found = it.reward != null
		elif it.kind == Interactable.Kind.WALL and it.cell == Vector2i(5, 5):
			wall_found = it
	check(chest_found and wall_found != null, "chapter eleven has storehouse chest and breakable supply gate")

	await _command(te, Vector2i(4, 13), "接应")
	await _command(te, Vector2i(20, 13), "接应")
	check(rules.progress.get("met_quartermaster", false) and rules.progress.get("met_carter", false),
		"witnesses are contacted at detention and shed")

	_move_fixture(cade, sergeant.cell + Vector2i.DOWN)
	bm.selected_unit = cade
	await bm.interaction.do_talk()
	check(rules.progress.get("sergeant_opened", false) and rules.progress.get("sentry_door", false)
		and rules.unit("old_guard_a").team == 2,
		"Cade talking to sergeant opens sentry door and pacifies old squad")
	check(Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(18, 5), qm.move_table) > 0,
		"opened sentry door becomes passable floor")

	await rules.after_wall_broken(Vector2i(5, 5))
	check(rules.progress.get("grain_gate", false) and rules.unit("grain_pursuer_a") != null,
		"breaking supply gate triggers grain_gate flag and warehouse pursuers")

	var mid_save := SNAPSHOT.capture(level)
	await _load_chapter(11, mid_save)
	te = rules.unit("te")
	qm = rules.unit("quartermaster")
	carter = rules.unit("carter")
	check(rules.progress.get("sentry_door", false) and rules.progress.get("grain_gate", false)
		and rules.unit("old_guard_a").team == 2,
		"reload preserves opened castle routes and pacified old squad")

	_move_fixture(qm, Vector2i(12, 3))
	_move_fixture(carter, Vector2i(12, 2))
	await rules.end_round(4)
	check(rules.progress.get("escaped_quartermaster", false) and rules.progress.get("escaped_carter", false),
		"witnesses evacuate at slope exit during end_round")
	await _command(te, Vector2i(12, 1), "集合")
	check(rules.outcome() == 1, "Te assembling after witnesses escape wins chapter eleven")

	rules.progress.erase("escaped_carter")
	rules.progress.erase("escaped_te")
	check(rules.outcome() == -1, "losing an unescaped witness fails chapter eleven")


func _chapter_twelve() -> void:
	var te: Unit = rules.unit("te")
	var shuoen: Unit = rules.unit("shuoen")
	var chief: Unit = rules.unit("chief")
	var cart: Unit = rules.unit("ledger_cart")
	var qm: Unit = rules.unit("quartermaster")
	var carter: Unit = rules.unit("carter")
	_check_dialogue(te, chief)
	check(shuoen != null and shuoen.team == 2 and cart != null and cart.team == 2,
		"chapter twelve deploys Shuoen at bridgehead and Ledger Cart at patrol post")

	_move_fixture(te, Vector2i(6, 6))
	bm.tactical_skills.on_player_turn_started()
	check(bm.tactical_skills.gather_menu_extras(shuoen).has("稳阵"),
		"steady_bulwark command is offered on bridge adjacent to ally")
	bm.selected_unit = shuoen
	await bm.tactical_skills.perform_extra(shuoen, "稳阵")
	_move_fixture(chief, Vector2i(6, 7))
	var te_hp_before := te.hp
	var shuoen_hp_before := shuoen.hp
	var strike := {"attacker": chief, "defender": te, "weapon": chief.current_weapon, "hit": 100, "crit": 0, "damage": 25}
	await bm.combat._resolve_strike(chief, te, strike, {"damage": false, "kill": false}, null)
	check(te.hp == te_hp_before and shuoen.hp < shuoen_hp_before,
		"steady_bulwark deflects hitting range-1 strike damage onto Shuoen")
	check(bm.tactical_skills.consume_bulwark_guard(chief, te) == null,
		"steady_bulwark intercept is consumed on first qualifying hit")
	shuoen.hp = shuoen.max_hp
	shuoen.has_acted = false
	shuoen.remove_grayscale()
	shuoen.update_hp_bar()
	_move_fixture(chief, Vector2i(14, 14))

	_move_fixture(shuoen, Vector2i(12, 17))
	check(not bm.tactical_skills.gather_menu_extras(shuoen).has("稳阵"),
		"steady_bulwark is hidden off bridge and stairs")
	_move_fixture(shuoen, Vector2i(5, 6))

	await _command(te, Vector2i(7, 18), "取账")
	await _command(te, Vector2i(16, 14), "举旗")
	await _command(te, Vector2i(8, 13), "举旗")
	check(rules.progress.get("bridge_banner_played", false),
		"raising both flags after loading ledgers activates escort crossing")

	var bridge_blocker: Unit = rules.unit("bridge_guard")
	_move_fixture(bridge_blocker, Vector2i(16, 14))
	await rules.on_enemy_phase_end(1)
	check(not rules.progress.get("bridge_flag", false),
		"enemy ending phase on flag post lowers that flag")
	bm.remove_unit(bridge_blocker)
	await _command(te, Vector2i(16, 14), "举旗")

	var cart_table := cart.move_table.duplicate()
	for tk in ["浅滩", "楼梯", "滩涂", "河", "河流", "海", "深海"]:
		cart_table[tk] = -1
	var cart_route := Pathfinder.find_path(bm.tile_map, cart.cell, Vector2i(5, 2), cart_table, [])
	check(cart_route.size() > 10 and Vector2i(6, 11) not in cart_route and Vector2i(7, 11) not in cart_route,
		"ledger cart bridge path skips shoal stairs cleanly")

	_move_fixture(qm, Vector2i(5, 3))
	_move_fixture(carter, Vector2i(5, 4))
	_move_fixture(cart, Vector2i(16, 12))
	await rules.end_round(2)
	check(rules.progress.get("escaped_quartermaster", false) and rules.progress.get("escaped_carter", false)
		and rules.progress.get("signal_played", false),
		"escaping witnesses before cart triggers mid-bridge signal")
	_move_fixture(cart, Vector2i(6, 5))
	await rules.end_round(3)
	check(rules.progress.get("escaped_ledger_cart", false) and rules.progress.get("all_escorts_safe", false),
		"ledger cart completes bridge crossing and unlocks final objectives")

	var miko: Unit = rules.unit("miko")
	_move_fixture(miko, Vector2i(6, 6))
	bm.selected_unit = miko
	await bm.interaction.do_talk()
	check(shuoen.team == 0, "any adjacent ally can recruit Shuoen after all escorts reach safety")

	await _command(te, Vector2i(5, 2), "收队")
	check(rules.outcome() == 1, "Te finishing at north safety zone wins chapter twelve")
	await level._prepare_chapter_clear()
	var next_save := SNAPSHOT.next_chapter(level)
	check(next_save.story_flags.get("white_bridge_cleared", false),
		"chapter twelve completion records white_bridge_cleared flag")


func _check_dialogue(te: Unit, chief: Unit) -> void:
	var opening: Dictionary = level.get_opening_dialogue()
	check(not opening.lines.is_empty() and opening.clips.any(func(clip): return clip.bg != null),
		"opening has a backdrop and authored lines")
	check(not level.get_ending_dialogue().lines.is_empty(), "ending has authored lines")
	var first := bm.get_boss_battle_dialogue(te, chief)
	var defeat := bm.get_boss_defeat_dialogue(chief, te)
	check(first.get("lines", []).size() == 1 and defeat.get("lines", []).size() == 1
		and first.lines != defeat.lines and first.portraits.has(chief.unit_name),
		"boss has portrait and distinct first encounter and defeat dialogue")
	check(bm.get_boss_battle_dialogue(te, chief).is_empty(), "boss first encounter plays once")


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
