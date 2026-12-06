"""Текстуры дерева для площадей пилота: ветка липы (вырезка с пурпурного фона) и кора липы.

python3 tools/pilot/make_tree_textures.py <папка raw пакета 01_generated_2K>

Z11 — ветка липы на пурпурном фоне → leaf_linden.png (RGBA 1024, края без пурпурной каймы),
Z04 — кора липы → bark_linden_alb.jpg + нормали/ORM (из цвета).
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

RAW = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "textures", "pilot")

# ---------- ветка ----------
a = np.asarray(Image.open(os.path.join(RAW, "Z11.jpg")).convert("RGB"), dtype=np.float32) / 255.0
r, g, b = a[..., 0], a[..., 1], a[..., 2]
# пурпурный фон: красный и синий высокие, зелёный низкий
mag = np.clip(((r + b) * 0.5 - g - 0.18) / 0.22, 0.0, 1.0)
alpha = 1.0 - mag
alpha = ndimage.gaussian_filter(alpha, 0.8)
alpha = np.clip((alpha - 0.35) / 0.3, 0.0, 1.0)
# убрать пурпур из полупрозрачных краёв: цвет края = цвет ближайшего листа
solid = alpha > 0.95
idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
fill = a[idx[0], idx[1]]
rgb = np.where(solid[..., None], a, fill)
# рамка по листьям
ys, xs = np.where(alpha > 0.05)
y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
pad = 12
y0, x0 = max(0, y0 - pad), max(0, x0 - pad); y1, x1 = min(a.shape[0], y1 + pad), min(a.shape[1], x1 + pad)
side = max(y1 - y0, x1 - x0)
cy, cx = (y0 + y1) // 2, (x0 + x1) // 2
y0 = max(0, cy - side // 2); x0 = max(0, cx - side // 2)
rgba = np.dstack([rgb, alpha])[y0:y0 + side, x0:x0 + side]
im = Image.fromarray((rgba * 255).astype(np.uint8), "RGBA").resize((1024, 1024), Image.LANCZOS)
im.save(os.path.join(OUT, "leaf_linden.png"))
print("ветка: рамка", (x0, y0, side), "непрозрачных", round(float((alpha > 0.5).mean()), 3))

# ---------- кора ----------
bk = Image.open(os.path.join(RAW, "Z04.jpg")).convert("RGB").resize((1024, 1024), Image.LANCZOS)
bk.save(os.path.join(OUT, "bark_linden_alb.jpg"), quality=92)
gg = np.asarray(bk.convert("L"), dtype=np.float32) / 255.0
hgt = gg - ndimage.gaussian_filter(gg, 12)
dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 3.0
dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 3.0
n = np.dstack([-dx, dy, np.ones_like(dx)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(OUT, "bark_linden_nrm.png"))
print("кора готова")
