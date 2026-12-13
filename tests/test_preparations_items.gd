extends RefCounted

const IRON_SWORD := preload("res://data/items/fe8/iron_sword.tres")
const ANGELIC_ROBE := preload("res://data/items/fe8/angelic_robe.tres")
const ENERGY_RING := preload("res://data/items/fe8/energy_ring.tres")
const FIELD_ITEMS := [
	preload("res://data/items/fe8/vulnerary.tres"),
	preload("res://data/items/fe8/elixir.tres"),
	preload("res://data/items/fe8/antitoxin.tres"),
	preload("res://data/items/fe8/pure_water.tres"),
	preload("res://data/items/fe8/torch_item.tres"),
	preload("res://data/items/fe8/door_key.tres"),
	IRON_SWORD,
]


static func run(check: Callable) -> void:
	var original_convoy := ConvoyStore.items.duplicate()
	_check_store_all(check)
	_check_global_list(check)
	_check_convoy_transfers(check)
	_check_use_rules(check)
	ConvoyStore.reset_state(original_convoy)


static func _check_store_all(check: Callable) -> void:
	ConvoyStore.reset_state()
	var unit := Unit.new()
	var sword := IRON_SWORD.duplicate() as Weapon
	sword.durability = 12
	var robe := ANGELIC_ROBE.duplicate() as Item
	unit.add_item(sword)
	unit.add_item(robe)
	unit.equip_item(sword)
	var result := PrepItemService.store_all(unit)
	check.call(result == {"stored": 2, "convoy_full": false} and unit.inventory.is_empty()
		and unit.current_weapon == null and ConvoyStore.items == [sword, robe]
		and sword.durability == 12, "store all clears the bag and equipment, preserving item instances")

	_fill_convoy(ConvoyStore.MAX_ITEMS - 1)
	var spare := ENERGY_RING.duplicate() as Item
	var retained := IRON_SWORD.duplicate() as Weapon
	unit.add_item(spare)
	unit.add_item(retained)
	result = PrepItemService.store_all(unit)
	check.call(result == {"stored": 1, "convoy_full": true} and unit.inventory == [retained]
		and ConvoyStore.get_current_items() == ConvoyStore.MAX_ITEMS and ConvoyStore.items.back() == spare,
		"store all stops at convoy capacity and keeps the remaining bag items")
	check.call(not PrepItemService.deposit_to_convoy(unit, retained).ok and unit.inventory == [retained]
		and not ConvoyStore.items.has(retained), "deposit to a full convoy leaves ownership unchanged")
	unit.free()


static func _check_global_list(check: Callable) -> void:
	ConvoyStore.reset_state()
	var deployed := Unit.new()
	deployed.unit_name = "出击成员"
	var benched := Unit.new()
	benched.unit_name = "待命成员"
	benched.visible = false
	benched.cell = Unit.OFF_MAP_CELL
	benched.set_meta(PrepRosterService.BENCHED, true)
	var swords: Array[Weapon] = []
	for durability in [15, 24, 36]:
		var sword := IRON_SWORD.duplicate() as Weapon
		sword.durability = durability
		swords.append(sword)
	deployed.add_item(swords[0])
	deployed.equip_item(swords[0])
	benched.add_item(ENERGY_RING.duplicate() as Item)
	benched.add_item(swords[1])
	ConvoyStore.add(ANGELIC_ROBE.duplicate() as Item)
	ConvoyStore.add(swords[2])
	var roster: Array[Unit] = [deployed, benched]
	var rows := PrepItemService.build_global_list(roster)
	check.call(rows.size() == 5 and rows[0].item == swords[0] and rows[1].owner_unit == benched
		and rows[3].owner_kind == &"convoy", "global list includes deployed, standby and convoy items in order")
	var sword_rows := PrepItemService.build_global_list(roster, ConvoyStore.Category.SWORD)
	check.call(sword_rows.size() == 3 and sword_rows[0] == _sword_row(swords[0], deployed, 0, true)
		and sword_rows[1] == _sword_row(swords[1], benched, 1, false)
		and sword_rows[2] == _sword_row(swords[2], null, 1, false)
		and sword_rows[0].item.durability == 15 and sword_rows[1].item.durability == 24
		and sword_rows[2].item.durability == 36, "same-name weapons keep distinct durability, owners and original slots")
	var items := PrepItemService.build_global_list(roster, ConvoyStore.Category.ITEM)
	check.call(items.size() == 2 and items[0].owner_unit == benched and items[0].slot_index == 0
		and items[1].owner_kind == &"convoy" and items[1].slot_index == 0, "item filtering preserves unfiltered slot indices")
	deployed.free()
	benched.free()


