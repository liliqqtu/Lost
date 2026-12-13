class_name FrostmarchChapterRules
extends RefCounted

## 第十六至十八章专属机制控制器：
## Ch16 「清障」「接应」「掩护」+ 裂角将追踪 + 家眷与全员先后「撤离」+ S弓替补
## Ch17 西/东闸「断流」淹没浅滩阻断援军 + 灰侯双闸后圣物破甲 + S弓替补
## Ch18 南/北「接船」（敌占暂停）+「送小艇」/飞行「救出+放下」救断台滞留者 + 三批转运与舒洛加入

const SNAPPED_BOW_PATH := "res://data/items/weapon_snapped_string_bow.tres"
const SNIPER_SCENE_PATH := "res://scene/character/units/enemy/sniper_m.tscn"
const EVE_CLASS_PATH := "res://data/class_data/eve.tres"

const CH16_BARRICADE_CELL := Vector2i(7, 6)
const CH16_BANNERMAN_CELL := Vector2i(20, 6)
const CH16_COVER_CELL := Vector2i(7, 10)
const CH16_EXIT_CELLS := [Vector2i(2, 17), Vector2i(3, 17)]
const CH16_PURSUIT_CELLS := [
	Vector2i(13, 2), Vector2i(12, 5), Vector2i(10, 7),
	Vector2i(8, 9), Vector2i(6, 10), Vector2i(4, 12),
]

const CH17_WEST_SLUICE := Vector2i(4, 9)
const CH17_EAST_SLUICE := Vector2i(21, 8)
const CH17_FLOOD_CELLS := {"west": Vector2i(5, 6), "east": Vector2i(20, 6)}
const CH17_BACKUP_CELL := Vector2i(11, 19)

const CH18_SOUTH_MOORING := Vector2i(10, 11)
const CH18_NORTH_MOORING := Vector2i(10, 6)
const CH18_TOWROPE_CELL := Vector2i(20, 11)
const CH18_ISLET_MIN := Vector2i(4, 8)
const CH18_ISLET_MAX := Vector2i(6, 9)
const CH18_BATCHES := ["batch_1", "batch_2", "batch_3"]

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

func prepare_chapter_start() -> void:
	if chapter in [16, 17]:
		var fallback := Vector2i(10, 7) if chapter == 16 else CH17_BACKUP_CELL
		_ensure_sacred_bow_carrier(fallback)
	if chapter == 17:
		_sync_ch17_state()

func restore_progress() -> void:
	var p := _progress()
	if chapter == 16:
		if p.get("barricade_cleared", false):
			rules._tile(CH16_BARRICADE_CELL, rules.FLOOR)
		var idx := clampi(int(p.get("pursuit_step", 0)), 0, CH16_PURSUIT_CELLS.size() - 1)
		var pursuer := _ch16_pursuer()
		if pursuer != null:
			pursuer.cell = CH16_PURSUIT_CELLS[idx]
			pursuer.position = Vector2(pursuer.cell) * Global.TILE_SIZE
	elif chapter == 17:
		_sync_ch17_state()

func _sync_ch17_state() -> void:
	var p := _progress()
	_apply_ch17_floods()
	var chief: Unit = rules.unit("chief")
	if chief != null:
		if p.get("armor_broken", false):
			chief.remove_meta("armor_intact")
		else:
			chief.set_meta("armor_intact", true)
		chief.set_meta("sluices_drained", p.get("west", false) and p.get("east", false))

func outcome() -> int:
	var p := _progress()
	if rules.unit("te") == null and not p.get("escaped_te", false):
		bm.defeat_message = "忒倒下了。"
		return -1
	match chapter:
		16:
			for id in ["villager_a", "villager_b", "bannerman"]:
				if rules.unit(id) == null and not p.get("escaped_" + id, false):
					bm.defeat_message = "未能护住所有撤离同伴，防线散了。"
					return -1
			return 1 if p.get("escaped_te", false) else 0
		17:
			return 1 if rules.unit("chief") == null else 0
		18:
			for bid in CH18_BATCHES:
				if rules.unit(bid) == null and not p.get("escaped_" + bid, false):
					bm.defeat_message = "南岸待渡的民夫遭遇不测，渡口彻底失守了。"
					return -1
			if not p.get("stranded_safe", false) and not p.get("escaped_stranded_elder", false) and rules.unit("stranded_elder") == null:
				bm.defeat_message = "孤立断台上的滞留者遇害了。"
				return -1
			return 1 if int(p.get("ferried_batches", 0)) >= CH18_BATCHES.size() else 0
	return 0

