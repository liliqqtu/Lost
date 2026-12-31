extends "res://tests/content/test_campaign_integration.gd"

## Player-side walkthrough of frost_bell. Reuses native input helpers, never the
## lifecycle fixtures that lower enemy health or raise weapon accuracy.
const BOOK := "frost_bell"
var recruit := true
var passive := false
var hold_gate := false
var speaker_id := ""
var knight_id := ""
var talk_id := ""
var shots := ""
var scenario := ""
var attacks := 0


func _new_controller() -> bool:
	controller = load(CAMPAIGN).instantiate()
	controller.pack_id = BOOK
	controller.storage_root = storage_root
	controller.automated_test = shots.is_empty()
	add_child(controller)
	return await _wait_until(func(): return controller.state == "title")


func _photo(label: String) -> void:
	if shots.is_empty():
		return
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	check(frame.save_png(shots.path_join(label + ".png")) == OK, "capture " + label + " " + str(frame.get_size()))


func _snapshot() -> Array:
	var level = _level()
	return [_bm().turn, _battle_signature(), level.recruited_ids.duplicate(),
		level.event_status.duplicate(true), level.story_event_flags.duplicate(true),
		level.chapter_event_flags.duplicate(true), _bm().chapter_rules.progress.duplicate(true)]


func _save_and_resume() -> bool:
	var chapter: String = _level().chapter_id
	var before := _snapshot()
	if not check(_map_menu_index(1) and await _wait_until(_cursor_ready), "Save through map menu"):
		return false
	if not check(controller.current_envelope.get("state") == "battle" and controller.current_envelope.chapter_id == chapter, "battle checkpoint created for " + chapter):
		return false
	if not await _restart_and_continue(chapter):
		return false
	var after := _snapshot()
	if before != after:
		print("MISMATCH ", before, " vs ", after)
	return check(before == after, "Continue restores turn, unit state, items, recruitment, events and objective")


func _describe() -> String:
	var rows: Array[String] = []
	for team in [0, 1]:
		for actor in _living(team):
			rows.append("%s:%s@%s=%d/%d" % ["B" if team == 0 else "R", actor.unit_id, actor.cell, actor.hp, actor.max_hp])
	return " ".join(rows)


func _trace(text: String) -> void:
	print("PLAY ", text)


func _inspect_knight(joined: bool) -> bool:
	var knight := _actor(knight_id)
	var speaker := _actor(speaker_id)
	var card = _level().get_node("CanvasLayer/ContentUnitCard")
	var bm := _bm()
	var before := _snapshot()
	bm.cursor.set_cell(knight.cell)
	for frame in 3:
		await get_tree().process_frame
	await _photo("knight_blue" if joined else "knight_red")
	if not check(card.visible and card._name_label.text == knight.unit_name and card._team.text == ("我军" if joined else "敌军")
			and card._hp.text == "HP %d/%d" % [knight.hp, knight.max_hp], "cursor identifies the knight and live HP"):
		return false
	if not check(card._hint.text == ("" if joined else "相邻对话 " + speaker.unit_name), "talk hint reflects current recruitment status"):
		return false
	if not joined and not check(_level().get_talk_dialogue(speaker, knight).is_empty(), "hint does not enable a remote conversation"):
		return false
	return check(before == _snapshot(), "inspecting a unit does not mutate campaign state")


func _speak() -> bool:
	var actor := _actor(speaker_id)
	var target := _actor(knight_id)
	if not is_instance_valid(actor) or not is_instance_valid(target) or actor.has_acted:
		return false
	for cell in _reachable(actor):
		if (cell - target.cell).length_squared() != 1:
			continue
		if not await _native_move(actor, cell):
			return false
		await get_tree().process_frame
		await _photo("talk_menu")
		if not check(not _level().get_node("CanvasLayer/ContentUnitCard").visible, "action menu hides the unit card"):
			return false
		if not check(_command("对话"), "player chooses Talk beside the red knight"):
			return false
		if not await _wait_until(func(): return _bm().state == BattleManager.State.ACTION_MENU or _cursor_ready()):
			return false
		if not check(target.team == 0 and _level().recruited_ids.has(knight_id) and _level().event_status[talk_id] == "completed", "recruitment committed after the conversation"):
			return false
		_trace("%s talks to %s at %s" % [speaker_id, knight_id, cell])
		if _bm().state == BattleManager.State.ACTION_MENU:
			if not check("对话" not in _bm().commands._extra_actions, "no second recruitment") or not await _standby():
				return false
		return await _settle_phase()
	return false


func _approach(actor: Unit, target: Vector2i) -> bool:
	var bm := _bm()
	var path := Pathfinder.find_path(bm.tile_map, actor.cell, target, actor.move_table, bm.get_blocked_cells(actor))
	var legal := _reachable(actor)
	path.reverse()
	for cell in path:
		if cell in legal and cell != actor.cell:
			_trace("%s moves to %s" % [actor.unit_id, cell])
			return await _native_move(actor, cell) and await _standby()
	return await _move_closer(actor, target)


