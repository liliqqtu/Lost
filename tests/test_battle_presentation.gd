extends "res://tests/test_case.gd"

## 第一章的正式工厂、结算循环与地图天气。只在测试实例内调整双方站位及命中。
const QUIET := preload("res://tests/test_campaign_save.gd").QuietChapter
const TEMPLATES := preload("res://scene/battle/stage_templates.gd")
const VALLEY_MESH := "res://scene/battle/valley/terrain.res"
const FOREST_MESH := "res://scene/battle/forest/terrain.res"
const FORT_MESH := "res://scene/battle/fort/terrain.res"
const DESERT_MESH := "res://scene/battle/desert/terrain.res"
const TEMPLE_MESH := "res://scene/battle/temple/terrain.res"
const INDOOR_MESH := "res://scene/battle/indoor/terrain.res"
const VALLEY_SHADER := "res://scene/battle/valley/valley.gdshader"
const FOREST_SHADER := "res://scene/battle/forest/forest.gdshader"
const FORT_SHADER := "res://scene/battle/fort/fort.gdshader"
const DESERT_SHADER := "res://scene/battle/desert/desert.gdshader"
const TEMPLE_SHADER := "res://scene/battle/temple/temple.gdshader"
const INDOOR_SHADER := "res://scene/battle/indoor/indoor.gdshader"
var _failed := false
var _phase_seen := false
var _level: Level
var _record := false


## 单独运行时隔离存档位置，保留原来的动画模式。
func _ready() -> void:
	if not get_meta("suite",false):
		SaveManagerClass.storage_directory = "res://tests/.runtime_saves/valley/production"
		SaveManager.activate_game_data({})
	_record = "--production" in OS.get_cmdline_user_args()
	var previous := Global.map_battle_enabled
	Global.map_battle_enabled = false
	_level = preload("res://scene/level/level_1/level_1.tscn").instantiate()
	_level.set_script(QUIET)
	add_child(_level)
	await get_tree().process_frame
	await _exercise()
	if not get_meta("suite",false):
		AudioManager.stop_bgm(0.0,true)
		AudioManager.stop_env(0.0)
		await get_tree().create_timer(0.20).timeout
	_level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Global.map_battle_enabled = previous
	print("BATTLE PRESENTATION ", "FAILED" if _failed else "PASSED")
	quit(1 if _failed else 0)


## 验证失败时保留其余检查日志。
func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed = true
		push_error(label)
	else:
		print("PASS: ",label)


