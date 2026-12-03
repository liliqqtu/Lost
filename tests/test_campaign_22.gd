extends "res://tests/test_case.gd"

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter
const STAIRS := preload("res://scene/level/echo_stair_rules.gd")

var level: QUIET_CHAPTER
var bm: BattleManager
var rules: RefCounted
var failures := 0

func _ready() -> void:
	await _load_chapter({
		"save_kind": "chapter_start", "chapter_id": "level_22", "chapter_scene": SNAPSHOT.CHAPTERS.level_22.scene,
		"story_flags": {"first_bell_handed_over": true}, "fallen": ["haine", "eve"], "difficulty": "困难",
	})
	await _west_then_east()
	await _load_chapter()
	await _boss_first()
	level.queue_free()
	await get_tree().process_frame
	SaveManager.activate_game_data({})
	print("CAMPAIGN_22: %d failures" % failures)
	quit(1 if failures else 0)

func _load_chapter(data: Dictionary = {}) -> void:
	if is_instance_valid(level):
		level.queue_free()
		await get_tree().process_frame
	SaveManager.activate_game_data(data)
	var packed := load(SNAPSHOT.CHAPTERS.level_22.scene) as PackedScene
	var instance := packed.instantiate()
	instance.set_script(QUIET_CHAPTER)
	level = instance as QUIET_CHAPTER
	level.chapter = 22
	add_child(level)
	bm = level.battle_manager
	rules = bm.chapter_rules
	bm.interaction.talk_scene = null

func _west_then_east() -> void:
	var te: Unit = rules.unit("te")
	var chief: Unit = rules.unit("chief")
	var keeper: Unit = rules.unit("keeper")
	var rack_team: Unit = rules.unit("rack_team")
	var west: Dictionary = STAIRS.CONTACTS.west_contact
	var east: Dictionary = STAIRS.CONTACTS.east_contact
	var deputy: Unit = rules.unit("spear_deputy")

	check(level.story_flags.get("first_bell_handed_over", false), "the Chapter 21 handoff carries over")
	check(level.get_opening_dialogue().clips.any(func(clip): return clip.bg != null and clip.bg.get_size() == Vector2(240, 160)),
		"Chapter 22 opens with an imported backdrop")
	var portrait := level.story.portrait("无面将") as Texture2D
	check(portrait != null and portrait.get_size() == Vector2(96, 80) and not portrait.has_meta("story_mouth_frames"),
		"the Faceless General has an imported portrait without a mouth overlay")
	check(not level.get_boss_battle_dialogue(te, chief).lines.is_empty() and not level.get_boss_defeat_dialogue(chief, te).lines.is_empty(),
		"the Faceless General has encounter and last lines")
	check(deputy != null and deputy.current_weapon != null and deputy.current_weapon.item_id == &"passward_lance",
		"campaign casualties get a loaned sacred weapon and temporary deputy")
	check(deputy.cell.distance_to(Vector2i(14, 20)) <= 3, "the deputy deploys beside the player party")
	bm.remove_unit(deputy)
	await rules.end_round(1)
	var loan_party := SNAPSHOT.capture(level)
	check(loan_party.units.filter(func(record): return record.id == "spear_deputy").size() == 1
		and not SaveManager.fallen_units.has("spear_deputy"), "a replacement deputy leaves only one save record")

	await rules.handle_ai(chief)
	check(chief.cell == STAIRS.STAIR_CELL, "the boss advances along the initial stair route")
	await _command(te, west.cell, "接应")
	_move(te, STAIRS.RAIL_CELL)
	check(rules.command_at(te).is_empty(), "the rail cannot be struck after only one contact")
	var keeper_start := keeper.cell
	var rack_start := rack_team.cell
	await rules.end_round(1)
	check(keeper.cell != keeper_start and rack_team.cell == rack_start, "the western escort starts walking independently")
	await _load_chapter(SNAPSHOT.capture(level))
	te = rules.unit("te")
	chief = rules.unit("chief")
	check(chief.get_meta("armor_intact") and rules.progress.get("west_contact", false)
		and not rules.progress.get("east_contact", false), "reload preserves one contact and intact armor")
	await _command(te, east.cell, "接应")
	await _command(te, STAIRS.RAIL_CELL, "敲轨")
	_move(te, Vector2i(14, 20))
	await _load_chapter(SNAPSHOT.capture(level))
	te = rules.unit("te")
	chief = rules.unit("chief")
	deputy = rules.unit("spear_deputy")
	await rules.handle_ai(chief)
	check(chief.cell == STAIRS.LURE_CELL and chief.get_meta("armor_intact"),
		"saved rail signal redirects the boss without changing its armor")

	chief.hp = 1
	await _strike(te, chief)
	check(chief.hp == 1 and not rules.progress.get("armor_broken", false), "a guaranteed normal critical cannot finish intact armor")
	chief.hp = chief.max_hp
	await _strike(deputy, chief)
	await rules.after_combat(deputy, chief)
	check(rules.progress.get("armor_broken", false) and not chief.get_meta("armor_intact"),
		"a real sacred-spear strike opens the armor")
	await _load_chapter(SNAPSHOT.capture(level))
	chief = rules.unit("chief")
	check(not chief.get_meta("armor_intact") and rules.unit("spear_deputy") != null, "broken armor and temporary units survive reload")
	# Clear the remaining lane blockers, then let both green units walk from their saved cells.
	for actor in bm.units.duplicate():
		if actor.team == 1 and actor != chief:
			bm.remove_unit(actor)
	for turn in range(2, 8):
		await rules.end_round(turn)
	check(rules.progress.get("escaped_keeper", false) and rules.progress.get("escaped_rack_team", false),
		"both escorts walk out using the map routes")
	check(rules.outcome() == 0, "the boss is still required after both escorts escape")
	bm.remove_unit(chief)
	check(rules.outcome() == 1, "both contacts, both escorts and the defeated boss finish the chapter")
	await level._prepare_chapter_clear()
	var next := SNAPSHOT.next_chapter(level)
	check(next.chapter_id == "level_23" and next.story_flags.get("echo_gate_rubbing_recovered", false)
		and next.story_flags.get("first_bell_handed_over", false), "the next checkpoint records the rubbing and first bell")
	check(next.party.all(func(record): return record.id != "spear_deputy"), "the temporary deputy does not carry over")

