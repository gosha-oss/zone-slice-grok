# -*- coding: utf-8 -*-
"""Вырезки (G04, G06, Z08–Z17), наборы (Z18, Z19, D01–D04), одиночная панель G02.
python3 run_special.py OUT_DIR [ID ...]"""
import sys, os, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(__file__))
import maps2 as M
import cutout as C

RAW = '/mnt/user-data/outputs/raw'
P = {i['id']: i for i in json.load(open('/tmp/pk/prompts.json'))}

def load(k):
    return np.asarray(Image.open(f'{RAW}/{k}.jpg').convert('RGB')).astype(np.float32) / 255

def save_rgba(path, fg, a):
    Image.fromarray((np.dstack([fg, a]) * 255 + .5).clip(0, 255).astype(np.uint8), 'RGBA').save(path, optimize=True)

def save_rgb(path, x, q=None):
    im = Image.fromarray((np.clip(x, 0, 1) * 255 + .5).astype(np.uint8))
    if q: im.save(path, quality=q)
    else: im.save(path, optimize=True)

def maps_masked(fg, a, k=1.6, rough=0.6, metal=0.0, ao=0.3):
    """нормали и ORM для вырезки: рельеф по яркости, вне альфы — плоско"""
    L = M.lum_of(fg)
    h = 1.0 * M.nz(M.band(L, 0.7, 2.5, False)) + 0.6 * M.nz(M.band(L, 2.5, 10, False))
    h = h * np.clip(a, 0, 1)
    h = h / (np.std(h[a > 0.5]) + 1e-6) if (a > 0.5).any() else h
    n = M.normal_auto(h, 22, wrap=False, mask=np.clip(a * 1.5, 0, 1))
    cav = np.clip(M.gblur(h, 6, False) - h, 0, None)
    aom = np.clip(1 - ao * cav / (np.percentile(cav, 99.5) + 1e-6), 1 - ao, 1)
    orm = np.dstack([aom, np.full_like(L, rough), np.full_like(L, metal)])
    return n, orm

def outdir(out, k):
    d = os.path.join(out, f"{k}_{P[k]['folder']}"); os.makedirs(d, exist_ok=True); return d

def components(a, thr=0.5, dil=6, min_frac=0.004):
    m = ndi.binary_dilation(a > thr, iterations=dil)
    lab, n = ndi.label(m)
    objs = ndi.find_objects(lab)
    res = []
    for i, sl in enumerate(objs, 1):
        area = (lab[sl] == i).sum()
        if area < min_frac * a.size: continue
        res.append((i, sl, area))
    return lab, res

