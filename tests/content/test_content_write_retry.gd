extends "res://tests/content/test_content_save_recovery.gd"

## Deterministic IO failures at the same operations the real Windows read
## handle and short-write probes hit. No production slot or engine globals.
class FaultStore extends "res://scripts/content/content_campaign_store.gd":
	var fault := ""
	var foreign := false

	func _write_temp(path: String, text: String) -> bool:
		if (fault == "short_main" and path.ends_with(".json.tmp")) or (fault == "short_backup" and path.ends_with(".bak.tmp")) or (fault == "short_new" and ".json.new-" in path):
			fault = ""
			if not super._write_temp(path, text.substr(0, 15)):
				return false
			last_error = "injected short write"
			return false
		return super._write_temp(path, text)

	func _replace_file(source: String, destination: String) -> bool:
		if (fault == "replace_main" and source.ends_with(".json.tmp")) or (fault == "replace_backup" and source.ends_with(".bak.tmp")) or (fault == "replace_new" and ".json.new-" in source):
			fault = ""
			if foreign:
				var file := FileAccess.open(destination + ".bak", FileAccess.WRITE)
				file.store_string("unknown mutation")
				file.close()
			return false
		return super._replace_file(source, destination)

	func _copy_safe(source: String, destination: String) -> bool:
		if fault == "short_copy" and destination.ends_with(".json.bak"):
			fault = ""
			if not super._write_temp(destination, FileAccess.get_file_as_string(source).substr(0, 15)):
				return false
			last_error = "injected partial fallback copy"
			return false
		return super._copy_safe(source, destination)


func _fixture(name: String) -> FaultStore:
	return FaultStore.new(PACK, IDENTITY, CHAPTERS, root.path_join(name))


func _active(path: String) -> Dictionary:
	var files := {}
	for suffix in STORE.SLOT_SUFFIXES:
		files[suffix] = FileAccess.get_sha256(path + suffix) if FileAccess.file_exists(path + suffix) else ""
	return files


func _run() -> void:
	root = "res://tests/.runtime_saves/p63_retry_" + str(Time.get_ticks_usec())
	for mode in ["replace_main", "replace_backup", "short_main", "short_backup", "backup", "interrupted", "interrupted_copy", "fresh"]:
		var store := _fixture(mode)
		var path := _path(store)
		if mode != "fresh":
			check(store.save_slot(1, _envelope(11)) and store.save_slot(1, _envelope(22)), mode + ": setup")
			if mode == "backup":
				_write(path, "{broken main")
			elif mode in ["interrupted", "interrupted_copy"]:
				check(DirAccess.rename_absolute(path, path + ".tmp") == OK and DirAccess.remove_absolute(path + ".bak") == OK, mode + ": only recoverable temporary")
			check(not store.load_slot(1).is_empty(), mode + ": load")
		store.fault = "short_main" if mode in ["backup", "interrupted", "fresh"] else ("short_copy" if mode == "interrupted_copy" else mode)
		check(not store.save_slot(1, _envelope(33, "second")) and not store.slot_conflict and not store.last_error.is_empty(), mode + ": first write fails as IO, not conflict")
		if mode == "replace_main":
			check(FileAccess.get_sha256(path) == FileAccess.get_sha256(path + ".bak"), "actual backup rotation preceded failed main replacement")
		check(store.save_slot(1, _envelope(33, "second")) and not store.slot_conflict, mode + ": retry succeeds without reload")
		check(store.save_slot(1, _envelope(34, "second")), mode + ": subsequent save succeeds")
		var persisted := _new_store(mode).load_slot(1)
		check(persisted.get("gold") == 34 and persisted.get("chapter_id") == "second", mode + ": restart reads newest gold and chapter")
		if mode == "backup":
			check(_preserved(path, "{broken main"), "recovery still preserves damaged primary")

	# A failed save may refresh only proven self-mutations while holding
	# the claim. A later writer still invalidates the retry authority.
	for mode in ["replace_main", "backup"]:
		var writer := _fixture("competing_" + mode)
		var path := _path(writer)
		check(writer.save_slot(1, _envelope(11)) and writer.save_slot(1, _envelope(22)), "competing " + mode + ": setup")
		if mode == "backup":
			_write(path, "{broken again")
		writer.load_slot(1)
		writer.fault = "replace_main" if mode == "replace_main" else "short_main"
		check(not writer.save_slot(1, _envelope(33)) and not writer.slot_conflict, "competing " + mode + ": known failure")
		var other := _new_store("competing_" + mode)
		check(not other.load_slot(1).is_empty() and other.save_slot(1, _envelope(88, "second")), "competing " + mode + ": other session writes after failure")
		var committed := _active(path)
		check(not writer.save_slot(1, _envelope(33)) and writer.slot_conflict and _active(path) == committed, "competing " + mode + ": refusal preserves both committed files")
		check(not writer.save_slot(1, _envelope(34)) and _active(path) == committed, "competing " + mode + ": repeat refusal")

	var unknown := _fixture("unknown")
	check(unknown.save_slot(1, _envelope(11)) and unknown.save_slot(1, _envelope(22)), "unknown: setup")
	unknown.fault = "replace_main"
	unknown.foreign = true
	check(not unknown.save_slot(1, _envelope(33)) and unknown.slot_conflict, "unknown: unexpected backup bytes fail closed")
	var untouched := _active(_path(unknown))
	check(not unknown.save_slot(1, _envelope(34)) and _active(_path(unknown)) == untouched, "unknown: no rebase on subsequent call")

	for mode in ["short_new", "replace_new", "new_competing"]:
		var reset := _fixture(mode)
		var path := _path(reset)
		check(reset.save_slot(1, _envelope(11)) and reset.save_slot(1, _envelope(22)) and reset.observe_slot(1), mode + ": setup occupied confirmed slot")
		_write(path + ".tmp", "old temporary")
		check(reset.observe_slot(1), mode + ": observe all old active files")
		var prior := _active(path)
		reset.fault = "replace_new" if mode == "replace_new" else "short_new"
		check(not reset.replace_slot(1, _envelope(0)) and not reset.slot_conflict and _active(path) == prior, mode + ": failed New preserves all active files")
		var other := _new_store(mode)
		check(other.load_slot(1).get("gold") == 22, mode + ": Continue still reads previous main")
		if mode == "new_competing":
			check(other.save_slot(1, _envelope(99, "second")), "New: other session writes before retry")
			var committed := _active(path)
			check(not reset.replace_slot(1, _envelope(0)) and reset.slot_conflict and _active(path) == committed, "New: stale confirmation rejected")
		else:
			check(reset.replace_slot(1, _envelope(0)) and _new_store(mode).load_slot(1).get("gold") == 0, mode + ": same confirmation retries successfully")
			check(_preserved(path, "old temporary"), mode + ": original temporary archived")

	print("CONTENT WRITE RETRY CHECKS: ", checks)
	print("CONTENT WRITE RETRY FAILED: ", failures)
	quit(0 if failures == 0 else 1)
