extends Node

## Lifecycle acceptance for the actual authored three-chapter campaign.
## Test-only fixture changes: seed, accelerated/headless map battle, guaranteed
## hit for explicit attack assertions, and low enemy HP after the save/reload
## check to exercise rout/seize boundaries. Never edits authored or generated
## resources. Not a blind playthrough or a balance assessment.
const CAMPAIGN := "res://scene/content/content_campaign.tscn"
const PACK := "nameless_banner"
const CH1 := "blank_banner"
const CH2 := "bridge_vigil"
const CH3 := "raise_the_flag"
const CODEC := preload("res://scripts/save_codec.gd")
var controller
var failures := 0
var checks := 0
var storage_root: String
var legacy_root: String
var legacy_sentinel: String
var legacy_original_root: String
var earned_xp_actor := ""
var deterministic_fixture := true
var recovery_fixture := false


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> bool:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("CONTENT CAMPAIGN INTEGRATION: " + message)
	return condition


func _wait_until(predicate: Callable, frames := 2400, skip := true) -> bool:
	for i in frames:
		if predicate.call():
			return true
		var bm := _bm()
		if bm != null and skip and bm.state == BattleManager.State.DIALOGUE:
			_press(bm, &"start")
		elif bm != null and bm.state == BattleManager.State.CANTO_MOVING:
			# Choose to finish the optional native post-action movement.
			_press(bm, &"no")
		# With --fixed-fps the main loop can advance thousands of virtual
		# frames before a real filesystem worker completes. During the
		# worker only, wait 2ms and use a separate elapsed-time watchdog.
		if is_instance_valid(controller) and controller._scan_thread != null:
			var deadline := Time.get_ticks_msec() + 30000
			while controller._scan_thread != null and Time.get_ticks_msec() < deadline:
				await get_tree().process_frame
				OS.delay_msec(2)
			if controller._scan_thread != null:
				return false
		await get_tree().process_frame
	return false


func _bm() -> BattleManager:
	if is_instance_valid(controller) and is_instance_valid(controller.current_level):
		return controller.current_level.battle_manager
	return null


func _level():
	return controller.current_level if is_instance_valid(controller) else null


func _actor(id: String) -> Unit:
	var level = _level()
	if not is_instance_valid(level):
		return null
	var value = level.actors.get(id)
	return value as Unit if is_instance_valid(value) and not value.is_queued_for_deletion() else null


func _action_event(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _press(bm: BattleManager, action: StringName) -> void:
	bm.handle_input(_action_event(action))


func _cursor_ready() -> bool:
	var bm := _bm()
	return is_instance_valid(bm) and not controller._operation_busy and bm.phase == 0 and bm.state == BattleManager.State.CURSOR and not bm.battle_over


func _playing(chapter: String) -> bool:
	var level = _level()
	return controller.state == "playing" and is_instance_valid(level) and level.chapter_id == chapter and _cursor_ready()


func _new_controller() -> bool:
	var scene := load(CAMPAIGN) as PackedScene
	if not check(scene != null, "production authored campaign scene loads"):
		return false
	controller = scene.instantiate()
	controller.pack_id = PACK
	controller.storage_root = storage_root
	controller.automated_test = true
	add_child(controller)
	return await _wait_until(func(): return controller.state == "title")


func _title_button(label: String) -> bool:
	if not is_instance_valid(controller):
		return false
	# Activate the actual displayed Button.signal used by keyboard/mouse.
	for control in controller.find_children("*", "Button", true, false):
		var button := control as Button
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false


func _dispose_controller() -> void:
	if is_instance_valid(controller):
		controller.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	AudioManager.stop_bgm(0.0, true)
	AudioManager.stop_env(0.0)
	for node in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		var player := node as AudioStreamPlayer
		player.stop()
		player.stream = null
	await get_tree().create_timer(0.1, true, false, true).timeout
	controller = null


func _native_move(actor: Unit, destination: Vector2i) -> bool:
	var bm := _bm()
	if not is_instance_valid(actor) or bm == null or not _cursor_ready() or actor.has_acted or actor.team != 0:
		return false
	bm.cursor.set_cell(actor.cell)
	_press(bm, &"yes")
	if bm.state != BattleManager.State.UNIT_SELECTED or bm.selected_unit != actor or not bm.move_range.has(destination):
		return false
	bm.cursor.set_cell(destination)
	_press(bm, &"yes")
	return await _wait_until(func(): return is_instance_valid(actor) and bm.state == BattleManager.State.ACTION_MENU and actor.cell == destination, 1800)


func _command(label: String) -> bool:
	var bm := _bm()
	if bm == null or bm.state != BattleManager.State.ACTION_MENU or not label in bm.commands._extra_actions:
		return false
	# Same dynamic index and callback consumed by the real menu's confirm key.
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.find(label))
	return true