static func _check_convoy_transfers(check: Callable) -> void:
	ConvoyStore.reset_state()
	var unit := Unit.new()
	var equipped := IRON_SWORD.duplicate() as Weapon
	ConvoyStore.add(equipped)
	check.call(PrepItemService.take_from_convoy(unit, equipped).ok and unit.inventory == [equipped]
		and ConvoyStore.items.is_empty() and unit.current_weapon == null,
		"convoy withdrawal transfers the original instance without auto-equipping")
	unit.equip_item(equipped)
	for _slot_index in range(1, Unit.BAG_LIMIT):
		unit.add_item(Item.new())
	var incoming := IRON_SWORD.duplicate() as Weapon
	var other := ENERGY_RING.duplicate() as Item
	ConvoyStore.add(incoming)
	ConvoyStore.add(other)
	_fill_convoy(ConvoyStore.MAX_ITEMS)
	var previous_bag := unit.inventory.duplicate()
	check.call(not PrepItemService.take_from_convoy(unit, incoming).ok
		and not PrepItemService.swap_convoy_with_slot(unit, Unit.BAG_LIMIT, incoming).ok
		and not PrepItemService.swap_convoy_with_slot(unit, 0, incoming.duplicate() as Item).ok
		and unit.inventory == previous_bag and unit.current_weapon == equipped
		and ConvoyStore.items.has(incoming), "full bag, invalid slot and stale selection failures are non-mutating")
	check.call(PrepItemService.swap_convoy_with_slot(unit, 2, other).ok
		and unit.inventory.size() == Unit.BAG_LIMIT and unit.inventory[2] == other
		and unit.inventory[3] == previous_bag[3] and unit.current_weapon == equipped
		and ConvoyStore.items.has(previous_bag[2]) and not ConvoyStore.items.has(other)
		and ConvoyStore.get_current_items() == ConvoyStore.MAX_ITEMS,
		"slot swap works at both capacity limits while preserving unaffected slots and equipment")
	check.call(PrepItemService.swap_convoy_with_slot(unit, 0, incoming).ok
		and unit.inventory.size() == 5 and unit.inventory[0] == incoming and unit.current_weapon == null
		and ConvoyStore.items.has(equipped) and not ConvoyStore.items.has(incoming),
		"swapping the equipped slot removes the weapon and keeps the replacement unequipped")
	unit.free()


static func _check_use_rules(check: Callable) -> void:
	var unit := Unit.new()
	unit.class_data = preload("res://data/class_data/mercenary_m.tres")
	unit.rank_sword = Weapon.WeaponRank.S
	for template in FIELD_ITEMS:
		var item := template.duplicate() as Item
		unit.add_item(item)
		var result := PrepItemService.can_use_in_prep(unit, item)
		check.call(not result.ok and result.kind == &"" and not result.reason.is_empty()
			and not PrepItemService.use_stat_booster(unit, item).ok and unit.inventory.has(item),
			"preparations prohibit using %s" % item.item_id)
		unit.remove_item(item)

	var robe := ANGELIC_ROBE.duplicate() as Item
	var energy := ENERGY_RING.duplicate() as Item
	unit.add_item(robe)
	unit.add_item(energy)
	unit.max_hp = unit.class_data.cap_hp - 3
	unit.hp = 10
	unit.str = unit.class_data.cap_str - 1
	check.call(PrepItemService.can_use_in_prep(unit, robe).kind == &"stat_booster"
		and PrepItemService.can_use_in_prep(unit, energy).kind == &"stat_booster",
		"available angelic robe and energy ring are allowed before battle")
	var hp_gain := PrepItemService.use_stat_booster(unit, robe)
	var str_gain := PrepItemService.use_stat_booster(unit, energy)
	check.call(hp_gain.ok and hp_gain.gain.delta == 3 and unit.max_hp == unit.class_data.cap_hp and unit.hp == 13
		and str_gain.ok and str_gain.gain.delta == 1 and unit.str == unit.class_data.cap_str
		and unit.inventory.is_empty(), "prep boosters consume their items and respect the class caps")
	var capped := ENERGY_RING.duplicate() as Item
	unit.add_item(capped)
	check.call(not PrepItemService.can_use_in_prep(unit, capped).ok
		and not PrepItemService.use_stat_booster(unit, capped).ok and unit.inventory.has(capped)
		and capped.remaining_uses == ENERGY_RING.remaining_uses,
		"a capped stat rejects its booster without consuming it")
	unit.free()


static func _fill_convoy(capacity: int) -> void:
	for _slot_index in range(ConvoyStore.items.size(), capacity):
		ConvoyStore.add(Item.new())


static func _sword_row(item: Weapon, owner: Unit, slot_index: int, equipped: bool) -> Dictionary:
	return {
		"item": item,
		"category": ConvoyStore.Category.SWORD,
		"owner_kind": &"unit" if owner != null else &"convoy",
		"owner_unit": owner,
		"owner_name": owner.unit_name if owner != null else "运输队",
		"slot_index": slot_index,
		"equipped": equipped,
	}
