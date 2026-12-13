"""Blender -b --factory-startup --python tools/scripts/bake_weather_relief.py
用 16×16 顶点网格烘焙山峰、树冠、屋顶的局部法线与高度，Godot 无需加载三维场景。
"""
from pathlib import Path
from math import hypot
import bpy


def elevation(kind, x, y):
    """返回以像素计的高程。边缘收口，避免跨瓦片的突变。"""
    if kind == 1:
        return max(0, 1 - max(abs(x + .14 * y), abs(y + .1)) - .16 * abs(x - y)) * 12
    if kind == 2:
        return max(max(0, 1 - hypot(x - a, y - b) / .54) ** .65 * h
                   for a, b, h in [(-.43, .2, 6), (.4, .3, 5), (0, -.38, 8)])
    if kind == 3:
        return max(0, min(1 - abs(x), 3 * (1 - abs(y)))) * 8
    return 0


def bake(kind):
    """以 Blender 顶点法线为 RG，高程为 B。"""
    vertices = [(x, y, elevation(kind, (x - 7.5) / 7.5, (y - 7.5) / 7.5))
                for y in range(16) for x in range(16)]
    faces = [(i, i+1, i+17, i+16) for i in range(240) if i % 16 != 15]
    mesh = bpy.data.meshes.new("Relief")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    result = [(round(127.5 * (1 + v.normal.x)), round(127.5 * (1 + v.normal.y)),
               round(255 * v.co.z / 12)) for v in mesh.vertices]
    bpy.data.meshes.remove(mesh)
    return result


def main():
    """写入可由 Godot 直接读取的纹理，省去 PNG 导入和压缩引入的误差。"""
    shapes = [bake(kind) for kind in range(4)]
    data = [str(b) for y in range(16) for shape in shapes for x in range(16)
            for b in shape[y * 16 + x]]
    path = Path(__file__).resolve().parents[2] / "scripts/weather/relief.tres"
    path.write_text('[gd_resource type="ImageTexture" format=3]\n\n'
                    '[sub_resource type="Image" id="Image_height"]\n'
                    'data = {\n"data": PackedByteArray(' + ', '.join(data) + '),\n'
                    '"format": "RGB8",\n"height": 16,\n"mipmaps": false,\n"width": 64\n}\n\n'
                    '[resource]\nimage = SubResource("Image_height")\n', encoding="utf-8")
    print("BAKED", path, len(data))


if __name__ == "__main__":
    main()
