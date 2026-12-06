# Обласна рада — после сборки: UV2, запечка AO (Cycles, один рендер), сохранение, экспорт glb для Godot.
import bpy, time, os

ROOT = os.environ.get("GAME_ROOT") or r"E:\AI_Workspace\01_PROJECTS\Active\Games\Game_01_UNTITLED"   # в облаке — GAME_ROOT
SRC = os.path.join(ROOT, "03_source_assets", "blender", "pilot")
GODOT = os.path.join(ROOT, "02_godot", "world", "pilot")

def uv2(ob, min_area=0.12):
    """UV2 для запечённой тени: только крупные грани (стены, откосы, колонны, карнизы).
    Мелочь (сухарики, фаски) смотрит в белый угол атласа — им хватает тени экрана в игре."""
    import bmesh
    me = ob.data
    if 'UV2' not in me.uv_layers: me.uv_layers.new(name='UV2')
    bm = bmesh.new(); bm.from_mesh(me)
    for f in bm.faces: f.select_set(f.calc_area() >= min_area)
    bm.to_mesh(me); bm.free()
    me.uv_layers.active = me.uv_layers['UV2']
    for o in bpy.context.view_layer.objects: o.select_set(False)
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_mode(type='FACE')
    # каждая грань — свой остров (кольца карнизов вокруг здания иначе дают огромные пустые острова)
    bpy.ops.uv.lightmap_pack(PREF_CONTEXT='SEL_FACES', PREF_PACK_IN_ONE=True, PREF_NEW_UVLAYER=False, PREF_BOX_DIV=14, PREF_MARGIN_DIV=0.25)
    bpy.ops.object.mode_set(mode='OBJECT')
    bm = bmesh.new(); bm.from_mesh(me)
    lay = bm.loops.layers.uv['UV2']
    for f in bm.faces:
        if f.calc_area() < min_area:
            for l in f.loops: l[lay].uv = (0.9995, 0.9995)
    bm.to_mesh(me); bm.free()
    me.uv_layers.active = me.uv_layers['UVMap']

def bake_ao(ob, size=4096, samples=64, dist=2.5):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'GPU'; sc.cycles.samples = samples; sc.cycles.use_denoising = False
    sc.world = sc.world or bpy.data.worlds.new('World')
    sc.world.light_settings.distance = dist
    me = ob.data
    img = bpy.data.images.get('oblrada_ao')
    if img is None or img.size[0] != size:
        if img: bpy.data.images.remove(img)
        img = bpy.data.images.new('oblrada_ao', size, size, alpha=False)
    for m in me.materials:
        try: m.use_nodes = True
        except Exception: pass
        nt = m.node_tree
        for n in list(nt.nodes):
            if n.name.startswith('PREV_'): nt.nodes.remove(n)
        n = nt.nodes.get('BAKE_IMG') or nt.nodes.new('ShaderNodeTexImage')
        n.name = 'BAKE_IMG'; n.image = img; nt.nodes.active = n
    for o in bpy.context.view_layer.objects: o.select_set(False)
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    me.uv_layers.active = me.uv_layers['UV2']
    t = time.time()
    bpy.ops.object.bake(type='AO', margin=6, use_clear=True)
    me.uv_layers.active = me.uv_layers['UVMap']
    # белый угол для мелочи
    import numpy as np
    W = img.size[0]; a = np.empty(W * W * 4, dtype=np.float32); img.pixels.foreach_get(a); a = a.reshape(W, W, 4)
    a[W - 12:, W - 12:, :3] = 1.0
    img.pixels.foreach_set(a.ravel()); img.update()
    img.filepath_raw = os.path.join(SRC, 'oblrada_ao.png'); img.file_format = 'PNG'; img.save()
    return round(time.time() - t, 1)

def export():
    os.makedirs(GODOT, exist_ok=True)
    for o in bpy.context.view_layer.objects: o.select_set(False)
    names = ('oblrada_shell', 'oblrada_detail', 'oblrada_roof_top')
    for nme in names: bpy.data.objects[nme].select_set(True)
    path = os.path.join(GODOT, 'oblrada.glb')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_texcoords=True, export_normals=True, export_materials='EXPORT', export_image_format='NONE',
                              export_yup=True, export_animations=False, export_cameras=False, export_lights=False)
    return path

def bake_ao_vcol(ob, samples=128, dist=2.5):
    """Тень (AO) запекается в цвет вершин: R — тень, G — грязь от сборщика (потёки под окнами)."""
    import numpy as np
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'GPU'; sc.cycles.samples = samples; sc.cycles.use_denoising = False
    sc.world = sc.world or bpy.data.worlds.new('World')
    sc.world.light_settings.distance = dist
    me = ob.data
    if 'UV2' in me.uv_layers: me.uv_layers.remove(me.uv_layers['UV2'])
    if 'AO' in me.color_attributes: me.color_attributes.remove(me.color_attributes['AO'])
    ao = me.color_attributes.new('AO', 'FLOAT_COLOR', 'CORNER')
    me.color_attributes.active_color = ao
    for o in bpy.context.view_layer.objects: o.select_set(False)
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    t = time.time()
    bpy.ops.object.bake(type='AO', target='VERTEX_COLORS', use_clear=True)
    n = len(me.loops)
    a = np.empty(n * 4, dtype=np.float32); me.color_attributes['AO'].data.foreach_get('color', a)
    col = me.color_attributes['Col']
    c = np.empty(n * 4, dtype=np.float32); col.data.foreach_get('color', c)
    c = c.reshape(n, 4); c[:, 0] = a.reshape(n, 4)[:, 0]; c[:, 2] = 0.0; c[:, 3] = 1.0
    col.data.foreach_set('color', c.ravel())
    me.color_attributes.remove(me.color_attributes['AO'])
    me.color_attributes.active_color = me.color_attributes['Col']
    me.color_attributes.render_color_index = me.color_attributes.find('Col')
    return round(time.time() - t, 1), float(c[:, 0].mean()), float(c[:, 1].mean())

def export_v():
    os.makedirs(GODOT, exist_ok=True)
    for o in bpy.context.view_layer.objects: o.select_set(False)
    for nme in ('oblrada_shell', 'oblrada_detail', 'oblrada_roof_top'): bpy.data.objects[nme].select_set(True)
    path = os.path.join(GODOT, 'oblrada.glb')
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_texcoords=True,
              export_normals=True, export_materials='EXPORT', export_image_format='NONE', export_yup=True,
              export_animations=False, export_cameras=False, export_lights=False)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE', **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(export_colors=True, **kw)
    return path
