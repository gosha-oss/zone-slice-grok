"""Картинки деревьев: район (дома, дороги, вода, входы OSM, деревья по породам), обзор города, лист-сетка.
Запуск: python3 -I trees_render.py <slug|all|city>
"""
import sys, os, json, math
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.collections import EllipseCollection, PolyCollection, LineCollection
from matplotlib.patches import Patch
from shapely import wkt as swkt

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'out')
Q = '/home/claude/walk/city/q'
MLAT, MLON = 111218.12, 72532.47
LAT0, LON0 = 49.36, 31.94

NAMES = {'lunacharka': 'Луначарка (Лісовий)', 'sosnivskyi': 'Соснівський', 'dakhnivskyi': 'Дахнівський', 'peremoha': 'Перемога',
         'blahovisnyi': 'Благовісний', 'pivdennyi': 'Південний', 'tsentralnyi': 'Центральний', 'mytnytsia': 'Митниця',
         'bohdanivskyi': 'Богданівський', 'pryportovyi': 'Припортовий', 'sobornyi': 'Соборний', 'zelenyi': 'Зелений',
         'pryvokzalnyi': 'Привокзальний', 'khimselyshche': 'Хімселище', 'kryvalivskyi': 'Кривалівський',
         'kalynovyi': 'Калиновий', 'dniprovskyi': 'Дніпровський', 'cherkaskyi': 'Черкаський', 'yablunevyi': 'Яблуневий',
         'vne': 'Вне районов'}
RU = {'pine': 'сосна', 'birch': 'берёза', 'oak': 'дуб', 'maple': 'клён', 'lime': 'липа', 'chestnut': 'каштан',
      'poplar': 'тополь', 'acacia': 'акация', 'willow': 'верба', 'walnut': 'орех', 'fruit': 'плодовые',
      'thuja': 'туя', 'spruce': 'ель', 'ash': 'ясень', 'alder': 'ольха'}
COL = {'pine': '#1b5e3b', 'birch': '#c8e06a', 'oak': '#6b8e23', 'maple': '#e08a2e', 'lime': '#43b97f', 'chestnut': '#8b5a2b',
       'poplar': '#2e8bc0', 'acacia': '#b4d334', 'willow': '#79c7c0', 'walnut': '#a0522d', 'fruit': '#e86a92',
       'thuja': '#0b3d2e', 'spruce': '#145a6b', 'ash': '#9467bd', 'alder': '#5f7f5f'}


def xy(lat, lon):
    return (np.asarray(lon) - LON0) * MLON, (np.asarray(lat) - LAT0) * MLAT


def water_polys():
    zs = json.load(open(os.path.join(HERE, 'zones_city.json')))
    out = []
    for z in zs:
        if z['cls'] != 'water': continue
        g = swkt.loads(z['wkt'])
        for p in (g.geoms if hasattr(g, 'geoms') else [g]):
            if p.geom_type == 'Polygon' and p.area > 2e-7:
                x, y = xy([c[1] for c in p.exterior.coords], [c[0] for c in p.exterior.coords])
                out.append(np.c_[x, y])
    return out


