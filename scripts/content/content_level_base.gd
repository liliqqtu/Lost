extends Level

## Shared preview/campaign assembly of validated compiled content, never source paths.
## All tactical behavior remains in Level, Unit and BattleManager.
const CAMPAIGN_ROOT := "res://content_runtime/"
const GENERATED_ROOT := "res://tests/.runtime_saves/content_build/"
# Keep default fixture constants for existing tests. Runtime reads use the
# selected directory below, derived only from validated IDs.
const GENERATED := GENERATED_ROOT + "nameless_banner_demo/"
const DESCRIPTOR := GENERATED + "chapters/first_watch.json"
const ISOLATED_SAVE_DIR := "res://tests/.runtime_saves/content_experiment"

var campaign_mode := false
var campaign_recruited_ids: Array = []
@export var pack_id := "nameless_banner_demo"
@export var chapter_id := "first_watch"
var generated_dir := GENERATED
var descriptor_path := DESCRIPTOR
var _build_hashes: Dictionary = {}
# One operation-scoped handoff from the campaign controller after its worker
# has verified this exact marker. Standalone preview/probes do not set it.
var _verified_native_identity := ""
var chapter_data: Dictionary
var result := 0
var automated_test := false
var omitted_hidden_count := 0
var _character_scenes: Dictionary = {}


func _ready() -> void:
	# A new process may have a real save slot selected by default; this preview
	# cannot read/write it or return to the ordinary campaign title.
	if not campaign_mode:
		SaveManagerClass.storage_directory = ISOLATED_SAVE_DIR
		SaveManager.activate_game_data({})
	if not _select_generated_pack() or not _load_build_marker() or not _load_generated_data():
		set_process(false)
		set_process_unhandled_input(false)
		_on_content_load_failed("无法加载已编译的关卡：" + descriptor_path)
		return
	super._ready()
	if not _content_assembled():
		return
	var bounds := tile_map.get_used_rect()
	print("CONTENT CAMPAIGN LOADED: " if campaign_mode else "CONTENT PREVIEW LOADED: ", pack_id, "/", chapter_id, " ", bounds.size.x, "x", bounds.size.y, " visible=", battle_manager.units.size())
	# Level registers its default defeat prompt at the end of _ready. Replace
	# only that connection here, preventing campaign slot lookup/restart.
	if battle_manager.defeat_occurred.is_connected(system_ui.prompt_defeat):
		battle_manager.defeat_occurred.disconnect(system_ui.prompt_defeat)
	battle_manager.defeat_occurred.connect(_on_preview_defeat)


func _content_assembled() -> bool:
	return true


func _on_content_load_failed(message: String) -> void:
	push_error(message)
	get_tree().quit(2)


