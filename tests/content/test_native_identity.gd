extends "res://tests/test_case.gd"

const BASE := preload("res://scripts/content/content_level_base.gd")
const STORE := preload("res://scripts/content/content_campaign_store.gd")
const SNAP := preload("res://scripts/content/content_campaign_snapshot.gd")
const PACK := "nameless_banner"
const MARKER := "res://content_runtime/" + PACK + "/content_build_manifest.json"
const ITEM_PATH := "data/items/weapon_iron_sword.tres"
const SCRIPT_PATH := "scripts/weapon.gd"
const CHAPTERS := ["blank_banner", "bridge_vigil", "raise_the_flag"]
var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("NATIVE IDENTITY: " + message)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var marker: Variant = JSON.parse_string(FileAccess.get_file_as_string(MARKER))
	check(marker is Dictionary and marker.get("format") == 2 and marker.get("native_sha256") is Dictionary, "runtime build marker has native identity v2")
	if marker is Dictionary and marker.get("native_sha256") is Dictionary:
		var hashes: Dictionary = marker.native_sha256
		check(BASE.native_dependencies_current(MARKER), "actual native campaign dependency hashes match")
		check(hashes.has(ITEM_PATH) and hashes.has(SCRIPT_PATH), "native item and transitive script are fingerprinted")
		var corrupt := hashes.duplicate()
		corrupt[ITEM_PATH] = "0".repeat(64)
		check(not BASE._native_hashes_current(corrupt), "native resource mismatch prevents campaign load")
		corrupt = hashes.duplicate()
		corrupt["../outside"] = "0".repeat(64)
		check(not BASE._native_hashes_current(corrupt) and not BASE._native_hashes_current({}), "unsafe or empty native identity is rejected")
		corrupt = hashes.duplicate()
		corrupt[SCRIPT_PATH] = "0".repeat(64)
		check(not BASE._native_hashes_current(corrupt), "transitive script mismatch prevents campaign load")
	# Optional cross-process regression. Run record and reject in the same
	# isolated worktree, with a rebuild after changing native item might.
	# Never access the real user:// save directory.
	var phase := OS.get_environment("LOST_NATIVE_IDENTITY_TEST_PHASE")
	if phase in ["record", "reject"]:
		var identity := FileAccess.get_sha256(MARKER)
		var directory := "res://tests/.runtime_saves/native_identity_cross_process"
		var store := STORE.new(PACK, identity, CHAPTERS, directory)
		var envelope := SNAP.new_game({"pack_id": PACK, "campaign_identity": identity, "chapter_id": CHAPTERS[0], "schema_version": 1})
		var primary := directory.path_join(PACK).path_join("slot_1.json")
		if phase == "record":
			var fixture_empty := not store.has_slot(1)
			check(fixture_empty, "cross-process fixture has no prior save")
			if fixture_empty:
				check(store.save_slot(1, envelope), "save records actual pre-change native identity")
		else:
			var before := FileAccess.get_file_as_string(primary)
			check(not before.is_empty() and store.load_slot(1).is_empty() and "incompatible" in store.last_error, "old save refuses rebuilt native gameplay identity")
			check(not store.save_slot(1, envelope) and FileAccess.get_file_as_string(primary) == before, "new build cannot overwrite old checkpoint")
	print("NATIVE IDENTITY: ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)
