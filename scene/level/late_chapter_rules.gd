class_name LateChapterRules
extends RefCounted

## 第十至十二章专属机制控制器：
## Ch10 两条街口清敌接应文书 + 递令短演出 + 守备所验印
## Ch11 接出军需官与车夫 + 凯德说服旧班 / 击破运粮木栅 + 双路择近撤离 + 双波追兵 + 宝箱
## Ch12 南巡站取账 + 双哨位举旗/失守降旗 + 重车限走桥面 + 过桥手势 + 朔恩说得

const CH10_EAST_GATE := Vector2i(16, 7)
const CH10_WEST_GATE := Vector2i(3, 7)
const CH10_DUTY_DOOR := Vector2i(10, 3)

const CH11_QM_CELL := Vector2i(4, 13)
const CH11_CARTER_CELL := Vector2i(20, 13)
const CH11_GRAIN_WALL := Vector2i(5, 5)
const CH11_SENTRY_DOOR := Vector2i(18, 5)
const CH11_EXIT_CELL := Vector2i(12, 1)

const CH12_PATROL_DOOR := Vector2i(7, 18)
const CH12_BRIDGE_FLAG := Vector2i(16, 14)
const CH12_SHOAL_FLAG := Vector2i(8, 13)
const CH12_SAFE_CELL := Vector2i(5, 2)

var _owner: WeakRef
var rules: RefCounted:
	get:
		return _owner.get_ref()
var bm: BattleManager
var level
var chapter: int


func _init(owner_rules) -> void:
	_owner = weakref(owner_rules)
	bm = owner_rules.bm
	level = owner_rules.level
	chapter = owner_rules.chapter


func _progress() -> Dictionary:
	return rules.progress


func outcome() -> int:
	var p := _progress()
	if rules.unit("te") == null and not p.get("escaped_te", false):
		bm.defeat_message = "忒倒下了。"
		return -1
	match chapter:
		10:
			return 1 if p.get("verified_seal", false) else 0
		11:
			if rules.unit("quartermaster") == null and not p.get("escaped_quartermaster", false):
				bm.defeat_message = "军需官倒下了，队伍失去了能说明盖印经过的证人。"
				return -1
			if rules.unit("carter") == null and not p.get("escaped_carter", false):
				bm.defeat_message = "车夫倒下了，队伍失去了当日经手出入库的证人。"
				return -1
			return 1 if p.get("escaped_te", false) else 0
		12:
			if rules.unit("ledger_cart") == null and not p.get("escaped_ledger_cart", false):
				bm.defeat_message = "账车被毁，白桥巡站的原件未能送到北岸。"
				return -1
			for wid in ["quartermaster", "carter"]:
				if rules.unit(wid) == null and not p.get("escaped_" + wid, false):
					bm.defeat_message = "护送的证人倒下了。"
					return -1
			return 1 if p.get("escaped_te", false) else 0
	return 0


func withdraw_on_defeat(actor: Unit) -> bool:
	if chapter == 10 and actor.unit_id == &"miko":
		_progress()["withdrew_miko"] = true
		actor.hide()
		return true
	return false


func restore_progress() -> void:
	var p := _progress()
	if chapter == 11:
		if p.get("grain_gate", false):
			rules._tile(CH11_GRAIN_WALL, rules.FLOOR)
		if p.get("sentry_door", false):
			rules._tile(CH11_SENTRY_DOOR, rules.FLOOR)
		if p.get("sergeant_opened", false):
			_pacify_old_squad()


func command_at(actor: Unit) -> String:
	var p := _progress()
	var cell := actor.cell
	match chapter:
		10:
			if cell == CH10_EAST_GATE and not p.get("receipt", false) and rules.unit("east_guard") == null:
				return "接应"
			if cell == CH10_WEST_GATE and not p.get("ledger_copy", false) and rules.unit("west_guard") == null:
				return "接应"
			if cell == CH10_DUTY_DOOR and p.get("receipt", false) and p.get("ledger_copy", false) and not p.get("verified_seal", false):
				return "验印"
		11:
			if cell == CH11_QM_CELL and not p.get("met_quartermaster", false):
				return "接应"
			if cell == CH11_CARTER_CELL and not p.get("met_carter", false):
				return "接应"
			if not p.get("sentry_door", false) and absi(cell.x - CH11_SENTRY_DOOR.x) + absi(cell.y - CH11_SENTRY_DOOR.y) == 1 and _find_door_opener(actor) != null:
				return "开门"
			if cell == CH11_EXIT_CELL and actor.unit_id == &"te" and _ch11_witnesses_safe() and not p.get("escaped_te", false):
				return "集合"
		12:
			if cell == CH12_PATROL_DOOR and not p.get("ledgers_loaded", false):
				return "取账"
			if cell == CH12_BRIDGE_FLAG and not p.get("bridge_flag", false):
				return "举旗"
			if cell == CH12_SHOAL_FLAG and not p.get("shoal_flag", false):
				return "举旗"
			if cell == CH12_SAFE_CELL and actor.unit_id == &"te" and p.get("all_escorts_safe", false) and not p.get("escaped_te", false):
				return "收队"
	return ""


