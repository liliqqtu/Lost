extends RefCounted

## 按章节集中维护地图标记、胜利目标与对话段落。各入口根据关卡进度挑选实际播放的剧情。

const MARKER := preload("res://scene/level/story_map_marker.gd")
const FINALE := preload("res://scene/level/finale_objectives.gd")
const DIKE := preload("res://scene/level/long_dike.gd")

const CHAPTER_MARKERS := {
	2: [[Vector2i(8, 11), "ward", "defended"]],
	3: [[Vector2i(5, 7), "annex", "met_oren"], [Vector2i(4, 9), "ladder", "ladder"], [Vector2i(13, 3), "gate", "gate"]],
	4: [[Vector2i(16, 3), "gate", "gate"], [Vector2i(13, 7), "door", "side_door"]],
	5: [[Vector2i(6, 5), "oar", "oar"], [Vector2i(11, 11), "pier", "pier"], [Vector2i(11, 12), "boat", "burnt"]],
	6: [[Vector2i(19, 14), "exit", "escaped_te"], [Vector2i(20, 14), "exit", "escaped_te"]],
	10: [[Vector2i(16, 7), "receipt", "receipt"], [Vector2i(3, 7), "ledger", "ledger_copy"], [Vector2i(10, 3), "exit", "verified_seal"]],
	11: [[Vector2i(4, 13), "qm", "met_quartermaster"], [Vector2i(20, 13), "carter", "met_carter"], [Vector2i(12, 1), "exit", "escaped_te"]],
	12: [[Vector2i(7, 18), "ledger", "ledgers_loaded"], [Vector2i(16, 14), "flag_b", "bridge_flag"],
		[Vector2i(8, 13), "flag_s", "shoal_flag"], [Vector2i(5, 2), "exit", "escaped_te"]],
	13: [[Vector2i(4, 9), "torch_w", "west_brazier"], [Vector2i(17, 9), "torch_e", "east_brazier"]],
	14: [[Vector2i(15, 8), "bridge", "east_bridge"], [Vector2i(4, 6), "slope", "west_slope"]],
	15: [[Vector2i(3, 13), "door", "side_door"], [Vector2i(22, 10), "exit", "east_gate_captured"]],
	16: [[Vector2i(7, 6), "barricade", "barricade_cleared"], [Vector2i(20, 6), "banner", "met_bannerman"],
		[Vector2i(7, 10), "cover", "cover_hint_off"], [Vector2i(2, 17), "exit", "escaped_te"], [Vector2i(3, 17), "exit", "escaped_te"]],
	17: [[Vector2i(4, 9), "west", "west"], [Vector2i(21, 8), "east", "east"], [Vector2i(12, 5), "boss", "armor_broken"]],
	18: [[Vector2i(10, 11), "south_dock", "south_mooring"], [Vector2i(10, 6), "north_dock", "north_mooring"],
		[Vector2i(20, 11), "towrope", "stranded_safe"]],
	19: [[Vector2i(9, 5), "north_road", "north_open"], [Vector2i(22, 12), "east_road", "east_open"],
		[Vector2i(14, 6), "meeting", "grain_loading", {"grain_route": "north"}],
		[Vector2i(21, 8), "meeting", "grain_loading", {"grain_route": "east"}],
		[Vector2i(17, 1), "exit", "grain_delivered", {"grain_loaded": true}]],
	20: [[Vector2i(6, 14), "flag_lower", "lower_signal"], [Vector2i(21, 10), "flag_upper", "upper_signal"],
		[Vector2i(3, 19), "exit", "escaped_lower_rescue", {"lower_signal": true}],
		[Vector2i(4, 19), "exit", "escaped_upper_rescue", {"upper_signal": true}]],
	21: [[Vector2i(8, 9), "plaza", "plaza_open"], [Vector2i(20, 15), "water_gate", "water_open"],
		[Vector2i(10, 19), "exit", "escaped_registry_group"], [Vector2i(18, 19), "exit", "escaped_water_group"]],
	22: [[Vector2i(7, 12), "west_platform", "west_contact"], [Vector2i(21, 11), "east_platform", "east_contact"],
		[Vector2i(6, 20), "exit", "escaped_keeper", {"west_contact": true}],
		[Vector2i(22, 20), "exit", "escaped_rack_team", {"east_contact": true}],
		[Vector2i(14, 17), "rail", "rail_struck", {"west_contact": true, "east_contact": true, "rail_available": true}]],
	23: [[Vector2i(7, 9), "witnesses", "west_open"], [Vector2i(24, 13), "gate", "east_open"],
		[Vector2i(6, 21), "exit", "escaped_witness_group", {"west_open": true}],
		[Vector2i(24, 21), "exit", "escaped_guard_group", {"east_open": true}]],
	24: [[Vector2i(16, 12), "bells", "all_bells_claimed"],
		[Vector2i(20, 18), "south_rack", "south_placed"], [Vector2i(24, 5), "north_rack", "north_placed"],
		[Vector2i(5, 10), "west_rack", "west_placed"],
		[Vector2i(21, 18), "south_seal", "south_sealed", {"seals_ready": true}],
		[Vector2i(24, 6), "north_seal", "north_sealed", {"seals_ready": true}],
		[Vector2i(5, 11), "west_seal", "west_sealed", {"seals_ready": true}]],
}

