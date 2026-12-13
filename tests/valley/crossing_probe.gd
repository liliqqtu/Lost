extends RefCounted

## 图形模式回归和实机录制使用同一套转场，截图不参与实时计时。
const OUT := "res://tests/.runtime_saves/valley"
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
	var modes := [1,6,5] if demo else [1,6,2,5,0,3,4,7]
	for i in modes.size():
		var mode: int = modes[i]
		scene.weather.select(mode,true)
		if mode == 7:
			scene.weather.phase = 0.475
		if i > 0:
			scene._change(i%2,i%scene._locations.size(),(i%4 if not demo else 0))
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
		if demo or stills or i > 0 or "--cross-ready" in args:
			while scene._ready_pair != scene._pair and not scene._failed:
				await scene.get_tree().process_frame
			await scene.get_tree().create_timer(0.68 if demo else 0.06).timeout
		if scene._failed:
			return
		if stills:
			await _save(scene,"map_"+str(mode))
		await scene._attack()
		var clean: bool = not scene._busy and not scene._screen.visible and not scene._stage.visible
		clean = clean and scene.camera.zoom.is_equal_approx(Vector2.ONE) and scene.camera.position == home
		clean = clean and scene._enemy.visible and actor.visible and actor.cell == cell
		clean = clean and actor.hp == hp and scene._enemy.hp == enemy_hp
		clean = clean and scene._stage.weather_controller.get_weather_source() == scene.weather
		clean = clean and scene.rig.view.world.render_target_update_mode == SubViewport.UPDATE_DISABLED
		clean = clean and scene._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED
		clean = clean and scene._fx.doubles.is_empty() and not scene._names[0].visible
		if not clean:
			push_error("地图或战斗状态未还原")
			scene.get_tree().quit(1)
			return
		print("CROSS PASS ",mode)
	await scene.get_tree().create_timer(0.45).timeout
	print("CROSS CHECK PASSED")
	scene.get_tree().quit()


## 相同地图格必须稳定生成，调转交锋方向后左右采样值应互换。
func _valid_sampling(scene) -> bool:
	var habitat := preload("res://tests/valley/habitat.gd")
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
	if stills:
		await _save(scene,"battle_"+str(scene.weather.mode))


## 输出完整窗口到本地忽略目录。
func _save(scene, label: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = scene.get_viewport().get_texture().get_image()
	if image.save_png(OUT.path_join(label+".png")) != OK:
		push_error("保存转场截图失败")
