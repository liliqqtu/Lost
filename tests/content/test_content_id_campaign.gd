extends Node

## Real New Game -> save -> fresh title -> Continue for legal near-device IDs.
## Prepare the fixture: python tools/content/build.py tests/content/fixtures/portable_ids --runtime
const CAMPAIGN := preload("res://scene/content/content_campaign.tscn")
var controller
var save_root := "res://tests/.runtime_saves/p61_portable_ids_" + str(Time.get_ticks_usec())
var checks := 0
var failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("PORTABLE ID CAMPAIGN: " + message)
	return ok

func _new_controller() -> void:
	controller = CAMPAIGN.instantiate()
	controller.pack_id = "conrad"
	controller.storage_root = save_root
	controller.automated_test = true
	add_child(controller)
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if controller.state == "title":
			return
		await get_tree().process_frame

func _click(label: String) -> bool:
	for node in controller.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree() and not button.disabled and button.text == label:
			button.pressed.emit()
			return true
	return false

func _wait_cursor() -> bool:
	for i in range(1800):
		if is_instance_valid(controller.current_level):
			var bm := controller.current_level.battle_manager as BattleManager
			if bm != null:
				if bm.state == BattleManager.State.DIALOGUE:
					var skip := InputEventAction.new()
					skip.action = &"start"
					skip.pressed = true
					bm.handle_input(skip)
				elif controller.state == "playing" and bm.state == BattleManager.State.CURSOR:
					return true
		await get_tree().process_frame
	return false

func _dispose() -> void:
	if is_instance_valid(controller):
		controller.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		controller = null
	AudioManager.stop_bgm(0.0, true)
	AudioManager.stop_env(0.0)
	for voice in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		voice.stop()
		voice.stream = null
	await get_tree().process_frame

func _run() -> void:
	await _new_controller()
	if _check(controller.state == "title" and _click("新游戏"), "portable pack/chapter reaches real title and new game button"):
		if _check(await _wait_cursor(), "native new game assembles and runs turn-start event"):
			var level = controller.current_level
			_check(level.chapter_id == "lpt10" and level.actors.has("aux_") and level.actors.has("com0"),
				"near-device chapter and placement IDs survive assembly")
			_check(level.chapter_event_flags.get("con_", false), "near-device chapter flag set by real event")
			_check(await controller.save_level(level), "native battle checkpoint saved")
			var data: Dictionary = controller.store.load_slot(1)
			_check(data.get("chapter_id") == "lpt10" and data.get("chapter_flags", {}).get("con_", false),
				"portable IDs and flags survive physical slot read")
			await _dispose()
			await _new_controller()
			if _check(controller.state == "title" and _click("继续"), "fresh title has enabled Continue"):
				if _check(await _wait_cursor(), "native Continue reassembles battle"):
					level = controller.current_level
					_check(level.actors.has("aux_") and level.actors.has("com0") and level.chapter_event_flags.get("con_", false),
						"placement IDs and flag survive reload")
	await _dispose()
	print("PORTABLE ID CAMPAIGN: ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
