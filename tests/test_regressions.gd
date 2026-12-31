extends "res://tests/test_case.gd"

const FIXTURES = preload("res://tests/test_campaign_save.gd")
var failures := 0

func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)

func _ready() -> void:
	await _test_dialogue_wrap()
	await _test_chapter_one_recruit_and_heal()
	var level: Level = load("res://scene/level/level_1/level_1.tscn").instantiate()
	level.set_script(FIXTURES.QuietChapter)
	add_child(level)
	var bm := level.battle_manager
	var te: Unit = level.get_node("Units/Te")
	var vera: Unit = level.get_node("Units/Vera")
	te.cell = Vector2i(5, 5)
	vera.cell = Vector2i(5, 6)
	vera.team = 0
	vera.lv = Unit.LEVEL_CAP
	te.hp = te.max_hp - 10
	bm.selected_unit = vera
	var durability := vera.current_weapon.durability
	_test_heal_preview(level, bm, vera, te)
	await bm.staff_mgr._confirm_heal()
	check(te.hp == te.max_hp and vera.current_weapon.durability == durability - 1, "real animated staff action heals HP and consumes one use")
	var battle_view := bm.combat.battle_scene
	bm.combat.battle_scene = null
	te.hp -= 10
	bm.selected_unit = vera
	bm.staff_mgr._target_list = [te]
	await bm.staff_mgr._confirm_heal()
	check(te.hp == te.max_hp, "headless staff action matches animated action")
	var learner := Unit.new()
	add_child(learner)
	learner.lv = 1
	learner.exp = 95
	await bm.combat.award_exp(learner, 15)
	check(learner.lv == 2 and learner.exp == 10, "XP advances levels without animation scene")
	learner.free()
	var attacker := Unit.new()
	add_child(attacker)
	var defender := Unit.new()
	add_child(defender)
	attacker.team = 1
	defender.team = 2
	attacker.cell = Vector2i(5, 5)
	defender.cell = Vector2i(5, 6)
	attacker.spd = 20
	attacker.str = 10
	defender.spd = 0
	defender.def_h = 0
	defender.luk = 100
	defender.hp = 200
	var sword := Weapon.new()
	sword.durability = 1
	sword.might = 0
	sword.weight = 0
	sword.hit = 1000
	attacker.add_item(sword)
	attacker.equip_item(sword)
	var sequence := BattleCalculator.generate_battle_sequence(attacker, defender, bm.tile_map, bm.units)
	check(sequence.size() == 1, "forecast limits strikes to available durability")
	var expected_damage: int = sequence[0].damage
	await bm.combat.execute_attack(attacker, defender)
	check(defender.hp == 200 - expected_damage and attacker.current_weapon == null, "broken weapon stops follow-up damage")
	var staff := Weapon.new()
	staff.weapon_type = Weapon.WeaponType.STAFF
	defender.add_item(staff)
	defender.equip_item(staff)
	check(not BattleCalculator.can_counter(attacker, defender) and defender.get_weapon_ranges().is_empty(), "staff cannot counter or contribute threat range")
	defender.team = 0
	attacker.team = 2
	check(not BattleCalculator.is_hostile(attacker, defender) and BattleCalculator.generate_battle_sequence(attacker, defender).is_empty(), "blue and green units are allied")
	sword = Weapon.new()
	attacker.add_item(sword)
	attacker.equip_item(sword)
	attacker.team = 1
	attacker.move = 0
	defender.cell = Vector2i(5, 7)
	var bow := Weapon.new()
	bow.weapon_type = Weapon.WeaponType.BOW
	bow.min_range = 2
	bow.max_range = 2
	attacker.add_item(bow)
	var plan := EnemyAI.decide(attacker, [attacker, defender], bm.tile_map)
	check(plan.target == defender and plan.weapon == bow and attacker.current_weapon == sword, "AI returns matching weapon without mutating live equipment")
	check(not BattleCalculator.can_attack(attacker, defender), "melee attack cannot execute at range two")
	attacker.free()
	defender.free()
	var owned := Unit.new()
	add_child(owned)
	sword = Weapon.new()
	owned.add_item(sword)
	owned.equip_item(sword)
	owned._own_inventory()
	check(owned.inventory.has(owned.current_weapon) and owned.current_weapon != sword, "ownership cloning rebinds equipment")
	owned.free()
	bm.selected_unit = vera
	bm.commands.show_action_menu()
	var menu = bm.commands.action_menu
	menu._selected = menu._visible_labels().find(menu._labels[3])
	check(menu.get_selected() == bm.commands._extra_actions.size() + 3, "hiding convoy keeps save menu command mapped correctly")
	menu.close()
	bm.combat.battle_scene = battle_view
	# 再移动执行时，重复确认与取消都必须被阻断。
	bm.selected_unit = te
	te.canto_remaining = 2
	bm.canto.enter_phase()
	var destination := te.cell
	for cell in bm.move_range:
		if cell != te.cell:
			destination = cell
			break
	check(destination != te.cell, "canto regression has a reachable destination")
	bm.canto._start_canto_move(destination)
	bm.canto._start_canto_move(destination)
	var cancel := InputEventAction.new()
	cancel.action = "no"
	cancel.pressed = true
	bm.canto.handle_input(cancel)
	check(bm.selected_unit == te and bm.canto._moving, "canto animation ignores duplicate commands and cancel")
	await te._end_move
	check(te.cell == destination and not bm.canto._moving, "canto finishes exactly once")
	var panel: UnitInfoPanel = bm.commands.unit_info_panel
	var enemy_unit: Unit = level.get_node("Units/Enemy/Boss")
	var ally_unit: Unit = level.get_node("Units/Reyn")
	te.apply_grayscale()
	for sample in [[enemy_unit, 1, true], [te, 0, false], [ally_unit, 2, false]]:
		panel.show_panel(sample[0])
		var sprite_mat := (panel.get_node("BaseInfo/MapSprite2D") as AnimatedSprite2D).material as ShaderMaterial
		check(sprite_mat != null and int(sprite_mat.get_shader_parameter("team")) == sample[1] and bool(sprite_mat.get_shader_parameter("red_tint")) == sample[2] and not bool(sprite_mat.get_shader_parameter("grayscale")),
			"unit info panel map sprite matches team %d shader palette" % sample[1])
	te.remove_grayscale()
	panel.hide_panel()
	var carrier: Unit = level.get_node("Units/Isar")
	carrier.carried_unit = te
	te.carried_by = carrier
	te.visible = false
	te.cell = Unit.OFF_MAP_CELL
	var released_cell := carrier.cell
	bm.state = BattleManager.State.BATTLE_ANIM
	bm.remove_unit(carrier)
	check(te.carried_by == null and te.visible and te.cell == released_cell and bm.units.has(te), "carrier death releases surviving passenger")
	# 真正发出败北信号，验证界面订阅和输入入口，而不是只测布尔标记。
	bm.state = BattleManager.State.CURSOR
	for unit in bm.units.duplicate():
		if unit.team == 0:
			bm.remove_unit(unit)
	check(bm.battle_over and level.system_ui._defeat_dialog and level.system_ui._confirm_dialog.visible, "defeat opens retry/title dialog")
	level.queue_free()
	await get_tree().process_frame
	print("REGRESSION FAILURES: ", failures)
	quit(1 if failures else 0)


