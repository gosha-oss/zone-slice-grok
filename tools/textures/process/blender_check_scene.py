# -*- coding: utf-8 -*-
"""Пробная сцена текстур в Blender 5.2 (запуск из Blender: Scripting → Run, в НОВОМ файле).
Читает 03_source_assets\\textures\\02_processed\\materials.json и создаёт:
  * материалы TX_<ID> (и TX_<ID>_p<N> для кусков наборов): цвет, нормали (OpenGL), ORM (AO умножается в цвет на 60 %,
    G → шероховатость, B → металл), прозрачность для вырезок/наклеек;
    плитки — по координатам объекта (= мира, если у объекта нет поворота/масштаба) с BOX-проекцией и масштабом 1/metres;
    серые B08/B10/G03… — вариант с покраской: albedo = mix(grey, grey * rgb/0.75, tintmask);
  * доску материалов (вертикальные панели 2×2 м, ортокамера cam_board).
Двор с домами из рендеров 04.12 строился вручную в той же логике (функции box/quad ниже); итоговый файл —
03_source_assets\\blender\\textures_check_2026-12-04.blend. Не больше одного рендера за раз.
Важно: в русской сборке Blender имена узлов переведены — узлы искать по типу (BSDF_PRINCIPLED), не по имени."""
import bpy, json, os, math
from mathutils import Vector

ROOT = r"E:\AI_Workspace\01_PROJECTS\Active\Games\Game_01_UNTITLED\03_source_assets\textures\02_processed"
MATS = {m['id']: m for m in json.load(open(os.path.join(ROOT, 'materials.json'), encoding='utf-8'))}

def img(rel, noncolor=False):
    p = os.path.join(ROOT, rel.replace('/', '\\'))
    im = bpy.data.images.load(p, check_existing=True)
    if noncolor: im.colorspace_settings.name = 'Non-Color'
    return im

def make_mat(name, color, normal=None, orm=None, metres=None, alpha=False, coords='OBJECT', tint=None, tintmask=None, repeat=False):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); N = nt.nodes; L = nt.links
    out = N.new('ShaderNodeOutputMaterial'); bs = N.new('ShaderNodeBsdfPrincipled')
    L.new(bs.outputs['BSDF'], out.inputs['Surface'])
    tc = N.new('ShaderNodeTexCoord'); mp = N.new('ShaderNodeMapping')
    if coords == 'OBJECT':
        L.new(tc.outputs['Object'], mp.inputs['Vector']); s = 1.0 / (metres or 1.0); mp.inputs['Scale'].default_value = (s, s, s)
    else:
        L.new(tc.outputs['UV'], mp.inputs['Vector'])
    def tex(image):
        t = N.new('ShaderNodeTexImage'); t.image = image
        if coords == 'OBJECT': t.projection = 'BOX'; t.projection_blend = 0.15
        else: t.extension = 'REPEAT' if (repeat or not alpha) else 'CLIP'
        L.new(mp.outputs['Vector'], t.inputs['Vector']); return t
    c = tex(img(color)); base = c.outputs['Color']
    if tint is not None:
        tm = tex(img(tintmask, True))
        mul = N.new('ShaderNodeMix'); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs['Factor'].default_value = 1.0
        L.new(base, mul.inputs['A']); mul.inputs['B'].default_value = (tint[0] / 0.75, tint[1] / 0.75, tint[2] / 0.75, 1)
        mx = N.new('ShaderNodeMix'); mx.data_type = 'RGBA'
        L.new(tm.outputs['Color'], mx.inputs['Factor']); L.new(base, mx.inputs['A']); L.new(mul.outputs['Result'], mx.inputs['B'])
        base = mx.outputs['Result']
    if orm:
        o = tex(img(orm, True)); sp = N.new('ShaderNodeSeparateColor'); L.new(o.outputs['Color'], sp.inputs['Color'])
        L.new(sp.outputs['Green'], bs.inputs['Roughness']); L.new(sp.outputs['Blue'], bs.inputs['Metallic'])
        inv = N.new('ShaderNodeMath'); inv.operation = 'SUBTRACT'; inv.inputs[0].default_value = 1.0; L.new(sp.outputs['Red'], inv.inputs[1])
        k = N.new('ShaderNodeMath'); k.operation = 'MULTIPLY'; k.inputs[1].default_value = 0.6; L.new(inv.outputs[0], k.inputs[0])
        ao = N.new('ShaderNodeMix'); ao.data_type = 'RGBA'; ao.blend_type = 'MULTIPLY'
        L.new(k.outputs[0], ao.inputs['Factor']); L.new(base, ao.inputs['A']); ao.inputs['B'].default_value = (0, 0, 0, 1)
        base = ao.outputs['Result']
    L.new(base, bs.inputs['Base Color'])
    if normal:
        n = tex(img(normal, True)); nm = N.new('ShaderNodeNormalMap')
        L.new(n.outputs['Color'], nm.inputs['Color']); L.new(nm.outputs['Normal'], bs.inputs['Normal'])
    if alpha:
        L.new(c.outputs['Alpha'], bs.inputs['Alpha'])
        try: m.surface_render_method = 'DITHERED'
        except Exception: m.blend_method = 'HASHED'
    return m

def build_materials():
    for k, e in MATS.items():
        if e['color']:
            make_mat('TX_' + k, e['color'], e['normal'], e['orm'], e['metres_per_texture'],
                     alpha=e['color'].endswith('.png'), coords='OBJECT' if e['kind'] == 'tile' else 'UV', repeat=(k == 'G04'))
        for p in e.get('parts', []):
            orm = p['file'].replace('_color.png', '_orm.png') if p['file'].endswith('.png') else None
            make_mat('TX_%s_p%d' % (k, p['part']), p['file'], p['normal'], orm, None, alpha=p['file'].endswith('.png'), coords='UV')

def mesh_obj(coll, name, verts, faces, mat, uvs=None):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); me.update()
    if uvs is not None:
        uvl = me.uv_layers.new(name='UVMap')
        for poly in me.polygons:
            for li, vi in zip(poly.loop_indices, poly.vertices): uvl.data[li].uv = uvs[vi]
    o = bpy.data.objects.new(name, me); coll.objects.link(o); me.materials.append(mat); return o

def box(coll, name, x0, x1, y0, y1, z0, z1, mat):
    """коробка в мировых координатах (объект в нуле) — проекция текстур идёт в метрах мира"""
    v = [(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0),(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)]
    return mesh_obj(coll, name, v, [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)], mat)

def quad(coll, name, c, ux, uy, w, h, mat, ru=1.0, rv=1.0):
    """прямоугольник для наклеек, окон, карточек листвы: центр c, оси ux/uy, UV 0..ru × 0..rv"""
    c = Vector(c); ux = Vector(ux).normalized(); uy = Vector(uy).normalized()
    p = [c - ux*w/2 - uy*h/2, c + ux*w/2 - uy*h/2, c + ux*w/2 + uy*h/2, c - ux*w/2 + uy*h/2]
    return mesh_obj(coll, name, [tuple(x) for x in p], [(0,1,2,3)], mat, uvs=[(0,0),(ru,0),(ru,rv),(0,rv)])

if __name__ == '__main__':
    build_materials()
    print('materials:', len([m for m in bpy.data.materials if m.name.startswith('TX_')]))
