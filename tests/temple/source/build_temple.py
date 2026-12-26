"""在 Blender 后台创建半露天神殿（temple）背景：石铺神殿广场、残破廊柱、断檐门阙、远景水池与山崖。"""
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

OUT = HERE.parents[1] / ".runtime_saves" / "temple"
OUT.mkdir(parents=True, exist_ok=True)
rng = Random(7309)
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


def beveled_box(cx, y0, cz, sx, sy, sz, color, kind=STONE, bevel=0.09, top_color=None):
    """带上下与水平倒角的石构件，让神殿石阶、基座与门楣形成像素级硬边高光。"""
    hx, hz = sx * 0.5, sz * 0.5
    b = min(bevel, hx * 0.34, hz * 0.34, sy * 0.30)
    tc = top_color or color
    y1 = y0 + sy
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


def hull(cx, y0, cz, rx, h, rz, band_colors, kind=STONE, n=8, profile=None, twist=0.0):
    """多层截面生成柱身、石盆与尖顶；支持顶部斜断或收缩轮廓。"""
    profile = profile or [(0.0, 1.0), (1.0, 1.0)]
    rings = []
    for t, scale in profile:
        y = y0 + h * t
        ring = []
        for i in range(n):
            a = 2.0 * pi * i / n + twist
            r_x = rx * scale
            r_z = rz * scale
            ring.append((cx + cos(a) * r_x, y, cz + sin(a) * r_z))
        rings.append(ring)
    for j in range(len(rings) - 1):
        r0, r1 = rings[j], rings[j + 1]
        col = band_colors[min(j, len(band_colors) - 1)]
        for i in range(n):
            quad(r0[i - 1], r0[i], r1[i], r1[i - 1], col, kind)
    top = rings[-1]
    tc = band_colors[-1]
    for i in range(1, n - 1):
        tri(top[0], top[i], top[i + 1], tc, kind)


def fluted_column(cx, y0, cz, r_base, height, broken_at=None):
    """生成带 stepped 柱础、微弱收分的多棱神殿石柱；支持断裂高度与锯齿斜断顶面。"""
    # 两层方形柱础与圆环柱盘
    beveled_box(cx, y0 - 0.15, cz, r_base * 2.75, 0.34, r_base * 2.75, "757b84", STONE, 0.06, "8d9298")
    beveled_box(cx, y0 + 0.17, cz, r_base * 2.35, 0.26, r_base * 2.35, "838890", STONE, 0.05, "9ea2a6")
    shaft_y = y0 + 0.42
    actual_h = (broken_at - shaft_y) if broken_at is not None else height
    n = 10
    segs = 6
    rings = []
    for s in range(segs + 1):
        t = s / segs
        sc = 1.0 - 0.13 * t
        y_base = shaft_y + actual_h * t
        ring = []
        for i in range(n):
            a = 2.0 * pi * i / n
            # 断柱顶部保留自然不规则斜茬，突出破败废墟感。
            jag = 0.0
            if broken_at is not None and s == segs:
                jag = 0.34 * sin(a * 2.0 + cx * 0.7) + 0.22 * cos(a * 3.0 + cz * 0.5)
            flute = 0.94 if i % 2 == 1 else 1.0
            ring.append((cx + cos(a) * r_base * sc * flute, y_base + jag, cz + sin(a) * r_base * sc * flute))
        rings.append(ring)
    cols = ["7d828a", "888d94", "93979c", "868b92", "979ba0", "8c9096"]
    for j in range(segs):
        r0, r1 = rings[j], rings[j + 1]
        for i in range(n):
            quad(r0[i - 1], r0[i], r1[i], r1[i - 1], cols[j % len(cols)], BOULDER)
    top_center = (cx, shaft_y + actual_h + (0.14 if broken_at is not None else 0.0), cz)
    top = rings[-1]
    for i in range(n):
        tri(top[i - 1], top[i], top_center, "9aa09e", BOULDER)
    if broken_at is None:
        cy = shaft_y + actual_h
        beveled_box(cx, cy, cz, r_base * 2.45, 0.28, r_base * 2.45, "8d9298", STONE, 0.06, "b2b3ac")
        beveled_box(cx, cy + 0.26, cz, r_base * 2.78, 0.32, r_base * 2.78, "9ca09e", STONE, 0.07, "bbbba9")


