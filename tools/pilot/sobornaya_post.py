# Соборна площа — после сборки: тень (AO) в цвет вершин и экспорт glb для Godot.
# Тень считается вместе со зданием Обласної ради (если оно открыто в сцене): у фасада земля темнее.
import bpy, os, time

ROOT = os.environ.get("GAME_ROOT") or r"E:\AI_Workspace\01_PROJECTS\Active\Games\Game_01_UNTITLED"   # в облаке — GAME_ROOT
SRC = os.path.join(ROOT, "03_source_assets", "blender", "pilot")
GODOT = os.path.join(ROOT, "02_godot", "world", "pilot")
exec(compile(open(os.path.join(SRC, "oblrada_post.py"), encoding="utf-8").read(), "oblrada_post", "exec"), globals())

def export_square():
    os.makedirs(GODOT, exist_ok=True)
    for o in bpy.context.view_layer.objects: o.select_set(False)
    for nme in ("sobor_ground", "sobor_props"): bpy.data.objects[nme].select_set(True)
    path = os.path.join(GODOT, "sobornaya.glb")
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_texcoords=True,
              export_normals=True, export_materials="EXPORT", export_image_format="NONE", export_yup=True,
              export_animations=False, export_cameras=False, export_lights=False)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(export_colors=True, **kw)
    return path

def export_walk(step=0.5):
    """Поверхность для ходьбы: сетка высот по верху мощения (лучом сверху) — ступени и бордюры
    становятся пологими скатами между точками сетки (игрок не застревает на кромках)."""
    import json
    from mathutils import Vector
    LV = json.load(open(os.path.join(SRC, "sobornaya_levels.json"), encoding="utf-8"))
    ob = bpy.data.objects["sobor_ground"]
    dg = bpy.context.evaluated_depsgraph_get()
    obe = ob.evaluated_get(dg)
    mw = ob.matrix_world.inverted()
    # 09.12: площадь теперь до бордюров обеих улиц и вдоль боков здания до задних проездов
    s0, s1, d0, d1 = -12.5, 113.5, -55.5, LV["d1"] + step
    W = int(round((s1 - s0) / step)) + 1; H = int(round((d1 - d0) / step)) + 1
    hs = []
    miss = 0
    for j in range(H):
        d = d0 + j * step
        for i in range(W):
            s = s0 + i * step
            o = mw @ Vector((s, -d, 30.0)); dirv = (mw.to_3x3() @ Vector((0, 0, -1))).normalized()
            ok, loc, nrm, fi = obe.ray_cast(o, dirv)
            if ok and nrm.z > 0.3:
                hs.append(round((ob.matrix_world @ loc).z, 3))
            else:
                hs.append(None); miss += 1
    # промахи (за краем модели): высота соседа минус 15 см — скат к дороге/тротуару
    for j in range(H):
        for i in range(W):
            k = j * W + i
            if hs[k] is None:
                best = None
                for (di, dj) in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                    ii, jj = i + di, j + dj
                    if 0 <= ii < W and 0 <= jj < H and hs[jj * W + ii] is not None:
                        best = hs[jj * W + ii] if best is None else max(best, hs[jj * W + ii])
                hs[k] = (best - 0.15) if best is not None else -1.0
    out = {"s0": s0, "d0": d0, "step": step, "w": W, "h": H, "z": hs}
    path = os.path.join(GODOT, "sobornaya_walk.json")
    json.dump(out, open(path, "w", encoding="utf-8"), separators=(",", ":"))
    return {"walk": path, "w": W, "h": H, "miss": miss}

def run_post(samples=96, dist=1.6):
    t = time.time()
    out = {}
    for nme in ("sobor_ground", "sobor_props"):
        out[nme] = bake_ao_vcol(bpy.data.objects[nme], samples=samples, dist=dist)
    out["glb"] = export_square()
    out["walk"] = export_walk()
    out["sec"] = round(time.time() - t, 1)
    return out
