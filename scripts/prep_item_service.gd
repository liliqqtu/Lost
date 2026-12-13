class_name PrepItemService
extends RefCounted


static func store_all(unit: Unit) -> Dictionary:
	var stored := 0
	if is_instance_valid(unit):
		for item in unit.inventory.duplicate():
			if not deposit_to_convoy(unit, item).ok:
				break
			stored += 1
	return {"stored": stored, "convoy_full": ConvoyStore.get_current_items() >= ConvoyStore.MAX_ITEMS}


static func build_global_list(roster_units: Array[Unit], category_filter: int = -1) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for unit in roster_units:
		if is_instance_valid(unit):
			_append_list_rows(rows, unit.inventory, category_filter, unit)
	_append_list_rows(rows, ConvoyStore.items, category_filter, null)
	return rows


static func _append_list_rows(rows: Array[Dictionary], items: Array[Item], category_filter: int, unit: Unit) -> void:
	for slot_index in items.size():
		var item := items[slot_index]
		if item == null:
			continue
		var category := ConvoyStore.category_of(item)
		if category_filter >= 0 and category != category_filter:
			continue
		rows.append({
			"item": item,
			"category": category,
			"owner_kind": &"unit" if unit != null else &"convoy",
			"owner_unit": unit,
			"owner_name": unit.unit_name if unit != null else "运输队",
			"slot_index": slot_index,
			"equipped": unit != null and unit.current_weapon == item,
		})


static func take_from_convoy(target_unit: Unit, item: Item) -> Dictionary:
	if not is_instance_valid(target_unit) or item == null or not ConvoyStore.items.has(item):
		return _failure("运输队中没有该物品或接收单位无效")
	if target_unit.inventory.has(item):
		return _failure("该物品已在目标背包中")
	if not target_unit.add_item(item):
		return _failure("目标背包已满")
	ConvoyStore.remove_item(item)
	return {"ok": true, "reason": ""}


static func deposit_to_convoy(source_unit: Unit, item: Item) -> Dictionary:
	if not is_instance_valid(source_unit) or item == null or not source_unit.inventory.has(item):
		return _failure("单位背包中没有该物品")
	if ConvoyStore.items.has(item):
		return _failure("该物品已在运输队中")
	if not ConvoyStore.add(item):
		return _failure("运输队已满")
	if not source_unit.remove_item(item):
		ConvoyStore.remove_item(item)
		return _failure("无法从单位背包移除该物品")
	return {"ok": true, "reason": ""}


static func swap_convoy_with_slot(target_unit: Unit, bag_index: int, convoy_item: Item) -> Dictionary:
	if not is_instance_valid(target_unit) or target_unit.inventory.size() != Unit.BAG_LIMIT:
		return _failure("只有背包已满的单位可以交换槽位")
	if bag_index < 0 or bag_index >= target_unit.inventory.size():
		return _failure("无效的背包槽位")
	if convoy_item == null or not ConvoyStore.items.has(convoy_item) or target_unit.inventory.has(convoy_item):
		return _failure("所选物品无法从运输队取出")
	var bag_item := target_unit.inventory[bag_index]
	if bag_item == null or ConvoyStore.items.has(bag_item):
		return _failure("所选槽位的物品无法寄存")

	var was_equipped := target_unit.current_weapon == bag_item
	if not target_unit.remove_item(bag_item):
		return _failure("无法从单位背包移除该物品")
	if not target_unit.add_item(convoy_item, bag_index):
		target_unit.add_item(bag_item, bag_index)
		if was_equipped:
			target_unit.equip_item(bag_item)
		return _failure("无法将运输队物品放入背包")
	# 该物品已确认在运输队中，取出后至少有一个空位可寄存换下的物品。
	ConvoyStore.remove_item(convoy_item)
	ConvoyStore.add(bag_item)
	return {"ok": true, "reason": ""}


static func can_use_in_prep(unit: Unit, item: Item) -> Dictionary:
	if not is_instance_valid(unit) or item == null or not unit.inventory.has(item):
		return _use_failure("单位背包中没有该物品")
	if StatBoosters.is_booster(item):
		if not StatBoosters.can_apply(unit, item):
			return _use_failure("该能力已达上限或道具已用尽")
		return {"ok": true, "kind": &"stat_booster", "reason": ""}
	if item.item_kind == &"promotion":
		if not UnitPromotion.can_promote_with_item(unit, item):
			return _use_failure("该单位无法使用此转职道具")
		var branches := UnitPromotion.get_branches_for_item(unit, item)
		return {"ok": true, "kind": &"promotion", "branches": branches, "reason": ""}
	return _use_failure("该物品无法在战前准备中使用")


static func use_stat_booster(unit: Unit, item: Item) -> Dictionary:
	var check := can_use_in_prep(unit, item)
	if not check.ok:
		return _failure(check.reason)
	if check.kind != &"stat_booster":
		return _failure("请选择能力提升道具")
	var gain := StatBoosters.apply(unit, item)
	if gain.is_empty():
		return _failure("无法提升该单位的能力")
	return {"ok": true, "gain": gain}


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _use_failure(reason: String) -> Dictionary:
	return {"ok": false, "kind": &"", "reason": reason}
