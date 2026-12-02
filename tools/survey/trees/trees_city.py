"""Деревья района: карта высот крон Meta/WRI (1 м) -> вершины крон -> догущение больших пятен -> породы по зонам.

Запуск:  python3 -I trees_city.py <slug|lunacharka|all>
Вход:    chm_city.tif (EPSG:3857), zones_city.json (OSM), city/q/<slug>/district.json
Выход:   out/trees_<slug>.json  {credit, district, count, canopy_cover, params, species_count, trees:[{lat,lon,h,r,cls,sp,src}]}
Правила (как в trees_from_chm.py для Луначарки): ниже 3 м деревом не считаем; дома +1,5 м и дороги вырезаем из карты.
"""
import sys, os, json, math, time
import numpy as np
import rasterio
from rasterio.windows import Window, from_bounds
from rasterio.features import rasterize
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
from shapely import wkt as swkt, STRtree
from shapely.geometry import Polygon, LineString, box
from shapely.ops import transform as stransform, unary_union
from pyproj import Transformer

HERE = os.path.dirname(os.path.abspath(__file__))
CHM = os.path.join(HERE, 'chm_city.tif')
ZONES = os.path.join(HERE, 'zones_city.json')
OUT = os.path.join(HERE, 'out'); os.makedirs(OUT, exist_ok=True)
Q = '/home/claude/walk/city/q'

MIN_H = 3.0
BLD_BUF = 1.5
ROAD_HALF = {'trunk': 8, 'primary': 6, 'secondary': 5, 'tertiary': 4, 'residential': 3, 'unclassified': 3,
             'living_street': 2, 'pedestrian': 2, 'service': 2}
BIG_M2 = 800.0          # «большое пятно»: крона от 800 м2
FILL_PER_1000 = (2, 4)  # добавить 2-4 дерева на каждые 1000 м2 большого пятна
FILL_SPACING_M = 3.5    # не ближе 3,5 м к другому дереву
FILL_EDGE_M = 2.0       # не ближе 2 м к краю пятна
BLOCK = 3000            # размер блока в пикселях
MARGIN = 40

T_FWD = Transformer.from_crs(4326, 3857, always_xy=True)
T_INV = Transformer.from_crs(3857, 4326, always_xy=True)

# ---------- породы ----------
SPECIES = ['pine', 'birch', 'oak', 'maple', 'lime', 'chestnut', 'poplar', 'acacia', 'willow', 'walnut',
           'fruit', 'thuja', 'spruce', 'ash', 'alder']
RU = {'pine': 'сосна', 'birch': 'берёза', 'oak': 'дуб', 'maple': 'клён', 'lime': 'липа', 'chestnut': 'каштан',
      'poplar': 'тополь', 'acacia': 'акация', 'willow': 'верба', 'walnut': 'орех', 'fruit': 'плодовое (яблоня, вишня)',
      'thuja': 'туя', 'spruce': 'ель', 'ash': 'ясень', 'alder': 'ольха'}
# таблицы: контекст -> {порода: вес}
CTX = {
    'forest':   {'pine': .70, 'birch': .12, 'oak': .10, 'poplar': .05, 'acacia': .03},
    'scrub':    {'birch': .35, 'willow': .20, 'acacia': .20, 'pine': .15, 'oak': .10},
    'wetland':  {'willow': .60, 'alder': .25, 'poplar': .15},
    'park':     {'lime': .22, 'maple': .20, 'chestnut': .15, 'birch': .12, 'spruce': .10, 'pine': .10, 'oak': .06, 'ash': .05},
    'cemetery': {'thuja': .25, 'pine': .20, 'lime': .15, 'maple': .15, 'birch': .10, 'spruce': .15},
    'industrial': {'poplar': .30, 'acacia': .25, 'maple': .25, 'ash': .10, 'birch': .10},
    'plots':    {'fruit': .55, 'walnut': .15, 'acacia': .10, 'willow': .05, 'thuja': .15},
    'field':    {'acacia': .30, 'willow': .20, 'walnut': .15, 'poplar': .15, 'oak': .10, 'pine': .10},
    'street':   {'maple': .30, 'lime': .22, 'chestnut': .12, 'acacia': .12, 'poplar': .10, 'ash': .08, 'birch': .06},
    'private':  {'fruit': .40, 'walnut': .14, 'thuja': .08, 'birch': .10, 'acacia': .10, 'maple': .10, 'lime': .04, 'poplar': .04},
    'courtyard': {'maple': .27, 'lime': .20, 'poplar': .15, 'birch': .12, 'ash': .10, 'chestnut': .10, 'acacia': .06},
    'water':    {'willow': .50, 'poplar': .30, 'alder': .20},
}
NO_LOW = {'chestnut', 'poplar', 'lime', 'ash', 'oak'}      # низкими (<8 м) обычно не бывают
NO_TALL = {'fruit', 'thuja', 'willow', 'alder'}            # выше 15 м почти нет
ZCODE = {'field': 1, 'residential': 2, 'commercial': 3, 'industrial': 4, 'garden_plots': 5, 'wetland': 6,
         'scrub': 7, 'forest': 8, 'park': 9, 'sport': 10, 'cemetery': 11, 'sand': 12, 'water': 13}