def fallen_drum(cx, y0, cz, r, length, yaw, tilt):
    """横卧在翼侧苔藓石缝间的断柱鼓节。"""
    n = 10
    rings = []
    ca, sa = cos(yaw), sin(yaw)
    for half in (-0.5, 0.5):
        ring = []
        lx = half * length
        for i in range(n):
            a = 2.0 * pi * i / n
            ly = sin(a) * r * (0.94 if i % 2 == 1 else 1.0)
            lz = cos(a) * r * (0.94 if i % 2 == 1 else 1.0)
            wx = cx + lx * ca - lz * sa
            wz = cz + lx * sa + lz * ca
            wy = y0 + r * 0.62 + ly + lx * tilt
            ring.append((wx, wy, wz))
        rings.append(ring)
    for i in range(n):
        quad(rings[0][i - 1], rings[0][i], rings[1][i], rings[1][i - 1], "868b92", BOULDER)
    for idx, sign in ((0, -1), (1, 1)):
        r_cap = rings[idx]
        for i in range(1, n - 1):
            tri(r_cap[0], r_cap[i], r_cap[i + 1], "989d9b", BOULDER)


def moss_shrub(cx, y0, cz, rx, ry, rz, color):
    """椭球状神殿苔藓灌木与藤丛。"""
    rings = [[-1.0, 0.2], [-0.45, 0.85], [0.20, 1.0], [0.72, 0.72], [1.0, 0.14]]
    n = 8
    verts_ring = []
    for vy, sc in rings:
        ring = []
        for i in range(n):
            a = 2.0 * pi * i / n
            ring.append((cx + cos(a) * rx * sc, y0 + (vy + 0.55) * ry, cz + sin(a) * rz * sc))
        verts_ring.append(ring)
    for j in range(len(verts_ring) - 1):
        r0, r1 = verts_ring[j], verts_ring[j + 1]
        for i in range(n):
            quad(r0[i - 1], r0[i], r1[i], r1[i - 1], color, CROWN)
    top = verts_ring[-1]
    for i in range(1, n - 1):
        tri(top[0], top[i], top[i + 1], color, CROWN)


def canyon_slab(cx, cz, width, height, depth, color):
    """远景多层岩峰剪影，用连续多边形基座避免斜肩三角拼缝露出天空裂缝。"""
    hx, hz = width * 0.5, depth * 0.5
    pts_top = [
        (cx - hx * 0.86, max(1.2, height * 0.52)),
        (cx - hx * 0.36, max(1.8, height * 0.74)),
        (cx + hx * 0.05, height),
        (cx + hx * 0.42, max(1.8, height * 0.78)),
        (cx + hx * 0.86, max(1.2, height * 0.55)),
    ]
    pts_bot = [
        (cx - hx, -1.8),
        (cx - hx * 0.42, -1.8),
        (cx + hx * 0.04, -1.8),
        (cx + hx * 0.46, -1.8),
        (cx + hx, -1.8),
    ]
    for i in range(len(pts_top) - 1):
        quad(
            (pts_bot[i][0], pts_bot[i][1], cz + hz),
            (pts_bot[i + 1][0], pts_bot[i + 1][1], cz + hz),
            (pts_top[i + 1][0], pts_top[i + 1][1], cz),
            (pts_top[i][0], pts_top[i][1], cz),
            color,
            FAR,
        )


