extends RefCounted

## 管理第 19—21 章的运粮、采石场和外城目标，包括护送路线、警报增援与破甲进度。

const RELICS := preload("res://scene/level/quarry_relics.gd")
const GRAIN_ROUTES := {
	"north": {"action": Vector2i(9, 5), "gate": Vector2i(10, 5), "meet": Vector2i(14, 6), "command": "移桩", "section": "练兵场开路"},
	"east": {"action": Vector2i(22, 12), "gate": Vector2i(22, 11), "meet": Vector2i(21, 8), "command": "开门", "section": "覆棚侧道开路"},
}
const GRAIN_IDS := ["grain_a", "grain_b"]
const GRAIN_YARD := Rect2i(13, 6, 7, 5)
const GRAIN_EXIT_GATE := Vector2i(17, 2)
const GRAIN_EXIT := Vector2i(17, 1)
const QUARRY_SIGNAL := {
	"lower_signal": {"action": Vector2i(6, 14), "gate": Vector2i(6, 13), "section": "亮明下坡", "actor": "lower_rescue", "exit": Vector2i(3, 19)},
	"upper_signal": {"action": Vector2i(21, 10), "gate": Vector2i(21, 9), "section": "接通上坡", "actor": "upper_rescue", "exit": Vector2i(4, 19)},
}
const CITY_ROUTES := {
	"plaza_open": {"action": Vector2i(8, 9), "command": "接应", "section": "广场放行", "actor": "registry_group", "exit": Vector2i(10, 19)},
	"water_open": {"action": Vector2i(20, 15), "command": "开门", "section": "运水小门", "actor": "water_group", "exit": Vector2i(18, 19)},
}
const WATER_GATE := Vector2i(20, 16)
const QUARRY_APPROACH := Vector2i(13, 6)

var _owner: WeakRef
var rules: RefCounted:
	get:
		return _owner.get_ref()
var bm: BattleManager
var level: Level
var chapter: int
var relics: RELICS

func _init(owner_rules) -> void:
	_owner = weakref(owner_rules)
	bm = owner_rules.bm
	level = owner_rules.level
	chapter = owner_rules.chapter
	relics = RELICS.new(bm, level)

## 三章分别核对粮车、工队与城内护送目标，依据保护对象和交付进度判定结果。
func outcome() -> int:
	var progress: Dictionary = rules.progress
	if rules.unit("te") == null:
		bm.defeat_message = "忒倒下了。"
		return -1
	match chapter:
		19:
			if progress.get("grain_delivered", false):
				return 1
			if GRAIN_IDS.all(func(id): return rules.unit(id) == null):
				bm.defeat_message = "运粮车尽数被毁，霜门失去了这批救援粮。"
				return -1
		20:
			var safe_count := _safe_count(QUARRY_SIGNAL)
			if safe_count == 0 and _living_count(QUARRY_SIGNAL) == 0:
				bm.defeat_message = "救援队没能从采石场撤出去。"
				return -1
			if safe_count > 0 and _living_count(QUARRY_SIGNAL) == 0 and _all_open(QUARRY_SIGNAL) and progress.get("chief_arrived", false) and rules.unit("chief") == null:
				return 1
		21:
			var safe_count := _safe_count(CITY_ROUTES)
			if safe_count + _living_count(CITY_ROUTES) < CITY_ROUTES.size():
				bm.defeat_message = "有一批军民没能抵达南门。交接中止。"
				return -1
			if safe_count == CITY_ROUTES.size():
				return 1
	return 0

func prepare_chapter_start() -> void:
	if chapter == 20:
		_sync_armor()
		relics.ensure_available()

func prepare_chapter_clear() -> void:
	if chapter == 20:
		relics.dismiss_deputy()

## 读档后用进度复原地图开口和首领破甲状态。
func restore_progress() -> void:
	var progress: Dictionary = rules.progress
	match chapter:
		19:
			for route in GRAIN_ROUTES:
				if progress.get(route + "_open", false):
					_open(GRAIN_ROUTES[route].gate)
			if progress.get("grain_loaded", false):
				_open(GRAIN_EXIT_GATE)
		20:
			for flag in QUARRY_SIGNAL:
				if progress.get(flag, false):
					_open(QUARRY_SIGNAL[flag].gate)
			_sync_armor()
		21:
			if progress.get("water_open", false):
				_open(WATER_GATE)

