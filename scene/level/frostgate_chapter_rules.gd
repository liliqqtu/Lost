class_name FrostgateChapterRules
extends RefCounted

## 第十三至十五章专属机制控制器：
## Ch13 山雾火盆（「点火」点亮西/东路与山坡警戒转主动）+ 保护莫丹 + 全歼与双灯均亮胜利
## Ch14 东桥桥头与西坡双处「接管」（阻断第3回合西坡折返波）+ 击退柯瑟后双赈粮车过东桥北岸「交接」+ 娅芮加入
## Ch15 马厩「开闩」护送双家眷至外街撤离 + 第3回合北墙缺口追兵 + 弓库防御（敌占败）+ 第6回合家兵归来解锁正院门「接管」

const CH13_WEST_BRAZIER := Vector2i(4, 9)
const CH13_EAST_BRAZIER := Vector2i(17, 9)

const CH14_EAST_BRIDGE := Vector2i(15, 8)
const CH14_WEST_SLOPE := Vector2i(4, 6)
const CH14_UNLOAD_WEST := Vector2i(11, 2)
const CH14_UNLOAD_EAST := Vector2i(16, 2)

const CH15_VAULT_CELL := Vector2i(6, 3)
const CH15_SIDE_DOOR := Vector2i(3, 13)
const CH15_OUTER_EXIT := Vector2i(1, 17)
const CH15_EAST_GATE := Vector2i(22, 10)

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
		13:
			if rules.unit("modan") == null:
				bm.defeat_message = "莫丹倒下了，无人吹响号角通知地窖中人。"
				return -1
			var enemies_left := bm.units.any(func(actor: Unit): return actor.team == 1)
			if p.get("west_brazier", false) and p.get("east_brazier", false) and not enemies_left:
				return 1
			return 0
		14:
			if rules.unit("yarui") == null:
				bm.defeat_message = "娅芮倒下了，霜门的交接无法继续。"
				return -1
			for cid in ["cart_west", "cart_east"]:
				if rules.unit(cid) == null and not p.get("escaped_" + cid, false):
					bm.defeat_message = "赈粮车被毁，粮食未能送到等候的村民手里。"
					return -1
			if p.get("escaped_cart_west", false) and p.get("escaped_cart_east", false):
				return 1
			return 0
		15:
			if p.get("vault_lost", false):
				bm.defeat_message = "敌军控制了弓库入口，北院失去圣弓的保管权。"
				return -1
			if rules.unit("eve") == null:
				bm.defeat_message = "伊芙倒下了，无法继续护卫弓库。"
				return -1
			for fid in ["retainer_1", "retainer_2"]:
				if rules.unit(fid) == null and not p.get("escaped_" + fid, false):
					bm.defeat_message = "偏门的撤离队伍遭到拦截。"
					return -1
			return 1 if p.get("east_gate_captured", false) else 0
	return 0


func withdraw_on_defeat(_actor: Unit) -> bool:
	return false


func restore_progress() -> void:
	var p := _progress()
	if chapter == 13 and bm.fog != null:
		if p.get("west_brazier", false):
			bm.fog.add_light_source(CH13_WEST_BRAZIER, 6)
		if p.get("east_brazier", false):
			bm.fog.add_light_source(CH13_EAST_BRAZIER, 6)
	elif chapter == 15:
		if p.get("side_door", false):
			rules._tile(CH15_SIDE_DOOR, rules.FLOOR)


func command_at(actor: Unit) -> String:
	var p := _progress()
	var cell := actor.cell
	match chapter:
		13:
			if cell == CH13_WEST_BRAZIER and not p.get("west_brazier", false):
				return "点火"
			if cell == CH13_EAST_BRAZIER and not p.get("east_brazier", false):
				return "点火"
		14:
			if cell == CH14_EAST_BRIDGE and not p.get("east_bridge", false):
				return "接管"
			if cell == CH14_WEST_SLOPE and not p.get("west_slope", false):
				return "接管"
		15:
			if not p.get("side_door", false) and absi(cell.x - CH15_SIDE_DOOR.x) + absi(cell.y - CH15_SIDE_DOOR.y) == 1:
				return "开闩"
			if cell == CH15_EAST_GATE and p.get("retainers_returned", false) \
					and _ch15_family_safe() and not p.get("east_gate_captured", false):
				return "接管"
	return ""