const CHAPTER_OBJECTIVES := {
	2: ["守住病房。忒、雷恩和两名伤者必须存活。撑到第六回合全部行动结束。", "艾莲可与克洛伊交谈。薇拉可在病房门边接应艾莲。"],
	3: ["到偏殿门（5,7）接应，沿西廊到断阶旁（4,9）搭梯。瓦匠会在每轮结束走向西南撤离点。", "瓦匠安全后到（5,6）接替奥伦。然后在（13,3）落闸，并清除殿内余敌。忒和接应对象必须存活。"],
	4: ["击退闸房头目，在（16,3）落下北门铁闸。", "忒可与修车铺的罗安交谈。罗安入队后可从（13,7）打开东侧检修门。"],
	5: ["火把手到达（10,11）即会点燃渡船。击退火把手和渡口头目，再在（11,11）夺取栈桥。", "阿黛拉可以越过河流。（6,5）的栈房有船桨，可选调查。"],
	6: ["护送带铃的凯德先到东南坡口（19,14）或（20,14）撤离。其余队员随后撤出，忒最后离开。", "凯德撤出前必须存活。撤离前请放下正携带的同伴。"],
	10: ["击退东口车棚（16,7）与西巷（3,7）的拦路人，派人到两处「接应」拿到收条与水册副本。", "随后到北侧守备所门前（10,3）执行「验印」。米珂可对刚完成非攻击行动的相邻我方发动「递令」。"],
	11: ["到押解处（4,13）接应军需官、卸车棚（20,13）接应车夫，并打通运粮木栅（5,5）或由凯德劝开换班哨口（18,5）。", "护送两名证人从北坡口（12,1）撤出，最后由忒在（12,1）「集合」。忒、军需官与车夫不可阵亡。"],
	12: ["先在南巡站门前（7,18）「取账」，再夺下桥头（16,14）与石滩（8,13）两处哨位「举旗」放行友军。", "证人与账车均安全后，可由任意我方与朔恩交谈使其加入，再由忒在（5,2）「收队」。"],
	13: ["在山雾中点亮西火盆（4,9）与东火盆（17,9）「点火」，护住旱石哨门前（11,2）的老旗手莫丹。", "两侧火盆全部点亮后，肃清潜伏在山坡和哨门边的全部敌军。"],
	14: ["夺下东桥桥头（15,8）与西坡口（4,6）「接管」要点并击退柯瑟（抢占西坡可阻断第3回合折返追兵）。", "两辆赈粮车随后自行沿东桥驶往北岸卸粮点（11,2）（16,2）。忒、娅芮与粮车均不可倒下；娅芮可用「明鉴」将邻接敌军地形回避减半。"],
	15: ["派人到马厩偏门（3,13）旁「开闩」，掩护两名家眷自外街南端（1,17）撤离，同时死守北院弓库（6,3）不使敌军踩入。", "撑到第6回合末家兵归来且家眷全部撤离后，派人在正院门（22,10）「接管」即可获胜。伊芙原地「待机」可触发「留弦」。"],
	16: ["派人到旧运粮道口（7,6）旁执行「清障」，并前往东坡（20,6）「接应」北线旗手。持有「断弦」且能用 S 弓者可在窄桥掩护位（7,10）选择「掩护」牵制裂角将。", "掩护村民与北线旗手过窄桥撤至背坡（2,17），再让存活我方撤离（忒最后撤离）。忒、村民与旗手均不可阵亡。"],
	17: ["分兵关闭西闸（4,9）与东闸（21,8）「断流」以隔开浅滩援军。双闸全关后，使用 S 级圣物命中灰侯以破开其甲壳。", "破甲前普通武器难伤灰侯，破甲后全队均可输出。击破灰侯即可夺回第一枚召魔铃。"],
	18: ["派兵同时控制南岸靠点（10,11）与北岸靠点（10,6）「接船」（敌军占领靠点会暂停下一趟开船），并在外河「送小艇」（20,11）或派飞行单位救起断台（5,8）上的滞留者。", "三批渡客随船工依次转运过河即获胜；忒可与上岸后的舒洛「对话」邀请其加入。"],
	19: ["从北口（9,5）或东口（22,12）开通一条粮道，在相应卸粮处（14,6）或（21,8）让两家碰面。", "护住卸粮场，等粮车装好后护送它驶出山口（17,1）。忒必须存活，且至少保住一批可运的粮食。"],
	20: ["在卸石坡（6,14）和碎车道（21,10）「举旗」，接应救援队从西南撤出。至少须有一名救援队员安全撤离。", "用圣枪「守隘」或圣弓「断弦」命中裂角将破甲，之后所有单位均可近前接战。两处举旗、救援队撤离完毕且裂角将被击破后获胜。"],
	21: ["在广场（8,9）「接应」，在运水巷（20,15）「开门」。两处可按任意顺序放行。", "护送两批军民抵达各自的南门外卸货场（10,19）和（18,19）。忒和两批军民均须存活，监交官仍在场时交接也能完成。"],
	22: ["在西平台（7,12）与东平台（21,11）「接应」，护送台守和运架队从各自的出口（6,20）和（22,20）撤出。两组与忒均须存活。",
		"用「断弦」或「守隘」命中无面将破甲，再击败它。两处完成接应后，可在外台石轨（14,17）引开守在正阶上的无面将。"],
	23: ["在见证席侧廊（7,9）「接应」，在东栅门外（24,13）「开门」。护送见证人和受困近卫各从（6,21）与（24,21）撤出。",
		"击退王卫统领。忒、见证人和受困近卫均须存活。"],
	24: ["在同鸣架（16,12）相邻处「取铃」。每人可携一枚，按领铃提示到南龛（20,18）、北台（24,5）、西廊（5,10）「归位」。",
		"用圣物命中魔王破甲，并将它的生命降至一半或以下。三铃归位且魔王退回封口时，在南（21,18）、北（24,6）、西（5,11）分别「落闸」。忒必须存活。"],
}

