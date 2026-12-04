# -*- coding: utf-8 -*-
"""Вырезки на однотонном фоне (пурпурный / зелёный), в т.ч. с градиентом фона.
Альфа по «ключевости» относительно местного цвета фона, очистка каймы (раскрытие цвета),
мягкое гашение у краёв кадра, заливка цвета под прозрачными пикселями (чтобы мип-карты не тянули фон)."""
import numpy as np
from scipy import ndimage as ndi

def keyness(rgb, key):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    if key == 'magenta':
        return np.minimum(r, b) - g
    if key == 'green':
        return g - np.maximum(r, b)
    raise ValueError(key)

def bg_field(rgb, bgmask, sigmas=(25, 80, 250)):
    """цвет фона в каждой точке: нормированная свёртка по пикселям фона, от мелкого масштаба к крупному"""
    m = bgmask.astype(np.float32)
    out = np.zeros_like(rgb); have = np.zeros(m.shape, np.float32)
    for s in sigmas:
        w = ndi.gaussian_filter(m, s, mode='nearest')
        est = np.dstack([ndi.gaussian_filter(rgb[..., c] * m, s, mode='nearest') for c in range(3)]) / (w[..., None] + 1e-6)
        ok = (w > 0.05) & (have == 0)
        out[ok] = est[ok]; have[ok] = 1
    if (have == 0).any():
        out[have == 0] = np.median(rgb[bgmask], axis=0)
    return out

def bleed(rgb, alpha, thr=0.5):
    """цвет непрозрачных пикселей растягивается под прозрачные (против каймы в мип-картах)"""
    solid = alpha >= thr
    if not solid.any():
        return rgb
    idx = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    out = rgb[idx[0], idx[1]]
    return np.where(solid[..., None], rgb, out)

def cutout(rgb, key='magenta', lo=0.08, hi=0.7, border=40, min_area=400, border_sides=(1, 1, 1, 1), despill_all=False, grey=False):
    k = keyness(rgb, key)
    strong = k > 0.3
    strong = ndi.binary_erosion(strong, iterations=3)
    bg = bg_field(rgb, strong)
    kbg = np.maximum(keyness(bg, key), 0.15)
    ratio = (kbg - k) / kbg          # доля «не фона» относительно местного фона (0 — фон, ~1 — предмет)
    a = np.clip((ratio - lo) / (hi - lo), 0, 1)
    # убрать мелкие пятна шума
    lab, n = ndi.label(a > 0.5)
    if n:
        sizes = ndi.sum(np.ones_like(a), lab, range(1, n + 1))
        small = np.isin(lab, np.where(sizes < min_area)[0] + 1)
        a[small] = 0
    # раскрытие цвета: F = (C - (1-a)*B) / a
    am = np.maximum(a, 0.05)[..., None]
    fg = np.clip((rgb - (1 - am) * bg) / am, 0, 1)
    fg = np.where(a[..., None] > 0.97, rgb, fg)
    # подавление остатков фона в кайме
    if key == 'magenta':
        m = np.minimum(fg[..., 0], fg[..., 2]); exc = np.clip(m - fg[..., 1] - 0.02, 0, None)
        if despill_all:   # в листве и траве пурпурного цвета не бывает — чистим везде
            exc = np.clip(m - fg[..., 1] - 0.03, 0, None)
            fg = fg - np.dstack([exc, np.zeros_like(exc), exc])
        else:
            edge = (a < 0.97)[..., None]
            fg = np.where(edge, fg - np.dstack([exc, np.zeros_like(exc), exc]) * 0.9, fg)
    else:
        mx = np.maximum(fg[..., 0], fg[..., 2]); exc = np.clip(fg[..., 1] - mx - 0.02, 0, None)
        edge = (a < 0.97)
        fg[..., 1] = np.where(edge, fg[..., 1] - exc * 0.9, fg[..., 1])
    if grey:   # оцинкованная сетка и столбы — серые
        L = 0.2126 * fg[..., 0] + 0.7152 * fg[..., 1] + 0.0722 * fg[..., 2]
        fg = np.dstack([L, L, L])
    # гашение у краёв кадра (обрезанные ветки не дают прямого среза)
    H, W = a.shape
    if border:
        y = np.arange(H)[:, None]; x = np.arange(W)[None, :]
        t, r_, b_, l = border_sides
        f = np.ones((H, W), np.float32)
        if t: f = np.minimum(f, np.clip(y / border, 0, 1))
        if b_: f = np.minimum(f, np.clip((H - 1 - y) / border, 0, 1))
        if l: f = np.minimum(f, np.clip(x / border, 0, 1))
        if r_: f = np.minimum(f, np.clip((W - 1 - x) / border, 0, 1))
        a = a * f
    fg = bleed(np.clip(fg, 0, 1), a)
    return fg, a, bg
