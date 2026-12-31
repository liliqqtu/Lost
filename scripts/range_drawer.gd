extends RefCounted
class_name RangeDrawer

## 把已经计算好的移动范围、攻击范围和路径画到高亮瓦片层。

const SOURCE_ID := 0
const MOVE_TILE := Vector2i(0, 1)
const ATTACK_TILE := Vector2i(1, 0)
const PATH_TILE := Vector2i(0, 0)


func draw_move_range(cells: Dictionary, layer: TileMapLayer) -> void:
	for cell in cells.keys():
		layer.set_cell(cell, SOURCE_ID, MOVE_TILE)


func draw_attack_range(cells: Array, layer: TileMapLayer) -> void:
	for cell in cells:
		layer.set_cell(cell, SOURCE_ID, ATTACK_TILE)


## 治疗范围复用绿色高亮，与红色攻击范围区分。
func draw_support_range(cells: Array, layer: TileMapLayer) -> void:
	draw_path(cells, layer)


func draw_path(cells: Array, layer: TileMapLayer) -> void:
	for cell in cells:
		layer.set_cell(cell, SOURCE_ID, PATH_TILE)


func clear_all(layer: TileMapLayer) -> void:
	layer.clear()
