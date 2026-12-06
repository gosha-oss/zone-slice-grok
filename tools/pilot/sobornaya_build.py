# Соборна площа перед Обласною радою — сборка для игры (пилот центра, образец №2).
# Запускается внутри Blender (через MCP). Те же оси, что у здания:
#   X = s — вдоль фасада Обласної ради (0 = левый угол фасада), Y = −d (d — от фасада к бульвару),
#   Z — высота от уровня у входа в здание (в игре 31.70 м).
# Уровни и края берутся из sobornaya_levels.json (его пишет tools/pilot/sobornaya_levels.py по данным города):
# край площади подогнан к тротуарам и дорогам вокруг, чтобы не было ступенек на стыке.
# Объекты: sobor_ground (всё мощение, газоны, ступени, бордюры — с тенью в цвете вершин),
#          sobor_props (фонтаны, фонари, скамейки, урны, остановка).
import bpy, bmesh, math, random, json, os
from mathutils import Vector

RND = random.Random(1951)
ROOT = os.environ.get("GAME_ROOT") or r"E:\AI_Workspace\01_PROJECTS\Active\Games\Game_01_UNTITLED"   # в облаке — GAME_ROOT
SRC = os.path.join(ROOT, "03_source_assets", "blender", "pilot")
LV = json.load(open(os.path.join(SRC, "sobornaya_levels.json"), encoding="utf-8"))

S0, S1 = LV["s0"], LV["s1"]          # края площади вдоль фасада
D1 = LV["d1"]                         # край у бульвара (бордюр проезжей части)
Z_SW = 0.12                           # тротуар у здания
Z_ST = LV["z_strip"]                  # полоса плитки за дорогой
RA, RB, RF = LV["rise_a"], LV["rise_b"], LV["rise_f"]
Z_L1 = Z_ST - 3 * RA                  # площадка между маршами
Z_P = Z_L1 - 3 * RB                   # нижняя площадь с фонтанами
Z_F = Z_P - 3 * RF                    # тротуар у бульвара
D_AP, D_RD, D_ST, D_LW = 6.0, 21.5, 24.6, 61.5

def interp(tab, x):
    """tab — [[x, z], ...] по возрастанию x."""
    if x <= tab[0][0]: return tab[0][1]
    for (x0, z0), (x1, z1) in zip(tab, tab[1:]):
        if x <= x1: return z0 + (z1 - z0) * (x - x0) / max(1e-6, x1 - x0)
    return tab[-1][1]

def z_road(s):
    """дорога вдоль фасада: ровно у здания, у концов — пандус к улицам"""
    lf, rf = LV["ramp_left_from"], LV["ramp_right_from"]
    if s < lf: return LV["road_left"] * (lf - s) / (lf - S0)
    if s > rf: return LV["road_right"] * (s - rf) / (S1 - rf)
    return 0.0

def z_ap(s, d=0.0):
    """тротуар у здания: не ниже входа, у дороги-пандуса — на бордюр выше неё; за углами здания — к улицам"""
    if s < 0.0:
        a = z_ap(0.0); b = z_road(S0) + 0.12
        return a + (b - a) * (s / S0)
    if s > 100.0:
        a = z_ap(100.0); b = z_road(S1) + 0.12
        return a + (b - a) * ((s - 100.0) / (S1 - 100.0))
    return max(Z_SW, z_road(s) + 0.12)

def z_front_edge(s):          # верх тротуара у бордюра бульвара
    return interp(LV["boul"], s) + 0.15

def z_left_edge(d):           # наружный край слева (тротуар ул. Байди Вишневецького)
    return interp(LV["left"], d)

def z_right_edge(d):
    return interp(LV["right"], d)

def z_inner_side(d):          # проектный уровень у края газонов (слева и справа)
    if d <= D_ST: return Z_ST
    if d >= D_LW: return Z_F
    t = (d - D_ST) / (D_LW - D_ST)
    return Z_ST + (Z_F - Z_ST) * t

def z_lawn(d):
    t = min(1.0, max(0.0, (d - D_ST) / (D_LW - D_ST)))
    return (Z_ST + 0.06) + ((Z_F + 0.24) - (Z_ST + 0.06)) * t

