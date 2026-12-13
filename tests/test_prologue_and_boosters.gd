extends "res://tests/test_case.gd"

const SHOP_TX := preload("res://scripts/shop_transactions.gd")
const STAT_BOOSTERS := preload("res://scripts/stat_boosters.gd")
const CUTSCENE_BATTLE := preload("res://scripts/action_cutscene_battle.gd")
const PROLOGUE_SCENE := preload("res://scene/level/level_0/level_0.tscn")
const QUIET_PROLOGUE := preload("res://tests/test_campaign_save.gd").QuietPrologue

var failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)


func _ready() -> void:
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/prologue_boosters"
	SaveManager.start_new_game(1)
	_test_stat_boosters()
	await _test_level0_village_and_dialogue()
	await _test_prologue_opening_choreography()
	await _test_prologue_opening_hard()
	print("PROLOGUE_AND_BOOSTERS: %d failures" % failures)
	quit(1 if failures else 0)


func _test_stat_boosters() -> void:
	var expected := {
		"angelic_robe.tres": {"prop": "max_hp", "delta": 7},
		"energy_ring.tres": {"prop": "str", "delta": 2},
		"secret_book.tres": {"prop": "skl", "delta": 2},
		"speedwing.tres": {"prop": "spd", "delta": 2},
		"goddess_icon.tres": {"prop": "luk", "delta": 2},
		"dracoshield.tres": {"prop": "def_h", "delta": 2},
		"talisman.tres": {"prop": "res", "delta": 2},
		"boots.tres": {"prop": "move", "delta": 2},
		"body_ring.tres": {"prop": "con", "delta": 2},
	}
	for file_name: String in expected.keys():
		var path := "res://data/items/fe8/" + file_name
		var template := load(path) as Item
		check(template != null and template.effect_implemented and not template.is_consumable(),
			"%s marks effect_implemented without pretending to be Consumable" % file_name)
		check(template.buy_price == 8000 and SHOP_TX.sell_price(template) == 4000,
			"%s sells for 4000 G" % file_name)
		var unit := Unit.new()
		unit.max_hp = 20
		unit.hp = 15
		unit.move = 5
		var inst := template.duplicate(true) as Item
		unit.add_item(inst)
		var prop: String = expected[file_name]["prop"]
		var before := int(unit.get(prop))
		var gain := STAT_BOOSTERS.apply(unit, inst)
		check(not gain.is_empty() and int(unit.get(prop)) == before + int(expected[file_name]["delta"]),
			"%s increases %s by %d" % [file_name, prop, expected[file_name]["delta"]])
		check(not unit.inventory.has(inst) and inst.remaining_uses == 0,
			"%s consumes its single charge and leaves inventory" % file_name)
		if prop == "max_hp":
			check(unit.hp == 22, "angelic robe increases current HP alongside max_hp")
		unit.free()

	# Magic unit receives MAG instead of STR from energy_ring; cap limit prevents waste.
	var mage := Unit.new()
	mage.rank_anima = Weapon.WeaponRank.C
	mage.str = 2
	mage.mag = 9
	var cd := ClassData.new()
	cd.cap_mag = 10
	mage.class_data = cd
	var ring := (load("res://data/items/fe8/energy_ring.tres") as Item).duplicate(true) as Item
	mage.add_item(ring)
	var mag_gain := STAT_BOOSTERS.apply(mage, ring)
	check(mag_gain.get("stat") == "mag" and mag_gain.get("delta") == 1 and mage.mag == 10,
		"energy_ring boosts mag on magic user clamped to class cap")
	var second_ring := (load("res://data/items/fe8/energy_ring.tres") as Item).duplicate(true) as Item
	mage.add_item(second_ring)
	check(STAT_BOOSTERS.apply(mage, second_ring).is_empty() and mage.inventory.has(second_ring),
		"booster refuses consumption when stat is already at class cap")
	mage.free()


