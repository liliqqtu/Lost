"""在 Blender 后台创建城堡纯室内大厅（indoor）背景：棋盘石地、红金仪毯、石柱壁炬、高窗采光与王座后壁。"""
from math import atan2, cos, pi, sin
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

OUT = HERE.parents[1] / ".runtime_saves" / "indoor"
OUT.mkdir(parents=True, exist_ok=True)
rng = Random(9106)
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
    """带上下与水平倒角的石料构件，突出柱础、壁柱与王座阶梯立体块面。"""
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


def hull(cx, y0, cz, rx, h, rz, band_colors, kind=STONE, n=8, profile=None):
    """多层截面构造铁制火盆、烛台火焰与石柱。"""
    profile = profile or [(0.0, 1.0), (1.0, 1.0)]
    rings = []
    for t, scale in profile:
        y = y0 + h * t
        ring = []
        for i in range(n):
            a = 2.0 * pi * i / n
            ring.append((cx + cos(a) * rx * scale, y, cz + sin(a) * rz * scale))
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


def hall_column(cx, cz):
    """城堡大厅八角倒角石柱：底座、柱身与托梁柱头。"""
    beveled_box(cx, -0.05, cz, 1.85, 0.45, 1.85, "6c6c79", STONE, 0.06, "8b8992")
    beveled_box(cx, 0.38, cz, 1.48, 0.35, 1.48, "787783", STONE, 0.05, "96939a")
    hull(cx, 0.72, cz, 0.60, 8.8, 0.60, ["7c7a86", "8a8690", "827f8b"], STONE, n=8, profile=[(0, 1.0), (0.88, 0.94), (1, 1.04)])
    beveled_box(cx, 9.52, cz, 1.72, 0.55, 1.72, "8d8a93", STONE, 0.08, "aba5a6")
    beveled_box(cx, 10.05, cz, 2.15, 0.65, 2.15, "75737f", STONE, 0.08, "969196")


def arched_window(cx, y0, cz, width, height):
    """城堡后壁尖顶高窗：拉足 Z 向层级间距，内嵌透光花格玻璃并与外框明确错位避免深度竞争。"""
    hx = width * 0.5
    arch_base = y0 + height * 0.62
    top_y = y0 + height
    pane_z = cz + 0.22
    frame_z = cz + 0.42
    # 窗框两侧立柱与窗台
    beveled_box(cx - hx - 0.24, y0 - 0.2, frame_z, 0.44, height * 0.66, 0.38, "696876", STONE, 0.05, "86848f")
    beveled_box(cx + hx + 0.24, y0 - 0.2, frame_z, 0.44, height * 0.66, 0.38, "696876", STONE, 0.05, "86848f")
    beveled_box(cx, y0 - 0.25, frame_z + 0.02, width + 0.95, 0.38, 0.44, "777582", STONE, 0.05, "999499")
    # 尖拱顶部玻璃面板与加厚石券块
    steps = [(0.0, hx), (0.45, hx * 0.78), (0.82, hx * 0.38), (1.0, 0.0)]
    arch_h = top_y - arch_base
    for k in range(len(steps) - 1):
        t0, r0 = steps[k]
        t1, r1 = steps[k + 1]
        y_a, y_b = arch_base + arch_h * t0, arch_base + arch_h * t1
        quad((cx - r0, y_a, pane_z), (cx + r0, y_a, pane_z), (cx + r1, y_b, pane_z), (cx - r1, y_b, pane_z), "8eb8d6", WATER)
        mid_y = (y_a + y_b) * 0.5
        seg_h = max(0.28, (y_b - y_a) * 1.15)
        mid_r = (r0 + r1) * 0.5 + 0.20
        beveled_box(cx - mid_r, mid_y - seg_h * 0.5, frame_z, 0.40, seg_h, 0.32, "6b6a77", STONE, 0.04, "85838e")
        beveled_box(cx + mid_r, mid_y - seg_h * 0.5, frame_z, 0.40, seg_h, 0.32, "6b6a77", STONE, 0.04, "85838e")
    # 主矩形花格玻璃与细石窗棂
    quad((cx - hx, y0, pane_z), (cx + hx, y0, pane_z), (cx + hx, arch_base, pane_z), (cx - hx, arch_base, pane_z), "86afd0", WATER)
    beveled_box(cx, y0, frame_z - 0.06, 0.16, height * 0.86, 0.16, "565564", STONE, 0.02)
    beveled_box(cx, y0 + height * 0.34, frame_z - 0.06, width, 0.15, 0.16, "565564", STONE, 0.02)