# ---------- построитель ----------
class MB:
    def __init__(s, name):
        s.name = name; s.V = []; s.F = []
    def face(s, pts, mat, uv=None, g=None, up=None):
        pts = [Vector(p) for p in pts]
        if up is not None and len(pts) >= 3:
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            if n.length > 1e-12 and n.dot(Vector(up)) < 0:
                pts = pts[::-1]
                if uv: uv = uv[::-1]
                if g: g = g[::-1]
        s.F.append((pts, mat, uv, g))

def P(s, d, z):
    return (s, -d, z)

def grime_at(s, d):
    """грязь у краёв газонов и бордюров, у урн и скамеек — от 0 до 1"""
    g = 0.0
    for (a0, a1, b0, b1) in LAWNS:
        ds = max(a0 - s, 0.0, s - a1); dd = max(b0 - d, 0.0, d - b1)
        dist = math.hypot(ds, dd)
        if dist > 0: g = max(g, math.exp(-dist / 0.5) * 0.7)
    g = max(g, math.exp(-abs(d - D_RD) / 0.35) * 0.5, math.exp(-abs(d - D_AP) / 0.3) * 0.4)
    for (bs, bd) in DIRT_PTS:
        g = max(g, math.exp(-math.hypot(s - bs, d - bd) / 0.9) * 0.6)
    return min(1.0, g + 0.15 * (math.sin(s * 0.71 + d * 0.37) * math.sin(s * 0.23 - d * 0.61)) ** 2)

def top_grid(mb, s0, s1, d0, d1, zf, mat, step=0.75, grime=True):
    """ровная или наклонная поверхность сеткой (для тени в вершинах)"""
    ns = max(1, int(math.ceil((s1 - s0) / step))); nd = max(1, int(math.ceil((d1 - d0) / step)))
    for i in range(ns):
        a0 = s0 + (s1 - s0) * i / ns; a1 = s0 + (s1 - s0) * (i + 1) / ns
        for j in range(nd):
            b0 = d0 + (d1 - d0) * j / nd; b1 = d0 + (d1 - d0) * (j + 1) / nd
            q = [(a0, b0), (a1, b0), (a1, b1), (a0, b1)]
            pts = [P(a, b, zf(a, b)) for a, b in q]
            gg = [grime_at(a, b) for a, b in q] if grime else None
            mb.face(pts, mat, g=gg, up=(0, 0, 1))

def skirt(mb, a, b, za_top, zb_top, z_bot, mat, out, step=0.75, zf=None):
    """вертикальная стенка от края a→b вниз до z_bot, лицом в сторону out (s, d).
    zf — высота верха в каждой точке края (без неё верх идёт прямой от za_top к zb_top:
    на длинном крае с перепадом посередине стенка торчала над мощением — бордюр бульвара 06.12)."""
    L = math.hypot(b[0] - a[0], b[1] - a[1]); n = max(1, int(math.ceil(L / step)))
    for k in range(n):
        t0 = k / n; t1 = (k + 1) / n
        p0 = (a[0] + (b[0] - a[0]) * t0, a[1] + (b[1] - a[1]) * t0); p1 = (a[0] + (b[0] - a[0]) * t1, a[1] + (b[1] - a[1]) * t1)
        if zf is not None:
            z0 = zf(*p0); z1 = zf(*p1)
        else:
            z0 = za_top + (zb_top - za_top) * t0; z1 = za_top + (zb_top - za_top) * t1
        mb.face([P(p0[0], p0[1], z_bot), P(p1[0], p1[1], z_bot), P(p1[0], p1[1], z1), P(p0[0], p0[1], z0)], mat,
                up=(out[0], -out[1], 0))

def block(mb, s0, s1, d0, d1, zf, mat, step=0.75, z_bot=-1.6, sides=(1, 1, 1, 1), grime=True):
    """зона: верх + стенки по краям (стенки уходят под землю, видна только часть над соседом)"""
    top_grid(mb, s0, s1, d0, d1, zf, mat, step, grime)
    # стенки идут по тем же точкам, что и сетка верха (шаг step), и берут высоту верха в каждой точке
    if sides[0]: skirt(mb, (s0, d0), (s1, d0), 0, 0, z_bot, mat, (0, -1), step, zf)
    if sides[1]: skirt(mb, (s1, d0), (s1, d1), 0, 0, z_bot, mat, (1, 0), step, zf)
    if sides[2]: skirt(mb, (s1, d1), (s0, d1), 0, 0, z_bot, mat, (0, 1), step, zf)
    if sides[3]: skirt(mb, (s0, d1), (s0, d0), 0, 0, z_bot, mat, (-1, 0), step, zf)