func _test_dialogue_wrap() -> void:
	var talk := preload("res://scene/ui/talk.tscn").instantiate()
	add_child(talk)
	var label: Label = talk.text_label
	talk.open([{"text": "LongWord".repeat(7)}])
	await get_tree().process_frame
	check(label.get_line_count() > 1, "dialogue wraps a long unbroken word before revealing it")
	talk._complete_line()
	check(label.get_visible_line_count() == label.get_line_count(), "all wrapped rows on the dialogue page fit")

	talk.open([{"text": "第一行。\n第二行。"}])
	talk._complete_line()
	await get_tree().process_frame
	check(label.get_line_count() == 2 and label.get_visible_line_count() == 2, "explicit line break displays both rows")

	var text := "车队等着接应，伤员已经移到后车。".repeat(6) + "我们出发。"
	var confirm := InputEventAction.new()
	confirm.action = "yes"
	confirm.pressed = true
	talk.open([{"text": "第一句。"}, {"text": text}, {"text": "下一句。"}])
	talk._complete_line()
	await get_tree().process_frame
	var text_top := label.global_position.y
	check(is_equal_approx(text_top, 40.0), "dialogue starts at its original short-speech height")
	talk.handle_input(confirm)
	var rows: PackedStringArray = talk._rows
	check(rows.size() > 3 and "".join(rows) == text, "wrapping preserves the entire overlong speech")
	var scroll_top := text_top - label.get_line_height(0)
	for first_row in rows.size() - 2:
		var window := rows.slice(first_row, first_row + 3)
		if first_row > 0:
			check(label.visible_characters == window[0].length() + window[1].length() + 2, "scrolling preserves two revealed rows")
		await get_tree().process_frame
		check(is_equal_approx(label.global_position.y, scroll_top), "the third row expands the box upward by one line")
		talk._complete_line()
		await get_tree().process_frame
		check(label.text == "\n".join(window) and label.get_visible_line_count() == 3, "scrolling advances by exactly one line")
		check(is_equal_approx(label.global_position.y, scroll_top), "revealing a scrolling row keeps the expanded height")
		talk.handle_input(confirm)
	await get_tree().process_frame
	check(label.text == "下一句。", "the next speech starts after the last row")
	check(is_equal_approx(label.global_position.y, text_top), "the following short speech returns to the two-row height")
	await _test_story_dialogue_layout(talk)
	talk.free()