func command_at(actor: Unit) -> String:
	var cell := actor.cell
	var progress: Dictionary = rules.progress
	match chapter:
		19:
			for route in GRAIN_ROUTES:
				var entry: Dictionary = GRAIN_ROUTES[route]
				if cell == entry.action and not progress.get(route + "_open", false):
					return entry.command
			var chosen: String = progress.get("grain_route", "")
			if GRAIN_ROUTES.has(chosen) and cell == GRAIN_ROUTES[chosen].meet and not progress.get("grain_loading", false):
				if not _enemy_near(cell):
					return "交接"
		20:
			for flag in QUARRY_SIGNAL:
				if cell == QUARRY_SIGNAL[flag].action and not progress.get(flag, false):
					return "举旗"
		21:
			for flag in CITY_ROUTES:
				var entry: Dictionary = CITY_ROUTES[flag]
				if cell == entry.action and not progress.get(flag, false):
					return entry.command
	return ""

func perform_command(actor: Unit, command: String) -> void:
	var progress: Dictionary = rules.progress
	match [chapter, command]:
		[19, "移桩"], [19, "开门"]:
			var route := "north" if command == "移桩" else "east"
			var entry: Dictionary = GRAIN_ROUTES[route]
			if not progress.has("grain_route"):
				progress["grain_route"] = route
			progress[route + "_open"] = true
			_open(entry.gate)
			await _play(entry.section)
		[19, "交接"]:
			var haine := _activate("Haine")
			if haine == null:
				await bm.open_dialogue("系统", ["请先让卸粮场留出一个接应位置。"] as Array[String])
			else:
				progress["grain_loading"] = true
				relics.grant_spear(haine)
				await _play("两家碰面")
		[20, "举旗"]:
			var flag := "lower_signal" if actor.cell == QUARRY_SIGNAL.lower_signal.action else "upper_signal"
			var entry: Dictionary = QUARRY_SIGNAL[flag]
			progress[flag] = true
			_open(entry.gate)
			await _play(entry.section)
		[21, "接应"], [21, "开门"]:
			var flag := "plaza_open" if command == "接应" else "water_open"
			progress[flag] = true
			if flag == "water_open":
				_open(WATER_GATE)
			await _play(CITY_ROUTES[flag].section)
			if _all_open(CITY_ROUTES):
				progress["inspector_arrived"] = _activate("Enemy/Chief") != null
				await _play("两张名册")
	bm.end_action(outcome() <= 0)

## 按章在敌军回合检查警报、通路或回合数，再激活预摆的首领。
func on_enemy_turn(turn: int) -> void:
	if chapter == 21 and _all_open(CITY_ROUTES) and not rules.progress.get("inspector_arrived", false):
		rules.progress["inspector_arrived"] = _activate("Enemy/Chief") != null
	if chapter != 20 or turn < 2 or rules.progress.get("chief_arrived", false):
		return
	var chief := _activate("Enemy/Chief")
	if chief == null:
		return
	rules.progress["chief_arrived"] = true
	_sync_armor()
	await _play("石料过肩")
	await rules._approach(chief, QUARRY_APPROACH, chief.move)
	chief.has_acted = true

## 装粮需要院内安全。装完后推进粮车，其余章节按各自开放的路线推进护送对象。
func end_round(_turn: int) -> void:
	match chapter:
		19:
			var progress: Dictionary = rules.progress
			if not progress.get("grain_loading", false):
				return
			if not progress.get("grain_loaded", false) and not _grain_yard_contested():
				progress["grain_loaded"] = true
				_open(GRAIN_EXIT_GATE)
				await _play("等装完粮")
			if progress.get("grain_loaded", false):
				for id in GRAIN_IDS:
					await _advance_escort(id, GRAIN_EXIT)
					if progress.get("escaped_" + id, false):
						progress["grain_delivered"] = true
						break
		20:
			if not rules.progress.get("armor_broken", false):
				relics.ensure_available()
			await _advance_routes(QUARRY_SIGNAL)
		21:
			await _advance_routes(CITY_ROUTES)

