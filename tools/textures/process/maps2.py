# -*- coding: utf-8 -*-
"""Карты PBR из одной фотографии (бесшовно, с заворотом краёв).
Выход: normal (OpenGL, Y+ — как ждёт Godot и Blender), ORM (R=AO, G=шероховатость, B=металл), height (белое = выше).
Высота собирается из полос яркости + «щели» (тёмные тонкие линии вниз) + «раствор» (светлый ненасыщенный шов вниз)."""
import numpy as np
from scipy import ndimage as ndi

def srgb2lin(x):
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)

def lin2srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)

def gblur(x, s, wrap=True):
    if s <= 0:
        return x
    return ndi.gaussian_filter(x, s, mode='wrap' if wrap else 'reflect')

def band(x, a, b, wrap=True):
    return gblur(x, a, wrap) - gblur(x, b, wrap)

def lum_of(rgb):
    return 0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]

def sat_of(rgb):
    mx = rgb.max(2); mn = rgb.min(2)
    return (mx - mn) / (mx + 1e-4)

def blackhat(x, r, wrap=True):
    """тёмные тонкие детали (щели, трещины, швы) шириной до ~2r"""
    m = 'wrap' if wrap else 'reflect'
    fp = disk(r)
    return ndi.grey_closing(x, footprint=fp, mode=m) - x

def tophat(x, r, wrap=True):
    m = 'wrap' if wrap else 'reflect'
    return x - ndi.grey_opening(x, footprint=disk(r), mode=m)

def disk(r):
    r = int(max(1, r)); y, x = np.mgrid[-r:r + 1, -r:r + 1]
    return (x * x + y * y) <= r * r + 0.5

def nz(x, p=99.0):
    """нормировать к ~[0,1] по перцентилю, без выбросов"""
    hi = np.percentile(np.abs(x), p) + 1e-6
    return x / hi

def height_map(rgb, cfg, wrap=True):
    L = lum_of(rgb)
    w = cfg.get('bands', (1.0, 0.7, 0.4))
    h = w[0] * nz(band(L, 0.7, 2.5, wrap)) + w[1] * nz(band(L, 2.5, 10, wrap)) + w[2] * nz(band(L, 10, 40, wrap))
    if cfg.get('gaps'):
        r, wg = cfg['gaps']
        bh = gblur(blackhat(gblur(L, 0.8, wrap), r, wrap), 1.0, wrap)
        h = h - wg * nz(bh, 99.5)
    if cfg.get('mortar'):
        r, wm = cfg['mortar']
        S = gblur(sat_of(rgb), 1.0, wrap)
        lo, hi = np.percentile(S, 8), np.percentile(S, 55)
        brick = np.clip((S - lo) / (hi - lo + 1e-6), 0, 1)
        brick = gblur(ndi.grey_opening(brick, footprint=disk(1), mode='wrap' if wrap else 'reflect'), 1.2, wrap)
        h = h * 0.5 + wm * (brick - brick.mean()) * 2
    h = h - h.mean()
    return h / (np.std(h) + 1e-6)

def normal_from_h(h, k, wrap=True):
    if wrap:
        dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
        dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    else:
        dx = np.gradient(h, axis=1); dy = np.gradient(h, axis=0)
    n = np.dstack([-dx * k, dy * k, np.ones_like(h)])  # строки вниз => +Y (OpenGL) = dy
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5

def ao_from_h(h, cfg, wrap=True):
    cav = np.clip(gblur(h, 6, wrap) - h, 0, None)
    cav2 = np.clip(gblur(h, 24, wrap) - h, 0, None)
    c = 0.65 * cav / (np.percentile(cav, 99.5) + 1e-6) + 0.35 * cav2 / (np.percentile(cav2, 99.5) + 1e-6)
    s = cfg.get('ao', 0.45)
    return np.clip(1 - s * c, 1 - s, 1)

def rust_mask(rgb, wrap=True):
    """ржавчина: оранжево-бурый, насыщенный"""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    S = sat_of(rgb)
    hue_ok = (r > g * 1.15) & (g >= b * 0.9)
    m = np.clip((S - 0.22) / 0.2, 0, 1) * hue_ok
    return gblur(m.astype(np.float32), 1.5, wrap)

