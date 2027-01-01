extends "res://tests/test_allied_turns.gd"

## 菜单替身仅接收菜单打开事件，不改动实际移动逻辑。
class MenuStub extends Node:
	## 忽略渲染。
	func open(_enabled, _has_convoy, _extras) -> void:
		pass
	## 省略定位。
	func update_side(_unit, _camera) -> void:
		pass

	## 接收行动结束时的关闭通知。
	func close() -> void:
		pass

## 人物信息面板替身，记录打开的目标与开关次数以验证选中移动中按 R 的状态流转。
class UnitInfoPanelStub extends Node:
	var visible := false
	var current_unit: Unit = null
	var opened_units: Array[Unit] = []
	var closed_count := 0

	## 打开面板并记录传入的目标单位。
	func show_panel(unit: Unit, _preserve_page: bool = false, _units: Array = []) -> void:
		visible = true
		current_unit = unit
		opened_units.append(unit)

	## 关闭面板并累计关闭次数。
	func hide_panel() -> void:
		visible = false
		closed_count += 1

## 模拟不在单位列表里的剧情占格。
class CorridorRules extends RefCounted:
	## 标出直线路段上不可进入的格子。
	func blocked_cells() -> Array[Vector2i]:
		return [Vector2i(3, 0)]

## 使用已有走廊夹具，执行光标操作和真实再移动。
func _ready() -> void:
	var bm := BattleManager.new()
	bm.tile_map = _map()
	bm.high_light_layer = _map()
	bm.cursor = load("res://scene/ui/cursor.gd").new()
	bm.cursor.map_rect = Rect2i(-10, -10, 32, 32)
	add_child(bm.cursor)
	add_child(bm)
	var menu := MenuStub.new()
	add_child(menu)
	bm.set_action_menu(menu)
	var info_panel := UnitInfoPanelStub.new()
	add_child(info_panel)
	bm.set_unit_info_panel(info_panel)
	var actor := _unit(0, 0)
	var foe := _unit(1, 5)
	actor.personal_skills.append(load("res://data/skills/flourish.tres"))
	actor.move = 6
	bm.units.assign([actor, foe])
	var yes := InputEventAction.new()
	yes.action = "yes"
	yes.pressed = true
	bm._select_unit(actor)
	var before := actor.canto_remaining
	check(bm.cursor.restrict_to.is_empty(), "选中单位后光标不限制在移动范围内")
	bm.cursor.set_cell(Vector2i(3, 0))
	bm._update_path_preview()
	check(bm.last_path_cursor == Vector2i(3, 0) and bm.current_path.back() == Vector2i(3, 0), "移动范围内路径跟随光标")
	bm.cursor.set_cell(Vector2i(10, 0))
	bm._update_path_preview()
	check(bm.cursor.cell == Vector2i(10, 0) and not bm.move_range.has(bm.cursor.cell), "光标可在地图内自由移出移动范围")
	check(bm.last_path_cursor == Vector2i(3, 0) and bm.current_path.back() == Vector2i(3, 0), "移出移动范围后绿色路径保持在最后有效格")
	bm.handle_input(yes)
	check(bm.state == BattleManager.State.UNIT_SELECTED and actor.cell == Vector2i.ZERO, "范围外按确认保持选中状态且不移动")
	var r_key := InputEventAction.new()
	r_key.action = "R"
	r_key.pressed = true
	bm.cursor.set_cell(foe.cell)
	bm._update_path_preview()
	bm.handle_input(r_key)
	check(bm.state == BattleManager.State.UNIT_INFO and info_panel.visible and info_panel.current_unit == foe, "选中移动状态下按 R 可查看范围外敌方信息")
	bm.handle_input(r_key)
	check(bm.state == BattleManager.State.UNIT_SELECTED and not info_panel.visible and bm.cursor.is_processing(), "关闭敌方信息后恢复单位选中状态并恢复光标移动")
	bm.cursor.set_cell(actor.cell)
	bm._update_path_preview()
	bm.handle_input(r_key)
	check(bm.state == BattleManager.State.UNIT_INFO and info_panel.current_unit == actor, "选中移动状态下按 R 也可查看我方信息")
	var no_key := InputEventAction.new()
	no_key.action = "no"
	no_key.pressed = true
	bm.handle_input(no_key)
	check(bm.state == BattleManager.State.UNIT_SELECTED and not info_panel.visible, "取消关闭我方信息后仍保留单位选中状态")
	bm.cursor.set_cell(Vector2i(2, 0))
	bm._update_path_preview()
	check(bm.last_path_cursor == Vector2i(2, 0) and bm.current_path.back() == Vector2i(2, 0), "移回移动范围后绿色路径重新指向光标")
	bm.cursor.set_cell(actor.cell)
	bm._update_path_preview()
	check(bm.current_path == [actor.cell], "回到原点清除旧预览")
	bm.handle_input(yes)
	check(actor.cell == Vector2i.ZERO and actor.canto_remaining == before, "原地确认保留完整移动力")
	var idle := _unit(0, 0)
	idle.cell = Vector2i(-10, 0)
	bm.units.append(idle)
	actor.canto_remaining = 2
	bm.canto.enter_phase(false)
	check(bm.cursor.restrict_to.is_empty(), "焕发再移动可以查看剩余移动范围外的地图")
	bm.cursor.set_cell(Vector2i(2, 0))
	# 首个 process_frame 在本用例第一次 _process 前发出，等管理器实际刷新一轮。
	await get_tree().process_frame
	await get_tree().process_frame
	check(bm.current_path.back() == Vector2i(2, 0), "再移动自动绘制剩余预算内的路径")
	bm.cursor.set_cell(foe.cell)
	await get_tree().process_frame
	bm.handle_input(yes)
	check(bm.state == BattleManager.State.CANTO_MOVING and bm.current_path.back() == Vector2i(2, 0)
		and actor.cell == Vector2i.ZERO and actor.canto_remaining == 2, "再移动范围外确认不执行旧路径或消耗移动力")
	bm.handle_input(r_key)
	check(info_panel.visible and info_panel.current_unit == foe, "焕发时可查看远处敌方")
	bm.handle_input(no_key)
	check(bm.state == BattleManager.State.CANTO_MOVING and bm.cursor.is_processing(), "关闭信息后回到再移动")
	bm.cursor.set_cell(Vector2i.RIGHT)
	await get_tree().process_frame
	check(bm.current_path == [actor.cell, Vector2i.RIGHT], "回到范围内再移动路径重新指向光标")
	bm.fog.configure(true, 4, 0)
	actor.canto_remaining = 6
	bm.canto.enter_phase(false)
	bm.cursor.set_cell(Vector2i(6, 0))
	check(not foe.visible and bm.move_range.has(bm.cursor.cell), "伏兵未提前泄露")
	bm.handle_input(yes)
	await actor._end_move
	await get_tree().create_timer(1.0).timeout
	check(actor.cell == Vector2i(4, 0) and actor.canto_remaining == 2 and actor.has_acted, "再移动遭遇伏兵只扣实际路程")
	# 递令有独立的两格预算，不能覆盖受令者的再移动力。
	actor.cell = Vector2i.ZERO
	actor.position = Vector2.ZERO
	foe.cell = Vector2i(2, 0)
	var issuer := _unit(0, -1)
	issuer.personal_skills.append(preload("res://data/skills/relay_order.tres"))
	bm.units.append(issuer)
	bm.selected_unit = issuer
	bm.fog.configure(true, 1, 0)
	bm.tactical_skills.record_action_finished(actor, false)
	await bm.tactical_skills.start_relay(issuer)
	check(bm.cursor.restrict_to == bm.move_range and not bm.move_range.is_empty(), "递令保留受令者自己的选点范围")
	bm.cursor.set_cell(foe.cell)
	await get_tree().process_frame
	bm.handle_input(yes)
	await get_tree().create_timer(1.0).timeout
	check(actor.cell == Vector2i.RIGHT and actor.canto_remaining == 2 and issuer.has_acted, "递令撞入伏兵停在前一格")
	bm.units.erase(issuer)
	bm.fog.configure(false)
	bm.chapter_rules = CorridorRules.new()
	actor.cell = Vector2i(4, 0)
	foe.cell = Vector2i.ZERO
	foe.move = 3
	var weapon := Weapon.new()
	foe.add_item(weapon)
	foe.equip_item(weapon)
	var plan := EnemyAI.decide(foe, bm.units, bm.tile_map, [], bm.chapter_rules.blocked_cells())
	check(plan.move_to == Vector2i(2, 0) and plan.target == null, "AI 规划避开剧情占格")
	await bm.move_unit(foe, Vector2i(3, 0))
	check(foe.cell == Vector2i.ZERO, "移动执行拒绝已被剧情占用的目标格")
	quit(1 if failures else 0)
