# -*- coding: utf-8 -*-
"""Наклейки E01–E08: альфа-маска (по виду наклейки), цвет, нормали и ORM (влияют только там, где альфа).
python3 run_decals.py OUT_DIR"""
import sys, os, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(__file__))
import maps2 as M
import cutout as C
from run_special import load, save_rgba, save_rgb, outdir, preview_rgba

def edge_fade(shape, w, sides=(1, 1, 1, 1), jitter=0.0, seed=1):
    H, W = shape
    y = np.arange(H)[:, None].astype(np.float32); x = np.arange(W)[None, :].astype(np.float32)
    f = np.ones((H, W), np.float32)
    t, r, b, l = sides
    if jitter:
        rng = np.random.default_rng(seed)
        n = ndi.gaussian_filter(rng.normal(0, 1, (H // 16 + 2, W // 16 + 2)), 2)
        n = np.asarray(Image.fromarray(((n / (np.abs(n).max() + 1e-6)) * 127 + 128).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(np.float32) / 127 - 1
        ww = w * (1 + jitter * n)
    else:
        ww = w
    if t: f = np.minimum(f, np.clip(y / ww, 0, 1))
    if b: f = np.minimum(f, np.clip((H - 1 - y) / ww, 0, 1))
    if l: f = np.minimum(f, np.clip(x / ww, 0, 1))
    if r: f = np.minimum(f, np.clip((W - 1 - x) / ww, 0, 1))
    return f * f * (3 - 2 * f)

def largest(m):
    lab, n = ndi.label(m)
    if n == 0: return m
    s = ndi.sum(m, lab, range(1, n + 1))
    return lab == (np.argmax(s) + 1)

def soft(m, dil, blur):
    m = ndi.binary_dilation(m, iterations=dil) if dil else m
    return np.clip(M.gblur(m.astype(np.float32), blur, False), 0, 1)

def maps(rgb, a, k=2.0, rough=0.85, rough_map=None, ao=0.45):
    cfg = dict(bands=(1, .7, .4), gaps=(3, .5), ao=ao)
    h = M.height_map(rgb, cfg, wrap=False) * np.clip(a * 1.5, 0, 1)
    n = M.normal_auto(h, {1.0: 15, 0.6: 10, 1.2: 18}.get(k, 26), wrap=False, mask=np.clip(a * 1.5, 0, 1))
    aom = M.ao_from_h(h, cfg, wrap=False)
    r = rough_map if rough_map is not None else np.full(a.shape, rough, np.float32)
    return n, np.dstack([aom, r, np.zeros_like(r)])

def run(out):
    res = {}
    L_of = M.lum_of
    # E01 трещины + трава
    k = 'E01'; rgb = load(k); L = L_of(rgb)
    green = (rgb[..., 1] - np.maximum(rgb[..., 0], rgb[..., 2])) > 0.04
    green = ndi.binary_opening(green, iterations=2)
    lab, n = ndi.label(ndi.binary_dilation(green, iterations=4)); s = ndi.sum(green, lab, range(1, n + 1))
    green = green & np.isin(lab, np.where(s > 600)[0] + 1)
    dd = M.gblur(L, 25, False) - M.gblur(L, 2, False)          # трещина = заметно темнее окрестности
    cr = (dd > 0.2) & ~ndi.binary_dilation(green, iterations=3)
    lab, n = ndi.label(ndi.binary_dilation(cr, iterations=6)); s = ndi.sum(cr, lab, range(1, n + 1))
    cr = cr & np.isin(lab, np.where(s > 2500)[0] + 1)           # только длинные трещины, не поры
    m = ndi.binary_dilation(cr, iterations=4) | green
    a = soft(m, 10, 6) * edge_fade(L.shape, 220, jitter=0.5)
    fin(out, k, rgb, a, res, k_n=2.4, rough=0.9)
    # E02 заплата
    k = 'E02'; rgb = load(k); L = L_of(rgb)
    m = M.gblur(L, 3, False) < np.median(L) - 0.18
    m = ndi.binary_fill_holes(largest(m))
    a = soft(m, 4, 3)          # без светлой каймы старого асфальта вокруг заплаты
    fin(out, k, rgb, a, res, k_n=2.0, rough=0.88)
    # E03 яма с лужей
    k = 'E03'; rgb = load(k); L = L_of(rgb)
    Lb = M.gblur(L, 4, False); med = np.median(L)
    loc_std = np.sqrt(np.clip(M.gblur(L * L, 6, False) - M.gblur(L, 6, False) ** 2, 0, None))
    m = (np.abs(Lb - med) > 0.12) | (loc_std > np.percentile(loc_std, 92))
    m = ndi.binary_closing(m, iterations=8)
    m = ndi.binary_fill_holes(largest(m))
    a = soft(m, 30, 14) * edge_fade(L.shape, 120)
    water = m & (loc_std < np.percentile(loc_std[m], 35)) & (Lb > np.percentile(Lb[m], 20))
    water = ndi.binary_opening(water, iterations=4)
    water = ndi.binary_fill_holes(largest(water)) if water.any() else water
    rm = np.full(L.shape, 0.9, np.float32); wsoft = soft(water, 2, 3); rm = rm * (1 - wsoft) + 0.04 * wsoft
    fin(out, k, rgb, a, res, k_n=2.6, rough_map=rm, flat_mask=wsoft)
    # E04 люк
    k = 'E04'; rgb = load(k); L = L_of(rgb)
    S = M.gblur(M.sat_of(rgb), 3, False)
    m = (S > np.percentile(S, 60)) & (S > 0.12)
    m = ndi.binary_closing(m, iterations=10)
    m = ndi.binary_fill_holes(largest(m))
    a = soft(m, 6, 3)
    rm = np.clip(0.85 - 0.3 * np.clip(M.band(L, 0.7, 20, False) / 0.1, 0, 1), 0.5, 0.9) * m + 0.88 * (~m)
    fin(out, k, rgb, a, res, k_n=2.6, rough_map=rm.astype(np.float32))
    # E05 разметка: белое на чёрном
    k = 'E05'; rgb = load(k); L = L_of(rgb)
    a = np.clip((M.gblur(L, 0.8, False) - 0.16) / 0.5, 0, 1)
    am = np.maximum(a, 0.05)[..., None]
    col = np.clip(rgb / am, 0, 1); col = C.bleed(col, a, 0.3)
    fin(out, k, col, a, res, k_n=1.0, rough=0.7, split=True)
    # E06 потёки на белом
    k = 'E06'; rgb = load(k); L = L_of(rgb)
    white = np.percentile(L, 99.5)
    a = np.clip((white - M.gblur(L, 0.7, False)) / (white - np.percentile(L, 0.5)), 0, 1)
    a = np.clip((a - 0.07) * 1.35, 0, 1) * edge_fade(L.shape, 160, sides=(0, 1, 1, 1), jitter=0.4)
    am = np.maximum(a, 0.05)[..., None]
    col = np.clip((rgb - (1 - am) * white) / am, 0, 1); col = C.bleed(col, a, 0.3)
    fin(out, k, col, a, res, k_n=0.6, rough=0.9)
    # E07 масляные пятна
    k = 'E07'; rgb = load(k); L = L_of(rgb)
    med = np.median(L)
    a = np.clip((med - M.gblur(L, 2.5, False) - 0.05) / 0.22, 0, 1)
    a = a * edge_fade(L.shape, 200, jitter=0.5)
    rm = np.clip(0.88 - 0.5 * a, 0.35, 0.9).astype(np.float32)
    fin(out, k, rgb, a, res, k_n=1.2, rough_map=rm)
    # E08 граффити
    k = 'E08'; rgb = load(k); L = L_of(rgb)
    S = M.gblur(M.sat_of(rgb), 1.5, False)
    paint = S > 0.22
    # серые закраски: ненасыщенные и темнее бетона (бетон ~0.62–0.69, закраска ~0.50–0.55)
    patch = (M.gblur(L, 5, False) < 0.585) & (S < 0.18)
    patch = ndi.binary_closing(ndi.binary_opening(patch, iterations=4), iterations=6)
    patch = ndi.binary_fill_holes(patch)
    lab, n = ndi.label(patch); s = ndi.sum(patch, lab, range(1, n + 1))
    patch = np.isin(lab, np.where(s > 6000)[0] + 1)
    m = ndi.binary_opening(paint, iterations=1) | patch
    a = soft(m, 4, 3) * edge_fade(L.shape, 140, jitter=0.4)
    fin(out, k, rgb, a, res, k_n=1.0, rough=0.65)
    json.dump(res, open(f'{out}/_decals.json', 'w'), ensure_ascii=False, indent=1)

def fin(out, k, rgb, a, res, k_n=2.0, rough=0.85, rough_map=None, flat_mask=None, split=False):
    a = np.clip(a, 0, 1).astype(np.float32)
    col = C.bleed(np.clip(rgb, 0, 1), a, 0.3) if not split else rgb
    d = outdir(out, k)
    save_rgba(f'{d}/{k}_color.png', col, a)
    n, orm = maps(rgb, a, k=k_n, rough=rough, rough_map=rough_map)
    if flat_mask is not None:   # гладкая вода — без рельефа
        fm = flat_mask[..., None]
        n = n * (1 - fm) + np.array([0.5, 0.5, 1.0]) * fm
    save_rgb(f'{d}/{k}_normal.png', n); save_rgb(f'{d}/{k}_orm.png', orm)
    info = {'file': f'{k}_color.png', 'size': [a.shape[1], a.shape[0]], 'alpha_mean': round(float(a.mean()), 3)}
    if split:
        lab, nn = ndi.label(ndi.binary_dilation(a > 0.3, iterations=8))
        rects = []
        for sl in ndi.find_objects(lab):
            if (sl[0].stop - sl[0].start) * (sl[1].stop - sl[1].start) < 2000: continue
            rects.append([sl[1].start, sl[0].start, sl[1].stop - sl[1].start, sl[0].stop - sl[0].start])
        info['pieces_rects'] = rects
    res[k] = info
    preview_rgba(f'{d}/{k}_color.png', f'{out}/_check/{k}_decal.jpg')
    print(k, json.dumps(info)[:200], flush=True)

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out + '/_check', exist_ok=True)
    run(out)
