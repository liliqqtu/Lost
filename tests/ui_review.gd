extends Node

## 单独运行此场景可复现界面验收，全部存档和截图写入测试目录。
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const Sheet := preload("res://scene/ui/skin/unit_sheet.gd")
const DIR := "res://tests/.runtime_saves/ui_review/"
var _folder := DIR
var _errors := 0


## 初始化隔离的演示数据，延迟到所有自动加载项就绪。
func _ready() -> void:
	SaveManagerClass.storage_directory = DIR + "slots"
	DirAccess.make_dir_recursive_absolute(SaveManagerClass.storage_directory)
	if UI.PACK.id != "classic":
		_folder += UI.PACK.id + "/"
	_folder += "native/" if get_window().size == Vector2i(240, 160) else "after/"
	DirAccess.make_dir_recursive_absolute(_folder)
	_run.call_deferred()


## 非调试构建也使用退出码报告错误。
func _check(ok: bool, description: String) -> void:
	if not ok:
		push_error(description)
		_errors += 1


## 切换单位后逐项核对真实职业数据、颜色与帮助文字。
func _check_stats(panel: UnitInfoPanel) -> void:
	var layer = panel.get_node("BG")
	var cd := panel.current_unit.class_data
	_check(Rect2(0, 2, 97, 80).encloses(panel._class_card.get_rect()), "立绘超出头像框")
	for i in UnitInfoPanel.STAT_KEYS.size():
		var key: String = UnitInfoPanel.STAT_KEYS[i]
		var rate := -1 if key == "move" else int(cd.get("growths_" + key))
		var value := "%d%%" % rate if rate >= 0 else ""
		var cap := int(cd.get("cap_" + key))
		_check(panel._stat_bars[i].max_value == maxi(1, cap), key + " 能力条满刻度与职业上限不符")
		_check(layer._titles[i].label_settings.font_color == Sheet.growth_color(rate), key + " 颜色错误")
		_check(layer._percents[i].text == value, key + " 成长率错误")
		_check(panel._stat_labels[i].get_info().count("成长率") == (1 if rate >= 0 else 0), key + " 说明重复或缺失")
	_check(layer._hp_percent.text == "%d%%" % cd.growths_hp, "HP 成长率错误")
	_check(layer._hp_title.label_settings.font_color == Sheet.growth_color(cd.growths_hp), "HP 颜色错误")


## 等待布局稳定后从真实视口取图，支持无窗口执行同一套流程。
func _capture(id: String) -> void:
	for frame in 4:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		if shot.save_png(_folder + id + ".png") != OK:
			_errors += 1
	print("UI REVIEW ", id)


