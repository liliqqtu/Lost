extends RefCounted

## 敌军兵种原型表（统一管理场景模板、基础属性、每级增量与困难模式补正）。
## 所有属性均在此集中标定，避免关卡布局表堆砌重复样板数据。

const UNIT_FALLBACK := preload("res://scene/character/unit.tscn")
const ARCHETYPES := {
	"brigand": {
		"scene": "brigand", "name": "山贼", "weapon": "iron_axe",
		"base": {"hp": 19, "str": 6, "mag": 0, "skl": 5, "spd": 6, "def": 4, "res": 0, "luk": 1, "move": 5, "con": 11},
		"growth": {"hp": 1.2, "str": 0.55, "mag": 0.0, "skl": 0.35, "spd": 0.40, "def": 0.25, "res": 0.10, "luk": 0.15},
	},
	"fighter": {
		"scene": "fighter_m", "name": "战士", "weapon": "iron_axe",
		"base": {"hp": 21, "str": 7, "mag": 0, "skl": 6, "spd": 6, "def": 4, "res": 1, "luk": 2, "move": 5, "con": 11},
		"growth": {"hp": 1.3, "str": 0.60, "mag": 0.0, "skl": 0.40, "spd": 0.35, "def": 0.30, "res": 0.10, "luk": 0.15},
	},
	"soldier": {
		"scene": "soldier_m", "name": "士兵", "weapon": "iron_lance",
		"base": {"hp": 19, "str": 6, "mag": 0, "skl": 6, "spd": 6, "def": 5, "res": 1, "luk": 2, "move": 5, "con": 8},
		"growth": {"hp": 1.1, "str": 0.50, "mag": 0.0, "skl": 0.45, "spd": 0.40, "def": 0.35, "res": 0.15, "luk": 0.20},
	},
	"mercenary": {
		"scene": "mercenary_m", "name": "佣兵", "weapon": "iron_sword",
		"base": {"hp": 19, "str": 5, "mag": 0, "skl": 8, "spd": 9, "def": 5, "res": 1, "luk": 3, "move": 5, "con": 9},
		"growth": {"hp": 1.1, "str": 0.45, "mag": 0.0, "skl": 0.55, "spd": 0.55, "def": 0.30, "res": 0.15, "luk": 0.20},
	},
	"myrmidon": {
		"scene": "myrmidon_m", "name": "剑士", "weapon": "iron_sword",
		"base": {"hp": 18, "str": 5, "mag": 0, "skl": 9, "spd": 10, "def": 3, "res": 2, "luk": 3, "move": 5, "con": 7},
		"growth": {"hp": 1.0, "str": 0.40, "mag": 0.0, "skl": 0.60, "spd": 0.65, "def": 0.20, "res": 0.20, "luk": 0.25},
	},
	"archer": {
		"scene": "archer_m", "name": "弓箭手", "weapon": "iron_bow",
		"base": {"hp": 18, "str": 5, "mag": 0, "skl": 7, "spd": 6, "def": 4, "res": 1, "luk": 2, "move": 5, "con": 7},
		"growth": {"hp": 1.0, "str": 0.45, "mag": 0.0, "skl": 0.55, "spd": 0.45, "def": 0.25, "res": 0.15, "luk": 0.20},
	},
	"knight": {
		"scene": "knight_m", "name": "重甲骑士", "weapon": "iron_lance",
		"base": {"hp": 22, "str": 7, "mag": 0, "skl": 6, "spd": 3, "def": 10, "res": 1, "luk": 2, "move": 4, "con": 13},
		"growth": {"hp": 1.2, "str": 0.55, "mag": 0.0, "skl": 0.40, "spd": 0.20, "def": 0.55, "res": 0.15, "luk": 0.15},
	},
	"cavalier": {
		"scene": "cavalier_m", "name": "轻骑士", "weapon": "iron_lance",
		"base": {"hp": 20, "str": 6, "mag": 0, "skl": 6, "spd": 7, "def": 6, "res": 2, "luk": 3, "move": 7, "con": 9},
		"growth": {"hp": 1.1, "str": 0.50, "mag": 0.0, "skl": 0.45, "spd": 0.50, "def": 0.35, "res": 0.20, "luk": 0.20},
	},
	"mage": {
		"scene": "mage_m", "name": "魔道士", "weapon": "fire",
		"base": {"hp": 17, "str": 0, "mag": 6, "skl": 6, "spd": 7, "def": 2, "res": 6, "luk": 2, "move": 5, "con": 5},
		"growth": {"hp": 0.9, "str": 0.0, "mag": 0.55, "skl": 0.45, "spd": 0.45, "def": 0.15, "res": 0.45, "luk": 0.20},
	},
	"shaman": {
		"scene": "shaman_m", "name": "暗魔道士", "weapon": "flux",
		"base": {"hp": 18, "str": 0, "mag": 7, "skl": 5, "spd": 5, "def": 3, "res": 7, "luk": 2, "move": 5, "con": 6},
		"growth": {"hp": 1.0, "str": 0.0, "mag": 0.60, "skl": 0.40, "spd": 0.35, "def": 0.20, "res": 0.45, "luk": 0.15},
	},
	"priest": {
		"scene": "priest_m", "name": "神官", "weapon": "heal",
		"base": {"hp": 17, "str": 0, "mag": 5, "skl": 5, "spd": 6, "def": 2, "res": 7, "luk": 4, "move": 5, "con": 5},
		"growth": {"hp": 0.8, "str": 0.0, "mag": 0.50, "skl": 0.40, "spd": 0.40, "def": 0.15, "res": 0.50, "luk": 0.30},
	},
	"thief": {
		"scene": "thief_m", "name": "盗贼", "weapon": "iron_sword",
		"base": {"hp": 17, "str": 4, "mag": 0, "skl": 7, "spd": 10, "def": 3, "res": 1, "luk": 3, "move": 6, "con": 6},
		"growth": {"hp": 0.9, "str": 0.35, "mag": 0.0, "skl": 0.50, "spd": 0.60, "def": 0.15, "res": 0.15, "luk": 0.25},
	},
	"pegasus": {
		"scene": "pegasus_knight_f", "name": "天马骑士", "weapon": "iron_lance",
		"base": {"hp": 18, "str": 5, "mag": 0, "skl": 7, "spd": 9, "def": 4, "res": 6, "luk": 4, "move": 7, "con": 6},
		"growth": {"hp": 1.0, "str": 0.45, "mag": 0.0, "skl": 0.50, "spd": 0.55, "def": 0.25, "res": 0.40, "luk": 0.25},
	},
	"wyvern": {
		"scene": "wyvern_rider_m", "name": "龙骑士", "weapon": "iron_lance",
		"base": {"hp": 22, "str": 8, "mag": 0, "skl": 6, "spd": 6, "def": 8, "res": 2, "luk": 2, "move": 7, "con": 10},
		"growth": {"hp": 1.3, "str": 0.55, "mag": 0.0, "skl": 0.45, "spd": 0.40, "def": 0.45, "res": 0.15, "luk": 0.15},
	},
	"beast_prowler": {
		"scene": "story_beast", "name": "灰白魔物", "weapon": "iron_axe", "monster": true,
		"base": {"hp": 19, "str": 6, "mag": 0, "skl": 7, "spd": 9, "def": 3, "res": 2, "luk": 2, "move": 5, "con": 10},
		"growth": {"hp": 1.1, "str": 0.50, "mag": 0.0, "skl": 0.45, "spd": 0.55, "def": 0.20, "res": 0.15, "luk": 0.20},
	},
	"beast_stone": {
		"scene": "story_beast", "name": "甲壳魔物", "weapon": "steel_axe", "monster": true,
		"base": {"hp": 23, "str": 8, "mag": 0, "skl": 5, "spd": 4, "def": 9, "res": 3, "luk": 2, "move": 4, "con": 15},
		"growth": {"hp": 1.3, "str": 0.55, "mag": 0.0, "skl": 0.35, "spd": 0.25, "def": 0.50, "res": 0.15, "luk": 0.15},
	},
	"hero": {
		"scene": "hero_m", "name": "勇者", "weapon": "steel_sword",
		"base": {"hp": 26, "str": 9, "mag": 0, "skl": 9, "spd": 9, "def": 7, "res": 4, "luk": 4, "move": 6, "con": 11},
		"growth": {"hp": 1.3, "str": 0.55, "mag": 0.0, "skl": 0.50, "spd": 0.50, "def": 0.35, "res": 0.20, "luk": 0.20},
	},
	"general": {
		"scene": "general_m", "name": "将军", "weapon": "steel_lance",
		"base": {"hp": 28, "str": 10, "mag": 0, "skl": 7, "spd": 5, "def": 11, "res": 4, "luk": 4, "move": 5, "con": 14},
		"growth": {"hp": 1.4, "str": 0.55, "mag": 0.0, "skl": 0.40, "spd": 0.25, "def": 0.50, "res": 0.20, "luk": 0.20},
	},
	"paladin": {
		"scene": "paladin_m", "name": "圣骑士", "weapon": "steel_lance",
		"base": {"hp": 27, "str": 9, "mag": 0, "skl": 8, "spd": 9, "def": 8, "res": 5, "luk": 5, "move": 7, "con": 11},
		"growth": {"hp": 1.2, "str": 0.50, "mag": 0.0, "skl": 0.45, "spd": 0.45, "def": 0.35, "res": 0.25, "luk": 0.25},
	},
}


