class_name ContentCampaignSnapshot
extends RefCounted

## Stable-ID content save adapter. Uses native snapshots for battle mechanics,
## never legacy chapter routing, legacy slot paths or positional event state.
const NATIVE := preload("res://scripts/campaign_snapshot.gd")
const CODEC := preload("res://scripts/save_codec.gd")
const STORE := preload("res://scripts/content/content_campaign_store.gd")
const BATTLE_FIELDS := ["units", "turn_count", "cursor", "selection", "tactical",
	"interactables", "wall_health", "boss_quotes", "weather", "chapter_progress"]
const INHERITED_FIELDS := ["lv", "exp", "max_hp", "str", "mag", "skl", "spd", "def_h", "res", "luk",
	"con", "move", "rank_sword", "rank_lance", "rank_axe", "rank_bow", "rank_anima", "rank_dark",
	"rank_light", "rank_staff", "weapon_xp"]


static func can_save(level: Node) -> bool:
	if not is_instance_valid(level) or not is_instance_valid(level.get("battle_manager")):
		return false
	var bm: BattleManager = level.battle_manager
	if bm.phase != 0 or bm.battle_over or bm.state not in [BattleManager.State.CURSOR, BattleManager.State.ACTION_MENU]:
		return false
	if "_dispatching" in level and level._dispatching:
		return false
	if "event_status" in level and "executing" in level.event_status.values():
		return false
	return true


static func _identity(context: Dictionary) -> bool:
	return STORE.valid_id(context.get("pack_id")) and STORE.valid_id(context.get("chapter_id")) \
		and STORE.valid_hash(context.get("campaign_identity")) and context.get("schema_version", 1) == 1


static func _base(context: Dictionary, state: String) -> Dictionary:
	return {
		"schema_version": 1,
		"pack_id": context.pack_id,
		"campaign_identity": context.campaign_identity,
		"chapter_id": context.chapter_id,
		"state": state,
		"event_status": {},
		"chapter_flags": {},
		"story_flags": {},
		"roster": {},
		"fallen": [],
		"recruited": [],
		"convoy": [],
		"gold": SaveManagerClass.STARTING_GOLD,
		"support": {"points": {}, "levels": {}, "deployed": {}, "story_flags": {}},
		"difficulty": SaveManagerClass.DIFFICULTY_NORMAL,
		"play_time_seconds": 0,
		"native_snapshot": {},
	}


static func _valid(envelope: Dictionary) -> bool:
	if not _identity(envelope):
		return false
	var store := STORE.new(str(envelope.get("pack_id", "")), str(envelope.get("campaign_identity", "")), [envelope.get("chapter_id", "")])
	return store.validate_envelope(envelope).is_empty()


static func new_game(context: Dictionary) -> Dictionary:
	if not _identity(context):
		return {}
	var data := _base(context, "chapter_start")
	data.difficulty = SaveManagerClass.normalize_difficulty(context.get("difficulty", SaveManagerClass.DIFFICULTY_NORMAL))
	return data


static func _event_state(level: Node) -> Dictionary:
	if level.has_method("capture_event_state"):
		return level.capture_event_state()
	return {
		"event_status": level.event_status.duplicate(true) if "event_status" in level else {},
		"chapter_flags": level.chapter_event_flags.duplicate(true) if "chapter_event_flags" in level else {},
		"story_flags": level.story_event_flags.duplicate(true) if "story_event_flags" in level else {},
		"recruited_ids": [],
	}


static func _collect(level: Node, context: Dictionary, require_safe: bool) -> Dictionary:
	if not _identity(context) or require_safe and not can_save(level) or not is_instance_valid(level.get("battle_manager")):
		return {}
	if "chapter_id" in level and level.chapter_id != context.chapter_id:
		return {}
	var native: Dictionary = NATIVE.capture(level)
	var data := _base(context, "battle")
	var events := _event_state(level)
	if events.is_empty():
		return {}
	data.event_status = events.get("event_status", {})
	data.chapter_flags = events.get("chapter_flags", {})
	data.story_flags = events.get("story_flags", {})
	data.recruited = events.get("recruited_ids", context.get("recruited", [])).duplicate()
	data.fallen = native.fallen
	data.convoy = native.convoy
	data.gold = native.gold
	data.support = native.support
	data.difficulty = native.difficulty
	data.play_time_seconds = native.play_time_seconds
	# Keep previous members not deployed this chapter; merge living or casual
	# withdrawn blue units by campaign placement ID, never by display name.
	var roster: Dictionary = context.get("roster", {}).duplicate(true)
	for ident in data.fallen:
		roster.erase(ident)
	for record in native.units:
		if record.fields.team == 0 and (record.registered or record.casual_withdrawn) and not record.id in data.fallen:
			roster[record.id] = record.duplicate(true)
	data.roster = roster
	# Event.done must not be copied by array offset. Rebuilt from stable IDs.
	for key in BATTLE_FIELDS:
		if native.has(key):
			data.native_snapshot[key] = native[key]
	return data


