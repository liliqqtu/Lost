extends RefCounted

const MASTER_SEAL := "master_seal"
const EFFECT_IDS := {
	"hero_crest": &"herocrest",
	"knight_s_crest": &"knightscrest",
	"orion_s_bolt": &"orionsbolt",
	"elysian_whip": &"elysianwhip",
	"guiding_ring": &"guidingring",
	"ocean_seal": &"oceanseal",
	MASTER_SEAL: &"masterseal",
}
const ROUTES := {
	"reyn": {"hero_crest": ["hero_m", "ranger_m"]},
	"bren": {"hero_crest": ["warrior_m", "hero_m"]},
	"cade": {"knight_s_crest": ["general_m", "great_knight_m"]},
	"shuoen": {"knight_s_crest": ["general_m", "great_knight_m"]},
	"chloe": {"knight_s_crest": ["paladin_f", "general_f"]},
	"miko": {"knight_s_crest": ["paladin_f", "great_knight_f"], "orion_s_bolt": ["ranger_f"]},
	"adaella": {"elysian_whip": ["falcon_knight_f", "wyvern_lord_f"]},
	"shuluo": {"elysian_whip": ["wyvern_lord_m", "wyvern_knight_m"]},
	"vera": {"guiding_ring": ["valkyrie_f", "bishop_f"]},
	"lyra": {"guiding_ring": ["bishop_f", "sage_f"]},
	"liting": {"guiding_ring": ["bishop_f", "sage_f"]},
	"yarui": {"guiding_ring": ["bishop_f", "sage_f"]},
	"rohan": {"ocean_seal": ["assassin_m", "rogue_m"]},
}
const WT := Weapon.WeaponType
const REQUIRED_WEAPONS := {
	"hero_m": [WT.SWORD, WT.AXE],
	"ranger_m": [WT.SWORD, WT.BOW],
	"warrior_m": [WT.AXE, WT.BOW],
	"general_m": [WT.LANCE, WT.AXE],
	"great_knight_m": [WT.LANCE, WT.AXE],
	"paladin_f": [WT.SWORD, WT.LANCE],
	"general_f": [WT.LANCE, WT.AXE],
	"great_knight_f": [WT.LANCE, WT.AXE],
	"ranger_f": [WT.SWORD, WT.BOW],
	"falcon_knight_f": [WT.SWORD, WT.LANCE],
	"wyvern_lord_f": [WT.LANCE],
	"wyvern_lord_m": [WT.LANCE, WT.AXE],
	"wyvern_knight_m": [WT.LANCE],
	"valkyrie_f": [WT.ANIMA, WT.STAFF],
	"bishop_f": [WT.LIGHT, WT.STAFF],
	"sage_f": [WT.ANIMA, WT.LIGHT, WT.STAFF],
	"assassin_m": [WT.SWORD],
	"rogue_m": [WT.SWORD],
}
const BATTLE_IDLE := {
	WT.SWORD: &"sword_idle", WT.LANCE: &"lance_idle", WT.AXE: &"axe_idle", WT.BOW: &"bow_idle",
	WT.ANIMA: &"magic_idle", WT.LIGHT: &"magic_idle", WT.STAFF: &"staff_idle",
}
const ROUTE_LABELS := {
	"ranger_m": "游侠", "ranger_f": "游侠",
	"great_knight_m": "重骑士", "great_knight_f": "重骑士",
	"falcon_knight_f": "圣天马骑士", "wyvern_knight_m": "飞龙骑士",
}
const STATS := ["hp", "str", "mag", "skl", "spd", "luk", "def_h", "res", "con", "move"]


static func run(check: Callable) -> void:
	var seals: Dictionary[String, Item] = {}
	for seal_id: String in EFFECT_IDS:
		var seal := load("res://data/items/fe8/%s.tres" % seal_id) as Item
		check.call(seal != null and seal.item_kind == &"promotion" and seal.effect_id == EFFECT_IDS[seal_id],
			"%s loads with the requested promotion effect ID" % seal_id)
		if seal == null:
			return
		seals[seal_id] = seal
	for unit_id: String in ROUTES:
		_check_unit_routes(check, unit_id, seals)
	_check_rejections(check, seals)
	_check_equipment(check, seals["knight_s_crest"])


