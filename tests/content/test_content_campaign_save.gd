extends "res://tests/test_case.gd"

const STORE := preload("res://scripts/content/content_campaign_store.gd")
const SNAP := preload("res://scripts/content/content_campaign_snapshot.gd")
const LEVEL_SCENE := preload("res://tests/content/content_event_experiment_level.tscn")
const PACK_ID := "nameless_banner_demo"
const CHAPTER := "first_watch"
const NEXT := "second_watch"
const GENERATED_PATH := "res://tests/.runtime_saves/content_build/" + PACK_ID + "/.lost-content-build.json"
var failures := 0
var checks := 0
var context: Dictionary
var store: STORE


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("CONTENT CAMPAIGN SAVE: " + message)


func _wait_until(predicate: Callable, frames := 1800) -> bool:
	for i in frames:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false


func _fixture():
	var level := LEVEL_SCENE.instantiate()
	level.automated_test = true
	add_child(level)
	if not await _wait_until(func(): return is_instance_valid(level.battle_manager) and level.battle_manager.state == BattleManager.State.CURSOR):
		check(false, "preview fixture enters player cursor")
		return null
	return level


func _dispose(level: Node) -> void:
	level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _run() -> void:
	Engine.time_scale = 6.0
	var identity := FileAccess.get_sha256(GENERATED_PATH)
	context = {"pack_id": PACK_ID, "campaign_identity": identity, "chapter_id": CHAPTER, "schema_version": 1}
	var directory := "res://tests/.runtime_saves/content_save_" + str(Time.get_ticks_usec())
	store = STORE.new(PACK_ID, identity, [CHAPTER, NEXT], directory)
	var initial := SNAP.new_game(context)
	check(initial.state == "chapter_start" and store.save_slot(1, initial), "new content slot writes independent chapter_start")
	var initial_read := store.load_slot(1)
	check(initial_read.get("state") == initial.state and initial_read.get("chapter_id") == initial.chapter_id and initial_read.get("gold") == initial.gold and store.has_slot(1), "new chapter_start round-trips from physical slot")
	check(not store.save_slot(0, initial) and not STORE.new("../escape", identity, [CHAPTER], directory).save_slot(1, initial), "invalid slot and traversal pack ID fail")
	var path := directory.path_join(PACK_ID).path_join("slot_1.json")
	var initial_bytes := FileAccess.get_file_as_string(path)
	var envelope := store.load_slot(1)
	envelope.gold = 123
	check(store.save_slot(1, envelope) and FileAccess.get_file_as_string(path + ".bak") == initial_bytes, "second write rotates valid previous checkpoint backup")
	check(store.load_slot(1).gold == 123, "updated primary round-trips")
	var incompatible := STORE.new(PACK_ID, "b".repeat(64), [CHAPTER, NEXT], directory)
	var changed := envelope.duplicate(true)
	changed.campaign_identity = "b".repeat(64)
	var before := FileAccess.get_file_as_string(path)
	check(incompatible.load_slot(1).is_empty() and "incompatible" in incompatible.last_error and not incompatible.save_slot(1, changed) and FileAccess.get_file_as_string(path) == before, "changed build rejects both load and overwrite; old bytes preserved")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ damaged")
	file.close()
	var backup_read := store.load_slot(1)
	check(backup_read.get("state") == initial.state and backup_read.get("chapter_id") == initial.chapter_id and backup_read.get("gold") == initial.gold and store.recovered_backup, "corrupt primary recovers valid backup without altering corrupt bytes")
	check(FileAccess.get_file_as_string(path) == "{ damaged", "read-only backup recovery leaves corrupt primary untouched")
	check(store.save_slot(1, initial) and not store.load_slot(1).is_empty(), "compatible recovered backup restores writable checkpoint")
	check(store.archive_slot(1) and not store.has_slot(1) and store.save_slot(1, initial), "explicit archive preserves old checkpoint and frees slot for new game")

	var level = await _fixture()
	if level != null:
		var bm: BattleManager = level.battle_manager
		var lin: Unit = level.actors["lin_1"]
		var hidden: Unit = level.hidden_actors["guard_2"]
		check(SNAP.can_save(level), "player cursor is checkpoint-safe")
		bm.state = BattleManager.State.ENEMY_TURN
		check(not SNAP.can_save(level) and SNAP.capture(level, context).is_empty(), "enemy turn cannot be saved")
		bm.state = BattleManager.State.CURSOR
		lin.hp = 12
		lin.exp = 45
		lin.current_weapon.durability = 31
		SaveManager.party_funds.gold = 287
		var saved := SNAP.capture(level, context)
		check(not saved.is_empty(), "captures native battle state")
		if not saved.is_empty():
			check(saved.native_snapshot.get("events") == null and saved.event_status.has("watch_reinforcement"), "event status stable ID; no native positional bool array")
			check(store.save_slot(1, saved), "battle checkpoint writes to isolated slot: " + store.last_error)
			var restored := store.load_slot(1)
			check(not restored.is_empty(), "loads validated battle payload: " + store.last_error)
			lin.hp = 3
			lin.exp = 1
			lin.current_weapon.durability = 2
			SaveManager.party_funds.gold = 1
			check(SNAP.restore(level, restored), "native battle restore succeeds")
			check(lin.hp == 12 and lin.exp == 45 and lin.current_weapon.durability == 31 and SaveManager.party_funds.gold == 287, "growth / HP / equipped item durability and shared gold restored")
			check(lin.current_weapon == lin.inventory[0] and hidden == level.hidden_actors["guard_2"], "inventory identity and hidden actor references restored")
			var malicious := restored.duplicate(true)
			malicious.native_snapshot.units[0].fields.class_data = {"_resource": "res://scripts/battle_manager.gd"}
			check(not store.save_slot(2, malicious) and not SNAP.restore(level, malicious), "malicious resource binding denied before decode")
			malicious = restored.duplicate(true)
			malicious.native_snapshot.units[0].scene = "res://scene/ui/title_screen.tscn"
			check(not SNAP.restore(level, malicious), "malicious scene denied")
			bm.phases.start_player_phase()
			check(await _wait_until(func(): return bm.state == BattleManager.State.DIALOGUE), "native turn 2 event enters dialogue")
			check(SNAP.capture(level, context).is_empty(), "native dialogue/event in-progress cannot be saved")
			var skip := InputEventAction.new()
			skip.action = &"start"
			skip.pressed = true
			bm.handle_input(skip)
			check(await _wait_until(func(): return bm.state == BattleManager.State.CURSOR), "native dialogue skip completes event")
			var post := SNAP.capture(level, context)
			check(not post.is_empty() and post.event_status.get("watch_reinforcement") == "completed", "stable completed event captured")
			if not post.is_empty():
				check(store.save_slot(1, post), "post-event checkpoint physically writes")
				var from_disk := store.load_slot(1)
				var count := lin.inventory.size()
				var fresh = await _fixture()
				if fresh != null:
					check(SNAP.restore(fresh, from_disk), "fresh native level restores post-event state")
					check(fresh.event_status.get("watch_reinforcement") == "completed" and fresh.battle_manager.phases.map_events[0].done, "stable event status reconstructs MapEvent.done")
					var fresh_lin: Unit = fresh.actors["lin_1"]
					await fresh.battle_manager.phases._run_map_events()
					check(fresh_lin.inventory.size() == count and fresh.battle_manager.units.size() == 3, "read-after-event cannot duplicate reward or reinforcement")
					await _dispose(fresh)
				# Reusing same authored fixture to verify next chapter placement
				# continuity independent of prior cell/turn/inventory state.
				context.roster = post.roster
				check(SNAP.next_chapter(level, context, NEXT).is_empty(), "cannot advance unfinished battle")
				bm.battle_over = true
				level.result = 1
				var next := SNAP.next_chapter(level, context, NEXT)
				check(not next.is_empty() and next.state == "chapter_start" and next.chapter_id == NEXT and next.native_snapshot.is_empty(), "next chapter envelope omits battle runtime state")
				if not next.is_empty():
					check(next.roster.has("lin_1") and next.event_status.is_empty() and next.chapter_flags.is_empty(), "stable roster retained; chapter flags/events cleared")
					var entry = await _fixture()
					if entry != null:
						entry.chapter_id = NEXT
						var start: Vector2i = entry.actors["lin_1"].cell
						check(SNAP.restore(entry, next), "chapter-start restore applies roster")
						var entrant: Unit = entry.actors["lin_1"]
						check(entrant.cell == start and not entrant.has_acted and entrant.hp == entrant.max_hp and entrant.exp == 45 and entrant.inventory.size() == count, "new authored cell/team retained, HP/turn reset and XP/items inherited")
						await _dispose(entry)
		await _dispose(level)
	# Stop test-only audio voices and let the audio server release streams.
	AudioManager.stop_bgm(0.0, true)
	AudioManager.stop_env(0.0)
	for voice in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		voice.stop()
		voice.stream = null
	Engine.time_scale = 1.0
	await get_tree().process_frame
	OS.delay_msec(100)
	await get_tree().process_frame
	print("CONTENT CAMPAIGN SAVE CHECKS: ", checks)
	if failures == 0:
		print("CONTENT CAMPAIGN SAVE ALL PASSED")
	else:
		print("CONTENT CAMPAIGN SAVE FAILED: ", failures)
	quit(0 if failures == 0 else 1)
