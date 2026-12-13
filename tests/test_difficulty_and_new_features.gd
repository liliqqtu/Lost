extends "res://tests/test_case.gd"

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const SAVE_MENU_SCENE := preload("res://scene/ui/save_slot_menu.tscn")
const SAVE_CARD_SHADER := preload("res://data/shader/save_slot_card.gdshader")
const CADE_SCENE := preload("res://scene/character/units/player_team/cade/cade.tscn")
const TE_SCENE := preload("res://scene/character/units/player_team/te/te.tscn")
const ADAELLA_SCENE := preload("res://scene/character/units/player_team/adaella/adaella.tscn")

class QuietPrologue extends "res://scene/level/level_0/level_0.gd":
	func _start_level_flow() -> void:
		pass
	func _on_battle_victory() -> void:
		pass

class QuietChapterOne extends "res://scene/level/level_1/level_1.gd":
	func _start_level_flow() -> void:
		pass
	func _on_battle_victory() -> void:
		pass

class QuietStory extends "res://scene/level/story_chapter.gd":
	func _start_level_flow() -> void:
		pass
	func _on_battle_victory() -> void:
		pass

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
	else:
		print("PASS: ", message)


func _ready() -> void:
	var old_dir := SaveManagerClass.storage_directory
	var old_map_battle := Global.map_battle_enabled
	SaveManagerClass.storage_directory = "res://tests/.runtime_saves/diff_features"
	_clear_save_dir()

	await _test_difficulty_and_save_slot_ui()
	await _test_casual_vs_hard_permadeath()
	await _test_enemy_drops_and_thief_loot()
	_test_weapon_effectiveness()
	await _test_all_layouts_normal_and_hard()

	Global.map_battle_enabled = old_map_battle
	SaveManager.activate_game_data({})
	SaveManagerClass.storage_directory = old_dir
	print("DIFFICULTY_AND_FEATURES: %d failures" % failures)
	quit(1 if failures else 0)


func _clear_save_dir() -> void:
	for slot_id in range(1, 4):
		SaveManager.delete_slot(slot_id)


func _spawn_level(ch: int) -> Level:
	var scene := load("res://scene/level/level_%d/level_%d.tscn" % [ch, ch]) as PackedScene
	var level: Level = scene.instantiate()
	if ch == 0:
		level.set_script(QuietPrologue)
	elif ch == 1:
		level.set_script(QuietChapterOne)
	else:
		level.set_script(QuietStory)
		level.chapter = ch
	add_child(level)
	return level


func _cleanup_level(level: Node) -> void:
	level.queue_free()
	await get_tree().process_frame
	SaveManager.activate_game_data({})


func _test_difficulty_and_save_slot_ui() -> void:
	SaveManager.start_new_game(1, SaveManagerClass.DIFFICULTY_NORMAL)
	check(not SaveManager.is_hard_difficulty(), "new game normal sets normal difficulty")
	SaveManager.start_new_game(2, SaveManagerClass.DIFFICULTY_HARD)
	check(SaveManager.is_hard_difficulty(), "new game hard sets hard difficulty")

	var loaded := SaveManager.load_from_slot(2)
	check(loaded.get("difficulty") == SaveManagerClass.DIFFICULTY_HARD and SaveManager.is_hard_difficulty(),
		"reloading slot 2 restores hard difficulty")

	var menu := SAVE_MENU_SCENE.instantiate() as SaveSlotMenu
	add_child(menu)
	await get_tree().process_frame
	var card1 := menu.slot_cards[0]
	var card2 := menu.slot_cards[1]
	var mat1 := card1.material as ShaderMaterial
	var mat2 := card2.material as ShaderMaterial
	check(mat1 != null and mat1.shader == SAVE_CARD_SHADER and mat1.get_shader_parameter("is_hard") == false,
		"normal slot card binds shader with is_hard=false")
	check(mat2 != null and mat2.shader == SAVE_CARD_SHADER and mat2.get_shader_parameter("is_hard") == true,
		"hard slot card binds red card shader with is_hard=true")
	check(card2.get_node("LblDifficulty").text == SaveManagerClass.DIFFICULTY_HARD,
		"hard slot card displays difficulty badge")

	menu.selected_slot_index = 2
	menu._open_difficulty_panel()
	check(menu.current_state == SaveSlotMenu.State.SELECT_DIFFICULTY and menu.difficulty_index == 0,
		"difficulty selector opens defaulting to normal")
	var ev := InputEventAction.new()
	ev.action = "ui_down"
	ev.pressed = true
	menu._handle_input_difficulty(ev)
	check(menu.difficulty_index == 1, "difficulty selector toggles to hard on ui_down")

	menu.queue_free()
	await get_tree().process_frame