func _test_story_dialogue_layout(talk: Node) -> void:
	const Story = preload("res://scripts/chapter_dialogue.gd")
	var right_short := false
	var three_rows := false
	var opening: Dictionary = Story.new(0).collect(["驿站没点灯/进门"])
	var chapter_one: Dictionary = Story.new(1).collect(["车折在坡底"])
	for clip in opening.clips + chapter_one.clips:
		talk.open(clip.lines, clip.portraits, clip.bg)
		for idx in clip.lines.size():
			talk._show_line(idx)
			talk._complete_line()
			await get_tree().process_frame
			var line: Dictionary = clip.lines[idx]
			var box: Rect2 = talk.dialogue.get_rect()
			check(is_equal_approx(box.end.y, 81.0), "story dialogue keeps its bottom edge when speakers change")
			check(talk.text_label.get_visible_line_count() == talk.text_label.get_line_count(), "each story dialogue window fits")
			if line.text == "那还用说？":
				right_short = box.position.x > 120.0 and is_equal_approx(box.end.x, 232.0)
			if line.text.begins_with("少打听。"):
				three_rows = talk.text_label.get_visible_line_count() == 3 and box.size.y > 48.0
	check(right_short, "Zaka's short speech appears on the right")
	check(three_rows, "Zaka's long speech occupies three lines in a single window")
	# 独立构造同侧重叠，避免剧本改词或换站位时失去覆盖。
	talk.open([{"speaker": "雷恩", "side": "left1", "text": "一"},
			{"speaker": "布雷特", "side": "left2", "text": "二"},
			{"speaker": "雷恩", "side": "left1", "text": "三"}])
	var reyn: TextureRect = talk.slots["left1"]
	var brett: TextureRect = talk.slots["left2"]
	talk._show_line(1)
	check(reyn.visible and brett.visible and brett.get_index() > reyn.get_index(), "Brett's speaking portrait is drawn above Reyn")
	talk._show_line(2)
	check(reyn.visible and brett.visible and reyn.get_index() > brett.get_index(), "Reyn returns to the foreground when speaking again")