static func _check_unit_routes(check: Callable, unit_id: String, seals: Dictionary[String, Item]) -> void:
	var actor := _spawn_unit(unit_id)
	check.call(actor != null and actor.unit_id == StringName(unit_id), "%s promotion fixture loads" % unit_id)
	if actor == null:
		return
	var specific: Dictionary = ROUTES[unit_id]
	var combined: Array[String] = []
	for routes: Array in specific.values():
		for route_id: String in routes:
			combined.append(route_id)
	for seal_id: String in seals:
		var seal := seals[seal_id].duplicate() as Item
		if not actor.add_item(seal):
			check.call(false, "%s has a free slot for a seal" % unit_id)
			break
		var expected: Array = combined if seal_id == MASTER_SEAL else specific.get(seal_id, [])
		var branches := UnitPromotion.get_branches_for_item(actor, seal)
		var found: Array[String] = []
		for branch in branches:
			found.append(str(branch.get("route_id", "")))
		var usable := PrepItemService.can_use_in_prep(actor, seal)
		var wanted := not expected.is_empty()
		check.call(found == expected and UnitPromotion.can_promote_with_item(actor, seal) == wanted
			and usable.get("ok", false) == wanted and (not wanted or (usable.get("kind") == &"promotion"
			and usable.get("branches") == branches)), "%s / %s resolves exactly the listed choices" % [unit_id, seal_id])
		for route_id: String in expected:
			_test_route(check, unit_id, seal, route_id)
		actor.remove_item(seal)
	actor.free()


static func _test_route(check: Callable, unit_id: String, template: Item, route_id: String) -> void:
	var label := "%s / %s / %s" % [unit_id, template.item_id, route_id]
	var unit := _spawn_unit(unit_id)
	var seal := template.duplicate() as Item
	if not unit.add_item(seal):
		check.call(false, "%s has a free slot for a seal" % label)
		unit.free()
		return
	var branch := {}
	for choice in UnitPromotion.get_branches_for_item(unit, seal):
		if choice.get("route_id") == route_id:
			branch = choice
			break
	if not _check_branch_resources(check, label, branch, route_id):
		unit.free()
		return
	var target: ClassData = branch.class_data
	unit.max_hp = target.cap_hp - 1
	unit.hp = unit.max_hp - 3
	unit.str = target.cap_str
	var initial_stats := _capture_stats(unit)
	var initial_hp := unit.hp
	var initial_class := unit.class_data.job_name
	var initial_battle := unit.battle_frames
	var initial_bag := unit.inventory.duplicate()
	initial_bag.erase(seal)
	var previous_ranks := {}
	for weapon_type: int in branch.weapon_types:
		previous_ranks[weapon_type] = unit.get_weapon_ex(weapon_type)
	var preview := UnitPromotion.preview_gains(unit, branch)
	var result := UnitPromotion.promote_with_item(unit, seal, route_id)
	check.call(result.get("ok", false) and result.get("route_id") == route_id and unit.class_data == target
		and unit.lv == 1 and unit.exp == 0 and unit.inventory == initial_bag,
		"%s promotes and consumes only the chosen item" % label)
	var gains: Dictionary = result.get("gains", {})
	var capped := gains == preview and unit.hp == initial_hp + int(gains.get("hp", 0)) and unit.hp <= unit.max_hp
	var improved := false
	for stat: String in STATS:
		var actual_gain := int(unit.get("max_hp" if stat == "hp" else stat)) - int(initial_stats[stat])
		capped = capped and actual_gain >= 0 and actual_gain == int(gains.get(stat, 0)) \
			and int(initial_stats[stat]) + actual_gain <= int(target.get("cap_" + stat))
		improved = improved or actual_gain > 0
	check.call(capped and improved and unit.str == target.cap_str,
		"%s applies the previewed gains within the new class caps" % label)
	var proficient := true
	for weapon_type: int in branch.weapon_types:
		var minimum_rank := maxi(Weapon.WeaponRank.E, previous_ranks[weapon_type])
		proficient = proficient and int(unit.weapon_xp.get(weapon_type, 0)) >= Weapon.WEXP_THRESHOLDS[Weapon.WeaponRank.E] \
			and unit.get_weapon_ex(weapon_type) >= minimum_rank
	check.call(proficient, "%s unlocks offered weapon types at E and preserves existing proficiency" % label)
	var map_sprite := unit.get_node_or_null("MapSprite2D") as AnimatedSprite2D
	check.call(map_sprite != null and map_sprite.sprite_frames == branch.map_frames and map_sprite.animation == &"idle"
		and unit.battle_frames == branch.battle_frames and result.get("new_battle_frames") == branch.battle_frames
		and result.get("old_battle_frames") == initial_battle and result.get("old_class_name") == initial_class
		and result.get("new_class_name") == target.job_name and result.get("unit_name") == unit.unit_name
		and result.get("granted_items") is Array, "%s refreshes the sprites and supplies ceremony data" % label)
	unit.free()