def rough_map(rgb, h, cfg, wrap=True):
    L = lum_of(rgb)
    base, var = cfg.get('rough', (0.85, 0.08))
    z = band(L, 0.7, 30, wrap); z = z / (np.std(z) + 1e-6)
    r = base - var * np.clip(z, -2.5, 2.5) * cfg.get('rsign', 1) * 0.5
    if cfg.get('gaps'):
        bh = blackhat(gblur(L, 0.8, wrap), cfg['gaps'][0], wrap)
        g = np.clip(bh / (np.percentile(bh, 99) + 1e-6), 0, 1)
        r = r * (1 - g) + 0.95 * g
    if cfg.get('rust'):
        m = rust_mask(rgb, wrap); r = r * (1 - m) + cfg['rust'] * m
    return np.clip(r, 0.04, 1.0)

# Таблица материалов: k — сила нормали, bands — вес мелких/средних/крупных деталей,
# gaps (радиус px, вес) — тёмные щели вниз, mortar — светлый раствор вниз (кирпич),
# rough (база, разброс), rust — шероховатость ржавчины, metal — металличность, ao — сила затенения.
CFG = {
 'A01': dict(k=2.0, bands=(1, .6, .3), gaps=(3, .6), rough=(.9, .06)),
 'A02': dict(k=3.0, bands=(1, .8, .6), gaps=(4, .8), rough=(.9, .06), ao=.55),
 'A03': dict(k=1.8, bands=(1, .5, .2), gaps=(3, .4), rough=(.88, .06)),
 'A04': dict(k=2.0, bands=(1, .8, .6), gaps=(3, .5), rough=(.95, .04)),
 'A05': dict(k=4.0, bands=(1, 1, .4), gaps=(4, .8), rough=(.9, .08), ao=.6),
 'A06': dict(k=1.6, bands=(.6, .8, .8), rough=(.95, .03), ao=.3),
 'A07': dict(k=2.4, bands=(1, .5, .2), gaps=(6, 1.4), rough=(.88, .06), ao=.6),
 'A08': dict(k=2.4, bands=(1, .4, .1), gaps=(6, 1.4), rough=(.85, .06), ao=.6),
 'A09': dict(k=2.0, bands=(1, .5, .2), gaps=(8, 1.2), rough=(.88, .06), ao=.55),
 'A10': dict(k=2.6, bands=(1, .9, .5), rough=(.75, .1), ao=.6),
 'A11': dict(k=2.2, bands=(1, .8, .5), gaps=(3, .4), rough=(.95, .04)),
 'A12': dict(k=3.2, bands=(1, .9, .4), rough=(.85, .08), ao=.6),
 'B01': dict(k=2.2, bands=(1, .4, .1), mortar=(5, 1.0), rough=(.85, .06), ao=.55),
 'B02': dict(k=2.2, bands=(1, .4, .1), gaps=(6, 1.3), rough=(.85, .05), ao=.55),
 'B03': dict(k=2.2, bands=(1, .4, .1), mortar=(5, 1.0), rough=(.85, .06), ao=.55),
 'B04': dict(k=2.6, bands=(1, .5, .2), mortar=(5, 1.0), rough=(.88, .06), ao=.6),
 'B05': dict(k=1.4, bands=(1, .4, .2), gaps=(3, .3), rough=(.8, .08)),
 'B06': dict(k=4.0, bands=(1, .9, .3), rough=(.9, .05), ao=.6),
 'B07': dict(k=1.8, bands=(.8, .3, .1), gaps=(5, 1.3), rough=(.45, .1), ao=.5),
 'B08': dict(k=3.0, bands=(1, 1, .6), rough=(.9, .04), ao=.55),
 'B09': dict(k=1.2, bands=(1, .5, .3), gaps=(3, .4), rough=(.8, .06)),
 'B10': dict(k=2.4, bands=(.6, 1, .5), rough=(.45, .08), rust=.85),
 'B11': dict(k=1.2, bands=(.8, .3, .1), gaps=(5, 1.2), rough=(.45, .08), ao=.45),
 'B12': dict(k=2.0, bands=(1, .7, .4), rough=(.8, .1), ao=.5),
 'V01': dict(k=2.6, bands=(1, .8, .7), rough=(.85, .08), ao=.6),
 'V02': dict(k=2.4, bands=(.6, 1, .6), gaps=(5, .8), rough=(.45, .08), rust=.85),
 'V03': dict(k=2.2, bands=(.8, 1, .5), gaps=(4, .6), rough=(.55, .1), rust=.88),
 'V04': dict(k=1.8, bands=(1, .6, .3), gaps=(4, .6), rough=(.8, .08)),
 'G01': dict(k=1.6, bands=(1, .5, .3), gaps=(3, .5), rough=(.85, .06)),
 'G02': dict(k=2.4, bands=(1, .8, .6), gaps=(5, .6), rough=(.85, .06), ao=.6),
 'G03': dict(k=2.4, bands=(.6, 1, .5), rough=(.45, .08), rust=.85),
 'G05': dict(k=1.8, bands=(1, .6, .3), rough=(.5, .1), rust=.85),
 'G07': dict(k=2.4, bands=(1, .8, .4), rough=(.85, .06)),
 'G08': dict(k=2.4, bands=(1, .7, .3), gaps=(4, .9), rough=(.85, .06), ao=.55),
 'Z01': dict(k=4.0, bands=(1, .9, .5), rough=(.9, .05), ao=.6),
 'Z02': dict(k=4.0, bands=(1, .9, .5), rough=(.9, .05), ao=.6),
 'Z03': dict(k=4.0, bands=(1, .9, .5), rough=(.9, .05), ao=.6),
 'Z04': dict(k=4.0, bands=(1, .9, .5), rough=(.9, .05), ao=.6),
 'Z05': dict(k=2.5, bands=(1, .6, .3), gaps=(3, .6), rough=(.75, .08), ao=.5),
 'Z06': dict(k=4.0, bands=(1, .9, .6), gaps=(4, .6), rough=(.9, .05), ao=.6),
 'Z07': dict(k=4.0, bands=(1, .9, .5), rough=(.9, .05), ao=.6),
}

