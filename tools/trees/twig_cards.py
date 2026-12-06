"""Карточки веток для деревьев (дальние и большие деревья): 4 ветки на атлас 2×2 по 1024 px.

python3 tools/trees/twig_cards.py <папка исходников L01…L10> <рабочая папка> <папка textures/trees>

Для каждой породы: вырезка частей с листа (tools/trees/leaf_cut.py) → 4 ветки:
  spray — простые листья поочерёдно на прутике (липа, клён, каштан, берёза, тополь, плодовые);
  fan   — готовые веточки/сложные листья веером из одной точки (акация, ива, сосна, ель).
Низ клетки по центру — место крепления к ветке. Нижние листья темнее (тень от верхних), часть листьев — изнанкой.
Выход: <порода>_cards.png (RGBA 2048) и <порода>_cards.json (высота карточки в метрах).
"""
import os, sys, json, math, random, subprocess
import numpy as np
from PIL import Image
from scipy import ndimage

SRC, WORK, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
HERE = os.path.dirname(os.path.abspath(__file__))
os.makedirs(OUT, exist_ok=True)

# порода: исходник, способ, высота карточки (м), длина листа/веточки (м), листьев на карточке, вырезка
SPECIES = {
    "linden":   dict(src="L01_linden_leaves.jpg", mode="spray", card_m=0.50, item_m=0.085, n=(9, 13), cut=["--erode", "3"]),
    "maple":    dict(src="L02_maple.jpg",         mode="spray", card_m=0.62, item_m=0.13,  n=(7, 10), cut=["--erode", "3"]),
    "chestnut": dict(src="L03_chestnut.jpg",      mode="spray", card_m=0.85, item_m=0.26,  n=(4, 6),  cut=["--erode", "3"]),
    "birch":    dict(src="L04_birch.jpg",         mode="spray", card_m=0.40, item_m=0.055, n=(12, 17), cut=["--erode", "2", "--min", "2500"]),
    "poplar":   dict(src="L05_poplar.jpg",        mode="spray", card_m=0.48, item_m=0.085, n=(9, 12), cut=["--erode", "3"]),
    "robinia":  dict(src="L06_robinia.jpg",       mode="fan",   card_m=0.62, item_m=0.26,  n=(4, 6),  cut=["--erode", "2", "--min", "4000"]),
    "willow":   dict(src="L07_willow.jpg",        mode="fan",   card_m=0.70, item_m=0.40,  n=(4, 6),  cut=["--erode", "1", "--min", "3000", "--orient", "petiole"]),
    "fruit":    dict(src="L08_fruit.jpg",         mode="spray", card_m=0.38, item_m=0.07,  n=(9, 13), cut=["--erode", "3"]),
    "pine":     dict(src="L09_pine.jpg",          mode="fan",   card_m=0.55, item_m=0.30,  n=(3, 4),  cut=["--erode", "1", "--min", "8000", "--keep", "any", "--orient", "none"]),
    "spruce":   dict(src="L10_spruce.jpg",        mode="fan",   card_m=0.60, item_m=0.34,  n=(3, 4),  cut=["--erode", "1", "--min", "8000", "--keep", "any", "--orient", "none"]),
}
CELL = 1024

def to_f(im): return np.asarray(im, np.float32) / 255.0
def to_im(a): return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA")

def paste(dst, src, x, y, shade=None):
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y); x1, y1 = min(dst.shape[1], x + w), min(dst.shape[0], y + h)
    if x1 <= x0 or y1 <= y0: return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x]; d = dst[y0:y1, x0:x1]
    a = s[..., 3:4]
    if shade is not None:                     # тень от листа на то, что уже лежит ниже
        d[..., :3] *= 1.0 - a * shade
    else:
        d[..., :3] = s[..., :3] * a + d[..., :3] * (1 - a)
        d[..., 3:4] = a + d[..., 3:4] * (1 - a)

def rot(a, deg, sx=1.0):
    im = to_im(a)
    if sx != 1.0:
        im = im.resize((max(2, int(im.size[0] * sx)), im.size[1]), Image.LANCZOS)
    return to_f(im.rotate(deg, resample=Image.BICUBIC, expand=True))

def load_parts(sp, p):
    d = os.path.join(WORK, sp)
    if not os.path.exists(os.path.join(d, "leaves.json")):
        subprocess.run([sys.executable, os.path.join(HERE, "leaf_cut.py"), os.path.join(SRC, p["src"]), d] + p["cut"], check=True)
    L = json.load(open(os.path.join(d, "leaves.json")))
    parts = []
    for l in L:
        a = to_f(Image.open(os.path.join(d, l["file"])).convert("RGBA"))
        pale = sum(l["rgb"]) / 3.0 > 0.47        # изнанка светлее
        parts.append((a, pale))
    return parts

def twig_line(cv, pts, w0, w1, color=(0.33, 0.25, 0.18)):
    """прутик: ломаная толщиной w0→w1 px"""
    n = len(pts)
    for i in range(n - 1):
        (xa, ya), (xb, yb) = pts[i], pts[i + 1]
        L = max(1, int(math.hypot(xb - xa, yb - ya)))
        for k in range(L):
            t = k / L; x = xa + (xb - xa) * t; y = ya + (yb - ya) * t
            w = w0 + (w1 - w0) * ((i + t) / (n - 1))
            r = max(1, int(w / 2))
            y0, y1 = int(y) - r, int(y) + r + 1; x0, x1 = int(x) - r, int(x) + r + 1
            if y0 < 0 or x0 < 0 or y1 > cv.shape[0] or x1 > cv.shape[1]: continue
            cv[y0:y1, x0:x1, :3] = np.array(color)
            cv[y0:y1, x0:x1, 3] = 1.0

