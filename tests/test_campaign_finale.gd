extends "res://tests/test_case.gd"

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter
const FINALE := preload("res://scene/level/finale_objectives.gd")
const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")

var failures := 0
var level: QUIET_CHAPTER
var bm: BattleManager
var rules: RefCounted

func _ready() -> void:
	_test_legacy_save()
	await _load_chapter(6)
	check(level.get_next_chapter_path() == SNAPSHOT.CHAPTERS.level_7.scene, "chapter six leads into the finale")
	await _load_chapter(7)
	await _chapter_seven()
	await _load_chapter(8)
	await _chapter_eight()
	await _load_chapter(9)
	await _chapter_nine()
	print("CAMPAIGN_FINALE: %d failures" % failures)
	quit(1 if failures else 0)

func _load_chapter(chapter: int, data: Dictionary = {}) -> void:
	print("CAMPAIGN_FINALE load chapter %d (%s)" % [chapter, data.get("save_kind", "direct entry")])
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

func _test_legacy_save() -> void:
	var old := {"save_kind": "cleared", "chapter_id": "cleared", "chapter_scene": "",
		"story_flags": {"second_bell_secured": true}, "party": [{"id": "cade"}]}
	SNAPSHOT.resume_legacy_campaign(old)
	check(old.save_kind == "chapter_start" and old.chapter_scene == SNAPSHOT.CHAPTERS.level_7.scene
		and old.party == [{"id": "cade"}], "sixth chapter completion continues with the saved party")
	var final := {"save_kind": "cleared", "story_flags": {"second_bell_secured": true, "bells_separated": true}}
	SNAPSHOT.resume_legacy_campaign(final)
	check(final.save_kind == "cleared", "the new ending remains complete")

func _chapter_seven() -> void:
	var te: Unit = rules.unit("te")
	var recruit: Unit = rules.unit("liting")
	var chief: Unit = rules.unit("chief")
	_check_dialogue(te, chief)
	check(recruit.team == 2 and Pathfinder.get_terrain_cost(bm.tile_map, recruit.cell, te.move_table) > 0,
		"Liting starts as a reachable neutral recruit")
	var liting_cell: Vector2i = recruit.cell
	_move_fixture(te, liting_cell + Vector2i.DOWN)
	bm.selected_unit = te
	await bm.interaction.do_talk()
	check(recruit.team == 0 and recruit.get_all_active_skills().size() > 0,
		"Te's talk recruits a unit with an active class skill")
	check(te.get_aura_bonus("res", [te, recruit]) == 2
		and recruit.get_aura_bonus("res", [te, recruit]) == 0, "the recruit grants resistance to adjacent allies")
	var ledger: Vector2i = FINALE.ACTIONS[7][0].cell
	await _command(te, ledger, "调查")
	check(rules.command_at(te).is_empty() and rules.outcome() == 0,
		"the ledger is only read once and the commander is still required")
	bm.remove_unit(chief)
	check(rules.outcome() == 1, "securing the ledger and defeating the commander wins")
	level._prepare_chapter_clear()
	var saved := SNAPSHOT.next_chapter(level)
	check(saved.chapter_scene == SNAPSHOT.CHAPTERS.level_8.scene and saved.story_flags.sluice_ledger_copied
		and saved.party.any(func(record): return record.id == "liting"), "the recruit and ledger carry into chapter eight")
	await _load_chapter(8, saved)
	check(rules.unit("liting") != null and rules.unit("liting").team == 0, "Liting deploys from the chapter transition save")

