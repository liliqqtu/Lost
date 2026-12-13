extends RefCounted

## 为有特殊目标的敌军选择村庄或宝箱。按可达路径的移动消耗挑选目标，在本回合能到达时才提交交互。

static func can_target(actor: Unit, object: Interactable) -> bool:
	if actor.team != 1 or actor.class_data == null or object.used or not object.enemy_target:
		return false
	match actor.class_data.enemy_objective:
		ClassData.EnemyObjective.RAID_VILLAGE:
			return object.kind == Interactable.Kind.VILLAGE
		ClassData.EnemyObjective.LOOT_CHEST:
			return object.kind == Interactable.Kind.CHEST and object.key_id.is_empty() \
				and object.reward != null and actor.inventory.size() < Unit.BAG_LIMIT
	return false


static func decide(actor: Unit, tile_map: TileMapLayer, units: Array[Unit], blocked: Array,
		moves: Dictionary, targets: Array[Interactable]) -> Dictionary:
	var plan := {}
	var best_cost := INF
	for object in targets:
		if not can_target(actor, object) or not Pathfinder.can_stop_at(actor, object.cell, units):
			continue
		var path := Pathfinder.find_path(tile_map, actor.cell, object.cell, actor.move_table, blocked)
		if path.is_empty():
			continue
		var destination := actor.cell
		var cost := 0
		for index in range(1, path.size()):
			var cell: Vector2i = path[index]
			cost += Pathfinder.get_terrain_cost(tile_map, cell, actor.move_table)
			if moves.has(cell):
				destination = cell
		if cost >= best_cost or (destination == actor.cell and destination != object.cell):
			continue
		best_cost = cost
		plan = {"move_to": destination}
		if destination == object.cell:
			plan["interaction"] = object
	return plan
