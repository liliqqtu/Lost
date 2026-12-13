extends "res://tests/test_case.gd"

const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const CODEC := preload("res://scripts/save_codec.gd")
const ITEM_TESTS := preload("res://tests/test_preparations_items.gd")
const PROMOTION_TESTS := preload("res://tests/test_preparations_promotion.gd")
const SUPPORT_TESTS := preload("res://tests/test_preparations_support.gd")

class QuietChapter extends "res://scene/level/story_chapter.gd":
	var entered_chapter_start := false

	func _start_level_flow() -> void:
		entered_chapter_start = true

var failures := 0


func _ready() -> void:
	var storage_directory := SaveManagerClass.storage_directory
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/preparations"
	_check_config()
	_check_default_roster()
	_check_save_and_inheritance()
	ITEM_TESTS.run(_check)
	PROMOTION_TESTS.run(_check)
	SUPPORT_TESTS.run(_check)
	SaveManager.delete_slot(1)
	SaveManager.activate_game_data({})
	SaveManagerClass.storage_directory = storage_directory
	print("PREPARATIONS: %d failures" % failures)
	quit(1 if failures else 0)


func _check_config() -> void:
	_check(LAYOUTS.get_prep_config(1) == {"enabled": false, "max_deploy": 0, "forced": []},
		"preparations start in chapter two")
	_check(LAYOUTS.get_prep_config(5).max_deploy == -1 and LAYOUTS.get_prep_config(6).max_deploy == 10,
		"early roster is uncapped and chapter six caps it at ten")
	_check("cade" in LAYOUTS.get_prep_config(6).forced and "yarui" in LAYOUTS.get_prep_config(14).forced
		and "eve" in LAYOUTS.get_prep_config(15).forced, "protected actors are forced on their chapters")


func _check_default_roster() -> void:
	var service := PrepRosterService.new()
	var level := _make_level(2)
	service.setup_for_level(level)
	_check(service.get_max_deploy() == service.get_roster().size() and service.get_remaining_slots() == 0,
		"chapter two deploys every available blue unit by default")
	level.free()
	level = _make_level(19)
	service.setup_for_level(level)
	var haine := _unit(level, &"haine")
	_check(haine != null and haine not in service.get_roster() and not haine.visible
		and haine not in level.battle_manager.units and not haine.has_meta("prep_benched"),
		"chapter nineteen keeps Haine in the scripted reinforcement pool")
	level.free()


