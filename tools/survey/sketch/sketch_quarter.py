#!/usr/bin/env python3
"""Эскиз сборки домов на одном квартале (Момота 1–9, Луначарка): дома по паспорту, входы, балконы, деревья, заборы."""
import sys, math, json, gzip, glob, struct, pickle, numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage
from shapely.geometry import Polygon, box

BLD = pickle.load(open("/tmp/sk_buildings.pkl", "rb")); ROADS = pickle.load(open("/tmp/sk_roads.pkl", "rb"))
BAR = pickle.load(open("/tmp/sk_barriers.pkl", "rb"))
X0, Z0, CELL, GW, GH = BLD["X0"], BLD["Z0"], BLD["CELL"], BLD["GW"], BLD["GH"]
Hf = np.load("/tmp/sk_Hf.npy")
b_ = gzip.open("/tmp/city_final/terrain.bin").read(); gw, gh = struct.unpack("<II", b_[4:12])
COVER = np.frombuffer(b_[12 + gw * gh * 2:], dtype=np.uint8).reshape(gh, gw)
WIN = (-2500.0, -2235.0, -2350.0, -2105.0)       # x0, x1, z0, z1 (м, z — на юг)

def hgt(x, z):
    return float(ndimage.map_coordinates(Hf, [[(z - Z0) / CELL], [(x - X0) / CELL]], order=1, mode="nearest")[0])
def hgt_arr(xs, zs):
    return ndimage.map_coordinates(Hf, [(np.asarray(zs) - Z0) / CELL, (np.asarray(xs) - X0) / CELL], order=1, mode="nearest")
def inwin(x, z, m=0): return WIN[0] - m <= x <= WIN[1] + m and WIN[2] - m <= z <= WIN[3] + m

# ---------- паспорт (из claude/игра-01-паспорт-луначарки.md, квартал Момота 1–9) ----------
PASSPORT = {
    "9": dict(side="N", n=2, bal="S", wall=(176, 168, 152), note="серо-бежевая панель, 1–2 подъезда с севера"),
    "7": dict(side="N", n=2, bal="S", wall=(176, 168, 152), note="серо-бежевая панель, 1–2 подъезда с севера"),
    "5": dict(side="N", n=2, bal="S", wall=(214, 196, 160), note="бежевая мелкая плитка, 1–2 подъезда с севера"),
    "3": dict(side="E", n=6, bal="W", wall=(212, 198, 166), foot=(98, 140, 92), note="бежевая панель, низ зелёный, 6 подъездов с востока"),
    "1": dict(side="N", n=3, bal="NS", wall=(214, 196, 160), note="бежевая мелкая плитка, 3 подъезда с севера"),
}
KIND_WALL = {0: (200, 190, 176), 1: (226, 214, 190), 2: (186, 180, 168), 3: (160, 160, 158), 4: (150, 150, 146), 5: (214, 200, 170), 6: (200, 186, 170), 7: (236, 232, 222)}
ROOF_FLAT = (96, 96, 98); ROOF_HIP = (150, 70, 58)

# ---------- камера ----------
class Cam:
    def __init__(self, az_deg, el_deg, scale, cx, cz, W, H):
        a = math.radians(az_deg); self.el = math.radians(el_deg)
        self.f = (-math.sin(a), -math.cos(a))               # куда смотрим (восток, север)
        self.r = (self.f[1], -self.f[0])                     # вправо на экране
        self.s = scale; self.cx = cx; self.cz = cz; self.W = W; self.H = H
    def p(self, x, y, z):
        e, n = x - self.cx, -(z - self.cz)
        sx = e * self.r[0] + n * self.r[1]
        dh = e * self.f[0] + n * self.f[1]                   # дальше от камеры — больше
        up = y * math.cos(self.el) + dh * math.sin(self.el)
        return (self.W / 2 + sx * self.s, self.H * 0.56 - up * self.s)
    def depth(self, x, y, z):
        e, n = x - self.cx, -(z - self.cz)
        return (e * self.f[0] + n * self.f[1]) * math.cos(self.el) - y * math.sin(self.el)
    def facing(self, nx_e, nz_n):                            # нормаль стены (восток, север) смотрит на камеру?
        return nx_e * self.f[0] + nz_n * self.f[1] < -1e-6

def shade(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)
LIGHT = (-0.55, 0.45)                                        # свет с запада-юго-запада (восток, север)
def wall_k(ne, nn): return 0.62 + 0.38 * max(0.0, ne * LIGHT[0] + nn * LIGHT[1])

TREE_COL = {"poplar": (112, 150, 78), "ash": (96, 140, 74), "maple": (110, 150, 70), "acacia": (122, 156, 84), "linden": (92, 136, 70), "birch": (130, 164, 92), "walnut": (96, 132, 66),
            "pine": (48, 94, 62), "spruce": (40, 84, 58), "oak": (88, 126, 64), "willow": (128, 160, 96), "fruit": (120, 156, 90), "apple": (124, 160, 92), "cherry": (122, 156, 88)}