def stair(mb, s0, s1, d0, d1, z_top, rise, n, mat):
    """марш из n ступеней вниз по d от z_top; подступенки — стенки ступеней"""
    tread = (d1 - d0) / n
    for k in range(n):
        a = d0 + k * tread; b = a + tread; z = z_top - (k + 1) * rise
        block(mb, s0, s1, a, b, lambda s, d, z=z: z, mat, step=1.0, grime=False)

# ---------- план ----------
LAWNS = [(0.6, 41.7, D_ST, 34.1), (0.6, 23.6, 34.1, 61.9), (57.9, 99.1, D_ST, 34.0), (76.1, 99.1, 34.0, 61.6)]
BW = 0.2   # ширина гранитного борта
CURBS = [  # левый газон (буква L): верх, правый край полосы, низ полосы, правый край «ножки», низ, левый край
    (0.6, 41.7, D_ST, D_ST + BW), (41.7 - BW, 41.7, D_ST, 34.1), (23.6, 41.7, 34.1 - BW, 34.1),
    (23.6 - BW, 23.6, 34.1 - BW, 61.9), (0.6, 23.6, 61.9 - BW, 61.9), (0.6, 0.6 + BW, D_ST, 61.9),
    # правый газон
    (57.9, 99.1, D_ST, D_ST + BW), (57.9, 57.9 + BW, D_ST, 34.0), (57.9, 76.1, 34.0 - BW, 34.0),
    (76.1, 76.1 + BW, 34.0 - BW, 61.6), (76.1, 99.1, 61.6 - BW, 61.6), (99.1 - BW, 99.1, D_ST, 61.6)]
LAWN_IN = [(0.6 + BW, 41.7 - BW, D_ST + BW, 34.1 - BW), (0.6 + BW, 23.6 - BW, 34.1 - BW, 61.9 - BW),
           (57.9 + BW, 99.1 - BW, D_ST + BW, 34.0 - BW), (76.1 + BW, 99.1 - BW, 34.0 - BW, 61.6 - BW)]
FOUNT = [(32.9, 43.4), (66.8, 43.35)]
BEDS = [(4.0, 20.0, 26.2, 29.8), (24.0, 39.5, 26.2, 29.0), (3.0, 7.0, 36.0, 58.0), (13.0, 21.0, 40.0, 44.0),
        (60.0, 75.5, 26.2, 29.0), (79.5, 95.5, 26.2, 29.8), (92.5, 96.5, 36.0, 58.0), (78.5, 86.5, 47.0, 51.0)]
BED_EXP = 0.45
# кольца клумбы: (отступ внутрь от края газона, м; высота над газоном, м). Край газона подрезан лопатой:
# стенка дёрна вниз на 4 см, канавка ~8 см, дальше земля поднимается к середине холмиком.
BED_RINGS = [(0.0, 0.0), (0.02, -0.04), (0.10, -0.035), (0.18, 0.01), (0.40, 0.075), (None, 0.12)]
BENCHES = [(23.6, 38.5, 1), (23.6, 44.0, 1), (23.6, 49.5, 1), (23.6, 55.0, 1), (28.5, 34.1, 2), (36.0, 34.1, 2),
           (76.1, 38.5, 3), (76.1, 44.0, 3), (76.1, 49.5, 3), (76.1, 55.0, 3), (63.5, 34.0, 2), (71.0, 34.0, 2)]
BINS = [(23.9, 41.2), (23.9, 52.2), (76.0 - 0.3, 41.2), (75.8, 52.2), (40.5, 34.6), (59.5, 34.5), (75.5, 70.5), (83.0, 70.5), (24.0, 70.6)]
DIRT_PTS = [(b[0], b[1]) for b in BINS]
LAMPS = LV["lamps"]

