class_name PrepRosterService
extends RefCounted

const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const BENCHED := &"prep_benched"
const START_CELL := &"prep_start_cell"

var _level: Level
var _roster: Array[Unit] = []
var _forced: Array[Unit] = []
var _max_deploy := 0
var _deploy_cells: Array[Vector2i] = []


func setup_for_level(level: Level, saved_deploy_ids: Array = [], saved_cells: Dictionary = {}) -> void:
	_level = level
	_roster.clear()
	_forced.clear()
	_deploy_cells.clear()
	_max_deploy = 0
	var chapter := int(level.get("chapter")) if "chapter" in level else 0
	var config := LAYOUTS.get_prep_config(chapter)
	if not config.enabled:
		return

	var scripted_ids := _get_scripted_ids(chapter)
	var units_by_id: Dictionary[String, Unit] = {}
	var starting_cells: Array[Vector2i] = []
	for node in level.units_node.find_children("*", "", true, false):
		var unit := node as Unit
		if not _is_roster_candidate(unit, scripted_ids):
			continue
		_roster.append(unit)
		units_by_id[_unit_key(unit)] = unit
		var cell: Vector2i = unit.get_meta(START_CELL, unit.cell)
		unit.set_meta(START_CELL, cell)
		starting_cells.append(cell)

	for id in config.forced:
		if units_by_id.has(id):
			_forced.append(units_by_id[id])
	var configured_max: int = config.max_deploy
	_max_deploy = _roster.size() if configured_max == -1 else mini(configured_max, _roster.size())
	_max_deploy = maxi(_max_deploy, _forced.size())

	var blocked_cells := _get_blocked_cells()
	_add_deploy_cells(config.get("deploy_cells", starting_cells), blocked_cells)
	var candidates := _deployment_order(saved_deploy_ids, units_by_id)
	var assignments := _assign_cells(candidates, saved_cells)
	var missing_forced := _forced.any(func(unit: Unit): return not assignments.has(unit))
	if missing_forced or _deploy_cells.size() < _max_deploy or assignments.size() < mini(_max_deploy, candidates.size()):
		_add_deploy_cells(starting_cells, blocked_cells)
		assignments = _assign_cells(candidates, saved_cells)
	for unit in _roster:
		var cell: Vector2i = assignments.get(unit, Unit.OFF_MAP_CELL)
		if cell == Unit.OFF_MAP_CELL:
			_bench(unit)
		else:
			_deploy(unit, cell)
	_refresh_fog()


func get_roster() -> Array[Unit]:
	return _roster.duplicate()


func get_deployed_units() -> Array[Unit]:
	var deployed: Array[Unit] = []
	for unit in _roster:
		if is_deployed(unit):
			deployed.append(unit)
	return deployed


func is_deployed(unit: Unit) -> bool:
	return is_instance_valid(unit) and _roster.has(unit) and unit.visible and _level.battle_manager.units.has(unit)


func is_forced(unit: Unit) -> bool:
	return _forced.has(unit)


func get_max_deploy() -> int:
	return _max_deploy


func get_remaining_slots() -> int:
	return maxi(0, _max_deploy - get_deployed_units().size())


func get_deploy_cells() -> Array[Vector2i]:
	return _deploy_cells.duplicate()


func toggle_deploy(unit: Unit) -> Dictionary:
	if not is_instance_valid(unit) or not _roster.has(unit):
		return {"ok": false, "deployed": false, "reason": "该单位不在出击名单内"}
	if is_deployed(unit):
		if is_forced(unit):
			return {"ok": false, "deployed": true, "reason": "该单位必须出击"}
		if get_deployed_units().size() <= 1:
			return {"ok": false, "deployed": true, "reason": "至少需要一名单位出击"}
		_bench(unit)
		_refresh_fog()
		return {"ok": true, "deployed": false, "reason": ""}
	if get_remaining_slots() == 0:
		return {"ok": false, "deployed": false, "reason": "出击名额已满"}
	var blocked_cells := _get_blocked_cells()
	var initial_cell: Vector2i = unit.get_meta(START_CELL)
	for cell in _preferred_cells(unit, initial_cell):
		if not blocked_cells.has(cell) and Pathfinder.can_stop_at(unit, cell, _level.battle_manager.units):
			_deploy(unit, cell)
			_refresh_fog()
			return {"ok": true, "deployed": true, "reason": ""}
	return {"ok": false, "deployed": false, "reason": "没有该单位可停留的空出击格"}


func can_swap_cells(cell_a: Vector2i, cell_b: Vector2i) -> bool:
	if not _deploy_cells.has(cell_a) or not _deploy_cells.has(cell_b):
		return false
	var unit_a := _deployed_at(cell_a)
	var unit_b := _deployed_at(cell_b)
	if unit_a == null and unit_b == null:
		return false
	var blocked_cells := _get_blocked_cells()
	return (
		not blocked_cells.has(cell_a) and not blocked_cells.has(cell_b)
		and (unit_a == null or _can_stand(unit_a, cell_b))
		and (unit_b == null or _can_stand(unit_b, cell_a))
	)


func swap_positions(cell_a: Vector2i, cell_b: Vector2i) -> bool:
	if not can_swap_cells(cell_a, cell_b):
		return false
	var unit_a := _deployed_at(cell_a)
	var unit_b := _deployed_at(cell_b)
	if unit_a != null:
		_place(unit_a, cell_b)
	if unit_b != null:
		_place(unit_b, cell_a)
	_refresh_fog()
	return true


func finalize_deployment(level: Level) -> void:
	SupportStore._deployed.clear()
	for unit in level.battle_manager.units:
		if _is_available_unit(unit) and unit.team == 0 and unit.visible and not unit.get_meta(BENCHED, false):
			SupportStore.mark_deployed(unit.unit_name)


