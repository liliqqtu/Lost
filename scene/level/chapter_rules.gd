extends RefCounted

const FINALE := preload("res://scene/level/finale_objectives.gd")
const LONG_DIKE := preload("res://scene/level/long_dike.gd")
const LATE_RULES := preload("res://scene/level/late_chapter_rules.gd")
const FROSTGATE_RULES := preload("res://scene/level/frostgate_chapter_rules.gd")
const FROSTMARCH_RULES := preload("res://scene/level/frostmarch_chapter_rules.gd")
const GRAIN_ROAD_RULES := preload("res://scene/level/grain_road_rules.gd")
const ECHO_STAIR_RULES := preload("res://scene/level/echo_stair_rules.gd")
const WITNESS_HALL_RULES := preload("res://scene/level/witness_hall_rules.gd")
const BELL_SEALING_RULES := preload("res://scene/level/bell_sealing_rules.gd")
const FLOOR := Vector2i(14, 29)
const WALL := Vector2i(6, 24)
const EXIT_CELLS := [Vector2i(19, 14), Vector2i(20, 14)]
const PROTECTED := {2: ["reyn", "wounded_a", "wounded_b"], 3: ["oren", "mason_a", "mason_b"], 6: ["cade"]}
var level
var bm: BattleManager
var chapter: int
var progress: Dictionary = {}
var dike: LONG_DIKE
var late: RefCounted

func _init(owner, number: int) -> void:
	level = owner
	bm = level.battle_manager
	chapter = number
	if chapter == 8:
		dike = LONG_DIKE.new(self, bm)
	elif chapter == 24:
		late = BELL_SEALING_RULES.new(self)
	elif chapter == 23:
		late = WITNESS_HALL_RULES.new(self)
	elif chapter == 22:
		late = ECHO_STAIR_RULES.new(self)
	elif chapter in [19, 20, 21]:
		late = GRAIN_ROAD_RULES.new(self)
	elif chapter >= 16:
		late = FROSTMARCH_RULES.new(self)
	elif chapter >= 13:
		late = FROSTGATE_RULES.new(self)
	elif chapter >= 10:
		late = LATE_RULES.new(self)

func unit(id: String) -> Unit:
	for actor in bm.units:
		if is_instance_valid(actor) and str(actor.unit_id) == id:
			return actor
	return null

func outcome() -> int:
	if late != null:
		return late.outcome()
	if progress.get("burnt", false):
		bm.defeat_message = "渡船被烧毁了。"
		return -1
	if unit("te") == null and not progress.get("escaped_te", false):
		bm.defeat_message = "忒倒下了。"
		return -1
	for id in PROTECTED.get(chapter, []):
		if unit(id) == null and not progress.get("escaped_" + id, false):
			bm.defeat_message = {2: "病房的伤员倒下了。", 3: "接应的友军倒下了。", 6: "凯德带铃撤离前倒下了。"}[chapter]
			return -1
	var enemies_left := bm.units.any(func(actor): return actor.team == 1)
	match chapter:
		2: return 1 if progress.get("defended", false) else 0
		3: return 1 if progress.get("gate", false) and progress.get("escaped_oren", false) and not enemies_left else 0
		4: return 1 if progress.get("gate", false) else 0
		5: return 1 if progress.get("pier", false) else 0
		6: return 1 if progress.get("escaped_te", false) else 0
		7: return 1 if unit("chief") == null and FINALE.controls_complete(chapter, progress) else 0
		8: return 1 if progress.get("escaped_te", false) and progress.get("second_bell_aboard", false) else 0
		9: return 1 if progress.get("bell_claimed", false) else 0
		_: return 0 if enemies_left else 1

func withdraw_on_defeat(actor: Unit) -> bool:
	if late != null and late.withdraw_on_defeat(actor):
		return true
	if captures(actor):
		progress["herpo_captured" if chapter == 9 else "inspector_withdrew"] = true
		actor.hide()
		return true
	var id := str(actor.unit_id)
	if chapter == 1 and id in ["reyn", "vera"]:
		progress["withdrew_" + id] = true
		actor.hide()
		return true
	return false

