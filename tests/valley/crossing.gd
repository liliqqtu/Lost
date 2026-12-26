extends "res://tests/transition/battle_entry.gd"

## 从第一章实景下沉到山谷，复用转场试验场的单位、异步装载和战斗首帧准备。
const RIG := preload("res://scene/battle/valley/valley_rig.gd")
const MERGE := preload("res://scene/battle/valley/descent.gdshader")
const PROBE := preload("res://tests/valley/crossing_probe.gd")
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const WEATHER_NAMES := ["原图","日光","月夜","雨天","山雾","落雪","雨雾","动态"]
const TEMPLATE_CHOICES := ["", "valley", "forest", "fort", "desert", "temple", "indoor"]
var rig := RIG.new()
var _locations: Array[Vector2i] = [Vector2i(7,3)]
var _site_index := 0
var _axis := 0
var _template_override := ""
var _controls := true
var _quick := false
var _hud_origin: Vector2
var _presenting := false
var _probe: PROBE
var _in_combat := false
var _revision := 0
var _pose_revision := -1
var _intro_pending := false
var _first_draw := true
var _names: Array[Label] = []
var _segment := ""
var _slowest := ""


## 桥接到现有第一章试验入口，测试数据始终只存在于运行期。
func _start_level_flow() -> void:
	super()
	if _direct:
		return
	# 等地图子节点推进完天气，再同步山谷。动态降雨时地表也必须是同一帧。
	process_priority = weather.process_priority + 1
	var args := OS.get_cmdline_user_args()
	_auto = "--cross-check" in args or "--cross-demo" in args or "--cross-stills" in args
	_collect_sites()
	_update_hint()
	if _auto:
		_probe = PROBE.new()
		_probe.run.call_deferred(self, args)


## 从第一章实际图块中选择可比较的外景，保持双方不与其他预摆单位重合。
func _collect_sites() -> void:
	var used := tile_map.get_used_rect()
	for names in [["森林","树林"],["要塞","城墙"],["桥梁","河流","海","湖"],["山地","高山","峰"],["村庄","民居"]]:
		var best := -1
		var found := Vector2i.ZERO
		for cell in tile_map.get_used_cells():
			if Pathfinder.get_terrain_name(tile_map,cell) not in names or not used.grow(-2).has_point(cell):
				continue
			var score := 0
			for dx in range(-2,3):
				for dy in range(-2,3):
					if Pathfinder.get_terrain_name(tile_map,cell+Vector2i(dx,dy)) in names:
						score += 1
			if score > best and _free_cell(cell) and _free_cell(cell+Vector2i.RIGHT) and _free_cell(cell+Vector2i(2,0)):
				best = score
				found = cell
		if best >= 0 and found not in _locations:
			_locations.append(found)


## 忽略本次摆拍的两人，保留其他首发单位原位置。
func _free_cell(cell: Vector2i) -> bool:
	if tile_map.get_cell_source_id(cell) < 0:
		return false
	for child in units_node.find_children("*", "", true, false):
		if child is Unit and child != _enemy and child not in _heroes and child.cell == cell:
			return false
	return cell not in _starts


## 单独挂载三维视口，不改正式战斗节点的绘制顺序。
func _build_stage() -> void:
	super()
	_wipe.shader = MERGE
	rig.attach(_viewport, weather, _wipe)
	for i in 2:
		var tag := Label.new()
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("#70260bea") if i == 0 else Color("#234368ea")
		bg.border_width_bottom = 1
		bg.border_color = Color("#f4d99b")
		bg.set_content_margin_all(3)
		tag.add_theme_stylebox_override("normal",bg)
		tag.add_theme_font_size_override("font_size",8)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.hide()
		$CanvasLayer.add_child(tag)
		_names.append(tag)


## 换人、换地形或换方向时重新解析附近地貌，避免沿用上一次平台和天气环境。
func _select_pair(index: int) -> void:
	super(index)
	var cell := _locations[_site_index]
	var target: Vector2i = cell + DIRECTIONS[_axis] * (index+1)
	if not _free_cell(target):
		_axis = 0
		target = cell + Vector2i(index+1,0)
	_place(_enemy,cell)
	_place(_heroes[index],target)
	rig.compose(tile_map,cell,target,"",_template_override)
	camera.position = (_enemy.position+_heroes[index].position)*0.5 + Vector2(8,8)
	for i in 2:
		var actor: Unit = [_enemy,_heroes[index]][i]
		_names[i].text = "%s  %d/%d" % [actor.unit_name,actor.hp,actor.max_hp]
		_names[i].reset_size()
	camera.force_update_scroll()
	_update_hint()


