class_name ContentCampaignStore
extends RefCounted

## Independent content campaign persistence. No calls to legacy slot APIs.
## Saves are local trusted-state checkpoints, not arbitrary content packages.
const ROOT := "user://lost_content"
const TEST_ROOT := "res://tests/.runtime_saves/"
const MAX_SLOTS := 10
const MAX_BYTES := 8 * 1024 * 1024
const SAVE_VERSION := 1
const CODEC := preload("res://scripts/save_codec.gd")
const EVENT_STATUSES := ["unattempted", "skipped_conditions", "blocked", "completed", "failed"]
const ENVELOPE_KEYS := ["schema_version", "pack_id", "campaign_identity", "chapter_id", "state",
	"event_status", "chapter_flags", "story_flags", "roster", "fallen", "recruited",
	"convoy", "gold", "support", "difficulty", "play_time_seconds", "native_snapshot"]
const UNIT_RECORD_KEYS := ["id", "fields", "inventory", "equipped", "map_frames", "scene",
	"cell", "visible", "registered", "prep_benched", "casual_withdrawn", "carried",
	"clear_insight_halved", "hold_string_ready", "hold_string_cell", "hold_pass_cell"]
const STRING_UNIT_FIELDS := ["unit_id", "unit_name", "info", "talk"]
const BOOL_UNIT_FIELDS := ["is_boss", "has_convoy", "drop_last_item", "has_acted", "ai_alerted", "relentless_advance_triggered_this_turn"]
const RESOURCE_UNIT_FIELDS := ["class_data", "battle_frames"]
const MAP_UNIT_FIELDS := ["weapon_xp", "move_table"]

var pack_id: String
var campaign_identity: String
var chapter_ids: Array
var storage_root: String
var last_error := ""
var recovered_backup := false

func _init(p_pack_id: String = "", p_identity: String = "", p_chapters: Array = [], p_storage_root: String = ROOT) -> void:
	pack_id = p_pack_id
	campaign_identity = p_identity
	chapter_ids = p_chapters.duplicate()
	storage_root = p_storage_root

static func valid_id(value: Variant) -> bool:
	if not value is String or RegEx.create_from_string("^[a-z][a-z0-9_]{0,63}(?![\\s\\S])").search(value) == null:
		return false
	if value in ["con", "prn", "aux", "nul"]:
		return false
	return not (value.length() == 4 and (value.begins_with("com") or value.begins_with("lpt")) and value.right(1) in ["1","2","3","4","5","6","7","8","9"])

static func valid_hash(value: Variant) -> bool:
	return value is String and RegEx.create_from_string("^[0-9a-f]{64}(?![\\s\\S])").search(value) != null

static func whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floorf(float(value)) and value >= low and value <= high

static func exact(value: Variant, keys: Array) -> bool:
	return value is Dictionary and value.size() == keys.size() and value.has_all(keys)

static func id_list(value: Variant) -> bool:
	if not value is Array or value.size() > 2048:
		return false
	var seen := {}
	for ident in value:
		if not valid_id(ident) or seen.has(ident):
			return false
		seen[ident] = true
	return true

static func bool_flags(value: Variant) -> bool:
	if not value is Dictionary or value.size() > 2048:
		return false
	for ident in value:
		if not valid_id(ident) or not value[ident] is bool:
			return false
	return true

static func _safe_path(path: Variant) -> bool:
	if not path is String or path.length() > 512 or not path.begins_with("res://") or path.simplify_path() != path or "\\" in path:
		return false
	for part in path.trim_prefix("res://").split("/"):
		if part in ["", ".", ".."] or part.ends_with(".") or part.ends_with(" ") or ":" in part:
			return false
	return true

static func _generated_path(path: String, pack: String, folder: String, ext: String) -> bool:
	var roots := ["res://content_runtime/", "res://tests/.runtime_saves/content_build/"]
	for root in roots:
		var prefix: String = root + pack + "/" + folder + "/"
		if path.begins_with(prefix) and path.ends_with(ext):
			var file: String = path.trim_prefix(prefix)
			if not "/" in file and valid_id(file.trim_suffix(ext)):
				return true
	return false