func captures(actor: Unit) -> bool:
	return chapter in [9, 21] and actor.unit_id == &"chief"

func after_defeat(id: StringName) -> void:
	if chapter == 1 and id in [&"reyn", &"vera"]:
		var other := "薇拉" if id == &"reyn" else "雷恩"
		await level.play_chapter_dialogue(level.story.collect(["雷恩或薇拉退出战斗"], [other]))
	elif chapter == 5 and id == &"torch":
		await level.play_sections(["争渡中的地图事件/拦下火把手"])

func restore_progress(saved: Dictionary) -> void:
	progress = saved.duplicate(true)
	if late != null:
		late.restore_progress()
		return
	if dike != null:
		dike.apply_flooded_shallows()
		dike.show_warning()
	if chapter == 9 and FINALE.controls_complete(chapter, progress):
		_tile(FINALE.SANCTUARY_GATE_CELL, FLOOR)
	if progress.get("ladder", false):
		_tile(Vector2i(4, 10), FLOOR)
	if progress.get("side_door", false):
		_tile(Vector2i(14, 7), FLOOR)
	if progress.get("gate", false):
		if chapter == 3:
			_tile(Vector2i(13, 2), WALL)
		elif chapter == 4:
			_tile(Vector2i(9, 2), WALL)
			_tile(Vector2i(10, 2), WALL)

func _tile(cell: Vector2i, atlas_cell: Vector2i) -> void:
	# Each chapter has its own masonry; keep the historical FLOOR/WALL API while
	# resolving event replacements to that chapter's actual texture and source.
	var key := "story_floor" if atlas_cell == FLOOR else "story_wall" if atlas_cell == WALL else ""
	if key != "" and bm.tile_map.tile_set.has_meta(key):
		var entry: Vector3i = bm.tile_map.tile_set.get_meta(key)
		bm.tile_map.set_cell(cell, entry.x, Vector2i(entry.y, entry.z))
		return
	bm.tile_map.set_cell(cell, 0, atlas_cell)

func command_at(actor: Unit) -> String:
	if actor == null or actor.team != 0 or actor.carried_by != null:
		return ""
	var cell := actor.cell
	match chapter:
		3:
			if cell == Vector2i(5, 7) and not progress.get("met_oren", false):
				return "接应"
			if cell == Vector2i(4, 9) and progress.get("met_oren", false) and not progress.get("ladder", false):
				return "搭梯"
			if cell == Vector2i(5, 6) and _workers_safe() and not progress.get("escaped_oren", false):
				return "接替"
			if cell == Vector2i(13, 3) and not progress.get("gate", false):
				return "落闸"
		4:
			if cell == Vector2i(13, 7) and actor.unit_id == &"rohan" and not progress.get("side_door", false):
				return "开门"
			if cell == Vector2i(16, 3) and unit("chief") == null and not progress.get("gate", false):
				return "落闸"
		5:
			if cell == Vector2i(6, 5) and not progress.get("oar", false):
				return "调查"
			if cell == Vector2i(11, 11) and unit("chief") == null and unit("torch") == null and not progress.get("burnt", false):
				return "夺取"
		6:
			if cell in EXIT_CELLS and _can_escape(actor):
				return "撤离"
		8:
			var boarding := dike.command_at(actor)
			if not boarding.is_empty():
				return boarding
	if late != null:
		return late.command_at(actor)
	return FINALE.action_at(chapter, cell, progress).get("command", "")

