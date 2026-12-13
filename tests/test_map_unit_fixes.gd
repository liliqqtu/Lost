extends "res://tests/test_case.gd"

## 回归地图单位的 Boss 与救援标记、高山通行，以及相关存读档兼容性。

const QUIET_CHAPTER = preload("res://tests/test_campaign_save.gd").QuietChapter
const CODEC = preload("res://scripts/save_codec.gd")
var failures := 0

func _ready() -> void:
	var level: Level = load("res://scene/level/level_1/level_1.tscn").instantiate()
	level.set_script(QUIET_CHAPTER)
	add_child(level)
	var bm := level.battle_manager
	var boss: Unit = level.get_node("Units/Enemy/Boss")
	var te: Unit = level.get_node("Units/Te")
	var isar: Unit = level.get_node("Units/Isar")
	var reyn: Unit = level.get_node("Units/Reyn")
	var bandit: Unit = level.get_node("Units/Enemy/Bandit1")
	var boss_badge: Sprite2D = boss.get_node("MapBadge")
	var te_badge: Sprite2D = te.get_node("MapBadge")
	check(boss_badge.visible and boss_badge.texture.resource_path.ends_with("boss_shield_icon.png"),
		"Boss unit displays the shield")
	check(not te_badge.visible, "ordinary unit has no badge")
	te.carried_unit = isar
	isar.carried_by = te
	te_badge._process(0.0)
	check(te_badge.visible and te_badge.texture.resource_path.ends_with("rescue_icon_blue.png"), "carrier displays rescue badge")
	te_badge._process(0.4)
	check(not te_badge.visible, "rescue badge blinks")
	te.carried_unit = null
	isar.carried_by = null
	te_badge._process(0.0)
	check(not te_badge.visible, "dropping the carried unit clears the badge")

	check(Pathfinder.get_terrain_name(bm.tile_map, bandit.cell) == "高山", "chapter enemy spawns on high mountain")
	var saved := CODEC.unit_state(bandit)
	saved.fields.move_table.erase("高山")
	CODEC.apply_unit(bandit, saved)
	check(bandit.move_table.get("高山") == 3, "old saves keep Brigand high-mountain capability")
	check(Pathfinder.get_terrain_cost(bm.tile_map, bandit.cell, te.move_table) < 0, "ordinary units cannot enter peaks")
	var before := bandit.cell
	await bm.phases._execute_enemy_action(bandit)
	check(bandit.cell != before and bandit.has_acted, "real mountain-spawned Brigand completes an AI move")

	bm.selected_unit = te
	te.canto_remaining = 2
	te.talk = "伊萨尔"
	isar.talk = "忒"
	isar.cell = te.cell + Vector2i.RIGHT
	bm.attack_range = te.get_attack_range(bm.tile_map, [te.cell])
	bm.commands.show_action_menu()
	check(not bm.commands._extra_actions.has("对话"), "chapter one suppresses unmatched Te and Isar dialogue")
	reyn.cell = te.cell + Vector2i.DOWN
	reyn.talk = "忒"
	bm.commands.show_action_menu()
	check(bm.commands._extra_actions.has("对话"), "valid Reyn talk is offered next to a stale match")
	bm.commands._on_menu_confirmed(bm.commands._extra_actions.find("对话"))
	check(bm.state == BattleManager.State.DIALOGUE, "confirming talk opens the real dialogue scene")
	var start := InputEventAction.new()
	start.action = "start"
	start.pressed = true
	for _i in range(4):
		if bm.state != BattleManager.State.DIALOGUE:
			break
		bm.handle_input(start)
	check(reyn.team == 0 and reyn.talk.is_empty() and te.talk == "伊萨尔", "recruitment consumes only the matching talk request")
	check(bm.state == BattleManager.State.CANTO_MOVING and bm.selected_unit == te and te.canto_remaining == 2,
		"Flourish immediately enters Canto with the remaining movement")
	quit(1 if failures else 0)

func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error(message)
