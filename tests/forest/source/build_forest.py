"""在 Blender 后台生成可编辑的森林林间空地背景，并导出为中间二进制网格。"""
from math import atan2, cos, exp, pi, sin, tan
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

OUT = HERE.parents[1] / ".runtime_saves" / "forest"
OUT.mkdir(parents=True, exist_ok=True)
rng = Random(7319)
u, pick = rng.uniform, rng.choice
export_only = "--export-only" in sys.argv
if not export_only:
    bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.resolution_x, scene.render.resolution_y = 960, 640
scene.render.resolution_percentage = 100

verts, faces, colors, palette = [], [], [], {}
# 材质类别与着色器一致：8–11 使用平滑法线，0–7 使用平面着色。
STONE, LEAF, GROUND, WATER, GRASS, FAR, ROOF, FALL = range(8)
CROWN, BOULDER, BARK, NEEDLES = range(8, 12)


def tri(a, b, c, color, kind=STONE):
    """按 Godot Y 向上坐标描述三角面，写入 Blender 时转为 Z 向上。"""
    i = len(verts)
    verts.extend((x, -z, y) for x, y, z in (a, b, c))
    faces.append((i, i + 1, i + 2))
    colors.append((color, kind))


def quad(a, b, c, d, color, kind=STONE):
    """固定剖分方向，保证重建与斜坡法线一致。"""
    tri(a, b, c, color, kind)
    tri(a, c, d, color, kind)


def flush(name):
    """按景深层提交独立网格对象，便于在 Blender 中分图层微调。"""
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


def hull(x, y, z, rx, h, rz, ramp, kind=STONE, n=7, rough=0.14, profile=None, lean=0.0):
    """用多层不等宽环构建远景树冠、土坡与小石块。"""
    prev = None
    angle = u(0.0, 6.28)
    radii = [u(1.0 - rough, 1.0 + rough) for _ in range(n)]
    for j, (t, radius) in enumerate(profile or [(0, 0.78), (0.26, 1.0), (0.72, 0.82), (1.0, 0.30)]):
        ring = []
        for i in range(n):
            a = angle + i * 2.0 * pi / n
            r = radius * radii[i]
            ring.append((x + rx * r * cos(a) + lean * t, y + h * (t + u(-rough, rough) * 0.24), z + rz * r * sin(a)))
        if prev:
            for i in range(n):
                tone = max(0, min(len(ramp) - 1, j - 1 + pick([0, 0, 0, -1, 1]) if rough else j - 1))
                quad(prev[i - 1], ring[i - 1], ring[i], prev[i], ramp[tone], kind)
        prev = ring
    for i in range(1, n - 1):
        tri(prev[0], prev[i + 1], prev[i], ramp[-1], kind)


def rounded(x, y, z, rx, h, rz, color, kind, lean_x=0.0, lean_z=0.0):
    """近景与中景使用的共享顶点有机曲面：树冠椭球、树干枝条、苔石与针叶簇。"""
    profile = {
        CROWN: [(0.06, 0.52), (0.20, 0.84), (0.42, 1.0), (0.64, 0.96), (0.83, 0.74), (0.96, 0.42)],
        BOULDER: [(0.10, 0.78), (0.34, 1.0), (0.63, 0.94), (0.85, 0.72), (0.96, 0.44)],
        BARK: [(0.02, 1.42), (0.14, 1.04), (0.42, 0.79), (0.72, 0.64), (0.97, 0.43)],
        NEEDLES: [(0.07, 0.80), (0.22, 1.0), (0.44, 0.72), (0.69, 0.40), (0.90, 0.15)],
    }[kind]
    sides = 14 if rx > 1.05 else 10
    if abs(x) > 12.5 or (rx < 0.48 and kind != BARK):
        sides, profile = 7, profile[::2]
    elif kind == NEEDLES or (kind == CROWN and z < -7.0):
        sides = 9
    phase = u(-pi, pi)
    slope = u(-0.16, 0.16) if kind == BOULDER else 0.05
    bottom = len(verts)
    verts.append((x, -z, y))
    for j, (t, r) in enumerate(profile):
        base = len(verts)
        for i in range(sides):
            a = (i + 0.35 * (j % 2)) * 2.0 * pi / sides
            radius = r * (1.0 + 0.08 * sin(3.0 * a + phase + t) + 0.05 * cos(5.0 * a - 2.0 * t))
            dx, dz = cos(a) * radius, sin(a) * radius
            lift = (slope * dx + 0.045 * sin(3.0 * a + phase) * r) * min(1.0, 5.0 * t, 5.0 * (1.0 - t))
            if kind == BARK:
                lift *= 0.18
                dx += 0.15 * sin(t * 5.5 + phase)
            verts.append((x + rx * dx + lean_x * t, -z - rz * dz - lean_z * t, y + h * (t + lift)))
        for i in range(sides):
            a, b = base + (i - 1) % sides, base + i
            if j == 0:
                faces.append((bottom, a, b))
            else:
                faces.extend([(a - sides, a, b), (a - sides, b, b - sides)])
    top = len(verts)
    verts.append((x + lean_x, -z - lean_z, y + h))
    for i in range(sides):
        faces.append((base + (i - 1) % sides, top, base + i))
    colors.extend([(color, kind)] * (2 * sides * len(profile)))


