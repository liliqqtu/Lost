"""在 Blender 后台创建可编辑的山谷，向 Godot 传递三角形、面法线和调色板。"""
from pathlib import Path
from math import sin, cos, pi, exp
from random import Random
import bpy
import struct
import sys

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / ".runtime_saves" / "valley"
OUT.mkdir(parents=True, exist_ok=True)
rng = Random(5128)
u, pick = rng.uniform, rng.choice
export_only = "--export-only" in sys.argv
if not export_only:
    bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.resolution_x, scene.render.resolution_y = 960, 640
scene.render.resolution_percentage = 100
verts, faces, colors, palette = [], [], [], {}
STONE, LEAF, GROUND, WATER, GRASS, FAR, ROOF, FALL = range(8)
CROWN, BOULDER, BARK, NEEDLES = range(8,12)


def tri(a, b, c, color, kind=STONE):
    """按 Godot 的 Y 向上坐标描述三角面，写入 Blender 时转成 Z 向上。"""
    i = len(verts)
    verts.extend((x, -z, y) for x, y, z in (a, b, c))
    faces.append((i, i+1, i+2))
    colors.append((color, kind))


def quad(a, b, c, d, color, kind=STONE):
    """固定剖分方向，保证重建时不改变边缘。"""
    tri(a, b, c, color, kind)
    tri(a, c, d, color, kind)


def flush(name):
    """每层独立网格，Blender 中可按名称隐藏和调整。"""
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
            mat.diffuse_color = [pow(b / 255, 2.2) for b in bytes.fromhex(color)] + [1.0]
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


def hull(x, y, z, rx, h, rz, ramp, kind=STONE, n=7, rough=.15, profile=None, lean=0):
    """用不等高的环构造岩壁、树冠和塔楼，沿高度分配面色。"""
    prev = None
    angle = u(0, 6.28)
    radii = [u(1-rough, 1+rough) for i in range(n)]
    for j, (t, radius) in enumerate(profile or [(0,.76),(.24,1),(.73,.84),(1,.32)]):
        ring = []
        for i in range(n):
            a = angle + i * 2 * pi / n
            r = radius * radii[i]
            ring.append((x+rx*r*cos(a)+lean*t, y+h*(t+u(-rough,rough)*.27), z+rz*r*sin(a)))
        if prev:
            for i in range(n):
                tone = max(0, min(len(ramp)-1, j-1+pick([0,0,0,0,-1,1]) if rough else j-1))
                quad(prev[i-1], ring[i-1], ring[i], prev[i], ramp[tone], kind)
        prev = ring
    for i in range(1, n-1):
        tri(prev[0], prev[i+1], prev[i], ramp[-1], kind)


def ridge(z, count, center, depth, peak, tint):
    """连续山脊与破碎雪线。中央鞍部为角色留下负空间。"""
    old = None
    for i in range(count):
        x = (i-count/2)*2.2
        h = peak * (.76+.18*sin(x*.23)+.10*cos(x*.43)+u(-.09,.09))
        h *= 1-.63*exp(-((x-center)/depth)**2)
        row = [(x,-2,z+11), (x+u(-2,2),h*.46,z+7+u(-2,2)),
               (x+u(-1,1),h*u(.62,.88),z+3+u(-2,2)), (x,h,z+u(-1,1))]
        if old:
            for j in range(3):
                tri(old[j],row[j],old[j+1],pick(tint[j]),FAR)
                tri(row[j],row[j+1],old[j+1],pick(tint[j]),FAR)
        old = row


def pine(x,y,z,h,far=False):
    """松树使用分层轮廓，远处减少枝层。"""
    if not far:
        hull(x,y,z,h*.04,h*.76,h*.04,["493549","685045"],n=5,profile=[(0,1),(1,.44)])
    ramp = ["244452","245550","408062","69a55a"]
    for j in range(2 if far else 3):
        r = h*(.225-.038*j)
        hull(x,y+h*(.14+.21*j),z,r,h*.54,r, ramp[j:j+2],FAR if far else LEAF,
             n=5 if far else 7,profile=[(0,1),(.84,.17),(1,.04)],rough=.18)


