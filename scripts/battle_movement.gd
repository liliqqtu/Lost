extends RefCounted

## 移动选择、寻路、动画和落点收尾。门面保留旧接口。
var bm
var _ambushed := false

## 正常移动、焕发和递令共享移动预算及地形阻挡。
func begin_range(unit: Unit, budget: int, extra := false) -> void:
	bm.move_range = Pathfinder.get_move_range(bm.tile_map, unit.cell, budget, unit.move_table, bm.get_blocked_cells(unit))
	bm.cursor.set_cell(unit.cell)
	# 普通移动和焕发都可自由查看。确认时仍须通过 plan_move 的范围与占格检查。
	bm.cursor.restrict_to = {}
	bm.cursor.set_process(true)
	bm.last_path_cursor = unit.cell
	bm.current_path = [unit.cell]
	bm.range_drawer.clear_all(bm.high_light_layer)
	bm.range_drawer.draw_move_range(bm.move_range, bm.high_light_layer)
	bm.attack_range = []
	if extra:
		bm.state = BattleManager.State.CANTO_MOVING
	else:
		var cells: Array = bm.move_range.keys().filter(func(cell): return _can_attempt_stop(unit, cell))
		bm.attack_range = unit.get_attack_range(bm.tile_map, cells)
		bm.range_drawer.draw_attack_range(bm.attack_range, bm.high_light_layer)


## 隐藏敌军允许尝试进入，实际执行时按伏兵规则截断。
func _can_attempt_stop(unit: Unit, cell: Vector2i) -> bool:
	if bm.fog != null:
		return bm.fog.can_attempt_stop(unit, cell)
	return Pathfinder.can_stop_at(unit, cell, bm.units)


## 只从本次范围树回溯路径，确认原地时不复用上一次光标预览。
func _route(unit: Unit, cell: Vector2i) -> Array:
	if not bm.move_range.has(cell):
		return []
	var path := [cell]
	while cell != unit.cell:
		cell = bm.move_range[cell].parent
		path.append(cell)
	path.reverse()
	return path


## 确认前复核占格。伏兵前一格若有友军，退至最后一个允许停留的格子。
func plan_move(unit: Unit, cell: Vector2i) -> Dictionary:
	if not bm.move_range.has(cell) or not _can_attempt_stop(unit, cell):
		return {}
	var path := _route(unit, cell)
	var blocked: Array = bm.get_blocked_cells(unit)
	for step in path:
		if step != unit.cell and step in blocked:
			return {}
	var ambushed := false
	if bm.fog != null and bm.fog.enabled:
		var result: Dictionary = bm.fog.trim_path_at_ambush(unit, path)
		ambushed = result.ambushed
		path = result.path
		while path.size() > 1 and not Pathfinder.can_stop_at(unit, path.back(), bm.units):
			path.pop_back()
	return {"path": path, "ambushed": ambushed, "remaining": bm.move_range[path.back()].remain_move}


## 执行已确认的路径。递令使用独立预算，不改变受令者本人的再移动力。
func travel(unit: Unit, plan: Dictionary, relay := false) -> void:
	bm.cursor.restrict_to = {}
	bm.cursor.set_process(false)
	bm.range_drawer.clear_all(bm.high_light_layer)
	bm.current_path = plan.path
	if plan.path.size() > 1:
		unit._animate_step(plan.path, 0)
		await unit._end_move
	unit.cell = plan.path.back()
	if not relay:
		unit.canto_remaining = plan.remaining
	if bm.fog != null and bm.fog.enabled:
		bm.fog.refresh()
	if plan.ambushed:
		await bm.combat.play_map_text(unit, "遭遇伏兵！", Color("#ff8888"))


