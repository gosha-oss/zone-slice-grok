# Дерево для игры: ветки в несколько уровней + отдельные листья (ближний вид, LOD0).
# Запуск (Blender как модуль или внутри Blender):
#   python tools/trees/tree_build.py <порода> <номер варианта> <атлас.json> <выход.glb> [--blend файл.blend]
# Порода — ключ SPECIES ниже. Оси Blender: Z вверх; в glb (Y вверх) низ ствола — в нуле.
#
# Что в модели:
#   tree_bark  — ствол и ветки трубками, развёртка под плитку коры (u — по кругу, v — вдоль, 1 = 1 м по окружности);
#   tree_leaf  — каждый лист отдельной гнутой пластинкой (4 треугольника), черенок от побега;
#                UV — клетка атласа (лицо листа), UV2 — та же точка в клетке изнанки (светлая сторона снизу);
#                нормаль — смесь нормали листа и направления от центра кроны (мягкий свет как у настоящей кроны).
#   Цвет вершин: R — затенение внутри кроны (0 темно … 1 светло), G — сила ветра (0 у земли … 1 на концах),
#                B — случайное число листа/ветки (оттенок, фаза дрожания).
import bpy, bmesh, math, random, json, sys, os
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

UP = Vector((0, 0, 1))

# Параметры пород. Длины в метрах. Уровни: 0 — ствол, 1 — скелетные ветки, 2 — боковые, 3 — побеги с листьями.
SPECIES = {
    "linden_young": dict(          # молодая городская липа (Tilia cordata), 10–15 лет, обрезана снизу под пешеходов
        height=(6.2, 7.4), trunk_r=0.10, clear=2.1, crown_w=(4.4, 5.4), crown_shape="ovoid",
        l1_count=(21, 27), l1_angle=(52, 80), l1_len=(1.9, 2.7), l1_up=0.22, l1_droop=0.22,
        l2_per_m=(4.6, 5.6), l2_angle=(35, 62), l2_len=(0.6, 1.15), l2_up=0.10, l2_droop=0.45,
        l3_per_m=(11.0, 14.0), l3_angle=(40, 72), l3_len=(0.18, 0.36), l3_flat=0.7,
        leaf_step=0.030, leaf_len=(0.070, 0.098), petiole=0.03, leaf_tilt=(5, 30),
        leaves_target=11000, bark_tex_m=0.55, seg_len=(0.30, 0.26, 0.26, 0.40), sides=(10, 5, 4, 3),
    ),
    # Большие взрослые деревья (бульвары, дворы): вместо отдельных листьев — карточки-«гроздья» (cluster_cards.py),
    # ~1500–2500 карточек по 2 треугольника. Для вида с 5 м и дальше; рядом с игроком на площади — linden_young.
    "linden_mature": dict(         # взрослая липа, 40–60 лет: высокий овальный купол
        cards="linden_clusters", height=(14.0, 17.5), trunk_r=0.27, clear=3.0, crown_w=(9.0, 11.5), crown_shape="ovoid",
        l1_count=(22, 28), l1_angle=(38, 72), l1_len=(3.2, 5.6), l1_up=0.40, l1_droop=0.22,
        l2_per_m=(3.2, 4.2), l2_angle=(35, 65), l2_len=(1.0, 2.2), l2_up=0.12, l2_droop=0.40,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.16, card_len=(0.85, 1.2), leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=0.95, seg_len=(0.7, 0.6, 0.55, 0.55), sides=(10, 5, 3, 3),
    ),
    "chestnut_mature": dict(       # конский каштан, взрослый: широкий округлый купол, крупные листья
        cards="chestnut_clusters", height=(12.5, 16.0), trunk_r=0.30, clear=2.6, crown_w=(10.0, 13.0), crown_shape="round",
        l1_count=(18, 24), l1_angle=(45, 80), l1_len=(3.5, 6.0), l1_up=0.30, l1_droop=0.30,
        l2_per_m=(2.8, 3.6), l2_angle=(35, 65), l2_len=(1.2, 2.6), l2_up=0.10, l2_droop=0.45,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.24, card_len=(1.3, 1.8), leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=1.0, seg_len=(0.7, 0.6, 0.55, 0.55), sides=(10, 5, 3, 3),
    ),
    "poplar_mature": dict(         # пирамидальный тополь: узкая высокая колонна, ветки круто вверх от самой земли
        cards="linden_clusters", height=(18.0, 23.0), trunk_r=0.30, clear=1.6, crown_w=(3.6, 4.8), crown_shape="ovoid",
        l1_count=(46, 58), l1_angle=(10, 26), l1_len=(3.0, 7.5), l1_up=0.55, l1_droop=0.04,
        l2_per_m=(3.4, 4.4), l2_angle=(18, 42), l2_len=(0.7, 1.5), l2_up=0.30, l2_droop=0.12,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.15, card_len=(0.75, 1.05), leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=0.95, seg_len=(0.8, 0.6, 0.55, 0.55), sides=(10, 5, 3, 3),
    ),
    # 10.12 — остальные породы района (раньше были многогранниками). Карточки: twig_cards.py (берёза) и
    # branch_cards.py (сосна, туя, ель, абрикос) → cluster_cards.py. Формы кроны: cone — ель, column — туя.
    "birch_mature": dict(          # берёза повислая: узкий овал, концы веток свисают
        cards="birch_clusters", height=(13.0, 17.0), trunk_r=0.19, clear=2.6, crown_w=(6.0, 8.0), crown_shape="ovoid",
        l1_count=(24, 30), l1_angle=(28, 58), l1_len=(2.6, 4.6), l1_up=0.30, l1_droop=0.50,
        l2_per_m=(4.0, 5.2), l2_angle=(30, 55), l2_len=(0.8, 1.9), l2_up=-0.05, l2_droop=0.75,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.13, card_len=(0.7, 1.0), leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=0.9, seg_len=(0.7, 0.6, 0.55, 0.55), sides=(10, 5, 3, 3),
    ),
    "pine_mature": dict(           # сосна обыкновенная: высокий голый ствол, неровная крона наверху
        cards="pine_clusters", height=(13.0, 17.0), trunk_r=0.26, clear=7.2, crown_w=(6.0, 8.5), crown_shape="round",
        l1_count=(14, 20), l1_angle=(48, 86), l1_len=(2.4, 4.2), l1_up=0.35, l1_droop=0.15,
        l2_per_m=(2.6, 3.6), l2_angle=(30, 60), l2_len=(0.8, 1.7), l2_up=0.25, l2_droop=0.10,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.19, card_len=(0.9, 1.3), card_t0=0.35, leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=1.0, seg_len=(0.7, 0.6, 0.55, 0.55), sides=(10, 5, 3, 3),
    ),
    "spruce_mature": dict(         # ель: конус от земли, ветки мутовками почти горизонтально, концы чуть вниз
        cards="spruce_clusters", height=(11.0, 15.0), trunk_r=0.22, clear=0.5, crown_w=(4.8, 6.4), crown_shape="cone",
        l1_count=(64, 84), l1_angle=(78, 102), l1_len=(1.4, 3.4), l1_up=0.05, l1_droop=0.35,
        l2_per_m=(3.0, 4.0), l2_angle=(35, 65), l2_len=(0.5, 1.1), l2_up=0.05, l2_droop=0.25,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.16, card_len=(0.7, 1.0), card_t0=0.12, leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=0.9, seg_len=(0.6, 0.5, 0.5, 0.5), sides=(9, 4, 3, 3),
    ),
    "thuja_mature": dict(          # туя западная: плотная колонна, ветки круто вверх от самой земли
        cards="thuja_clusters", height=(4.5, 6.5), trunk_r=0.10, clear=0.25, crown_w=(1.6, 2.3), crown_shape="column",
        l1_count=(40, 55), l1_angle=(12, 32), l1_len=(1.2, 3.0), l1_up=0.6, l1_droop=0.0,
        l2_per_m=(4.0, 5.2), l2_angle=(20, 42), l2_len=(0.3, 0.7), l2_up=0.4, l2_droop=0.0,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.11, card_len=(0.5, 0.75), card_t0=0.08, leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=0.6, seg_len=(0.5, 0.4, 0.4, 0.4), sides=(7, 4, 3, 3),
    ),
    "fruit_mature": dict(          # абрикос/яблоня во дворах и частном секторе: низкий штамб, широкая круглая крона
        cards="fruit_clusters", height=(5.5, 7.5), trunk_r=0.16, clear=1.3, crown_w=(5.5, 7.5), crown_shape="round",
        l1_count=(10, 14), l1_angle=(35, 70), l1_len=(2.0, 3.6), l1_up=0.25, l1_droop=0.25,
        l2_per_m=(3.6, 4.6), l2_angle=(30, 60), l2_len=(0.6, 1.4), l2_up=0.10, l2_droop=0.35,
        l3_per_m=(0, 0), l3_angle=(0, 0), l3_len=(0, 0), l3_flat=0.0,
        card_step=0.15, card_len=(0.6, 0.9), card_t0=0.4, leaf_step=1.0, leaf_len=(0.1, 0.1), petiole=0.0, leaf_tilt=(0, 0),
        bark_tex_m=0.7, seg_len=(0.6, 0.5, 0.5, 0.5), sides=(8, 4, 3, 3),
    ),
}