def rounded(x,y,z,rx,h,rz,color,kind,lean=0):
    """环间共享顶点，围绕不规则轴线收口。仅大轮廓需要较高细分。"""
    profile = {
        CROWN: [(.06,.5),(.19,.82),(.39,1),(.61,.97),(.82,.76),(.95,.43)],
        BOULDER: [(.11,.76),(.35,1),(.64,.95),(.86,.74),(.96,.46)],
        BARK: [(.035,1.35),(.15,1),(.44,.78),(.72,.65),(.97,.45)],
        NEEDLES: [(.07,.79),(.2,1),(.41,.73),(.67,.40),(.88,.16)],
    }[kind]
    sides = 14 if rx > 1.0 else 10
    if abs(x) > 11 or (rx < .49 and kind != BARK):
        sides, profile = 7, profile[::2]
    elif kind == NEEDLES or (kind == CROWN and z < -5):
        sides = 9
    phase = u(-pi,pi)
    slope = u(-.17,.17) if kind == BOULDER else .055
    bottom = len(verts)
    verts.append((x,-z,y))
    for j,(t,r) in enumerate(profile):
        base = len(verts)
        for i in range(sides):
            a = (i + .35*(j%2))*2*pi/sides
            radius = r*(1 + .08*sin(3*a+phase+t) + .05*cos(5*a-2*t))
            dx, dz = cos(a)*radius, sin(a)*radius
            lift = (slope*dx + .045*sin(3*a+phase)*r) * min(1,5*t,5*(1-t))
            if kind == BARK:
                lift *= .18
                dx += .18*sin(t*6+phase)
            verts.append((x + rx*dx + lean*t, -z - rz*dz, y + h*(t+lift)))
        for i in range(sides):
            a, b = base + (i-1)%sides, base + i
            if j == 0:
                faces.append((bottom,a,b))
            else:
                faces.extend([(a-sides,a,b),(a-sides,b,b-sides)])
    top = len(verts)
    verts.append((x+lean,-z,y+h))
    for i in range(sides):
        faces.append((base+(i-1)%sides,top,base+i))
    colors.extend([(color,kind)] * (2*sides*len(profile)))


def tree(x,y,z,h):
    """弯曲枝干上错落布置主叶团，较小的边缘叶簇打破整齐的球形轮廓。"""
    bend = -.05*h if x > 0 else .05*h
    rounded(x,y-.32,z,h*.072,h*.91,h*.065,"754949",BARK,bend)
    for side in (-1,1):
        # 枝梢伸进叶团，避免转镜或叶片摆动时露出悬空断面。
        rounded(x+bend*.4,y+h*.24,z,h*.038,h*.49,h*.039,"845342",BARK,side*h*.265+bend*.58)
    for j in range(13):
        a = j*2.4
        r = h*.32*(1-j/14)
        cx, cz = x+cos(a)*r+bend, z+sin(a)*r
        cy = y+h*(.45+.031*j)+u(-.22,.24)
        s = h*u(.165,.245)
        tint = pick(["599041","46844d","6d9e3e","548b43"])
        rounded(cx,cy,cz,s,s*1.52,s*.92,tint,CROWN)
        if j < 8:
            rounded(cx+.77*s*cos(a),cy+u(-.17,.28),cz+.74*s*sin(a),s*.54,s*.86,s*.50,tint,CROWN)
    state = rng.getstate()
    for side in (-1,1):
        rounded(x+bend+side*h*.236,y+h*.429,z+.19,
                h*.119,h*.206,h*.127,"508339",CROWN)
    rng.setstate(state)


def tower(x,y,z,h,r):
    """远端山口的浅色石塔、锥顶、拱窗和旗帜。"""
    hull(x,y,z,r,h,r,["70657a","d2baa1","ffdfa7"],ROOF,10,0,[(0,1.17),(.18,1),(.92,1),(1,1.15)])
    hull(x,y+h,z,r*1.33,r*2.65,r*1.33,["474368","64588b"],ROOF,10,0,[(0,1),(.8,.2),(1,.02)])
    for j in range(8):
        a = j*pi/4
        hull(x+cos(a)*r,y+h*.60,z+sin(a)*r,.15*r,.55*r,.15*r,["42394e"],ROOF,4,0,[(0,1),(1,.77)])
    top = y+h+2.5*r
    hull(x,top,z,.037,1.1,.037,["714149"],n=4)
    tri((x,top+1,z),(x+1.4,top+.79,z),(x,top+.58,z),"d04a3e",LEAF)