func handle_ai(actor: Unit) -> bool:
	if actor.team != 2:
		return false
	actor.has_acted = true
	return true

func withdraw_on_defeat(actor: Unit) -> bool:
	return chapter == 20 and relics.withdraw_deputy(actor)

func on_unit_dropped(_rescuer: Unit, target: Unit, cell: Vector2i) -> void:
	var routes := QUARRY_SIGNAL if chapter == 20 else CITY_ROUTES
	if chapter not in [20, 21]:
		return
	for flag in routes:
		var entry: Dictionary = routes[flag]
		if str(target.unit_id) == entry.actor and cell == entry.exit and rules.progress.get(flag, false):
			rules._escape(target)

func on_unit_removed(actor: Unit) -> void:
	if chapter in [19, 20, 21] and actor.team == 0:
		relics.recover_from(actor)

func record_combat_hit(attacker: Unit, defender: Unit, weapon: Weapon) -> void:
	if chapter == 20 and attacker.team == 0 and defender.unit_id == &"chief" and not rules.progress.get("armor_broken", false) and BattleCalculator.is_sacred_weapon(weapon):
		rules.progress["armor_broken"] = true
		rules.progress["armor_line_pending"] = true
		_sync_armor()

func after_combat(_attacker: Unit, _defender: Unit) -> void:
	if chapter != 20:
		return
	if rules.progress.get("armor_line_pending", false):
		rules.progress.erase("armor_line_pending")
		await _play("裂角将护甲松脱")
	if not rules.progress.get("armor_broken", false):
		relics.ensure_available()

func _advance_routes(routes: Dictionary) -> void:
	for flag in routes:
		if rules.progress.get(flag, false):
			var entry: Dictionary = routes[flag]
			await _advance_escort(entry.actor, entry.exit)

func _advance_escort(id: String, cell: Vector2i) -> void:
	var actor: Unit = rules.unit(id)
	if actor == null or actor.carried_by != null:
		return
	await rules._approach(actor, cell, actor.move)
	if actor.cell == cell:
		rules._escape(actor)

func _safe_count(routes: Dictionary) -> int:
	return routes.values().filter(func(entry): return rules.progress.get("escaped_" + entry.actor, false)).size()

func _living_count(routes: Dictionary) -> int:
	return routes.values().filter(func(entry): return rules.unit(entry.actor) != null).size()

func _all_open(routes: Dictionary) -> bool:
	return routes.keys().all(func(flag): return rules.progress.get(flag, false))

func _grain_yard_contested() -> bool:
	return bm.units.any(func(actor): return actor.team == 1 and actor.hp > 0 and GRAIN_YARD.has_point(actor.cell))

func _enemy_near(cell: Vector2i) -> bool:
	return bm.units.any(func(actor):
		var offset: Vector2i = actor.cell - cell
		return actor.team == 1 and actor.hp > 0 and absi(offset.x) + absi(offset.y) <= 1)

func _activate(path: NodePath) -> Unit:
	var actor := level.units_node.get_node_or_null(path) as Unit
	if actor == null or bm.units.has(actor):
		return actor
	var cell := _arrival_cell(actor)
	if cell == Unit.OFF_MAP_CELL:
		return null
	actor.cell = cell
	actor.position = Vector2(cell) * Global.TILE_SIZE
	actor.show()
	bm.add_unit(actor)
	return actor

func _arrival_cell(actor: Unit) -> Vector2i:
	var origin_cell := actor.cell
	for distance in range(0, 6):
		for row in range(-distance, distance + 1):
			var horizontal := distance - absi(row)
			for column in [-horizontal, horizontal]:
				var cell := origin_cell + Vector2i(column, row)
				if bm.get_unit_at(cell) == null and Pathfinder.get_terrain_cost(bm.tile_map, cell, actor.move_table) > 0:
					return cell
	return Unit.OFF_MAP_CELL

func _sync_armor() -> void:
	var chief := level.units_node.get_node_or_null("Enemy/Chief") as Unit
	if chief != null:
		chief.set_meta("armor_intact", not rules.progress.get("armor_broken", false))
		chief.set_meta("armor_exposed", true)

func _open(cell: Vector2i) -> void:
	rules._tile(cell, rules.FLOOR)

func _play(section: String) -> void:
	await level.play_sections([section])
