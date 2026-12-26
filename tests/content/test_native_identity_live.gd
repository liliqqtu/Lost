extends "res://tests/test_case.gd"

## Opt-in fixture launched by run_native_identity_live.py. It changes only
## that runner's new untracked data probe, never a tracked gameplay resource.
const CAMPAIGN := preload("res://scene/content/content_campaign.tscn")
const PROBE := "res://data/p61_native_identity_test_probe.json"
const BEFORE := "{\"p61_identity_fixture\":1}\n"
const AFTER := "{\"p61_identity_fixture\":2}\n"
var checks := 0
var failures := 0
var controller: Node


func check(condition: bool, message: String) -> bool:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("LIVE NATIVE IDENTITY: " + message)
	return condition


func _ready() -> void:
	_run.call_deferred()


func _wait_for_cursor() -> bool:
	for i in 1800:
		if is_instance_valid(controller.current_level):
			var bm: BattleManager = controller.current_level.battle_manager
			if is_instance_valid(bm):
				if controller.state == "playing" and bm.phase == 0 and bm.state == BattleManager.State.CURSOR:
					return true
				if bm.state == BattleManager.State.DIALOGUE:
					var event := InputEventAction.new()
					event.action = &"start"
					event.pressed = true
					bm.handle_input(event)
		await get_tree().process_frame
	return false


func _exercise(pack: String) -> bool:
	var previous_save_root: String = SaveManagerClass.storage_directory
	var test_root := "res://tests/.runtime_saves/" + pack
	controller = CAMPAIGN.instantiate()
	controller.pack_id = pack
	controller.storage_root = test_root
	controller.automated_test = true
	add_child(controller)
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if controller.state == "title":
			break
		await get_tree().process_frame
	if not check(controller.state == "title" and await controller.start_new_game(), "verified native title creates an isolated checkpoint"):
		return false
	if not check(await _wait_for_cursor(), "native first chapter reaches player cursor"):
		return false
	var level: Node = controller.current_level
	if not check(await controller.save_level(level), "valid original native dependencies permit battle save"):
		return false
	var primary := test_root.path_join(pack).path_join("slot_1.json")
	var primary_before := FileAccess.get_sha256(primary)
	var backup_before := FileAccess.get_sha256(primary + ".bak")
	var marker: String = controller._pinned_marker_path
	var marker_before := FileAccess.get_sha256(marker)
	if not check(primary_before.length() == 64 and backup_before.length() == 64 and marker_before.length() == 64,
			"primary, valid backup and pinned marker exist"):
		return false
	# The runner exclusively created this exact file before compiling the pack.
	# Never change a file without its exact sentinel/hash and safe path checks.
	var parent := DirAccess.open(PROBE.get_base_dir())
	var marker_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(marker))
	if not check(parent != null and not parent.is_link(PROBE.get_file()) and FileAccess.get_file_as_string(PROBE) == BEFORE and marker_data.native_sha256.get(PROBE.trim_prefix("res://")) == FileAccess.get_sha256(PROBE),
			"probe is the runner-owned generated test dependency pinned by marker"):
		return false
	var file := FileAccess.open(PROBE, FileAccess.WRITE)
	if not check(file != null, "test probe can be changed in this scratch checkout"):
		return false
	file.store_string(AFTER)
	file.close()
	check(FileAccess.get_sha256(marker) == marker_before and not controller._build_is_current(),
			"live native dependency drift invalidates unchanged marker")
	check(not await controller.save_level(level) and "原生玩法依赖" in controller.last_error,
			"mid-chapter save refuses drift with actionable error")
	# Exercise the real controller's victory callback at a terminal fixture.
	# This tests the checkpoint boundary, not tactical combat outcome logic.
	level.result = 1
	level.battle_manager.battle_over = true
	await controller.chapter_completed(level)
	check(controller.state == "error" and not controller._pending_clear.is_empty() and "原生玩法依赖" in controller.last_error,
			"terminal completion cannot advance with stale native dependencies")
	check(FileAccess.get_sha256(primary) == primary_before and FileAccess.get_sha256(primary + ".bak") == backup_before,
			"refused save and terminal completion preserve primary and backup bytes")
	# Probe title assembly before adding to tree so the expected failure does
	# not call the real title's fatal-load quit handler.
	var fresh := CAMPAIGN.instantiate()
	fresh.pack_id = pack
	fresh.storage_root = test_root
	check(not await fresh._load_campaign(), "fresh title refuses old native dependency hashes")
	fresh.free()
	controller.show_title()
	var continued: bool = await controller.continue_game()
	var offered: bool = not await controller.start_new_game() and controller.state == "confirm_new"
	var restarted: bool = await controller.start_new_game(true) if offered else false
	check(not continued and offered and not restarted and "原生玩法依赖" in controller.last_error and FileAccess.get_sha256(primary) == primary_before and FileAccess.get_sha256(primary + ".bak") == backup_before,
			"continue and confirmed New cannot overwrite/archive stale checkpoints")
	SaveManagerClass.storage_directory = previous_save_root
	return true


func _run() -> void:
	var pack := OS.get_environment("LOST_NATIVE_IDENTITY_LIVE_PACK")
	if not pack.begins_with("native_identity_probe_") or not pack.is_valid_ascii_identifier() or FileAccess.get_file_as_string(PROBE) != BEFORE:
		push_error("Run the dedicated run_native_identity_live.py scratch fixture.")
		quit(2)
		return
	Engine.time_scale = 6.0
	Global.map_battle_enabled = true
	var completed := await _exercise(pack)
	if not completed:
		failures += 1
	if is_instance_valid(controller):
		controller.queue_free()
		await get_tree().process_frame
	Engine.time_scale = 1.0
	print("LIVE NATIVE IDENTITY: ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)