func _whole_number(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floorf(float(value)) and value >= low and value <= high


func _valid_preview_id(value: Variant) -> bool:
	return preload("res://scripts/content/content_id.gd").valid(value)


func _select_generated_pack() -> bool:
	# Accept NO free-form runtime content path. CLI override must be an exact
	# pair of distinct ID arguments, or no user arguments for the F6 default.
	var args := PackedStringArray() if campaign_mode else OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() != 2:
			return false
		var picked := {}
		for arg in args:
			if arg.begins_with("--content-pack=") and not picked.has("pack"):
				picked["pack"] = arg.trim_prefix("--content-pack=")
			elif arg.begins_with("--content-chapter=") and not picked.has("chapter"):
				picked["chapter"] = arg.trim_prefix("--content-chapter=")
			else:
				return false
		if not picked.has_all(["pack", "chapter"]):
			return false
		pack_id = picked["pack"]
		chapter_id = picked["chapter"]
	if not _valid_preview_id(pack_id) or not _valid_preview_id(chapter_id):
		return false
	generated_dir = (CAMPAIGN_ROOT if campaign_mode else GENERATED_ROOT) + pack_id + "/"
	descriptor_path = generated_dir + "chapters/" + chapter_id + ".json"
	return true


func _verified_generated_path(relative: String) -> String:
	var parts := relative.split("/")
	if relative != "campaign.json":
		if parts.size() != 2:
			return ""
		var extensions := {"classes": "tres", "skills": "tres", "characters": "tscn", "chapters": "json", "events": "json", "dialogues": "json"}
		if not extensions.has(parts[0]) or parts[1].get_extension() != extensions[parts[0]] or not _valid_preview_id(parts[1].get_basename()):
			return ""
	var path := generated_dir + relative
	var expected: Variant = _build_hashes.get(relative)
	if not expected is String or expected.length() != 64 or not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != expected:
		return ""
	return path


func build_marker_path() -> String:
	return generated_dir + ("content_build_manifest.json" if campaign_mode else ".lost-content-build.json")


# Campaign v2 binds saved native item/resource references to the entire
# gameplay source set fingerprinted by tools/content/native_identity.py.
# Keep the legacy, isolated chapter-preview marker at v1.
static func _native_hashes_current(hashes: Variant) -> bool:
	if not hashes is Dictionary or hashes.is_empty() or hashes.size() > 4096:
		return false
	var roots := ["assets", "data", "scene", "scripts", "themes"]
	var extensions := ["gd", "gdshader", "gdshaderinc", "tscn", "tres", "res", "scn", "json", "cfg"]
	var hash_pattern := RegEx.create_from_string("^[0-9a-f]{64}$")
	var unsafe_pattern := RegEx.create_from_string("[\\x00-\\x1f\\x7f]")
	var checked_dirs := {}
	var open_dirs := {}
	for relative in hashes:
		if not relative is String or relative.is_empty() or relative.length() > 300 or relative.simplify_path() != relative or relative.contains("\\") or relative.contains(":") or unsafe_pattern.search(relative) != null:
			return false
		var parts: PackedStringArray = relative.split("/")
		if relative not in ["Global.gd", "default_bus_layout.tres"] and (parts.size() < 2 or parts[0] not in roots or relative.get_extension() not in extensions):
			return false
		for part in parts:
			if part.is_empty() or part.begins_with("."):
				return false
		var expected: Variant = hashes[relative]
		if not expected is String or expected.length() != 64 or hash_pattern.search(expected) == null:
			return false
		# Reject symlink paths in an unpacked editor project. PCK files lack
		# symbolic links; source-tree validation also rejects junctions.
		var directory := "res://"
		for i in parts.size():
			var child := directory.path_join(parts[i])
			if not checked_dirs.has(child):
				var parent: DirAccess = open_dirs.get(directory)
				if parent == null:
					parent = DirAccess.open(directory)
					if parent == null:
						return false
					open_dirs[directory] = parent
				if parent.is_link(parts[i]):
					return false
				if i < parts.size() - 1:
					checked_dirs[child] = true
			directory = child
		if not FileAccess.file_exists(directory) or FileAccess.get_sha256(directory) != expected:
			return false
	return true


# Worker-safe: operates only on local FileAccess/DirAccess/JSON values, no
# SceneTree, Resources or global gameplay state. The exact file bytes are
# checked on every operation; never reuse a timestamp-based cache.
static func _read_marker(marker_path: String, expected_identity := "") -> Variant:
	var file := FileAccess.open(marker_path, FileAccess.READ)
	if file == null or file.get_length() > 1024 * 1024:
		return null
	var size := file.get_length()
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size:
		return null
	if not expected_identity.is_empty():
		var digest := HashingContext.new()
		if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(bytes) != OK or digest.finish().hex_encode() != expected_identity:
			return null
	return JSON.parse_string(bytes.get_string_from_utf8())


static func native_dependencies_current(marker_path: String, expected_identity := "") -> bool:
	var parsed: Variant = _read_marker(marker_path, expected_identity)
	return parsed is Dictionary and parsed.get("format") == 2 and _native_hashes_current(parsed.get("native_sha256")) and (expected_identity.is_empty() or FileAccess.get_sha256(marker_path) == expected_identity)


func _load_build_marker() -> bool:
	# Build ownership hashes are a consistency check, not a signature. The
	# preview command still validates and checks the entire trusted output.
	# Consume the one-shot verification handoff. Bind it to the exact
	# bytes parsed here, not merely a second read of the marker path.
	var verified_identity := _verified_native_identity
	_verified_native_identity = ""
	var parsed: Variant = _read_marker(build_marker_path(), verified_identity)
	if not parsed is Dictionary or parsed.get("pack_id") != pack_id or parsed.get("format") != (2 if campaign_mode else 1) or not parsed.get("sha256") is Dictionary or parsed.sha256.size() > 2048:
		return false
	if campaign_mode:
		# The controller already performed a full scan for this imminent
		# assembly. Verify the pinned marker again, without repeating IO on
		# every native file on the main thread. Consume the handoff.
		if verified_identity.is_empty():
			if not _native_hashes_current(parsed.get("native_sha256")):
				return false
		elif FileAccess.get_sha256(build_marker_path()) != verified_identity:
			return false
	_build_hashes = parsed.sha256
	for relative in _build_hashes:
		if not relative is String or _verified_generated_path(relative).is_empty():
			return false
	return true


func _load_generated_data() -> bool:
	# Descriptor path is derived from IDs only and checked against the build marker.
	if _verified_generated_path("chapters/" + chapter_id + ".json") != descriptor_path:
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(descriptor_path))
	if not raw is Dictionary or raw.get("id") != chapter_id:
		return false
	chapter_data = raw
	# The compiler is authoritative; these inexpensive guards prevent a
	# stale or truncated generated descriptor from crashing scene startup.
	if not chapter_data.get("cells") is Array or chapter_data.cells.is_empty() or chapter_data.cells.size() > 100 or not chapter_data.get("units") is Array:
		return false
	if not chapter_data.cells[0] is Array or chapter_data.cells[0].is_empty() or chapter_data.cells[0].size() > 100:
		return false
	var width: int = chapter_data.cells[0].size()
	var objective: Variant = chapter_data.get("objectives")
	if not objective is Dictionary or objective.get("defeat") != "loss_all_players":
		return false
	if not campaign_mode and objective != {"victory": "rout", "defeat": "loss_all_players"}:
		return false
	match objective.get("victory"):
		"rout":
			if objective.size() != 2:
				return false
		"survive":
			if objective.size() != 3 or not _whole_number(objective.get("rounds"), 1, 99):
				return false
		"seize":
			var target: Variant = objective.get("cell")
			if objective.size() != 3 or not target is Array or target.size() != 2 or not _whole_number(target[0], 0, width - 1) or not _whole_number(target[1], 0, chapter_data.cells.size() - 1):
				return false
		_:
			return false
	var path: String = str(chapter_data.get("tileset", ""))
	if not (path.begins_with("res://data/terrain/") or path.begins_with("res://data/Tilesets/")):
		return false
	if path.simplify_path() != path or not path.ends_with(".tres"):
		return false
	var tileset := load(path) as TileSet
	if tileset == null:
		return false
	# Materialize native tiles before Level initializes camera, cursor,
	# traversability and map objects.
	tile_map.tile_set = tileset
	for y in chapter_data["cells"].size():
		var row: Variant = chapter_data.cells[y]
		if not row is Array or row.size() != width:
			return false
		for x in row.size():
			var entry: Variant = row[x]
			if not entry is Array or entry.size() != 4 or not entry.all(func(n): return _whole_number(n, 0, 65535)):
				return false
			var source_id := int(entry[0])
			var atlas_cell := Vector2i(int(entry[1]), int(entry[2]))
			var alternative := int(entry[3])
			if not tileset.has_source(source_id):
				return false
			var atlas := tileset.get_source(source_id) as TileSetAtlasSource
			if atlas == null or not atlas.has_tile(atlas_cell) or not atlas.has_alternative_tile(atlas_cell, alternative):
				return false
			tile_map.set_cell(Vector2i(x, y), source_id, atlas_cell, alternative)
	var ids := {}
	var cells := {}
	var teams := {}
	for placement in chapter_data["units"]:
		if not placement is Dictionary or not _valid_preview_id(placement.get("id")) or placement.id == "narrator" or ids.has(placement.id) or not placement.get("hidden") is bool:
			return false
		if not _whole_number(placement.get("team"), 0, 2) or not placement.get("cell") is Array or placement.cell.size() != 2 or not _whole_number(placement.cell[0], 0, width - 1) or not _whole_number(placement.cell[1], 0, chapter_data.cells.size() - 1):
			return false
		var cell := Vector2i(int(placement.cell[0]), int(placement.cell[1]))
		if cells.has(cell):
			return false
		cells[cell] = true
		ids[placement.id] = true
		if not placement.get("requires_recruited", false) is bool:
			return false
		if placement.get("hidden", false):
			omitted_hidden_count += 1
			continue
		if _include_placement(placement):
			teams[int(placement.team)] = true
		var scene_path: String = str(placement.get("scene_path", ""))
		var prefix := generated_dir + "characters/"
		if not scene_path.begins_with(prefix) or not scene_path.ends_with(".tscn") or scene_path.simplify_path() != scene_path:
			return false
		if _verified_generated_path(scene_path.trim_prefix(generated_dir)) != scene_path:
			return false
		var packed := load(scene_path) as PackedScene
		if packed == null or not packed.can_instantiate():
			return false
		# Verify root type before Level starts; the probe never enters the tree.
		var probe := packed.instantiate()
		var is_unit := probe is Unit
		probe.free()
		if not is_unit:
			return false
		_character_scenes[placement["id"]] = packed
	return teams.has(0) and teams.has(1)