def fern_clump(x, y, z, scale=1.0, blades=6):
    """用放射状微弯叶弧构成林下蕨草，贴合地面又不遮挡人物脚底。"""
    greens = ["2b5c34", "3d7635", "558f38", "73a43e"]
    base_ang = u(0.0, 6.28)
    for k in range(blades):
        ang = base_ang + k * (2.0 * pi / blades) + u(-0.22, 0.22)
        reach = scale * u(0.32, 0.56)
        height = scale * u(0.24, 0.44)
        w = scale * u(0.075, 0.115)
        dx, dz = cos(ang), sin(ang)
        px, pz = -dz * w, dx * w
        mid_x, mid_y, mid_z = x + dx * reach * 0.55, y + height, z + dz * reach * 0.55
        tip_x, tip_y, tip_z = x + dx * reach, y + height * 0.58, z + dz * reach
        c_mid = pick(greens[:3])
        c_tip = pick(greens[1:])
        # 两段折面组成弧形蕨叶，正反面都保持自然色彩。
        quad((x - px * 0.45, y, z - pz * 0.45),
             (x + px * 0.45, y, z + pz * 0.45),
             (mid_x + px, mid_y, mid_z + pz),
             (mid_x - px, mid_y, mid_z - pz), c_mid, GRASS)
        tri((mid_x - px, mid_y, mid_z - pz),
            (mid_x + px, mid_y, mid_z + pz),
            (tip_x, tip_y, tip_z), c_tip, GRASS)


def woodland_pine(x, y, z, h, far=False):
    """深林针叶树：远景使用分层松塔剪影，中景使用圆润平滑针叶簇。"""
    if far:
        hull(x, y, z, h * 0.045, h * 0.65, h * 0.045, ["354247", "485250"], FAR, n=5, profile=[(0, 1), (1, 0.45)])
        ramp = ["25484c", "2d5a52", "3f7858", "5c9358"]
        for j in range(3):
            r = h * (0.24 - 0.04 * j)
            hull(x, y + h * (0.16 + 0.22 * j), z, r, h * 0.48, r, ramp[j:j + 2], FAR,
                 n=6, profile=[(0, 1), (0.82, 0.18), (1, 0.04)], rough=0.16)
        return
    rounded(x, y - 0.2, z, h * 0.055, h * 0.62, h * 0.055, "5c423b", BARK)
    for j, color in enumerate(["1f4d43", "286149", "397b50", "519252"]):
        r = h * (0.24 - 0.042 * j)
        rounded(x, y + h * (0.16 + 0.19 * j), z, r, h * 0.44, r, color, NEEDLES)


