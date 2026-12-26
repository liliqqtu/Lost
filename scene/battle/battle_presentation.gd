extends Node2D

## 正式关卡的地图与战斗交接。只负责布景和镜头，不创建战斗序列或改动结算。
const RIG := preload("res://scene/battle/valley/valley_rig.gd")
const MERGE := preload("res://scene/battle/valley/descent.gdshader")
const LABELS := preload("res://scene/battle/duel_labels.gd")
const ENV := preload("res://scripts/weather/weather_environment.gd")
const TEMPLATES := preload("res://scene/battle/stage_templates.gd")
const SIZE := Vector2(240,160)

var active := false
var rig := RIG.new()
var _stage: Node2D
var _map: TileMapLayer
var _camera: Camera2D
var _cursor: Node2D
var _layer := SubViewport.new()
var _screen := TextureRect.new()
var _wipe := ShaderMaterial.new()
var _labels := LABELS.new()
var _home: Vector2
var _center: Vector2
var _zoom: Vector2
var _tracking := false
var _cursor_visible := false
var _origins: Array[Vector2] = []
var _actors: Array[AnimatedSprite2D] = []
var _units: Array[Unit] = []
var _copies: Array[Sprite2D] = []
var _feet: Array[Vector2] = []
var _live: Array[bool] = []
var _hud: Vector2
var _settled := false
var _reversed := false
var _warm_revision := 0


## 战斗节点仍在原 CanvasLayer 层级，单独预热其下方的布景，避免干扰经验条、对白和特技。
func setup(stage: Node2D, manager: BattleManager) -> void:
	_stage = stage
	_map = manager.tile_map
	_cursor = manager.cursor
	_camera = manager.camera
	process_priority = manager.weather_source.process_priority + 1
	_layer.size = Vector2i(SIZE)
	_layer.disable_3d = true
	_layer.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_layer)
	_screen.size = SIZE
	_screen.texture = _layer.get_texture()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_wipe.shader = MERGE
	_screen.material = _wipe
	add_child(_screen)
	rig.attach(_layer,manager.weather_source,_wipe)
	for i in 2:
		var copy := Sprite2D.new()
		copy.hide()
		add_child(copy)
		_copies.append(copy)
	add_child(_labels)
	_actors.assign([_stage.enemy_anim,_stage.player_anim])
	_render(false)


## 根据目标地形名与地图格坐标解析应选用的立体舞台模板 ID。
func resolve_template(terrain := "", target_cell: Vector2i = TEMPLATES.INVALID_CELL) -> String:
	var cell := _resolve_target_cell(terrain, target_cell)
	var effective := terrain
	if effective.is_empty() and _map != null and cell != TEMPLATES.INVALID_CELL:
		effective = Pathfinder.get_terrain_name(_map, cell)
	return TEMPLATES.select_template(effective, _map, cell)


## 推断目标所在地图格；显式传入坐标时优先采用，否则对照场上双方格名或退回左侧目标格。
func _resolve_target_cell(terrain: String, target_cell: Vector2i) -> Vector2i:
	if target_cell != TEMPLATES.INVALID_CELL:
		return target_cell
	if _map != null:
		if is_instance_valid(_stage.enemy_unit) and Pathfinder.get_terrain_name(_map, _stage.enemy_unit.cell) == terrain:
			return _stage.enemy_unit.cell
		if is_instance_valid(_stage.player_unit) and Pathfinder.get_terrain_name(_map, _stage.player_unit.cell) == terrain:
			return _stage.player_unit.cell
	if is_instance_valid(_stage.enemy_unit):
		return _stage.enemy_unit.cell
	return TEMPLATES.INVALID_CELL


## 缺失地图精灵、非本地图演出或缺少相机时保留原二维舞台；含纯室内在内均可进入三维舞台并复用俯视降落。
func can_enter(_terrain := "", _target_cell: Vector2i = TEMPLATES.INVALID_CELL) -> bool:
	if active or not is_instance_valid(_camera) or not _camera.is_current():
		return false
	if not is_instance_valid(rig.weather_source):
		return false
	for actor in [_stage.enemy_unit, _stage.player_unit]:
		if not is_instance_valid(actor) or not actor.is_inside_tree() or not actor.is_visible_in_tree():
			return false
		if actor.get_viewport() != _map.get_viewport() or not actor.has_node("MapSprite2D"):
			return false
		if _map.get_cell_source_id(actor.cell) == -1:
			return false
	return _stage.enemy_anim.visible and _stage.player_anim.visible


