extends "res://tests/test_case.gd"

## Independent P6 EventLevel tests. The earlier compiled P4 pack is a stable
## fixture; talk/future-event records are inserted ONLY in fixture memory to
## exercise the new native runtime boundary before full campaign integration.
const SCENE := preload("res://tests/content/content_event_experiment_level.tscn")
const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const CONTENT_RULES := preload("res://scripts/content/content_chapter_rules.gd")
const EVENT := "watch_reinforcement"
const GIFT := "res://data/items/fe8/vulnerary.tres"
var checks := 0
var failures := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("CONTENT EVENT RUNTIME: " + label)


func _until(predicate: Callable, frames := 1800) -> bool:
	for i in frames:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false


func _fixture():
	var level = SCENE.instantiate()
	level.automated_test = true
	add_child(level)
	var bm: BattleManager = level.battle_manager
	if bm == null or not await _until(func(): return bm.state == BattleManager.State.CURSOR):
		check(false, "fixture reaches native CURSOR")
		return null
	return level


func _press(bm: BattleManager, action: StringName) -> void:
	var input := InputEventAction.new()
	input.action = action
	input.pressed = true
	bm.handle_input(input)


func _dispose(level: Node) -> void:
	level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	AudioManager.stop_bgm(0.0, true)
	AudioManager.stop_env(0.0)
	for node in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		var player := node as AudioStreamPlayer
		player.stop()
		player.stream = null
	await get_tree().create_timer(0.1, true, false, true).timeout


func _talk() -> void:
	var level = await _fixture()
	if level == null:
		return
	var bm: BattleManager = level.battle_manager
	var lin: Unit = level.actors["lin_1"]
	var guard: Unit = level.actors["guard_1"]
	var recruit_event := {"id": "recruit_guard", "once": true,
		"trigger": {"type": "talk", "actor": "lin_1", "target": "guard_1"},
		"conditions": [{"type": "unit_alive", "unit": "lin_1"}],
		"actions": [{"type": "dialogue", "dialogue": "watch_warning"},
			{"type": "recruit", "unit": "guard_1"},
			{"type": "give_item", "unit": "guard_1", "item_path": GIFT},
			{"type": "set_flag", "scope": "story", "flag": "guard_joined", "value": true}]}
	level.event_records["recruit_guard"] = recruit_event
	level.event_status["recruit_guard"] = "unattempted"
	level.chapter_data.events.append("recruit_guard")
	check(level._valid_trigger(recruit_event.trigger, {"lin_1": false, "guard_1": false, "guard_2": true}) and level._valid_talk_actions(recruit_event), "closed talk action shape accepted")
	var bad := recruit_event.duplicate(true)
	bad.actions.append({"type": "dialogue", "dialogue": "watch_warning"})
	check(not level._valid_talk_actions(bad), "talk cannot intermix later asynchronous dialogue with synchronous state actions")
	check(level.get_talk_dialogue(lin, guard).is_empty(), "nonadjacent player/target do not offer recruit talk")
	check(level.get_talk_dialogue(guard, lin).is_empty(), "talk actor/target direction and team checked")

	var bag_before := guard.inventory.size()
	bm.cursor.set_cell(lin.cell)
	_press(bm, &"yes")
	check(bm.state == BattleManager.State.UNIT_SELECTED and bm.selected_unit == lin, "native cursor selects player")
	bm.cursor.set_cell(Vector2i(3, 2))
	_press(bm, &"yes")
	if not await _until(func(): return bm.state == BattleManager.State.ACTION_MENU):
		check(false, "native adjacent movement opens action menu")
		await _dispose(level)
		return
	check(lin.cell == Vector2i(3, 2) and "对话" in bm.commands._extra_actions, "native action menu offers declared adjacent talk")
	for i in 3:
		check(not level.get_talk_dialogue(lin, guard).is_empty(), "repeated pure talk query %d" % (i + 1))
	check(guard.team == 1 and guard.inventory.size() == bag_before and level.recruited_ids.is_empty() and level.story_event_flags.is_empty() and level.event_status.recruit_guard == "unattempted", "repeated menu queries did not recruit, reward, set flags or consume event")
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.find("对话"))
	check(await _until(func(): return bm.state == BattleManager.State.DIALOGUE), "native do_talk opens the dialogue bundle")
	check(guard.team == 1 and guard.inventory.size() == bag_before and level.recruited_ids.is_empty() and not bm.cursor.is_processing(), "recruit, gift and state commit wait for native dialogue completion")
	check(level.capture_event_state().is_empty(), "cannot capture event state during native dialogue")
	if bm.state == BattleManager.State.DIALOGUE:
		_press(bm, &"start")
	check(await _until(func(): return bm.state == BattleManager.State.ACTION_MENU), "native Start skip resumes native do_talk and action menu")
	check(guard.team == 0 and bm.units.count(guard) == 1 and str(guard.unit_id) == "guard_1", "recruit changes native Unit team once, preserves ID and registration")
	check(guard.inventory.size() == bag_before + 1 and guard.inventory.back().item_id == &"vulnerary" and level.story_event_flags.get("guard_joined", false), "ordered recruit then reward to newly blue unit then story flag")
	check(level.recruited_ids == ["guard_1"] and level.event_status.recruit_guard == "completed" and bm.is_action_spent(), "stable recruited ID, completed status and native irreversible action marker")
	check(level.get_talk_dialogue(lin, guard).is_empty() and not "对话" in bm.commands._extra_actions, "completed recruitment cannot be offered again")
	var saved: Dictionary = level.capture_event_state()
	check(saved.event_status.recruit_guard == "completed" and saved.recruited_ids == ["guard_1"] and saved.story_flags.guard_joined, "stable event state captures recruit and story flag")
	var before := saved.duplicate(true)
	var malformed := saved.duplicate(true)
	malformed.event_status.recruit_guard = "executing"
	check(not level.restore_event_state(malformed) and level.capture_event_state() == before, "unsafe executing status rejected before state mutation")
	check(level.restore_event_state(saved) and guard.inventory.size() == bag_before + 1 and level.recruited_ids == ["guard_1"], "stable talk restore does not replay any event actions")
	await _dispose(level)


