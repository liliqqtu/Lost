extends "res://scripts/content/content_level_base.gd"

## Validated content event runner. Shared by isolated preview and campaign.
## Uses native player-turn and talk interaction boundaries; content only selects
## closed opcodes. Save adapter owns persistence, never event definitions.
var actors: Dictionary = {}
var hidden_actors: Dictionary = {}
var speaker_names: Dictionary = {}
var event_records: Dictionary = {}
var dialogue_records: Dictionary = {}
var item_templates: Dictionary = {}
var event_status: Dictionary = {}
var chapter_event_flags: Dictionary = {}
var story_event_flags: Dictionary = {}
var recruited_ids: Array[String] = []
const EVENT_SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const TERMINAL_STATUSES := ["unattempted", "skipped_conditions", "blocked", "completed", "failed"]
var _event_ids_by_instance: Dictionary = {}
var _dispatching := false


func _valid_id(value: Variant) -> bool:
	return _valid_preview_id(value)


func _exact(value: Variant, keys: Array) -> bool:
	return value is Dictionary and value.size() == keys.size() and value.has_all(keys)


func _read_record(folder: String, ident: String) -> Variant:
	# Folder argument is an internal constant; author input cannot select it.
	if not _valid_preview_id(ident):
		return null
	var path: String = _verified_generated_path(folder + "/" + ident + ".json")
	if path.is_empty():
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 1024 * 1024:
		return null
	var value: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not value is Dictionary or value.get("id") != ident:
		return null
	return value


func _safe_item_path(value: Variant) -> bool:
	if not value is String:
		return false
	var path: String = value
	return path.begins_with("res://data/items/") and path.ends_with(".tres") \
		and path.simplify_path() == path and not "\\" in path and not ".." in path


func _load_dialogue(ident: String, placement_ids: Dictionary) -> bool:
	if dialogue_records.has(ident):
		return true
	var item: Variant = _read_record("dialogues", ident)
	if not _exact(item, ["id", "lines"]) or not item.lines is Array or item.lines.is_empty() or item.lines.size() > 128:
		return false
	for line in item.lines:
		if not _exact(line, ["speaker", "text"]) or not _valid_id(line.speaker) \
				or not line.text is String or line.text.strip_edges().is_empty() or line.text.length() > 1000:
			return false
		if line.speaker != "narrator" and not placement_ids.has(line.speaker):
			return false
	dialogue_records[ident] = item.lines
	return true


func _valid_flag(op: Dictionary) -> bool:
	return op.scope in ["chapter", "story"] and _valid_id(op.flag) and op.value is bool


func _valid_condition(op: Variant, placement_ids: Dictionary) -> bool:
	if not op is Dictionary:
		return false
	match op.get("type"):
		"unit_alive":
			return _exact(op, ["type", "unit"]) and _valid_id(op.unit) and placement_ids.has(op.unit)
		"flag_equals":
			return _exact(op, ["type", "scope", "flag", "value"]) and _valid_flag(op)
	return false


func _valid_action(op: Variant, placement_ids: Dictionary) -> bool:
	if not op is Dictionary:
		return false
	match op.get("type"):
		"dialogue":
			return _exact(op, ["type", "dialogue"]) and _valid_id(op.dialogue) and _load_dialogue(op.dialogue, placement_ids)
		"reinforce":
			return _exact(op, ["type", "unit"]) and _valid_id(op.unit) and bool(placement_ids.get(op.unit, false))
		"give_item":
			if not _exact(op, ["type", "item_path", "unit"]) or not _valid_id(op.unit) or not placement_ids.has(op.unit) or not _safe_item_path(op.item_path):
				return false
			if not item_templates.has(op.item_path):
				if not ResourceLoader.exists(op.item_path):
					return false
				var template := load(op.item_path) as Item
				if template == null:
					return false
				item_templates[op.item_path] = template
			return true
		"set_flag":
			return _exact(op, ["type", "scope", "flag", "value"]) and _valid_flag(op)
		"recruit":
			return _exact(op, ["type", "unit"]) and _valid_id(op.unit) and placement_ids.has(op.unit) and not bool(placement_ids[op.unit])
	return false


