extends RefCounted

## 驱动长堤关的登船和追兵推进。登船位置、淹没格和追兵进度共同决定当前可用路线。

const LANDMARKS := preload("res://scene/level/finale_objectives.gd")
const BOARD_CELLS := [Vector2i(11, 20), Vector2i(13, 20)]
const PURSUIT_CELLS := [Vector2i(12, 3), Vector2i(12, 6), Vector2i(12, 9), Vector2i(12, 12), Vector2i(12, 15)]
const FLOOD_CELLS := {"west": Vector2i(5, 6), "east": Vector2i(20, 6)}

class PressureMarker extends Node2D:
	func _draw() -> void:
		var cell_size := Vector2(Global.TILE_SIZE, Global.TILE_SIZE)
		var area := Rect2(Vector2.ONE, cell_size - Vector2(2, 2))
		draw_rect(area, Color(0.7, 0.13, 0.08, 0.4))
		draw_rect(area, Color("#ffad76"), false, 1.0)

var _rules: WeakRef
var rules: RefCounted:
	get:
		return _rules.get_ref()
var bm: BattleManager
var warning: Node2D

func _init(chapter_rules: RefCounted, manager: BattleManager) -> void:
	_rules = weakref(chapter_rules)
	bm = manager

## 登船格要在闸门与接应目标完成后才开放，忒必须最后离开。
func command_at(actor: Unit) -> String:
	if actor.cell not in BOARD_CELLS or actor.carried_by != null or not LANDMARKS.controls_complete(8, rules.progress):
		return ""
	if actor.unit_id == &"te" and bm.units.any(func(other): return other.team == 0 and other != actor and other != actor.carried_unit):
		return ""
	return "登船"

## 救援携带的乘客随救援者一并离场，重要携带者登船时记入铃的状态。
func embark(actor: Unit) -> void:
	if not rules.progress.get("rear_guard_spoke", false) and actor.unit_id in [&"te", &"reyn"]:
		rules.progress["rear_guard_spoke"] = true
		var reyn_present: bool = rules.unit("reyn") != null
		await rules.level.play_sections(["梯脚断后/" + ("雷恩在场" if reyn_present else "雷恩不在场")])
	var passenger: Unit = actor.carried_unit
	if actor.unit_id == &"cade" or (passenger != null and passenger.unit_id == &"cade") \
			or (actor.unit_id == &"te" and rules.unit("cade") == null):
		rules.progress["second_bell_aboard"] = true
	if passenger != null:
		actor.carried_unit = null
		passenger.carried_by = null
		passenger.rescue = false
		rules._escape(passenger)
	rules._escape(actor)
	bm.finalize_action()

func occupied_cells() -> Array[Vector2i]:
	var chief := _chief()
	return [chief.cell] if chief != null and chief.visible else []

func apply_flooded_shallows() -> void:
	var water: Vector3i = bm.tile_map.tile_set.get_meta("story_water")
	for flag in FLOOD_CELLS:
		if rules.progress.get(flag, false):
			bm.tile_map.set_cell(FLOOD_CELLS[flag], water.x, Vector2i(water.y, water.z))

func show_warning() -> void:
	var index := int(rules.progress.get("pressure_step", 0)) + 1
	if warning == null:
		warning = PressureMarker.new()
		warning.z_index = 3
		bm.tile_map.add_child(warning)
	warning.visible = index < PURSUIT_CELLS.size()
	if warning.visible:
		warning.position = Vector2(PURSUIT_CELLS[index]) * Global.TILE_SIZE

## 灰侯按步推进。逐格尝试让占路单位让行，阻塞时保留原有推进进度。
func advance(turn: int) -> void:
	var chief := _chief()
	var index := int(rules.progress.get("pressure_step", 0))
	if chief == null or turn < 2 or index + 1 >= PURSUIT_CELLS.size():
		return
	var next_cell: Vector2i = PURSUIT_CELLS[index + 1]
	var previous_focus := bm.cutscene_focus
	bm.cutscene_focus = chief
	if not rules.progress.get("pressure_announced", false):
		rules.progress["pressure_announced"] = true
		await rules.level.play_sections(["灰侯逼近"])
	var path: Array[Vector2i] = [chief.cell]
	for row in range(chief.cell.y + 1, next_cell.y + 1):
		var cell := Vector2i(next_cell.x, row)
		var occupant := bm.get_unit_at(cell)
		if occupant != null and not await _clear_cell(occupant):
			bm.cutscene_focus = previous_focus
			return
		path.append(cell)
	if path.size() > 1:
		chief._animate_step(path, 0)
		await chief._end_move
	chief.cell = next_cell
	rules.progress["pressure_step"] = index + 1
	bm.cutscene_focus = previous_focus
	show_warning()

func _clear_cell(actor: Unit) -> bool:
	var origin_cell := actor.cell
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i(-2, 0), Vector2i(2, 0)]:
		var cell: Vector2i = origin_cell + offset
		if Pathfinder.get_terrain_cost(bm.tile_map, cell, actor.move_table) <= 0 or bm.get_unit_at(cell) != null:
			continue
		await bm.move_unit(actor, cell)
		if actor.cell == cell:
			return true
	return false

func _chief() -> Unit:
	return rules.level.units_node.get_node_or_null("Enemy/Chief") as Unit