def build():
    gr = MB("sobor_ground"); pr = MB("sobor_props")
    # 1. тротуар у здания (гранитные плиты) с бордюром к дороге
    block(gr, S0, S1, 0.0, D_AP - 0.15, z_ap, "sq_apron", sides=(1, 1, 1, 1))
    block(gr, S0, S1, D_AP - 0.15, D_AP, z_ap, "sq_curb", step=1.0, sides=(0, 1, 1, 1), grime=False)
    # 2. проезд из брусчатки
    block(gr, S0, S1, D_AP, D_RD, lambda s, d: z_road(s), "sq_setts", sides=(0, 1, 0, 1))
    # 3. полоса плитки + бордюр
    def z_st(s, d):
        if s < 0.6: return Z_ST + (max(z_road(s) + 0.15, z_left_edge(d)) - Z_ST) * min(1.0, (0.6 - s) / (0.6 - S0))
        if s > 99.1: return Z_ST + (max(z_road(s) + 0.15, z_right_edge(d)) - Z_ST) * min(1.0, (s - 99.1) / (S1 - 99.1))
        return Z_ST
    block(gr, S0, S1, D_RD, D_RD + 0.18, z_st, "sq_curb", step=1.0, sides=(1, 1, 0, 1), grime=False)
    block(gr, 0.6, 99.1, D_RD + 0.18, D_ST, z_st, "sq_paver", sides=(0, 0, 1, 0))
    # 4. боковые тротуары (слева и справа) — от проектного уровня к тротуарам улиц
    def z_side_l(s, d):
        t = (0.6 - s) / (0.6 - S0)
        return z_inner_side(d) + (z_left_edge(d) - z_inner_side(d)) * t
    def z_side_r(s, d):
        t = (s - 99.1) / (S1 - 99.1)
        return z_inner_side(d) + (z_right_edge(d) - z_inner_side(d)) * t
    block(gr, S0, 0.6, D_RD + 0.18, D_LW, lambda s, d: z_side_l(s, d) if d >= D_ST else z_st(s, d), "sq_paver", sides=(0, 0, 0, 1))
    block(gr, 99.1, S1, D_RD + 0.18, D_LW, lambda s, d: z_side_r(s, d) if d >= D_ST else z_st(s, d), "sq_paver", sides=(0, 1, 0, 0))
    # 5. тротуар у бульвара: от уровня Z_F к бордюру проезжей части
    def z_front(s, d):
        zin = Z_F
        if s < 0.6: zin = z_side_l(s, D_LW)
        elif s > 99.1: zin = z_side_r(s, D_LW)
        t = (d - D_LW) / (D1 - D_LW)
        ze = z_front_edge(s)
        return zin + (ze - zin) * t
    block(gr, S0, S1, D_LW, D1 - 0.18, z_front, "sq_paver", sides=(0, 1, 0, 1))
    block(gr, S0, S1, D1 - 0.18, D1, lambda s, d: z_front_edge(s), "sq_curb", step=1.0, sides=(0, 1, 1, 1), grime=False)
    # 6. газоны: гранитный борт кольцом по контуру L-образных газонов, внутри — трава
    zb = lambda s, d: max(z_lawn(d) + 0.06, Z_P + 0.12)
    for (a0, a1, b0, b1) in CURBS:
        block(gr, a0, a1, b0, b1, zb, "sq_curb", step=1.0, grime=False)
    for (a0, a1, b0, b1) in LAWN_IN:
        top_grid(gr, a0, a1, b0, b1, lambda s, d: z_lawn(d), "sq_lawn", step=1.5, grime=False)
    # клумбы (бегонии) — на газонах, приподнятые
    for (a0, a1, b0, b1) in BEDS:
        flowerbed(gr, a0, a1, b0, b1)
    # 7. марши у дороги: A и B, площадка между ними
    stair(gr, 41.7, 57.9, D_ST, 26.0, Z_ST, RA, 3, "sq_step")
    block(gr, 41.7, 57.9, 26.0, 29.5, lambda s, d: Z_L1, "sq_slab", sides=(0, 0, 1, 0))
    stair(gr, 41.7, 57.9, 29.5, 30.8, Z_L1, RB, 3, "sq_step")
    # 8. нижняя площадь
    block(gr, 41.7, 57.9, 30.8, 33.9, lambda s, d: Z_P, "sq_slab", sides=(0, 0, 0, 0))
    block(gr, 23.6, 76.1, 33.9, 60.3, lambda s, d: Z_P, "sq_slab", sides=(0, 0, 1, 0))
    # 9. марш к бульвару
    stair(gr, 23.6, 76.1, 60.3, D_LW, Z_P, RF, 3, "sq_step")
    # 10. фонтаны
    for (fs, fd) in FOUNT:
        fountain(gr, pr, fs, fd)
    # 11. фонари, скамейки, урны, остановка
    for (ls, ld) in LAMPS:
        lamp(pr, ls, ld, z_here(ls, ld))
    for (bs, bd, side) in BENCHES:
        bench(pr, bs, bd, side)
    for (us, ud) in BINS:
        urn(pr, us, ud, z_here(us, ud))
    shelter(pr, 79.1, 69.0)
    return gr, pr

