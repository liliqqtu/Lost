class_name BattleCanto
extends RefCounted

##再移动（自 battle_manager.gd 分包，Canto，阶段五 5E 关联技能焕发）：
##攻击/非攻击行动结束后按技能触发等级与剩余移动力进入 CANTO_MOVING 状态。
##再移动不能攻击，移动流程与正常移动一致（寻路 + 步进动画 + 按地形消耗扣剩余力）。

var bm: BattleManager
var _moving := false
var _entered_from_attack := true


##进入再移动阶段：用剩余力重算移动范围，攻击范围置空（再移动不能攻击）
func enter_phase(was_attack := true) -> void:
	_moving = false
	_entered_from_attack = was_attack
	bm.movement.begin_range(bm.selected_unit, bm.selected_unit.canto_remaining, true)
	print("%s 进入再移动阶段，剩余力 %d" % [bm.selected_unit.unit_name, bm.selected_unit.canto_remaining])


##CANTO_MOVING 状态输入：yes 移动到目标格，no 原地结束再移动，R 查看光标下单位信息
func handle_input(event: InputEvent) -> void:
	if _moving:
		return
	if event.is_action_pressed("yes"):
		_start_canto_move(bm.cursor.cell)
	elif event.is_action_pressed("no"):
		_finish_canto(bm.selected_unit.cell)
	elif event.is_action_pressed("R"):
		bm.open_unit_info_at_cursor(BattleManager.State.CANTO_MOVING)


## 执行再移动，动画和伏兵提示期间拒绝重复输入。
func _start_canto_move(destination: Vector2i) -> void:
	if _moving:
		return
	var plan: Dictionary = bm.movement.plan_move(bm.selected_unit, destination)
	if plan.is_empty():
		AudioManager.play_se(AudioCatalog.UI_INVALID)
		return
	_moving = true
	await bm.movement.travel(bm.selected_unit, plan)
	_moving = false
	_finish_canto(bm.selected_unit.cell)


##再移动收尾：标记已行动 + 灰度 → 交 BM 统一收尾出口
##（P2：不再重复实现 _end_action 的清理尾巴与胜负/回合检查）
func _finish_canto(_destination: Vector2i) -> void:
	if _moving:
		return
	if bm.selected_unit != null and is_instance_valid(bm.selected_unit) and not bm.selected_unit.is_queued_for_deletion():
		bm.selected_unit.cell = _destination
		bm.selected_unit.has_acted = true
		bm.selected_unit.apply_grayscale()
		bm.selected_unit.play_idle_animation()
		if bm.tactical_skills != null:
			bm.tactical_skills.record_action_finished(bm.selected_unit, _entered_from_attack)
	bm.finalize_action()
