extends "res://tests/test_case.gd"

## 验证第 19—21 章的运粮、采石场和外城流程，包括过关条件、借用武器与关卡存档。

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter
const ROAD := preload("res://scene/level/grain_road_rules.gd")

var failures := 0
var level: QUIET_CHAPTER
var bm: BattleManager
var rules: RefCounted

func _ready() -> void:
	var old := {"save_kind": "cleared", "story_flags": {"ferry_ledger_handed": true, "second_bell_secured": true},
		"party": [{"id": "te"}]}
	SNAPSHOT.resume_legacy_campaign(old)
	check(old.chapter_id == "level_19" and old.party.size() == 1, "old chapter eighteen ending continues with its party")
	await _load_chapter(19)
	await _grain_road()
	await _load_chapter(20, {"save_kind": "chapter_start", "chapter_id": "level_20",
		"chapter_scene": SNAPSHOT.CHAPTERS.level_20.scene, "fallen": ["haine", "eve"], "difficulty": "困难"})
	await _quarry()
	await _load_chapter(21)
	await _outer_city()
	level.queue_free()
	await get_tree().process_frame
	SaveManager.activate_game_data({})
	print("CAMPAIGN_19_21: %d failures" % failures)
	quit(1 if failures else 0)

func _load_chapter(chapter: int, data: Dictionary = {}) -> void:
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
		"chapter %d has opening and ending dialogue" % chapter)
	var speaker: String = {19: "海涅", 20: "裂角将", 21: "监交官"}[chapter]
	var portrait := level.story.portrait(speaker) as Texture2D
	check(portrait != null and portrait.get_size() == Vector2(96, 80)
		and portrait.has_meta("story_mouth_frames"), "%s has an imported speaking portrait" % speaker)

func _grain_road() -> void:
	var te: Unit = rules.unit("te")
	var north: Dictionary = ROAD.GRAIN_ROUTES.north
	var east: Dictionary = ROAD.GRAIN_ROUTES.east
	check(_cost(te, north.gate) < 0 and _cost(te, east.gate) < 0, "both shortcuts start closed")
	check(rules.unit("haine") == null, "Haine waits for the loading-yard meeting")
	await _command(te, east.action, "开门")
	await _command(te, north.action, "移桩")
	_move(te, north.meet)
	check(rules.command_at(te).is_empty(), "the first gate fixes the meeting, even if the other route opens")
	await _load_chapter(19, SNAPSHOT.capture(level))
	te = rules.unit("te")
	check(_cost(te, north.gate) > 0 and _cost(te, east.gate) > 0, "both opened shortcuts survive a reload")
	var sentry: Unit = bm.units.filter(func(actor): return actor.team == 1).front()
	_move(sentry, Vector2i(13, 10))
	await _command(te, east.meet, "交接")
	var haine: Unit = rules.unit("haine")
	check(haine != null and haine.rank_lance == Weapon.WeaponRank.S and _relic_count(&"passward_lance") == 1,
		"the meeting recruits Haine and issues one sacred spear")
	check(bm.tactical_skills.has_skill(haine, &"hold_pass"), "Haine has her personal narrow-passage stance")
	_check_hold_pass(haine, sentry)
	await rules.end_round(1)
	check(not rules.progress.get("grain_loaded", false), "a hostile unit in the yard prevents loading")
	for actor in bm.units.duplicate():
		if actor.team == 1 and ROAD.GRAIN_YARD.has_point(actor.cell):
			bm.remove_unit(actor)
	_move(rules.unit("grain_a"), Vector2i(17, 3))
	await rules.end_round(2)
	check(rules.progress.get("grain_loaded", false) and _cost(te, ROAD.GRAIN_EXIT_GATE) > 0,
		"holding the yard opens the pass after loading")
	for turn in range(3, 7):
		if rules.outcome() != 1:
			await rules.end_round(turn)
	check(rules.outcome() == 1, "a loaded cart reaches the mountain exit")
	await level._prepare_chapter_clear()
	var next := SNAPSHOT.next_chapter(level)
	check(next.chapter_id == "level_20" and next.party.any(func(record): return record.id == "haine"),
		"Haine and the cargo advance to the quarry")

