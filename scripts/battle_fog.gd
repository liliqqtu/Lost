class_name BattleFog
extends RefCounted

## 战场夜间迷雾控制器（FE8 迷雾规则）：
## 1. 我方（team 0）与友军（team 2）提供视野并集；盗贼获得额外视野加成；火把每回合递减 1 格。
## 2. 迷雾中的敌方单位（team 1）在地图上隐藏，不显示在全敌威胁范围与面板查看中。
## 3. 我方移动路径穿过未照亮的敌方占位时，会在撞格前一格停步遭遇伏兵并结束行动。

class FogOverlay extends Node2D:
	var fog: RefCounted

	func _draw() -> void:
		if fog == null or not fog.enabled or fog.bm == null or fog.bm.tile_map == null:
			return
		var size := Vector2(Global.TILE_SIZE, Global.TILE_SIZE)
		var shade := Color(0.03, 0.04, 0.12, 0.62)
		for cell in fog.bm.tile_map.get_used_cells():
			if not fog.is_cell_lit(cell):
				draw_rect(Rect2(Vector2(cell) * Global.TILE_SIZE, size), shade)

var bm: BattleManager
var enabled: bool = false
var base_vision: int = 4
var thief_bonus: int = 4
var torch_bonuses: Dictionary = {}
var light_sources: Array = []
var _lit_cells: Dictionary = {}
var _overlay: FogOverlay = null


func configure(p_enabled: bool, p_base_vision: int = 4, p_thief_bonus: int = 4) -> void:
	enabled = p_enabled
	base_vision = maxi(1, p_base_vision)
	thief_bonus = maxi(0, p_thief_bonus)
	if enabled and bm != null and bm.tile_map != null and _overlay == null:
		_overlay = FogOverlay.new()
		_overlay.name = "FogOverlay"
		_overlay.fog = self
		_overlay.z_index = 4
		bm.tile_map.add_child(_overlay)
	if _overlay != null:
		_overlay.visible = enabled
	refresh()


func get_unit_vision(unit: Unit) -> int:
	if unit == null:
		return base_vision
	var vision := base_vision
	if unit.class_data != null:
		var job := unit.class_data.job_name
		if job in ["盗贼", "刺客", "侠盗"] or unit.class_data.enemy_objective == ClassData.EnemyObjective.LOOT_CHEST:
			vision += thief_bonus
	vision += int(torch_bonuses.get(_unit_key(unit), 0))
	return vision


func refresh() -> void:
	if bm == null:
		return
	if not enabled:
		_lit_cells.clear()
		for u in bm.units:
			if is_instance_valid(u) and u.carried_by == null and not u.get_meta("casual_withdrawn", false):
				u.visible = true
		if _overlay != null:
			_overlay.visible = false
			_overlay.queue_redraw()
		return
	_lit_cells.clear()
	for u in bm.units:
		if not is_instance_valid(u) or u.hp <= 0 or u.carried_by != null:
			continue
		if u.team != 0 and u.team != 2:
			continue
		var radius := get_unit_vision(u)
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if absi(dx) + absi(dy) <= radius:
					_lit_cells[u.cell + Vector2i(dx, dy)] = true
	for src in light_sources:
		var origin: Vector2i = src.get("cell", Vector2i.ZERO)
		var rad: int = int(src.get("radius", 5))
		for dx in range(-rad, rad + 1):
			for dy in range(-rad, rad + 1):
				if absi(dx) + absi(dy) <= rad:
					_lit_cells[origin + Vector2i(dx, dy)] = true
	for u in bm.units:
		if not is_instance_valid(u):
			continue
		if u.carried_by != null or u.get_meta("casual_withdrawn", false):
			u.visible = false
		elif u.team == 1:
			u.visible = is_cell_lit(u.cell)
		else:
			u.visible = true
	if _overlay != null:
		_overlay.visible = true
		_overlay.queue_redraw()


func is_cell_lit(cell: Vector2i) -> bool:
	return not enabled or _lit_cells.has(cell)


func is_unit_visible(unit: Unit) -> bool:
	if unit == null:
		return false
	return not enabled or unit.team != 1 or is_cell_lit(unit.cell)


func tick_player_turn() -> void:
	if not enabled:
		return
	for key in torch_bonuses.keys():
		var next_val := int(torch_bonuses[key]) - 1
		if next_val <= 0:
			torch_bonuses.erase(key)
		else:
			torch_bonuses[key] = next_val
	refresh()


func apply_torch(unit: Unit, item: Item) -> bool:
	if not enabled or unit == null or item == null or item.effect_id != &"torch" or item.remaining_uses <= 0:
		return false
	var key := _unit_key(unit)
	torch_bonuses[key] = maxi(int(torch_bonuses.get(key, 0)), 4)
	item.remaining_uses -= 1
	if item.remaining_uses <= 0:
		unit.remove_item(item)
	refresh()
	return true


func get_blocked_cells(exclude_unit: Unit) -> Array:
	if not enabled or exclude_unit == null or exclude_unit.team == 1:
		return Pathfinder.get_unit_blockers(exclude_unit, bm.units)
	var result: Array = []
	for other in bm.units:
		if is_instance_valid(other) and other != exclude_unit and other.hp > 0 and other.carried_by == null \
				and BattleCalculator.is_hostile(exclude_unit, other) and is_cell_lit(other.cell):
			result.append(other.cell)
	return result


func can_attempt_stop(mover: Unit, cell: Vector2i) -> bool:
	if Pathfinder.can_stop_at(mover, cell, bm.units):
		return true
	if enabled and mover != null and mover.team != 1 and not is_cell_lit(cell):
		var occupant := bm.get_unit_at(cell)
		return occupant != null and occupant.team == 1
	return false


func trim_path_at_ambush(mover: Unit, path: Array) -> Dictionary:
	if not enabled or mover == null or mover.team == 1 or path.size() < 2:
		return {"path": path, "ambushed": false, "blocker": null}
	for i in range(1, path.size()):
		var step_cell: Vector2i = path[i]
		var occupant := bm.get_unit_at(step_cell)
		if occupant != null and occupant != mover and occupant.hp > 0 and occupant.carried_by == null \
				and BattleCalculator.is_hostile(mover, occupant):
			return {"path": path.slice(0, i), "ambushed": true, "blocker": occupant}
	return {"path": path, "ambushed": false, "blocker": null}


func add_light_source(cell: Vector2i, radius: int) -> void:
	for src in light_sources:
		if src.get("cell") == cell:
			src["radius"] = maxi(int(src.get("radius", 0)), radius)
			refresh()
			return
	light_sources.append({"cell": cell, "radius": radius})
	refresh()


func clear_light_sources() -> void:
	light_sources.clear()
	refresh()


func export_state() -> Dictionary:
	var saved_lights := []
	for src in light_sources:
		var c: Vector2i = src.get("cell", Vector2i.ZERO)
		saved_lights.append({"x": c.x, "y": c.y, "radius": int(src.get("radius", 5))})
	return {"enabled": enabled, "base_vision": base_vision, "thief_bonus": thief_bonus, "torch": torch_bonuses.duplicate(), "lights": saved_lights}


func import_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	torch_bonuses = data.get("torch", {}).duplicate()
	light_sources.clear()
	for entry in data.get("lights", []):
		light_sources.append({"cell": Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0))), "radius": int(entry.get("radius", 5))})
	configure(bool(data.get("enabled", enabled)), int(data.get("base_vision", base_vision)), int(data.get("thief_bonus", thief_bonus)))


func _unit_key(unit: Unit) -> String:
	return str(unit.unit_id) if unit.unit_id != &"" else str(unit.get_instance_id())
