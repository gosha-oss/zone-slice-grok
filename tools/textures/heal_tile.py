# -*- coding: utf-8 -*-
"""Починка плиток: 1) выравнивание плавного перепада света (flat), 2) лечение шва смешиванием со сдвинутой копией.
Запуск: python3 heal_tile.py вход.jpg выход.jpg режим    режим: flat | v | h | both | flat+v | flat+h | flat+both
v = лечим шов сверху/снизу (для вертикальных полос: профнастил, доски, кора), h = шов слева/справа.
Оригинал не трогаем, пишем новый файл."""
import sys, numpy as np
from PIL import Image

def flat(a, blur_div=8):
    h, w, _ = a.shape
    lum = a.mean(axis=2)
    k = 64
    small = np.asarray(Image.fromarray(lum.astype(np.float32), mode='F').resize((k, k), Image.BILINEAR))
    # размытие по кругу (wrap): три прохода по 1D
    def wrapblur(x, r):
        out = np.zeros_like(x)
        for d in range(-r, r + 1):
            out += np.roll(x, d, axis=0)
        out /= (2 * r + 1)
        o2 = np.zeros_like(out)
        for d in range(-r, r + 1):
            o2 += np.roll(out, d, axis=1)
        return o2 / (2 * r + 1)
    sm = wrapblur(small, k // blur_div)
    sm = wrapblur(sm, k // blur_div)
    big = np.asarray(Image.fromarray(sm.astype(np.float32), mode='F').resize((w, h), Image.BICUBIC))
    gain = np.clip(lum.mean() / np.maximum(big, 1.0), 0.6, 1.6)
    return np.clip(a * gain[..., None], 0, 255)

def heal(a, axis):
    h, w, _ = a.shape
    if axis in ('v', 'both'):
        r = np.roll(a, h // 2, axis=0)
        t = np.abs(np.linspace(-1, 1, h))            # 1 на краях, 0 в центре
        wgt = (1 - t)[:, None, None]                  # 1 в центре исходника
        wgt = np.clip(wgt * 1.6, 0, 1) ** 1.0          # ширина смеси ~ 60 %
        a = a * wgt + r * (1 - wgt)
    if axis in ('h', 'both'):
        r = np.roll(a, w // 2, axis=1)
        t = np.abs(np.linspace(-1, 1, w))
        wgt = np.clip((1 - t)[None, :, None] * 1.6, 0, 1)
        a = a * wgt + r * (1 - wgt)
    return a

def run(src, dst, mode):
    a = np.asarray(Image.open(src).convert('RGB'), dtype=np.float32)
    parts = mode.split('+')
    if 'flat' in parts: a = flat(a)
    for p in parts:
        if p in ('v', 'h', 'both'): a = heal(a, p)
    Image.fromarray(a.clip(0, 255).astype(np.uint8)).save(dst, quality=95, subsampling=0)

if __name__ == '__main__':
    run(sys.argv[1], sys.argv[2], sys.argv[3])
