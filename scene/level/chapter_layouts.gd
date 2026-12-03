extends RefCounted

const LATE := preload("res://scene/level/chapter_layouts_late.gd")
const TITLES := ["一寸之遥的呼吸", "向崖底纵越之人", "风缘花亭", "守门的勇者", "白石关开市", "灰苇渡", "换防之前",
	"水册上的名字", "长堤回声", "无人应铃", "退回来的信", "谁签的字", "白桥两端",
	"迟到的军号", "交铃之日", "弓架下的印", "霜门初响", "再过长堤", "渡口不认印",
	"守枪人的席位", "雪线上的车辙", "出城的人", "内门失守", "王的证人", "换夜的人来了"]
const LABELS := ["序章", "第一章", "第二章", "第三章", "第四章", "第五章", "第六章", "第七章", "第八章", "第九章",
	"第十章", "第十一章", "第十二章", "第十三章", "第十四章", "第十五章", "第十六章", "第十七章", "第十八章",
	"第十九章", "第二十章", "第二十一章", "第二十二章", "第二十三章", "第二十四章"]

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
			["te", 11, 15, 0], ["isar", 15, 15, 0], ["vera", 11, 16, 0], ["reyn", 11, 14, 0],
			["elaine", 12, 16, 0], ["chloe", 13, 15, 0, {"optional": true}],
			["rohan", 10, 16, 0, {"optional": true}], ["bren", 10, 15, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["adaella", 13, 14, 0], ["cade", 12, 14, 0],
			["liting", 14, 15, 0, {"optional": true}],
			["chief", 12, 3, 1, {"type": "general", "name": "灰侯", "info": "沿中央长堤逼近的魔将，腕上系着失窃的第一枚召魔铃。", "boss": true, "map_only": true, "lv": 4, "hp": 45, "str": 15, "skl": 10, "spd": 8, "def": 14, "res": 8, "luk": 5, "move": 0, "items": [], "ai_mode": Unit.AIMode.HOLD}],
			["beast_road", 11, 10, 1, {"type": "beast_stone", "name": "堤心魔物", "lv": 8, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["beast_west", 4, 10, 1, {"type": "beast_prowler", "name": "西闸魔物", "lv": 8, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["beast_east", 20, 9, 1, {"type": "beast_stone", "name": "东闸魔物", "lv": 8, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_west", 3, 9, 1, {"type": "archer", "lv": 8, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_east", 22, 7, 1, {"type": "archer", "lv": 8, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["shaman_levee", 12, 6, 1, {"type": "shaman", "lv": 9, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["sentry_north", 13, 4, 1, {"type": "soldier", "lv": 9, "items": ["short_spear"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_west", 2, 5, 1, {"type": "beast_prowler", "name": "西渠魔物", "lv": 8, "items": ["hatchet"], "wave": 3, "stop_when": "west"}],
			["wave_east", 23, 5, 1, {"type": "beast_prowler", "name": "东渠魔物", "lv": 8, "items": ["iron_axe"], "wave": 3, "stop_when": "east"}],
			["wave_west_late", 3, 5, 1, {"type": "beast_stone", "name": "西渠魔物", "lv": 9, "items": ["steel_axe"], "wave": 5, "stop_when": "west"}],
			["wave_east_late", 22, 5, 1, {"type": "beast_stone", "name": "东渠魔物", "lv": 9, "items": ["steel_axe"], "wave": 5, "stop_when": "east"}],
		],
		"hard_extra": [
			["mage_east", 22, 11, 1, {"type": "mage", "lv": 9, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wyvern_levee", 10, 8, 1, {"type": "wyvern", "lv": 8, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_west_extra", 3, 6, 1, {"type": "beast_prowler", "name": "西渠魔物", "lv": 8, "items": ["iron_axe"], "wave": 4, "stop_when": "west"}],
			["wave_east_extra", 22, 6, 1, {"type": "beast_prowler", "name": "东渠魔物", "lv": 8, "items": ["hatchet"], "wave": 4, "stop_when": "east"}],
		],
	},
	9: {
		"base": [
			["te", 11, 15, 0], ["isar", 10, 15, 0], ["vera", 10, 16, 0], ["reyn", 9, 15, 0],
			["elaine", 11, 16, 0], ["chloe", 9, 16, 0, {"optional": true}],
			["rohan", 8, 15, 0, {"optional": true}], ["bren", 13, 15, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["adaella", 12, 16, 0], ["cade", 12, 15, 0],
			["liting", 8, 16, 0, {"optional": true}],
			["chief", 11, 3, 1, {"type": "shaman", "scene_path": "res://scene/character/units/enemy/druid_m.tscn", "name": "赫珀", "info": "奉王室出库令试响第三枚召魔铃，留在北厅等候回信。", "boss": true, "lv": 7, "hp": 45, "str": 0, "mag": 14, "skl": 13, "spd": 10, "def": 9, "res": 12, "luk": 6, "con": 8, "move": 0, "items": ["flux", "luna"], "ai_mode": Unit.AIMode.HOLD, "hidden_start": true}],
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
	10: {
		"base": [
			["te", 10, 15, 0], ["miko", 9, 14, 0], ["isar", 11, 15, 0], ["vera", 9, 15, 0],
			["reyn", 10, 14, 0], ["elaine", 11, 14, 0], ["adaella", 8, 14, 0], ["cade", 12, 14, 0],
			["chloe", 8, 15, 0, {"optional": true}], ["rohan", 7, 15, 0, {"optional": true}],
			["bren", 12, 15, 0, {"optional": true}], ["lyra", 13, 15, 0, {"optional": true}],
			["liting", 11, 16, 0, {"optional": true}],
			["chief", 10, 4, 1, {"type": "hero", "name": "花亭袭队队长", "info": "奉命封锁菜市街口并扣押往来文书的剑士头目。", "boss": true, "lv": 7, "hp": 38, "str": 13, "skl": 12, "spd": 11, "def": 10, "res": 6, "luk": 6, "move": 0, "items": ["steel_sword", "hand_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["west_guard", 3, 7, 1, {"type": "fighter", "name": "西巷封路卒", "lv": 10, "items": ["steel_axe", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["east_guard", 16, 7, 1, {"type": "soldier", "name": "东棚截车兵", "lv": 10, "items": ["short_spear"], "ai_mode": Unit.AIMode.HOLD}],
			["sword_mid", 6, 9, 1, {"type": "myrmidon", "lv": 9, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["lance_west", 3, 11, 1, {"type": "soldier", "lv": 9, "items": ["iron_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_east", 16, 10, 1, {"type": "archer", "lv": 9, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mage_north", 13, 6, 1, {"type": "mage", "lv": 10, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["cav_east", 18, 8, 1, {"type": "cavalier", "lv": 10, "items": ["steel_lance", "chest_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["knight_north", 7, 4, 1, {"type": "knight", "lv": 10, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_west", 2, 4, 1, {"type": "thief", "name": "翻窗斥候", "lv": 10, "items": ["steel_sword", "door_key"], "drop": true, "wave": 3}],
			["wave_east", 19, 4, 1, {"type": "cavalier", "name": "北门追骑", "lv": 10, "items": ["steel_sword"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 42, "str": 14, "skl": 13, "spd": 12, "def": 11, "res": 7},
		},
		"hard_extra": [
			["priest_guard", 12, 4, 1, {"type": "priest", "lv": 10, "items": ["mend"], "ai_mode": Unit.AIMode.HOLD}],
			["axe_east", 15, 11, 1, {"type": "fighter", "lv": 10, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_hard", 1, 12, 1, {"type": "mercenary", "lv": 10, "items": ["steel_sword"], "wave": 3}],
		],
	},
	11: {
		"base": [
			["te", 12, 17, 0], ["miko", 11, 17, 0], ["cade", 13, 17, 0], ["isar", 11, 16, 0],
			["vera", 13, 16, 0], ["reyn", 12, 16, 0], ["elaine", 14, 17, 0], ["adaella", 15, 17, 0],
			["chloe", 10, 17, 0, {"optional": true}], ["rohan", 10, 16, 0, {"optional": true}],
			["bren", 14, 16, 0, {"optional": true}], ["lyra", 15, 16, 0, {"optional": true}],
			["liting", 11, 18, 0, {"optional": true}],
			["quartermaster", 3, 13, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/quartermaster.tres", "name": "军需官", "info": "当年替冷杉堡粮车盖印的军需官，随身收着对账存根。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["carter", 21, 13, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/story_carter.tres", "name": "车夫", "info": "经手冷杉堡粮车出入库签收的老车夫。", "lv": 6, "hp": 26, "def": 6, "res": 3, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["sergeant", 19, 7, 2, {"scene_path": "res://scene/character/units/enemy/knight_m.tscn", "name": "旧班军士", "info": "认得凯德所携盾牌的堡门旧班军士，守在换班哨口内侧。", "lv": 10, "hp": 34, "str": 12, "skl": 9, "spd": 6, "def": 14, "res": 4, "move": 0, "items": ["iron_lance"], "ai_mode": Unit.AIMode.HOLD}],
			["chief", 12, 4, 1, {"type": "general", "name": "押解队长", "info": "看守冷杉堡外院并封锁坡口归路的重甲队长。", "boss": true, "lv": 6, "hp": 44, "str": 15, "skl": 11, "spd": 8, "def": 15, "res": 7, "luk": 5, "move": 0, "items": ["short_spear", "steel_axe", "blue_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["old_guard_a", 19, 6, 1, {"type": "soldier", "name": "旧班哨兵", "lv": 10, "items": ["steel_lance"], "ai_mode": Unit.AIMode.HOLD}],
			["old_guard_b", 21, 7, 1, {"type": "archer", "name": "旧班哨兵", "lv": 10, "items": ["steel_bow"], "ai_mode": Unit.AIMode.HOLD}],
			["ward_knight", 4, 15, 1, {"type": "knight", "lv": 10, "items": ["steel_lance", "chest_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["vault_guard", 3, 9, 1, {"type": "fighter", "lv": 11, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["shed_mercenary", 19, 14, 1, {"type": "mercenary", "lv": 11, "items": ["steel_sword", "door_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["hall_mage", 13, 10, 1, {"type": "mage", "lv": 11, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["hall_cav", 15, 8, 1, {"type": "cavalier", "lv": 11, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_gate_archer", 5, 7, 1, {"type": "archer", "lv": 10, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["grain_pursuer_a", 5, 2, 1, {"type": "cavalier", "name": "旧仓追兵", "lv": 11, "items": ["steel_lance"], "event_wave": "grain_pursuers", "wave": 99, "hidden_start": true}],
			["grain_pursuer_b", 6, 1, 1, {"type": "fighter", "name": "旧仓追兵", "lv": 11, "items": ["steel_axe"], "event_wave": "grain_pursuers", "wave": 99, "hidden_start": true}],
			["shift_wave_a", 9, 18, 1, {"type": "myrmidon", "name": "换班追兵", "lv": 11, "items": ["steel_sword"], "wave": 3}],
			["shift_wave_b", 12, 18, 1, {"type": "shaman", "name": "换班追兵", "lv": 11, "items": ["flux"], "wave": 3}],
		],
		"hard_override": {
			"chief": {"hp": 48, "str": 16, "skl": 12, "spd": 9, "def": 16, "res": 8},
		},
		"hard_extra": [
			["hall_knight", 10, 9, 1, {"type": "knight", "lv": 11, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["court_wyvern", 16, 2, 1, {"type": "wyvern", "lv": 11, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["shift_wave_c", 10, 19, 1, {"type": "archer", "lv": 11, "items": ["steel_bow"], "wave": 3}],
		],
	},
	12: {
		"base": [
			["te", 12, 17, 0], ["miko", 11, 17, 0], ["isar", 11, 16, 0], ["vera", 13, 17, 0],
			["reyn", 13, 16, 0], ["elaine", 12, 16, 0], ["adaella", 14, 16, 0], ["cade", 10, 16, 0],
			["chloe", 10, 17, 0, {"optional": true}], ["rohan", 14, 17, 0, {"optional": true}],
			["bren", 15, 16, 0, {"optional": true}], ["lyra", 11, 18, 0, {"optional": true}],
			["liting", 13, 18, 0, {"optional": true}],
			["quartermaster", 6, 18, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/quartermaster.tres", "name": "军需官", "info": "随队押送白桥巡站原本的军需官。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["carter", 8, 18, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/story_carter.tres", "name": "车夫", "info": "熟悉白桥桥面木楔与载重路线的车夫。", "lv": 6, "hp": 26, "def": 6, "res": 3, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["ledger_cart", 9, 18, 2, {"scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "账车", "info": "装载两国巡簿原件的铁箍木车，只走宽阔桥面。", "lv": 8, "hp": 34, "def": 10, "res": 5, "move": 4, "con": 20, "ai_mode": Unit.AIMode.HOLD}],
			["shuoen", 5, 6, 2, {"ai_mode": Unit.AIMode.HOLD}],
			["chief", 14, 14, 1, {"type": "paladin", "name": "岸道队长", "info": "率队封锁白桥南端并查扣巡站重车的骑兵统领。", "boss": true, "lv": 8, "hp": 46, "str": 15, "skl": 12, "spd": 11, "def": 12, "res": 8, "luk": 7, "move": 0, "items": ["short_spear", "silver_sword", "white_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["bridge_guard", 16, 13, 1, {"type": "knight", "name": "桥头重甲", "lv": 12, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["shoal_guard", 8, 12, 1, {"type": "fighter", "name": "石滩伏兵", "lv": 11, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["shoal_mage", 7, 13, 1, {"type": "mage", "lv": 11, "items": ["thunder", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["deck_mercenary", 11, 10, 1, {"type": "mercenary", "lv": 12, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["deck_archer", 10, 9, 1, {"type": "archer", "lv": 12, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["north_wyvern", 17, 7, 1, {"type": "wyvern", "lv": 11, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["south_cav", 21, 16, 1, {"type": "cavalier", "lv": 12, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["north_shaman", 12, 3, 1, {"type": "shaman", "lv": 12, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["pursuer_south", 23, 17, 1, {"type": "cavalier", "name": "南岸追兵", "lv": 12, "items": ["steel_sword"], "wave": 2}],
			["pursuer_north", 17, 2, 1, {"type": "pegasus", "name": "北坡追兵", "lv": 12, "items": ["short_spear"], "wave": 2}],
		],
		"hard_override": {
			"chief": {"hp": 50, "str": 16, "skl": 13, "spd": 12, "def": 13, "res": 9},
		},
		"hard_extra": [
			["north_paladin", 18, 4, 1, {"type": "paladin", "lv": 6, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["bridge_priest", 14, 9, 1, {"type": "priest", "lv": 12, "items": ["physic"], "ai_mode": Unit.AIMode.HOLD}],
			["pursuer_hard", 2, 15, 1, {"type": "myrmidon", "name": "西岸追兵", "lv": 12, "items": ["killing_edge"], "wave": 2}],
		],
	},
	13: {
		"base": [
			["te", 10, 17, 0], ["miko", 9, 17, 0], ["isar", 11, 17, 0], ["vera", 10, 18, 0],
			["reyn", 9, 18, 0], ["elaine", 11, 18, 0], ["adaella", 8, 17, 0], ["cade", 12, 17, 0],
			["chloe", 8, 18, 0, {"optional": true}], ["rohan", 12, 18, 0, {"optional": true}], ["bren", 7, 17, 0, {"optional": true}],
			["lyra", 13, 17, 0, {"optional": true}], ["liting", 7, 18, 0, {"optional": true}], ["shuoen", 13, 18, 0, {"optional": true}],
			["modan", 11, 2, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/modan.tres", "name": "莫丹", "info": "守在旱石哨地窖梯口前的老旗手，等两侧火盆点亮后吹响号声。", "lv": 8, "hp": 32, "def": 8, "res": 6, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["chief", 11, 5, 1, {"type": "beast_stone", "name": "潜伏魔将残部", "info": "顺着雾夜山坡绕近旱石哨地窖入口的高阶魔物头目。", "boss": true, "lv": 9, "hp": 48, "str": 15, "skl": 11, "spd": 9, "def": 13, "res": 7, "luk": 5, "move": 0, "items": ["steel_axe", "hand_axe", "white_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["lower_prowler_w", 5, 13, 1, {"type": "beast_prowler", "lv": 12, "items": ["iron_axe"]}],
			["lower_prowler_e", 14, 13, 1, {"type": "beast_prowler", "lv": 12, "items": ["iron_axe"]}],
			["west_slope_beast", 3, 10, 1, {"type": "beast_prowler", "name": "西坡伏魔", "lv": 12, "items": ["hatchet"], "ai_mode": Unit.AIMode.HOLD}],
			["east_slope_beast", 18, 10, 1, {"type": "beast_prowler", "name": "东坡伏魔", "lv": 12, "items": ["hatchet"], "ai_mode": Unit.AIMode.HOLD}],
			["west_wall_stone", 5, 7, 1, {"type": "beast_stone", "lv": 12, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["east_stable_stone", 15, 7, 1, {"type": "beast_stone", "lv": 12, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_shaman", 4, 6, 1, {"type": "shaman", "lv": 12, "items": ["flux", "torch_item"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["east_shaman", 17, 6, 1, {"type": "shaman", "lv": 12, "items": ["flux", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["outpost_w", 7, 5, 1, {"type": "beast_prowler", "lv": 13, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["outpost_e", 14, 5, 1, {"type": "beast_prowler", "lv": 13, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
		],
		"hard_override": {"chief": {"hp": 52, "str": 16, "skl": 12, "spd": 10, "def": 14, "res": 8}},
		"hard_extra": [
			["outpost_wyvern", 10, 4, 1, {"type": "wyvern", "lv": 12, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["east_hill_stone", 15, 12, 1, {"type": "beast_stone", "lv": 12, "items": ["steel_axe"], "ai_mode": Unit.AIMode.HOLD}],
		],
	},
	14: {
		"base": [
			["te", 13, 14, 0], ["yarui", 12, 13, 0], ["miko", 11, 15, 0], ["isar", 14, 15, 0],
			["vera", 10, 14, 0], ["reyn", 10, 15, 0], ["elaine", 12, 15, 0], ["adaella", 15, 14, 0], ["cade", 13, 15, 0],
			["chloe", 9, 15, 0, {"optional": true}], ["rohan", 9, 14, 0, {"optional": true}], ["bren", 12, 16, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["liting", 11, 16, 0, {"optional": true}], ["shuoen", 14, 16, 0, {"optional": true}],
			["cart_west", 11, 14, 2, {"scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "赈粮车·西", "info": "停在霜门东桥河滩的赈粮车，需清出桥头与西坡后过桥交粮。", "lv": 8, "hp": 34, "def": 10, "res": 5, "move": 6, "con": 20, "ai_mode": Unit.AIMode.HOLD}],
			["cart_east", 15, 15, 2, {"scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "赈粮车·东", "info": "停在霜门东桥河滩的另一辆赈粮车。", "lv": 8, "hp": 34, "def": 10, "res": 5, "move": 6, "con": 20, "ai_mode": Unit.AIMode.HOLD}],
			["chief", 15, 7, 1, {"type": "general", "name": "柯瑟", "info": "驻守霜门东桥并查封路口的封桥队长，据守要冲。", "boss": true, "lv": 9, "hp": 48, "str": 16, "skl": 12, "spd": 9, "def": 15, "res": 8, "luk": 6, "move": 0, "items": ["short_spear", "silver_lance", "blue_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["east_knight", 16, 8, 1, {"type": "knight", "lv": 13, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["east_archer", 17, 6, 1, {"type": "archer", "lv": 13, "items": ["longbow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_knight", 4, 7, 1, {"type": "knight", "lv": 13, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_fighter", 3, 8, 1, {"type": "fighter", "lv": 13, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_archer", 5, 6, 1, {"type": "archer", "lv": 13, "items": ["steel_bow"], "ai_mode": Unit.AIMode.HOLD}],
			["west_mage", 6, 7, 1, {"type": "mage", "lv": 13, "items": ["elfire", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["north_cav", 12, 4, 1, {"type": "cavalier", "lv": 13, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["north_shaman", 14, 4, 1, {"type": "shaman", "lv": 13, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["west_turnback_a", 4, 2, 1, {"type": "cavalier", "name": "西坡折返骑兵", "lv": 13, "items": ["steel_lance"], "wave": 3, "stop_when": "west_slope"}],
			["west_turnback_b", 5, 2, 1, {"type": "brigand", "name": "西坡折返兵", "lv": 13, "items": ["steel_axe"], "wave": 3, "stop_when": "west_slope"}],
		],
		"hard_override": {"chief": {"hp": 52, "str": 17, "skl": 13, "spd": 10, "def": 16, "res": 9}},
		"hard_extra": [
			["east_paladin", 14, 6, 1, {"type": "paladin", "lv": 6, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["river_pegasus", 9, 7, 1, {"type": "pegasus", "lv": 13, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["west_turnback_c", 6, 2, 1, {"type": "mage", "name": "西坡折返法师", "lv": 13, "items": ["thunder"], "wave": 3, "stop_when": "west_slope"}],
		],
	},
	15: {
		"base": [
			["te", 16, 13, 0], ["eve", 14, 13, 0], ["yarui", 14, 14, 0], ["miko", 15, 13, 0],
			["isar", 15, 14, 0], ["vera", 16, 14, 0], ["reyn", 13, 13, 0], ["elaine", 13, 14, 0], ["adaella", 17, 13, 0], ["cade", 17, 14, 0],
			["chloe", 15, 12, 0, {"optional": true}], ["rohan", 16, 12, 0, {"optional": true}], ["bren", 13, 15, 0, {"optional": true}],
			["lyra", 14, 15, 0, {"optional": true}], ["liting", 15, 15, 0, {"optional": true}], ["shuoen", 16, 15, 0, {"optional": true}],
			["retainer_1", 6, 13, 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "洛汀家眷", "info": "候在北院马厩等待偏门开闩撤往外街的家眷。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["retainer_2", 8, 13, 2, {"scene_path": "res://scene/character/units/npc/villager_f.tscn", "name": "洛汀家眷", "info": "候在北院马厩等待偏门开闩撤往外街的家眷。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["chief", 21, 10, 1, {"type": "hero", "name": "瑟兰护卫队长", "info": "把守洛汀北院正院门与封簿路口的瑟兰护卫队长。", "boss": true, "lv": 10, "hp": 50, "str": 16, "skl": 15, "spd": 13, "def": 12, "res": 8, "luk": 7, "move": 0, "items": ["silver_sword", "steel_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["vault_raider_a", 12, 3, 1, {"type": "mercenary", "lv": 14, "items": ["steel_sword"]}],
			["vault_raider_b", 13, 5, 1, {"type": "fighter", "lv": 14, "items": ["steel_axe", "hand_axe"]}],
			["vault_mage", 15, 4, 1, {"type": "mage", "lv": 14, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["vault_knight", 18, 4, 1, {"type": "knight", "lv": 14, "items": ["steel_lance", "chest_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["yard_myrm", 19, 14, 1, {"type": "myrmidon", "lv": 14, "items": ["killing_edge"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["gate_knight", 20, 9, 1, {"type": "knight", "lv": 14, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["gate_archer", 20, 12, 1, {"type": "archer", "lv": 14, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["hall_shaman", 14, 8, 1, {"type": "shaman", "lv": 14, "items": ["nosferatu"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["breach_a", 17, 1, 1, {"type": "cavalier", "name": "第二队搬运人", "lv": 14, "items": ["steel_lance"], "wave": 3}],
			["breach_b", 18, 1, 1, {"type": "mercenary", "name": "第二队搬运人", "lv": 14, "items": ["steel_sword"], "wave": 3}],
		],
		"hard_override": {"chief": {"hp": 54, "str": 17, "skl": 16, "spd": 14, "def": 13, "res": 9}},
		"hard_extra": [
			["east_priest", 21, 9, 1, {"type": "priest", "lv": 14, "items": ["physic"], "ai_mode": Unit.AIMode.HOLD}],
			["north_sniper", 17, 5, 1, {"type": "archer", "lv": 14, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["breach_c", 16, 2, 1, {"type": "fighter", "name": "第二队搬运人", "lv": 14, "items": ["steel_axe"], "wave": 3}],
		],
	},
	16: LATE.CHAPTERS[16],
	17: LATE.CHAPTERS[17],
	18: LATE.CHAPTERS[18],
	19: LATE.CHAPTERS[19],
	20: LATE.CHAPTERS[20],
	21: LATE.CHAPTERS[21],
	22: LATE.CHAPTERS[22],
	23: LATE.CHAPTERS[23],
	24: LATE.CHAPTERS[24],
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
