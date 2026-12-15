extends RefCounted

const LATE := preload("res://scene/level/chapter_layouts_late.gd")
const TITLES := ["一寸之遥的呼吸", "向崖底纵越之人", "风缘花亭", "守门的勇者", "白石关开市", "灰苇渡", "换防之前",
	"水册上的名字", "长堤回声", "无人应铃", "退回来的信", "谁签的字", "白桥两端",
	"迟到的军号", "交铃之日", "弓架下的印", "霜门初响", "再过长堤", "渡口不认印",
	"守枪人的席位", "雪线上的车辙", "出城的人", "内门失守", "王的证人", "换夜的人来了"]
const LABELS := ["序章", "第一章", "第二章", "第三章", "第四章", "第五章", "第六章", "第七章", "第八章", "第九章",
	"第十章", "第十一章", "第十二章", "第十三章", "第十四章", "第十五章", "第十六章", "第十七章", "第十八章",
	"第十九章", "第二十章", "第二十一章", "第二十二章", "第二十三章", "第二十四章"]

## 序章至终章的运行期阵容表。第 16–24 章的条目在 chapter_layouts_late.gd。
## 预摆单位使用 [unit_id, team, options]，位置编辑 level_*.tscn 中同 ID 的节点。
## 未预摆单位使用 [unit_id, cell_x, cell_y, team, options]，格坐标可以为负数。
## 例如 ["vera", 2] 表示薇拉以绿色友军身份在场景指定的格子出场。options 可以省略。
## team 的取值为 0 我方蓝军、1 敌方红军、2 绿色友军。
## base 是基础阵容。困难模式按 unit_id 合并 hard_override 的 options，并加入 hard_extra 的完整行。
## wave 指定增援回合，hidden_start 让单位开场隐藏。optional 用于依存档决定是否出场的单位。
## ROSTER 先读取场景位置，再按本表生成当前难度阵容。
const CHAPTERS := {
	0: {
		"base": [
			["te", 0],
			["isar", 0, {"wave": 2, "hidden_start": true}],
			["zaka", 1, {"node_name": "Zaka", "type": "brigand", "name": "扎卡", "info": "狂徒头目 · 扎卡", "boss": true, "lv": 3, "hp": 22, "str": 6, "skl": 5, "spd": 6, "def": 4, "res": 1, "items": ["hatchet", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["bandit_a", 1, {"node_name": "Bandit3", "type": "brigand", "lv": 1, "spd": 6, "items": ["iron_axe"], "hidden_start": true}],
			["bandit_b", 1, {"node_name": "Bandit2", "type": "mercenary", "name": "劫道匪徒", "lv": 1, "spd": 10, "items": ["iron_sword"], "hidden_start": true}],
		],
		"hard_override": {
			"zaka": {"hp": 25, "str": 7, "skl": 6, "spd": 7, "def": 5, "res": 2},
			"bandit_a": {"spd": 7},
			"bandit_b": {"spd": 10},
		},
		"hard_extra": [
			["bandit_c", 1, {"node_name": "BanditC", "type": "brigand", "name": "荒原山贼", "lv": 1, "spd": 7, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4, "hidden_start": true}],
		],
	},
	1: {
		"base": [
			["te", 0], ["isar", 0],
			["reyn", 2, {"wounded": true}],
			["vera", 2],
			["garr", 2, {"ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["soldier_b", 2, {"node_name": "SoldierB", "scene_path": "res://scene/character/units/enemy/soldier_m.tscn", "name": "商队护卫", "info": "商队雇来的年轻护卫兵，握紧长枪守在货车旁", "lv": 2, "hp": 17, "str": 4, "skl": 3, "spd": 3, "def": 5, "res": 1, "luk": 1, "items": ["iron_lance", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 3}],
			["soldier_c", 2, {"node_name": "SoldierC", "scene_path": "res://scene/character/units/enemy/soldier_m.tscn", "name": "商队护卫", "info": "守在东侧山道口挡住流寇的商队护卫", "lv": 2, "hp": 16, "str": 4, "skl": 3, "spd": 3, "def": 5, "res": 1, "luk": 1, "items": ["iron_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 3}],
			["soldier_d", 2, {"node_name": "SoldierD", "scene_path": "res://scene/character/units/enemy/soldier_m.tscn", "name": "商队护卫", "info": "顶在前锋阻挡流寇的商队护卫", "lv": 2, "hp": 16, "str": 4, "skl": 3, "spd": 3, "def": 4, "res": 1, "luk": 1, "items": ["iron_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 3}],
			["soldier_f", 2, {"node_name": "SoldierF", "scene_path": "res://scene/character/units/enemy/soldier_m.tscn", "name": "商队护卫", "info": "守在南侧官道前排挡住追兵的商队护卫", "lv": 2, "hp": 16, "str": 4, "skl": 3, "spd": 3, "def": 4, "res": 1, "luk": 1, "items": ["iron_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 3}],
			["convoy_a", 2, {"node_name": "ConvoyA", "scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "商队粮车", "info": "载满粮食的商队马车，挤在官道上无法掉头", "lv": 1, "hp": 28, "str": 0, "skl": 0, "spd": 3, "def": 7, "res": 4, "luk": 5, "con": 20, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["convoy_b", 2, {"node_name": "ConvoyB", "scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "商队粮车", "info": "载满粮食的商队马车，挤在官道上无法掉头", "lv": 1, "hp": 28, "str": 0, "skl": 0, "spd": 3, "def": 7, "res": 4, "luk": 5, "con": 20, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["convoy_c", 2, {"node_name": "ConvoyC", "scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "商队药车", "info": "车队商人随行的药材马车，挤在崖下路心", "lv": 1, "hp": 28, "str": 0, "skl": 0, "spd": 3, "def": 7, "res": 4, "luk": 5, "con": 20, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["boss", 1, {"node_name": "Boss", "type": "general", "name": "布雷特", "info": "断风寨主 · 布雷特", "boss": true, "lv": 5, "hp": 29, "str": 9, "skl": 7, "spd": 5, "def": 8, "res": 4, "luk": 3, "move": 0, "items": ["iron_axe", "hand_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["bandit1", 1, {"node_name": "Bandit1", "type": "brigand", "lv": 2, "spd": 6, "items": ["iron_axe"]}],
			["bandit2", 1, {"node_name": "Bandit2", "type": "brigand", "lv": 2, "spd": 6, "items": ["iron_axe"]}],
			["bandit3", 1, {"node_name": "Bandit3", "type": "brigand", "lv": 2, "spd": 6, "items": ["hand_axe"]}],
			["soldier_a", 1, {"type": "soldier", "lv": 2, "spd": 6, "items": ["iron_lance", "vulnerary"], "drop": true}],
			["soldier_e", 1, {"node_name": "SoldierE", "type": "soldier", "lv": 2, "spd": 6, "items": ["iron_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["archer_a", 1, {"type": "archer", "lv": 2, "spd": 6, "items": ["iron_bow"]}],
			["fighter_a", 1, {"type": "fighter", "lv": 3, "spd": 6, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mercenary_a", 1, {"type": "mercenary", "lv": 2, "spd": 10, "items": ["iron_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bandit_intro", 1, {"node_name": "BanditIntro", "type": "brigand", "name": "山贼", "info": "跟在布雷特手下抢先扑向药车的尖兵山贼", "lv": 2, "hp": 18, "str": 6, "skl": 4, "spd": 6, "def": 3, "items": ["iron_axe"]}],
		],
		"hard_override": {
			"boss": {"hp": 33, "str": 10, "skl": 8, "spd": 7, "def": 9, "res": 5},
			"bandit1": {"lv": 3, "hp": 22, "str": 7, "spd": 7, "def": 5},
			"bandit2": {"lv": 3, "hp": 22, "str": 7, "spd": 7, "def": 5},
			"bandit3": {"lv": 3, "hp": 21, "str": 7, "spd": 8, "def": 4},
			"soldier_a": {"lv": 3, "hp": 21, "str": 7, "spd": 7, "def": 6},
			"soldier_e": {"lv": 3, "hp": 21, "str": 7, "spd": 7, "def": 6},
			"archer_a": {"lv": 3, "hp": 20, "str": 6, "skl": 8, "spd": 7},
			"fighter_a": {"lv": 3, "hp": 24, "str": 8, "spd": 7, "def": 5, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5},
			"mercenary_a": {"lv": 2, "hp": 21, "str": 7, "skl": 9, "spd": 11, "def": 6},
			"bandit_intro": {"spd": 7},
		},
		"hard_extra": [
			["archer_b", 1, {"type": "archer", "lv": 3, "spd": 7, "items": ["iron_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["mage_a", 1, {"type": "mage", "lv": 3, "spd": 8, "items": ["fire", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["fighter_b", 1, {"node_name": "FighterB", "type": "fighter", "lv": 3, "hp": 25, "str": 9, "spd": 7, "def": 5, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_b", 14, 4, 1, {"type": "brigand", "name": "崖侧山贼", "lv": 2, "spd": 7, "items": ["iron_axe"], "wave": 2}],
			["wave_a", 14, 3, 1, {"type": "brigand", "name": "崖顶山贼", "lv": 3, "spd": 7, "items": ["hatchet"], "wave": 3}],
			["wave_c", 10, 15, 1, {"type": "mercenary", "name": "断风精兵", "lv": 2, "spd": 11, "items": ["iron_sword"], "wave": 3}],
		],
	},
	2: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["elaine", 0],
			["garr", 6, 9, 0, {"optional": true}],
			["chloe", 2], ["reyn", 2, {"wounded": true}],
			["wounded_a", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "受伤车夫", "wounded": true, "move": 0}],
			["wounded_b", 2, {"scene_path": "res://scene/character/units/npc/villager_f.tscn", "name": "受伤旅客", "wounded": true, "move": 0}],
			["captain", 1, {"type": "hero", "name": "袭击队长", "boss": true, "lv": 5, "hp": 28, "str": 9, "skl": 8, "spd": 7, "def": 6, "res": 3, "items": ["steel_sword", "hand_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["raider_a", 1, {"type": "fighter", "lv": 3, "items": ["iron_axe"]}],
			["raider_b", 1, {"type": "cavalier", "lv": 3, "items": ["iron_lance", "javelin"]}],
			["bow_a", 1, {"type": "archer", "lv": 3, "items": ["iron_bow"]}],
			["raider_c", 1, {"type": "soldier", "lv": 3, "items": ["iron_lance"]}],
			["reinforce_a", 5, 2, 1, {"type": "fighter", "lv": 3, "items": ["iron_axe"], "wave": 2}],
			["reinforce_b", 12, 2, 1, {"type": "myrmidon", "lv": 3, "items": ["iron_sword"], "wave": 3}],
			["reinforce_c", 13, 2, 1, {"type": "archer", "lv": 4, "items": ["steel_bow"], "wave": 4}],
			["reinforce_d", 4, 2, 1, {"type": "knight", "lv": 4, "items": ["iron_lance", "chest_key"], "drop": true, "wave": 4}],
		],
		"hard_override": {
			"captain": {"hp": 30, "str": 10, "skl": 9, "spd": 8, "def": 7, "res": 4},
		},
		"hard_extra": [
			["priest_a", 1, {"type": "priest", "lv": 3, "items": ["heal", "vulnerary"], "drop": true}],
			["reinforce_e", 12, 1, 1, {"type": "mage", "lv": 3, "items": ["fire"], "wave": 2}],
			["reinforce_f", 5, 1, 1, {"type": "cavalier", "lv": 4, "items": ["iron_sword"], "wave": 3}],
		],
	},
	3: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["reyn", 0],
			["elaine", 0], ["chloe", 21, 28, 0, {"optional": true}], ["garr", 18, 27, 0, {"optional": true}],
			["bren", 0], ["lyra", 0],
			["oren", 2, {"wounded": true}],
			["mason_a", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "先到的瓦匠", "hp": 22, "def": 5}],
			["mason_b", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "后到的瓦匠", "hp": 22, "def": 5}],
			["beast_a", 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 4, "items": ["iron_axe"]}],
			["beast_b", 1, {"type": "beast_prowler", "name": "灰白魔物", "lv": 4, "items": ["hatchet"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["shaman_a", 1, {"type": "shaman", "lv": 4, "items": ["flux", "pure_water"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_c", 1, {"type": "beast_stone", "name": "甲壳魔物", "lv": 5, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_d", 1, {"type": "beast_prowler", "name": "灰白魔物", "lv": 5, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_e", 1, {"type": "beast_stone", "name": "守闸魔物", "lv": 6, "items": ["steel_axe", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["beast_f", 21, 10, 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 5, "items": ["iron_axe"], "wave": 2}],
			["beast_g", 13, 1, 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 5, "items": ["hatchet"], "wave": 2}],
			["beast_i", 13, 2, 1, {"type": "beast_stone", "name": "山腹魔物", "lv": 6, "items": ["steel_axe"], "wave": 4}],
		],
		"hard_extra": [
			["shaman_b", 1, {"type": "shaman", "lv": 5, "items": ["flux"], "ai_mode": Unit.AIMode.HOLD}],
			["priest_a", 1, {"type": "priest", "lv": 4, "items": ["heal", "torch_item"], "drop": true}],
			["beast_h", 21, 11, 1, {"type": "brigand", "name": "暗道匪徒", "lv": 5, "items": ["iron_axe"], "wave": 3}],
			["beast_j", 21, 12, 1, {"type": "beast_prowler", "name": "山腹魔物", "lv": 5, "items": ["iron_axe"], "wave": 4}],
		],
	},
	4: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["reyn", 0],
			["elaine", 0], ["garr", 10, 19, 0, {"optional": true}], ["chloe", 11, 21, 0, {"optional": true}],
			["bren", 12, 21, 0, {"optional": true}], ["lyra", 13, 21, 0, {"optional": true}],
			["rohan", 2],
			["chief", 1, {"type": "general", "name": "闸房头目", "boss": true, "lv": 7, "hp": 32, "str": 10, "skl": 8, "spd": 5, "def": 9, "res": 4, "move": 0, "items": ["steel_lance", "javelin", "blue_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["raider_a", 1, {"type": "knight", "lv": 6, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["raider_b", 1, {"type": "archer", "lv": 6, "items": ["steel_bow"], "ai_mode": Unit.AIMode.HOLD}],
			["raider_c", 1, {"type": "brigand", "name": "东街匪徒", "lv": 5, "items": ["iron_axe"]}],
			["beast_a", 1, {"type": "beast_stone", "name": "街市魔物", "lv": 6, "items": ["steel_axe"]}],
			["beast_b", 1, {"type": "beast_prowler", "name": "街市魔物", "lv": 5, "items": ["iron_axe"]}],
			["beast_c", 1, {"type": "beast_prowler", "name": "街市魔物", "lv": 5, "items": ["hatchet"]}],
			["beast_f", 1, {"type": "beast_prowler", "name": "街市魔物", "lv": 5, "items": ["iron_axe"]}],
			["beast_d", 9, 1, 1, {"type": "beast_prowler", "name": "闯关魔物", "lv": 6, "items": ["iron_axe"], "wave": 2}],
			["beast_e", 10, 1, 1, {"type": "beast_stone", "name": "闯关魔物", "lv": 6, "items": ["steel_axe"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 34, "str": 11, "skl": 9, "spd": 6, "def": 10, "res": 5},
		},
		"hard_extra": [
			["raider_d", 1, {"type": "brigand", "name": "西巷匪徒", "lv": 5, "items": ["iron_axe", "vulnerary"], "drop": true}],
			["mage_a", 1, {"type": "mage", "lv": 6, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["priest_a", 1, {"type": "priest", "lv": 5, "items": ["mend", "vulnerary"], "drop": true}],
			["cav_a", 10, 2, 1, {"type": "cavalier", "lv": 6, "items": ["iron_lance"], "wave": 2}],
			["shaman_a", 9, 2, 1, {"type": "shaman", "lv": 6, "items": ["flux"], "wave": 4}],
		],
	},
	5: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["reyn", 0],
			["elaine", 0], ["garr", 4, 9, 0, {"optional": true}], ["chloe", 3, 12, 0, {"optional": true}], ["rohan", 3, 10, 0, {"optional": true}],
			["bren", 2, 10, 0, {"optional": true}], ["lyra", 2, 11, 0, {"optional": true}],
			["adaella", 0],
			["torch", 1, {"type": "thief", "name": "火把手", "lv": 6, "hp": 22, "str": 5, "spd": 11, "def": 4, "move": 2, "items": ["iron_sword", "red_gem"], "drop": true}],
			["chief", 1, {"type": "hero", "name": "渡口头目", "boss": true, "lv": 8, "hp": 33, "str": 10, "skl": 10, "spd": 9, "def": 7, "res": 5, "move": 0, "items": ["steel_sword", "hand_axe", "silver_sword"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["archer_a", 1, {"type": "archer", "name": "堤上弓手", "lv": 6, "items": ["steel_bow"], "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["archer_b", 1, {"type": "archer", "name": "堤上弓手", "lv": 6, "items": ["iron_bow"]}],
			["raider_a", 1, {"type": "cavalier", "lv": 6, "items": ["iron_lance", "horseslayer"]}],
			["raider_b", 1, {"type": "knight", "lv": 7, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["raider_c", 1, {"type": "wyvern", "lv": 6, "items": ["iron_lance", "javelin"]}],
			["raider_d", 1, {"type": "mercenary", "lv": 6, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
		],
		"hard_override": {
			"torch": {"hp": 24, "str": 6, "spd": 12, "def": 5, "move": 3},
			"chief": {"hp": 35, "str": 11, "skl": 11, "spd": 10, "def": 8, "res": 6},
		},
		"hard_extra": [
			["mage_a", 1, {"type": "mage", "lv": 6, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["priest_a", 1, {"type": "priest", "lv": 6, "items": ["mend"]}],
		],
	},
	6: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["reyn", 0],
			["elaine", 0], ["garr", 3, 6, 0, {"optional": true}], ["chloe", 4, 8, 0, {"optional": true}], ["rohan", 5, 8, 0, {"optional": true}],
			["bren", 2, 7, 0, {"optional": true}], ["lyra", 2, 8, 0, {"optional": true}],
			["cade", 0], ["adaella", 0],
			["chief", 1, {"type": "paladin", "name": "夺铃领队", "boss": true, "lv": 10, "hp": 36, "str": 10, "skl": 11, "spd": 10, "def": 9, "res": 6, "items": ["silver_sword", "spear", "silver_lance"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 6}],
			["raider_a", 1, {"type": "cavalier", "lv": 8, "items": ["steel_lance", "horseslayer"]}],
			["raider_b", 1, {"type": "archer", "lv": 7, "items": ["longbow"]}],
			["raider_c", 1, {"type": "mercenary", "lv": 7, "items": ["killing_edge"]}],
			["raider_d", 1, {"type": "knight", "lv": 8, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["raider_e", 1, {"type": "fighter", "lv": 7, "items": ["steel_axe", "hand_axe"]}],
			["raider_f", 1, {"type": "archer", "lv": 7, "items": ["steel_bow"]}],
			["raider_g", 2, 2, 1, {"type": "cavalier", "lv": 8, "items": ["steel_lance"], "wave": 3}],
			["raider_h", 10, 2, 1, {"type": "hero", "lv": 9, "items": ["steel_axe", "hand_axe"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 38, "str": 13, "skl": 12, "spd": 11, "def": 10, "res": 7},
		},
		"hard_extra": [
			["mage_a", 1, {"type": "mage", "lv": 7, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["priest_a", 1, {"type": "priest", "lv": 7, "items": ["mend"]}],
			["wave_2a", 2, 2, 1, {"type": "myrmidon", "lv": 8, "items": ["steel_sword"], "wave": 2}],
			["wave_2b", 4, 1, 1, {"type": "shaman", "lv": 8, "items": ["flux"], "wave": 2}],
			["wave_3b", 12, 4, 1, {"type": "wyvern", "lv": 8, "items": ["steel_lance"], "wave": 3}],
			["wave_4b", 18, 16, 1, {"type": "brigand", "lv": 8, "items": ["hand_axe"], "wave": 4}],
		],
	},
	7: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["reyn", 0],
			["elaine", 0], ["garr", 4, 13, 0, {"optional": true}], ["chloe", 7, 14, 0, {"optional": true}],
			["rohan", 4, 14, 0, {"optional": true}], ["bren", 7, 15, 0, {"optional": true}],
			["lyra", 4, 15, 0, {"optional": true}], ["adaella", 0], ["cade", 0],
			["liting", 2],
			["chief", 1, {"type": "knight", "name": "维铎", "info": "封住盐闸的军官，奉命截收水册。", "boss": true, "lv": 11, "hp": 38, "str": 12, "skl": 10, "spd": 7, "def": 12, "res": 6, "luk": 4, "move": 0, "items": ["steel_lance", "short_spear", "pure_water"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["watch_west", 1, {"type": "soldier", "name": "巡闸枪兵", "lv": 7, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_west", 1, {"type": "archer", "lv": 7, "items": ["iron_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["rider_west", 1, {"type": "cavalier", "lv": 8, "items": ["iron_sword", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_east", 1, {"type": "knight", "name": "守桥重甲", "lv": 8, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mage_east", 1, {"type": "mage", "lv": 8, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["archivist_guard", 1, {"type": "mercenary", "lv": 8, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["watch_east", 1, {"type": "fighter", "lv": 7, "items": ["iron_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_scout", 6, 2, 1, {"type": "soldier", "name": "北岸巡兵", "lv": 8, "items": ["javelin"], "wave": 3}],
			["wave_rider", 20, 1, 1, {"type": "wyvern", "name": "河道巡骑", "lv": 7, "items": ["iron_lance"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 41, "str": 13, "skl": 11, "spd": 8, "def": 13, "res": 7},
		},
		"hard_extra": [
			["shaman_west", 1, {"type": "shaman", "lv": 8, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_east", 1, {"type": "archer", "lv": 8, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["archive_mage", 1, {"type": "mage", "lv": 8, "items": ["elfire"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_bow", 7, 2, 1, {"type": "archer", "lv": 8, "items": ["steel_bow"], "wave": 3}],
		],
	},
	8: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["reyn", 0],
			["elaine", 0], ["garr", 10, 14, 0, {"optional": true}], ["chloe", 13, 15, 0, {"optional": true}],
			["rohan", 10, 16, 0, {"optional": true}], ["bren", 10, 15, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["adaella", 0], ["cade", 0],
			["liting", 14, 15, 0, {"optional": true}],
			["chief", 1, {"type": "general", "name": "灰侯", "info": "沿中央长堤逼近的魔将，腕上系着失窃的第一枚召魔铃。", "boss": true, "map_only": true, "lv": 4, "hp": 45, "str": 15, "skl": 10, "spd": 8, "def": 14, "res": 8, "luk": 5, "move": 0, "items": [], "ai_mode": Unit.AIMode.HOLD}],
			["beast_road", 1, {"type": "beast_stone", "name": "堤心魔物", "lv": 8, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["beast_west", 1, {"type": "beast_prowler", "name": "西闸魔物", "lv": 8, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["beast_east", 1, {"type": "beast_stone", "name": "东闸魔物", "lv": 8, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_west", 1, {"type": "archer", "lv": 8, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_east", 1, {"type": "archer", "lv": 8, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["shaman_levee", 1, {"type": "shaman", "lv": 9, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["sentry_north", 1, {"type": "soldier", "lv": 9, "items": ["short_spear"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_west", 2, 5, 1, {"type": "beast_prowler", "name": "西渠魔物", "lv": 8, "items": ["hatchet"], "wave": 3, "stop_when": "west"}],
			["wave_east", 23, 5, 1, {"type": "beast_prowler", "name": "东渠魔物", "lv": 8, "items": ["iron_axe"], "wave": 3, "stop_when": "east"}],
			["wave_west_late", 3, 5, 1, {"type": "beast_stone", "name": "西渠魔物", "lv": 9, "items": ["steel_axe"], "wave": 5, "stop_when": "west"}],
			["wave_east_late", 22, 5, 1, {"type": "beast_stone", "name": "东渠魔物", "lv": 9, "items": ["steel_axe"], "wave": 5, "stop_when": "east"}],
		],
		"hard_extra": [
			["mage_east", 1, {"type": "mage", "lv": 9, "items": ["thunder"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wyvern_levee", 1, {"type": "wyvern", "lv": 8, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_west_extra", 3, 6, 1, {"type": "beast_prowler", "name": "西渠魔物", "lv": 8, "items": ["iron_axe"], "wave": 4, "stop_when": "west"}],
			["wave_east_extra", 22, 6, 1, {"type": "beast_prowler", "name": "东渠魔物", "lv": 8, "items": ["hatchet"], "wave": 4, "stop_when": "east"}],
		],
	},
	9: {
		"base": [
			["te", 0], ["isar", 0], ["vera", 0], ["reyn", 0],
			["elaine", 0], ["garr", 10, 14, 0, {"optional": true}], ["chloe", 9, 16, 0, {"optional": true}],
			["rohan", 8, 15, 0, {"optional": true}], ["bren", 13, 15, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["adaella", 0], ["cade", 0],
			["liting", 8, 16, 0, {"optional": true}],
			["chief", 1, {"type": "shaman", "scene_path": "res://scene/character/units/enemy/druid_m.tscn", "name": "赫珀", "info": "奉王室出库令试响第三枚召魔铃，留在北厅等候回信。", "boss": true, "lv": 7, "hp": 45, "str": 0, "mag": 14, "skl": 13, "spd": 10, "def": 9, "res": 12, "luk": 6, "con": 8, "move": 0, "items": ["flux", "luna"], "ai_mode": Unit.AIMode.HOLD, "hidden_start": true}],
			["guardian_low", 1, {"type": "knight", "name": "下层护卫", "lv": 9, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guardian_high", 1, {"type": "beast_stone", "name": "回声台魔物", "lv": 10, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["archer_low", 1, {"type": "archer", "lv": 9, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_stair", 1, {"type": "mercenary", "lv": 10, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_east", 1, {"type": "fighter", "lv": 10, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mage_east", 1, {"type": "mage", "lv": 10, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["keeper_west", 1, {"type": "shaman", "lv": 10, "items": ["flux"], "ai_mode": Unit.AIMode.HOLD}],
			["keeper_east", 1, {"type": "soldier", "lv": 10, "items": ["short_spear"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_low", 2, 6, 1, {"type": "beast_prowler", "name": "回声台魔物", "lv": 9, "items": ["hatchet"], "wave": 4, "stop_when": "lower_seal"}],
			["wave_high", 20, 6, 1, {"type": "beast_prowler", "name": "回声台魔物", "lv": 9, "items": ["iron_axe"], "wave": 5, "stop_when": "upper_seal"}],
		],
		"hard_override": {
			"chief": {"hp": 50, "mag": 16, "skl": 14, "spd": 11, "def": 10, "res": 14},
		},
		"hard_extra": [
			["beast_stair", 1, {"type": "beast_prowler", "name": "回声台魔物", "lv": 10, "items": ["iron_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["guard_high", 1, {"type": "myrmidon", "lv": 10, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["priest_high", 1, {"type": "priest", "lv": 10, "items": ["mend"], "ai_mode": Unit.AIMode.HOLD}],
			["wave_low_extra", 3, 6, 1, {"type": "shaman", "lv": 10, "items": ["flux"], "wave": 4, "stop_when": "lower_seal"}],
		],
	},
	10: {
		"base": [
			["te", 0], ["miko", 0], ["isar", 0], ["vera", 0],
			["reyn", 0], ["elaine", 0], ["adaella", 0], ["cade", 0],
			["garr", 9, 16, 0, {"optional": true}], ["chloe", 8, 15, 0, {"optional": true}], ["rohan", 7, 15, 0, {"optional": true}],
			["bren", 12, 15, 0, {"optional": true}], ["lyra", 13, 15, 0, {"optional": true}],
			["liting", 11, 16, 0, {"optional": true}],
			["chief", 1, {"type": "hero", "name": "花亭袭队队长", "info": "奉命封锁菜市街口并扣押往来文书的剑士头目。", "boss": true, "lv": 7, "hp": 38, "str": 13, "skl": 12, "spd": 11, "def": 10, "res": 6, "luk": 6, "move": 0, "items": ["steel_sword", "hand_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["west_guard", 1, {"type": "fighter", "name": "西巷封路卒", "lv": 10, "items": ["steel_axe", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["east_guard", 1, {"type": "soldier", "name": "东棚截车兵", "lv": 10, "items": ["short_spear"], "ai_mode": Unit.AIMode.HOLD}],
			["sword_mid", 1, {"type": "myrmidon", "lv": 9, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["lance_west", 1, {"type": "soldier", "lv": 9, "items": ["iron_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["bow_east", 1, {"type": "archer", "lv": 9, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["mage_north", 1, {"type": "mage", "lv": 10, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["cav_east", 1, {"type": "cavalier", "lv": 10, "items": ["steel_lance", "chest_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["knight_north", 1, {"type": "knight", "lv": 10, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_west", 2, 4, 1, {"type": "thief", "name": "翻窗斥候", "lv": 10, "items": ["steel_sword", "door_key"], "drop": true, "wave": 3}],
			["wave_east", 19, 4, 1, {"type": "cavalier", "name": "北门追骑", "lv": 10, "items": ["steel_sword"], "wave": 4}],
		],
		"hard_override": {
			"chief": {"hp": 42, "str": 14, "skl": 13, "spd": 12, "def": 11, "res": 7},
		},
		"hard_extra": [
			["priest_guard", 1, {"type": "priest", "lv": 10, "items": ["mend"], "ai_mode": Unit.AIMode.HOLD}],
			["axe_east", 1, {"type": "fighter", "lv": 10, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["wave_hard", 1, 12, 1, {"type": "mercenary", "lv": 10, "items": ["steel_sword"], "wave": 3}],
		],
	},
	11: {
		"base": [
			["te", 0], ["miko", 0], ["cade", 0], ["isar", 0],
			["vera", 0], ["reyn", 0], ["elaine", 0], ["adaella", 0],
			["garr", 10, 15, 0, {"optional": true}], ["chloe", 10, 17, 0, {"optional": true}], ["rohan", 10, 16, 0, {"optional": true}],
			["bren", 14, 16, 0, {"optional": true}], ["lyra", 15, 16, 0, {"optional": true}],
			["liting", 11, 18, 0, {"optional": true}],
			["quartermaster", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/quartermaster.tres", "name": "军需官", "info": "当年替冷杉堡粮车盖印的军需官，随身收着对账存根。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["carter", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/story_carter.tres", "name": "车夫", "info": "经手冷杉堡粮车出入库签收的老车夫。", "lv": 6, "hp": 26, "def": 6, "res": 3, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["sergeant", 2, {"scene_path": "res://scene/character/units/enemy/knight_m.tscn", "name": "旧班军士", "info": "认得凯德所携盾牌的堡门旧班军士，守在换班哨口内侧。", "lv": 10, "hp": 34, "str": 12, "skl": 9, "spd": 6, "def": 14, "res": 4, "move": 0, "items": ["iron_lance"], "ai_mode": Unit.AIMode.HOLD}],
			["chief", 1, {"type": "general", "name": "押解队长", "info": "看守冷杉堡外院并封锁坡口归路的重甲队长。", "boss": true, "lv": 6, "hp": 44, "str": 15, "skl": 11, "spd": 8, "def": 15, "res": 7, "luk": 5, "move": 0, "items": ["short_spear", "steel_axe", "blue_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["old_guard_a", 1, {"type": "soldier", "name": "旧班哨兵", "lv": 10, "items": ["steel_lance"], "ai_mode": Unit.AIMode.HOLD}],
			["old_guard_b", 1, {"type": "archer", "name": "旧班哨兵", "lv": 10, "items": ["steel_bow"], "ai_mode": Unit.AIMode.HOLD}],
			["ward_knight", 1, {"type": "knight", "lv": 10, "items": ["steel_lance", "chest_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["vault_guard", 1, {"type": "fighter", "lv": 11, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["shed_mercenary", 1, {"type": "mercenary", "lv": 11, "items": ["steel_sword", "door_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["hall_mage", 1, {"type": "mage", "lv": 11, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["hall_cav", 1, {"type": "cavalier", "lv": 11, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_gate_archer", 1, {"type": "archer", "lv": 10, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["grain_pursuer_a", 5, 2, 1, {"type": "cavalier", "name": "旧仓追兵", "lv": 11, "items": ["steel_lance"], "event_wave": "grain_pursuers", "wave": 99, "hidden_start": true}],
			["grain_pursuer_b", 6, 1, 1, {"type": "fighter", "name": "旧仓追兵", "lv": 11, "items": ["steel_axe"], "event_wave": "grain_pursuers", "wave": 99, "hidden_start": true}],
			["shift_wave_a", 9, 18, 1, {"type": "myrmidon", "name": "换班追兵", "lv": 11, "items": ["steel_sword"], "wave": 3}],
			["shift_wave_b", 12, 18, 1, {"type": "shaman", "name": "换班追兵", "lv": 11, "items": ["flux"], "wave": 3}],
		],
		"hard_override": {
			"chief": {"hp": 48, "str": 16, "skl": 12, "spd": 9, "def": 16, "res": 8},
		},
		"hard_extra": [
			["hall_knight", 1, {"type": "knight", "lv": 11, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["court_wyvern", 1, {"type": "wyvern", "lv": 11, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["shift_wave_c", 10, 19, 1, {"type": "archer", "lv": 11, "items": ["steel_bow"], "wave": 3}],
		],
	},
	12: {
		"base": [
			["te", 0], ["miko", 0], ["isar", 0], ["vera", 0],
			["reyn", 0], ["elaine", 0], ["adaella", 0], ["cade", 0],
			["garr", 12, 18, 0, {"optional": true}], ["chloe", 10, 17, 0, {"optional": true}], ["rohan", 14, 17, 0, {"optional": true}],
			["bren", 15, 16, 0, {"optional": true}], ["lyra", 11, 18, 0, {"optional": true}],
			["liting", 13, 18, 0, {"optional": true}],
			["quartermaster", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/quartermaster.tres", "name": "军需官", "info": "随队押送白桥巡站原本的军需官。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["carter", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/story_carter.tres", "name": "车夫", "info": "熟悉白桥桥面木楔与载重路线的车夫。", "lv": 6, "hp": 26, "def": 6, "res": 3, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["ledger_cart", 2, {"scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "账车", "info": "装载两国巡簿原件的铁箍木车，只走宽阔桥面。", "lv": 8, "hp": 34, "def": 10, "res": 5, "move": 4, "con": 20, "ai_mode": Unit.AIMode.HOLD}],
			["shuoen", 2, {"ai_mode": Unit.AIMode.HOLD}],
			["chief", 1, {"type": "paladin", "name": "岸道队长", "info": "率队封锁白桥南端并查扣巡站重车的骑兵统领。", "boss": true, "lv": 8, "hp": 46, "str": 15, "skl": 12, "spd": 11, "def": 12, "res": 8, "luk": 7, "move": 0, "items": ["short_spear", "silver_sword", "white_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["bridge_guard", 1, {"type": "knight", "name": "桥头重甲", "lv": 12, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["shoal_guard", 1, {"type": "fighter", "name": "石滩伏兵", "lv": 11, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["shoal_mage", 1, {"type": "mage", "lv": 11, "items": ["thunder", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["deck_mercenary", 1, {"type": "mercenary", "lv": 12, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["deck_archer", 1, {"type": "archer", "lv": 12, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["north_wyvern", 1, {"type": "wyvern", "lv": 11, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["south_cav", 1, {"type": "cavalier", "lv": 12, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["north_shaman", 1, {"type": "shaman", "lv": 12, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["pursuer_south", 23, 17, 1, {"type": "cavalier", "name": "南岸追兵", "lv": 12, "items": ["steel_sword"], "wave": 2}],
			["pursuer_north", 17, 2, 1, {"type": "pegasus", "name": "北坡追兵", "lv": 12, "items": ["short_spear"], "wave": 2}],
		],
		"hard_override": {
			"chief": {"hp": 50, "str": 16, "skl": 13, "spd": 12, "def": 13, "res": 9},
		},
		"hard_extra": [
			["north_paladin", 1, {"type": "paladin", "lv": 6, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["bridge_priest", 1, {"type": "priest", "lv": 12, "items": ["physic"], "ai_mode": Unit.AIMode.HOLD}],
			["pursuer_hard", 2, 15, 1, {"type": "myrmidon", "name": "西岸追兵", "lv": 12, "items": ["killing_edge"], "wave": 2}],
		],
	},
	13: {
		"base": [
			["te", 0], ["miko", 0], ["isar", 0], ["vera", 0],
			["reyn", 0], ["elaine", 0], ["adaella", 0], ["cade", 0],
			["garr", 9, 16, 0, {"optional": true}], ["chloe", 8, 18, 0, {"optional": true}], ["rohan", 12, 18, 0, {"optional": true}], ["bren", 7, 17, 0, {"optional": true}],
			["lyra", 13, 17, 0, {"optional": true}], ["liting", 7, 18, 0, {"optional": true}], ["shuoen", 13, 18, 0, {"optional": true}],
			["modan", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "class_data": "res://data/class_data/modan.tres", "name": "莫丹", "info": "守在旱石哨地窖梯口前的老旗手，等两侧火盆点亮后吹响号声。", "lv": 8, "hp": 32, "def": 8, "res": 6, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
			["chief", 1, {"type": "beast_stone", "name": "潜伏魔将残部", "info": "顺着雾夜山坡绕近旱石哨地窖入口的高阶魔物头目。", "boss": true, "lv": 9, "hp": 48, "str": 15, "skl": 11, "spd": 9, "def": 13, "res": 7, "luk": 5, "move": 0, "items": ["steel_axe", "hand_axe", "white_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["lower_prowler_w", 1, {"type": "beast_prowler", "lv": 12, "items": ["iron_axe"]}],
			["lower_prowler_e", 1, {"type": "beast_prowler", "lv": 12, "items": ["iron_axe"]}],
			["west_slope_beast", 1, {"type": "beast_prowler", "name": "西坡伏魔", "lv": 12, "items": ["hatchet"], "ai_mode": Unit.AIMode.HOLD}],
			["east_slope_beast", 1, {"type": "beast_prowler", "name": "东坡伏魔", "lv": 12, "items": ["hatchet"], "ai_mode": Unit.AIMode.HOLD}],
			["west_wall_stone", 1, {"type": "beast_stone", "lv": 12, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["east_stable_stone", 1, {"type": "beast_stone", "lv": 12, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_shaman", 1, {"type": "shaman", "lv": 12, "items": ["flux", "torch_item"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["east_shaman", 1, {"type": "shaman", "lv": 12, "items": ["flux", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["outpost_w", 1, {"type": "beast_prowler", "lv": 13, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["outpost_e", 1, {"type": "beast_prowler", "lv": 13, "items": ["steel_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
		],
		"hard_override": {"chief": {"hp": 52, "str": 16, "skl": 12, "spd": 10, "def": 14, "res": 8}},
		"hard_extra": [
			["outpost_wyvern", 1, {"type": "wyvern", "lv": 12, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["east_hill_stone", 1, {"type": "beast_stone", "lv": 12, "items": ["steel_axe"], "ai_mode": Unit.AIMode.HOLD}],
		],
	},
	14: {
		"base": [
			["te", 0], ["yarui", 0], ["miko", 0], ["isar", 0],
			["vera", 0], ["reyn", 0], ["elaine", 0], ["adaella", 0], ["cade", 0],
			["garr", 12, 14, 0, {"optional": true}], ["chloe", 9, 15, 0, {"optional": true}], ["rohan", 9, 14, 0, {"optional": true}], ["bren", 12, 16, 0, {"optional": true}],
			["lyra", 13, 16, 0, {"optional": true}], ["liting", 11, 16, 0, {"optional": true}], ["shuoen", 14, 16, 0, {"optional": true}],
			["cart_west", 2, {"scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "赈粮车·西", "info": "停在霜门东桥河滩的赈粮车，需清出桥头与西坡后过桥交粮。", "lv": 8, "hp": 34, "def": 10, "res": 5, "move": 6, "con": 20, "ai_mode": Unit.AIMode.HOLD}],
			["cart_east", 2, {"scene_path": "res://scene/character/units/enemy/transporter.tscn", "name": "赈粮车·东", "info": "停在霜门东桥河滩的另一辆赈粮车。", "lv": 8, "hp": 34, "def": 10, "res": 5, "move": 6, "con": 20, "ai_mode": Unit.AIMode.HOLD}],
			["chief", 1, {"type": "general", "name": "柯瑟", "info": "驻守霜门东桥并查封路口的封桥队长，据守要冲。", "boss": true, "lv": 9, "hp": 48, "str": 16, "skl": 12, "spd": 9, "def": 15, "res": 8, "luk": 6, "move": 0, "items": ["short_spear", "silver_lance", "blue_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["east_knight", 1, {"type": "knight", "lv": 13, "items": ["steel_lance", "javelin"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["east_archer", 1, {"type": "archer", "lv": 13, "items": ["longbow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_knight", 1, {"type": "knight", "lv": 13, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_fighter", 1, {"type": "fighter", "lv": 13, "items": ["steel_axe", "hand_axe"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["west_archer", 1, {"type": "archer", "lv": 13, "items": ["steel_bow"], "ai_mode": Unit.AIMode.HOLD}],
			["west_mage", 1, {"type": "mage", "lv": 13, "items": ["elfire", "vulnerary"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["north_cav", 1, {"type": "cavalier", "lv": 13, "items": ["steel_sword"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["north_shaman", 1, {"type": "shaman", "lv": 13, "items": ["flux"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["west_turnback_a", 4, 2, 1, {"type": "cavalier", "name": "西坡折返骑兵", "lv": 13, "items": ["steel_lance"], "wave": 3, "stop_when": "west_slope"}],
			["west_turnback_b", 5, 2, 1, {"type": "brigand", "name": "西坡折返兵", "lv": 13, "items": ["steel_axe"], "wave": 3, "stop_when": "west_slope"}],
		],
		"hard_override": {"chief": {"hp": 52, "str": 17, "skl": 13, "spd": 10, "def": 16, "res": 9}},
		"hard_extra": [
			["east_paladin", 1, {"type": "paladin", "lv": 6, "items": ["steel_lance"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["river_pegasus", 1, {"type": "pegasus", "lv": 13, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["west_turnback_c", 6, 2, 1, {"type": "mage", "name": "西坡折返法师", "lv": 13, "items": ["thunder"], "wave": 3, "stop_when": "west_slope"}],
		],
	},
	15: {
		"base": [
			["te", 0], ["eve", 0], ["yarui", 0], ["miko", 0],
			["isar", 0], ["vera", 0], ["reyn", 0], ["elaine", 0], ["adaella", 0], ["cade", 0],
			["garr", 17, 12, 0, {"optional": true}], ["chloe", 15, 12, 0, {"optional": true}], ["rohan", 16, 12, 0, {"optional": true}], ["bren", 13, 15, 0, {"optional": true}],
			["lyra", 14, 15, 0, {"optional": true}], ["liting", 15, 15, 0, {"optional": true}], ["shuoen", 16, 15, 0, {"optional": true}],
			["retainer_1", 2, {"scene_path": "res://scene/character/units/npc/villager.tscn", "name": "洛汀家眷", "info": "候在北院马厩等待偏门开闩撤往外街的家眷。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["retainer_2", 2, {"scene_path": "res://scene/character/units/npc/villager_f.tscn", "name": "洛汀家眷", "info": "候在北院马厩等待偏门开闩撤往外街的家眷。", "lv": 6, "hp": 26, "def": 6, "res": 4, "move": 5, "ai_mode": Unit.AIMode.HOLD}],
			["chief", 1, {"type": "hero", "name": "瑟兰护卫队长", "info": "把守洛汀北院正院门与封簿路口的瑟兰护卫队长。", "boss": true, "lv": 10, "hp": 50, "str": 16, "skl": 15, "spd": 13, "def": 12, "res": 8, "luk": 7, "move": 0, "items": ["silver_sword", "steel_axe", "red_gem"], "drop": true, "ai_mode": Unit.AIMode.HOLD}],
			["vault_raider_a", 1, {"type": "mercenary", "lv": 14, "items": ["steel_sword"]}],
			["vault_raider_b", 1, {"type": "fighter", "lv": 14, "items": ["steel_axe", "hand_axe"]}],
			["vault_mage", 1, {"type": "mage", "lv": 14, "items": ["elfire"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["vault_knight", 1, {"type": "knight", "lv": 14, "items": ["steel_lance", "chest_key"], "drop": true, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["yard_myrm", 1, {"type": "myrmidon", "lv": 14, "items": ["killing_edge"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["gate_knight", 1, {"type": "knight", "lv": 14, "items": ["short_spear"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 4}],
			["gate_archer", 1, {"type": "archer", "lv": 14, "items": ["longbow"], "ai_mode": Unit.AIMode.HOLD}],
			["hall_shaman", 1, {"type": "shaman", "lv": 14, "items": ["nosferatu"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
			["breach_a", 17, 1, 1, {"type": "cavalier", "name": "第二队搬运人", "lv": 14, "items": ["steel_lance"], "wave": 3}],
			["breach_b", 18, 1, 1, {"type": "mercenary", "name": "第二队搬运人", "lv": 14, "items": ["steel_sword"], "wave": 3}],
		],
		"hard_override": {"chief": {"hp": 54, "str": 17, "skl": 16, "spd": 14, "def": 13, "res": 9}},
		"hard_extra": [
			["east_priest", 1, {"type": "priest", "lv": 14, "items": ["physic"], "ai_mode": Unit.AIMode.HOLD}],
			["north_sniper", 1, {"type": "archer", "lv": 14, "items": ["steel_bow"], "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 5}],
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

## 战前准备上限按章调整。可选 deploy_cells 使用 Vector2i，省略时沿用蓝军首发格。
const PREP_CONFIG := {
	6: {"max_deploy": 10, "forced": ["cade"]}, 7: {"max_deploy": 10}, 8: {"max_deploy": 10}, 9: {"max_deploy": 10},
	10: {"max_deploy": 11}, 11: {"max_deploy": 11}, 12: {"max_deploy": 11}, 13: {"max_deploy": 11},
	14: {"max_deploy": 12, "forced": ["yarui"]}, 15: {"max_deploy": 12, "forced": ["eve"]},
	16: {"max_deploy": 12}, 17: {"max_deploy": 12}, 18: {"max_deploy": 12},
	19: {"max_deploy": 12}, 20: {"max_deploy": 12}, 21: {"max_deploy": 12},
	22: {"max_deploy": 12}, 23: {"max_deploy": 12}, 24: {"max_deploy": 12},
}

static func get_prep_config(chapter: int) -> Dictionary:
	if chapter < 2:
		return {"enabled": false, "max_deploy": 0, "forced": []}
	var config: Dictionary = PREP_CONFIG.get(chapter, {}).duplicate(true)
	config.merge({"enabled": true, "max_deploy": -1})
	config["forced"] = ["te"] + config.get("forced", [])
	return config

static func get_layout(chapter: int, hard: bool = false) -> Array:
	var spec: Dictionary = CHAPTERS.get(chapter, {})
	if spec.is_empty():
		return []
	var result: Array = []
	var overrides: Dictionary = spec.get("hard_override", {}) if hard else {}
	var base: Array = spec.get("base", [])
	var entries := base.duplicate()
	if hard:
		entries.append_array(spec.get("hard_extra", []))
	for index in entries.size():
		var entry: Array = entries[index]
		var id: String = entry[0]
		var team_index := 1 if entry.size() < 4 else 3
		var options: Dictionary = entry[team_index + 1].duplicate(true) if entry.size() > team_index + 1 else {}
		if index < base.size():
			options.merge(overrides.get(id, {}), true)
		# 保留事件脚本使用的五列格式。null 表示坐标由关卡场景提供。
		var x: Variant = entry[1] if team_index == 3 else null
		var y: Variant = entry[2] if team_index == 3 else null
		result.append([id, x, y, entry[team_index], options])
	return result
