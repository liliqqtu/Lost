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
var recovered_interrupted := false
## A slot lock prevents simultaneous IO, not stale sessions. Observe the
## committed bytes at load/write and compare again while owning that lock.
## Archive confirmations take a separate, full observation; inspecting a
## slot for New Game never authorizes a stale battle to save.
var slot_conflict := false
var observed_occupied := false
var _loaded_revisions: Dictionary = {}
var _archive_revisions: Dictionary = {}
const SLOT_SUFFIXES := ["", ".bak", ".tmp", ".bak.tmp"]
const CONFLICT := "checkpoint changed since this session read it; reload the latest checkpoint"

func _init(p_pack_id: String = "", p_identity: String = "", p_chapters: Array = [], p_storage_root: String = ROOT) -> void:
	pack_id = p_pack_id
	campaign_identity = p_identity
	chapter_ids = p_chapters.duplicate()
	storage_root = p_storage_root

static func valid_id(value: Variant) -> bool:
	return preload("res://scripts/content/content_id.gd").valid(value)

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
	# Old wrappers remain readable. A unique revision on every new write
	# distinguishes identical payloads and prevents ABA through save/restore.
	var valid_wrapper := exact(wrapper, ["slot", "payload", "sha256"]) or exact(wrapper, ["slot", "payload", "sha256", "revision"]) and valid_hash(wrapper.revision)
	if not valid_wrapper or not whole(wrapper.slot, slot, slot) or not wrapper.payload is String or not valid_hash(wrapper.sha256) or wrapper.payload.sha256_text() != wrapper.sha256:
		last_error = "checkpoint malformed or checksum mismatch"
		return {}
	var payload_parser := JSON.new()
	if payload_parser.parse(wrapper.payload) != OK:
		last_error = "checkpoint payload malformed"
		return {}
	var data: Variant = payload_parser.data
	last_error = validate_envelope(data)
	return data if last_error.is_empty() else {}

## A save/restore/archive is synchronous. Before doing any IO, announce a
## unique per-slot writer claim with an atomic mkdir, then inspect other
## claims. Concurrent claimants may both back off, but neither can proceed
## while the other has an active claim (announce-before-scan).
## P6.0 did not implement this protocol: close old game instances before
## upgrading. Their fixed temporary names have no owner and are retained
## as interrupted files, never deleted.
func _token() -> String:
	return "%d-%s" % [OS.get_process_id(), Crypto.new().generate_random_bytes(12).hex_encode()]

func _process_state(pid: int) -> int:
	# 1 = live, 0 = absent, -1 = unknown. OS.is_process_running() only
	# checks child processes on Unix, not other game instances.
	if pid == OS.get_process_id():
		return 1
	match OS.get_name():
		"Linux", "Android":
			var proc := DirAccess.open("/proc")
			if proc == null:
				return -1
			return 1 if proc.dir_exists(str(pid)) else 0
		"Windows":
			# Use a locale-independent numeric sentinel. A denied or
			# failed lookup is unknown, not proof of a dead process.
			var output: Array = []
			var command := "try { $null = [System.Diagnostics.Process]::GetProcessById(%d); [Console]::Write('LIVE') } catch [System.ArgumentException] { [Console]::Write('ABSENT') } catch { exit 2 }" % pid
			var status := OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", command], output)
			if status == 0 and not output.is_empty():
				match String(output[0]).strip_edges():
					"LIVE": return 1
					"ABSENT": return 0
			return -1
		_:
			# Unknown platform/process status: refuse to steal a claim.
			return -1

func _release(claim: String) -> void:
	var dir := DirAccess.open(claim.get_base_dir())
	if dir != null and not dir.is_link(claim.get_file()) and dir.dir_exists(claim.get_file()):
		# The claim we created is empty. Never recurse or delete any
		# unfamiliar directory or file if removal fails.
		dir.remove(claim.get_file())

