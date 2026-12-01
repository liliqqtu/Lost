extends Level

const DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")
const RULES := preload("res://scene/level/chapter_rules.gd")
const MARKER := preload("res://scene/level/story_map_marker.gd")
const FINALE := preload("res://scene/level/finale_objectives.gd")
const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const DIKE := preload("res://scene/level/long_dike.gd")

@export_range(2, 9, 1) var chapter := 2
@onready var story := DIALOGUE.new(chapter)
var rules: RefCounted

func _on_level_ready() -> void:
	var markers := {
		2: [[Vector2i(8, 11), "ward", "defended"]],
		3: [[Vector2i(5, 7), "annex", "met_oren"], [Vector2i(4, 9), "ladder", "ladder"],
			[Vector2i(13, 3), "gate", "gate"]],
		4: [[Vector2i(16, 3), "gate", "gate"], [Vector2i(13, 7), "door", "side_door"]],
		5: [[Vector2i(6, 5), "oar", "oar"], [Vector2i(11, 11), "pier", "pier"], [Vector2i(11, 12), "boat", "burnt"]],
		6: [[Vector2i(19, 14), "exit", "escaped_te"], [Vector2i(20, 14), "exit", "escaped_te"]],
	}
	var entries: Array = markers.get(chapter, [])
	for action in FINALE.ACTIONS.get(chapter, []):
		entries.append([action.cell, action.flag, action.flag])
	if chapter == 8:
		for cell in DIKE.BOARD_CELLS:
			entries.append([cell, "exit", "escaped_te"])
	if chapter == 9:
		entries.append([FINALE.BELL_PICKUP_CELL, "bell", "bell_claimed"])
	for entry in entries:
		var marker := MARKER.new()
		marker.rules = rules
		marker.marker = entry[1]
		marker.flag = entry[2]
		marker.position = Vector2(entry[0]) * Global.TILE_SIZE
		marker.z_index = 1 if entry[1] == "boat" else 2
		tile_map.add_child(marker)
	if chapter == 3:
		battle_manager.fog.configure(true, 4 if SaveManager.is_hard_difficulty() else 5, 4)

func _setup_units() -> void:
	rules = RULES.new(self, chapter)
	battle_manager.chapter_rules = rules
	ROSTER.build(self, LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()))
	var te: Unit = rules.unit("te")
	if te != null:
		cursor_node.set_cell(te.cell)

func get_tile_objects() -> Dictionary:
	if chapter != 4:
		return {}
	return {
		Vector2i(4, 10): {"replacement": "fe8_village_04_30", "enemy_target": true},
		Vector2i(22, 10): {"replacement": "fe8_village_04_30", "enemy_target": true},
		Vector2i(4, 16): {"replacement": "fe8_village_04_30", "enemy_target": true},
		Vector2i(21, 16): {"replacement": "fe8_village_04_30", "enemy_target": true},
		Vector2i(6, 13): {"replacement": "fe8_village_04_30"},
		Vector2i(12, 13): {"replacement": "fe8_village_04_30"},
		Vector2i(20, 13): {
			"shop_type": ShopPanel.ShopType.ARMORY,
			"stock": ["iron_sword", "iron_lance", "iron_axe", "iron_bow", "steel_sword", "steel_lance", "steel_axe", "javelin", "hand_axe"],
		},
		Vector2i(10, 17): {
			"shop_type": ShopPanel.ShopType.VENDOR,
			"stock": ["vulnerary", "antitoxin", "pure_water", "torch_item", "fire", "lightning", "flux", "heal", "mend", "chest_key", "door_key"],
		},
	}

