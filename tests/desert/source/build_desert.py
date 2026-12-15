"""在 Blender 后台创建荒漠（desert）背景：缓坡沙丘、风蚀岩、残柱与远景热雾。"""
from math import atan2, cos, exp, pi, sin
from pathlib import Path
from random import Random
import sys
import bpy

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
TOOLS_SCRIPTS = ROOT / "tools" / "scripts"
if str(TOOLS_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(TOOLS_SCRIPTS))

from battle_bg_exporter import export_scene_to_bin

OUT = HERE.parents[1] / ".runtime_saves" / "desert"
OUT.mkdir(parents=True, exist_ok=True)
rng = Random(9521)
u, pick = rng.uniform, rng.choice
export_only = "--export-only" in sys.argv
if not export_only:
    bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.resolution_x, scene.render.resolution_y = 960, 640
scene.render.resolution_percentage = 100

verts, faces, colors, palette = [], [], [], {}
STONE, LEAF, GROUND, WATER, GRASS, FAR, ROOF, FALL = range(8)
CROWN, BOULDER, BARK, NEEDLES = range(8, 12)


def tri(a, b, c, color, kind=STONE):
    """按 Godot Y 向上坐标描述三角面，写入 Blender 时转为 Z 向上。"""
    i = len(verts)
    verts.extend((x, -z, y) for x, y, z in (a, b, c))
    faces.append((i, i + 1, i + 2))
    colors.append((color, kind))


def quad(a, b, c, d, color, kind=STONE):
    """固定剖分方向。"""
    tri(a, b, c, color, kind)
    tri(a, c, d, color, kind)


def flush(name):
    """提交网格对象，弯曲沙丘（GROUND）与近景岩柱同享平滑法线。"""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    lookup = {}
    for color, kind in dict.fromkeys(colors):
        key = (color, kind)
        if key not in palette:
            mat = bpy.data.materials.new(f"{kind}-{color}")
            mat.diffuse_color = [pow(b / 255.0, 2.2) for b in bytes.fromhex(color)] + [1.0]
            mat["surface_kind"] = kind
            palette[key] = mat
        lookup[key] = len(mesh.materials)
        mesh.materials.append(palette[key])
    mesh.polygons.foreach_set("material_index", [lookup[k] for k in colors])
    mesh.polygons.foreach_set("use_smooth", [k >= CROWN or k == GROUND for _, k in colors])
    mesh.update()
    verts.clear()
    faces.clear()
    colors.clear()