func _test_chapter_one_recruit_and_heal() -> void:
	var level: Level = load("res://scene/level/level_1/level_1.tscn").instantiate()
	level.set_script(FIXTURES.QuietChapter)
	add_child(level)
	var bm := level.battle_manager
	# QuietChapter 跳过了雷恩反击。按开场脚本的收尾清走西侧山贼，再验证招募和治疗。
	bm.remove_unit(bm.chapter_rules.unit("bandit_intro"))
	bm.interaction.talk_scene = null
	var te: Unit = bm.chapter_rules.unit("te")
	var reyn: Unit = bm.chapter_rules.unit("reyn")
	var vera: Unit = bm.chapter_rules.unit("vera")
	check(reyn.hp == reyn.max_hp / 2 and reyn.get_effective_skl() == reyn.skl + 5
		and reyn.get_effective_spd() == reyn.spd + 3, "Reyn activates Blood Boil when he lands at half HP")

	# 北侧仍由马车占据。东侧同时邻接加尔和雷恩，西侧留给薇拉。
	var garr: Unit = bm.chapter_rules.unit("garr")
	var talk_cell := reyn.cell + Vector2i.RIGHT
	bm._select_unit(te)
	check(bm.move_range.has(talk_cell) and Pathfinder.can_stop_at(te, talk_cell, bm.units),
		"Te can stop beside Reyn on turn one in the recruitment fixture")
	await bm.movement._start_move(talk_cell)
	var dialogue: Dictionary = level.get_talk_dialogue(te, reyn)
	check(dialogue.lines.any(func(line): return line.speaker == "薇拉"), "Reyn's recruitment plays Vera's dialogue")
	var menu := bm.commands.action_menu
	check(te.cell == talk_cell and "对话" in bm.commands._extra_actions, "Te's actual move offers Talk east of Reyn")
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.find("对话"))
	check(bm.state == BattleManager.State.TALK_SELECT and bm.cursor.cell == garr.cell
		and menu.get_selected_text().contains("加尔"), "Talk previews Garr without recruiting him")
	_press(bm, "no")
	check(bm.state == BattleManager.State.ACTION_MENU and bm.cursor.cell == te.cell
		and not bm.is_action_spent() and garr.team == 2 and reyn.team == 2, "cancel returns to actions without spending Talk")
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.find("对话"))
	_press(bm, "ui_down")
	check(bm.cursor.cell == reyn.cell and menu.get_selected_text().contains("雷恩"), "next Talk target is Reyn")
	_press(bm, "yes")
	check(garr.team == 2 and bm.is_action_spent(), "the other adjacent recruit remains available")
	check(reyn.team == 0 and vera.team == 0 and not vera.has_acted and bm.turn == 1,
		"one Talk command recruits both units and leaves Vera ready to act on turn one")
	_press(bm, "no")

	var heal_cell := reyn.cell + Vector2i.LEFT
	bm._select_unit(vera)
	check(not bm.movement.plan_move(vera, heal_cell).is_empty(), "Vera can reach Reyn's west side on turn one")
	await bm.movement._start_move(heal_cell)
	check("杖" in bm.staff_mgr.gather_menu_extras(vera), "Vera's staff command is available beside wounded Reyn")
	bm.staff_mgr.enter_select(vera)
	check(bm.staff_mgr._target_list == [reyn], "the staff command can select wounded Reyn")

	var was_map_battle := Global.map_battle_enabled
	Global.map_battle_enabled = true
	await bm.staff_mgr._confirm_heal()
	Global.map_battle_enabled = was_map_battle
	check(reyn.hp == reyn.max_hp and reyn.get_effective_skl() == reyn.skl and reyn.get_effective_spd() == reyn.spd,
		"Vera heals Reyn on turn one and Blood Boil immediately stops adding stats")
	level.queue_free()
	await get_tree().process_frame


func _press(bm: BattleManager, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	bm.handle_input(event)


func _test_heal_preview(level: Level, bm: BattleManager, vera: Unit, te: Unit) -> void:
	var isar: Unit = level.get_node("Units/Isar")
	isar.cell = vera.cell + Vector2i.RIGHT
	isar.hp = isar.max_hp - 1
	var durability := vera.current_weapon.durability
	bm.staff_mgr.enter_select(vera)
	var panel := bm.commands.forecast_panel
	var card = panel._heal_card
	check(panel.visible and card.visible and not panel._enemy_name.visible
		and card._recipient.text == te.unit_name and card._gain.text == "+10",
		"healing forecast shows the capped gain instead of an opponent")
	_press(bm, "ui_right")
	check(card._recipient.text == isar.unit_name and card._gain.text == "+1"
		and card._after.text == "%d/%d" % [isar.max_hp, isar.max_hp] and card._index.text == "2/2",
		"cycling the staff target updates HP and recipient together")
	_press(bm, "no")
	check(not panel.visible and not card.visible and bm.cursor.cell == vera.cell and bm.state == BattleManager.State.ACTION_MENU
		and isar.hp == isar.max_hp - 1 and te.hp == te.max_hp - 10 and vera.current_weapon.durability == durability,
		"cancel does not consume HP or staff uses")
	panel.show_wall_forecast(te, 20, 4)
	check(panel._enemy_name.visible and panel._enemy_name.text == "墙壁" and not card.visible,
		"wall forecast restores the combat layout")
	panel.hide_forecast()
	isar.hp = isar.max_hp
	bm.staff_mgr.enter_select(vera)
	check(card._index.text == "" and card._uses.text == str(durability), "one target hides the selector and shows staff uses")
