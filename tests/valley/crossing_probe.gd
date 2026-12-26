extends RefCounted

## 图形模式回归和实机录制使用同一套转场，截图不参与实时计时。
const OUT := "res://tests/.runtime_saves/valley"
const TEMPLATES := preload("res://scene/battle/stage_templates.gd")
var stills := false


## 在非录制模式覆盖八种天气和连续换人换地点，确认每次交锋都恢复地图与角色。
func run(scene, args: PackedStringArray) -> void:
	stills = "--cross-stills" in args
	var demo := "--cross-demo" in args
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	print("CROSS sites=",scene._locations)
	if not _valid_sampling(scene):
		push_error("地貌采样的方向或重复性检查失败")
		scene.get_tree().quit(1)
		return
	var seen_templates := {}
	var modes := [1,6,5] if demo else [1,6,2,5,0,3,4,7]
	var fort_site := -1
	for idx in scene._locations.size():
		if TEMPLATES.select_template(Pathfinder.get_terrain_name(scene.tile_map, scene._locations[idx])) == "fort":
			fort_site = idx
			break
	var rounds := modes.size() if demo else modes.size() + 4
	var extra_templates := ["fort", "desert", "temple", "indoor"]
	var extra_modes := [1, 6, 6, 6]
	for i in rounds:
		var is_forced_extra := not demo and i >= modes.size()
		var extra_idx := i - modes.size()
		var mode: int = extra_modes[extra_idx] if is_forced_extra else modes[i]
		scene.weather.select(mode,true)
		if mode == 7:
			scene.weather.phase = 0.475
		if is_forced_extra:
			# 第一章缺少荒漠、神殿与城堡室内图集，在此按测试场强制模板验证全部独立背景。
			scene._template_override = extra_templates[extra_idx]
			scene._change(i%2, 0, 0)
		elif i > 0:
			scene._template_override = ""
			var loc_idx: int = fort_site if (not demo and i == 3 and fort_site >= 0) else (i % scene._locations.size())
			scene._change(i%2,loc_idx,(i%4 if not demo else 0))
		if not demo and not stills:
			scene._quick = i%2 == 1
			if i == 2:
				# 同一帧连续改两次地点，最后一次仍是同一名角色。
				scene._change(0,0,0)
				scene._change(0,i%scene._locations.size(),2)
		var actor: Unit = scene._heroes[scene._pair]
		var cell := actor.cell
		var hp := actor.hp
		var home: Vector2 = scene.camera.position
		var enemy_hp: int = scene._enemy.hp
		var terrain_name: String = Pathfinder.get_terrain_name(scene.tile_map, scene._enemy.cell)
		var expected_template: String = scene._template_override if not scene._template_override.is_empty() else TEMPLATES.select_template(terrain_name, scene.tile_map, scene._enemy.cell)
		var expected_mesh: String = TEMPLATES.get_spec(expected_template).mesh_path
		seen_templates[expected_template] = true
		if demo or stills or i > 0 or "--cross-ready" in args:
			while scene._ready_pair != scene._pair and not scene._failed:
				await scene.get_tree().process_frame
			await scene.get_tree().create_timer(0.68 if demo else 0.06).timeout
		if scene._failed:
			return
		if stills and not is_forced_extra:
			await _save(scene,"map_"+str(mode))
		await scene._attack()
		var clean: bool = not scene._busy and not scene._screen.visible and not scene._stage.visible
		clean = clean and scene.camera.zoom.is_equal_approx(Vector2.ONE) and scene.camera.position == home
		clean = clean and scene._enemy.visible and actor.visible and actor.cell == cell
		clean = clean and actor.hp == hp and scene._enemy.hp == enemy_hp
		clean = clean and scene._stage.weather_controller.get_weather_source() == scene.weather
		clean = clean and scene.rig.active_template == expected_template and scene.rig.active_mesh_path == expected_mesh
		clean = clean and scene.rig.view.landscape.mesh != null and scene.rig.view.landscape.mesh.resource_path == expected_mesh
		clean = clean and scene.rig.view.world.render_target_update_mode == SubViewport.UPDATE_DISABLED
		clean = clean and scene._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED
		clean = clean and scene._fx.doubles.is_empty() and not scene._names[0].visible
		if not clean:
			push_error("地图或战斗状态未还原")
			scene.get_tree().quit(1)
			return
		print("CROSS PASS ",mode," template=",scene.rig.active_template," mesh=",scene.rig.active_mesh_path)
	scene._template_override = ""
	var required := ["valley", "forest"] if demo else ["valley", "forest", "fort", "desert", "temple", "indoor"]
	for req in required:
		if not seen_templates.has(req):
			push_error("未覆盖模板切换 %s: %s" % [req, str(seen_templates.keys())])
			scene.get_tree().quit(1)
			return
	await scene.get_tree().create_timer(0.45).timeout
	print("CROSS CHECK PASSED")
	scene.get_tree().quit()


## 相同地图格必须稳定生成，调转交锋方向后左右采样值应互换。
func _valid_sampling(scene) -> bool:
	var habitat := preload("res://scene/battle/valley/habitat.gd")
	var profiles := []
	for cell: Vector2i in scene._locations:
		var other := cell + Vector2i.RIGHT
		var pair := habitat.sample(scene.tile_map,cell,other)
		var reverse := habitat.sample(scene.tile_map,other,cell)
		if pair != habitat.sample(scene.tile_map,cell,other) or pair.left != reverse.right or pair.right != reverse.left:
			return false
		if pair.left not in profiles:
			profiles.append(pair.left)
	return profiles.size() > 1


## 记录显示 HUD 后的战场。
func capture(scene) -> void:
	var rs: Dictionary = scene.weather.get_render_state()
	var surface: ShaderMaterial = scene.rig.view.surface
	if scene._stage.battle_screen.modulate.a < 0.99 or surface.get_shader_parameter("ground_cover") != Vector2(rs.wetness,rs.snow_cover):
		push_error("HUD 或地表同步失败")
		scene.get_tree().quit(1)
	if scene.rig.active_template == "indoor" and scene.weather.mode == 6:
		var outdoor_val: float = scene._stage.weather_controller._bg_env.outdoor
		if outdoor_val > 0.01:
			push_error("纯室内雨雾场景未能抑制室外降水权重: outdoor=%s" % outdoor_val)
			scene.get_tree().quit(1)
	if stills:
		var tag: String = scene.rig.active_template if not scene._template_override.is_empty() else str(scene.weather.mode)
		await _save(scene,"battle_"+tag)


## 输出完整窗口到本地忽略目录。
func _save(scene, label: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = scene.get_viewport().get_texture().get_image()
	if image.save_png(OUT.path_join(label+".png")) != OK:
		push_error("保存转场截图失败")