func _claim(path: String) -> String:
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		last_error = "checkpoint directory inaccessible"
		return ""
	var prefix := path.get_file() + ".writer-"
	var name := prefix + _token()
	var claim := path.get_base_dir().path_join(name)
	if dir.is_link(name) or dir.dir_exists(name) or dir.file_exists(name) or dir.make_dir(name) != OK:
		last_error = "unable to announce checkpoint transaction"
		return ""
	var stale: Array[String] = []
	var expression := RegEx.create_from_string("^" + prefix.replace(".", "\\.") + "([1-9][0-9]{0,9})-([0-9a-f]{24})(?![\\s\\S])")
	if dir.list_dir_begin() != OK:
		_release(claim)
		last_error = "unable to inspect checkpoint transactions"
		return ""
	while true:
		var candidate := dir.get_next()
		if candidate.is_empty():
			break
		if candidate == name or not candidate.begins_with(prefix):
			continue
		var parsed := expression.search(candidate)
		if parsed == null or dir.is_link(candidate) or not dir.current_is_dir() or int(parsed.get_string(1)) > 2147483647:
			last_error = "unsafe checkpoint transaction claim"
			break
		if _process_state(int(parsed.get_string(1))) != 0:
			last_error = "another checkpoint transaction is active or its owner cannot be verified"
			break
		stale.append(candidate)
	dir.list_dir_end()
	if not last_error.is_empty():
		_release(claim)
		return ""
	# Only after owning the slot, preserve dead writer markers under
	# unique forensic names. PID reuse is treated as live, fail closed.
	for candidate in stale:
		var retired := path.get_file() + ".abandoned-" + _token()
		if dir.is_link(candidate) or not dir.dir_exists(candidate) or dir.is_link(retired) or dir.dir_exists(retired) or dir.file_exists(retired) or dir.rename(candidate, retired) != OK:
			_release(claim)
			last_error = "unable to preserve abandoned checkpoint transaction"
			return ""
	return claim

func _exists(path: String) -> bool:
	var dir := DirAccess.open(path.get_base_dir())
	return dir != null and (dir.is_link(path.get_file()) or dir.dir_exists(path.get_file()) or dir.file_exists(path.get_file()))

func _safe_candidates(path: String) -> bool:
	for candidate in [path, path + ".bak", path + ".tmp", path + ".bak.tmp"]:
		if not _file_safe(candidate):
			last_error = "unsafe checkpoint destination"
			return false
	return true

## The empty string represents absence; an empty dictionary is an IO
## failure, never a legitimate revision. File digests include the wrapper
## nonce, malformed bytes and backup bytes, not just a chapter number.
func _slot_revision(path: String) -> Dictionary:
	if not _safe_candidates(path):
		return {}
	var revision := {}
	for suffix in SLOT_SUFFIXES:
		var candidate: String = path + suffix
		var digest := ""
		if _exists(candidate):
			digest = FileAccess.get_sha256(candidate)
			if digest.is_empty():
				last_error = "unable to inspect checkpoint revision"
				return {}
		revision[suffix] = digest
	return revision

func _conflict() -> bool:
	slot_conflict = true
	last_error = CONFLICT
	return false

func _remember_loaded(slot: int, revision: Dictionary, include_temporary: bool) -> void:
	_loaded_revisions[slot] = {"files": revision, "include_temporary": include_temporary}
	_archive_revisions.erase(slot)

func _matches(expected: Dictionary, actual: Dictionary, include_temporary: bool) -> bool:
	if expected.is_empty() or actual.is_empty():
		return false
	for suffix in SLOT_SUFFIXES if include_temporary else ["", ".bak"]:
		if expected[suffix] != actual[suffix]:
			return false
	return true

func _verify_save_revision(path: String, slot: int, revision: Dictionary) -> bool:
	if revision.is_empty():
		return false
	if _loaded_revisions.has(slot):
		var observed: Dictionary = _loaded_revisions[slot]
		if not _matches(observed.files, revision, observed.include_temporary):
			return _conflict()
		return true
	# A fresh writer may create an empty slot (including incomplete
	# first-write residue), but cannot blindly replace existing progress.
	if not revision[""].is_empty() or not revision[".bak"].is_empty():
		return _conflict()
	if not revision[".tmp"].is_empty() or not revision[".bak.tmp"].is_empty():
		var available := _read_available(path, slot)
		if not available.is_empty() or _incompatible(last_error):
			return _conflict()
	last_error = ""
	return true

