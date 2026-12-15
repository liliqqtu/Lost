"""在 Blender 后台创建城堡外庭（fort）背景：石板道、厚重侧墙垛口、拱门与错位塔楼。"""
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

OUT = HERE.parents[1] / ".runtime_saves" / "fort"
OUT.mkdir(parents=True, exist_ok=True)
rng = Random(8407)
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
    """固定三角剖分方向。"""
    tri(a, b, c, color, kind)
    tri(a, c, d, color, kind)


def flush(name):
    """按结构分层提交网格对象，保留材质类别属性供着色器读取。"""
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
    mesh.polygons.foreach_set("use_smooth", [k >= CROWN for _, k in colors])
    mesh.update()
    verts.clear()
    faces.clear()
    colors.clear()


def beveled_box(cx, y0, cz, sx, sy, sz, color, kind=STONE, bevel=0.10, top_color=None):
    """带上下与水平倒角的石块构件，让城墙、垛口和石柱边缘形成清晰的像素高光。"""
    hx, hz = sx * 0.5, sz * 0.5
    b = min(bevel, hx * 0.35, hz * 0.35, sy * 0.30)
    tc = top_color or color
    y1 = y0 + sy
    # 由底到顶 4 个八边形截面环，外扩与倒角过渡柔和。
    levels = [
        (y0, hx - b * 0.5, hz - b * 0.5, color),
        (y0 + b, hx, hz, color),
        (y1 - b, hx, hz, tc),
        (y1, hx - b, hz - b, tc),
    ]
    rings = []
    for y, rx, rz, _ in levels:
        dx, dz = max(0.02, rx - b), max(0.02, rz - b)
        ring = [
            (cx - dx, y, cz + rz), (cx + dx, y, cz + rz),
            (cx + rx, y, cz + dz), (cx + rx, y, cz - dz),
            (cx + dx, y, cz - rz), (cx - dx, y, cz - rz),
            (cx - rx, y, cz - dz), (cx - rx, y, cz + dz),
        ]
        rings.append(ring)
    for j in range(len(rings) - 1):
        r0, r1 = rings[j], rings[j + 1]
        c_band = levels[j + 1][3]
        for i in range(8):
            quad(r0[i - 1], r0[i], r1[i], r1[i - 1], c_band, kind)
    top = rings[-1]
    for i in range(1, 7):
        tri(top[0], top[i], top[i + 1], tc, kind)


def hull(x, y, z, rx, h, rz, ramp, kind=STONE, n=8, rough=0.0, profile=None):
    """用于圆塔、尖顶、火盆和远景坡体。"""
    prev = None
    angle = u(0.0, 6.28) if rough > 0 else 0.0
    radii = [u(1.0 - rough, 1.0 + rough) for _ in range(n)]
    for j, (t, radius) in enumerate(profile or [(0, 1.0), (1.0, 1.0)]):
        ring = []
        for i in range(n):
            a = angle + i * 2.0 * pi / n
            r = radius * radii[i]
            ring.append((x + rx * r * cos(a), y + h * t, z + rz * r * sin(a)))
        if prev:
            for i in range(n):
                tone = max(0, min(len(ramp) - 1, j - 1))
                quad(prev[i - 1], ring[i - 1], ring[i], prev[i], ramp[tone], kind)
        prev = ring
    for i in range(1, n - 1):
        tri(prev[0], prev[i + 1], prev[i], ramp[-1], kind)


def rounded(x, y, z, rx, h, rz, color, kind):
    """平滑灌木与庭院苔石。"""
    profile = [(0.08, 0.65), (0.32, 1.0), (0.68, 0.94), (0.94, 0.45)]
    sides = 9
    phase = u(-pi, pi)
    bottom = len(verts)
    verts.append((x, -z, y))
    for j, (t, r) in enumerate(profile):
        base = len(verts)
        for i in range(sides):
            a = (i + 0.35 * (j % 2)) * 2.0 * pi / sides
            rad = r * (1.0 + 0.07 * sin(3.0 * a + phase + t))
            verts.append((x + rx * cos(a) * rad, -z - rz * sin(a) * rad, y + h * (t + 0.04 * sin(2.0 * a + phase))))
        for i in range(sides):
            a, b = base + (i - 1) % sides, base + i
            if j == 0:
                faces.append((bottom, a, b))
            else:
                faces.extend([(a - sides, a, b), (a - sides, b, b - sides)])
    top = len(verts)
    verts.append((x, -z, y + h))
    for i in range(sides):
        faces.append((base + (i - 1) % sides, top, base + i))
    colors.extend([(color, kind)] * (2 * sides * len(profile)))


