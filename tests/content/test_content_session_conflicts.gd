extends "res://tests/content/test_content_save_recovery.gd"

## Interleaved logical sessions, including a genuine second process. All paths
## are unique, test-only; the real campaign save root is never accessed.
func _active_files(path: String) -> Dictionary:
	var result := {}
	for name in DirAccess.get_files_at(path.get_base_dir()):
		if name.begins_with(path.get_file()):
			result[name] = FileAccess.get_file_as_string(path.get_base_dir().path_join(name))
	return result


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--conflict-child":
		root = args[1]
		var writer := _new_store("process_shared")
		var prior := writer.load_slot(1)
		var ok: bool = prior.get("chapter_id") == "first" and writer.save_slot(1, _envelope(77, "second"))
		print("CHILD PID: ", OS.get_process_id(), " advanced: ", ok)
		quit(0 if ok else 1)
		return
	root = "res://tests/.runtime_saves/p62_conflicts_" + str(Time.get_ticks_usec())
	var a := _new_store("shared")
	var b := _new_store("shared")
	var path := _path(a)
	check(a.save_slot(1, _envelope(10)), "A creates first checkpoint")
	var old := a.load_slot(1)
	check(old.get("chapter_id") == "first" and b.load_slot(1).get("chapter_id") == "first", "both sessions read the same first chapter")
	check(b.save_slot(1, _envelope(50, "second")), "B commits chapter two")
	var committed := _active_files(path)
	old.gold = 15
	check(not a.save_slot(1, old) and a.slot_conflict and _active_files(path) == committed, "A cannot roll back B with stale manual Save")
	old.gold = 16
	check(not a.save_slot(1, old) and a.slot_conflict and _active_files(path) == committed, "repeat stale Save cannot rotate away B's backup")
	var cleared := _envelope(100, "second")
	cleared.state = "cleared"
	check(not a.save_slot(1, cleared) and _active_files(path) == committed, "stale chapter settlement/clear write rejected")
	check(not a.archive_slot(1) and _active_files(path) == committed, "stale session cannot archive current slot")
	check(not _new_store("shared").save_slot(1, old) and _active_files(path) == committed, "blind writer cannot overwrite an occupied slot")
	check(a.observe_slot(1) and not a.save_slot(1, old) and _active_files(path) == committed, "archive inspection alone does not authorize stale Save")
	var reloaded := a.load_slot(1)
	check(reloaded.get("chapter_id") == "second" and reloaded.get("gold") == 50, "explicit reload reads B's latest checkpoint")
	reloaded.gold = 55
	check(a.save_slot(1, reloaded) and a.save_slot(1, reloaded), "freshly loaded session can save repeatedly")
	check(a.load_slot(1).get("gold") == 55 and not a.slot_conflict, "successful session keeps current revision")

	# Identical content and actual ABA do not make an older session current.
	var same := _new_store("same")
	var stale := _new_store("same")
	check(same.save_slot(1, _envelope(10)) and same.save_slot(1, _envelope(10)), "prepare repeated identical checkpoint")
	stale.load_slot(1)
	var identical_primary := FileAccess.get_file_as_string(_path(same))
	check(same.save_slot(1, _envelope(10)) and FileAccess.get_file_as_string(_path(same)) != identical_primary, "identical payload receives unique disk revision")
	check(not stale.save_slot(1, _envelope(11)) and stale.slot_conflict, "unchanged logical payload cannot conceal another write")
	stale.load_slot(1)
	check(same.save_slot(1, _envelope(20)) and same.save_slot(1, _envelope(10)) and same.save_slot(1, _envelope(10)), "external writer performs A-B-A-A")
	check(not stale.save_slot(1, _envelope(12)) and stale.slot_conflict, "ABA does not resurrect stale expectation")

	var reset := _new_store("reset")
	var writer := _new_store("reset")
	var reset_path := _path(reset)
	check(writer.save_slot(1, _envelope(10)) and reset.observe_slot(1) and reset.observed_occupied, "pin exact occupied archive before New confirmation")
	check(writer.save_slot(1, _envelope(20, "second")), "other session advances during New confirmation")
	var advanced := _active_files(reset_path)
	check(not reset.replace_slot(1, _envelope(0)) and reset.slot_conflict and _active_files(reset_path) == advanced, "stale New confirmation cannot archive or overwrite newer chapter")
	check(not reset.archive_slot(1) and _active_files(reset_path) == advanced, "stale archive confirmation preserves all files")
	check(reset.observe_slot(1) and reset.replace_slot(1, _envelope(0)) and reset.load_slot(1).get("gold") == 0, "fresh confirmed New archives and commits atomically")
	var old_archived := false
	for bytes in _active_files(reset_path).values():
		old_archived = old_archived or bytes == advanced[reset_path.get_file()]
	check(old_archived, "confirmed New retains prior current primary byte for byte")
	check(not writer.save_slot(1, _envelope(99, "second")), "old writer cannot overwrite the freshly replaced slot")

	var empty := _new_store("empty")
	var starter := _new_store("empty")
	check(empty.observe_slot(1) and not empty.observed_occupied, "pin empty slot for New")
	check(starter.save_slot(1, _envelope(31)), "other session creates first checkpoint")
	var starter_bytes := _active_files(_path(starter))
	check(not empty.replace_slot(1, _envelope(0)) and _active_files(_path(starter)) == starter_bytes, "empty-slot observation cannot overwrite concurrent first write")

	var recovery := _new_store("recover")
	var recover_writer := _new_store("recover")
	var recovery_path := _path(recovery)
	check(recover_writer.save_slot(1, _envelope(10)) and recover_writer.save_slot(1, _envelope(20)), "prepare healthy rotating slot")
	_write(recovery_path, "{malformed original")
	check(recovery.load_slot(1).get("gold") == 10 and recovery.recovered_backup, "first session reads backup and awaits recovery confirmation")
	check(recover_writer.load_slot(1).get("gold") == 10 and recover_writer.save_slot(1, _envelope(99, "second")), "another session recovers and advances first")
	var recovered_files := _active_files(recovery_path)
	check(not recovery.verify_loaded_slot(1) and recovery.slot_conflict, "old recovery confirmation rechecks slot revision")
	check(not recovery.save_slot(1, _envelope(30)) and not recovery.save_slot(1, cleared) and _active_files(recovery_path) == recovered_files, "stale backup recovery/settlement cannot overwrite current or retained bytes")
	check(recovery.load_slot(1).get("gold") == 99 and recovery.save_slot(1, _envelope(100, "second")), "explicit recovery reload restores write permission")

	var pending := _new_store("pending")
	var pending_other := _new_store("pending")
	var pending_path := _path(pending)
	check(pending.save_slot(1, _envelope(41)) and DirAccess.rename_absolute(pending_path, pending_path + ".tmp") == OK, "prepare valid interrupted first write")
	check(not pending_other.save_slot(1, _envelope(0)) and pending_other.slot_conflict, "fresh writer cannot replace recoverable temporary")
	check(pending.load_slot(1).get("gold") == 41 and pending.recovered_interrupted and pending_other.load_slot(1).get("gold") == 41, "two sessions read interrupted checkpoint")
	check(pending_other.save_slot(1, _envelope(42, "second")), "one session completes interrupted recovery")
	var pending_files := _active_files(pending_path)
	check(not pending.save_slot(1, _envelope(43)) and _active_files(pending_path) == pending_files, "stale interrupted recovery leaves all bytes untouched")

	# Wrapper compatibility: old checksummed v1 files have no random revision.
	var legacy := _new_store("old_wrapper")
	var legacy_path := _path(legacy)
	DirAccess.make_dir_recursive_absolute(legacy_path.get_base_dir())
	var payload := JSON.stringify(_envelope(60))
	_write(legacy_path, JSON.stringify({"slot": 1, "payload": payload, "sha256": payload.sha256_text()}))
	check(legacy.load_slot(1).get("gold") == 60 and legacy.save_slot(1, _envelope(61)), "old wrapper remains readable and upgrades on normal save")
	var wrapper: Variant = JSON.parse_string(FileAccess.get_file_as_string(legacy_path))
	check(wrapper is Dictionary and STORE.valid_hash(wrapper.get("revision")) and FileAccess.get_file_as_string(legacy_path + ".bak").contains("\"sha256\""), "new revision wrapper retains old bytes as backup")

	# Run a full second Godot process while this session's read expectation
	# remains alive. Sequential IO is intentional; the bug is stale state,
	# not simultaneously holding a lock.
	var process_a := _new_store("process_shared")
	check(process_a.save_slot(1, _envelope(66)) and process_a.load_slot(1).get("gold") == 66, "parent process retains observed first chapter")
	if OS.get_name() in ["Linux", "Windows", "macOS"]:
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "res://tests/content/test_content_session_conflicts.tscn", "--", "--conflict-child", root], output, true)
		print("PARENT PID: ", OS.get_process_id(), " child output: ", output)
		check(code == 0 and str(output).contains("advanced: true"), "independent Godot process advances observed slot")
		var process_bytes := _active_files(_path(process_a))
		check(not process_a.save_slot(1, _envelope(67)) and process_a.slot_conflict and _active_files(_path(process_a)) == process_bytes, "parent stale save rejected after actual other-process commit")
		check(process_a.load_slot(1).get("gold") == 77, "explicit reload observes second process data")
	else:
		skipped += 1
		print("SKIP: executing a second Godot process on this platform")
	print("CONTENT SESSION CONFLICT CHECKS: ", checks)
	print("CONTENT SESSION CONFLICT FAILED: ", failures)
	print("CONTENT SESSION CONFLICT SKIPPED: ", skipped)
	quit(0 if failures == 0 else 1)
