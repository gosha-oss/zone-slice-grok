"""Уровни Соборної площі для сборщика в Blender (tools/pilot/sobornaya_build.py).

python3 tools/pilot/sobornaya_levels.py <папка city> <выход sobornaya_levels.json>

Берёт из готовых данных города высоты дорог и тротуаров вокруг площади (бульвар Шевченка,
ул. Байди Вишневецького, ул. Мірошниченка, проезд вдоль фасада) и пишет их в координатах площади:
s — вдоль фасада Обласної ради, d — от фасада к бульвару, z — от уровня у входа (31.70 м в игре).
Площадь внутри — по проекту (ступени, газоны), а края подгоняются под эти высоты.
"""
import gzip, struct, json, sys, math, os

D = sys.argv[1]; OUT = sys.argv[2]
U = 0.0625; CHUNK = 256.0
BASE = 31.70
O = (705.5, -1121.6); UU = (0.7563498, 0.6541674); NN = (-0.6541674, 0.7563498)
S0, S1, D1 = -8.05, 110.3, 74.55     # края модели: тротуары улиц слева/справа, бордюр бульвара

meta = json.load(open(os.path.join(D, "city.json")))
g = gzip.decompress(open(os.path.join(D, "geo.bin"), "rb").read())
nx, nz = struct.unpack_from("<II", g, 4)
x0, z0 = float(meta["x0"]), float(meta["z0"])

def sd(x, z):
    dx, dz = x - O[0], z - O[1]
    return dx * UU[0] + dz * UU[1], dx * NN[0] + dz * NN[1]

def W(s, d):
    return O[0] + s * UU[0] + d * NN[0], O[1] + s * UU[1] + d * NN[1]

def roads_in(cx, cz):
    off, ln = struct.unpack_from("<II", g, 12 + (cz * nx + cx) * 8)
    if ln == 0: return []
    p = off; ox = x0 + cx * CHUNK; oz = z0 + cz * CHUNK
    p += 1 + g[off] * 130
    nb = struct.unpack_from("<H", g, p)[0]; p += 2
    for _ in range(nb):
        p += 15 + g[p + 1] * 4
    nr = struct.unpack_from("<H", g, p)[0]; p += 2
    out = []
    for _ in range(nr):
        cls, w, sf = g[p], g[p + 1] * 0.25, g[p + 3]; npts = struct.unpack_from("<H", g, p + 4)[0]; p += 6
        pts = []
        for k in range(npts):
            a, b, y = struct.unpack_from("<hhh", g, p); pts.append((ox + a * U, oz + b * U, y * 0.01)); p += 6
        out.append((cls, w, sf, pts))
    return out

chunks = set()
for s in range(-30, 140, 16):
    for d in range(-20, 100, 16):
        x, z = W(s, d); chunks.add((int((x - x0) // CHUNK), int((z - z0) // CHUNK)))
roads = [r for c in chunks for r in roads_in(*c)]

def line_samples(pred):
    """точки (s, d, z) дорог, где pred(cls, w, sf, s, d) истинно"""
    out = []
    for cls, w, sf, pts in roads:
        q = [(*sd(x, z), y - BASE) for x, z, y in pts]
        for a, b in zip(q, q[1:]):
            n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 1.0))
            for k in range(n + 1):
                t = k / n; p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)
                if pred(cls, w, sf, p[0], p[1]): out.append(p)
    return out

def table(samples, key, lo, hi, step):
    """усреднение по ячейкам вдоль оси key (0 — s, 1 — d)"""
    tab = []
    v = lo
    while v <= hi + 1e-6:
        near = [p[2] for p in samples if abs(p[key] - v) <= step * 0.75]
        if near: tab.append([round(v, 2), round(sum(near) / len(near), 3)])
        v += step
    return tab

# бульвар: ближняя проезжая часть (класс 1, ось у d ≈ 80)
boul = table(line_samples(lambda c, w, sf, s, d: c == 1 and 76 < d < 84 and S0 - 6 < s < S1 + 6), 0, S0 - 4, S1 + 4, 4.0)
# тротуар ул. Байди Вишневецького у левого края, ул. Мірошниченка — у правого
left = table(line_samples(lambda c, w, sf, s, d: c == 5 and abs(s - (S0 - 0.75)) < 1.2 and 0 < d < D1 + 3), 1, 0, D1 + 2, 3.0)
right = table(line_samples(lambda c, w, sf, s, d: c == 5 and abs(s - (S1 + 0.8)) < 1.2 and 0 < d < D1 + 3), 1, 0, D1 + 2, 3.0)
svc = line_samples(lambda c, w, sf, s, d: c == 3 and 14 < d < 21)
def at_s(samples, sv):
    near = sorted(samples, key=lambda p: abs(p[0] - sv))[:3]
    return round(sum(p[2] for p in near) / len(near), 3)
road_left, road_right = at_s(svc, S0), at_s(svc, S1)

# фонари из OpenStreetMap (точки highway=street_lamp внутри площади) — список в city_fix.json не нужен,
# их координаты записаны здесь один раз (OSM, правка 2026): s, d
LAMPS = [[1.9, 25.7], [2.0, 37.6], [2.2, 43.2], [2.0, 60.8], [22.6, 60.8], [22.6, 46.8], [22.6, 33.2], [40.6, 33.0],
         [40.7, 25.6], [59.2, 25.6], [59.4, 32.7], [98.0, 60.4], [77.1, 61.1], [78.1, 57.4], [97.8, 38.2], [97.8, 43.2],
         [77.2, 46.4], [77.2, 32.8], [98.1, 25.7]]

# проектные уровни: три марша по 3 ступени от полосы плитки к бульвару (как на фото 2015 г.: два марша
# у дороги перед входом и один у бульвара); подступенок 15 и 12 см
RA = RB = 0.15; RF = 0.12
z_front = min(p[1] for p in boul if 0 <= p[0] <= 70) + 0.15       # тротуар у бульвара — на 15 см выше дороги
LV = {"s0": S0, "s1": S1, "d1": D1, "z_strip": round(z_front + 3 * (RA + RB + RF), 3), "rise_a": RA, "rise_b": RB, "rise_f": RF,
      "boul": [[s, round(z, 3)] for s, z in boul], "left": left, "right": right,
      "road_left": road_left, "road_right": road_right, "ramp_left_from": 10.0, "ramp_right_from": 92.0, "lamps": LAMPS}
json.dump(LV, open(OUT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("полоса плитки z=%.2f, тротуар у бульвара z=%.2f, проезд: слева %.2f справа %.2f" % (LV["z_strip"], z_front, road_left, road_right))
print("бульвар:", boul[:3], "…", boul[-3:])
print("слева:", left[:3], "…", left[-3:]); print("справа:", right[:3], "…", right[-3:])