func get_village_reward(cell: Vector2i) -> Item:
	if chapter == 4:
		var rewards := {
			Vector2i(4, 10): "res://data/items/fe8/steel_sword.tres",
			Vector2i(22, 10): "res://data/items/fe8/red_gem.tres",
			Vector2i(4, 16): "res://data/items/fe8/hand_axe.tres",
			Vector2i(21, 16): "res://data/items/fe8/mend.tres",
			Vector2i(6, 13): "res://data/items/fe8/door_key.tres",
			Vector2i(12, 13): "res://data/items/fe8/pure_water.tres",
		}
		var path: String = rewards.get(cell, "")
		if not path.is_empty() and ResourceLoader.exists(path):
			return load(path) as Item
	return super.get_village_reward(cell)

func chapter_objectives() -> Array[String]:
	match chapter:
		2:
			return ["守住病房。忒、雷恩和两名伤者必须存活。撑到第六回合全部行动结束。", "艾莲可与克洛伊交谈。薇拉可在病房门边接应艾莲。"]
		3:
			return ["到偏殿门（5,7）接应，沿西廊到断阶旁（4,9）搭梯。瓦匠会在每轮结束走向西南撤离点。", "瓦匠安全后到（5,6）接替奥伦。然后在（13,3）落闸，并清除殿内余敌。忒和接应对象必须存活。"]
		4:
			return ["击退闸房头目，在（16,3）落下北门铁闸。", "忒可与修车铺的罗安交谈。罗安入队后可从（13,7）打开东侧检修门。"]
		5:
			return ["火把手到达（10,11）即会点燃渡船。击退火把手和渡口头目，再在（11,11）夺取栈桥。", "阿黛拉可以越过河流。（6,5）的栈房有船桨，可选调查。"]
		6:
			return ["护送带铃的凯德先到东南坡口（19,14）或（20,14）撤离。其余队员随后撤出，忒最后离开。", "凯德撤出前必须存活。撤离前请放下正携带的同伴。"]
	return Array(FINALE.OBJECTIVES.get(chapter, []), TYPE_STRING, "", null)

func _prepare_chapter_start() -> void:
	for actor in battle_manager.units:
		actor.talk = ""
	if chapter == 2:
		var reyn: Unit = rules.unit("reyn")
		if reyn != null:
			# 保留第一章成长和背包，此章作为伤员原地等待。
			reyn.team = 2
			reyn.hp = maxi(1, reyn.max_hp / 2)
			reyn.update_hp_bar()
	elif chapter == 3:
		var reyn: Unit = rules.unit("reyn")
		if reyn != null:
			reyn.team = 0
	elif chapter == 4:
		story_flags.erase("chloe_following")
	_set_talk("chloe", "艾莲", 2)
	_set_talk("rohan", "忒", 4)
	_set_talk("cade", "忒", 6)
	_set_talk("liting", "忒", 7)

func _set_talk(id: String, partner: String, target_chapter: int) -> void:
	if chapter != target_chapter:
		return
	var actor: Unit = rules.unit(id)
	if actor != null:
		actor.talk = partner

func _setup_map_events() -> void:
	# 每章固定顺序，存档可按索引恢复已经播放的回合事件。
	var events: Array[MapEvent] = []
	for turn in range(1, 7):
		var event := MapEvent.new()
		event.trigger_turn = turn
		events.append(event)
	battle_manager.set_map_events(events, _run_chapter_turn)

func _run_chapter_turn(event: MapEvent) -> void:
	var turn := event.trigger_turn
	if turn == 1 and chapter == 6:
		battle_manager.cutscene_focus = rules.unit("adaella")
		await play_sections(["侧门回报"])
		battle_manager.cutscene_focus = null
	if chapter == 8:
		await rules.on_player_turn(turn)
	if rules.progress.get("gate", false) and chapter in [3, 4]:
		return
	for entry in LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()):
		if entry.size() < 5 or int(entry[4].get("wave", 0)) != turn:
			continue
		if rules.progress.get(entry[4].get("stop_when", ""), false):
			continue
		var actor := ROSTER.find_unit_node(units_node, entry)
		if actor == null or actor.visible:
			continue
		if not Pathfinder.can_stop_at(actor, actor.cell, battle_manager.units):
			continue
		actor.show()
		battle_manager.add_unit(actor)
		battle_manager.cutscene_focus = actor
		await get_tree().create_timer(0.18).timeout
	battle_manager.cutscene_focus = null