## 仅确认后提交路径，取消不会扣除移动力；支持按 R 查看光标下的敌我信息。
func _handle_unit_selected_input(event: InputEvent) -> void:
	if event.is_action_pressed("yes"):
		if not bm.move_range.has(bm.cursor.cell):
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			return
		_start_move(bm.cursor.cell)
	elif event.is_action_pressed("no"):
		_cancel_selection()
	elif event.is_action_pressed("R"):
		bm.open_unit_info_at_cursor(BattleManager.State.UNIT_SELECTED)


## 选中后开始一次完整的移动。
func _select_unit(unit: Unit) -> void:
	bm.selected_unit = unit
	bm.state = BattleManager.State.UNIT_SELECTED
	bm.cursor.set_process(true)
	##选中单位会重绘范围层，敌人范围查看状态一并复位；子行动标记重置
	bm.range_inspect.reset()
	bm._menu_action_spent = false

	bm.selected_unit.play_selected_animation()

	unit.canto_remaining = unit.get_effective_move(bm.units)
	begin_range(unit, unit.canto_remaining)


## 取消时释放范围和预览。
func _cancel_selection() -> void:
	bm.selected_unit.play_idle_animation()
	bm.selected_unit = null
	bm.move_range = {}
	bm.attack_range = []
	bm.current_path = []
	bm.last_path_cursor = Vector2i.ZERO
	bm.commands.reset_forecast_cache()
	bm.cursor.restrict_to = {}
	bm.range_drawer.clear_all(bm.high_light_layer)
	bm.state = BattleManager.State.CURSOR


## 将普通移动的输入锁定至路径与伏兵提示均已结束。
func _start_move(destination: Vector2i) -> void:
	var plan := plan_move(bm.selected_unit, destination)
	if plan.is_empty():
		return
	bm.state = BattleManager.State.MOVING
	bm._pre_move_cell = bm.selected_unit.cell
	_ambushed = plan.ambushed
	await travel(bm.selected_unit, plan)
	_on_move_complete()


## 保留门面的移动完成入口。
func _on_move_complete() -> void:
	_finish_move(bm.selected_unit.cell)


## 伏兵终止行动，正常落点则进入指令菜单。
func _finish_move(destination: Vector2i) -> void:
	bm.selected_unit.cell = destination
	bm.current_path = []
	bm.move_range = {}
	if _ambushed:
		_ambushed = false
		bm.end_action(false)
		return

	# 从新位置计算攻击范围（攻击可用性由行动菜单弹出时判定）
	##P0-1：统一接口——背包所有可用武器射程并集
	bm.attack_range = bm.selected_unit.get_attack_range(bm.tile_map, [bm.selected_unit.cell])
	bm.selected_unit.play_selected_animation()

	bm.commands.show_action_menu()


## AI 和剧情移动在执行时也要检查目标格，追击寻路允许的终点未必能停留。
func _move_unit(unit: Unit, destination: Vector2i) -> void:
	if not Pathfinder.can_stop_at(unit, destination, bm.units):
		return
	var blocked: Array = bm.get_blocked_cells(unit)
	if destination in blocked:
		return
	var path := Pathfinder.find_path(bm.tile_map, unit.cell, destination, unit.move_table, blocked)
	if path.is_empty() or path.size() < 2:
		return
	unit._animate_step(path, 0)
	await unit._end_move
	unit.cell = path[-1]


## 光标回到起点时清除箭头，预览与实际移动共用父格。
func _update_path_preview() -> void:
	var cursor_cell: Vector2i = bm.cursor.cell
	if cursor_cell == bm.last_path_cursor or not bm.move_range.has(cursor_cell):
		return
	bm.last_path_cursor = cursor_cell
	var new_path := _route(bm.selected_unit, cursor_cell)

	bm.range_drawer.clear_all(bm.high_light_layer)
	bm.range_drawer.draw_move_range(bm.move_range, bm.high_light_layer)
	bm.range_drawer.draw_attack_range(bm.attack_range, bm.high_light_layer)
	if new_path.size() > 1:
		bm.range_drawer.draw_path(new_path, bm.high_light_layer)
	bm.current_path = new_path