def draw(slug, W):
    r = json.load(open(f'{OUT}/trees_{slug}.json'))
    dpath = os.path.join(HERE, '..', 'pilot', 'district.json') if slug == 'lunacharka' else f'{Q}/{slug}/district.json'
    d = json.load(open(dpath))
    T = r['trees']
    la = np.array([t['lat'] for t in T]); lo = np.array([t['lon'] for t in T])
    px_, py_ = xy(la, lo)
    rad = np.array([t['r'] for t in T])
    sp = np.array([t['sp'] for t in T])
    poly = d['poly']; bx, by = xy([p[0] for p in poly], [p[1] for p in poly])
    x0, x1, y0, y1 = bx.min() - 40, bx.max() + 40, by.min() - 40, by.max() + 40
    wm, hm = x1 - x0, y1 - y0
    long_in = 14.0
    fw, fh = (long_in, long_in * hm / wm) if wm >= hm else (long_in * wm / hm, long_in)
    fig = plt.figure(figsize=(fw, fh + 1.0), dpi=W / long_in if wm >= hm else W / long_in)
    ax = fig.add_axes([0.01, 0.01, 0.98, fh / (fh + 1.0) - 0.01])
    ax.set_facecolor('#f3f1ea'); ax.set_aspect('equal'); ax.set_xlim(x0, x1); ax.set_ylim(y0, y1); ax.axis('off')
    wp = water_polys()
    ax.add_collection(PolyCollection(wp, facecolors='#bcd9ee', edgecolors='none', zorder=1))
    ax.plot(bx, by, color='#555', lw=1.0, ls='--', zorder=2)
    segs = []
    for rd in d['roads']:
        xs, ys = xy([p[0] for p in rd['pts']], [p[1] for p in rd['pts']])
        segs.append(np.c_[xs, ys])
    ax.add_collection(LineCollection(segs, colors='#c9c5b8', linewidths=1.0, zorder=2))
    bp = []
    for b in d['buildings']:
        xs, ys = xy([p[0] for p in b['pts']], [p[1] for p in b['pts']])
        bp.append(np.c_[xs, ys])
    ax.add_collection(PolyCollection(bp, facecolors='#8d8d95', edgecolors='#6c6c74', linewidths=0.2, zorder=3))
    cols = [COL[s] for s in sp]
    ax.add_collection(EllipseCollection(2 * rad, 2 * rad, 0, units='xy', offsets=np.c_[px_, py_], offset_transform=ax.transData,
                                        facecolors=cols, edgecolors='none', alpha=0.80, zorder=4))
    ent = d.get('entrances', [])
    if ent:
        ex, ey = xy([e[1] for e in ent], [e[2] for e in ent])
        ax.scatter(ex, ey, s=10, c='#d62728', zorder=5, linewidths=0)
    ax.plot([x1 - 30 - 500, x1 - 30], [y1 - 25, y1 - 25], color='k', lw=2, zorder=6)
    ax.text(x1 - 30 - 500, y1 - 55, '500 м', fontsize=9, zorder=6)
    from collections import Counter
    cnt = Counter(sp)
    items = [(s, c) for s, c in cnt.most_common()]
    handles = [Patch(facecolor=COL[s], label=f'{RU[s]} {c}') for s, c in items]
    fig.legend(handles=handles, loc='lower center', ncol=min(8, len(handles)), fontsize=9, frameon=False,
               bbox_to_anchor=(0.5, 0.0))
    fig.text(0.01, 1 - 0.012, f'{NAMES[slug]}: деревьев {r["count"]} (по карте крон {r["count_chm"]}, догущение {r["count_fill"]}, из OSM {r.get("count_osm", 0)}), '
             f'крона занимает {round(r["canopy_cover"] * 100)}% района; серое — дома, красные точки — входы из OSM, голубое — вода',
             fontsize=10, va='top')
    fig.text(0.01, 0.0, '', fontsize=1)
    p = f'{OUT}/pic_{slug}.jpg'
    fig.savefig(p, dpi=W / long_in, pil_kwargs={'quality': 86})
    plt.close(fig)
    return p


def city_overview(W=3400):
    import glob
    fig = plt.figure(figsize=(14, 12), dpi=W / 14)
    ax = fig.add_axes([0.01, 0.07, 0.98, 0.90]); ax.set_aspect('equal'); ax.axis('off'); ax.set_facecolor('#f3f1ea')
    ax.add_collection(PolyCollection(water_polys(), facecolors='#bcd9ee', edgecolors='none', zorder=1))
    allx, ally = [], []
    tot = 0
    from collections import Counter
    cnt = Counter()
    for f in sorted(glob.glob(f'{OUT}/trees_*.json')):
        r = json.load(open(f))
        T = r['trees']; tot += len(T)
        la = np.array([t['lat'] for t in T]); lo = np.array([t['lon'] for t in T])
        px_, py_ = xy(la, lo)
        sp = [t['sp'] for t in T]; cnt.update(sp)
        allx.append(px_); ally.append(py_)
        ax.scatter(px_, py_, s=0.8, c=[COL[s] for s in sp], linewidths=0, zorder=3)
    X = np.concatenate(allx); Y = np.concatenate(ally)
    ax.set_xlim(X.min() - 100, X.max() + 100); ax.set_ylim(Y.min() - 100, Y.max() + 100)
    handles = [Patch(facecolor=COL[s], label=f'{RU[s]} {c}') for s, c in cnt.most_common()]
    fig.legend(handles=handles, loc='lower center', ncol=8, fontsize=9, frameon=False)
    fig.text(0.01, 0.995, f'Черкассы: деревья по всем районам, всего {tot} (серым на картинке районов — дома; здесь только деревья и вода)', fontsize=11, va='top')
    p = f'{OUT}/pic_city.jpg'
    fig.savefig(p, dpi=W / 14, pil_kwargs={'quality': 86}); plt.close(fig)
    return p, tot


if __name__ == '__main__':
    a = sys.argv[1]
    if a == 'city':
        print(city_overview())
    else:
        slugs = list(NAMES) if a == 'all' else [a]
        for s in slugs:
            print(draw(s, 3000), flush=True)