func _chapter_eight() -> void:
	var te: Unit = rules.unit("te")
	var chief: Unit = rules.unit("chief")
	check(rules.unit("liting") == null, "entering without a recruitment record does not grant Liting")
	_check_dialogue(te, chief)
	var west_cell: Vector2i = FINALE.ACTIONS[8][0].cell
	await _command(te, west_cell, "断流")
	var data := SNAPSHOT.capture(level)
	await _load_chapter(8, data)
	te = rules.unit("te")
	chief = rules.unit("chief")
	check(rules.progress.get("west", false) and rules.command_at(te).is_empty(), "reload preserves the closed west sluice")
	for turn in range(1, 7):
		var event := MapEvent.new()
		event.trigger_turn = turn
		await level._run_chapter_turn(event)
	for entry in LAYOUTS.get_layout(8, false):
		var options: Dictionary = entry[4] if entry.size() > 4 else {}
		if options.has("stop_when"):
			check((rules.unit(entry[0]) != null) == (options.stop_when == "east"),
				"only open-side reinforcements deploy: %s" % entry[0])
	await _command(te, FINALE.ACTIONS[8][1].cell, "断流")
	for entry in LAYOUTS.get_layout(8, false):
		if entry.size() > 4 and entry[4].get("stop_when", "") == "east":
			check(rules.unit(entry[0]) != null, "closing the east sluice leaves deployed enemies in play")
	check(rules.outcome() == 0, "operating both sluices still requires defeating the general")
	bm.remove_unit(chief)
	check(rules.outcome() == 1, "both sluices and the general complete chapter eight")

func _chapter_nine() -> void:
	var te: Unit = rules.unit("te")
	var chief := level.get_node("Units/Enemy/Chief") as Unit
	var gate_cell := FINALE.SANCTUARY_GATE_CELL
	check(Pathfinder.get_terrain_cost(bm.tile_map, gate_cell, te.move_table) < 0
		and not _reachable(te, chief.cell), "the sanctuary gate initially keeps the party out")
	check(rules.unit("chief") == null and not chief.visible, "the ritual leader cannot be targeted through the unopened gate")
	for station in FINALE.ACTIONS[9]:
		check(_reachable(te, station.cell), "both stations can be reached before the gate opens")
	await _command(te, FINALE.ACTIONS[9][1].cell, "封铃")
	check(Pathfinder.get_terrain_cost(bm.tile_map, gate_cell, te.move_table) < 0, "one seal alone does not open the gate")
	for turn in [4, 5]:
		var event := MapEvent.new()
		event.trigger_turn = turn
		await level._run_chapter_turn(event)
	check(rules.unit("wave_low") != null and rules.unit("wave_high") == null,
		"sealing the upper path only stops upper reinforcements")
	await _command(te, FINALE.ACTIONS[9][0].cell, "封铃")
	check(_reachable(te, chief.cell) and rules.unit("chief") == chief and chief.visible, "reverse order also opens the sanctuary and reveals the boss")
	_check_dialogue(te, chief)
	await _load_chapter(9, SNAPSHOT.capture(level))
	te = rules.unit("te")
	chief = rules.unit("chief")
	check(_reachable(te, chief.cell) and rules.outcome() == 0, "a reload restores the floor and the living final boss")
	bm.remove_unit(chief)
	check(rules.outcome() == 1, "sealing both stations and defeating Herpo wins")
	level._prepare_chapter_clear()
	var ending := SNAPSHOT.next_chapter(level)
	check(ending.save_kind == "cleared" and ending.chapter_scene.is_empty() and ending.story_flags.bells_separated,
		"the final chapter records a completed campaign")

func _check_dialogue(te: Unit, chief: Unit) -> void:
	var opening: Dictionary = level.get_opening_dialogue()
	check(not opening.lines.is_empty() and opening.clips.any(func(clip): return clip.bg != null),
		"opening has a backdrop and authored lines")
	check(not level.get_ending_dialogue().lines.is_empty(), "ending has authored lines")
	var first := bm.get_boss_battle_dialogue(te, chief)
	var defeat := bm.get_boss_defeat_dialogue(chief, te)
	check(first.get("lines", []).size() == 1 and defeat.get("lines", []).size() == 1
		and first.lines != defeat.lines and first.portraits.has(chief.unit_name),
		"the boss has a portrait and distinct first encounter and defeat dialogue")
	check(bm.get_boss_battle_dialogue(te, chief).is_empty(), "the boss first encounter plays once")

func _reachable(actor: Unit, cell: Vector2i) -> bool:
	return not Pathfinder.find_path(bm.tile_map, actor.cell, cell, actor.move_table, []).is_empty()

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
