class_name StatBoosters
extends RefCounted

## FE8 永久属性成长道具（秘传之书、天使之衣等）：在职业上限内永久提高能力并扣减使用次数。

const BOOST_MAP := {
	&"booster_hp": {"stat": "max_hp", "cap": "cap_hp", "amount": 7, "label": "生命上限"},
	&"booster_skl": {"stat": "skl", "cap": "cap_skl", "amount": 2, "label": "技术"},
	&"booster_spd": {"stat": "spd", "cap": "cap_spd", "amount": 2, "label": "速度"},
	&"booster_lck": {"stat": "luk", "cap": "cap_luk", "amount": 2, "label": "幸运"},
	&"booster_def": {"stat": "def_h", "cap": "cap_def_h", "amount": 2, "label": "守备"},
	&"booster_res": {"stat": "res", "cap": "cap_res", "amount": 2, "label": "魔防"},
	&"booster_mov": {"stat": "move", "cap": "cap_move", "amount": 2, "label": "移动力"},
	&"booster_con": {"stat": "con", "cap": "cap_con", "amount": 2, "label": "体格"},
}

const DEFAULT_CAPS := {
	"cap_hp": 40, "cap_str": 20, "cap_mag": 20, "cap_skl": 20,
	"cap_spd": 20, "cap_luk": 20, "cap_def_h": 20, "cap_res": 20,
	"cap_move": 10, "cap_con": 20,
}


static func is_booster(item: Item) -> bool:
	if item == null or item.item_kind != &"stat_booster":
		return false
	return BOOST_MAP.has(item.effect_id) or item.effect_id == &"booster_pow"


static func get_spec(unit: Unit, item: Item) -> Dictionary:
	if item == null or item.item_kind != &"stat_booster":
		return {}
	if item.effect_id == &"booster_pow":
		if _uses_magic_primary(unit):
			return {"stat": "mag", "cap": "cap_mag", "amount": 2, "label": "魔力"}
		return {"stat": "str", "cap": "cap_str", "amount": 2, "label": "力量"}
	return BOOST_MAP.get(item.effect_id, {})


static func _uses_magic_primary(unit: Unit) -> bool:
	if unit == null:
		return false
	var can_magic := unit.can_use_weapon(Weapon.WeaponType.ANIMA) \
		or unit.can_use_weapon(Weapon.WeaponType.DARK) \
		or unit.can_use_weapon(Weapon.WeaponType.LIGHT) \
		or unit.can_use_weapon(Weapon.WeaponType.STAFF)
	var can_phys := unit.can_use_weapon(Weapon.WeaponType.SWORD) \
		or unit.can_use_weapon(Weapon.WeaponType.LANCE) \
		or unit.can_use_weapon(Weapon.WeaponType.AXE) \
		or unit.can_use_weapon(Weapon.WeaponType.BOW)
	return (can_magic and not can_phys) or unit.mag > unit.str


static func _get_cap(unit: Unit, cap_prop: String) -> int:
	if unit != null and unit.class_data != null and cap_prop in unit.class_data:
		return int(unit.class_data.get(cap_prop))
	return int(DEFAULT_CAPS.get(cap_prop, 20))


static func can_apply(unit: Unit, item: Item) -> bool:
	if unit == null or not is_booster(item) or item.remaining_uses <= 0:
		return false
	if not unit.inventory.has(item):
		return false
	var spec := get_spec(unit, item)
	if spec.is_empty():
		return false
	return int(unit.get(spec.stat)) < _get_cap(unit, spec.cap)


## 永久提升目标能力（受职业上限限制）并消耗 1 次使用次数；返回 {"stat", "label", "delta"}，不可用返回 {}。
static func apply(unit: Unit, item: Item) -> Dictionary:
	if not can_apply(unit, item):
		return {}
	var spec := get_spec(unit, item)
	var stat_name: String = spec.stat
	var cur := int(unit.get(stat_name))
	var cap := _get_cap(unit, spec.cap)
	var delta := mini(int(spec.amount), cap - cur)
	if delta <= 0:
		return {}
	unit.set(stat_name, cur + delta)
	if stat_name == "max_hp":
		unit.hp = mini(unit.hp + delta, unit.max_hp)
		unit.update_hp_bar()
	item.remaining_uses -= 1
	if item.remaining_uses <= 0:
		unit.remove_item(item)
	return {"stat": stat_name, "label": spec.label, "delta": delta}