func withdraw_on_defeat(_actor: Unit) -> bool:
	return false

func command_at(actor: Unit) -> String:
	var p := _progress()
	var cell := actor.cell
	match chapter:
		16:
			if not p.get("barricade_cleared", false) and _dist(cell, CH16_BARRICADE_CELL) == 1:
				return "清障"
			if not p.get("met_bannerman", false) and _dist(cell, CH16_BANNERMAN_CELL) <= 1:
				return "接应"
			if cell == CH16_COVER_CELL and int(p.get("cover_used_turn", -1)) != bm.turn and _can_cover_with_snapped_bow(actor):
				return "掩护"
			if cell in CH16_EXIT_CELLS and _ch16_can_escape(actor):
				return "撤离"
		17:
			if (cell == CH17_WEST_SLUICE and not p.get("west", false)) or (cell == CH17_EAST_SLUICE and not p.get("east", false)):
				return "断流"
		18:
			if (cell == CH18_SOUTH_MOORING and not p.get("south_mooring", false)) or (cell == CH18_NORTH_MOORING and not p.get("north_mooring", false)):
				return "接船"
			if cell == CH18_TOWROPE_CELL and not p.get("stranded_safe", false) and rules.unit("stranded_elder") != null:
				return "送小艇"
	return ""

func perform_command(actor: Unit, command: String) -> void:
	var p := _progress()
	var cell := actor.cell
	match [chapter, command]:
		[16, "清障"]:
			p["barricade_cleared"] = true
			rules._tile(CH16_BARRICADE_CELL, rules.FLOOR)
			AudioManager.play_se(AudioCatalog.SE_DOOR_OPEN)
			await level.play_sections(["清开粮道"])
		[16, "接应"]:
			p["met_bannerman"] = true
			await level.play_sections(["接住旗手"])
		[16, "掩护"]:
			p["cover_used_turn"] = bm.turn
			p["cover_count"] = int(p.get("cover_count", 0)) + 1
			if not p.get("cover_dialogue_played", false):
				p["cover_dialogue_played"] = true
				await level.play_sections(["掩护过桥"])
			else:
				await bm.open_dialogue(actor.unit_name, ["弓弦再响，这一轮把裂角将压在坡后了。"])
		[16, "撤离"]:
			if actor.unit_id == &"te":
				p["te_exit_cue"] = true
			rules._escape(actor)
		[17, "断流"]:
			var sections: Array = []
			if cell == CH17_WEST_SLUICE and not p.get("west", false):
				p["west"] = true
				sections.append("西渠回流")
			elif cell == CH17_EAST_SLUICE and not p.get("east", false):
				p["east"] = true
				sections.append("东渠回流")
			_sync_ch17_state()
			if p.get("west", false) and p.get("east", false) and not p.get("both_sluices_played", false):
				p["both_sluices_played"] = true
				sections.append("两声闸响/" + ("雷恩在场" if rules.unit("reyn") != null else "雷恩不在场"))
			if not sections.is_empty():
				await level.play_sections(sections)
		[18, "接船"]:
			if cell == CH18_SOUTH_MOORING:
				p["south_mooring"] = true
			elif cell == CH18_NORTH_MOORING:
				p["north_mooring"] = true
			if p.get("south_mooring", false) and p.get("north_mooring", false) and not p.get("both_moored_played", false):
				p["both_moored_played"] = true
				await level.play_sections(["摆稳两头"])
		[18, "送小艇"]:
			p["stranded_safe"] = true
			p["stranded_via_towrope"] = true
			var elder: Unit = rules.unit("stranded_elder")
			if elder != null:
				rules._escape(elder)
			await level.play_sections(["断台接人/船工从下游接回"])
	if outcome() > 0:
		bm.end_action(false)
	else:
		bm.end_action()