def wall_run(x, z_start, z_end, thickness, height, facing_sign=1.0):
    """沿 Z 方向构筑带扶壁垛口与倒角压顶的城墙段。"""
    z_mid = (z_start + z_end) * 0.5
    length = abs(z_end - z_start)
    # 墙基座与墙身
    beveled_box(x, -0.3, z_mid, thickness + 0.38, 0.95, length + 0.2, "656774", STONE, 0.10, "7e7e89")
    beveled_box(x, 0.62, z_mid, thickness, height - 0.62, length, "88868d", STONE, 0.10, "a6a09c")
    # 顶部马道压顶石檐（向场地内侧略微出挑，加强俯视厚度与投影）
    ledge_x = x + facing_sign * 0.14
    beveled_box(ledge_x, height, z_mid, thickness + 0.34, 0.36, length + 0.1, "a49c94", STONE, 0.08, "c2b6a6")
    # 垛口（外低内守，按等距节奏排列）
    steps = max(2, int(length / 1.85))
    inner_x = x + facing_sign * (thickness * 0.5 - 0.18)
    for k in range(steps):
        mz = z_start + (z_end - z_start) * (k + 0.5) / steps
        beveled_box(inner_x, height + 0.34, mz, 0.48, 0.88, 1.05, "9b948e", STONE, 0.08, "c8bca8")
    # 扶壁石柱（每 4.2 单位加厚一次，产生前后错落阴影）
    pilasters = max(2, int(length / 4.0))
    for k in range(pilasters):
        pz = z_start + (z_end - z_start) * (k + 0.5) / pilasters
        beveled_box(x + facing_sign * (thickness * 0.5 + 0.16), -0.25, pz, 0.62, height + 0.25, 0.92, "767580", STONE, 0.09, "9b9694")


def bastion_tower(x, z, radius, height, has_roof=True, pennant_color="c8453c"):
    """带 corbel 挑檐、垛口或尖顶与微风旗帜的棱堡石塔。"""
    hull(x, -0.4, z, radius * 1.12, 1.1, radius * 1.12, ["5d6170", "7a7a85"], STONE, n=10, profile=[(0, 1.05), (1, 0.94)])
    hull(x, 0.7, z, radius, height - 0.7, radius, ["7c7a83", "9a9492", "b5aa9c"], STONE, n=10,
         profile=[(0, 1.0), (0.65, 0.96), (0.94, 0.96), (1.0, 1.10)])
    # 塔顶 8 枚垛口
    for j in range(8):
        a = j * pi / 4.0
        mx, mz = x + cos(a) * radius * 0.98, z + sin(a) * radius * 0.98
        beveled_box(mx, height, mz, radius * 0.38, 0.72, radius * 0.38, "968e88", STONE, 0.06, "bfb3a2")
    # 深色狭长箭窗（夜晚在着色器内亮起暖火把光）
    for a in (-0.35, 0.35, pi - 0.35, pi + 0.35):
        wx, wz = x + cos(a) * (radius * 0.97), z + sin(a) * (radius * 0.97)
        beveled_box(wx, height * 0.54, wz, 0.22, 0.72, 0.22, "2f293c", ROOF, 0.02)
    if has_roof:
        hull(x, height + 0.35, z, radius * 1.24, radius * 2.15, radius * 1.24,
             ["424468", "5b5c86"], ROOF, n=10, profile=[(0, 1.0), (0.78, 0.24), (1.0, 0.03)])
        top = height + 0.35 + radius * 2.10
        hull(x, top, z, 0.05, 1.35, 0.05, ["6f4a45"], STONE, n=4)
        tri((x, top + 1.25, z), (x + 1.45, top + 0.96, z), (x, top + 0.68, z), pennant_color, LEAF)