func _standby() -> bool:
	var bm := _bm()
	if bm == null or bm.state != BattleManager.State.ACTION_MENU:
		return false
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.size() + 1)
	return await _wait_until(func(): return controller.state != "playing" or _cursor_ready() or (is_instance_valid(bm) and bm.phase != 0), 1800)


func _map_menu_index(index: int) -> bool:
	var level = _level()
	if not _cursor_ready():
		return false
	# Route through Level._unhandled_input, including native MapMenu selection.
	level._unhandled_input(_action_event(&"start"))
	if not level.system_ui.map_menu.is_active():
		return false
	for i in index:
		level._unhandled_input(_action_event(&"ui_down"))
	level._unhandled_input(_action_event(&"yes"))
	return true


func _end_turn() -> bool:
	var bm := _bm()
	if bm == null:
		return false
	var turn := bm.turn
	if _cursor_ready() and not _map_menu_index(0):
		return false
	return await _wait_until(func(): return controller.state != "playing" or (_cursor_ready() and _bm().turn > turn), 4200)


func _living(team: int) -> Array[Unit]:
	var result: Array[Unit] = []
	var bm := _bm()
	if bm == null:
		return result
	for actor: Unit in bm.units:
		if is_instance_valid(actor) and not actor.is_queued_for_deletion() and actor.hp > 0 and actor.team == team and actor.carried_by == null:
			result.append(actor)
	result.sort_custom(func(a: Unit, b: Unit): return String(a.unit_id) < String(b.unit_id))
	return result


func _reachable(actor: Unit) -> Array[Vector2i]:
	var bm := _bm()
	var cells: Array[Vector2i] = []
	var range_cells := Pathfinder.get_move_range(bm.tile_map, actor.cell, actor.get_effective_move(), actor.move_table, bm.get_blocked_cells(actor))
	for cell in range_cells:
		if Pathfinder.can_stop_at(actor, cell, bm.units):
			cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(actor.cell) < b.distance_squared_to(actor.cell) or (a.distance_squared_to(actor.cell) == b.distance_squared_to(actor.cell) and (a.x < b.x or (a.x == b.x and a.y < b.y))))
	return cells


func _attack_choice(actor: Unit, enemies: Array[Unit]) -> Dictionary:
	if actor.current_weapon == null:
		return {}
	for cell in _reachable(actor):
		var targets := actor.get_attack_range_for_weapon(_bm().tile_map, [cell], actor.current_weapon)
		for enemy in enemies:
			if enemy.cell in targets:
				return {"cell": cell, "enemy": enemy}
	return {}


func _move_closer(actor: Unit, target: Vector2i) -> bool:
	var destination := actor.cell
	var best_distance: int = abs(destination.x - target.x) + abs(destination.y - target.y)
	for cell in _reachable(actor):
		var distance: int = abs(cell.x - target.x) + abs(cell.y - target.y)
		if distance < best_distance:
			best_distance = distance
			destination = cell
	return await _native_move(actor, destination) and await _standby()