func on_player_turn(turn: int) -> void:
	var p := _progress()
	if chapter == 16 and turn == 1 and not p.get("pine_road_cue", false):
		p["pine_road_cue"] = true
		await level.play_sections(["松林里有路"])
	elif chapter == 16 and turn == 3 and not level.story_flags.get("te_ch12_promoted", false) \
			and not p.get("te_promotion_prompted", false) and bm.interaction.talk_scene != null:
		var te: Unit = rules.unit("te")
		if te != null and te.carried_by == null and bm.promotion != null:
			p["te_promotion_prompted"] = true
			await level.trigger_te_promotion()
	elif chapter == 17 and turn == 1 and not p.get("dike_foot_cue", false):
		p["dike_foot_cue"] = true
		await level.play_sections(["堤脚回话"])

func on_enemy_turn(turn: int) -> void:
	if chapter != 16:
		return
	var p := _progress()
	if int(p.get("cover_used_turn", -1)) == turn:
		return
	var pursuer := _ch16_pursuer()
	var step := int(p.get("pursuit_step", 0))
	if pursuer == null or step + 1 >= CH16_PURSUIT_CELLS.size():
		return
	var next_cell: Vector2i = CH16_PURSUIT_CELLS[step + 1]
	await _move_pursuer(pursuer, next_cell)
	p["pursuit_step"] = step + 1
	if step + 1 == 1:
		await level.play_sections(["裂角将迫近/从营地出来"])
	elif step + 1 == 3:
		await level.play_sections(["裂角将迫近/到了桥边"])

func on_enemy_phase_end(_turn: int) -> void:
	if chapter != 18:
		return
	var p := _progress()
	for pair in [["south_mooring", CH18_SOUTH_MOORING], ["north_mooring", CH18_NORTH_MOORING]]:
		var mooring_cell: Vector2i = pair[1]
		for actor in bm.units:
			if is_instance_valid(actor) and actor.team == 1 and actor.hp > 0 and actor.carried_by == null and actor.cell == mooring_cell:
				p[pair[0]] = false

func end_round(_turn: int) -> void:
	var p := _progress()
	if chapter == 16:
		var movers: Array[String] = []
		if p.get("barricade_cleared", false):
			movers.append_array(["villager_a", "villager_b"])
		if p.get("met_bannerman", false):
			movers.append("bannerman")
		for uid in movers:
			if p.get("escaped_" + uid, false):
				continue
			var actor: Unit = rules.unit(uid)
			if actor != null and actor.carried_by == null:
				await rules._approach(actor, CH16_EXIT_CELLS[0], actor.move)
				if actor.cell in CH16_EXIT_CELLS:
					rules._escape(actor)
	elif chapter == 18:
		if not p.get("south_mooring", false) or not p.get("north_mooring", false):
			return
		var done := int(p.get("ferried_batches", 0))
		if done == 0 and rules.unit("batch_1") != null:
			rules._escape(rules.unit("batch_1"))
			p["ferried_batches"] = 1
			await level.play_sections(["三船离岸/第一批"])
		elif done == 1 and rules.unit("batch_2") != null:
			rules._escape(rules.unit("batch_2"))
			p["ferried_batches"] = 2
			await level.play_sections(["三船离岸/第二批"])
		elif done == 2 and p.get("stranded_safe", false) and rules.unit("batch_3") != null:
			rules._escape(rules.unit("batch_3"))
			if rules.unit("stranded_elder") != null:
				rules._escape(rules.unit("stranded_elder"))
			p["ferried_batches"] = 3
			await level.play_sections(["三船离岸/第三批"])

func on_unit_dropped(_rescuer: Unit, target: Unit, cell: Vector2i) -> void:
	if target == null:
		return
	var p := _progress()
	if chapter == 16 and str(target.unit_id) in ["villager_a", "villager_b", "bannerman"] and cell in CH16_EXIT_CELLS:
		rules._escape(target)
		return
	if chapter == 18 and target.unit_id == &"stranded_elder" and not _on_islet(cell) and not p.get("stranded_safe", false):
		p["stranded_safe"] = true
		p["stranded_via_flier"] = true
		await level.play_sections(["断台接人/舒洛接回滞留者"])