func perform_command(actor: Unit, command: String) -> void:
	if command_at(actor) != command or command.is_empty():
		return
	if late != null:
		bm.commands.action_menu.close()
		await late.perform_command(actor, command)
		return
	bm.commands.action_menu.close()
	if command == "登船":
		await dike.embark(actor)
		return
	var action := FINALE.action_at(chapter, actor.cell, progress)
	if not action.is_empty():
		await _perform_finale_command(action)
		bm.end_action(outcome() <= 0)
		return
	match command:
		"接应":
			progress["met_oren"] = true
			await level.play_sections([_reyn_branch("奥伦的请求")])
		"搭梯":
			progress["ladder"] = true
			_tile(Vector2i(4, 10), FLOOR)
			await level.play_sections(["搭过断阶"])
		"接替":
			_escape(unit("oren"))
			await level.play_sections([_reyn_branch("接替守门")])
		"开门":
			progress["side_door"] = true
			_tile(Vector2i(14, 7), FLOOR)
			AudioManager.play_se(AudioCatalog.SE_DOOR_OPEN)
			await level.play_sections(["检修小门"])
		"落闸":
			progress["gate"] = true
			if chapter == 3:
				_tile(Vector2i(13, 2), WALL)
				await level.play_sections(["放下石闸"])
			else:
				_tile(Vector2i(9, 2), WALL)
				_tile(Vector2i(10, 2), WALL)
				await level.play_sections(["落下北门闸"])
		"调查":
			progress["oar"] = true
			await level.play_sections(["争渡中的地图事件/找回船桨"])
		"夺取":
			progress["pier"] = true
			var branch := "我方已找到船桨" if progress.get("oar", false) else "船桨尚在栈房"
			await level.play_sections(["夺取栈桥/" + branch, "夺取栈桥/靠船"])
		"撤离":
			_escape(actor)
			if actor.unit_id == &"cade":
				await level.play_sections(["凯德过坡口"])
			bm.finalize_action()
			return
	if outcome() > 0:
		bm.end_action(false)
	else:
		bm.end_action()

func _perform_finale_command(action: Dictionary) -> void:
	progress[action.flag] = true
	var sections := [action.section]
	if dike != null and LONG_DIKE.FLOOD_CELLS.has(action.flag):
		dike.apply_flooded_shallows()
	if chapter == 9 and action.command == "封铃" and FINALE.controls_complete(chapter, progress):
		_tile(FINALE.SANCTUARY_GATE_CELL, FLOOR)
		var boss := level.units_node.get_node("Enemy/Chief") as Unit
		boss.show()
		bm.add_unit(boss)
		AudioManager.play_se(AudioCatalog.SE_DOOR_OPEN)
		sections.append("北厅门开")
	if action.flag == "bell_claimed":
		sections.append("取第三枚铃/" + ("伊萨尔在场" if unit("isar") != null else "伊萨尔不在场"))
	await level.play_sections(sections)

func on_player_turn(turn: int) -> void:
	if late != null and late.has_method("on_player_turn"):
		await late.on_player_turn(turn)
	if dike != null:
		dike.show_warning()

func on_enemy_phase_end(turn: int) -> void:
	if late != null and late.has_method("on_enemy_phase_end"):
		await late.on_enemy_phase_end(turn)

func on_relay_used(actor: Unit, target: Unit) -> void:
	if late != null and late.has_method("on_relay_used"):
		await late.on_relay_used(actor, target)

func after_wall_broken(cell: Vector2i) -> void:
	if late != null and late.has_method("after_wall_broken"):
		await late.after_wall_broken(cell)

func on_sergeant_talked() -> void:
	if late != null and late.has_method("on_sergeant_talked"):
		late.on_sergeant_talked()

func on_unit_dropped(rescuer: Unit, target: Unit, cell: Vector2i) -> void:
	if late != null and late.has_method("on_unit_dropped"):
		await late.on_unit_dropped(rescuer, target, cell)

func on_unit_removed(actor: Unit) -> void:
	if late != null and late.has_method("on_unit_removed"):
		late.on_unit_removed(actor)

func on_action_finalized(actor: Unit) -> void:
	if chapter == 24:
		late.remember_foothold(actor)

func record_combat_hit(attacker: Unit, defender: Unit, weapon: Weapon) -> void:
	if late != null and late.has_method("record_combat_hit"):
		late.record_combat_hit(attacker, defender, weapon)