func _placement_team(ident: String) -> int:
	for placement in chapter_data["units"]:
		if placement.id == ident:
			return int(placement.team)
	return -1


func _valid_trigger(trigger: Variant, placement_ids: Dictionary) -> bool:
	if not trigger is Dictionary:
		return false
	match trigger.get("type"):
		"turn_start":
			return _exact(trigger, ["type", "turn"]) and _whole_number(trigger.turn, 1, 9999)
		"talk":
			if not _exact(trigger, ["type", "actor", "target"]) or not _valid_id(trigger.actor) or not _valid_id(trigger.target):
				return false
			return placement_ids.has(trigger.actor) and placement_ids.has(trigger.target) \
				and not bool(placement_ids[trigger.actor]) and not bool(placement_ids[trigger.target]) \
				and _placement_team(trigger.actor) == 0 and _placement_team(trigger.target) in [1, 2]
	return false


func _valid_talk_actions(record: Dictionary) -> bool:
	# Native do_talk awaits all dialogue first, then calls a synchronous callback.
	# Do not expose a sequence that violates that ordering.
	var dialogue_count := 0
	var recruit_count := 0
	var state_started := false
	for op in record.actions:
		if op.type == "dialogue":
			if state_started:
				return false
			dialogue_count += 1
		else:
			state_started = true
			if op.type == "recruit":
				if op.unit != record.trigger.target:
					return false
				recruit_count += 1
	return dialogue_count > 0 and recruit_count == 1


func _load_generated_data() -> bool:
	if not super._load_generated_data():
		return false
	var placement_ids := {}
	for placement in chapter_data["units"]:
		var ident: String = placement["id"]
		if not _valid_id(ident) or ident == "narrator" or placement_ids.has(ident):
			return false
		placement_ids[ident] = bool(placement.get("hidden", false))
		# Base may omit hidden or recruitment-gated actors. Validate their
		# compiled template path and preserve their authored display names.
		if not _character_scenes.has(ident):
			var scene_path: String = str(placement.get("scene_path", ""))
			var prefix := generated_dir + "characters/"
			if not scene_path.begins_with(prefix) or not scene_path.ends_with(".tscn") or scene_path.simplify_path() != scene_path or "/" in scene_path.trim_prefix(prefix) or "\\" in scene_path:
				return false
			var verified: String = _verified_generated_path("characters/" + scene_path.trim_prefix(prefix))
			if verified.is_empty() or verified != scene_path:
				return false
			var packed := load(verified) as PackedScene
			if packed == null or not packed.can_instantiate():
				return false
			var probe := packed.instantiate()
			var is_unit := probe is Unit
			probe.free()
			if not is_unit:
				return false
			_character_scenes[ident] = packed
		var packed: PackedScene = _character_scenes[ident]
		var name_probe := packed.instantiate() as Unit
		if name_probe == null:
			return false
		speaker_names[ident] = name_probe.unit_name
		name_probe.free()
	omitted_hidden_count = 0
	if not chapter_data.get("events") is Array:
		return false
	for ident in chapter_data["events"]:
		if not _valid_id(ident) or event_records.has(ident):
			return false
		var record: Variant = _read_record("events", ident)
		if not _exact(record, ["id", "once", "trigger", "conditions", "actions"]) or not record.once is bool or not record.once:
			return false
		if not _valid_trigger(record.trigger, placement_ids):
			return false
		if not record.conditions is Array or record.conditions.size() > 16 or not record.actions is Array or record.actions.is_empty() or record.actions.size() > 32:
			return false
		for condition in record.conditions:
			if not _valid_condition(condition, placement_ids):
				return false
		for op in record.actions:
			if not _valid_action(op, placement_ids):
				return false
			if op.type == "recruit" and _placement_team(op.unit) == 0:
				return false
		if record.trigger.type == "talk" and not _valid_talk_actions(record):
			return false
		event_records[ident] = record
		event_status[ident] = "unattempted"
	for key in ["opening_dialogue", "ending_dialogue"]:
		if chapter_data.has(key) and (not _valid_id(chapter_data[key]) or not _load_dialogue(chapter_data[key], placement_ids)):
			return false
	return true