ZPRIO = ['field', 'residential', 'commercial', 'industrial', 'garden_plots', 'wetland', 'scrub', 'forest', 'park',
         'sport', 'cemetery', 'sand', 'water']
Z2CTX = {1: 'field', 2: None, 3: 'industrial', 4: 'industrial', 5: 'plots', 6: 'wetland', 7: 'scrub', 8: 'forest',
         9: 'park', 10: 'industrial', 11: 'cemetery', 12: 'scrub', 13: None}


def load_zones():
    zs = json.load(open(ZONES))
    byc = {}
    for z in zs:
        g = swkt.loads(z['wkt'])
        g = stransform(T_FWD.transform, g)
        byc.setdefault(z['cls'], []).append(g)
    res = {}
    for c, gl in byc.items():
        parts = []
        for g in gl:
            parts += list(g.geoms) if hasattr(g, 'geoms') else [g]
        parts = [p for p in parts if p.geom_type == 'Polygon' and not p.is_empty]
        res[c] = (parts, STRtree(parts))
    return res


def poly3857(coords):
    xs, ys = T_FWD.transform([c[0] for c in coords], [c[1] for c in coords])
    return list(zip(xs, ys))


def rast(shapes, out_shape, T, fill=0, val=1, dtype='uint8'):
    if not shapes:
        return np.zeros(out_shape, dtype=dtype)
    return rasterize([(s, val) for s in shapes], out_shape=out_shape, transform=T, fill=fill, dtype=dtype)