func _act(actor: Unit, objective: Dictionary) -> bool:
	# Fight the first wave, then cover the gate. A wounded guard can
	# spend an action on a real consumable instead of pursuing an enemy.
	if objective.victory == "survive" and hold_gate:
		if _bm().turn >= 4 or actor.hp * 2 <= actor.max_hp:
			return await _fall_back(actor)
	var seize: bool = objective.victory == "seize"
	var goal := Vector2i.ZERO
	if seize:
		goal = Vector2i(objective.cell[0], objective.cell[1])
		if goal in _reachable(actor):
			_trace("%s seizes %s" % [actor.unit_id, goal])
			if not await _native_move(actor, goal) or not _command("占领"):
				return false
			return await _wait_until(func(): return controller.state != "playing", 4200)
	var foes := _living(1)
	foes.sort_custom(func(a: Unit, b: Unit): return a.hp < b.hp)
	var choice := _attack_choice(actor, foes)
	if not choice.is_empty():
		_trace("%s attacks %s from %s" % [actor.unit_id, choice.enemy.unit_id, choice.cell])
		attacks += 1
		return await _attack(actor, choice.enemy, choice.cell)
	if objective.victory == "survive":
		return true
	if not seize:
		if foes.is_empty():
			return true
		foes.sort_custom(func(a: Unit, b: Unit): return actor.cell.distance_squared_to(a.cell) < actor.cell.distance_squared_to(b.cell))
		goal = foes[0].cell
	return await _approach(actor, goal)


func _chapter(index: int) -> bool:
	var level = _level()
	var bm := _bm()
	var objective: Dictionary = level.chapter_data.objectives
	_trace("%s: %s" % [level.chapter_id, objective])
	await _photo("map_%d" % index)
	if index == 2:
		if not check(objective.victory == "seize" and int(objective.cell[0]) == 13 and int(objective.cell[1]) == 5, "occupy the bell tower"):
			return false
		for event_id in level.event_records:
			var trigger: Dictionary = level.event_records[event_id].trigger
			if trigger.type == "talk":
				talk_id = event_id
				speaker_id = trigger.actor
				knight_id = trigger.target
				break
		if not check(speaker_id == "saida" and knight_id == "dorin" and _actor(knight_id) != null and _actor(knight_id).team == 1, "chapter two begins with an enemy knight"):
			return false
		if not await _inspect_knight(false):
			return false
		if recruit and not await _speak():
			return false
		if not await _save_and_resume():
			return false
		level = _level()
		bm = _bm()
		if not check(_level().story_event_flags.get("blue_thread", false) == recruit and _actor(knight_id) != null and _actor(knight_id).team == (0 if recruit else 1), "knight allegiance after Continue"):
			return false
		if not await _inspect_knight(recruit):
			return false
	elif index == 3:
		if not check(objective.victory == "survive" and int(objective.rounds) == 5, "gate defense uses complete rounds"):
			return false
		if not check((is_instance_valid(_actor(knight_id)) and _actor(knight_id).team == 0) == recruit and level.recruited_ids.has(knight_id) == recruit, "chapter three respects the recruitment decision"):
			return false
		var active := "count_blue" if recruit else "count_ash"
		var inactive := "count_ash" if recruit else "count_blue"
		if not check(level.event_status.get(active) == "completed" and level.event_status.get(inactive) == "skipped_conditions", "only the corresponding gate story plays"):
			return false
	var expected := "cleared" if index == 3 else "chapter_complete"
	var last_turn := 0
	for step in 20:
		if not await _settle_phase():
			return false
		if controller.state != "playing":
			break
		var turn := bm.turn
		_trace("%s T%d %s %s" % [level.chapter_id, turn, _describe(), level.event_status])
		if not check(turn > last_turn and _cursor_ready(), "native player turn %d" % turn):
			return false
		last_turn = turn
		if index == 3:
			if not check(bm.chapter_rules.progress.rounds_completed == turn - 1, "survive counter matches completed rounds"):
				return false
			if turn == 3:
				await _photo("defense_turn3")
				if not await _save_and_resume():
					return false
				level = _level()
				bm = _bm()
		if not (passive and index == 3):
			for actor in _living(0):
				if controller.state != "playing" or not _cursor_ready() or bm.turn != turn:
					break
				if actor.has_acted:
					continue
				if not await _act(actor, objective):
					return check(false,"native action for " + str(actor.unit_id))
		if not await _settle_phase():
			return false
		if controller.state == "playing" and _cursor_ready() and bm.turn == turn:
			if not await _end_turn():
				return false
	_trace("%s after T%d: %s events=%s" % [level.chapter_id, last_turn, controller.state, level.event_status])
	if index == 3 and passive:
		print("PASSIVE RESULT ", controller.state, " turn=",last_turn," remaining=",_describe())
		return check(controller.state == "defeat", "idle defense fails on reference seed")
	if not check(controller.state == expected, "chapter %d reached %s" % [index, expected]):
		return false
	if index == 3 and not check(last_turn == int(objective.rounds), "no premature survival victory"):
		return false
	if index == 3:
		for wave in ["east_flank", "west_flank", "east_fire", "west_fire", "east_last", "west_last", "one_left"]:
			if not check(level.event_status.get(wave) == "completed", "gate event " + wave):
				return false
	await _photo("complete_%d" % index)
	return true


