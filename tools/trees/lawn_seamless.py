"""Бесшовное фото газона для шейдера травы (pilot_lawn.gdshader).

Берёт textures/pilot/lawn_alb.jpg (своё фото газона), убирает крупные перепады яркости
(их шейдер добавляет сам, пятнами по 3–8 м) и делает края бесшовными: поверх кадра кладётся
тот же кадр, сдвинутый на половину, через неровную маску-пятна — шов уходит в середину
и прячется под пятнами исходника.

    python tools/trees/lawn_seamless.py [вход] [выход]
"""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

src = sys.argv[1] if len(sys.argv) > 1 else "textures/pilot/lawn_alb.jpg"
dst = sys.argv[2] if len(sys.argv) > 2 else "textures/pilot/lawn_ph.jpg"

a = np.asarray(Image.open(src).convert("RGB")).astype(np.float64) / 255.0
lin = a ** 2.2
h, w, _ = lin.shape

# 1) убрать крупные перепады: делим на сильно размытую яркость (по кругу — края учитываются)
lum = (lin * [0.2126, 0.7152, 0.0722]).sum(-1)
low = gaussian_filter(lum, sigma=w / 16, mode="wrap")
lin = lin * (lum.mean() / np.maximum(low, 1e-4))[..., None]

# 2) бесшовность: четыре копии кадра — исходник, сдвиг на половину по обеим осям, только по высоте,
#    только по ширине. У каждой свои швы (края или крест посередине); каждая точка берётся из той копии,
#    чей ближайший шов от неё дальше всего (так до шва всегда не меньше четверти кадра). Граница между
#    копиями неровная (шум) и узкая — без двоения.
rng = np.random.default_rng(7)
yy, xx = np.mgrid[0:h, 0:w]
dx_e = np.minimum(xx, w - 1 - xx) / w; dx_m = np.abs(xx - w / 2) / w
dy_e = np.minimum(yy, h - 1 - yy) / h; dy_m = np.abs(yy - h / 2) / h
cands = [(lin, np.minimum(dx_e, dy_e)),
         (np.roll(np.roll(lin, h // 2, 0), w // 2, 1), np.minimum(dx_m, dy_m)),
         (np.roll(lin, h // 2, 0), np.minimum(dx_e, dy_m)),
         (np.roll(lin, w // 2, 1), np.minimum(dx_m, dy_e))]
ws = []
for i, (_, d) in enumerate(cands):
    nz = gaussian_filter(rng.random((h, w)), sigma=w / 48, mode="wrap")
    nz = (nz - nz.mean()) / nz.std()
    ws.append(np.exp(160.0 * (d + nz * 0.03)))
tot = sum(ws)
out = sum(c * (wi / tot)[..., None] for (c, _), wi in zip(cands, ws))

out = np.clip(out, 0, 1) ** (1 / 2.2)
Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(dst, quality=93)
b = np.asarray(Image.open(dst)).astype(float)
print("готово:", dst, "шов Л-П", round(np.abs(b[:, 0] - b[:, -1]).mean(), 1),
      "соседние", round(np.abs(b[:, 1] - b[:, 0]).mean(), 1))
