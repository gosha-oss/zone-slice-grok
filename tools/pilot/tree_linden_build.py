# Молодая липа для площадей пилота (~6.5 м): ствол, 5 скелетных ветвей, крона из карточек-веток
# (своя вырезка «Ветка липы», Z11). Нормали листвы — от центра кроны: крона освещается как объём.
# Запуск в Blender (MCP): строит коллекцию LindenYoung и экспортирует world/pilot/linden_young.glb.
import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix

ROOT = os.environ.get("GAME_ROOT") or r"E:\AI_Workspace\01_PROJECTS\Active\Games\Game_01_UNTITLED"   # в облаке — GAME_ROOT
GODOT = os.path.join(ROOT, "02_godot", "world", "pilot")
R = random.Random(1707)

def tube(bm, pts, radii, uvl, nseg=8, mat=0):
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = t.orthogonal().normalized(); b = t.cross(a)
        ring = [bm.verts.new(p + (a * math.cos(2 * math.pi * k / nseg) + b * math.sin(2 * math.pi * k / nseg)) * radii[i]) for k in range(nseg)]
        rings.append(ring)
    L = 0.0
    for i in range(len(rings) - 1):
        L1 = L + (pts[i + 1] - pts[i]).length
        for k in range(nseg):
            k2 = (k + 1) % nseg
            f = bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
            f.material_index = mat; f.smooth = True
            for loop, uv in zip(f.loops, ((k / nseg, L), ((k + 1) / nseg, L), ((k + 1) / nseg, L1), (k / nseg, L1))):
                loop[uvl].uv = (uv[0] * 0.6, uv[1] * 0.9)
        L = L1
    return rings

def build():
    me = bpy.data.meshes.new("linden_young")
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap")
    # ствол с лёгким изгибом
    tp = [Vector((0, 0, 0)), Vector((0.03, 0.01, 0.9)), Vector((0.05, -0.02, 1.8)), Vector((0.03, 0.0, 2.6))]
    tube(bm, tp, [0.11, 0.09, 0.08, 0.07], uvl, nseg=10)
    # скелетные ветви
    tips = []
    for k in range(5):
        az = 2 * math.pi * k / 5 + R.uniform(-0.3, 0.3)
        tilt = math.radians(R.uniform(28, 48))
        base = tp[-1] + Vector((0, 0, R.uniform(-0.35, 0.05)))
        d = Vector((math.cos(az) * math.sin(tilt), math.sin(az) * math.sin(tilt), math.cos(tilt)))
        L = R.uniform(2.2, 2.9)
        mid = base + d * L * 0.5 + Vector((0, 0, 0.15))
        tip = base + d * L + Vector((0, 0, 0.25))
        tube(bm, [base, mid, tip], [0.05, 0.035, 0.012], uvl, nseg=6)
        tips.append((base, mid, tip))
    tube(bm, [tp[-1], tp[-1] + Vector((0, 0, 1.4)), tp[-1] + Vector((0.05, 0, 2.9))], [0.06, 0.035, 0.01], uvl, nseg=6)
    tips.append((tp[-1], tp[-1] + Vector((0, 0, 1.4)), tp[-1] + Vector((0.05, 0, 2.9))))
    # крона из карточек
    C = Vector((0, 0, 4.25)); RX, RZ = 1.85, 1.75
    leaf_faces = []
    n = 0
    while n < 150:
        b0, b1, b2 = R.choice(tips)
        t = R.uniform(0.25, 1.0)
        p = (b0 * (1 - t) + b1 * t) if t < 0.5 else (b1 * (2 - 2 * t) + b2 * (2 * t - 1))
        p = p + Vector((R.gauss(0, 0.35), R.gauss(0, 0.35), R.gauss(0, 0.3)))
        q = p - C
        e = (q.x / RX) ** 2 + (q.y / RX) ** 2 + (q.z / RZ) ** 2
        if e > 1.0 or p.z < 2.7:
            continue
        out = Vector((q.x, q.y, q.z * 0.6 + 0.35)).normalized()
        if out.length < 0.1: out = Vector((0, 0, 1))
        roll = R.uniform(0, 2 * math.pi)
        side = out.orthogonal().normalized()
        side = Matrix.Rotation(roll, 3, out) @ side
        s = R.uniform(0.55, 0.85)
        bl = p - side * s * 0.5; br = p + side * s * 0.5
        tl = bl + out * s; tr = br + out * s
        vs = [bm.verts.new(v) for v in (bl, br, tr, tl)]
        f = bm.faces.new(vs); f.material_index = 1; f.smooth = True
        for loop, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uvl].uv = uv
        leaf_faces.append(f)
        n += 1
    bm.to_mesh(me); bm.free()
    for nm, col in (("tree_bark", (0.35, 0.3, 0.25, 1)), ("tree_leaf", (0.3, 0.5, 0.2, 1))):
        m = bpy.data.materials.get(nm) or bpy.data.materials.new(nm); m.diffuse_color = col; me.materials.append(m)
    # нормали листвы — от центра кроны (объёмный свет), ствол — свои
    me.update()
    lp = [None] * len(me.loops)
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            if poly.material_index == 1:
                nn = (v - C); nn = Vector((nn.x / RX, nn.y / RX, nn.z / RZ)).normalized()
                lp[li] = (nn * 0.8 + poly.normal * 0.2).normalized()
            else:
                lp[li] = None
    base = [tuple(cn.vector) for cn in me.corner_normals] if hasattr(me, "corner_normals") else [(0.0, 0.0, 0.0)] * len(me.loops)
    me.normals_split_custom_set([tuple(x) if x is not None else base[i] for i, x in enumerate(lp)])
    ob = bpy.data.objects.new("linden_young", me)
    return ob

def run():
    coll = bpy.data.collections.get("LindenYoung")
    if coll:
        for o in list(coll.objects): bpy.data.objects.remove(o, do_unlink=True)
    else:
        coll = bpy.data.collections.new("LindenYoung"); bpy.context.scene.collection.children.link(coll)
    ob = build(); coll.objects.link(ob)
    ob.location = (50.0, 10.0, 0.0)          # в сцене — рядом с площадью, в файл — от нуля
    for o in bpy.context.view_layer.objects: o.select_set(False)
    ob.select_set(True)
    loc = ob.location.copy(); ob.location = (0, 0, 0)
    path = os.path.join(GODOT, "linden_young.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_texcoords=True,
                              export_normals=True, export_materials="EXPORT", export_image_format="NONE", export_yup=True,
                              export_animations=False, export_cameras=False, export_lights=False)
    ob.location = loc
    return {"faces": len(ob.data.polygons), "glb": path}

if __name__ == "__linden__":
    RESULT = run()