func _attack(actor: Unit, target: Unit, destination: Vector2i) -> bool:
	if not await _native_move(actor, destination) or not _command("攻击"):
		return false
	var bm := _bm()
	if bm.state == BattleManager.State.WEAPON_SELECT:
		_press(bm, &"yes")
	if bm.state != BattleManager.State.TARGET_SELECT or not target.cell in bm.commands._target_cells:
		return false
	for i in bm.commands._target_cells.size():
		if bm.cursor.cell == target.cell:
			break
		_press(bm, &"ui_right")
	if bm.cursor.cell != target.cell or actor.current_weapon == null:
		return false
	bm.commands.update_forecast()
	# Explicit determinism only on test instance; restore hit before saving.
	var weapon: Weapon = actor.current_weapon
	var original_hit := weapon.hit
	if deterministic_fixture:
		weapon.hit = 1000
	_press(bm, &"yes")
	var ok := await _wait_until(func(): return controller.state != "playing" or _cursor_ready() or (is_instance_valid(bm) and (bm.phase != 0 or bm.battle_over)), 4200, false)
	if is_instance_valid(weapon):
		weapon.hit = original_hit
	if is_instance_valid(bm) and bm.battle_over:
		await _wait_until(func(): return controller.state != "playing", 4200)
	return ok


func _weapon_state(actor: Unit) -> Array:
	var items: Array = []
	for item: Item in actor.inventory:
		items.append([String(item.item_id), int(item.durability) if "durability" in item else -1])
	return [items, actor.inventory.find(actor.current_weapon)]


func _battle_signature() -> Dictionary:
	var signature := {}
	var bm := _bm()
	for actor: Unit in bm.units:
		if is_instance_valid(actor) and not actor.is_queued_for_deletion():
			signature[String(actor.unit_id)] = [actor.team, actor.cell, actor.hp, actor.max_hp, actor.lv, actor.exp, actor.has_acted, _weapon_state(actor), actor.weapon_xp.duplicate(true)]
	return signature


func _settle_phase() -> bool:
	if controller.state != "playing":
		return true
	var bm := _bm()
	if bm == null:
		return false
	if controller._operation_busy or bm.phase != 0 or bm.state != BattleManager.State.CURSOR:
		return await _wait_until(func(): return controller.state != "playing" or _cursor_ready(), 4200)
	return true


func _recruit_and_event() -> bool:
	var level = _level()
	var leader := _actor("he_xiu")
	var guide := _actor("jin_chuan")
	if not check(leader != null and guide != null and guide.team == 2, "chapter one begins with adjacent green recruit candidate"):
		return false
	if not check(await _native_move(leader, leader.cell) and _command("对话"), "native selection and Talk command trigger recruitment"):
		return false
	if not check(await _wait_until(func(): return _bm().state == BattleManager.State.ACTION_MENU or _cursor_ready()), "native dialogue returns to action"):
		return false
	if not check(guide.team == 0 and level.event_status.get("offer_the_road") == "completed" and level.story_event_flags.get("guide_joined", false), "real Talk converts team and records stable one-shot event/story flag"):
		return false
	if _bm().state == BattleManager.State.ACTION_MENU:
		check(not "对话" in _bm().commands._extra_actions, "completed Talk no longer offered")
		if not await _standby():
			return false
	var bag_count: int = leader.inventory.size()
	# Advance some allies by real movement, leave at least one to use the map's
	# End Turn button. First event arrives on the natural player turn 2.
	for id in ["mu_yan", "sang_tang"]:
		var actor := _actor(id)
		if actor != null and not actor.has_acted and _cursor_ready():
			if not await _move_closer(actor, Vector2i(7, 2)):
				return false
	if not check(await _end_turn(), "map End Turn runs native enemy phase into player turn two"):
		return false
	var bm := _bm()
	return check(bm != null and bm.turn == 2 and level.event_status.get("find_the_banner") == "completed" and level.story_event_flags.get("banner_signalled", false) and _actor("relay_a") != null and bm.units.has(_actor("relay_a")) and leader.inventory.size() == bag_count + 1, "turn-two native event reinforces once, awards medicine, and sets persistent flag")


