extends "res://tests/test_case.gd"

const SCENE := preload("res://scene/ui/chapter_title.tscn")
const ChapterTitleScript := preload("res://scene/ui/chapter_title.gd")
const PREVIEW_DIR := "C:/Users/明耀寒玥/.gemini/antigravity/brain/6a7807d3-fc79-40be-b050-d5f86aed01b7/scratch/chapter_title_preview"

class QuietPrologue extends "res://scene/level/level_0/level_0.gd":
	func _start_level_flow() -> void:
		pass

class QuietCh1 extends "res://scene/level/level_1/level_1.gd":
	func _start_level_flow() -> void:
		pass

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: ", msg)
	else:
		failures += 1
		push_error("FAIL: " + msg)


func _ready() -> void:
	var bgm_path := AudioCatalog.path_for(AudioCatalog.BGM_CHAPTER_OPENING)
	check(bgm_path != "" and ResourceLoader.exists(bgm_path), "BGM_CHAPTER_OPENING exists: %s" % bgm_path)

	var node := SCENE.instantiate() as ChapterTitleScript
	check(node != null, "chapter_title.tscn instantiates as ChapterTitle")
	if node == null:
		quit(1)
		return
	node.auto_play_on_ready = false
	add_child(node)
	check(node._chapter_label.text == "序章", "default chapter_text is 序章")
	check(node._title_label.text == "一寸之遥的呼吸", "default title_text is 一寸之遥的呼吸")
	check(node._mural_a.texture != null, "mural texture loaded")
	check(node._top_rune_a.texture != null, "rune strip texture loaded")
	check(node._banner_ornament.texture != null, "banner ornament texture loaded")
	check(node._cyan_orb.texture != null and node._magenta_orb.texture != null, "orb textures loaded")
	check(node._shockwave_mask.material is ShaderMaterial, "shockwave shader bound")
	check(node._cloud_overlay.material is ShaderMaterial, "cloud shader bound")

	var finished_flag := [false]
	node.finished.connect(func() -> void: finished_flag[0] = true)
	node.play("序章", "一寸之遥的呼吸")

	DirAccess.make_dir_recursive_absolute(PREVIEW_DIR)
	# Sample key frames along the 7.5s timeline and verify shader/state progression
	await _sample(node, 0.75, "preview_01_orbs.png")
	check(node._orb_layer.visible, "orbs visible during spiral phase (t=0.75s)")

	await _sample(node, 1.58, "preview_02_shockwave.png")
	var mat := node._shockwave_mask.material as ShaderMaterial
	check(float(mat.get_shader_parameter("progress")) > 0.2, "shockwave expands after impact (t=1.58s)")

	await _sample(node, 3.20, "preview_03_title.png")
	check(node._banner_ornament.modulate.a >= 0.99, "ornament frame fully revealed at hold phase")

	await _sample(node, 7.60, "preview_04_fadeout.png")
	check(finished_flag[0], "finished signal emitted after ~7.5s")

	node.queue_free()
	await get_tree().process_frame

	await _test_level_integration()
	quit(1 if failures > 0 else 0)


