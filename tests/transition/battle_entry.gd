extends "res://scene/level/level_1/level_1.gd"

## 只在试验场继承第一章。模拟锁定目标、确认、一次打击和返回，不调用战役结算。
const BATTLE_PATH := "res://scene/ui/battle_animation.tscn"
## 先在主线程解析演出脚本及其类依赖，后台只需加载场景与动画资源。
const BATTLE := preload("res://scene/ui/battle_animation.gd")
const APERTURE := preload("res://tests/transition/aperture.gdshader")
const FX := preload("res://tests/transition/entry_fx.gd")
const METHODS := ["腾跃", "快切", "直接"]
const READY := ["加尔", "伊萨尔"]
const SIZE := Vector2(240, 160)
const PAIRS := [[Vector2i(7, 3), Vector2i(8, 3)], [Vector2i(7, 3), Vector2i(9, 3)]]
@export_enum("腾跃", "快切", "直接") var method := 0
@export_range(0.5, 1.5, 0.1) var speed := 1.0
var _pair := 0
var _enemy: Unit
var _heroes: Array[Unit]
var _starts: Array[Vector2i]
var _camera_start := Vector2(128, 80)
var _fx := FX.new()
var _screen := TextureRect.new()
var _viewport := SubViewport.new()
var _wipe := ShaderMaterial.new()
var _hint := Label.new()
var _stage: BATTLE
var _busy := false
var _failed := false
var _loaded := false
var _ready_pair := -1
var _cast := -1
var _auto := false
var _direct := false
var _opened_at := 0
var _max_frame := 0
var _last_frame := 0
var _flights: Array[Vector2] = []
var _origins: Array[Vector2] = []
var _load_start := 0


## 尽早与关卡装配重叠，避免等到按下攻击才开始读取特写资源。
func _enter_tree() -> void:
	_direct = "--entry-baseline" in OS.get_cmdline_user_args()
	if not _direct:
		_load_start = Time.get_ticks_usec()
		_failed = ResourceLoader.load_threaded_request(BATTLE_PATH, "PackedScene") != OK


## 地图与特写共享天气时钟。只移动测试实例，原关卡资源不变。
func _start_level_flow() -> void:
	_enemy = $Units/Enemy/Bandit1
	_heroes.assign([$Units/Garr, $Units/Isar])
	for unit in _heroes:
		_starts.append(unit.cell)
		# 以我方配色演示，避免绿军与地表混淆。
		unit.team = 0
		unit.update_team_palette()
	camera.set_process(false)
	camera.position = _camera_start
	camera.force_update_scroll()
	cursor_node.hide()
	cursor_node.set_process(false)
	var args := OS.get_cmdline_user_args()
	_auto = "--entry-demo" in args or "--entry-check" in args
	if _direct:
		method = 2
	if _auto or _direct:
		weather.select(1, true)
	_build_stage()
	_select_pair(0)
	if _direct:
		_baseline.call_deferred()
	else:
		_prepare.call_deferred()
	if _auto:
		_demonstrate.call_deferred()


## 过渡层独立于地图镜头。离屏舞台可对包含自定义 Shader 的整幅战斗画面统一裁切。
func _build_stage() -> void:
	# 逻辑坐标保持 240×160，字体与原生 CanvasLayer 采用相同的渲染倍率。
	var factor := clampi(roundi(get_window().size.x / SIZE.x), 1, 6)
	_viewport.size = Vector2i(SIZE) * factor
	_viewport.size_2d_override = Vector2i(SIZE)
	_viewport.size_2d_override_stretch = true
	_viewport.disable_3d = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	$CanvasLayer.add_child(_fx)
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.size = SIZE
	_screen.texture = _viewport.get_texture()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wipe.shader = APERTURE
	_screen.material = _wipe
	_screen.hide()
	$CanvasLayer.add_child(_screen)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#101c32e3")
	style.set_content_margin_all(3)
	_hint.add_theme_stylebox_override("normal", style)
	_hint.add_theme_font_size_override("font_size", 8)
	_hint.add_theme_color_override("font_color", Color("#fff1cd"))
	_hint.position = Vector2(4, 129)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$CanvasLayer.add_child(_hint)


## 测试双方左右关系与战斗站位一致，切换时归还未出场单位原格。
func _select_pair(index: int) -> void:
	_pair = index
	for i in _heroes.size():
		_place(_heroes[i], PAIRS[index][1] if i == index else _starts[i])
	_place(_enemy, PAIRS[index][0])
	_fx.mark([_enemy, _heroes[index]])
	_fx.show()
	_hint.text = "%s · %s   Z 攻击   Tab 换人   空格 换转场\n0–7 天气     H 隐藏提示" % [READY[index], METHODS[method]]
	_hint.visible = not (_auto or _direct)