func _exercise() -> bool:
	if not check(await _new_controller() and controller.chapter_ids == ["ash", "chain", "gate"], "native three-chapter title"):
		return false
	var ids: Array = controller.chapter_ids.duplicate()
	await _photo("title")
	if not check(_title_button("新游戏") and await _wait_until(func(): return _playing(ids[0]), 4200), "first chapter playable"):
		return false
	for i in 3:
		if i > 0 and not await _next_chapter(ids[i]):
			return false
		if not await _chapter(i + 1):
			return false
	if passive:
		return true
	if not check(attacks > 0 and controller.current_envelope.get("state") == "cleared", "natural combat and cleared save"):
		return false
	await _dispose_controller()
	return check(await _new_controller() and _title_button("继续") and await _wait_until(func(): return controller.state == "cleared"), "Continue restores completed campaign")


func _run() -> void:
	scenario = OS.get_environment("LOST_BELL_ROUTE")
	if scenario.is_empty():
		scenario = "recruit"
	if not check(scenario in ["recruit","skip","passive","passive_skip"], "recognized route"):
		get_tree().quit(2)
		return
	recruit = not scenario.ends_with("skip")
	passive = scenario.begins_with("passive")
	# With a mounted recruit, press the attack. With four defenders,
	# withdraw and heal. The override is for balance comparisons only.
	var tactic := OS.get_environment("LOST_BELL_TACTIC")
	if tactic not in ["", "auto", "charge", "withdraw"]:
		push_error("Unknown LOST_BELL_TACTIC")
		get_tree().quit(2)
		return
	hold_gate = not recruit if tactic in ["", "auto"] else tactic == "withdraw"
	var rng_seed := int(OS.get_environment("LOST_QA_SEED")) if OS.get_environment("LOST_QA_SEED").is_valid_int() else 20261229
	seed(rng_seed)
	deterministic_fixture = false
	Engine.time_scale = 6.0
	Global.map_battle_enabled = true
	var suffix := "%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	storage_root = "res://tests/.runtime_saves/frost_bell_" + suffix
	legacy_original_root = SaveManagerClass.storage_directory
	legacy_root = storage_root.path_join("legacy")
	DirAccess.make_dir_recursive_absolute(legacy_root)
	SaveManagerClass.storage_directory = legacy_root
	if DisplayServer.get_name() != "headless":
		shots = "res://tests/.runtime_saves/frost_bell_shots/" + suffix
		DirAccess.make_dir_recursive_absolute(shots)
	print("FROST BELL route=", scenario, " withdraw=", hold_gate, " seed=",rng_seed, " storage=",storage_root, " shots=",shots)
	var ok := await _exercise()
	if not ok:
		print("FAILED STATE ",controller.state if is_instance_valid(controller) else "absent"," BM=", _bm().state if _bm()!=null else -1)
	await _dispose_controller()
	var legacy_guard := storage_root.path_join(BOOK).path_join("legacy_disabled")
	check(DirAccess.get_files_at(legacy_root).is_empty() and (not DirAccess.dir_exists_absolute(legacy_guard) or DirAccess.get_files_at(legacy_guard).is_empty()),"no legacy files created")
	SaveManagerClass.storage_directory = legacy_original_root
	Engine.time_scale = 1.0
	print("FROST BELL ", "PASSED" if ok and failures == 0 else "FAILED", " checks=",checks, " failures=",failures," attacks=",attacks)
	get_tree().quit(0 if ok and failures == 0 else 1)


func _fall_back(actor: Unit) -> bool:
	var gate := Vector2i(8, 0)
	var cell := actor.cell
	for candidate in _reachable(actor):
		if candidate.distance_squared_to(gate) < cell.distance_squared_to(gate):
			cell = candidate
	if not await _native_move(actor, cell):
		return false
	_trace("%s falls back to %s" % [actor.unit_id, cell])
	if actor.hp == actor.max_hp:
		return await _standby()
	var bm := _bm()
	for i in actor.inventory.size():
		if actor.inventory[i].item_id != &"vulnerary":
			continue
		bm.commands._on_menu_confirmed(bm.commands._extra_actions.size())
		if bm.state != BattleManager.State.ITEM_MENU:
			return false
		for step in i:
			_press(bm, &"ui_down")
		_press(bm, &"yes")
		return await _wait_until(func(): return controller.state != "playing" or _cursor_ready() or bm.phase != 0)
	return await _standby()