func on_unit_removed(actor: Unit) -> void:
	if not (chapter in [16, 17]) or actor == null or actor.team != 0:
		return
	if not _has_snapped_bow(actor):
		return
	var bow := _take_snapped_bow(actor)
	if bow == null:
		return
	for ally in bm.units:
		if is_instance_valid(ally) and ally != actor and ally.team == 0 and ally.rank_bow >= Weapon.WeaponRank.S:
			if ally.add_item(bow):
				return
	ConvoyStore.add(bow)
	_ensure_sacred_bow_carrier(Vector2i(10, 7) if chapter == 16 else CH17_BACKUP_CELL, actor)

func record_combat_hit(attacker: Unit, defender: Unit, weapon: Weapon) -> void:
	if chapter != 17 or defender == null or defender.unit_id != &"chief":
		return
	var p := _progress()
	if not bool(defender.get_meta("armor_intact", false)):
		return
	if p.get("west", false) and p.get("east", false) and BattleCalculator.is_sacred_weapon(weapon):
		defender.remove_meta("armor_intact")
		p["armor_broken"] = true
		p["_pending_armor_break_line"] = true

func after_combat(_attacker: Unit, _defender: Unit) -> void:
	if chapter == 17 and _progress().get("_pending_armor_break_line", false):
		_progress().erase("_pending_armor_break_line")
		await level.play_sections(["首战与破甲/圣物破甲"])

func handle_ai(actor: Unit) -> bool:
	var id := str(actor.unit_id)
	if chapter == 16 and actor.team == 2 and id in ["villager_a", "villager_b", "bannerman"]:
		actor.has_acted = true
		return true
	if chapter == 18 and actor.team == 2 and (id == "stranded_elder" or id in CH18_BATCHES or id == "shuluo"):
		actor.has_acted = true
		return true
	return false

func blocked_cells() -> Array[Vector2i]:
	if chapter == 16:
		var pursuer := _ch16_pursuer()
		return [pursuer.cell] if pursuer != null and pursuer.visible else []
	return []

func _ensure_sacred_bow_carrier(fallback_cell: Vector2i, exclude: Unit = null) -> void:
	var carrier: Unit = null
	var any_s_bow := false
	for ally in bm.units:
		if not is_instance_valid(ally) or ally == exclude or ally.team != 0:
			continue
		if _has_snapped_bow(ally):
			carrier = ally
			break
		if ally.rank_bow >= Weapon.WeaponRank.S and any_s_bow == false:
			any_s_bow = true
	if carrier != null:
		return
	var bow := _pull_snapped_bow_from_convoy()
	if bow == null:
		bow = load(SNAPPED_BOW_PATH).duplicate() as Item
	for ally in bm.units:
		if is_instance_valid(ally) and ally != exclude and ally.team == 0 and ally.rank_bow >= Weapon.WeaponRank.S:
			if ally.add_item(bow):
				ally.equip_item(bow)
				level.story_flags["snapped_string_bow_granted"] = true
				return
	ConvoyStore.add(bow)
	if not any_s_bow and rules.unit("loting_archer") == null:
		_spawn_loting_archer(fallback_cell)

func _spawn_loting_archer(origin: Vector2i) -> void:
	var packed := load(SNIPER_SCENE_PATH) as PackedScene
	if packed == null:
		return
	var archer := packed.instantiate() as Unit
	var cell := _find_free_cell(origin, archer)
	archer.name = "LotingArcher"
	archer.unit_id = &"loting_archer"
	archer.unit_name = "洛汀教弓士"
	archer.info = "受北院派遣增援的洛汀教弓士，随身带着备用的破邪圣弓。"
	archer.class_data = load(EVE_CLASS_PATH)
	archer.team = 0
	archer.lv = 15
	archer.max_hp = 34
	archer.hp = 34
	archer.str = 15
	archer.skl = 18
	archer.spd = 16
	archer.def_h = 10
	archer.res = 7
	archer.luk = 10
	archer.move = 5
	archer.rank_bow = Weapon.WeaponRank.S
	archer.weapon_xp = {Weapon.WeaponType.BOW: 251}
	archer.cell = cell
	archer.position = Vector2(cell) * Global.TILE_SIZE
	level.units_node.add_child(archer)
	bm.add_unit(archer)
	var bow := _pull_snapped_bow_from_convoy()
	if bow == null:
		bow = load(SNAPPED_BOW_PATH).duplicate() as Item
	archer.add_item(bow)
	archer.equip_item(bow)
	var steel := load("res://data/items/fe8/steel_bow.tres") as Item
	if steel != null:
		archer.add_item(steel.duplicate() as Item)

