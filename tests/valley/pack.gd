extends SceneTree

## 将 Blender 的分层三角网格打包为单个运行时资源。仅在重新生成地形时执行。
func _initialize() -> void:
	var buffer := FileAccess.get_file_as_bytes("res://tests/.runtime_saves/valley/terrain.bin")
	if buffer.is_empty() or buffer.size() % 120 != 0:
		push_error("请先运行 Blender 山谷生成器")
		quit(1)
		return
	var count := buffer.size() / 40
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buffer.slice(0, count * 12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = buffer.slice(count * 12, count * 24).to_vector3_array()
	arrays[Mesh.ARRAY_COLOR] = buffer.slice(count * 24).to_color_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	print("VALLEY MESH ", mesh.get_aabb(), " vertices=", count)
	quit(ResourceSaver.save(mesh, "res://tests/valley/terrain.res", ResourceSaver.FLAG_COMPRESS))