const BOSS_SECTIONS := {
	2: "袭击队长交战与击破", 4: "闸房头目首战及击破",
	5: "争渡中的地图事件/渡口头目首战及击破", 6: "夺铃领队首战及击破",
	7: "维铎首战与击破", 9: "赫珀首战、卸械",
	10: "花亭袭队队长首战及击破", 11: "押解队长首战及击破", 12: "岸道队长首战及击破",
	13: "潜伏魔将残部首战及击破", 14: "柯瑟首战与击破", 15: "瑟兰护卫队长首战及击破",
	17: "首战与破甲/首次交战", 18: "瑟兰守桥官首战及击破",
	20: "裂角将首战及击破", 21: "监交官首战及击破", 22: "无面将首战及击破",
	23: "王卫统领首战及击破",
}


static func attach_markers(level, rules, chapter: int, tile_map: TileMapLayer) -> void:
	var entries: Array = CHAPTER_MARKERS.get(chapter, []).duplicate()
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
		if entry.size() > 3:
			marker.required_progress = entry[3]
		marker.position = Vector2(entry[0]) * Global.TILE_SIZE
		marker.z_index = 1 if entry[1] == "boat" else 2
		tile_map.add_child(marker)


## 根据本章条件、难度和在队角色选择开场对白。
static func opening_dialogue(level, rules, story, chapter: int) -> Dictionary:
	match chapter:
		2:
			return story.collect(["借一张床", "偏厅的警钟"])
		3:
			var keys := ["殿前的白影"]
			if rules.unit("garr") != null:
				keys.append("殿前的白影/加尔认出旧人")
			if level._chloe_follows():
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
		10:
			var keys := []
			if rules.unit("elaine") != null:
				keys.append("拿回来的信/艾莲在场")
			keys.append_array(["拿回来的信/共同场景", "禁行牌抬进来"])
			return story.collect(keys, [] if rules.unit("elaine") != null else ["艾莲"])
		11:
			var branch := "凯德出阵" if rules.unit("cade") != null else "凯德未出阵或已离队"
			return story.collect(["空车的存根", "空车的存根/" + branch, "空车的存根/共同对白"],
				[] if rules.unit("cade") != null else ["凯德"])
		12:
			return story.collect(["雨里的旧楔"])
		13:
			return story.collect(["门外的号"])
		14:
			var has_cade := rules.unit("cade") != null
			return story.collect(
				["两张收条", "两张收条/" + ("凯德在场" if has_cade else "凯德未出阵或已离队"), "两张收条/共同对白", "粮车停下"],
				[] if has_cade else ["凯德"]
			)
		15:
			return story.collect(["簿上的两封信", "钥匙留在墙上"])
		16:
			return story.collect(["开场", "松林里有路"])
		17:
			return story.collect(["开场", "堤脚回话"])
		18:
			return story.collect(["开场", "摆稳两头"])
		19:
			return story.collect(["开场"])
		20:
			var branch := "海涅在场" if rules.unit("haine") != null else "海涅未随队"
			return story.collect(["翻车底下的旗/" + branch, "翻车底下的旗/进入地图"])
		21:
			return story.collect(["两边都认得的人"])
		22:
			return story.collect(["台下的石阶"])
		23:
			return story.collect(["见证席", "王座下的响声"])
		24:
			var keys := ["铃还在响"]
			if rules.unit("isar") != null:
				keys.append("铃还在响/伊萨尔在场")
			keys.append("铃还在响/进入地图")
			return story.collect(keys)
	return {}