static func _resource(value: Variant, pack: String, kind: String) -> bool:
	if not exact(value, ["_resource"]) or not _safe_path(value._resource):
		return false
	var p: String = value._resource
	match kind:
		"class": return _generated_path(p, pack, "classes", ".tres")
		"skill": return _generated_path(p, pack, "skills", ".tres") or p.begins_with("res://data/skills/") and p.ends_with(".tres")
		"icon": return p.begins_with("res://assets/graphics/") and p.ends_with(".png")
		"map": return p.begins_with("res://data/map_sprite_frames/") and p.ends_with(".tres")
		"battle": return p.begins_with("res://data/battle_animation_tres/") and p.ends_with(".tres")
	return false

static func _plain(value: Variant, depth := 0) -> bool:
	# This is NOT a SaveCodec tagged object: reject all reserved keys.
	if depth > 16:
		return false
	if value is Dictionary:
		if value.size() > 2048:
			return false
		for key in value:
			if not key is String or key.begins_with("_resource") or key.begins_with("_item") or key.begins_with("_cell") or not _plain(value[key], depth + 1):
				return false
		return true
	if value is Array:
		if value.size() > 2048:
			return false
		for child in value:
			if not _plain(child, depth + 1):
				return false
		return true
	return value == null or value is bool or value is String and value.length() <= 8192 or (value is int or value is float) and is_finite(float(value))

static func _int_map(value: Variant, min_value: int, max_value: int) -> bool:
	if not value is Dictionary or value.size() > 2048:
		return false
	for key in value:
		if not key is String or not whole(value[key], min_value, max_value):
			return false
	return true

static func _skill_list(value: Variant, pack: String) -> bool:
	if not value is Array or value.size() > 128:
		return false
	for skill in value:
		if not _resource(skill, pack, "skill"):
			return false
	return true

static func _item(value: Variant, pack: String) -> bool:
	if not exact(value, ["_item", "fields"]) or not value.fields is Dictionary:
		return false
	var reference: Item
	match value._item:
		"item": reference = Item.new()
		"weapon": reference = Weapon.new()
		"consumable": reference = Consumable.new()
		"key": reference = Key.new()
		_: return false
	var defaults: Dictionary = CODEC.encode(reference).fields
	if not exact(value.fields, defaults.keys()):
		return false
	for key in defaults:
		var actual: Variant = value.fields[key]
		var sample: Variant = defaults[key]
		if key == "icon":
			if actual != null and not _resource(actual, pack, "icon"):
				return false
		elif key == "skills":
			if not _skill_list(actual, pack):
				return false
		elif sample is String:
			if not actual is String or actual.length() > 8192:
				return false
		elif sample is bool:
			if not actual is bool:
				return false
		elif sample is int:
			if not whole(actual, -100000, 100000):
				return false
		elif not _plain(actual):
			return false
	if value._item == "weapon":
		var f: Dictionary = value.fields
		if not whole(f.weapon_type, 0, 7) or not whole(f.required_rank, -1, 5) or not whole(f.min_range, 1, 32) or not whole(f.max_range, int(f.min_range), 32) or not _int_map(f.stat_modifiers, -1000, 1000):
			return false
	if value._item in ["weapon", "consumable"]:
		if not whole(value.fields.max_durability, 1, 100000) or not whole(value.fields.durability, 0, int(value.fields.max_durability)):
			return false
	return true

static func item_list(value: Variant, pack: String, capacity: int) -> bool:
	if not value is Array or value.size() > capacity:
		return false
	for item in value:
		if not _item(item, pack):
			return false
	return true