func play_sections(keys: Array, omit: Array = [], substitutions: Dictionary = {}, audio: Dictionary = {}) -> void:
	var data := story.collect(keys, omit, substitutions)
	if not audio.is_empty():
		data["audio"] = audio
	await play_chapter_dialogue(data)

func get_opening_dialogue() -> Dictionary:
	match chapter:
		2:
			return story.collect(["借一张床", "偏厅的警钟"])
		3:
			var keys := ["殿前的白影"]
			if _chloe_follows():
				keys.append("跟来的人")
			return story.collect(keys, ["雷恩"] if rules.unit("reyn") == null else [])
		4:
			var branch := "克洛伊随队" if rules.unit("chloe") != null else "克洛伊未随队"
			return story.collect(["第一辆盐车", "街心的铃", "清出南街", "清出南街/" + branch, "清出南街/共同对白"])
		5:
			var branch := "罗安仍随队" if rules.unit("rohan") != null else "罗安未随队"
			return story.collect(["白石关派遣", "沿坡分路/" + branch, "沿坡分路/空中追踪及会合", "船工从窗里逃出", "船工从窗里逃出/进入地图"],
				[] if rules.unit("rohan") != null else ["罗安"])
		6:
			return story.collect(["军牌与调令", "核对箱子", "交接提前"])
		7:
			return story.collect(["西岸交班"])
		8:
			var branch := "伊萨尔在场" if rules.unit("isar") != null else "伊萨尔不在场"
			return story.collect(["堤上来人", "堤上来人/" + branch, "堤上来人/共同演出"])
		9:
			return story.collect(["回声台试铃", "把第二枚留在坡下"])
	return {}

func _chloe_follows() -> bool:
	return rules.unit("chloe") != null or story_flags.get("chloe_following", false)

func _prepare_chapter_clear() -> void:
	if chapter in [2, 4]:
		# 守备赶来接手，结算时移出还在场上的接应队与魔物。
		for actor in battle_manager.units.duplicate():
			if actor.team == 1:
				actor.hide()
				battle_manager.units.erase(actor)
	match chapter:
		2:
			var chloe: Unit = rules.unit("chloe")
			story_flags["chloe_following"] = chloe != null and chloe.team == 2
			var reyn: Unit = rules.unit("reyn")
			if reyn != null:
				reyn.team = 0
				reyn.hp = reyn.max_hp
				reyn.update_hp_bar()
		4:
			story_flags["bell_rubbing"] = true
		5:
			story_flags["ferry_crossed"] = true
		6:
			story_flags["second_bell_secured"] = true
			story_flags["fort_orders_pending"] = true
		7:
			story_flags["sluice_ledger_copied"] = true
		8:
			story_flags["long_dike_evacuated"] = true
		9:
			story_flags.erase("first_bell_recovered")
			story_flags.erase("bells_separated")
			story_flags["third_bell_returned"] = true
			story_flags["herpo_detained"] = true

