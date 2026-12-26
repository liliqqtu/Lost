extends "res://tests/test_case.gd"

const LEVEL_1 := preload("res://scene/level/level_1/level_1.tscn")


class QuietCh1 extends "res://scene/level/level_1/level_1.gd":
	## 跳过开场流程与胜利切幕，保留完整关卡、单位、摄像机与对话场景。
	func _start_level_flow() -> void:
		pass

	func _on_battle_victory() -> void:
		pass


var failures := 0


## 记录单项测试断言结果。
func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)


func _ready() -> void:
	_run.call_deferred()


## 运行对话光标全套回归验证。
func _run() -> void:
	var old_dir := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/test_dialogue_cursors"
	SaveManager.start_new_game(1)

	await _test_two_speakers_lock_and_highlight()
	await _test_duplicate_mob_name_and_guards()

	SaveManagerClass.storage_directory = old_dir
	print("DIALOGUE_CURSORS: %d failures" % failures)
	quit(1 if failures else 0)


## 构造指定动作的按键按下事件。
func _press(action: StringName) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev


## 实例化静默第一章关卡场景，确保测试单位均在地图上可见。
func _spawn_ch1() -> Level:
	var level := LEVEL_1.instantiate() as Level
	level.set_script(QuietCh1)
	add_child(level)
	level.battle_manager.interaction.talk_scene.visible = false
	for u in level.battle_manager.units:
		if is_instance_valid(u) and not u.visible and u.unit_id in [&"te", &"garr", &"boss", &"reyn", &"bandit_intro"]:
			u.visible = true
	return level


## 查询当前已框住单位对应的 ShaderMaterial 参数 is_active。
func _cursor_active_for(dc, unit: Unit) -> Variant:
	for entry in dc._entries:
		if entry.get("unit") == unit:
			var mat: ShaderMaterial = entry.get("material")
			if is_instance_valid(mat):
				return mat.get_shader_parameter("is_active")
	return null


## 等待 talk_scene.visible 达到指定值（带超时保护）。
func _wait_talk_visible(talk: Control, expected: bool, timeout_ms: int = 2500) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if talk.visible == expected:
			return true
		await get_tree().process_frame
	return talk.visible == expected


## 完成当前句逐字打印并按一次确认推进到下一句。
func _advance_next_line(bm: BattleManager, talk: Control) -> void:
	if talk._typing:
		bm.handle_input(_press("yes"))
	bm.handle_input(_press("yes"))


## 启动异步对话并在播完或跳过后置位标记数组，供测试断言并发观察状态。
func _track_dialogue(bm: BattleManager, lines: Array, portraits: Dictionary, bg: Texture2D, done_flag: Array) -> void:
	await bm.interaction.play_dialogue(lines, portraits, bg)
	done_flag[0] = true