static func get_spec(type_key: String) -> Dictionary:
	return ARCHETYPES.get(type_key, ARCHETYPES["brigand"])


static func instantiate_scene(type_key: String) -> Unit:
	var spec := get_spec(type_key)
	var scene_name: String = spec.get("scene", "brigand")
	var path := "res://scene/character/units/enemy/%s.tscn" % scene_name
	if ResourceLoader.exists(path, "PackedScene"):
		return (load(path) as PackedScene).instantiate() as Unit
	return UNIT_FALLBACK.instantiate() as Unit


static func compute_stats(type_key: String, lv: int, hard: bool) -> Dictionary:
	var spec := get_spec(type_key)
	var base: Dictionary = spec["base"]
	var growth: Dictionary = spec["growth"]
	var steps := maxi(0, lv - 1)
	var stats := {}
	for key in ["hp", "str", "mag", "skl", "spd", "def", "res", "luk"]:
		stats[key] = int(base[key]) + floori(float(steps) * float(growth[key]))
	stats["move"] = int(base["move"])
	stats["con"] = int(base["con"])
	if not hard:
		# 正常难度在同模版上整体柔和化：降低高威胁输出与追击压力，保证容错
		stats["hp"] = maxi(14, stats["hp"] - 2)
		if stats["str"] > 0:
			stats["str"] = maxi(3, stats["str"] - 1)
		if stats["mag"] > 0:
			stats["mag"] = maxi(3, stats["mag"] - 1)
		stats["spd"] = maxi(2, stats["spd"] - 1)
		stats["def"] = maxi(1, stats["def"] - 1)
	return stats