def tree_color(sp):
    return TREE_COL.get(sp, (104, 144, 76))

def load_trees():
    pr = BLD
    out = []
    for f in glob.glob("/home/claude/walk/trees/out/trees_*.json"):
        d = json.load(open(f))
        for t in d["trees"]:
            x = (t["lon"] - pr["LON0"]) * pr["MLON"]; z = -(t["lat"] - pr["LAT0"]) * pr["MLAT"]
            if inwin(x, z, 0): out.append((x, z, t["h"], t["r"], t["sp"], t["src"]))
    return out
TREES = load_trees()

# ---------- геометрия ----------
def edges(pts):
    n = len(pts); out = []
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        dx, dz = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dz)
        if L < 0.3: continue
        # полигон по часовой в (x,z) → наружу: (dz, -dx)/L в координатах (x,z); в (восток, север) = (dz, +dx)/L … проверим знак через центр
        out.append((a, b, L, dx / L, dz / L))
    return out

def poly_orient(pts):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))

def outward(a, b, pts):
    dx, dz = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dz)
    o = poly_orient(pts)
    nx, nz = (dz / L, -dx / L) if o > 0 else (-dz / L, dx / L)      # в (x,z)
    # проверка: точка чуть наружу от середины не внутри
    mx, mz = (a[0] + b[0]) / 2 + nx * 0.5, (a[1] + b[1]) / 2 + nz * 0.5
    if Polygon(pts).contains(__import__("shapely.geometry", fromlist=["Point"]).Point(mx, mz)):
        nx, nz = -nx, -nz
    return nx, nz                                                     # (восток, юг)

SIDE_VEC = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}    # (x, z)

