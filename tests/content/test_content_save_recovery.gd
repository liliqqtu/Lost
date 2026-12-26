extends "res://tests/test_case.gd"

const STORE := preload("res://scripts/content/content_campaign_store.gd")
const SNAP := preload("res://scripts/content/content_campaign_snapshot.gd")
const PACK := "recovery_fixture"
const CHAPTERS := ["first", "second"]
const IDENTITY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
var root := ""
var checks := 0
var failures := 0
var skipped := 0


func _ready() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("CONTENT SAVE RECOVERY: " + message)


func _new_store(name: String) -> STORE:
	return STORE.new(PACK, IDENTITY, CHAPTERS, root.path_join(name))


func _envelope(gold: int, chapter := "first") -> Dictionary:
	var result := SNAP.new_game({"pack_id": PACK, "campaign_identity": IDENTITY, "chapter_id": chapter, "schema_version": 1})
	result.gold = gold
	return result


func _path(store: STORE) -> String:
	return store.storage_root.path_join(PACK).path_join("slot_1.json")


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


func _preserved(path: String, data: String) -> bool:
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null:
		return false
	for name in directory.get_files():
		if name.begins_with(path.get_file() + ".") and name not in [path.get_file() + ".tmp", path.get_file() + ".bak.tmp"] and FileAccess.get_file_as_string(path.get_base_dir().path_join(name)) == data:
			return true
	return false