## Deliberately inspect the exact bytes that a player is about to approve
## archiving. This permits explicit New even over malformed or incompatible
## saves, without granting permission for ordinary save_slot overwrites.
func observe_slot(slot: int) -> bool:
	last_error = ""
	slot_conflict = false
	observed_occupied = false
	_archive_revisions.erase(slot)
	if not _valid_context(slot):
		return false
	var directory := _directory(true)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	var claim := _claim(path)
	if claim.is_empty():
		return false
	var revision := _slot_revision(path)
	_release(claim)
	if revision.is_empty():
		return false
	_archive_revisions[slot] = revision
	for digest in revision.values():
		if not digest.is_empty():
			observed_occupied = true
	return true

## Revalidate the read-only recovery offer at the confirmation boundary;
## another process may have saved while the prompt was visible.
func verify_loaded_slot(slot: int) -> bool:
	last_error = ""
	slot_conflict = false
	if not _valid_context(slot) or not _loaded_revisions.has(slot):
		return _conflict()
	var directory := _directory(false)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	var claim := _claim(path)
	if claim.is_empty():
		return false
	var revision := _slot_revision(path)
	var observed: Dictionary = _loaded_revisions[slot]
	var current := not revision.is_empty() and _matches(observed.files, revision, true)
	if not revision.is_empty() and not current:
		_conflict()
	_release(claim)
	return current

func _incompatible(error: String) -> bool:
	return ("mismatch" in error and not "checksum" in error) or "incompatible" in error

func _read_available(path: String, slot: int) -> Dictionary:
	if not _safe_candidates(path):
		return {}
	var data := _read(path, slot)
	if not data.is_empty():
		return data
	var original_error := last_error
	# A valid but incompatible committed file is never masked by an
	# older compatible backup or an uncommitted temporary checkpoint.
	if _incompatible(original_error):
		return {}
	data = _read(path + ".bak", slot)
	if not data.is_empty():
		recovered_backup = true
		return data
	if _incompatible(last_error):
		return {}
	# Interrupted *first* write may leave a fully written, checksummed
	# compatible temporary file. Only consult it when neither committed
	# file can be read. Keep the bytes even after a subsequent save.
	for candidate in [path + ".bak.tmp", path + ".tmp"]:
		if _exists(candidate):
			data = _read(candidate, slot)
			if not data.is_empty():
				recovered_interrupted = true
				return data
			if _incompatible(last_error):
				return {}
	last_error = original_error
	return {}

func load_slot(slot: int) -> Dictionary:
	last_error = ""
	slot_conflict = false
	recovered_backup = false
	recovered_interrupted = false
	if not _valid_context(slot):
		return {}
	var directory := _directory(false)
	if directory.is_empty():
		return {}
	var path := directory.path_join("slot_%d.json" % slot)
	var claim := _claim(path)
	if claim.is_empty():
		return {}
	var revision := _slot_revision(path)
	var data := _read_available(path, slot) if not revision.is_empty() else {}
	if not data.is_empty():
		_remember_loaded(slot, revision, recovered_backup or recovered_interrupted)
	_release(claim)
	return data

func _write_temp(path: String, text: String) -> bool:
	if not _file_safe(path) or _exists(path):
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
		# Preserve even a partial write for diagnosis; it now belongs to
		# this slot and will be quarantined by the next transaction.
		last_error = "checkpoint write failed"
		return false
	return true

func _preserve(path: String, kind: String) -> bool:
	if not _file_safe(path):
		last_error = "unsafe checkpoint preservation source"
		return false
	if not _exists(path):
		return true
	var archive := path + "." + kind + "-" + _token()
	if not _file_safe(archive) or _exists(archive) or DirAccess.rename_absolute(path, archive) != OK:
		last_error = "unable to preserve checkpoint file"
		return false
	return true

