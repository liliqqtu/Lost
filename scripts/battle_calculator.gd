extends RefCounted
##"""战斗计算器 计算伤害 命中 必杀"""
class_name BattleCalculator

const WeaponRef := preload("res://scripts/weapon.gd")
const GlobalRef := preload("res://Global.gd")

##"""物理三角相克：剑克斧，斧克枪，枪克剑"""
const PHYSICAL_TRIANGLE := {
	WeaponRef.WeaponType.SWORD: WeaponRef.WeaponType.AXE,
	WeaponRef.WeaponType.AXE: WeaponRef.WeaponType.LANCE,
	WeaponRef.WeaponType.LANCE: WeaponRef.WeaponType.SWORD,
}
##"""魔法三角相克：理克光，光克暗，暗克理"""
const MAGIC_TRIANGLE := {
	WeaponRef.WeaponType.ANIMA: WeaponRef.WeaponType.LIGHT,
	WeaponRef.WeaponType.LIGHT: WeaponRef.WeaponType.DARK,
	WeaponRef.WeaponType.DARK: WeaponRef.WeaponType.ANIMA,
}
##"""三角相克修正：克制 +1威力 +15命中，被克 -1威力 -15命中"""
const TRIANGLE_DAMAGE := 1
const TRIANGLE_HIT := 15


##"""返回攻击方相对防御方的三角相克：1 克制，-1 被克，0 无关系"""
static func get_triangle(attacker: Unit, defender: Unit) -> int:
	var aw: WeaponRef = attacker.current_weapon
	var dw: WeaponRef = defender.current_weapon
	if not aw or not dw:
		return 0
	if PHYSICAL_TRIANGLE.get(aw.weapon_type) == dw.weapon_type or MAGIC_TRIANGLE.get(aw.weapon_type) == dw.weapon_type:
		return 1
	if PHYSICAL_TRIANGLE.get(dw.weapon_type) == aw.weapon_type or MAGIC_TRIANGLE.get(dw.weapon_type) == aw.weapon_type:
		return -1
	return 0


##攻速（AS）：速度 - max(0, 武器重量 - 体格)，无武器按速度
static func get_attack_speed(unit: Unit, units: Array = []) -> int:
	var spd: int = unit.get_effective_spd(units) if unit.has_method("get_effective_spd") else unit.spd
	var con: int = unit.get_effective_con(units) if unit.has_method("get_effective_con") else unit.con
	var weapon := unit.current_weapon
	if not weapon:
		return spd
	return spd - maxi(0, weapon.weight - con)


## 圣物与 S 阶专属武器判定（第十七章破甲用）
static func is_sacred_weapon(weapon: Weapon) -> bool:
	return weapon != null and (weapon.required_rank >= Weapon.WeaponRank.S or weapon.item_id == &"snapped_string_bow")


##伤害：攻击力 + 三角相克 - 防御（按攻击武器类型选择守备/魔防，含防御方地形加成与特效三倍武器威力）
static func calculate_damage(attacker: Unit, defender: Unit, tile_map: TileMapLayer = null, units: Array = []) -> int:
	var might_mult := 3 if is_effective_against(attacker.current_weapon, defender) else 1
	var atk := _get_attack_power(attacker, units, might_mult) + get_triangle(attacker, defender) * TRIANGLE_DAMAGE
	var defense := _get_defense(attacker, defender, units) + _terrain_def_bonus(defender, tile_map)
	var dmg := maxi(atk - defense, 0)
	if bool(defender.get_meta("armor_intact", false)) and not bool(defender.get_meta("armor_exposed", false)):
		var sluices_drained := bool(defender.get_meta("sluices_drained", false))
		if not sluices_drained or not is_sacred_weapon(attacker.current_weapon):
			dmg = mini(dmg, 2)
	return limit_protected_damage(attacker.current_weapon, defender, dmg)


static func limit_protected_damage(weapon: Weapon, defender: Unit, damage: int) -> int:
	if defender.get_meta("armor_intact", false) and defender.get_meta("armor_exposed", false) and not is_sacred_weapon(weapon):
		damage = mini(damage, 2)
		return mini(damage, maxi(0, defender.hp - 1))
	if defender.get_meta("seal_bound", false):
		return mini(damage, maxi(0, defender.hp - 1))
	return damage