func _test_level0_village_and_dialogue() -> void:
	var level := PROLOGUE_SCENE.instantiate()
	level.set_script(QUIET_PROLOGUE)
	add_child(level)
	var bm: BattleManager = level.battle_manager
	var te: Unit = level.get_node("Units/Te")

	for key in [
		"驿站没点灯/进门", "驿站没点灯/围堵", "驿站没点灯/饮药", "驿站没点灯/北林",
		"荒沙驿站民居/忒访问", "荒沙驿站民居/伊萨尔访问",
		"山脊来客", "师徒照面", "与扎卡首次交战/对忒", "扎卡退场", "两壶水",
	]:
		var bundle: Dictionary = level.story.collect([key])
		check(not bundle.get("lines", []).is_empty(), "story key %s bakes non-empty lines" % key)

	var house_cell := Vector2i(-2, -2)
	var reward: Item = level.get_village_reward(house_cell)
	check(reward != null and reward.item_id == &"secret_book",
		"level_0 waystation village grants secret_book")
	var vdata: Dictionary = level.get_village_dialogue(house_cell, te)
	check(not vdata.get("lines", []).is_empty() and vdata.get("bg") != null and vdata.portraits.has("忒"),
		"level_0 waystation village provides Te dialogue and portrait")
	var isar: Unit = level.get_node("Units/Isar")
	var isar_vdata: Dictionary = level.get_village_dialogue(house_cell, isar)
	check(not isar_vdata.get("lines", []).is_empty() and isar_vdata.portraits.has("伊萨尔") and not isar_vdata.portraits.has("忒"),
		"level_0 waystation village uses Isar dialogue and portrait when Isar visits")

	# Exercise generic ItemMenu usage of secret_book and full BattleMapInteraction visit hook.
	var closed_texts: Array[String] = []
	var orig_talk: Node = bm.interaction.talk_scene
	var auto_finish := func():
		if orig_talk != null and orig_talk._active:
			for _i in 20:
				if not orig_talk._active:
					break
				closed_texts.append(orig_talk.text_label.text)
				orig_talk._typing = false
				orig_talk.handle_input(_press("yes"))

	te.cell = house_cell
	te.global_position = Vector2(house_cell) * Global.TILE_SIZE
	bm.selected_unit = te
	bm.state = BattleManager.State.ACTION_MENU
	# Auto-advance dialogue boxes as they open during do_interaction().
	var tree := get_tree()
	var task_done := [false]
	var advance_loop := func():
		while not task_done[0]:
			if orig_talk != null and orig_talk._active:
				auto_finish.call()
			await tree.process_frame
	advance_loop.call()
	await bm.interaction.do_interaction()
	task_done[0] = true

	var got_book: Item = null
	for it in te.inventory:
		if it != null and it.item_id == &"secret_book":
			got_book = it
			break
	check(got_book != null and SHOP_TX.sell_price(got_book) == 4000,
		"village interaction delivers secret_book (sell price 4000) into Te inventory")
	check(closed_texts.any(func(t): return "守驿人" in t or "山贼" in t),
		"generic village hook played level_0 keeper dialogue before grant")

	# Use secret_book via ItemMenu -> special_item_handler.
	var prev_map_battle := Global.map_battle_enabled
	Global.map_battle_enabled = true
	var skl_before := te.skl
	bm.selected_unit = te
	bm.commands.item_menu.open(te)
	var book_idx := te.inventory.find(got_book)
	bm.commands.item_menu._index = book_idx
	bm.commands.item_menu._confirm()
	await tree.create_timer(0.8).timeout
	check(te.skl == skl_before + 2 and not te.inventory.has(got_book),
		"ItemMenu consumes secret_book and permanently adds +2 SKL")
	Global.map_battle_enabled = prev_map_battle

	level.free()
	await get_tree().process_frame


