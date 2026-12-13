extends RefCounted
class_name Pathfinder

const DIRECTIONS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

## 地形消耗为整数。相同优先级按入队顺序处理，保留旧算法在等价路径上的方向偏好。
class Frontier:
	var _buckets := {}
	var _priority := 0
	var _offsets := {}

	## 只为实际出现的优先级分配队列。
	func push(cell: Vector2i, priority: int) -> void:
		if _buckets.is_empty() or priority < _priority:
			_priority = priority
		if not _buckets.has(priority):
			_buckets[priority] = []
			_offsets[priority] = 0
		_buckets[priority].append(cell)

	## 取最小优先级的队首。仅在当前队列耗尽后寻找下一个优先级。
	func pop() -> Vector2i:
		var group: Array = _buckets[_priority]
		var index: int = _offsets[_priority]
		var cell: Vector2i = group[index]
		if index + 1 == group.size():
			_buckets.erase(_priority)
			_offsets.erase(_priority)
			if not _buckets.is_empty():
				_priority = _buckets.keys().min()
		else:
			_offsets[_priority] = index + 1
		return cell

	## 搜索完毕时所有分组都已释放。
	func is_empty() -> bool:
		return _buckets.is_empty()


## 将阻挡数组转成一次搜索内的查询表，保留原有调用接口。
static func _cell_set(cells: Array) -> Dictionary:
	var result := {}
	for cell in cells:
		result[cell] = true
	return result


## 通行与落点分开：蓝/绿互为友方，可穿过；敌对单位阻路，任何其他单位都不能重叠落点。
static func get_unit_blockers(actor: Unit, units: Array) -> Array:
	var result: Array = []
	for other in units:
		if is_instance_valid(other) and other != actor and other.hp > 0 and other.carried_by == null \
				and (actor == null or BattleCalculator.is_hostile(actor, other)):
			result.append(other.cell)
	return result

static func can_stop_at(actor: Unit, cell: Vector2i, units: Array) -> bool:
	for other in units:
		if is_instance_valid(other) and other != actor and other.hp > 0 and other.carried_by == null and other.cell == cell:
			return false
	return true

static func get_stopping_cells(actor: Unit, cells: Array, units: Array) -> Array:
	return cells.filter(func(cell): return can_stop_at(actor, cell, units))

## Dijkstra算法 — 计算所有可到达的格子
## 返回 Dictionary[Vector2i, {remain_move: int, parent: Vector2i}]
## 参数说明：
##   tile_map: 地形图块层
##   start: 起始格子坐标
##   move: 总移动力
##   move_table: 地形移动力消耗表 {地形名称: 消耗值}
##   blocked_cells: 障碍物格子数组
static func get_move_range(
	tile_map: TileMapLayer,
	start: Vector2i,
	move: int,
	move_table: Dictionary,
	blocked_cells: Array
) -> Dictionary:
	var blocked := _cell_set(blocked_cells)
	var result := {start: {"remain_move": move, "parent": start}}
	var frontier := Frontier.new()
	frontier.push(start, 0)
	while not frontier.is_empty():
		var cell := frontier.pop()
		var remaining: int = result[cell].remain_move
		if remaining <= 0:
			continue
		for direction in DIRECTIONS:
			var next_cell: Vector2i = cell + direction
			# 进入同一格的代价固定，先出队的父格必然给出最优剩余力。
			if blocked.has(next_cell) or result.has(next_cell):
				continue
			var cost := get_terrain_cost(tile_map, next_cell, move_table)
			if cost < 0 or cost > remaining:
				continue
			result[next_cell] = {"remain_move": remaining - cost, "parent": cell}
			frontier.push(next_cell, move - remaining + cost)
	return result


## A*算法 — 寻路
## 返回 Array[Vector2i] 从 start 到 end（含两端）
## 参数说明：
##   tile_map: 地形图块层
##   start: 起始格子坐标
##   end: 目标格子坐标
##   move_table: 地形移动力消耗表
##   blocked_cells: 障碍物格子数组
static func find_path(
	tile_map: TileMapLayer,
	start: Vector2i,
	end: Vector2i,
	move_table: Dictionary,
	blocked_cells: Array,
	terrain_costs: Dictionary = {}
) -> Array:
	# 缓存仅在同一单位、同一次决策内复用，地形变化后重新取值。
	var blocked := _cell_set(blocked_cells)
	var frontier := Frontier.new()
	var came_from := {start: start}
	var g_score := {start: 0}
	var expanded := {}
	frontier.push(start, _heuristic(start, end))
	while not frontier.is_empty():
		var cell := frontier.pop()
		if cell == end:
			return _reconstruct_path(came_from, start, end)
		var current_cost: int = g_score[cell]
		if expanded.has(cell) and expanded[cell] <= current_cost:
			continue
		expanded[cell] = current_cost
		for direction in DIRECTIONS:
			var next_cell: Vector2i = cell + direction
			if next_cell != end and blocked.has(next_cell):
				continue
			if not terrain_costs.has(next_cell):
				terrain_costs[next_cell] = get_terrain_cost(tile_map, next_cell, move_table)
			var cost: int = terrain_costs[next_cell]
			if cost < 0:
				continue
			var tentative := current_cost + cost
			if g_score.has(next_cell) and tentative >= g_score[next_cell]:
				continue
			g_score[next_cell] = tentative
			came_from[next_cell] = cell
			frontier.push(next_cell, tentative + _heuristic(next_cell, end))
	return []