def build_temple():
    """构建半露天神殿立体舞台：主祭坛广场、两翼残破廊柱、断檐门阙与远景水池峡谷。"""
    # 1. 神殿石铺地坪（整片保持统一 y=0.0 无高度差裂缝，向外延展覆盖俯视全屏）。
    xs = [-34.0, -16.0, -9.5, -5.6, -2.8, 0.0, 2.8, 5.6, 9.5, 16.0, 34.0]
    zs = [-14.2, -10.5, -6.5, -3.0, 0.0, 3.0, 6.8, 14.5]
    for iz in range(len(zs) - 1):
        z0, z1 = zs[iz], zs[iz + 1]
        for ix in range(len(xs) - 1):
            x0, x1 = xs[ix], xs[ix + 1]
            quad((x0, 0.0, z1), (x1, 0.0, z1), (x1, 0.0, z0), (x0, 0.0, z0), "8e9298", GROUND)

    # 后方缓阶跌落至远景静水圣池（|x| <= 34, z ∈ [-36, -14.2]）
    beveled_box(0.0, -0.45, -15.3, 18.0, 0.55, 2.2, "7c828a", STONE, 0.08, "969ba0")
    beveled_box(0.0, -0.78, -17.0, 22.0, 0.45, 2.0, "6e757f", STONE, 0.07, "878d94")
    # 后方中轴低矮残破石祭台（高度低于视线，不干扰双方头部轮廓）
    beveled_box(0.0, 0.0, -12.8, 3.6, 0.28, 1.5, "7a8088", STONE, 0.05, "9ea2a4")
    beveled_box(0.0, 0.24, -12.9, 1.9, 0.46, 0.95, "868b93", STONE, 0.06, "aba99f")
    # 低水面与外围崖壁底槽
    quad((-44.0, -0.72, -17.8), (44.0, -0.72, -17.8), (44.0, -0.72, -38.0), (-44.0, -0.72, -38.0), "3a5a63", WATER)
    quad((-52.0, -1.35, 16.0), (52.0, -1.35, 16.0), (52.0, -1.35, -62.0), (-52.0, -1.35, -62.0), "606874", FAR)
    flush("01 • Temple Plaza and Pool")

    # 2. 两翼残破多棱立柱、断垣矮墙、火盆石座与断檐神殿门阙（全部处于 |x| >= 6.8 或 z <= -14.5）
    for side in (-1.0, 1.0):
        # 左右外翼石坛矮墙（y = 0..1.15，留出缺口显现沧桑废墟感）
        beveled_box(side * 7.65, -0.1, -9.8, 1.45, 1.15, 4.6, "757b84", STONE, 0.08, "9ca1a4")
        beveled_box(side * 7.65, -0.1, -1.2, 1.45, 1.05, 5.2, "7b818a", STONE, 0.08, "9fa4a6")
        beveled_box(side * 8.15, -0.1, 4.8, 1.85, 0.85, 3.8, "6e747d", STONE, 0.08, "8d9298")
        # 多组整柱与断裂残柱交错（最前排外扩至 |x|=7.85，保证远程横移边缘疏朗）
        fluted_column(side * 7.25, 0.0, -11.4, 0.68, 6.2)
        fluted_column(side * 7.25, 0.0, -6.2, 0.66, 6.2, broken_at=4.6 if side < 0 else 5.8)
        fluted_column(side * 7.45, 0.0, -1.2, 0.68, 6.2, broken_at=6.0 if side < 0 else 3.9)
        fluted_column(side * 7.85, 0.0, 3.6, 0.62, 5.8, broken_at=3.0 if side < 0 else 4.2)
        # 左侧第 1-2 柱之间与右侧第 1-2 柱之间架残断石梁（绝不跨越中轴 |x|<4.6）
        if side < 0:
            beveled_box(side * 7.25, 6.65, -12.6, 1.45, 0.72, 4.8, "8e9296", STONE, 0.08, "b4b5ab")
        else:
            beveled_box(side * 7.25, 6.65, -8.8, 1.45, 0.72, 6.4, "8e9296", STONE, 0.08, "b4b5ab")

        # 中远景神殿门阙双塔与中间敞开的断折山花檐口（|x| >= 4.9 矗立，中央完全透空见天光与远山）
        fluted_column(side * 5.25, 0.0, -14.8, 0.78, 6.8)
        fluted_column(side * 8.65, 0.0, -14.8, 0.76, 6.8)
        beveled_box(side * 6.95, 7.25, -14.8, 4.6, 0.85, 1.9, "8c9095", STONE, 0.09, "b3b3a6")
        # 向中轴倾斜伸出的残断山花石檐（在 |x| = 2.75 处戛然而止，留出宽敞天光窗洞）
        stub_cx = side * (4.45 if side < 0 else 4.75)
        stub_w = 3.4 if side < 0 else 2.8
        beveled_box(stub_cx, 8.05, -14.8, stub_w, 0.92, 1.7, "95999d", STONE, 0.08, "bcbaa9")
        # 第二重外翼遗迹柱阵，增强纵深
        fluted_column(side * 9.8, -0.35, -21.5, 0.82, 7.6, broken_at=5.8 if side < 0 else None)
        if side > 0:
            beveled_box(side * 9.2, 7.75, -18.2, 1.8, 0.75, 7.2, "858a92", STONE, 0.08, "adb0a6")

        # 祈祷铜石火盆（昼间静置、黄昏/黑夜泛暖橙微光）
        for bz in (-9.0, -3.5, 1.8):
            bx = side * 5.95
            beveled_box(bx, -0.08, bz, 0.88, 0.72, 0.88, "6c727c", STONE, 0.07, "8f949a")
            hull(bx, 0.62, bz, 0.38, 0.44, 0.38, ["494c57", "595c68"], STONE, n=6, profile=[(0, 0.65), (0.8, 1.0), (1, 0.82)])
            if bz != 1.8:
                hull(bx, 0.98, bz, 0.30, 0.30, 0.30, ["ee983a"], ROOF, n=6, profile=[(0, 1.0), (1, 0.16)])
    flush("02 • Ruined Colonnade and Gateway")

    # 3. 翼侧断柱残骸、苔石块、灌丛与零星野草
    fallen_drum(-5.9, -0.05, 0.2, 0.56, 2.4, 0.38, 0.06)
    fallen_drum(6.2, -0.05, -6.5, 0.58, 2.6, -0.52, -0.05)
    for side in (-1.0, 1.0):
        for bx, bz, s in [(6.5, -11.8, 0.70), (6.1, -5.0, 0.60), (6.6, 1.9, 0.75), (8.4, -8.2, 0.90)]:
            for j in range(3):
                moss_shrub(side * (bx + u(-0.28, 0.28)), -0.1, bz + 0.35 * j, s * 0.9, s * 0.75, s * 0.85,
                           pick(["406e50", "4e7d54", "5f8e58"]))
        # 石阶碎石块
        for sx, sz, w in [(5.7, -12.6, 0.85), (5.5, -1.8, 0.70), (6.2, 3.8, 0.92)]:
            beveled_box(side * sx, -0.06, sz, w, 0.35, w * 0.85, "727882", BOULDER, 0.08, "8d9498")
        # 细碎草叶簇
        for _ in range(20):
            gx = side * u(4.9, 7.2)
            gz = u(-13.5, 5.2)
            h = u(0.08, 0.25)
            for j in range(2):
                a = gx + j * 0.08
                tri((a, 0.0, gz), (a + 0.06, 0.0, gz), (a + u(-0.07, 0.11), h, gz),
                    pick(["4b7852", "618c58", "7aa164"]), GRASS)
    flush("03 • Fallen Drums and Overgrowth")

    # 4. 远景峡谷群峰与古圣殿方尖碑剪影（高低错落让出中轴天光空间）
    peaks = [
        (-28.0, -45.0, 26.0, 13.8, 10.0, "6f7d90"),
        (-16.0, -51.0, 22.0, 10.4, 8.5, "7d8c9e"),
        (-4.5, -57.0, 18.0, 5.8, 7.5, "8a99a9"),
        (6.5, -56.0, 19.0, 6.2, 7.5, "8897a7"),
        (17.5, -49.0, 22.0, 11.2, 9.0, "7a899c"),
        (29.0, -44.0, 26.0, 14.2, 10.0, "6d7c8f"),
    ]
    for px, pz, pw, ph, pd, pcol in peaks:
        canyon_slab(px, pz, pw, ph, pd, pcol)
    # 远景两侧外缘神殿断塔（避开中轴 x=0 让天际开口清朗）
    for rx, rz, rh in [(-14.5, -33.0, 11.5), (15.0, -34.0, 10.8)]:
        beveled_box(rx, -1.2, rz, 3.2, rh, 3.2, "7b8798", FAR, 0.12, "8e9aa8")
        hull(rx, rh - 1.2, rz, 1.5, 2.4, 1.5, ["748192"], FAR, n=4, profile=[(0, 1.0), (1, 0.12)], twist=pi / 4.0)
    flush("04 • Far Temple Gorge and Peaks")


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


