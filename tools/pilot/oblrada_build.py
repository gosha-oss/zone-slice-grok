# Обласна рада (бул. Шевченка 185) — сборка объёма для игры, образец №1 пилота центра.
# Запускается внутри Blender (через MCP). Строит два объекта в локальных координатах здания:
#   X = вдоль главного фасада (0…99.8 м), Y = вглубь здания (0…51.3 м), Z = высота от площади.
#   oblrada_shell  — камень, гранит, штукатурка, кровля (для запечки AO, есть UV2)
#   oblrada_detail — рамы, стёкла, интерьер за окнами, двери, кондиционеры, флаг
# В игре здание ставится поворотом и сдвигом (world/pilot.gd).
import bpy, bmesh, math, random
from mathutils import Vector

RND = random.Random(185)

# ---------- высоты ----------
Z_PL = 1.0          # верх гранитного цоколя
Z_G = 5.55          # верх первого этажа (низ пояса)
Z_B = 6.22          # верх пояса = пол 2-го этажа
FH = 3.6            # высота типового этажа
Z_E = Z_B + 4 * FH  # 20.62 низ антаблемента
Z_C = 23.06         # верх карниза
REV = 0.34          # глубина откоса окна

# ---------- построитель сетки ----------
class MB:
    def __init__(s, name):
        s.name = name; s.V = []; s.F = []; s.G = {}   # G: грязь по вершинам (номер грани → список)
    def face(s, pts, mat, uv='box', uvs=None, nrm=None, grime=None):
        pts = [tuple(p) for p in pts]
        if nrm is not None and len(pts) >= 3:
            a, b, c = Vector(pts[0]), Vector(pts[1]), Vector(pts[2])
            n = (b - a).cross(c - a)
            if n.length < 1e-12:
                for k in range(3, len(pts)):
                    n = (b - a).cross(Vector(pts[k]) - a)
                    if n.length > 1e-12: break
            if n.dot(Vector(nrm)) < 0:
                            pts = pts[::-1]
                            if uvs: uvs = uvs[::-1]
                            if grime: grime = grime[::-1]
        base = len(s.V); s.V.extend(pts)
        s.F.append((list(range(base, base + len(pts))), mat, uv, uvs))
        if grime: s.G[len(s.F) - 1] = list(grime)

class Fr:
    """Плоскость фасада: a — вдоль (вправо, если смотреть снаружи), h — высота, o — наружу."""
    def __init__(s, p0, t, uoff=0.0):
        s.p0 = Vector((p0[0], p0[1], 0)); s.t = Vector((t[0], t[1], 0)).normalized()
        s.n = Vector((s.t.y, -s.t.x, 0)); s.uoff = uoff
    def P(s, a, h, o):
        return s.p0 + s.t * a + s.n * o + Vector((0, 0, h))
    def N(s, da, dh, do):
        return s.t * da + Vector((0, 0, dh)) + s.n * do

def fquad(mb, fr, pts_aho, nrm_aho, mat, uv=None, grime=None):
    pts = [fr.P(*p) for p in pts_aho]
    mb.face(pts, mat, uv=(uv if uv is not None else ('fr', fr)), nrm=fr.N(*nrm_aho), grime=grime)

def fbox(mb, fr, a0, a1, h0, h1, o0, o1, mat, back=False, bottom=True, top=True, sides=True, uv='box'):
    c = lambda a, h, o: fr.P(a, h, o)
    F = []
    F.append(([c(a0,h0,o1), c(a1,h0,o1), c(a1,h1,o1), c(a0,h1,o1)], fr.N(0,0,1)))
    if back: F.append(([c(a0,h0,o0), c(a1,h0,o0), c(a1,h1,o0), c(a0,h1,o0)], fr.N(0,0,-1)))
    if top: F.append(([c(a0,h1,o0), c(a1,h1,o0), c(a1,h1,o1), c(a0,h1,o1)], fr.N(0,1,0)))
    if bottom: F.append(([c(a0,h0,o0), c(a1,h0,o0), c(a1,h0,o1), c(a0,h0,o1)], fr.N(0,-1,0)))
    if sides:
        F.append(([c(a0,h0,o0), c(a0,h1,o0), c(a0,h1,o1), c(a0,h0,o1)], fr.N(-1,0,0)))
        F.append(([c(a1,h0,o0), c(a1,h1,o0), c(a1,h1,o1), c(a1,h0,o1)], fr.N(1,0,0)))
    for pts, n in F: mb.face(pts, mat, uv=uv, nrm=n)

def cbox(mb, fr, a0, a1, h0, h1, o0, o1, mat, ch=0.015, back=False):
    """Коробка со скошенными рёбрами спереди (видимые блики на гранях)."""
    ch = min(ch, (a1-a0)/3, (h1-h0)/3, (o1-o0)/3)
    fbox(mb, fr, a0+ch, a1-ch, h0+ch, h1-ch, o0, o1, mat, back=back, top=False, bottom=False, sides=False)  # фронт
    c = lambda a, h, o: fr.P(a, h, o)
    oc = o1 - ch
    # боковые и верх/низ — до фаски
    mb.face([c(a0,h0+ch,o0), c(a0,h1-ch,o0), c(a0,h1-ch,oc), c(a0,h0+ch,oc)], mat, nrm=fr.N(-1,0,0))
    mb.face([c(a1,h0+ch,o0), c(a1,h1-ch,o0), c(a1,h1-ch,oc), c(a1,h0+ch,oc)], mat, nrm=fr.N(1,0,0))
    mb.face([c(a0+ch,h1,o0), c(a1-ch,h1,o0), c(a1-ch,h1,oc), c(a0+ch,h1,oc)], mat, nrm=fr.N(0,1,0))
    mb.face([c(a0+ch,h0,o0), c(a1-ch,h0,o0), c(a1-ch,h0,oc), c(a0+ch,h0,oc)], mat, nrm=fr.N(0,-1,0))
    # фаски
    mb.face([c(a0,h0+ch,oc), c(a0,h1-ch,oc), c(a0+ch,h1-ch,o1), c(a0+ch,h0+ch,o1)], mat, nrm=fr.N(-1,0,1))
    mb.face([c(a1,h0+ch,oc), c(a1,h1-ch,oc), c(a1-ch,h1-ch,o1), c(a1-ch,h0+ch,o1)], mat, nrm=fr.N(1,0,1))
    mb.face([c(a0+ch,h1,oc), c(a1-ch,h1,oc), c(a1-ch,h1-ch,o1), c(a0+ch,h1-ch,o1)], mat, nrm=fr.N(0,1,1))
    mb.face([c(a0+ch,h0,oc), c(a1-ch,h0,oc), c(a1-ch,h0+ch,o1), c(a0+ch,h0+ch,o1)], mat, nrm=fr.N(0,-1,1))
    # углы (треугольники фаски)
    for (ax, hx, sa, sh) in ((a0, h0, 1, 1), (a1, h0, -1, 1), (a1, h1, -1, -1), (a0, h1, 1, -1)):
        p1 = c(ax, hx + sh*ch, oc); p2 = c(ax + sa*ch, hx, oc); p3 = c(ax + sa*ch, hx + sh*ch, o1)
        mb.face([p1, p2, p3], mat, nrm=fr.N(-sa, -sh, 1))
    # закрыть узкие полосы между боками и верх/низ (угловые столбики)
    for (ax, hx, sa, sh) in ((a0, h0, 1, 1), (a1, h0, -1, 1), (a1, h1, -1, -1), (a0, h1, 1, -1)):
        p1 = c(ax, hx + sh*ch, o0); p2 = c(ax + sa*ch, hx, o0); p3 = c(ax + sa*ch, hx, oc); p4 = c(ax, hx + sh*ch, oc)
        mb.face([p1, p2, p3, p4], mat, nrm=fr.N(-sa, -sh, 0))

# ---------- протяжка профиля вдоль контура ----------
def ring_normals(ring, closed=True):
    n = len(ring); out = []
    for i in range(n):
        if closed:
            p_prev = Vector(ring[i-1] + (0,)); p = Vector(ring[i] + (0,)); p_next = Vector(ring[(i+1) % n] + (0,))
        else:
            p = Vector(ring[i] + (0,))
            p_prev = Vector(ring[i-1] + (0,)) if i > 0 else p - (Vector(ring[i+1] + (0,)) - p)
            p_next = Vector(ring[i+1] + (0,)) if i < n-1 else p + (p - Vector(ring[i-1] + (0,)))
        t1 = (p - p_prev).normalized(); t2 = (p_next - p).normalized()
        n1 = Vector((t1.y, -t1.x, 0)); n2 = Vector((t2.y, -t2.x, 0))
        m = (n1 + n2)
        if m.length < 1e-6: m = n1
        m.normalize(); sc = 1.0 / max(0.3, m.dot(n1))
        out.append((p, m * sc, n1, n2))
    return out