def courtyard_archway(cx, cz, span_w, arch_h, wall_h, depth):
    """跨院中央门楼拱门：拱石砌块、侧柱、门洞纵深及上方垛口，远景留出透视中庭。"""
    half_span = span_w * 0.5
    pier_w = 1.65
    # 左右门柱
    for side in (-1.0, 1.0):
        px = cx + side * (half_span + pier_w * 0.5)
        beveled_box(px, -0.3, cz, pier_w, arch_h + 0.3, depth, "7b7984", STONE, 0.11, "a49d94")
        # 门柱外侧石墩
        beveled_box(px + side * 0.45, -0.3, cz + depth * 0.42, 0.88, 1.35, 0.85, "696975", STONE, 0.09, "8c8a92")
    # 拱券石（7 块楔形拱石组合成圆拱，正反面都有厚度）
    segs = 8
    r_in = half_span
    r_out = half_span + 1.05
    z_f, z_b = cz + depth * 0.5, cz - depth * 0.5
    for i in range(segs):
        a0 = pi * i / segs
        a1 = pi * (i + 1) / segs
        col = "ada294" if i in (3, 4) else ("8e898c" if i % 2 == 0 else "9c948e")
        p0_in = (cx - cos(a0) * r_in, arch_h + sin(a0) * (r_in * 0.68))
        p1_in = (cx - cos(a1) * r_in, arch_h + sin(a1) * (r_in * 0.68))
        p0_out = (cx - cos(a0) * r_out, arch_h + sin(a0) * (r_out * 0.72))
        p1_out = (cx - cos(a1) * r_out, arch_h + sin(a1) * (r_out * 0.72))
        # 前面、后面、拱顶内弧与外弧
        quad((p0_in[0], p0_in[1], z_f), (p1_in[0], p1_in[1], z_f), (p1_out[0], p1_out[1], z_f), (p0_out[0], p0_out[1], z_f), col, STONE)
        quad((p1_in[0], p1_in[1], z_b), (p0_in[0], p0_in[1], z_b), (p0_out[0], p0_out[1], z_b), (p1_out[0], p1_out[1], z_b), col, STONE)
        quad((p0_in[0], p0_in[1], z_b), (p1_in[0], p1_in[1], z_b), (p1_in[0], p1_in[1], z_f), (p0_in[0], p0_in[1], z_f), "656470", STONE)
        quad((p0_out[0], p0_out[1], z_f), (p1_out[0], p1_out[1], z_f), (p1_out[0], p1_out[1], z_b), (p0_out[0], p0_out[1], z_b), "aba194", STONE)
    # 拱顶上方过梁城墙与门楼垛口
    bridge_y = arch_h + r_in * 0.68 + 0.55
    top_h = max(1.1, wall_h - bridge_y)
    beveled_box(cx, bridge_y, cz, span_w + pier_w * 2.0 + 0.4, top_h, depth, "8d8a90", STONE, 0.10, "b2a799")
    for k in range(5):
        mx = cx - 4.0 + k * 2.0
        beveled_box(mx, bridge_y + top_h, cz + depth * 0.30, 0.92, 0.82, 0.52, "9a938d", STONE, 0.08, "c4b9a6")