func _setup_units() -> void:
	if campaign_mode:
		recruited_ids.assign(campaign_recruited_ids)
	super._setup_units()
	for actor in battle_manager.units:
		actors[str(actor.unit_id)] = actor
		speaker_names[str(actor.unit_id)] = actor.unit_name
	for placement in chapter_data["units"]:
		if not placement.get("hidden", false) or not _include_placement(placement):
			continue
		var ident: String = placement["id"]
		var packed: PackedScene = _character_scenes[ident]
		var actor := packed.instantiate() as Unit
		actor.name = ident
		actor.unit_id = StringName(ident)
		actor.team = int(placement["team"])
		actor.cell = Vector2i(int(placement["cell"][0]), int(placement["cell"][1]))
		actor.position = Vector2(actor.cell) * Global.TILE_SIZE
		actor.hide()
		var parent := units_node.get_node("Enemy") if actor.team == 1 else units_node
		parent.add_child(actor)
		actors[ident] = actor
		hidden_actors[ident] = actor
		speaker_names[ident] = actor.unit_name


func _setup_map_events() -> void:
	var events: Array[MapEvent] = []
	for ident in chapter_data["events"]:
		if event_records[ident].trigger.type != "turn_start":
			continue
		var evt := MapEvent.new()
		evt.trigger = MapEvent.Trigger.TURN_START
		evt.trigger_turn = int(event_records[ident].trigger.turn)
		evt.once = true
		events.append(evt)
		_event_ids_by_instance[evt.get_instance_id()] = ident
	battle_manager.set_map_events(events, _dispatch_event, true)


func _start_level_flow() -> void:
	if campaign_mode:
		await super._start_level_flow()
		return
	if not automated_test:
		await battle_manager.open_dialogue("", ["数据事件实验：回合开始执行一次性事件。", "增援、对白、奖励、旗标已接入；不支持存档。"] as Array[String])
	if not automated_test and is_inside_tree() and not is_queued_for_deletion():
		await play_chapter_dialogue(get_opening_dialogue())
	if is_inside_tree() and not is_queued_for_deletion():
		await battle_manager.begin_battle()


func chapter_objectives() -> Array[String]:
	if campaign_mode:
		return super.chapter_objectives()
	return ["消灭在场红军；蓝军全灭则败北。", "实验关卡：按内容包执行回合事件；不支持存档。"]


func _live_actor(ident: String) -> Unit:
	var actor: Variant = actors.get(ident)
	if is_instance_valid(actor) and actor is Unit and not actor.is_queued_for_deletion() and actor.hp > 0:
		return actor as Unit
	return null


func _flags(scope: String) -> Dictionary:
	return story_event_flags if scope == "story" else chapter_event_flags


func _conditions_pass(conditions: Array) -> bool:
	for op in conditions:
		match op.type:
			"unit_alive":
				var actor := _live_actor(op.unit)
				if actor == null or not battle_manager.units.has(actor):
					return false
			"flag_equals":
				if _flags(op.scope).get(op.flag, false) != op.value:
					return false
			_:
				return false
	return true


func _can_reinforce(actor: Unit, ident: String, registered: Array) -> bool:
	return actor != null and hidden_actors.get(ident) == actor and not actor.visible \
		and not registered.has(actor) and Pathfinder.get_terrain_cost(tile_map, actor.cell, actor.move_table) >= 0 \
		and Pathfinder.can_stop_at(actor, actor.cell, registered)


func _can_receive(actor: Unit, registered: Array, simulated_teams: Dictionary = {}) -> bool:
	# Rewards belong to a living, non-carried blue unit only, including a
	# character whose recruitment was earlier in this preflight sequence.
	return actor != null and simulated_teams.get(str(actor.unit_id), actor.team) == 0 and actor.carried_by == null and registered.has(actor)


