class_name BattleTacticalSkills
extends RefCounted

## 专属战术技能运行时模块。
## 1. 「递令」（米珂）：对上一名完成非攻击行动的相邻我方赋予至多 2 移动力的位移（不解除已行动）。
## 2. 「稳阵」（朔恩）：在桥梁或楼梯上指定相邻友军，替其承受下次我方回合前首次命中的射程 1 物理攻击。
## 3. 「明鉴」（娅芮）：令邻接且具地形回避加成的敌军地形回避减半，持续至下次我方回合开始。
## 4. 「留弦」（伊芙）：原地待机后待发，下次主动用弓首次射击命中 +15（触发或离格/被携带即清除）。
## 5. 「固槛」（海涅）：在狭口结束行动后，为首次射程 1 的物理命中减伤。

const CODEC := preload("res://scripts/save_codec.gd")

enum Mode { NONE, RELAY_MOVE, BULWARK_SELECT, CLEAR_INSIGHT_SELECT }

var bm: BattleManager
var last_non_attack_ally: Unit = null
var _relay_used_by: Dictionary = {}
var _bulwark_guards: Dictionary = {}
var _clear_insight_targets: Array[Unit] = []
var _wait_armed_this_action: Unit = null

var _mode: int = Mode.NONE
var _active_unit: Unit = null
var _relay_target: Unit = null
var _candidates: Array[Unit] = []
var _candidate_idx := 0
var _moving := false


## 保留旧存档的单位字段布局，新技能由本模块负责写入。
func capture_unit(unit: Unit) -> Dictionary:
	return {
		"clear_insight_halved": bool(unit.get_meta("clear_insight_halved", false)),
		"hold_string_ready": bool(unit.get_meta("hold_string_ready", false)),
		"hold_string_cell": CODEC.encode(unit.get_meta("hold_string_cell", Unit.OFF_MAP_CELL)),
		"hold_pass_cell": CODEC.encode(unit.get_meta("hold_pass_cell", Unit.OFF_MAP_CELL)),
	}


## 还原单位技能效果，并重新登记回合开始时需要清理的目标。
func restore_unit(unit: Unit, record: Dictionary) -> void:
	if record.get("clear_insight_halved", false):
		unit.set_meta("clear_insight_halved", true)
		if not _clear_insight_targets.has(unit):
			_clear_insight_targets.append(unit)
	else:
		unit.remove_meta("clear_insight_halved")
		_clear_insight_targets.erase(unit)
	if record.get("hold_string_ready", false):
		unit.set_meta("hold_string_ready", true)
		unit.set_meta("hold_string_cell", CODEC.decode(record.get("hold_string_cell", CODEC.encode(unit.cell))))
	else:
		clear_hold_string(unit)
	var cell: Vector2i = CODEC.decode(record.get("hold_pass_cell", CODEC.encode(Unit.OFF_MAP_CELL)))
	if cell != Unit.OFF_MAP_CELL:
		unit.set_meta("hold_pass_cell", cell)
	else:
		unit.remove_meta("hold_pass_cell")


## 只序列化仍在场的引用。护卫按施放顺序保存，避免读档后改变触发优先级。
func export_state(key_for: Callable) -> Dictionary:
	var used := []
	var guards := []
	for unit in _relay_used_by:
		if unit in bm.units:
			used.append(key_for.call(unit))
	for guard in _bulwark_guards:
		var entry: Dictionary = _bulwark_guards[guard]
		if guard in bm.units and entry.ward in bm.units:
			guards.append({"guard": key_for.call(guard), "ward": key_for.call(entry.ward),
				"anchor": CODEC.encode(entry.anchor)})
	return {"last": key_for.call(last_non_attack_ally) if last_non_attack_ally in bm.units else "",
		"used": used, "guards": guards}


## 等所有单位和救援关系到位后解析 ID。旧档缺失此段时按空状态处理。
func import_state(data: Dictionary, restored: Dictionary) -> void:
	last_non_attack_ally = restored.get(data.get("last", ""))
	_relay_used_by.clear()
	_bulwark_guards.clear()
	for id in data.get("used", []):
		var unit: Unit = restored.get(id)
		if unit in bm.units:
			_relay_used_by[unit] = true
	for entry in data.get("guards", []):
		var guard: Unit = restored.get(entry.guard)
		var ward: Unit = restored.get(entry.ward)
		if guard in bm.units and ward in bm.units:
			_bulwark_guards[guard] = {"ward": ward, "anchor": CODEC.decode(entry.anchor)}