static func capture(level: Node, context: Dictionary) -> Dictionary:
	var data := _collect(level, context, true)
	return data if not data.is_empty() and _valid(data) else {}


static func next_chapter(level: Node, context: Dictionary, next_chapter_id: String) -> Dictionary:
	if next_chapter_id != "" and not STORE.valid_id(next_chapter_id):
		return {}
	if not is_instance_valid(level.get("battle_manager")) or not level.battle_manager.battle_over or ("result" in level and level.result != 1):
		return {}
	# Used by terminal victory flow (battle_over is expected here), not by
	# mid-action save. Runtime owns deciding the next compiled chapter ID.
	var data := _collect(level, context, false)
	if data.is_empty():
		return {}
	data.state = "cleared" if next_chapter_id.is_empty() else "chapter_start"
	if next_chapter_id != "":
		data.chapter_id = next_chapter_id
	data.native_snapshot = {}
	data.event_status = {}
	data.chapter_flags = {}
	data.support.deployed = {}
	return data if _valid(data) else {}


static func _scene_bindings(level: Node) -> Dictionary:
	var bindings := {}
	for unit in NATIVE.all_units(level):
		var ident := str(unit.unit_id)
		if not STORE.valid_id(ident) or bindings.has(ident):
			return {}
		bindings[ident] = unit
	return bindings


static func _static_fields_match(record: Dictionary, unit: Unit) -> bool:
	# Do not let a save change scene/script/identity/resource bindings. The
	# current compiler-owned template defines them. Native growth and item
	# changes are the dynamic portion; this version does not promote classes.
	var trusted: Dictionary = CODEC.unit_state(unit)
	if record.scene != trusted.scene or record.map_frames != trusted.map_frames:
		return false
	for key in ["unit_id", "unit_name", "class_data", "battle_frames", "personal_skills"]:
		if record.fields[key] != trusted.fields[key]:
			return false
	return true


static func _resource_exists(value: Variant) -> bool:
	# Store checks each tag's strict kind/path allowlist; existence before
	# decoding ensures stale references fail before mutating live units.
	if value is Array:
		for v in value:
			if not _resource_exists(v):
				return false
	elif value is Dictionary:
		if value.has("_resource"):
			return ResourceLoader.exists(value._resource)
		for v in value.values():
			if not _resource_exists(v):
				return false
	return true


static func _cell_on_map(level: Node, value: Dictionary, allow_off_map := false) -> bool:
	if not CODEC.is_encoded_cell(value):
		return false
	var cell: Vector2i = CODEC.decode(value)
	return (allow_off_map and cell == Unit.OFF_MAP_CELL) or level.tile_map.get_cell_tile_data(cell) != null


static func _preflight_battle(level: Node, data: Dictionary, bindings: Dictionary) -> bool:
	var snap: Dictionary = data.native_snapshot
	var occupied := {}
	var carried_ids := {}
	for record in snap.units:
		if record.carried != "":
			carried_ids[record.carried] = true
	for record in snap.units:
		var unit: Unit = bindings.get(record.id)
		if unit == null or not _static_fields_match(record, unit) or not _resource_exists(record):
			return false
		if record.fields.team != unit.team and (record.fields.team != 0 or not record.id in data.recruited or unit.team == 0):
			return false
		if not _cell_on_map(level, record.cell, record.id in carried_ids or record.casual_withdrawn):
			return false
		var cell: Vector2i = CODEC.decode(record.cell)
		if record.registered and record.fields.hp > 0 and not record.id in carried_ids:
			if occupied.has(cell):
				return false
			occupied[cell] = true
		if record.registered and not record.id in carried_ids and not record.casual_withdrawn and not record.visible:
			return false
	if not _cell_on_map(level, snap.cursor):
		return false
	if snap.selection.unit != "" and not _cell_on_map(level, snap.selection.pre_move):
		return false
	for path in snap.interactables:
		if not level.get_node_or_null(NodePath(path)) is Interactable:
			return false
	# Require exact event membership; order never enters the save.
	var events := _event_state(level)
	if data.event_status.size() != events.get("event_status", {}).size() or not data.event_status.has_all(events.get("event_status", {}).keys()):
		return false
	return true


