extends "res://tests/test_case.gd"

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")
const LEVEL_1 := preload("res://scene/level/level_1/level_1.tscn")

class QuietCh1 extends "res://scene/level/level_1/level_1.gd":
	func _start_level_flow() -> void:
		pass
	func _on_battle_victory() -> void:
		pass

var failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)


func _ready() -> void:
	var old_dir := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/ch1_convoy"
	SaveManager.start_new_game(1)
	await _test_convoy_spawn_ai_and_turn1_safety()
	await _test_convoy_intact_rewards_reyn_and_persists()
	await _test_convoy_damaged_skips_hero_crest()
	await _test_convoy_save_roundtrip()
	SaveManagerClass.storage_directory = old_dir
	print("CH1_CONVOY: %d failures" % failures)
	quit(1 if failures else 0)


func _test_convoy_spawn_ai_and_turn1_safety() -> void:
	var level := _spawn_ch1()
	var bm: BattleManager = level.battle_manager
	var rules = bm.chapter_rules

	var portrait: Texture2D = level.story.portrait("车队商人")
	check(portrait != null and portrait.get_size() == Vector2(96, 80) and portrait.has_meta("story_mouth_frames"),
		"merchant portrait loads 96x80 crop and lip-sync mouth frames")
	for key in ["车折在坡底", "车队出谷/共同对白", "车队出谷/车队完好", "车队出谷/车队受损", "车队出谷/车队离去"]:
		check(not level.story.collect([key]).get("lines", []).is_empty(), "story key %s has lines" % key)

	var preview := LEVEL_1.instantiate()
	var expected_cells := ROSTER.read_scene_cells(preview.get_node("Units"))
	preview.free()
	for id: String in ["convoy_a", "convoy_b", "convoy_c"]:
		var wagon: Unit = rules.unit(id)
		check(wagon != null and wagon.team == 2 and wagon.cell == expected_cells[id] and wagon.move == 0,
			"%s spawns at %s as stationary green ally" % [id, expected_cells[id]])
		check(wagon != null and wagon.scene_file_path == "res://scene/character/units/enemy/transporter.tscn",
			"%s instantiates transporter.tscn" % id)
		await bm.phases._execute_enemy_action(wagon)
		check(wagon.cell == expected_cells[id] and wagon.has_acted,
			"%s stays in place during ally phase" % id)

	# Confirm Talk flips left-slot portraits while leaving right-slot (e.g. merchant in opening) unflipped.
	var talk: Node = bm.interaction.talk_scene
	var opening_bundle: Dictionary = level.story.collect(["车折在坡底"])
	talk.open(opening_bundle.clips[0].lines, opening_bundle.clips[0].portraits, null)
	var merchant_right := ""
	for idx in opening_bundle.clips[0].lines.size():
		var line: Dictionary = opening_bundle.clips[0].lines[idx]
		if line.get("speaker", "") == "车队商人":
			merchant_right = str(line.get("side", ""))
			talk._show_line(idx)
			break
	check(merchant_right.begins_with("right") and talk.slots[merchant_right].flip_h == false,
		"right-slot merchant displays unflipped left-facing portrait")
	talk._finish()

	var reward_bundle: Dictionary = level.story.collect(["车队出谷/车队完好"])
	talk.open(reward_bundle.lines, reward_bundle.portraits, null)
	check(talk.slots["left1"].flip_h == true, "left1 dialogue slot flips left-facing source portrait toward center")
	talk._finish()

	# Confirm Turn-1 enemies surviveable AND enemies actively target & attack green convoy units!
	var prev_map_battle := Global.map_battle_enabled
	Global.map_battle_enabled = true
	var reyn: Unit = rules.unit("reyn")
	reyn.cell = Vector2i(6, 2)
	reyn.position = Vector2(reyn.cell) * Global.TILE_SIZE
	# Clear escort guards for this isolated fixture so enemies test direct wagon targeting cleanly.
	for guard_id in ["garr", "soldier_b", "soldier_c", "soldier_d", "soldier_f"]:
		var guard: Unit = rules.unit(guard_id)
		if guard != null:
			bm.remove_unit(guard)
	var soldier := level.units_node.get_node("Enemy/SoldierA") as Unit
	soldier.skl = 50
	var b1 := level.units_node.get_node("Enemy/Bandit1") as Unit
	b1.cell = Vector2i(10, 6)
	b1.position = Vector2(b1.cell) * Global.TILE_SIZE
	b1.ai_mode = Unit.AIMode.HOLD
	b1.skl = 50
	var c_b: Unit = rules.unit("convoy_b")
	var c_c: Unit = rules.unit("convoy_c")
	# 用固定的接战阵形检查 AI，出场格已在上面从场景单独验证。
	c_b.cell = Vector2i(9, 6)
	c_b.position = Vector2(c_b.cell) * Global.TILE_SIZE
	c_c.cell = Vector2i(9, 7)
	c_c.position = Vector2(c_c.cell) * Global.TILE_SIZE
	await bm.phases._execute_enemy_action(soldier)
	await bm.phases._execute_enemy_action(b1)
	check(c_c.hp < c_c.max_hp and c_b.hp < c_b.max_hp,
		"enemies actively target and damage green convoy allies")
	check(c_c.hp > 0 and c_b.hp > 0, "convoy wagons survive enemy strikes with HP buffer")
	Global.map_battle_enabled = prev_map_battle

	level.free()
	await get_tree().process_frame