def draw_scene(cam, title, fn, size=(1500, 1180), show=("entrances", "balconies")):
    SS = 2
    LABELS.clear()
    W, H = size[0] * SS, size[1] * SS
    cam = Cam(cam[0], cam[1], cam[2] * SS, (WIN[0] + WIN[1]) / 2, (WIN[2] + WIN[3]) / 2, W, H)
    img = Image.new("RGB", (W, H), (214, 226, 236)); d = ImageDraw.Draw(img)
    P = lambda x, y, z: cam.p(x, y, z)
    # небо-градиент
    for yy in range(H):
        t = yy / H; d.line([(0, yy), (W, yy)], fill=(int(190 + 40 * t), int(214 + 22 * t), int(236 + 10 * t)))
    # --- земля ---
    st = 4.0
    xs = np.arange(WIN[0], WIN[1] + st, st); zs = np.arange(WIN[2], WIN[3] + st, st)
    xs = np.minimum(xs, WIN[1]); zs = np.minimum(zs, WIN[3])
    XX, ZZ = np.meshgrid(xs, zs); HH = hgt_arr(XX.ravel(), ZZ.ravel()).reshape(XX.shape)
    ci = np.clip(((XX - X0) / CELL).round().astype(int), 0, GW - 1); cj = np.clip(((ZZ - Z0) / CELL).round().astype(int), 0, GH - 1)
    cov = COVER[cj, ci]
    GCOL = {0: (150, 160, 120), 1: (124, 156, 92), 2: (84, 122, 70), 3: (96, 140, 180), 4: (214, 200, 150), 5: (156, 168, 118), 6: (150, 148, 142), 7: (176, 170, 112), 8: (120, 150, 110), 9: (168, 168, 156)}
    # юбка-основание (как у макета)
    SK = (92, 74, 58); bot = float(HH.min()) - 5.0
    for (ax, az, bx, bz) in [(WIN[0], WIN[2], WIN[1], WIN[2]), (WIN[1], WIN[2], WIN[1], WIN[3]), (WIN[1], WIN[3], WIN[0], WIN[3]), (WIN[0], WIN[3], WIN[0], WIN[2])]:
        n_ = 40; pa = []; pb = []
        for t_ in np.linspace(0, 1, n_):
            xx = ax + (bx - ax) * t_; zz = az + (bz - az) * t_
            pa.append(P(xx, hgt(xx, zz), zz)); pb.append(P(xx, bot, zz))
        d.polygon(pa + pb[::-1], fill=SK, outline=shade(SK, 0.7))
    quads = []
    for j in range(len(zs) - 1):
        for i in range(len(xs) - 1):
            pts3 = [(xs[i], HH[j, i], zs[j]), (xs[i + 1], HH[j, i + 1], zs[j]), (xs[i + 1], HH[j + 1, i + 1], zs[j + 1]), (xs[i], HH[j + 1, i], zs[j + 1])]
            dep = cam.depth(xs[i] + st / 2, HH[j, i], zs[j] + st / 2)
            c = GCOL.get(int(cov[j, i]), GCOL[0])
            sl = (HH[j, i + 1] - HH[j, i]) * (-LIGHT[0]) / st + (HH[j + 1, i] - HH[j, i]) * (LIGHT[1]) / st   # лёгкий рельефный тон
            k = 1.0 + 1.2 * max(-0.25, min(0.25, sl * 0.6))
            quads.append((dep, [P(*q) for q in pts3], shade(c, k)))
    quads.sort(key=lambda q: -q[0])
    for dep, poly, col in quads: d.polygon(poly, fill=col)
    # --- дороги и дорожки ---
    from shapely.geometry import LineString
    RC = {0: (84, 84, 88), 1: (84, 84, 88), 2: (92, 92, 94), 3: (110, 108, 104), 4: (150, 130, 100), 5: (196, 188, 170), 6: (176, 166, 150)}
    road_polys = []
    for r in ROADS:
        if r["bridge"] or r["cls"] == 7: continue
        pts = r["pts"]
        if not any(inwin(x, z, 30) for x, z in pts): continue
        poly = LineString(pts).buffer(max(r["w"], 1.2) / 2, cap_style=2)
        poly = poly.intersection(box(WIN[0], WIN[2], WIN[1], WIN[3]))
        if poly.is_empty: continue
        geoms = [poly] if poly.geom_type == "Polygon" else list(poly.geoms)
        for g in geoms:
            ext = list(g.exterior.coords)
            ys = hgt_arr([q[0] for q in ext], [q[1] for q in ext]) + 0.08 + (0.03 if r["cls"] == 5 else 0)
            road_polys.append((r["cls"], [P(q[0], y, q[1]) for q, y in zip(ext, ys)]))
    for cls, poly in sorted(road_polys, key=lambda t: -t[0]): d.polygon(poly, fill=RC.get(cls, (100, 100, 100)))
    # --- заборы ---
    for b in BAR:
        if b["t"] not in ("fence", "wall", "hedge", "retaining_wall"): continue
        pts = b["pts"]
        if not any(inwin(x, z, 5) for x, z in pts): continue
        hh = {"fence": 1.7, "wall": 2.0, "hedge": 1.2, "retaining_wall": 1.4}[b["t"]]
        col = (124, 92, 70) if b["t"] != "hedge" else (80, 120, 64)
        items = []
        for a, c2 in zip(pts, pts[1:]):
            if not (inwin(*a, 0) and inwin(*c2, 0)): continue
            ya = hgt(*a); yc = hgt(*c2)
            items.append((cam.depth((a[0] + c2[0]) / 2, ya, (a[1] + c2[1]) / 2), [P(a[0], ya, a[1]), P(c2[0], yc, c2[1]), P(c2[0], yc + hh, c2[1]), P(a[0], ya + hh, a[1])], col))
        for dep, poly, c3 in items: d.polygon(poly, fill=shade(c3, 0.85), outline=shade(c3, 0.55))
    # --- объекты (дома, деревья) по глубине ---
    objs = []
    for b in BLD["buildings"]:
        if inwin(b["cx"], b["cz"], 0): objs.append(("b", cam.depth(b["cx"], b["base"], b["cz"]), b))
    for t in TREES: objs.append(("t", cam.depth(t[0], hgt(t[0], t[1]), t[1]), t))
    objs.sort(key=lambda o: -o[1])
    for kind, dep, o in objs:
        if kind == "t": draw_tree(d, cam, o, SS)
        else: draw_building(d, cam, o, SS, show)
    img = img.resize(size, Image.LANCZOS)
    return annotate(img, cam, SS, size, title)

def draw_tree(d, cam, t, SS):
    x, z, h, r, sp, src = t
    y0 = hgt(x, z)
    col = tree_color(sp); conif = sp in ("pine", "spruce")
    # тень
    sx, sy = cam.p(x + 0.5 * h * 0.3, y0, z + 0.5 * h * 0.3)
    rr = r * cam.s
    d.ellipse([sx - rr * 1.1, sy - rr * 0.38, sx + rr * 1.1, sy + rr * 0.38], fill=(96, 120, 84))
    tx, ty = cam.p(x, y0, z); cx_, cy_ = cam.p(x, y0 + h * 0.55, z)
    d.line([(tx, ty), (cx_, cy_)], fill=(86, 66, 48), width=max(2, int(cam.s * 0.28)))
    if conif:
        top = cam.p(x, y0 + h, z); bl = cam.p(x - r * cam.r[0] * 0.9, y0 + h * 0.2, z + r * cam.r[1] * 0.9 * 0); 
        d.polygon([(top[0], top[1]), (cx_ - rr * 0.95, cy_ + rr * 0.9), (cx_ + rr * 0.95, cy_ + rr * 0.9)], fill=shade(col, 0.95), outline=shade(col, 0.6))
    else:
        d.ellipse([cx_ - rr, cy_ - rr * 1.1, cx_ + rr, cy_ + rr * 0.9], fill=shade(col, 0.88), outline=shade(col, 0.62))
        d.ellipse([cx_ - rr * 0.62, cy_ - rr * 0.98, cx_ + rr * 0.35, cy_ - rr * 0.1], fill=shade(col, 1.12))

