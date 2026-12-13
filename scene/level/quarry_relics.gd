extends RefCounted

## 管理剧情武器的借用和回收。优先复用队伍现有的破关枪，并在无法交付时准备临时持有人。

const SPEAR := &"passward_lance"
const RELIC_IDS := [SPEAR, &"snapped_string_bow", &"mingjie"]
const SPEAR_PATH := "res://data/items/weapon_passward_lance.tres"
const HAINE_PATH := "res://scene/character/units/player_team/haine/haine.tscn"
const DEPUTY := &"spear_deputy"

var bm: BattleManager
var level: Level
var deputy_origin_cell: Vector2i

func _init(manager: BattleManager, owner: Level, origin_cell := Vector2i(13, 19)) -> void:
	bm = manager
	level = owner
	deputy_origin_cell = origin_cell

func grant_spear(haine: Unit) -> void:
	var loan := _spear_record()
	_transfer(loan, haine)

## 先找我军可用的现有武器，再检查运输队。必要时恢复破关枪并安排能持用的角色。
func ensure_available() -> void:
	for ally in bm.units:
		if ally.team != 0 or ally.hp <= 0:
			continue
		for item in ally.inventory:
			var weapon := item as Weapon
			if _usable(weapon) and ally.can_equip(weapon):
				return
	for item in ConvoyStore.items.duplicate():
		var weapon := item as Weapon
		if _usable(weapon):
			var carrier := _carrier_for(weapon)
			if carrier != null:
				_transfer({"weapon": weapon, "convoy": true}, carrier)
				return
	var loan := _spear_record(true)
	var spear: Weapon = loan.weapon
	spear.durability = maxi(1, spear.durability)
	var owner: Unit = loan.get("owner")
	var carrier := owner if owner != null and owner.can_equip(spear) else _carrier_for(spear)
	if carrier == null:
		carrier = _spawn_deputy()
	if carrier != null:
		_transfer(loan, carrier)

## 剧情武器会随持有者离场而回收，避免后续章节失去关键道具。
func recover_from(unit: Unit) -> void:
	for item in unit.inventory.duplicate():
		if item.item_id in RELIC_IDS:
			_rehome_weapon(unit, item as Weapon)

func dismiss_deputy() -> void:
	for child in level.units_node.get_children():
		var unit := child as Unit
		if unit == null or unit.unit_id != DEPUTY:
			continue
		recover_from(unit)
		bm.units.erase(unit)
		unit.queue_free()

func withdraw_deputy(actor: Unit) -> bool:
	if actor.unit_id != DEPUTY:
		return false
	actor.hide()
	actor.queue_free()
	return true

func _rehome_weapon(owner: Unit, weapon: Weapon) -> void:
	if ConvoyStore.add(weapon):
		owner.remove_item(weapon)
		return
	var carrier := _carrier_for(weapon, owner)
	if carrier != null:
		_transfer({"weapon": weapon, "owner": owner}, carrier)

func _spear_record(repair := false) -> Dictionary:
	for ally in bm.units:
		if ally.team == 0 and ally.hp > 0:
			for item in ally.inventory:
				if item.item_id == SPEAR:
					return {"weapon": item, "owner": ally}
	for item in ConvoyStore.items:
		if item.item_id == SPEAR:
			return {"weapon": item, "convoy": true}
	var spear := load(SPEAR_PATH).duplicate() as Weapon
	if repair:
		spear.durability = 1
	return {"weapon": spear}

func _usable(weapon: Weapon) -> bool:
	return BattleCalculator.is_sacred_weapon(weapon) and weapon.durability > 0 and weapon.weapon_type != Weapon.WeaponType.STAFF

func _carrier_for(weapon: Weapon, exclude: Unit = null) -> Unit:
	for ally in bm.units:
		if ally.team == 0 and ally.hp > 0 and ally != exclude and ally.can_equip(weapon) and ally.inventory.size() < Unit.BAG_LIMIT:
			return ally
	return null

func _transfer(loan: Dictionary, carrier: Unit) -> void:
	var weapon: Weapon = loan.weapon
	var owner: Unit = loan.get("owner")
	if owner != carrier:
		if not carrier.add_item(weapon):
			return
		if owner != null:
			owner.remove_item(weapon)
		elif loan.get("convoy", false):
			ConvoyStore.remove_item(weapon)
	carrier.equip_item(weapon)

func _spawn_deputy() -> Unit:
	for child in level.units_node.get_children():
		if child is Unit and child.unit_id == DEPUTY and not bm.units.has(child):
			child.queue_free()
	var deputy := (load(HAINE_PATH) as PackedScene).instantiate() as Unit
	for radius in range(0, 8):
		for row in range(-radius, radius + 1):
			for column in range(-radius, radius + 1):
				var cell := deputy_origin_cell + Vector2i(column, row)
				if Pathfinder.get_terrain_cost(bm.tile_map, cell, deputy.move_table) > 0 and bm.get_unit_at(cell) == null:
					deputy.name = "SpearDeputy"
					deputy.unit_id = DEPUTY
					deputy.unit_name = "灰桦副枪手"
					deputy.cell = cell
					deputy.position = Vector2(cell) * Global.TILE_SIZE
					level.units_node.add_child(deputy)
					bm.add_unit(deputy)
					return deputy
	deputy.free()
	return null