func _test_casual_vs_hard_permadeath() -> void:
	# Normal (Casual): fallen non-VIP unit withdraws and rejoins next chapter.
	SaveManager.start_new_game(1, SaveManagerClass.DIFFICULTY_NORMAL)
	var ch2 := _spawn_level(2)
	var bm2 := ch2.battle_manager
	var elaine: Unit = ch2.rules.unit("elaine")
	check(elaine != null, "ch2 spawns elaine in normal")
	bm2.remove_unit(elaine)
	check(elaine.get_meta("casual_withdrawn", false) == true and not SaveManager.fallen_units.has("elaine"),
		"normal mode withdraws defeated ally without adding to fallen_units")
	SaveManager.advance_chapter(ch2, 1)
	await _cleanup_level(ch2)
	SaveManager.load_from_slot(1)
	var ch3 := _spawn_level(3)
	var elaine3: Unit = ch3.rules.unit("elaine")
	check(elaine3 != null and not elaine3.get_meta("casual_withdrawn", false) and elaine3.hp == elaine3.max_hp and elaine3.visible,
		"casual withdrawn unit rejoins healed at next chapter start")
	await _cleanup_level(ch3)

	# Hard (Permadeath): fallen non-VIP unit enters fallen_units and stays absent.
	SaveManager.start_new_game(2, SaveManagerClass.DIFFICULTY_HARD)
	var ch2_h := _spawn_level(2)
	await _test_red_healer_ai(ch2_h)
	var elaine_h: Unit = ch2_h.rules.unit("elaine")
	ch2_h.battle_manager.remove_unit(elaine_h)
	check(SaveManager.fallen_units.has("elaine"), "hard mode records defeated unit into fallen_units")
	SaveManager.advance_chapter(ch2_h, 2)
	await _cleanup_level(ch2_h)
	SaveManager.load_from_slot(2)
	var ch3_h := _spawn_level(3)
	check(ch3_h.rules.unit("elaine") == null, "permadeath keeps fallen unit absent in next chapter")
	await _test_chapter3_night_fog(ch3_h)
	await _cleanup_level(ch3_h)