func _get_scripted_ids(chapter: int) -> Dictionary:
	var ids := {}
	for entry in LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()):
		var options: Dictionary = entry[4]
		if options.has("wave") or options.get("hidden_start", false) or options.get("map_only", false):
			ids[entry[0]] = true
	return ids


func _is_roster_candidate(unit: Unit, scripted_ids: Dictionary) -> bool:
	return (
		_is_available_unit(unit) and unit.team == 0
		and not scripted_ids.has(str(unit.unit_id))
		and not SaveManager.fallen_units.has(str(unit.unit_id))
		and (unit.get_meta(BENCHED, false) or (unit.visible and unit.cell != Unit.OFF_MAP_CELL))
	)


func _is_available_unit(unit: Unit) -> bool:
	return (
		is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.hp > 0
		and unit.carried_by == null and not unit.get_meta("casual_withdrawn", false)
	)


func _unit_key(unit: Unit) -> String:
	return str(unit.unit_id) if unit.unit_id != &"" else str(_level.units_node.get_path_to(unit))


func _get_blocked_cells() -> Dictionary:
	var blocked := {}
	for unit in _level.battle_manager.units:
		if _is_available_unit(unit) and not _roster.has(unit):
			blocked[unit.cell] = true
	# 地图演出也可能有可见但未登记到战斗管理器的单位。
	for node in _level.units_node.find_children("*", "", true, false):
		var unit := node as Unit
		if _is_available_unit(unit) and unit.visible and not _roster.has(unit):
			blocked[unit.cell] = true
	return blocked


func _add_deploy_cells(cells: Array, blocked_cells: Dictionary) -> void:
	for cell in cells:
		if not cell is Vector2i or cell == Unit.OFF_MAP_CELL or blocked_cells.has(cell) or _deploy_cells.has(cell):
			continue
		for unit in _roster:
			if _can_stand(unit, cell):
				_deploy_cells.append(cell)
				break


func _deployment_order(saved_deploy_ids: Array, units_by_id: Dictionary[String, Unit]) -> Array[Unit]:
	var ordered := _forced.duplicate()
	if saved_deploy_ids.is_empty():
		for unit in _roster:
			if not ordered.has(unit):
				ordered.append(unit)
	else:
		for id in saved_deploy_ids:
			var unit: Unit = units_by_id.get(str(id))
			if unit != null and not ordered.has(unit):
				ordered.append(unit)
		if ordered.is_empty() and not _roster.is_empty():
			ordered.append(_roster[0])
	return ordered


func _assign_cells(candidates: Array[Unit], saved_cells: Dictionary) -> Dictionary:
	var occupants: Dictionary[Vector2i, Unit] = {}
	var reserved: Dictionary[Vector2i, Unit] = {}
	for unit in candidates.slice(0, _max_deploy):
		var cell: Variant = saved_cells.get(_unit_key(unit))
		if cell is Vector2i and _deploy_cells.has(cell) and not reserved.has(cell) and _can_stand(unit, cell):
			reserved[cell] = unit

	var choices: Dictionary[Unit, Array] = {}
	for unit in candidates:
		choices[unit] = _preferred_cells(unit, saved_cells.get(_unit_key(unit)), reserved)
	for unit in candidates:
		if occupants.size() == _max_deploy:
			break
		_assign_unit(unit, occupants, choices, {})
	var assignments := {}
	for cell in occupants:
		assignments[occupants[cell]] = cell
	return assignments


func _preferred_cells(unit: Unit, saved_cell: Variant, reserved: Dictionary = {}) -> Array[Vector2i]:
	var preferences: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []
	for cell in [saved_cell, unit.get_meta(START_CELL)] + _deploy_cells:
		if not cell is Vector2i or not _deploy_cells.has(cell) or not _can_stand(unit, cell):
			continue
		var ordered := fallback if reserved.has(cell) and reserved[cell] != unit else preferences
		if not ordered.has(cell):
			ordered.append(cell)
	preferences.append_array(fallback)
	return preferences


## 优先保留已有站位，只有遇到受地形限制而无空格的单位时才尝试为它腾出格子。
func _assign_unit(unit: Unit, occupants: Dictionary[Vector2i, Unit], choices: Dictionary[Unit, Array], visited: Dictionary) -> bool:
	for cell in choices[unit]:
		if not visited.has(cell) and not occupants.has(cell):
			occupants[cell] = unit
			return true
	for cell in choices[unit]:
		if visited.has(cell):
			continue
		visited[cell] = true
		if _assign_unit(occupants[cell], occupants, choices, visited):
			occupants[cell] = unit
			return true
	return false


func _can_stand(unit: Unit, cell: Vector2i) -> bool:
	return Pathfinder.get_terrain_cost(_level.tile_map, cell, unit.move_table) > 0


func _deployed_at(cell: Vector2i) -> Unit:
	for unit in _roster:
		if is_deployed(unit) and unit.cell == cell:
			return unit
	return null


func _bench(unit: Unit) -> void:
	_level.battle_manager.units.erase(unit)
	unit.set_meta(BENCHED, true)
	unit.hide()
	_place(unit, Unit.OFF_MAP_CELL)


func _deploy(unit: Unit, cell: Vector2i) -> void:
	unit.remove_meta(BENCHED)
	_place(unit, cell)
	unit.show()
	# 支援登场名单由 finalize_deployment 在开战时统一登记。
	if not _level.battle_manager.units.has(unit):
		_level.battle_manager.units.append(unit)


func _place(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.position = Vector2(cell) * Global.TILE_SIZE


func _refresh_fog() -> void:
	var fog := _level.battle_manager.fog
	if fog != null and fog.enabled:
		fog.refresh()
