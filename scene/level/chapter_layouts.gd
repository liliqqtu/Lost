extends RefCounted

const TITLES := ["一寸之遥的呼吸", "向崖底纵越之人", "风缘花亭", "守门的勇者", "白石关开市", "灰苇渡", "换防之前",
	"水册上的名字", "长堤回声", "无人应铃"]
const LABELS := ["序章", "第一章", "第二章", "第三章", "第四章", "第五章", "第六章", "第七章", "第八章", "第九章"]

## 各章单位布局（序章至终章）：
## 正常难度仅含 base；困难难度自动合并 hard_extra，且对同名 id 应用 hard_override。
const CHAPTERS := {
	0: {
		"base": [
			["te", -2, -6, 0],
			["isar", 2, 0, 0, {"wave": 2, "hidden_start": true}],
			["zaka", 0, 4, 1, {"node_name": "Zaka", "type": "brigand", "name": "扎卡", "info": "狂徒头目 · 扎卡", "boss": true, "lv": 3, "hp": 22, "str": 6, "skl": 5, "spd": 5, "def": 4, "res": 1, "items": ["hatchet", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["bandit_a", 1, 2, 1, {"node_name": "Bandit3", "type": "brigand", "lv": 1, "items": ["iron_axe"], "hidden_start": true}],
			["bandit_b", 3, -2, 1, {"node_name": "Bandit2", "type": "mercenary", "name": "劫道匪徒", "lv": 1, "items": ["iron_sword"], "hidden_start": true}],
		],
		"hard_override": {
			"zaka": {"hp": 24, "str": 7, "skl": 6, "spd": 6, "def": 5, "res": 2},
		},
		"hard_extra": [
			["bandit_c", -2, 3, 1, {"node_name": "BanditC", "type": "brigand", "name": "荒原山贼", "lv": 1, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4, "hidden_start": true}],
		],
	},
	1: {
		"base": [
			["te", 6, 1, 0], ["isar", 7, 1, 0],
			["reyn", 8, 7, 2, {"wounded": true}],
			["vera", 5, 5, 2],
			["convoy_a", 9, 5, 2, {"node_name": "ConvoyA", "scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "商队粮车", "info": "载满粮食的商队马车，挤在官道上无法掉头", "lv": 1, "hp": 28, "str": 0, "skl": 0, "spd": 3, "def": 7, "res": 4, "luk": 5, "con": 20, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["convoy_b", 9, 6, 2, {"node_name": "ConvoyB", "scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "商队粮车", "info": "载满粮食的商队马车，挤在官道上无法掉头", "lv": 1, "hp": 28, "str": 0, "skl": 0, "spd": 3, "def": 7, "res": 4, "luk": 5, "con": 20, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["convoy_c", 9, 7, 2, {"node_name": "ConvoyC", "scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "商队药车", "info": "车队商人随行的药材马车，挤在崖下路心", "lv": 1, "hp": 28, "str": 0, "skl": 0, "spd": 3, "def": 7, "res": 4, "luk": 5, "con": 20, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["boss", 9, 14, 1, {"node_name": "Boss", "type": "general", "name": "布雷特", "info": "断风寨主 · 布雷特", "boss": true, "lv": 5, "hp": 28, "str": 8, "skl": 6, "spd": 4, "def": 7, "res": 3, "luk": 3, "move": 0, "items": ["iron_axe", "hand_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["bandit1", 14, 5, 1, {"node_name": "Bandit1", "type": "brigand", "lv": 2, "items": ["iron_axe"]}],
			["bandit2", 7, 11, 1, {"node_name": "Bandit2", "type": "brigand", "lv": 2, "items": ["iron_axe"]}],
			["soldier_a", 9, 10, 1, {"type": "soldier", "lv": 2, "items": ["iron_lance", "vulnerary"], "drop": true}],
			["archer_a", 10, 11, 1, {"type": "archer", "lv": 2, "items": ["iron_bow"]}],
			["fighter_a", 8, 12, 1, {"type": "fighter", "lv": 3, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mercenary_a", 10, 12, 1, {"type": "mercenary", "lv": 2, "items": ["iron_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
		],
		"hard_override": {
			"boss": {"hp": 30, "str": 9, "skl": 7, "spd": 5, "def": 8, "res": 4},
		},
		"hard_extra": [
			["archer_b", 9, 15, 1, {"type": "archer", "lv": 3, "items": ["iron_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["mage_a", 8, 17, 1, {"type": "mage", "lv": 3, "items": ["fire", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["wave_a", 14, 3, 1, {"type": "brigand", "name": "崖顶山贼", "lv": 2, "items": ["hatchet"], "wave": 3}],
		],
	},
	2: {
		"base": [
			["te", 7, 9, 0], ["isar", 8, 9, 0], ["vera", 9, 11, 0], ["elaine", 10, 9, 0],
			["chloe", 4, 8, 2], ["reyn", 8, 12, 2, {"wounded": true}],
			["wounded_a", 7, 13, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "受伤车夫", "wounded": true, "move": 0}],
			["wounded_b", 10, 13, 2, {"scene_path": "res://scene/character/units/npc/villager_f.tscn", "name": "受伤旅客", "wounded": true, "move": 0}],
			["captain", 8, 4, 1, {"type": "hero", "name": "袭击队长", "boss": true, "lv": 5, "hp": 28, "str": 9, "skl": 8, "spd": 7, "def": 6, "res": 3, "items": ["steel_sword", "hand_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["raider_a", 4, 4, 1, {"type": "fighter", "lv": 3, "items": ["iron_axe"]}],
			["raider_b", 13, 3, 1, {"type": "cavalier", "lv": 3, "items": ["iron_lance", "javelin"]}],
			["bow_a", 11, 3, 1, {"type": "archer", "lv": 3, "items": ["iron_bow"]}],
			["raider_c", 9, 3, 1, {"type": "soldier", "lv": 3, "items": ["iron_lance"]}],
			["reinforce_a", 5, 2, 1, {"type": "fighter", "lv": 3, "items": ["iron_axe"], "wave": 2}],
			["reinforce_b", 12, 2, 1, {"type": "myrmidon", "lv": 3, "items": ["iron_sword"], "wave": 3}],
			["reinforce_c", 13, 2, 1, {"type": "archer", "lv": 4, "items": ["steel_bow"], "wave": 4}],
			["reinforce_d", 4, 2, 1, {"type": "knight", "lv": 4, "items": ["iron_lance", "chest_key"], "drop": true, "wave": 4}],
		],
		"hard_override": {
			"captain": {"hp": 30, "str": 10, "skl": 9, "spd": 8, "def": 7, "res": 4},
		},
		"hard_extra": [
			["priest_a", 7, 2, 1, {"type": "priest", "lv": 3, "items": ["heal", "vulnerary"], "drop": true}],
			["reinforce_e", 12, 1, 1, {"type": "mage", "lv": 3, "items": ["fire"], "wave": 2}],
			["reinforce_f", 5, 1, 1, {"type": "cavalier", "lv": 4, "items": ["iron_sword"], "wave": 3}],
		],
	},
	3: {
		"base": [
			["te", 19, 27, 0], ["isar", 20, 27, 0], ["vera", 21, 27, 0], ["reyn", 18, 28, 0],
			["elaine", 20, 28, 0], ["chloe", 21, 28, 0, {"optional": true}],
			["bren", 18, 26, 0], ["lyra", 19, 28, 0],
			["oren", 5, 5, 2, {"wounded": true}],
			["mason_a", 4, 6, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "先到的瓦匠", "hp": 22, "def": 5}],
			["mason_b", 5, 6, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "后到的瓦匠", "hp": 22, "def": 5}],
			["beast_a", 16, 22, 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 4, "items": ["iron_axe"]}],
			["beast_b", 13, 17, 1, {"type": "beast_prowler", "name": "灰白魔物", "lv": 4, "items": ["hatchet"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["shaman_a", 15, 16, 1, {"type": "shaman", "lv": 4, "items": ["flux", "pure_water"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_c", 11, 13, 1, {"type": "beast_stone", "name": "甲壳魔物", "lv": 5, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_d", 9, 6, 1, {"type": "beast_prowler", "name": "灰白魔物", "lv": 5, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_e", 14, 4, 1, {"type": "beast_stone", "name": "守闸魔物", "lv": 6, "items": ["steel_axe", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_f", 21, 10, 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 5, "items": ["iron_axe"], "wave": 2}],
			["beast_g", 13, 1, 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 5, "items": ["hatchet"], "wave": 2}],
			["beast_i", 13, 2, 1, {"type": "beast_stone", "name": "山腹魔物", "lv": 6, "items": ["steel_axe"], "wave": 4}],
		],
		"hard_extra": [
			["shaman_b", 11, 6, 1, {"type": "shaman", "lv": 5, "items": ["flux"], "ai_mode": Unit.AIMode.HOLD}],
			["priest_a", 15, 5, 1, {"type": "priest", "lv": 4, "items": ["heal", "torch_item"], "drop": true}],
			["beast_h", 21, 11, 1, {"type": "brigand", "name": "暗道匪徒", "lv": 5, "items": ["iron_axe"], "wave": 3}],
			["beast_j", 21, 12, 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 5, "items": ["iron_axe"], "wave": 4}],
		],
	},
	4: {
		"base": [
			["te", 11, 20, 0], ["isar", 12, 20, 0], ["vera", 13, 20, 0], ["reyn", 10, 20, 0],
			["elaine", 14, 20, 0], ["chloe", 11, 21, 0, {"optional": true}],
			["bren", 12, 21, 0, {"optional": true}], ["lyra", 13, 21, 0, {"optional": true}],
			["rohan", 8, 13, 2],
			["chief", 16, 3, 1, {"type": "general", "name": "闸房头目", "boss": true, "lv": 7, "hp": 32, "str": 10, "skl": 8, "spd": 5, "def": 9, "res": 4, "move": 0, "items": ["steel_lance", "javelin", "blue_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["raider_a", 16, 5, 1, {"type": "knight", "lv": 6, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["raider_b", 13, 5, 1, {"type": "archer", "lv": 6, "items": ["steel_bow"], "ai_mode": Unit.AIMode.HOLD}],
			["raider_c", 24, 13, 1, {"type": "brigand", "name": "东街匪徒", "lv": 5, "items": ["iron_axe"]}],
			["beast_a", 9, 8, 1, {"type": "beast_stone", "name": "街市魔物", "lv": 6, "items": ["steel_axe"]}],
			["beast_b", 10, 11, 1, {"type": "beast_prowler", "name": "街市魔物", "lv": 5, "items": ["iron_axe"]}],
			["beast_c", 8, 15, 1, {"type": "beast_prowler", "name": "街市魔物", "lv": 5, "items": ["hatchet"]}],
			["beast_f", 20, 14, 1, {"type": "beast_prowler", "name": "街市魔物", "lv": 5, "items": ["iron_axe"]}],
			["beast_d", 9, 1, 1, {"type": "beast_prowler", "name": "闯关魔物", "lv": 6, "items": ["iron_axe"], "wave": 2}],
			["beast_e", 10, 1, 1, {"type": "beast_stone", "name": "闯关魔物", "lv": 6, "items": ["steel_axe"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 34, "str": 11, "skl": 9, "spd": 6, "def": 10, "res": 5},
		},
		"hard_extra": [
			["raider_d", 2, 14, 1, {"type": "brigand", "name": "西巷匪徒", "lv": 5, "items": ["iron_axe", "vulnerary"], "drop": true}],
			["mage_a", 15, 4, 1, {"type": "mage", "lv": 6, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["priest_a", 17, 4, 1, {"type": "priest", "lv": 5, "items": ["mend", "vulnerary"], "drop": true}],
			["cav_a", 10, 2, 1, {"type": "cavalier", "lv": 6, "items": ["iron_lance"], "wave": 2}],
			["shaman_a", 9, 2, 1, {"type": "shaman", "lv": 6, "items": ["flux"], "wave": 4}],
		],
	},
	5: {
		"base": [
			["te", 5, 10, 0], ["isar", 4, 11, 0], ["vera", 3, 11, 0], ["reyn", 5, 11, 0],
			["elaine", 4, 12, 0], ["chloe", 3, 12, 0, {"optional": true}], ["rohan", 3, 10, 0, {"optional": true}],
			["bren", 2, 10, 0, {"optional": true}], ["lyra", 2, 11, 0, {"optional": true}],
			["adaella", 6, 12, 0],
			["torch", 7, 3, 1, {"type": "thief", "name": "火把手", "lv": 6, "hp": 22, "str": 5, "spd": 11, "def": 4, "move": 2, "items": ["iron_sword", "red_gem"], "drop": true}],
			["chief", 11, 11, 1, {"type": "hero", "name": "渡口头目", "boss": true, "lv": 8, "hp": 33, "str": 10, "skl": 10, "spd": 9, "def": 7, "res": 5, "move": 0, "items": ["steel_sword", "hand_axe", "silver_sword"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["archer_a", 8, 8, 1, {"type": "archer", "name": "堤上弓手", "lv": 6, "items": ["steel_bow"], "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["archer_b", 8, 5, 1, {"type": "archer", "name": "堤上弓手", "lv": 6, "items": ["iron_bow"]}],
			["raider_a", 7, 6, 1, {"type": "cavalier", "lv": 6, "items": ["iron_lance", "horseslayer"]}],
			["raider_b", 8, 10, 1, {"type": "knight", "lv": 7, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["raider_c", 16, 5, 1, {"type": "wyvern", "lv": 6, "items": ["iron_lance", "javelin"]}],
			["raider_d", 19, 8, 1, {"type": "mercenary", "lv": 6, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
		],
		"hard_override": {
			"torch": {"hp": 24, "str": 6, "spd": 12, "def": 5, "move": 3},
			"chief": {"hp": 35, "str": 11, "skl": 11, "spd": 10, "def": 8, "res": 6},
		},
		"hard_extra": [
			["mage_a", 7, 9, 1, {"type": "mage", "lv": 6, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["priest_a", 12, 11, 1, {"type": "priest", "lv": 6, "items": ["mend"]}],
		],
	},
	6: {
		"base": [
			["te", 4, 7, 0], ["isar", 5, 7, 0], ["vera", 3, 7, 0], ["reyn", 6, 7, 0],
			["elaine", 3, 8, 0], ["chloe", 4, 8, 0, {"optional": true}], ["rohan", 5, 8, 0, {"optional": true}],
			["bren", 2, 7, 0, {"optional": true}], ["lyra", 2, 8, 0, {"optional": true}],
			["cade", 4, 6, 0], ["adaella", 19, 12, 0],
			["chief", 8, 2, 1, {"type": "paladin", "name": "夺铃领队", "boss": true, "lv": 10, "hp": 36, "str": 10, "skl": 11, "spd": 10, "def": 9, "res": 6, "items": ["silver_sword", "spear", "silver_lance"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 6}],
			["raider_a", 6, 2, 1, {"type": "cavalier", "lv": 8, "items": ["steel_lance", "horseslayer"]}],
			["raider_b", 10, 3, 1, {"type": "archer", "lv": 7, "items": ["longbow"]}],
			["raider_c", 8, 8, 1, {"type": "mercenary", "lv": 7, "items": ["killing_edge"]}],
			["raider_d", 14, 10, 1, {"type": "knight", "lv": 8, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["raider_e", 18, 13, 1, {"type": "fighter", "lv": 7, "items": ["steel_axe", "hand_axe"]}],
			["raider_f", 19, 9, 1, {"type": "archer", "lv": 7, "items": ["steel_bow"]}],
			["raider_g", 2, 2, 1, {"type": "cavalier", "lv": 8, "items": ["steel_lance"], "wave": 3}],
			["raider_h", 10, 2, 1, {"type": "hero", "lv": 9, "items": ["steel_axe", "hand_axe"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 38, "str": 13, "skl": 12, "spd": 11, "def": 10, "res": 7},
		},
		"hard_extra": [
			["mage_a", 15, 9, 1, {"type": "mage", "lv": 7, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["priest_a", 7, 1, 1, {"type": "priest", "lv": 7, "items": ["mend"]}],
			["wave_2a", 2, 2, 1, {"type": "myrmidon", "lv": 8, "items": ["steel_sword"], "wave": 2}],
			["wave_2b", 4, 1, 1, {"type": "shaman", "lv": 8, "items": ["flux"], "wave": 2}],
			["wave_3b", 12, 4, 1, {"type": "wyvern", "lv": 8, "items": ["steel_lance"], "wave": 3}],
			["wave_4b", 18, 16, 1, {"type": "brigand", "lv": 8, "items": ["hand_axe"], "wave": 4}],
		],
	},
	7: {
		"base": [
			["te", 5, 14, 0], ["isar", 6, 14, 0], ["vera", 5, 15, 0], ["reyn", 6, 13, 0],
			["elaine", 6, 15, 0], ["chloe", 7, 14, 0, {"optional": true}],
			["rohan", 4, 14, 0, {"optional": true}], ["bren", 7, 15, 0, {"optional": true}],
			["lyra", 4, 15, 0, {"optional": true}], ["adaella", 8, 13, 0], ["cade", 5, 13, 0],
			["liting", 3, 10, 2],
			["chief", 16, 4, 1, {"type": "knight", "name": "维铎", "info": "封住盐闸的军官，奉命截收水册。", "boss": true, "lv": 11, "hp": 38, "str": 12, "skl": 10, "spd": 7, "def": 12, "res": 6, "luk": 4, "move": 0, "items": ["steel_lance", "short_spear", "pure_water"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["watch_west", 6, 8, 1, {"type": "soldier", "name": "巡闸枪兵", "lv": 7, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_west", 7, 6, 1, {"type": "archer", "lv": 7, "items": ["iron_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["rider_west", 6, 3, 1, {"type": "cavalier", "lv": 8, "items": ["iron_sword", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_east", 15, 9, 1, {"type": "knight", "name": "守桥重甲", "lv": 8, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mage_east", 16, 7, 1, {"type": "mage", "lv": 8, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["archivist_guard", 18, 4, 1, {"type": "mercenary", "lv": 8, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["watch_east", 13, 12, 1, {"type": "fighter", "lv": 7, "items": ["iron_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_scout", 6, 2, 1, {"type": "soldier", "name": "北岸巡兵", "lv": 8, "items": ["javelin"], "wave": 3}],
			["wave_rider", 20, 1, 1, {"type": "wyvern", "name": "河道巡骑", "lv": 7, "items": ["iron_lance"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 41, "str": 13, "skl": 11, "spd": 8, "def": 13, "res": 7},
		},
		"hard_extra": [
			["shaman_west", 8, 5, 1, {"type": "shaman", "lv": 8, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_east", 16, 10, 1, {"type": "archer", "lv": 8, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["archive_mage", 19, 2, 1, {"type": "mage", "lv": 8, "items": ["elfire"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_bow", 7, 2, 1, {"type": "archer", "lv": 8, "items": ["steel_bow"], "wave": 3}],
		],
	},
	8: {
		"base": [
			["te", 11, 15, 0], ["isar", 12, 15, 0], ["vera", 11, 16, 0], ["reyn", 11, 14, 0],
			["elaine", 12, 16, 0], ["chloe", 13, 15, 0, {"optional": true}],
			["rohan", 10, 16, 0, {"optional": true}], ["bren", 10, 15, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["adaella", 13, 14, 0], ["cade", 12, 14, 0],
			["liting", 14, 15, 0, {"optional": true}],
			["chief", 11, 3, 1, {"type": "general", "name": "灰侯", "info": "守在长堤上的魔将，随身系着失窃的第一枚召魔铃。", "boss": true, "lv": 4, "hp": 45, "str": 15, "skl": 10, "spd": 8, "def": 14, "res": 8, "luk": 5, "move": 0, "items": ["steel_axe", "tomahawk", "elixir"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["beast_road", 11, 10, 1, {"type": "beast_stone", "name": "堤心魔物", "lv": 8, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["beast_west", 4, 10, 1, {"type": "beast_prowler", "name": "西闸魔物", "lv": 8, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["beast_east", 20, 9, 1, {"type": "beast_stone", "name": "东闸魔物", "lv": 8, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_west", 2, 10, 1, {"type": "archer", "lv": 8, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_east", 21, 7, 1, {"type": "archer", "lv": 8, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["shaman_levee", 12, 6, 1, {"type": "shaman", "lv": 9, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["sentry_north", 13, 4, 1, {"type": "soldier", "lv": 9, "items": ["short_spear"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_west", 2, 7, 1, {"type": "beast_prowler", "name": "西渠魔物", "lv": 8, "items": ["hatchet"], "wave": 3, "stop_when": "west"}],
			["wave_east", 21, 5, 1, {"type": "beast_prowler", "name": "东渠魔物", "lv": 8, "items": ["iron_axe"], "wave": 3, "stop_when": "east"}],
			["wave_west_late", 2, 6, 1, {"type": "beast_stone", "name": "西渠魔物", "lv": 9, "items": ["steel_axe"], "wave": 5, "stop_when": "west"}],
			["wave_east_late", 21, 6, 1, {"type": "beast_stone", "name": "东渠魔物", "lv": 9, "items": ["steel_axe"], "wave": 5, "stop_when": "east"}],
		],
		"hard_override": {
			"chief": {"hp": 49, "str": 16, "skl": 12, "spd": 9, "def": 15, "res": 9},
		},
		"hard_extra": [
			["mage_east", 20, 10, 1, {"type": "mage", "lv": 9, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wyvern_levee", 10, 8, 1, {"type": "wyvern", "lv": 8, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_west_extra", 1, 7, 1, {"type": "beast_prowler", "name": "西渠魔物", "lv": 8, "items": ["iron_axe"], "wave": 4, "stop_when": "west"}],
			["wave_east_extra", 22, 5, 1, {"type": "beast_prowler", "name": "东渠魔物", "lv": 8, "items": ["hatchet"], "wave": 4, "stop_when": "east"}],
		],
	},
	9: {
		"base": [
			["te", 11, 15, 0], ["isar", 10, 15, 0], ["vera", 10, 16, 0], ["reyn", 9, 15, 0],
			["elaine", 11, 16, 0], ["chloe", 9, 16, 0, {"optional": true}],
			["rohan", 8, 15, 0, {"optional": true}], ["bren", 13, 15, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["adaella", 12, 16, 0], ["cade", 12, 15, 0],
			["liting", 8, 16, 0, {"optional": true}],
			["chief", 11, 3, 1, {"type": "shaman", "scene_path": "res://scene/character/units/enemy/druid_m.tscn", "name": "赫珀", "info": "召集人手盗取三枚召魔铃，在回声台主持合鸣。", "boss": true, "lv": 7, "hp": 45, "str": 0, "mag": 14, "skl": 13, "spd": 10, "def": 9, "res": 12, "luk": 6, "con": 8, "move": 0, "items": ["flux", "luna"], "ai_mode": Unit.AIMode.HOLD, "hidden_start": true}],
			["guardian_low", 4, 9, 1, {"type": "knight", "name": "下层护卫", "lv": 9, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guardian_high", 17, 6, 1, {"type": "beast_stone", "name": "回声台魔物", "lv": 10, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["archer_low", 7, 11, 1, {"type": "archer", "lv": 9, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_stair", 10, 10, 1, {"type": "mercenary", "lv": 10, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_east", 15, 11, 1, {"type": "fighter", "lv": 10, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mage_east", 18, 8, 1, {"type": "mage", "lv": 10, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["keeper_west", 9, 5, 1, {"type": "shaman", "lv": 10, "items": ["flux"], "ai_mode": Unit.AIMode.HOLD}],
			["keeper_east", 13, 5, 1, {"type": "soldier", "lv": 10, "items": ["short_spear"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_low", 2, 6, 1, {"type": "beast_prowler", "name": "回声台魔物", "lv": 9, "items": ["hatchet"], "wave": 4, "stop_when": "lower_seal"}],
			["wave_high", 20, 6, 1, {"type": "beast_prowler", "name": "回声台魔物", "lv": 9, "items": ["iron_axe"], "wave": 5, "stop_when": "upper_seal"}],
		],
		"hard_override": {
			"chief": {"hp": 50, "mag": 16, "skl": 14, "spd": 11, "def": 10, "res": 14},
		},
		"hard_extra": [
			["beast_stair", 12, 10, 1, {"type": "beast_prowler", "name": "回声台魔物", "lv": 10, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_high", 19, 5, 1, {"type": "myrmidon", "lv": 10, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["priest_high", 20, 5, 1, {"type": "priest", "lv": 10, "items": ["mend"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_low_extra", 3, 6, 1, {"type": "shaman", "lv": 10, "items": ["flux"], "wave": 4, "stop_when": "lower_seal"}],
		],
	},
}

## 兼容旧调用：LAYOUTS[chapter] 默认返回当前难度配置。
const LAYOUTS := {}


static func get_layout(chapter: int, hard: bool = false) -> Array:
	var spec: Dictionary = CHAPTERS.get(chapter, {})
	if spec.is_empty():
		return []
	var result: Array = []
	var overrides: Dictionary = spec.get("hard_override", {}) if hard else {}
	for entry in spec.get("base", []):
		var copy: Array = entry.duplicate(true)
		var id: String = copy[0]
		if overrides.has(id):
			var opts: Dictionary = copy[4] if copy.size() > 4 else {}
			opts.merge(overrides[id], true)
			if copy.size() <= 4:
				copy.append(opts)
			else:
				copy[4] = opts
		result.append(copy)
	if hard:
		for extra in spec.get("hard_extra", []):
			result.append(extra.duplicate(true))
	return result