func _stable_turn_restore() -> void:
	var level = await _fixture()
	if level == null:
		return
	var bm: BattleManager = level.battle_manager
	bm.phases.start_player_phase()
	check(await _until(func(): return bm.state == BattleManager.State.DIALOGUE), "native T2 first event dialogue before save round trip")
	if bm.state == BattleManager.State.DIALOGUE:
		_press(bm, &"start")
	check(await _until(func(): return bm.state == BattleManager.State.CURSOR), "first event completed before save snapshot")
	var first: MapEvent = bm.phases.map_events[0]
	var future := MapEvent.new()
	future.trigger_turn = 3
	future.once = true
	level.event_records["future_event"] = {"id": "future_event", "once": true, "trigger": {"type": "turn_start", "turn": 3}, "conditions": [], "actions": [{"type": "set_flag", "scope": "chapter", "flag": "future_done", "value": true}]}
	level.event_status["future_event"] = "unattempted"
	level.chapter_data.events.append("future_event")
	level._event_ids_by_instance[future.get_instance_id()] = "future_event"
	bm.phases.map_events.append(future)
	var saved := SNAPSHOT.capture(level)
	var state: Dictionary = level.capture_event_state()
	check(first.done and not future.done and state.event_status[EVENT] == "completed", "snapshot includes one completed and one unattempted stable event")
	var hidden: Unit = level.actors.guard_2
	var old_instance := hidden.get_instance_id()
	# Simulate the real restore path replacing a missing scene actor.
	bm.units.erase(hidden)
	hidden.get_parent().remove_child(hidden)
	hidden.free()
	bm.phases.map_events.reverse()
	check(SNAPSHOT.restore(level, saved), "native CampaignSnapshot restores original units from their scenes")
	check(future.done and not first.done, "legacy positional marker restore demonstrates mismatch after event order change")
	check(level.restore_event_state(state), "stable event state restores after native snapshot")
	check(first.done and not future.done, "MapEvent.done matched by stable event ID, not current array position")
	var restored: Unit = level.actors.get("guard_2")
	check(restored != null and restored.get_instance_id() != old_instance and level.hidden_actors.get("guard_2") == restored and bm.units.has(restored), "actor and hidden registries rebuilt from replaced native Unit")
	check(restored != null and restored.visible and restored.cell == Vector2i(4, 4) and level.chapter_event_flags.get("watch_arrived", false), "restored reinforcement position and chapter flag retained")
	var player: Unit = level.actors.lin_1
	var count := player.inventory.size()
	await bm.phases._run_map_events()
	check(player.inventory.size() == count and bm.units.count(restored) == 1, "restored same-turn completed event cannot duplicate rewards/units")
	bm.phases.start_player_phase()
	check(await _until(func(): return bm.turn == 3 and bm.state == BattleManager.State.CURSOR), "future native turn event runs after restore")
	check(future.done and level.chapter_event_flags.get("future_done", false) and level.event_status.future_event == "completed", "unattempted event retains independent stable state and triggers once")
	# A survive victory may settle in ENEMY_TURN rather than CURSOR. Test only
	# the checkpoint interface here; real campaign objective tests are separate.
	bm.battle_over = true
	level.result = 1
	bm.phase = 1
	bm.state = BattleManager.State.ENEMY_TURN
	check(not level.capture_event_state().is_empty(), "settled survive-style terminal victory can capture event progress")
	bm.state = BattleManager.State.DIALOGUE
	check(level.capture_event_state().is_empty(), "terminal ending dialogue cannot be captured until closed")
	await _dispose(level)


