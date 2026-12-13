extends RefCounted

## 处理封铃关的拾取、携带、放置与合印。以关卡进度记录铃的位置和魔王状态，供目标提示与读档复原使用。

const RELICS := preload("res://scene/level/quarry_relics.gd")
const MARKER := preload("res://scene/level/story_map_marker.gd")
const PICKUP_CELLS := [Vector2i(15, 12), Vector2i(17, 12), Vector2i(16, 11), Vector2i(16, 13)]
const THRONE_CELL := Vector2i(16, 4)
const BELL_ROUTES := {
	"south": {"rack": Vector2i(20, 18), "rail": Vector2i(21, 18), "name": "南龛"},
	"north": {"rack": Vector2i(24, 5), "rail": Vector2i(24, 6), "name": "北台"},
	"west": {"rack": Vector2i(5, 10), "rail": Vector2i(5, 11), "name": "西廊"},
}

var _owner: WeakRef
var rules: RefCounted:
	get:
		return _owner.get_ref()
var bm: BattleManager
var level: Level
var relics: RELICS

func _init(owner_rules) -> void:
	_owner = weakref(owner_rules)
	bm = owner_rules.bm
	level = owner_rules.level
	relics = RELICS.new(bm, level, Vector2i(19, 24))

func prepare_chapter_start() -> void:
	var chief: Unit = rules.unit("chief")
	if chief != null:
		chief.hp = clampi(ceili(chief.max_hp * 0.85), 1, chief.max_hp)
		chief.update_hp_bar()
	restore_progress()
	relics.ensure_available()

func prepare_chapter_clear() -> void:
	relics.dismiss_deputy()

## 读档后用进度恢复破甲标记、掉落提示和面板目标。
func restore_progress() -> void:
	var chief: Unit = rules.unit("chief")
	if chief != null:
		chief.set_meta("seal_bound", true)
		chief.set_meta("armor_intact", not rules.progress.get("armor_broken", false))
		chief.set_meta("armor_exposed", true)
	for bell in BELL_ROUTES:
		_update_drop_marker(bell)
	_update_objectives()

func outcome() -> int:
	if rules.unit("te") == null:
		bm.defeat_message = "忒倒下了。回声台的封门尚未合上。"
		return -1
	return 1 if BELL_ROUTES.keys().all(func(bell): return rules.progress.get(bell + "_sealed", false)) else 0

func command_at(actor: Unit) -> String:
	var cell := actor.cell
	var carried := _carried_bell(actor)
	if not carried.is_empty() and cell == BELL_ROUTES[carried].rack:
		return "归位"
	if carried.is_empty() and not _pickup_bell(cell).is_empty():
		return "取铃"
	if rules.progress.get("seals_ready", false):
		for bell in BELL_ROUTES:
			if cell == BELL_ROUTES[bell].rail and not rules.progress.get(bell + "_sealed", false):
				return "落闸"
	return ""

## 取铃记录持有人，归位解除携带，落闸完成对应的一路封印。
func perform_command(actor: Unit, command: String) -> void:
	var cell := actor.cell
	match command:
		"取铃":
			var bell := _pickup_bell(cell)
			var recovered: bool = rules.progress.has(bell + "_drop")
			rules.progress[bell + "_claimed"] = true
			rules.progress[bell + "_owner"] = str(actor.unit_id)
			rules.progress.erase(bell + "_drop")
			remember_foothold(actor)
			_update_drop_marker(bell)
			_update_objectives()
			if not recovered and not rules.progress.get("rack_opened", false):
				rules.progress["rack_opened"] = true
				await level.play_sections(["拆开同鸣架"])
			await bm.open_dialogue("系统", ["%s携带着%s的铃。" % [actor.unit_name, BELL_ROUTES[bell].name]] as Array[String])
		"归位":
			var bell := _carried_bell(actor)
			rules.progress.erase(bell + "_owner")
			rules.progress.erase(bell + "_foot")
			rules.progress[bell + "_placed"] = true
			_update_objectives()
			await level.play_sections(["铃回旧架"])
		"落闸":
			for bell in BELL_ROUTES:
				if cell == BELL_ROUTES[bell].rail:
					rules.progress[bell + "_sealed"] = true
					await level.play_sections(["三班落闸"])
					break
	bm.end_action(outcome() <= 0)

func bell_status() -> Array[String]:
	var lines: Array[String] = []
	for bell in BELL_ROUTES:
		var status := "仍在同鸣架上"
		if rules.progress.get(bell + "_sealed", false):
			status = "封门已落下"
		elif rules.progress.get(bell + "_placed", false):
			status = "已归位"
		elif rules.progress.has(bell + "_owner"):
			var carrier: Unit = rules.unit(rules.progress[bell + "_owner"])
			if carrier != null:
				status = "%s携带中" % carrier.unit_name
		elif rules.progress.has(bell + "_drop"):
			var dropped: Array = rules.progress[bell + "_drop"]
			status = "掉在（%d,%d）" % [dropped[0], dropped[1]]
		lines.append("%s的铃：%s。" % [BELL_ROUTES[bell].name, status])
	return lines