func _combat_then_save() -> bool:
	# Find a normal legal attack by querying native ranges, moving between real
	# turns if necessary. A single explicit attack uses a deterministic hit.
	var battle_actor: Unit = null
	for iteration in 4:
		if not await _settle_phase() or controller.state != "playing":
			return false
		var enemies := _living(1)
		var round_before := _bm().turn
		if enemies.is_empty():
			return false
		for actor in _living(0):
			if actor.has_acted or actor.current_weapon == null:
				continue
			var choice := _attack_choice(actor, enemies)
			if not choice.is_empty():
				var before_xp := actor.lv * 100 + actor.exp
				var before_uses := actor.current_weapon.durability
				if not check(await _attack(actor, choice.enemy, choice.cell), "legal native combat executed"):
					return false
				if not check(is_instance_valid(actor) and actor.current_weapon != null and actor.current_weapon.durability < before_uses and actor.lv * 100 + actor.exp > before_xp, "native combat earned XP and consumed weapon durability"):
					return false
				battle_actor = actor
				break
		if battle_actor != null:
			break
		# No attack this round: use genuine movements, not teleportation.
		for actor in _living(0):
			if not actor.has_acted and _cursor_ready():
				if not await _move_closer(actor, enemies[0].cell):
					return false
		if not await _settle_phase():
			return false
		if _cursor_ready() and _bm().turn == round_before and not await _end_turn():
			return false
	if not check(battle_actor != null and _cursor_ready(), "stable player cursor with completed native action for mid-battle save"):
		return false
	var before := _battle_signature()
	var before_turn := _bm().turn
	var before_events: Dictionary = _level().event_status.duplicate(true)
	var before_flags: Dictionary = _level().story_event_flags.duplicate(true)
	var before_chapter_flags: Dictionary = _level().chapter_event_flags.duplicate(true)
	var actor_id := String(battle_actor.unit_id)
	earned_xp_actor = actor_id
	if not check(_map_menu_index(1), "actual map menu Save option selected") or not check(await _wait_until(func(): return _cursor_ready()), "save notice closes to player cursor"):
		return false
	var saved: Dictionary = controller.current_envelope
	if not check(saved.get("state") == "battle" and saved.get("chapter_id") == CH1, "campaign save writes battle envelope rather than legacy slot"):
		return false
	var save_path := storage_root.path_join(PACK).path_join("slot_1.json")
	var wrapper: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not check(wrapper is Dictionary and wrapper.get("slot") == 1 and wrapper.get("payload") is String and wrapper.get("sha256") == wrapper.payload.sha256_text(), "save file exists on disk with expected isolated checksum wrapper"):
		return false
	var on_disk: Variant = JSON.parse_string(wrapper.payload)
	if not check(on_disk is Dictionary and on_disk.get("state") == "battle" and on_disk.get("chapter_id") == CH1 and on_disk.get("event_status") == before_events, "disk payload contains current chapter and stable event IDs"):
		return false
	var recovery_backup_bytes := ""
	if recovery_fixture:
		# A second native Save rotates the exact current battle into the
		# backup. Simulate interrupted IO only in the isolated test slot.
		if not check(_map_menu_index(1) and await _wait_until(func(): return _cursor_ready()), "P1-01 second native Save creates recoverable battle backup"):
			return false
		recovery_backup_bytes = FileAccess.get_file_as_string(save_path + ".bak")
		if not check(not recovery_backup_bytes.is_empty(), "P1-01 compatible battle backup exists"):
			return false
		for record in [[save_path, "{P61 damaged primary"], [save_path + ".tmp", "P61 interrupted primary"], [save_path + ".bak.tmp", "P61 interrupted backup"]]:
			var interrupted := FileAccess.open(record[0], FileAccess.WRITE)
			if interrupted == null:
				return false
			interrupted.store_string(record[1])
			interrupted.close()
	if not await _restart_and_continue(CH1, recovery_fixture):
		return false
	var restored := _battle_signature()
	if not check(_bm().turn == before_turn and restored == before and restored.has(actor_id), "fresh controller Continue restores turn, units, HP/XP, acted state, equipment, durability and weapon XP exactly"):
		return false
	var level = _level()
	if not check(level.event_status == before_events and level.story_event_flags == before_flags and level.chapter_event_flags == before_chapter_flags, "stable event IDs and chapter/story flags restore exactly"):
		return false
	if recovery_fixture:
		if not check(_map_menu_index(1) and await _wait_until(func(): return _cursor_ready()), "P1-01 restored campaign accepts actual map Save"):
			return false
		var saved_after_recovery: Dictionary = controller.store.load_slot(1)
		if not check(saved_after_recovery.get("state") == "battle" and not controller.store.recovered_backup and FileAccess.get_file_as_string(save_path + ".bak") == recovery_backup_bytes, "P1-01 primary now readable and original recovery backup retained"):
			return false
		var retained: Array[String] = []
		for file_name in DirAccess.get_files_at(save_path.get_base_dir()):
			if file_name.begins_with(save_path.get_file() + ".") and file_name not in [save_path.get_file() + ".tmp", save_path.get_file() + ".bak.tmp"]:
				retained.append(FileAccess.get_file_as_string(save_path.get_base_dir().path_join(file_name)))
		if not check("{P61 damaged primary" in retained and "P61 interrupted primary" in retained and "P61 interrupted backup" in retained, "P1-01/02 preserve all damaged/interrupted writes byte for byte"):
			return false
		if not await _restart_and_continue(CH1):
			return false
		if not check(_battle_signature() == before and _bm().turn == before_turn, "P1-01 second restart reads recovered primary battle exactly"):
			return false
		level = _level()
	var count := _bm().units.size()
	var bag := _actor("he_xiu").inventory.size()
	await _bm().phases._run_map_events()
	if not check(_bm().units.size() == count and _actor("he_xiu").inventory.size() == bag and level.event_status == before_events, "same-turn event recheck after reload does not duplicate reinforcement/reward"):
		return false
	if recovery_fixture:
		# Exercise chapter completion as the *first* write following
		# recovery. The following native rout must persist chapter two
		# rather than entering the controller's save-error menu.
		var damaged_again := FileAccess.open(save_path, FileAccess.WRITE)
		if damaged_again == null:
			return false
		damaged_again.store_string("{P61 damage before chapter clear")
		damaged_again.close()
		if not await _restart_and_continue(CH1, true):
			return false
		if not check(_battle_signature() == before and controller.store.recovered_backup, "P1-01 recovered battle will progress directly via chapter victory, without manual Save"):
			return false
	return true


