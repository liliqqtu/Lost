"""共享的 Blender 战斗背景网格导出器：输出 Godot 坐标布局的紧凑二进制三角网。"""
from pathlib import Path
import struct
import bpy


def export_scene_to_bin(scene, out_bin_path: Path, label: str = "STAGE") -> int:
    """将当前 Blender 场景中所有 MESH 对象导出为 .bin，返回导出三角形数。"""
    out_bin_path.parent.mkdir(parents=True, exist_ok=True)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    points, normals, rgba = bytearray(), bytearray(), bytearray()

    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        eval_obj = obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh(preserve_all_data_layers=False, depsgraph=depsgraph)
        if mesh is None:
            continue
        try:
            normal_matrix = eval_obj.matrix_world.to_3x3().inverted().transposed()
            mesh.calc_loop_triangles()
            for face in mesh.loop_triangles:
                mat = mesh.materials[face.material_index] if face.material_index < len(mesh.materials) else None
                if mat is not None:
                    rgb = [max(0.0, c) ** (1.0 / 2.2) for c in mat.diffuse_color[:3]]
                    kind = int(mat.get("surface_kind", 0))
                else:
                    rgb = [0.5, 0.5, 0.5]
                    kind = 0
                alpha = max(0, min(255, kind)) / 255.0
                for k in reversed(face.vertices):
                    # 近景曲面使用平滑顶点法线，远景剪影保留平面法线。
                    normal = mesh.vertices[k].normal if face.use_smooth else face.normal
                    n = (normal_matrix @ normal).normalized()
                    v = eval_obj.matrix_world @ mesh.vertices[k].co
                    points.extend(struct.pack("<3f", v.x, v.z, -v.y))
                    normals.extend(struct.pack("<3f", n.x, n.z, -n.y))
                    rgba.extend(struct.pack("<4f", rgb[0], rgb[1], rgb[2], alpha))
        finally:
            eval_obj.to_mesh_clear()

    out_bin_path.write_bytes(points + normals + rgba)
    tri_count = len(points) // 36
    print(f"{label} TRIANGLES {tri_count} -> {out_bin_path}")
    return tri_count
