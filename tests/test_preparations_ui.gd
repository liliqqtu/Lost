extends "res://tests/test_case.gd"

const LEVEL_2_SCENE := preload("res://scene/level/level_2/level_2.tscn")
const MIKO_SCENE := preload("res://scene/character/units/player_team/miko/miko.tscn")
const PREVIEW_DIR := "C:/Users/明耀寒玥/.gemini/antigravity/brain/6a7807d3-fc79-40be-b050-d5f86aed01b7/scratch/prep_preview"

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: ", msg)
	else:
		failures += 1
		push_error("FAIL: " + msg)


func _press(action: StringName) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev


func _send_input(target: Object, action: StringName) -> void:
	target.handle_input(_press(action))
	await get_tree().process_frame


func _capture(filename: String) -> void:
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(PREVIEW_DIR + "/" + filename)


func _find_prep_screen(level: Node) -> PrepScreen:
	for child in level.get_children():
		if child is PrepScreen:
			return child as PrepScreen
	return null


func _find_unit(roster_service: PrepRosterService, uid: StringName) -> Unit:
	for u in roster_service.get_roster():
		if u.unit_id == uid:
			return u
	return null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var prev_dir := SaveManagerClass.storage_directory
	var prev_slot := SaveManager.current_slot
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/test_prep_ui"
	SaveManager.activate_game_data({})
	SaveManager.party_funds["gold"] = 3000
	ConvoyStore.reset_state([])
	SupportStore.reset_state({})

	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(PREVIEW_DIR)

	# 1. 启动真实第 2 章：验证先开场剧情，后进战前准备
	var level := LEVEL_2_SCENE.instantiate() as Level
	level.play_chapter_title_on_start = false
	add_child(level)

	var talk_deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < talk_deadline and (level.talk_scene == null or not level.talk_scene.visible) and not level._in_preparations:
		await get_tree().process_frame
	check(not level._in_preparations, "opening dialogue runs before preparations")
	var prep_deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < prep_deadline and not level._in_preparations:
		if level.talk_scene != null and level.talk_scene.visible:
			level.talk_scene.handle_input(_press("start"))
		await get_tree().process_frame
	var prep := _find_prep_screen(level)
	check(level._in_preparations and prep != null and prep.visible, "Chapter 2 enters PrepScreen after opening dialogue")
	if prep == null:
		SaveManagerClass.storage_directory = prev_dir
		SaveManager.current_slot = prev_slot
		quit(1)
		return

	check(level.battle_manager.state == BattleManager.State.PREPARATIONS, "BattleManager state is PREPARATIONS")
	check(AudioManager._bgm.current.stream != null and AudioManager._bgm.current.stream.resource_path == AudioCatalog.path_for(AudioCatalog.BGM_PREPARATIONS), "Prep BGM active on PrepScreen enter")
	check(prep._screen == PrepScreen.Screen.MAIN, "Starts on PrepScreen MAIN menu")
	await _capture("01_main.png")

	# 2. 人物选择界面（含强迫出击、上下阵与 R 详情）
	await _send_input(prep, "yes")
	check(prep._screen == PrepScreen.Screen.UNIT_SELECT, "Enters 人物选择")
	await _capture("02_unit_select.png")

	var roster: Array[Unit] = prep._roster_service.get_roster()
	check(roster.size() >= 2, "Chapter 2 has >= 2 roster units")
	var te: Unit = _find_unit(prep._roster_service, &"te")
	var second_unit: Unit = roster[1]
	check(te != null and prep._roster_service.is_forced(te), "主角忒强迫出击")
	await _send_input(prep, "yes") # 试图取消忒 -> 应被拒绝
	check(prep._roster_service.is_deployed(te), "Forced unit 忒 cannot be benched")
	await _send_input(prep, "ui_right")
	await _send_input(prep, "yes") # 取消第 2 人出击
	check(not prep._roster_service.is_deployed(second_unit), "Non-forced unit can be benched")
	check(prep._roster_service.get_remaining_slots() >= 1, "Remaining deploy slot increments on bench")
	await _capture("02b_unit_select_benched.png")
	await _send_input(prep, "yes") # 恢复第 2 人出击
	check(prep._roster_service.is_deployed(second_unit), "Benched unit can be re-deployed")

	await _send_input(prep, "R")
	check(prep._overlay == PrepScreen.Overlay.UNIT_INFO, "R opens UnitInfoPanel in 人物选择")
	await _capture("02c_unit_info.png")
	await _send_input(prep, "no")
	check(prep._overlay == PrepScreen.Overlay.NONE, "B closes UnitInfoPanel")
	await _send_input(prep, "no")
	check(prep._screen == PrepScreen.Screen.MAIN, "B returns to MAIN menu")

	# 3. 准备测试道具并进入物品整理
	var robe := (load("res://data/items/fe8/angelic_robe.tres") as Item).duplicate(true) as Item
	var vuln := (load("res://data/items/fe8/vulnerary.tres") as Item).duplicate(true) as Item
	var iron_sword_tpl := load("res://data/items/fe8/iron_sword.tres") as Item
	var iron_lance_tpl := load("res://data/items/fe8/iron_lance.tres") as Item
	te.add_item(robe)
	te.add_item(vuln)
	second_unit.add_item(iron_sword_tpl.duplicate(true) as Item)
	ConvoyStore.add(iron_lance_tpl.duplicate(true) as Item)

	await _send_input(prep, "ui_down")
	await _send_input(prep, "yes")
	check(prep._screen == PrepScreen.Screen.ITEM_HUB, "Enters 物品整理")
	await _capture("03_item_hub_pick.png")

	await _send_input(prep, "yes") # 选忒 -> 2x3 动作菜单
	check(prep._item_hub._mode == PrepItemHub.Mode.ACTION_GRID, "Selecting unit opens 2x3 action grid")
	await _capture("04_item_hub_grid.png")

	# 3a. 测试“使用”：禁伤药、可用能力药
	await _send_input(prep, "ui_down") # 格2: 使用
	await _send_input(prep, "yes")
	check(prep._item_hub._mode == PrepItemHub.Mode.USE_BAG, "Enters USE_BAG mode")
	var vuln_idx := te.inventory.find(vuln)
	for _i in vuln_idx:
		await _send_input(prep, "ui_down")
	await _capture("04b_item_use_bag.png")
	var bag_before_vuln := te.inventory.size()
	await _send_input(prep, "yes")
	check(te.inventory.size() == bag_before_vuln and te.inventory.has(vuln), "Vulnerary is blocked in preparations")

	var robe_idx := te.inventory.find(robe)
	var hp_before := te.max_hp
	while prep._item_hub._bag_index != robe_idx:
		await _send_input(prep, "ui_down")
	await _send_input(prep, "yes")
	check(te.max_hp > hp_before and not te.inventory.has(robe), "Angelic Robe increases max_hp and is consumed")
	await _send_input(prep, "no") # 回到动作菜单

	# 3b. 测试“列表”：全员与运输队物品总览 + 点击同伴物品直接进入 TradeMenu
	# 当前 _action_index == 2 ("使用")，上右 -> index 1 ("列表")
	await _send_input(prep, "ui_up")
	await _send_input(prep, "ui_right")
	await _send_input(prep, "yes")
	check(prep._item_hub._mode == PrepItemHub.Mode.GLOBAL_LIST, "Opens 列表 global item overview")
	await _capture("05_item_list.png")

	var list_panel: PrepItemList = prep._item_hub._item_list
	var unit_entry_idx := -1
	for idx in list_panel._entries.size():
		var e: Dictionary = list_panel._entries[idx]
		if e.owner_kind == &"unit" and e.owner_unit == second_unit:
			unit_entry_idx = idx
			break
	check(unit_entry_idx >= 0, "Global list contains other unit's item")
	if unit_entry_idx >= 0:
		var g1 := 0
		while list_panel._row_index != unit_entry_idx and g1 < 40:
			g1 += 1
			await _send_input(prep, "ui_down")
		await _send_input(prep, "yes")
		check(prep._overlay == PrepScreen.Overlay.TRADE, "Selecting another unit's item in 列表 opens TradeMenu directly")
		await _capture("05b_item_list_trade.png")
		await _send_input(prep, "no")
		check(prep._overlay == PrepScreen.Overlay.NONE, "Closes TradeMenu back to 列表")

	# 选中运输队物品并直接取出（未满包），然后补满 5 格测试满包换位弹窗
	var convoy_entry_idx := -1
	for idx in list_panel._entries.size():
		if list_panel._entries[idx].owner_kind == &"convoy":
			convoy_entry_idx = idx
			break
	check(convoy_entry_idx >= 0, "Global list displays Convoy items")
	if convoy_entry_idx >= 0:
		var g2 := 0
		while list_panel._row_index != convoy_entry_idx and g2 < 40:
			g2 += 1
			await _send_input(prep, "ui_down")
		var inv_before := te.inventory.size()
		await _send_input(prep, "yes")
		check(te.inventory.size() == inv_before + 1, "Selecting Convoy item with bag < 5 takes item directly")

	ConvoyStore.add(iron_sword_tpl.duplicate(true) as Item)
	while te.inventory.size() < Unit.BAG_LIMIT:
		te.add_item(iron_sword_tpl.duplicate(true) as Item)
	list_panel.refresh()
	convoy_entry_idx = -1
	for idx in list_panel._entries.size():
		if list_panel._entries[idx].owner_kind == &"convoy":
			convoy_entry_idx = idx
			break
	if convoy_entry_idx >= 0:
		list_panel._row_index = convoy_entry_idx
		list_panel.refresh()
		await _send_input(prep, "yes")
		check(list_panel._swapping_bag, "Full bag triggers Convoy slot swap popup in 列表")
		await _capture("05c_item_list_swap.png")
		await _send_input(prep, "yes")
		check(not list_panel._swapping_bag and te.inventory.size() == Unit.BAG_LIMIT, "Completes Convoy slot swap cleanly")
	await _send_input(prep, "no") # 退出列表回到动作菜单

	# 3c. 测试“全寄存” (index 3 -> 当前在 1，ui_down 到达 3)
	await _send_input(prep, "ui_down")
	var convoy_before_store := ConvoyStore.items.size()
	var te_bag_count := te.inventory.size()
	await _send_input(prep, "yes")
	check(te.inventory.is_empty() and ConvoyStore.items.size() == convoy_before_store + te_bag_count, "全寄存 deposits entire bag to Convoy")

	# 3d. 测试“运输队” (index 4 -> 从 3 到 [0,2]: ui_down, ui_left)
	await _send_input(prep, "ui_down")
	await _send_input(prep, "ui_left")
	await _send_input(prep, "yes")
	check(prep._overlay == PrepScreen.Overlay.CONVOY, "Opens ConvoyPanel from action grid")
	await _capture("05d_convoy.png")
	await _send_input(prep, "no")
	check(prep._overlay == PrepScreen.Overlay.NONE, "Closes ConvoyPanel")
	# 给忒拿回一把武器以便后续战斗与位置测试
	te.add_item(iron_sword_tpl.duplicate(true) as Item)

	# 3e. 测试“武器店” (index 5 -> 从 4 右移) + 1.5 倍买入验证
	await _send_input(prep, "ui_right")
	await _send_input(prep, "yes")
	check(prep._overlay == PrepScreen.Overlay.SHOP, "Opens ShopPanel in preparations")
	await _send_input(prep, "start") # 跳过欢迎台词 -> MODE
	await _send_input(prep, "yes") # MODE "买入" -> BUY
	await _capture("06_shop_1_5x.png")
	var expected_price := ShopTransactions.new({}, null, ShopCatalog.PREP_PRICE_MULTIPLIER).get_buy_price(iron_sword_tpl)
	var gold_before := int(SaveManager.party_funds.get("gold", 0))
	await _send_input(prep, "yes") # BUY 第 1 件 (iron_sword) -> CONFIRM_BUY
	await _send_input(prep, "yes") # CONFIRM_BUY -> 扣款并回 DIALOGUE
	check(int(SaveManager.party_funds.get("gold", 0)) == gold_before - expected_price, "Prep shop deducts 1.5x buy price (%d)" % expected_price)
	await _send_input(prep, "start") # DIALOGUE -> BUY
	await _send_input(prep, "no") # BUY -> MODE
	await _send_input(prep, "no") # MODE -> 告别 DIALOGUE
	await _send_input(prep, "start") # 退出商店
	check(prep._overlay == PrepScreen.Overlay.NONE, "Closes ShopPanel back to action grid")

	# 3f. 测试“交换” (index 0 -> 从 5 回到 0: ui_up, ui_up, ui_left)
	await _send_input(prep, "ui_up")
	await _send_input(prep, "ui_up")
	await _send_input(prep, "ui_left")
	await _send_input(prep, "yes")
	check(prep._item_hub._mode == PrepItemHub.Mode.TRADE_TARGET_PICK, "交换 enters target selection")
	await _send_input(prep, "ui_right")
	await _send_input(prep, "yes")
	check(prep._overlay == PrepScreen.Overlay.TRADE, "Picking trade target opens TradeMenu")
	await _send_input(prep, "no")
	await _send_input(prep, "no") # ACTION_GRID -> UNIT_PICK
	await _send_input(prep, "no") # UNIT_PICK -> MAIN

	# 4. 测试 3 分支转职界面（Miko + Master Seal）
	var miko := MIKO_SCENE.instantiate() as Unit
	miko.lv = 10
	var seal := (load("res://data/items/fe8/master_seal.tres") as Item).duplicate(true) as Item
	miko.add_item(seal)
	prep._open_promotion(miko, seal)
	check(prep._overlay == PrepScreen.Overlay.PROMO_SELECT, "3-branch Master Seal opens PromotionSelectPanel")
	check(prep._promo_select._branches.size() == 3, "Miko Master Seal offers 3 branches")
	await _capture("12_promo_3way.png")
	await _send_input(prep, "ui_right")
	await _send_input(prep, "ui_right")
	check(prep._promo_select._selected == 2 and prep._promo_select._window_start == 1, "PromotionSelectPanel scrolls to 3rd branch cleanly")
	await _capture("12b_promo_3way_scrolled.png")
	await _send_input(prep, "no")
	check(prep._overlay == PrepScreen.Overlay.NONE, "Cancels PromotionSelectPanel")
	miko.queue_free()

	# 5. 测试“支援关系”界面与已解锁对话回放
	SupportStore.add_points("忒", "艾莲", 10)
	check(SupportStore.level_up("忒", "艾莲"), "Unlocked 忒×艾莲 C support for prep test")
	await _send_input(prep, "ui_down") # MAIN index 2: 支援关系
	await _send_input(prep, "yes")
	check(prep._screen == PrepScreen.Screen.SUPPORTS, "Enters 支援关系")
	await _capture("07_supports_grid.png")
	await _send_input(prep, "yes") # 选忒 -> 搭档列表
	check(prep._supports._mode == PrepSupports.Mode.PARTNER_LIST, "Enters support partner list")
	var elaine_row := -1
	for i in prep._supports._unit_entries.size():
		if prep._supports._unit_entries[i].partner == "艾莲":
			elaine_row = i
			break
	check(elaine_row >= 0, "艾莲 listed as Te support partner")
	if elaine_row >= 0:
		var g3 := 0
		while prep._supports._partner_index != elaine_row and g3 < 20:
			g3 += 1
			await _send_input(prep, "ui_down")
	await _capture("08_supports_partners.png")
	await _send_input(prep, "yes") # 回放 C 级对话
	check(prep._overlay == PrepScreen.Overlay.TALK, "Unlocked support rank replays in Talk overlay")
	await _capture("08b_supports_replay.png")
	await _send_input(prep, "start")
	check(prep._overlay == PrepScreen.Overlay.NONE, "Finishes support replay back to PrepSupports")
	await _send_input(prep, "no")
	await _send_input(prep, "no") # 回到 MAIN

	# 6. 测试“进入地图”（仅 3 项：查看地图 / 交换位置 / 记录）、浏览、交换位置、保存存档
	check(PrepMapController.MENU_ITEMS == ["查看地图", "交换位置", "记录"], "Enter map has exactly 3 commands (no 设定)")
	await _send_input(prep, "ui_down") # MAIN index 3: 进入地图
	await _send_input(prep, "yes")
	check(prep._screen == PrepScreen.Screen.MAP_SUB, "Enters 进入地图 sub-controller")
	await _capture("09_map_menu.png")

	# 6a. 查看地图
	await _send_input(prep, "yes")
	check(prep._map_ctrl._mode == PrepMapController.Mode.BROWSE, "Enters map browse mode")
	var first_enemy: Unit = null
	for u in level.battle_manager.units:
		if u.team == 1 and u.carried_by == null:
			first_enemy = u
			break
	if first_enemy != null:
		level.cursor_node.set_cell(first_enemy.cell)
		await get_tree().process_frame
		await _send_input(prep, "yes")
		check(level.battle_manager.range_inspect._inspect_enemy == first_enemy, "Map browse toggles enemy threat range")
		await _capture("09b_map_browse.png")
		await _send_input(prep, "no") # 清范围
	await _send_input(prep, "no") # 返回进入地图菜单

	# 6b. 交换位置
	await _send_input(prep, "ui_down")
	await _send_input(prep, "yes")
	check(prep._map_ctrl._mode == PrepMapController.Mode.SWAP_PICK, "Enters swap position mode")
	await _capture("10_map_swap_pick.png")
	var u0 := prep._roster_service.get_deployed_units()[0]
	var u1 := prep._roster_service.get_deployed_units()[1]
	var c0_before := u0.cell
	var c1_before := u1.cell
	level.cursor_node.set_cell(c0_before)
	await _send_input(prep, "yes")
	check(prep._map_ctrl._mode == PrepMapController.Mode.SWAP_TARGET, "Picking deployed unit enters SWAP_TARGET")
	level.cursor_node.set_cell(c1_before)
	await _capture("10b_map_swap_target.png")
	await _send_input(prep, "yes")
	check(u0.cell == c1_before and u1.cell == c0_before, "Swapping two deployed units swaps map cells")
	await _send_input(prep, "no") # 返回进入地图菜单

	# 6c. 在地图菜单执行“记录”保存 prep 存档
	await _send_input(prep, "ui_down")
	await _send_input(prep, "yes")
	var saved_gold := int(SaveManager.party_funds.get("gold", 0))
	await _capture("10c_map_save_toast.png")
	var slot_meta := SaveManager.get_slot_meta(SaveManager.current_slot)
	check(slot_meta.get("save_kind") == "prep", "Map 记录 writes prep save snapshot")

	# 7. START 确认开战 -> 进入战斗
	await _send_input(prep, "start")
	check(prep._overlay == PrepScreen.Overlay.START_CONFIRM, "START opens battle confirm dialog")
	await _capture("11_start_confirm.png")
	await _send_input(prep, "yes")
	var battle_deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < battle_deadline and (level._in_preparations or level.battle_manager.state != BattleManager.State.CURSOR):
		await get_tree().process_frame
	check(not level._in_preparations, "Confirming START exits preparations")
	check(level.battle_manager.state == BattleManager.State.CURSOR, "Battle begins in CURSOR state")
	check(level.battle_manager.turn == 1 and level.battle_manager.phase == 0, "Turn 1 Player Phase active")
	var u0_id: StringName = u0.unit_id
	var u1_id: StringName = u1.unit_id
	await _capture("13_battle_started.png")

	level.queue_free()
	await get_tree().process_frame

	# 8. 读取 prep 存档进入新关卡：应跳过章节标题与开场对话，直接进入战前准备
	var loaded := SaveManager.load_from_slot(1)
	check(loaded.get("save_kind") == "prep", "Prep save reloads from slot cleanly")
	var level_resumed := LEVEL_2_SCENE.instantiate() as Level
	level_resumed.play_chapter_title_on_start = true # 即便开启标题，读档也应跳过
	add_child(level_resumed)
	var resume_deadline := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < resume_deadline and not level_resumed._in_preparations:
		await get_tree().process_frame
	check(not level_resumed._playing_chapter_title, "Resumed prep save skips chapter title")
	check(level_resumed.talk_scene == null or not level_resumed.talk_scene.visible, "Resumed prep save skips opening dialogue")
	check(level_resumed._in_preparations, "Resumed prep save opens directly in PrepScreen")
	check(int(SaveManager.party_funds.get("gold", 0)) == saved_gold, "Resumed prep save preserves gold")
	var prep_resumed := _find_prep_screen(level_resumed)
	var r0: Unit = _find_unit(prep_resumed._roster_service, u0_id)
	var r1: Unit = _find_unit(prep_resumed._roster_service, u1_id)
	check(r0 != null and r1 != null and r0.cell == c1_before and r1.cell == c0_before, "Resumed prep save preserves swapped starting positions")

	level_resumed.queue_free()
	await get_tree().process_frame
	SaveManagerClass.storage_directory = prev_dir
	SaveManager.current_slot = prev_slot
	print(failures, " failures")
	quit(1 if failures > 0 else 0)