func perform_command(actor: Unit, command: String) -> void:
	var p := _progress()
	var cell := actor.cell
	match [chapter, command]:
		[10, "接应"]:
			if cell == CH10_EAST_GATE:
				p["receipt"] = true
				await level.play_sections(["接到收条"])
			elif cell == CH10_WEST_GATE:
				p["ledger_copy"] = true
				await level.play_sections(["接到水册副本"])
		[10, "验印"]:
			p["verified_seal"] = true
		[11, "接应"]:
			if cell == CH11_QM_CELL:
				p["met_quartermaster"] = true
				await level.play_sections(["接出军需官"])
			elif cell == CH11_CARTER_CELL:
				p["met_carter"] = true
				await level.play_sections(["接出车夫"])
		[11, "开门"]:
			var opener := _find_door_opener(actor)
			if opener != null:
				opener.remaining_uses -= 1
				if opener.remaining_uses <= 0:
					actor.remove_item(opener)
			open_ch11_sentry_door()
			await bm.open_dialogue("", ["打开了换班哨口！"])
		[11, "集合"]:
			rules._escape(actor)
			bm.finalize_action()
			return
		[12, "取账"]:
			p["ledgers_loaded"] = true
			await level.play_sections(["南巡站取账"])
			await _check_ch12_bridge_banner()
		[12, "举旗"]:
			if cell == CH12_BRIDGE_FLAG:
				p["bridge_flag"] = true
			elif cell == CH12_SHOAL_FLAG:
				p["shoal_flag"] = true
			await _check_ch12_bridge_banner()
		[12, "收队"]:
			rules._escape(actor)
			bm.finalize_action()
			return
	bm.end_action(outcome() <= 0)


func on_relay_used(_actor: Unit, _target: Unit) -> void:
	var p := _progress()
	if chapter == 10 and not p.get("relay_talk", false):
		p["relay_talk"] = true
		await level.play_sections(["雨棚下递令"])


func open_ch11_sentry_door() -> void:
	if _progress().get("sentry_door", false):
		return
	_progress()["sentry_door"] = true
	rules._tile(CH11_SENTRY_DOOR, rules.FLOOR)
	AudioManager.play_se(AudioCatalog.SE_DOOR_OPEN)


func on_sergeant_talked() -> void:
	_progress()["sergeant_opened"] = true
	open_ch11_sentry_door()
	_pacify_old_squad()


func _pacify_old_squad() -> void:
	for id in ["old_guard_a", "old_guard_b"]:
		var soldier: Unit = rules.unit(id)
		if soldier != null and soldier.team == 1:
			soldier.team = 2
			soldier.ai_mode = Unit.AIMode.HOLD


func after_wall_broken(cell: Vector2i) -> void:
	if chapter != 11 or cell != CH11_GRAIN_WALL or _progress().get("grain_gate", false):
		return
	_progress()["grain_gate"] = true
	await level.play_sections(["敲开运粮门"])
	await _spawn_named_wave("grain_pursuers")


func on_player_turn(turn: int) -> void:
	if chapter == 11 and turn == 3 and not _progress().get("shift_wave", false):
		_progress()["shift_wave"] = true
		await level.play_sections(["追上换班队"])
	elif chapter == 12 and turn == 2 and not _progress().get("ch12_wave", false):
		_progress()["ch12_wave"] = true
		await level.play_sections(["第一拨追兵"])


func on_enemy_phase_end(_turn: int) -> void:
	if chapter != 12:
		return
	var p := _progress()
	var dropped := false
	for enemy in bm.units:
		if not is_instance_valid(enemy) or enemy.team != 1 or enemy.hp <= 0 or enemy.carried_by != null:
			continue
		if enemy.cell == CH12_BRIDGE_FLAG and p.get("bridge_flag", false):
			p["bridge_flag"] = false
			dropped = true
		elif enemy.cell == CH12_SHOAL_FLAG and p.get("shoal_flag", false):
			p["shoal_flag"] = false
			dropped = true
	if dropped:
		await bm.open_dialogue("", ["敌军占住了哨位，旗帜重新降下。"])


