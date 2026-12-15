extends "res://tests/test_case.gd"

## 验证第一章商队护卫扩展与前两章速度卡点：
## 1. 伊萨尔 spd=10 与 序章/第一章 困难难度敌军攻速卡点（差 1 点不追击，2 级佣兵 spd=11，Turn 2/3 增援正常刷新）
## 2. 加尔（前山贼护卫队长）数值/高山通行/128×112 肖像与嘴型帧/忒与雷恩双人说得/布雷特交战台词
## 3. 3 名绿军护卫士兵（SoldierB/C/D）阵亡不影响英雄之证，3 辆马车全存活仍获赠英雄之证
## 4. 加尔永久入队后通过 CampaignSnapshot 继承至第 2 章与第 3 章，触发奥伦旧因与告别剧情；直接开第 2 章不凭空生成

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const CHAPTER_DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const MAP_EVENT_SCRIPT := preload("res://scripts/map_event.gd")
const QUIET_L0 := preload("res://tests/test_campaign_save.gd").QuietPrologue
const QUIET_L1 := preload("res://tests/test_difficulty_and_new_features.gd").QuietChapterOne
const QUIET_STORY := preload("res://tests/test_story_campaign.gd").QuietChapter

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
		print("  [FAIL] " + msg)
	else:
		print("  [OK] " + msg)


func _ready() -> void:
	var old_dir := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/ch1_garr"
	await _test_isar_and_hard_ch0_ch1_speeds()
	await _test_garr_portrait_escorts_recruitment_and_hero_crest()
	await _test_garr_carryover_ch2_and_ch3()
	await _test_ch1_west_path_and_full_opening_choreography()
	SaveManager.activate_game_data({})
	SaveManagerClass.storage_directory = old_dir
	print("CH1_GARR_AND_BALANCE: %d failures" % failures)
	quit(1 if failures else 0)


func _count_attacker_hits(attacker: Unit, defender: Unit, tile_map: TileMapLayer, units: Array) -> int:
	var prev_cell := attacker.cell
	attacker.cell = defender.cell + Vector2i(1, 0)
	var seq := BattleCalculator.generate_battle_sequence(attacker, defender, tile_map, units)
	attacker.cell = prev_cell
	var hits := 0
	for step in seq:
		if step.get("attacker") == attacker:
			hits += 1
	return hits