func after_combat(attacker: Unit, defender: Unit) -> void:
	if late != null and late.has_method("after_combat"):
		await late.after_combat(attacker, defender)

func on_enemy_turn(turn: int) -> void:
	if dike != null:
		await dike.advance(turn)
	elif late != null and late.has_method("on_enemy_turn"):
		await late.on_enemy_turn(turn)

func blocked_cells() -> Array[Vector2i]:
	if dike != null:
		return dike.occupied_cells()
	if late != null and late.has_method("blocked_cells"):
		var cells: Array[Vector2i] = []
		cells.assign(late.blocked_cells())
		return cells
	return []

func _workers_safe() -> bool:
	return progress.get("escaped_mason_a", false) and progress.get("escaped_mason_b", false)

func _reyn_branch(heading: String) -> String:
	return heading + ("/雷恩在场" if unit("reyn") != null else "/雷恩未出击或已离开战场")

func _can_escape(actor: Unit) -> bool:
	if actor.carried_unit != null:
		return false
	if actor.unit_id == &"cade":
		return true
	if not progress.get("escaped_cade", false):
		return false
	if actor.unit_id == &"te":
		return not bm.units.any(func(other): return other != actor and other.team == 0)
	return true

func _escape(actor: Unit) -> void:
	if actor == null:
		return
	progress["escaped_" + str(actor.unit_id)] = true
	bm.units.erase(actor)
	actor.hide()

func end_round(turn: int) -> void:
	if late != null:
		await late.end_round(turn)
		return
	if chapter == 2 and turn >= 6:
		progress["defended"] = true
	if chapter == 3 and progress.get("ladder", false):
		for id in ["mason_a", "mason_b"]:
			var worker := unit(id)
			if worker == null or worker.carried_by != null:
				continue
			var exit := Vector2i(2, 13)
			await _approach(worker, exit, 4)
			if worker.cell == exit:
				_escape(worker)
				var text := "我能站。门边那位老人还等着，快去叫他。" if id == "mason_a" else "人齐了。我们都到坡下了。"
				await bm.open_dialogue("", ["瓦匠　" + text])

func handle_ai(actor: Unit) -> bool:
	if late != null and await late.handle_ai(actor):
		return true
	var id := str(actor.unit_id)
	if (chapter == 1 and id.begins_with("convoy_") and actor.team == 2) \
			or (chapter == 2 and id in PROTECTED[2]) \
			or (chapter == 3 and id in PROTECTED[3]) \
			or (chapter == 4 and id == "rohan" and actor.team == 2) \
			or (chapter == 7 and id == "liting" and actor.team == 2):
		actor.has_acted = true
		return true
	if chapter == 5 and id == "torch":
		if not progress.get("torch_started", false):
			progress["torch_started"] = true
			var previous_focus := bm.cutscene_focus
			bm.cutscene_focus = actor
			await level.play_sections(["争渡中的地图事件/火把手起步"])
			bm.cutscene_focus = previous_focus
		var pier := Vector2i(10, 11)
		await _approach(actor, pier, actor.move)
		if actor.cell == pier:
			progress["burnt"] = true
			await bm.open_dialogue("", ["火把手　船着了！往山里走！"])
		actor.has_acted = true
		return true
	return false

func _approach(actor: Unit, goal: Vector2i, budget: int) -> void:
	var path := Pathfinder.find_path(bm.tile_map, actor.cell, goal, actor.move_table, bm.get_blocked_cells(actor))
	var destination := actor.cell
	for index in range(1, path.size()):
		var cell: Vector2i = path[index]
		if cell in bm.get_blocked_cells(actor):
			break
		budget -= Pathfinder.get_terrain_cost(bm.tile_map, cell, actor.move_table)
		if budget < 0:
			break
		if Pathfinder.can_stop_at(actor, cell, bm.units):
			destination = cell
	if destination != actor.cell:
		var previous_focus := bm.cutscene_focus
		bm.cutscene_focus = actor
		await bm.move_unit(actor, destination)
		bm.cutscene_focus = previous_focus
