"""Карта травинок для объёмного газона (слои-«ворс» в шейдере world/pilot/pilot_lawn.gdshader).

python3 tools/trees/grass_shell_tex.py <выход.png> [--size 1024] [--blades 2600] [--seed 7]

Плитка без шва, 0,5 × 0,5 м. Каждая травинка — вытянутое пятно 3–6 мм × 1–1,5 мм под своим углом:
  R — высота «конуса» травинки (1 у основания по центру, к краю и к верху меньше: слой на высоте k
      видит сечение травинки, которое сужается к кончику — травинка заострённая);
  G — оттенок травинки (0…1, номер в палитре шейдера);
  B — сухой кончик (1 — светлая соломенная верхушка);
  A — номер травинки (случайное число — для своего наклона и дрожания).
"""
import sys, math, random
import numpy as np
from PIL import Image

out = sys.argv[1]
a = sys.argv[2:]
S = int(a[a.index("--size") + 1]) if "--size" in a else 1024
N = int(a[a.index("--blades") + 1]) if "--blades" in a else 2600
rng = random.Random(int(a[a.index("--seed") + 1]) if "--seed" in a else 7)
TILE = 0.5                      # метров на плитку
px = S / TILE                   # пикселей на метр

R = np.zeros((S, S), np.float32)
G = np.zeros((S, S), np.float32)
B = np.zeros((S, S), np.float32)
A = np.zeros((S, S), np.float32)
for _ in range(N):
    cx, cy = rng.random() * S, rng.random() * S
    h = rng.uniform(0.45, 1.0) ** 0.7                    # своя высота
    L = rng.uniform(3.0, 6.0) / 1000 * px * 0.5         # полуширина листа, px
    W = rng.uniform(0.6, 0.9) / 1000 * px               # полутолщина, px
    ang = rng.random() * math.pi
    ca, sa = math.cos(ang), math.sin(ang)
    hue = rng.random()
    dry = 1.0 if rng.random() < 0.10 else 0.0
    rid = rng.random()
    r = int(math.ceil(L)) + 2
    for oy in range(-r, r + 1):
        for ox in range(-r, r + 1):
            u = (ox * ca + oy * sa) / L
            v = (-ox * sa + oy * ca) / W
            d = u * u + v * v
            if d >= 1.0:
                continue
            val = h * (1.0 - math.sqrt(d)) ** 0.8
            x, y = int(cx + ox) % S, int(cy + oy) % S
            if val > R[y, x]:
                R[y, x] = val; G[y, x] = hue; B[y, x] = dry; A[y, x] = rid
img = np.dstack([R, G, B, A])
Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA").save(out)
print("травинок", N, "покрытие основания", round(float((R > 0.05).mean()), 3))
