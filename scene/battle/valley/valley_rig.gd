extends RefCounted

## 统一控制立体战斗舞台的模板切换、相机、光照与地貌。由地图驱动时间，不启动第二个天气时钟。
const SCENE := preload("res://scene/battle/valley/valley_stage.tscn")
const STAGE := preload("res://scene/battle/valley/valley_stage.gd")
const SKY := preload("res://scene/battle/valley/crossing_sky.gdshader")
const HABITAT := preload("res://scene/battle/valley/habitat.gd")
const TEMPLATES := preload("res://scene/battle/stage_templates.gd")
const CLOUDS := preload("res://data/shader/fe8_fog_noise.tres")

var view: STAGE
var site: Dictionary = {}
var angle := 0.0
var weather_source: Node
var wipe: ShaderMaterial
var active_template := TEMPLATES.DEFAULT_TEMPLATE
var active_mesh_path := ""

var _default_mesh: Mesh
var _default_material: ShaderMaterial
var _meshes: Dictionary = {}
var _materials: Dictionary = {}


## 挂接共用立体舞台并缓存默认山谷网格与材质，保留原角色材质和 HUD。
func attach(target: SubViewport, source: Node, transition: ShaderMaterial) -> void:
	weather_source = source
	wipe = transition
	view = SCENE.instantiate()
	target.add_child(view)
	view.set_process(false)
	view.sky.shader = SKY
	view.sky.set_shader_parameter("clouds", CLOUDS)
	_default_mesh = view.landscape.mesh
	_default_material = view.surface
	_default_material.set_shader_parameter("local_scene", true)
	_meshes[TEMPLATES.DEFAULT_TEMPLATE] = _default_mesh
	_materials[TEMPLATES.DEFAULT_TEMPLATE] = _default_material
	active_template = TEMPLATES.DEFAULT_TEMPLATE
	active_mesh_path = _default_mesh.resource_path if _default_mesh != null else ""
	render(false)


## 按需绘制，等待地图输入时不重复绘制离屏 3D。
func render(enabled: bool) -> void:
	view.world.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED


## 异步预加载指定模板的网格与地表着色器；校验失败或中断时安全回退山谷。
func await_template(template_id: String, tree: SceneTree, keep_going: Callable) -> String:
	var id := _normalize_template_id(template_id)
	if _is_cached(id):
		return id
	var spec := TEMPLATES.get_spec(id)
	var mesh_path: String = spec.mesh_path
	var shader_path: String = spec.shader_path
	if not ResourceLoader.exists(mesh_path) or not ResourceLoader.exists(shader_path):
		_warn_fallback(id, "缺失资源 (%s / %s)" % [mesh_path, shader_path])
		return TEMPLATES.DEFAULT_TEMPLATE
	_ensure_threaded_request(mesh_path, "ArrayMesh")
	_ensure_threaded_request(shader_path, "Shader")
	while _is_threaded_loading(mesh_path) or _is_threaded_loading(shader_path):
		if not keep_going.call():
			return id
		await tree.process_frame
	if not keep_going.call():
		return id
	return _collect_template(id, spec, true)


## 以交锋方向为轴采样周边地形，按目标地形、图集语境与围合度确定性切换模板并更新地貌参数。
func compose(map: TileMapLayer, enemy_cell: Vector2i, hero_cell: Vector2i,
		target_terrain := "", template_override := "", target_cell: Vector2i = TEMPLATES.INVALID_CELL) -> void:
	site = HABITAT.sample(map, enemy_cell, hero_cell)
	var effective_terrain := target_terrain
	var resolve_cell := target_cell if target_cell != TEMPLATES.INVALID_CELL else enemy_cell
	if effective_terrain.is_empty() and map != null:
		effective_terrain = Pathfinder.get_terrain_name(map, resolve_cell)
	var requested := template_override if not template_override.is_empty() else TEMPLATES.select_template(effective_terrain, map, resolve_cell)
	var resolved := _apply_template(requested)
	var indoor := resolved == "indoor" if not template_override.is_empty() else TEMPLATES.is_indoor(effective_terrain, map, resolve_cell)
	site["indoor"] = indoor
	site["terrain"] = effective_terrain
	site["template"] = resolved
	site["mesh_path"] = active_mesh_path
	view.surface.set_shader_parameter("west", site.left)
	view.surface.set_shader_parameter("east", site.right)
	angle = float(int(site.seed) % 101 - 50) * 0.0013
	view.visible = true


## 由俯视轨道落到第一阶段的侧视构图。俯角与相机高度联动，战场原点保持在屏幕中线附近。
func orbit(progress: float, pan: float) -> void:
	var a := smoothstep(0.0, 1.0, progress)
	var elevation := lerpf(1.42, atan2(3.85, 10.7), a)
	var distance := lerpf(14.2, Vector2(3.85, 10.7).length(), a)
	var yaw := angle + (1.0 - a) * 0.16
	var pitch := elevation - a * (atan2(3.85, 10.7) - 0.204)
	var radius := distance * cos(elevation)
	view.camera.position = Vector3(sin(yaw) * radius - pan / 15.0, distance * sin(elevation), cos(yaw) * radius)
	view.camera.rotation = Vector3(-pitch, yaw, 0)
	view.sky.set_shader_parameter("yaw", -yaw * 150.0)
	view.sky.set_shader_parameter("horizon", maxf(-180.0, 80.0 - 150.0 * tan(pitch)))