## 隐藏时停掉两层离屏绘制。始终使用同一份场景与材质。
func _render(enabled: bool) -> void:
	visible = enabled
	set_process(enabled)
	rig.render(enabled)
	_layer.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED


## 首次预览攻击目标时按目标地形、图集语境与围合度预读并预绘制对应布景与姓名条；切换目标后忽略过期异步加载结果。
func warm(left: Unit, right: Unit, terrain := "") -> void:
	if active or not is_inside_tree():
		return
	_warm_revision += 1
	var rev := _warm_revision
	var target_cell := left.cell if is_instance_valid(left) else TEMPLATES.INVALID_CELL
	var target_terrain := terrain
	if target_terrain.is_empty() and is_instance_valid(left) and _map != null:
		target_terrain = Pathfinder.get_terrain_name(_map, left.cell)
	var template_id := TEMPLATES.select_template(target_terrain, _map, target_cell)
	await rig.await_template(template_id, get_tree(), func() -> bool:
		return not active and rev == _warm_revision and is_inside_tree()
	)
	if active or rev != _warm_revision or not is_inside_tree():
		return
	if not is_instance_valid(left) or not is_instance_valid(right) or _map == null:
		return
	_labels.bind_units(left, right)
	_labels.reveal(0.01)
	_wipe.set_shader_parameter("reveal", 0.0)
	rig.compose(_map, left.cell, right.cell, target_terrain, "", target_cell)
	rig.view.show()
	rig.sync()
	rig.orbit(1.0, 0.0)
	_render(true)
	await get_tree().process_frame
	await get_tree().process_frame
	if not active and rev == _warm_revision and is_inside_tree():
		_labels.reveal(0.0)
		_render(false)


## 以正式战斗的左右站位和目标地形交接；临时隐藏地图角色仅限运镜，打击前还原可见性。
func enter(terrain := "", target_cell: Vector2i = TEMPLATES.INVALID_CELL) -> void:
	_warm_revision += 1
	active = true
	_units.assign([_stage.enemy_unit,_stage.player_unit])
	_live.assign([true,true])
	_origins.assign([_actors[0].position,_actors[1].position])
	_hud = _stage.battle_screen.position
	_reversed = _units[0].cell.x > _units[1].cell.x
	_home = _camera.global_position
	_center = (_units[0].global_position + _units[1].global_position)*0.5 + Vector2(8,8)
	_zoom = _camera.zoom
	_tracking = _camera.is_processing()
	_camera.set_process(false)
	_cursor_visible = _cursor.visible
	_cursor.hide()
	_stage.hide()
	_stage.back_ground.hide()
	_stage.enemy_terrain.hide()
	_stage.player_terrain.hide()
	_labels.bind_units(_units[0],_units[1])
	var resolve_cell := _resolve_target_cell(terrain, target_cell)
	rig.compose(_map, _units[0].cell, _units[1].cell, terrain, "", resolve_cell)
	rig.view.show()
	rig.sync()
	rig.orbit(0.0,0.0)
	_screen.material = _wipe
	_wipe.set_shader_parameter("reveal",0.0)
	_render(true)
	_lift()
	_focus(0.0)
	var zoom := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	zoom.tween_method(_focus,0.0,1.0,0.22)
	await zoom.finished
	_wipe.set_shader_parameter("pivot",(_feet[0]+_feet[1])*0.5/SIZE)
	var down := create_tween()
	down.tween_method(_pose,0.0,1.0,0.54)
	await down.finished
	_screen.material = null
	_settled = true
	_release()
	_stage.weather_controller.sync_now()
	await get_tree().create_timer(0.12).timeout