## 测试临时站位，不修改关卡文件。
func _place(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.position = Vector2(cell*Global.TILE_SIZE)


## 复用正式命中、经验、退场逻辑。第二场击杀会在返回前释放敌军节点。
func _exercise() -> void:
	var bm := _level.battle_manager
	var actor: Unit = _level.get_node("Units/Isar")
	var enemy: Unit = _level.get_node("Units/Enemy/Bandit1")
	_place(enemy,Vector2i(7,3))
	_place(actor,Vector2i(9,3))
	bm.cursor.set_cell(actor.cell)
	bm.state = BattleManager.State.CURSOR
	_level.weather.select(6,true)
	actor.team = 0
	actor.update_team_palette()
	actor.current_weapon.hit = 1000
	actor.exp = 0
	enemy.max_hp = 42
	enemy.hp = 42
	enemy.luk = 100
	enemy.update_hp_bar()
	if _record:
		bm.turn_started.emit(0)
		await get_tree().create_timer(1.5).timeout
	var battle := bm.combat.get_full_scene()
	_check(battle != null and battle.presentation != null,"正式关卡已装配战斗转场")
	if _failed:
		return
	var director: Node = battle.presentation
	director.warm(enemy,actor)
	await get_tree().create_timer(0.36).timeout
	_check(not director.visible and not battle.visible,"预热后没有残留画面")
	var before: int = actor.current_weapon.durability
	var camera_before := bm.camera.global_position
	var prior_zoom := bm.camera.zoom
	var watch := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			_phase_seen = true
			_check(bm.state == BattleManager.State.BATTLE_ANIM and battle.visible,"第一击前已进入正式战斗状态")
			_check(not battle.back_ground.visible and not battle.player_terrain.visible,"户外替换地形平台")
			_check(director.rig.weather_source == _level.weather and director.rig.view.surface.get_shader_parameter("ground_cover").x > 0.0,"山谷继承雨雾与积水")
			if _record:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/.runtime_saves/valley/production.png")
	watch.call()
	await bm.combat.execute_attack(actor,enemy)
	_check(_phase_seen and enemy.hp < 42 and actor.current_weapon.durability < before and actor.exp > 0,"命中后扣除生命、耐久并结算经验")
	_check(bm.state == BattleManager.State.CURSOR and actor.visible and enemy.visible and not director.active,"战后状态与地图单位还原")
	_check(bm.camera.zoom == prior_zoom and bm.camera.global_position == camera_before and bm.camera.is_processing(),"恢复相机位置与跟随")
	_check(not director.visible and not battle.visible and director.rig.view.world.render_target_update_mode == SubViewport.UPDATE_DISABLED,"关闭离屏渲染")
	if _record:
		await get_tree().create_timer(0.60).timeout
	_level.weather.select(2,true)
	_place(enemy,Vector2i(11,3))
	enemy.hp = 1
	await bm.combat.execute_attack(actor,enemy)
	_check(not is_instance_valid(enemy) or enemy.is_queued_for_deletion(),"反向交战阵亡者不会重新显示")
	_check(actor.visible and not director.active and not battle.visible,"退场后仍可复用特写")
	if _record:
		await get_tree().create_timer(0.8).timeout
		print("END DEMO FRAME ",Engine.get_process_frames())
	var other: Unit = _level.get_node("Units/Te")
	await battle.play_staff_heal(actor,other,preload("res://data/items/fe8/physic.tres"),1,"平原","平原")
	_check(director.active and battle.visible,"治疗特写继承山谷天气")
	await battle.close()
	await battle.play_dance_refresh(actor,other,"再动","平原","平原")
	_check(director.active and battle.visible,"再动特写继承山谷天气")
	await battle.close()
	# 缺失地图演员可见性时保留原二维回退（纯室内与半露天现在改走立体舞台）。
	actor.hide()
	await battle.play(actor, other, [], "地板", "地板")
	_check(battle.back_ground.visible and not director.active, "不可见单位保留二维战斗")
	await battle.close()
	actor.show()
	await _exercise_forest_and_switching(bm, battle, director, actor, other)
	await _exercise_fort_and_desert(bm, battle, director, actor, other)
	await _exercise_temple_and_indoor(bm, battle, director, actor, other)
	Global.map_battle_enabled = true
	_check(bm.combat.get_full_scene() == null and not director.visible,"切换地图战斗后停用立体布景")


## 验证森林模板确定性选景、异步预热覆写、敌方先手跨模板切换、辅助演出及回退机制。
func _exercise_forest_and_switching(bm: BattleManager, battle: Node2D, director: Node, actor: Unit, other: Unit) -> void:
	_check(TEMPLATES.select_template("森林") == "forest" and TEMPLATES.select_template("树林") == "forest", "森林与树林确定性命中 forest 模板")
	_check(TEMPLATES.select_template("平原") == "valley" and TEMPLATES.select_template("山地") == "valley", "未匹配室外地形保持山谷模板")
	_check(TEMPLATES.is_indoor("地板") and not TEMPLATES.is_indoor("森林"), "室内与森林判定一致")

	var forest_enemy: Unit = _level.get_node("Units/Enemy/Bandit2")
	var forest_cell := Vector2i(6, 8)
	var plains_cell := Vector2i(7, 8)
	_check(Pathfinder.get_terrain_name(_level.tile_map, forest_cell) in ["森林", "树林"], "第一章测试林地格确认为森林")
	_check(Pathfinder.get_terrain_name(_level.tile_map, plains_cell) == "平原", "相邻测试平地格确认为平原")

	_place(forest_enemy, forest_cell)
	_place(actor, plains_cell)
	forest_enemy.max_hp = 90
	forest_enemy.hp = 90
	forest_enemy.luk = 100
	forest_enemy.update_hp_bar()
	actor.max_hp = 99
	actor.hp = 99
	actor.luk = 100
	actor.update_hp_bar()
	_level.weather.select(6, true)

	# 1. 目标切换时取消并丢弃过期异步预热，最终预热命中森林资源。
	director.warm(forest_enemy, actor, "森林")
	director.warm(actor, forest_enemy, "平原")
	await get_tree().create_timer(0.40).timeout
	_check(not director.visible and director.rig.active_template == "valley" and director.rig.active_mesh_path == VALLEY_MESH,
		"目标从森林切回平原时丢弃过期加载，保持山谷预热")

	director.warm(forest_enemy, actor, "森林")
	await get_tree().create_timer(0.45).timeout
	_check(not director.visible and not battle.visible and director.rig.active_template == "forest" and director.rig.active_mesh_path == FOREST_MESH,
		"预热森林后提前加载森林网格且无残留画面")

	# 2. 森林雨雾正式交战：确认加载森林网格与着色器、遗传积水且不改站位与生命周期。
	var forest_seen := [false]
	var watch_forest := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			forest_seen[0] = true
			var mesh_ok: bool = director.rig.view.landscape.mesh != null and director.rig.view.landscape.mesh.resource_path == FOREST_MESH
			var shader_ok: bool = director.rig.view.surface != null and director.rig.view.surface.shader != null and director.rig.view.surface.shader.resource_path == FOREST_SHADER
			var wet_ok: bool = director.rig.view.surface.get_shader_parameter("ground_cover").x > 0.0
			_check(director.rig.active_template == "forest" and mesh_ok and shader_ok and wet_ok, "森林实战加载独立网格与森林雨雾地表")
			if _record:
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/.runtime_saves/forest"))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/.runtime_saves/forest/production_forest.png")
	watch_forest.call()
	await bm.combat.execute_attack(actor, forest_enemy)
	_check(forest_seen[0] and not director.active and not director.visible, "森林战斗正常结束并收起转场")
	_check(director._layer.render_target_update_mode == SubViewport.UPDATE_DISABLED and director.rig.view.world.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"森林退场后两层离屏视口均停绘")

	# 3. 敌方先手跳过 warm：防守方在森林时仍选中森林（即使敌方站位在平原左侧）。
	_place(actor, forest_cell)
	_place(forest_enemy, plains_cell)
	director.rig.compose(_level.tile_map, forest_enemy.cell, actor.cell, "平原")
	_check(director.rig.active_template == "valley", "重置舞台基线为山谷")
	var enemy_attack_seen := [false]
	var watch_enemy_atk := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			enemy_attack_seen[0] = director.rig.active_template == "forest" and director.rig.active_mesh_path == FOREST_MESH
	watch_enemy_atk.call()
	await bm.combat.execute_attack(forest_enemy, actor)
	_check(enemy_attack_seen[0], "无预热敌方先手攻击森林防守方时仍准确切入森林")

	# 4. 连续切回山谷（“森林 -> 山谷”）：敌方站在森林进攻平原上的我方，切回山谷且无材质参数残留。
	_place(forest_enemy, forest_cell)
	_place(actor, plains_cell)
	var back_to_valley_ok := [false]
	var watch_valley_return := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			var shader_ok: bool = director.rig.view.surface.shader != null and director.rig.view.surface.shader.resource_path == VALLEY_SHADER
			var haze_ok: bool = is_equal_approx(float(director.rig.view.surface.get_shader_parameter("haze")), 1.0)
			back_to_valley_ok[0] = director.rig.active_template == "valley" and director.rig.active_mesh_path == VALLEY_MESH and shader_ok and haze_ok
	watch_valley_return.call()
	await bm.combat.execute_attack(forest_enemy, actor)
	_check(back_to_valley_ok[0], "从森林连续切回山谷后恢复山谷网格、着色器与默认参数")

	# 5. 森林雪天治疗与关闭天气再动（无 warm 直接进入）。
	_place(other, forest_cell)
	_level.weather.select(5, true)
	await battle.play_staff_heal(actor, other, preload("res://data/items/fe8/physic.tres"), 1, "平原", "森林")
	_check(director.active and director.rig.active_template == "forest" and director.rig.view.surface.get_shader_parameter("ground_cover").y > 0.0,
		"森林治疗特写直接切入森林并继承落雪积雪")
	await battle.close()

	_level.weather.select(0, true)
	await battle.play_dance_refresh(actor, other, "再动", "平原", "森林")
	_check(director.active and director.rig.active_template == "forest", "关闭天气时森林再动仍保留立体森林舞台")
	await battle.close()

	# 6. 未知/缺失模板安全回退山谷且不破坏后续切换。
	director.rig.compose(_level.tile_map, forest_enemy.cell, actor.cell, "森林", "__missing_test_template__")
	_check(director.rig.active_template == "valley" and director.rig.active_mesh_path == VALLEY_MESH, "缺失或未知模板时安全回退山谷")