func _include_placement(placement: Dictionary) -> bool:
	return not placement.get("requires_recruited", false) or str(placement.id) in campaign_recruited_ids


func _setup_units() -> void:
	# Generated content skips preparations; keep overflow rewards reachable even
	# if every character resource has has_convoy=false or a new ally joins.
	battle_manager.shared_convoy_access = true
	var first_player: Unit
	for placement in chapter_data["units"]:
		# P3 is a rout-only experiment. Hidden/wave units are not spawned.
		# No event is registered. P4 will define reveal/activation semantics.
		if placement.get("hidden", false) or not _include_placement(placement):
			continue
		var packed: PackedScene = _character_scenes[placement["id"]]
		var actor := packed.instantiate() as Unit
		actor.name = placement["id"]
		actor.unit_id = StringName(placement["id"])
		actor.team = int(placement["team"])
		actor.cell = Vector2i(int(placement["cell"][0]), int(placement["cell"][1]))
		actor.position = Vector2(actor.cell) * Global.TILE_SIZE
		var parent := units_node.get_node("Enemy") if actor.team == 1 else units_node
		parent.add_child(actor)
		battle_manager.add_unit(actor)
		if actor.team == 0 and first_player == null:
			first_player = actor
	if first_player != null:
		cursor_node.set_cell(first_player.cell)


