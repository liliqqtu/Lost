extends Panel

const TERRAIN_PREVIEWS := preload("res://data/terrain/terrain_preview_catalog.gd")
const MARGIN := Vector2(4.0, 4.0)

var _battle_manager: BattleManager
var _tile_data_id := 0

@onready var _background: TextureRect = $TerrainBackground
@onready var _terrain_name: Label = $TerrainName
@onready var _defense_value: Label = $DefenseValue
@onready var _avoid_value: Label = $AvoidValue


## 地形小窗保留地形预览图与光标避让逻辑。
func _ready() -> void:
	var ui := preload("res://scene/ui/skin/pixel_ui.gd")
	if ui.PACK.id != "classic":
		var frame := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		frame.bg_color = ui.PANEL
		frame.border_color = ui.BRASS
		frame.shadow_color = ui.INK
		add_theme_stylebox_override("panel", frame)
	ui.type_label(_terrain_name, 10, ui.LIGHT)
	$DefenseLabel.text = "防守"
	$AvoidLabel.text = "回避"
	for label in [$DefenseLabel, $AvoidLabel]:
		ui.type_label(label)
	for label in [_defense_value, _avoid_value]:
		ui.type_label(label, 10, ui.ICE)


func setup(battle_manager: BattleManager) -> void:
	_battle_manager = battle_manager


func _process(_delta: float) -> void:
	if not _can_show():
		hide()
		return

	var cell: Vector2i = _battle_manager.cursor.cell
	var tile_map := _battle_manager.tile_map
	var tile_data := tile_map.get_cell_tile_data(cell)
	if tile_data == null:
		hide()
		return
	var tile_data_id := tile_data.get_instance_id()
	if tile_data_id != _tile_data_id:
		_tile_data_id = tile_data_id
		_refresh_terrain(tile_map, cell, tile_data)
	if _terrain_name.text.is_empty():
		hide()
		return

	_update_corner()
	show()


func _can_show() -> bool:
	if not is_instance_valid(_battle_manager) or _battle_manager.battle_over:
		return false
	var cursor := _battle_manager.cursor
	if not is_instance_valid(cursor) or not cursor.is_visible_in_tree():
		return false
	if not is_instance_valid(_battle_manager.tile_map):
		return false
	match _battle_manager.state:
		BattleManager.State.CURSOR, BattleManager.State.UNIT_SELECTED, BattleManager.State.CANTO_MOVING, BattleManager.State.PREPARATIONS:
			# 地图菜单、系统确认框和再移动演出会暂停光标操作。
			return cursor.is_processing()
		BattleManager.State.TARGET_SELECT, BattleManager.State.RESCUE_SELECT:
			return true
	return false


func _refresh_terrain(tile_map: TileMapLayer, cell: Vector2i, tile_data: TileData) -> void:
	var terrain_name := _read_tile_text(tile_data, "Name")
	var terrain_id := _read_tile_text(tile_data, "地形ID")
	if terrain_name.is_empty() or terrain_name == "无效" or terrain_id == "void":
		_terrain_name.text = ""
		return

	_terrain_name.text = terrain_name
	var bonus := Global.get_terrain_bonus(terrain_name)
	_defense_value.text = str(bonus["def"])
	_avoid_value.text = str(bonus["avoid"])
	var source_id := tile_map.get_cell_source_id(cell)
	var atlas := tile_map.tile_set.get_source(source_id) as TileSetAtlasSource
	var atlas_path := atlas.texture.resource_path if atlas != null and atlas.texture != null else ""
	_background.texture = TERRAIN_PREVIEWS.texture_for(terrain_name, atlas_path, terrain_id)


func _read_tile_text(tile_data: TileData, layer_name: String) -> String:
	if not tile_data.has_custom_data(layer_name):
		return ""
	var value: Variant = tile_data.get_custom_data(layer_name)
	return str(value).strip_edges() if value is String or value is StringName else ""


func _update_corner() -> void:
	var view := get_viewport_rect()
	var bottom_right := view.end - size - MARGIN
	var cursor_transform := get_canvas_transform().affine_inverse() * _battle_manager.cursor.get_global_transform_with_canvas()
	var cursor_rect := cursor_transform * Rect2(Vector2.ZERO, Vector2.ONE * Global.TILE_SIZE)
	position = bottom_right
	if Rect2(bottom_right, size).grow(2.0).intersects(cursor_rect):
		if _battle_manager.state == BattleManager.State.TARGET_SELECT:
			# 目标选择时让出画面上方的战斗预览。
			position.x = view.position.x + MARGIN.x
		else:
			position.y = view.position.y + MARGIN.y