def hero_tree(x, y, z, h, inward_limit=4.4, trunk_tint="6c433e"):
    """近景主力阔叶古树：厚实盘根底座、分叉主干与错落叶簇，严格避让中央天窗。"""
    sign = 1.0 if x < 0 else -1.0  # 指向场地内侧为 +sign
    bend = -sign * 0.048 * h
    # 主干略微外倾，留出中央视野。
    rounded(x, y - 0.35, z, h * 0.088, h * 0.88, h * 0.082, trunk_tint, BARK, bend)
    # 宽厚低伏的盘根顺势没入苔土，再用苔藓和矮灌木柔化交界。
    for a_off in (-2.0, -0.55, 0.75, 2.1):
        ang = (0.0 if sign > 0 else pi) + a_off * 0.55
        rx_r = h * 0.056
        rounded(x + cos(ang) * h * 0.045, y - 0.20, z + sin(ang) * h * 0.045,
                rx_r, h * 0.11, rx_r, "5b3936", BARK,
                cos(ang) * h * 0.10, sin(ang) * h * 0.10)
    # 两根主力侧枝伸入树冠内部，防止转镜露出断截面。
    for side in (-1.0, 1.0):
        b_lean = side * h * 0.24 + bend * 0.6
        # 内侧枝梢控制在天窗之外。
        if sign * (x + b_lean) > -inward_limit:
            b_lean = (-inward_limit * sign - x) * 0.85
        rounded(x + bend * 0.42, y + h * 0.28, z, h * 0.044, h * 0.44, h * 0.042, "7c4c3c", BARK, b_lean, u(-0.15, 0.15))

    canopy_tints = ["3c7443", "4a8544", "5c973e", "6ca540"]
    for j in range(15):
        a = j * 2.38
        r = h * 0.31 * (1.0 - j / 16.0)
        cx = x + cos(a) * r + bend
        cz = z + sin(a) * r * 0.86
        cy = y + h * (0.48 + 0.028 * j) + u(-0.18, 0.22)
        s = h * u(0.155, 0.225)
        # 严格限制内侧叶冠边界，确保俯视与下降过程中两人头顶天窗完全通透。
        if abs(cx) - s * 0.92 < inward_limit and cz > -4.8:
            cx = (inward_limit + s * 0.92) * (-sign)
        tint = pick(canopy_tints)
        rounded(cx, cy, cz, s, s * 1.38, s * 0.92, tint, CROWN)
        if j < 9:
            sx = cx + 0.72 * s * cos(a)
            sz = cz + 0.68 * s * sin(a)
            ss = s * 0.56
            if abs(sx) - ss * 0.9 < inward_limit and sz > -4.8:
                sx = (inward_limit + ss * 0.9) * (-sign)
            rounded(sx, cy + u(-0.14, 0.24), sz, ss, ss * 1.46, ss * 0.88, tint, CROWN)
    # 树冠外缘下垂小叶丛，丰富古树剪影。
    state = rng.getstate()
    for off_z in (-0.35, 0.45):
        tx = x + bend - sign * h * 0.22
        rounded(tx, y + h * 0.44, z + off_z, h * 0.11, h * 0.21, h * 0.11, "447a39", CROWN)
    rng.setstate(state)