func _run() -> void:
	root = "res://tests/.runtime_saves/p61_recovery_" + str(Time.get_ticks_usec())

	var damaged := _new_store("damaged")
	var path := _path(damaged)
	check(damaged.save_slot(1, _envelope(10)) and damaged.save_slot(1, _envelope(20)), "P1-01 prepare rotating backup")
	var backup := FileAccess.get_file_as_string(path + ".bak")
	_write(path, "{damaged")
	check(damaged.load_slot(1).get("gold") == 10 and damaged.recovered_backup, "P1-01 recover compatible backup")
	check(damaged.save_slot(1, _envelope(30)), "P1-01 recovered backup is writable")
	check(_preserved(path, "{damaged") and FileAccess.get_file_as_string(path + ".bak") == backup, "P1-01 preserve malformed primary and compatible backup bytes")
	check(_new_store("damaged").load_slot(1).get("gold") == 30, "P1-01 restart reads saved progress")
	check(damaged.save_slot(1, _envelope(40, "second")) and _new_store("damaged").load_slot(1).get("chapter_id") == "second", "P1-01 persist chapter advancement")
	check(_preserved(path, backup), "P1-01 recovery source retained even after future healthy backup rotation")
	var incompatible := STORE.new(PACK, "b".repeat(64), CHAPTERS, damaged.storage_root)
	var next := _envelope(50)
	next.campaign_identity = "b".repeat(64)
	var before := FileAccess.get_file_as_string(path)
	check(incompatible.load_slot(1).is_empty() and not incompatible.save_slot(1, next) and FileAccess.get_file_as_string(path) == before, "P1-01 reject incompatible build without rewriting bytes")

	var primary := _new_store("primary")
	path = _path(primary)
	check(primary.save_slot(1, _envelope(11)), "P1-02 prepare primary")
	_write(path + ".tmp", "interrupted primary")
	_write(path + ".bak.tmp", "interrupted backup")
	check(primary.save_slot(1, _envelope(12)), "P1-02 save with orphaned temporary files")
	check(primary.load_slot(1).get("gold") == 12 and _preserved(path, "interrupted primary") and _preserved(path, "interrupted backup"), "P1-02 recover main and preserve orphan bytes")
	_write(path + ".tmp", "archive interrupted")
	check(primary.observe_slot(1) and primary.archive_slot(1) and not primary.has_slot(1) and _preserved(path, "archive interrupted"), "P1-02 archive with orphaned temporary file")

	var first := _new_store("first_write")
	path = _path(first)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_write(path + ".tmp", "incomplete first write")
	check(first.save_slot(1, _envelope(21)) and first.load_slot(1).get("gold") == 21 and _preserved(path, "incomplete first write"), "P1-02 incomplete first write does not block save")

	var backup_only := _new_store("backup_only")
	path = _path(backup_only)
	check(backup_only.save_slot(1, _envelope(31)) and backup_only.save_slot(1, _envelope(32)), "P1-02 prepare backup-only slot")
	DirAccess.remove_absolute(path)
	_write(path + ".tmp", "backup only interrupted")
	_write(path + ".bak.tmp", "backup only rotation interrupted")
	var backup_bytes := FileAccess.get_file_as_string(path + ".bak")
	check(backup_only.load_slot(1).get("gold") == 31 and backup_only.recovered_backup, "P1-02 load backup-only slot")
	check(backup_only.save_slot(1, _envelope(33)) and backup_only.load_slot(1).get("gold") == 33 and FileAccess.get_file_as_string(path + ".bak") == backup_bytes, "P1-02 backup-only writable and backup preserved")
	check(_preserved(path, "backup only interrupted") and _preserved(path, "backup only rotation interrupted"), "P1-02 backup-only orphan bytes retained")

	# A valid first-write temporary can be the only durable progress.
	var pending := _new_store("pending_first_write")
	path = _path(pending)
	check(pending.save_slot(1, _envelope(71)), "P1-02 create complete first-write fixture")
	var pending_bytes := FileAccess.get_file_as_string(path)
	check(DirAccess.rename_absolute(path, path + ".tmp") == OK and pending.has_slot(1), "P1-02 interrupted complete first write is recognized as occupied")
	var pending_read := pending.load_slot(1)
	check(pending_read.get("gold") == 71 and pending.get("recovered_interrupted") == true, "P1-02 load checksum-valid first-write temporary")
	check(pending.save_slot(1, _envelope(72)) and pending.load_slot(1).get("gold") == 72 and _preserved(path, pending_bytes) and FileAccess.get_file_as_string(path + ".bak") == pending_bytes, "P1-02 recovered complete temporary can save and preserve active fallback plus original bytes")

	# Incompatible backup-only data is never overwritten, even if the
	# destination primary does not exist.
	var incompatible_backup := _new_store("incompatible_backup")
	path = _path(incompatible_backup)
	var old := STORE.new(PACK, "b".repeat(64), CHAPTERS, incompatible_backup.storage_root)
	check(old.save_slot(1, next) and old.save_slot(1, next) and DirAccess.remove_absolute(path) == OK, "P1-01 prepare incompatible backup-only save")
	var old_bytes := FileAccess.get_file_as_string(path + ".bak")
	check(incompatible_backup.load_slot(1).is_empty() and not incompatible_backup.save_slot(1, _envelope(60)) and FileAccess.get_file_as_string(path + ".bak") == old_bytes and not FileAccess.file_exists(path), "P1-01 incompatible backup-only refuses write and retains bytes")

	var concurrent := _new_store("concurrent")
	path = _path(concurrent)
	check(concurrent.save_slot(1, _envelope(90)), "P1-02 prepare concurrent transaction fixture")
	_write(path + ".tmp", "active writer bytes")
	var active_claim := path + ".writer-%d-%s" % [OS.get_process_id(), "e".repeat(24)]
	check(DirAccess.make_dir_absolute(active_claim) == OK, "P1-02 claim a live writer")
	var concurrent_bytes := FileAccess.get_file_as_string(path)
	check(not concurrent.save_slot(1, _envelope(99)) and not concurrent.archive_slot(1) and concurrent.load_slot(1).is_empty(), "P1-02 live transaction blocks concurrent save/archive/read")
	check(FileAccess.get_file_as_string(path) == concurrent_bytes and FileAccess.get_file_as_string(path + ".tmp") == "active writer bytes" and DirAccess.dir_exists_absolute(active_claim), "P1-02 live writer and bytes untouched")
	check(DirAccess.remove_absolute(active_claim) == OK, "P1-02 simulated writer releases claim")
	if OS.get_name() == "Linux" and OS.get_process_id() != 1 and DirAccess.dir_exists_absolute("/proc/1"):
		var external_claim := path + ".writer-1-" + "c".repeat(24)
		check(DirAccess.make_dir_absolute(external_claim) == OK and not concurrent.save_slot(1, _envelope(99)) and DirAccess.dir_exists_absolute(external_claim), "P1-02 live external Linux PID is not mistaken for stale writer")
		check(DirAccess.remove_absolute(external_claim) == OK, "P1-02 remove simulated external claim")
	# PID max is outside Linux/Windows real PID range for this fixture;
	# fail closed on other platforms where liveness is unavailable.
	var stale_claim := path + ".writer-2147483647-" + "d".repeat(24)
	check(DirAccess.make_dir_absolute(stale_claim) == OK, "P1-02 simulate abandoned writer claim")
	if OS.get_name() in ["Linux", "Windows", "Android"]:
		check(concurrent.save_slot(1, _envelope(91)) and concurrent.load_slot(1).get("gold") == 91 and _preserved(path, "active writer bytes") and not DirAccess.dir_exists_absolute(stale_claim), "P1-02 dead writer claim and interrupted bytes recover without deletion")
		var archived_claim := false
		for name in DirAccess.get_directories_at(path.get_base_dir()):
			archived_claim = archived_claim or name.begins_with("slot_1.json.abandoned-")
		check(archived_claim, "P1-02 abandoned claim directory retained")
	else:
		check(not concurrent.save_slot(1, _envelope(91)) and DirAccess.dir_exists_absolute(stale_claim), "P1-02 unknown liveness fails closed")

	# A temporary symlink is not an orphan file: reject it, don't read
	# or rename its target. Windows may deny symlink creation.
	var linked := _new_store("linked")
	path = _path(linked)
	check(linked.save_slot(1, _envelope(101)), "P1-02 prepare link safety fixture")
	var target := path.get_base_dir().path_join("do_not_touch")
	_write(target, "untouched target")
	var dir := DirAccess.open(path.get_base_dir())
	if dir.create_link(ProjectSettings.globalize_path(target), ProjectSettings.globalize_path(path + ".tmp")) == OK:
		check(not linked.save_slot(1, _envelope(102)) and not linked.archive_slot(1) and linked.load_slot(1).is_empty() and dir.is_link((path + ".tmp").get_file()) and FileAccess.get_file_as_string(target) == "untouched target", "P1-02 refuse symlink candidate without reading or altering target")
	else:
		skipped += 1
		print("SKIP: P1-02 symlink safety (platform/permissions do not allow creating test link)")

	print("CONTENT SAVE RECOVERY CHECKS: ", checks)
	print("CONTENT SAVE RECOVERY FAILED: ", failures)
	print("CONTENT SAVE RECOVERY SKIPPED: ", skipped)
	quit(0 if failures == 0 else 1)