## 经验、击破和对白结束后才收镜。已退场的单位可能早已释放，不能再次读取或显示。
func leave() -> void:
	_settled = false
	_screen.material = _wipe
	for i in 2:
		var unit = _units[i]
		_live[i] = is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.hp > 0 and unit.is_visible_in_tree()
	if _live[0] and _live[1]:
		_labels.bind_units(_units[0],_units[1])
	_lift()
	var up := create_tween()
	up.tween_method(_pose,1.0,0.0,0.36)
	await up.finished
	_screen.hide()
	var zoom := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	zoom.tween_method(_focus,1.0,0.0,0.19)
	await zoom.finished
	_release()
	_camera.set_process(_tracking)
	_cursor.visible = _cursor_visible
	_stage.battle_screen.position = _hud
	_stage.battle_screen.modulate.a = 1.0
	for item in [_stage.back_ground,_stage.enemy_terrain,_stage.player_terrain]:
		item.show()
	for i in 2:
		_actors[i].position = _origins[i]
		_actors[i].scale = Vector2.ONE
	_units.clear()
	_screen.show()
	_render(false)
	active = false


## 拷贝当前帧和调色材质，保留原单位在场景树内。
func _lift() -> void:
	for i in 2:
		if not _live[i]:
			continue
		var unit := _units[i]
		var src: AnimatedSprite2D = unit.get_node("MapSprite2D")
		var copy := _copies[i]
		copy.texture = src.sprite_frames.get_frame_texture(src.animation,src.frame)
		copy.material = src.material
		copy.centered = src.centered
		copy.offset = src.offset + src.position - Vector2(8,15)
		copy.flip_h = src.flip_h
		unit.hide()


## 归还仍在场的地图单位；断开对本次角色资源的额外引用。
func _release() -> void:
	for i in 2:
		_copies[i].hide()
		_copies[i].texture = null
		_copies[i].material = null
		if _live[i] and is_instance_valid(_units[i]):
			_units[i].show()


## 通过实时地图投影获取受地图边界限制后的脚底位置。
func _focus(t: float) -> void:
	_camera.global_position = _home.lerp(_center,t)
	_camera.zoom = _zoom * lerpf(1.0,1.74,t)
	_camera.force_update_scroll()
	_feet.resize(2)
	for i in 2:
		if _live[i]:
			_feet[i] = _units[i].get_global_transform_with_canvas()*Vector2(8,15)
			_copies[i].position = _feet[i].round()
			_copies[i].scale = _camera.zoom
			_copies[i].show()
	_labels.reveal(t if _live[0] and _live[1] else 0.0)


## 真实 3D 轨道和 2D 脚底锚点共用同一进度。逆向攻击绕开交叉点。
func _pose(t: float) -> void:
	var travel := clampf((t-0.08)/0.88,0.0,1.0)
	rig.orbit(travel,_stage.battle_camera.position.x)
	_wipe.set_shader_parameter("reveal",smoothstep(0.0,0.64,t))
	_stage.visible = t >= 0.54
	for i in 2:
		var actor := _actors[i]
		if not _live[i]:
			actor.hide()
			continue
		var anchor: Marker2D = [_stage.enemy_hit_anchor,_stage.player_hit_anchor][i]
		var end := anchor.global_position + Vector2(0,17)
		var side := -1.0 if i == 0 else 1.0
		var depth := side*2.0*sin(PI*travel) if _reversed else 0.0
		var projected := rig.view.camera.unproject_position(Vector3(side*2.24,0,depth))
		var point := _feet[i].lerp(projected,smoothstep(0.0,0.71,t)).lerp(end,smoothstep(0.54,0.98,t))
		_copies[i].position = point.round()
		_copies[i].scale = Vector2.ONE*lerpf(_camera.zoom.x,1.92,travel)
		_copies[i].visible = not _stage.visible
		var factor := lerpf(0.78,1.0,smoothstep(0.45,0.92,t))
		actor.scale = Vector2.ONE*factor
		var origin: Vector2 = _stage.battlefield.to_local(end)
		actor.position = (_stage.battlefield.to_local(point)+(_origins[i]-origin)*factor).round()
	var ui := smoothstep(0.64,1.0,t)
	_labels.reveal(1.0-smoothstep(0.57,0.78,t) if _live[0] and _live[1] else 0.0)
	_stage.battle_screen.position = _hud + Vector2(0,roundf(7.0*(1.0-ui)))
	_stage.battle_screen.modulate.a = ui


## 地图推进天气后同步立体场景，投射物横移沿用原战斗镜头。
func _process(_delta: float) -> void:
	rig.sync()
	if _settled:
		rig.orbit(1.0,_stage.battle_camera.position.x)