## 用实战进度与在队角色选择战后对白分支。
static func ending_dialogue(level, rules, story, chapter: int) -> Dictionary:
	match chapter:
		2:
			var branch := "克洛伊仍可行动" if level._chloe_follows() else "克洛伊已倒下，无法跟随"
			var keys := ["城内守备抵达", "旧书里的铃"]
			if rules.unit("garr") != null:
				keys.append("旧书里的铃/加尔问起奥伦")
			keys.append_array(["带上水壶", "带上水壶/" + branch])
			return story.collect(keys)
		3:
			var reyn_present: bool = rules.unit("reyn") != null
			var keys := ["奥伦最后的话"]
			if reyn_present:
				keys.append("奥伦最后的话/雷恩收剑")
			if rules.unit("garr") != null:
				keys.append("奥伦最后的话/加尔送行")
			keys.append("去白石关")
			if level.story_flags.get("chloe_following", false) and rules.unit("chloe") == null:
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
			return story.collect(["船钱"], level._absent_party(["雷恩", "罗安", "阿黛拉"]))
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
		10:
			var branch := "凯德在场" if rules.unit("cade") != null else "凯德不在场"
			return story.collect(["原件在哪", "原件在哪/" + branch, "原件在哪/共同结尾"],
				[] if rules.unit("cade") != null else ["凯德"])
		11:
			return story.collect(["坡后核签"])
		12:
			var isar_ok := rules.unit("isar") != null
			var branch := "伊萨尔在场" if isar_ok else "伊萨尔未出阵或已离队"
			return story.collect(["收起桥绳", "收起桥绳/" + branch, "收起桥绳/共同结尾"],
				[] if isar_ok else ["伊萨尔"])
		13:
			var has_isar := rules.unit("isar") != null
			var branch := "伊萨尔在场" if has_isar else "伊萨尔未出阵或已离队"
			return story.collect(["被划掉的去处", "被划掉的去处/" + branch, "粮旗过山下"],
				[] if has_isar else ["伊萨尔"])
		14:
			var both_ca := rules.unit("cade") != null and rules.unit("adaella") != null
			var has_miko := rules.unit("miko") != null
			return story.collect(
				["交接/" + ("凯德与阿黛拉均在场" if both_ca else "其他情况"), "交接/共同对白",
					"交接/" + ("米珂在场" if has_miko else "米珂未出阵或已离队"), "交接/离开东桥"],
				([] if rules.unit("cade") != null else ["凯德"]) + ([] if rules.unit("adaella") != null else ["阿黛拉"]) + ([] if has_miko else ["米珂"])
			)
		15:
			return story.collect(["接管院门"])
		16:
			var has_yarui := rules.unit("yarui") != null
			return story.collect(
				["战后", "战后/" + ("娅芮在场" if has_yarui else "娅芮不在场"), "战后/去长堤"],
				[] if has_yarui else ["娅芮"]
			)
		17:
			return story.collect(["战后"])
		18:
			var has_yarui := rules.unit("yarui") != null
			return story.collect(
				["战后", "战后/" + ("娅芮在场" if has_yarui else "娅芮不在场"), "战后/去祖厅"],
				[] if has_yarui else ["娅芮"]
			)
		19:
			var branch := "海涅在场" if rules.unit("haine") != null else "海涅已退场"
			return story.collect(["战后", "战后/" + branch])
		20:
			return story.collect(["车袋里的差令"])
		21:
			var keys := ["城外接应", "火盆边的换防图"]
			if rules.unit("chloe") != null:
				keys.append("火盆边的换防图/克洛伊在场")
			return story.collect(keys)
		22:
			var branch := "莱拉在场" if rules.unit("lyra") != null else "莱拉未随队"
			return story.collect(["石槽下的拓图", "石槽下的拓图/" + branch, "石槽下的拓图/同往内厅"])
		23:
			return story.collect(["外台放行"])
		24:
			var branch := "艾莲在场" if rules.unit("elaine") != null else "艾莲未随队"
			return story.collect(["接过岗的人", "三地各留一份", "旧神殿的水壶",
				"旧神殿的水壶/" + branch, "旧神殿的水壶/战役结束"])
	return {}


