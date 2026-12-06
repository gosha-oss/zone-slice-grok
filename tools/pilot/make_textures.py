"""Текстуры пилота центра (здания высокого уровня) → textures/pilot/.

python3 tools/pilot/make_textures.py <папка 02_processed> [<папка новых 2K>]

Берёт плитки из пакета 02_processed (цвет 2K, нормали и ORM 1K) под ролями материалов,
а интерьеры за окнами и циферблат рисует сам (своё, без чужих картинок).
Если во второй папке есть limestone_2K.jpg / granite_2K.jpg / redgranite_2K.jpg (свои генерации Flow,
в пакете это P01 / P02 / P03; газон P04 → lawn_eq_2K.jpg и клумба P05 → flowers_heal_2K.jpg после
выравнивания тона и сшивки краёв) — они
заменяют временные плитки камня и гранита (нормали/ORM для них считаются здесь же).
"""
import os, sys, shutil, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SRC = sys.argv[1]
NEW = sys.argv[2] if len(sys.argv) > 2 else ""
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "textures", "pilot")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(185)

ROLES = {           # роль → плитка пакета
    "stone": "G01_concrete_grey",       # временно, пока нет своего известняка
    "granite": "G01_concrete_grey",     # временно, пока нет своего гранита
    "granite_red": "G01_concrete_grey", # временно, пока нет своего красного гранита
    "lawn": "G01_concrete_grey",        # только своя (P04), запасная плитка — заглушка
    "flowers": "G01_concrete_grey",     # только своя (P05), запасная плитка — заглушка
    "roof": "G05_metal_painted_peeling",
    "wood": "G08_wood_old_grey",
    "stucco": "B08_stucco_rough_grey",
    "plaster": "B09_stucco_smooth_grey",
    "brick": "B01_brick_red",
    "asphalt": "A01_asphalt_old",
}