## 用例1：单人发言先落锁再开框；第2人加入同时保持2个光标并区分高亮；第3人淘汰最旧光标。
func _test_two_speakers_lock_and_highlight() -> void:
	var level := _spawn_ch1()
	var bm: BattleManager = level.battle_manager
	var talk: Control = bm.interaction.talk_scene
	var dc = bm.interaction.dialogue_cursors

	var unit_a: Unit = bm.chapter_rules.unit("te")
	var unit_b: Unit = bm.chapter_rules.unit("garr")
	var unit_c: Unit = bm.chapter_rules.unit("boss")
	check(unit_a != null and unit_b != null and unit_c != null, "测试单位 忒/加尔/布雷特 均存在")
	if unit_a == null or unit_b == null or unit_c == null:
		level.free()
		return
	unit_a.visible = true
	unit_b.visible = true
	unit_c.visible = true

	var done := [false]
	var lines := [
		{"speaker": unit_a.unit_name, "text": "第一句由忒先开口。", "side": "left1"},
		{"speaker": unit_b.unit_name, "text": "第二句由加尔接话。", "side": "right1"},
		{"speaker": unit_a.unit_name, "text": "第三句回到忒回应。", "side": "left1"},
		{"speaker": unit_c.unit_name, "text": "第四句布雷特插话。", "side": "right2"},
	]
	_track_dialogue(bm, lines, {}, null, done)

	check(bm.state == BattleManager.State.DIALOGUE, "对话启动后立刻进入 DIALOGUE 状态")
	check(not talk.visible, "首位说话人落锁期间 Talk 暂不弹出，避免未框中先出窗")
	check(await _wait_talk_visible(talk, true), "首位说话人落锁完毕后弹出 Talk")
	check(dc.get_active_cursors().size() == 1, "单人开口时显示 1 个说话光标")
	check(dc.get_framed_units() == [unit_a], "第 1 个光标框住忒")
	check(dc.get_active_cursors()[0].global_position.is_equal_approx(unit_a.global_position + Vector2(8.0, 8.0)),
		"光标居中落在单位格中心")
	check(_cursor_active_for(dc, unit_a) == true, "首位主讲人的光标处于 is_active=true 高亮状态")

	# 推进到第 2 句（新人物 B 加入）
	_advance_next_line(bm, talk)
	check(not talk.visible, "第 2 位新说话人加入时，先隐藏对话并落锁第 2 个光标")
	check(await _wait_talk_visible(talk, true), "第 2 位说话人落锁完毕后重新显示 Talk")
	check(dc.get_active_cursors().size() == 2, "两人先后说话后同时保留 2 个光标框住双方")
	check(dc.get_framed_units().has(unit_a) and dc.get_framed_units().has(unit_b),
		"2 个光标分别框住忒与加尔")
	check(_cursor_active_for(dc, unit_a) == false and _cursor_active_for(dc, unit_b) == true,
		"加尔接话时加尔光标主亮、忒光标切为聆听暗色")

	# 推进到第 3 句（已框住的 A 回应，不应隐藏闪烁）
	_advance_next_line(bm, talk)
	check(talk.visible, "已框住的忒再次说话时 Talk 保持显示不闪烁")
	check(dc.get_active_cursors().size() == 2, "双方继续对话维持 2 个光标")
	check(_cursor_active_for(dc, unit_a) == true and _cursor_active_for(dc, unit_b) == false,
		"轮回忒发言时主键亮切换回忒")

	# 推进到第 4 句（第 3 位新人 C 加入，淘汰最久未发言的 B）
	_advance_next_line(bm, talk)
	check(await _wait_talk_visible(talk, true), "第 3 位新说话人落锁后重新弹出 Talk")
	check(dc.get_active_cursors().size() == 2, "第 3 人加入后仍最多维持 2 个光标")
	check(dc.get_framed_units() == [unit_a, unit_c], "第 3 人加入时淘汰最早未再开口的加尔光标")
	check(_cursor_active_for(dc, unit_c) == true and _cursor_active_for(dc, unit_a) == false,
		"第 3 人布雷特接过主讲亮状态")

	# 按 start 跳过整段并检查资源回收
	bm.handle_input(_press("start"))
	for _i in range(4):
		await get_tree().process_frame
	check(done[0], "按 start 正常结束对话")
	check(dc.get_active_cursors().is_empty(), "对话结束时彻底清理全部说话光标")
	check(bm.cutscene_focus == null, "对话结束后释放并还原 cutscene_focus")

	level.free()
	await get_tree().process_frame