func perform_command(actor: Unit, command: String) -> void:
	var p := _progress()
	var cell := actor.cell
	match [chapter, command]:
		[13, "点火"]:
			if cell == CH13_WEST_BRAZIER and not p.get("west_brazier", false):
				p["west_brazier"] = true
				bm.fog.add_light_source(CH13_WEST_BRAZIER, 6)
				await level.play_sections(["点亮西路"])
			elif cell == CH13_EAST_BRAZIER and not p.get("east_brazier", false):
				p["east_brazier"] = true
				bm.fog.add_light_source(CH13_EAST_BRAZIER, 6)
				await level.play_sections(["点亮东路"])
			if p.get("west_brazier", false) and p.get("east_brazier", false) and not p.get("horn_blown", false):
				p["horn_blown"] = true
				_awaken_ch13_slope_ambushers()
				await level.play_sections(["号声传回去"])
		[14, "接管"]:
			if cell == CH14_EAST_BRIDGE and not p.get("east_bridge", false):
				p["east_bridge"] = true
				await level.play_sections(["接管桥头"])
			elif cell == CH14_WEST_SLOPE and not p.get("west_slope", false):
				p["west_slope"] = true
				await level.play_sections(["接管西坡"])
		[15, "开闩"]:
			if not p.get("side_door", false):
				p["side_door"] = true
				rules._tile(CH15_SIDE_DOOR, rules.FLOOR)
				AudioManager.play_se(AudioCatalog.SE_DOOR_OPEN)
				await level.play_sections(["偏门开闩"])
		[15, "接管"]:
			if cell == CH15_EAST_GATE:
				p["east_gate_captured"] = true
	bm.end_action(outcome() <= 0)


func on_player_turn(turn: int) -> void:
	var p := _progress()
	if chapter == 14 and turn == 3 and not p.get("west_slope", false) and not p.get("west_wave_played", false):
		p["west_wave_played"] = true
		await level.play_sections(["一面折回来的旗"])
	elif chapter == 15 and turn == 3 and not p.get("breach_wave_played", false):
		p["breach_wave_played"] = true
		await level.play_sections(["第二队搬运人"])


func on_enemy_phase_end(_turn: int) -> void:
	if chapter != 15:
		return
	for enemy in bm.units:
		if is_instance_valid(enemy) and enemy.team == 1 and enemy.hp > 0 \
				and enemy.carried_by == null and enemy.cell == CH15_VAULT_CELL:
			_progress()["vault_lost"] = true
			return


func end_round(turn: int) -> void:
	var p := _progress()
	if chapter == 14:
		if p.get("east_bridge", false) and p.get("west_slope", false) and rules.unit("chief") == null:
			if not p.get("carts_crossing", false):
				p["carts_crossing"] = true
				await level.play_sections(["车辕过桥"])
			for pair in [["cart_west", CH14_UNLOAD_WEST], ["cart_east", CH14_UNLOAD_EAST]]:
				var cid: String = pair[0]
				var target: Vector2i = pair[1]
				if p.get("escaped_" + cid, false):
					continue
				var cart: Unit = rules.unit(cid)
				if cart != null and cart.carried_by == null:
					await _advance_ch14_cart(cart, target)
					if cart.cell == target:
						rules._escape(cart)
	elif chapter == 15:
		if p.get("side_door", false):
			for fid in ["retainer_1", "retainer_2"]:
				if p.get("escaped_" + fid, false):
					continue
				var retainer: Unit = rules.unit(fid)
				if retainer != null and retainer.carried_by == null:
					await rules._approach(retainer, CH15_OUTER_EXIT, retainer.move)
					if retainer.cell == CH15_OUTER_EXIT:
						rules._escape(retainer)
		if turn >= 6 and not p.get("retainers_returned", false):
			p["retainers_returned"] = true
			await level.play_sections(["家兵归来"])


func handle_ai(actor: Unit) -> bool:
	var id := str(actor.unit_id)
	if chapter == 13 and actor.team == 2 and id == "modan":
		actor.has_acted = true
		return true
	if chapter == 14 and actor.team == 2 and id in ["cart_west", "cart_east"]:
		actor.has_acted = true
		return true
	if chapter == 15 and actor.team == 2 and id in ["retainer_1", "retainer_2"]:
		actor.has_acted = true
		return true
	return false


func _awaken_ch13_slope_ambushers() -> void:
	for enemy in bm.units:
		if is_instance_valid(enemy) and enemy.team == 1 and enemy.hp > 0:
			if not enemy.is_boss:
				enemy.ai_mode = Unit.AIMode.ADVANCE
				enemy.ai_alerted = true


func _advance_ch14_cart(cart: Unit, goal: Vector2i) -> void:
	var custom_table := cart.move_table.duplicate()
	for terrain_key in ["山", "山地", "峰", "高山", "河", "河流", "湖", "湖泊"]:
		custom_table[terrain_key] = -1
	var blocked := bm.get_blocked_cells(cart)
	var path := Pathfinder.find_path(bm.tile_map, cart.cell, goal, custom_table, blocked)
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


func _ch15_family_safe() -> bool:
	var p := _progress()
	return p.get("escaped_retainer_1", false) and p.get("escaped_retainer_2", false)