func _find_free_cell(origin: Vector2i, actor: Unit) -> Vector2i:
	for radius in range(0, 5):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var c := origin + Vector2i(dx, dy)
				if bm.tile_map.get_cell_tile_data(c) != null \
						and Pathfinder.get_terrain_cost(bm.tile_map, c, actor.move_table) > 0 \
						and Pathfinder.can_stop_at(actor, c, bm.units):
					return c
	return origin

func _apply_ch17_floods() -> void:
	if not bm.tile_map.tile_set.has_meta("story_water"):
		return
	var water: Vector3i = bm.tile_map.tile_set.get_meta("story_water")
	for flag in CH17_FLOOD_CELLS:
		if _progress().get(flag, false):
			bm.tile_map.set_cell(CH17_FLOOD_CELLS[flag], water.x, Vector2i(water.y, water.z))

func _move_pursuer(pursuer: Unit, dest: Vector2i) -> void:
	var prev_focus := bm.cutscene_focus
	bm.cutscene_focus = pursuer
	var occ := bm.get_unit_at(dest)
	if occ != null:
		await _displace_unit(occ)
	var path: Array[Vector2i] = [pursuer.cell]
	var step := pursuer.cell
	while step.x != dest.x:
		step.x += signi(dest.x - step.x)
		path.append(step)
	while step.y != dest.y:
		step.y += signi(dest.y - step.y)
		path.append(step)
	if path.size() > 1:
		pursuer._animate_step(path, 0)
		await pursuer._end_move
	pursuer.cell = dest
	bm.cutscene_focus = prev_focus

func _displace_unit(actor: Unit) -> void:
	for offset: Vector2i in [Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP]:
		var c: Vector2i = actor.cell + offset
		if Pathfinder.get_terrain_cost(bm.tile_map, c, actor.move_table) > 0 and bm.get_unit_at(c) == null:
			await bm.move_unit(actor, c)
			return

func _can_cover_with_snapped_bow(actor: Unit) -> bool:
	return actor.rank_bow >= Weapon.WeaponRank.S and _has_snapped_bow(actor)

func _has_snapped_bow(actor: Unit) -> bool:
	return actor.inventory.any(func(it): return it != null and it.item_id == &"snapped_string_bow")

func _take_snapped_bow(actor: Unit) -> Item:
	for i in range(actor.inventory.size() - 1, -1, -1):
		var it: Item = actor.inventory[i]
		if it != null and it.item_id == &"snapped_string_bow":
			actor.remove_item_at(i)
			return it
	return null

func _pull_snapped_bow_from_convoy() -> Item:
	for it in ConvoyStore.items.duplicate():
		if it != null and it.item_id == &"snapped_string_bow":
			ConvoyStore.remove_item(it)
			return it
	return null

func _ch16_evacuees_safe() -> bool:
	var p := _progress()
	return p.get("escaped_villager_a", false) and p.get("escaped_villager_b", false) and p.get("escaped_bannerman", false)

func _ch16_can_escape(actor: Unit) -> bool:
	if actor.carried_unit != null or not _ch16_evacuees_safe():
		return false
	if actor.unit_id == &"te":
		return not bm.units.any(func(other): return other != actor and other.team == 0)
	return true

func _ch16_pursuer() -> Unit:
	return level.units_node.get_node_or_null("Enemy/CrackedHorn") as Unit

func _on_islet(cell: Vector2i) -> bool:
	return cell.x >= CH18_ISLET_MIN.x and cell.x <= CH18_ISLET_MAX.x \
		and cell.y >= CH18_ISLET_MIN.y and cell.y <= CH18_ISLET_MAX.y

func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