## 直接发送逻辑按键，不依赖本机键盘布局。
func _press(prep: PrepScreen, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	prep.handle_input(event)
	await get_tree().process_frame


## 混排正常、困难与空槽，不创建或覆盖玩家槽位。
func _slots() -> void:
	for index in 2:
		var record := {"version": 1, "chapter_id": ["level_1", "level_12"][index],
			"chapter_name": ["第一章 向崖底纵越之人", "第十二章 白桥两端"][index],
			"play_time_seconds": [3048, 27456][index], "turn_count": 3 + index,
			"difficulty": [SaveManagerClass.DIFFICULTY_NORMAL, SaveManagerClass.DIFFICULTY_HARD][index]}
		var file := FileAccess.open(SaveManagerClass.get_slot_path(index + 1), FileAccess.WRITE)
		file.store_string(JSON.stringify(record))
		file.close()
	var menu: SaveSlotMenu = preload("res://scene/ui/save_slot_menu.tscn").instantiate()
	add_child(menu)
	await _capture("save")
	_check(menu.slot_cards[2].get_node("LblChapter").text == "空白档案", "空槽没有清空章节")
	menu._open_action_menu()
	await _capture("save_action")
	menu._show_confirm_dialog(SaveSlotMenu.State.CONFIRM_DELETE, "确定删除此档案？")
	await _capture("confirm")
	_check(not menu.action_panel.visible, "确认框后有重复光标")
	menu._close_confirm_dialog()
	_check(menu.action_panel.visible, "取消后菜单没有恢复")
	menu._close_action_menu()
	menu._open_difficulty_panel()
	await _capture("difficulty")
	menu._close_difficulty_panel()
	menu.selected_slot_index = SaveManagerClass.MAX_SLOTS - 1
	menu._update_slot_cursor()
	await _capture("last_slot")
	_check(menu.slot_cards[2].get_node("Index").text == str(SaveManagerClass.MAX_SLOTS), "翻页后槽号不正确")
	_check(not menu.slot_cards[1].get_node("LblDifficulty").visible, "空档残留难度标签")
	menu.queue_free()
	await get_tree().process_frame


## 进入真实第二章，从整备页查看人物、装备与支援，再查看地图菜单。
func _run() -> void:
	_check(Sheet.growth_color(25) == UI.RED and Sheet.growth_color(26) == UI.PAPER, "低成长率边界")
	_check(Sheet.growth_color(49) == UI.PAPER and Sheet.growth_color(50) == UI.GREEN, "高成长率边界")
	_check(Sheet.growth_color(-1) == UI.ICE, "无成长属性保持中性")
	var title := preload("res://scene/ui/title_screen.tscn").instantiate()
	add_child(title)
	await _capture("title")
	title.queue_free()
	await get_tree().process_frame
	await _slots()
	SaveManager.activate_game_data({})
	SaveManager.party_funds["gold"] = 3000
	var level := preload("res://scene/level/level_2/level_2.tscn").instantiate() as Level
	level.play_chapter_title_on_start = false
	add_child(level)
	var deadline := Time.get_ticks_msec() + 14000
	while not level._in_preparations and Time.get_ticks_msec() < deadline:
		if level.talk_scene != null and level.talk_scene.visible:
			var skip := InputEventAction.new()
			skip.action = "start"
			skip.pressed = true
			level.talk_scene.handle_input(skip)
		await get_tree().process_frame
	var prep := level.get_node_or_null("PrepScreen") as PrepScreen
	if prep == null:
		push_error("UI REVIEW 没有进入战前准备")
		get_tree().quit(1)
		return
	await _capture("prep")
	await _press(prep, "yes")
	await _capture("roster")
	await _press(prep, "R")
	await _capture("stats")
	var sheet := prep._unit_info
	var first := sheet.current_unit
	_check_stats(sheet)
	await _press(prep, "R")
	await _capture("legend")
	sheet._stat_labels[0].grab_focus()
	await _capture("growth_help")
	var box := prep._info_viewer._textbox
	_check(box.visible and box.text_label.text.contains("成长率"), "R 查看属性成长率")
	_check(not box.get_global_rect().intersects(sheet._stat_labels[0].get_global_rect()), "说明遮住当前行")
	_check(not box.get_global_rect().intersects(sheet._cursor.get_global_rect()), "说明遮住手形光标")
	await _press(prep, "no")
	await _press(prep, "ui_down")
	await _capture("other")
	_check(first != sheet.current_unit, "未能切换角色")
	_check_stats(sheet)
	await _press(prep, "ui_up")
	await _press(prep, "ui_right")
	await _capture("bag")
	_check_stats(sheet)
	_check(sheet._page_index == 1, "未能打开背包")
	await _press(prep, "R")
	_check(box.visible and prep._info_viewer._provider == sheet.item_list[0], "背包说明未选中首行")
	await _press(prep, "ui_down")
	_check(box.visible and prep._info_viewer._provider == sheet.item_list[1], "背包说明未跟随选择")
	_check(not box.get_global_rect().intersects(sheet.item_list[1].get_global_rect()), "背包说明遮挡所选物品")
	_check(not box.get_global_rect().intersects(sheet._cursor.get_global_rect()), "背包说明遮挡手形光标")
	await _press(prep, "no")
	await _press(prep, "ui_right")
	await _capture("skills")
	_check(sheet._page_index == 2 and not sheet._weapon_providers.is_empty(), "未能显示武器等级")
	await _press(prep, "no")
	await _press(prep, "no")
	await _press(prep, "ui_down")
	await _press(prep, "yes")
	await _capture("items")
	await _press(prep, "yes")
	await _capture("grid")
	await _press(prep, "no")
	await _press(prep, "no")
	await _press(prep, "ui_down")
	await _press(prep, "yes")
	await _capture("supports")
	prep.visible = false
	var overlay := CanvasLayer.new()
	overlay.layer = 99
	add_child(overlay)
	var menu := MapMenu.new()
	menu.show_objectives = true
	overlay.add_child(menu)
	menu.open()
	var action: ActionMenu = level.battle_manager.commands.action_menu
	action.open(true, true, ["对话", "救援"])
	action._panel.position = Vector2(175, 20)
	await _capture("menus")
	action.move_selection(1)
	_check(action.get_selected_text() == "对话", "动态命令焦点错误")
	action.open(true, true, ["访问", "开启", "对话", "救援", "放下", "交接"])
	action.move_selection(20)
	_check(action._panel.position.y + action._panel.size.y <= 160 and action.get_selected_text() == "主菜单", "末项不可见")
	action.close()
	menu.close()
	var bm := level.battle_manager
	level.system_ui._open_weather()
	var weather := level.system_ui.weather_panel
	await _capture("weather")
	var cancel := InputEventAction.new()
	cancel.action = "no"
	cancel.pressed = true
	weather.handle_input(cancel)
	_check(not weather.visible, "天气预览取消失败")
	var promotion: PromotionSelectPanel = bm.promotion.promotion_select
	promotion.open(first, UnitPromotion.get_te_branches(), true)
	await _capture("promotion")
	promotion._open_confirm()
	await _capture("promotion_confirm")
	promotion.close()
	bm.commands.item_menu.open(first)
	await _capture("inventory")
	bm.commands.item_menu.close()
	bm.commands.weapon_select_menu.open(first, bm.tile_map, bm.units)
	await _capture("weapons")
	bm.commands.weapon_select_menu.close()
	await _review_details(overlay, prep, first, bm)
	bm.defeat_message = "敌军控制了弓库入口，北院失去圣弓的保管权。"
	level.system_ui.prompt_defeat()
	await _capture("defeat")
	AudioManager.stop_bgm(0.0, true)
	AudioManager.stop_env(0.0)
	level.queue_free()
	overlay.queue_free()
	for frame in 24:
		await get_tree().process_frame
	print("UI REVIEW COMPLETE ", _errors)
	get_tree().quit(_errors)

## 用本章实际单位和隔离的钱包查看战斗、整备、剧情及成长界面。
func _review_details(host: CanvasLayer, prep: PrepScreen, first: Unit, bm: BattleManager) -> void:
	var party := prep._roster_service.get_roster()
	var other := party[1]
	var forecast = bm.commands.forecast_panel
	var strikes: Array[Dictionary] = [
		{"attacker": first, "defender": other, "damage": 12, "hit": 100, "crit": 7},
		{"attacker": other, "defender": first, "damage": 9, "hit": 83, "crit": 10}]
	strikes.append(strikes[0])
	forecast.show_forecast(first, strikes)
	await _capture("forecast")
	forecast.show_wall_forecast(first, 38, 12)
	await _capture("wall")
	forecast.hide_forecast()
	var talk = preload("res://scene/ui/talk.tscn").instantiate()
	host.add_child(talk)
	var portraits := {}
	for u in [first, other]:
		portraits[u.unit_name] = PrepUIStyle.get_unit_portrait(u)
	talk.open([{"speaker": first.unit_name, "side": "left1", "text": "前面的桥上，有人在等我们。"},
			{"speaker": other.unit_name, "side": "right1", "text": "别急。\n你看桥下的水纹。\n有船从芦苇间过来了。\n先让伤员上船。"}], portraits)
	talk._complete_line()
	await _capture("talk_left")
	var event := InputEventAction.new()
	event.action = "yes"
	event.pressed = true
	talk.handle_input(event)
	talk._complete_line()
	await _capture("talk_right")
	_check(talk.text_label.get_visible_line_count() == 3 and talk.dialogue.get_rect().end.x == 232, "右侧三行对白")
	talk.handle_input(event)
	talk._complete_line()
	_check(talk._first_row == 1 and talk.text_label.text.begins_with("你看"), "对白逐行推进")
	talk.queue_free()
	var shop := preload("res://scene/ui/shop.tscn").instantiate() as ShopPanel
	host.add_child(shop)
	shop.open(first, ShopCatalog.default_stock(0), 0, {"gold": 500})
	shop._enter(ShopPanel.Phase.MODE)
	await _capture("shop")
	shop._enter(ShopPanel.Phase.BUY)
	await _capture("buy")
	event.action = "R"
	shop.handle_input(event)
	event.action = "ui_down"
	shop.handle_input(event)
	await get_tree().process_frame
	_check(shop.info_viewer.active and shop._index == 1 and shop.info_viewer._provider == shop._rows[1], "商店说明跟随货单切行")
	event.action = "no"
	shop.handle_input(event)
	shop.close()
	shop.queue_free()
	bm.commands.trade_menu.open(first, other)
	await _capture("trade")
	bm.commands.trade_menu.close()
	var convoy := preload("res://scene/ui/convoy.tscn").instantiate() as ConvoyPanel
	host.add_child(convoy)
	convoy.show_panel(first)
	await _capture("convoy")
	convoy.queue_free()
	var exp_box = preload("res://scene/ui/exp_box.tscn").instantiate()
	host.add_child(exp_box)
	exp_box.show()
	exp_box.get_node("Exp").text = "83"
	exp_box.get_node("ExpBar").value = 83
	await _capture("exp")
	exp_box.queue_free()
	var grade = preload("res://scene/ui/grade_up.tscn").instantiate()
	host.add_child(grade)
	grade.play_for(first, {"hp": 1, "skl": 1, "spd": 2}, 3.0)
	await get_tree().create_timer(1.7).timeout
	await _capture("growth")
	await get_tree().create_timer(1.0).timeout
	grade.queue_free()