func _test_enemy_drops_and_thief_loot() -> void:
	Global.map_battle_enabled = true
	SaveManager.start_new_game(2, SaveManagerClass.DIFFICULTY_HARD)
	var ch1 := _spawn_level(1)
	var bm := ch1.battle_manager
	bm.interaction.talk_scene = null
	var te: Unit = ch1.get_node("Units/Te")
	var boss: Unit = ch1.get_node("Units/Enemy/Boss")
	check(boss.drop_last_item and boss.inventory.back().item_id == &"red_gem",
		"ch1 hard boss carries droppable red gem at end of inventory")

	# Direct combat kill drop into killer bag.
	var drop_target: Unit = ch1.get_node("Units/Enemy/Bandit2")
	var gem := (load("res://data/items/fe8/red_gem.tres") as Item).duplicate() as Item
	drop_target.add_item(gem)
	drop_target.drop_last_item = true
	drop_target.cell = te.cell + Vector2i.DOWN
	drop_target.global_position = Vector2(drop_target.cell) * Global.TILE_SIZE
	drop_target.hp = 1
	drop_target.def_h = 0
	te.str = 40
	te.skl = 40
	var prev_size := te.inventory.size()
	await bm.combat.execute_attack(te, drop_target)
	check(te.inventory.size() == prev_size + 1 and te.inventory.back().item_id == &"red_gem",
		"killing drop_last_item enemy delivers last item to killer inventory")

	# Overflow to convoy when bag is full.
	while te.inventory.size() < Unit.BAG_LIMIT:
		te.add_item((load("res://data/items/fe8/vulnerary.tres") as Item).duplicate() as Item)
	var convoy_before := ConvoyStore.items.size()
	var blue_gem := (load("res://data/items/fe8/blue_gem.tres") as Item).duplicate() as Item
	await bm.combat._deliver_drop(te, blue_gem)
	check(ConvoyStore.items.size() == convoy_before + 1 and ConvoyStore.items.back().item_id == &"blue_gem",
		"full killer bag routes dropped item into convoy")

	# Enemy thief chest loot marks drop_last_item = true.
	var thief: Unit = ch1.get_node("Units/Enemy/Bandit1")
	thief.class_data = load("res://data/class_data/rohan.tres")
	thief.drop_last_item = false
	var chest_cell := Vector2i(14, 19)
	var chest := ch1.get_node("Interactables/Tile_14_19") as Interactable
	chest.enemy_target = true
	thief.cell = chest_cell
	thief.global_position = Vector2(chest_cell) * Global.TILE_SIZE
	await bm.phases._execute_enemy_action(thief)
	check(thief.drop_last_item and thief.inventory.back().item_id == &"vulnerary",
		"enemy thief stealing chest sets drop_last_item so reward stays recoverable")

	await _cleanup_level(ch1)


func _test_weapon_effectiveness() -> void:
	var cade := CADE_SCENE.instantiate() as Unit
	var te := TE_SCENE.instantiate() as Unit
	var adaella := ADAELLA_SCENE.instantiate() as Unit
	var armorslayer := (load("res://data/items/fe8/armorslayer.tres") as Weapon).duplicate() as Weapon
	var horseslayer := (load("res://data/items/fe8/horseslayer.tres") as Weapon).duplicate() as Weapon
	var iron_bow := (load("res://data/items/fe8/iron_bow.tres") as Weapon).duplicate() as Weapon
	var iron_sword := (load("res://data/items/fe8/iron_sword.tres") as Weapon).duplicate() as Weapon
	var delphi := (load("res://data/items/fe8/delphi_shield.tres") as Item).duplicate() as Item

	te.rank_sword = Weapon.WeaponRank.A
	te.weapon_xp[Weapon.WeaponType.SWORD] = Weapon.WEXP_THRESHOLDS[Weapon.WeaponRank.D]
	te.add_item(armorslayer)
	te.equip_item(armorslayer)
	check(BattleCalculator.is_effective_against(armorslayer, cade), "armorslayer is effective against armor")
	var eff_dmg := BattleCalculator.calculate_damage(te, cade)
	te.add_item(iron_sword)
	te.equip_item(iron_sword)
	check(not BattleCalculator.is_effective_against(iron_sword, cade), "iron sword is not effective against armor")
	check(eff_dmg == maxi(0, te.str + armorslayer.might * 3 - cade.def_h),
		"effective weapon applies 3x weapon might")

	check(BattleCalculator.is_effective_against(horseslayer, te), "horseslayer is effective against nomad cavalry")
	check(BattleCalculator.is_effective_against(iron_bow, adaella), "bow is effective against flier")
	adaella.add_item(delphi)
	check(not BattleCalculator.is_effective_against(iron_bow, adaella), "delphi shield negates flier bow weakness")

	cade.free()
	te.free()
	adaella.free()


func _test_red_healer_ai(ch2: Level) -> void:
	var bm := ch2.battle_manager
	var priest := _find_by_id(bm.units, &"priest_a")
	var wounded_enemy := _find_by_id(bm.units, &"raider_c")
	check(priest != null and wounded_enemy != null, "ch2 hard spawns red priest and ally")
	wounded_enemy.cell = priest.cell + Vector2i.DOWN
	wounded_enemy.global_position = Vector2(wounded_enemy.cell) * Global.TILE_SIZE
	wounded_enemy.hp = 5
	wounded_enemy.update_hp_bar()
	var heal_staff := priest.inventory[0] as Weapon
	var uses_before := heal_staff.durability
	await bm.phases._execute_enemy_action(priest)
	check(wounded_enemy.hp > 5 and heal_staff.durability == uses_before - 1,
		"red enemy priest heals wounded red unit and spends staff durability")