def rnd(r, a): return r.uniform(a[0], a[1])

def ortho(d):
    a = Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 1, 0))
    return d.cross(a).normalized()

class Tree:
    def __init__(self, sp, seed, atlas):
        self.p = SPECIES[sp]; self.r = random.Random(seed); self.atlas = atlas
        self.branches = []          # (level, pts[], radii[])
        self.leaves = []            # (base, dir_blade, normal, length, cell)
        p, r = self.p, self.r
        self.H = rnd(r, p["height"]); self.W = rnd(r, p["crown_w"]) / 2
        self.cb = p["clear"] + r.uniform(-0.1, 0.25)            # низ кроны
        self.cc = Vector((0, 0, (self.cb + self.H) / 2 + 0.2))  # центр кроны
        self.hr = (self.H - self.cb) / 2 + 0.25                 # полувысота кроны

    # огибающая кроны: насколько точка внутри (1 — центр, 0 — край, <0 — снаружи)
    def inside(self, q):
        shape = self.p.get("crown_shape")
        if shape == "cone":
            if q.z < self.cb - 0.2 or q.z > self.H + 0.2: return -1.0
            R = self.W * max(0.04, (self.H - q.z) / max(0.5, self.H - self.cb)) ** 0.95
            return 1.0 - math.hypot(q.x, q.y) / R
        if shape == "column":
            zc = (q.z - self.cb) / max(0.5, self.H - self.cb)
            if zc < -0.05 or zc > 1.05: return -1.0
            prof = 1.0 if zc < 0.65 else math.sqrt(max(0.0, 1.0 - ((zc - 0.65) / 0.4) ** 2))
            if zc < 0.08: prof *= 0.75 + 3.0 * zc
            return 1.0 - math.hypot(q.x, q.y) / (self.W * max(0.05, prof))
        d = q - self.cc
        k = (d.x ** 2 + d.y ** 2) / (self.W ** 2) + (d.z / self.hr) ** 2 * (1.0 if d.z > 0 else 1.35)
        return 1.0 - math.sqrt(k)

    def curve(self, start, d, length, level, up_bias, droop, wobble):
        n = max(1 if level >= 3 else 2, int(math.ceil(length / self.p["seg_len"][level])))
        pts = [start.copy()]; q = start.copy(); dd = d.copy()
        for i in range(n):
            t = (i + 1) / n
            bend = UP * (up_bias * (1 - t)) - UP * (droop * t * t)
            jit = Vector((self.r.gauss(0, 1), self.r.gauss(0, 1), self.r.gauss(0, 1))) * wobble
            dd = (dd + (bend + jit) * (1.0 / n) * 2.0).normalized()
            q = q + dd * (length / n)
            pts.append(q.copy())
        return pts

    def build(self):
        p, r = self.p, self.r
        # ствол: чуть кривой, до верха кроны
        base = Vector((0, 0, -0.05))
        trunk = self.curve(base, Vector((r.gauss(0, 0.03), r.gauss(0, 0.03), 1)).normalized(), self.H - 0.35, 0, 0.0, 0.0, 0.025)
        tr = [p["trunk_r"] * (1.0 - 0.82 * (i / (len(trunk) - 1)) ** 1.1) for i in range(len(trunk))]
        tr[0] *= 1.35                                        # прикорневое утолщение
        self.branches.append((0, trunk, tr))
        # скелетные ветки по спирали
        n1 = r.randint(*p["l1_count"]); phi = r.uniform(0, 6.28)
        for k in range(n1):
            z = self.cb + (self.H - 0.5 - self.cb) * ((k + r.uniform(0.0, 0.8)) / n1) ** 0.9
            pt, rad = self.point_on(trunk, tr, z)
            phi += math.radians(137.5 + r.gauss(0, 12))
            hz = (z - self.cb) / max(0.5, self.H - self.cb)
            ang = math.radians(rnd(r, p["l1_angle"]) * (1.0 - 0.35 * hz))          # вверху круче
            d = (Vector((math.cos(phi), math.sin(phi), 0)) * math.sin(ang) + UP * math.cos(ang)).normalized()
            # длина по огибающей кроны: от точки до края в этом направлении
            L = self.reach(pt, d) * r.uniform(0.85, 1.0)
            L = max(0.4, min(L, rnd(r, p["l1_len"]) * (1.25 - 0.55 * hz)))
            pts = self.curve(pt, d, L, 1, p["l1_up"], p["l1_droop"], 0.10)
            r1 = min(rad * 0.62, 0.012 + 0.018 * L)
            rr = [r1 * (1.0 - 0.85 * i / (len(pts) - 1)) for i in range(len(pts))]
            self.branches.append((1, pts, rr))
            self.children(pts, rr, 2)
            if p.get("cards"):
                self.add_cards(pts, p.get("card_t0", 0.6))
            else:
                self.add_leaves(pts[int(len(pts) * 0.7):], 0.6)
        # верхушка ствола тоже с побегами
        self.children(trunk[int(len(trunk) * 0.7):], tr[int(len(trunk) * 0.7):], 2)

    def point_on(self, pts, rr, z):
        for i in range(len(pts) - 1):
            if pts[i].z <= z <= pts[i + 1].z:
                t = (z - pts[i].z) / max(1e-6, pts[i + 1].z - pts[i].z)
                return pts[i].lerp(pts[i + 1], t), rr[i] + (rr[i + 1] - rr[i]) * t
        return pts[-1].copy(), rr[-1]

    def reach(self, q, d):
        L = 0.0
        while L < 4.0 and self.inside(q + d * (L + 0.1)) > 0.0:
            L += 0.1
        return L

    def children(self, pts, rr, level):
        p, r = self.p, self.r
        if level == 2:
            per_m, angr, lenr, up, droop = p["l2_per_m"], p["l2_angle"], p["l2_len"], p["l2_up"], p["l2_droop"]
        else:
            per_m, angr, lenr, up, droop = p["l3_per_m"], p["l3_angle"], p["l3_len"], 0.0, 0.0
        total = sum((pts[i + 1] - pts[i]).length for i in range(len(pts) - 1))
        n = int(total * rnd(r, per_m))
        side = 1
        if len(pts) < 2: return
        for k in range(n):
            t = 0.10 + 0.90 * (k + r.random()) / max(1, n)
            if level == 3: t = 0.02 + 0.98 * (k + r.random()) / max(1, n)
            q, d, rad = self.along(pts, rr, t)
            # побеги и боковые ветки — в почти горизонтальной плоскости, поочерёдно влево/вправо (как у липы)
            side = -side
            s = ortho(d) if abs(d.z) > 0.95 else d.cross(UP).normalized()
            s = (s * side + Vector((r.gauss(0, 0.25), r.gauss(0, 0.25), r.gauss(0.15, 0.25)))).normalized()
            ang = math.radians(rnd(r, angr))
            cd = (d * math.cos(ang) + s * math.sin(ang)).normalized()
            if level == 3:
                cd = (cd + UP * (1 - p["l3_flat"]) * 0.3 - UP * cd.z * p["l3_flat"]).normalized()   # побеги плоские
            L = rnd(r, lenr) * (1.0 - 0.45 * t)
            if self.inside(q) < -0.05: continue
            L = min(L, max(0.08, self.reach(q, cd) + 0.15))
            cp = self.curve(q, cd, L, level, up, droop, 0.18 if level == 3 else 0.12)
            r0 = min(rad * 0.7, (0.004 if level == 3 else 0.007) + 0.012 * L)
            cr = [r0 * (1.0 - 0.75 * i / (len(cp) - 1)) for i in range(len(cp))]
            self.branches.append((level, cp, cr))
            if level == 2:
                if self.p.get("cards"):
                    self.add_cards(cp, 0.12)
                else:
                    self.children(cp, cr, 3)
                    self.add_leaves(cp[int(len(cp) * 0.35):], 0.7)
            else:
                self.add_leaves(cp, 1.0)

    def along(self, pts, rr, t):
        segs = [(pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)]
        tot = sum(segs); want = t * tot; acc = 0.0
        for i, s in enumerate(segs):
            if acc + s >= want:
                f = (want - acc) / max(1e-6, s)
                return pts[i].lerp(pts[i + 1], f), (pts[i + 1] - pts[i]).normalized(), rr[i] + (rr[i + 1] - rr[i]) * f
            acc += s
        return pts[-1], (pts[-1] - pts[-2]).normalized(), rr[-1]

    def add_leaves(self, pts, density):
        p, r = self.p, self.r
        if len(pts) < 2: return
        tot = sum((pts[i + 1] - pts[i]).length for i in range(len(pts) - 1))
        n = max(1, int(tot / p["leaf_step"] * density))
        side = 1
        for k in range(n):
            t = (k + 0.5 + r.uniform(-0.3, 0.3)) / n
            q, d, _ = self.along(pts, [0] * len(pts), min(0.999, max(0.0, t)))
            side = -side
            s = d.cross(UP)
            if s.length < 0.2: s = ortho(d)
            s = s.normalized() * side
            # черенок вбок от побега, лист продолжает его наружу; лицо листа — к свету (вверх и наружу)
            pd = (s * 0.8 + d * 0.45 + UP * 0.15).normalized()
            base = q + pd * p["petiole"] * r.uniform(0.7, 1.2)
            out = (q - self.cc); out.z *= 0.5; out = out.normalized() if out.length > 1e-4 else UP
            blade = (pd * 0.75 + d * 0.25 + out * 0.2).normalized()
            blade.z = blade.z * 0.5 - math.sin(math.radians(rnd(r, p["leaf_tilt"]))) * 0.5
            blade = blade.normalized()
            nrm = (UP * 1.0 + out * 0.45 + Vector((r.gauss(0, 0.35), r.gauss(0, 0.35), 0))).normalized()
            nrm = (nrm - blade * nrm.dot(blade)).normalized()
            L = rnd(r, p["leaf_len"]) * (0.85 + 0.3 * max(0.0, self.inside(q)))      # внутри кроны листья крупнее (тень)
            self.leaves.append((base, blade, nrm, L, r.randrange(8), r.random()))

    def add_cards(self, pts, t0):
        """Карточки-грозди вдоль ветки (от доли t0 до конца): основание на ветке, гроздь наружу и вверх."""
        p, r = self.p, self.r
        if len(pts) < 2: return
        tot = sum((pts[i + 1] - pts[i]).length for i in range(len(pts) - 1))
        n = max(1, int(tot * (1 - t0) / p["card_step"]))
        for k in range(n):
            t = t0 + (1 - t0) * (k + r.uniform(0.2, 0.8)) / n
            q, d, _ = self.along(pts, [0] * len(pts), min(0.999, t))
            if self.inside(q) < -0.12: continue
            out = q - self.cc; out.z *= 0.35
            out = out.normalized() if out.length > 1e-3 else d
            g = (out * 0.55 + d * 0.45 + UP * r.uniform(0.15, 0.55) + Vector((r.gauss(0, 0.25), r.gauss(0, 0.25), 0))).normalized()
            # лицо грозди: в основном к небу и наружу, с разбросом
            s = g.cross(UP)
            if s.length < 0.2: s = ortho(g)
            s = s.normalized()
            face = g.cross(s).normalized()
            if face.z < 0: face = -face
            face = (face + s * r.gauss(0, 0.45) + out * 0.25).normalized()
            face = (face - g * face.dot(g)).normalized()
            L = rnd(r, p["card_len"]) * (0.8 + 0.35 * max(0.0, 1.0 - abs(self.inside(q))))
            self.leaves.append((q - g * 0.05, g, face, L, r.randrange(4), r.random()))

    # ---------- сетка ----------
    def mesh(self, coll, lod=0):
        """lod 0 — всё; lod 1 — для 30–150 м: без тонких побегов, ветки в 3 грани, каждый третий лист вдвое крупнее."""
        p = self.p
        atlas = self.atlas
        sfx = "" if lod == 0 else "_lod%d" % lod
        top_cells = [1, 2, 4, 7, 8, 9, 12, 13]                    # тёмное лицо листа
        bottom_cells = [0, 3, 5, 6, 10, 11, 14, 15]               # светлая изнанка
        # --- кора ---
        bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap"); col = bm.loops.layers.float_color.new("Col")
        circ_m = p["bark_tex_m"]
        Hmax = max(self.H, 1.0)
        rb = random.Random(5)
        for level, pts, rr in self.branches:
            sides = p["sides"][min(level, 3)]
            if rr[0] < 0.003: sides = 3
            if lod:
                if level >= 3: continue
                if lod >= 2 and level >= 2: continue
                if lod >= 2 and level == 1 and rr[0] < 0.05: continue
                sides = {0: 6, 1: 4}.get(level, 3) if lod == 1 else {0: 5, 1: 3}.get(level, 3)
                if level >= 1: pts = pts[::2] if len(pts) > 3 else pts; rr = rr[::2] if len(rr) > 3 else rr
            rings = []; vacc = 0.0; prev = None
            frame = ortho((pts[1] - pts[0]).normalized())
            rnd_b = self.r.random()
            for i, q in enumerate(pts):
                d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
                frame = (frame - d * frame.dot(d)).normalized()
                b2 = d.cross(frame)
                if i > 0: vacc += (q - pts[i - 1]).length
                ring = []
                for k in range(sides + 1):
                    a = 2 * math.pi * k / sides
                    off = (frame * math.cos(a) + b2 * math.sin(a)) * rr[i]
                    ring.append((bm.verts.new(q + off), k / sides, vacc / max(0.05, 2 * math.pi * rr[0]) * 1.0, q))
                rings.append(ring)
            for i in range(len(rings) - 1):
                for k in range(sides):
                    vs = [rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]]
                    try:
                        f = bm.faces.new([v[0] for v in vs])
                    except ValueError:
                        continue
                    for lp, v in zip(f.loops, vs):
                        circ = 2 * math.pi * max(rr[0], 0.004)
                        lp[uvl].uv = (v[1] * circ / circ_m, (v[2] * 2 * math.pi * max(0.05, rr[0])) / circ_m)
                        wind = min(1.0, max(0.0, (v[3].z - 1.0) / Hmax) * 0.6 + 0.25 * level)
                        lp[col] = (1.0, wind if level > 0 else 0.03 * max(0.0, v[3].z - 1.0), rnd_b, 1.0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces: f.smooth = True
        bark = self.to_obj(bm, "tree_bark" + sfx, "tree_bark", coll)
        # --- листья ---
        bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap"); uv2 = bm.loops.layers.uv.new("UV2")
        col = bm.loops.layers.float_color.new("Col")
        cn = []
        if p.get("cards"):
            for li, (base, g, face, L, ci, rv) in enumerate(self.leaves):
                if lod == 1 and li % 2: continue
                if lod >= 2 and li % 6: continue
                if lod == 1: L *= 1.35
                if lod >= 2: L *= 2.2
                side = g.cross(face).normalized()
                w = L * 0.5
                cx = (ci % 2) / 2.0; cy = 1.0 - (ci // 2 + 1) / 2.0
                vv = []
                # гроздь — одна карточка, кончик слегка провисает
                for (uu, v) in ((-1.0, 0.0), (1.0, 0.0), (1.0, 1.0), (-1.0, 1.0)):
                    pos = base + g * (v * L) + side * (uu * w) - face * (v * v * 0.12 * L)
                    vv.append((bm.verts.new(pos), uu, v))
                f = bm.faces.new([x[0] for x in vv])
                for lp, x in zip(f.loops, vv):
                    uvp = (cx + (0.5 + x[1] * 0.5) / 2.0, cy + (0.004 + x[2] * 0.99) / 2.0)
                    lp[uvl].uv = uvp; lp[uv2].uv = uvp
                    lp[col] = (1.0, min(1.0, max(0.0, (base.z - 1.0) / Hmax) * 0.6 + 0.6), rv, 1.0)
            leaves = self.to_obj(bm, "tree_leaf" + sfx, "tree_leaf", coll)
            return bark, leaves
        info = atlas["leaves"]
        for li, (base, blade, nrm, L, ci, rv) in enumerate(self.leaves):
            if lod and li % 3: continue
            if lod: L *= 1.75
            cell = top_cells[ci]; under = bottom_cells[(ci * 3 + 1) % 8]
            lw = info[cell]["w"] / max(0.01, info[cell]["h"]) * L            # ширина листа по пропорции клетки
            side = blade.cross(nrm).normalized()
            # лист — одна пластинка (2 треугольника), кончик чуть вниз
            g = []
            for (u, v) in ((-1.0, 0.0), (1.0, 0.0), (1.0, 1.0), (-1.0, 1.0)):
                pos = base + blade * (v * L) + side * (u * lw * 0.5) + nrm * (-v * 0.07 * L)
                g.append((bm.verts.new(pos), u * 0.5, v))
            cx = (cell % 4) / 4.0; cy = 1.0 - (cell // 4 + 1) / 4.0
            ux = (under % 4) / 4.0 - cx; uy = (1.0 - (under // 4 + 1) / 4.0) - cy
            for _ in range(1):
                vs = g
                f = bm.faces.new([v[0] for v in vs])
                for lp, v in zip(f.loops, vs):
                    lp[uvl].uv = (cx + (0.5 + v[1] * info[cell]["w"]) / 4.0, cy + (0.004 + v[2] * info[cell]["h"]) / 4.0)
                    lp[uv2].uv = (cx + ux + (0.5 + v[1] * info[under]["w"]) / 4.0, cy + uy + (0.004 + v[2] * info[under]["h"]) / 4.0)
                    lp[col] = (1.0, min(1.0, max(0.0, (base.z - 1.0) / Hmax) * 0.6 + 0.75), rv, 1.0)
                cn.append((f, nrm, base))
        leaves = self.to_obj(bm, "tree_leaf" + sfx, "tree_leaf", coll)
        return bark, leaves

    def to_obj(self, bm, name, mat, coll):
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        m = bpy.data.materials.get(mat) or bpy.data.materials.new(mat)
        me.materials.append(m)
        ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
        return ob

def shade(tree, bark, leaves, rays=10):
    """Тень внутри кроны: доля лучей к небу, перекрытых листьями и ветками (как AO), и мягкие нормали листьев."""
    import numpy as np
    dg = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(leaves, dg)
    bvb = BVHTree.FromObject(bark, dg)
    rr = random.Random(7)
    dirs = []
    for i in range(rays):
        z = 0.15 + 0.85 * (i + 0.5) / rays; a = i * 2.39996
        s = math.sqrt(1 - z * z); dirs.append(Vector((math.cos(a) * s, math.sin(a) * s, z)))
    for ob in (leaves, bark):
        me = ob.data
        col = me.color_attributes["Col"]
        n = len(me.loops)
        c = np.empty(n * 4, np.float32); col.data.foreach_get("color", c); c = c.reshape(n, 4)
        vis_v = {}
        for poly in me.polygons:
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index
                if vi not in vis_v:
                    q = me.vertices[vi].co
                    hit = 0
                    for d in dirs:
                        o = q + d * 0.05
                        h1 = bvh.ray_cast(o, d, 6.0)[0]
                        h2 = bvb.ray_cast(o, d, 6.0)[0] if h1 is None else None
                        hit += 1 if (h1 is not None or h2 is not None) else 0
                    vis_v[vi] = 1.0 - hit / rays
                c[li, 0] = 0.18 + 0.82 * vis_v[vi]
        col.data.foreach_set("color", c.ravel())
    # нормали листьев: 55 % — от центра кроны (огибающая), 45 % — свои
    me = leaves.data
    cn = []
    for loop in me.loops:
        v = me.vertices[loop.vertex_index].co
        rad = v - tree.cc; rad.x /= tree.W; rad.y /= tree.W; rad.z /= tree.hr * 1.2
        rad = rad.normalized()
        fn = me.polygons[0].normal
        cn.append(rad)
    pn = []
    for poly in me.polygons:
        for li in poly.loop_indices:
            pn.append(poly.normal.copy())
    custom = [(pn[i] * 0.45 + cn[i] * 0.55).normalized() for i in range(len(cn))]
    me.normals_split_custom_set(custom)

def export(path, objs):
    for o in bpy.context.view_layer.objects: o.select_set(False)
    for o in objs: o.select_set(True)
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_texcoords=True,
              export_normals=True, export_materials="EXPORT", export_image_format="NONE", export_yup=True,
              export_animations=False, export_cameras=False, export_lights=False)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(export_colors=True, **kw)

def run(species, seed, atlas_json, out, blend=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    coll = bpy.data.collections.new("Tree"); bpy.context.scene.collection.children.link(coll)
    atlas = json.load(open(atlas_json))
    t = Tree(species, seed, atlas); t.build()
    bark, leaves = t.mesh(coll)
    shade(t, bark, leaves)
    bark1, leaves1 = t.mesh(coll, 1)
    shade(t, bark1, leaves1, rays=6)
    objs = [bark, leaves, bark1, leaves1]
    if t.p.get("cards"):                        # большие деревья — ещё и дальний вариант (от ~150 м)
        bark2, leaves2 = t.mesh(coll, 2)
        shade(t, bark2, leaves2, rays=4)
        objs += [bark2, leaves2]
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    export(out, objs)
    if blend: bpy.ops.wm.save_as_mainfile(filepath=blend)
    return {"leaves": len(t.leaves), "branches": len(t.branches), "bark_tris": sum(len(p.vertices) - 2 for p in bark.data.polygons),
            "leaf_tris": sum(len(p.vertices) - 2 for p in leaves.data.polygons), "H": round(t.H, 2), "W": round(t.W * 2, 2),
            "lod1_tris": sum(len(p.vertices) - 2 for o in (bark1, leaves1) for p in o.data.polygons)}

if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    bl = a[a.index("--blend") + 1] if "--blend" in a else None
    print(run(a[0], int(a[1]), a[2], a[3], bl))