def sweep(mb, ring, prof, mat, closed=True, uv='box'):
    rn = ring_normals(ring, closed)
    n = len(ring); segs = n if closed else n - 1
    for i in range(segs):
        j = (i + 1) % n
        pi, mi, _, ni = rn[i]; pj, mj, _, _ = rn[j]
        t = (pj - pi).normalized()
        for k in range(len(prof) - 1):
            o0, z0 = prof[k]; o1, z1 = prof[k+1]
            q = [pi + mi*o0 + Vector((0,0,z0)), pj + mj*o0 + Vector((0,0,z0)),
                 pj + mj*o1 + Vector((0,0,z1)), pi + mi*o1 + Vector((0,0,z1))]
            nrm = ni * (z1 - z0) + Vector((0, 0, -(o1 - o0)))
            if (q[0]-q[3]).length < 1e-6 and (q[1]-q[2]).length < 1e-6: continue
            mb.face(q, mat, uv=uv, nrm=nrm)
    return rn

def ring_offset_pts(ring, o, closed=True):
    return [(p + m*o) for (p, m, _, _) in ring_normals(ring, closed)]

# ---------- стена с проёмами ----------
def wall(mb, fr, a0, a1, h0, h1, holes, mat, rev_mat=None):
    rev_mat = rev_mat or mat
    xs = {a0, a1}; zs = {h0, h1}
    for H in holes:
        xs.update((H['a0'], H['a1'])); zs.update((H['h0'], H['h1']))
    xs = sorted(x for x in xs if a0 - 1e-6 <= x <= a1 + 1e-6)
    zs = sorted(z for z in zs if h0 - 1e-6 <= z <= h1 + 1e-6)
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            cx = (xs[i] + xs[i+1]) / 2; cz = (zs[j] + zs[j+1]) / 2
            if any(H['a0'] < cx < H['a1'] and H['h0'] < cz < H['h1'] for H in holes): continue
            # грязь: под окном — потёки от подоконника, под карнизом/поясом — смыв сверху
            ch_ = zs[j+1] - zs[j]; gt = gb = 0.0
            if any(H['a0'] - 1e-4 <= cx <= H['a1'] + 1e-4 and abs(zs[j+1] - H['h0']) < 1e-4 for H in holes):
                gt = 1.0; gb = max(0.0, 1.0 - ch_ / 2.4)
            elif abs(zs[j+1] - h1) < 1e-4:
                gt = 0.55; gb = max(0.0, 0.55 - ch_ / 3.0)
            fquad(mb, fr, [(xs[i],zs[j],0),(xs[i+1],zs[j],0),(xs[i+1],zs[j+1],0),(xs[i],zs[j+1],0)], (0,0,1), mat,
                  grime=[gb, gb, gt, gt] if (gt > 0 or gb > 0) else None)
    for H in holes:
        d = H.get('depth', REV); A0, A1, B0, B1 = H['a0'], H['a1'], H['h0'], H['h1']
        rm = H.get('rev_mat', rev_mat)
        if H.get('kind') == 'arch':
            r = (A1 - A0) / 2; ac = (A0 + A1) / 2; zs_ = B1 - r
            arc = [(ac + r*math.cos(math.pi * k / 12), zs_ + r*math.sin(math.pi * k / 12)) for k in range(13)]  # справа→слева
            # заполнения над аркой (пазухи)
            for k in range(12):
                (x0_, z0_), (x1_, z1_) = arc[k], arc[k+1]
                corner = (A1, B1) if x0_ >= ac - 1e-6 and x1_ >= ac - 1e-6 else (A0, B1)
                fquad(mb, fr, [(x0_, z0_, 0), (x1_, z1_, 0), (corner[0], corner[1], 0)], (0,0,1), mat)
            fquad(mb, fr, [(ac, B1, 0), (A1, B1, 0), (arc[6][0], arc[6][1], 0)], (0,0,1), mat) if False else None
            # откосы
            fquad(mb, fr, [(A0,B0,0),(A0,zs_,0),(A0,zs_,-d),(A0,B0,-d)], (1,0,0), rm, uv='box')
            fquad(mb, fr, [(A1,B0,0),(A1,zs_,0),(A1,zs_,-d),(A1,B0,-d)], (-1,0,0), rm, uv='box')
            for k in range(12):
                (x0_, z0_), (x1_, z1_) = arc[k], arc[k+1]
                mx, mz = (x0_ + x1_)/2 - ac, (z0_ + z1_)/2 - zs_
                fquad(mb, fr, [(x0_,z0_,0),(x1_,z1_,0),(x1_,z1_,-d),(x0_,z0_,-d)], (-mx,-mz,0), rm, uv='box')
            if not H.get('no_bottom'):
                fquad(mb, fr, [(A0,B0,0),(A1,B0,0),(A1,B0,-d),(A0,B0,-d)], (0,1,0), rm, uv='box')
        else:
            fquad(mb, fr, [(A0,B0,0),(A0,B1,0),(A0,B1,-d),(A0,B0,-d)], (1,0,0), rm, uv='box')
            fquad(mb, fr, [(A1,B0,0),(A1,B1,0),(A1,B1,-d),(A1,B0,-d)], (-1,0,0), rm, uv='box')
            fquad(mb, fr, [(A0,B1,0),(A1,B1,0),(A1,B1,-d),(A0,B1,-d)], (0,-1,0), rm, uv='box')
            if not H.get('no_bottom'):
                fquad(mb, fr, [(A0,B0,0),(A1,B0,0),(A1,B0,-d),(A0,B0,-d)], (0,1,0), rm, uv='box')

# ---------- окно ----------
INT_CELLS = 8   # атлас интерьеров 4×2

