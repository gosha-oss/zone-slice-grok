"""Атласы для травы и клумб из вырезанных частей (tools/trees/leaf_cut.py).

python3 tools/trees/plant_atlases.py <папка травинок> <папка бегонии> <папка textures/pilot>

grass_tufts.png (1024×1024): две полосы «пучков» травы по 1024×512 — низ полосы = земля.
    0 — подстриженный газон (густо, травинки 45–100 % высоты), 1 — газон подлиннее, с сухими травинками.
    Низ травинок темнее (тень в гуще), кончики светлее; розовый налёт с краёв кончиков убран.
begonia_atlas.png (2048×2048): листья 4×3 клеток по 512 (черенок у низа клетки), цветы — две нижние строки
    8×2 клеток по 256 (цветок по центру). Цвет за краем продолжен (без ореолов).
"""
import os, sys, json, math, random
import numpy as np
from PIL import Image
from scipy import ndimage

GR, BG, OUT = sys.argv[1], sys.argv[2], sys.argv[3]

def load(d):
    L = json.load(open(os.path.join(d, "leaves.json")))
    return [(np.asarray(Image.open(os.path.join(d, l["file"])).convert("RGBA"), np.float32) / 255.0, l) for l in L]

def bleed(a):
    solid = a[..., 3] > 0.5
    if not solid.any():
        return a
    idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    a[..., :3] = np.where(solid[..., None], a[..., :3], a[..., :3][idx[0], idx[1]])
    return a

def fix_tip(im):
    """розовый налёт (пурпурный фон) на тонких кончиках → сухая солома"""
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    pink = np.clip((b - g * 0.8) / 0.08, 0, 1) * np.clip((r - g) / 0.05, 0, 1) * (im[..., 3] > 0.02)
    straw = np.stack([0.74 + 0 * r, 0.68 + 0 * r, 0.45 + 0 * r], -1) * (0.75 + 0.25 * im[..., :3].mean(-1, keepdims=True))
    im[..., :3] = im[..., :3] * (1 - pink[..., None]) + straw * pink[..., None]
    return im

def paste(dst, src, x, y):
    """альфа-наложение src на dst (оба float RGBA), (x, y) — левый верх"""
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y); x1, y1 = min(dst.shape[1], x + w), min(dst.shape[0], y + h)
    if x1 <= x0 or y1 <= y0:
        return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x]; d = dst[y0:y1, x0:x1]
    a = s[..., 3:4]
    d[..., :3] = s[..., :3] * a + d[..., :3] * (1 - a)
    d[..., 3:4] = a + d[..., 3:4] * (1 - a)

# ---------- трава ----------
blades = load(GR)
rng = random.Random(11)
W, H = 1024, 512
atlas = np.zeros((1024, 1024, 4), np.float32)
for band, (n, hmin, hmax, dry) in enumerate(((340, 0.40, 1.0, 0.04), (260, 0.50, 1.0, 0.16))):
    canvas = np.zeros((H, W, 4), np.float32)
    order = sorted(range(n), key=lambda _: rng.random())
    for k in order:
        b, info = blades[rng.randrange(len(blades))]
        bh = int(H * rng.uniform(hmin, hmax))
        bw = max(5, int(b.shape[1] * bh / b.shape[0] * rng.uniform(0.8, 1.15)))   # 3–5 мм на карточке 28 см
        im = np.asarray(Image.fromarray((b * 255).astype(np.uint8), "RGBA").resize((bw, bh), Image.LANCZOS), np.float32) / 255.0
        im = fix_tip(im.copy())
        # наклон травинки
        ang = rng.gauss(0, 9)
        im = np.asarray(Image.fromarray((im * 255).astype(np.uint8), "RGBA").rotate(ang, resample=Image.BICUBIC, expand=True), np.float32) / 255.0
        # низ темнее, кончик светлее
        hh = im.shape[0]
        grad = np.linspace(1.08, 0.55, hh)[:, None, None]
        im[..., :3] *= grad
        if rng.random() < dry:
            im[..., :3] = im[..., :3] * 0.5 + np.array([0.62, 0.56, 0.36]) * 0.5 * im[..., :3].mean(-1, keepdims=True) * 2.0
        x = rng.randrange(-bw // 2, W - bw // 2)
        paste(canvas, im, x, H - im.shape[0] + rng.randrange(0, 6))
    atlas[band * H:(band + 1) * H] = canvas
atlas = bleed(atlas)
atlas[..., 3] = np.clip((atlas[..., 3] - 0.1) / 0.8, 0, 1)
Image.fromarray((np.clip(atlas, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "grass_tufts.png"))
print("трава: grass_tufts.png, травинок", len(blades))

# ---------- бегония ----------
parts = load(BG)
leaves = [p for p in parts if p[1]["rgb"][1] > p[1]["rgb"][0]]
flowers = [p for p in parts if p[1]["rgb"][1] <= p[1]["rgb"][0]]
S = 2048
atl = np.zeros((S, S, 4), np.float32)
info = {"leaves": [], "flowers": []}
for i, (im, l) in enumerate(leaves[:12]):
    cell = 512; pad = 20
    cx, cy = (i % 4) * cell, (i // 4) * cell
    h, w = im.shape[:2]; k = min((cell - 2 * pad) / w, (cell - pad) / h)
    r = np.asarray(Image.fromarray((im * 255).astype(np.uint8), "RGBA").resize((int(w * k), int(h * k)), Image.LANCZOS), np.float32) / 255.0
    x0 = cx + (cell - r.shape[1]) // 2; y0 = cy + cell - r.shape[0] - 2
    atl[y0:y0 + r.shape[0], x0:x0 + r.shape[1]] = r
    info["leaves"].append({"u0": cx / S, "v0": cy / S, "cell": cell / S, "w": r.shape[1] / cell, "h": r.shape[0] / cell})
for i, (im, l) in enumerate(flowers[:16]):
    cell = 256; pad = 10
    cx, cy = (i % 8) * cell, 1536 + (i // 8) * cell
    h, w = im.shape[:2]; k = min((cell - 2 * pad) / w, (cell - 2 * pad) / h)
    r = np.asarray(Image.fromarray((im * 255).astype(np.uint8), "RGBA").resize((int(w * k), int(h * k)), Image.LANCZOS), np.float32) / 255.0
    x0 = cx + (cell - r.shape[1]) // 2; y0 = cy + (cell - r.shape[0]) // 2
    atl[y0:y0 + r.shape[0], x0:x0 + r.shape[1]] = r
    red = l["rgb"][1] < 0.30
    info["flowers"].append({"u0": cx / S, "v0": cy / S, "cell": cell / S, "w": r.shape[1] / cell, "h": r.shape[0] / cell, "red": red})
atl[..., 3] = ndimage.grey_erosion(atl[..., 3], size=(3, 3))
atl = bleed(atl)
Image.fromarray((np.clip(atl, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "begonia_atlas.png"))
json.dump(info, open(os.path.join(OUT, "begonia_atlas.json"), "w"), indent=1)
print("бегония: листьев", len(info["leaves"]), "цветов", len(info["flowers"]))