## 保持地图上只显示选中的组合和快捷键，不在战斗画面叠加调试面板。
func _update_hint() -> void:
	var mode_tag := rig.active_template if _template_override.is_empty() else ("%s(强制)" % _template_override)
	_hint.text = "%s · %s[%s] · %s · %s   Z 攻击  Tab 换人\nT 地点  M 模板  Q 方位  0–7 天气  空格 速度  H 隐藏" % [
		READY[_pair],Pathfinder.get_terrain_name(tile_map,_enemy.cell),mode_tag,WEATHER_NAMES[weather.mode],"快" if _quick else "标准"]
	_hint.visible = _controls and not _auto and not _busy


## 地点和方向也参与预热失效判定。切换期间只保留最后一次请求。
func _prepare_pair() -> void:
	if not _loaded or _cast >= 0 or _ready_pair == _pair:
		return
	while _ready_pair != _pair:
		var version := _revision
		_cast = _pair
		_ready_pair = -1
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_pose_revision = -1
		_open(_stage,_cast)
		# play 在等待开场停留之前已同步摆好角色。预热一帧后即可向下运镜。
		await get_tree().process_frame
		await get_tree().process_frame
		if _first_draw:
			_screen.hide()
			if not _busy:
				_show_names(0.0)
			_first_draw = false
		_pose_revision = version
		while _intro_pending:
			await get_tree().process_frame
		if not _presenting:
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			rig.render(false)
		if version == _revision:
			_ready_pair = _cast
		_cast = -1


## 保留原有战斗预热。包含室外地板、半露天神殿与纯室内在内的全套模板均进入三维舞台。
func _open(battle, index: int) -> void:
	_intro_pending = true
	for item in [battle.back_ground,battle.player_terrain,battle.enemy_terrain]:
		item.visible = false
	rig.render(true)
	rig.sync()
	rig.orbit(1.0,0.0)
	if _first_draw:
		# 进度零时只透传地图，预热合成材质的首次绘制。
		_wipe.set_shader_parameter("reveal",0.0)
		_screen.show()
		if not _busy:
			_show_names(0.01)
	await super(battle,index)
	if battle.weather_controller != null:
		var enemy_terrain := Pathfinder.get_terrain_name(tile_map, _enemy.cell)
		var hero_terrain := Pathfinder.get_terrain_name(tile_map, _heroes[index].cell)
		battle.weather_controller.on_battle_open(enemy_terrain, hero_terrain, enemy_terrain, rig.active_template)
	_intro_pending = false


## 切换测试地点后，原地点未结束的预热结果作废。
func _change(index: int, location: int, direction: int) -> void:
	_revision += 1
	_site_index = location
	_axis = direction
	_select_pair(index)
	_ready_pair = -1
	_prepare_pair()


## 演出期间锁定输入，避免用户打断异步换人导致同一舞台同时开场两次。
func _unhandled_input(event: InputEvent) -> void:
	if _auto or _busy or _failed or _direct or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_Z, KEY_ENTER:
			_attack()
			return
		KEY_TAB:
			_change(1-_pair,_site_index,_axis)
		KEY_T:
			_change(_pair,(_site_index+1)%_locations.size(),0)
		KEY_M:
			var next_idx := (TEMPLATE_CHOICES.find(_template_override) + 1) % TEMPLATE_CHOICES.size()
			_template_override = TEMPLATE_CHOICES[next_idx]
			_change(_pair,_site_index,_axis)
		KEY_Q:
			for offset in range(1,5):
				var direction := (_axis+offset)%4
				if _free_cell(_enemy.cell + DIRECTIONS[direction]*(_pair+1)):
					_change(_pair,_site_index,direction)
					break
		KEY_SPACE:
			_quick = not _quick
		KEY_H:
			_controls = not _controls
		_:
			if event.keycode >= KEY_0 and event.keycode <= KEY_7:
				weather.select(event.keycode-KEY_0,true)
	_update_hint()


## 演出全程读取地图天气。正常攻击期间维持侧视构图并跟随远程相机。
func _process(delta: float) -> void:
	var previous := _max_frame
	super(delta)
	if _max_frame > previous:
		_slowest = _segment
	if _presenting:
		rig.sync()
		if _in_combat:
			rig.orbit(1.0,_stage.battle_camera.position.x)


## 沿用战斗左右阵营色提前显示姓名与 HP，在正式 HUD 显现时交接。
func _show_names(amount: float) -> void:
	for i in 2:
		var tag := _names[i]
		tag.visible = amount > 0.0
		tag.modulate.a = amount
		tag.position = Vector2(0 if i == 0 else SIZE.x-tag.size.x,roundf(4-12*(1-amount)))


## 先让真实地图推进，遇到冷加载时在两人仍然可见的位置等候。
func _focus(t: float) -> void:
	camera.zoom = Vector2.ONE * lerpf(1.0,1.74,t)
	camera.force_update_scroll()
	var points: Array[Vector2] = [_fx.map_foot(_enemy),_fx.map_foot(_heroes[_pair])]
	_fx.pose(points,camera.zoom.x,0.0,0.0)
	_show_names(t)