static func unit_record(record: Variant, pack: String) -> bool:
	if not record is Dictionary or not record.has_all(UNIT_RECORD_KEYS) or not valid_id(record.id) or not exact(record.fields, CODEC.UNIT_FIELDS):
		return false
	for key in record:
		if not key in UNIT_RECORD_KEYS and key != "prep_start_cell":
			return false
	if not _safe_path(record.scene) or not _generated_path(record.scene, pack, "characters", ".tscn"):
		return false
	for key in ["cell", "hold_string_cell", "hold_pass_cell"]:
		if not CODEC.is_encoded_cell(record[key]):
			return false
	if record.has("prep_start_cell") and not CODEC.is_encoded_cell(record.prep_start_cell):
		return false
	for key in ["visible", "registered", "prep_benched", "casual_withdrawn", "clear_insight_halved", "hold_string_ready"]:
		if not record[key] is bool:
			return false
	if record.prep_benched or record.carried != "" and not valid_id(record.carried):
		return false
	if not item_list(record.inventory, pack, Unit.BAG_LIMIT) or not whole(record.equipped, -1, record.inventory.size() - 1):
		return false
	if record.equipped >= 0 and record.inventory[int(record.equipped)]._item != "weapon":
		return false
	if record.map_frames != null and not _resource(record.map_frames, pack, "map"):
		return false
	var f: Dictionary = record.fields
	if f.unit_id != record.id or not whole(f.team, 0, 2) or not whole(f.lv, 1, 20) or not whole(f.exp, 0, 99) or not whole(f.hp, 0, 999) or not whole(f.max_hp, 1, 999) or f.hp > f.max_hp:
		return false
	for key in f:
		var v: Variant = f[key]
		if key in STRING_UNIT_FIELDS:
			if not v is String or v.length() > 8192:
				return false
		elif key in BOOL_UNIT_FIELDS:
			if not v is bool:
				return false
		elif key == "class_data":
			if not _resource(v, pack, "class"):
				return false
		elif key == "battle_frames":
			if v != null and not _resource(v, pack, "battle"):
				return false
		elif key == "personal_skills":
			if not _skill_list(v, pack):
				return false
		elif key in MAP_UNIT_FIELDS:
			if not _int_map(v, -1, 100000):
				return false
		elif key.begins_with("rank_"):
			if not whole(v, -1, 5):
				return false
		elif not whole(v, 0, 100000):
			return false
	if not whole(f.ai_mode, 0, 2):
		return false
	return true

static func _support(value: Variant) -> bool:
	if not exact(value, ["points", "levels", "deployed", "story_flags"]):
		return false
	if not _int_map(value.points, 0, 100000) or not _int_map(value.levels, 0, 3) or not value.deployed is Dictionary or not value.story_flags is Dictionary:
		return false
	for key in value.deployed:
		if not key is String or not value.deployed[key] is bool:
			return false
	return _plain(value.story_flags)

static func _native(data: Variant, pack: String) -> bool:
	if not data is Dictionary or not data.has_all(["units", "turn_count", "cursor", "selection", "tactical", "interactables", "wall_health", "boss_quotes"]):
		return false
	if not data.units is Array or data.units.size() > 2048 or not whole(data.turn_count, 1, 9999) or not CODEC.is_encoded_cell(data.cursor):
		return false
	var ids := {}
	for record in data.units:
		if not unit_record(record, pack) or ids.has(record.id):
			return false
		ids[record.id] = record
	var carried_ids := {}
	for record in data.units:
		var carried: String = record.carried
		if carried != "":
			if not ids.has(carried) or carried == record.id or carried_ids.has(carried) or ids[carried].carried != "":
				return false
			carried_ids[carried] = true
	var selection: Variant = data.selection
	if not exact(selection, ["unit", "pre_move", "spent"]) or not selection.unit is String or not selection.spent is bool or not CODEC.is_encoded_cell(selection.pre_move):
		return false
	if selection.unit != "" and (not ids.has(selection.unit) or ids[selection.unit].fields.team != 0 or not ids[selection.unit].registered):
		return false
	var tactical: Variant = data.tactical
	if not exact(tactical, ["last", "used", "guards"]) or not tactical.last is String or tactical.last != "" and not ids.has(tactical.last) or not id_list(tactical.used) or not tactical.guards is Array or tactical.guards.size() > 2048:
		return false
	for ident in tactical.used:
		if not ids.has(ident):
			return false
	for guard in tactical.guards:
		if not exact(guard, ["guard", "ward", "anchor"]) or not ids.has(guard.guard) or not ids.has(guard.ward) or not CODEC.is_encoded_cell(guard.anchor):
			return false
	if not data.interactables is Dictionary or not _int_map(data.wall_health, 0, 100000) or not data.boss_quotes is Dictionary or not _plain(data.interactables) or not _plain(data.boss_quotes):
		return false
	for name in data.boss_quotes:
		if not data.boss_quotes[name] is bool:
			return false
	for path in data.interactables:
		if path.begins_with("/") or ".." in path or ":" in path or not data.interactables[path] is bool:
			return false
	if data.has("weather") and not _plain(data.weather):
		return false
	if data.has("chapter_progress"):
		if not exact(data.chapter_progress, ["rounds_completed", "seized"]) or not whole(data.chapter_progress.rounds_completed, 0, 9999) or not data.chapter_progress.seized is bool:
			return false
	for key in data:
		if not key in ["units", "turn_count", "cursor", "selection", "tactical", "interactables", "wall_health", "boss_quotes", "weather", "chapter_progress"]:
			return false
	return true

