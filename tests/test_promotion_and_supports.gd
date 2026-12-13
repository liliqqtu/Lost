extends "res://tests/test_case.gd"

## 验证阶段一与阶段二全部核心交付：
## 1. 支援剧情与阶段锁（忒×伊萨尔、忒×艾莲、忒×赛琳）、双线 A 级分歧台词、96×80 半身像与嘴型帧、好感相性加成
## 2. Levin64 男游牧骑兵 + 游侠弓系战斗帧 / 地图帧 / 职业卡 / UI 生成底图加载与动画完整性
## 3. 转职选择 UI 键盘交互（分支切换 + 二次确认）→ 转职仪式（闪白蜕变 + 亮相动作 + GradeUp/+N）→ 强制整备换装 → 单次刷新行动权
## 4. 游侠线（求索/断弦2-4/弓S）与游牧骑兵线（保留仿徨/剑B获赠钢剑/弓1-2）数值规则、满包进运输队、SaveCodec 跨章持久化

const QUIET_CHAPTER := preload("res://tests/test_story_campaign.gd").QuietChapter
const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const TE_SCENE := preload("res://scene/character/units/player_team/te/te.tscn")
const CHAPTER_DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const SAVE_CODEC := preload("res://scripts/save_codec.gd")

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
		print("  [FAIL] " + msg)
	else:
		print("  [OK] " + msg)


func _ready() -> void:
	await _test_supports_and_portraits()
	_test_promotion_assets_and_resources()
	await _test_interactive_ranger_promotion_in_level()
	await _test_nomad_trooper_promotion_convoy_and_persistence()
	SupportStore.reset_state()
	SaveManager.activate_game_data({})
	print("PROMOTION_AND_SUPPORTS: %d failures" % failures)
	quit(1 if failures else 0)