def maps_from_color(img):
    """Нормали и ORM из цвета (для своих генераций без готовых карт): рельеф = сглаженная яркость."""
    g = np.asarray(img.convert("L").resize((1024, 1024), Image.LANCZOS), dtype=np.float32) / 255.0
    hgt = g - np.asarray(Image.fromarray((g * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(18)), dtype=np.float32) / 255.0
    hgt = np.asarray(Image.fromarray(((hgt * 0.5 + 0.5).clip(0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)), dtype=np.float32) / 255.0
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 2.2
    dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 2.2
    n = np.dstack([-dx, dy, np.ones_like(dx)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    nrm = Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8))
    ao = (1.0 - (0.5 - hgt).clip(0, 0.5) * 0.8)
    rough = (0.78 + (0.5 - g) * 0.25).clip(0.55, 0.95)
    orm = Image.fromarray((np.dstack([ao, rough, np.zeros_like(ao)]) * 255).astype(np.uint8))
    return nrm, orm

for role, tile in ROLES.items():
    tid = tile.split("_")[0]
    d = os.path.join(SRC, tile)
    own = os.path.join(NEW, {"stone": "limestone_2K.jpg", "granite": "granite_2K.jpg", "granite_red": "redgranite_2K.jpg",
                               "lawn": "lawn_eq_2K.jpg", "flowers": "flowers_heal_2K.jpg"}.get(role, "-")) if NEW else ""
    if own and os.path.exists(own):
        im = Image.open(own).convert("RGB")
        if im.size[0] > 2048: im = im.resize((2048, 2048), Image.LANCZOS)
        im.save(os.path.join(OUT, role + "_alb.jpg"), quality=92)
        nrm, orm = maps_from_color(im)
        nrm.save(os.path.join(OUT, role + "_nrm.png")); orm.save(os.path.join(OUT, role + "_orm.png"))
        print(role, "← свой", own)
        continue
    shutil.copy(os.path.join(d, tid + "_color.jpg"), os.path.join(OUT, role + "_alb.jpg"))
    shutil.copy(os.path.join(d, tid + "_normal.png"), os.path.join(OUT, role + "_nrm.png"))
    shutil.copy(os.path.join(d, tid + "_orm.png"), os.path.join(OUT, role + "_orm.png"))
    print(role, "←", tile)

# ---------- интерьеры за окнами: атлас 4×2, клетка 512 ----------
C = 512
atlas = Image.new("RGB", (C * 4, C * 2))

def room(base=(70, 64, 58), lamp=False, cabinet=True, seed=0):
    r = np.random.default_rng(seed)
    a = np.zeros((C, C, 3), np.float32)
    y = np.linspace(0, 1, C)[:, None]
    wall = np.array(base, np.float32) * (0.75 + 0.35 * (1 - y))       # светлее к потолку
    a[:] = wall[:, None, :] if wall.ndim == 2 else wall
    a[:int(C * 0.08)] *= 0.82                                         # потолок
    floor0 = int(C * 0.78)
    a[floor0:] = np.array(base, np.float32) * 0.45                    # пол
    if cabinet:
        x0 = int(r.uniform(0.05, 0.55) * C); w = int(r.uniform(0.18, 0.35) * C)
        a[int(C * 0.40):floor0, x0:x0 + w] = np.array((58, 44, 32), np.float32) * r.uniform(0.7, 1.1)
        a[int(C * 0.40):int(C * 0.42), x0:x0 + w] *= 1.3
    if lamp:
        a[int(C * 0.06):int(C * 0.09), int(C * 0.25):int(C * 0.75)] = (235, 238, 230)
        glow = np.exp(-((np.arange(C)[:, None] - C * 0.1) ** 2) / (2 * (C * 0.18) ** 2))
        a += glow[:, :, None] * 40
    return a

def tulle(a, opacity=0.62, seed=0):
    r = np.random.default_rng(seed)
    x = np.arange(C)[None, :]
    folds = 0.5 + 0.5 * np.sin(x / C * math.pi * 2 * r.uniform(9, 14) + np.sin(x / 37.0) * 1.3)
    t = np.full((C, C), 0.0, np.float32) + folds * 0.25 + 0.75
    col = np.array((236, 234, 226), np.float32)
    m = opacity * (0.75 + 0.25 * folds)
    return a * (1 - m[..., None]) + (col * t[..., None]) * m[..., None]

def curtains(a, col, open_frac=0.55, seed=0):
    r = np.random.default_rng(seed)
    x = np.arange(C)
    w = int(C * (1 - open_frac) / 2)
    for side in (0, 1):
        xs = x[:w] if side == 0 else x[C - w:]
        sh = 0.75 + 0.25 * np.sin(xs / C * math.pi * 2 * 6)
        if side == 0: a[:, :w] = col * sh[None, :, None]
        else: a[:, C - w:] = col * sh[None, :, None]
    return a

def blinds(a, vertical=True, lowered=1.0):
    if vertical:
        x = np.arange(C)
        s = 0.82 + 0.18 * ((x // 22) % 2) - 0.08 * ((x % 22) < 2)
        a[:] = np.array((205, 206, 200), np.float32) * s[None, :, None]
    else:
        y = np.arange(int(C * lowered))
        s = 0.85 + 0.15 * np.sin(y / 9.0 * math.pi) ** 2
        a[:len(y)] = np.array((222, 222, 216), np.float32) * s[:, None, None]
    return a

cells = []
cells.append(tulle(room(seed=1), 0.7, 1))                                                   # 0 тюль
cells.append(curtains(tulle(room(lamp=True, seed=2), 0.35, 2), np.array((150, 128, 92), np.float32), 0.5, 2))  # 1 шторы + тюль
cells.append(blinds(room(seed=3), True))                                                     # 2 вертикальные жалюзи
cells.append(blinds(room(lamp=True, seed=4), False, 0.55))                                   # 3 горизонтальные наполовину
cells.append(room(base=(40, 38, 36), seed=5) * 0.7)                                          # 4 тёмная комната
cells.append(room(base=(92, 88, 78), lamp=True, seed=6))                                     # 5 кабинет со светом
cells.append(curtains(room(seed=7), np.array((120, 96, 70), np.float32), 0.1, 7))            # 6 шторы задёрнуты
c7 = tulle(room(seed=8), 0.55, 8)                                                            # 7 тюль + цветок на подоконнике
yy, xx = np.mgrid[0:C, 0:C]
pot = ((xx - C * 0.7) ** 2 / (C * 0.07) ** 2 + (yy - C * 0.86) ** 2 / (C * 0.05) ** 2) < 1
leaf = ((xx - C * 0.7) ** 2 / (C * 0.14) ** 2 + (yy - C * 0.72) ** 2 / (C * 0.13) ** 2) < 1
c7[leaf] = c7[leaf] * 0.35 + np.array((40, 80, 36)) * 0.65
c7[pot] = (130, 70, 50)
cells.append(c7)
for k, a in enumerate(cells):
    a = a + rng.normal(0, 3.0, a.shape)
    im = Image.fromarray(a.clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
    atlas.paste(im, ((k % 4) * C, (k // 4) * C))
atlas.save(os.path.join(OUT, "interior_atlas.png"))

# ---------- циферблат ----------
S = 512
cf = Image.new("RGB", (S, S), (236, 232, 220)); d = ImageDraw.Draw(cf)
for k in range(60):
    a = 2 * math.pi * k / 60
    r0 = S * (0.40 if k % 5 else 0.36); r1 = S * 0.45
    d.line([(S/2 + r0 * math.sin(a), S/2 - r0 * math.cos(a)), (S/2 + r1 * math.sin(a), S/2 - r1 * math.cos(a))],
           fill=(25, 25, 25), width=(9 if k % 5 == 0 else 3))
def hand(a, L, w):
    d.line([(S/2, S/2), (S/2 + L * math.sin(a), S/2 - L * math.cos(a))], fill=(20, 20, 20), width=w)
hand(2 * math.pi * 10.2 / 12, S * 0.24, 14); hand(2 * math.pi * 0.17, S * 0.36, 9)
d.ellipse([S/2 - 12, S/2 - 12, S/2 + 12, S/2 + 12], fill=(20, 20, 20))
cf.save(os.path.join(OUT, "clock.png"))
# средняя яркость цветовых карт — шейдер перекрашивает плитку, сохраняя рисунок
import json
lum = {}
for role in ROLES:
    g = np.asarray(Image.open(os.path.join(OUT, role + "_alb.jpg")).convert("RGB").resize((256, 256)), dtype=np.float32) / 255.0
    lum[role] = round(float((g * [0.299, 0.587, 0.114]).sum(axis=2).mean()), 4)
json.dump(lum, open(os.path.join(OUT, "lum.json"), "w"), indent=1)
print("яркость:", lum)
print("готово:", sorted(os.listdir(OUT)))