func _test_level_integration() -> void:
	for ch in 25:
		var info := ChapterTitleScript.info_for_chapter(ch)
		check(not str(info.get("chapter", "")).is_empty() and not str(info.get("title", "")).is_empty(),
			"info_for_chapter(%d) resolves non-empty label and title" % ch)
	var ch0 := ChapterTitleScript.info_for_chapter(0)
	check(ch0.get("chapter") == "序章" and ch0.get("title") == "一寸之遥的呼吸", "chapter 0 title matches")
	var ch1 := ChapterTitleScript.info_for_chapter(1)
	check(ch1.get("chapter") == "第一章" and ch1.get("title") == "向崖底纵越之人", "chapter 1 title matches")
	var ch24 := ChapterTitleScript.info_for_chapter(24)
	check(ch24.get("chapter") == "终章" and ch24.get("title") == "换夜的人来了", "chapter 24 title matches")

	var prev_dir := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/chapter_title_test"
	SaveManager.start_new_game(1)

	# 0. 新游戏进入 level_0 时应弹出 序章 / 一寸之遥的呼吸
	var real_lvl0 := (load("res://scene/level/level_0/level_0.tscn") as PackedScene).instantiate()
	add_child(real_lvl0)
	await get_tree().process_frame
	var ch0_title := _find_chapter_title(real_lvl0)
	check(ch0_title != null and ch0_title.chapter_text == "序章" and ch0_title.title_text == "一寸之遥的呼吸",
		"new game entering level_0 plays 序章 / 一寸之遥的呼吸")
	real_lvl0.free()
	await get_tree().process_frame

	# 1. 新章进入 level_2（继承 Level._start_level_flow）时应弹出章节标题
	var lvl2 := (load("res://scene/level/level_2/level_2.tscn") as PackedScene).instantiate()
	add_child(lvl2)
	await get_tree().process_frame
	var title_node := _find_chapter_title(lvl2)
	check(title_node != null, "level_2 spawns ChapterTitle on new chapter start")
	if title_node != null:
		check(title_node.chapter_text == "第二章" and title_node.title_text == "风缘花亭",
			"level_2 displays 第二章 / 风缘花亭")
		check(lvl2._playing_chapter_title and lvl2.battle_manager.state == BattleManager.State.EVENT,
			"level blocks battle input while ChapterTitle plays")
		title_node._elapsed = 0.5
		title_node._trigger_skip()
		await _wait_title_done(lvl2)
		check(_find_chapter_title(lvl2) == null and not lvl2._playing_chapter_title,
			"ChapterTitle frees cleanly after completion")
	lvl2.free()
	await get_tree().process_frame

	# 2. 跳过通关存档并推进到 level_1 时，仍应弹出第一章标题。
	var lvl0 := (load("res://scene/level/level_0/level_0.tscn") as PackedScene).instantiate()
	lvl0.set_script(QuietPrologue)
	add_child(lvl0)
	await get_tree().process_frame
	SaveManager.advance_chapter(lvl0)
	lvl0.free()
	await get_tree().process_frame

	var lvl1 := (load("res://scene/level/level_1/level_1.tscn") as PackedScene).instantiate()
	add_child(lvl1)
	await get_tree().process_frame
	var ch1_title := _find_chapter_title(lvl1)
	check(ch1_title != null and ch1_title.chapter_text == "第一章" and ch1_title.title_text == "向崖底纵越之人",
		"chapter_start save entering level_1 plays 第一章 / 向崖底纵越之人")
	lvl1.free()
	await get_tree().process_frame

	# 3. 章中战斗存档读档（save_kind == battle）不应再播章节标题
	SaveManager.start_new_game(1)
	var battle_lvl := (load("res://scene/level/level_1/level_1.tscn") as PackedScene).instantiate()
	battle_lvl.set_script(QuietCh1)
	add_child(battle_lvl)
	await get_tree().process_frame
	battle_lvl.battle_manager.state = BattleManager.State.CURSOR
	check(battle_lvl.system_ui.save_game(), "mid-chapter battle save succeeds")
	battle_lvl.free()
	await get_tree().process_frame

	var loaded := SaveManager.load_from_slot(1)
	SaveManager.activate_game_data(loaded)
	var resumed_lvl := (load("res://scene/level/level_1/level_1.tscn") as PackedScene).instantiate()
	add_child(resumed_lvl)
	await get_tree().process_frame
	check(_find_chapter_title(resumed_lvl) == null and not resumed_lvl._playing_chapter_title,
		"resuming mid-chapter battle save skips ChapterTitle")
	resumed_lvl.queue_free()
	await get_tree().process_frame
	SaveManagerClass.storage_directory = prev_dir


func _find_chapter_title(level: Node) -> ChapterTitleScript:
	for child in level.get_children():
		if child is ChapterTitleScript:
			return child as ChapterTitleScript
	return null


func _wait_title_done(level: Node) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline and level._playing_chapter_title:
		await get_tree().process_frame
	await get_tree().process_frame


func _sample(node: ChapterTitleScript, target_t: float, filename: String) -> void:
	while node._elapsed < target_t and not node._completed:
		node._process(0.05)
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(PREVIEW_DIR + "/" + filename)