def build_fort():
    """组装城堡外庭：近景铺石广场、翼侧厚墙垛口与侧拱、中景门楼、远景错落内城高塔。"""
    # 1. 远景低矮山丘地平线与中庭内院台阶（z=-60..-17）
    old = None
    for i in range(44):
        x = (i - 21.5) * 2.2
        h = 9.5 * (0.72 + 0.22 * sin(x * 0.18) + 0.1 * cos(x * 0.37)) * (1.0 - 0.55 * exp(-(x / 15.0) ** 2))
        row = [(x, -2.0, -56.0), (x, h * 0.5, -59.0), (x, h, -62.0)]
        if old:
            for j in range(2):
                tri(old[j], row[j], old[j + 1], pick(["5f7796", "718ba6"]), FAR)
                tri(row[j], row[j + 1], old[j + 1], pick(["5f7796", "718ba6"]), FAR)
        old = row
    # 穿过中央门洞看到的远方内院石阶与石地（低对比柔色，衬托角色轮廓）
    quad((-24.0, 0.0, -16.5), (24.0, 0.0, -16.5), (24.0, 0.45, -34.0), (-24.0, 0.45, -34.0), "999794", FAR)
    beveled_box(0.0, 0.0, -25.0, 9.5, 0.48, 3.0, "a8a196", FAR, 0.06)
    beveled_box(0.0, 0.42, -28.0, 10.5, 0.52, 3.5, "b0a89b", FAR, 0.06)
    # 远景错落内城塔楼群（左、右、主堡错位排列）
    bastion_tower(-13.8, -31.5, 2.25, 11.5, has_roof=True, pennant_color="c9493e")
    bastion_tower(-5.8, -36.5, 1.75, 13.8, has_roof=True, pennant_color="4166a8")
    bastion_tower(7.4, -33.5, 2.10, 13.0, has_roof=True, pennant_color="c9493e")
    bastion_tower(14.5, -28.5, 2.35, 10.2, has_roof=True, pennant_color="4166a8")
    # 远城连墙封边
    beveled_box(-16.0, 0.0, -31.0, 18.0, 6.2, 1.8, "7c7e8c", FAR, 0.12)
    beveled_box(16.0, 0.0, -31.0, 18.0, 6.2, 1.8, "7c7e8c", FAR, 0.12)
    flush("01 • Citadel Keep and Vista")

    # 2. 连续石板外庭地面网格（覆盖俯视及远程横移边界）
    gx_steps, gz_steps = 14, 10
    x_min, x_max = -28.0, 28.0
    z_min, z_max = -18.5, 12.0
    for iz in range(gz_steps):
        z0 = z_min + (z_max - z_min) * iz / gz_steps
        z1 = z_min + (z_max - z_min) * (iz + 1) / gz_steps
        for ix in range(gx_steps):
            x0 = x_min + (x_max - x_min) * ix / gx_steps
            x1 = x_min + (x_max - x_min) * (ix + 1) / gx_steps
            quad((x0, 0.0, z1), (x1, 0.0, z1), (x1, 0.0, z0), (x0, 0.0, z0), "8e8a80", GROUND)

    # 3. 后排中央门楼拱门 + 左右翼城墙接驳（z=-16.5）
    courtyard_archway(0.0, -16.5, 5.4, 3.0, 6.2, 2.1)
    for side in (-1.0, 1.0):
        # 门楼两侧连接城墙
        wx_center = side * 14.5
        beveled_box(wx_center, -0.3, -16.5, 18.5, 5.2, 1.9, "7f7d87", STONE, 0.11, "a49c94")
        beveled_box(wx_center, 4.9, -16.2, 18.5, 0.35, 2.2, "9f978e", STONE, 0.08, "bfb3a2")
        for k in range(8):
            mx = side * (6.2 + k * 2.1)
            beveled_box(mx, 5.22, -15.6, 1.05, 0.85, 0.56, "99928b", STONE, 0.08, "c2b6a6")
        # 门楼转角角楼（错位纵深）
        bastion_tower(side * 10.2, -14.8, 1.85, 7.6, has_roof=(side < 0), pennant_color="c9493e")

    # 4. 左右两侧外庭厚重侧墙（x=±8.8，严格留在 |x|>=7.2 之外，保障俯视与下降不穿墙）
    wall_run(-8.9, -13.5, 10.5, 1.95, 4.6, facing_sign=1.0)
    wall_run(9.1, -13.5, 10.5, 1.95, 4.9, facing_sign=-1.0)

    # 左侧错位哨塔与嵌入拱龛（x=-7.9, z=-4.5）：门龛略微退进柱面外并加两侧石框，避免贴面闪烁。
    beveled_box(-7.55, -0.2, -4.5, 1.55, 4.2, 3.4, "787681", STONE, 0.10, "9e9690")
    beveled_box(-6.78, 0.0, -5.32, 0.32, 2.75, 0.34, "8f8c93", STONE, 0.05, "b0a89b")
    beveled_box(-6.78, 0.0, -3.68, 0.32, 2.75, 0.34, "8f8c93", STONE, 0.05, "b0a89b")
    beveled_box(-6.78, 2.55, -4.5, 0.36, 0.42, 1.98, "9b958e", STONE, 0.06, "bdb2a1")
    beveled_box(-6.79, 0.0, -4.5, 0.24, 2.52, 1.32, "2b2736", ROOF, 0.02)  # 暗拱洞凹龛（夜景暖光）
    beveled_box(-7.45, 4.0, -4.5, 1.85, 0.45, 3.7, "a69e94", STONE, 0.08, "c4b9a8")

    # 右侧阶梯式守望平台与旗帜（x=+7.8, z=-4.2）
    beveled_box(7.45, -0.2, -4.2, 1.65, 2.8, 3.8, "7c7a84", STONE, 0.10, "a59e93")
    beveled_box(7.85, 2.6, -4.2, 1.45, 2.5, 2.6, "8c888c", STONE, 0.10, "b2a89a")
    hull(7.35, 5.1, -3.2, 0.05, 2.4, 0.05, ["6d4843"], STONE, n=4)
    tri((7.35, 7.4, -3.2), (7.35, 6.2, -3.2), (6.15, 6.8, -3.0), "3a5ea4", LEAF)
    flush("02 • Courtyard Walls and Gatehouse")

    # 5. 墙基石墩、庭院火盆、常春藤灌丛与低矮草簇（避开交锋中轴 |x|<4.8）
    for side in (-1.0, 1.0):
        for bz in (-11.5, -7.2, -1.0, 3.6):
            bx = side * 6.95
            beveled_box(bx, -0.1, bz, 0.92, 0.72, 0.92, "76757f", STONE, 0.08, "9b958e")
            if bz in (-11.5, -1.0):
                # 铁石火盆，夜晚发出暖色余火与微光
                hull(bx, 0.60, bz, 0.40, 0.44, 0.40, ["4a4752", "5a555e"], STONE, n=6, profile=[(0, 0.65), (0.8, 1.0), (1, 0.82)])
                hull(bx, 0.98, bz, 0.25, 0.20, 0.25, ["e58f38"], ROOF, n=6, profile=[(0, 1.0), (1, 0.2)])
        # 墙根修剪灌丛与爬藤
        for bx, bz, s in [(6.4, -9.2, 0.65), (6.5, -2.5, 0.58), (6.6, 1.8, 0.62), (7.1, 5.2, 0.72)]:
            for j in range(3):
                rounded(side * (bx + u(-0.25, 0.25)), -0.12, bz + 0.35 * j, s * 0.95, s * 1.15, s * 0.85,
                        pick(["3f6d43", "4d7f41", "5f8e3d"]), CROWN)
        # 石阶/边石碎砾
        for i in range(18):
            gx = side * u(5.2, 7.2)
            gz = u(-13.5, 5.5)
            h = u(0.08, 0.24)
            for j in range(2):
                a = gx + j * 0.09
                tri((a, 0.0, gz), (a + 0.07, 0.0, gz), (a + u(-0.08, 0.12), h, gz),
                    pick(["4b733b", "648d3a", "7ca240"]), GRASS)
    flush("03 • Courtyard Details and Foliage")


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


