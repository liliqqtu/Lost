extends "res://tests/test_case.gd"

var failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _ready() -> void:
	# 1. 确认未篡改主场景配置
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene"))
	check(main_scene == "res://scene/ui/title_screen.tscn", "main_scene remains title_screen.tscn")

	# 2. 确认新增音效路径有效
	for key in [AudioCatalog.SE_MAP_HEAL, AudioCatalog.SE_HP_RECOVERY, AudioCatalog.SE_STAT_UP, AudioCatalog.SE_TORCH]:
		var p := AudioCatalog.path_for(key)
		check(p != "" and ResourceLoader.exists(p), "AudioCatalog path exists: %s" % p)

	# 3. 加载沙盒测试关卡并等待首回合就绪
	var sandbox_scene := load("res://tests/test_sandbox.tscn") as PackedScene
	check(sandbox_scene != null, "test_sandbox.tscn loads")
	if sandbox_scene == null:
		quit(1)
		return
	var level := sandbox_scene.instantiate() as Level
	add_child(level)
	await get_tree().create_timer(1.5).timeout

	var bm := level.battle_manager
	check(bm != null and bm.state == BattleManager.State.CURSOR, "sandbox reaches CURSOR state quickly")
	var te := level.get_node_or_null("Units/Te") as Unit
	var vera := level.get_node_or_null("Units/Vera") as Unit
	var reyn := level.get_node_or_null("Units/Reyn") as Unit
	check(te != null and vera != null and reyn != null, "sandbox has Te, Vera, Reyn")
	check(te.team == 0 and vera.team == 0 and reyn.team == 0, "all three player units are controllable (team 0)")
	check(te.hp < te.max_hp, "Te starts injured for potion testing")

	var enemies := bm.units.filter(func(u: Unit) -> bool: return u.team == 1)
	check(enemies.size() >= 3, "sandbox spawns at least 3 enemy units")

	# 4. 通过 ItemMenu 实际触发伤药消耗品 + 动画特效
	var before_hp := te.hp
	var vulnerary_idx := -1
	for i in te.inventory.size():
		if te.inventory[i] != null and te.inventory[i].item_id == &"vulnerary":
			vulnerary_idx = i
			break
	check(vulnerary_idx >= 0, "Te carries vulnerary in sandbox")
	bm.selected_unit = te
	bm.commands.item_menu.open(te)
	bm.state = BattleManager.State.ITEM_MENU
	bm.commands.item_menu._index = vulnerary_idx
	bm.commands.item_menu._confirm()
	await get_tree().create_timer(0.95).timeout
	check(te.hp > before_hp, "vulnerary restores Te's HP (%d -> %d)" % [before_hp, te.hp])
	check(te.has_acted or bm.state == BattleManager.State.CANTO_MOVING, "item use completes action after MapItemFX")
	if bm.state == BattleManager.State.CANTO_MOVING:
		bm.end_action(false)

	# 5. 测试天使之衣能力成长道具特效
	var before_max_hp := te.max_hp
	var robe_idx := -1
	for i in te.inventory.size():
		if te.inventory[i] != null and te.inventory[i].item_id == &"angelic_robe":
			robe_idx = i
			break
	check(robe_idx >= 0, "Te carries angelic_robe in sandbox")
	bm.selected_unit = te
	bm.commands.item_menu.open(te)
	bm.state = BattleManager.State.ITEM_MENU
	bm.commands.item_menu._index = robe_idx
	bm.commands.item_menu._confirm()
	await get_tree().create_timer(0.85).timeout
	check(te.max_hp == before_max_hp + 7, "angelic_robe increases max_hp with MapItemFX (%d -> %d)" % [before_max_hp, te.max_hp])

	level.free()
	quit(1 if failures > 0 else 0)