func _can_recruit(actor: Unit, ident: String, registered: Array, simulated_teams: Dictionary = {}, planned_recruits: Array = []) -> bool:
	return actor != null and actor.visible and actor.carried_by == null and not hidden_actors.has(ident) \
		and registered.has(actor) and simulated_teams.get(ident, actor.team) in [1, 2] \
		and not recruited_ids.has(ident) and not planned_recruits.has(ident)


func _preflight(actions: Array) -> String:
	# Simulated registration and inventory counts; never change actual state.
	var registered: Array = battle_manager.units.duplicate()
	var bag_sizes := {}
	var simulated_teams := {}
	var planned_recruits: Array = []
	var convoy_count := ConvoyStore.get_current_items()
	for op in actions:
		match op.type:
			"dialogue":
				if not dialogue_records.has(op.dialogue):
					return "missing dialogue"
			"reinforce":
				var actor := _live_actor(op.unit)
				if not _can_reinforce(actor, op.unit, registered):
					return "unsafe reinforcement: " + op.unit
				registered.append(actor)
			"give_item":
				var actor := _live_actor(op.unit)
				if not _can_receive(actor, registered, simulated_teams) or not item_templates.get(op.item_path) is Item:
					return "invalid reward recipient/item: " + op.unit
				var count: int = bag_sizes.get(op.unit, actor.inventory.size())
				if count < Unit.BAG_LIMIT:
					bag_sizes[op.unit] = count + 1
				elif convoy_count < ConvoyStore.MAX_ITEMS:
					convoy_count += 1
				else:
					return "bag and convoy full: " + op.unit
			"set_flag":
				if not _valid_flag(op):
					return "invalid flag"
			"recruit":
				var actor := _live_actor(op.unit)
				if not _can_recruit(actor, op.unit, registered, simulated_teams, planned_recruits):
					return "invalid recruitment: " + op.unit
				simulated_teams[op.unit] = 0
				planned_recruits.append(op.unit)
			_:
				return "unsupported action"
	return ""


func _dialogue_lines(ident: String) -> Array:
	var lines: Array = []
	for line in dialogue_records.get(ident, []):
		# Native text box without portrait slots: prefix the authored display
		# name; identity is not a display-name match or node lookup.
		var text: String = line.text
		if line.speaker != "narrator":
			text = str(speaker_names.get(line.speaker, line.speaker)) + "　" + text
		lines.append({"speaker": "", "text": text})
	return lines


func get_opening_dialogue() -> Dictionary:
	var ident: String = chapter_data.get("opening_dialogue", "")
	return {"lines": _dialogue_lines(ident), "portraits": {}} if not ident.is_empty() else {}


func get_ending_dialogue() -> Dictionary:
	var ident: String = chapter_data.get("ending_dialogue", "")
	return {"lines": _dialogue_lines(ident), "portraits": {}} if not ident.is_empty() else {}


func _execute(op: Dictionary) -> bool:
	if op.type == "dialogue":
		var lines := _dialogue_lines(op.dialogue)
		if lines.is_empty():
			return false
		await battle_manager.play_dialogue(lines)
		return is_inside_tree() and not is_queued_for_deletion() and not battle_manager.battle_over
	return _execute_state_action(op)


func _execute_state_action(op: Dictionary) -> bool:
	# Synchronous operations, shared by turn-start and native talk completion.
	match op.type:
		"reinforce":
			var actor := _live_actor(op.unit)
			if not _can_reinforce(actor, op.unit, battle_manager.units):
				return false
			actor.show()
			battle_manager.add_unit(actor)
			return true
		"give_item":
			var actor := _live_actor(op.unit)
			var template: Item = item_templates.get(op.item_path) as Item
			if not _can_receive(actor, battle_manager.units) or template == null:
				return false
			var reward := template.duplicate() as Item
			if reward == null:
				return false
			return actor.add_item(reward) or ConvoyStore.add(reward)
		"set_flag":
			_flags(op.scope)[op.flag] = op.value
			return true
		"recruit":
			var actor := _live_actor(op.unit)
			if not _can_recruit(actor, op.unit, battle_manager.units):
				return false
			# Same native operation as BattleMapInteraction.do_talk: the existing
			# Unit joins the blue team, retaining its identity and inventory.
			actor.team = 0
			recruited_ids.append(op.unit)
			return true
	return false