def build_indoor():
    """构建城堡纯室内大厅：全封闭后壁与高窗、敞顶外扩厚墙顶避让俯视轨道、地毯与王座高台。"""
    # 1. 大厅地面与外扩密封边界（y=0.0，覆盖俯视视锥 x ∈ [-32, 32], z ∈ [-22, 16]，绝不露空）。
    xs = [-32.0, -14.0, -8.4, -5.2, -2.6, 0.0, 2.6, 5.2, 8.4, 14.0, 32.0]
    zs = [-20.5, -15.5, -10.5, -5.5, -1.75, 1.75, 6.0, 11.5, 16.0]
    for iz in range(len(zs) - 1):
        z0, z1 = zs[iz], zs[iz + 1]
        for ix in range(len(xs) - 1):
            x0, x1 = xs[ix], xs[ix + 1]
            quad((x0, 0.0, z1), (x1, 0.0, z1), (x1, 0.0, z0), (x0, 0.0, z0), "7b7982", GROUND)
    flush("01 • Hall Floor")

    # 2. 两翼高墙、壁柱、外扩厚石顶盖（|x| = 8.4 .. 32.0 封边让俯视 1.42 仅看到厅内与石墙厚沿）
    for side in (-1.0, 1.0):
        # 主侧墙体（|x| = 8.2..9.6，高 12.2，从 z=-21 延伸至 z=+15）
        beveled_box(side * 8.9, -0.1, -3.0, 1.5, 12.2, 36.0, "656472", STONE, 0.10, "7a7884")
        # 侧墙厚顶外扩台（|x| = 9.4..32.0，高度 y=10.5..12.1，确保俯视左右边界全由暗石块封死，不透室外蓝天）
        beveled_box(side * 20.5, 10.6, -3.0, 22.8, 1.5, 36.0, "3b3b49", STONE, 0.08, "4a4a58")
        # 侧墙腰线石线脚
        beveled_box(side * 8.15, 2.2, -3.0, 0.35, 0.38, 35.0, "7e7b86", STONE, 0.05, "9d979a")
        beveled_box(side * 8.15, 9.6, -3.0, 0.45, 0.55, 35.0, "787581", STONE, 0.06, "989296")

        # 翼侧承重立柱与壁柱（全部置于 |x| = 7.45，绝不侵入俯视与横移视锥）
        for pz in (-14.5, -8.5, -2.5, 3.8):
            hall_column(side * 7.45, pz)

        # 壁面垂幔挂旗（置在 |x|=8.02 两侧厢壁，蓝金织纹在 Roof 类别中保持饱和原色而不闪烁）
        for bz in (-11.5, -5.5):
            bx = side * 8.02
            beveled_box(bx, 6.9, bz, 0.18, 0.20, 1.9, "8c7446", STONE, 0.02)
            # 两片垂旗面
            face_x = bx - side * 0.06
            quad((face_x, 3.2, bz - 0.72), (face_x, 3.2, bz + 0.72), (face_x, 6.85, bz + 0.72), (face_x, 6.85, bz - 0.72), "2c4578", ROOF)
            quad((face_x - side * 0.02, 3.6, bz - 0.22), (face_x - side * 0.02, 3.6, bz + 0.22),
                 (face_x - side * 0.02, 6.45, bz + 0.22), (face_x - side * 0.02, 6.45, bz - 0.22), "b29248", ROOF)

        # 墙根落地铁架火盆与壁面火把（昼夜均散发温暖炉火光，夜间更显著）
        for fz in (-11.5, -5.5, 0.8):
            fx = side * 6.18
            beveled_box(fx, -0.05, fz, 0.86, 0.82, 0.86, "61606e", STONE, 0.07, "85828c")
            hull(fx, 0.75, fz, 0.40, 0.48, 0.40, ["3c3b46", "4e4c58"], STONE, n=6, profile=[(0, 0.62), (0.8, 1.0), (1, 0.84)])
            hull(fx, 1.15, fz, 0.30, 0.36, 0.30, ["f29e38"], ROOF, n=6, profile=[(0, 1.0), (1, 0.14)])

    # 3. 远端正殿后壁、高拱花窗、远景拱顶横梁与三阶王座高台（z = -15.5..-20.8）
    beveled_box(0.0, -0.1, -20.6, 18.8, 13.8, 1.4, "686775", STONE, 0.10, "7c7a86")
    # 后壁中轴三扇高拱尖窗（处于 y=5.8..10.6 人物头顶上方，保留角色头后纯石面低对比）
    for wx in (-5.0, 0.0, 5.0):
        arched_window(wx, 5.6, -19.85, 2.2, 4.9)
    # 后壁装饰壁柱（分隔三扇高窗，|x| = 2.6, 7.4）
    for px in (-2.6, 2.6):
        beveled_box(px, 0.8, -19.75, 0.95, 10.6, 0.65, "757380", STONE, 0.07, "959096")
    # 后壁两侧挂毯（x = ±6.8）
    for sx in (-6.6, 6.6):
        quad((sx - 0.7, 2.2, -19.82), (sx + 0.7, 2.2, -19.82), (sx + 0.7, 5.2, -19.82), (sx - 0.7, 5.2, -19.82), "7a303b", ROOF)
        quad((sx - 0.25, 2.5, -19.80), (sx + 0.25, 2.5, -19.80), (sx + 0.25, 4.9, -19.80), (sx - 0.25, 4.9, -19.80), "b4944a", ROOF)

    # 后方王座台阶高台与靠背石座（高度压低到 y <= 3.1，位于远景 z = -17.5..-19.4）
    beveled_box(0.0, 0.0, -17.8, 8.2, 0.42, 4.2, "767481", STONE, 0.06, "938f96")
    beveled_box(0.0, 0.40, -18.3, 5.8, 0.42, 2.9, "7f7d89", STONE, 0.06, "9d989c")
    # 高台上低对比石王座（不过亮不抢主视线）
    beveled_box(0.0, 0.82, -18.8, 1.55, 0.65, 1.15, "6c6876", STONE, 0.06, "85808b")
    beveled_box(0.0, 1.42, -19.18, 1.48, 1.65, 0.42, "656271", STONE, 0.06, "827e88")
    beveled_box(-0.70, 1.15, -18.75, 0.28, 0.55, 0.95, "767280", STONE, 0.04)
    beveled_box(0.70, 1.15, -18.75, 0.28, 0.55, 0.95, "767280", STONE, 0.04)

    # 仅在后厅上空（z <= -13.5, y >= 10.6）布置拱顶石梁，确保正视看到城堡穹顶而俯视轨道（z >= -4）畅通无阻
    for bz in (-14.5, -19.2):
        beveled_box(0.0, 10.6, bz, 17.6, 0.85, 1.15, "545261", STONE, 0.08, "686573")
    beveled_box(0.0, 11.4, -17.2, 18.8, 2.4, 7.6, "3c3b4a", STONE, 0.08, "4a4957")
    flush("02 • Hall Walls, Columns, Windows and Vault")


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