func _test_isar_and_hard_ch0_ch1_speeds() -> void:
	print("=== 1. Isar Spd=10 & Ch0/Ch1 Hard Speed Breakpoints ===")
	SaveManager.start_new_game(1, SaveManagerClass.DIFFICULTY_HARD)

	var l0: Node2D = load(SNAPSHOT.CHAPTERS.level_0.scene).instantiate()
	l0.set_script(QUIET_L0)
	add_child(l0)
	await get_tree().process_frame
	var isar0: Unit = l0.get_node("Units/Isar")
	check(isar0.spd == 10 and BattleCalculator.get_attack_speed(isar0) == 10,
		"Ch0 Isar drops to spd=10 (AS=10)")
	for enemy_name in ["Zaka", "Bandit3", "BanditC"]:
		var foe: Unit = l0.get_node("Units/Enemy/" + enemy_name)
		var hits := _count_attacker_hits(isar0, foe, l0.tile_map, [isar0, foe])
		check(foe.spd == 7 and hits == 1,
			"Ch0 Hard %s has spd=7 so Isar does not double (%d hit)" % [enemy_name, hits])
	var ch0_merc: Unit = l0.get_node("Units/Enemy/Bandit2")
	check(ch0_merc.spd == 10 and _count_attacker_hits(isar0, ch0_merc, l0.tile_map, [isar0, ch0_merc]) == 1,
		"Ch0 Hard Lv1 Mercenary has spd=10 and cannot be doubled by Isar")
	l0.queue_free()
	await get_tree().process_frame

	var l1: Node2D = load(SNAPSHOT.CHAPTERS.level_1.scene).instantiate()
	l1.set_script(QUIET_L1)
	add_child(l1)
	await get_tree().process_frame
	var bm1: BattleManager = l1.battle_manager
	var rules1 = bm1.chapter_rules
	var isar1: Unit = rules1.unit("isar")
	check(isar1.spd == 10, "Ch1 Isar spawns with spd=10")

	for uid in ["boss", "bandit1", "bandit2", "bandit3", "soldier_a", "soldier_e", "archer_a", "fighter_a", "archer_b"]:
		var foe: Unit = rules1.unit(uid)
		check(foe != null, "Ch1 Hard spawns enemy %s" % uid)
		if foe != null:
			var hits := _count_attacker_hits(isar1, foe, l1.tile_map, bm1.units)
			check(hits == 1, "Ch1 Hard %s (AS=%d) is NOT doubled by Isar (%d hit)" % [uid, BattleCalculator.get_attack_speed(foe), hits])

	var merc1: Unit = rules1.unit("mercenary_a")
	check(merc1 != null and merc1.lv == 2 and merc1.spd == 11,
		"Ch1 Hard Lv2 Mercenary reaches spd=11")

	# Turn 2 & Turn 3 增援刷新验证
	for turn_num in [2, 3]:
		var ev := MAP_EVENT_SCRIPT.new()
		ev.trigger_turn = turn_num
		await l1._run_turn_event(ev)
	var wave_b: Unit = rules1.unit("wave_b")
	var wave_a: Unit = rules1.unit("wave_a")
	var wave_c: Unit = rules1.unit("wave_c")
	check(wave_b != null and wave_b.visible and wave_b.spd == 7, "Ch1 Hard Turn 2 wave_b spawns with spd=7")
	check(wave_a != null and wave_a.visible and wave_a.spd == 7, "Ch1 Hard Turn 3 wave_a spawns with spd=7")
	check(wave_c != null and wave_c.visible and wave_c.lv == 2 and wave_c.spd == 11, "Ch1 Hard Turn 3 wave_c Lv2 Mercenary spawns with spd=11")

	l1.queue_free()
	await get_tree().process_frame