func _test_convoy_intact_rewards_reyn_and_persists() -> void:
	SaveManager.start_new_game(1)
	var level := _spawn_ch1()
	var bm: BattleManager = level.battle_manager
	var reyn: Unit = level.get_node("Units/Reyn")

	for actor in bm.units.duplicate():
		if actor.team == 1:
			bm.remove_unit(actor)
	check(bm.chapter_rules.outcome() == 1, "defeating all enemies triggers Ch1 victory")

	await level._prepare_chapter_clear()
	check(bm.chapter_rules.progress.get("convoy_intact", false) == true,
		"intact convoy flag set when all 3 wagons survive")
	var ending: Dictionary = level.get_ending_dialogue()
	check(ending.lines.any(func(l): return "英雄之证" in str(l.get("text", ""))),
		"ending dialogue includes merchant Hero Crest scene when convoy intact")
	check(reyn.inventory.any(func(i): return i != null and i.item_id == &"hero_crest"),
		"Reyn receives Hero Crest in inventory when convoy is intact")

	# Auto-advance popup & departure lines inside _after_ending_dialogue().
	var talk: Node = bm.interaction.talk_scene
	var done := [false]
	var pump := func():
		while not done[0]:
			if talk != null and talk._active:
				talk._typing = false
				talk.handle_input(_press("yes"))
			await get_tree().process_frame
	pump.call()
	await level._after_ending_dialogue()
	done[0] = true

	var next_data := SNAPSHOT.next_chapter(level)
	var reyn_record := {}
	for rec in next_data.party:
		if rec.id == "reyn":
			reyn_record = rec
			break
	check(not reyn_record.is_empty() and reyn_record.inventory.any(func(i): return str(i.get("fields", {}).get("item_id", "")) == "hero_crest"),
		"Hero Crest persists in Reyn party record for Chapter 2")

	level.queue_free()
	await get_tree().process_frame


func _test_convoy_damaged_skips_hero_crest() -> void:
	SaveManager.start_new_game(1)
	var level := _spawn_ch1()
	var bm: BattleManager = level.battle_manager
	var reyn: Unit = level.get_node("Units/Reyn")
	var wagon_c: Unit = bm.chapter_rules.unit("convoy_c")

	wagon_c.hp = 0
	bm.remove_unit(wagon_c)
	check(bm.chapter_rules.outcome() == 0, "losing one wagon does not trigger chapter defeat")

	for actor in bm.units.duplicate():
		if actor.team == 1:
			bm.remove_unit(actor)
	await level._prepare_chapter_clear()
	check(bm.chapter_rules.progress.get("convoy_intact", true) == false,
		"convoy_intact is false when a wagon was destroyed")
	check(not reyn.inventory.any(func(i): return i != null and i.item_id == &"hero_crest"),
		"Reyn does not receive Hero Crest when convoy was damaged")
	var ending: Dictionary = level.get_ending_dialogue()
	check(ending.lines.any(func(l): return "折了些车和货" in str(l.get("text", ""))),
		"damaged convoy plays fallback merchant dialogue instead of reward")

	level.free()
	await get_tree().process_frame


func _test_convoy_save_roundtrip() -> void:
	SaveManager.start_new_game(1)
	var level := _spawn_ch1()
	var bm: BattleManager = level.battle_manager
	var wagon_b: Unit = bm.chapter_rules.unit("convoy_b")
	wagon_b.hp = 19
	var wagon_a: Unit = bm.chapter_rules.unit("convoy_a")
	wagon_a.hp = 0
	bm.remove_unit(wagon_a)

	check(SaveManager.save_level(level), "Ch1 mid-battle save with convoy state succeeds")
	var slot := SaveManager.current_slot
	level.free()
	SaveManager.load_from_slot(slot)
	level = _spawn_ch1()
	bm = level.battle_manager
	check(bm.chapter_rules.unit("convoy_a") == null, "destroyed wagon stays absent after load")
	var restored_b: Unit = bm.chapter_rules.unit("convoy_b")
	check(restored_b != null and restored_b.hp == 19 and restored_b.team == 2,
		"damaged surviving wagon restores HP and team cleanly")

	level.free()
	await get_tree().process_frame


func _spawn_ch1() -> Level:
	var level := LEVEL_1.instantiate() as Level
	level.set_script(QuietCh1)
	add_child(level)
	level.battle_manager.interaction.talk_scene.visible = false
	return level


func _press(action: StringName) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev
