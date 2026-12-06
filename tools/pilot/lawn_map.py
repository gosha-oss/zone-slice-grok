"""Карта газона площади → textures/pilot/sobornaya_lawn_map.png (+ .json с привязкой).

Одна картинка, 4 см на пиксель, в координатах площади (s — вдоль фасада, d — от фасада):
  R — вытоптано (0..1): круги у стволов и фонарей, тропинки, где срезают углы газона;
  G — расстояние до края газона (бордюр, край клумбы), 0..1 м;
  B — кочки и просадки: 0,5 + высота / (2·AMP), высота до ±AMP, у краёв и на вытоптанном — ноль;
  A — 0,5 обычная трава; ниже — проплешина (0 — земля видна), выше — куртина клевера (1 — сплошной клевер).
Куртины клевера (центр, радиус) пишутся и в .json — по ним pilot_green.gd ставит листья и белые головки.
Её читают шейдер газона (pilot_lawn.gdshader) и расстановка цветов/сорняков (pilot_green.gd) — одинаково.

    python tools/pilot/lawn_map.py
"""
import json, os, re
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
green = json.load(open(os.path.join(ROOT, "world/pilot/sobornaya_green.json")))
gd = open(os.path.join(ROOT, "world/pilot/pilot.gd"), encoding="utf-8").read()

PX = 0.04
AMP = 0.05
S0, S1, D0, D1 = 0.4, 99.4, 24.4, 62.2
W, H = int(round((S1 - S0) / PX)), int(round((D1 - D0) / PX))
ss = S0 + (np.arange(W) + 0.5) * PX
dd = D0 + (np.arange(H) + 0.5) * PX
S, D = np.meshgrid(ss, dd)          # [строка = d, столбец = s]

# --- газон: объединение прямоугольников минус клумбы ---
lawn = np.zeros((H, W), bool)
for (a0, a1, b0, b1) in green["lawns"]:
    lawn |= (S >= a0) & (S <= a1) & (D >= b0) & (D <= b1)
e = 2.0 / green["bed_exp"]
for (a0, a1, b0, b1) in green["beds"]:
    cs, cd, rs, rd = (a0 + a1) / 2, (b0 + b1) / 2, (a1 - a0) / 2, (b1 - b0) / 2
    k = (np.abs((S - cs) / rs) ** e + np.abs((D - cd) / rd) ** e) ** (1 / e)
    lawn &= k >= 1.0
edge = distance_transform_edt(lawn) * PX            # до ближайшего «не газона», м

# --- вытоптано ---
def const_list(name):
    i = gd.index("const " + name + " := [") + len("const " + name + " := ")
    depth, j = 0, i
    while True:
        depth += {"[": 1, "]": -1}.get(gd[j], 0)
        j += 1
        if depth == 0:
            break
    body = gd[i + 1:j - 1]
    return [[float(x) for x in re.findall(r"-?\d+\.?\d*", it)] for it in re.findall(r"\[([^\[\]]+)\]", body)]

wear = np.zeros((H, W), np.float32)
def disc(cs, cd, r, k):
    dist = np.hypot(S - cs, D - cd) / r
    np.maximum(wear, k * (1 - np.clip((dist - 0.35) / 0.65, 0, 1)) ** 1.5, out=wear)
def seg(a, b, w, k):
    a, b = np.array(a), np.array(b)
    ab = b - a; L2 = ab @ ab
    t = np.clip(((S - a[0]) * ab[0] + (D - a[1]) * ab[1]) / L2, 0, 1)
    dist = np.hypot(S - (a[0] + t * ab[0]), D - (a[1] + t * ab[1])) / w
    ends = np.minimum(t, 1 - t) / 0.18                      # к концам тропинка сходит на нет
    np.maximum(wear, k * (1 - np.clip(dist, 0, 1)) ** 1.3 * np.clip(ends, 0.35, 1), out=wear)

for t in const_list("TREES"):
    disc(t[0], t[1], 0.45, 0.95)
for l in const_list("LAMPS"):
    disc(l[0], l[1], 0.40, 0.7)
# тропинки: на выступающих углах газона люди срезают путь (дуга ~2 м от угла)
rects = green["lawns"]
def inside_any(s, d):
    return any(a0 <= s <= a1 and b0 <= d <= b1 for (a0, a1, b0, b1) in rects)