def draw_building(d, cam, b, SS, show):
    pts = b["pts"]; h = b["h"]; kind = b["kind"]
    num = b["tags"].get("addr:housenumber", "")
    street = b["tags"].get("addr:street", "")
    pp = PASSPORT.get(num) if "Момота" in street and abs(b["cx"] + 2330) < 160 else None
    wallc = pp["wall"] if pp else KIND_WALL.get(kind, (200, 190, 176))
    ybase = b["lo"] - 0.2; ytop = b["base"] + h
    if pp and id(b) not in ENTR: plan_facades(b, pp)
    if pp: LABELS.append((b, num, pp, ytop))
    # стены
    walls = []
    for a, c in zip(pts, pts[1:] + pts[:1]):
        L = math.hypot(c[0] - a[0], c[1] - a[1])
        if L < 0.3: continue
        nx, nz = outward(a, c, pts)
        ne, nn = nx, -nz
        if not cam.facing(ne, nn): continue
        walls.append((cam.depth((a[0] + c[0]) / 2, b["base"], (a[1] + c[1]) / 2), a, c, L, ne, nn))
    walls.sort(key=lambda w: -w[0])
    for dep, a, c, L, ne, nn in walls:
        k = wall_k(ne, nn)
        poly = [cam.p(a[0], ybase, a[1]), cam.p(c[0], ybase, c[1]), cam.p(c[0], ytop, c[1]), cam.p(a[0], ytop, a[1])]
        d.polygon(poly, fill=shade(wallc, k))
        if pp and pp.get("foot"):
            fh = 3.0
            d.polygon([cam.p(a[0], ybase, a[1]), cam.p(c[0], ybase, c[1]), cam.p(c[0], b["base"] + fh, c[1]), cam.p(a[0], b["base"] + fh, a[1])], fill=shade(pp["foot"], k))
        if kind in (2, 0, 5, 6) and h > 8 and L > 6:                       # окна и этажи
            nfl = int(round((h - 0.8) / 3.0))
            nb = max(1, int(L // 3.0))
            ux, uz = (c[0] - a[0]) / L, (c[1] - a[1]) / L
            wc = shade(wallc, k * 0.55) if pp else shade(wallc, k * 0.7)
            for fl in range(1 if (pp and pp.get("foot")) else 0, nfl):
                yy = b["base"] + 0.9 + fl * 3.0
                for j in range(nb):
                    s0 = (j + 0.5) * L / nb - 0.7; s1 = s0 + 1.4
                    q = [cam.p(a[0] + ux * s0, yy, a[1] + uz * s0), cam.p(a[0] + ux * s1, yy, a[1] + uz * s1), cam.p(a[0] + ux * s1, yy + 1.4, a[1] + uz * s1), cam.p(a[0] + ux * s0, yy + 1.4, a[1] + uz * s0)]
                    d.polygon(q, fill=wc)
        # входы и балконы по паспорту
        if pp:
            for (ea, ec, px_, pz_, ux_, uz_) in ENTR.get(id(b), []):
                if (ea, ec) == (a, c) and "entrances" in show:
                    draw_entrance_at(d, cam, b, px_, pz_, ux_, uz_, nx, nz)
            if (a, c) in BALC.get(id(b), set()) and "balconies" in show:
                draw_balconies(d, cam, b, a, c, L, nx, nz, k)
    # крыша
    if kind == 1 and Polygon(pts).area > 40:
        draw_hip(d, cam, b, pts, ytop)
    else:
        d.polygon([cam.p(x, ytop, z) for x, z in pts], fill=shade(ROOF_FLAT, 1.05), outline=shade(ROOF_FLAT, 0.6))
        if pp:  # парапет-кант
            d.line([cam.p(x, ytop, z) for x, z in pts + pts[:1]], fill=(200, 200, 198), width=2)

ENTR = {}; BALC = {}; LABELS = []

def facade_edges(pts, side, minL):
    sx_, sz_ = SIDE_VEC[side]; out = []
    for a, c in zip(pts, pts[1:] + pts[:1]):
        L = math.hypot(c[0] - a[0], c[1] - a[1])
        if L < minL: continue
        nx, nz = outward(a, c, pts)
        if nx * sx_ + nz * sz_ > 0.7: out.append((a, c, L, nx, nz))
    return out

def plan_facades(b, pp):
    pts = b["pts"]
    fe = facade_edges(pts, pp["side"], 6)
    T = sum(e[2] for e in fe); n = pp["n"]; res = []
    if T > 0:
        for i in range(n):
            t = (i + 0.5) * T / n; acc = 0
            for a, c, L, nx, nz in fe:
                if acc + L >= t:
                    s_ = (t - acc) / L; ux, uz = (c[0] - a[0]) / L, (c[1] - a[1]) / L
                    res.append((a, c, a[0] + (c[0] - a[0]) * s_, a[1] + (c[1] - a[1]) * s_, ux, uz)); break
                acc += L
    ENTR[id(b)] = res
    bs = set()
    for ch in pp["bal"]:
        for a, c, L, nx, nz in facade_edges(pts, ch, 10): bs.add((a, c))
    BALC[id(b)] = bs

def draw_entrance_at(d, cam, b, px, pz, ux, uz, nx, nz):
    y0 = hgt(px, pz) if False else b["base"]
    q = [cam.p(px - ux * 0.9, y0, pz - uz * 0.9), cam.p(px + ux * 0.9, y0, pz + uz * 0.9), cam.p(px + ux * 0.9, y0 + 2.3, pz + uz * 0.9), cam.p(px - ux * 0.9, y0 + 2.3, pz - uz * 0.9)]
    d.polygon(q, fill=(72, 52, 40), outline=(40, 30, 24))
    cw, cd, cy = 2.0, 1.6, y0 + 2.8
    p0 = (px - ux * cw, pz - uz * cw); p1 = (px + ux * cw, pz + uz * cw)
    p2 = (p1[0] + nx * cd, p1[1] + nz * cd); p3 = (p0[0] + nx * cd, p0[1] + nz * cd)
    d.polygon([cam.p(p0[0], cy, p0[1]), cam.p(p1[0], cy, p1[1]), cam.p(p2[0], cy, p2[1]), cam.p(p3[0], cy, p3[1])], fill=(206, 78, 62), outline=(120, 40, 32))
    d.polygon([cam.p(p3[0], cy, p3[1]), cam.p(p2[0], cy, p2[1]), cam.p(p2[0], cy - 0.3, p2[1]), cam.p(p3[0], cy - 0.3, p3[1])], fill=(150, 56, 46))
    cx_, cz_ = px + nx * 0.8, pz + nz * 0.8
    d.polygon([cam.p(cx_ - ux * 1.3, y0 + 0.2, cz_ - uz * 1.3), cam.p(cx_ + ux * 1.3, y0 + 0.2, cz_ + uz * 1.3), cam.p(cx_ + ux * 1.3 + nx * 1.2, y0 + 0.2, cz_ + uz * 1.3 + nz * 1.2), cam.p(cx_ - ux * 1.3 + nx * 1.2, y0 + 0.2, cz_ - uz * 1.3 + nz * 1.2)], fill=(176, 172, 164))

def draw_balconies(d, cam, b, a, c, L, nx, nz, k):
    ux, uz = (c[0] - a[0]) / L, (c[1] - a[1]) / L
    nb = max(1, int(L // 3.0)); nfl = int(round((b["h"] - 0.8) / 3.0))
    for fl in range(1, nfl):
        yy = b["base"] + 0.9 + fl * 3.0 - 0.1
        for j in range(nb):
            if j % 2: continue
            s = (j + 0.5) * L / nb
            px, pz = a[0] + ux * s, a[1] + uz * s
            w, dp = 1.3, 1.0
            p0 = (px - ux * w, pz - uz * w); p1 = (px + ux * w, pz + uz * w)
            p2 = (p1[0] + nx * dp, p1[1] + nz * dp); p3 = (p0[0] + nx * dp, p0[1] + nz * dp)
            d.polygon([cam.p(p3[0], yy + 1.0, p3[1]), cam.p(p2[0], yy + 1.0, p2[1]), cam.p(p2[0], yy, p2[1]), cam.p(p3[0], yy, p3[1])], fill=shade((200, 196, 186), k * 0.95), outline=shade((120, 116, 108), k))
            d.polygon([cam.p(p0[0], yy + 1.0, p0[1]), cam.p(p1[0], yy + 1.0, p1[1]), cam.p(p1[0], yy, p1[1]), cam.p(p0[0], yy, p0[1])], fill=shade((60, 80, 96), k))
            # плита сверху
            d.polygon([cam.p(p0[0], yy, p0[1]), cam.p(p1[0], yy, p1[1]), cam.p(p2[0], yy, p2[1]), cam.p(p3[0], yy, p3[1])], fill=(170, 168, 162))

def draw_hip(d, cam, b, pts, ytop):
    poly = Polygon(pts); rect = poly.minimum_rotated_rectangle
    rc = list(rect.exterior.coords)[:4]
    e0 = math.hypot(rc[1][0] - rc[0][0], rc[1][1] - rc[0][1]); e1 = math.hypot(rc[2][0] - rc[1][0], rc[2][1] - rc[1][1])
    if poly.area / max(rect.area, 1) < 0.72:
        d.polygon([cam.p(x, ytop, z) for x, z in pts], fill=shade(ROOF_FLAT, 1.0)); return
    # коньк вдоль длинной стороны
    if e0 >= e1:
        m01 = ((rc[0][0] + rc[3][0]) / 2, (rc[0][1] + rc[3][1]) / 2); m02 = ((rc[1][0] + rc[2][0]) / 2, (rc[1][1] + rc[2][1]) / 2); ra, rb, rc_, rd = rc[0], rc[1], rc[2], rc[3]
    else:
        m01 = ((rc[0][0] + rc[1][0]) / 2, (rc[0][1] + rc[1][1]) / 2); m02 = ((rc[2][0] + rc[3][0]) / 2, (rc[2][1] + rc[3][1]) / 2); ra, rb, rc_, rd = rc[1], rc[2], rc[3], rc[0]
    rh = 2.4
    r1 = (m01[0] * 0.8 + m02[0] * 0.2, m01[1] * 0.8 + m02[1] * 0.2); r2 = (m01[0] * 0.2 + m02[0] * 0.8, m01[1] * 0.2 + m02[1] * 0.8)
    faces = [([ra, rb, r2, r1] if e0 >= e1 else [ra, rb, r2, r1]), ([rb, rc_, r2]), ([rc_, rd, r1, r2]), ([rd, ra, r1])]
    # простая раскладка: 4 ската
    A, B, C, D_ = (rc[0], rc[1], rc[2], rc[3])
    if e0 >= e1: r1 = ((A[0] + D_[0]) / 2 * 0.75 + (B[0] + C[0]) / 2 * 0.25, (A[1] + D_[1]) / 2 * 0.75 + (B[1] + C[1]) / 2 * 0.25); r2 = ((A[0] + D_[0]) / 2 * 0.25 + (B[0] + C[0]) / 2 * 0.75, (A[1] + D_[1]) / 2 * 0.25 + (B[1] + C[1]) / 2 * 0.75)
    else: r1 = ((A[0] + B[0]) / 2 * 0.75 + (C[0] + D_[0]) / 2 * 0.25, (A[1] + B[1]) / 2 * 0.75 + (C[1] + D_[1]) / 2 * 0.25); r2 = ((A[0] + B[0]) / 2 * 0.25 + (C[0] + D_[0]) / 2 * 0.75, (A[1] + B[1]) / 2 * 0.25 + (C[1] + D_[1]) / 2 * 0.75)
    quad = [(A, B, r2, r1), (B, C, r2), (C, D_, r1, r2), (D_, A, r1)]
    if e0 >= e1: quad = [(A, B, r2, r1), (B, C, r2), (C, D_, r1, r2), (D_, A, r1)]
    sk = [0.9, 0.78, 1.0, 0.86]
    order = sorted(range(4), key=lambda i: -cam.depth(sum(p[0] for p in quad[i]) / len(quad[i]), ytop + rh / 2, sum(p[1] for p in quad[i]) / len(quad[i])))
    for i in order:
        q = quad[i]
        d.polygon([cam.p(p[0], ytop + (rh if p in (r1, r2) else 0.0), p[1]) for p in q], fill=shade(ROOF_HIP, sk[i]), outline=shade(ROOF_HIP, 0.6))

FB = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"; FR = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
def font(sz, bold=True): return ImageFont.truetype(FB if bold else FR, sz)

def annotate(img, cam, SS, size, title):
    d = ImageDraw.Draw(img, "RGBA"); f = font(40); fs = font(30, False)
    for b, num, pp, ytop in LABELS:
        x, y = cam.p(b["cx"], ytop + 6, b["cz"]); x /= SS; y /= SS
        txt = "Момота " + num
        tw = d.textlength(txt, font=f)
        d.line([(x, y), (x, y + 26)], fill=(30, 30, 30, 230), width=3)
        d.rounded_rectangle([x - tw / 2 - 14, y - 52, x + tw / 2 + 14, y + 2], radius=14, fill=(24, 28, 36, 235))
        d.text((x - tw / 2, y - 48), txt, font=f, fill=(255, 255, 255, 255))
    # компас
    n0 = cam.p(cam.cx, 0, cam.cz); n1 = cam.p(cam.cx, 0, cam.cz - 100)
    vx, vy = n1[0] - n0[0], n1[1] - n0[1]; L = math.hypot(vx, vy); vx, vy = vx / L, vy / L
    ox, oy = 92, 96
    d.ellipse([ox - 62, oy - 62, ox + 62, oy + 62], fill=(255, 255, 255, 200), outline=(40, 40, 40, 255), width=3)
    d.line([(ox - vx * 36, oy - vy * 36), (ox + vx * 36, oy + vy * 36)], fill=(40, 40, 40, 255), width=6)
    hx, hy = ox + vx * 40, oy + vy * 40
    d.polygon([(hx, hy), (hx - vx * 22 + vy * 12, hy - vy * 22 - vx * 12), (hx - vx * 22 - vy * 12, hy - vy * 22 + vx * 12)], fill=(200, 40, 40, 255))
    d.text((ox + vx * 62 - 14, oy + vy * 62 - 20 if vy < 0 else oy + vy * 62 - 6), "С", font=font(34), fill=(200, 40, 40, 255))
    return add_legend(img, title)

def add_legend(img, title):
    W, H = img.size; LH = 190
    out = Image.new("RGB", (W, H + LH), (246, 244, 238)); out.paste(img, (0, 0)); d = ImageDraw.Draw(out)
    f = font(34, False); x0, y0 = 30, H + 24
    items = [((206, 78, 62), "вход (козырёк)"), ((200, 196, 186), "балкон / лоджия"), ((98, 140, 92), "зелёный низ панели"),
             ((124, 92, 70), "забор"), ((96, 140, 76), "дерево"), ((150, 70, 58), "частный дом")]
    for i, (col, txt) in enumerate(items):
        cx = x0 + (i % 3) * 490; cy = y0 + (i // 3) * 62
        d.rounded_rectangle([cx, cy, cx + 44, cy + 36], radius=8, fill=col, outline=(60, 60, 60))
        d.text((cx + 58, cy - 2), txt, font=f, fill=(30, 30, 30))
    d.text((30, H + LH - 44), title, font=font(30, False), fill=(90, 90, 90))
    return out

def draw_plan(fn):
    S = 5.2; MG = 40
    Wm, Hm = WIN[1] - WIN[0], WIN[3] - WIN[2]
    W, H = int(Wm * S) + 2 * MG, int(Hm * S) + 2 * MG
    img = Image.new("RGB", (W, H), (246, 244, 238)); d = ImageDraw.Draw(img, "RGBA")
    X = lambda x: MG + (x - WIN[0]) * S; Y = lambda z: MG + (z - WIN[2]) * S
    GCOL = {0: (170, 180, 140), 1: (146, 176, 112), 2: (104, 142, 88), 3: (120, 160, 200), 4: (226, 212, 164), 5: (176, 186, 134), 6: (170, 168, 160), 7: (196, 190, 130), 8: (140, 170, 130), 9: (190, 190, 178)}
    st = 4.0
    for zz in np.arange(WIN[2], WIN[3], st):
        for xx in np.arange(WIN[0], WIN[1], st):
            ci = int(min(max(round((xx + st / 2 - X0) / CELL), 0), GW - 1)); cj = int(min(max(round((zz + st / 2 - Z0) / CELL), 0), GH - 1))
            d.rectangle([X(xx), Y(zz), X(xx + st) + 1, Y(zz + st) + 1], fill=GCOL.get(int(COVER[cj, ci]), GCOL[0]))
    from shapely.geometry import LineString
    RC = {0: (96, 96, 100), 1: (96, 96, 100), 2: (106, 106, 108), 3: (130, 126, 120), 4: (170, 150, 120), 5: (232, 226, 208), 6: (212, 204, 186)}
    rl = []
    for r in ROADS:
        if r["bridge"] or r["cls"] == 7: continue
        if not any(inwin(x, z, 30) for x, z in r["pts"]): continue
        g = LineString(r["pts"]).buffer(max(r["w"], 1.2) / 2, cap_style=2).intersection(box(WIN[0], WIN[2], WIN[1], WIN[3]))
        for gg in ([g] if g.geom_type == "Polygon" else list(getattr(g, "geoms", []))):
            if gg.is_empty or gg.geom_type != "Polygon": continue
            rl.append((r["cls"], [(X(p[0]), Y(p[1])) for p in gg.exterior.coords]))
    for cls, poly in sorted(rl, key=lambda t: -t[0]): d.polygon(poly, fill=RC.get(cls, (110, 110, 110)))
    for b in BAR:
        if b["t"] not in ("fence", "wall", "hedge", "retaining_wall"): continue
        pts = [(X(x), Y(z)) for x, z in b["pts"] if inwin(x, z, 0)]
        if len(pts) >= 2: d.line(pts, fill=(124, 82, 56, 255), width=3)
    for t in TREES:
        x, z, h, r, sp, src = t; rr = max(2.0, r * S)
        d.ellipse([X(x) - rr, Y(z) - rr, X(x) + rr, Y(z) + rr], fill=(60, 124, 60, 150), outline=(40, 90, 44, 200))
    ff = font(36); fs = font(26, False)
    for b in BLD["buildings"]:
        if not inwin(b["cx"], b["cz"], 0): continue
        pts = b["pts"]; num = b["tags"].get("addr:housenumber", ""); street = b["tags"].get("addr:street", "")
        pp = PASSPORT.get(num) if "Момота" in street and abs(b["cx"] + 2330) < 160 else None
        col = pp["wall"] if pp else KIND_WALL.get(b["kind"], (200, 190, 176))
        if b["kind"] == 1 and Polygon(pts).area > 40: col = ROOF_HIP
        d.polygon([(X(x), Y(z)) for x, z in pts], fill=col + (255,), outline=(50, 50, 50, 255))
        if pp:
            plan_facades(b, pp) if id(b) not in ENTR else None
            for a, c in BALC[id(b)]:
                d.line([(X(a[0]), Y(a[1])), (X(c[0]), Y(c[1]))], fill=(40, 100, 200, 255), width=7)
            for (ea, ec, px_, pz_, ux_, uz_) in ENTR[id(b)]:
                nx, nz = outward(ea, ec, pts)
                x0, y0 = X(px_), Y(pz_)
                d.rectangle([x0 - 9 + nx * 6, y0 - 9 + nz * 6, x0 + 9 + nx * 6, y0 + 9 + nz * 6], fill=(206, 54, 40, 255), outline=(255, 255, 255, 255), width=2)
            OFF = {"9": (0, 92), "7": (0, 92), "5": (0, 92), "3": (250, 0), "1": (310, -70)}
            ox_, oy_ = OFF.get(num, (0, 0))
            bx_, by_ = X(b["cx"]), Y(b["cz"])
            cx, cy = bx_ + ox_, by_ + oy_
            d.line([(bx_, by_), (cx, cy)], fill=(24, 28, 36, 255), width=4)
            side_ru = {"N": "С", "S": "Ю", "E": "В", "W": "З"}
            t1 = "Момота " + num; t2 = f"{int(round((b['h'] - 0.8) / 3.0))} эт. · входы {side_ru[pp['side']]}×{pp['n']}"
            tw = max(d.textlength(t1, font=ff), d.textlength(t2, font=fs))
            d.rounded_rectangle([cx - tw / 2 - 10, cy - 34, cx + tw / 2 + 10, cy + 34], radius=12, fill=(24, 28, 36, 225))
            d.text((cx - d.textlength(t1, font=ff) / 2, cy - 33), t1, font=ff, fill=(255, 255, 255, 255))
            d.text((cx - d.textlength(t2, font=fs) / 2, cy + 6), t2, font=fs, fill=(220, 226, 235, 255))
    bg = (246, 244, 238, 255)
    d.rectangle([0, 0, W, MG], fill=bg); d.rectangle([0, H - MG, W, H], fill=bg); d.rectangle([0, 0, MG, H], fill=bg); d.rectangle([W - MG, 0, W, H], fill=bg)
    # масштаб и север
    d.rectangle([MG + 10, H - MG - 12, MG + 10 + 50 * S, H - MG - 6], fill=(20, 20, 20, 255)); d.text((MG + 10, H - MG - 52), "50 м", font=font(30), fill=(20, 20, 20, 255))
    ox, oy = W - MG - 60, MG + 70
    d.ellipse([ox - 52, oy - 52, ox + 52, oy + 52], fill=(255, 255, 255, 215), outline=(40, 40, 40, 255), width=3)
    d.polygon([(ox, oy - 40), (ox - 14, oy + 6), (ox + 14, oy + 6)], fill=(200, 40, 40, 255)); d.text((ox - 11, oy + 8), "С", font=font(30), fill=(30, 30, 30, 255))
    # легенда
    LH = 250; out = Image.new("RGB", (W, H + LH), (246, 244, 238)); out.paste(img, (0, 0)); d2 = ImageDraw.Draw(out)
    f = font(32, False); items = [((206, 54, 40), "вход (подъезд)"), ((40, 100, 200), "балконы / лоджии"), ((60, 124, 60), "дерево"), ((124, 82, 56), "забор"), ((226, 214, 190), "другие дома (без паспорта)"), ((150, 70, 58), "частный дом с крышей")]
    for i, (col, txt) in enumerate(items):
        cx = 30 + (i % 2) * 640; cy = H + 22 + (i // 2) * 52
        d2.rounded_rectangle([cx, cy, cx + 40, cy + 32], radius=8, fill=col, outline=(60, 60, 60)); d2.text((cx + 52, cy - 2), txt, font=f, fill=(30, 30, 30))
    d2.text((30, H + LH - 42), "Эскиз, не финал: план квартала сверху (данные: OSM, паспорта, карта высот, деревья v2)", font=font(28, False), fill=(90, 90, 90))
    out.save(fn)

if __name__ == "__main__":
    A = draw_scene((35, 38, 5.3), "Эскиз, не финал: вид с северо-востока — видны северные и восточные фасады (входы)", "a")
    A.save("/tmp/sk_view_NE.png")
    B = draw_scene((215, 38, 5.3), "Эскиз, не финал: вид с юго-запада — видны южные и западные фасады (балконы)", "b")
    B.save("/tmp/sk_view_SW.png")
    draw_plan("/tmp/sk_plan.png")
    print("ok", len(TREES), "деревьев в окне")