func _copy_safe(source: String, destination: String) -> bool:
	# Copy bytes, not parsed/re-encoded JSON. No replacement of a
	# destination; leave both source and any partial copy on failure.
	if not _file_safe(source) or not FileAccess.file_exists(source) or not _file_safe(destination) or _exists(destination):
		last_error = "unsafe checkpoint copy"
		return false
	var digest := FileAccess.get_sha256(source)
	if digest.is_empty() or DirAccess.copy_absolute(source, destination) != OK or digest != FileAccess.get_sha256(destination):
		last_error = "unable to preserve checkpoint copy"
		return false
	return true

## A verified transaction can leave its own residue even when it did not
## commit the primary. Track only the active-name changes made by its IO
## operations. Never use an arbitrary post-failure observation as authority.
func _track_created_file(path: String, suffix: String, expected: Dictionary, intended: PackedByteArray) -> void:
	var candidate := path + suffix
	if expected.get(suffix) != "" or not _file_safe(candidate):
		expected.clear()
		return
	if not _exists(candidate):
		return
	var file := FileAccess.open(candidate, FileAccess.READ)
	if file == null or file.get_length() > intended.size():
		expected.clear()
		return
	var bytes := file.get_buffer(file.get_length())
	var complete := bytes.size() == file.get_length()
	file.close()
	# A failed write/copy may have left a prefix (including zero bytes).
	# Unrelated or unreadable bytes are not a proven self-mutation.
	if not complete or bytes != intended.slice(0, bytes.size()):
		expected.clear()
		return
	var hasher := HashingContext.new()
	if hasher.start(HashingContext.HASH_SHA256) != OK or (not bytes.is_empty() and hasher.update(bytes) != OK):
		expected.clear()
		return
	expected[suffix] = hasher.finish().hex_encode()

func _tracked_write(path: String, suffix: String, text: String, expected: Dictionary) -> bool:
	var candidate := path + suffix
	var digest := text.sha256_text()
	if _write_temp(candidate, text):
		if FileAccess.get_sha256(candidate) == digest:
			expected[suffix] = digest
			return true
		last_error = "temporary checkpoint verification failed"
	_track_created_file(path, suffix, expected, text.to_utf8_buffer())
	return false

func _tracked_preserve(path: String, suffix: String, kind: String, expected: Dictionary) -> bool:
	if not _preserve(path + suffix, kind):
		return false
	expected[suffix] = ""
	return true

## Separated so fault-injection regressions can exercise the same commit
## failure on Linux where an ordinary read handle does not block rename.
func _replace_file(source: String, destination: String) -> bool:
	return _file_safe(source) and _file_safe(destination) and DirAccess.rename_absolute(source, destination) == OK