def verify_temple_clearance():
    """验证俯视降落与远程横移绝不撞柱穿墙，且神殿廊柱不遮挡双方。"""
    occluders = []
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        mesh.calc_loop_triangles()
        for face in mesh.loop_triangles:
            mat = mesh.materials[face.material_index]
            if int(mat.get("surface_kind", 0)) in (GROUND, GRASS, WATER):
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
                for bmin, bmax, _ in occluders:
                    if (bmin[0] - 0.5 <= cam[0] <= bmax[0] + 0.5 and
                        bmin[1] - 0.5 <= cam[1] <= bmax[1] + 0.5 and
                        bmin[2] - 0.5 <= cam[2] <= bmax[2] + 0.5):
                        raise RuntimeError(f"Temple camera collision at prog={prog} cam={cam}")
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
                                    raise RuntimeError(f"Temple pillar occlusion at prog={prog} pan={pan} cam={cam} target={tgt}")
    print("TEMPLE CLEARANCE CHECK PASSED")


if not export_only:
    build_temple()
    verify_temple_clearance()
    bpy.ops.object.camera_add(location=(0.0, -10.7, 3.85), rotation=(pi / 2.0 - 0.204, 0.0, 0.0))
    scene.camera = bpy.context.object
    scene.camera.data.lens = 22.5
    bpy.ops.object.light_add(type="SUN", rotation=(0.45, -0.65, -0.04))
    bpy.context.object.data.energy = 2.6
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "temple.blend"), compress=True)
else:
    verify_temple_clearance()

export_scene_to_bin(scene, OUT / "terrain.bin", "TEMPLE")