func _test_garr_portrait_escorts_recruitment_and_hero_crest() -> void:
	print("=== 2. Garr Portrait, Green Escorts, Recruitment & Hero Crest ===")
	var g_tex := CHAPTER_DIALOGUE.load_portrait_texture("加尔")
	check(g_tex != null and int(g_tex.get_size().x) == 96 and int(g_tex.get_size().y) == 80,
		"Garr portrait loads cleanly as 96x80 AtlasTexture")
	var g_mouths: Array = g_tex.get_meta("story_mouth_frames", []) if g_tex != null else []
	check(g_mouths.size() == 2, "Garr portrait includes 2 aligned mouth animation frames")

	SaveManager.start_new_game(1, SaveManagerClass.DIFFICULTY_NORMAL)
	var l1: Node2D = load(SNAPSHOT.CHAPTERS.level_1.scene).instantiate()
	l1.set_script(QUIET_L1)
	add_child(l1)
	await get_tree().process_frame
	var bm: BattleManager = l1.battle_manager
	var rules = bm.chapter_rules

	var garr: Unit = rules.unit("garr")
	var te: Unit = rules.unit("te")
	var reyn: Unit = rules.unit("reyn")
	var brett: Unit = rules.unit("boss")
	check(garr != null and garr.team == 2 and garr.class_data != null and garr.class_data.job_name == "山贼",
		"Ch1 spawns green escort captain Garr (山贼)")
	check(garr != null and int(garr.move_table.get("高山", -1)) == 3 and garr.inventory.size() == 3,
		"Garr traverses high mountains and brings Iron Axe, Hand Axe, Vulnerary")

	var b_tex := CHAPTER_DIALOGUE.load_portrait_texture("山贼")
	check(b_tex != null and int(b_tex.get_size().x) == 96 and int(b_tex.get_size().y) == 80,
		"Generic bandit portrait loads cleanly as 96x80 AtlasTexture")
	var b_mouths: Array = b_tex.get_meta("story_mouth_frames", []) if b_tex != null else []
	check(b_mouths.size() == 2, "Generic bandit portrait includes 2 aligned mouth frames")

	for sid in ["soldier_b", "soldier_c", "soldier_d", "soldier_f"]:
		var s: Unit = rules.unit(sid)
		check(s != null and s.team == 2 and s.str <= 5 and s.spd <= 4,
			"Ch1 spawns cannon-fodder green escort %s" % sid)
		if s != null:
			s.hp = 0
			bm.remove_unit(s)

	check(not bm.battle_over and rules.outcome() == 0,
		"Losing all 4 escort fodder soldiers does NOT cause defeat")

	# 忒与雷恩均可说得加尔，且布雷特拥有对加尔首战台词
	var te_talk: Dictionary = l1.get_talk_dialogue(te, garr)
	var reyn_talk: Dictionary = l1.get_talk_dialogue(reyn, garr)
	check(te_talk.get("recruit", false) and not te_talk.get("lines", []).is_empty(),
		"Te can talk to and recruit Garr cleanly")
	check(reyn_talk.get("recruit", false) and reyn_talk.get("unlisted", false) and not reyn_talk.get("lines", []).is_empty(),
		"Reyn also has unlisted recruitment talk with Garr")

	var brett_vs_garr: Dictionary = l1.get_boss_battle_dialogue(garr, brett)
	check(not brett_vs_garr.get("lines", []).is_empty() and str(brett_vs_garr).contains("加尔"),
		"Brett has dedicated first-combat dialogue against Garr")

	# 执行正式招募并清场，验证 3 辆马车存活仍送英雄之证，且加尔写入通关队伍存档
	garr.team = 0
	if reyn != null:
		reyn.team = 0
	await l1._prepare_chapter_clear()
	check(rules.progress.get("convoy_intact", false) and rules.progress.get("hero_crest_rewarded", false),
		"Hero Crest still awarded when escort fodder soldiers died but 3 convoys survived")
	check(rules.progress.get("joined_garr", false), "Chapter clear marks joined_garr=true")
	var ch1_clear := SNAPSHOT.next_chapter(l1)
	check(ch1_clear.party.any(func(rec): return rec.id == "garr"),
		"Garr persists in Chapter 1 clear party snapshot")

	l1.queue_free()
	await get_tree().process_frame
	# 用真实通关快照测第 2 章与第 3 章联动
	SaveManager.activate_game_data(ch1_clear)


func _test_ch1_west_path_and_full_opening_choreography() -> void:
	print("=== 4. West Mountain Trail & Full Live Ch1 Opening Choreography ===")
	var prev_map_battle := Global.map_battle_enabled
	Global.map_battle_enabled = false
	SaveManager.start_new_game(1, SaveManagerClass.DIFFICULTY_NORMAL)

	var l1: Node2D = load(SNAPSHOT.CHAPTERS.level_1.scene).instantiate()
	l1.play_chapter_title_on_start = false
	add_child(l1)
	var bm: BattleManager = l1.battle_manager
	var rules = bm.chapter_rules
	var talk: Node = bm.interaction.talk_scene
	var reyn: Unit = rules.unit("reyn")
	var vera: Unit = rules.unit("vera")
	var sword_uses_before := reyn.current_weapon.durability

	for key in ["车折在坡底/师徒先至", "车折在坡底", "车折在坡底/西侧小路", "车折在坡底/裂痕与屠戮", "车折在坡底/纵跃崖底", "车折在坡底/我即是英雄", "车折在坡底/战前呛声"]:
		check(not l1.story.collect([key]).get("lines", []).is_empty(),
			"Ch1 opening story key '%s' has lines" % key)

	for cell in [Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5), Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4), Vector2i(4, 5), Vector2i(5, 5)]:
		check(Pathfinder.get_terrain_cost(l1.tile_map, cell, vera.move_table) > 0,
			"West mountain trail cell %s is passable for Vera & Reyn" % str(cell))

	var running := [true]
	var pump := func():
		while running[0]:
			if is_instance_valid(talk) and talk._active:
				talk._typing = false
				var ev := InputEventAction.new()
				ev.action = "yes"
				ev.pressed = true
				talk.handle_input(ev)
			await get_tree().process_frame
	pump.call()

	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 35000:
		if bm.state == BattleManager.State.CURSOR and bm.turn >= 1:
			break
		await get_tree().process_frame
	running[0] = false

	check(bm.state == BattleManager.State.CURSOR and bm.turn >= 1,
		"Ch1 opening finishes cleanly into Turn 1 CURSOR state")
	check(rules.unit("te") != null and rules.unit("te").cell == Vector2i(6, 2) and rules.unit("isar") != null and rules.unit("isar").cell == Vector2i(7, 2),
		"Te and Isar finish opening at their north spawn cells")
	check(rules.unit("soldier_d") == null and rules.unit("soldier_f") == null,
		"2 vanguard green escorts (soldier_d, soldier_f) fall on map during opening")
	check(rules.unit("soldier_b") != null and rules.unit("soldier_c") != null and rules.unit("garr") != null,
		"2 remaining green escorts + Garr remain ready for Turn 1")
	check(reyn.cell == Vector2i(8, 6) and reyn.hp == maxi(1, reyn.max_hp / 2),
		"Reyn lands from cliff leap at (8, 6) with half HP (%d/%d)" % [reyn.hp, reyn.max_hp])
	check(reyn.current_weapon.durability == sword_uses_before and reyn.exp == 0,
		"Reyn scripted crit preserves weapon durability and 0 EXP")
	check(vera.cell == Vector2i(5, 5),
		"Vera finishes west trail descent at (5, 5)")
	check(rules.unit("bandit_intro") == null and rules.unit("boss") != null and rules.unit("soldier_a") != null,
		"BanditIntro is slain & removed while regular enemies remain ready")

	l1.free()
	await get_tree().process_frame
	Global.map_battle_enabled = prev_map_battle


