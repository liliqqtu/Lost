extends RefCounted

## 战斗立体背景模板目录与上下文感知选景逻辑。结合单格地形、图集纹理类型与局部围合度拆分室外地板、半露天神殿与纯室内。
const ENV := preload("res://scripts/weather/weather_environment.gd")
const DEFAULT_TEMPLATE := "valley"
const INVALID_CELL := Vector2i(-999999, -999999)
const MAX_ENCLOSURE_RAY := 32

const FLOOR_LIKE_TERRAINS := [
	"地板", "柱子", "宝座", "王座", "楼梯", "阶梯", "门",
	"宝箱", "宝箱开", "逃脱口", "室内", "城堡", "地牢",
	"大厅", "走廊", "宫殿", "神殿", "祭坛",
]
const STRICT_INTERIOR_TERRAINS := [
	"宝座", "王座", "室内", "城堡", "地牢", "大厅", "走廊", "宫殿",
]
const SEALED_OPENING_TERRAINS := ["宝箱", "宝箱开", "门"]
const WALL_TERRAINS := ["墙壁", "可破坏墙壁", "门"]

const TEMPLATES := {
	"valley": {
		"id": "valley",
		"label": "山谷",
		"mesh_path": "res://scene/battle/valley/terrain.res",
		"shader_path": "res://scene/battle/valley/valley.gdshader",
		"params": {"haze": 1.0},
	},
	"forest": {
		"id": "forest",
		"label": "森林",
		"mesh_path": "res://scene/battle/forest/terrain.res",
		"shader_path": "res://scene/battle/forest/forest.gdshader",
		"params": {"haze": 1.05},
	},
	"fort": {
		"id": "fort",
		"label": "城堡外庭",
		"mesh_path": "res://scene/battle/fort/terrain.res",
		"shader_path": "res://scene/battle/fort/fort.gdshader",
		"params": {"haze": 0.92},
	},
	"desert": {
		"id": "desert",
		"label": "荒漠",
		"mesh_path": "res://scene/battle/desert/terrain.res",
		"shader_path": "res://scene/battle/desert/desert.gdshader",
		"params": {"haze": 0.96},
	},
	"temple": {
		"id": "temple",
		"label": "神殿",
		"mesh_path": "res://scene/battle/temple/terrain.res",
		"shader_path": "res://scene/battle/temple/temple.gdshader",
		"params": {"haze": 0.94},
	},
	"indoor": {
		"id": "indoor",
		"label": "室内",
		"mesh_path": "res://scene/battle/indoor/terrain.res",
		"shader_path": "res://scene/battle/indoor/indoor.gdshader",
		"params": {"haze": 0.55},
	},
}


## 根据目标地形名、所在地图图集与位置围合度确定性选择战斗背景模板 ID。
## 保持对单参数 select_template(terrain) 调用的向后兼容。
static func select_template(terrain: String, map: TileMapLayer = null, cell: Vector2i = INVALID_CELL) -> String:
	var normalized := terrain.strip_edges()
	var env_kind := ENV.classify(normalized)
	if normalized in FLOOR_LIKE_TERRAINS or env_kind in ["indoor", "temple"]:
		return _select_architecture_template(normalized, env_kind, map, cell)
	match env_kind:
		"forest":
			return "forest"
		"fort":
			return "fort"
		"desert":
			return "desert"
		_:
			return DEFAULT_TEMPLATE


## 判断目标位置是否处于封闭纯室内环境（用于抑制室外雨雪与区分室内天气；半露天神殿与室外地板返回 false）。
static func is_indoor(terrain: String, map: TileMapLayer = null, cell: Vector2i = INVALID_CELL) -> bool:
	var normalized := terrain.strip_edges()
	var env_kind := ENV.classify(normalized)
	if env_kind == "temple":
		return false
	if env_kind == "indoor" or normalized in FLOOR_LIKE_TERRAINS:
		return select_template(normalized, map, cell) == "indoor"
	return false


## 返回指定模板 ID 的只读配置字典；未知 ID 安全回退默认山谷模板。
static func get_spec(template_id: String) -> Dictionary:
	if TEMPLATES.has(template_id):
		return TEMPLATES[template_id]
	return TEMPLATES[DEFAULT_TEMPLATE]


## 读取地图 TileSet 的实际图集纹理路径判断建筑语境（"temple" / "castle" / "fort" / "outdoor"）。
## 故意读取图集纹理路径而非 .tres 文件名，避免第一章复用 Mountainous 图集却名为 Abandoned_temple.tres 时误判。
static func detect_map_atlas_kind(map: TileMapLayer) -> String:
	if map == null or map.tile_set == null:
		return ""
	var ts := map.tile_set
	var has_temple := false
	var has_castle := false
	var has_fort := false
	for i in ts.get_source_count():
		var atlas := ts.get_source(ts.get_source_id(i)) as TileSetAtlasSource
		if atlas != null and atlas.texture != null:
			var path: String = atlas.texture.resource_path.to_lower()
			if path.contains("temple"):
				has_temple = true
			elif path.contains("castle") or path.contains("interior") or path.contains("dungeon"):
				has_castle = true
			elif path.contains("fort"):
				has_fort = true
	if has_temple:
		return "temple"
	if has_castle:
		return "castle"
	if has_fort:
		return "fort"
	return "outdoor"


## 沿八方向检测目标格是否被城墙/门围合，以区分城堡内厅与南门外露天石坪。
static func is_cell_enclosed(map: TileMapLayer, cell: Vector2i) -> bool:
	if map == null or cell == INVALID_CELL:
		return false
	var cardinal_sealed := 0
	for dir: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if _ray_hits_wall(map, cell, dir):
			cardinal_sealed += 1
	if cardinal_sealed >= 3:
		return true
	var total_sealed := cardinal_sealed
	for dir: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		if _ray_hits_wall(map, cell, dir):
			total_sealed += 1
	return total_sealed >= 5


## 将地板/柱子/建筑类格拆分为纯室外地板（fort）、半露天神殿（temple）与纯室内（indoor）。
static func _select_architecture_template(normalized: String, env_kind: String, map: TileMapLayer, cell: Vector2i) -> String:
	if env_kind == "temple" or normalized.contains("神殿") or normalized.contains("祭坛"):
		return "temple"
	var atlas_kind := detect_map_atlas_kind(map)
	if atlas_kind == "temple":
		return "temple"
	if normalized in STRICT_INTERIOR_TERRAINS:
		return "indoor"
	if map == null:
		return "indoor"
	if atlas_kind == "castle" or atlas_kind == "fort":
		if normalized in SEALED_OPENING_TERRAINS or cell == INVALID_CELL or is_cell_enclosed(map, cell):
			return "indoor"
		return "fort"
	return "fort"


## 沿单方向跨过连续格直至触及墙体或超出地图范围，判断该方向是否闭合。
static func _ray_hits_wall(map: TileMapLayer, origin: Vector2i, dir: Vector2i) -> bool:
	var cursor := origin + dir
	for _step in MAX_ENCLOSURE_RAY:
		if map.get_cell_source_id(cursor) == -1:
			return false
		var t := Pathfinder.get_terrain_name(map, cursor)
		if t in WALL_TERRAINS:
			return true
		cursor += dir
	return false