func _test_chapter3_night_fog(ch3: Level) -> void:
	var bm := ch3.battle_manager
	check(bm.fog != null and bm.fog.enabled and bm.fog.base_vision == 4,
		"chapter 3 enables night fog with hard vision 4")
	var te: Unit = ch3.rules.unit("te")
	var lyra: Unit = ch3.rules.unit("lyra")
	var hidden_enemy := _find_by_id(bm.units, &"beast_b")
	check(hidden_enemy != null and not hidden_enemy.visible and not bm.fog.is_unit_visible(hidden_enemy),
		"unlit distant enemy is hidden by night fog")

	# Torch adds +4 vision and decays 1 per turn.
	var torch := (load("res://data/items/fe8/torch_item.tres") as Item).duplicate() as Item
	lyra.add_item(torch)
	var base_v: int = bm.fog.get_unit_vision(lyra)
	check(bm.fog.apply_torch(lyra, torch), "torch item activates vision bonus in fog")
	check(bm.fog.get_unit_vision(lyra) == base_v + 4, "torch adds +4 vision immediately")
	bm.fog.tick_player_turn()
	check(bm.fog.get_unit_vision(lyra) == base_v + 3, "fog turn tick decays torch bonus by 1")
	for _i in 3:
		bm.fog.tick_player_turn()
	check(bm.fog.get_unit_vision(lyra) == base_v, "torch bonus expires completely after 4 turns")

	# Hidden enemy is omitted from player blockers and triggers ambush stop before collision.
	var ambush_cell := te.cell + Vector2i(0, -6)
	hidden_enemy.cell = ambush_cell
	hidden_enemy.global_position = Vector2(ambush_cell) * Global.TILE_SIZE
	bm.fog.refresh()
	check(not hidden_enemy.visible, "repositioned distant enemy stays hidden outside vision")
	var blocked := bm.get_blocked_cells(te)
	check(not blocked.has(ambush_cell), "hidden enemy does not reveal itself via blocked_cells")
	var path: Array[Vector2i] = [te.cell, te.cell + Vector2i(0, -5), ambush_cell, ambush_cell + Vector2i(0, -1)]
	var trimmed: Dictionary = bm.fog.trim_path_at_ambush(te, path)
	check(trimmed.ambushed and trimmed.path[-1] == te.cell + Vector2i(0, -5),
		"stepping into unlit enemy stops movement at ambush cell before enemy")


func _test_all_layouts_normal_and_hard() -> void:
	for ch in LAYOUTS.CHAPTERS:
		var norm := LAYOUTS.get_layout(ch, false)
		var hard := LAYOUTS.get_layout(ch, true)
		check(hard.size() > norm.size(), "ch%d hard layout adds extra threats over normal" % ch)
	var samples := [[0, SaveManagerClass.DIFFICULTY_HARD]]
	for sample in samples:
		var ch: int = sample[0]
		var diff: String = sample[1]
		SaveManager.start_new_game(1, diff)
		var level := _spawn_level(ch)
		var bm := level.battle_manager
		var enemies := bm.units.filter(func(u): return u.team == 1)
		var players := bm.units.filter(func(u): return u.team == 0)
		check(not players.is_empty() and not enemies.is_empty(),
			"ch%d (%s) spawns player and enemy forces" % [ch, diff])
		for u in bm.units:
			check(Pathfinder.get_terrain_cost(bm.tile_map, u.cell, u.move_table) >= 0,
				"ch%d (%s) %s stands on passable tile %s" % [ch, diff, u.unit_id, u.cell])
		await _cleanup_level(level)


func _find_by_id(units: Array, target_id: StringName) -> Unit:
	for u in units:
		if is_instance_valid(u) and u.unit_id == target_id:
			return u
	return null