static func _check_branch_resources(check: Callable, label: String, branch: Dictionary, route_id: String) -> bool:
	var class_data := branch.get("class_data") as ClassData
	var map_frames := branch.get("map_frames") as SpriteFrames
	var battle_frames := branch.get("battle_frames") as SpriteFrames
	var valid := class_data != null and class_data.is_promoted and map_frames != null and battle_frames != null
	check.call(valid, "%s loads the target class and both sprite resources" % label)
	if not valid:
		return false
	var fields := ["route_id", "option_title", "route_tag", "confirm_text", "stat_deltas", "weapons_summary",
		"weapon_types", "skill_summary"]
	var title: String = branch.get("option_title", "")
	check.call(branch.has_all(fields) and branch.stat_deltas is Dictionary and branch.weapon_types is Array
		and title.contains(ROUTE_LABELS.get(route_id, class_data.job_name)),
		"%s exposes the selector data" % label)
	if not branch.get("weapon_types") is Array:
		return false
	var expected_class := "res://data/class_data/%s.tres" % route_id
	var expected_map := "res://data/map_sprite_frames/%s_map_sprite.tres" % route_id
	var expected_battle := "res://data/battle_animation_tres/%s_frames.tres" % route_id
	check.call(_matches_file(class_data, expected_class) and _matches_file(map_frames, expected_map)
		and _matches_file(battle_frames, expected_battle), "%s loads the corresponding on-disk .tres files" % label)
	var has_map := true
	for animation: StringName in [&"idle", &"idle_selected", &"move_up", &"move_down", &"move_left"]:
		has_map = has_map and _has_frames(map_frames, animation)
	var has_battle := true
	for weapon_type: int in REQUIRED_WEAPONS[route_id]:
		has_battle = has_battle and branch.weapon_types.has(weapon_type) \
			and _has_frames(battle_frames, BATTLE_IDLE[weapon_type])
	check.call(has_map and has_battle, "%s has usable map and weapon animations" % label)
	return true