func _save_locked(path: String, slot: int, text: String, expected: Dictionary) -> bool:
	if not _safe_candidates(path):
		return false
	var previous := ""
	var primary_exists := _exists(path)
	var backup_exists := _exists(path + ".bak")
	if primary_exists:
		var primary := _read(path, slot)
		if not primary.is_empty():
			previous = FileAccess.get_file_as_string(path)
		elif _incompatible(last_error):
			return false
	# Without a valid primary, only overwrite a damaged committed file
	# when we have a verified, compatible fallback to retain. An
	# interrupted first write with no committed checkpoint may be
	# replaced, but even its incomplete bytes are archived.
	if previous.is_empty():
		var available := _read_available(path, slot)
		if available.is_empty() and (primary_exists or backup_exists or _incompatible(last_error)):
			return false
		if recovered_backup:
			# Retain the recovery source even after future healthy
			# rotations replace the live .bak.
			if not _copy_safe(path + ".bak", path + ".bak.recovered-" + _token()):
				return false
		elif recovered_interrupted:
			# Promote a complete interrupted checkpoint to a verified
			# fallback before quarantining temporary names. If another
			# crash hits before new primary replacement, Continue still
			# has an active, compatible backup to recover.
			var source := ""
			for suffix in [".bak.tmp", ".tmp"]:
				if not _read(path + suffix, slot).is_empty():
					source = path + suffix
					break
			if source.is_empty():
				last_error = "interrupted checkpoint no longer readable"
				return false
			if backup_exists and not _tracked_preserve(path, ".bak", "damaged", expected):
				return false
			# Read the already validated source bytes before attempting copy.
			# A partial copy must not authorize arbitrary backup bytes.
			var source_bytes := FileAccess.get_file_as_bytes(source)
			if not _copy_safe(source, path + ".bak"):
				_track_created_file(path, ".bak", expected, source_bytes)
				return false
			expected[".bak"] = expected[source.trim_prefix(path)]
			if _read(path + ".bak", slot).is_empty():
				return false
	last_error = ""
	for suffix in [".tmp", ".bak.tmp"]:
		if not _tracked_preserve(path, suffix, "interrupted", expected):
			return false
	if not _tracked_write(path, ".tmp", text, expected):
		return false
	if not previous.is_empty():
		# Healthy main: rotate to backup; preserve any malformed or
		# incompatible prior backup rather than replacing unknown bytes.
		if backup_exists and _read(path + ".bak", slot).is_empty():
			if not _tracked_preserve(path, ".bak", "damaged", expected):
				return false
		last_error = ""
		if not _tracked_write(path, ".bak.tmp", previous, expected):
			return false
		if not _replace_file(path + ".bak.tmp", path + ".bak"):
			last_error = "backup rotation failed"
			return false
		expected[".bak"] = expected[".bak.tmp"]
		expected[".bak.tmp"] = ""
	elif primary_exists and not _tracked_preserve(path, "", "damaged", expected):
		return false
	if not _replace_file(path + ".tmp", path):
		last_error = "checkpoint replacement failed"
		return false
	expected[""] = expected[".tmp"]
	expected[".tmp"] = ""
	last_error = ""
	return true

func _envelope_text(slot: int, envelope: Dictionary) -> String:
	last_error = validate_envelope(envelope)
	if not last_error.is_empty():
		return ""
	var payload := JSON.stringify(envelope)
	var revision := Crypto.new().generate_random_bytes(32).hex_encode()
	if not valid_hash(revision):
		last_error = "unable to generate checkpoint revision"
		return ""
	var text := JSON.stringify({"slot": slot, "payload": payload, "sha256": payload.sha256_text(), "revision": revision}, "  ")
	if text.to_utf8_buffer().size() > MAX_BYTES:
		last_error = "checkpoint exceeds size limit"
		return ""
	return text

func _remember_write(slot: int, path: String) -> void:
	# Called under the claim, after the actual commit. If fingerprinting
	# fails, never refresh to an unobserved revision on the next save.
	var revision := _slot_revision(path)
	if revision.is_empty():
		_remember_loaded(slot, {}, true)
	else:
		_remember_loaded(slot, revision, false)

func save_slot(slot: int, envelope: Dictionary) -> bool:
	last_error = ""
	slot_conflict = false
	recovered_backup = false
	recovered_interrupted = false
	if not _valid_context(slot):
		return false
	var text := _envelope_text(slot, envelope)
	if text.is_empty():
		return false
	var directory := _directory(true)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	var claim := _claim(path)
	if claim.is_empty():
		return false
	var revision := _slot_revision(path)
	var saved := false
	if _verify_save_revision(path, slot, revision):
		var expected := revision.duplicate()
		saved = _save_locked(path, slot, text, expected)
		if saved:
			_remember_write(slot, path)
		else:
			# Still under the same claim, compare all four names against
			# the predicted self-mutations. Preserve the original IO error
			# and pin the full resulting revision for a later retry.
			var io_error := last_error
			if _matches(expected, _slot_revision(path), true):
				_remember_loaded(slot, expected, true)
				last_error = io_error
			else:
				# Unknown changes/failed inspection must never rebase this
				# stale in-memory battle onto unverified on-disk progress.
				_remember_loaded(slot, {}, true)
				_conflict()
	_release(claim)
	return saved