def process(slug, zones, seed=7):
    t0 = time.time()
    dpath = os.path.join(HERE, '..', 'pilot', 'district.json') if slug == 'lunacharka' else f'{Q}/{slug}/district.json'
    d = json.load(open(dpath))
    if 'wkt' in d:
        g = swkt.loads(d['wkt'])
    else:
        g = Polygon([(b, a) for a, b in d['poly']])
    g = stransform(T_FWD.transform, g)
    lat0 = float(np.mean([p[0] for p in d['poly']]))
    k = math.cos(math.radians(lat0))
    bld_all, bld_small, bld_big = [], [], []
    for b in d['buildings']:
        pts = [(lo, la) for la, lo in b['pts']]
        if len(pts) < 3: continue
        pg = Polygon(poly3857(pts))
        if not pg.is_valid: pg = pg.buffer(0)
        bld_all.append(pg.buffer(BLD_BUF / k))
        a = b.get('area', 0)
        if a <= 200: bld_small.append(pg)
        elif a >= 400: bld_big.append(pg)
    road_lines, road_mask = [], []
    for r in d['roads']:
        pts = [(lo, la) for la, lo in r['pts']]
        if len(pts) < 2: continue
        ls = LineString(poly3857(pts))
        road_lines.append(ls)
        road_mask.append(ls.buffer(ROAD_HALF.get(r.get('hw'), 2) / k))
    masks = bld_all + road_mask
    tree_m = STRtree(masks) if masks else None
    sm_t = STRtree(bld_small) if bld_small else None
    bg_t = STRtree(bld_big) if bld_big else None
    rl_t = STRtree(road_lines) if road_lines else None

    rng = np.random.default_rng(seed + sum(map(ord, slug)))
    trees = []
    cover_px = inside_px = 0
    with rasterio.open(CHM) as src:
        assert src.crs.to_epsg() == 3857
        px = abs(src.transform.a)
        pm = px * k                              # настоящих метров на пиксель
        minx, miny, maxx, maxy = g.bounds
        win = from_bounds(minx, miny, maxx, maxy, src.transform).round_offsets().round_lengths()
        win = win.intersection(Window(0, 0, src.width, src.height))
        r0, c0, H, W = int(win.row_off), int(win.col_off), int(win.height), int(win.width)
        for br in range(0, H, BLOCK):
            for bc in range(0, W, BLOCK):
                core_r0, core_c0 = r0 + br, c0 + bc
                core_h, core_w = min(BLOCK, H - br), min(BLOCK, W - bc)
                rr0 = max(0, core_r0 - MARGIN); cc0 = max(0, core_c0 - MARGIN)
                rr1 = min(src.height, core_r0 + core_h + MARGIN); cc1 = min(src.width, core_c0 + core_w + MARGIN)
                w = Window(cc0, rr0, cc1 - cc0, rr1 - rr0)
                T = src.window_transform(w)
                bounds = box(T.c, T.f + T.e * w.height, T.c + T.a * w.width, T.f)
                if not bounds.intersects(g): continue
                shp = (w.height, w.width)
                inside = rast([g], shp, T).astype(bool)
                core = np.zeros(shp, bool)
                core[core_r0 - rr0: core_r0 - rr0 + core_h, core_c0 - cc0: core_c0 - cc0 + core_w] = True
                if not (inside & core).any(): continue
                h = src.read(1, window=w).astype('float32')
                if tree_m is not None:
                    idx = tree_m.query(bounds)
                    blk = rast([masks[i] for i in idx], shp, T).astype(bool)
                else:
                    blk = np.zeros(shp, bool)
                h[blk | ~inside] = 0
                cover_px += int(((h >= MIN_H) & core).sum()); inside_px += int((inside & core).sum())
                hs = ndi.gaussian_filter(h, 1.0)
                pk_r, pk_c, pk_src = [], [], []
                for lo, hi, win_m in ((3, 8, 3), (8, 15, 5), (15, 99, 7)):
                    ww = max(3, int(round(win_m / pm)) | 1)
                    mx = ndi.maximum_filter(hs, size=ww)
                    ys, xs = np.where((hs == mx) & (hs >= lo) & (hs < hi) & (h >= MIN_H))
                    pk_r += list(ys); pk_c += list(xs)
                pk_r = np.array(pk_r, int); pk_c = np.array(pk_c, int)
                pk_core = core[pk_r, pk_c] if len(pk_r) else np.zeros(0, bool)
                # ---- догущение больших пятен ----
                lab, n = ndi.label(h >= MIN_H, structure=np.ones((3, 3)))
                add_r, add_c = [], []
                if n:
                    cnt = np.bincount(lab[core].ravel(), minlength=n + 1)
                    big = np.where(cnt * pm * pm >= BIG_M2)[0]
                    big = big[big > 0]
                    if len(big):
                        edge = ndi.distance_transform_edt(h >= MIN_H) * pm
                        cand_all = core & (edge >= FILL_EDGE_M) & (h >= 5)
                        ex_xy = np.c_[pk_c, pk_r] * pm if len(pk_r) else np.zeros((0, 2))
                        ktree = cKDTree(ex_xy) if len(ex_xy) else None
                        objs = ndi.find_objects(lab)
                        for L in big:
                            sl = objs[L - 1]
                            sub = (lab[sl] == L) & cand_all[sl]
                            yy, xx = np.nonzero(sub)
                            if len(yy) == 0: continue
                            yy = yy + sl[0].start; xx = xx + sl[1].start
                            area = cnt[L] * pm * pm
                            quota = max(2, int(round(area / 1000.0 * rng.uniform(*FILL_PER_1000))))
                            if len(yy) > 600:
                                wgt = hs[yy, xx] + rng.uniform(0, 3, len(yy))
                                pick = np.argsort(-wgt)[:600]
                                yy, xx = yy[pick], xx[pick]
                            order = rng.permutation(len(yy))
                            acc = []
                            for i in order:
                                p = np.array([xx[i] * pm, yy[i] * pm])
                                if ktree is not None and ktree.query(p)[0] < FILL_SPACING_M: continue
                                if acc and np.min(np.hypot(*(np.array(acc) - p).T)) < FILL_SPACING_M: continue
                                acc.append(p)
                                add_r.append(yy[i]); add_c.append(xx[i])
                                if len(acc) >= quota: break
                add_r = np.array(add_r, int); add_c = np.array(add_c, int)
                # ---- растры для пород ----
                zr = np.zeros(shp, np.uint8)
                for cname in ZPRIO:
                    if cname not in zones: continue
                    parts, st = zones[cname]
                    idx = st.query(bounds)
                    if len(idx):
                        rasterize([(parts[i], ZCODE[cname]) for i in idx], out=zr, transform=T)
                wmask = (zr == ZCODE['water'])
                wd = ndi.distance_transform_edt(~wmask) * pm if wmask.any() else np.full(shp, 999.0, 'float32')
                if rl_t is not None:
                    ridx = rl_t.query(bounds.buffer(60))
                    rmask = rast([road_lines[i].buffer(1.0) for i in ridx], shp, T).astype(bool)
                else:
                    rmask = np.zeros(shp, bool)
                rd = ndi.distance_transform_edt(~rmask) * pm if rmask.any() else np.full(shp, 999.0, 'float32')
                sm = rast([bld_small[i] for i in sm_t.query(bounds)], shp, T) if sm_t else np.zeros(shp, np.uint8)
                bgm = rast([bld_big[i] for i in bg_t.query(bounds)], shp, T) if bg_t else np.zeros(shp, np.uint8)
                size = int(round(40 / pm)) | 1
                dsm = ndi.uniform_filter(sm.astype('float32'), size=size)
                dbg = ndi.uniform_filter(bgm.astype('float32'), size=size)
                # ---- собираем деревья блока ----
                for src_name, rr_, cc_ in (('chm', pk_r[pk_core] if len(pk_r) else pk_r, pk_c[pk_core] if len(pk_r) else pk_c),
                                           ('fill', add_r, add_c)):
                    if len(rr_) == 0: continue
                    if src_name == 'chm':   # как раньше: максимум по окну 3x3 вокруг вершины
                        rows = np.clip(rr_, 1, shp[0] - 2)[:, None, None] + np.arange(-1, 2)[None, :, None]
                        cols = np.clip(cc_, 1, shp[1] - 2)[:, None, None] + np.arange(-1, 2)[None, None, :]
                        hh = h[rows, cols].reshape(len(rr_), -1).max(1)
                    else:
                        hh = h[rr_, cc_]
                    X = T.c + (cc_ + 0.5) * T.a; Y = T.f + (rr_ + 0.5) * T.e
                    lon, lat = T_INV.transform(X, Y)
                    zc = zr[rr_, cc_]
                    sp = pick_species(rng, zc, wd[rr_, cc_], rd[rr_, cc_], dsm[rr_, cc_], dbg[rr_, cc_], hh)
                    for i in range(len(rr_)):
                        hv = float(hh[i])
                        trees.append({'lat': round(float(lat[i]), 7), 'lon': round(float(lon[i]), 7), 'h': round(hv, 1),
                                      'r': round(min(6.0, max(1.2, hv * 0.28)), 1),
                                      'cls': 'low' if hv < 8 else 'mid' if hv < 15 else 'tall',
                                      'sp': sp[i], 'src': src_name})
    from collections import Counter
    sc = Counter(t['sp'] for t in trees)
    res = {'credit': 'Meta and WRI, source imagery © Maxar; OpenStreetMap contributors (зоны)', 'district': slug,
           'count': len(trees), 'count_chm': sum(t['src'] == 'chm' for t in trees),
           'count_fill': sum(t['src'] == 'fill' for t in trees),
           'canopy_cover': round(cover_px / max(1, inside_px), 3),
           'params': {'MIN_H': MIN_H, 'BLD_BUF': BLD_BUF, 'BIG_M2': BIG_M2, 'FILL_PER_1000': FILL_PER_1000,
                      'FILL_SPACING_M': FILL_SPACING_M, 'FILL_EDGE_M': FILL_EDGE_M},
           'species_count': dict(sc), 'trees': trees}
    json.dump(res, open(f'{OUT}/trees_{slug}.json', 'w'), ensure_ascii=False, separators=(',', ':'))
    print(f'{slug}: деревьев {len(trees)} (карта {res["count_chm"]}, догущение {res["count_fill"]}), '
          f'кроны {res["canopy_cover"]}, {time.time() - t0:.0f} с', flush=True)
    return res


