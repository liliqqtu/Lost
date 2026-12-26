extends Node
## P5 independent authored-pack acceptance test. Supply the same strict ID pair
## as preview.py; this test reads no source JSON and does not know character IDs.
const PREVIEW := preload("res://tests/content/content_event_experiment_level.tscn")
var failures := 0
var checks := 0


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("P5 CONTENT: " + message)


func _wait_until(predicate: Callable) -> bool:
	for index in 1800:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false


func _confirm(bm: BattleManager) -> void:
	var action := InputEventAction.new()
	action.action = &"yes"
	action.pressed = true
	bm.handle_input(action)


func _run() -> void:
	Engine.time_scale = 6.0
	Global.map_battle_enabled = true
	var level = PREVIEW.instantiate()
	level.automated_test = true
	add_child(level)
	var bm: BattleManager = level.battle_manager
	if not await _wait_until(func(): return bm.state == BattleManager.State.CURSOR):
		check(false, "native player turn starts")
		_finish(level)
		return
	var data: Dictionary = level.chapter_data
	var rows: Array = data.cells
	var width: int = rows[0].size()
	var height: int = rows.size()
	print("P5 NATIVE CHAPTER: ", level.pack_id, "/", level.chapter_id, " ", width, "x", height)
	check(level.tile_map.get_used_rect() == Rect2i(0, 0, width, height), "native map bounds match selected compiled descriptor")
	for y in height:
		for x in width:
			var entry: Array = rows[y][x]
			var cell := Vector2i(x, y)
			check(level.tile_map.get_cell_source_id(cell) == int(entry[0]) and level.tile_map.get_cell_atlas_coords(cell) == Vector2i(int(entry[1]), int(entry[2])) and level.tile_map.get_cell_alternative_tile(cell) == int(entry[3]), "real tile matches descriptor at %d,%d" % [x, y])
	var visible_count := 0
	var player_count := 0
	var first: Unit
	for placement in data.units:
		var cell := Vector2i(int(placement.cell[0]), int(placement.cell[1]))
		var actor: Unit = level.actors.get(placement.id)
		check(is_instance_valid(actor) and actor.cell == cell and actor.team == int(placement.team) and actor.unit_id == StringName(placement.id), "native actor identity/team/cell matches " + placement.id)
		if not is_instance_valid(actor):
			continue
		if not placement.hidden:
			visible_count += 1
			check(actor.visible and bm.units.has(actor), "visible instance registered " + placement.id)
			if actor.team == 0:
				player_count += 1
				if first == null:
					first = actor
		else:
			check(not actor.visible and not bm.units.has(actor), "hidden reinforcement registered only after event " + placement.id)
	print("P5 NATIVE ROSTER: ", visible_count, " visible; ", data.units.size() - visible_count, " hidden")
	check(bm.units.size() == visible_count and bm.phases.map_events.size() == data.events.size(), "native active roster and event registrations match descriptor")
	check(first != null and bm.turn == 1 and bm.phase == 0 and bm.cursor.cell == first.cell, "production player turn and cursor are ready")
	check(SaveManagerClass.storage_directory == level.ISOLATED_SAVE_DIR and not bm.save_requested.is_connected(level.system_ui.save_game) and not level.system_ui.map_menu.save_selected.is_connected(level.system_ui.save_game), "isolated storage and campaign saves disabled")
	check(not bm.return_to_title_requested.is_connected(level.system_ui.prompt_return_to_title) and not bm.defeat_occurred.is_connected(level.system_ui.prompt_defeat) and not level.system_ui.map_menu.weather_selected.is_connected(level.system_ui._open_weather), "legacy title/defeat/weather persistence disabled")
	# The second independent example has multiple blue units. Test one real
	# complete move/wait action before AI turn can begin.
	if first != null and player_count >= 2:
		bm.cursor.set_cell(first.cell)
		_confirm(bm)
		check(bm.state == BattleManager.State.UNIT_SELECTED and bm.selected_unit == first, "native confirm selects a new authored character")
		var destination := first.cell
		for candidate in bm.move_range:
			if candidate != first.cell and Pathfinder.can_stop_at(first, candidate, bm.units):
				destination = candidate
				break
		check(destination != first.cell, "new map exposes a real legal move")
		if destination != first.cell:
			bm.cursor.set_cell(destination)
			_confirm(bm)
			if await _wait_until(func(): return bm.state == BattleManager.State.ACTION_MENU):
				check(first.cell == destination and first.position == Vector2(destination) * Global.TILE_SIZE, "native animated move settles at descriptor-derived legal tile")
				bm.commands._on_menu_confirmed(bm.commands._extra_actions.size() + 1)
				check(first.has_acted and bm.selected_unit == null and bm.state == BattleManager.State.CURSOR and bm.phase == 0, "native Wait action finalizes while another blue unit can act")
			else:
				check(false, "native movement reaches action menu")
	else:
		check(false, "this independent acceptance fixture needs at least two visible blue units")
	_finish(level)


func _finish(level: Node) -> void:
	level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	# Explicitly release headless audio ownership on abrupt test teardown.
	AudioManager.stop_bgm(0.0, true)
	AudioManager.stop_env(0.0)
	for node in AudioManager.find_children("*", "AudioStreamPlayer", true, false):
		var player := node as AudioStreamPlayer
		player.stop()
		player.stream = null
	# --fixed-fps can finish the simulation faster than the threaded audio
	# backend. Allow a short actual wall-clock drain, not simulated time.
	var drain_until := Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < drain_until:
		await get_tree().process_frame
	print("P5 CONTENT CHECKS: ", checks)
	print("P5 CONTENT ALL PASSED" if failures == 0 else "P5 CONTENT FAILED")
	get_tree().quit(0 if failures == 0 else 1)