func _talk_participants_valid(record: Dictionary, actor: Unit, target: Unit) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(target) or actor == target:
		return false
	if record.trigger.type != "talk" or record.trigger.actor != str(actor.unit_id) or record.trigger.target != str(target.unit_id):
		return false
	return _live_actor(str(actor.unit_id)) == actor and _live_actor(str(target.unit_id)) == target \
		and battle_manager.units.has(actor) and battle_manager.units.has(target) \
		and actor.team == 0 and actor.carried_by == null and actor.visible \
		and _can_recruit(target, str(target.unit_id), battle_manager.units)


func _talk_pair_valid(record: Dictionary, actor: Unit, target: Unit) -> bool:
	return _talk_participants_valid(record, actor, target) \
		and absi(actor.cell.x - target.cell.x) + absi(actor.cell.y - target.cell.y) == 1


func get_talk_dialogue(actor: Unit, target: Unit) -> Dictionary:
	# Native menu queries call providers repeatedly. Do not execute any event,
	# write a flag, mark done, transfer an item or mutate selection here.
	if _dispatching or battle_manager.battle_over or battle_manager.phase != 0:
		return {}
	for ident in chapter_data["events"]:
		if event_status.get(ident) != "unattempted":
			continue
		var record: Dictionary = event_records[ident]
		if not _talk_pair_valid(record, actor, target) or not _conditions_pass(record.conditions) or not _preflight(record.actions).is_empty():
			continue
		var lines: Array = []
		for op in record.actions:
			if op.type == "dialogue":
				lines.append_array(_dialogue_lines(op.dialogue))
			else:
				break
		if lines.is_empty():
			continue
		return {"lines": lines, "portraits": {}, "unlisted": true,
			"callback": _commit_talk.bind(ident, str(actor.unit_id), str(target.unit_id))}
	return {}


func _commit_talk(ident: String, actor_id: String, target_id: String) -> void:
	# Called once by production do_talk after its awaited dialogue. Never run
	# asynchronous effects here; the native action-spent/Canto logic follows.
	if _dispatching or battle_manager.battle_over or battle_manager.phase != 0 or event_status.get(ident) != "unattempted":
		return
	var record: Dictionary = event_records[ident]
	var actor := _live_actor(actor_id)
	var target := _live_actor(target_id)
	if not _talk_pair_valid(record, actor, target) or not _conditions_pass(record.conditions) or not _preflight(record.actions).is_empty():
		event_status[ident] = "blocked"
		return
	_dispatching = true
	event_status[ident] = "executing"
	for op in record.actions:
		if op.type == "dialogue":
			continue # already played by the native awaited dialogue bundle
		if not _execute_state_action(op):
			event_status[ident] = "failed"
			_dispatching = false
			push_error("Content talk event failed after preflight; never automatically replay: " + ident)
			return
	event_status[ident] = "completed"
	_dispatching = false


func _dispatch_event(evt: MapEvent) -> void:
	var ident: String = _event_ids_by_instance.get(evt.get_instance_id(), "")
	if _dispatching or ident.is_empty() or event_status.get(ident) != "unattempted" or battle_manager.battle_over:
		return
	# Production BattlePhases already marks done before calling. The status
	# below distinguishes attempted/skipped/blocked/completed; all are one-shot.
	if battle_manager.phase != 0 or battle_manager.turn != evt.trigger_turn or battle_manager.state != BattleManager.State.EVENT:
		return
	_dispatching = true
	var record: Dictionary = event_records[ident]
	if not _conditions_pass(record.conditions):
		event_status[ident] = "skipped_conditions"
		_dispatching = false
		return
	var blocker := _preflight(record.actions)
	if not blocker.is_empty():
		event_status[ident] = "blocked"
		print("CONTENT EVENT BLOCKED: ", ident, ": ", blocker)
		_dispatching = false
		return
	event_status[ident] = "executing"
	for op in record.actions:
		if not await _execute(op):
			event_status[ident] = "failed"
			_dispatching = false
			push_error("Content event failed after preflight; never automatically replay: " + ident)
			return
	event_status[ident] = "completed"
	_dispatching = false


