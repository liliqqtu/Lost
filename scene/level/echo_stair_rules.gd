extends RefCounted

## 处理第二十二章的两处接应、撤离与敲轨诱敌。根据单位和接应状态判定胜负。

const RELICS := preload("res://scene/level/quarry_relics.gd")
const CONTACTS := {
	"west_contact": {"cell": Vector2i(7, 12), "exit": Vector2i(6, 20), "unit": "keeper", "section": "西平台接应"},
	"east_contact": {"cell": Vector2i(21, 11), "exit": Vector2i(22, 20), "unit": "rack_team", "section": "东平台接应"},
}
const RAIL_CELL := Vector2i(14, 17)
const STAIR_CELL := Vector2i(14, 10)
const LURE_CELL := Vector2i(14, 13)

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
	relics = RELICS.new(bm, level, Vector2i(14, 20))

func prepare_chapter_start() -> void:
	restore_progress()
	relics.ensure_available()

func prepare_chapter_clear() -> void:
	relics.dismiss_deputy()

func restore_progress() -> void:
	var chief: Unit = rules.unit("chief")
	rules.progress["rail_available"] = chief != null
	if chief != null:
		chief.set_meta("armor_intact", not rules.progress.get("armor_broken", false))
		chief.set_meta("armor_exposed", true)

func outcome() -> int:
	if rules.unit("te") == null:
		bm.defeat_message = "忒倒下了。"
		return -1
	var all_safe := true
	for route in CONTACTS.values():
		var id: String = route.unit
		if rules.progress.get("escaped_" + id, false):
			continue
		if rules.unit(id) == null:
			bm.defeat_message = "接应对象没能从台阶撤出。"
			return -1
		all_safe = false
	return 1 if all_safe and _both_contacts() and rules.unit("chief") == null else 0

## 先开放两处接应。两处完成且首领还在场时，敲轨才可用。
func command_at(actor: Unit) -> String:
	var cell := actor.cell
	for flag in CONTACTS:
		if cell == CONTACTS[flag].cell and not rules.progress.get(flag, false):
			return "接应"
	if cell == RAIL_CELL and _both_contacts() and rules.unit("chief") != null and not rules.progress.get("rail_struck", false):
		return "敲轨"
	return ""

func perform_command(actor: Unit, command: String) -> void:
	if command == "敲轨":
		rules.progress["rail_struck"] = true
		await _play("无面将转身")
	else:
		for flag in CONTACTS:
			var route: Dictionary = CONTACTS[flag]
			if actor.cell == route.cell:
				rules.progress[flag] = true
				await _play(route.section)
				break
	bm.end_action(outcome() <= 0)

func handle_ai(actor: Unit) -> bool:
	var id := str(actor.unit_id)
	if id == "chief":
		var cell := LURE_CELL if rules.progress.get("rail_struck", false) else STAIR_CELL
		var previous_cell := actor.cell
		await rules._approach(actor, cell, actor.move)
		if actor.cell != previous_cell:
			actor.has_acted = true
			return true
	return id in ["keeper", "rack_team"]

## 轮末推进已接应的友军。被救援携带的单位由放下事件处理到达。
func end_round(_turn: int) -> void:
	if not rules.progress.get("armor_broken", false) and rules.unit("chief") != null:
		relics.ensure_available()
	for flag in CONTACTS:
		if not rules.progress.get(flag, false):
			continue
		var route: Dictionary = CONTACTS[flag]
		var actor: Unit = rules.unit(route.unit)
		if actor == null or actor.carried_by != null:
			continue
		await rules._approach(actor, route.exit, actor.move)
		if actor.cell == route.exit:
			rules._escape(actor)

func on_unit_dropped(_rescuer: Unit, target: Unit, cell: Vector2i) -> void:
	for flag in CONTACTS:
		var route: Dictionary = CONTACTS[flag]
		if rules.progress.get(flag, false) and str(target.unit_id) == route.unit and cell == route.exit:
			rules._escape(target)
			return

func withdraw_on_defeat(actor: Unit) -> bool:
	return relics.withdraw_deputy(actor)

func on_unit_removed(actor: Unit) -> void:
	if actor.team == 0:
		relics.recover_from(actor)
	elif actor.unit_id == &"chief":
		rules.progress["rail_available"] = false

func record_combat_hit(attacker: Unit, defender: Unit, weapon: Weapon) -> void:
	if attacker.team == 0 and defender.unit_id == &"chief" and not rules.progress.get("armor_broken", false) \
			and BattleCalculator.is_sacred_weapon(weapon):
		rules.progress["armor_broken"] = true
		rules.progress["armor_line_pending"] = true
		defender.set_meta("armor_intact", false)

func after_combat(_attacker: Unit, _defender: Unit) -> void:
	if rules.progress.get("armor_line_pending", false):
		rules.progress.erase("armor_line_pending")
		await _play("平台上的伤口")
	if not rules.progress.get("armor_broken", false) and rules.unit("chief") != null:
		relics.ensure_available()

func _both_contacts() -> bool:
	return rules.progress.get("west_contact", false) and rules.progress.get("east_contact", false)

func _play(section: String) -> void:
	await level.play_sections([section])