func _send_action(bm: BattleManager, action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	bm.handle_input(ev)


func _has_skill(u: Unit, id: StringName) -> bool:
	for s in u.get_all_active_skills():
		if s != null and s.skill_id == id:
			return true
	return false


func _test_supports_and_portraits() -> void:
	print("=== 1. Support Dialogues, Stage Locks & Portraits ===")
	SupportStore.reset_state()

	var p_isar := SupportStore.find_pair("忒", "伊萨尔")
	var p_elaine := SupportStore.find_pair("忒", "艾莲")
	var p_celine := SupportStore.find_pair("忒", "赛琳")
	check(p_isar != null and p_elaine != null and p_celine != null,
		"SupportStore registers te_isar, te_elaine, and te_celine pairs")

	var elaine_cls := load("res://data/class_data/elaine.tres") as ClassData
	check(elaine_cls != null and elaine_cls.affinity != null and elaine_cls.affinity.affinity_name == "风",
		"Elaine ClassData uses Wind affinity")
	check(p_elaine.affinity_of("艾莲") != null and p_elaine.affinity_of("艾莲").affinity_name == "风",
		"te_elaine resolves Elaine affinity as Wind")
	check(p_celine.affinity_of("赛琳") != null and p_celine.affinity_of("赛琳").affinity_name == "冰",
		"te_celine resolves Celine affinity as Ice")

	# 艾莲 C 无锁；B 需 isar_left_once；A 需 te_ch12_promoted 且按路线分歧
	SupportStore.add_points("忒", "艾莲", 1)
	check(SupportStore.can_level_up("忒", "艾莲"), "te_elaine C unlocked at 1 pt")
	check(SupportStore.level_up("忒", "艾莲"), "te_elaine levels up to C")

	SupportStore.add_points("忒", "艾莲", 1)
	check(not SupportStore.can_level_up("忒", "艾莲"),
		"te_elaine B gated when story flag isar_left_once is false")
	SupportStore.set_story_flags({"isar_left_once": true})
	check(SupportStore.can_level_up("忒", "艾莲"),
		"te_elaine B unlocks after isar_left_once is set")
	check(SupportStore.level_up("忒", "艾莲"), "te_elaine levels up to B")

	SupportStore.add_points("忒", "艾莲", 1)
	check(not SupportStore.can_level_up("忒", "艾莲"),
		"te_elaine A gated before te_ch12_promoted")

	# 赛琳 C/B 无前置锁；A 需 te_ch12_promoted
	SupportStore.add_points("忒", "赛琳", 3)
	check(SupportStore.level_up("忒", "赛琳"), "te_celine levels up to C")
	check(SupportStore.level_up("忒", "赛琳"), "te_celine levels up to B")
	check(not SupportStore.can_level_up("忒", "赛琳"),
		"te_celine A gated before te_ch12_promoted")

	# 伊萨尔 C/B 无前置锁；A 需 isar_left_once + te_ch12_promoted
	SupportStore.add_points("忒", "伊萨尔", 3)
	check(SupportStore.level_up("忒", "伊萨尔") and SupportStore.level_up("忒", "伊萨尔"),
		"te_isar levels up C and B freely")
	check(not SupportStore.can_level_up("忒", "伊萨尔"),
		"te_isar A gated before te_ch12_promoted")

	SupportStore.set_story_flags({
		"isar_left_once": true,
		"te_ch12_promoted": true,
		"te_promotion_route": UnitPromotion.ROUTE_RANGER,
	})
	check(SupportStore.can_level_up("忒", "艾莲")
			and SupportStore.can_level_up("忒", "赛琳")
			and SupportStore.can_level_up("忒", "伊萨尔"),
		"All three support A ranks unlock after te_ch12_promoted")

	for pair_info in [[p_elaine, "te_elaine"], [p_celine, "te_celine"], [p_isar, "te_isar"]]:
		var pr: SupportPair = pair_info[0]
		var pname: String = pair_info[1]
		var r_lines := pr.lines_for_level(3, {"te_promotion_route": UnitPromotion.ROUTE_RANGER})
		var n_lines := pr.lines_for_level(3, {"te_promotion_route": UnitPromotion.ROUTE_NOMAD_TROOPER})
		check(not r_lines.is_empty() and not n_lines.is_empty(),
			"%s has non-empty route-specific A lines" % pname)
		check(str(r_lines) != str(n_lines),
			"%s Ranger and Nomad Trooper A dialogues diverge cleanly" % pname)

	for speaker in ["忒", "艾莲", "赛琳", "伊萨尔"]:
		var tex := CHAPTER_DIALOGUE.load_portrait_texture(speaker)
		check(tex != null and int(tex.get_size().x) == 96 and int(tex.get_size().y) == 80,
			"Portrait '%s' resolves as 96x80 AtlasTexture" % speaker)
	var elaine_tex := CHAPTER_DIALOGUE.load_portrait_texture("艾莲")
	var mouths: Array = elaine_tex.get_meta("story_mouth_frames", []) if elaine_tex != null else []
	check(mouths.size() == 2, "Elaine portrait generates 2 speaking mouth frames")
	await get_tree().process_frame


func _test_promotion_assets_and_resources() -> void:
	print("=== 2. Promotion Art Assets & SpriteFrames ===")
	var select_bg := load("res://assets/graphics/UI/promotion_select_bg.png") as Texture2D
	var ceremony_bg := load("res://assets/graphics/UI/promotion_ceremony_bg.png") as Texture2D
	check(select_bg != null and select_bg.get_size() == Vector2(240, 160),
		"promotion_select_bg.png loads as 240x160 Texture2D")
	check(ceremony_bg != null and ceremony_bg.get_size() == Vector2(240, 160),
		"promotion_ceremony_bg.png loads as 240x160 Texture2D")

	var nomad_frames := load(UnitPromotion.NOMAD_TROOPER_BATTLE_FRAMES) as SpriteFrames
	check(nomad_frames != null, "Nomad_Trooper_M_frames.tres loads cleanly")
	var required_nomad := [
		&"sword", &"sword_crit", &"sword_ranged", &"sword_ranged_crit", &"sword_dodge", &"sword_idle", &"sword_miss",
		&"bow", &"bow_crit", &"bow_ranged", &"bow_ranged_crit", &"bow_dodge", &"bow_idle", &"bow_miss",
	]
	for anim in required_nomad:
		check(nomad_frames.has_animation(anim) and nomad_frames.get_frame_count(anim) > 0,
			"Nomad_Trooper_M has animation %s" % String(anim))
	check(not nomad_frames.get_animation_loop(&"bow") and not nomad_frames.get_animation_loop(&"sword"),
		"Nomad_Trooper_M attack animations do not loop endlessly")

	var ranger_frames := load(UnitPromotion.RANGER_BATTLE_FRAMES) as SpriteFrames
	check(ranger_frames != null, "Ranger_M_frames.tres loads cleanly")
	for anim in [&"sword", &"sword_idle", &"bow", &"bow_crit", &"bow_ranged", &"bow_ranged_crit", &"bow_dodge", &"bow_idle", &"bow_miss"]:
		check(ranger_frames.has_animation(anim) and ranger_frames.get_frame_count(anim) > 0,
			"Ranger_M has animation %s" % String(anim))
	check(not ranger_frames.get_animation_loop(&"bow"),
		"Ranger_M bow attack animation is non-looping")

	var nomad_map := load(UnitPromotion.NOMAD_TROOPER_MAP_FRAMES) as SpriteFrames
	check(nomad_map != null, "Nomad_Trooper_M_map_sprite.tres loads")
	for anim in [&"idle", &"idle_selected", &"move_up", &"move_down", &"move_left"]:
		check(nomad_map.has_animation(anim) and nomad_map.get_frame_count(anim) > 0,
			"Nomad_Trooper_M map sprite has %s" % String(anim))

	var r_cls := load(UnitPromotion.RANGER_CLASS_PATH) as ClassData
	var n_cls := load(UnitPromotion.NOMAD_TROOPER_CLASS_PATH) as ClassData
	check(r_cls != null and r_cls.job_name == "游侠" and r_cls.is_promoted and r_cls.mount_type == 1,
		"ranger_te.tres configures promoted mounted 游侠")
	check(n_cls != null and n_cls.job_name == "游牧骑兵" and n_cls.is_promoted and n_cls.mount_type == 1,
		"nomad_trooper_m.tres configures promoted mounted 游牧骑兵")


func _launch_promo(lv, unit: Unit, out: Array) -> void:
	out[1] = await lv.battle_manager.promotion.run_branch_promotion(
		unit,
		UnitPromotion.get_te_branches(),
		lv.story_flags,
		{"time_scale": 30.0, "open_equip_menu": true}
	)
	out[0] = true


func _test_interactive_ranger_promotion_in_level() -> void:
	print("=== 3. Interactive UI Promotion Flow (Ranger Path) ===")
	SaveManager.activate_game_data({})
	var scene := load(SNAPSHOT.CHAPTERS["level_16"].scene) as PackedScene
	var instance := scene.instantiate()
	instance.set_script(QUIET_CHAPTER)
	var lv := instance as QUIET_CHAPTER
	lv.chapter = 16
	add_child(lv)
	await get_tree().process_frame

	var bm: BattleManager = lv.battle_manager
	bm.interaction.talk_scene = null
	var te: Unit = lv.rules.unit("te")
	check(te != null and bm.promotion != null and bm.promotion.promotion_select != null and bm.promotion.promotion_ceremony != null,
		"Level wires BattlePromotion UI onto CanvasLayer")

	te.has_acted = true
	te.canto_remaining = 4
	te.apply_grayscale()
	var old_hp := te.max_hp
	var old_str := te.str
	var old_skl := te.skl
	var old_spd := te.spd
	var old_def := te.def_h
	var old_res := te.res

	var promo_done := [false, {}]
	_launch_promo(lv, te, promo_done)

	while bm.state != BattleManager.State.PROMOTION:
		await get_tree().process_frame

	var panel: PromotionSelectPanel = bm.promotion.promotion_select
	check(panel.visible and panel._selected == 0, "PromotionSelectPanel opens focused on Ranger branch")
	_send_action(bm, &"ui_right")
	check(panel._selected == 1, "ui_right switches selection to Nomad Trooper")
	_send_action(bm, &"ui_left")
	check(panel._selected == 0, "ui_left returns selection to Ranger")
	_send_action(bm, &"yes")
	check(panel._confirming and panel._confirm_idx == 1,
		"Confirm modal defaults to Cancel to prevent accidental confirmation")
	_send_action(bm, &"ui_left")
	check(panel._confirm_idx == 0, "ui_left moves confirm cursor to Confirm")
	_send_action(bm, &"yes")

	# 等待转职仪式及 GradeUp/+N 演出播完并弹出强制整备换装界面
	while bm.state != BattleManager.State.ITEM_MENU and not promo_done[0]:
		await get_tree().process_frame
	check(bm.state == BattleManager.State.ITEM_MENU and bm.commands.item_menu._panel.visible,
		"Post-promotion opens forced ItemMenu equip check")
	_send_action(bm, &"no")

	while not promo_done[0]:
		await get_tree().process_frame

	var result: Dictionary = promo_done[1]
	check(result.get("ok", false) and result.get("route_id", "") == UnitPromotion.ROUTE_RANGER,
		"Ranger promotion completes cleanly")
	check(te.class_data.job_name == "游侠" and te.class_data.is_promoted and te.lv == 1,
		"Te promotes to Lv 1 游侠")
	check(te.max_hp == old_hp + 3 and te.str == old_str + 2 and te.skl == old_skl + 2
			and te.spd == old_spd + 2 and te.def_h == old_def + 2 and te.res == old_res + 2
			and te.get_effective_move() >= 8,
		"Ranger applies promotion stat gains and >= 8 Move")
	check(te.rank_bow == Weapon.WeaponRank.S, "Ranger unlocks S Bow rank")
	check(not _has_skill(te, &"lost") and _has_skill(te, &"seek"),
		"Ranger replaces lost with seek skill")

	var snapped := load(UnitPromotion.SNAPPED_BOW_PATH) as Weapon
	check(te.get_range_for_weapon(snapped) == {"min": 2, "max": 4},
		"Ranger + Seek extends Snapped String Bow range to 2-4")
	check(not te.has_acted and te.canto_remaining == 0 and bm.state == BattleManager.State.CURSOR,
		"Promotion clears residual canto and refreshes Te action once, restoring CURSOR state")
	check(lv.story_flags.get("te_ch12_promoted", false) and lv.story_flags.get("te_seek_awakened", false),
		"Ranger promotion records story flags te_ch12_promoted and te_seek_awakened")

	# Turn 3 check in Frostmarch chapter with talk_scene == null must never stall headless runs
	await lv.rules.on_player_turn(3)
	check(bm.state == BattleManager.State.CURSOR,
		"Ch16 Turn 3 rule completes non-blockingly when already promoted / headless")

	lv.queue_free()
	await get_tree().process_frame


func _test_nomad_trooper_promotion_convoy_and_persistence() -> void:
	print("=== 4. Nomad Trooper Route, Convoy Overflow & SaveCodec Persistence ===")
	ConvoyStore.items.clear()
	SupportStore.reset_state()

	var te := TE_SCENE.instantiate() as Unit
	add_child(te)
	await get_tree().process_frame
	for it in te.inventory.duplicate():
		te.remove_item(it)
	var iron_bow := load("res://data/items/weapon_iron_bow.tres").duplicate() as Item
	check(te.add_item(iron_bow), "Seeded clean Te inventory with Iron Bow")

	var flags := {}
	var res := UnitPromotion.promote(te, UnitPromotion.ROUTE_NOMAD_TROOPER, flags, true)
	check(res.get("ok", false), "Nomad Trooper promotion succeeds")
	check(te.class_data.job_name == "游牧骑兵" and te.lv == 1 and te.rank_sword == Weapon.WeaponRank.B
			and te.rank_bow == Weapon.WeaponRank.S,
		"Nomad Trooper gets Swords B, Bows S, Lv 1")
	check(_has_skill(te, &"lost") and not _has_skill(te, &"seek"),
		"Nomad Trooper retains lost skill and does not gain seek")

	var steel_sword: Item = null
	var snapped: Weapon = null
	for it in te.inventory:
		if it.display_name == "钢剑" or it.item_id == &"steel_sword":
			steel_sword = it
		elif it.item_id == &"snapped_string_bow":
			snapped = it as Weapon
	check(steel_sword != null and te.can_equip(steel_sword),
		"Nomad Trooper receives and can equip Steel Sword")
	check(snapped != null and te.get_range_for_weapon(snapped) == {"min": 1, "max": 2},
		"Nomad Trooper + lost compresses Snapped String Bow to range 1-2")
	check(te.battle_frames.resource_path == UnitPromotion.NOMAD_TROOPER_BATTLE_FRAMES,
		"Nomad Trooper switches battle_frames to Levin64 Nomad_Trooper_M")
	var te_ms := te.get_node_or_null("MapSprite2D") as AnimatedSprite2D
	check(te_ms != null and te_ms.sprite_frames.resource_path == UnitPromotion.NOMAD_TROOPER_MAP_FRAMES,
		"Nomad Trooper switches MapSprite2D to Nomad_Trooper_M_map_sprite")

	# 序列化与跨章还原测试（SaveCodec）
	var saved_state: Dictionary = SAVE_CODEC.unit_state(te)
	var te_restored := TE_SCENE.instantiate() as Unit
	add_child(te_restored)
	await get_tree().process_frame
	SAVE_CODEC.apply_unit(te_restored, saved_state)
	check(te_restored.class_data.job_name == "游牧骑兵" and te_restored.rank_sword == Weapon.WeaponRank.B,
		"SaveCodec preserves promoted class and Sword rank across save/load")
	var restored_ms := te_restored.get_node_or_null("MapSprite2D") as AnimatedSprite2D
	check(restored_ms != null and restored_ms.sprite_frames.resource_path == UnitPromotion.NOMAD_TROOPER_MAP_FRAMES,
		"SaveCodec restores promoted map_frames across chapter transition")
	check(te_restored.battle_frames.resource_path == UnitPromotion.NOMAD_TROOPER_BATTLE_FRAMES,
		"SaveCodec restores promoted battle_frames across chapter transition")
	check(_has_skill(te_restored, &"lost"), "SaveCodec preserves retained lost personal skill")

	# 满包溢出进运输队验证
	var te_full := TE_SCENE.instantiate() as Unit
	add_child(te_full)
	await get_tree().process_frame
	for _i in Unit.BAG_LIMIT:
		te_full.add_item((load("res://data/items/weapon_iron_bow.tres") as Item).duplicate())
	var convoy_before := ConvoyStore.get_current_items()
	var full_res := UnitPromotion.promote(te_full, UnitPromotion.ROUTE_NOMAD_TROOPER, {}, true)
	check(full_res.get("ok", false) and ConvoyStore.get_current_items() >= convoy_before + 1,
		"Full inventory sends promotion steel sword overflow safely into ConvoyStore")

	te.queue_free()
	te_restored.queue_free()
	te_full.queue_free()
	await get_tree().process_frame