def distant_forest():
    """远景雾林与蜿蜒透光小径：封严两侧远景边缘并在正后方留出柔和弯曲的林间深处。"""
    # 1. 最远树海剪影（z=-58, z=-43），跨度覆盖 ±46 防止横移露白，中央窄鞍部形成透光天窗。
    for z_ring, count, center, depth, peak, ramp in [
        (-58.0, 56, 0.6, 7.4, 18.0, [["3a6661", "48786d"], ["568b76", "6ca081"], ["82b38c", "9ac49a"]]),
        (-43.0, 50, -0.4, 6.2, 13.8, [["2e5958", "3c6d64"], ["497e68", "5e926d"], ["6fa36c", "83b276"]]),
    ]:
        old = None
        for i in range(count):
            x = (i - (count - 1) / 2.0) * 1.85
            saddle = 1.0 - 0.70 * exp(-((x - center) / depth) ** 2)
            h = peak * (0.78 + 0.16 * sin(x * 0.34) + 0.08 * cos(x * 0.62) + u(-0.06, 0.06)) * saddle
            row = [
                (x, -1.5, z_ring + 8.0),
                (x + u(-1.4, 1.4), h * 0.45, z_ring + 5.0 + u(-1.1, 1.1)),
                (x + u(-0.9, 0.9), h * u(0.66, 0.88), z_ring + 2.2 + u(-0.9, 0.9)),
                (x, h, z_ring + u(-0.8, 0.8)),
            ]
            if old:
                for j in range(3):
                    tri(old[j], row[j], old[j + 1], pick(ramp[j]), FAR)
                    tri(row[j], row[j + 1], old[j + 1], pick(ramp[j]), FAR)
            old = row

    # 2. 远处蜿蜒微隆的林间小径（z=-14..-48），小径收窄并弯曲隐入雾林拐角，避免直坡感。
    rows = 12
    cols = 22
    grid = []
    for r in range(rows):
        t = r / (rows - 1)
        z = -14.0 - t * 34.0
        rise = 1.25 * (t ** 1.15)
        line = []
        for c in range(cols):
            u_x = (c / (cols - 1)) * 2.0 - 1.0
            x = u_x * 34.0
            path_cx = 1.45 * sin((z + 14.0) * 0.13)
            bank = 1.15 * (1.0 - exp(-((x - path_cx) / 2.3) ** 2))
            y = rise + bank * (0.35 + 0.65 * t)
            line.append((x, y, z))
        grid.append(line)
    for r in range(rows - 1):
        for c in range(cols - 1):
            mid_x = (grid[r][c][0] + grid[r][c + 1][0]) * 0.5
            mid_z = (grid[r][c][2] + grid[r + 1][c][2]) * 0.5
            path_cx = 1.45 * sin((mid_z + 14.0) * 0.13)
            is_path = abs(mid_x - path_cx) < 1.85
            col = "7c7752" if is_path else pick(["376246", "3e6a4a", "47744d"])
            quad(grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c], col, FAR)

    # 3. 多层纵深树干与中远景树冠（z=-17..-35），在弯道尽头轻度交错收口。
    for tier_z, min_x, max_x, count, h_min, h_max in [
        (-33.0, 2.2, 29.0, 44, 6.2, 11.8),
        (-24.0, 3.3, 25.0, 40, 5.4, 9.8),
        (-17.0, 3.8, 22.0, 34, 4.8, 8.6),
    ]:
        for i in range(count):
            side = -1.0 if i % 2 == 0 else 1.0
            x = side * u(min_x, max_x)
            if tier_z < -30.0 and i < 2:
                # 远处小径拐弯处留两棵淡雾背景树，形成自然纵深转折。
                x = -1.8 if i == 0 else 2.5
            z = tier_z + u(-1.8, 1.8)
            h = u(h_min, h_max)
            base_y = 1.1 * max(0.0, (-z - 14.0) / 34.0)
            if i % 3 == 0:
                woodland_pine(x, base_y - 0.2, z, h, far=True)
            else:
                hull(x, base_y - 0.3, z, h * 0.052, h * 0.84, h * 0.05, ["4e4347", "5e4f4b"], FAR,
                     n=6, rough=0.05, profile=[(0, 1.25), (0.5, 0.9), (1, 0.6)], lean=side * 0.25)
                for b in range(3):
                    cr = h * u(0.18, 0.28)
                    hull(x + u(-0.4, 0.4), base_y + h * (0.56 + 0.14 * b), z + u(-0.4, 0.4),
                         cr, cr * 1.1, cr * 0.9, ["2f5f53", "3e7654", "558d53"], LEAF, n=7, rough=0.16)
    flush("01 • Deep Forest Vista")


