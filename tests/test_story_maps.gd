extends "res://tests/test_case.gd"

const CAMPAIGN := preload("res://tests/test_story_campaign.gd")
const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
var failures := 0

func _ready() -> void:
	for chapter in range(2, LAYOUTS.TITLES.size()):
		var scene := load("res://scene/level/level_%d/level_%d.tscn" % [chapter, chapter]) as PackedScene
		var level = scene.instantiate()
		level.set_script(CAMPAIGN.QuietChapter)
		level.chapter = chapter
		add_child(level)
		var map: TileMapLayer = level.tile_map
		var images := {}
		var visible_cache := {}
		var has_floor_tile := _tileset_has_floor(map.tile_set)
		for cell in map.get_used_cells():
			var source_id := map.get_cell_source_id(cell)
			var source := map.tile_set.get_source(source_id) as TileSetAtlasSource
			var data := map.get_cell_tile_data(cell)
			check(data != null and data.get_custom_data("Name") != "", "Missing terrain in chapter %d at %s" % [chapter, cell])
			if not images.has(source):
				images[source] = source.texture.get_image()
			var image: Image = images[source]
			var atlas_cell := map.get_cell_atlas_coords(cell)
			var cache_key := Vector3i(source_id, atlas_cell.x, atlas_cell.y)
			var visible := false
			if visible_cache.has(cache_key):
				visible = bool(visible_cache[cache_key])
			else:
				for y in range(16):
					for x in range(16):
						var color := image.get_pixel(atlas_cell.x*16+x, atlas_cell.y*16+y)
						if color.a > 0.1 and maxf(color.r, maxf(color.g, color.b)) > 0.08:
							visible = true
							break
					if visible:
						break
				visible_cache[cache_key] = visible
			check(visible, "Blank atlas cell in chapter %d at %s" % [chapter, cell])
			if chapter <= 6 and data != null and data.get_custom_data("Name") == "墙壁":
				var texture_path := source.texture.resource_path
				check(texture_path.contains("temple") if chapter == 3 else not texture_path.contains("Temple"), "Temple masonry leaked into ordinary buildings")
		# Scripted floor/wall changes must resolve to this chapter's own atlas.
		var event_cell := Vector2i(4, 10) if chapter == 3 else Vector2i(14, 7)
		var saved_source := map.get_cell_source_id(event_cell)
		var saved_atlas := map.get_cell_atlas_coords(event_cell)
		var saved_alternative := map.get_cell_alternative_tile(event_cell)
		level.rules._tile(event_cell, level.rules.FLOOR)
		var expected_floor := "地板" if has_floor_tile else "平原"
		check(Pathfinder.get_terrain_name(map, event_cell) == expected_floor, "Chapter floor replacement failed")
		level.rules._tile(event_cell, level.rules.WALL)
		check(Pathfinder.get_terrain_name(map, event_cell) == "墙壁", "Chapter wall replacement failed")
		map.set_cell(event_cell, saved_source, saved_atlas, saved_alternative)
		print("Chapter %d map: %d cells checked" % [chapter, map.get_used_cells().size()])
		level.queue_free()
		await get_tree().process_frame
		SaveManager.activate_game_data({})
	print("STORY_MAPS: %d failures" % failures)
	quit(1 if failures else 0)

func _tileset_has_floor(tile_set: TileSet) -> bool:
	if tile_set == null:
		return false
	for i in range(tile_set.get_source_count()):
		var src := tile_set.get_source(tile_set.get_source_id(i)) as TileSetAtlasSource
		if src == null:
			continue
		for t in range(src.get_tiles_count()):
			var data := src.get_tile_data(src.get_tile_id(t), 0)
			if data != null and data.get_custom_data("Name") == "地板":
				return true
	return false


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