def landscape():
    """山体、城堡、远岸松林、岩壁与小瀑布。"""
    ridge(-82,94,4,17,23,[["597eaa","688bb3"],["7398bd","96bace"],["b9d7dc","eef3df","91b2c6"]])
    ridge(-54,68,-4,13,13,[["3a6a8c","396582"],["4b7e99","679baf"],["78a9b5","6d92af"]])
    flush("01 • Snowline")
    stones = ["45465d","71677a","a18a83","9faf64"]
    for i in range(30):
        x = i*2.2-32
        y = 1.3+6.9*(1-exp(-((x+4)/13)**2))+sin(x*.6)+u(-1,1)
        hull(x,-4,-30,4,y+4,5,["344762","475677","497568","739552"],n=8)
        for j in range(4):
            pine(x+u(-1,1),y-.8,-30+u(-2,2),u(1.2,3.8),True)
    for i in range(90):
        x = u(-24,24)
        y = .37+1.65*abs(sin(x*.2))
        z = -18+sin(x*.34)*2
        hull(x,-3,z,2,3+y,2,["3a5864","4a7768","7e9a53"],n=5,profile=[(0,1),(.9,.86),(1,.55)])
        pine(x,y-.45,z,u(1.0,3.1),True)
    for x,h,r in [(-15,4.5,1.05),(-12,7,1.38),(-10,4,1),(-8,3,.73)]:
        hull(x,-1,-25,2.5,6.0,3,stones)
        tower(x,4.6,-25,h,r)
    flush("02 • High pass")
    for i in range(19):
        x = u(5,19)
        y = 1.5+3.2*min(1,(x-5)/5)+u(-1,1)
        z = -13.5+u(-.7,.7)
        hull(x,-2,z,1.7,y+2,2.0,stones,profile=[(0,1),(.35,1),(.83,.78),(.98,.85),(1,.7)])
        pine(x,y-.2,z,u(1.6,4.0))
    for x,w,h in [(4.5,.73,3.4),(5.28,.42,3.4),(4.23,.17,3.24)]:
        quad((x,-.77,-10.3),(x+w,-.77,-10.3),(x+w,h,-11.25),(x,h,-11.25),"b2ebea",FALL)
    for i in range(60):
        x = u(-19,19)
        z = -13+sin(x*.46)*1.2
        if 7 < x < 11:
            continue
        if 3 < x < 7:
            x += 4
        hull(x,-2,z,1.15,u(1.3,2.5),1.55,["3a5a64","779559","adc755"],n=5)
        if i%3 == 0:
            pine(x,-.14,z,u(1.7,3.2))
    quad((-32,-.73,1),(32,-.73,1),(32,-.73,-29),(-32,-.73,-29),"40b6bc",WATER)
    # 瀑布上沿的石台与两侧岩柱，保留后续树林布局的随机序列。
    state = rng.getstate()
    hull(5,-2,-13.45,2.1,5.46,2.25,stones,n=9,rough=.04,profile=[(0,1),(.55,.87),(.97,.91),(1,.94)])
    hull(3.77,-1,-11.37,.63,4.47,.68,stones,n=7)
    hull(6.14,-1,-11.37,.59,4.8,.67,stones,n=7)
    rng.setstate(state)
    flush("03 • River and falls")