# --- нормали с калибровкой крутизны (после проверки 04.12: прежние k давали 10–25 % пикселей круче 60°) ---
TILT = {  # наклон, который не превышают 90 % пикселей, в градусах
 'A01': 18, 'A02': 30, 'A03': 15, 'A04': 22, 'A05': 38, 'A06': 15, 'A07': 28, 'A08': 25, 'A09': 18, 'A10': 30,
 'A11': 22, 'A12': 35, 'B01': 28, 'B02': 28, 'B03': 28, 'B04': 32, 'B05': 15, 'B06': 38, 'B07': 22, 'B08': 30,
 'B09': 12, 'B10': 25, 'B11': 12, 'B12': 25, 'V01': 30, 'V02': 25, 'V03': 25, 'V04': 18, 'G01': 15, 'G02': 28,
 'G03': 25, 'G05': 18, 'G07': 25, 'G08': 28, 'Z01': 38, 'Z02': 38, 'Z03': 38, 'Z04': 38, 'Z05': 25, 'Z06': 38, 'Z07': 38,
}
MAX_TILT = 70.0

def down2(x):
    """уменьшение вдвое усреднением 2×2 (без выбросов, в отличие от Lanczos)"""
    h, w = x.shape[:2]; h2, w2 = h // 2 * 2, w // 2 * 2
    x = x[:h2, :w2]
    return 0.25 * (x[0::2, 0::2] + x[1::2, 0::2] + x[0::2, 1::2] + x[1::2, 1::2])

def normal_auto(h, tilt90, wrap=True, mask=None):
    if wrap:
        dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
        dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    else:
        dx = np.gradient(h, axis=1); dy = np.gradient(h, axis=0)
    g = np.sqrt(dx * dx + dy * dy)
    sel = g[mask > 0.5] if mask is not None and (mask > 0.5).any() else g
    p = np.percentile(sel, 90) + 1e-9
    k = np.tan(np.radians(tilt90)) / p
    gx, gy = -dx * k, dy * k
    mag = np.sqrt(gx * gx + gy * gy); gm = np.tan(np.radians(MAX_TILT))
    s = np.where(mag > 1e-9, gm * np.tanh(mag / gm) / np.maximum(mag, 1e-9), 1.0)
    gx, gy = gx * s, gy * s
    if mask is not None:
        gx, gy = gx * mask, gy * mask
    n = np.dstack([gx, gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5
