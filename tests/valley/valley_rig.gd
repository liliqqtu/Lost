extends RefCounted

## 同时控制立体山谷的相机、光照与地貌。由地图驱动时间，不启动第二个天气时钟。
const SCENE := preload("res://tests/valley/valley_stage.tscn")
const STAGE := preload("res://tests/valley/valley_stage.gd")
const SKY := preload("res://tests/valley/crossing_sky.gdshader")
const HABITAT := preload("res://tests/valley/habitat.gd")
var view: STAGE
var site: Dictionary
var angle := 0.0
var weather_source: Node
var wipe: ShaderMaterial


## 山谷作为战斗视口中最底层画面，保留原角色材质和 HUD。
func attach(target: SubViewport, source: Node, transition: ShaderMaterial) -> void:
	weather_source = source
	wipe = transition
	view = SCENE.instantiate()
	target.add_child(view)
	view.set_process(false)
	view.sky.shader = SKY
	view.sky.set_shader_parameter("clouds", preload("res://data/shader/fe8_fog_noise.tres"))
	view.surface.set_shader_parameter("local_scene", true)
	render(false)


## 按需绘制，等待地图输入时不重复绘制离屏 3D。
func render(enabled: bool) -> void:
	view.world.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED


## 以交锋方向为轴，把两侧实地图块转成近景、远山和河岸的生成参数。
func compose(map: TileMapLayer, enemy_cell: Vector2i, hero_cell: Vector2i) -> void:
	site = HABITAT.sample(map, enemy_cell, hero_cell)
	view.surface.set_shader_parameter("west", site.left)
	view.surface.set_shader_parameter("east", site.right)
	angle = float(int(site.seed) % 101 - 50) * 0.0013
	view.visible = not site.indoor


## 由俯视轨道落到第一阶段的侧视构图。俯角与相机高度联动，战场原点保持在屏幕中线附近。
func orbit(progress: float, pan: float) -> void:
	var a := smoothstep(0.0, 1.0, progress)
	var elevation := lerpf(1.42, atan2(3.85, 10.7), a)
	var distance := lerpf(14.2, Vector2(3.85,10.7).length(), a)
	var yaw := angle + (1.0 - a) * 0.16
	var pitch := elevation - a * (atan2(3.85, 10.7) - 0.204)
	var radius := distance * cos(elevation)
	view.camera.position = Vector3(sin(yaw)*radius - pan/15.0, distance*sin(elevation), cos(yaw)*radius)
	view.camera.rotation = Vector3(-pitch, yaw, 0)
	view.sky.set_shader_parameter("yaw", -yaw*150.0)
	view.sky.set_shader_parameter("horizon", maxf(-180.0, 80.0 - 150.0*tan(pitch)))


## 将地图天气快照映射到天空、地表和转场，角色与粒子仍用原 BattleWeatherController。
func sync() -> void:
	var rs: Dictionary = weather_source.get_render_state()
	var sky: Vector4 = rs.sky
	var front: Vector2 = rs.front
	var moon := clampf(maxf(sky.y, rs.night), 0.0, 1.0)
	var climate := Vector4(sky.x, moon, sky.z + front.y, sky.w + front.y*0.77)
	var amber := float(rs.evening) * (1.0 - moon)
	for mat: ShaderMaterial in [view.sky, view.surface, wipe]:
		mat.set_shader_parameter("clock", rs.clock)
		mat.set_shader_parameter("climate", climate)
		mat.set_shader_parameter("snow", front.x)
	view.surface.set_shader_parameter("ground_cover", Vector2(rs.wetness, rs.snow_cover))
	view.surface.set_shader_parameter("amber", amber)
	view.sky.set_shader_parameter("amber", amber)
	var lateral := -float(rs.sun_direction.x) * 10.0
	view.sun.look_at_from_position(Vector3(lateral, 14.0*rs.elevation, 4.3), Vector3.ZERO)
	view.sun.light_color = Color.WHITE.lerp(Color("#ffc38d"), amber).lerp(Color("#91c5ff"), moon)
	view.sun.light_energy = lerpf(1.0, 0.44, clampf(climate.z + climate.w*0.6 + front.x*0.53, 0, 1))