func validate_envelope(data: Variant) -> String:
	if not exact(data, ENVELOPE_KEYS):
		return "invalid content save envelope"
	if not whole(data.schema_version, SAVE_VERSION, SAVE_VERSION) or data.pack_id != pack_id or not valid_id(data.chapter_id) or not data.chapter_id in chapter_ids:
		return "save version, pack or chapter mismatch"
	if data.campaign_identity != campaign_identity:
		return "content build changed; incompatible checkpoint"
	if not data.state in ["battle", "chapter_start", "cleared"] or not whole(data.gold, 0, 2147483647) or not whole(data.play_time_seconds, 0, 2147483647) or not data.difficulty in [SaveManagerClass.DIFFICULTY_NORMAL, SaveManagerClass.DIFFICULTY_HARD]:
		return "invalid state or progression"
	if not data.event_status is Dictionary or data.event_status.size() > 2048 or not bool_flags(data.chapter_flags) or not bool_flags(data.story_flags) or not id_list(data.fallen) or not id_list(data.recruited):
		return "invalid event/roster flags"
	for ident in data.event_status:
		if not valid_id(ident) or not data.event_status[ident] in EVENT_STATUSES:
			return "invalid event status"
	if not data.roster is Dictionary or data.roster.size() > 2048:
		return "invalid roster"
	for ident in data.roster:
		if not valid_id(ident) or not unit_record(data.roster[ident], pack_id) or data.roster[ident].id != ident or data.roster[ident].fields.team != 0 or ident in data.fallen:
			return "invalid roster unit"
	if not item_list(data.convoy, pack_id, ConvoyStore.MAX_ITEMS) or not _support(data.support):
		return "invalid convoy or support data"
	if data.state == "battle":
		if not _native(data.native_snapshot, pack_id):
			return "invalid battle snapshot"
	elif data.native_snapshot != {} or data.event_status != {} or data.chapter_flags != {}:
		return "non-battle checkpoint contains battle state"
	return ""

func _valid_context(slot: int) -> bool:
	if slot < 1 or slot > MAX_SLOTS or not valid_id(pack_id) or not valid_hash(campaign_identity) or not id_list(chapter_ids) or chapter_ids.is_empty():
		last_error = "invalid save context or slot"
		return false
	if storage_root != ROOT:
		if not storage_root.begins_with(TEST_ROOT) or storage_root.simplify_path() != storage_root or "\\" in storage_root:
			last_error = "invalid storage root"
			return false
		for part in storage_root.trim_prefix(TEST_ROOT).split("/"):
			if not valid_id(part):
				last_error = "invalid isolated storage directory"
				return false
	return true

func _directory(create: bool) -> String:
	# Walk each component without following a user-created link.
	var current := "user://" if storage_root.begins_with("user://") else "res://"
	var pieces: PackedStringArray = storage_root.trim_prefix(current).split("/")
	pieces.append(pack_id)
	for piece in pieces:
		var dir := DirAccess.open(current)
		if dir == null or dir.is_link(piece):
			last_error = "unsafe storage directory"
			return ""
		if not dir.dir_exists(piece):
			if dir.file_exists(piece) or not create or dir.make_dir(piece) != OK:
				last_error = "save directory is missing or not writable"
				return ""
		current = current.path_join(piece)
	return current

func _file_safe(path: String) -> bool:
	var dir := DirAccess.open(path.get_base_dir())
	return dir != null and not dir.is_link(path.get_file()) and not dir.dir_exists(path.get_file())

func _read(path: String, slot: int) -> Dictionary:
	if not _file_safe(path) or not FileAccess.file_exists(path):
		last_error = "checkpoint missing or unsafe"
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		last_error = "checkpoint missing or too large"
		return {}
	var parser := JSON.new()
	var parse_error := parser.parse(file.get_as_text())
	file.close()
	if parse_error != OK:
		last_error = "checkpoint malformed"
		return {}
	var wrapper: Variant = parser.data
	if not exact(wrapper, ["slot", "payload", "sha256"]) or not whole(wrapper.slot, slot, slot) or not wrapper.payload is String or not valid_hash(wrapper.sha256) or wrapper.payload.sha256_text() != wrapper.sha256:
		last_error = "checkpoint malformed or checksum mismatch"
		return {}
	var payload_parser := JSON.new()
	if payload_parser.parse(wrapper.payload) != OK:
		last_error = "checkpoint payload malformed"
		return {}
	var data: Variant = payload_parser.data
	last_error = validate_envelope(data)
	return data if last_error.is_empty() else {}