func _restart_and_continue(chapter: String, expect_recovery := false) -> bool:
	await _dispose_controller()
	if not check(await _new_controller(), "fresh authored title/controller after scene disposal"):
		return false
	if not check(_title_button("继续"), "title Continue button selects standalone persisted campaign"):
		return false
	if expect_recovery:
		if not check(controller.state == "confirm_recovery" and controller.store.recovered_backup and _title_button("继续恢复"), "P1-01 title warns of fallback and user confirms recovery"):
			return false
	return check(await _wait_until(func(): return _playing(chapter), 4200), "Continue restores requested authored chapter")


func _rout() -> bool:
	# Test-only terminal fixture after meaningful combat/save verification.
	# Keep native move, attack, durability, enemy phases and objective callbacks.
	for iteration in 12:
		if controller.state == "chapter_complete":
			return check(true, "native chapter-one rout reaches chapter-complete menu")
		if not await _settle_phase() or controller.state != "playing":
			continue
		if deterministic_fixture:
			for enemy in _living(1):
				enemy.hp = 1
				enemy.update_hp_bar()
		var turn := _bm().turn
		for actor in _living(0):
			if controller.state != "playing" or not _cursor_ready() or _bm().turn != turn:
				break
			if actor.has_acted:
				continue
			var enemies := _living(1)
			if enemies.is_empty():
				break
			var choice := _attack_choice(actor, enemies)
			if not choice.is_empty():
				if not await _attack(actor, choice.enemy, choice.cell):
					return false
			elif not await _move_closer(actor, enemies[0].cell):
				return false
		if controller.state == "chapter_complete":
			continue
		if not await _settle_phase():
			return false
		if controller.state == "playing" and _cursor_ready() and _bm().turn == turn and not await _end_turn():
			return false
	return check(controller.state == "chapter_complete", "native rout reaches chapter-complete menu within watchdog")