## 新的我方阶段清空单回合效果。
func on_player_turn_started() -> void:
	last_non_attack_ally = null
	_relay_used_by.clear()
	_bulwark_guards.clear()
	_wait_armed_this_action = null
	for unit in bm.units:
		if unit.has_meta("hold_pass_cell"):
			unit.remove_meta("hold_pass_cell")
	for target in _clear_insight_targets:
		if is_instance_valid(target):
			target.remove_meta("clear_insight_halved")
	_clear_insight_targets.clear()


func on_unit_removed(unit: Unit) -> void:
	if unit == last_non_attack_ally:
		last_non_attack_ally = null
	if unit == _wait_armed_this_action:
		_wait_armed_this_action = null
	clear_hold_string(unit)
	if unit != null:
		unit.remove_meta("clear_insight_halved")
		unit.remove_meta("hold_pass_cell")
	_clear_insight_targets.erase(unit)
	_bulwark_guards.erase(unit)
	for guard in _bulwark_guards.keys():
		if _bulwark_guards[guard].get("ward") == unit:
			_bulwark_guards.erase(guard)


func arm_hold_string(unit: Unit, pre_move_cell: Vector2i) -> void:
	if unit != null and has_skill(unit, &"hold_string") and unit.cell == pre_move_cell and unit.carried_by == null:
		_wait_armed_this_action = unit


func clear_hold_string(unit: Unit) -> void:
	if unit != null and is_instance_valid(unit):
		unit.remove_meta("hold_string_ready")
		unit.remove_meta("hold_string_cell")


func consume_hold_string(unit: Unit) -> void:
	clear_hold_string(unit)


func record_action_finished(unit: Unit, was_attack: bool) -> void:
	var wait_armed := (_wait_armed_this_action == unit)
	_wait_armed_this_action = null
	if unit == null or not is_instance_valid(unit) or bm.phase != 0 or unit.team != 0:
		return
	if wait_armed and not was_attack and unit.carried_by == null and unit.has_acted and unit.hp > 0:
		unit.set_meta("hold_string_ready", true)
		unit.set_meta("hold_string_cell", unit.cell)
	else:
		clear_hold_string(unit)
	if unit.carried_by != null or not unit.has_acted:
		return
	if unit.hp > 0 and has_skill(unit, &"hold_pass") and _is_tight_pass(unit):
		unit.set_meta("hold_pass_cell", unit.cell)
	if not was_attack:
		last_non_attack_ally = unit


func is_active() -> bool:
	return _mode != Mode.NONE


func has_skill(unit: Unit, skill_id: StringName) -> bool:
	if unit == null:
		return false
	for s in unit.get_all_active_skills():
		if s != null and s.skill_id == skill_id:
			return true
	return false


func gather_menu_extras(unit: Unit) -> Array[String]:
	var extras: Array[String] = []
	if can_relay(unit):
		extras.append("递令")
	if can_bulwark(unit):
		extras.append("稳阵")
	if can_clear_insight(unit):
		extras.append("明鉴")
	return extras


func can_relay(unit: Unit) -> bool:
	if not has_skill(unit, &"relay_order") or _relay_used_by.get(unit, false):
		return false
	if last_non_attack_ally == null or not is_instance_valid(last_non_attack_ally):
		return false
	if last_non_attack_ally == unit or last_non_attack_ally.team != 0 or not bm.units.has(last_non_attack_ally):
		return false
	if last_non_attack_ally.carried_by != null or not last_non_attack_ally.has_acted or last_non_attack_ally.hp <= 0:
		return false
	return absi(unit.cell.x - last_non_attack_ally.cell.x) + absi(unit.cell.y - last_non_attack_ally.cell.y) == 1


func can_bulwark(unit: Unit) -> bool:
	if not has_skill(unit, &"steady_bulwark") or not _is_bridge_or_stairs(unit.cell):
		return false
	return not _bulwark_candidates(unit).is_empty()


func _is_bridge_or_stairs(cell: Vector2i) -> bool:
	if bm.tile_map == null:
		return false
	var tname := Pathfinder.get_terrain_name(bm.tile_map, cell)
	if tname in ["桥梁", "桥", "楼梯"]:
		return true
	var data := bm.tile_map.get_cell_tile_data(cell)
	if data != null and data.has_custom_data("地形ID"):
		return str(data.get_custom_data("地形ID")) in ["bridge", "stairs"]
	return false


