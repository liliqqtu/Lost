extends Node

## Drives production BattleManager selection, movement, combat menus, attack,
## XP/action finalization and AI phase. The isolated fixture bypasses only
## campaign save/title and not-yet-implemented P4 event execution.
const LEVEL_SCENE := preload("res://tests/content/content_experiment_level.tscn")
var failures := 0
var checks := 0


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("CONTENT EXPERIMENT: " + message)
	else:
		print("PASS: ", message)


func _wait_until(predicate: Callable, frames := 1800) -> bool:
	for index in frames:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false


func _press(bm: BattleManager, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	bm.handle_input(event)


func _attack(bm: BattleManager, lin: Unit, guard: Unit, destination: Vector2i) -> bool:
	bm.cursor.set_cell(lin.cell)
	_press(bm, &"yes")
	check(bm.state == BattleManager.State.UNIT_SELECTED and bm.selected_unit == lin, "native confirm selects authored player")
	check(destination in bm.move_range, "native movement range includes desired cell")
	if destination not in bm.move_range:
		return false
	bm.cursor.set_cell(destination)
	_press(bm, &"yes")
	if not await _wait_until(func(): return bm.state == BattleManager.State.ACTION_MENU):
		check(false, "native movement reaches action menu")
		return false
	check(lin.cell == destination and lin.position == Vector2(destination) * Global.TILE_SIZE, "native animated movement updates cell and pixel position")
	check("攻击" in bm.commands._extra_actions, "native action menu offers attack on adjacent hostile")
	if not ("攻击" in bm.commands._extra_actions):
		return false
	# Use the production action-menu dispatch with its dynamically generated
	# index, then real confirm inputs for weapon and target.
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.find("攻击"))
	check(bm.state == BattleManager.State.WEAPON_SELECT, "production weapon selection entered")
	_press(bm, &"yes")
	check(bm.state == BattleManager.State.TARGET_SELECT and bm.cursor.cell == guard.cell, "production target selection and forecast target are correct")
	if bm.state != BattleManager.State.TARGET_SELECT:
		return false
	bm.commands.update_forecast()
	_press(bm, &"yes")
	return true