def meadow():
    """连续的近景交战面。草道边缘散布碎石、积水和花丛。"""
    quad((-22,0,8),(22,0,8),(22,0,-6),(-22,0,-6),"99bc4b",GROUND)
    rock = ["3c4658","656072","978e83","c5b099"]
    for side in (-1,1):
        # 两岸逐级升高，外侧留出远程镜头的转动余量。
        for i in range(15):
            x = side*(5.55+i*.69+u(-.27,.27)) + (.88 if side > 0 else 0)
            z = u(-8.7,-4.9)
            h = max(1.4,(abs(x)-4)*.47+u(.65,1.45))
            rounded(x,-.88,z,u(1.32,2.24),h,1.69,pick(rock[1:3]),BOULDER,u(-.42,.42))
            height = u(3.1,5.6)
            for j,color in enumerate(["20534c","276750","40835a"]):
                r = height*(.235-.036*j)
                rounded(x,h-1.3+j*height*.21,z,r,height*.63,r,color,NEEDLES)
        tree(side*8.24,0,-2.15,6.65 if side > 0 else 6.15)
        tree(side*10.2,0,-5.5,7.2)
        for i in range(10):
            x, z = side*u(6.1,10.7), u(-4.8,.32)
            s = u(.48,1.1)
            for j in range(3):
                scale = s*(1-.23*j)
                rounded(x+u(-.61,.61),-.15,z+.38*j,scale,scale*1.34,
                        scale*.86,pick(["497e46","659543","75a23b"]),CROWN)
        for x,z,s in [(5.46,-3.6,1.03),(4.51,-4.42,.58),(6.67,-1.6,.72),(6.14,1.15,.5)]:
            rounded(side*x,-s*.41,z,s*1.08,s*(1.19+side*.14),s,pick(rock[1:3]),BOULDER,u(-.28,.28))
    for i in range(120):
        x,z = u(-10,10),u(-5.7,4.4)
        s = u(.045,.21)
        if abs(z) < 1.1:
            s *= .37
        elif abs(x) > 4.4 and i%3==0:
            s *= 3.1
        if s > .16:
            rounded(x,-s*.27,z,s*1.5,s,s,pick(rock[1:3]),BOULDER)
        else:
            hull(x,-s*.27,z,s*1.5,s,s,rock,n=5,rough=.29)
    # 在石缝与树根处布置低灌木，避免岩石连成一排。保持花草层的随机布局独立。
    state = rng.getstate()
    for x,z,s in [(-7.0,-.52,.79),(-5.05,-2.6,.51),(-4.3,-5.2,.71),
                  (7.61,-1.6,.78),(5.84,-2.32,.46),(5.12,-4.64,.91)]:
        for j in range(6):
            a = j*2.4
            r = s*(.66-j*.059)
            rounded(x+.75*s*cos(a),-.13,z+.54*s*sin(a),r,r*u(1.3,2.1),r,
                    pick(["5d9240","83a33a","497b4a"]),CROWN)
    rng.setstate(state)
    flush("04 • Trail and grove")
    for i in range(1450):
        x,z = u(-9,9),u(-5.85,4.6)
        if abs(z-.28*sin(x)) < 1.05 or (abs(x)<2 and z<0 and rng.random()<.5):
            continue
        h = u(.09,.39) * (1.45 if z>1.4 else 1)
        for j in range(3):
            a = x+j*.09
            tri((a,0,z),(a+.085,0,z),(a+u(-.13,.20),h*u(.42,1),z),
                pick(["517b3c","719831","92b638","d3dd51","a2bf44"]),GRASS)
        if i%8==0:
            color = pick(["f7b141","fff4bf","fffde0","f98848","c4a4fc"])
            for j in range(3):
                a = x+j*.13
                b = h*.87+u(-.08,.08)
                quad((a,b,z),(a+.094,b,z),(a+.094,b+.095,z),(a,b+.095,z),color,GRASS)
    flush("05 • Wildflowers")


def export():
    """将 Blender 生成的网格和材质导出为紧凑的中间文件，由 Godot 打包。"""
    points, normals, rgba = bytearray(), bytearray(), bytearray()
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        normal_matrix = obj.matrix_world.to_3x3().inverted().transposed()
        mesh.calc_loop_triangles()
        for face in mesh.loop_triangles:
            mat = mesh.materials[face.material_index]
            rgb = [max(0, c)**(1/2.2) for c in mat.diffuse_color[:3]]
            for k in reversed(face.vertices):
                # 近景网格共享顶点法线，远景和建筑仍保留原来的硬边。
                normal = mesh.vertices[k].normal if face.use_smooth else face.normal
                n = (normal_matrix @ normal).normalized()
                v = obj.matrix_world @ mesh.vertices[k].co
                points.extend(struct.pack("<3f",v.x,v.z,-v.y))
                normals.extend(struct.pack("<3f",n.x,n.z,-n.y))
                rgba.extend(struct.pack("<4f",*rgb,mat["surface_kind"]/255))
    (OUT / "terrain.bin").write_bytes(points+normals+rgba)
    print("VALLEY TRIANGLES",len(points)//36)


if not export_only:
    landscape()
    meadow()
    bpy.ops.object.camera_add(location=(0,-10.7,3.85),rotation=(pi/2-.204,0,0))
    scene.camera = bpy.context.object
    scene.camera.data.lens = 22.5
    bpy.ops.object.light_add(type='SUN',rotation=(.45,-.65,-.04))
    bpy.context.object.data.energy = 2.6
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "valley.blend"),compress=True)
export()
