extends "res://tests/content/test_campaign_integration.gd"

## Regression + wall-clock benchmark for the native dependency worker.
## Build the named campaign before launching this scene; default nameless_banner.
## LOST_CONTENT_PERF_PACK=qa_save uses Astra's original supplied benchmark pack
## if present and built. Do not run with --fixed-fps for real frame timings.
var _measuring := false
var _sample_start := 0
var _sample_previous := 0
var _sample_frames := 0
var _sample_worker_frames := 0
var _sample_max_gap := 0


func _process(_delta: float) -> void:
	if not _measuring:
		return
	var now := Time.get_ticks_usec()
	_sample_max_gap = maxi(_sample_max_gap, now - _sample_previous)
	_sample_previous = now
	_sample_frames += 1
	if is_instance_valid(controller) and "_scan_thread" in controller and controller._scan_thread != null:
		_sample_worker_frames += 1


func _begin_sample() -> void:
	_sample_start = Time.get_ticks_usec()
	_sample_previous = _sample_start
	_sample_frames = 0
	_sample_worker_frames = 0
	_sample_max_gap = 0
	_measuring = true


func _end_sample(label: String, returned_usec: int, scan_before: int) -> void:
	var now := Time.get_ticks_usec()
	_measuring = false
	_sample_max_gap = maxi(_sample_max_gap, now - _sample_previous)
	var scans: int = _scan_count() - scan_before
	print("ASYNC BENCH ", label, " return_ms=", returned_usec / 1000.0,
		" total_ms=", (now - _sample_start) / 1000.0, " frames=", _sample_frames,
		" worker_frames=", _sample_worker_frames, " max_gap_ms=", _sample_max_gap / 1000.0,
		" scans=", scans)
	check(scans == 1, label + " performs exactly one fresh scan")
	# Avoid a fixed machine-dependent FPS threshold. A genuinely quick
	# scan needn't occupy a frame, but any nontrivial manual operation must
	# pump the main loop instead of keeping the caller blocked for seconds.
	if label.begins_with("save_"):
		check(_sample_worker_frames > 0 or returned_usec < 33000,
			label + " yields during native verification (or finished within two 60fps frame intervals)")


func _scan_count() -> int:
	return controller._native_scan_count if "_native_scan_count" in controller else 0


func _wait_real(predicate: Callable, skip_dialogue := true) -> bool:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		if skip_dialogue and is_instance_valid(_bm()) and _bm().state == BattleManager.State.DIALOGUE:
			_press(_bm(), &"start")
		await get_tree().process_frame
	return false


func _exercise_perf(pack: String) -> bool:
	controller = load(CAMPAIGN).instantiate()
	controller.pack_id = pack
	controller.storage_root = storage_root
	controller.automated_test = true
	_begin_sample()
	add_child(controller)
	var returned := Time.get_ticks_usec() - _sample_start
	if not check(await _wait_real(func(): return controller.state == "title"), "native title finishes"):
		return false
	_end_sample("title", returned, 0)
	var scans := _scan_count()
	_begin_sample()
	if not check(_title_button("新游戏"), "New button invokes real controller"):
		return false
	returned = Time.get_ticks_usec() - _sample_start
	if not check(await _wait_real(func(): return controller.state == "playing" and _cursor_ready()), "first chapter becomes playable"):
		return false
	_end_sample("new_to_cursor", returned, scans)
	var level: Node = _level()
	var checkpoint := storage_root.path_join(pack).path_join("slot_1.json")
	for i in 3:
		scans = _scan_count()
		var signature := _battle_signature()
		_begin_sample()
		if not check(_map_menu_index(1), "actual map menu Save invoked"):
			return false
		returned = Time.get_ticks_usec() - _sample_start
		if controller._operation_busy:
			check(not level.is_processing_unhandled_input() and not _bm().cursor.is_processing(), "input frozen while snapshot is verified")
			var pending_hash := FileAccess.get_sha256(checkpoint)
			# Reentrant save and return-to-title are ignored, not queued.
			check(not await controller.save_level(level), "duplicate Save is refused")
			controller.request_return_to_title(level)
			check(controller.state == "playing" and controller._operation_busy and FileAccess.get_sha256(checkpoint) == pending_hash, "pending operation cannot be replaced")
		if not check(await _wait_real(func(): return _cursor_ready() and _level().is_processing_unhandled_input()), "save finishes and native input resumes"):
			return false
		_end_sample("save_" + str(i + 1), returned, scans)
		check(controller.current_envelope.get("state") == "battle" and _battle_signature() == signature, "checkpoint saves without changing battle state")
	check(FileAccess.get_sha256(checkpoint).length() == 64, "checkpoint exists")
	controller.show_title()
	scans = _scan_count()
	_begin_sample()
	if not check(_title_button("继续"), "Continue button invokes real controller"):
		return false
	returned = Time.get_ticks_usec() - _sample_start
	if not check(await _wait_real(func(): return _cursor_ready() and controller.state == "playing"), "Continue restores battle"):
		return false
	_end_sample("continue_to_cursor", returned, scans)
	# If a controller is destroyed while its worker runs, joining the
	# worker must not turn the pending snapshot into a committed save.
	var primary_before := FileAccess.get_sha256(checkpoint)
	var backup_before := FileAccess.get_sha256(checkpoint + ".bak")
	var active_level: Node = _level()
	# Deliberately issue direct Save then request immediate disposal.
	controller.save_level(active_level)
	if controller._operation_busy:
		controller.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		check(FileAccess.get_sha256(checkpoint) == primary_before and FileAccess.get_sha256(checkpoint + ".bak") == backup_before, "disposing controller during scan leaves both save files byte-identical")
	else:
		# Ultra-fast filesystem can complete before yielding; that is a
		# finished operation, not a pending cancellation test.
		print("ASYNC BENCH disposal branch not exercised: scan completed before yielding")
	return true


func _run() -> void:
	Engine.max_fps = 60
	Global.map_battle_enabled = true
	Engine.time_scale = 6.0
	storage_root = "res://tests/.runtime_saves/p62_async_" + str(Time.get_ticks_usec())
	legacy_original_root = SaveManagerClass.storage_directory
	var pack := OS.get_environment("LOST_CONTENT_PERF_PACK")
	if pack.is_empty():
		pack = PACK
	var ok := await _exercise_perf(pack)
	await _dispose_controller()
	SaveManagerClass.storage_directory = legacy_original_root
	Engine.time_scale = 1.0
	if not ok:
		failures += 1
	print("CONTENT ASYNC CHECK: ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