func _finish() -> void:
	print("CONTENT EXPERIMENT CHECKS: %d" % checks)
	if failures == 0:
		print("CONTENT EXPERIMENT ALL PASSED")
	else:
		print("CONTENT EXPERIMENT FAILED: %d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _run() -> void:
	seed(20261226)
	Engine.time_scale = 6.0
	Global.map_battle_enabled = true
	var level = LEVEL_SCENE.instantiate()
	level.automated_test = true
	add_child(level)
	var bm: BattleManager = level.battle_manager
	if not await _wait_until(func(): return bm.state == BattleManager.State.CURSOR):
		check(false, "production start flow returns control")
		_finish()
		return
	check(bm.turn == 1 and bm.phase == 0, "production player turn 1 begins")
	check(level.tile_map.get_used_rect() == Rect2i(0, 0, 5, 5), "compiled native TileMapLayer has authored 5x5 bounds")
	check(level.tile_map.get_cell_tile_data(Vector2i(0, 0)).get_custom_data("图块ID") == "fe8_fort_06_00", "plain tile ID resolves in native TileSet")
	check(level.tile_map.get_cell_tile_data(Vector2i(1, 1)).get_custom_data("图块ID") == "fe8_fort_00_08", "forest tile ID resolves in native TileSet")
	check(Pathfinder.get_terrain_name(level.tile_map, Vector2i(1, 1)) == "森林", "real movement reader sees resolved terrain name")
	check(bm.units.size() == 2 and level.omitted_hidden_count == 1 and bm.phases.map_events.is_empty(), "visible-only P3 roster; hidden guard and event intentionally omitted")
	var lin := bm.get_unit_at(Vector2i(0, 2))
	var guard := bm.get_unit_at(Vector2i(4, 2))
	check(lin != null and guard != null, "visible authored units placed at their chapter cells")
	if lin == null or guard == null:
		_finish()
		return
	check(lin.unit_id == &"lin_1" and lin.team == 0 and lin.unit_name == "林", "native player instance ID, team and template")
	check(guard.unit_id == &"guard_1" and guard.team == 1 and guard.get_parent() == level.units_node.get_node("Enemy"), "native enemy instance ID, team and container")
	check(lin.max_hp == 20 and guard.max_hp == 17 and lin.current_weapon != null and guard.current_weapon != null, "P2 generated resources loaded with authored stats and equipment")
	check(lin.current_weapon != guard.current_weapon, "chapter units own independent weapons")
	check(bm.cursor.cell == lin.cell, "initial cursor aligned to player")
	check(SaveManagerClass.storage_directory == level.ISOLATED_SAVE_DIR, "preview uses isolated save directory")
	check(not bm.save_requested.is_connected(level.system_ui.save_game) and not level.system_ui.map_menu.save_selected.is_connected(level.system_ui.save_game), "native campaign save routes disconnected")
	check(not bm.return_to_title_requested.is_connected(level.system_ui.prompt_return_to_title) and not level.system_ui.map_menu.return_to_title_selected.is_connected(level.system_ui.prompt_return_to_title), "campaign title routes disconnected")
	check(not level.system_ui.map_menu.weather_selected.is_connected(level.system_ui._open_weather), "global user weather settings route disconnected")
	check(not bm.defeat_occurred.is_connected(level.system_ui.prompt_defeat), "campaign defeat/retry route disconnected")
	check(BattleCalculator.calculate_damage(lin, guard) == 7, "production forecast damage uses authored stats")
	check(Pathfinder.get_terrain_cost(level.tile_map, Vector2i(1, 1), lin.move_table) == 2, "native movement charges 2 in forest")

	# Deterministic hit only in test instance; no authored input or compiled
	# template changes. First battle retains the authored HP and damage.
	lin.current_weapon.hit = 1000
	var durability := lin.current_weapon.durability
	if not await _attack(bm, lin, guard, Vector2i(3, 2)):
		_finish()
		return
	if not await _wait_until(func(): return bm.turn >= 2 and bm.phase == 0 and bm.state == BattleManager.State.CURSOR or bm.battle_over):
		check(false, "native battle and AI cycle complete")
		_finish()
		return
	check(not bm.battle_over and bm.turn == 2, "native action finalization and enemy phase reach player turn 2")
	if bm.battle_over:
		_finish()
		return
	check(guard.hp < guard.max_hp and lin.current_weapon.durability < durability, "battle executes actual damage and consumes weapon durability")
	check(not lin.has_acted and lin.exp > 0, "turn reset and native XP settlement complete")
	# Terminal branch is a test-only deterministic setup after a full turn.
	guard.hp = 1
	guard.update_hp_bar()
	var destination := lin.cell
	for candidate in [guard.cell + Vector2i.LEFT, guard.cell + Vector2i.RIGHT, guard.cell + Vector2i.UP, guard.cell + Vector2i.DOWN]:
		if candidate == lin.cell:
			destination = candidate
			break
	if destination.distance_to(guard.cell) != 1:
		var reach := Pathfinder.get_move_range(level.tile_map, lin.cell, lin.get_effective_move(), lin.move_table, bm.get_blocked_cells(lin))
		for candidate in reach:
			if candidate.distance_to(guard.cell) == 1 and Pathfinder.can_stop_at(lin, candidate, bm.units):
				destination = candidate
				break
	if not await _attack(bm, lin, guard, destination):
		_finish()
		return
	check(await _wait_until(func(): return bm.battle_over and level.result == 1), "native terminal combat triggers rout victory")
	check(bm.units.size() == 1 and bm.selected_unit == null and level.result == 1, "native action finalization cleared enemy and selected context")
	level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	var defeat = LEVEL_SCENE.instantiate()
	defeat.automated_test = true
	add_child(defeat)
	var defeat_bm: BattleManager = defeat.battle_manager
	if await _wait_until(func(): return defeat_bm.state == BattleManager.State.CURSOR):
		# Direct native removal exercises the separate loss-all-players path.
		var defender := defeat_bm.get_unit_at(Vector2i(0, 2))
		defeat_bm.remove_unit(defender)
		check(defeat_bm.battle_over and defeat.result == -1, "native all-player defeat routes to experiment result")
	else:
		check(false, "defeat fixture started")
	defeat.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_finish()