## 攻击范围计算：对所有移动范围内的格子，计算武器射程内的格子并集，再减去与移动范围的交集
## 参数说明：
##   move_range: 移动范围（由get_move_range返回）
##   min_range: 武器最小攻击距离（曼哈顿距离）
##   max_range: 武器最大攻击距离（曼哈顿距离）
##   tile_map: 地形图块层
static func get_attack_range(
	move_range: Dictionary,
	min_range: int,
	max_range: int,
	tile_map: TileMapLayer
) -> Array:
	var result := {}

	# 遍历所有可移动到的格子
	for move_cell in move_range.keys():
		# 在最大射程范围内遍历所有可能的攻击目标
		for dx in range(-max_range, max_range + 1):
			for dy in range(-max_range, max_range + 1):
				# 计算曼哈顿距离
				var dist: int = abs(dx) + abs(dy)
				# 检查是否在武器射程范围内
				if dist < min_range or dist > max_range:
					continue
				# 不能攻击自己所在的格子
				if dx == 0 and dy == 0:
					continue

				var target: Vector2i = move_cell + Vector2i(dx, dy)
				# 去重
				if result.has(target) or move_range.has(target):
					continue

				# 检查目标格子是否存在（有地形数据）
				var tile_data = tile_map.get_cell_tile_data(target)
				if tile_data == null:
					continue

				result[target] = true

	return result.keys()


## 攻击范围计算：从单个格子出发（用于移动后计算）
static func get_attack_range_from_cell(
	cell: Vector2i,
	min_range: int,
	max_range: int,
	tile_map: TileMapLayer
) -> Array:
	var result: Array = []
	for dx in range(-max_range, max_range + 1):
		for dy in range(-max_range, max_range + 1):
			var dist: int = abs(dx) + abs(dy)
			if dist < min_range or dist > max_range:
				continue
			if dx == 0 and dy == 0:
				continue
			var target: Vector2i = cell + Vector2i(dx, dy)
			var tile_data = tile_map.get_cell_tile_data(target)
			if tile_data == null:
				continue
			result.append(target)
	return result


##"""多武器射程并集攻击范围（P0-1 统一接口）
##cells: 站位列表（通常 move_range.keys() 或 [unit.cell]）
##ranges: Array[Dictionary]，每项 {min:int, max:int}（来自 Unit.get_weapon_ranges）
##返回 Array[Vector2i]，已去重 + 剔除 cells 内的格子（与移动范围做差集）+ 剔除无地形的格子
##range 跨多个不相连区间（如剑 1-1 ∪ 弓 2-2）也能正确合并"""
static func get_attack_range_union(
	cells: Array,
	ranges: Array,
	tile_map: TileMapLayer
) -> Array:
	if cells.is_empty() or ranges.is_empty():
		return []
	##站位集合：攻击范围要与其做差集（FE 显示规则：蓝色=移动范围 MOVE_TILE，红色=移动范围之外的攻击范围 ATTACK_TILE）
	var stand := {}
	for cell in cells:
		stand[cell] = true
	var max_max := 0
	for r in ranges:
		if int(r["max"]) > max_max:
			max_max = int(r["max"])
	var result := {}
	for cell in cells:
		for dx in range(-max_max, max_max + 1):
			for dy in range(-max_max, max_max + 1):
				var target: Vector2i = cell + Vector2i(dx, dy)
				##站位自身的格子也归移动范围（蓝），不重复画成红色
				if stand.has(target):
					continue
				var dist: int = abs(dx) + abs(dy)
				var in_any := false
				for r in ranges:
					if dist >= int(r["min"]) and dist <= int(r["max"]):
						in_any = true
						break
				if not in_any:
					continue
				if tile_map.get_cell_tile_data(target) == null:
					continue
				result[target] = true
	return result.keys()


##"""获取地形名称（瓦片集自定义属性 Name），无瓦片或无数据返回空字符串"""
static func get_terrain_name(tile_map: TileMapLayer, cell: Vector2i) -> String:
	if tile_map == null:
		return ""
	var tile_data = tile_map.get_cell_tile_data(cell)
	if tile_data == null:
		return ""
	return tile_data.get_custom_data("Name")


## 获取地形移动力消耗
## 参数说明：
##   tile_map: 地形图块层
##   cell: 要检查的格子坐标
##   move_table: 地形移动力消耗表
## 返回值：移动力消耗值，-1表示无法通行
static func get_terrain_cost(tile_map: TileMapLayer, cell: Vector2i, move_table: Dictionary) -> int:
	var terrain := get_terrain_name(tile_map, cell)
	if terrain == null or terrain == "":
		return -1
	# 从消耗表中查找对应的消耗值
	if move_table.has(terrain):
		return move_table[terrain]
	match terrain:
		"桥梁": return move_table.get("桥", 1)
		"山地": return move_table.get("山", -1)
		"高山": return move_table.get("峰", -1)
		"峰": return move_table.get("高山", -1)
		"河流": return move_table.get("河", -1)
		"村庄": return move_table.get("民居", 1)
		"地板", "逃脱口", "楼梯", "宝座": return 1
		"柱子", "遗迹": return 2
	return -1


## 启发式函数：计算两个格子之间的曼哈顿距离
## A*算法中使用，用于估计从当前格到目标格的代价
static func _heuristic(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)


## 重构路径
## 从终点反向遍历came_from字典，重建从起点到终点的路径
static func _reconstruct_path(came_from: Dictionary, start: Vector2i, end: Vector2i) -> Array:
	var path: Array = []
	var current := end
	while current != start:
		path.push_front(current)  # 从后往前添加节点
		current = came_from.get(current, start)  # 获取父节点
	path.push_front(start)  # 最后添加起点
	return path