## 验证城堡外庭（fort）与荒漠（desert）的选景、预热覆写、实机切景、敌方先手、辅助动作与回退。
func _exercise_fort_and_desert(bm: BattleManager, battle: Node2D, director: Node, actor: Unit, other: Unit) -> void:
	_check(TEMPLATES.select_template("要塞") == "fort" and TEMPLATES.select_template("城墙") == "fort", "要塞与城墙确定性命中 fort 模板")
	_check(TEMPLATES.select_template("沙漠") == "desert" and TEMPLATES.select_template("荒漠") == "desert" and TEMPLATES.select_template("沙地") == "desert",
		"沙漠、荒漠与沙地确定性命中 desert 模板")
	_check(TEMPLATES.is_indoor("城堡") and not TEMPLATES.is_indoor("要塞") and not TEMPLATES.is_indoor("沙漠"), "城堡室内与外庭/荒漠判定一致")

	var fort_cell := Vector2i(-999, -999)
	for cell in _level.tile_map.get_used_cells():
		if Pathfinder.get_terrain_name(_level.tile_map, cell) == "要塞":
			var adj := cell + Vector2i.RIGHT
			if _level.tile_map.get_cell_source_id(adj) != -1 and bm.get_unit_at(cell) == null and bm.get_unit_at(adj) == null:
				fort_cell = cell
				break
	_check(fort_cell.x != -999, "第一章地图存在可用于测试的真实要塞格")
	if fort_cell.x == -999:
		return

	var enemy_unit: Unit = _level.get_node("Units/Enemy/Bandit2")
	var side_cell := fort_cell + Vector2i.RIGHT
	enemy_unit.max_hp = 120
	enemy_unit.hp = 120
	enemy_unit.luk = 100
	enemy_unit.update_hp_bar()
	actor.max_hp = 99
	actor.hp = 99
	actor.luk = 100
	actor.update_hp_bar()

	# 1. 目标切换预热防脏写：fort -> desert 快速改目标后应停留在 desert。
	_place(enemy_unit, fort_cell)
	_place(actor, side_cell)
	director.warm(enemy_unit, actor, "要塞")
	director.warm(enemy_unit, actor, "沙漠")
	await get_tree().create_timer(0.45).timeout
	_check(not director.visible and director.rig.active_template == "desert" and director.rig.active_mesh_path == DESERT_MESH,
		"预热从要塞切到荒漠时丢弃过期加载，保留荒漠网格")

	# 2. 真实要塞格雨雾正式战斗（不靠预热直接由战斗入场切回 fort）。
	_level.weather.select(6, true)
	var fort_seen := [false]
	var watch_fort := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			var mesh_ok: bool = director.rig.view.landscape.mesh != null and director.rig.view.landscape.mesh.resource_path == FORT_MESH
			var shader_ok: bool = director.rig.view.surface != null and director.rig.view.surface.shader != null and director.rig.view.surface.shader.resource_path == FORT_SHADER
			var wet_ok: bool = director.rig.view.surface.get_shader_parameter("ground_cover").x > 0.0
			fort_seen[0] = director.rig.active_template == "fort" and mesh_ok and shader_ok and wet_ok
			if _record:
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/.runtime_saves/fort"))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/.runtime_saves/fort/production_fort.png")
	watch_fort.call()
	await bm.combat.execute_attack(actor, enemy_unit)
	_check(fort_seen[0] and not director.active and not director.visible, "真实要塞战斗加载城堡外庭并正确收场")

	# 3. 荒漠日光正式交战（测试场直接传入荒漠地形，并验证切离 fort 无材质残留）。
	_level.weather.select(1, true)
	var desert_seen := [false]
	var watch_desert := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			var mesh_ok: bool = director.rig.view.landscape.mesh != null and director.rig.view.landscape.mesh.resource_path == DESERT_MESH
			var shader_ok: bool = director.rig.view.surface != null and director.rig.view.surface.shader != null and director.rig.view.surface.shader.resource_path == DESERT_SHADER
			desert_seen[0] = director.rig.active_template == "desert" and mesh_ok and shader_ok
			if _record:
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/.runtime_saves/desert"))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/.runtime_saves/desert/production_desert.png")
	watch_desert.call()
	var seq := BattleCalculator.generate_battle_sequence(actor, enemy_unit, _level.tile_map, bm.units)
	await battle.play(actor, enemy_unit, seq, "平原", "沙漠")
	await battle.close()
	_check(desert_seen[0] and not director.active and not director.visible, "荒漠正式特写加载荒漠网格与着色器")

	# 4. 敌方先手攻击位于真实要塞格上的我方，确认按防守方进入 fort。
	_place(actor, fort_cell)
	_place(enemy_unit, side_cell)
	var enemy_fort_seen := [false]
	var watch_enemy_fort := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			enemy_fort_seen[0] = director.rig.active_template == "fort" and director.rig.active_mesh_path == FORT_MESH
	watch_enemy_fort.call()
	await bm.combat.execute_attack(enemy_unit, actor)
	_check(enemy_fort_seen[0], "敌方先手攻击要塞防守方时准确切入城堡外庭")

	# 5. 辅助演出直接切换 fort / desert 并回到 valley，检查无状态残余与双视口停绘。
	_level.weather.select(2, true)
	await battle.play_staff_heal(actor, other, preload("res://data/items/fe8/physic.tres"), 1, "平原", "城墙")
	_check(director.active and director.rig.active_template == "fort" and director.rig.active_mesh_path == FORT_MESH, "城墙治疗特写切入城堡外庭")
	await battle.close()

	await battle.play_dance_refresh(actor, other, "再动", "平原", "荒漠")
	_check(director.active and director.rig.active_template == "desert" and director.rig.active_mesh_path == DESERT_MESH, "荒漠再动特写切入荒漠")
	await battle.close()

	await battle.play(actor, other, [], "平原", "平原")
	_check(director.active and director.rig.active_template == "valley" and director.rig.active_mesh_path == VALLEY_MESH
		and director.rig.view.surface.shader.resource_path == VALLEY_SHADER
		and is_equal_approx(float(director.rig.view.surface.get_shader_parameter("haze")), 1.0),
		"从外庭与荒漠连续切回山谷后恢复默认山谷材质与参数")
	await battle.close()
	_check(director._layer.render_target_update_mode == SubViewport.UPDATE_DISABLED and director.rig.view.world.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"全部模板切回退场后两层离屏视口均停绘")