def z_here(s, d):
    for (a0, a1, b0, b1) in LAWNS:
        if a0 <= s <= a1 and b0 <= d <= b1: return z_lawn(d)
    if 23.6 <= s <= 76.1 and 30.8 <= d <= 60.3: return Z_P
    if d >= D_LW: return Z_F
    return Z_ST

def flowerbed(mb, a0, a1, b0, b1):
    """клумба: овал, приподнят над газоном на 8–13 см, края скруглены"""
    cs, cd = (a0 + a1) / 2, (b0 + b1) / 2; rs, rd = (a1 - a0) / 2, (b1 - b0) / 2
    n = 56; rings = BED_RINGS
    pts = []
    for (off, h) in rings:
        ring = []
        for i in range(n):
            a = 2 * math.pi * i / n
            # «суперэллипс» — клумбы в городе почти прямоугольные со скруглёнными углами;
            # внутренние кольца — тот же контур, уменьшенный на отступ (одинаково по всему краю)
            c, s_ = math.cos(a), math.sin(a)
            if off is None:
                x = y = 0.0
            else:
                x = (rs - off) * math.copysign(abs(c) ** BED_EXP, c); y = (rd - off) * math.copysign(abs(s_) ** BED_EXP, s_)
            ring.append(P(cs + x, cd + y, z_lawn(cd + y) + 0.004 + h))
        pts.append(ring)
    for r in range(len(rings) - 1):
        A, B = pts[r], pts[r + 1]
        for i in range(n):
            j = (i + 1) % n
            if rings[r + 1][0] is None:
                mb.face([A[i], A[j], B[0]], "sq_flowers", up=(0, 0, 1))
            else:
                mb.face([A[i], A[j], B[j], B[i]], "sq_flowers", up=(0, 0, 1))

def ring_faces(mb, cs, cd, r0, r1, z0, z1, mat, n=40, up=(0, 0, 1)):
    for i in range(n):
        a = 2 * math.pi * i / n; b = 2 * math.pi * (i + 1) / n
        p = lambda r, ang, z: P(cs + r * math.cos(ang), cd + r * math.sin(ang), z)
        mb.face([p(r0, a, z0), p(r0, b, z0), p(r1, b, z1), p(r1, a, z1)], mat, up=up if up else None)

def cyl(mb, cs, cd, r, z0, z1, mat, n=32, cap=True):
    for i in range(n):
        a = 2 * math.pi * i / n; b = 2 * math.pi * (i + 1) / n
        pa = (cs + r * math.cos(a), cd + r * math.sin(a)); pb = (cs + r * math.cos(b), cd + r * math.sin(b))
        mb.face([P(pa[0], pa[1], z0), P(pb[0], pb[1], z0), P(pb[0], pb[1], z1), P(pa[0], pa[1], z1)], mat,
                up=(math.cos((a + b) / 2), -math.sin((a + b) / 2), 0))
    if cap:
        c = P(cs, cd, z1)
        for i in range(n):
            a = 2 * math.pi * i / n; b = 2 * math.pi * (i + 1) / n
            mb.face([P(cs + r * math.cos(a), cd + r * math.sin(a), z1), P(cs + r * math.cos(b), cd + r * math.sin(b), z1), c], mat, up=(0, 0, 1))