func load_slot(slot: int) -> Dictionary:
	last_error = ""
	recovered_backup = false
	if not _valid_context(slot):
		return {}
	var directory := _directory(false)
	if directory.is_empty():
		return {}
	var path := directory.path_join("slot_%d.json" % slot)
	var data := _read(path, slot)
	if not data.is_empty():
		return data
	var original_error := last_error
	# Never mask incompatible content with a checkpoint of another version.
	if "mismatch" in original_error and not "checksum" in original_error or "incompatible" in original_error:
		return {}
	data = _read(path + ".bak", slot)
	if not data.is_empty():
		recovered_backup = true
		return data
	last_error = original_error
	return {}

func _write_temp(path: String, text: String) -> bool:
	if not _file_safe(path) or FileAccess.file_exists(path):
		last_error = "temporary checkpoint already exists or unsafe"
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		last_error = "unable to open temporary checkpoint"
		return false
	file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(path)
		last_error = "checkpoint write failed"
		return false
	return true

func save_slot(slot: int, envelope: Dictionary) -> bool:
	last_error = ""
	if not _valid_context(slot):
		return false
	last_error = validate_envelope(envelope)
	if not last_error.is_empty():
		return false
	var payload := JSON.stringify(envelope)
	var text := JSON.stringify({"slot": slot, "payload": payload, "sha256": payload.sha256_text()}, "  ")
	if text.to_utf8_buffer().size() > MAX_BYTES:
		last_error = "checkpoint exceeds size limit"
		return false
	var directory := _directory(true)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	for candidate in [path, path + ".bak", path + ".tmp", path + ".bak.tmp"]:
		if not _file_safe(candidate):
			last_error = "unsafe checkpoint destination"
			return false
	# Never overwrite a corrupt, incompatible or unrecognized existing file.
	var previous := ""
	if FileAccess.file_exists(path):
		if _read(path, slot).is_empty():
			return false
		previous = FileAccess.get_file_as_string(path)
	if not _write_temp(path + ".tmp", text):
		return false
	if not previous.is_empty():
		if not _write_temp(path + ".bak.tmp", previous):
			DirAccess.remove_absolute(path + ".tmp")
			return false
		if DirAccess.rename_absolute(path + ".bak.tmp", path + ".bak") != OK:
			DirAccess.remove_absolute(path + ".bak.tmp")
			DirAccess.remove_absolute(path + ".tmp")
			last_error = "backup rotation failed"
			return false
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		DirAccess.remove_absolute(path + ".tmp")
		last_error = "checkpoint replacement failed"
		return false
	return true

func has_slot(slot: int) -> bool:
	last_error = ""
	if not _valid_context(slot):
		return false
	var directory := _directory(false)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")

## Only call after explicit user confirmation of New Game over an occupied slot.
## Preserve bytes of the previous primary/backup, even if incompatible/corrupt.
func archive_slot(slot: int) -> bool:
	last_error = ""
	if not _valid_context(slot):
		return false
	var directory := _directory(false)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	var archive := path + ".retired-%d-%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
	for candidate in [path, path + ".bak", archive, archive + ".bak", path + ".tmp", path + ".bak.tmp"]:
		if not _file_safe(candidate):
			last_error = "unsafe checkpoint archive path"
			return false
	if FileAccess.file_exists(archive) or FileAccess.file_exists(archive + ".bak") or FileAccess.file_exists(path + ".tmp") or FileAccess.file_exists(path + ".bak.tmp"):
		last_error = "archive destination or temporary checkpoint already exists"
		return false
	var moved := false
	if FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, archive) != OK:
			last_error = "unable to archive old checkpoint"
			return false
		moved = true
	if FileAccess.file_exists(path + ".bak"):
		if DirAccess.rename_absolute(path + ".bak", archive + ".bak") != OK:
			if moved:
				DirAccess.rename_absolute(archive, path)
			last_error = "unable to archive previous backup"
			return false
	return true