func _is_tight_pass(unit: Unit) -> bool:
	if bm.tile_map == null or Pathfinder.get_terrain_cost(bm.tile_map, unit.cell, unit.move_table) < 0:
		return false
	if _is_bridge_or_stairs(unit.cell):
		return true
	var horizontal: bool = [Vector2i.LEFT, Vector2i.RIGHT].all(func(offset: Vector2i) -> bool:
		return Pathfinder.get_terrain_cost(bm.tile_map, unit.cell + offset, unit.move_table) < 0)
	var vertical: bool = [Vector2i.UP, Vector2i.DOWN].all(func(offset: Vector2i) -> bool:
		return Pathfinder.get_terrain_cost(bm.tile_map, unit.cell + offset, unit.move_table) < 0)
	return horizontal != vertical


func consume_hold_pass(attacker: Unit, defender: Unit, weapon: Weapon) -> Skill:
	if defender.carried_by != null or not defender.has_meta("hold_pass_cell"):
		return null
	if defender.cell != defender.get_meta("hold_pass_cell") or not _is_melee_physical(attacker, defender, weapon):
		return null
	defender.remove_meta("hold_pass_cell")
	for skill in defender.get_all_active_skills():
		if skill != null and skill.skill_id == &"hold_pass":
			return skill
	return null


func _is_melee_physical(attacker: Unit, defender: Unit, weapon: Weapon) -> bool:
	if attacker == null or defender == null or weapon == null or weapon.weapon_type > Weapon.WeaponType.BOW:
		return false
	return absi(attacker.cell.x - defender.cell.x) + absi(attacker.cell.y - defender.cell.y) == 1


func _bulwark_candidates(unit: Unit) -> Array[Unit]:
	var out: Array[Unit] = []
	for d in Global.directions:
		var other := bm.get_unit_at(unit.cell + d)
		if other == null or other == unit or other.carried_by != null or other.hp <= 0:
			continue
		if (other.team == 0 or other.team == 2) and unit.team in [0, 2]:
			out.append(other)
	return out


func can_clear_insight(unit: Unit) -> bool:
	return has_skill(unit, &"clear_insight") and not _clear_insight_candidates(unit).is_empty()


func _clear_insight_candidates(unit: Unit) -> Array[Unit]:
	var out: Array[Unit] = []
	if bm.tile_map == null:
		return out
	for d in Global.directions:
		var other := bm.get_unit_at(unit.cell + d)
		if other == null or other.carried_by != null or other.hp <= 0:
			continue
		if not BattleCalculator.is_hostile(unit, other):
			continue
		var avoid_bonus := Global.get_terrain_bonus(Pathfinder.get_terrain_name(bm.tile_map, other.cell)).get("avoid", 0) as int
		if avoid_bonus > 0:
			out.append(other)
	return out


func perform_extra(unit: Unit, command: String) -> bool:
	if command == "递令":
		await start_relay(unit)
		return true
	if command == "稳阵":
		_start_candidate_select(unit, _bulwark_candidates(unit), Mode.BULWARK_SELECT)
		return true
	if command == "明鉴":
		_start_candidate_select(unit, _clear_insight_candidates(unit), Mode.CLEAR_INSIGHT_SELECT)
		return true
	return false


## 递令只能作用于最近完成非攻击行动的相邻友方。
func start_relay(unit: Unit) -> void:
	if not can_relay(unit):
		bm.commands.show_action_menu()
		return
	bm.commands.action_menu.close()
	_active_unit = unit
	_relay_target = last_non_attack_ally
	_relay_used_by[unit] = true
	if bm.chapter_rules != null and bm.chapter_rules.has_method("on_relay_used"):
		await bm.chapter_rules.on_relay_used(unit, _relay_target)
	_mode = Mode.RELAY_MOVE
	_moving = false
	bm.movement.begin_range(_relay_target, 2, true)
	# 递令仍在受令者的独立两格范围内选点。
	bm.cursor.restrict_to = bm.move_range


func _start_candidate_select(unit: Unit, candidates: Array[Unit], next_mode: int) -> void:
	bm.commands.action_menu.close()
	_candidates = candidates
	if _candidates.is_empty():
		bm.commands.show_action_menu()
		return
	_active_unit = unit
	_candidate_idx = 0
	_mode = next_mode
	if _candidates.size() == 1:
		_confirm_selected_candidate()
		return
	bm.state = BattleManager.State.RESCUE_SELECT
	bm.cursor.set_process(false)
	bm.cursor.restrict_to = {}
	bm.range_drawer.clear_all(bm.high_light_layer)
	var cells := _candidates.map(func(u: Unit): return u.cell)
	bm.range_drawer.draw_attack_range(cells, bm.high_light_layer)
	bm.cursor.set_cell(_candidates[0].cell)