def fountain(gr, pr, fs, fd):
    """чаша с гранитным бортом в две ступени, вода, шар из полированного красного гранита на тумбе"""
    z0 = Z_P
    R1, R2, R3 = 3.05, 2.75, 2.45        # нижняя ступень, борт, внутренний край
    ring_faces(gr, fs, fd, R2, R1, z0 + 0.16, z0 + 0.16, "sq_curb_red")          # верх нижней ступени
    cyl(gr, fs, fd, R1, z0 - 0.3, z0 + 0.16, "sq_curb_red", n=48, cap=False)
    cyl(gr, fs, fd, R2, z0 + 0.16, z0 + 0.46, "sq_curb_red", n=48, cap=False)
    ring_faces(gr, fs, fd, R3, R2, z0 + 0.46, z0 + 0.46, "sq_curb_red", n=48)      # верх борта (сидят на нём)
    # внутренняя стенка
    for i in range(48):
        a = 2 * math.pi * i / 48; b = 2 * math.pi * (i + 1) / 48
        p = lambda ang, z: P(fs + R3 * math.cos(ang), fd + R3 * math.sin(ang), z)
        gr.face([p(a, z0 + 0.46), p(b, z0 + 0.46), p(b, z0 + 0.05), p(a, z0 + 0.05)], "sq_curb_red",
                up=(-math.cos((a + b) / 2), math.sin((a + b) / 2), 0))
    # дно и вода
    ring_faces(gr, fs, fd, 0.0, R3, z0 + 0.05, z0 + 0.05, "sq_basin", n=48)
    wz = z0 + 0.36
    for i in range(48):
        a = 2 * math.pi * i / 48; b = 2 * math.pi * (i + 1) / 48
        for (r0, r1) in ((0.55, 1.4), (1.4, R3)):
            pts = [(r0, a), (r0, b), (r1, b), (r1, a)]
            pr.face([P(fs + r * math.cos(t), fd + r * math.sin(t), wz) for r, t in pts], "sq_water",
                    uv=[(r * math.cos(t), r * math.sin(t)) for r, t in pts], up=(0, 0, 1))
    # тумба и шар
    cyl(pr, fs, fd, 0.55, z0 + 0.05, wz + 0.12, "sq_curb_red", n=32)
    R = 0.85; cz = wz + 0.12 + R * 0.92
    nu, nv = 32, 16
    for i in range(nu):
        for j in range(nv):
            a0 = 2 * math.pi * i / nu; a1 = 2 * math.pi * (i + 1) / nu
            v0 = math.pi * j / nv - math.pi / 2; v1 = math.pi * (j + 1) / nv - math.pi / 2
            q = [(a0, v0), (a1, v0), (a1, v1), (a0, v1)]
            pts = [P(fs + R * math.cos(v) * math.cos(a), fd + R * math.cos(v) * math.sin(a), cz + R * math.sin(v)) for a, v in q]
            uv = [(a * R, (v + math.pi / 2) * R) for a, v in q]
            mid = ((a0 + a1) / 2, (v0 + v1) / 2)
            pr.face(pts, "sq_ball", uv=uv, up=(math.cos(mid[1]) * math.cos(mid[0]), -math.cos(mid[1]) * math.sin(mid[0]), math.sin(mid[1])))

def box(mb, cs, cd, cz, hs, hd, hz, mat, rot=0.0):
    """коробка: центр, полуразмеры, поворот вокруг вертикали (рад)"""
    c, s_ = math.cos(rot), math.sin(rot)
    def W(x, y, z): return P(cs + x * c - y * s_, cd + x * s_ + y * c, cz + z)
    F = [((-hs, -hd, -hz), (hs, -hd, -hz), (hs, -hd, hz), (-hs, -hd, hz), (0, -1, 0)),
         ((hs, hd, -hz), (-hs, hd, -hz), (-hs, hd, hz), (hs, hd, hz), (0, 1, 0)),
         ((hs, -hd, -hz), (hs, hd, -hz), (hs, hd, hz), (hs, -hd, hz), (1, 0, 0)),
         ((-hs, hd, -hz), (-hs, -hd, -hz), (-hs, -hd, hz), (-hs, hd, hz), (-1, 0, 0)),
         ((-hs, -hd, hz), (hs, -hd, hz), (hs, hd, hz), (-hs, hd, hz), (0, 0, 1)),
         ((-hs, hd, -hz), (hs, hd, -hz), (hs, -hd, -hz), (-hs, -hd, -hz), (0, 0, -1))]
    for a, b, cc, d, n in F:
        nw = (n[0] * c - n[1] * s_, n[0] * s_ + n[1] * c, n[2])
        mb.face([W(*a), W(*b), W(*cc), W(*d)], mat, up=(nw[0], -nw[1], nw[2]))

