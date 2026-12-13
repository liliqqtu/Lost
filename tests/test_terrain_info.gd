extends "res://tests/test_case.gd"

## 移动地图光标并切换菜单，验证地形面板的数值、背景、空格隐藏和界面切换。

const QUIET_CHAPTER_ONE = preload("res://tests/test_campaign_save.gd").QuietChapter
const QUIET_STORY_CHAPTER = preload("res://tests/test_story_campaign.gd").QuietChapter
const PANEL_PATH := "CanvasLayer/TerrainInfoPanel"

var failures := 0


func _ready() -> void:
	await _check_mountain_map()
	var temple_wall := await _check_chapter_wall(3)
	var castle_wall := await _check_chapter_wall(6)
	_check(temple_wall != null and castle_wall != null and temple_wall != castle_wall,
		"Temple and castle walls have distinct artwork")
	print("TERRAIN_INFO: %d failures" % failures)
	quit(0 if failures == 0 else 1)


func _check_mountain_map() -> void:
	var level := _mount_chapter(1)
	var panel := level.get_node_or_null(PANEL_PATH) as Control
	_check(panel != null, "The level mounts the terrain information panel")
	if panel == null:
		level.free()
		return
	var plains_cell := _find_cell(level.tile_map, "平原")
	var mountain_cell := _find_cell(level.tile_map, "山地")
	var peak_cell := _find_cell(level.tile_map, "高山")
	level.cursor_node.set_cell(plains_cell)
	await _wait_for_hud()
	var plains := _check_panel(panel, "平原", 0, 0)
	level.cursor_node.set_cell(mountain_cell)
	await _wait_for_hud()
	var mountain := _check_panel(panel, "山地", 1, 30)
	level.cursor_node.set_cell(peak_cell)
	await _wait_for_hud()
	var peak := _check_panel(panel, "高山", 2, 40)
	_check(plains != mountain and mountain != peak and plains != peak,
		"Plains, mountains, and peaks have different backgrounds")

	get_viewport().push_input(_press(&"start"))
	await _wait_for_hud()
	_check(level.system_ui.map_menu.is_active() and not panel.is_visible_in_tree(),
		"The map menu hides the terrain panel")
	get_viewport().push_input(_press(&"no"))
	await _wait_for_hud()
	_check(not level.system_ui.map_menu.is_active(), "Cancel closes the map menu")
	_check_panel(panel, "高山", 2, 40)

	var map := level.tile_map
	map.set_cell(peak_cell, map.get_cell_source_id(plains_cell),
		map.get_cell_atlas_coords(plains_cell), map.get_cell_alternative_tile(plains_cell))
	await _wait_for_hud()
	_check(_check_panel(panel, "平原", 0, 0) == plains,
		"Replacing the tile under a stationary cursor refreshes its background")
	map.erase_cell(peak_cell)
	await _wait_for_hud()
	_check(not panel.is_visible_in_tree(), "An empty cell hides the terrain panel")
	level.cursor_node.set_cell(map.get_used_rect().end - Vector2i.ONE)
	await _wait_for_hud()
	_check(panel.is_visible_in_tree() and panel.position.y < panel.get_viewport_rect().get_center().y,
		"The terrain panel moves away from a cursor in the bottom-right corner")
	level.free()


func _check_chapter_wall(chapter: int) -> Texture2D:
	var level := _mount_chapter(chapter)
	var panel := level.get_node_or_null(PANEL_PATH) as Control
	_check(panel != null, "Chapter %d mounts the shared panel" % chapter)
	var artwork: Texture2D
	if panel != null:
		level.cursor_node.set_cell(_find_cell(level.tile_map, "墙壁"))
		await _wait_for_hud()
		artwork = _check_panel(panel, "墙壁", 0, 0)
	level.free()
	return artwork


func _mount_chapter(chapter: int) -> Level:
	var scene := load("res://scene/level/level_%d/level_%d.tscn" % [chapter, chapter]) as PackedScene
	var level := scene.instantiate() as Level
	level.set_script(QUIET_CHAPTER_ONE if chapter == 1 else QUIET_STORY_CHAPTER)
	if chapter > 1:
		level.set("chapter", chapter)
	add_child(level)
	level.cursor_node.set_process(true)
	level.cursor_node.show()
	return level


func _find_cell(map: TileMapLayer, terrain_name: String) -> Vector2i:
	for cell in map.get_used_cells():
		if Pathfinder.get_terrain_name(map, cell) == terrain_name:
			return cell
	_check(false, "The real map contains %s" % terrain_name)
	return map.get_used_rect().end


func _check_panel(panel: Control, terrain_name: String, defense: int, avoid: int) -> Texture2D:
	var name_label := panel.get_node_or_null("TerrainName") as Label
	var defense_value := panel.get_node_or_null("DefenseValue") as Label
	var avoid_value := panel.get_node_or_null("AvoidValue") as Label
	var background := panel.get_node_or_null("TerrainBackground") as TextureRect
	_check(panel.is_visible_in_tree(), "The panel is visible over %s" % terrain_name)
	_check(name_label != null and name_label.text == terrain_name, "Displays terrain name %s" % terrain_name)
	_check(defense_value != null and defense_value.text == str(defense), "%s displays DEF %d" % [terrain_name, defense])
	_check(avoid_value != null and avoid_value.text == str(avoid), "%s displays AVO %d" % [terrain_name, avoid])
	var texture: Texture2D = background.texture if background != null else null
	_check(texture != null and texture.get_width() > 0 and texture.get_height() > 0,
		"%s displays a loaded background" % terrain_name)
	return texture


func _wait_for_hud() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _press(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