def _smoothstep(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def sand_height(x, z):
    """生成非对称迎风坡/背风陡脊的沙丘高度函数：中央交战带平坦（y=0），中远景形成鲜明沙丘棱线。"""
    arena_x = _smoothstep(3.8, 7.0, abs(x))
    arena_z = _smoothstep(1.4, 3.8, abs(z))
    clear_mask = max(arena_x, arena_z)
    # 主沙丘波纹沿斜向展开，使迎风面与背风面形成清晰像素明暗分界。
    phase = x * 0.22 + z * 0.26 + 0.7 * sin(x * 0.11 - z * 0.08)
    saw = 0.65 * sin(phase) + 0.25 * sin(2.0 * phase - 0.6)
    flank = 0.55 * _smoothstep(5.2, 14.5, abs(x)) + 1.05 * _smoothstep(-4.0, -17.5, z)
    # 远端中央留浅鞍部以保持角色头后背景干净低对比。
    center_dip = 1.0 - 0.50 * exp(-(x / 6.5) ** 2) * _smoothstep(-6.0, -16.0, z)
    h = (0.48 + saw * 0.58 + flank) * clear_mask * center_dip
    if z > 1.8:
        h *= 0.45
    return max(-0.08, h)


def yardang(x, y, z, rx, h, rz, color, lean_x=0.0):
    """风蚀平顶砂岩（Mesa/Yardang）：宽基座、水平风蚀阶台与平缓岩顶，避免椭圆土豆感。"""
    profile = [
        (0.0, 1.28), (0.18, 1.08), (0.34, 0.86), (0.50, 1.02),
        (0.68, 0.90), (0.86, 0.78), (0.98, 0.68),
    ]
    sides = 10 if rx > 1.1 else 8
    phase = u(-pi, pi)
    slope = u(-0.10, 0.10)
    bottom = len(verts)
    verts.append((x, -z, y))
    for j, (t, r) in enumerate(profile):
        base = len(verts)
        for i in range(sides):
            a = (i + 0.2 * (j % 2)) * 2.0 * pi / sides
            rad = r * (1.0 + 0.12 * sin(2.0 * a + phase) + 0.07 * cos(3.0 * a - t))
            dx, dz = cos(a) * rad, sin(a) * rad
            lift = slope * dx * min(1.0, 3.0 * t, 3.0 * (1.0 - t))
            verts.append((x + rx * dx + lean_x * t, -z - rz * dz, y + h * (t + lift)))
        for i in range(sides):
            a, b = base + (i - 1) % sides, base + i
            if j == 0:
                faces.append((bottom, a, b))
            else:
                faces.extend([(a - sides, a, b), (a - sides, b, b - sides)])
    top = len(verts)
    verts.append((x + lean_x, -z, y + h * 0.99))
    for i in range(sides):
        faces.append((base + (i - 1) % sides, top, base + i))
    colors.extend([(color, BOULDER)] * (2 * sides * len(profile)))


def broken_pillar(x, y, z, radius, height, tilt_x=0.0, tilt_z=0.0, color="c8a376"):
    """半埋于流沙中的古神殿残柱与柱础石板。"""
    sides = 12
    profile = [(0.0, 1.22), (0.12, 1.16), (0.18, 0.98), (0.82, 0.94), (0.95, 0.88), (1.0, 0.76)]
    bottom = len(verts)
    verts.append((x, -z, y))
    for j, (t, r) in enumerate(profile):
        base = len(verts)
        break_tilt = 0.22 * t if j >= 4 else 0.0
        for i in range(sides):
            a = i * 2.0 * pi / sides
            flute = 1.0 - 0.055 * abs(sin(6.0 * a))
            rad = r * flute
            dy_break = break_tilt * cos(a + 0.6) * height
            verts.append((
                x + radius * rad * cos(a) + tilt_x * t,
                -z - radius * rad * sin(a) - tilt_z * t,
                y + height * t + dy_break,
            ))
        for i in range(sides):
            a, b = base + (i - 1) % sides, base + i
            if j == 0:
                faces.append((bottom, a, b))
            else:
                faces.extend([(a - sides, a, b), (a - sides, b, b - sides)])
    top = len(verts)
    verts.append((x + tilt_x, -z - tilt_z, y + height * 0.94))
    for i in range(sides):
        faces.append((base + (i - 1) % sides, top, base + i))
    colors.extend([(color, ROOF)] * (2 * sides * len(profile)))


def fallen_drum(cx, y, cz, radius, length, yaw_rad, color="c29c70"):
    """斜躺半埋在流沙中的圆柱断节，强化神殿遗迹感。"""
    sides = 10
    dx, dz = cos(yaw_rad), sin(yaw_rad)
    px, pz = -dz, dx
    r0, r1 = [], []
    for i in range(sides):
        a = i * 2.0 * pi / sides
        ca, sa = cos(a) * radius, sin(a) * radius
        r0.append((cx - dx * length * 0.5 + px * ca, y + sa, cz - dz * length * 0.5 + pz * ca))
        r1.append((cx + dx * length * 0.5 + px * ca, y + sa, cz + dz * length * 0.5 + pz * ca))
    for i in range(sides):
        quad(r0[i - 1], r1[i - 1], r1[i], r0[i], color, ROOF)
    for cap in (r0, list(reversed(r1))):
        for i in range(1, sides - 1):
            tri(cap[0], cap[i], cap[i + 1], color, ROOF)


def dry_scrub(x, y, z, scale=1.0):
    """低矮耐旱荒漠灌丛与干草簇。"""
    for j in range(4):
        ang = j * 1.65 + u(-0.3, 0.3)
        dist = scale * 0.25 * (j % 2 + 0.4)
        s = scale * u(0.24, 0.38)
        cx, cz = x + cos(ang) * dist, z + sin(ang) * dist
        # 用平滑扁球灌木代表干棘丛
        profile = [(0.08, 0.65), (0.4, 1.0), (0.88, 0.50)]
        sides = 7
        bottom = len(verts)
        verts.append((cx, -cz, y - 0.05))
        for k, (t, r) in enumerate(profile):
            base = len(verts)
            for i in range(sides):
                a = i * 2.0 * pi / sides
                verts.append((cx + s * r * cos(a), -cz - s * r * sin(a), y + s * 1.15 * t))
            for i in range(sides):
                a, b = base + (i - 1) % sides, base + i
                if k == 0:
                    faces.append((bottom, a, b))
                else:
                    faces.extend([(a - sides, a, b), (a - sides, b, b - sides)])
        top = len(verts)
        verts.append((cx, -cz, y + s * 1.18))
        for i in range(sides):
            faces.append((base + (i - 1) % sides, top, base + i))
        colors.extend([(pick(["676d3b", "7d783f", "565b38"]), CROWN)] * (2 * sides * len(profile)))


def distant_dunes():
    """远景多层缓坡沙丘与风蚀平顶台地（mesa），中央压低留出柔和热雾低对比背景。"""
    for z_base, count, center, depth, peak, ramp in [
        (-58.0, 52, 0.0, 10.5, 9.2, [["9c7453", "ad825d"], ["bd9168", "c99c72"]]),
        (-44.0, 48, 2.2, 9.5, 6.8, [["8e6547", "a07452"], ["b2845d", "c09168"]]),
        (-31.0, 44, -2.5, 8.8, 4.6, [["825c42", "966b4c"], ["a87b56", "b88962"]]),
    ]:
        old = None
        for i in range(count):
            x = (i - (count - 1) / 2.0) * 2.1
            saddle = 1.0 - 0.56 * exp(-((x - center) / depth) ** 2)
            crest = 0.72 + 0.22 * sin(x * 0.14 + z_base * 0.07) + 0.12 * cos(x * 0.27)
            h = peak * crest * saddle
            row = [
                (x, -1.2, z_base + 11.0),
                (x + 0.8, h * 0.52, z_base + 5.5 + 0.9 * sin(x * 0.19)),
                (x, h, z_base + 1.2 * cos(x * 0.15)),
            ]
            if old:
                for j in range(2):
                    tri(old[j], row[j], old[j + 1], pick(ramp[j]), FAR)
                    tri(row[j], row[j + 1], old[j + 1], pick(ramp[j]), FAR)
            old = row

    # 左右远方风蚀砂岩平顶台地（mesa），强化荒漠地貌辨识度。
    for mx, mz, rx, h, rz in [(-18.5, -47.0, 6.2, 8.4, 3.8), (19.0, -42.0, 6.8, 7.6, 4.0)]:
        profile = [(0.0, 1.35), (0.35, 1.15), (0.72, 1.05), (0.95, 0.96), (1.0, 0.92)]
        sides = 10
        prev = None
        for j, (t, r) in enumerate(profile):
            ring = []
            for i in range(sides):
                a = i * 2.0 * pi / sides
                rad = r * (1.0 + 0.09 * sin(3.0 * a + t))
                ring.append((mx + rx * rad * cos(a), h * t - 0.5, mz + rz * rad * sin(a)))
            if prev:
                col = "7a5543" if j < 2 else ("93674b" if j < 4 else "ab7c56")
                for i in range(sides):
                    quad(prev[i - 1], ring[i - 1], ring[i], prev[i], col, FAR)
            prev = ring
        for i in range(1, sides - 1):
            tri(prev[0], prev[i + 1], prev[i], "ab7c56", FAR)
    flush("01 • Distant Dunes and Mesas")


def dunes_and_ruins():
    """共享顶点平滑近景沙丘、风蚀岩柱、半埋残柱与荒漠低矮棘丛。"""
    # 1. 共享顶点的连续平滑沙丘网格（覆盖俯视与远程平移边缘）。
    nx, nz = 30, 20
    x_min, x_max = -28.0, 28.0
    z_min, z_max = -19.5, 12.0
    grid_idx = []
    for iz in range(nz):
        z = z_min + (z_max - z_min) * iz / (nz - 1)
        row_idx = []
        for ix in range(nx):
            x = x_min + (x_max - x_min) * ix / (nx - 1)
            y = sand_height(x, z)
            row_idx.append(len(verts))
            verts.append((x, -z, y))
        grid_idx.append(row_idx)
    for iz in range(nz - 1):
        for ix in range(nx - 1):
            a, b = grid_idx[iz][ix], grid_idx[iz][ix + 1]
            c, d = grid_idx[iz + 1][ix + 1], grid_idx[iz + 1][ix]
            # 注意面向 Y 向上（+z 在 Blender 为 -z），使用与 quad 一致逆时针绕序。
            faces.extend([(a, d, c), (a, c, b)])
            colors.extend([("b37e4b", GROUND), ("b37e4b", GROUND)])

    # 2. 两翼平顶风蚀砂岩群（宽基低伏层岩，不再高耸似蘑菇）。
    rock_colors = ["8f5f44", "a6714d", "7b5240", "b58157"]
    for side in (-1.0, 1.0):
        for rx_pos, rz_pos, rad, ht, lean in [
            (7.4, -6.9, 2.05, 2.35, -0.25),
            (10.2, -4.5, 2.45, 2.95, 0.20),
            (12.2, -9.2, 2.75, 3.60, -0.35),
            (8.6, -12.0, 2.25, 2.65, 0.18),
            (6.2, 2.3, 1.15, 0.85, 0.10),
            (10.1, 1.8, 1.75, 1.75, -0.15),
        ]:
            x = side * rx_pos
            y = sand_height(x, rz_pos) - 0.35
            yardang(x, y, rz_pos, rad, ht, rad * 0.82, pick(rock_colors), lean * side)

    # 3. 古代砂岩残柱、倒伏柱节与沙埋石梁（翼侧点缀，增强荒漠古迹辨识度）。
    broken_pillar(-6.3, sand_height(-6.3, -3.7) - 0.25, -3.7, 0.56, 2.55, tilt_x=0.35, tilt_z=0.14, color="c8a376")
    broken_pillar(-10.0, sand_height(-10.0, -1.6) - 0.25, -1.6, 0.62, 3.25, tilt_x=-0.16, tilt_z=0.05, color="bc966a")
    fallen_drum(-4.9, sand_height(-4.9, -2.5) + 0.16, -2.5, 0.42, 1.35, 0.45, color="c5a074")
    broken_pillar(6.8, sand_height(6.8, -4.0) - 0.25, -4.0, 0.58, 2.95, tilt_x=-0.22, tilt_z=-0.10, color="c8a376")
    fallen_drum(5.3, sand_height(5.3, -2.8) + 0.18, -2.8, 0.44, 1.55, -0.52, color="bb9569")

    # 4. 旱地低矮干棘丛、风沙碎砾与干草丝。
    for side in (-1.0, 1.0):
        for sx, sz, sc in [(5.4, -4.8, 0.9), (7.6, -2.1, 1.05), (6.1, 1.6, 0.85), (8.9, -6.2, 1.1)]:
            x = side * sx
            dry_scrub(x, sand_height(x, sz), sz, scale=sc)
    for i in range(95):
        x, z = u(-11.5, 11.5), u(-10.5, 5.5)
        if abs(x) < 4.5 and abs(z) < 1.8:
            continue
        y = sand_height(x, z)
        if i % 3 == 0:
            s = u(0.08, 0.24)
            yardang(x, y - s * 0.25, z, s * 1.4, s * 0.72, s, pick(rock_colors))
        else:
            h = u(0.10, 0.26)
            for j in range(2):
                a = x + j * 0.08
                tri((a, y, z), (a + 0.06, y, z), (a + u(-0.1, 0.12), y + h, z),
                    pick(["7a723e", "8d7d44", "65643b"]), GRASS)
    flush("02 • Sand Dunes and Ruins")


def _ray_tri_hit(orig, ray_dir, v0, v1, v2, max_t):
    """Möller-Trumbore 射线三角形求交。"""
    eps = 1e-6
    e1 = (v1[0] - v0[0], v1[1] - v0[1], v1[2] - v0[2])
    e2 = (v2[0] - v0[0], v2[1] - v0[1], v2[2] - v0[2])
    h = (
        ray_dir[1] * e2[2] - ray_dir[2] * e2[1],
        ray_dir[2] * e2[0] - ray_dir[0] * e2[2],
        ray_dir[0] * e2[1] - ray_dir[1] * e2[0],
    )
    a = e1[0] * h[0] + e1[1] * h[1] + e1[2] * h[2]
    if -eps < a < eps:
        return False
    f = 1.0 / a
    s = (orig[0] - v0[0], orig[1] - v0[1], orig[2] - v0[2])
    u_bar = f * (s[0] * h[0] + s[1] * h[1] + s[2] * h[2])
    if u_bar < 0.0 or u_bar > 1.0:
        return False
    q = (
        s[1] * e1[2] - s[2] * e1[1],
        s[2] * e1[0] - s[0] * e1[2],
        s[0] * e1[1] - s[1] * e1[0],
    )
    v_bar = f * (ray_dir[0] * q[0] + ray_dir[1] * q[1] + ray_dir[2] * q[2])
    if v_bar < 0.0 or u_bar + v_bar > 1.0:
        return False
    t = f * (e2[0] * q[0] + e2[1] * q[1] + e2[2] * q[2])
    return 0.01 < t < max_t - 0.04


def verify_desert_clearance():
    """检查俯视、下降轨迹与远程平移绝不被沙丘、风蚀岩或残柱遮挡。"""
    occluders = []
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        mesh.calc_loop_triangles()
        for face in mesh.loop_triangles:
            mat = mesh.materials[face.material_index]
            if int(mat.get("surface_kind", 0)) in (GROUND, GRASS):
                continue
            pts = []
            for k in face.vertices:
                v = obj.matrix_world @ mesh.vertices[k].co
                pts.append((v.x, v.z, -v.y))
            xs = [p[0] for p in pts]
            ys = [p[1] for p in pts]
            zs = [p[2] for p in pts]
            occluders.append(((min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs)), pts))

    def smooth(t):
        return t * t * (3.0 - 2.0 * t)

    base_elev = atan2(3.85, 10.7)
    base_dist = (3.85 ** 2 + 10.7 ** 2) ** 0.5
    for prog in (0.0, 0.25, 0.55, 1.0):
        a = smooth(prog)
        elev = 1.42 + (base_elev - 1.42) * a
        dist = 14.2 + (base_dist - 14.2) * a
        for angle in (-0.065, 0.065):
            yaw = angle + (1.0 - a) * 0.16
            rad = dist * cos(elev)
            for pan in (-24.0, 0.0, 24.0):
                if prog < 1.0 and pan != 0.0:
                    continue
                cam = (sin(yaw) * rad - pan / 15.0, dist * sin(elev), cos(yaw) * rad)
                x_spread = 4.0 if pan != 0.0 else 2.24
                z_list = (-1.6, 0.0, 1.6) if prog < 1.0 else (0.0,)
                for sx in (-x_spread, x_spread):
                    for tz in z_list:
                        for ty in (0.25, 1.15):
                            tgt = (sx, ty, tz)
                            vec = (tgt[0] - cam[0], tgt[1] - cam[1], tgt[2] - cam[2])
                            length = (vec[0] ** 2 + vec[1] ** 2 + vec[2] ** 2) ** 0.5
                            rdir = (vec[0] / length, vec[1] / length, vec[2] / length)
                            min_x, max_x = min(cam[0], tgt[0]), max(cam[0], tgt[0])
                            min_y, max_y = min(cam[1], tgt[1]), max(cam[1], tgt[1])
                            min_z, max_z = min(cam[2], tgt[2]), max(cam[2], tgt[2])
                            for bmin, bmax, pts in occluders:
                                if bmax[0] < min_x or bmin[0] > max_x or bmax[1] < min_y or bmin[1] > max_y or bmax[2] < min_z or bmin[2] > max_z:
                                    continue
                                if _ray_tri_hit(cam, rdir, pts[0], pts[1], pts[2], length):
                                    raise RuntimeError(f"Desert occlusion at prog={prog} pan={pan} cam={cam} target={tgt}")
    print("DESERT CLEARANCE CHECK PASSED")


if not export_only:
    distant_dunes()
    dunes_and_ruins()
    verify_desert_clearance()
    bpy.ops.object.camera_add(location=(0.0, -10.7, 3.85), rotation=(pi / 2.0 - 0.204, 0.0, 0.0))
    scene.camera = bpy.context.object
    scene.camera.data.lens = 22.5
    bpy.ops.object.light_add(type="SUN", rotation=(0.45, -0.65, -0.04))
    bpy.context.object.data.energy = 2.6
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "desert.blend"), compress=True)
else:
    verify_desert_clearance()

export_scene_to_bin(scene, OUT / "terrain.bin", "DESERT")
