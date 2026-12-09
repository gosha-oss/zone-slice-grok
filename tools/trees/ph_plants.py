"""Растения-фотосканы Poly Haven (CC0) → модели для площади: world/plants/<имя>.glb + textures/pilot/scan_<имя>_*.

Каждый вариант растения — отдельный узел с именем варианта, стоит в начале координат (корень — в 0, высота — вверх).
Тяжёлые варианты (одуванчики с цветами, 23 тыс. треугольников) упрощаются до ~4 тыс. Текстура: цвет + альфа
(вырезка листа) в одну PNG RGBA, нормали OpenGL, шероховатость из ARM.

    /home/claude/bpyenv/bin/python tools/trees/ph_plants.py <папка mdl>     (модели, Blender)
    python3 tools/trees/ph_plants_tex.py <папка mdl>                         (текстуры)
"""
import bpy, os, sys
import numpy as np

SRC = sys.argv[-1]
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
MAX_TRIS = 4000

for name in ["grass_bermuda_01", "dandelion_01", "shrub_sorrel_01", "weed_plant_02"]:
    d = os.path.join(SRC, name)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    g = [f for f in os.listdir(d) if f.endswith(".gltf")][0]
    bpy.ops.import_scene.gltf(filepath=os.path.join(d, g))
    out = []
    for o in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        o.parent = None
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        me = o.data
        ntri = sum(len(p.vertices) - 2 for p in me.polygons)
        if ntri > MAX_TRIS:
            m = o.modifiers.new("dec", "DECIMATE")
            m.ratio = MAX_TRIS / ntri
            m.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier="dec")
        vs = np.array([v.co[:] for v in me.vertices])
        lo, hi = vs.min(0), vs.max(0)
        base = np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]])
        for v in me.vertices:
            v.co = (v.co[0] - base[0], v.co[1] - base[1], v.co[2] - base[2])
        o.location = (0, 0, 0)
        nm = o.name.replace(name + "_", "").replace("_LOD0", "")
        o.name = nm
        me.name = nm
        out.append((nm, sum(len(p.vertices) - 2 for p in me.polygons), tuple(round(x, 3) for x in (hi - lo))))
    path = os.path.join(ROOT, "world", "plants", name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_materials="NONE", export_yup=True,
                              export_apply=True, export_texcoords=True, export_normals=True)
    print(name, path, out)
