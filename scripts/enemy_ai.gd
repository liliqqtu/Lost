extends RefCounted
class_name EnemyAI

const MAP_ACTIONS := preload("res://scripts/enemy_map_actions.gd")

static func movement_budget(actor: Unit, units: Array[Unit]) -> int:
	return 0 if actor.ai_mode == Unit.AIMode.HOLD else actor.get_effective_move(units)

## 返回站位、目标和实际使用的武器；候选计算不改动真实单位。
static func decide(actor: Unit, units: Array[Unit], tile_map: TileMapLayer,
		map_targets: Array[Interactable] = [], chapter_blockers: Array = []) -> Dictionary:
	var plan := {"move_to": actor.cell, "target": null, "weapon": null}
	var blocked := Pathfinder.get_unit_blockers(actor, units)
	blocked.append_array(chapter_blockers)
	var foes: Array[Unit] = []
	for unit in units:
		if unit.carried_by != null or unit.hp <= 0:
			continue
		if BattleCalculator.is_hostile(actor, unit):
			foes.append(unit)
	if foes.is_empty():
		return plan
	if actor.ai_mode == Unit.AIMode.ALERT and not actor.ai_alerted:
		if not foes.any(func(foe): return _manhattan(actor.cell, foe.cell) <= actor.ai_alert_range):
			return plan
		plan["alerted"] = true
	var holding := actor.ai_mode == Unit.AIMode.HOLD
	var moves := Pathfinder.get_move_range(tile_map, actor.cell, movement_budget(actor, units), actor.move_table, blocked)
	# 友军仅可通过，不可落脚。一次遍历占用格即可过滤所有候选。
	for unit in units:
		if unit != actor and unit.hp > 0 and unit.carried_by == null:
			moves.erase(unit.cell)
	var map_plan := {}
	if not holding and not map_targets.is_empty():
		map_plan = MAP_ACTIONS.decide(actor, tile_map, units, blocked, moves, map_targets)
		if map_plan.has("interaction"):
			plan.merge(map_plan, true)
			return plan
	if actor.team in [1, 2]:
		var healing := _healing_plan(actor, units, moves)
		if not healing.is_empty():
			plan.merge(healing, true)
			return plan
	var weapon_ranges := actor.get_weapon_ranges()
	if weapon_ranges.is_empty() and _has_usable_staff(actor):
		var approach_ally := _nearest_wounded_ally(actor, units)
		if approach_ally != null:
			plan["move_to"] = _step_toward(actor.cell, approach_ally.cell, moves)
		return plan
	var best_score := -INF
	for ranges in weapon_ranges:
		var weapon: Weapon = ranges.weapon
		var preview := actor.preview_with_weapon(weapon)
		var context: Array = units.duplicate()
		context[context.find(actor)] = preview
		for cell in moves:
			preview.cell = cell
			for target in foes:
				# 先以 Unit 给出的有效射程排除明显越界的组合，再走统一攻击资格校验。
				var distance := _manhattan(cell, target.cell)
				if distance < ranges.min or distance > ranges.max:
					continue
				if not BattleCalculator.can_attack(preview, target):
					continue
				var damage := BattleCalculator.calculate_damage(preview, target, tile_map, context)
				var hit := BattleCalculator.calculate_hit_rate(preview, target, tile_map, context)
				var score: float = 10000.0 + moves[cell].remain_move if damage >= target.hp and hit > 0 else damage * hit / 100.0
				if score > best_score:
					best_score = score
					plan["move_to"] = cell
					plan["target"] = target
					plan["weapon"] = weapon
		preview.free()
	if plan.target != null:
		return plan
	if not map_plan.is_empty():
		plan.merge(map_plan, true)
		return plan
	plan.move_to = _chase_step(actor, foes, moves, tile_map, blocked)
	return plan