## 在测试实例中同步格坐标与像素位置。
func _place(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.position = Vector2(cell * Global.TILE_SIZE)


## 使用真实的我方、敌军和地形，只给战斗画面提供固定演示数值。
func _open(battle, index: int) -> void:
	var actor := _heroes[index]
	var hits := [{"attacker": actor, "hit": 100, "damage": 8, "crit": 0}]
	await battle.play(actor, _enemy, hits, Pathfinder.get_terrain_name(tile_map, actor.cell),
			Pathfinder.get_terrain_name(tile_map, _enemy.cell))


## 首次选定目标即请求异步加载。完成前不调用阻塞式 get；实例化、节点挂载留在主线程。
func _prepare() -> void:
	if _failed:
		_fail()
		return
	while ResourceLoader.load_threaded_get_status(BATTLE_PATH) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	if ResourceLoader.load_threaded_get_status(BATTLE_PATH) != ResourceLoader.THREAD_LOAD_LOADED:
		_fail()
		return
	var packed := ResourceLoader.load_threaded_get(BATTLE_PATH) as PackedScene
	var instantiate_start := Time.get_ticks_usec()
	_stage = packed.instantiate()
	_viewport.add_child(_stage)
	_stage.set_weather_source(weather)
	print("ENTRY load_us=", instantiate_start - _load_start, " instantiate_us=", Time.get_ticks_usec() - instantiate_start)
	_loaded = true
	_prepare_pair()


## 目标改变时合并重复请求。提前绘制首帧和处理正式 play 的开场等待，不触发攻击。
func _prepare_pair() -> void:
	if not _loaded or _cast >= 0 or _ready_pair == _pair:
		return
	while _ready_pair != _pair:
		_cast = _pair
		_ready_pair = -1
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await _open(_stage, _cast)
		await get_tree().process_frame
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_ready_pair = _cast
		_cast = -1


## 失败时终止演出，不能让测试停在缩放后的画面。
func _fail() -> void:
	_failed = true
	push_error("战斗试验场加载失败")
	_hint.text = "特写加载失败，请检查调试器"
	if _auto:
		get_tree().quit(1)


## 只处理试验场快捷键。演出期间屏蔽重复确认与切换。
func _unhandled_input(event: InputEvent) -> void:
	if _auto or _direct or _busy or _failed or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_Z, KEY_ENTER:
			_attack()
		KEY_TAB:
			_select_pair(1 - _pair)
			_prepare_pair()
		KEY_SPACE:
			method = (method + 1) % METHODS.size()
			_select_pair(_pair)
		KEY_H:
			_hint.visible = not _hint.visible
		_:
			if event.keycode >= KEY_0 and event.keycode <= KEY_7:
				weather.select(event.keycode - KEY_0, true)


## 在地图向两人推进时测量实际帧间隔，避免把离线录屏的时间当作性能数据。
func _process(_delta: float) -> void:
	if _opened_at != 0:
		var now := Time.get_ticks_usec()
		_max_frame = maxi(_max_frame, now - _last_frame)
		_last_frame = now


## 镜头与人物位置都从同一个进度求出，即使机器较慢也会在同一帧交接。
func _zoom(t: float) -> void:
	var middle := (_enemy.position + _heroes[_pair].position) * 0.5 + Vector2(8, 6)
	camera.position = _camera_start.lerp(middle, t)
	camera.zoom = Vector2.ONE * lerpf(1.0, 1.80 if method == 0 else 1.32, t)
	camera.force_update_scroll()
	_fx.pose([_fx.map_foot(_enemy), _fx.map_foot(_heroes[_pair])], camera.zoom.x, t, 0.0)


## 取正式舞台的实际落点和精灵原点，保留远程与近战的镜头偏移。
func _start_flight() -> void:
	_flights.assign(_fx.feet)
	_origins.assign([_stage.enemy_anim.position, _stage.player_anim.position])
	_screen.show()
	_flight(0.0)


## 从同一脚底锚点接力：先用地图帧腾跃，弧顶换成战斗待机帧，最后回到真实站位。
func _flight(t: float) -> void:
	var fast := method == 1
	var reveal := smoothstep(0.01, 0.69, t)
	_wipe.set_shader_parameter("reveal", reveal)
	var points: Array[Vector2] = []
	var actors := [_stage.enemy_anim, _stage.player_anim]
	var platforms := [_stage.enemy_terrain, _stage.player_terrain]
	for i in 2:
		var actor: AnimatedSprite2D = actors[i]
		var base: Vector2 = platforms[i].global_position - Vector2(0, 6)
		var point := _flights[i].lerp(base, 1.0 - pow(1.0 - t, 2.0))
		point.y -= (8.0 if fast else 23.0) * 4.0 * t * (1.0 - t)
		points.append(point)
		actor.visible = t >= 0.46
		var size_factor := lerpf(0.81, 1.0, smoothstep(0.4, 0.94, t))
		actor.scale = Vector2.ONE * size_factor
		var anchor: Vector2 = _stage.battlefield.to_local(base)
		actor.position = (_stage.battlefield.to_local(point) + (_origins[i] - anchor) * size_factor).round()
	_stage.battle_screen.modulate.a = smoothstep(0.43, 0.91, t)
	_fx.pose(points, camera.zoom.x, 1.0, t)


## 预热未完成时让镜头先行，等到舞台就绪才开始腾跃，禁止黑屏或空场。
func _attack() -> void:
	_busy = true
	print("ENTRY confirm_frame=", Engine.get_process_frames())
	var show_hint := _hint.visible
	_hint.hide()
	_opened_at = Time.get_ticks_usec()
	_last_frame = _opened_at
	_max_frame = 0
	_wipe.set_shader_parameter("fade", 1.0)
	if method != 2:
		_fx.lift()
		var zoom_tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		zoom_tween.tween_method(_zoom, 0.0, 1.0, (0.26 if method == 0 else 0.13) / speed)
		await zoom_tween.finished
	var delay_start := Time.get_ticks_usec()
	_fx.waiting = true
	while _ready_pair != _pair and not _failed:
		await get_tree().process_frame
	_fx.waiting = false
	if _failed:
		_reset()
		_hint.show()
		return
	var delay := Time.get_ticks_usec() - delay_start
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_stage.weather_controller.sync_now()
	if method == 2:
		_wipe.set_shader_parameter("reveal", 1.0)
		_screen.show()
	else:
		_start_flight()
		var flight_tween := create_tween()
		flight_tween.tween_method(_flight, 0.0, 1.0, (0.38 if method == 0 else 0.20) / speed)
		await flight_tween.finished
	await get_tree().process_frame
	print("ENTRY ", METHODS[method], " pair=", _pair, " wait_us=", delay, " elapsed_us=", Time.get_ticks_usec() - _opened_at, " max_frame_us=", _max_frame)
	_opened_at = 0
	if method != 2:
		_fx.restore()
	camera.zoom = Vector2.ONE
	camera.position = _camera_start
	camera.force_update_scroll()
	await get_tree().create_timer(0.14).timeout
	await _stage.play_strike(_heroes[_pair], true, false, 8)
	await get_tree().create_timer(0.36).timeout
	_ready_pair = -1
	var fade := create_tween()
	fade.tween_method(_fade_out, 1.0, 0.0, 0.23)
	await _stage.close()
	await get_tree().process_frame
	_reset()
	_hint.visible = show_hint
	if not _auto:
		_prepare_pair()


## 天气着色器会自行输出透明度，因此统一对离屏画面做返回淡出。
func _fade_out(alpha: float) -> void:
	_wipe.set_shader_parameter("fade", alpha)


## 每次预览结束或加载失败都还原镜头与输入。
func _reset() -> void:
	_screen.hide()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	camera.zoom = Vector2.ONE
	camera.position = _camera_start
	camera.force_update_scroll()
	_fx.restore()
	_select_pair(_pair)
	_opened_at = 0
	_busy = false


## 仅供单独进程测量现有工厂在确认路径上的同步创建成本。
func _baseline() -> void:
	await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	var original := battle_manager.combat.get_full_scene()
	print("BASELINE factory_us=", Time.get_ticks_usec() - start)
	await _open(original, _pair)
	await original.close()
	get_tree().quit()


## 自动演示包含近战、远程、连续开关、天气绑定与还原检查。
func _demonstrate() -> void:
	var recording := "--entry-demo" in OS.get_cmdline_user_args()
	if "--entry-cold" not in OS.get_cmdline_user_args():
		while _ready_pair != 0:
			await get_tree().process_frame
	for i in (2 if recording else 3):
		method = i
		weather.select([1, 6, 2][i], true)
		_select_pair(i % 2)
		_prepare_pair()
		if recording or i > 0:
			await get_tree().create_timer(0.9).timeout
		await _attack()
		if _busy or _screen.visible or not camera.zoom.is_equal_approx(Vector2.ONE) or not _enemy.visible or not _heroes[_pair].visible or _stage.weather_controller.get_weather_source() != weather:
			push_error("转场未正确还原")
			get_tree().quit(1)
			return
	await get_tree().create_timer(0.55).timeout
	print("ENTRY CHECK PASSED")
	get_tree().quit()