## Confirmed New Game is a single slot transaction: compare the exact
## observation made before the prompt, preserve the prior files, and
## commit the new first checkpoint without a lock-free empty-slot gap.
func replace_slot(slot: int, envelope: Dictionary) -> bool:
	last_error = ""
	slot_conflict = false
	recovered_backup = false
	recovered_interrupted = false
	if not _valid_context(slot):
		return false
	if not _archive_revisions.has(slot):
		return _conflict()
	var text := _envelope_text(slot, envelope)
	if text.is_empty():
		return false
	var directory := _directory(true)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	var claim := _claim(path)
	if claim.is_empty():
		return false
	var revision := _slot_revision(path)
	var saved := false
	if not revision.is_empty():
		if not _matches(_archive_revisions[slot], revision, true):
			_conflict()
		else:
			# Do not move the existing active files before the new bytes
			# have been fully written to a unique staging name. The staging
			# file is not an active recovery candidate.
			var staged := path + ".new-" + _token()
			if _write_temp(staged, text):
				if FileAccess.get_sha256(staged) != text.sha256_text():
					last_error = "new checkpoint staging verification failed"
				else:
					var moved := []
					if _archive_locked(path, moved):
						if _replace_file(staged, path):
							saved = true
							_remember_write(slot, path)
						else:
							_restore_archive(moved)
							last_error = "checkpoint replacement failed"
			if not saved:
				var io_error := last_error
				if _matches(revision, _slot_revision(path), true):
					last_error = io_error
				else:
					_archive_revisions.erase(slot)
					_conflict()
	_release(claim)
	return saved

func has_slot(slot: int) -> bool:
	last_error = ""
	if not _valid_context(slot):
		return false
	var directory := _directory(false)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if _exists(path + suffix):
			return true
	return false

## Restore only the exact original archived bytes, without replacing an
## unexpectedly reappearing active file. The caller verifies the result.
func _restore_archive(moved: Array) -> void:
	for i in range(moved.size() - 1, -1, -1):
		var row: Array = moved[i]
		if _file_safe(row[0]) and not _exists(row[0]) and _file_safe(row[1]) and FileAccess.get_sha256(row[1]) == row[2]:
			DirAccess.rename_absolute(row[1], row[0])

func _archive_locked(path: String, moved: Array) -> bool:
	if not _safe_candidates(path):
		return false
	var archive := path + ".retired-" + _token()
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		var src := path + String(suffix)
		var dst := archive + String(suffix)
		if not _exists(src):
			continue
		var digest := FileAccess.get_sha256(src) if _file_safe(src) else ""
		if digest.is_empty() or not _file_safe(dst) or _exists(dst) or DirAccess.rename_absolute(src, dst) != OK:
			_restore_archive(moved)
			last_error = "unable to archive old checkpoint"
			return false
		moved.append([src, dst, digest])
	return true

## Only call after explicit user confirmation of New Game over an occupied slot.
## Preserve bytes of the previous primary/backup/temporary files, even if incompatible/corrupt.
func archive_slot(slot: int) -> bool:
	last_error = ""
	slot_conflict = false
	if not _valid_context(slot):
		return false
	var directory := _directory(false)
	if directory.is_empty():
		return false
	var path := directory.path_join("slot_%d.json" % slot)
	var claim := _claim(path)
	if claim.is_empty():
		return false
	var revision := _slot_revision(path)
	var observed: Dictionary = _archive_revisions.get(slot, _loaded_revisions.get(slot, {}).get("files", {}))
	var archived := false
	if not revision.is_empty():
		if not _matches(observed, revision, true):
			_conflict()
		else:
			archived = _archive_locked(path, [])
			if archived:
				_remember_write(slot, path)
	_release(claim)
	return archived