func _next_chapter(chapter: String) -> bool:
	var checkpoint: Dictionary = controller.current_envelope.duplicate(true)
	if not check(checkpoint.get("state") == "chapter_start" and checkpoint.get("chapter_id") == chapter and checkpoint.get("event_status", {}).is_empty(), "chapter clear persisted next chapter checkpoint and reset chapter event statuses"):
		return false
	if not check(_title_button("下一章"), "chapter completion menu advances campaign"):
		return false
	if not check(await _wait_until(func(): return _playing(chapter), 4200), "next authored chapter reaches native player cursor"):
		return false
	var carried := 0
	var carried_earned := false
	for id in checkpoint.roster:
		var actor := _actor(id)
		if actor == null or actor.team != 0:
			continue
		var previous: Dictionary = checkpoint.roster[id]
		var actual: Dictionary = CODEC.unit_state(actor)
		if not check(actor.lv == int(previous.fields.lv) and actor.exp == int(previous.fields.exp) and actor.max_hp == int(previous.fields.max_hp) and actual.inventory.slice(0, previous.inventory.size()) == previous.inventory and actual.equipped == previous.equipped, "cross-chapter XP, growth, owned inventory and durability carried for " + id):
			return false
		carried += 1
		carried_earned = carried_earned or id == earned_xp_actor
	return check(carried > 0 and (chapter != CH2 or carried_earned), "persistent roster includes character that earned XP in native combat")



func _survive() -> bool:
	var level = _level()
	var rules = _bm().chapter_rules
	if not check(level.chapter_data.objectives.victory == "survive" and int(level.chapter_data.objectives.rounds) == 3, "chapter two authored survive-three objective"):
		return false
	if not check(level.story_event_flags.get("banner_signalled", false) and level.event_status.get("carry_the_banner") == "completed" and _actor("jin_chuan") != null and _actor("jin_chuan").team == 0, "story flag and optional recruited party carry into chapter two; opening reward event executes"):
		return false
	# Three genuine enemy/ally rounds via the map menu. No HP injection or
	# direct objective progress calls. Survive is gated by completed rounds.
	for round in range(1, 4):
		if not check(_cursor_ready() and _bm().turn == round and int(rules.progress.rounds_completed) == round - 1, "survive round %d not completed prematurely" % round):
			return false
		if not check(await _end_turn(), "native End Turn and AI complete survive round %d" % round):
			return false
		if round < 3 and not check(controller.state == "playing", "survive objective has not cleared before threshold"):
			return false
	return check(controller.state == "chapter_complete", "third completed native round triggers survive victory")


func _seize() -> bool:
	var level = _level()
	var target := Vector2i(int(level.chapter_data.objectives.cell[0]), int(level.chapter_data.objectives.cell[1]))
	if not check(level.chapter_data.objectives.victory == "seize" and target == Vector2i(7, 3) and _actor("jin_chuan") != null, "chapter three authored seize tile and carried recruit"):
		return false
	# Target command is absent off the seize cell, present only after legal
	# native move. Use weakened test enemy HP solely to simplify blockers.
	for iteration in 12:
		if controller.state == "cleared":
			return check(true, "native seize command reaches campaign ending")
		if not await _settle_phase() or controller.state != "playing":
			continue
		if deterministic_fixture:
			for enemy in _living(1):
				enemy.hp = 1
				enemy.update_hp_bar()
		var turn := _bm().turn
		for actor in _living(0):
			if controller.state != "playing" or not _cursor_ready() or _bm().turn != turn:
				break
			if actor.has_acted:
				continue
			if actor.cell != target:
				check(_bm().chapter_rules.command_at(actor).is_empty(), "seize unavailable to actor away from objective tile")
			if target in _reachable(actor):
				if not check(await _native_move(actor, target) and _command("占领"), "legal native move opens and confirms seize command"):
					return false
				if not check(await _wait_until(func(): return controller.state != "playing", 4200), "seize objective completes after native action finalizer"):
					return false
				return check(controller.state == "cleared", "seize victory reaches authored campaign ending")
			var choice := _attack_choice(actor, _living(1))
			if not choice.is_empty():
				if not await _attack(actor, choice.enemy, choice.cell):
					return false
			elif not await _move_closer(actor, target):
				return false
		if not await _settle_phase():
			return false
		if controller.state == "playing" and _cursor_ready() and _bm().turn == turn and not await _end_turn():
			return false
	return check(controller.state == "cleared", "native seize reaches ending within watchdog")