## 武器特效判定（FE8：武器威力 × 3）
static func is_effective_against(weapon: WeaponRef, defender: Unit) -> bool:
	if weapon == null or defender == null or defender.class_data == null:
		return false
	var cd := defender.class_data
	if is_sacred_weapon(weapon) and cd.has_trait(&"monster"):
		return true
	var has_delphi := defender.inventory.any(func(item): return item != null and item.item_id == &"delphi_shield")
	var eff: String = str(weapon.original_data.get("pEffectiveness", ""))
	match eff:
		"ItemEffectiveness_Armor":
			return cd.has_trait(&"armor")
		"ItemEffectiveness_Horse":
			return cd.has_trait(&"cavalry")
		"ItemEffectiveness_ArmorAndHorse":
			return cd.has_trait(&"armor") or cd.has_trait(&"cavalry")
		"ItemEffectiveness_Flier":
			return not has_delphi and cd.has_trait(&"flier")
		"ItemEffectiveness_Monsters":
			return cd.has_trait(&"monster")
		"ItemEffectiveness_FlierAndMonsters":
			return (not has_delphi and cd.has_trait(&"flier")) or cd.has_trait(&"monster")
		"ItemEffectiveness_Dragon":
			return cd.has_trait(&"dragon")
		"ItemEffectiveness_Swordsman":
			return cd.has_trait(&"swordsman")
		"":
			if weapon.weapon_type == WeaponRef.WeaponType.BOW:
				return not has_delphi and cd.has_trait(&"flier")
	return false


##命中率：武器命中 + 技巧*2 + 幸运/2 + 三角相克 + 支援加成(命中)，减去回避（攻速*2 + 幸运 + 地形回避 + 支援加成(回避)）
##units 传入当前地图全部单位时结算支援加成（支援对象 3 格内生效，SupportStore 查表），为空则支援按 0（旧调用兼容）
static func calculate_hit_rate(attacker: Unit, defender: Unit, tile_map: TileMapLayer = null, units: Array = [], include_hold_string: bool = false) -> int:
	var weapon := attacker.current_weapon
	var a_skl: int = attacker.get_effective_skl(units) if attacker.has_method("get_effective_skl") else attacker.skl
	var a_luk: int = attacker.get_effective_luk(units) if attacker.has_method("get_effective_luk") else attacker.luk
	var d_luk: int = defender.get_effective_luk(units) if defender.has_method("get_effective_luk") else defender.luk
	var hit := (weapon.hit + a_skl * 2 + a_luk / 2) if weapon else 0
	if include_hold_string and is_hold_string_ready(attacker, weapon):
		hit += 15
	hit += get_triangle(attacker, defender) * TRIANGLE_HIT
	var support_a := SupportStore.get_support_bonus(attacker, units)
	var support_d := SupportStore.get_support_bonus(defender, units)
	hit += support_a["hit"]
	var d_terr_avoid := _terrain_avoid_bonus(defender, tile_map)
	if defender != null and bool(defender.get_meta("clear_insight_halved", false)):
		@warning_ignore("integer_division")
		d_terr_avoid = d_terr_avoid / 2
	var avoid := get_attack_speed(defender, units) * 2 + d_luk + d_terr_avoid + support_d["avoid"] as int
	return clampi(hit - avoid, 0, 100)


##「留弦」待发判定：未离开原位、未被救援携带且使用弓主动发起攻击。
static func is_hold_string_ready(attacker: Unit, weapon: Weapon) -> bool:
	if attacker == null or weapon == null or weapon.weapon_type != WeaponRef.WeaponType.BOW:
		return false
	if attacker.carried_by != null or not bool(attacker.get_meta("hold_string_ready", false)):
		return false
	return attacker.cell == attacker.get_meta("hold_string_cell", Unit.OFF_MAP_CELL)


##必杀率：武器必杀 + 技巧/2 + 支援加成(必杀)，减去必杀回避（幸运）
##units 含义同 calculate_hit_rate
static func calculate_crit_rate(attacker: Unit, defender: Unit, units: Array = []) -> int:
	var weapon := attacker.current_weapon
	if not weapon:
		return 0
	var a_skl: int = attacker.get_effective_skl(units) if attacker.has_method("get_effective_skl") else attacker.skl
	var d_luk: int = defender.get_effective_luk(units) if defender.has_method("get_effective_luk") else defender.luk
	var crit := weapon.crit + a_skl / 2 - d_luk
	crit += SupportStore.get_support_bonus(attacker, units)["crit"]
	return max(crit, 0)


##追击判定：攻速差 >= 4
static func can_double(attacker: Unit, defender: Unit, units: Array = []) -> bool:
	return get_attack_speed(attacker, units) >= get_attack_speed(defender, units) + 4


