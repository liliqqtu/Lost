extends "res://tests/content/content_experiment_level.gd"

## P4 isolated preview, using production turn timing and safe closed opcodes.
## Only compiler output for the selected validated content pack is accepted here.
## No persistent saves, campaign flags, callbacks or arbitrary scripts.
var actors: Dictionary = {}
var hidden_actors: Dictionary = {}
var speaker_names: Dictionary = {}
var event_records: Dictionary = {}
var dialogue_records: Dictionary = {}
var item_templates: Dictionary = {}
var event_status: Dictionary = {}
var chapter_event_flags: Dictionary = {}
var story_event_flags: Dictionary = {}
var _event_ids_by_instance: Dictionary = {}
var _dispatching := false
var _id_pattern := RegEx.create_from_string("^[a-z][a-z0-9_]{0,63}(?![\\s\\S])")


func _valid_id(value: Variant) -> bool:
	return value is String and _id_pattern.search(value) != null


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
	return false


func _load_generated_data() -> bool:
	if not super._load_generated_data():
		return false
	var placement_ids := {}
	for placement in chapter_data["units"]:
		var ident: String = placement["id"]
		if not _valid_id(ident) or ident == "narrator" or placement_ids.has(ident):
			return false
		placement_ids[ident] = bool(placement.get("hidden", false))
		if placement_ids[ident]:
			# P3 omits hidden actors. Reuse its fixed scene path trust boundary.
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
	omitted_hidden_count = 0
	if not chapter_data.get("events") is Array:
		return false
	for ident in chapter_data["events"]:
		if not _valid_id(ident) or event_records.has(ident):
			return false
		var record: Variant = _read_record("events", ident)
		if not _exact(record, ["id", "once", "trigger", "conditions", "actions"]) or not record.once is bool or not record.once:
			return false
		if not _exact(record.trigger, ["type", "turn"]) or record.trigger.type != "turn_start":
			return false
		var turn: Variant = record.trigger.turn
		if not (turn is int or turn is float) or not is_finite(float(turn)) or float(turn) != floorf(float(turn)) or turn < 1 or turn > 9999:
			return false
		if not record.conditions is Array or record.conditions.size() > 16 or not record.actions is Array or record.actions.is_empty() or record.actions.size() > 32:
			return false
		for condition in record.conditions:
			if not _valid_condition(condition, placement_ids):
				return false
		for op in record.actions:
			if not _valid_action(op, placement_ids):
				return false
		event_records[ident] = record
		event_status[ident] = "unattempted"
	return true


func _setup_units() -> void:
	super._setup_units()
	for actor in battle_manager.units:
		actors[str(actor.unit_id)] = actor
		speaker_names[str(actor.unit_id)] = actor.unit_name
	for placement in chapter_data["units"]:
		if not placement.get("hidden", false):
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
		var evt := MapEvent.new()
		evt.trigger = MapEvent.Trigger.TURN_START
		evt.trigger_turn = int(event_records[ident].trigger.turn)
		evt.once = true
		events.append(evt)
		_event_ids_by_instance[evt.get_instance_id()] = ident
	battle_manager.set_map_events(events, _dispatch_event)


func _start_level_flow() -> void:
	if not automated_test:
		await battle_manager.open_dialogue("", ["数据事件实验：回合开始执行一次性事件。", "增援、对白、奖励、旗标已接入；不支持存档。"] as Array[String])
	if is_inside_tree() and not is_queued_for_deletion():
		await battle_manager.begin_battle()


func chapter_objectives() -> Array[String]:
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


func _can_receive(actor: Unit, registered: Array) -> bool:
	# Narrow P4: rewards belong to a living, non-carried blue unit only.
	return actor != null and actor.team == 0 and actor.carried_by == null and registered.has(actor)


func _preflight(actions: Array) -> String:
	# Simulated registration and inventory counts; never change actual state.
	var registered: Array = battle_manager.units.duplicate()
	var bag_sizes := {}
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
				if not _can_receive(actor, registered) or not item_templates.get(op.item_path) is Item:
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
			_:
				return "unsupported action"
	return ""


func _execute(op: Dictionary) -> bool:
	match op.type:
		"dialogue":
			var lines: Array = []
			for line in dialogue_records[op.dialogue]:
				# Native text box without portrait slots: prefix the display name.
				# Keep instance identity separate and stable even if the actor died.
				var text: String = line.text
				if line.speaker != "narrator":
					text = str(speaker_names[line.speaker]) + "　" + text
				lines.append({"speaker": "", "text": text})
			await battle_manager.play_dialogue(lines)
			return is_inside_tree() and not is_queued_for_deletion() and not battle_manager.battle_over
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
	return false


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