## 镜头下降，地面逐渐倾斜。精灵脚底沿三维投影连续移动，特写帧在同一位置接棒。
func _descend(t: float) -> void:
	var travel := clampf((t-0.08)/0.88,0.0,1.0)
	var reveal := smoothstep(0.0,0.64,t)
	rig.orbit(travel,_stage.battle_camera.position.x)
	_wipe.set_shader_parameter("reveal",reveal)
	var points: Array[Vector2] = []
	for i in 2:
		var actor: AnimatedSprite2D = [_stage.enemy_anim,_stage.player_anim][i]
		var anchor: Marker2D = [_stage.enemy_hit_anchor,_stage.player_hit_anchor][i]
		var end := anchor.global_position + Vector2(0,17)
		# 从反向交战切到固定敌左我右时绕开中点，避免两张精灵完全重叠。
		var side := -1.0 if i == 0 else 1.0
		var depth := side*2.0*sin(PI*travel) if _axis == 2 else 0.0
		var floor_point := Vector3(side*2.24,0,depth)
		var projected := rig.view.camera.unproject_position(floor_point)
		var point := _flights[i].lerp(projected, smoothstep(0.0,0.71,t))
		point = point.lerp(end, smoothstep(0.54,0.98,t))
		points.append(point)
		var factor := lerpf(0.78,1.0,smoothstep(0.45,0.92,t))
		actor.scale = Vector2.ONE * factor
		var local := _stage.battlefield.to_local(end)
		actor.position = (_stage.battlefield.to_local(point) + (_origins[i]-local)*factor).round()
		actor.visible = t >= 0.54
	_fx.pose(points,lerpf(camera.zoom.x,1.92,travel),0,0)
	for copy in _fx.doubles:
		copy.visible = t < 0.54
	var ui := smoothstep(0.64,1.0,t)
	_show_names(1.0-smoothstep(0.57,0.78,t))
	_stage.battle_screen.position = _hud_origin + Vector2(0,roundf(7.0*(1.0-ui)))
	_stage.battle_screen.modulate.a = ui


## 回程使用同一条轨道，直到完全回到地图再关闭原战斗场景。
func _attack() -> void:
	if _busy or _failed:
		return
	_busy = true
	_hint.hide()
	_opened_at = Time.get_ticks_usec()
	_last_frame = _opened_at
	_max_frame = 0
	_segment = "map"
	_fx.lift()
	var length := (0.48 if _quick else 0.90) / speed
	var focus := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	focus.tween_method(_focus,0.0,1.0,length*0.28)
	await focus.finished
	var start := Time.get_ticks_usec()
	_segment = "waiting"
	_fx.waiting = true
	while _pose_revision != _revision and not _failed:
		await get_tree().process_frame
	_fx.waiting = false
	if _failed:
		_show_names(0.0)
		_reset()
		_hint.show()
		return
	var wait_us := Time.get_ticks_usec()-start
	_segment = "sync"
	_presenting = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	rig.render(true)
	rig.sync()
	_stage.weather_controller.sync_now()
	_hud_origin = _stage.battle_screen.position
	_origins.assign([_stage.enemy_anim.position,_stage.player_anim.position])
	_flights.assign(_fx.feet)
	_wipe.set_shader_parameter("pivot", (_flights[0]+_flights[1])*0.5/SIZE)
	_descend(0.0)
	await get_tree().process_frame
	_screen.show()
	_segment = "descent"
	var down := create_tween()
	down.tween_method(_descend,0.0,1.0,length*0.72)
	await down.finished
	_in_combat = true
	_screen.material = null
	print("CROSS site=",rig.site.label," pair=",_pair," weather=",weather.mode," wait_us=",wait_us," max_frame_us=",_max_frame," segment=",_slowest)
	_opened_at = 0
	await get_tree().create_timer(0.18).timeout
	while _ready_pair != _pair:
		await get_tree().process_frame
	if _probe != null:
		await _probe.capture(self)
	await _stage.play_strike(_heroes[_pair],true,false,8)
	await get_tree().create_timer(0.28).timeout
	_in_combat = false
	_screen.material = _wipe
	var back := create_tween()
	back.tween_method(_descend,1.0,0.0,length*0.52)
	await back.finished
	_screen.hide()
	_presenting = false
	rig.render(false)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_restore_cast()
	var pull := create_tween().set_trans(Tween.TRANS_SINE)
	pull.tween_method(_focus,1.0,0.0,length*0.26)
	await _stage.close()
	if pull.is_running():
		await pull.finished
	_ready_pair = -1
	_pose_revision = -1
	_reset()
	if not _auto:
		_prepare_pair()


## 还原场景特写的原始位置及缩放，避免下一次预热继承上一帧的过渡参数。
func _restore_cast() -> void:
	for i in 2:
		var actor: AnimatedSprite2D = [_stage.enemy_anim,_stage.player_anim][i]
		actor.position = _origins[i]
		actor.scale = Vector2.ONE
		actor.show()
	_stage.battle_screen.position = _hud_origin
	_stage.battle_screen.modulate.a = 1.0