func _test_prologue_opening_choreography() -> void:
	SaveManager.start_new_game(1, SaveManagerClass.DIFFICULTY_NORMAL)
	var level := PROLOGUE_SCENE.instantiate()
	level.play_chapter_title_on_start = false
	var bandit_position: Vector2 = level.get_node("Units/Enemy/Bandit2").position
	var bandit_cell := Vector2i(bandit_position / Global.TILE_SIZE)
	add_child(level)
	var bm: BattleManager = level.battle_manager
	var talk: Node = bm.interaction.talk_scene
	var te: Unit = level.get_node("Units/Te")
	var zaka: Unit = level.get_node("Units/Enemy/Zaka")
	var bow_uses_before: int = te.current_weapon.durability

	# Fast-forward battle_animation waits & dialogue boxes cleanly while verifying full animation flow.
	var running := [true]
	var pump := func():
		while running[0]:
			if talk != null and talk._active:
				talk._typing = false
				talk.handle_input(_press("yes"))
			await get_tree().process_frame
	pump.call()

	# Wait until beginning of Turn 1 (after PrologueOpening + begin_battle()).
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 25000:
		if bm.state == BattleManager.State.CURSOR and bm.turn >= 1 \
				and bm.units.has(level.get_node_or_null("Units/Enemy/Bandit2")):
			break
		await get_tree().process_frame
	running[0] = false

	var b2 := level.get_node_or_null("Units/Enemy/Bandit2") as Unit
	var b3 := level.get_node_or_null("Units/Enemy/Bandit3") as Unit
	check(te.cell == Vector2i(-2, -6) and Pathfinder.get_terrain_name(bm.tile_map, te.cell) == "森林",
		"Te finishes opening in the northern forest (-2, -6)")
	check(zaka.cell == Vector2i(0, 4) and zaka.hp == zaka.max_hp,
		"Zaka retreats to southern fortress (0, 4) and drinks vulnerary back to full HP")
	var zaka_vul: Consumable = zaka.inventory.back() as Consumable
	check(zaka_vul != null and zaka_vul.durability == 2,
		"Zaka uses 1 charge of his vulnerary (2/3 left to drop)")
	check(b3 != null and b3.visible and b3 in bm.units and b3.cell == Vector2i(1, 2),
		"hidden Bandit3 appears on south surround cell (1, 2)")
	check(b2 != null and b2.visible and b2 in bm.units and b2.cell == bandit_cell,
		"hidden Bandit2 finishes the opening at the scene spawn cell")
	check(te.current_weapon.durability == bow_uses_before and te.exp == 0,
		"opening scripted clash preserves bow durability and 0 EXP")
	check(not bm._boss_quotes_played.has(zaka.unit_name),
		"opening scripted clash does not consume Zaka first-engagement boss quote")

	level.free()
	await get_tree().process_frame


func _test_prologue_opening_hard() -> void:
	var prev_map_battle := Global.map_battle_enabled
	Global.map_battle_enabled = true
	SaveManager.start_new_game(1, SaveManagerClass.DIFFICULTY_HARD)
	var level := PROLOGUE_SCENE.instantiate()
	level.play_chapter_title_on_start = false
	add_child(level)
	var bm: BattleManager = level.battle_manager
	var talk: Node = bm.interaction.talk_scene
	var zaka: Unit = level.get_node("Units/Enemy/Zaka")

	var running := [true]
	var pump := func():
		while running[0]:
			if talk != null and talk._active:
				talk._typing = false
				talk.handle_input(_press("yes"))
			await get_tree().process_frame
	pump.call()

	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 25000:
		if bm.state == BattleManager.State.CURSOR and bm.turn >= 1 \
				and bm.units.has(level.get_node_or_null("Units/Enemy/BanditC")):
			break
		await get_tree().process_frame
	running[0] = false

	var bc := level.get_node_or_null("Units/Enemy/BanditC") as Unit
	check(bc != null and bc.visible and bc in bm.units and bc.cell == Vector2i(-2, 3),
		"hard mode hidden BanditC appears on south-west flank (-2, 3)")
	check(zaka.max_hp == 25, "hard mode Zaka has 25 max HP")
	check(zaka.hp == zaka.max_hp, "hard mode Zaka heals to full HP")
	Global.map_battle_enabled = prev_map_battle
	level.free()
	await get_tree().process_frame


func _press(action: StringName) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev
