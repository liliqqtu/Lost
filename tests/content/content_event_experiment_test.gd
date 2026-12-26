extends "res://tests/test_case.gd"

## All tests use the production turn-start coroutine, event guard, and Talk
## skip input; only fixture setup changes (occupied cell, inventory capacity).
const LEVEL_SCENE := preload("res://tests/content/content_event_experiment_level.tscn")
const EVENT_ID := "watch_reinforcement"
const FLAG := "watch_arrived"
const GIFT_PATH := "res://data/items/fe8/vulnerary.tres"
var failures := 0
var checks := 0


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("CONTENT EVENT EXPERIMENT: " + message)


func _wait_until(predicate: Callable, frames := 1800) -> bool:
	for index in frames:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false


func _start_fixture():
	var level = LEVEL_SCENE.instantiate()
	level.automated_test = true
	add_child(level)
	var bm: BattleManager = level.battle_manager
	if bm == null or not await _wait_until(func(): return bm.state == BattleManager.State.CURSOR):
		check(false, "fixture enters native player CURSOR")
		return null
	return level


func _dispose(level: Node) -> void:
	level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	# The headless audio backend can still own banner/BGM voices on abrupt
	# fixture teardown. Test cleanup only; leave gameplay audio unchanged.
	AudioManager.stop_bgm(0.0, true)
	AudioManager.stop_env(0.0)
	for node in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		var player := node as AudioStreamPlayer
		player.stop()
		player.stream = null
	await get_tree().create_timer(0.1, true, false, true).timeout


func _advance(level) -> bool:
	# Production phase entry increments T1->T2 and awaits the real banner and
	# fort recovery. Avoid enemy AI randomness in this focused event test.
	var bm: BattleManager = level.battle_manager
	bm.phases.start_player_phase()
	return await _wait_until(func(): return bm.turn == 2 and bm.phase == 0 and (bm.state == BattleManager.State.DIALOGUE or bm.state == BattleManager.State.CURSOR))


func _skip(bm: BattleManager) -> void:
	var input := InputEventAction.new()
	input.action = &"start"
	input.pressed = true
	bm.handle_input(input)


func _check_untouched(level, initial_bag: int, initial_convoy: int, expected_status: String) -> void:
	var bm: BattleManager = level.battle_manager
	var hidden: Unit = level.actors["guard_2"]
	var player: Unit = level.actors["lin_1"]
	check(bm.phase == 0 and bm.turn == 2 and bm.state == BattleManager.State.CURSOR and bm.cursor.is_processing(), "native phase returns player control after " + expected_status)
	check(level.event_status[EVENT_ID] == expected_status and bm.phases.map_events[0].done, "one-shot attempt records " + expected_status)
	check(not hidden.visible and not bm.units.has(hidden) and not level.chapter_event_flags.get(FLAG, false), "no reinforcement or flag changes on " + expected_status)
	check(player.inventory.size() == initial_bag and ConvoyStore.get_current_items() == initial_convoy, "no reward changes on " + expected_status)
	await bm.phases._run_map_events()
	check(level.event_status[EVENT_ID] == expected_status and not bm.units.has(hidden) and player.inventory.size() == initial_bag and ConvoyStore.get_current_items() == initial_convoy, "revisiting same turn cannot retry " + expected_status)


func _fill_bag(player: Unit) -> void:
	var template := load(GIFT_PATH) as Item
	while player.inventory.size() < Unit.BAG_LIMIT:
		if not player.add_item(template.duplicate() as Item):
			check(false, "fixture could not fill bag")
			return