## 用例2：重名单位就近消歧；CG 背景/旁白/全屏战斗特写期间不显示；落锁途按 start 跳过不反跳。
func _test_duplicate_mob_name_and_guards() -> void:
	var level := _spawn_ch1()
	var bm: BattleManager = level.battle_manager
	var talk: Control = bm.interaction.talk_scene
	var dc = bm.interaction.dialogue_cursors

	var reyn: Unit = bm.chapter_rules.unit("reyn")
	reyn.visible = true
	var bandits: Array[Unit] = []
	for u in bm.units:
		if is_instance_valid(u) and u.unit_name == "山贼" and u.hp > 0:
			u.visible = true
			bandits.append(u)
	check(bandits.size() >= 2, "第一章至少存在 2 个同名山贼用于消歧验证")
	bandits[0].cell = reyn.cell + Vector2i(-1, 0)
	bandits[0].global_position = Vector2(bandits[0].cell) * 16.0
	bandits[1].cell = reyn.cell + Vector2i(8, 0)
	bandits[1].global_position = Vector2(bandits[1].cell) * 16.0

	var done_dup := [false]
	_track_dialogue(bm, [
		{"speaker": reyn.unit_name, "text": "山贼休走！", "side": "left1"},
		{"speaker": "山贼", "text": "哪来的野小子！", "side": "right1"},
	], {}, null, done_dup)
	check(await _wait_talk_visible(talk, true), "雷恩落锁后弹出")
	_advance_next_line(bm, talk)
	check(await _wait_talk_visible(talk, true), "山贼落锁后弹出")
	check(dc.get_framed_units() == [reyn, bandits[0]], "重名山贼优先匹配距离主讲人雷恩最近的个体")
	bm.handle_input(_press("start"))
	await get_tree().process_frame

	# 守卫1：有 CG 背景图或旁白时零延迟且不产生地图光标
	var dummy_bg := ImageTexture.create_from_image(Image.create(240, 160, false, Image.FORMAT_RGBA8))
	var done_bg := [false]
	_track_dialogue(bm, [
		{"speaker": reyn.unit_name, "text": "BG 剧情中不应生成地图光标。", "side": "left1"},
	], {}, dummy_bg, done_bg)
	check(talk.visible, "有 BG 背景图时不等待落锁直接弹出")
	check(dc.get_active_cursors().is_empty(), "有 BG 背景图时不生成任何地图对话光标")
	bm.handle_input(_press("start"))
	await get_tree().process_frame

	var done_narr := [false]
	_track_dialogue(bm, [
		{"speaker": "旁白", "text": "无对应地图单位的旁白不应生成光标。", "side": ""},
	], {}, null, done_narr)
	check(talk.visible and dc.get_active_cursors().is_empty(), "旁白与系统提示零延迟且不生成光标")
	bm.handle_input(_press("start"))
	await get_tree().process_frame

	# 守卫2：全屏战斗动画可见时（非地图战斗）不生成地图光标
	var fake_battle := Control.new()
	fake_battle.visible = true
	level.add_child(fake_battle)
	var old_battle_scene := bm.combat.battle_scene
	bm.combat.battle_scene = fake_battle
	var done_battle := [false]
	_track_dialogue(bm, [
		{"speaker": reyn.unit_name, "text": "全屏战斗特写期间不该漏出地图光标。", "side": "left1"},
	], {}, null, done_battle)
	check(talk.visible and dc.get_active_cursors().is_empty(), "全屏战斗特写遮挡地图时不显示地图光标")
	bm.handle_input(_press("start"))
	await get_tree().process_frame
	bm.combat.battle_scene = old_battle_scene
	fake_battle.queue_free()

	# 守卫3：落锁引入动画期间按 start 中途跳过，对话不能在 Tween 结束时重新冒出
	var finished := [false]
	_track_dialogue(bm, [
		{"speaker": reyn.unit_name, "text": "落锁途中跳过。", "side": "left1"},
	], {}, null, finished)
	check(not talk.visible, "落锁开始时 Talk 隐藏")
	bm.handle_input(_press("start"))
	for _i in range(25):
		await get_tree().process_frame
	check(finished[0], "落锁途中按 start 立即结束整段对话")
	check(not talk.visible, "落锁途中跳过后不会在异步计时完成时重新弹出 Talk")
	check(dc.get_active_cursors().is_empty(), "中途跳过同样清理所有对话光标")

	level.free()
	await get_tree().process_frame
