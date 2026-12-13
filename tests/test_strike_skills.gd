extends "res://tests/test_case.gd"

## 验证日耀、瞬杀、流星雨在命中、耐久耗尽和地图或特写演出中的结算。

const SOL := preload("res://data/skills/sol.tres")
const LETHALITY := preload("res://data/skills/lethality.tres")
const ASTRA := preload("res://data/skills/astra.tres")
const KEEP_EDGE := preload("res://data/skills/keep_edge.tres")
const SWORD_GUARD := preload("res://scripts/battle_sword_guard.gd")

class PresentationProbe extends Node:
	var names: Array[String] = []
	var damages: Array[int] = []
	var healed := 0
	func play(_a, _d, _sequence, _terrain_a, _terrain_d) -> void:
		pass
	func play_strike(_a, _hit, _critical, damage) -> void:
		damages.append(damage)
	func show_skill_activation(_unit, skill) -> void:
		names.append(skill.display_name)
	func show_skill_recovery(_unit, amount) -> void:
		healed += amount
	func close() -> void:
		pass

var failures := 0

func _ready() -> void:
	check(SOL.strike_chance(35) == 35 and LETHALITY.strike_chance(35) == 17 and ASTRA.strike_chance(200) == 100,
		"skill resource chances use effective skill, rounding and cap")
	var bm := BattleManager.new()
	bm.cursor = Node2D.new()
	bm.add_child(bm.cursor)
	add_child(bm)
	var actor := _unit("测试进攻方", 0, Vector2i.ZERO)
	var enemy := _unit("测试防守方", 1, Vector2i.RIGHT)
	var map := TileMapLayer.new()
	add_child(map)
	bm.tile_map = map
	var full := PresentationProbe.new()
	bm.add_child(full)
	bm.combat.battle_scene = full
	actor.skl = 200
	actor.hp = 5
	enemy.hp = 4
	bm.units.assign([actor, enemy])
	actor.personal_skills.assign([SOL, ASTRA])
	var sword := _equip(actor, 5)
	await bm.combat.execute_attack(actor, enemy)
	check(actor.hp == 9 and enemy.hp == 0, "Sol heals actual HP lost, never overkill damage")
	check(full.healed == 4 and full.names == ["日耀"] and sword.durability == 4,
		"only the first successful skill procs, and full scene gets healing display")

	enemy = _unit("瞬杀目标", 1, Vector2i.RIGHT)
	enemy.hp = 100
	bm.units.assign([actor, enemy])
	actor.personal_skills.assign([LETHALITY])
	sword.hit = -1000
	await bm.combat.execute_attack(actor, enemy)
	check(enemy.hp == 100 and not full.names.has("瞬杀"), "misses cannot trigger on-hit skills")
	sword.hit = 1000
	await bm.combat.execute_attack(actor, enemy)
	check(enemy.hp == 0 and not bm.units.has(enemy) and full.names.has("瞬杀"),
		"Lethality removes remaining HP through ordinary death processing")

	enemy = _unit("流星雨目标", 1, Vector2i.RIGHT)
	enemy.hp = 100
	bm.units.assign([actor, enemy])
	actor.personal_skills.assign([ASTRA])
	sword = _equip(actor, 10)
	full.damages.clear()
	await bm.combat.execute_attack(actor, enemy)
	check(full.damages == [6, 6, 6, 6, 6] and enemy.hp == 70 and sword.durability == 5,
		"Astra replaces one hit with five half-damage hits, costing one use each")
	var previous_mode := Global.map_battle_enabled
	Global.map_battle_enabled = true
	var captions: Array[String] = []
	map.child_entered_tree.connect(func(child):
		if child is Label:
			captions.append(child.text))
	sword = _equip(actor, 2)
	full.damages.clear()
	await bm.combat.execute_attack(actor, enemy)
	check(captions.count("流星雨") == 1 and captions.count("6") == 2 and full.damages.is_empty(),
		"map mode displays Astra and both hits without using the full scene")
	check(actor.current_weapon == null and enemy.hp == 58, "Astra stops when the weapon breaks")
	Global.map_battle_enabled = false
	await _check_sword_guard(bm, full)
	Global.map_battle_enabled = previous_mode
	quit(1 if failures else 0)

func _check_sword_guard(bm: BattleManager, full: PresentationProbe) -> void:
	var actor := _unit("存锋测试", 0, Vector2i.ZERO)
	var enemy := _unit("反击测试", 1, Vector2i.RIGHT)
	actor.max_hp = 100
	actor.hp = actor.max_hp
	enemy.hp = enemy.max_hp
	actor.spd = 12
	enemy.spd = 12
	actor.personal_skills.assign([KEEP_EDGE])
	var sword := _equip(actor, 10)
	var counter_weapon := _equip(enemy, 10)
	counter_weapon.is_brave = true
	bm.units.assign([actor, enemy])
	var counter_damage := BattleCalculator.calculate_damage(enemy, actor)
	full.damages.clear()
	full.names.clear()
	await bm.combat.execute_attack(actor, enemy)
	check(full.damages.size() == 3 and full.damages.slice(1) == [maxi(counter_damage - 3, 0), counter_damage],
		"Keep Edge reduces only the first successful counter by three")
	check(full.names == ["存锋"], "Keep Edge shows the defending sword user's activation exactly once")
	var enemy_initiated := SWORD_GUARD.new(enemy)
	enemy_initiated.record_hit(actor, sword)
	check(enemy_initiated.consume_counter_guard(enemy, actor) == null, "Keep Edge never arms on defense")
	var melee := SWORD_GUARD.new(actor)
	check(melee.consume_counter_guard(enemy, actor) == null, "without a sword hit no counter damage is reduced")
	sword.weapon_type = Weapon.WeaponType.LANCE
	melee.record_hit(actor, sword)
	check(melee.consume_counter_guard(enemy, actor) == null, "a nonsword hit cannot arm Keep Edge")

func _unit(unit_name: String, team: int, cell: Vector2i) -> Unit:
	var unit := Unit.new()
	unit.unit_name = unit_name
	unit.cell = cell
	unit.team = team
	unit.lv = Unit.LEVEL_CAP
	unit.max_hp = 100 if team == 1 else 20
	unit.luk = 220
	unit.def_h = 0
	add_child(unit)
	return unit

func _equip(unit: Unit, durability: int) -> Weapon:
	var sword := Weapon.new()
	sword.might = 7
	sword.weight = 0
	sword.hit = 1000
	sword.durability = durability
	unit.add_item(sword)
	unit.equip_item(sword)
	return sword

func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)