static func _preflight_party(data: Dictionary, bindings: Dictionary) -> bool:
	for ident in data.roster:
		var record: Dictionary = data.roster[ident]
		if not _resource_exists(record):
			return false
		if bindings.has(ident) and not _static_fields_match(record, bindings[ident]):
			return false
	return _resource_exists(data.convoy)


static func _activate_globals(data: Dictionary) -> void:
	# Reuse existing game state setup without any of its slot I/O or scene routing.
	SaveManager.activate_game_data({
		"difficulty": data.difficulty, "gold": data.gold, "fallen": data.fallen,
		"convoy": data.convoy, "support": data.support, "play_time_seconds": data.play_time_seconds,
	})
	SaveManager.pending_restore = {}


static func _apply_party(level: Node, data: Dictionary, bindings: Dictionary) -> void:
	for ident in bindings:
		var unit: Unit = bindings[ident]
		if ident in data.fallen:
			level.battle_manager.units.erase(unit)
			unit.get_parent().remove_child(unit)
			unit.queue_free()
			continue
		if unit.team != 0 or not data.roster.has(ident):
			continue
		var previous: Dictionary = data.roster[ident]
		var trusted: Dictionary = CODEC.unit_state(unit)
		for key in INHERITED_FIELDS:
			trusted.fields[key] = previous.fields[key]
		trusted.fields.hp = trusted.fields.max_hp
		trusted.fields.has_acted = false
		trusted.fields.status = 0
		trusted.fields.ai_alerted = false
		trusted.fields.canto_remaining = 0
		trusted.fields.relentless_advance_triggered_this_turn = false
		trusted.inventory = previous.inventory
		trusted.equipped = previous.equipped
		CODEC.apply_unit(unit, trusted)
		unit.reset_turn_state()
		unit.update_hp_bar()
	# activate_game_data restored support before applying the roster. Mark
	# the current compiled deployments (including newly recruited members).
	for unit in level.battle_manager.units:
		if unit.team == 0:
			SupportStore.mark_deployed(unit.unit_name)


static func _restore_events(level: Node, data: Dictionary) -> bool:
	var status: Dictionary = data.event_status if data.state == "battle" else _event_state(level).get("event_status", {})
	var event_state := {
		"event_status": status.duplicate(true), "chapter_flags": data.chapter_flags.duplicate(true),
		"story_flags": data.story_flags.duplicate(true), "recruited_ids": data.recruited.duplicate(),
	}
	if level.has_method("restore_event_state"):
		return level.restore_event_state(event_state)
	# Small adapter for fixture tests / current preview level.
	if "event_status" in level:
		level.event_status = event_state.event_status
		level.chapter_event_flags = event_state.chapter_flags
		level.story_event_flags = event_state.story_flags
		for evt in level.battle_manager.phases.map_events:
			var ident: String = level._event_ids_by_instance.get(evt.get_instance_id(), "")
			evt.done = level.event_status.get(ident, "unattempted") != "unattempted"
		if "actors" in level:
			level.actors = _scene_bindings(level)
			level.hidden_actors = {}
			for ident in level.actors:
				var actor: Unit = level.actors[ident]
				if not level.battle_manager.units.has(actor) and not actor.visible:
					level.hidden_actors[ident] = actor
	return true


## Restore only after the selected compiled Level has assembled its trusted
## units and MapEvent objects, and BEFORE beginning the opening/turn coroutine.
## A successful return means data applied (either battle or chapter_start).
static func restore(level: Node, envelope: Dictionary) -> bool:
	if not _valid(envelope) or envelope.state == "cleared" or not is_instance_valid(level.get("battle_manager")):
		return false
	if "pack_id" in level and level.pack_id != envelope.pack_id or "chapter_id" in level and level.chapter_id != envelope.chapter_id or "campaign_identity" in level and level.campaign_identity != envelope.campaign_identity:
		return false
	var bindings := _scene_bindings(level)
	if bindings.is_empty() or not _preflight_party(envelope, bindings):
		return false
	if envelope.state == "battle" and not _preflight_battle(level, envelope, bindings):
		return false
	_activate_globals(envelope)
	if envelope.state == "battle":
		var native: Dictionary = envelope.native_snapshot.duplicate(true)
		native.save_kind = "battle"
		native.events = [] # always stable-ID state through the event hook below
		native.story_flags = {}
		if not NATIVE.restore(level, native):
			return false
	else:
		_apply_party(level, envelope, bindings)
	return _restore_events(level, envelope)
