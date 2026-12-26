extends RefCounted

## Closed data-driven objective adapter. BattleObjectives remains the only
## result publisher; BattleManager.finalize_action and BattlePhases own timing.
var level: Level
var bm: BattleManager
var objective: Dictionary
var progress: Dictionary = {"rounds_completed": 0, "seized": false}


func _init(owner: Level, definition: Dictionary) -> void:
	level = owner
	bm = owner.battle_manager
	objective = definition.duplicate(true)


func _alive(actor: Unit) -> bool:
	return is_instance_valid(actor) and not actor.is_queued_for_deletion() and actor.hp > 0


func outcome() -> int:
	if not bm.units.any(func(actor): return _alive(actor) and actor.team == 0):
		bm.defeat_message = "我方全灭。"
		return -1
	match objective.victory:
		"rout":
			return 0 if bm.units.any(func(actor): return _alive(actor) and actor.team == 1) else 1
		"survive":
			return 1 if int(progress.rounds_completed) >= int(objective.rounds) else 0
		"seize":
			return 1 if progress.seized else 0
	return 0


func end_round(turn: int) -> void:
	progress.rounds_completed = maxi(int(progress.rounds_completed), turn)


func _seize_cell() -> Vector2i:
	if objective.victory != "seize":
		return Unit.OFF_MAP_CELL
	return Vector2i(int(objective.cell[0]), int(objective.cell[1]))


func command_at(actor: Unit) -> String:
	if objective.victory == "seize" and not progress.seized and _alive(actor) and actor.team == 0 and actor.carried_by == null and actor.cell == _seize_cell() and bm.units.has(actor):
		return "占领"
	return ""


func perform_command(actor: Unit, command: String) -> void:
	if command == "占领" and bm.phase == 0 and bm.state == BattleManager.State.ACTION_MENU and bm.selected_unit == actor and command_at(actor) == command:
		progress.seized = true
		bm.mark_action_spent()
		bm.end_action(false)


func restore_progress(saved: Dictionary) -> void:
	progress = {"rounds_completed": maxi(0, int(saved.get("rounds_completed", 0))), "seized": saved.get("seized", false) == true}


func blocked_cells() -> Array:
	return []


func handle_ai(_actor: Unit) -> bool:
	return false


func captures(_actor: Unit) -> bool:
	return false


func withdraw_on_defeat(_actor: Unit) -> bool:
	return false


func on_enemy_turn(_turn: int) -> void:
	pass


func on_unit_removed(_actor: Unit) -> void:
	pass


func after_defeat(_id: StringName) -> void:
	pass


func after_combat(_attacker: Unit, _defender: Unit) -> void:
	pass


func record_combat_hit(_attacker: Unit, _defender: Unit, _weapon: Weapon) -> void:
	pass


func on_unit_dropped(_rescuer: Unit, _target: Unit, _cell: Vector2i) -> void:
	pass


func on_action_finalized(_actor: Unit) -> void:
	pass
