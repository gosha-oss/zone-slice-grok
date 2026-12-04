# -*- coding: utf-8 -*-
"""Карты из цвета для бесшовной текстуры: height, normal (OpenGL, Godot), roughness, AO. Всё с заворотом краёв (wrap).
Запуск: python3 maps.py albedo.jpg ПАПКА_ВЫХОДА [сила_нормали=3.0] [шероховатость_база=0.85]"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter
src, out = sys.argv[1], sys.argv[2]
k = float(sys.argv[3]) if len(sys.argv) > 3 else 3.0
rb = float(sys.argv[4]) if len(sys.argv) > 4 else 0.85
os.makedirs(out, exist_ok=True)
im = Image.open(src).convert("RGB")
a = np.asarray(im).astype(np.float32) / 255
lum = 0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]
def blur(x, r):
    return np.asarray(Image.fromarray((x * 255).clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255
def wrapblur(x, r):  # размытие с заворотом: утраиваем и режем
    h, w = x.shape; t = np.tile(x, (3, 3)); b = blur(t, r); return b[h:2*h, w:2*w]
# height: тёмное = углубление; убираем крупные перепады
h = lum - wrapblur(lum, 40); h = h / (np.abs(h).max() + 1e-6) * 0.5 + 0.5
# нормали
dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
n = np.dstack([-dx, dy, np.ones_like(h)])  # +Y вверх (OpenGL)
n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(out, "normal.png"))
# шероховатость: база + тёмное чуть шершавее, светлое чуть глаже
r = np.clip(rb + (0.5 - lum) * 0.2, 0.55, 1.0)
Image.fromarray((r * 255).astype(np.uint8)).save(os.path.join(out, "roughness.jpg"), quality=92)
# AO: тёмные щели
ao = np.clip(1.0 - np.clip(wrapblur(h, 6) - h, 0, 1) * 4, 0.4, 1.0)
Image.fromarray((ao * 255).astype(np.uint8)).save(os.path.join(out, "ao.jpg"), quality=92)
Image.fromarray((h * 255).astype(np.uint8)).save(os.path.join(out, "height.jpg"), quality=92)
im.save(os.path.join(out, "albedo.jpg"), quality=95)
print("ok", out, im.size)