## 按原目标顺序比较最短路径格数，保留同等距离时的选择。
static func _chase_step(actor: Unit, foes: Array[Unit], moves: Dictionary,
		tile_map: TileMapLayer, blocked: Array) -> Vector2i:
	if moves.size() <= 1 and moves.has(actor.cell):
		return actor.cell
	var terrain_costs := {}
	var best_step := actor.cell
	var best_path_len := 999999
	for target in foes:
		# 路径包含起点，曼哈顿距离加一已不可能更优时跳过搜索。
		if _manhattan(actor.cell, target.cell) + 1 >= best_path_len:
			continue
		var path := Pathfinder.find_path(tile_map, actor.cell, target.cell, actor.move_table, blocked, terrain_costs)
		if path.size() >= 2 and path.size() < best_path_len:
			var step := actor.cell
			for i in range(1, path.size()):
				if moves.has(path[i]):
					step = path[i]
			if step != actor.cell:
				best_path_len = path.size()
				best_step = step
	if best_step != actor.cell:
		return best_step
	var nearest := foes[0]
	for target in foes:
		if _manhattan(actor.cell, target.cell) < _manhattan(actor.cell, nearest.cell):
			nearest = target
	var distance := _manhattan(actor.cell, nearest.cell)
	for cell in moves:
		var next_distance := _manhattan(cell, nearest.cell)
		if next_distance < distance:
			distance = next_distance
			best_step = cell
	return best_step

static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

## 持杖单位优先选择可达范围内能恢复最多 HP 的友方同伴（支持绿军与红军祭司/修女）。
static func _healing_plan(actor: Unit, units: Array[Unit], moves: Dictionary) -> Dictionary:
	var result := {}
	var best_score := 0.0
	var has_attack := not actor.get_weapon_ranges().is_empty()
	for item in actor.inventory:
		var staff := item as Weapon
		if staff == null or staff.weapon_type != Weapon.WeaponType.STAFF or staff.durability <= 0 or not actor.can_equip(staff):
			continue
		if staff.effect_id != &"" and not staff.effect_implemented:
			continue
		for target in units:
			if target == actor or target.carried_by != null or target.hp <= 0 or target.hp >= target.max_hp or BattleCalculator.is_hostile(actor, target):
				continue
			if has_attack and target.hp > int(target.max_hp * 0.75):
				continue
			for cell in moves:
				var distance := _manhattan(cell, target.cell)
				if distance < staff.min_range or distance > staff.max_range:
					continue
				var heal := mini(target.max_hp - target.hp, staff.might + actor.get_effective_mag(units))
				var urgency := 1.0 + float(target.max_hp - target.hp) / maxf(float(target.max_hp), 1.0)
				var score := float(heal) * urgency
				if score > best_score:
					best_score = score
					result = {"move_to": cell, "target": target, "weapon": staff, "action": "heal"}
	return result


static func _has_usable_staff(actor: Unit) -> bool:
	for item in actor.inventory:
		var staff := item as Weapon
		if staff != null and staff.weapon_type == Weapon.WeaponType.STAFF and staff.durability > 0 and actor.can_equip(staff):
			if staff.effect_id == &"" or staff.effect_implemented:
				return true
	return false


static func _nearest_wounded_ally(actor: Unit, units: Array[Unit]) -> Unit:
	var best: Unit = null
	var best_dist := 999999
	for target in units:
		if target == actor or target.carried_by != null or target.hp <= 0 or target.hp >= target.max_hp or BattleCalculator.is_hostile(actor, target):
			continue
		var d := _manhattan(actor.cell, target.cell)
		if d < best_dist:
			best_dist = d
			best = target
	return best


static func _step_toward(origin: Vector2i, target_cell: Vector2i, moves: Dictionary) -> Vector2i:
	var best := origin
	var best_dist := _manhattan(origin, target_cell)
	for cell in moves:
		var d := _manhattan(cell, target_cell)
		if d < best_dist:
			best_dist = d
			best = cell
	return best