##反击判定：防御方有武器且攻击距离在其武器射程内（被动技能如仿徨影响防御方有效射程）
static func can_counter(attacker: Unit, defender: Unit) -> bool:
	return can_attack(defender, attacker)


static func is_hostile(a: Unit, b: Unit) -> bool:
	return a != null and b != null and ((a.team == 1) != (b.team == 1))

static func can_attack_with(unit: Unit, weapon: Weapon) -> bool:
	return weapon != null and not unit.has_meta("no_combat") and weapon.weapon_type != WeaponRef.WeaponType.STAFF and weapon.durability > 0 and unit.can_equip(weapon)

static func can_attack(attacker: Unit, defender: Unit) -> bool:
	if not is_instance_valid(attacker) or not is_instance_valid(defender) or not is_hostile(attacker, defender):
		return false
	if attacker.hp <= 0 or defender.hp <= 0 or attacker.carried_by != null or defender.carried_by != null or not can_attack_with(attacker, attacker.current_weapon):
		return false
	var ranges := attacker.get_range_for_weapon(attacker.current_weapon)
	var distance := _manhattan(attacker.cell, defender.cell)
	return distance >= ranges.min and distance <= ranges.max


##生成战斗序列（纯数据，无随机），供战斗预览 UI 与实际结算共用
##顺序：攻方打击 -> 防御方反击 -> 攻方追击 -> 防方追击（勇者武器则该轮连续打 2 次）
##保留防御方反击与追击数据（用于预览与战斗画面展示；实际战斗结算遇阵亡由 BattleCombat 中断）
##每项：{attacker, defender, damage, hit, crit, is_counter, is_double}
##tile_map 传入时结算双方地形加成，为空则地形按 0/0 处理
##units 传入时命中/必杀结算支援加成（3 格内），为空则支援按 0（旧调用兼容）
static func generate_battle_sequence(attacker: Unit, defender: Unit, tile_map: TileMapLayer = null, units: Array = []) -> Array[Dictionary]:
	var sequence: Array[Dictionary] = []
	if not can_attack(attacker, defender):
		return sequence

	var attacker_doubles := can_double(attacker, defender, units)
	var defender_doubles := can_double(defender, attacker, units)
	##防御方射程外不能反击，追击与反击共享射程判定（GBA 行为）
	var defender_can_strike := can_counter(attacker, defender)

	var a_brave: bool = attacker.current_weapon != null and attacker.current_weapon.is_brave_weapon()
	var d_brave: bool = defender.current_weapon != null and defender.current_weapon.is_brave_weapon()

	_append_strike(sequence, attacker, defender, false, false, tile_map, units)
	if a_brave:
		_append_strike(sequence, attacker, defender, false, false, tile_map, units)

	if defender_can_strike:
		_append_strike(sequence, defender, attacker, true, false, tile_map, units)
		if d_brave:
			_append_strike(sequence, defender, attacker, true, false, tile_map, units)

	if attacker_doubles:
		_append_strike(sequence, attacker, defender, false, true, tile_map, units)
		if a_brave:
			_append_strike(sequence, attacker, defender, false, true, tile_map, units)

	if defender_doubles and defender_can_strike:
		_append_strike(sequence, defender, attacker, false, true, tile_map, units)
		if d_brave:
			_append_strike(sequence, defender, attacker, false, true, tile_map, units)

	return sequence


##追加一次打击到序列
static func _append_strike(sequence: Array[Dictionary], a: Unit, d: Unit, is_counter: bool, is_double: bool, tile_map: TileMapLayer, units: Array) -> void:
	var used := 0
	for strike in sequence:
		if strike.attacker == a:
			used += 1
	if a.current_weapon == null or used >= a.current_weapon.durability:
		return
	var damage := calculate_damage(a, d, tile_map, units)
	var first_active_bow := not is_counter and not is_double and used == 0
	sequence.append({
		"attacker": a,
		"defender": d,
		"damage": damage,
		"weapon": a.current_weapon,
		"hit": calculate_hit_rate(a, d, tile_map, units, first_active_bow),
		"crit": calculate_crit_rate(a, d, units),
		"is_counter": is_counter,
		"is_double": is_double,
	})


##攻击力：魔法武器用魔力，物理武器用力量，无武器裸力量
static func calculate_wall_damage(unit: Unit, defense: int, units: Array) -> int:
	return maxi(1, _get_attack_power(unit, units) - defense)