def crop_pad(sl, shape, pad):
    y0 = max(0, sl[0].start - pad); y1 = min(shape[0], sl[0].stop + pad)
    x0 = max(0, sl[1].start - pad); x1 = min(shape[1], sl[1].stop + pad)
    # кратно 4 (для сжатия видеопамяти)
    y1 = y0 + ((y1 - y0) // 4) * 4; x1 = x0 + ((x1 - x0) // 4) * 4
    return slice(y0, y1), slice(x0, x1)

def do_cutout(k, out, key='magenta', sides=(1, 1, 1, 1), rough=0.6, metal=0.0, crop=False, despill_all=False, grey=False):
    rgb = load(k)
    fg, a, _ = C.cutout(rgb, key, border_sides=sides, despill_all=despill_all, grey=grey)
    if crop:
        ys, xs = np.where(a > 0.02)
        sl = crop_pad((slice(ys.min(), ys.max() + 1), slice(xs.min(), xs.max() + 1)), a.shape, 24)
        fg, a = fg[sl], a[sl]
    d = outdir(out, k)
    save_rgba(f'{d}/{k}_color.png', fg, a)
    n, orm = maps_masked(fg, a, rough=rough, metal=metal)
    save_rgb(f'{d}/{k}_normal.png', n); save_rgb(f'{d}/{k}_orm.png', orm)
    return {'file': f'{k}_color.png', 'size': [a.shape[1], a.shape[0]], 'alpha': 'да'}

def do_vegset(k, out, keep, despill_all=True, sidefade=()):
    """набор растений на пурпурном: каждую часть — отдельной вырезкой; призраки (полупрозрачные копии) выкидываем"""
    rgb = load(k)
    fg, a, _ = C.cutout(rgb, 'magenta', border=0, despill_all=despill_all)
    lab, comps = components(a, 0.5, 6)
    d = outdir(out, k)
    info = []
    for i, sl, area in comps:
        reg = (lab[sl] == i)
        med = float(np.median(a[sl][reg & (a[sl] > 0.05)]))
        info.append((i, sl, area, med))
    info.sort(key=lambda t: ((t[1][0].start + t[1][0].stop) // 2 // 600, t[1][1].start))
    parts = []
    for n_, (i, sl, area, med) in enumerate(info):
        if not keep(sl, area, med): continue
        sl2 = crop_pad(sl, a.shape, 16)
        m = ndi.binary_dilation(lab == i, iterations=2)[sl2]
        aa = a[sl2] * m
        j = len(parts) + 1
        if j in sidefade:   # прямые боковые края куска (трава) — рваное мягкое гашение
            hh, ww = aa.shape
            rng = np.random.default_rng(7)
            jit = ndi.gaussian_filter1d(rng.normal(0, 1, hh), 12); jit = jit / (np.abs(jit).max() + 1e-6)
            x = np.arange(ww)[None, :]
            wfade = (110 + 50 * jit)[:, None]
            cols = np.where(m.any(0))[0]; xl, xr = cols.min(), cols.max()
            f = np.clip((x - xl) / wfade, 0, 1) * np.clip((xr - x) / wfade, 0, 1)
            aa = aa * f
        ff = C.bleed(fg[sl2], aa)
        save_rgba(f'{d}/{k}_part{j}_color.png', ff, aa)
        nn, orm = maps_masked(ff, aa, rough=0.65)
        save_rgb(f'{d}/{k}_part{j}_normal.png', nn); save_rgb(f'{d}/{k}_part{j}_orm.png', orm)
        parts.append({'part': j, 'file': f'{k}_part{j}_color.png', 'rect_in_sheet': [sl2[1].start, sl2[0].start, sl2[1].stop - sl2[1].start, sl2[0].stop - sl2[0].start], 'median_alpha': round(med, 2)})
    return parts

def do_dset(k, out, min_frac=0.012):
    """наборы окон/балконов/дверей/вывесок на сером фоне: прямоугольные куски по найденным объектам, подписи-цифры отбрасываются"""
    rgb = load(k)
    H, W = rgb.shape[:2]
    border = np.concatenate([rgb[:8].reshape(-1, 3), rgb[-8:].reshape(-1, 3), rgb[:, :8].reshape(-1, 3), rgb[:, -8:].reshape(-1, 3)])
    bgc = np.median(border, 0)
    dist = np.sqrt(((M.gblur(rgb[..., 0], 2, False) - bgc[0]) ** 2 + (M.gblur(rgb[..., 1], 2, False) - bgc[1]) ** 2 + (M.gblur(rgb[..., 2], 2, False) - bgc[2]) ** 2))
    m = dist > 0.09
    m = ndi.binary_closing(m, iterations=6)
    m = ndi.binary_fill_holes(m)
    m = ndi.binary_opening(m, iterations=4)
    lab, n = ndi.label(m)
    d = outdir(out, k)
    parts = []
    objs = [(i, sl) for i, sl in enumerate(ndi.find_objects(lab), 1)]
    objs = [(i, sl) for i, sl in objs if (lab[sl] == i).sum() > min_frac * H * W and (sl[0].stop - sl[0].start) * (sl[1].stop - sl[1].start) < 0.4 * H * W]
    # ручная правка: у застеклённого балкона D02 белый низ сливается с фоном — добираем его до низа
    if k == 'D02':
        objs = [(i, (slice(sl[0].start, 572), sl[1]) if abs(sl[1].start - 1398) < 30 and sl[0].start < 300 else sl) for i, sl in objs]
    objs.sort(key=lambda t: ((t[1][0].start + t[1][0].stop) // 2 // (H // 3), t[1][1].start))
    for j, (i, sl) in enumerate(objs, 1):
        y0, y1, x0, x1 = sl[0].start, sl[0].stop, sl[1].start, sl[1].stop
        # 2 px внутрь — без серой каймы фона
        y0 += 2; x0 += 2; y1 -= 2; x1 -= 2
        y1 = y0 + ((y1 - y0) // 4) * 4; x1 = x0 + ((x1 - x0) // 4) * 4
        crop = rgb[y0:y1, x0:x1]
        save_rgb(f'{d}/{k}_part{j}_color.jpg', crop, q=95)
        h = M.height_map(crop, dict(bands=(1, .6, .3), gaps=(3, .5)), wrap=False)
        nn = M.normal_auto(h, 20, wrap=False)
        save_rgb(f'{d}/{k}_part{j}_normal.png', nn)
        parts.append({'part': j, 'file': f'{k}_part{j}_color.jpg', 'rect_in_sheet': [int(x0), int(y0), int(x1 - x0), int(y1 - y0)]})
    # отладка: рамки найденных кусков
    dbg = (rgb * 255).astype(np.uint8).copy()
    for p in parts:
        x, y, w, h_ = p['rect_in_sheet']
        dbg[y:y + 6, x:x + w] = (255, 0, 0); dbg[y + h_ - 6:y + h_, x:x + w] = (255, 0, 0)
        dbg[y:y + h_, x:x + 6] = (255, 0, 0); dbg[y:y + h_, x + w - 6:x + w] = (255, 0, 0)
    Image.fromarray(dbg).resize((W // 3, H // 3)).save(f'{out}/_check/{k}_parts.jpg', quality=85)
    return parts

def do_single_G02(out):
    k = 'G02'; rgb = load(k)
    cfg = dict(k=2.4, bands=(1, .8, .6), gaps=(5, .6), rough=(.85, .06), ao=.6)
    h = M.height_map(rgb, cfg, wrap=False)
    n = M.normal_auto(h, M.TILT['G02'], wrap=False)
    ao = M.ao_from_h(h, cfg, wrap=False)
    r = M.rough_map(rgb, h, cfg, wrap=False)
    d = outdir(out, k)
    save_rgb(f'{d}/{k}_color.jpg', rgb, q=95); save_rgb(f'{d}/{k}_normal.png', n)
    save_rgb(f'{d}/{k}_orm.png', np.dstack([ao, r, np.zeros_like(r)]))
    hh = (h - h.min()) / (h.max() - h.min())
    Image.fromarray((hh * 255).astype(np.uint8)).resize((1200, 896)).save(f'{d}/{k}_height.png')
    return {'file': f'{k}_color.jpg', 'size': [rgb.shape[1], rgb.shape[0]]}

def preview_rgba(png, dst, s=640):
    im = Image.open(png).convert('RGBA'); im.thumbnail((s, s))
    bg = Image.new('RGBA', im.size, (60, 60, 60, 255)); bg2 = Image.new('RGBA', im.size, (215, 215, 215, 255))
    a = Image.alpha_composite(bg, im); b = Image.alpha_composite(bg2, im)
    W = Image.new('RGB', (im.size[0] * 2, im.size[1])); W.paste(a.convert('RGB'), (0, 0)); W.paste(b.convert('RGB'), (im.size[0], 0))
    W.save(dst, quality=85)

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out + '/_check', exist_ok=True)
    todo = sys.argv[2:]
    res = {}
    for k in todo:
        if k == 'G04':
            res[k] = do_cutout(k, out, 'green', sides=(1, 0, 1, 0), rough=0.8)   # бока не гасим: плитка по горизонтали
        elif k == 'G06':
            res[k] = do_cutout(k, out, 'magenta', rough=0.5, metal=0.6, crop=True, grey=True)
        elif k in ('Z08', 'Z09', 'Z10', 'Z11', 'Z12', 'Z13', 'Z14', 'Z15', 'Z16', 'Z17'):
            res[k] = do_cutout(k, out, 'magenta', rough=0.6, despill_all=True)
        elif k == 'Z18':
            res[k] = do_vegset(k, out, keep=lambda sl, area, med: area > 0.03 * 2400 * 1792, despill_all=False)
        elif k == 'Z19':
            # только нижний ряд (верхний — полупрозрачные «призраки»)
            res[k] = do_vegset(k, out, keep=lambda sl, area, med: sl[0].start > 560 and area > 0.01 * 2400 * 1792, sidefade=(1,))
        elif k in ('D01', 'D02', 'D03', 'D04'):
            res[k] = do_dset(k, out)
        elif k == 'G02':
            res[k] = do_single_G02(out)
        print(k, json.dumps(res[k], ensure_ascii=False)[:300], flush=True)
        d = os.path.join(out, f"{k}_{P[k]['folder']}")
        pngs = sorted(f for f in os.listdir(d) if f.endswith('_color.png'))
        for f in pngs[:6]:
            preview_rgba(f'{d}/{f}', f"{out}/_check/{f.replace('_color.png', '')}_cut.jpg")
    json.dump(res, open(f'{out}/_special_{"_".join(todo)[:40]}.json', 'w'), ensure_ascii=False, indent=1)
