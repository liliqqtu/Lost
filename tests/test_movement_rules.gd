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
	add_child(bm.cursor)
	add_child(bm)
	var menu := MenuStub.new()
	add_child(menu)
	bm.set_action_menu(menu)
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
	bm.cursor.set_cell(Vector2i(3, 0))
	bm._update_path_preview()
	bm.cursor.set_cell(actor.cell)
	bm._update_path_preview()
	check(bm.current_path == [actor.cell], "回到原点清除旧预览")
	bm.handle_input(yes)
	check(actor.cell == Vector2i.ZERO and actor.canto_remaining == before, "原地确认保留完整移动力")
	var idle := _unit(0, 0)
	idle.cell = Vector2i(-10, 0)
	bm.units.append(idle)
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
	bm.cursor.set_cell(foe.cell)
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