def lamp(mb, s, d, z):
    """фонарь: белая стойка с каннелюрами, четыре шара на кронштейнах и один сверху"""
    cyl(mb, s, d, 0.17, z, z + 0.55, "sq_lamp", n=12)            # тумба
    cyl(mb, s, d, 0.13, z + 0.55, z + 0.62, "sq_lamp", n=12)
    cyl(mb, s, d, 0.075, z + 0.62, z + 3.6, "sq_lamp", n=10, cap=False)
    cyl(mb, s, d, 0.06, z + 3.6, z + 4.15, "sq_lamp", n=10)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        ex = s + 0.42 * math.cos(a); ey = d + 0.42 * math.sin(a)
        box(mb, (s + ex) / 2, (d + ey) / 2, z + 3.62, 0.22, 0.018, 0.018, "sq_lamp", rot=a)
        cyl(mb, ex, ey, 0.03, z + 3.55, z + 3.64, "sq_lamp", n=8)
        globe(mb, ex, ey, z + 3.80, 0.17)
    globe(mb, s, d, z + 4.33, 0.19)

def globe(mb, s, d, cz, R, nu=12, nv=8):
    for i in range(nu):
        for j in range(nv):
            a0 = 2 * math.pi * i / nu; a1 = 2 * math.pi * (i + 1) / nu
            v0 = math.pi * j / nv - math.pi / 2; v1 = math.pi * (j + 1) / nv - math.pi / 2
            q = [(a0, v0), (a1, v0), (a1, v1), (a0, v1)]
            pts = [P(s + R * math.cos(v) * math.cos(a), d + R * math.cos(v) * math.sin(a), cz + R * math.sin(v)) for a, v in q]
            mid = ((a0 + a1) / 2, (v0 + v1) / 2)
            mb.face(pts, "sq_globe", up=(math.cos(mid[1]) * math.cos(mid[0]), -math.cos(mid[1]) * math.sin(mid[0]), math.sin(mid[1])))

def bench(mb, s, d, side):
    """скамейка со спинкой: чугунные боковины, деревянные рейки. side: 1 смотрит в +s, 3 в −s, 2 в +d"""
    z = Z_P
    if side == 1: cs, cd, rot = s + 0.75, d, 0.0          # сиденье вдоль d, спинка к газону
    elif side == 3: cs, cd, rot = s - 0.75, d, math.pi
    else: cs, cd, rot = s, d + 0.75, math.pi / 2
    c, sn = math.cos(rot), math.sin(rot)
    def L(x, y): return (cs + x * c - y * sn, cd + x * sn + y * c)
    for yy in (-0.8, 0.8):                                # боковины
        p = L(0.0, yy); box(mb, p[0], p[1], z + 0.22, 0.25, 0.03, 0.22, "sq_iron", rot=rot)
        p = L(-0.22, yy); box(mb, p[0], p[1], z + 0.62, 0.03, 0.03, 0.2, "sq_iron", rot=rot)
    for k in range(4):                                     # рейки сиденья
        p = L(-0.2 + k * 0.13, 0.0); box(mb, p[0], p[1], z + 0.45, 0.05, 0.95, 0.02, "sq_wood", rot=rot)
    for k in range(3):                                     # спинка
        p = L(-0.25, 0.0); box(mb, p[0], p[1], z + 0.58 + k * 0.12, 0.02, 0.95, 0.045, "sq_wood", rot=rot)

def urn(mb, s, d, z):
    cyl(mb, s, d, 0.22, z, z + 0.08, "sq_curb", n=14)
    cyl(mb, s, d, 0.19, z + 0.08, z + 0.72, "sq_urn", n=14)
    ring_faces(mb, s, d, 0.15, 0.2, z + 0.72, z + 0.72, "sq_urn", n=14)
    ring_faces(mb, s, d, 0.0, 0.15, z + 0.55, z + 0.55, "sq_iron", n=14)