func _test_garr_carryover_ch2_and_ch3() -> void:
	print("=== 3. Garr Carryover & Oren Story Beats in Ch2 & Ch3 ===")
	var l2: Node2D = load(SNAPSHOT.CHAPTERS.level_2.scene).instantiate()
	l2.set_script(QUIET_STORY)
	l2.chapter = 2
	add_child(l2)
	await get_tree().process_frame
	var garr2: Unit = l2.rules.unit("garr")
	check(garr2 != null and garr2.team == 0, "Ch2 deploys Garr when recruited in Ch1")
	check(l2.get_ending_dialogue().lines.any(func(line): return line.speaker == "加尔"),
		"Ch2 ending includes Garr asking Isar about Oren")
	await l2._prepare_chapter_clear()
	var l3_save := SNAPSHOT.next_chapter(l2)
	l2.queue_free()
	await get_tree().process_frame

	SaveManager.activate_game_data(l3_save)
	var l3: Node2D = load(SNAPSHOT.CHAPTERS.level_3.scene).instantiate()
	l3.set_script(QUIET_STORY)
	l3.chapter = 3
	add_child(l3)
	await get_tree().process_frame
	var garr3: Unit = l3.rules.unit("garr")
	check(garr3 != null and garr3.team == 0, "Ch3 deploys Garr when recruited in Ch1")
	check(l3.get_opening_dialogue().lines.any(func(line): return line.speaker == "加尔"),
		"Ch3 opening includes Garr recognizing Oren")
	check(l3.get_ending_dialogue().lines.any(func(line): return line.speaker == "加尔"),
		"Ch3 ending includes Garr's farewell tribute to Oren")
	l3.queue_free()
	await get_tree().process_frame

	# 无招募记录直接进第 2 章：不应凭空出现加尔，也不播加尔对白
	SaveManager.activate_game_data({})
	var l2_clean: Node2D = load(SNAPSHOT.CHAPTERS.level_2.scene).instantiate()
	l2_clean.set_script(QUIET_STORY)
	l2_clean.chapter = 2
	add_child(l2_clean)
	await get_tree().process_frame
	check(l2_clean.rules.unit("garr") == null, "Standalone Ch2 does not spawn Garr without Ch1 recruit")
	check(not l2_clean.get_ending_dialogue().lines.any(func(line): return line.speaker == "加尔"),
		"Standalone Ch2 omits Garr dialogue lines cleanly")
	l2_clean.queue_free()
	await get_tree().process_frame