func handle_input(event: InputEvent) -> bool:
	if _mode == Mode.NONE:
		return false
	if _mode == Mode.RELAY_MOVE:
		_handle_relay_input(event)
		return true
	if _mode in [Mode.BULWARK_SELECT, Mode.CLEAR_INSIGHT_SELECT]:
		_handle_candidate_input(event)
		return true
	return false


## 递令只借用位移规则，自行处理两名单位的行动状态。
func _handle_relay_input(event: InputEvent) -> void:
	if _moving:
		return
	if event.is_action_pressed("yes"):
		var plan: Dictionary = bm.movement.plan_move(_relay_target, bm.cursor.cell)
		if plan.is_empty():
			return
		_moving = true
		if plan.path.size() > 1:
			clear_hold_string(_relay_target)
		await bm.movement.travel(_relay_target, plan, true)
		_moving = false
		_finish_relay(_relay_target.cell)
	elif event.is_action_pressed("no"):
		_finish_relay(_relay_target.cell)


## 记录施令者和受令者的已行动状态。
func _finish_relay(dest: Vector2i) -> void:
	_mode = Mode.NONE
	if is_instance_valid(_relay_target) and not _relay_target.is_queued_for_deletion():
		if dest != _relay_target.cell:
			clear_hold_string(_relay_target)
		_relay_target.cell = dest
		_relay_target.global_position = Vector2(dest) * Global.TILE_SIZE
		_relay_target.has_acted = true
		_relay_target.apply_grayscale()
		_relay_target.play_idle_animation()
	last_non_attack_ally = null
	if is_instance_valid(_active_unit) and not _active_unit.is_queued_for_deletion():
		_active_unit.has_acted = true
		_active_unit.apply_grayscale()
		_active_unit.play_idle_animation()
	_active_unit = null
	_relay_target = null
	bm.finalize_action()


func _handle_candidate_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		_candidate_idx = wrapi(_candidate_idx - 1, 0, _candidates.size())
		bm.cursor.set_cell(_candidates[_candidate_idx].cell)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		_candidate_idx = wrapi(_candidate_idx + 1, 0, _candidates.size())
		bm.cursor.set_cell(_candidates[_candidate_idx].cell)
	elif event.is_action_pressed("yes"):
		_confirm_selected_candidate()
	elif event.is_action_pressed("no"):
		_mode = Mode.NONE
		_active_unit = null
		bm.range_drawer.clear_all(bm.high_light_layer)
		bm.commands.show_action_menu()


func _confirm_selected_candidate() -> void:
	var target := _candidates[_candidate_idx]
	var chosen_mode := _mode
	_mode = Mode.NONE
	bm.range_drawer.clear_all(bm.high_light_layer)
	if chosen_mode == Mode.BULWARK_SELECT:
		_bulwark_guards[_active_unit] = {"ward": target, "anchor": _active_unit.cell}
		print("%s 在 %s 发动【稳阵】护卫 %s！" % [_active_unit.unit_name, _active_unit.cell, target.unit_name])
	elif chosen_mode == Mode.CLEAR_INSIGHT_SELECT:
		target.set_meta("clear_insight_halved", true)
		if not _clear_insight_targets.has(target):
			_clear_insight_targets.append(target)
		print("%s 对 %s 发动【明鉴】：地形回避减半至下次我方回合。" % [_active_unit.unit_name, target.unit_name])
	_active_unit = null
	bm.end_action(false)


## 查询并消耗对 defender 的一次射程 1 物理攻击护卫（命中时触发）。
func consume_bulwark_guard(attacker: Unit, defender: Unit) -> Unit:
	if attacker == null or not _is_melee_physical(attacker, defender, attacker.current_weapon):
		return null
	for guard in _bulwark_guards.keys():
		if not is_instance_valid(guard) or guard.hp <= 0 or guard.carried_by != null or not bm.units.has(guard):
			_bulwark_guards.erase(guard)
			continue
		var entry: Dictionary = _bulwark_guards[guard]
		if guard.cell != entry.get("anchor") or not _is_bridge_or_stairs(guard.cell):
			_bulwark_guards.erase(guard)
			continue
		if entry.get("ward") != defender:
			continue
		if absi(guard.cell.x - defender.cell.x) + absi(guard.cell.y - defender.cell.y) == 1:
			_bulwark_guards.erase(guard)
			return guard
	return null