func _quarry() -> void:
	var te: Unit = rules.unit("te")
	var lower: Dictionary = ROAD.QUARRY_SIGNAL.lower_signal
	var upper: Dictionary = ROAD.QUARRY_SIGNAL.upper_signal
	check(rules.unit("haine") == null and rules.unit("spear_deputy") != null
		and rules.unit("chief") == null and _relic_count(&"passward_lance") == 1,
		"hard-mode casualties get a temporary spear deputy, while the boss waits for turn two")
	await rules.on_enemy_turn(1)
	check(rules.unit("chief") == null, "the quarry is quiet on the first enemy phase")
	await rules.on_enemy_turn(2)
	var chief: Unit = rules.unit("chief")
	check(chief != null and bool(chief.get_meta("armor_intact", false)), "the armored Cracked Horn arrives on turn two")
	var hp := chief.hp
	chief.hp = 1
	check(BattleCalculator.calculate_damage(te, chief, bm.tile_map, bm.units) == 0,
		"an ordinary weapon cannot finish the unbroken armor")
	chief.hp = hp
	await _command(te, lower.action, "举旗")
	check(_cost(te, lower.gate) > 0 and _cost(te, upper.gate) < 0, "only the signaled route opens")
	await _load_chapter(20, SNAPSHOT.capture(level))
	te = rules.unit("te")
	chief = rules.unit("chief")
	check(_cost(te, lower.gate) > 0 and chief != null and chief.get_meta("armor_intact", false),
		"reload restores first signal and unbroken armor")
	var original_carrier: Unit
	for unit in bm.units:
		if unit.team == 0 and _has_relic(unit, &"passward_lance"):
			original_carrier = unit
			break
	check(original_carrier != null, "quarry equips a capable spear carrier")
	var spear: Weapon = original_carrier.inventory.filter(func(item): return item.item_id == &"passward_lance").front()
	rules.record_combat_hit(te, chief, te.current_weapon)
	check(not rules.progress.get("armor_broken", false), "a normal hit leaves the armor intact")
	rules.record_combat_hit(original_carrier, chief, spear)
	await rules.after_combat(original_carrier, chief)
	check(rules.progress.get("armor_broken", false) and not chief.get_meta("armor_intact"),
		"a sacred strike breaks the armor and releases the story cue")
	bm.remove_unit(chief)
	await _command(te, upper.action, "举旗")
	bm.remove_unit(rules.unit("upper_rescue"))
	_move(rules.unit("lower_rescue"), lower.exit)
	await rules.end_round(3)
	check(rules.outcome() == 1, "one survivor, both signals and the defeated boss suffice")
	await level._prepare_chapter_clear()
	check(_relic_count(&"passward_lance") == 1 and rules.unit("spear_deputy") == null,
		"the temporary deputy leaves and the convoy retains the relic")

func _outer_city() -> void:
	var te: Unit = rules.unit("te")
	var plaza: Dictionary = ROAD.CITY_ROUTES.plaza_open
	var water: Dictionary = ROAD.CITY_ROUTES.water_open
	check(_cost(te, ROAD.WATER_GATE) < 0 and rules.unit("chief") == null, "water gate and optional inspector start closed")
	await _command(te, water.action, "开门")
	_move(rules.unit("water_group"), water.exit)
	await rules.end_round(1)
	check(rules.progress.get("escaped_water_group", false) and rules.outcome() == 0,
		"the water group can escape independently but is not sufficient")
	await _load_chapter(21, SNAPSHOT.capture(level))
	te = rules.unit("te")
	check(_cost(te, ROAD.WATER_GATE) > 0 and rules.progress.get("escaped_water_group", false),
		"city gate and completed evacuation survive a reload")
	await _command(te, plaza.action, "接应")
	check(rules.unit("chief") != null, "the inspector rushes in after both routes open")
	_move(rules.unit("registry_group"), plaza.exit)
	await rules.end_round(2)
	check(rules.outcome() == 1 and rules.unit("chief") != null, "both parties can escape without killing the inspector")
	await level._prepare_chapter_clear()
	var next := SNAPSHOT.next_chapter(level)
	check(next.chapter_id == "level_22" and next.story_flags.get("first_bell_handed_over", false),
		"chapter twenty-one saves the bell handoff and continues to the next chapter")

func _command(actor: Unit, cell: Vector2i, command: String) -> void:
	_move(actor, cell)
	bm.selected_unit = actor
	bm.state = BattleManager.State.ACTION_MENU
	check(rules.command_at(actor) == command, "%s at %s" % [command, cell])
	await rules.perform_command(actor, command)

func _check_hold_pass(haine: Unit, sentry: Unit) -> void:
	var previous_cell := haine.cell
	var sentry_cell := sentry.cell
	var weapon := load("res://data/items/fe8/iron_lance.tres") as Weapon
	var armed := false
	for cell in bm.tile_map.get_used_cells():
		if _cost(haine, cell) <= 0:
			continue
		_move(haine, cell)
		haine.has_acted = true
		bm.tactical_skills.record_action_finished(haine, false)
		if haine.has_meta("hold_pass_cell"):
			armed = true
			_move(sentry, cell + Vector2i.RIGHT * 2)
			check(bm.tactical_skills.consume_hold_pass(sentry, haine, weapon) == null, "a ranged hit does not spend the stance")
			_move(sentry, cell + Vector2i.RIGHT)
			check(bm.tactical_skills.consume_hold_pass(sentry, haine, weapon) != null
				and bm.tactical_skills.consume_hold_pass(sentry, haine, weapon) == null, "the first adjacent physical hit spends the stance")
			break
	_move(haine, previous_cell)
	_move(sentry, sentry_cell)
	haine.has_acted = false
	check(armed, "a narrow passage arms Haine's stance")

func _move(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.position = Vector2(cell) * Global.TILE_SIZE

func _cost(unit: Unit, cell: Vector2i) -> int:
	return Pathfinder.get_terrain_cost(bm.tile_map, cell, unit.move_table)

func _has_relic(unit: Unit, id: StringName) -> bool:
	return unit.inventory.any(func(item): return item.item_id == id)

func _relic_count(id: StringName) -> int:
	var count := ConvoyStore.items.filter(func(item): return item.item_id == id).size()
	for unit in bm.units:
		count += unit.inventory.filter(func(item): return item.item_id == id).size()
	return count

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