def pick_species(rng, zc, wd, rd, dsm, dbg, hh):
    n = len(zc); out = []
    for i in range(n):
        z = int(zc[i]); ctx = Z2CTX.get(z)
        if ctx is None:   # жильё / без зоны / вода: по окружению
            if dsm[i] > 0.06: ctx = 'private'
            elif dbg[i] > 0.05: ctx = 'courtyard'
            else: ctx = 'street'
            if z == 2 and rd[i] <= 10 and ctx != 'private': ctx = 'street'
        if wd[i] <= 35 and rng.random() < 0.6: ctx = 'water'
        tab = dict(CTX[ctx]); hv = hh[i]
        for s in list(tab):
            if hv < 8 and s in NO_LOW and ctx not in ('park',): tab.pop(s)
            elif hv >= 15 and s in NO_TALL: tab.pop(s)
        if not tab: tab = dict(CTX['street'])
        names = list(tab); w = np.array([tab[s] for s in names]); w /= w.sum()
        out.append(str(rng.choice(names, p=w)))
    return out


if __name__ == '__main__':
    arg = sys.argv[1]
    zones = load_zones()
    if arg == 'all':
        slugs = ['lunacharka'] + sorted(os.listdir(Q))
        slugs = [s for s in slugs if s == 'lunacharka' or os.path.exists(f'{Q}/{s}/district.json')]
    else:
        slugs = [arg]
    for s in slugs:
        process(s, zones)