def verify_fort_clearance():
    """检查俯视、下降轨迹与远程平移绝不穿墙，且城墙垛口不遮挡双方。"""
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
    for prog in (0.0, 0.25, 0.55, 0.80, 1.0):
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
                # 1. 相机安全包围盒不得穿入墙体。
                for bmin, bmax, _ in occluders:
                    if (bmin[0] - 0.5 <= cam[0] <= bmax[0] + 0.5 and
                        bmin[1] - 0.5 <= cam[1] <= bmax[1] + 0.5 and
                        bmin[2] - 0.5 <= cam[2] <= bmax[2] + 0.5):
                        raise RuntimeError(f"Fort camera collision at prog={prog} cam={cam}")
                # 2. 相机到交战角色射线不被城墙或塔楼遮挡。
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
                                    raise RuntimeError(f"Fort wall occlusion at prog={prog} pan={pan} cam={cam} target={tgt}")
    print("FORT CLEARANCE CHECK PASSED")


if not export_only:
    build_fort()
    verify_fort_clearance()
    bpy.ops.object.camera_add(location=(0.0, -10.7, 3.85), rotation=(pi / 2.0 - 0.204, 0.0, 0.0))
    scene.camera = bpy.context.object
    scene.camera.data.lens = 22.5
    bpy.ops.object.light_add(type="SUN", rotation=(0.45, -0.65, -0.04))
    bpy.context.object.data.energy = 2.6
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "fort.blend"), compress=True)
else:
    verify_fort_clearance()

export_scene_to_bin(scene, OUT / "terrain.bin", "FORT")
