extends "res://tests/test_case.gd"

const QUIET_CHAPTER = preload("res://tests/test_campaign_save.gd").QuietChapter
const CHAPTER := "res://scene/level/level_1/level_1.tscn"
const CHEST_CELL := Vector2i(14, 17)
const LOOTED_CHEST_CELL := Vector2i(14, 19)
const WALL_CELL := Vector2i(12, 17)
const SHOP_CELL := Vector2i(5, 7)
const BATTLE_ANIMATION_NODE := ^"CanvasLayer/BattleAnimation"
var failures := 0

func _ready() -> void:
	var level := _chapter()
	var bm := level.battle_manager
	var actor: Unit = level.get_node("Units/Te")
	bm.set_talk_scene(null)
	check(not Pathfinder.find_path(bm.tile_map, actor.cell, SHOP_CELL, actor.move_table, []).is_empty(),
		"shop entrance is reachable from the chapter starting area")
	_select(bm, actor, SHOP_CELL)
	_choose(bm, "武器店")
	var shop := level.get_node_or_null("CanvasLayer/Shop") as ShopPanel
	check(shop != null and shop.visible and bm.state == BattleManager.State.SHOP, "real map menu opens the shared shop")
	if shop == null:
		quit(1)
		return
	check(shop._stock.size() == 8 and shop._stock[0].item_id == &"iron_sword", "chapter stock IDs resolve into shop catalog entries")
	shop.close()
	check(bm.state == BattleManager.State.ACTION_MENU and not actor.has_acted, "closing without trade restores the action menu")

	_choose(bm, "武器店")
	_press_shop(level, "start")
	_press_shop(level, "yes")
	for i in 6:
		_press_shop(level, "ui_down")
	_press_shop(level, "yes")
	_press_shop(level, "yes")
	var potion := actor.inventory.back() as Consumable
	check(potion != null and SaveManager.party_funds.gold == 4700, "shop buys a real usable potion with campaign gold")
	_press_shop(level, "start")
	_press_shop(level, "no")
	_press_shop(level, "no")
	_press_shop(level, "start")
	check(actor.has_acted and bm.state == BattleManager.State.CURSOR, "successful purchase consumes the unit action on exit")
	actor.hp = actor.max_hp - 5
	check(potion != null and actor.use_item(potion) and actor.hp == actor.max_hp and potion.durability == 2, "purchased potion restores HP and consumes one use")

	_select(bm, actor, CHEST_CELL)
	check(not bm.commands._extra_actions.has("开启"), "closed chest requires a key")
	var key: Item = load("res://data/items/fe8/chest_key_bundle.tres").duplicate()
	actor.add_item(key)
	bm.commands.show_action_menu()
	check(bm.commands._extra_actions.has("开启"), "a chest key bundle enables the open command")
	await bm.interaction.do_interaction()
	check(_tile_state(level, CHEST_CELL) == "开启" and _tile_state(level, LOOTED_CHEST_CELL) == "关闭", "only the opened chest tile changes")
	check(key.remaining_uses == 4, "opening consumes one use from the bundle")
	_select(bm, actor, CHEST_CELL)
	check(not bm.commands._extra_actions.has("开启"), "opened chest cannot reward twice")
	var thief: Unit = level.get_node("Units/Enemy/Bandit2")
	var looted_chest: Interactable = level.get_node("Interactables/Tile_14_19")
	thief.class_data = preload("res://data/class_data/rohan.tres")
	thief.cell = LOOTED_CHEST_CELL
	thief.global_position = Vector2(thief.cell) * Global.TILE_SIZE
	looted_chest.enemy_target = true
	await bm.phases._execute_enemy_action(thief)
	check(_tile_state(level, LOOTED_CHEST_CELL) == "开启" and thief.inventory.back().item_id == &"vulnerary",
		"enemy theft opens the real tile and moves its reward into the thief's bag")

	var sword := Weapon.new()
	sword.might = 5
	sword.hit = 1000
	sword.weight = 0
	actor.rank_sword = Weapon.WeaponRank.B
	# 留出槽位，专门验证地图上的实际武器选择流程。
	if actor.inventory.size() >= Unit.BAG_LIMIT:
		actor.remove_item_at(0)
	actor.add_item(sword)
	actor.equip_item(sword)
	actor.str = 10
	var wall := bm.interaction.wall_at(WALL_CELL)
	check(wall != null and Pathfinder.get_terrain_cost(bm.tile_map, WALL_CELL, actor.move_table) < 0, "intact wall blocks movement")
	if wall == null:
		quit(1)
		return
	_select(bm, actor, Vector2i(11, 17))
	_choose(bm, "攻击")
	bm.commands.handle_weapon_select_input(_event("yes"))
	check(bm.state == BattleManager.State.TARGET_SELECT and bm.cursor.cell == WALL_CELL, "weapon selection can target the wall")
	await bm.commands.handle_target_select_input(_event("yes"))
	check(wall.wall_hp == 9 and sword.durability == 39, "partial wall damage costs one durability")
	check(SaveManager.save_level(level), "save the open chest and partial wall damage")
	var slot := SaveManager.current_slot
	level.free()
	SaveManager.load_from_slot(slot)
	level = _chapter()
	bm = level.battle_manager
	actor = level.get_node("Units/Te")
	check(_tile_state(level, CHEST_CELL) == "开启" and SaveManager.party_funds.gold == 4700, "open chest graphics and purchase balance survive load")
	thief = level.get_node("Units/Enemy/Bandit2")
	check(_tile_state(level, LOOTED_CHEST_CELL) == "开启" and thief.inventory.back().item_id == &"vulnerary",
		"the looted chest and the enemy's reward survive a real save and load")
	wall = bm.interaction.wall_at(WALL_CELL)
	check(wall != null and wall.wall_hp == 9, "partial wall damage survives load")
	if wall == null:
		quit(1)
		return
	_select(bm, actor, Vector2i(11, 17))
	_choose(bm, "攻击")
	bm.commands.handle_weapon_select_input(_event("yes"))
	await bm.commands.handle_target_select_input(_event("yes"))
	check(bm.interaction.wall_at(WALL_CELL) == null and Pathfinder.get_terrain_cost(bm.tile_map, WALL_CELL, actor.move_table) == 1,
		"destroying wall removes it from targeting and opens a walkable tile")
	check(SaveManager.save_level(level), "save destroyed wall")
	level.free()
	SaveManager.load_from_slot(slot)
	var previous_map_battle := Global.map_battle_enabled
	Global.map_battle_enabled = true
	level = _chapter()
	bm = level.battle_manager
	check(bm.interaction.wall_at(WALL_CELL) == null and Pathfinder.get_terrain_name(bm.tile_map, WALL_CELL) == "地板", "destroyed wall stays passable after reload")
	await _test_map_battle(level)
	Global.map_battle_enabled = previous_map_battle
	quit(1 if failures else 0)