corners = []
for (a0, a1, b0, b1) in rects:
    for (cs, cd, ds, dd_) in [(a0, b0, 1, 1), (a1, b0, -1, 1), (a0, b1, 1, -1), (a1, b1, -1, -1)]:
        # выступающий угол: снаружи по диагонали — не газон, а по сторонам — тоже не газон
        if not inside_any(cs - ds * 0.3, cd - dd_ * 0.3) and not inside_any(cs - ds * 0.3, cd + dd_ * 0.3) \
           and not inside_any(cs + ds * 0.3, cd - dd_ * 0.3):
            corners.append((cs, cd, ds, dd_))
# только углы у входов на площадь (у дороги и бульвара углы не срезают — там борт и ограждение)
ENTRY = [(23.4, 34.0), (41.5, 33.9), (58.1, 33.8), (76.3, 33.8), (23.4, 61.6), (76.3, 61.3)]
for (cs, cd, ds, dd_) in corners:
    if min(np.hypot(cs - x, cd - y) for (x, y) in ENTRY) > 0.6:
        continue
    L = 2.1
    seg((cs + ds * L, cd + dd_ * 0.15), (cs + ds * 0.15, cd + dd_ * L), 0.42, 0.85)
    disc(cs + ds * 0.5, cd + dd_ * 0.5, 0.9, 0.6)

# --- шум (свои поля, без внешних библиотек) ---
rng = np.random.default_rng(1206)
def field(scale_m, seed):
    r = np.random.default_rng(seed).random((H, W))
    f = gaussian_filter(r, sigma=scale_m / PX / 2.5)
    return (f - f.mean()) / (f.std() + 1e-9)

# кочки и просадки: крупные (≈2,5 м) + мелкие (≈1 м)
h = field(2.6, 11) * 0.6 + field(1.2, 12) * 0.4
h = h / np.abs(h).max()
fade = np.clip(edge / 0.6, 0, 1) ** 2 * (1 - np.clip(wear * 1.2, 0, 1))
relief = h * AMP * fade
# проплешины: несколько пятен по 1–2 м, где трава реже
b = field(1.8, 13)
bare = np.clip((b - 1.9) / 0.8, 0, 1) * 0.75
bare = np.maximum(bare, np.clip(wear - 0.2, 0, 1) * 0.6)
# куртины клевера: ~1 на 25 м², радиус 0,4–1,2 м, не у краёв и не на тропинках; край куртины рваный
cr = np.random.default_rng(1207)
spots = []
for (a0, a1, b0, b1) in green["lawns"]:
    for _ in range(int((a1 - a0) * (b1 - b0) / 25.0)):
        cs, cd = cr.uniform(a0 + 0.6, a1 - 0.6), cr.uniform(b0 + 0.6, b1 - 0.6)
        ix, iy = int((cs - S0) / PX), int((cd - D0) / PX)
        if not lawn[iy, ix] or edge[iy, ix] < 0.5 or wear[iy, ix] > 0.3:
            continue
        spots.append([round(cs, 3), round(cd, 3), round(cr.uniform(0.4, 1.2), 3)])
clover = np.zeros((H, W), np.float32)
rag = field(0.35, 14)
for (cs, cd, r) in spots:
    dist = np.hypot(S - cs, D - cd) / r + rag * 0.12
    np.maximum(clover, np.clip((1.05 - dist) / 0.25, 0, 1), out=clover)
clover *= (1 - bare)

img = np.dstack([
    np.clip(wear, 0, 1),
    np.clip(edge / 1.0, 0, 1),
    np.clip(0.5 + relief / (2 * AMP), 0, 1),
    np.clip(0.5 - 0.5 * bare + 0.5 * clover, 0, 1) * lawn + 0.5 * (~lawn),
])
out_png = os.path.join(ROOT, "textures/pilot/sobornaya_lawn_map.png")
Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(out_png)
meta = {"s0": S0, "d0": D0, "w_m": W * PX, "h_m": H * PX, "px": PX, "amp": AMP, "w": W, "h": H, "clover": spots,
        "corners_cut": len([c for c in corners if min(np.hypot(c[0] - x, c[1] - y) for (x, y) in ENTRY) <= 0.6])}
json.dump(meta, open(os.path.join(ROOT, "world/pilot/sobornaya_lawn_map.json"), "w"), indent=1)
print("карта газона:", W, "×", H, "пикс;", meta, "; кочки ±", round(float(np.abs(relief).max()) * 100, 1), "см;",
      "проплешины", round(float((bare > 0.2).mean()) * 100, 1), "% площади; куртин клевера", len(spots))