## 将地图天气快照映射到天空、地表和转场，角色与粒子仍用原 BattleWeatherController。
func sync() -> void:
	var rs: Dictionary = weather_source.get_render_state()
	var sky: Vector4 = rs.sky
	var front: Vector2 = rs.front
	var moon := clampf(maxf(sky.y, rs.night), 0.0, 1.0)
	var climate := Vector4(sky.x, moon, sky.z + front.y, sky.w + front.y * 0.77)
	var amber := float(rs.evening) * (1.0 - moon)
	for mat: ShaderMaterial in [view.sky, view.surface, wipe]:
		mat.set_shader_parameter("clock", rs.clock)
		mat.set_shader_parameter("climate", climate)
		mat.set_shader_parameter("snow", front.x)
	view.surface.set_shader_parameter("ground_cover", Vector2(rs.wetness, rs.snow_cover))
	view.surface.set_shader_parameter("amber", amber)
	view.sky.set_shader_parameter("amber", amber)
	var lateral := -float(rs.sun_direction.x) * 10.0
	view.sun.look_at_from_position(Vector3(lateral, 14.0 * rs.elevation, 4.3), Vector3.ZERO)
	view.sun.light_color = Color.WHITE.lerp(Color("#ffc38d"), amber).lerp(Color("#91c5ff"), moon)
	view.sun.light_energy = lerpf(1.0, 0.44, clampf(climate.z + climate.w * 0.6 + front.x * 0.53, 0, 1))


## 校验模板 ID；未知 ID 记警告后回退默认山谷。
func _normalize_template_id(template_id: String) -> String:
	if TEMPLATES.TEMPLATES.has(template_id):
		return template_id
	_warn_fallback(template_id, "未登记的模板 ID")
	return TEMPLATES.DEFAULT_TEMPLATE


## 判断指定模板的网格与独享材质是否已就绪。
func _is_cached(template_id: String) -> bool:
	return _meshes.has(template_id) and _materials.has(template_id) and is_instance_valid(_meshes[template_id]) and is_instance_valid(_materials[template_id])


## 仅在尚未发起后台读取时请求线程加载，避免重复排队。
func _ensure_threaded_request(path: String, type_hint: String) -> void:
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(path, type_hint)


## 检查路径是否仍在工作线程中加载。
func _is_threaded_loading(path: String) -> bool:
	return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS


## 切换舞台网格与场景独享材质，并复位目标模板的默认参数。
func _apply_template(template_id: String) -> String:
	var id := _normalize_template_id(template_id)
	if not _is_cached(id):
		var spec := TEMPLATES.get_spec(id)
		id = _collect_template(id, spec, false)
	var mesh: Mesh = _meshes.get(id, _default_mesh)
	var mat: ShaderMaterial = _materials.get(id, _default_material)
	if mesh == null or mat == null:
		_warn_fallback(id, "网格或材质为空")
		id = TEMPLATES.DEFAULT_TEMPLATE
		mesh = _default_mesh
		mat = _default_material
	view.landscape.mesh = mesh
	view.landscape.material_override = mat
	view.surface = mat
	var active_spec := TEMPLATES.get_spec(id)
	mat.set_shader_parameter("local_scene", true)
	var params: Dictionary = active_spec.get("params", {})
	for param_name: String in params:
		mat.set_shader_parameter(param_name, params[param_name])
	active_template = id
	active_mesh_path = mesh.resource_path if mesh != null else ""
	return id


## 获取模板资源并构造独立 ShaderMaterial；失败时安全回退山谷。
func _collect_template(template_id: String, spec: Dictionary, from_threaded: bool) -> String:
	if _is_cached(template_id):
		return template_id
	var mesh_path: String = spec.mesh_path
	var shader_path: String = spec.shader_path
	if not ResourceLoader.exists(mesh_path) or not ResourceLoader.exists(shader_path):
		_warn_fallback(template_id, "资源不存在 (%s / %s)" % [mesh_path, shader_path])
		return TEMPLATES.DEFAULT_TEMPLATE
	var mesh := _fetch_resource(mesh_path, from_threaded) as Mesh
	var shader := _fetch_resource(shader_path, from_threaded) as Shader
	if mesh == null or shader == null:
		_warn_fallback(template_id, "资源解析失败 (%s / %s)" % [mesh_path, shader_path])
		return TEMPLATES.DEFAULT_TEMPLATE
	var mat := ShaderMaterial.new()
	mat.resource_local_to_scene = true
	mat.shader = shader
	mat.set_shader_parameter("clouds", CLOUDS)
	mat.set_shader_parameter("local_scene", true)
	var params: Dictionary = spec.get("params", {})
	for param_name: String in params:
		mat.set_shader_parameter(param_name, params[param_name])
	_meshes[template_id] = mesh
	_materials[template_id] = mat
	return template_id


## 读取已完成或进行中的线程资源；未曾发起线程加载时走同步加载兜底。
func _fetch_resource(path: String, from_threaded: bool) -> Resource:
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return ResourceLoader.load_threaded_get(path)
	if from_threaded and status == ResourceLoader.THREAD_LOAD_FAILED:
		return null
	return ResourceLoader.load(path)


## 记录模板回退原因，避免静默吞掉资源路径错误。
func _warn_fallback(template_id: String, reason: String) -> void:
	push_warning("BattleStage: 模板 '%s' 无法启用 (%s)，已回退山谷" % [template_id, reason])
