# -*- coding: utf-8 -*-
import os, json, sys
sys.path.insert(0, '/tmp/tp/code'); import maps2 as M
out = sys.argv[1]
P = {i['id']: i for i in json.load(open('/tmp/pk/prompts.json'))}
reg = {e['id']: e for e in json.load(open('/mnt/user-data/outputs/registry_generated.json'))}
spec = {}
for f in sorted(os.listdir(out), key=lambda f: os.path.getmtime(f'{out}/{f}')):   # свежий прогон перекрывает старый
    if f.startswith('_special') or f == '_decals.json':
        spec.update(json.load(open(f'{out}/{f}')))
DONE = {
 'D01': 'нарезано на 6 окон, цифры-подписи отрезаны',
 'D02': 'нарезано на 6 балконов, цифры отрезаны; у балкона 2 белый низ добран вручную',
 'D03': 'нарезано на 6: 3 двери, рольставня, кованые ворота, деревянная калитка',
 'D04': 'нарезано на 7 вывесок («КАФЕ» дважды — можно взять одну)',
 'Z18': '2 куска: сирень и живая изгородь; полупрозрачный «призрак» над изгородью отброшен',
 'Z19': 'взят только нижний ряд: 4 растения (трава, лопух, ромашки, виноград на заборе); у травы боковые края мягко погашены',
 'Z13': 'ветка обрезана рамкой — край у рамки мягко погашен',
 'Z15': 'фон с градиентом снят ключом по местному цвету фона',
 'Z16': 'фон с градиентом снят ключом по местному цвету фона',
 'E04': 'на люке советский герб — ждёт решения владельца (да/нет на люк без герба)',
 'G06': 'сетка и столбы приведены к серому (убран розовый отсвет фона), обрезано по сетке',
}
mats = []
for k, it in P.items():
    d = f"{k}_{it['folder']}"
    files = sorted(os.listdir(f'{out}/{d}'))
    def f_(suf):
        x = [f for f in files if f == f'{k}{suf}']
        return f'{d}/{x[0]}' if x else None
    e = dict(id=k, name=it['name'], kind=it['kind'], folder=d,
             metres_per_texture=float(it['metres']) if it['metres'] not in ('0', 0, '') else None,
             tint='grey' if it['tint'] else None,
             color=f_('_color.jpg') or f_('_color.png'), normal=f_('_normal.png'), orm=f_('_orm.png'),
             height=f_('_height.png'), grey=f_('_grey.jpg'), tintmask=f_('_tintmask.png'),
             source='fixed_v2' if reg[k].get('fixed_v2') else ('fixed' if reg[k].get('fixed') else 'raw'), note=reg[k].get('note', ''), done=DONE.get(k, ''))
    if it['kind'] in ('cutout',) or k in ('Z18', 'Z19'):
        e['alpha'] = 'scissor'      # листва, сетка, штакетник — альфа-отсечение
    if it['kind'] == 'decal':
        e['alpha'] = 'decal'
    sp = spec.get(k)
    if isinstance(sp, list):
        e['parts'] = [dict(p, file=f"{d}/{p['file']}", normal=f"{d}/{p['file'].replace('_color.jpg', '_normal.png').replace('_color.png', '_normal.png')}") for p in sp]
    elif isinstance(sp, dict) and sp.get('pieces_rects'):
        e['pieces_rects_px'] = sp['pieces_rects']
    if k == 'G04': e['note'] = (e['note'] + '; ' if e['note'] else '') + 'плитка по горизонтали (8 штакетин на картинку, шаг ~257 px)'
    if k == 'G02': e['note'] = 'одна панель забора целиком (2400×1792); размер панели в метрах — по месту'
    mats.append(e)
json.dump(mats, open(f'{out}/materials.json', 'w'), ensure_ascii=False, indent=1)
print(len(mats), sum(1 for m in mats if m['normal']), [m['id'] for m in mats if not m['color']])