def window(sh, de, fr, A0, A1, B0, B1, style):
    """Окно в готовом проёме (откосы уже есть). style: frame, kind ('tri'/'two'/'old'/'arch'), sill, sandrik, ac"""
    d = style.get('depth', REV); of = -d + 0.10
    fm = style.get('frame', 'pvc')
    W = A1 - A0; Hh = B1 - B0
    fw = 0.065; sw = 0.05     # ширина коробки и створки
    arch = style.get('kind') == 'arch'
    zs_ = B1 - W/2 if arch else B1
    # коробка
    fbox(de, fr, A0, A0+fw, B0, zs_, of-0.07, of, fm, top=False, bottom=False)
    fbox(de, fr, A1-fw, A1, B0, zs_, of-0.07, of, fm, top=False, bottom=False)
    fbox(de, fr, A0, A1, B0, B0+fw, of-0.07, of, fm, sides=False, bottom=False)
    if not arch:
        fbox(de, fr, A0, A1, B1-fw, B1, of-0.07, of, fm, sides=False, top=False)
    else:
        r = W/2; ac = (A0+A1)/2
        for k in range(12):
            a_ = math.pi*k/12; b_ = math.pi*(k+1)/12
            p = [(ac + r*math.cos(a_), zs_ + r*math.sin(a_)), (ac + r*math.cos(b_), zs_ + r*math.sin(b_)),
                 (ac + (r-fw)*math.cos(b_), zs_ + (r-fw)*math.sin(b_)), (ac + (r-fw)*math.cos(a_), zs_ + (r-fw)*math.sin(a_))]
            fquad(de, fr, [(x, z, of) for x, z in p], (0,0,1), fm, uv='box')
        # лучи в полукруглой фрамуге
        for k in (3, 6, 9):
            a_ = math.pi*k/12
            x1 = ac + (r-fw)*math.cos(a_); z1 = zs_ + (r-fw)*math.sin(a_)
            fquad(de, fr, [(ac-0.02, zs_, of-0.01), (ac+0.02, zs_, of-0.01), (x1+0.02, z1, of-0.01), (x1-0.02, z1, of-0.01)], (0,0,1), fm, uv='box')
    kind = style.get('kind', 'tri')
    zt = B0 + (zs_ - B0) * (0.74 if not arch else 1.0)  # фрамуга
    if kind != 'arch' or True:
        fbox(de, fr, A0+fw, A1-fw, zt-0.035, zt+0.035, of-0.06, of-0.005, fm, sides=False)   # горизонт. импост
    ac = (A0 + A1) / 2
    if kind in ('tri', 'arch', 'old'):
        fbox(de, fr, ac-0.04, ac+0.04, B0+fw, zt-0.035, of-0.06, of-0.005, fm, top=False, bottom=False)
    if kind == 'two':   # трёхчастное: глухая слева, створка справа
        x = A0 + W*0.36
        fbox(de, fr, x-0.04, x+0.04, B0+fw, zt-0.035, of-0.06, of-0.005, fm, top=False, bottom=False)
    if kind in ('tri', 'old') and not arch:
        fbox(de, fr, ac-0.03, ac+0.03, zt+0.035, B1-fw, of-0.06, of-0.005, fm, top=False, bottom=False)
    # створки (рамки) — тонкие наложения
    if kind in ('tri', 'old'):
        for (x0, x1) in ((A0+fw, ac-0.04), (ac+0.04, A1-fw)):
            fbox(de, fr, x0, x0+sw, B0+fw, zt-0.035, of-0.03, of+0.005, fm, top=False, bottom=False, back=False)
            fbox(de, fr, x1-sw, x1, B0+fw, zt-0.035, of-0.03, of+0.005, fm, top=False, bottom=False, back=False)
    # стекло
    if arch:
        gl = [(A0+fw, B0+fw), (A1-fw, B0+fw)] + [(ac + (W/2-fw)*math.cos(math.pi*k/12), zs_ + (W/2-fw)*math.sin(math.pi*k/12)) for k in range(13)]
        fquad(de, fr, [(x, z, of-0.035) for x, z in gl], (0,0,1), 'glass', uv='box')
    else:
        fquad(de, fr, [(A0+fw, B0+fw, of-0.035), (A1-fw, B0+fw, of-0.035), (A1-fw, B1-fw, of-0.035), (A0+fw, B1-fw, of-0.035)], (0,0,1), 'glass', uv='box')
    # интерьер: откосы изнутри + карточка комнаты (атлас)
    oi = of - 0.07; ob = oi - style.get('room', 0.55)
    fquad(de, fr, [(A0, B0, oi), (A0, zs_, oi), (A0-0.15, zs_+0.1, ob), (A0-0.15, B0, ob)], (1,0,0), 'interior_wall', uv='box')
    fquad(de, fr, [(A1, B0, oi), (A1, zs_, oi), (A1+0.15, zs_+0.1, ob), (A1+0.15, B0, ob)], (-1,0,0), 'interior_wall', uv='box')
    fquad(de, fr, [(A0, B0, oi), (A1, B0, oi), (A1+0.15, B0, ob), (A0-0.15, B0, ob)], (0,1,0), 'interior_wall', uv='box')
    fquad(de, fr, [(A0, zs_, oi), (A1, zs_, oi), (A1+0.15, zs_+0.1, ob), (A0-0.15, zs_+0.1, ob)], (0,-1,0), 'interior_wall', uv='box')
    cell = style.get('cell', RND.randrange(INT_CELLS))
    cu0 = (cell % 4) / 4.0; cv0 = (cell // 4) / 2.0
    top_ = B1 + 0.1 if not arch else B1 + 0.1
    uvs = [(cu0, cv0), (cu0 + 0.25, cv0), (cu0 + 0.25, cv0 + 0.5), (cu0, cv0 + 0.5)]
    fquad(de, fr, [(A0-0.15, B0, ob), (A1+0.15, B0, ob), (A1+0.15, top_, ob), (A0-0.15, top_, ob)], (0,0,1), 'interior', uv='explicit')
    de.F[-1] = (de.F[-1][0], 'interior', 'explicit', uvs if True else None)
    # отлив (металл) и каменный подоконник
    fquad(de, fr, [(A0-0.02, B0+0.02, of-0.02), (A1+0.02, B0+0.02, of-0.02), (A1+0.02, B0-0.03, 0.04), (A0-0.02, B0-0.03, 0.04)], (0,1,0.3), 'metal_sill', uv='box')
    if style.get('sill', True):
        cbox(sh, fr, A0-0.12, A1+0.12, B0-0.16, B0-0.03, -0.02, 0.10, 'stone_trim', ch=0.012)
    if style.get('sandrik'):
        cbox(sh, fr, A0-0.28, A1+0.28, B1+0.12, B1+0.30, -0.02, 0.16, 'stone_trim', ch=0.015)
        cbox(sh, fr, A0-0.22, A1+0.22, B1+0.04, B1+0.12, -0.02, 0.09, 'stone_trim', ch=0.01)
    # кондиционер
    if style.get('ac'):
        side = 1 if RND.random() < 0.6 else -1
        ax0 = A1 + 0.12 if side > 0 else A0 - 0.92
        az0 = B0 - 0.78
        cbox(de, fr, ax0, ax0+0.80, az0, az0+0.55, 0.02, 0.30, 'ac', ch=0.02)
        # решётка вентилятора
        cx, cz, rr = ax0 + 0.50, az0 + 0.275, 0.19
        pts = [(cx + rr*math.cos(2*math.pi*k/16), cz + rr*math.sin(2*math.pi*k/16), 0.302) for k in range(16)]
        fquad(de, fr, pts, (0,0,1), 'ac_fan', uv='box')
        # кронштейны
        for bx in (ax0+0.1, ax0+0.66):
            fbox(de, fr, bx, bx+0.04, az0-0.06, az0, 0.0, 0.34, 'metal_dark')

def place_windows(sh, de, fr, a0, a1, floors, bays, style_fn, holes_out, skip=None):
    n = bays; bay = (a1 - a0) / n
    for i in range(n):
        if skip and skip(i): continue
        ac = a0 + bay * (i + 0.5)
        for (fl, B0, B1, W) in floors:
            st = style_fn(i, fl)
            if st is None: continue
            A0, A1 = ac - W/2, ac + W/2
            holes_out.append(dict(a0=A0, a1=A1, h0=B0, h1=B1, kind=st.get('kind'), depth=st.get('depth', REV),
                                  _win=(A0, A1, B0, B1, st)))

def build_windows(sh, de, fr, holes):
    for H in holes:
        if '_win' in H:
            A0, A1, B0, B1, st = H['_win']; window(sh, de, fr, A0, A1, B0, B1, st)

def rand_style(base, ac_p=0.3):
    st = dict(base)
    r = RND.random()
    st['kind'] = 'old' if r < 0.12 else ('two' if r < 0.40 else 'tri')
    st['frame'] = 'wood_frame' if st['kind'] == 'old' else 'pvc'
    st['ac'] = RND.random() < ac_p
    return st

# ---------- колонна ----------
def column(sh, cx, cy, z0, z1, r, mat='stone_trim', seg=24, base_sq=True):
    fr = Fr((0, 0), (1, 0))   # o = -y
    def ring(z, rr): return [Vector((cx + rr*math.cos(2*math.pi*k/seg), cy + rr*math.sin(2*math.pi*k/seg), z)) for k in range(seg)]
    def band(zr0, zr1):
        (za, ra), (zb, rb) = zr0, zr1
        A = ring(za, ra); B = ring(zb, rb)
        for k in range(seg):
            k2 = (k + 1) % seg
            mid = (A[k] + A[k2]) / 2 - Vector((cx, cy, mid_z(za)))
            nrm = Vector((mid.x, mid.y, (ra - rb) * 0.5))
            sh.face([A[k], A[k2], B[k2], B[k]], mat, uv=('cyl', (cx, cy, r)), nrm=nrm)
    def mid_z(z): return z
    hb = 0.32; hc = 0.62
    if base_sq:
        cbox(sh, fr, cx - r*1.22, cx + r*1.22, z0, z0 + hb, -(cy + r*1.22), -(cy - r*1.22), mat, ch=0.02)
    prof = [(z0 + hb, r*1.15), (z0 + hb + 0.06, r*1.17), (z0 + hb + 0.14, r*1.12), (z0 + hb + 0.2, r*1.02),
            (z0 + hb + 0.26, r), (z0 + (z1 - z0) * 0.33, r), (z1 - hc, r * 0.90), (z1 - hc + 0.05, r*0.95),
            (z1 - hc + 0.09, r*0.92), (z1 - hc + 0.2, r * 1.0), (z1 - 0.3, r * 1.22), (z1 - 0.26, r*1.22)]
    for k in range(len(prof) - 1): band(prof[k], prof[k+1])
    cbox(sh, fr, cx - r*1.34, cx + r*1.34, z1 - 0.26, z1, -(cy + r*1.34), -(cy - r*1.34), mat, ch=0.02)

# ---------- пятиконечная звезда ----------
def star(sh, fr, ac, hc, R, depth=0.07):
    pts = []
    for k in range(10):
        ang = math.pi/2 + k * math.pi / 5; rr = R if k % 2 == 0 else R * 0.40
        pts.append((ac + rr*math.cos(ang), hc + rr*math.sin(ang)))
    # фронт: веер от центра; ребра
    for k in range(10):
        p1 = pts[k]; p2 = pts[(k+1) % 10]
        fquad(sh, fr, [(ac, hc, depth + 0.03), (p1[0], p1[1], depth), (p2[0], p2[1], depth)], (0,0,1), 'stone_trim', uv='box')
        dx, dz = p2[0]-p1[0], p2[1]-p1[1]
        fquad(sh, fr, [(p1[0], p1[1], 0), (p2[0], p2[1], 0), (p2[0], p2[1], depth), (p1[0], p1[1], depth)], (dz, -dx, 0), 'stone_trim', uv='box')

def roundel(sh, fr, ac, hc, R):
    seg = 20
    def circ(rr, o): return [(ac + rr*math.cos(2*math.pi*k/seg), hc + rr*math.sin(2*math.pi*k/seg), o) for k in range(seg)]
    rings = [(R, 0.0), (R, 0.06), (R*0.86, 0.09), (R*0.78, 0.05), (R*0.5, 0.05), (R*0.42, 0.10), (R*0.2, 0.13), (0.0, 0.14)]
    for k in range(len(rings) - 1):
        A = circ(*rings[k]); B = circ(*rings[k+1])
        for s in range(seg):
            s2 = (s + 1) % seg
            pts = [A[s], A[s2], B[s2], B[s]]
            mx = math.cos(2*math.pi*(s+0.5)/seg); mz = math.sin(2*math.pi*(s+0.5)/seg)
            dr = rings[k][0] - rings[k+1][0]; do = rings[k+1][1] - rings[k][1]
            nrm = (mx * do, mz * do, dr if abs(dr) > 1e-6 else 0.01)
            if rings[k+1][0] == 0.0: pts = [A[s], A[s2], B[s]]
            fquad(sh, fr, pts, nrm, 'stone_trim', uv='box')

# =====================================================================
#                              СБОРКА
# =====================================================================
def arc_band(mb, fr, ac, hc, r0, r1, o, mat, seg=24, a_from=0.0, a_to=math.pi):
    """Полукольцо (плоская полоса) в плоскости фасада на выносе o."""
    for j in range(seg):
        a_ = a_from + (a_to - a_from) * j / seg; b_ = a_from + (a_to - a_from) * (j + 1) / seg
        fquad(mb, fr, [(ac + r0*math.cos(a_), hc + r0*math.sin(a_), o), (ac + r0*math.cos(b_), hc + r0*math.sin(b_), o),
                       (ac + r1*math.cos(b_), hc + r1*math.sin(b_), o), (ac + r1*math.cos(a_), hc + r1*math.sin(a_), o)], (0, 0, 1), mat, uv='box')

def arc_rim(mb, fr, ac, hc, r, o0, o1, mat, seg=24, inner=False):
    """Торец полукольца (цилиндрическая полоска) между выносами o0 и o1."""
    for j in range(seg):
        a_ = math.pi * j / seg; b_ = math.pi * (j + 1) / seg
        n = (math.cos((a_ + b_) / 2) * (-1 if inner else 1), math.sin((a_ + b_) / 2) * (-1 if inner else 1), 0)
        fquad(mb, fr, [(ac + r*math.cos(a_), hc + r*math.sin(a_), o0), (ac + r*math.cos(b_), hc + r*math.sin(b_), o0),
                       (ac + r*math.cos(b_), hc + r*math.sin(b_), o1), (ac + r*math.cos(a_), hc + r*math.sin(a_), o1)], n, mat, uv='box')

def side_portal(sh, de, fr, ac):
    """Боковой вход (06.12, второй заход): классический гранитный портал вместо плоской рамки.
    Проём 1,9×3,8 м с полукруглым верхом, откос 0,62 м в граните; двустворчатая дубовая дверь с рамой-обвязкой
    и филёнками на фасках, латунные ручки и накладки снизу; над дверью — фрамуга с переплётом-«солнцем»;
    наличник в два уступа, замковый камень, импосты; три гранитные ступени с боковыми тумбами."""
    D = -0.62                                     # плоскость двери (в глубине проёма)
    HS = 3.35                                     # пята арки (верх прямой части проёма)
    # --- дверные полотна ---
    for sgn, (x0_, x1_) in ((-1, (ac - 0.95, ac - 0.012)), (1, (ac + 0.012, ac + 0.95))):
        fbox(de, fr, x0_, x1_, 0.5, 3.12, D - 0.06, D, 'door_wood', sides=True, bottom=False)
        # обвязка (рама полотна): стойки и перекладины, выступают на 2 см
        st = 0.13
        cbox(de, fr, x0_, x0_ + st, 0.5, 3.12, D, D + 0.022, 'door_wood', ch=0.008)
        cbox(de, fr, x1_ - st, x1_, 0.5, 3.12, D, D + 0.022, 'door_wood', ch=0.008)
        for (h0, h1) in ((0.5, 0.72), (1.42, 1.56), (2.36, 2.48), (2.98, 3.12)):
            cbox(de, fr, x0_ + st, x1_ - st, h0, h1, D, D + 0.022, 'door_wood', ch=0.008)
        # филёнки: приподнятая середина с фаской
        for (h0, h1) in ((0.72, 1.42), (1.56, 2.36), (2.48, 2.98)):
            cbox(de, fr, x0_ + st + 0.035, x1_ - st - 0.035, h0 + 0.035, h1 - 0.035, D, D + 0.016, 'door_wood', ch=0.02)
        # латунная ручка-скоба у притвора и накладка снизу
        hx = x1_ - 0.09 if sgn < 0 else x0_ + 0.09
        fbox(de, fr, hx - 0.012, hx + 0.012, 1.0, 1.55, D + 0.05, D + 0.075, 'metal_sill')
        for hh in (1.04, 1.51):
            fbox(de, fr, hx - 0.01, hx + 0.01, hh - 0.01, hh + 0.01, D + 0.022, D + 0.05, 'metal_sill', sides=True)
        fbox(de, fr, x0_ + 0.02, x1_ - 0.02, 0.5, 0.66, D + 0.022, D + 0.03, 'metal_sill')
    # --- фрамуга: брус, стекло, переплёт «солнцем» ---
    cbox(de, fr, ac - 0.95, ac + 0.95, 3.12, HS + 0.06, D - 0.02, D + 0.04, 'door_wood', ch=0.01)
    arc_pts = [(ac + 0.95*math.cos(math.pi*j/24), HS + 0.06 + 0.95*math.sin(math.pi*j/24), D - 0.01) for j in range(25)]
    fquad(de, fr, arc_pts, (0, 0, 1), 'glass', uv='box')
    for j in range(1, 8):
        a_ = math.pi * j / 8
        x_, h_ = math.cos(a_), math.sin(a_)
        # тонкий брусок от центра к дуге
        cx, ch_ = ac + 0.15 * x_, HS + 0.06 + 0.15 * h_
        ex, eh = ac + 0.93 * x_, HS + 0.06 + 0.93 * h_
        px, ph = -h_ * 0.018, x_ * 0.018
        fquad(de, fr, [(cx - px, ch_ - ph, D + 0.02), (ex - px, eh - ph, D + 0.02), (ex + px, eh + ph, D + 0.02), (cx + px, ch_ + ph, D + 0.02)], (0, 0, 1), 'door_wood', uv='box')
    arc_band(de, fr, ac, HS + 0.06, 0.0, 0.16, D + 0.025, 'door_wood', seg=12)
    arc_band(de, fr, ac, HS + 0.06, 0.90, 0.95, D + 0.025, 'door_wood', seg=24)
    # --- наличник: два уступа, импосты, замковый камень ---
    # внешний уступ (0.30 шириной, вынос 0.10), внутренний (0.14, вынос 0.16)
    for (w0, w1, o) in ((0.95, 1.10, 0.16), (1.10, 1.42, 0.10)):
        cbox(sh, fr, ac - w1, ac - w0, 0.5, HS, 0.0, o, 'granite', ch=0.012)
        cbox(sh, fr, ac + w0, ac + w1, 0.5, HS, 0.0, o, 'granite', ch=0.012)
        arc_band(sh, fr, ac, HS, w0, w1, o, 'granite')
        arc_rim(sh, fr, ac, HS, w1, 0.0, o, 'granite')
        arc_rim(sh, fr, ac, HS, w0, 0.0, o, 'granite', inner=True)
    # импосты (пята арки) — выступающие плиты
    for sx in (-1, 1):
        a0_ = ac + 0.95 if sx > 0 else ac - 1.47
        cbox(sh, fr, a0_, a0_ + 0.52, HS - 0.16, HS, 0.0, 0.21, 'granite', ch=0.015)
    # замковый камень
    kh = HS + 0.95
    fquad(sh, fr, [(ac - 0.17, kh - 0.05, 0.24), (ac + 0.17, kh - 0.05, 0.24), (ac + 0.24, kh + 0.52, 0.24), (ac - 0.24, kh + 0.52, 0.24)], (0, 0, 1), 'granite', uv='box')
    for (pa, pb, n) in (((ac - 0.17, kh - 0.05), (ac - 0.24, kh + 0.52), (-1, 0, 0)), ((ac + 0.24, kh + 0.52), (ac + 0.17, kh - 0.05), (1, 0, 0)),
                        ((ac - 0.24, kh + 0.52), (ac + 0.24, kh + 0.52), (0, 1, 0)), ((ac + 0.17, kh - 0.05), (ac - 0.17, kh - 0.05), (0, -1, 0))):
        fquad(sh, fr, [(pa[0], pa[1], 0.0), (pb[0], pb[1], 0.0), (pb[0], pb[1], 0.24), (pa[0], pa[1], 0.24)], n, 'granite', uv='box')
    # карниз-сандрик над порталом
    cbox(sh, fr, ac - 1.75, ac + 1.75, HS + 1.62, HS + 1.78, 0.0, 0.32, 'granite', ch=0.02)
    cbox(sh, fr, ac - 1.62, ac + 1.62, HS + 1.50, HS + 1.62, 0.0, 0.22, 'granite', ch=0.015)
    # --- ступени и тумбы ---
    for k in range(3):
        cbox(sh, fr, ac - 1.7 - k*0.12, ac + 1.7 + k*0.12, -0.4, 0.5 - k*0.15, 0.0, 0.45 + k*0.36, 'granite', ch=0.012)
    for sx in (-1, 1):
        cbox(sh, fr, ac + sx*1.78 - 0.2, ac + sx*1.78 + 0.2, 0.0, 1.05, 0.0, 1.25, 'granite', ch=0.02)
        cbox(sh, fr, ac + sx*1.78 - 0.25, ac + sx*1.78 + 0.25, 1.05, 1.17, -0.02, 1.3, 'granite', ch=0.02)
    # фонарь над дверью (бра) — тёмный металл с матовым плафоном
    fbox(sh, fr, ac - 0.05, ac + 0.05, HS + 1.22, HS + 1.42, 0.0, 0.32, 'metal_dark')
    cbox(sh, fr, ac - 0.11, ac + 0.11, HS + 0.98, HS + 1.24, 0.22, 0.44, 'pvc', ch=0.03)

def build():
    sh = MB('oblrada_shell'); de = MB('oblrada_detail')
    L_PAV = 15.9; X_R = 99.8; D_MID = 1.25
    # внешний контур (CCW, x — вдоль фасада, y — вглубь)
    foot = [(0,0),(L_PAV,0),(L_PAV,D_MID),(83.9,D_MID),(83.9,0),(X_R,0),(X_R,51.3),(84.1,51.3),(84.1,49.2),
            (70.5,49.2),(70.5,54.3),(29.3,54.3),(29.3,49.2),(16.3,49.2),(16.3,51.3),(0,51.3)]
    # контур карниза: фасад выпрямлен по павильонам
    cring = [(0,0),(X_R,0),(X_R,51.3),(84.1,51.3),(84.1,49.2),(70.5,49.2),(70.5,54.3),(29.3,54.3),(29.3,49.2),
             (16.3,49.2),(16.3,51.3),(0,51.3)]
    # ---- цоколь, пояс, антаблемент, парапет ----
    sweep(sh, cring, [(0.0,-1.6),(0.11,-1.6),(0.11,0.86),(0.07,0.96),(0.0,Z_PL)], 'granite')
    sweep(sh, cring, [(0.0,Z_G),(0.05,Z_G+0.03),(0.10,Z_G+0.12),(0.20,Z_G+0.20),(0.30,Z_G+0.36),(0.32,Z_G+0.42),
                     (0.32,Z_B-0.06),(0.26,Z_B-0.02),(0.0,Z_B)], 'stone_trim')
    ent = [(0.00,Z_E),(0.04,Z_E),(0.04,Z_E+0.35),(0.08,Z_E+0.37),(0.08,Z_E+0.68),(0.14,Z_E+0.74),(0.14,Z_E+0.80),
           (0.00,Z_E+0.82),(0.00,22.20),(0.12,22.24),(0.22,22.32),(0.30,22.36),(0.30,22.55),(0.92,22.58),(0.95,22.62),
           (0.95,22.86),(1.00,22.90),(1.06,23.00),(1.06,Z_C),(-0.30,Z_C+0.05)]
    sweep(sh, cring, ent, 'stone_trim')
    sweep(sh, cring, [(-0.30,Z_C+0.05),(-0.22,Z_C+0.05),(-0.22,24.0),(-0.15,24.02),(-0.15,24.18),(-0.82,24.22),(-0.82,23.5)], 'stone_trim')
    # сухарики (дентикулы) под слезником
    rn = ring_normals(cring)
    for i in range(len(cring)):
        p, m, n1, n2 = rn[i]; q = rn[(i+1) % len(cring)][0]
        t = (q - p); L = t.length; t.normalize(); nrm = Vector((t.y, -t.x, 0))
        fr = Fr((p.x, p.y), (t.x, t.y))
        k = 0.3
        while k < L - 0.3:
            fbox(sh, fr, k, k + 0.13, 22.36, 22.55, 0.30, 0.42, 'stone_trim')
            k += 0.26
    # потолок над колоннадой (от выпрямленного карниза до стены середины)
    fr0 = Fr((0, 0), (1, 0))
    fquad(sh, fr0, [(L_PAV, Z_E, 0.0), (83.9, Z_E, 0.0), (83.9, Z_E, -D_MID), (L_PAV, Z_E, -D_MID)], (0,-1,0), 'stone_trim', uv='box')

    fquad(sh, fr0, [(L_PAV, Z_B, 0.0), (83.9, Z_B, 0.0), (83.9, Z_B, -D_MID), (L_PAV, Z_B, -D_MID)], (0,1,0), 'stone_trim', uv='box')
    # ---- главный фасад: середина с колоннадой ----
    frm = Fr((L_PAV, D_MID), (1, 0))   # a от 0 до 68.0
    Lm = 83.9 - L_PAV; NB = 19; bay = Lm / NB
    floors_up = [(k, Z_B + (k-2)*FH + 0.92, Z_B + (k-2)*FH + 0.92 + (2.15 if k < 5 else 1.95), 1.62) for k in (2, 3, 4, 5)]
    holes = []
    place_windows(sh, de, frm, 0, Lm, floors_up, NB, lambda i, fl: rand_style(dict(sill=True), 0.35), holes)
    wall(sh, frm, 0, Lm, Z_B, Z_E, holes, 'stone')
    build_windows(sh, de, frm, holes)
    # колонны (полуколонны большого ордера) по границам пролётов
    for i in range(NB + 1):
        column(sh, L_PAV + i*bay, D_MID - 0.55, Z_B, Z_E, 0.55)
    # розетки между 2 и 3 этажом, балюстрадные филёнки под окнами 2 этажа
    for i in range(NB):
        ac = (i + 0.5) * bay
        roundel(sh, frm, ac, Z_B + FH + 0.42 - 0.18, 0.44)
        z0 = Z_B + 0.10; z1 = Z_B + 0.62
        fbox(sh, frm, ac - 0.85, ac + 0.85, z0, z1, -0.06, 0.0, 'stone_trim', back=False, top=False, bottom=False, sides=False) if False else None
        cbox(sh, frm, ac - 0.95, ac + 0.95, z1, z1 + 0.08, -0.02, 0.07, 'stone_trim', ch=0.01)
        for b in range(7):
            bx = ac - 0.78 + b * 0.26
            cbox(sh, frm, bx - 0.05, bx + 0.05, z0, z1, -0.02, 0.06, 'stone_trim', ch=0.012)
    # первый этаж середины: окна + портал (3 средних пролёта)
    floors_g = [(1, 1.95, 4.45, 1.62)]
    holes = []
    frg = Fr((L_PAV, 0.0), (1, 0))
    place_windows(sh, de, frg, 0, Lm, floors_g, NB, lambda i, fl: rand_style(dict(sill=True), 0.15), holes, skip=lambda i: 8 <= i <= 10)
    wall(sh, frg, 0, Lm, Z_PL, Z_G, holes, 'stone_rust')
    build_windows(sh, de, frg, holes)
    # обрамления окон первого этажа (наличники)
    for H in holes:
        A0, A1, B0, B1, _ = H['_win']
        cbox(sh, frg, A0-0.18, A0, B0, B1+0.18, 0, 0.06, 'stone_trim', ch=0.01)
        cbox(sh, frg, A1, A1+0.18, B0, B1+0.18, 0, 0.06, 'stone_trim', ch=0.01)
        cbox(sh, frg, A0, A1, B1, B1+0.18, 0, 0.06, 'stone_trim', ch=0.01)
    # портал
    pa0 = 8*bay - 0.35; pa1 = 11*bay + 0.35; po = 0.7
    frp = Fr((L_PAV + pa0, -po), (1, 0))
    PW = pa1 - pa0
    dholes = []
    for k in range(3):
        ac = (k + 0.5) * (PW / 3)
        dholes.append(dict(a0=ac-1.05, a1=ac+1.05, h0=0.45, h1=4.55, kind='arch', depth=0.55, rev_mat='granite', no_bottom=False))
    wall(sh, frp, 0, PW, -0.3, 5.3, dholes, 'granite', rev_mat='granite')
    fquad(sh, frp, [(0,-0.3,0),(0,5.3,0),(0,5.3,-po),(0,-0.3,-po)], (-1,0,0), 'granite', uv='box')
    fquad(sh, frp, [(PW,-0.3,0),(PW,5.3,0),(PW,5.3,-po),(PW,-0.3,-po)], (1,0,0), 'granite', uv='box')
    cbox(sh, frp, -0.12, PW + 0.12, 5.3, 5.55, -po, 0.16, 'granite', ch=0.02)
    for k, H in enumerate(dholes):
        A0, A1 = H['a0'], H['a1']; ac = (A0 + A1)/2; od = -0.55
        # двери: две створки с филёнками
        for (x0, x1) in ((A0, ac - 0.01), (ac + 0.01, A1)):
            fbox(de, frp, x0, x1, 0.45, 3.5, od - 0.06, od, 'door_wood', sides=False, bottom=False)
            for (z0, z1) in ((0.65, 1.55), (1.75, 2.65), (2.85, 3.3)):
                cbox(de, frp, x0 + 0.12, x1 - 0.12, z0, z1, od, od + 0.035, 'door_wood', ch=0.012)
            fbox(de, frp, x0 + 0.3 if x0 < ac else x1 - 0.34, (x0 + 0.34) if x0 < ac else x1 - 0.3, 1.5, 1.9, od, od + 0.08, 'metal_dark')
        fbox(de, frp, A0, A1, 3.5, 3.62, od - 0.06, od + 0.02, 'door_wood', sides=False)
        # люнет: решётка лучами или часы
        r = 1.05; zs_ = 3.5
        if k == 1:
            pts = [(ac + 0.82*math.cos(2*math.pi*j/32), zs_ + 0.52 + 0.46*math.sin(2*math.pi*j/32), od + 0.05) for j in range(32)]
            fquad(de, frp, [(ac - 1.0, zs_ + 0.02, od), (ac + 1.0, zs_ + 0.02, od), (ac + 1.0, 4.5, od), (ac - 1.0, 4.5, od)], (0,0,1), 'granite', uv='box')
            pts = [(ac + 0.42*math.cos(2*math.pi*j/32), zs_ + 0.55 + 0.42*math.sin(2*math.pi*j/32), od + 0.06) for j in range(32)]
            uvs = [(0.5 + 0.5*math.cos(2*math.pi*j/32), 0.5 + 0.5*math.sin(2*math.pi*j/32)) for j in range(32)]
            fquad(de, frp, pts, (0,0,1), 'clock_face', uv='explicit')
            de.F[-1] = (de.F[-1][0], 'clock_face', 'explicit', uvs if Vector(de.V[de.F[-1][0][1]]).y <= Vector(de.V[de.F[-1][0][0]]).y + 10 else uvs)
            for j in range(32):
                a_ = 2*math.pi*j/32; b_ = 2*math.pi*(j+1)/32
                p = [(ac + 0.42*math.cos(a_), zs_+0.55+0.42*math.sin(a_), od+0.06), (ac + 0.42*math.cos(b_), zs_+0.55+0.42*math.sin(b_), od+0.06),
                     (ac + 0.5*math.cos(b_), zs_+0.55+0.5*math.sin(b_), od+0.09), (ac + 0.5*math.cos(a_), zs_+0.55+0.5*math.sin(a_), od+0.09)]
                fquad(de, frp, p, (math.cos(a_+0.1), math.sin(a_+0.1), 0.6), 'metal_dark', uv='box')
        else:
            arc_pts = [(ac + (r-0.04)*math.cos(math.pi*j/16), zs_ + (r-0.04)*math.sin(math.pi*j/16), od - 0.04) for j in range(17)]
            fquad(de, frp, arc_pts, (0,0,1), 'glass', uv='box')
            for j in range(1, 8):
                a_ = math.pi * j / 8
                x1 = ac + (r - 0.05)*math.cos(a_); z1 = zs_ + (r-0.05)*math.sin(a_)
                fquad(de, frp, [(ac-0.025, zs_, od), (ac+0.025, zs_, od), (x1+0.025, z1, od), (x1-0.025, z1, od)], (0,0,1), 'metal_dark', uv='box')
            for rr in (0.35, 0.7):
                for j in range(8):
                    a_ = math.pi*j/8; b_ = math.pi*(j+1)/8
                    fquad(de, frp, [(ac+rr*math.cos(a_), zs_+rr*math.sin(a_), od), (ac+rr*math.cos(b_), zs_+rr*math.sin(b_), od),
                                    (ac+(rr+0.04)*math.cos(b_), zs_+(rr+0.04)*math.sin(b_), od), (ac+(rr+0.04)*math.cos(a_), zs_+(rr+0.04)*math.sin(a_), od)], (0,0,1), 'metal_dark', uv='box')
        # таблички у дверей
        if k == 0:
            fbox(de, frp, A0 - 0.62, A0 - 0.12, 1.5, 2.2, 0.0, 0.03, 'metal_dark')
        if k == 2:
            fbox(de, frp, A1 + 0.12, A1 + 0.62, 1.5, 2.2, 0.0, 0.03, 'metal_dark')
    # ступени
    frs = Fr((L_PAV + pa0 - 1.2, -po), (1, 0))
    for k, (z, dd) in enumerate(((0.45, 0.0), (0.30, 0.38), (0.15, 0.76))):
        cbox(sh, frs, -k*0.3, PW + 2.4 + k*0.3, -0.4, z, -0.05, dd + 0.38, 'granite', ch=0.012)

    # ---- павильоны (левый и правый) ----
    for side, x0 in (('L', 0.0), ('R', 83.9)):
        fr = Fr((x0, 0.0), (1, 0)); W = L_PAV if side == 'L' else X_R - 83.9
        la0 = (W - 6.4) / 2; la1 = la0 + 6.4; ldep = 1.4
        zl1 = Z_E - FH   # верх лоджии (пол 5 этажа)
        holes = [dict(a0=la0, a1=la1, h0=Z_B, h1=zl1, depth=ldep, kind='recess', no_bottom=False, rev_mat='stone')]
        # арочное окно 5 этажа
        holes.append(dict(a0=W/2 - 1.1, a1=W/2 + 1.1, h0=17.45, h1=20.3, kind='arch', depth=REV,
                          _win=(W/2 - 1.1, W/2 + 1.1, 17.45, 20.3, dict(kind='arch', frame='pvc', sill=True))))
        wall(sh, fr, 0, W, Z_B, Z_E, holes, 'stone')
        build_windows(sh, de, fr, holes)
        # задняя стенка лоджии с окнами 2–4 этажей
        frl = Fr((x0 + la0, ldep), (1, 0))
        lh = []
        for k in (2, 3, 4):
            zb = Z_B + (k-2)*FH
            for wc in (1.07, 3.2, 5.33):
                st = rand_style(dict(sill=True), 0.25)
                lh.append(dict(a0=wc-0.7, a1=wc+0.7, h0=zb+0.92, h1=zb+3.0, depth=REV, _win=(wc-0.7, wc+0.7, zb+0.92, zb+3.0, st)))
        wall(sh, frl, 0, 6.4, Z_B, zl1, lh, 'stone')
        build_windows(sh, de, frl, lh)
        # межэтажные плиты-балконы в лоджии
        for k in (3, 4):
            zb = Z_B + (k-2)*FH
            fbox(sh, frl, 0, 6.4, zb - 0.22, zb, 0, ldep - 0.15, 'stone_trim')
            for b in range(15):
                bx = 0.25 + b * 0.42
                cbox(sh, frl, bx, bx + 0.09, zb, zb + 0.95, ldep - 0.45, ldep - 0.33, 'stone_trim', ch=0.01)
            cbox(sh, frl, 0, 6.4, zb + 0.95, zb + 1.07, ldep - 0.52, ldep - 0.26, 'stone_trim', ch=0.01)
        # две колонны в антах
        for cxr in (2.13, 4.27):
            column(sh, x0 + la0 + cxr, 0.62, Z_B, zl1, 0.46)
        # звёзды на простенках
        for ac_ in (la0 / 2, (la1 + W) / 2):
            for hz in (10.2, 14.0):
                star(sh, fr, ac_, hz, 0.62)
        # первый этаж павильона
        hg = []
        place_windows(sh, de, fr, 0, W, [(1, 1.95, 4.45, 1.62)], 3, lambda i, fl: rand_style(dict(sill=True), 0.2), hg)
        wall(sh, fr, 0, W, Z_PL, Z_G, hg, 'stone_rust')
        build_windows(sh, de, fr, hg)
        # торцы уступа павильона (1.25 м)
        frj = Fr((L_PAV, 0.0), (0, 1)) if side == 'L' else Fr((83.9, D_MID), (0, -1))
        wall(sh, frj, 0, D_MID, Z_B, Z_E, [], 'stone')

    # ---- боковые и задние фасады ----
    def side_facade(p0, p1, bays, pil=True, door_bay=None, skip=None, style_ac=0.25):
        t = (p1[0]-p0[0], p1[1]-p0[1]); L = math.hypot(*t)
        fr = Fr(p0, t)
        fl = [(k, Z_B + (k-2)*FH + 0.92, Z_B + (k-2)*FH + 0.92 + (2.15 if k < 5 else 1.95), 1.55) for k in (2,3,4,5)]
        holes = []
        place_windows(sh, de, fr, 0, L, fl, bays, lambda i, f: rand_style(dict(sill=True, sandrik=(f == 2)), style_ac), holes, skip=skip)
        wall(sh, fr, 0, L, Z_B, Z_E, holes, 'stone'); build_windows(sh, de, fr, holes)
        hg = []
        place_windows(sh, de, fr, 0, L, [(1, 1.95, 4.45, 1.55)], bays, lambda i, f: rand_style(dict(sill=True), 0.15), hg,
                      skip=lambda i: (door_bay is not None and i == door_bay) or (skip and skip(i)))
        bay = L / bays
        if door_bay is not None:
            ac = (door_bay + 0.5) * bay
            hg.append(dict(a0=ac - 0.95, a1=ac + 0.95, h0=0.5, h1=4.3, kind='arch', depth=0.62, rev_mat='granite'))
        wall(sh, fr, 0, L, Z_PL, Z_G, hg, 'stone_rust'); build_windows(sh, de, fr, hg)
        # подвальные окошки в цоколе
        for i in range(bays):
            if skip and skip(i): continue
            if door_bay is not None and i == door_bay: continue
            ac = (i + 0.5) * bay
            fbox(de, fr, ac - 0.42, ac + 0.42, 0.25, 0.72, 0.105, 0.115, 'metal_dark', sides=False, top=False, bottom=False)
        if door_bay is not None:
            ac = (door_bay + 0.5) * bay
            side_portal(sh, de, fr, ac)
        if pil:
            for i in range(bays + 1):
                a = i * bay
                a0_, a1_ = max(0.0, a - 0.36), min(L, a + 0.36)
                cbox(sh, fr, a0_, a1_, Z_B, Z_E - 0.45, 0, 0.13, 'stone_trim', ch=0.012)
                cbox(sh, fr, max(0.0, a - 0.46), min(L, a + 0.46), Z_E - 0.45, Z_E, 0, 0.2, 'stone_trim', ch=0.015)
                cbox(sh, fr, max(0.0, a - 0.44), min(L, a + 0.44), Z_B, Z_B + 0.4, 0, 0.18, 'stone_trim', ch=0.015)
        return fr, bay

    side_facade((X_R, 0), (X_R, 51.3), 15, pil=True, door_bay=10)
    side_facade((0, 51.3), (0, 0), 15, pil=True, door_bay=4)
    # зад: павильоны, задняя стена, задний флигель
    side_facade((X_R, 51.3), (84.1, 51.3), 4, pil=False)
    side_facade((84.1, 49.2), (70.5, 49.2), 4, pil=False)
    side_facade((70.5, 49.2), (70.5, 54.3), 1, pil=False)
    side_facade((70.5, 54.3), (29.3, 54.3), 12, pil=False, skip=lambda i: 2 <= i <= 9)
    side_facade((29.3, 54.3), (29.3, 49.2), 1, pil=False)
    side_facade((29.3, 49.2), (16.3, 49.2), 4, pil=False)
    side_facade((16.3, 51.3), (0, 51.3), 4, pil=False)
    for (p0, p1) in (((84.1, 51.3), (84.1, 49.2)), ((16.3, 49.2), (16.3, 51.3))):
        fr = Fr(p0, (p1[0]-p0[0], p1[1]-p0[1])); L = math.hypot(p1[0]-p0[0], p1[1]-p0[1])
        wall(sh, fr, 0, L, Z_PL, Z_G, [], 'stone_rust'); wall(sh, fr, 0, L, Z_B, Z_E, [], 'stone')

    # ---- дворы ----
    for (cx0, cx1) in ((14.5, 42.5), (57.3, 85.3)):
        cy0, cy1 = 14.0, 36.0
        court = [(cx0, cy0), (cx0, cy1), (cx1, cy1), (cx1, cy0)]   # CW → наружу = внутрь двора
        for k in range(4):
            p0 = court[k]; p1 = court[(k+1) % 4]
            t = (p1[0]-p0[0], p1[1]-p0[1]); L = math.hypot(*t); fr = Fr(p0, t)
            nb = max(1, round(L / 3.4))
            fl = [(1, 1.6, 3.9, 1.45)] + [(k2, Z_B + (k2-2)*FH + 0.92, Z_B + (k2-2)*FH + 2.95, 1.45) for k2 in (2,3,4,5)]
            holes = []
            place_windows(sh, de, fr, 0, L, fl, nb, lambda i, f: rand_style(dict(sill=False, depth=0.28), 0.45), holes)
            wall(sh, fr, 0, L, 0.0, 22.4, holes, 'plaster_court')
            build_windows(sh, de, fr, holes)
        sweep(sh, court, [(0.0, 22.4), (0.25, 22.45), (0.35, 22.6), (0.35, 22.7), (0.0, 22.75)], 'stone_trim')
        sweep(sh, court, [(0.0, 0.0), (0.06, 0.0), (0.06, 0.5), (0.0, 0.55)], 'granite')
        fquad(sh, Fr((0, 0), (1, 0)), [(cx0, 0.02, -cy0), (cx1, 0.02, -cy0), (cx1, 0.02, -cy1), (cx0, 0.02, -cy1)], (0, 1, 0), 'court_ground', uv='box')

    # ---- кровля ----
    roof_ring = [(0.0, 0.0), (X_R, 0.0), (X_R, 49.2), (0.0, 49.2)]
    sweep(sh, roof_ring, [(-0.82, 23.5), (-6.4, 25.7)], 'roof_metal')
    top_outer = ring_offset_pts(roof_ring, -6.4)
    holes_top = []
    for (cx0, cx1) in ((14.5, 42.5), (57.3, 85.3)):
        court = [(cx0, 14.0), (cx0, 36.0), (cx1, 36.0), (cx1, 14.0)]
        sweep(sh, court, [(0.0, 22.75), (-6.4, 25.7)], 'roof_metal')   # от двора вверх к коньку
        holes_top.append(ring_offset_pts(court, -6.4))
    # плоская часть по коньку: внешний прямоугольник минус дворы (треугуляция в bmesh)
    roof_fill = (top_outer, holes_top, 25.7)
    # задние площадки (павильоны и флигель) — плоско за парапетом
    for (x0, x1, y0, y1) in ((0, 16.3, 49.2, 51.3), (84.1, X_R, 49.2, 51.3), (29.3, 70.5, 49.2, 54.3)):
        fquad(sh, Fr((0, 0), (1, 0)), [(x0, 23.5, -y0), (x1, 23.5, -y0), (x1, 23.5, -y1), (x0, 23.5, -y1)], (0, 1, 0), 'roof_metal', uv='box')
    # вентшахты и трубы на кровле
    for (x, y) in ((8, 7), (30, 6.5), (70, 6.5), (92, 8), (8, 42), (50, 44), (92, 42), (50, 7)):
        fr = Fr((x, y), (1, 0))
        cbox(sh, fr, -0.6, 0.6, 23.5, 26.6, -0.6, 0.6, 'brick', ch=0.02, back=True)
        fbox(sh, fr, -0.75, 0.75, 26.6, 26.75, -0.75, 0.75, 'metal_dark')

    # ---- центральный аттик с гербом и флагштоком ----
    ac = L_PAV + 9.5 * bay
    fr = Fr((0, 0), (1, 0))
    cbox(sh, fr, ac - 6.2, ac + 6.2, Z_C, 25.1, -1.6, 0.0, 'stone', ch=0.02, back=True)
    cbox(sh, fr, ac - 6.35, ac + 6.35, 25.1, 25.35, -1.7, 0.08, 'stone_trim', ch=0.02, back=True)
    cbox(sh, fr, ac - 3.4, ac + 3.4, 25.35, 27.2, -1.5, 0.0, 'stone', ch=0.02, back=True)
    cbox(sh, fr, ac - 3.55, ac + 3.55, 27.2, 27.45, -1.6, 0.08, 'stone_trim', ch=0.02, back=True)
    # герб: круг-венок + щит с тризубом
    roundel(sh, fr, ac, 25.6, 1.25)
    shield = [(ac - 0.62, 26.35), (ac + 0.62, 26.35), (ac + 0.62, 25.45), (ac + 0.35, 25.05), (ac, 24.9), (ac - 0.35, 25.05), (ac - 0.62, 25.45)]
    fquad(sh, fr, [(x, z, 0.2) for x, z in shield], (0, 0, 1), 'stone_trim', uv='box')
    for k in range(len(shield)):
        (x0, z0), (x1, z1) = shield[k], shield[(k+1) % len(shield)]
        fquad(sh, fr, [(x0, z0, 0.13), (x1, z1, 0.13), (x1, z1, 0.2), (x0, z0, 0.2)], (z1 - z0, -(x1 - x0), 0), 'stone_trim', uv='box')
    for (x0, x1, z0, z1) in ((ac - 0.06, ac + 0.06, 25.2, 26.15), (ac - 0.42, ac - 0.32, 25.35, 26.05), (ac + 0.32, ac + 0.42, 25.35, 26.05), (ac - 0.42, ac + 0.42, 25.3, 25.42)):
        cbox(sh, fr, x0, x1, z0, z1, 0.2, 0.26, 'stone_trim', ch=0.01)
    # постамент и флагшток
    cbox(sh, fr, ac - 0.5, ac + 0.5, 27.45, 28.1, -1.0, 0.0, 'stone_trim', ch=0.02, back=True)
    column(de, ac, 0.5, 28.1, 36.0, 0.05, mat='metal_dark', seg=8, base_sq=False)
    # флаг (волна)
    fw, fh, nx = 2.4, 1.6, 10
    for i in range(nx):
        u0 = i / nx; u1 = (i + 1) / nx
        y0 = 0.5 + 0.12 * math.sin(u0 * 6.0); y1 = 0.5 + 0.12 * math.sin(u1 * 6.0)
        p = [Vector((ac + 0.06 + u0*fw, y0, 34.3)), Vector((ac + 0.06 + u1*fw, y1, 34.3)), Vector((ac + 0.06 + u1*fw, y1, 34.3 + fh)), Vector((ac + 0.06 + u0*fw, y0, 34.3 + fh))]
        de.face(p, 'flag', uv='explicit', uvs=[(u0, 0), (u1, 0), (u1, 1), (u0, 1)], nrm=(0, -1, 0))

    # ---- ротонда (зал) ----
    rc = (50.1, 55.2); RR = 14.0; NF = 16
    a_start = math.radians(-13); a_end = math.radians(193)   # только наружная часть (y > 54)
    angs = [a_start + (a_end - a_start) * k / NF for k in range(NF + 1)]
    pts = [(rc[0] + RR*math.cos(a), rc[1] + RR*math.sin(a)) for a in angs]
    # обход против часовой со стороны наружу: точки идут по возрастанию угла → нормаль наружу при t×up
    uacc = 0.0
    for k in range(NF):
        p0, p1 = pts[k], pts[k+1]; t = (p1[0]-p0[0], p1[1]-p0[1]); L = math.hypot(*t)
        fr = Fr(p0, t, uoff=uacc); uacc += L
        hl = [dict(a0=L/2-0.62, a1=L/2+0.62, h0=1.4, h1=4.6, _win=(L/2-0.62, L/2+0.62, 1.4, 4.6, rand_style(dict(sill=True, frame='pvc'), 0.0))),
              dict(a0=L/2-0.7, a1=L/2+0.7, h0=6.6, h1=12.6, kind='arch', _win=(L/2-0.7, L/2+0.7, 6.6, 12.6, dict(kind='arch', frame='pvc', sill=True)))]
        for H in hl: H['depth'] = REV; H['kind'] = H['_win'][4].get('kind')
        wall(sh, fr, 0, L, 0.0, 14.4, hl, 'plaster_white')
        build_windows(sh, de, fr, hl)
        cbox(sh, fr, -0.25, 0.25, 0.8, 14.0, 0.0, 0.14, 'plaster_white', ch=0.012)   # пилястра на стыке граней
        cbox(sh, fr, -0.34, 0.34, 13.6, 14.4, 0.0, 0.22, 'plaster_white', ch=0.015)
    rot_ring = pts
    sweep(sh, rot_ring, [(0.0, -1.6), (0.1, -1.6), (0.1, 0.8), (0.0, 0.85)], 'granite', closed=False)
    sweep(sh, rot_ring, [(0.0, 14.4), (0.1, 14.45), (0.25, 14.6), (0.55, 14.75), (0.62, 14.95), (0.62, 15.15), (-0.2, 15.2),
                         (-0.2, 15.9), (-0.5, 15.95)], 'plaster_white', closed=False)
    # купол
    for k in range(NF):
        a0_, a1_ = angs[k], angs[k+1]
        for j in range(8):
            t0 = math.pi/2 * j / 8; t1 = math.pi/2 * (j+1) / 8
            r0 = (RR - 0.5) * math.cos(t0); r1 = (RR - 0.5) * math.cos(t1)
            z0 = 15.8 + 3.6 * math.sin(t0); z1 = 15.8 + 3.6 * math.sin(t1)
            p = [Vector((rc[0] + r0*math.cos(a0_), rc[1] + r0*math.sin(a0_), z0)), Vector((rc[0] + r0*math.cos(a1_), rc[1] + r0*math.sin(a1_), z0)),
                 Vector((rc[0] + r1*math.cos(a1_), rc[1] + r1*math.sin(a1_), z1)), Vector((rc[0] + r1*math.cos(a0_), rc[1] + r1*math.sin(a0_), z1))]
            nrm = Vector((math.cos((a0_+a1_)/2), math.sin((a0_+a1_)/2), 0.6))
            if j == 7: p = p[:3]
            sh.face(p, 'roof_metal', uv='box', nrm=nrm)
    # купол замыкаем до главного корпуса (закрываем срез): плоская крышка
    cap = [Vector((rc[0] + (RR-0.5)*math.cos(a), rc[1] + (RR-0.5)*math.sin(a), 15.8)) for a in angs]
    return sh, de, roof_fill

# ---------- запись в Blender ----------
def to_object(mb, coll, mat_cache):
    me = bpy.data.meshes.new(mb.name)
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in mb.V]
    uvl = bm.loops.layers.uv.new('UVMap')
    mats = []
    global FIDX
    FIDX = []
    for fi_, (idx, mat, uvmode, uvs) in enumerate(mb.F):
        if len(set(idx)) < 3: continue
        try:
            f = bm.faces.new([vs[i] for i in idx])
        except ValueError:
            continue
        f.normal_update()               # нормаль новой грани — иначе верх карнизов и подоконников брал UV «как у стены»
        FIDX.append(fi_)
        if mat not in mats: mats.append(mat)
        f.material_index = mats.index(mat)
        n = f.normal
        for li, loop in enumerate(f.loops):
            p = loop.vert.co
            if uvmode == 'explicit' and uvs:
                loop[uvl].uv = uvs[li % len(uvs)]
            elif isinstance(uvmode, tuple) and uvmode[0] == 'fr':
                fr = uvmode[1]
                loop[uvl].uv = ((p - fr.p0).dot(fr.t) + fr.uoff, p.z)
            elif isinstance(uvmode, tuple) and uvmode[0] == 'cyl':
                cx, cy, r = uvmode[1]
                c0 = f.calc_center_median()
                a0 = math.atan2(c0.y - cy, c0.x - cx)
                a = math.atan2(p.y - cy, p.x - cx)
                while a - a0 > math.pi: a -= 2*math.pi
                while a - a0 < -math.pi: a += 2*math.pi
                loop[uvl].uv = (a * r, p.z)
            else:
                if abs(n.z) > 0.7: loop[uvl].uv = (p.x, p.y)
                elif abs(n.x) > abs(n.y): loop[uvl].uv = (p.y * (1 if n.x > 0 else -1), p.z)
                else: loop[uvl].uv = (p.x * (-1 if n.y > 0 else 1), p.z)
    if mb.G:
        cl = bm.loops.layers.color.new('Col')
        fi = 0
        # грани создавались по порядку mb.F, пропущенные — без цвета
    bm.faces.ensure_lookup_table()
    if mb.G:
        for f in bm.faces:
            for l in f.loops: l[cl] = (1.0, 0.0, 0.0, 1.0)
        for f, gi in zip(bm.faces, FIDX):
            g = mb.G.get(gi)
            if g:
                for k, l in enumerate(f.loops): l[cl] = (1.0, g[k % len(g)], 0.0, 1.0)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
    bm.to_mesh(me); bm.free()
    for m in mats:
        if m not in mat_cache:
            mm = bpy.data.materials.get(m) or bpy.data.materials.new(m)
            mat_cache[m] = mm
        me.materials.append(mat_cache[m])
    ob = bpy.data.objects.new(mb.name, me); coll.objects.link(ob)
    return ob