static func _get_attack_power(unit: Unit, units: Array = [], might_mult: int = 1) -> int:
	var weapon := unit.current_weapon
	var is_magic := weapon != null and (weapon.weapon_type == WeaponRef.WeaponType.ANIMA or weapon.weapon_type == WeaponRef.WeaponType.DARK or weapon.weapon_type == WeaponRef.WeaponType.LIGHT)
	var stat := 0
	if is_magic:
		stat = unit.get_effective_mag(units) if unit.has_method("get_effective_mag") else unit.mag
	else:
		stat = unit.get_effective_str(units) if unit.has_method("get_effective_str") else unit.str
	return stat + (weapon.might * might_mult if weapon else 0)


##防御：魔法攻击对魔防，物理攻击对守备
static func _get_defense(attacker: Unit, defender: Unit, units: Array = []) -> int:
	var weapon := attacker.current_weapon
	var is_magic := weapon != null and (weapon.weapon_type == WeaponRef.WeaponType.ANIMA or weapon.weapon_type == WeaponRef.WeaponType.DARK or weapon.weapon_type == WeaponRef.WeaponType.LIGHT)
	if is_magic:
		return defender.get_effective_res(units) if defender.has_method("get_effective_res") else defender.res
	return defender.get_effective_def(units) if defender.has_method("get_effective_def") else defender.def_h


##"""单位所在地形的守备加成，无地图时按 0"""
static func _terrain_def_bonus(unit: Unit, tile_map: TileMapLayer) -> int:
	if tile_map == null:
		return 0
	return GlobalRef.get_terrain_bonus(Pathfinder.get_terrain_name(tile_map, unit.cell))["def"]


##"""单位所在地形的回避加成，无地图时按 0"""
static func _terrain_avoid_bonus(unit: Unit, tile_map: TileMapLayer) -> int:
	if tile_map == null:
		return 0
	return GlobalRef.get_terrain_bonus(Pathfinder.get_terrain_name(tile_map, unit.cell))["avoid"]


static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)


##==================== 经验与升级（升级系统） ====================

##"""FE8 经验公式（支持进阶上位职业 is_promoted 等效等级+20）：
##造成伤害 = (31 + 敌等效Lv - 己等效Lv) / 己职业强度（下取整，最低1）
##未命中或 0 伤 = 1
##击杀 = 伤害经验 + max(0, 敌等效Lv×敌职业强度 - 己等效Lv×己职业强度 + 20)，封顶 100"""
static func calculate_exp_gain(player_unit: Unit, enemy_unit: Unit, did_damage: bool, killed: bool) -> int:
	var qp := _class_power(player_unit)
	var qe := _class_power(enemy_unit)
	var elv_p := _effective_level(player_unit)
	var elv_e := _effective_level(enemy_unit)
	var exp_dmg := 1
	if did_damage:
		exp_dmg = maxi(floori((31.0 + elv_e - elv_p) / qp), 1)
	if not killed:
		return exp_dmg
	var kill_bonus := maxi(elv_e * qe - elv_p * qp + 20, 0)
	return mini(exp_dmg + kill_bonus, 100)


##"""等效等级（FE8 规则：上位职业进阶加成 +20）"""
static func _effective_level(unit: Unit) -> int:
	var elv := unit.lv
	if unit.class_data != null and unit.class_data.is_promoted:
		elv += 20
	return elv


##"""职业强度（无职业数据按普通职业 3）"""
static func _class_power(unit: Unit) -> int:
	if unit.class_data != null:
		return unit.class_data.class_power
	return 3


##"""升级掷骰（GBA 规则，无保底）：八项能力按 ClassData 成长率% 独立掷骰 +1
##已到职业上限的能力不再加；无职业数据成长全 0（不加点）
##返回 {stat: 0/1}，stat ∈ hp/str/mag/skl/spd/luk/def_h/res"""
static func roll_level_up(unit: Unit) -> Dictionary:
	var gains := {}
	for key in LEVEL_STAT_KEYS:
		var growth := 0
		var cap := 0
		var cur := 0
		if unit.class_data != null:
			growth = unit.class_data.get("growths_" + key)
			cap = unit.class_data.get("cap_" + key)
			cur = unit.max_hp if key == "hp" else unit.get(key)
		gains[key] = 1 if (growth > 0 and cur < cap and randi_range(1, 100) <= growth) else 0
	return gains

##"""升级掷骰的能力键（与 grade_up 场景 Add 子节点顺序一致：HP 力量 魔力 技术 速度 幸运 防御 魔防）"""
const LEVEL_STAT_KEYS := ["hp", "str", "mag", "skl", "spd", "luk", "def_h", "res"]