def clearing_and_woods():
    """林间空地地表、中景树根苔石、倒木、翼侧古树与林下蕨草。"""
    # 1. 连续林间地面网格（覆盖俯视与远程横移边缘，杜绝穿帮空洞）。
    gx_steps, gz_steps = 14, 10
    x_min, x_max = -28.0, 28.0
    z_min, z_max = -15.5, 12.0
    for iz in range(gz_steps):
        z0 = z_min + (z_max - z_min) * iz / gz_steps
        z1 = z_min + (z_max - z_min) * (iz + 1) / gz_steps
        for ix in range(gx_steps):
            x0 = x_min + (x_max - x_min) * ix / gx_steps
            x1 = x_min + (x_max - x_min) * (ix + 1) / gx_steps
            quad((x0, 0.0, z1), (x1, 0.0, z1), (x1, 0.0, z0), (x0, 0.0, z0), "5a843d", GROUND)

    # 2. 中景林缘针叶与阔叶混交（左右非对称错落，避免对称双松塔感）。
    rock_ramp = ["3c4852", "5a6366", "7c8177", "9ea189"]
    for side in (-1.0, 1.0):
        for i in range(13):
            x = side * (4.35 + i * 1.15 + u(-0.32, 0.32))
            z = u(-13.8, -6.4)
            h = u(4.4, 7.9)
            # 右侧靠内处混插阔叶幼木，左侧偏外保留高大针叶，形成自然不对称剪影。
            use_broadleaf = (side > 0 and i in (0, 2, 5)) or (side < 0 and i in (1, 4, 7))
            if use_broadleaf:
                rounded(x, -0.25, z, h * 0.055, h * 0.72, h * 0.052, "5c423b", BARK, -side * 0.25)
                for b in range(4):
                    cr = h * u(0.16, 0.23)
                    rounded(x + u(-0.55, 0.55), h * (0.48 + 0.10 * b), z + u(-0.45, 0.45),
                            cr, cr * 1.25, cr * 0.9, pick(["386d42", "497f43", "5e923f"]), CROWN)
            else:
                woodland_pine(x, -0.25, z, h, far=False)
            if i % 2 == 0:
                bs = u(0.95, 1.75)
                rounded(x + u(-0.5, 0.5), -0.35, z + 0.65, bs * 1.15, bs * 0.95, bs, pick(rock_ramp[1:3]), BOULDER, u(-0.25, 0.25))

    # 3. 两侧翼主力古树与外侧包边树（左右体量错开，留出中央 x ∈ [-4.4, +4.4] 天窗）。
    hero_tree(-7.75, 0.0, -1.90, 7.25, inward_limit=4.45, trunk_tint="6a423c")
    hero_tree(8.25, 0.0, -2.35, 7.95, inward_limit=4.50, trunk_tint="73483f")
    hero_tree(-10.55, 0.0, -5.35, 8.10, inward_limit=4.90)
    hero_tree(10.85, 0.0, -5.05, 8.35, inward_limit=4.90)
    # 俯视/远程边缘补强树干（仅在视野外翼，保证横移或俯视不露空地尽头）。
    for side in (-1.0, 1.0):
        rounded(side * 11.4, -0.3, 1.9, 0.56, 6.4, 0.54, "68403c", BARK, -side * 0.4)
        for j in range(5):
            rounded(side * (10.6 + u(-0.8, 0.9)), 4.0 + j * 0.65, 1.7 + u(-0.8, 0.8),
                    1.35, 1.65, 1.2, pick(["3c7443", "4b8444", "5e953f"]), CROWN)

    # 4. 中景左翼苔藓倒木，增加林间生活感与叙事细节。
    rounded(-6.1, 0.25, -5.0, 0.42, 0.46, 0.42, "65433b", BARK, lean_x=2.05, lean_z=0.45)
    rounded(-4.65, 0.18, -4.65, 0.34, 0.36, 0.34, "543833", BARK, lean_x=0.55, lean_z=0.2)
    for mx, mz, ms in [(-5.6, -4.9, 0.34), (-5.0, -4.7, 0.28), (-4.4, -4.5, 0.24)]:
        rounded(mx, 0.36, mz, ms * 1.2, ms * 0.72, ms, pick(["4c823b", "63973c"]), CROWN)

    # 5. 中景树根处苔石与低矮灌木簇（避开交战区 |x| < 4.3, z ∈ [-2.2, +2.0]）。
    for side in (-1.0, 1.0):
        for bx, bz, bs in [(4.95, -3.55, 0.95), (5.85, -5.10, 1.15), (6.75, -1.35, 0.76),
                           (5.45, 1.45, 0.68), (7.95, 1.65, 0.88)]:
            rounded(side * bx, -bs * 0.34, bz, bs * 1.15, bs * (0.98 + 0.1 * side), bs * 0.95,
                    pick(rock_ramp[1:3]), BOULDER, u(-0.22, 0.22))
        for i in range(11):
            bx = side * u(5.1, 11.2)
            bz = u(-6.2, 4.6)
            if abs(bx) < 5.0 and abs(bz) < 2.2:
                continue
            s = u(0.45, 0.98)
            for j in range(3):
                sc = s * (1.0 - 0.22 * j)
                rounded(bx + u(-0.45, 0.45), -0.14, bz + 0.34 * j, sc, sc * 1.25, sc * 0.88,
                        pick(["3f7440", "51863f", "66993d"]), CROWN)

    # 6. 林地碎石（保持中心脚下路线平滑清晰）。
    for i in range(90):
        x, z = u(-11.5, 11.5), u(-8.5, 5.2)
        if abs(z) < 1.25 and abs(x) < 4.5:
            continue
        s = u(0.06, 0.22)
        if abs(x) > 4.6 and i % 3 == 0:
            s *= 2.1
        if s > 0.18:
            rounded(x, -s * 0.24, z, s * 1.35, s * 0.85, s, pick(rock_ramp[1:3]), BOULDER)
        else:
            hull(x, -s * 0.22, z, s * 1.3, s * 0.8, s, rock_ramp, STONE, n=5, rough=0.25)
    flush("02 • Clearing and Wing Woods")

    # 7. 林下蕨草群、苔草与点缀野花（俯视与近景前景增加层次，留空双人脚底）。
    for i in range(160):
        x, z = u(-10.5, 10.5), u(-8.8, 5.6)
        if abs(z - 0.22 * sin(x * 0.55)) < 1.35 and abs(x) < 5.2:
            continue
        if abs(x) < 4.2 and abs(z) < 1.7:
            continue
        sc = u(0.75, 1.35) * (1.2 if z > 1.8 or abs(x) > 5.5 else 0.9)
        fern_clump(x, 0.0, z, scale=sc, blades=5 if i % 2 == 0 else 6)

    for i in range(950):
        x, z = u(-10.5, 10.5), u(-8.5, 5.8)
        if abs(z - 0.22 * sin(x * 0.55)) < 1.15 and abs(x) < 5.0:
            continue
        if abs(x) < 3.6 and abs(z) < 1.2:
            continue
        h = u(0.09, 0.34) * (1.35 if z > 1.8 else 1.0)
        for j in range(3):
            a = x + j * 0.085
            tri((a, 0.0, z), (a + 0.08, 0.0, z), (a + u(-0.12, 0.16), h * u(0.45, 1.0), z),
                pick(["366b38", "4d8236", "679c39", "86af42"]), GRASS)
        if i % 10 == 0:
            petal = pick(["f5f3cc", "d6cbff", "f4cc62", "fffce6"])
            for j in range(2):
                a = x + j * 0.12
                b = h * 0.88 + u(-0.06, 0.06)
                quad((a, b, z), (a + 0.085, b, z), (a + 0.085, b + 0.085, z), (a, b + 0.085, z), petal, GRASS)
    flush("03 • Woodland Ferns and Flora")