func _boss_first() -> void:
	var te: Unit = rules.unit("te")
	var chief: Unit = rules.unit("chief")
	var bow := load("res://data/items/weapon_snapped_string_bow.tres") as Weapon
	var eve: Unit = rules.unit("eve")
	rules.record_combat_hit(eve, chief, bow)
	check(rules.progress.get("armor_broken", false), "the sacred bow can also break the armor")
	await rules.after_combat(eve, chief)
	bm.remove_unit(chief)
	var east: Dictionary = STAIRS.CONTACTS.east_contact
	await _command(te, east.cell, "接应")
	await _command(te, STAIRS.CONTACTS.west_contact.cell, "接应")
	_move(te, STAIRS.RAIL_CELL)
	check(rules.command_at(te).is_empty(), "both contact orders work and the rail is gone when the general is dead")
	var rack_team: Unit = rules.unit("rack_team")
	_move(rack_team, east.exit)
	await rules.on_unit_dropped(te, rack_team, east.exit)
	check(rules.progress.get("escaped_rack_team", false) and rules.outcome() == 0, "a rescued unit can be dropped directly at the correct exit")
	bm.remove_unit(rules.unit("keeper"))
	check(rules.outcome() == -1, "the custodian's loss defeats the player even if the boss is gone")

func _strike(attacker: Unit, defender: Unit) -> void:
	var strike := {"weapon": attacker.current_weapon, "hit": 100, "crit": 100, "damage": 10}
	await bm.combat._resolve_strike(attacker, defender, strike, {"damage": false, "kill": false}, null)

func _command(actor: Unit, cell: Vector2i, command: String) -> void:
	_move(actor, cell)
	bm.selected_unit = actor
	bm.state = BattleManager.State.ACTION_MENU
	check(rules.command_at(actor) == command, "%s at %s" % [command, cell])
	await rules.perform_command(actor, command)

func _move(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.position = Vector2(cell) * Global.TILE_SIZE

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
