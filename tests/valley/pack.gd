extends SceneTree

## 将 Blender 的分层三角网格打包为单个运行时资源。支持按受限模板 ID 分离输出路径。
const ALLOWED_TEMPLATES := ["valley", "forest", "fort", "desert", "temple", "indoor"]


## 解析命令行 --template 参数并执行打包；无参数时默认打包山谷以兼容旧命令。
func _initialize() -> void:
	var template_id := "valley"
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--template" and i + 1 < args.size():
			template_id = args[i + 1]
	quit(pack_template(template_id))


## 将受限模板 ID 对应的中间网格打包压缩为正式运行时 .res 资源。
static func pack_template(template_id: String) -> int:
	if template_id not in ALLOWED_TEMPLATES:
		push_error("不支持的战斗背景模板: %s" % template_id)
		return 1
	var bin_path := "res://tests/.runtime_saves/%s/terrain.bin" % template_id
	var out_path := "res://scene/battle/%s/terrain.res" % template_id
	var buffer := FileAccess.get_file_as_bytes(bin_path)
	if buffer.is_empty() or buffer.size() % 120 != 0:
		push_error("请先运行 Blender %s 生成器: %s" % [template_id, bin_path])
		return 1
	var count := buffer.size() / 40
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buffer.slice(0, count * 12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = buffer.slice(count * 12, count * 24).to_vector3_array()
	arrays[Mesh.ARRAY_COLOR] = buffer.slice(count * 24).to_color_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path.get_base_dir()))
	print(template_id.to_upper(), " MESH ", mesh.get_aabb(), " vertices=", count)
	return ResourceSaver.save(mesh, out_path, ResourceSaver.FLAG_COMPRESS)