func capture_event_state() -> Dictionary:
	# An executing event/dialogue is not a persistent boundary. Save adapter
	# checks the native CURSOR/ACTION_MENU state as a second condition.
	if _dispatching or "executing" in event_status.values() or battle_manager == null:
		return {}
	var safe_player_state := battle_manager.phase == 0 and battle_manager.state in [BattleManager.State.CURSOR, BattleManager.State.ACTION_MENU]
	# The campaign adapter captures a victorious terminal checkpoint only
	# after native settlement and ending dialogue. A survive victory can
	# retain ENEMY_TURN as its previous state, so permit that terminal case.
	var safe_victory := battle_manager.battle_over and result == 1 and battle_manager.state not in [BattleManager.State.DIALOGUE, BattleManager.State.BATTLE_ANIM]
	if not safe_player_state and not safe_victory:
		return {}
	return {"event_status": event_status.duplicate(true),
		"chapter_flags": chapter_event_flags.duplicate(true),
		"story_flags": story_event_flags.duplicate(true),
		"recruited_ids": recruited_ids.duplicate()}


func _valid_saved_flags(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if not _valid_id(key) or not value[key] is bool:
			return false
	return true


func _rebuild_actor_registry() -> bool:
	# Native CampaignSnapshot restores units by stable IDs and may replace
	# nodes, so previous actor object references are not valid after restore.
	var expected := {}
	for placement in chapter_data["units"]:
		expected[placement.id] = placement
	var rebuilt := {}
	var rebuilt_hidden := {}
	for unit in EVENT_SNAPSHOT.all_units(self):
		var ident := str(unit.unit_id)
		if not expected.has(ident) or rebuilt.has(ident):
			return false
		rebuilt[ident] = unit
		if expected[ident].get("hidden", false):
			rebuilt_hidden[ident] = unit
	for unit in battle_manager.units:
		if not is_instance_valid(unit) or rebuilt.get(str(unit.unit_id)) != unit:
			return false
	actors = rebuilt
	hidden_actors = rebuilt_hidden
	# speaker_names is the authored display-name catalog built from compiled
	# templates, not a borrowed name from a mutable or deleted Unit node.
	return true


func restore_event_state(state: Dictionary) -> bool:
	if _dispatching or not _exact(state, ["event_status", "chapter_flags", "story_flags", "recruited_ids"]):
		return false
	var statuses: Variant = state.event_status
	if not statuses is Dictionary or statuses.size() != event_records.size() or not _valid_saved_flags(state.chapter_flags) or not _valid_saved_flags(state.story_flags):
		return false
	for ident in statuses:
		if not event_records.has(ident) or not statuses[ident] is String or not statuses[ident] in TERMINAL_STATUSES:
			return false
	if not state.recruited_ids is Array:
		return false
	var unique := {}
	for ident in state.recruited_ids:
		if not _valid_id(ident) or unique.has(ident):
			return false
		unique[ident] = true
	# Validate the native event list before changing the stable state.
	var seen_turn := {}
	for evt in battle_manager.phases.map_events:
		var ident: String = _event_ids_by_instance.get(evt.get_instance_id(), "")
		if ident.is_empty() or not statuses.has(ident) or seen_turn.has(ident) or event_records[ident].trigger.type != "turn_start":
			return false
		seen_turn[ident] = true
	for ident in event_records:
		if event_records[ident].trigger.type == "turn_start" and not seen_turn.has(ident):
			return false
	if not _rebuild_actor_registry():
		return false
	event_status = statuses.duplicate(true)
	chapter_event_flags = state.chapter_flags.duplicate(true)
	story_event_flags = state.story_flags.duplicate(true)
	recruited_ids.assign(state.recruited_ids)
	# Restore native once markers by stable ID, independent of the order of
	# MapEvent resources or the legacy positional array in the snapshot.
	for evt in battle_manager.phases.map_events:
		var ident: String = _event_ids_by_instance[evt.get_instance_id()]
		evt.done = event_status[ident] != "unattempted"
	return true
