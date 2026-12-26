class_name BattlePhases
extends RefCounted

const MAP_ITEM_FX := preload("res://scripts/map_item_fx.gd")
const FORT_HEAL_RATE := 0.2

##回合系统（自 battle_manager.gd 分包，阶段四 + 5E 地图事件）：
## 玩家→敌方→绿色友军→玩家，统一 AI 行动调度；地图事件在玩家回合开始检查。
##事件执行器为关卡侧注入的 async 回调（run_map_event）。

var bm: BattleManager
##地图事件列表与关卡侧执行器（阶段五 5E；runner 为关卡脚本的 async 回调）
var map_events: Array[MapEvent] = []
var _event_runner: Callable
var _settle_after_event_batch := false


##设置地图事件与执行器（阶段五 5E）：runner 签名 func(event: MapEvent) -> void（可 async）
func set_map_events(events: Array[MapEvent], runner: Callable, settle_after_batch := false) -> void:
	map_events = events
	_event_runner = runner
	_settle_after_event_batch = settle_after_batch


##战斗开始：广播玩家回合（播放开局横幅），横幅后检查回合事件（阶段五 5E）
func begin_battle() -> void:
	bm.state = BattleManager.State.EVENT
	bm.cursor.set_process(false)
	bm.turn_started.emit(0)
	await bm.get_tree().create_timer(1.35).timeout
	await _recover_on_forts(0)
	await _run_map_events()
	if not bm.battle_over:
		bm.state = BattleManager.State.CURSOR
		bm.cursor.set_process(true)


##我方全部行动完毕则进入敌方回合
func check_player_phase_end() -> void:
	if bm.phase != 0 or bm.battle_over:
		return
	for unit in bm.units:
		##被救起脱离地图的单位当回合不可行动，不算"未行动"（全队被救/行动完时回合才能正确结束）
		if unit.team == 0 and not unit.has_acted and unit.carried_by == null:
			return
	start_enemy_phase()


##玩家主动结束回合（地图菜单“结束”）
func end_player_phase() -> void:
	if bm.phase != 0 or bm.battle_over:
		return
	for unit in bm.units:
		if unit.team == 0 and not unit.has_acted:
			unit.has_acted = true
			unit.apply_grayscale()
	start_enemy_phase()


##开始敌方回合：播放横幅后依次执行每个敌人的 AI 决策
func start_enemy_phase() -> void:
	bm.phase = 1
	bm.state = BattleManager.State.ENEMY_TURN
	if bm.cursor != null:
		bm.cursor.set_process(false)
		bm.cursor.visible = false
	bm.turn_started.emit(1)
	if bm.get_tree() != null:
		await bm.get_tree().create_timer(1.35).timeout
	if bm.chapter_rules != null:
		await bm.chapter_rules.on_enemy_turn(bm.turn)
	await _recover_on_forts(1)
	##遍历快照：循环中敌人可能死于我方反击被移除
	for enemy in bm.units.duplicate():
		if bm.battle_over:
			break
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		if enemy.team != 1 or enemy.has_acted or enemy.carried_by != null or enemy.hp <= 0:
			continue
		await _execute_enemy_action(enemy)
	bm.current_ai_unit = null
	if not bm.battle_over and bm.chapter_rules != null and bm.chapter_rules.has_method("on_enemy_phase_end"):
		await bm.chapter_rules.on_enemy_phase_end(bm.turn)
	if not bm.battle_over:
		await start_ally_phase()


## 绿色友军独立行动；无存活且未被携带的友军时直接跳过横幅。
func start_ally_phase() -> void:
	var allies: Array[Unit] = []
	for unit in bm.units:
		if unit.team == 2 and unit.hp > 0 and unit.carried_by == null:
			allies.append(unit)
	if not allies.is_empty():
		bm.phase = 2
		bm.state = BattleManager.State.ENEMY_TURN
		bm.cursor.set_process(false)
		bm.cursor.visible = false
		for unit in allies:
			unit.reset_turn_state()
		bm.turn_started.emit(2)
		await bm.get_tree().create_timer(1.35).timeout
		await _recover_on_forts(2)
		for unit in allies:
			if bm.battle_over:
				break
			if is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.team == 2 and unit.carried_by == null:
				await _execute_enemy_action(unit)
		bm.current_ai_unit = null
	if not bm.battle_over:
		await start_player_phase()


##开始玩家回合：回合数+1，重置全部单位的行动状态与灰度
##横幅播完后检查地图事件（5E），事件演绎完才交还控制权
func start_player_phase() -> void:
	if bm.chapter_rules != null:
		await bm.chapter_rules.end_round(bm.turn)
		bm.check_battle_end()
		if bm.battle_over:
			return
	bm.turn += 1
	bm.phase = 0
	bm.state = BattleManager.State.EVENT
	bm.cursor.set_process(false)
	for unit in bm.units:
		if unit.has_method("reset_turn_state"):
			unit.reset_turn_state()
		else:
			unit.has_acted = false
			unit.remove_grayscale()
	if bm.fog != null and bm.fog.enabled:
		bm.fog.tick_player_turn()
	if bm.tactical_skills != null:
		bm.tactical_skills.on_player_turn_started()
	bm.cursor.visible = true
	bm.turn_started.emit(0)
	await bm.get_tree().create_timer(1.35).timeout
	await _recover_on_forts(0)
	await _run_map_events()
	if not bm.battle_over:
		bm.state = BattleManager.State.CURSOR
		bm.cursor.set_process(true)