func _run() -> void:
	var test_seed := int(OS.get_environment("LOST_QA_SEED")) if OS.get_environment("LOST_QA_SEED").is_valid_int() else 20261226
	seed(test_seed)
	recovery_fixture = OS.get_environment("LOST_QA_RECOVERY") == "1"
	print("CONTENT CAMPAIGN INTEGRATION SEED: ", test_seed, " recovery=", recovery_fixture)
	deterministic_fixture = OS.get_environment("LOST_QA_NATURAL") != "1"
	print("CONTENT CAMPAIGN INTEGRATION MODE: ", "lifecycle fixture" if deterministic_fixture else "natural legal move/combat policy (no hit/HP override)")
	Engine.time_scale = 6.0
	Global.map_battle_enabled = true
	# Unique test-only roots avoid deleting or overwriting any real save files.
	var suffix := str(int(Time.get_unix_time_from_system())) + "_" + str(Time.get_ticks_usec())
	storage_root = "res://tests/.runtime_saves/p6_integration_" + suffix
	legacy_root = "res://tests/.runtime_saves/p6_legacy_guard_" + suffix
	legacy_original_root = SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = legacy_root
	DirAccess.make_dir_recursive_absolute(legacy_root)
	legacy_sentinel = legacy_root.path_join("save_slot_1.json")
	var sentinel := FileAccess.open(legacy_sentinel, FileAccess.WRITE)
	if sentinel != null:
		sentinel.store_string("P6 isolated legacy guard; must remain unchanged")
		sentinel.close()
	var legacy_hash := FileAccess.get_sha256(legacy_sentinel)
	var result := await _exercise()
	var guard_root := storage_root.path_join(PACK).path_join("legacy_disabled")
	check(not legacy_hash.is_empty() and FileAccess.get_sha256(legacy_sentinel) == legacy_hash and DirAccess.get_files_at(legacy_root).size() == 1 and (not DirAccess.dir_exists_absolute(guard_root) or DirAccess.get_files_at(guard_root).is_empty()), "campaign leaves isolated legacy slot byte-for-byte unchanged and writes no guarded legacy slot")
	await _dispose_controller()
	SaveManagerClass.storage_directory = legacy_original_root
	Engine.time_scale = 1.0
	if not result:
		failures += 1
	print("CONTENT CAMPAIGN INTEGRATION CHECKS: ", checks)
	if failures == 0:
		print("CONTENT CAMPAIGN INTEGRATION ALL PASSED")
	else:
		print("CONTENT CAMPAIGN INTEGRATION FAILED: ", failures)
	get_tree().quit(0 if failures == 0 else 1)


func _exercise() -> bool:
	if not check(await _new_controller(), "actual campaign title displayed"):
		return false
	if not check(_title_button("新游戏"), "title New button creates authored campaign"):
		return false
	if not check(await _wait_until(func(): return _playing(CH1), 4200), "new game enters chapter one after native opening dialogue"):
		return false
	if not await _recruit_and_event():
		return false
	if not await _combat_then_save():
		return false
	if not await _rout() or not await _next_chapter(CH2):
		return false
	if not await _survive() or not await _next_chapter(CH3):
		return false
	if not await _seize():
		return false
	if not check(controller.current_envelope.get("state") == "cleared", "campaign ending persists a cleared save"):
		return false
	await _dispose_controller()
	if not await _new_controller():
		return false
	if not check(_title_button("继续"), "final Continue button opens completed campaign state"):
		return false
	return check(await _wait_until(func(): return controller.state == "cleared"), "fresh title Continue restores ending, not legacy campaign")