## 在切章前把本章剧情结果写入跨章标记。
static func prepare_chapter_clear(level, rules, chapter: int) -> void:
	if chapter in [2, 4]:
		for actor in level.battle_manager.units.duplicate():
			if actor.team == 1:
				actor.hide()
				level.battle_manager.units.erase(actor)
	match chapter:
		2:
			var chloe: Unit = rules.unit("chloe")
			level.story_flags["chloe_following"] = chloe != null and chloe.team == 2
			var reyn: Unit = rules.unit("reyn")
			if reyn != null:
				reyn.team = 0
				reyn.hp = reyn.max_hp
				reyn.update_hp_bar()
		4:
			level.story_flags["bell_rubbing"] = true
		5:
			level.story_flags["ferry_crossed"] = true
		6:
			level.story_flags["second_bell_secured"] = true
			level.story_flags["fort_orders_pending"] = true
		7:
			level.story_flags["sluice_ledger_copied"] = true
		8:
			level.story_flags["long_dike_evacuated"] = true
		9:
			level.story_flags.erase("first_bell_recovered")
			level.story_flags.erase("bells_separated")
			level.story_flags["third_bell_returned"] = true
			level.story_flags["herpo_detained"] = true
		10:
			level.story_flags["miko_joined"] = true
			var miko := level.units_node.get_node_or_null("Miko") as Unit
			if miko != null and not level.battle_manager.units.has(miko):
				miko.team = 0
				miko.hp = miko.max_hp
				miko.carried_by = null
				miko.show()
				miko.update_hp_bar()
				level.battle_manager.units.append(miko)
		11:
			level.story_flags["fir_fort_witnesses_secured"] = true
		12:
			level.story_flags["white_bridge_cleared"] = true
		13:
			level.story_flags["drystone_horn_relayed"] = true
		14:
			level.story_flags["yarui_joined"] = true
			var yarui: Unit = rules.unit("yarui")
			if yarui != null:
				yarui.team = 0
				yarui.hp = yarui.max_hp
				yarui.carried_by = null
				yarui.show()
				yarui.update_hp_bar()
		15:
			level.story_flags["eve_joined"] = true
			if not level.story_flags.get("snapped_string_bow_granted", false):
				level.story_flags["snapped_string_bow_granted"] = true
				var template := load("res://data/items/weapon_snapped_string_bow.tres") as Item
				if template != null:
					var bow := template.duplicate() as Item
					var eve_unit: Unit = rules.unit("eve")
					if eve_unit == null or not eve_unit.add_item(bow):
						ConvoyStore.add(bow)
		16:
			level.story_flags["frostgate_first_ring_seen"] = true
			level.story_flags["second_bell_bound_for_echo"] = true
		17:
			level.story_flags["first_bell_recovered"] = true
			level.story_flags["first_bell_pin_removed"] = true
		18:
			level.story_flags["ferry_ledger_handed"] = true
			var shuluo: Unit = rules.unit("shuluo")
			if shuluo != null and shuluo.team == 0:
				level.story_flags["shuluo_joined"] = true
		21:
			level.story_flags.erase("first_bell_in_convoy")
			level.story_flags["first_bell_handed_over"] = true
		22:
			level.story_flags["echo_gate_rubbing_recovered"] = true
		23:
			level.story_flags["demon_king_released"] = true
		24:
			level.story_flags["demon_king_resealed"] = true
			level.story_flags["bells_separated"] = true
			level.story_flags["third_bell_returned"] = true


static func boss_lines(story, chapter: int, defeat: bool) -> Dictionary:
	if chapter == 24:
		return {} if defeat else story.collect(["王座前的交战/首战"])
	if chapter == 17:
		var sec := "灰侯击破" if defeat else "首战与破甲/首次交战"
		var data: Dictionary = story.collect([sec])
		if data.lines.size() > 1:
			data.lines = [data.lines.back()]
		return data
	var data: Dictionary = story.collect([BOSS_SECTIONS.get(chapter, "")])
	var lines: Array = data.lines
	if lines.size() > 1:
		data.lines = [lines.back() if defeat else lines[-2]]
	return data