func _recover_on_forts(team: int) -> void:
	if bm.tile_map == null:
		return
	for unit: Unit in bm.units.duplicate():
		if bm.battle_over:
			return
		if not is_instance_valid(unit) or unit.is_queued_for_deletion():
			continue
		if unit.team != team or unit.carried_by != null or unit.hp <= 0 or unit.hp >= unit.max_hp:
			continue
		if not _is_fort(unit.cell):
			continue
		var before_hp := unit.hp
		var recovered := mini(unit.max_hp - before_hp, maxi(1, floori(unit.max_hp * FORT_HEAL_RATE)))
		unit.hp += recovered
		if bm.fog != null and not bm.fog.is_unit_visible(unit):
			unit.update_hp_bar()
			continue
		var prior_focus := bm.cutscene_focus
		bm.cutscene_focus = unit
		await MAP_ITEM_FX.play(bm.tile_map, unit, {
			"kind": &"heal", "before_hp": before_hp, "after_hp": unit.hp, "healed": recovered,
		})
		bm.cutscene_focus = prior_focus


func _is_fort(cell: Vector2i) -> bool:
	var tile_data := bm.tile_map.get_cell_tile_data(cell)
	if tile_data == null:
		return false
	if tile_data.has_custom_data("地形ID"):
		var terrain_id: String = tile_data.get_custom_data("地形ID")
		if not terrain_id.is_empty():
			return terrain_id == "fort"
	return tile_data.has_custom_data("Name") and tile_data.get_custom_data("Name") == "要塞"


##检查并依次执行本回合触发的地图事件（5E）：EVENT 状态阻塞输入，执行器为关卡侧回调
func _run_map_events() -> void:
	var dispatched := false
	for e in map_events:
		if e.done:
			continue
		if e.trigger != MapEvent.Trigger.TURN_START or e.trigger_turn != bm.turn:
			continue
		if e.once:
			e.done = true
		bm.state = BattleManager.State.EVENT
		bm.cursor.set_process(false)
		dispatched = true
		await _event_runner.call(e)
	# Authored state-only events can change the last enemy's team without
	# passing through native combat/action settlement. Check once after all
	# awaited events, since a later same-turn event can add enemy units.
	# Legacy scripted map-event timing remains unchanged unless opted in.
	if _settle_after_event_batch and dispatched and bm.phase == 0 and bm.state == BattleManager.State.EVENT:
		bm.check_battle_end()
	if not bm.battle_over and bm.phase == 0 and bm.state == BattleManager.State.EVENT:
		bm.state = BattleManager.State.CURSOR
		bm.cursor.set_process(true)


##执行单个敌人的行动：AI 决策 -> 移动 -> 攻击 -> 标记已行动
func _execute_enemy_action(enemy: Unit) -> void:
	bm.current_ai_unit = enemy
	if bm.chapter_rules != null and await bm.chapter_rules.handle_ai(enemy):
		bm.current_ai_unit = null
		bm.check_battle_end()
		return
	# 单位阻挡由 AI 按敌我关系计算，关卡另提供剧情占格。
	var chapter_blockers: Array = bm.chapter_rules.blocked_cells() if bm.chapter_rules != null else []
	var plan := EnemyAI.decide(enemy, bm.units, bm.tile_map, bm.interaction.enemy_targets(enemy), chapter_blockers)
	if plan.get("alerted", false):
		enemy.ai_alerted = true
	var destination: Vector2i = plan["move_to"]
	if destination != enemy.cell:
		await bm.move_unit(enemy, destination)
		if bm.fog != null and bm.fog.enabled:
			bm.fog.refresh()
		await bm.get_tree().create_timer(0.2).timeout
	if bm.battle_over:
		bm.current_ai_unit = null
		return
	var object := plan.get("interaction") as Interactable
	if is_instance_valid(object):
		await bm.interaction.execute_enemy_interaction(enemy, object)
	var target = plan["target"]
	if target != null and is_instance_valid(target) and not target.is_queued_for_deletion() and bm.units.has(target):
		var weapon: Weapon = plan.get("weapon")
		if plan.get("action", "attack") == "heal":
			await bm.staff_mgr.execute_heal(enemy, target, weapon)
		elif enemy.equip_item(weapon) and BattleCalculator.can_attack(enemy, target):
			await bm.combat.execute_attack(enemy, target)
		await bm.get_tree().create_timer(0.3).timeout
		bm.check_battle_end()
	##敌人可能死于我方反击，标记已行动前需判存活
	if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
		enemy.has_acted = true
		enemy.apply_grayscale()
	bm.current_ai_unit = null