func get_ending_dialogue() -> Dictionary:
	match chapter:
		2:
			var branch := "克洛伊仍可行动" if _chloe_follows() else "克洛伊已倒下，无法跟随"
			return story.collect(["城内守备抵达", "旧书里的铃", "带上水壶", "带上水壶/" + branch])
		3:
			var reyn_present: bool = rules.unit("reyn") != null
			var keys := ["奥伦最后的话"]
			if reyn_present:
				keys.append("奥伦最后的话/雷恩收剑")
			keys.append("去白石关")
			if story_flags.get("chloe_following", false) and rules.unit("chloe") == null:
				keys.append("去白石关/克洛伊告别")
			keys.append("去白石关/下北坡")
			return story.collect(keys, [], {"雷恩／忒": "雷恩" if reyn_present else "忒"})
		4:
			var keys := ["回去接奥伦"]
			var rohan: Unit = rules.unit("rohan")
			if rohan != null and rohan.team == 0:
				keys.append("银钱与拓片/罗安已入队且仍同行")
			keys.append("银钱与拓片/主线查拓片")
			return story.collect(keys)
		5:
			return story.collect(["船钱"], _absent_party(["雷恩", "罗安", "阿黛拉"]))
		6:
			return story.collect(["撤离外堡", "留下的名字"])
		7:
			var keys := ["抄给白石关"]
			if rules.unit("cade") != null:
				keys.append("抄给白石关/凯德在场")
			var liting: Unit = rules.unit("liting")
			if liting != null:
				keys.append("抄给白石关/莉汀已入队且在场" if liting.team == 0 else "抄给白石关/莉汀未入队且存活")
			keys.append("抄给白石关/共同结尾")
			return story.collect(keys)
		8:
			var keys := []
			if rules.unit("cade") != null or rules.progress.get("escaped_cade", false):
				keys.append("顺水离堤/凯德在场")
			keys.append("顺水离堤/共同结尾")
			return story.collect(keys)
		9:
			var branch := "凯德在场" if rules.unit("cade") != null else "凯德不在场"
			return story.collect(["签收与送审", "签收与送审/" + branch, "签收与送审/共同演出", "旧神殿的水壶"])
	return {}

func _absent_party(names: Array) -> Array:
	var present := battle_manager.units.map(func(actor): return actor.unit_name)
	return names.filter(func(speaker): return speaker not in present)

func get_talk_dialogue(actor: Unit, target: Unit) -> Dictionary:
	var pair := [actor.unit_id, target.unit_id]
	if chapter == 2 and &"elaine" in pair:
		if &"chloe" in pair and target.team == 2:
			return _recruit("艾莲说得克洛伊")
		if &"vera" in pair and not rules.progress.get("ward_talk", false):
			var data := story.collect(["病房接应"])
			data["unlisted"] = true
			data["callback"] = func(): rules.progress["ward_talk"] = true
			return data
	if chapter == 4 and &"te" in pair and &"rohan" in pair and target.team == 2:
		return _recruit("忒说得罗安")
	if chapter == 6 and &"te" in pair and &"cade" in pair:
		return story.collect(["换人断后"])
	if chapter == 7 and actor.unit_id == &"te" and target.unit_id == &"liting" and target.team == 2:
		return _recruit("说得莉汀")
	return {}

func _recruit(key: String) -> Dictionary:
	var data := story.collect([key])
	data["recruit"] = true
	return data

func get_boss_battle_dialogue(attacker: Unit, defender: Unit) -> Dictionary:
	if not attacker.is_boss and not defender.is_boss:
		return {}
	return _boss_lines(false)

func get_boss_defeat_dialogue(boss: Unit, _killer: Unit) -> Dictionary:
	return _boss_lines(true) if boss.is_boss else {}

func _boss_lines(defeat: bool) -> Dictionary:
	var sections := {2: "袭击队长交战与击破", 4: "闸房头目首战及击破",
		5: "争渡中的地图事件/渡口头目首战及击破", 6: "夺铃领队首战及击破",
		7: "维铎首战与击破", 9: "赫珀首战、卸械"}
	var data := story.collect([sections.get(chapter, "")])
	var lines: Array = data.lines
	if lines.size() > 1:
		data.lines = [lines.back() if defeat else lines[-2]]
	return data

func get_next_chapter_path() -> String:
	return SNAPSHOT.CHAPTERS.get("level_%d" % (chapter + 1), {}).get("scene", "")

func get_next_chapter_title() -> String:
	return SNAPSHOT.CHAPTERS.get("level_%d" % (chapter + 1), {}).get("title", "")