# P6.1 regression: use the existing compiled preview fixture, attach the real
# authored chapter objective adapter and replace only its in-memory events
# during the opening phase banner. The native begin_battle and later
# start_player_phase entry points dispatch the events without manual calls.
func _turn_start_rout(with_reinforcement: bool, event_turn := 1) -> void:
	var level = SCENE.instantiate()
	level.automated_test = true
	add_child(level)
	var bm: BattleManager = level.battle_manager
	var suffix := "T%d %s" % [event_turn, "later reinforcement" if with_reinforcement else "last enemy recruit"]
	check(bm != null and bm.state == BattleManager.State.EVENT and bm.turn == 1, suffix + ": native opening phase awaits event batch")
	if bm == null:
		await _dispose(level)
		return
	bm.chapter_rules = CONTENT_RULES.new(level, level.chapter_data.objectives)
	var guard: Unit = level.actors.guard_1
	var hidden: Unit = level.actors.guard_2
	check(bm.chapter_rules.outcome() == 0 and bm.units.has(guard) and not bm.units.has(hidden), suffix + ": exactly one active red unit before event")
	var recruit := {"id": "first_recruit", "once": true,
		"trigger": {"type": "turn_start", "turn": event_turn}, "conditions": [],
		"actions": [{"type": "recruit", "unit": "guard_1"}, {"type": "dialogue", "dialogue": "watch_warning"}]}
	var followup := {"id": "later_event", "once": true,
		"trigger": {"type": "turn_start", "turn": event_turn}, "conditions": [],
		"actions": [{"type": "set_flag", "scope": "chapter", "flag": "batch_finished", "value": true}]}
	if with_reinforcement:
		followup.actions.append({"type": "reinforce", "unit": "guard_2"})
	level.event_records = {"first_recruit": recruit, "later_event": followup}
	level.event_status = {"first_recruit": "unattempted", "later_event": "unattempted"}
	level.chapter_data.events = ["first_recruit", "later_event"]
	level._setup_map_events()
	var published: Array[int] = []
	bm.victory_achieved.connect(func(): published.append(bm.turn))
	if event_turn > 1:
		check(await _until(func(): return bm.state == BattleManager.State.CURSOR), suffix + ": first turn hands control to player")
		bm.phases.start_player_phase()
	check(await _until(func(): return bm.state == BattleManager.State.DIALOGUE), suffix + ": awaited dialogue after recruiting last red")
	check(bm.chapter_rules.outcome() == 1 and not bm.battle_over and not bm.cursor.is_processing() and published.is_empty(), suffix + ": no settlement or control handover during event dialogue")
	check(level.event_status.first_recruit == "executing" and level.event_status.later_event == "unattempted" and not level.chapter_event_flags.has("batch_finished"), suffix + ": subsequent event not executed before dialogue finishes")
	if bm.state == BattleManager.State.DIALOGUE:
		_press(bm, &"start")
	check(await _until(func(): return level.event_status.later_event == "completed" and (bm.battle_over or bm.state == BattleManager.State.CURSOR)), suffix + ": native batch completes in order")
	check(guard.team == 0 and level.recruited_ids == ["guard_1"] and level.event_status.first_recruit == "completed" and level.chapter_event_flags.get("batch_finished", false), suffix + ": recruitment and later flag committed")
	if with_reinforcement:
		check(bm.units.has(hidden) and hidden.visible and bm.chapter_rules.outcome() == 0, suffix + ": reinforcement restored a red unit before objective settlement")
		check(not bm.battle_over and published.is_empty() and bm.state == BattleManager.State.CURSOR and bm.cursor.is_processing(), suffix + ": reinforcement prevents premature victory and returns player control")
	else:
		check(bm.chapter_rules.outcome() == 1 and bm.battle_over and level.result == 1 and published == [event_turn], suffix + ": native victory emitted once immediately after batch")
		check(bm.state != BattleManager.State.CURSOR and not bm.cursor.is_processing(), suffix + ": no player control after event-batch victory")
		check(not level.capture_event_state().is_empty(), suffix + ": terminal event state can be captured for chapter progression")
		bm.check_battle_end()
		check(published == [event_turn], suffix + ": repeated objective check does not publish victory again")
	await _dispose(level)


func _run() -> void:
	Engine.time_scale = 6.0
	await _talk()
	await _stable_turn_restore()
	await _turn_start_rout(false)
	await _turn_start_rout(true)
	await _turn_start_rout(false, 2)
	print("CONTENT EVENT RUNTIME CHECKS: ", checks)
	print("CONTENT EVENT RUNTIME ALL PASSED" if failures == 0 else "CONTENT EVENT RUNTIME FAILED: %d" % failures)
	quit(0 if failures == 0 else 1)
