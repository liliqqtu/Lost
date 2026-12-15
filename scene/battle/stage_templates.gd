extends RefCounted

## 战斗立体背景模板目录与确定性选景逻辑。由地形名决定网格、地表着色器与室内判定。
const ENV := preload("res://scripts/weather/weather_environment.gd")
const DEFAULT_TEMPLATE := "valley"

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
}


## 根据目标地形名确定性选择战斗背景模板 ID；未专属覆盖的室外地形统一回退山谷。
static func select_template(terrain: String) -> String:
	match ENV.classify(terrain):
		"forest":
			return "forest"
		"fort":
			return "fort"
		"desert":
			return "desert"
		_:
			return DEFAULT_TEMPLATE


## 判断目标地形是否属于室内场景（室内保持原二维战斗背景，不进入立体布景）。
static func is_indoor(terrain: String) -> bool:
	return ENV.classify(terrain) == "indoor"


## 返回指定模板 ID 的只读配置字典；未知 ID 安全回退默认山谷模板。
static func get_spec(template_id: String) -> Dictionary:
	if TEMPLATES.has(template_id):
		return TEMPLATES[template_id]
	return TEMPLATES[DEFAULT_TEMPLATE]
