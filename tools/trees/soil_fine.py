"""Земля клумбы: из своего фото земли (S01_bed_soil.jpg) — мелкая тёмная рыхлая земля без светлых камешков.

Светлые серые камешки и сухие щепки закрашиваются землёй вокруг (по маске яркости), крупные комья
сглаживаются, тон чуть темнее и влажнее (клумбы поливают). Края бесшовные — как у фото газона.
Пишет textures/pilot/bed_soil_alb.jpg, _nrm.png, _orm.png (1024).

    python tools/trees/soil_fine.py <S01_bed_soil.jpg>
"""
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, median_filter, binary_dilation

src = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "textures", "pilot")
full = np.asarray(Image.open(src).convert("RGB")).astype(np.float64) / 255.0
# берём кусок 1024 и делаем края бесшовными: полоса у начала смешивается с продолжением кадра за концом
# (без повторов внутри плитки)
T, B = 1024, 110
blk = full[:T + B, :T + B]
w = np.clip(np.arange(B) / B, 0, 1)
w = w * w * (3 - 2 * w)
a = blk[:T + B, :T].copy()
a[:B] = blk[T:T + B, :T] * (1 - w)[:, None, None] + blk[:B, :T] * w[:, None, None]
a = a[:T]
right = blk[:T, T:T + B].copy()
right[:B] = blk[T:T + B, T:T + B] * (1 - w)[:, None, None] + blk[:B, T:T + B] * w[:, None, None]
a[:, :B] = right * (1 - w)[None, :, None] + a[:, :B] * w[None, :, None]
lum = a @ [0.299, 0.587, 0.114]
sat = a.max(-1) - a.min(-1)
local = gaussian_filter(lum, 12, mode="wrap")
# светлые камешки и щепки: заметно светлее окружения
mask = (lum > local + 0.2) & (lum > 0.38)
mask = binary_dilation(mask, iterations=2)
# закрашиваем землёй из другого места того же кадра (сохраняется зерно), а не размытием
fill = a.copy()
todo = mask.copy()
for (dy, dx) in [(137, 291), (411, 59), (263, 517), (59, 733)]:
    src_ = np.roll(np.roll(a, dy, 0), dx, 1)
    ok_ = ~np.roll(np.roll(mask, dy, 0), dx, 1) & todo
    fill[ok_] = src_[ok_]
    todo &= ~ok_
soft = gaussian_filter(mask.astype(float), 2.0, mode="wrap")[..., None]
b = a * (1 - soft) + fill * soft
# крупные светлые грани комьев — тише; общий тон темнее и чуть теплее (влажная земля)
bl = b @ [0.299, 0.587, 0.114]
hi = np.clip((bl - gaussian_filter(bl, 6, mode="wrap") - 0.03) / 0.1, 0, 1)[..., None]
b = b * (1 - hi * 0.35)
b = b * [0.82, 0.79, 0.66]
alb = np.clip(b, 0, 1)
Image.fromarray((alb * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "bed_soil_alb.jpg"), quality=92)

# нормали и ORM из яркости (мелкий рельеф комочков)
g = alb @ [0.299, 0.587, 0.114]
hgt = g - gaussian_filter(g, 14, mode="wrap")
hgt = gaussian_filter(hgt, 0.8, mode="wrap")
hgt = hgt / (np.abs(hgt).max() + 1e-6) * 0.5
dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 2.0
dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 2.0
n = np.dstack([-dx, dy, np.ones_like(dx)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(OUT, "bed_soil_nrm.png"))
ao = 1.0 - np.clip(-hgt, 0, 0.5) * 0.9
rough = np.clip(0.88 + (0.2 - g) * 0.3, 0.7, 0.97)
Image.fromarray((np.dstack([ao, rough, np.zeros_like(ao)]) * 255).astype(np.uint8)).save(os.path.join(OUT, "bed_soil_orm.png"))
print("земля клумбы: закрашено камешков", round(mask.mean() * 100, 1), "% кадра; средний тон",
      np.round(alb.reshape(-1, 3).mean(0), 3))