def verify_indoor_clearance():
    """检查原俯视降落（1.42 rad）与远程横移绝不撞屋顶/立柱，且石柱不遮挡双方视线。"""
    occluders = []
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        mesh.calc_loop_triangles()
        for face in mesh.loop_triangles:
            mat = mesh.materials[face.material_index]
            if int(mat.get("surface_kind", 0)) in (GROUND,):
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
                        raise RuntimeError(f"Indoor camera collision at prog={prog} cam={cam}")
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
                                    raise RuntimeError(f"Indoor column/wall occlusion at prog={prog} pan={pan} cam={cam} target={tgt}")
    print("INDOOR CLEARANCE CHECK PASSED")


if not export_only:
    build_indoor()
    verify_indoor_clearance()
    bpy.ops.object.camera_add(location=(0.0, -10.7, 3.85), rotation=(pi / 2.0 - 0.204, 0.0, 0.0))
    scene.camera = bpy.context.object
    scene.camera.data.lens = 22.5
    bpy.ops.object.light_add(type="SUN", rotation=(0.45, -0.65, -0.04))
    bpy.context.object.data.energy = 2.6
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "indoor.blend"), compress=True)
else:
    verify_indoor_clearance()

export_scene_to_bin(scene, OUT / "terrain.bin", "INDOOR")