def make_spray(parts, p, rng):
    cv = np.zeros((CELL, CELL, 4), np.float32)
    ppm = CELL / p["card_m"]
    n = rng.randint(*p["n"])
    # прутик из низа клетки вверх с лёгким изгибом
    bend = rng.uniform(-0.12, 0.12)
    top = 0.86
    pts = [(CELL / 2 + math.sin(t * 2.0) * bend * CELL * 0.5 * t, CELL - 2 - t * top * CELL) for t in np.linspace(0, 1, 12)]
    twig_line(cv, pts, 9, 3)
    order = list(range(n))
    leaves = []
    side = 1 if rng.random() < 0.5 else -1
    for k in order:
        t = 0.14 + 0.86 * (k + rng.uniform(0.0, 0.5)) / n
        i = min(len(pts) - 2, int(t * (len(pts) - 1)))
        x, y = pts[i]
        side = -side
        ang = side * rng.uniform(32, 68) * (1.0 - 0.5 * t) + rng.gauss(0, 6)
        if k == n - 1: ang = rng.gauss(0, 8)                    # верхушечный лист
        a, pale = parts[rng.randrange(len(parts))]
        if pale and rng.random() < 0.55:                         # изнанок меньше
            a, pale = parts[rng.randrange(len(parts))]
        L = p["item_m"] * ppm * rng.uniform(0.75, 1.15) * (1.08 - 0.2 * t)
        s = L / a.shape[0]
        im = to_f(to_im(a).resize((max(2, int(a.shape[1] * s)), max(2, int(a.shape[0] * s))), Image.LANCZOS))
        im = rot(im, -ang, sx=rng.uniform(0.7, 1.0))           # поворот и наклон (сжатие поперёк)
        im[..., :3] *= rng.uniform(0.88, 1.08)
        # черенок (низ листа) — в точку на прутике
        h, w = im.shape[:2]
        ra = math.radians(ang)
        bx = x + math.sin(ra) * 0.0; by = y
        cx = int(bx - w / 2 + math.sin(ra) * h / 2); cy = int(by - h / 2 - math.cos(ra) * h / 2)
        leaves.append((rng.random(), im, cx, cy))
    # сначала дальние (тёмные), затем ближние; на нижние ложится тень
    leaves.sort(key=lambda q: q[0])
    for depth, im, cx, cy in leaves:
        paste(cv, im, cx + 6, cy + 8, shade=0.32)
        im2 = im.copy(); im2[..., :3] *= 0.80 + 0.25 * depth
        paste(cv, im2, cx, cy)
    return cv

def make_fan(parts, p, rng):
    cv = np.zeros((CELL, CELL, 4), np.float32)
    ppm = CELL / p["card_m"]
    n = rng.randint(*p["n"])
    items = []
    for k in range(n):
        a, _ = parts[rng.randrange(len(parts))]
        ang = (k - (n - 1) / 2) / max(1, (n - 1) / 2) * rng.uniform(25, 42) + rng.gauss(0, 6)
        L = p["item_m"] * ppm * rng.uniform(0.75, 1.05)
        s = L / max(a.shape[0], a.shape[1] * 0.8)
        im = to_f(to_im(a).resize((max(2, int(a.shape[1] * s)), max(2, int(a.shape[0] * s))), Image.LANCZOS))
        im = rot(im, -ang, sx=rng.uniform(0.75, 1.0))
        im[..., :3] *= rng.uniform(0.85, 1.08)
        h, w = im.shape[:2]
        ra = math.radians(ang)
        bx, by = CELL / 2 + rng.gauss(0, 12), CELL - 4
        cx = int(bx - w / 2 + math.sin(ra) * h / 2); cy = int(by - h / 2 - math.cos(ra) * h / 2)
        items.append((rng.random(), im, cx, cy))
    items.sort(key=lambda q: q[0])
    for depth, im, cx, cy in items:
        paste(cv, im, cx + 6, cy + 8, shade=0.30)
        im2 = im.copy(); im2[..., :3] *= 0.80 + 0.25 * depth
        paste(cv, im2, cx, cy)
    return cv

def bleed(a):
    solid = a[..., 3] > 0.5
    if solid.any():
        idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
        a[..., :3] = np.where(solid[..., None], a[..., :3], a[..., :3][idx[0], idx[1]])
    return a

only = sys.argv[4].split(",") if len(sys.argv) > 4 else list(SPECIES)
for sp in only:
    p = SPECIES[sp]
    parts = load_parts(sp, p)
    rng = random.Random(hash(sp) & 0xFFFF)
    atlas = np.zeros((2 * CELL, 2 * CELL, 4), np.float32)
    cover = []
    for c in range(4):
        cv = make_spray(parts, p, rng) if p["mode"] == "spray" else make_fan(parts, p, rng)
        cover.append(round(float((cv[..., 3] > 0.5).mean()), 3))
        atlas[(c // 2) * CELL:(c // 2 + 1) * CELL, (c % 2) * CELL:(c % 2 + 1) * CELL] = cv
    atlas = bleed(atlas)
    to_im(atlas).save(os.path.join(OUT, sp + "_cards.png"))
    json.dump({"card_m": p["card_m"], "cover": cover, "parts": len(parts)}, open(os.path.join(OUT, sp + "_cards.json"), "w"))
    print(sp, "частей", len(parts), "заполнение", cover)
