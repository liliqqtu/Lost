extends Node2D

## 固定天气、剧情渐变与昼夜循环共用地表和大气材质。只有地图视觉变化。
const LAND := preload("res://scripts/weather/land.gdshader")
const AIR := preload("res://scripts/weather/air.gdshader")
const CLOUDS := preload("res://data/shader/fe8_fog_noise.tres")
const PARTICLES := preload("res://scripts/weather/precipitation.gd")
const MASK := preload("res://scripts/weather/weather_mask.gd")
const SETTINGS := preload("res://scripts/weather/weather_settings.gd")
const STATE := preload("res://scripts/weather/weather_state.gd")
const CYCLE_SECONDS := STATE.CYCLE_SECONDS
const STAGES := STATE.STAGES

var state := STATE.new()

var settings: SETTINGS:
	get:
		return state.settings
	set(value):
		state.settings = value

var settings_path: String:
	get:
		return state.settings_path
	set(value):
		state.settings_path = value

var paused: bool:
	get:
		return state.paused
	set(value):
		state.paused = value

var chapter_mode: int:
	get:
		return state.chapter_mode
	set(value):
		state.chapter_mode = value

var mode: int:
	get:
		return state.mode
	set(value):
		state.mode = value

var phase: float:
	get:
		return state.phase
	set(value):
		state.phase = value

var wetness: float:
	get:
		return state.wetness
	set(value):
		state.wetness = value

var snow_cover: float:
	get:
		return state.snow_cover
	set(value):
		state.snow_cover = value

var cycle_speed: float:
	get:
		return state.cycle_speed
	set(value):
		state.cycle_speed = value

var _clock: float:
	get:
		return state.clock
	set(value):
		state.clock = value

var _map: TileMapLayer
var _actors: Array[Unit]
var _original: Material
var _ground := ShaderMaterial.new()
var _air := ShaderMaterial.new()
var _mask := MASK.new()
var _layers: Array[PARTICLES] = []
var _initialized := false


## 关卡装配时只注册地图，第一次启用天气再初始化纹理和粒子。
func setup(map: TileMapLayer, actors: Array[Unit], initial: int) -> void:
	_map = map
	_original = map.material
	_actors = actors
	state.setup(initial)
	_render()


## 地面只写地形材质，空气层和粒子放在单位与光标之间。
func _initialize() -> void:
	_initialized = true
	var rect := _map.get_used_rect()
	position = Vector2(rect.position * Global.TILE_SIZE)
	var extent := Vector2(rect.size * Global.TILE_SIZE)
	_mask.update(_map, _actors)
	_map.changed.connect(_mask.invalidate)
	_ground.shader = LAND
	_air.shader = AIR
	for fx in [_ground, _air]:
		fx.set_shader_parameter("clouds", CLOUDS)
		fx.set_shader_parameter("relief", _mask.texture)
		fx.set_shader_parameter("extent", extent)
	_ground.set_shader_parameter("terrain", _mask.terrain)
	_ground.set_shader_parameter("shapes", preload("res://scripts/weather/relief.tres"))
	_ground.set_shader_parameter("origin", position)
	var veil := ColorRect.new()
	veil.size = extent
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.material = _air
	add_child(veil)
	_layers.assign([PARTICLES.new(), PARTICLES.new()])
	for layer in _layers:
		add_child(layer)
		layer.setup(extent, _mask.lamps)


## 提供当前只读渲染状态，供战斗天气控制器共享同一时间源与环境积水/积雪进度。
func get_render_state() -> Dictionary:
	return state.get_render_state()


## 剧情天气只改变本章的默认值。固定天气之间按指定秒数交叉淡化。
func change_chapter(next: int, seconds := 4.0) -> void:
	if state.change_chapter(next, seconds):
		_render()


## 菜单试调时保留剧情、天气进度和积水。
func preview(profile: SETTINGS, choice: int) -> void:
	state.preview(profile, choice)
	_render()


## 取消或仅调强度时恢复进入菜单时的天气进度。
func end_preview(saved: bool) -> void:
	state.end_preview(saved)
	_render()


## 战中快照只记录本章的环境状态，偏好独立保存在本机。
func snapshot() -> Dictionary:
	return state.snapshot()


## 旧存档缺少环境数据时沿用关卡初值。
func restore(data: Variant) -> void:
	if state.restore(data):
		_render()


## 试验场与画面设置共用同一套天气入口。
func select(choice: int, settled := false) -> void:
	state.select(choice, settled)
	_render()


## 同步地图材质、大气层和前后景交叉渐变粒子。
func _render() -> void:
	var rs := state.get_render_state()
	visible = rs.active
	if not visible:
		if _map != null:
			_map.material = _original
		return
	if not _initialized:
		_initialize()
	if _map.material != _ground:
		_map.material = _ground
	_mask.update(_map, _actors)
	for fx in [_ground, _air]:
		fx.set_shader_parameter("clock", rs.clock)
		fx.set_shader_parameter("sky", rs.sky)
		fx.set_shader_parameter("front", rs.front)
		fx.set_shader_parameter("sun", rs.sun)
	_ground.set_shader_parameter("surface", Vector2(rs.wetness, rs.snow_cover))
	_particles(0, rs.a, 1.0 - rs.t, rs.levels, rs.clock)
	_particles(1, rs.b, rs.t, rs.levels, rs.clock)


## 交叉渐变只使用两个轻量粒子层。
func _particles(index: int, kind: int, opacity: float, levels: Array, clock_val: float) -> void:
	var layer: PARTICLES = _layers[index]
	layer.visible = kind != 0 and kind != 4 and opacity > 0.001 and int(levels[kind]) > 0
	if layer.visible:
		layer.modulate.a = opacity
		layer.set_weather(kind, float(levels[kind]) * 0.01, clock_val)


## 禁用时不刷新地形纹理。动态模式继续计时，即使其中一段强度设为零。
func _process(delta: float) -> void:
	if state.is_idle_off():
		return
	state.advance(delta)
	_render()
