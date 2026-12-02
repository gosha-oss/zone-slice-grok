#!/usr/bin/env python3
"""
fit_k.py — подбор поправки высот на деревья и дома (для tools/build_city.py: CANOPY_K, BUILD_K).

Идея: радар SRTM «видит» верхушки деревьев и крыши, поэтому лес и кварталы выглядят выше земли.
Для окон ~770 м (96 клеток) с лесом/домами подгоняем:  высота = плавная поверхность (парабола) + k_кроны·крона + k_домов·(высота·доля домов).
Парабола берёт на себя настоящий уклон местности, поэтому k показывает только то, что связано с кронами и домами.
Это оценка, а не точное измерение: разброс между окнами большой (см. печать).

Запуск:  python3 fit_k.py SRC     (в SRC: N49E031.hgt.gz, N49E032.hgt.gz, chm_city.tif, *.osm.pbf)
"""
import sys, os, math, gzip, glob
import numpy as np, rasterio, osmium
from PIL import Image, ImageDraw
from scipy import ndimage
SRC = sys.argv[1] if len(sys.argv) > 1 else "."
S, W, N, E = 49.34, 31.90, 49.53, 32.20
LAT0, LON0 = (S + N) / 2, (W + E) / 2
p = math.radians(LAT0)
MLAT = 111132.92 - 559.82 * math.cos(2 * p) + 1.175 * math.cos(4 * p)
MLON = 111412.84 * math.cos(p) - 93.5 * math.cos(3 * p)
CHUNK, CELL, CPC = 256.0, 8.0, 32
NX = int(math.ceil((E - W) * MLON / CHUNK)); NZ = int(math.ceil((N - S) * MLAT / CHUNK))
X0, Z0 = -NX * CHUNK / 2, -NZ * CHUNK / 2
GW, GH = NX * CPC + 1, NZ * CPC + 1

def load_hgt(n):
    with gzip.open(os.path.join(SRC, n + ".hgt.gz"), "rb") as f:
        return np.frombuffer(f.read(), dtype=">i2").reshape(3601, 3601).astype(np.float32)
dem = np.hstack([load_hgt("N49E031")[:, :-1], load_hgt("N49E032")])
gx = X0 + np.arange(GW) * CELL; gz = Z0 + np.arange(GH) * CELL
lon = LON0 + gx / MLON; lat = LAT0 - gz / MLAT
RR, CC = np.meshgrid((50 - lat) * 3600, (lon - 31) * 3600, indexing="ij")
raw = ndimage.map_coordinates(dem, [RR, CC], order=1, mode="nearest").astype(np.float32)

# крона на сетке игры (как в build_city.py)
R = 6378137.0
mx = R * np.radians(lon); my = R * np.log(np.tan(np.pi / 4 + np.radians(lat) / 2))
with rasterio.open(os.path.join(SRC, "chm_city.tif")) as s:
    a = s.read(1); T = s.transform
f = 5; h = (a.shape[0] // f) * f; w = (a.shape[1] // f) * f
b = a[:h, :w].reshape(h // f, f, w // f, f).mean(axis=(1, 3)).astype(np.float32); del a
bj = ((mx - T.c) / T.a - f / 2) / f; bi = ((my - T.f) / T.e - f / 2) / f
J, I = np.meshgrid(bj, bi)
C = ndimage.map_coordinates(b, [I, J], order=1, mode="nearest")
inside = (J >= 0) & (J <= b.shape[1] - 1) & (I >= 0) & (I <= b.shape[0] - 1)

# дома: высота × доля клетки
def proj(la, lo): return (lo - LON0) * MLON, -(la - LAT0) * MLAT
polys = []
def num(v):
    try: return float(str(v).replace(",", ".").split(";")[0])
    except ValueError: return None
class Hd(osmium.SimpleHandler):
    def way(self, w):
        t = w.tags
        if "building" not in t or t["building"] == "no" or not w.is_closed() or len(w.nodes) < 4: return
        pts = []
        for n in w.nodes:
            if not n.location.valid(): return
            pts.append(proj(n.location.lat, n.location.lon))
        polys.append((pts, num(t.get("height")) if "height" in t else None, num(t.get("building:levels")) if "building:levels" in t else None))
Hd().apply_file(glob.glob(os.path.join(SRC, "*.osm.pbf"))[0], locations=True)
SS = 2
img = Image.new("F", (GW * SS, GH * SS), 0.0); d = ImageDraw.Draw(img)
for pts, hh, lv in polys:
    ar = abs(sum(u[0] * v[1] - v[0] * u[1] for u, v in zip(pts, pts[1:] + pts[:1]))) / 2
    hv = hh if hh and 1.5 < hh < 200 else (lv * 3 + 0.8 if lv and 0 < lv < 60 else (3.0 if ar < 45 else 5.5 if ar < 230 else 8.0 if ar < 700 else 11.0))
    d.polygon([((x - X0) / CELL * SS, (z - Z0) / CELL * SS) for x, z in pts], fill=float(hv))
B = np.asarray(img, dtype=np.float32).reshape(GH, SS, GW, SS).mean(axis=(1, 3))

Cs = ndimage.gaussian_filter(C, 2.0); Bs = ndimage.gaussian_filter(B, 2.0)
m = ndimage.binary_erosion(inside, iterations=6)
water = (ndimage.maximum_filter(raw, 5) - ndimage.minimum_filter(raw, 5)) < 0.3
res = []
Wn = 96
for j in range(0, GH - Wn, 48):
    for i in range(0, GW - Wn, 48):
        sl = (slice(j, j + Wn), slice(i, i + Wn))
        mm = m[sl] & ~water[sl]
        if mm.mean() < 0.9: continue
        c = Cs[sl][mm]; bb = Bs[sl][mm]
        if c.std() < 1.0 and bb.std() < 0.8: continue
        yy, xx = np.mgrid[j:j + Wn, i:i + Wn]; x_ = xx[mm] - i; y_ = yy[mm] - j
        A = np.c_[np.ones(mm.sum()), x_, y_, x_ ** 2, y_ ** 2, x_ * y_, c, bb]
        sol, *_ = np.linalg.lstsq(A, raw[sl][mm], rcond=None)
        res.append((sol[-2], sol[-1], c.std(), bb.std()))
res = np.array(res)
wc = res[:, 2] ** 2; wb = res[:, 3] ** 2
print("окон:", len(res))
print("k кроны: медиана %.2f, взвешенное %.2f, квартили %s" % (np.median(res[:, 0]), (res[:, 0] * wc).sum() / wc.sum(), np.round(np.percentile(res[:, 0], [25, 75]), 2)))
print("k домов: медиана %.2f, взвешенное %.2f, квартили %s" % (np.median(res[:, 1]), (res[:, 1] * wb).sum() / wb.sum(), np.round(np.percentile(res[:, 1], [25, 75]), 2)))