static func _check_rejections(check: Callable, seals: Dictionary[String, Item]) -> void:
	var unit := _spawn_unit("reyn")
	var seal := seals[MASTER_SEAL].duplicate() as Item
	var original_class := unit.class_data
	var initial_bag := unit.inventory.duplicate()
	check.call(not UnitPromotion.promote_with_item(unit, seal, "hero_m").get("ok", false)
		and unit.class_data == original_class and unit.inventory == initial_bag and unit.lv == 10,
		"an unowned seal cannot change class, level or inventory")
	if not unit.add_item(seal):
		check.call(false, "a seal fits in the rejection fixture's inventory")
		unit.free()
		return
	check.call(not UnitPromotion.promote_with_item(unit, seal, "general_m").get("ok", false)
		and unit.class_data == original_class and unit.inventory.has(seal) and unit.lv == 10,
		"an unrelated route fails without consuming its seal")
	check.call(not UnitPromotion.promote_with_item(unit, seal.duplicate() as Item, "hero_m").get("ok", false)
		and unit.class_data == original_class and unit.inventory.has(seal),
		"a different master seal instance cannot consume the owned one")
	seal.remaining_uses = 0
	_check_ineligible(check, unit, seal, "depleted master seal")
	seal.remaining_uses = 1
	var legacy := seals["knight_s_crest"].duplicate() as Item
	legacy.effect_id = &"knightcrest"
	var cade := _spawn_unit("cade")
	check.call(cade.add_item(legacy) and UnitPromotion.can_promote_with_item(cade, legacy),
		"an older knight crest instance still resolves its promotion routes")
	cade.free()
	unit.lv = 9
	_check_ineligible(check, unit, seal, "level nine")
	unit.lv = 10
	unit.class_data = null
	_check_ineligible(check, unit, seal, "missing class")
	unit.class_data = preload("res://data/class_data/hero_m.tres")
	_check_ineligible(check, unit, seal, "already promoted")
	unit.class_data = preload("res://data/class_data/elaine.tres")
	_check_ineligible(check, unit, seal, "dancer class under a supported unit ID")
	unit.free()
	_check_ineligible(check, null, seal, "null unit")
	for unit_id: String in ["te", "elaine"]:
		unit = _spawn_unit(unit_id)
		var own_seal := seal.duplicate() as Item
		check.call(unit.add_item(own_seal), "%s can hold a master seal" % unit_id)
		_check_ineligible(check, unit, own_seal, unit_id)
		unit.free()


static func _check_equipment(check: Callable, template: Item) -> void:
	var miko := _spawn_unit("miko")
	var bow := preload("res://data/items/fe8/iron_bow.tres").duplicate() as Weapon
	var seal := template.duplicate() as Item
	var setup := miko.add_item(bow) and miko.add_item(seal) and miko.equip_item(bow)
	check.call(setup, "Miko can equip the bow before promoting to paladin")
	if setup:
		var xp := miko.get_weapon_xp(WT.BOW)
		var promotion := UnitPromotion.promote_with_item(miko, seal, "paladin_f")
		check.call(promotion.get("ok", false) and miko.current_weapon == null and miko.inventory.front() == bow
			and not miko.can_equip(bow) and miko.weapon_xp.get(WT.BOW) == xp,
			"Miko's paladin route unequips the bow while keeping the item, slot and earned XP")
	miko.free()


static func _check_ineligible(check: Callable, unit: Unit, seal: Item, label: String) -> void:
	check.call(not UnitPromotion.can_promote_with_item(unit, seal)
		and UnitPromotion.get_branches_for_item(unit, seal).is_empty()
		and not PrepItemService.can_use_in_prep(unit, seal).get("ok", false)
		and not UnitPromotion.promote_with_item(unit, seal, "hero_m").get("ok", false)
		and (unit == null or unit.inventory.has(seal)), "%s cannot promote with a master seal" % label)


static func _spawn_unit(unit_id: String) -> Unit:
	var scene := load("res://scene/character/units/player_team/%s/%s.tscn" % [unit_id, unit_id]) as PackedScene
	if scene == null:
		return null
	var unit := scene.instantiate() as Unit
	unit.lv = 10
	unit.exp = 67
	return unit


static func _capture_stats(unit: Unit) -> Dictionary:
	var result := {}
	for stat: String in STATS:
		result[stat] = unit.get("max_hp" if stat == "hp" else stat)
	return result


static func _matches_file(resource: Resource, expected_path: String) -> bool:
	return resource.resource_path.to_lower() == expected_path and FileAccess.file_exists(resource.resource_path)


static func _has_frames(frames: SpriteFrames, animation: StringName) -> bool:
	return frames.has_animation(animation) and frames.get_frame_count(animation) > 0 \
		and frames.get_frame_texture(animation, 0) != null