func _normal() -> void:
	var level = await _start_fixture()
	if level == null:
		return
	var bm: BattleManager = level.battle_manager
	var lin: Unit = level.actors["lin_1"]
	var hidden: Unit = level.actors["guard_2"]
	var gift := load(GIFT_PATH) as Item
	var initial_bag := lin.inventory.size()
	check(bm.turn == 1 and bm.units.size() == 2 and not bm.units.has(hidden) and not hidden.visible and hidden.cell == Vector2i(4, 4), "T1 hidden reinforcement exists at authored cell but is invisible and unregistered")
	check(bm.phases.map_events.size() == 1 and not bm.phases.map_events[0].done and level.event_status[EVENT_ID] == "unattempted", "one generated event registered, not yet consumed on T1")
	check(level._conditions_pass([{"type": "unit_alive", "unit": "lin_1"}, {"type": "flag_equals", "scope": "chapter", "flag": FLAG, "value": false}]), "conditions evaluate live actor and missing chapter flag")
	check(not level._conditions_pass([{"type": "unit_alive", "unit": "guard_2"}]), "hidden unregistered actor is not alive-in-play for conditions")
	check(SaveManagerClass.storage_directory == level.ISOLATED_SAVE_DIR and not bm.save_requested.is_connected(level.system_ui.save_game) and not level.system_ui.map_menu.save_selected.is_connected(level.system_ui.save_game), "preview cannot invoke player save routes")
	check(await _advance(level), "native post-banner T2 event enters dialogue")
	check(bm.state == BattleManager.State.DIALOGUE and not bm.cursor.is_processing() and level.event_status[EVENT_ID] == "executing", "production dialogue blocks cursor and event remains in progress")
	check(not bm.units.has(hidden) and not hidden.visible and lin.inventory.size() == initial_bag and not level.chapter_event_flags.get(FLAG, false), "dialogue precedes reinforcement, gift and flag in source action order")
	if bm.state == BattleManager.State.DIALOGUE:
		_skip(bm)
	check(await _wait_until(func(): return bm.state == BattleManager.State.CURSOR), "real Start skip closes dialogue and resumes event coroutine")
	check(bm.turn == 2 and bm.cursor.is_processing() and level.event_status[EVENT_ID] == "completed" and bm.phases.map_events[0].done, "one-shot event completed and native cursor restored")
	check(hidden.visible and bm.units.count(hidden) == 1 and bm.get_unit_at(Vector2i(4, 4)) == hidden and bm.units.size() == 3, "native add_unit registers correct hidden actor exactly once at authored cell")
	check(lin.inventory.size() == initial_bag + 1 and ConvoyStore.get_current_items() == 0, "native Unit API adds reward only to player bag")
	if lin.inventory.size() == initial_bag + 1:
		var received: Item = lin.inventory.back()
		check(received != gift and received != lin.inventory[1] and received.item_id == gift.item_id, "reward duplicates native template as independent instance")
	check(level.chapter_event_flags.get(FLAG, false) and level._conditions_pass([{"type": "unit_alive", "unit": "guard_2"}, {"type": "flag_equals", "scope": "chapter", "flag": FLAG, "value": true}]), "flag set and reinforcement now resolves as live registered unit")
	check(not level.story_flags.has(FLAG) and not level.story_event_flags.has(FLAG), "chapter flag isolated from legacy and story flag scope")
	await bm.phases._run_map_events()
	check(bm.units.count(hidden) == 1 and lin.inventory.size() == initial_bag + 1 and ConvoyStore.get_current_items() == 0, "same-turn native event recheck cannot duplicate spawn or reward")
	await _dispose(level)


func _blocked_spawn() -> void:
	var level = await _start_fixture()
	if level == null:
		return
	var lin: Unit = level.actors["lin_1"]
	var hidden: Unit = level.actors["guard_2"]
	# Test-only relocation, not a gameplay or authored content change.
	lin.cell = hidden.cell
	lin.position = Vector2(lin.cell) * Global.TILE_SIZE
	var initial_bag := lin.inventory.size()
	check(await _advance(level), "occupied spawn reaches native T2")
	await _check_untouched(level, initial_bag, 0, "blocked")
	await _dispose(level)


func _convoy_fallback() -> void:
	var level = await _start_fixture()
	if level == null:
		return
	var bm: BattleManager = level.battle_manager
	var player: Unit = level.actors["lin_1"]
	_fill_bag(player)
	check(player.inventory.size() == Unit.BAG_LIMIT and ConvoyStore.get_current_items() == 0, "full-bag fixture starts with free convoy")
	check(await _advance(level) and bm.state == BattleManager.State.DIALOGUE, "full bag still allows event when convoy has room")
	if bm.state == BattleManager.State.DIALOGUE:
		_skip(bm)
	check(await _wait_until(func(): return bm.state == BattleManager.State.CURSOR), "convoy-fallback event returns control")
	check(player.inventory.size() == Unit.BAG_LIMIT and ConvoyStore.get_current_items() == 1 and level.event_status[EVENT_ID] == "completed", "full bag routes reward to native convoy exactly once")
	if ConvoyStore.items.size() == 1:
		check(ConvoyStore.items[0].item_id == &"vulnerary" and ConvoyStore.items[0] != load(GIFT_PATH), "convoy reward is independent correct item")
	await bm.phases._run_map_events()
	check(ConvoyStore.get_current_items() == 1, "repeat cannot double-send convoy reward")
	await _dispose(level)


func _full_capacity() -> void:
	var level = await _start_fixture()
	if level == null:
		return
	var lin: Unit = level.actors["lin_1"]
	var template := load(GIFT_PATH) as Item
	_fill_bag(lin)
	for i in ConvoyStore.MAX_ITEMS:
		ConvoyStore.add(template.duplicate() as Item)
	check(ConvoyStore.get_current_items() == ConvoyStore.MAX_ITEMS, "full-capacity fixture has full bag and convoy")
	check(await _advance(level), "full capacity reaches native T2")
	await _check_untouched(level, Unit.BAG_LIMIT, ConvoyStore.MAX_ITEMS, "blocked")
	await _dispose(level)


func _invalid_recipient() -> void:
	var level = await _start_fixture()
	if level == null:
		return
	# Mutate this fixture's in-memory compiled record only. P1 permits any
	# chapter instance reference; P4 must reject non-player recipients here.
	for op in level.event_records[EVENT_ID].actions:
		if op.type == "give_item":
			op.unit = "guard_1"
	var lin: Unit = level.actors["lin_1"]
	var enemy: Unit = level.actors["guard_1"]
	var enemy_bag := enemy.inventory.size()
	var initial_bag := lin.inventory.size()
	check(await _advance(level), "enemy reward fixture reaches native T2")
	await _check_untouched(level, initial_bag, 0, "blocked")
	check(enemy.inventory.size() == enemy_bag, "enemy cannot receive a player reward or access player convoy")
	await _dispose(level)


func _false_condition() -> void:
	var level = await _start_fixture()
	if level == null:
		return
	var lin: Unit = level.actors["lin_1"]
	# Modify isolated fixture only to exercise a false condition through the
	# actual turn runner, not execute a parallel callback implementation.
	level.event_records[EVENT_ID].conditions = [{"type": "flag_equals", "scope": "story", "flag": "required", "value": true}]
	var initial_bag := lin.inventory.size()
	check(await _advance(level), "false condition reaches native T2")
	await _check_untouched(level, initial_bag, 0, "skipped_conditions")
	await _dispose(level)


func _run() -> void:
	Engine.time_scale = 6.0
	await _normal()
	await _blocked_spawn()
	await _convoy_fallback()
	await _full_capacity()
	await _invalid_recipient()
	await _false_condition()
	ConvoyStore.reset_state()
	print("CONTENT EVENT EXPERIMENT CHECKS: ", checks)
	if failures == 0:
		print("CONTENT EVENT EXPERIMENT ALL PASSED")
	else:
		print("CONTENT EVENT EXPERIMENT FAILED: ", failures)
	quit(0 if failures == 0 else 1)