## 记录携铃者最后可落脚的位置，供退场时放置掉落的铃。
func remember_foothold(actor: Unit) -> void:
	var bell := _carried_bell(actor)
	if not bell.is_empty() and _is_walkable(actor.cell):
		rules.progress[bell + "_foot"] = [actor.cell.x, actor.cell.y]

func on_unit_removed(actor: Unit) -> void:
	if actor.team != 0:
		return
	relics.recover_from(actor)
	var bell := _carried_bell(actor)
	if bell.is_empty():
		return
	remember_foothold(actor)
	var fallback: Vector2i = PICKUP_CELLS[0]
	rules.progress[bell + "_drop"] = rules.progress.get(bell + "_foot", [fallback.x, fallback.y])
	rules.progress.erase(bell + "_owner")
	rules.progress.erase(bell + "_foot")
	_update_drop_marker(bell)

func record_combat_hit(attacker: Unit, defender: Unit, weapon: Weapon) -> void:
	if attacker.team == 0 and defender.unit_id == &"chief" and not rules.progress.get("armor_broken", false) \
			and BattleCalculator.is_sacred_weapon(weapon):
		rules.progress["armor_broken"] = true
		rules.progress["armor_line_pending"] = true
		defender.set_meta("armor_intact", false)

func after_combat(_attacker: Unit, _defender: Unit) -> void:
	if rules.progress.get("armor_line_pending", false):
		rules.progress.erase("armor_line_pending")
		await level.play_sections(["王座前的交战/圣物命中"])
	await _check_repelled()
	_ensure_holy_weapon()

func end_round(_turn: int) -> void:
	await _check_repelled()
	_ensure_holy_weapon()

func handle_ai(_actor: Unit) -> bool:
	return false

func withdraw_on_defeat(actor: Unit) -> bool:
	return relics.withdraw_deputy(actor)

func _check_repelled() -> void:
	var chief: Unit = rules.unit("chief")
	if chief == null or not rules.progress.get("armor_broken", false) or chief.hp * 2 > chief.max_hp:
		return
	var previous_focus := bm.cutscene_focus
	bm.cutscene_focus = chief
	await rules._approach(chief, THRONE_CELL, 8)
	await level.play_sections(["王座下的退路"])
	bm.cutscene_focus = previous_focus
	rules._escape(chief)
	rules.progress["demon_repelled"] = true
	_update_objectives()

func _ensure_holy_weapon() -> void:
	if not rules.progress.get("armor_broken", false) and rules.unit("chief") != null and rules.unit("te") != null:
		relics.ensure_available()

func _carried_bell(actor: Unit) -> String:
	for bell in BELL_ROUTES:
		if rules.progress.get(bell + "_owner", "") == str(actor.unit_id):
			return bell
	return ""

func _pickup_bell(cell: Vector2i) -> String:
	for bell in BELL_ROUTES:
		var dropped: Array = rules.progress.get(bell + "_drop", [])
		if not dropped.is_empty() and cell == Vector2i(int(dropped[0]), int(dropped[1])):
			return bell
	if cell in PICKUP_CELLS:
		for bell in BELL_ROUTES:
			if not rules.progress.get(bell + "_claimed", false):
				return bell
	return ""

func _is_walkable(cell: Vector2i) -> bool:
	var te: Unit = rules.unit("te")
	return te != null and Pathfinder.get_terrain_cost(bm.tile_map, cell, te.move_table) > 0

## 三枚铃的状态和魔王是否退却共同决定能否开始落闸。
func _update_objectives() -> void:
	rules.progress["all_bells_claimed"] = BELL_ROUTES.keys().all(func(bell): return rules.progress.get(bell + "_claimed", false))
	rules.progress["seals_ready"] = rules.progress.get("demon_repelled", false) \
			and BELL_ROUTES.keys().all(func(bell): return rules.progress.get(bell + "_placed", false))

func _update_drop_marker(bell: String) -> void:
	var marker_name := "DroppedBell_" + bell
	var previous := bm.tile_map.get_node_or_null(marker_name)
	if previous != null:
		bm.tile_map.remove_child(previous)
		previous.queue_free()
	var dropped: Array = rules.progress.get(bell + "_drop", [])
	if dropped.is_empty():
		return
	var marker := MARKER.new()
	var cell := Vector2i(int(dropped[0]), int(dropped[1]))
	marker.name = marker_name
	marker.rules = rules
	marker.position = Vector2(cell) * Global.TILE_SIZE
	marker.z_index = 3
	bm.tile_map.add_child(marker)
