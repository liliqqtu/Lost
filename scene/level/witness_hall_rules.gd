extends RefCounted

## 管理证人会合、开门与撤离。记录每位证人的进度，并在通关时把结果带入后续剧情。

const ROSTER := preload("res://scene/level/chapter_roster.gd")
const RELICS := preload("res://scene/level/quarry_relics.gd")
const MINGJIE := "res://data/items/weapon_mingjie.tres"
const EAST_GATE := Vector2i(24, 12)
const ROUTES := {
	"west_open": {"cell": Vector2i(7, 9), "exit": Vector2i(6, 21), "unit": "witness_group", "command": "接应", "section": "从席上撤出"},
	"east_open": {"cell": Vector2i(24, 13), "exit": Vector2i(24, 21), "unit": "guard_group", "command": "开门", "section": "栅门外的近卫"},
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
	relics = RELICS.new(bm, level)

func outcome() -> int:
	if rules.unit("te") == null:
		bm.defeat_message = "忒倒下了。"
		return -1
	var everyone_safe := true
	for route in ROUTES.values():
		var id: String = route.unit
		if rules.progress.get("escaped_" + id, false):
			continue
		if rules.unit(id) == null:
			bm.defeat_message = "有一批人没能撤出王座厅。"
			return -1
		everyone_safe = false
	return 1 if everyone_safe and rules.unit("chief") == null else 0

func command_at(actor: Unit) -> String:
	for flag in ROUTES:
		if actor.cell == ROUTES[flag].cell and not rules.progress.get(flag, false):
			return ROUTES[flag].command
	return ""

## 记录接应或开门进度，后续回合使用开通的路线推进友军。
func perform_command(actor: Unit, _command: String) -> void:
	for flag in ROUTES:
		var route: Dictionary = ROUTES[flag]
		if actor.cell != route.cell:
			continue
		rules.progress[flag] = true
		if flag == "east_open":
			_open_gate()
			AudioManager.play_se(AudioCatalog.SE_DOOR_OPEN)
		await level.play_sections([route.section])
		break
	bm.end_action(outcome() <= 0)

func restore_progress() -> void:
	if rules.progress.get("east_open", false):
		_open_gate()

## 达宁首次加入时补齐单位和鸣戒，并记录跨章加入标记。
func prepare_chapter_clear() -> void:
	if level.story_flags.get("daning_joined", false):
		return
	var daning: Unit = rules.unit("daning")
	if daning == null:
		var cell := Vector2i(14, 22)
		for column in range(11, 19):
			var candidate_cell := Vector2i(column, 22)
			if bm.get_unit_at(candidate_cell) == null:
				cell = candidate_cell
				break
		daning = ROSTER.spawn(level, "daning", cell, 0, {})
		bm.add_unit(daning)
	var sword := (load(MINGJIE) as Weapon).duplicate() as Weapon
	if daning.add_item(sword):
		daning.equip_item(sword)
	else:
		ConvoyStore.add(sword)
	level.story_flags["daning_joined"] = true

func handle_ai(actor: Unit) -> bool:
	return actor.unit_id in [&"witness_group", &"guard_group"]

## 推进已开通路线上的护送对象，抵达出口后登记撤离。
func end_round(_turn: int) -> void:
	for flag in ROUTES:
		if not rules.progress.get(flag, false):
			continue
		var route: Dictionary = ROUTES[flag]
		var actor: Unit = rules.unit(route.unit)
		if actor == null or actor.carried_by != null:
			continue
		await rules._approach(actor, route.exit, actor.move)
		if actor.cell == route.exit:
			rules._escape(actor)

func on_unit_dropped(_rescuer: Unit, target: Unit, cell: Vector2i) -> void:
	for flag in ROUTES:
		var route: Dictionary = ROUTES[flag]
		if rules.progress.get(flag, false) and str(target.unit_id) == route.unit and cell == route.exit:
			rules._escape(target)
			return

func on_unit_removed(actor: Unit) -> void:
	if actor.team == 0:
		relics.recover_from(actor)

func withdraw_on_defeat(_actor: Unit) -> bool:
	return false

func _open_gate() -> void:
	rules._tile(EAST_GATE, rules.FLOOR)