func _start_level_flow() -> void:
	if not campaign_mode and not automated_test:
		await battle_manager.open_dialogue("", ["数据生成实验：仅初始出场单位。", "事件、增援与存档尚未启用。"] as Array[String])
	await super._start_level_flow()


func chapter_objectives() -> Array[String]:
	return ["消灭在场红军；蓝军全灭则败北。", "实验关卡：不执行增援事件，不支持存档。"]


func _setup_system_ui() -> void:
	super._setup_system_ui()
	# Keep native action/weather/objective UI, but remove both paths that
	# could enter the ordinary campaign or invoke its saving machinery.
	battle_manager.save_requested.disconnect(system_ui.save_game)
	system_ui.map_menu.save_selected.disconnect(system_ui.save_game)
	battle_manager.return_to_title_requested.disconnect(system_ui.prompt_return_to_title)
	system_ui.map_menu.return_to_title_selected.disconnect(system_ui.prompt_return_to_title)
	system_ui.map_menu.weather_selected.disconnect(system_ui._open_weather)
	battle_manager.save_requested.connect(_save_not_supported)
	system_ui.map_menu.save_selected.connect(_save_not_supported)
	battle_manager.return_to_title_requested.connect(_exit_preview)
	system_ui.map_menu.return_to_title_selected.connect(_exit_preview)
	system_ui.map_menu.weather_selected.connect(_weather_not_supported)


func _save_not_supported() -> void:
	await battle_manager.open_dialogue("", ["实验关卡不支持存档。"] as Array[String])


func _weather_not_supported() -> void:
	await battle_manager.open_dialogue("", ["实验关卡不会修改天气偏好。"] as Array[String])


func _exit_preview() -> void:
	get_tree().quit()


func _on_battle_victory() -> void:
	result = 1
	if not automated_test:
		call_deferred("_show_result", "实验胜利！")


func _on_preview_defeat() -> void:
	result = -1
	if not automated_test:
		call_deferred("_show_result", "实验败北。")


func _show_result(message: String) -> void:
	# The native dialogue path accepts input even after BattleManager's
	# battle_over flag is set; there is no campaign save/end transition.
	await battle_manager.open_dialogue("", [message, "按确认结束预览。"] as Array[String])
	_exit_preview()