func _test_map_battle(level: Level) -> void:
	var bm := level.battle_manager
	check(bm.combat.get_full_scene() == null and not level.has_node(BATTLE_ANIMATION_NODE),
		"entering a chapter in map mode skips instantiating the full-screen scene")
	var actor: Unit = level.get_node("Units/Te")
	var enemy: Unit = level.get_node("Units/Enemy/Bandit1")
	_select(bm, actor, Vector2i(4, 7))
	enemy.cell = SHOP_CELL
	enemy.global_position = Vector2(enemy.cell) * Global.TILE_SIZE
	enemy.break_current_weapon()
	enemy.hp = 50
	enemy.def_h = 0
	enemy.luk = 100
	actor.personal_skills.clear()
	var sword := actor.current_weapon
	var durability := sword.durability
	actor.lv = 1
	actor.exp = 0
	var captions: Array[String] = []
	bm.tile_map.child_entered_tree.connect(func(child):
		if child is Label:
			captions.append(child.text)
			check(not level.has_node(BATTLE_ANIMATION_NODE), "map battle captions appear without a full-screen scene"))
	sword.hit = -1000
	await bm.combat.execute_attack(actor, enemy)
	check(enemy.hp == 50 and captions.has("MISS"), "map battle shows MISS without applying damage")
	var exp_before := actor.exp
	sword.hit = 1000
	await bm.combat.execute_attack(actor, enemy)
	check(enemy.hp < 50 and sword.durability < durability and actor.exp > exp_before, "map battle applies actual damage, durability and experience")
	check(bm.combat.battle_scene == null and not level.has_node(BATTLE_ANIMATION_NODE),
		"map attacks and experience skip instantiating the full-screen scene")

	var menu := level.system_ui.map_menu
	menu.open()
	menu.handle_input(_event("ui_up"))
	menu.handle_input(_event("yes"))
	check(not Global.map_battle_enabled and not level.has_node(BATTLE_ANIMATION_NODE),
		"choosing full-screen mode defers creation until the scene is needed")
	var full_scene := bm.combat.get_full_scene() as Node2D
	check(full_scene != null and full_scene == level.get_node_or_null(BATTLE_ANIMATION_NODE) and not full_scene.visible,
		"the first full-screen request creates one hidden scene")
	if full_scene == null:
		return
	check(level.talk_scene != null and full_scene.get_parent() == level.talk_scene.get_parent()
		and full_scene.get_index() < level.talk_scene.get_index(),
		"the conversation layer stays above the full-screen scene")
	Global.map_battle_enabled = true
	check(bm.combat.get_full_scene() == null and not full_scene.visible,
		"map mode leaves the cached scene hidden")
	Global.map_battle_enabled = false
	check(bm.combat.get_full_scene() == full_scene, "the next full-screen request reuses the original scene")

func _chapter() -> Level:
	var level: Level = load(CHAPTER).instantiate()
	level.set_script(QUIET_CHAPTER)
	add_child(level)
	return level

func _select(bm: BattleManager, actor: Unit, cell: Vector2i) -> void:
	actor.has_acted = false
	actor.cell = cell
	actor.global_position = Vector2(cell) * Global.TILE_SIZE
	bm.cursor.set_cell(cell)
	bm.selected_unit = actor
	bm.attack_range = actor.get_attack_range(bm.tile_map, [cell])
	bm.commands.show_action_menu()

func _choose(bm: BattleManager, label: String) -> void:
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.find(label))

func _press_shop(level: Level, action: StringName) -> void:
	level._unhandled_input(_event(action))

func _event(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event

func _tile_state(level: Level, cell: Vector2i) -> String:
	return level.tile_map.get_cell_tile_data(cell).get_custom_data("状态")

func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)