## 验证三类室内/建筑语境区分（室外地板 fort / 半露天神殿 temple / 纯室内 indoor）、俯视降落复用及天气隔离。
func _exercise_temple_and_indoor(bm: BattleManager, battle: Node2D, director: Node, actor: Unit, other: Unit) -> void:
	# 1. 多章节真实图集与局部围合度选景校验。
	var floor_cell := Vector2i(-999, -999)
	for cell in _level.tile_map.get_used_cells():
		if Pathfinder.get_terrain_name(_level.tile_map, cell) == "地板":
			var adj := cell + Vector2i.RIGHT
			if _level.tile_map.get_cell_source_id(adj) != -1 and bm.get_unit_at(cell) == null and bm.get_unit_at(adj) == null:
				floor_cell = cell
				break
	_check(floor_cell.x != -999, "第一章地图存在可用于测试的室外地板格")
	if floor_cell.x != -999:
		_check(TEMPLATES.select_template("地板", _level.tile_map, floor_cell) == "fort"
			and not TEMPLATES.is_indoor("地板", _level.tile_map, floor_cell),
			"室外地图（含命名为 Abandoned_temple.tres 的 Mountainous 图集）地板识别为纯室外地板 fort")

	var temple_lv := preload("res://scene/level/level_3/level_3.tscn").instantiate()
	var black_temple_lv := preload("res://scene/level/level_24/level_24.tscn").instantiate()
	var castle_lv := preload("res://scene/level/level_6/level_6.tscn").instantiate()
	var castle_plaza_lv := preload("res://scene/level/level_21/level_21.tscn").instantiate()
	var temple_map := temple_lv.get_node("TileMapLayer") as TileMapLayer
	var black_map := black_temple_lv.get_node("TileMapLayer") as TileMapLayer
	var castle_map := castle_lv.get_node("TileMapLayer") as TileMapLayer
	var plaza_map := castle_plaza_lv.get_node("TileMapLayer") as TileMapLayer
	_check(TEMPLATES.select_template("地板", temple_map, Vector2i(10, 4)) == "temple"
		and not TEMPLATES.is_indoor("地板", temple_map, Vector2i(10, 4)), "第3章破败神殿识别为半露天 temple")
	_check(TEMPLATES.select_template("地板", black_map, Vector2i(15, 6)) == "temple", "第24章暗之神殿识别为半露天 temple")
	_check(TEMPLATES.select_template("地板", castle_map, Vector2i(8, 2)) == "indoor"
		and TEMPLATES.is_indoor("地板", castle_map, Vector2i(8, 2)), "第6章城堡内厅识别为纯室内 indoor")
	_check(TEMPLATES.select_template("地板", plaza_map, Vector2i(10, 10)) == "indoor"
		and TEMPLATES.select_template("地板", plaza_map, Vector2i(10, 18)) == "fort",
		"第21章城堡区分围合内厅 indoor 与南门外露天石坪 fort")
	for tmp_lv in [temple_lv, black_temple_lv, castle_lv, castle_plaza_lv]:
		tmp_lv.free()

	_check(TEMPLATES.select_template("神殿") == "temple" and TEMPLATES.select_template("室内") == "indoor",
		"无地图上下文时显式神殿与室内各自匹配正确模板")

	var enemy_unit: Unit = _level.get_node("Units/Enemy/Bandit2")
	enemy_unit.max_hp = 120
	enemy_unit.hp = 120
	enemy_unit.luk = 100
	enemy_unit.update_hp_bar()

	# 2. temple -> indoor 快速切换预热防脏写。
	director.warm(enemy_unit, actor, "神殿")
	director.warm(enemy_unit, actor, "室内")
	await get_tree().create_timer(0.45).timeout
	_check(not director.visible and director.rig.active_template == "indoor" and director.rig.active_mesh_path == INDOOR_MESH,
		"预热从神殿切到纯室内时丢弃过期加载，保留 indoor 网格")

	# 3. 第一章室外地板雨雾实战：不退回二维、不误判纯室内，保留外庭石坪与积水天气。
	if floor_cell.x != -999:
		_place(enemy_unit, floor_cell)
		_place(actor, floor_cell + Vector2i.RIGHT)
		_level.weather.select(6, true)
		var outdoor_floor_ok := [false]
		var watch_outdoor_floor := func():
			while not director.active:
				await get_tree().process_frame
			while director.active and not director._settled:
				await get_tree().process_frame
			if director.active:
				var wet_ok: bool = director.rig.view.surface.get_shader_parameter("ground_cover").x > 0.0
				var particle_ok: bool = is_equal_approx(float(battle.weather_controller._bg_env.outdoor), 1.0)
				outdoor_floor_ok[0] = director.rig.active_template == "fort" and wet_ok and particle_ok
		watch_outdoor_floor.call()
		await bm.combat.execute_attack(actor, enemy_unit)
		_check(outdoor_floor_ok[0] and not director.active, "第一章室外地板真实战斗走 fort 室外布景并保留雨雾积水")

	# 4. 半露天神殿雨雾特写：加载 temple 网格/着色器并保持半遮蔽室外天气。
	_place(enemy_unit, Vector2i(7, 3))
	_place(actor, Vector2i(8, 3))
	_level.weather.select(6, true)
	var temple_seen := [false]
	var watch_temple := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			var mesh_ok: bool = director.rig.view.landscape.mesh != null and director.rig.view.landscape.mesh.resource_path == TEMPLE_MESH
			var shader_ok: bool = director.rig.view.surface != null and director.rig.view.surface.shader != null and director.rig.view.surface.shader.resource_path == TEMPLE_SHADER
			var env_ok: bool = is_equal_approx(float(battle.weather_controller._bg_env.outdoor), 1.0)
			temple_seen[0] = director.rig.active_template == "temple" and mesh_ok and shader_ok and env_ok
			if _record:
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/.runtime_saves/temple"))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/.runtime_saves/temple/production_temple.png")
	watch_temple.call()
	var seq_t := BattleCalculator.generate_battle_sequence(actor, enemy_unit, _level.tile_map, bm.units)
	await battle.play(actor, enemy_unit, seq_t, "平原", "神殿")
	await battle.close()
	_check(temple_seen[0] and not director.active and not director.visible, "半露天神殿实战加载 temple 网格并保留室外大气")

	# 5. 纯室内大厅雨雾特写：进入 3D 舞台并复用俯视降落，同时彻底抑制室外雨雪粒子（outdoor == 0）。
	var indoor_seen := [false]
	var watch_indoor := func():
		while not director.active:
			await get_tree().process_frame
		while director.active and not director._settled:
			await get_tree().process_frame
		if director.active:
			var mesh_ok: bool = director.rig.view.landscape.mesh != null and director.rig.view.landscape.mesh.resource_path == INDOOR_MESH
			var shader_ok: bool = director.rig.view.surface != null and director.rig.view.surface.shader != null and director.rig.view.surface.shader.resource_path == INDOOR_SHADER
			var dry_ok: bool = is_zero_approx(float(battle.weather_controller._bg_env.outdoor)) and not battle.weather_controller._far_particles.visible and not battle.weather_controller._near_particles.visible
			indoor_seen[0] = director.rig.active_template == "indoor" and mesh_ok and shader_ok and dry_ok and director.rig.view.visible
			if _record:
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/.runtime_saves/indoor"))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/.runtime_saves/indoor/production_indoor.png")
	watch_indoor.call()
	await battle.play(actor, enemy_unit, seq_t, "平原", "室内")
	await battle.close()
	_check(indoor_seen[0] and not director.active and not director.visible, "纯室内战斗切入 indoor 三维舞台、复用俯视降落并抑制室外雨雪")

	# 6. 从神殿/室内连续切回山谷，确认材质与双视口停绘完整恢复。
	await battle.play(actor, other, [], "平原", "平原")
	_check(director.active and director.rig.active_template == "valley" and director.rig.active_mesh_path == VALLEY_MESH
		and director.rig.view.surface.shader.resource_path == VALLEY_SHADER
		and is_equal_approx(float(director.rig.view.surface.get_shader_parameter("haze")), 1.0),
		"从神殿与纯室内切回山谷后恢复默认山谷材质与参数")
	await battle.close()
	_check(director._layer.render_target_update_mode == SubViewport.UPDATE_DISABLED and director.rig.view.world.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"神殿与室内退场后两层离屏视口均停绘")