def shelter(mb, s, d):
    """остановка: стальная рама, стекло сзади и с боков, скамья, козырёк"""
    z = zf_front_at(s, d)
    W2, D2, H = 2.3, 0.85, 2.5
    for (x, y) in ((-W2, -D2), (W2, -D2), (-W2, D2), (W2, D2)):
        box(mb, s + x, d + y, z + H / 2, 0.04, 0.04, H / 2, "sq_iron")
    box(mb, s, d, z + H + 0.05, W2 + 0.2, D2 + 0.25, 0.05, "sq_roof")
    box(mb, s, d - D2, z + 0.15 + (H - 0.3) / 2, W2, 0.01, (H - 0.3) / 2, "sq_glass")
    for x in (-W2, W2):
        box(mb, s + x, d, z + 0.15 + (H - 0.3) / 2, 0.01, D2, (H - 0.3) / 2, "sq_glass")
    box(mb, s, d - D2 + 0.25, z + 0.45, W2 - 0.2, 0.18, 0.025, "sq_wood")

def zf_front_at(s, d):
    t = (d - D_LW) / (D1 - D_LW)
    return Z_F + (z_front_edge(s) - Z_F) * t

# ---------- в объект ----------
def to_object(mb, coll, mat_cache):
    me = bpy.data.meshes.new(mb.name)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    cl = bm.loops.layers.color.new('Col')
    mats = []
    for pts, mat, uv, g in mb.F:
        vs = [bm.verts.new(p) for p in pts]
        try:
            f = bm.faces.new(vs)
        except ValueError:
            continue
        f.normal_update()               # у новой грани нормаль ещё не посчитана — без этого UV верха шли бы «по стене»
        if mat not in mats: mats.append(mat)
        f.material_index = mats.index(mat)
        n = f.normal
        for li, loop in enumerate(f.loops):
            p = loop.vert.co
            if uv: loop[uvl].uv = uv[li % len(uv)]
            elif abs(n.z) > 0.6: loop[uvl].uv = (p.x, p.y)
            elif abs(n.x) > abs(n.y): loop[uvl].uv = (p.y * (1 if n.x > 0 else -1), p.z)
            else: loop[uvl].uv = (p.x * (-1 if n.y > 0 else 1), p.z)
            gv = g[li % len(g)] if g else 0.0
            loop[cl] = (1.0, gv, 0.0, 1.0)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.to_mesh(me); bm.free()
    for m in mats:
        if m not in mat_cache:
            mat_cache[m] = bpy.data.materials.get(m) or bpy.data.materials.new(m)
        me.materials.append(mat_cache[m])
    ob = bpy.data.objects.new(mb.name, me); coll.objects.link(ob)
    return ob

def export_green():
    """Газоны и клумбы для игры (живая трава и кустики бегонии ставятся в Godot по этим формам)."""
    path = os.path.join(ROOT, "02_godot", "world", "pilot", "sobornaya_green.json")
    out = {"lawns": [list(r) for r in LAWN_IN], "beds": [list(r) for r in BEDS], "bed_exp": BED_EXP,
           "bed_rings_m": [[r[0] if r[0] is not None else -1.0, r[1]] for r in BED_RINGS],
           "lawn_z": {"z0": Z_ST + 0.06, "z1": Z_F + 0.24, "d0": D_ST, "d1": D_LW}}
    os.makedirs(os.path.dirname(path), exist_ok=True)
    json.dump(out, open(path, "w", encoding="utf-8"), indent=1)
    return path

def run():
    coll = bpy.data.collections.get("Sobornaya")
    if coll:
        for o in list(coll.objects): bpy.data.objects.remove(o, do_unlink=True)
    else:
        coll = bpy.data.collections.new("Sobornaya"); bpy.context.scene.collection.children.link(coll)
    gr, pr = build()
    cache = {}
    a = to_object(gr, coll, cache); b = to_object(pr, coll, cache)
    export_green()
    return {"ground_faces": len(a.data.polygons), "props_faces": len(b.data.polygons),
            "levels": {"strip": Z_ST, "landing": Z_L1, "plaza": Z_P, "front": Z_F}}

if __name__ == "__sobornaya__":
    RESULT = run()