def roof_fill_obj(fill, coll, mat_cache):
    outer, holes, z = fill
    bm = bmesh.new(); edges = []
    for loop in [outer] + holes:
        vs = [bm.verts.new((p.x, p.y, z)) for p in loop]
        for k in range(len(vs)): edges.append(bm.edges.new((vs[k], vs[(k+1) % len(vs)])))
    bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=edges)
    for f in bm.faces:
        if f.normal.z < 0: f.normal_flip()
    uvl = bm.loops.layers.uv.new('UVMap')
    for f in bm.faces:
        for l in f.loops: l[uvl].uv = (l.vert.co.x, l.vert.co.y)
    me = bpy.data.meshes.new('oblrada_roof_top'); bm.to_mesh(me); bm.free()
    m = mat_cache.get('roof_metal') or bpy.data.materials.get('roof_metal') or bpy.data.materials.new('roof_metal')
    me.materials.append(m)
    ob = bpy.data.objects.new('oblrada_roof_top', me); coll.objects.link(ob)
    return ob

def run():
    # чистая коллекция
    coll = bpy.data.collections.get('OblRada') or bpy.data.collections.new('OblRada')
    if coll.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(coll)
    for o in list(coll.objects): bpy.data.objects.remove(o, do_unlink=True)
    sh, de, fill = build()
    cache = {}
    o1 = to_object(sh, coll, cache); o2 = to_object(de, coll, cache); o3 = roof_fill_obj(fill, coll, cache)
    for o in (o1, o2, o3):
        o.data.set_sharp_from_angle(angle=math.radians(35))
    return o1, o2, o3

objs = run()
print('ok', [(o.name, len(o.data.polygons), len(o.data.vertices)) for o in objs])