def _ray_tri_hit(orig, ray_dir, v0, v1, v2, max_t):
    """Möller-Trumbore 射线三角形求交，检测镜头与角色连线是否被遮挡。"""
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
    return 0.02 < t < max_t - 0.05


def verify_overhead_clearance():
    """校验俯视、下降中段、侧视与远程平移镜头均不会被树冠或岩石遮挡双方角色。"""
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
                pts.append((v.x, v.z, -v.y))  # Godot (x, y, z)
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
                targets = []
                x_spread = 4.0 if pan != 0.0 else 2.24
                z_list = (-1.6, 0.0, 1.6) if prog < 1.0 else (0.0,)
                for sx in (-x_spread, x_spread):
                    for tz in z_list:
                        for ty in (0.25, 1.15):
                            targets.append((sx, ty, tz))
                for tgt in targets:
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
                            raise RuntimeError(f"Forest occlusion detected at prog={prog} pan={pan} cam={cam} target={tgt} hit={pts}")
    print("FOREST CLEARANCE CHECK PASSED")


if not export_only:
    distant_forest()
    clearing_and_woods()
    verify_overhead_clearance()
    bpy.ops.object.camera_add(location=(0.0, -10.7, 3.85), rotation=(pi / 2.0 - 0.204, 0.0, 0.0))
    scene.camera = bpy.context.object
    scene.camera.data.lens = 22.5
    bpy.ops.object.light_add(type="SUN", rotation=(0.45, -0.65, -0.04))
    bpy.context.object.data.energy = 2.6
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "forest.blend"), compress=True)
else:
    verify_overhead_clearance()

export_scene_to_bin(scene, OUT / "terrain.bin", "FOREST")
