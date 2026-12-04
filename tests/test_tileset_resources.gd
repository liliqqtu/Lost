extends "res://tests/test_case.gd"

## Data-only validation: do not instantiate chapters or execute shops/events.
const SCENES := ["res://scene/level/level_0/level_0.tscn", "res://scene/level/level_1/level_1.tscn"]
var failures := 0

func _ready() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/terrain/tileset_catalog.json"))
	var checked := 0
	var checked_tilesets: Array[TileSet] = []
	for path in SCENES:
		var tileset := _load_tileset(path)
		check(tileset != null, "Cannot load TileSet from " + path)
		if tileset == null:
			continue
		print("%s TileMapLayer -> %s" % [path, tileset.resource_path])
		if tileset in checked_tilesets:
			continue
		checked_tilesets.append(tileset)
		check(tileset.get_custom_data_layers_count() == catalog.fields.size(), "Incorrect metadata schema")
		for layer in catalog.fields.size():
			check(tileset.get_custom_data_layer_name(layer) == catalog.fields[layer].name, "Metadata field mismatch")
			check(tileset.get_custom_data_layer_type(layer) == int(catalog.fields[layer].godot_variant_type), "Metadata type mismatch")
		var entries: Dictionary = {}
		for source_index in tileset.get_source_count():
			var source := tileset.get_source(tileset.get_source_id(source_index)) as TileSetAtlasSource
			if source == null:
				continue
			for index in source.get_tiles_count():
				var cell := source.get_tile_id(index)
				var data := source.get_tile_data(cell, 0)
				var name: String = data.get_custom_data("Name")
				var id: String = data.get_custom_data("图块ID")
				check(name != "" and name == name.strip_edges(), "Empty/untrimmed name at " + str(cell))
				check(catalog.name_to_id.has(name), "Unknown terrain " + name)
				check(data.get_custom_data("地形ID") == catalog.name_to_id.get(name, ""), "English mapping mismatch")
				check(id != "" and not entries.has(id), "Duplicate/empty atlas entry ID " + id)
				entries[id] = data
				var rule: Dictionary = catalog.terrain_rules.get(data.get_custom_data("地形ID"), {})
				check(data.get_custom_data("地面规则") == rule.get("ground_rule"), "Ground rule mismatch")
				check(data.get_custom_data("飞行可通行") == rule.get("flying_passable"), "Flight rule mismatch")
				if name == "建筑":
					check(data.get_custom_data("地面规则") == "禁止" and data.get_custom_data("飞行可通行"), "Building must allow flight only")
				if name == "高山":
					check(data.get_custom_data("地面规则") == "按兵种", "Peak must preserve mountaineer exception")
				checked += 1
		var chests := 0
		for id in entries:
			var data: TileData = entries[id]
			if data.get_custom_data("Name") != "宝箱":
				continue
			chests += 1
			var target: String = data.get_custom_data("对应图块ID")
			check(entries.has(target), "Chest counterpart missing " + id)
			if entries.has(target):
				var other: TileData = entries[target]
				check(other.get_custom_data("对应图块ID") == id, "Chest pair is not reciprocal")
				check(other.get_custom_data("状态") != data.get_custom_data("状态"), "Chest states must differ")
		check(chests == 2, "Each current atlas must contain open and closed chest entries")
	print("TileSet metadata verified: %d entries; %d failures" % [checked, failures])
	quit(0 if failures == 0 else 1)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

## Read the terrain layer's serialized property without instantiating the chapter.
func _load_tileset(path: String) -> TileSet:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var state := scene.get_state()
	while state != null:
		for node_index in state.get_node_count():
			if state.get_node_path(node_index) != ^"./TileMapLayer":
				continue
			for property_index in state.get_node_property_count(node_index):
				if state.get_node_property_name(node_index, property_index) == &"tile_set":
					return state.get_node_property_value(node_index, property_index) as TileSet
		state = state.get_base_scene_state()
	return null