func _check_save_and_inheritance() -> void:
	var chapter_six: String = SNAPSHOT.CHAPTERS.level_6.scene
	var party: Array = []
	for id in ["chloe", "rohan", "bren", "lyra"]:
		var scene := load("res://scene/character/units/player_team/%s/%s.tscn" % [id, id]) as PackedScene
		var unit := scene.instantiate() as Unit
		unit.team = 0
		var record := CODEC.unit_state(unit)
		record["id"] = id
		party.append(record)
		unit.free()
	SaveManager.current_slot = 1
	SaveManager.activate_game_data({"chapter_scene": chapter_six, "save_kind": "chapter_start", "party": party})
	var level := _make_level(6)
	var service := PrepRosterService.new()
	service.setup_for_level(level)
	var te := _unit(level, &"te")
	var cade := _unit(level, &"cade")
	var chloe := _unit(level, &"chloe")
	_check(service.get_roster().size() == 11 and service.get_max_deploy() == 10
		and service.get_deployed_units().size() == 10, "chapter six benches one when eleven blue units are available")
	if te == null or cade == null or chloe == null or service.get_deployed_units().is_empty():
		level.free()
		return
	_check(service.is_forced(te) and service.is_forced(cade) and not service.toggle_deploy(cade).ok,
		"forced actors cannot be benched")
	var deploy_cells := service.get_deploy_cells()
	var standby: Unit
	for unit in service.get_roster():
		if not service.is_deployed(unit):
			standby = unit
			break
	_check(standby != null and not service.toggle_deploy(standby).ok, "full roster rejects an additional unit")
	if not service.is_deployed(chloe) and standby != null:
		var replaceable := service.get_deployed_units().filter(func(unit): return not service.is_forced(unit))
		service.toggle_deploy(replaceable.back())
		service.toggle_deploy(chloe)
	_check(service.toggle_deploy(chloe).ok and service.get_remaining_slots() == 1 and _is_benched(level, chloe),
		"a benched unit retains its node and vacates its deployment cell")
	_check(service.toggle_deploy(chloe).ok and service.is_deployed(chloe) and service.get_remaining_slots() == 0,
		"an available slot lets the unit rejoin the field")
	var cell_vacant := chloe.cell
	service.toggle_deploy(chloe)
	var saved_cell := _check_swaps(level, service, cell_vacant)
	var swapped_unit := level.battle_manager.get_unit_at(saved_cell)
	var swapped_id: String = str(swapped_unit.unit_id) if swapped_unit != null else ""
	chloe.lv = 8
	chloe.hp = 1
	var item := preload("res://data/items/fe8/vulnerary.tres").duplicate() as Item
	_check(chloe.add_item(item), "standby actor can still receive inventory")
	ConvoyStore.add(item.duplicate() as Item)
	SupportStore.points["prep-test"] = 3
	SaveManager.party_funds.gold = 3210
	level.story_flags["prep-test"] = true
	SupportStore.mark_deployed(chloe.unit_name)
	service.finalize_deployment(level)
	_check(not SupportStore.export_state().deployed.has(chloe.unit_name)
		and SupportStore.export_state().deployed.size() == service.get_deployed_units().size(),
		"support tracks only units selected for battle")
	SupportStore.mark_deployed(chloe.unit_name)
	level.battle_manager.turn = 4
	_check(SaveManager.save_prep(level, service), "preparation slot writes to disk")
	level.free()
	SaveManager.activate_game_data({})
	var saved := SaveManager.load_from_slot(1)
	_check(saved.get("save_kind") == "prep" and int(saved.get("turn_count", 0)) == 1,
		"preparation slot survives JSON and starts at turn one")
	level = _make_level(6)
	chloe = _unit(level, &"chloe")
	_check(chloe != null and _is_benched(level, chloe) and chloe.lv == 8 and chloe.hp == 1
		and chloe.inventory.any(func(owned): return owned.item_id == item.item_id),
		"optional benched actor restores status and inventory while staying off the map")
	_check(SaveManager.party_funds.gold == 3210 and ConvoyStore.items.size() == 1
		and SupportStore.points.get("prep-test") == 3 and level.story_flags.get("prep-test", false)
		and chloe != null and not SupportStore.export_state().deployed.has(chloe.unit_name),
		"preparation slot restores funds, convoy, support and story flags")
	var meta := SaveManager.last_prep_meta
	_check(SaveManager.last_restore_kind == "prep" and meta.get("deploy_cells", {}).get(swapped_id) == saved_cell,
		"preparation restore exposes the saved deployment positions")
	_check(level.entered_chapter_start and level.battle_manager.turn == 1,
		"restoring preparations resumes chapter start at turn one")
	service = PrepRosterService.new()
	service.setup_for_level(level, meta.get("deployed_ids", []), meta.get("deploy_cells", {}))
	_check(service.get_deploy_cells() == deploy_cells and service.get_remaining_slots() == 1
		and chloe != null and not service.is_deployed(chloe), "reopening preparations preserves the cell pool and bench")
	_check(SaveManager.advance_chapter(level, SaveManager.current_slot), "chapter transition saves from the prepared roster")
	level.free()
	level = _make_level(7)
	chloe = _unit(level, &"chloe")
	_check(chloe != null and chloe.visible and chloe in level.battle_manager.units
		and not chloe.has_meta("prep_benched") and chloe.hp == chloe.max_hp and chloe.lv == 8,
		"next chapter inherits the optional actor healed and available")
	level.free()


func _check_swaps(level: Level, service: PrepRosterService, cell_vacant: Vector2i) -> Vector2i:
	for unit in service.get_deployed_units():
		var cell := unit.cell
		if not service.can_swap_cells(cell, cell_vacant):
			continue
		var terrain: String = Pathfinder.get_terrain_name(level.tile_map, cell_vacant)
		var move_table := unit.move_table.duplicate()
		unit.move_table[terrain] = -1
		_check(not service.can_swap_cells(cell, cell_vacant), "swap rejects terrain the unit cannot enter")
		unit.move_table = move_table
		var blocker: Unit = level.battle_manager.units.filter(func(other): return other.team != 0).front()
		var blocker_cell := blocker.cell
		blocker.cell = cell_vacant
		_check(not service.can_swap_cells(cell, cell_vacant), "swap rejects an occupied non-blue destination")
		blocker.cell = blocker_cell
		_check(service.swap_positions(cell, cell_vacant) and unit.cell == cell_vacant
			and unit.position == Vector2(cell_vacant) * Global.TILE_SIZE, "swap moves the unit into a vacant deployment cell")
		return cell_vacant
	_check(false, "at least one deployed actor can move into the vacant cell")
	return Unit.OFF_MAP_CELL


func _unit(level: Level, id: StringName) -> Unit:
	for unit in SNAPSHOT.all_units(level):
		if unit.unit_id == id:
			return unit
	return null


func _is_benched(level: Level, unit: Unit) -> bool:
	return unit.get_meta("prep_benched", false) and unit.cell == Unit.OFF_MAP_CELL \
		and not unit.visible and unit not in level.battle_manager.units and level.units_node.is_ancestor_of(unit)


func _make_level(chapter: int) -> QuietChapter:
	var scene := load(SNAPSHOT.CHAPTERS["level_%d" % chapter].scene) as PackedScene
	var instance := scene.instantiate()
	instance.set_script(QuietChapter)
	var level := instance as QuietChapter
	level.chapter = chapter
	add_child(level)
	return level


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)