func end_round(_turn: int) -> void:
	var p := _progress()
	if chapter == 11:
		for pair in [["met_quartermaster", "quartermaster"], ["met_carter", "carter"]]:
			if not p.get(pair[0], false) or p.get("escaped_" + pair[1], false):
				continue
			var worker: Unit = rules.unit(pair[1])
			if worker == null or worker.carried_by != null:
				continue
			await _step_ch11_escort(worker)
	elif chapter == 12:
		if not (p.get("ledgers_loaded", false) and p.get("bridge_flag", false) and p.get("shoal_flag", false)):
			return
		for wid in ["quartermaster", "carter"]:
			if p.get("escaped_" + wid, false):
				continue
			var witness: Unit = rules.unit(wid)
			if witness != null and witness.carried_by == null:
				await rules._approach(witness, CH12_SAFE_CELL, witness.move)
				if witness.cell == CH12_SAFE_CELL:
					rules._escape(witness)
		await _check_ch12_signal()
		if not p.get("escaped_ledger_cart", false):
			var cart: Unit = rules.unit("ledger_cart")
			if cart != null and cart.carried_by == null:
				await _advance_ch12_cart(cart)
				if cart.cell == CH12_SAFE_CELL:
					rules._escape(cart)
		if p.get("escaped_quartermaster", false) and p.get("escaped_carter", false) \
				and p.get("escaped_ledger_cart", false) and not p.get("all_escorts_safe", false):
			p["all_escorts_safe"] = true
			await level.play_sections(["北岸报数"])


func handle_ai(actor: Unit) -> bool:
	var id := str(actor.unit_id)
	if chapter == 11 and actor.team == 2 and id in ["quartermaster", "carter", "sergeant", "old_guard_a", "old_guard_b"]:
		actor.has_acted = true
		return true
	if chapter == 12 and actor.team == 2 and id in ["quartermaster", "carter", "ledger_cart", "shuoen"]:
		actor.has_acted = true
		return true
	return false


func _step_ch11_escort(worker: Unit) -> void:
	var path := Pathfinder.find_path(bm.tile_map, worker.cell, CH11_EXIT_CELL, worker.move_table, bm.get_blocked_cells(worker))
	if path.size() > 1:
		await rules._approach(worker, CH11_EXIT_CELL, 5)
		if worker.cell == CH11_EXIT_CELL:
			rules._escape(worker)
		return
	var staging := Vector2i(11, 7)
	if worker.cell != staging:
		await rules._approach(worker, staging, 5)


func _advance_ch12_cart(cart: Unit) -> void:
	var custom_table := cart.move_table.duplicate()
	for terrain_key in ["浅滩", "楼梯", "滩涂", "河", "河流", "海", "深海"]:
		custom_table[terrain_key] = -1
	var blocked := bm.get_blocked_cells(cart)
	var path := Pathfinder.find_path(bm.tile_map, cart.cell, CH12_SAFE_CELL, custom_table, blocked)
	if path.size() <= 1:
		return
	var budget := maxi(1, cart.move)
	var dest := cart.cell
	for i in range(1, path.size()):
		var step: Vector2i = path[i]
		var cost := Pathfinder.get_terrain_cost(bm.tile_map, step, custom_table)
		if cost < 0 or step in blocked:
			break
		budget -= cost
		if budget < 0:
			break
		if Pathfinder.can_stop_at(cart, step, bm.units):
			dest = step
	if dest != cart.cell:
		var prev_focus := bm.cutscene_focus
		bm.cutscene_focus = cart
		await bm.move_unit(cart, dest)
		bm.cutscene_focus = prev_focus


func _check_ch12_bridge_banner() -> void:
	var p := _progress()
	if p.get("ledgers_loaded", false) and p.get("bridge_flag", false) and p.get("shoal_flag", false) \
			and not p.get("bridge_banner_played", false):
		p["bridge_banner_played"] = true
		await level.play_sections(["桥面与河滩"])


func _check_ch12_signal() -> void:
	var p := _progress()
	if p.get("escaped_quartermaster", false) and p.get("escaped_carter", false) \
			and not p.get("escaped_ledger_cart", false) and not p.get("signal_played", false):
		p["signal_played"] = true
		var both_present := rules.unit("reyn") != null and rules.unit("vera") != null
		await level.play_sections(["换手势/雷恩与薇拉在场" if both_present else "换手势/其他情况"])


func _ch11_witnesses_safe() -> bool:
	var p := _progress()
	return p.get("escaped_quartermaster", false) and p.get("escaped_carter", false)


func _find_door_opener(actor: Unit) -> Item:
	if actor == null:
		return null
	var thief_skill := actor.class_data != null and actor.class_data.job_name in ["盗贼", "侠盗", "暗杀者"]
	for item in actor.inventory:
		if item == null:
			continue
		if item.effect_id == &"doorkey" and item.remaining_uses > 0:
			return item
		if thief_skill and item.effect_id == &"lockpick" and item.remaining_uses > 0:
			return item
	return null


func _spawn_named_wave(wave_tag: String) -> void:
	for entry in level.LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()):
		if entry.size() < 5 or str(entry[4].get("event_wave", "")) != wave_tag:
			continue
		var actor = level.ROSTER.find_unit_node(level.units_node, entry)
		if actor == null or actor.visible:
			continue
		if not Pathfinder.can_stop_at(actor, actor.cell, bm.units):
			continue
		actor.show()
		bm.add_unit(actor)
		bm.cutscene_focus = actor
		await level.get_tree().create_timer(0.18).timeout
	bm.cutscene_focus = null
