extends RefCounted
## 将关卡配置绑定到实际地形格，运行时只替换该格的图块。

static func setup(level: Node, definitions: Dictionary) -> void:
	var container := Node2D.new()
	container.name = "Interactables"
	level.add_child(container)
	var map: TileMapLayer = level.tile_map
	var tiles := _index_tiles(map.tile_set) if not definitions.is_empty() else {}
	for cell in map.get_used_cells():
		var terrain := Pathfinder.get_terrain_name(map, cell)
		var config: Dictionary = definitions.get(cell, {})
		if config.is_empty() and terrain not in ["民居", "村庄"]:
			continue
		var object := Interactable.new()
		if not _configure(object, map, cell, terrain, config, tiles):
			object.free()
			continue
		object.enemy_target = config.get("enemy_target", false)
		if object.kind == Interactable.Kind.VILLAGE:
			object.reward = level.get_village_reward(cell)
		else:
			object.name = "Tile_%d_%d" % [cell.x, cell.y]
		object.position = Vector2(cell) * Global.TILE_SIZE
		container.add_child(object)

static func _configure(object: Interactable, map: TileMapLayer, cell: Vector2i, terrain: String, config: Dictionary, tiles: Dictionary) -> bool:
	match terrain:
		"宝箱":
			var data := map.get_cell_tile_data(cell)
			if data.get_custom_data("状态") != "关闭":
				return false
			object.kind = Interactable.Kind.CHEST
			object.key_id = config.get("key_id", "")
			object.reward = config.get("reward")
			object.replacement = tiles.get(data.get_custom_data("对应图块ID"), {})
		"可破坏墙壁":
			object.kind = Interactable.Kind.WALL
			object.wall_hp = config["hp"]
			object.wall_defense = config["defense"]
			object.replacement = tiles.get(config["replacement"], {})
		"武器店", "道具店", "神秘商店":
			object.kind = Interactable.Kind.SHOP
			object.shop_type = config["shop_type"]
			object.stock_ids = config["stock"]
			return true
		"民居", "村庄":
			object.replacement = tiles.get(config.get("replacement", ""), {})
			if object.replacement.is_empty():
				return true
		_:
			return false
	if object.replacement.is_empty():
		push_warning("地图交互格 %s 未配置有效的替换图块" % str(cell))
		return false
	object.tile_map = map
	object.original = _tile_info(map.get_cell_source_id(cell), map.get_cell_atlas_coords(cell), map.get_cell_alternative_tile(cell))
	return true

static func _index_tiles(tile_set: TileSet) -> Dictionary:
	var result := {}
	if tile_set == null or tile_set.get_custom_data_layer_by_name("图块ID") < 0:
		return result
	for i in tile_set.get_source_count():
		var source_id := tile_set.get_source_id(i)
		var source := tile_set.get_source(source_id) as TileSetAtlasSource
		if source == null:
			continue
		for j in source.get_tiles_count():
			var cell := source.get_tile_id(j)
			for k in source.get_alternative_tiles_count(cell):
				var alternative := source.get_alternative_tile_id(cell, k)
				var tile_id: String = source.get_tile_data(cell, alternative).get_custom_data("图块ID")
				if not tile_id.is_empty():
					result[tile_id] = _tile_info(source_id, cell, alternative)
	return result

static func _tile_info(source: int, atlas: Vector2i, alternative: int) -> Dictionary:
	return {"source": source, "atlas": atlas, "alternative": alternative}
