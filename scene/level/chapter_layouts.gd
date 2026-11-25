extends RefCounted

const TITLES := ["一寸之遥的呼吸", "向崖底纵越之人", "风缘花亭", "守门的勇者", "白石关开市", "灰苇渡", "换防之前"]
const LABELS := ["序章", "第一章", "第二章", "第三章", "第四章", "第五章", "第六章"]
const LAYOUTS := {
	2: [
		["te", 7, 9, 0], ["isar", 8, 9, 0], ["vera", 9, 11, 0], ["elaine", 10, 9, 0],
		["chloe", 4, 8, 2], ["reyn", 8, 12, 2, {"wounded": true}],
		["wounded_a", 7, 13, 2, {"name": "受伤车夫", "wounded": true, "move": 0}],
		["wounded_b", 10, 13, 2, {"name": "受伤旅客", "wounded": true, "move": 0}],
		["captain", 8, 4, 1, {"name": "袭击队长", "boss": true, "hp": 27, "str": 8, "def": 5}],
		["raider_a", 4, 4, 1], ["raider_b", 13, 3, 1], ["bow_a", 11, 3, 1, {"weapon": "iron_bow"}],
		["reinforce_a", 5, 2, 1, {"wave": 2}], ["reinforce_b", 12, 2, 1, {"wave": 3}],
		["reinforce_c", 13, 2, 1, {"wave": 4, "weapon": "iron_bow"}], ["reinforce_d", 4, 2, 1, {"wave": 4}],
	],
	3: [
		["te", 9, 13, 0], ["isar", 10, 13, 0], ["vera", 11, 13, 0], ["reyn", 8, 13, 0],
		["elaine", 12, 13, 0], ["chloe", 13, 13, 0, {"optional": true}],
		["oren", 5, 5, 2, {"wounded": true}],
		["mason_a", 4, 6, 2, {"name": "先到的瓦匠", "hp": 22, "def": 5}], ["mason_b", 5, 6, 2, {"name": "后到的瓦匠", "hp": 22, "def": 5}],
		["beast_a", 14, 8, 1, {"monster": true, "name": "山腹魔物", "move": 3}],
		["beast_b", 9, 6, 1, {"monster": true, "name": "灰白魔物", "move": 3}],
		["beast_c", 14, 4, 1, {"monster": true, "name": "灰白魔物"}],
		["beast_d", 10, 9, 1, {"monster": true, "name": "灰白魔物", "move": 3}],
		["beast_e", 13, 1, 1, {"monster": true, "name": "山腹魔物", "wave": 2}],
		["beast_f", 13, 2, 1, {"monster": true, "name": "山腹魔物", "wave": 4}],
	],
	4: [
		["te", 9, 13, 0], ["isar", 10, 13, 0], ["vera", 11, 13, 0], ["reyn", 8, 13, 0],
		["elaine", 12, 13, 0], ["chloe", 13, 13, 0, {"optional": true}],
		["rohan", 3, 7, 2],
		["chief", 16, 3, 1, {"name": "闸房头目", "boss": true, "hp": 30, "str": 10, "def": 7, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
		["raider_a", 16, 5, 1, {"weapon": "iron_lance"}], ["raider_b", 13, 5, 1, {"weapon": "iron_bow"}],
		["beast_a", 8, 6, 1, {"monster": true, "name": "街市魔物"}],
		["beast_b", 10, 5, 1, {"monster": true, "name": "街市魔物"}],
		["beast_c", 6, 7, 1, {"monster": true, "name": "街市魔物", "move": 3}],
		["beast_d", 9, 1, 1, {"monster": true, "name": "闯关魔物", "wave": 2}],
		["beast_e", 10, 1, 1, {"monster": true, "name": "闯关魔物", "wave": 4}],
	],
	5: [
		["te", 5, 10, 0], ["isar", 4, 11, 0], ["vera", 3, 11, 0], ["reyn", 5, 11, 0],
		["elaine", 4, 12, 0], ["chloe", 3, 12, 0, {"optional": true}], ["rohan", 3, 10, 0, {"optional": true}],
		["adaella", 6, 12, 0], ["torch", 7, 3, 1, {"name": "火把手", "move": 2, "hp": 18}],
		["chief", 11, 11, 1, {"name": "渡口头目", "boss": true, "hp": 30, "def": 7, "str": 9, "move": 0, "ai_mode": Unit.AIMode.HOLD}],
		["archer_a", 8, 8, 1, {"name": "堤上弓手", "weapon": "iron_bow", "move": 0}],
		["archer_b", 8, 5, 1, {"name": "堤上弓手", "weapon": "iron_bow"}],
		["raider_a", 7, 6, 1], ["raider_b", 8, 10, 1, {"weapon": "iron_lance"}],
	],
	6: [
		["te", 4, 7, 0], ["isar", 5, 7, 0], ["vera", 3, 7, 0], ["reyn", 6, 7, 0],
		["elaine", 3, 8, 0], ["chloe", 4, 8, 0, {"optional": true}], ["rohan", 5, 8, 0, {"optional": true}],
		["cade", 4, 6, 0], ["adaella", 19, 12, 0],
		["chief", 8, 2, 1, {"name": "夺铃领队", "boss": true, "hp": 34, "def": 8, "str": 11}],
		["raider_a", 6, 2, 1, {"weapon": "iron_lance"}], ["raider_b", 10, 3, 1, {"weapon": "iron_bow"}],
		["raider_c", 9, 8, 1], ["raider_d", 14, 10, 1], ["raider_e", 17, 13, 1], ["raider_f", 19, 9, 1, {"weapon": "iron_bow"}],
		["raider_g", 2, 2, 1, {"wave": 3}], ["raider_h", 10, 2, 1, {"wave": 4, "weapon": "iron_lance"}],
	],
}
