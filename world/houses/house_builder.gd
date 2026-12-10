class_name HouseBuilder
extends RefCounted
## Конструктор домов (10.12). Дома вокруг Соборной площади (круг RADIUS) строятся не коробкой, а как настоящие:
## стены с проёмами и откосами, рамы (пластик, старое дерево, алюминий), отливы, стекло с комнатой за ним,
## балконы (у каждой квартиры свои: открытые, глухие, застеклённые пластиком или деревом, обшитые профлистом),
## подъезды с козырьком, ступенями и окнами лестницы между этажами, витрины с вывесками на улицах, цоколь,
## карниз или парапет, плоская кровля с машинными, вентшахтами и антеннами или скатная (шифер, профлист),
## водостоки, кондиционеры, решётки на первых этажах, гаражи с воротами.
## Материалы — фотосканы Poly Haven (CC0): атласы textures/houses (tools/houses/prep_textures.py, prep_rooms.py,
## prep_signs.py). Работает в фоновом потоке сборки квадрата: только свои данные, константы и чтение CityData.
##
## Выход (result): четыре сетки — shell (стены, крыши, балконные плиты; видны всегда, отбрасывают тень),
## near (рамы, отливы, двери, решётки — вблизи), mid (кондиционеры, трубы, перила, антенны — средне),
## glass (стёкла, свой шейдер) — и cfaces (простые стенки и крыши для столкновений).

const CENTER := Vector2(752.0, -1095.0)     # Соборна площа (как у RealTrees)
const RADIUS := 430.0
const WALL_DOWN := 3.0

static func in_region(x: float, z: float) -> bool:
	return Vector2(x, z).distance_to(CENTER) < RADIUS

# ---------- слои текстур (world/houses/house_textures.json) ----------
const L_BRICK_RED := 0
const L_BRICK_ORANGE := 1
const L_BRICK_SIL := 2
const L_BRICK_YEL := 3
const L_PANEL := 4
const L_STUCCO := 5
const L_PAINTED := 6
const L_PL_YELLOW := 7
const L_PL_OLD := 8
const L_TILES := 9
const L_CONC := 10
const L_CONC_DIRTY := 11
const L_CONC_FORM := 12
const L_BITUMEN := 16
const L_SLATE := 17
const L_SLATE_OLD := 18
const L_PROFILE := 19
const L_CORRUG := 20
const L_SHUTTER := 21
const L_RUSTY := 22
const L_METAL := 23
const L_WOOD := 24
const L_LAMP := 26
const L_SIGN := 27
const L_DOOR := 28
const L_ALU := 29
const L_PAINT := 30
const L_PVC := 31
## размер скана слоя, м (сколько метров стены покрывает одна картинка)
const SIZE: Array[float] = [1.4, 3.0, 2.0, 2.0, 2.7, 2.0, 2.0, 2.0, 1.0, 2.0, 1.2, 3.0, 4.0, 2.0, 2.0, 2.0,
	20.0, 1.8, 2.0, 2.0, 1.1, 2.0, 2.2, 1.0, 0.8, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]   # 26 — плафон фонаря (светится ночью)

# ---------- палитры (sRGB, в вершины идут линейными) ----------
const PLASTER_PAL: Array[Color] = [
	Color(0.90, 0.84, 0.68), Color(0.93, 0.86, 0.60), Color(0.86, 0.72, 0.48), Color(0.92, 0.77, 0.63),
	Color(0.89, 0.78, 0.74), Color(0.79, 0.84, 0.73), Color(0.76, 0.82, 0.86), Color(0.91, 0.90, 0.87),
	Color(0.81, 0.78, 0.71), Color(0.78, 0.52, 0.40), Color(0.88, 0.82, 0.74), Color(0.84, 0.66, 0.50),
]
const PRIVATE_PAL: Array[Color] = [
	Color(0.92, 0.88, 0.78), Color(0.93, 0.92, 0.88), Color(0.93, 0.86, 0.62), Color(0.76, 0.84, 0.90),
	Color(0.80, 0.86, 0.74), Color(0.92, 0.79, 0.66), Color(0.92, 0.81, 0.80), Color(0.86, 0.84, 0.80),
]
const PANEL_PAL: Array[Color] = [Color(0.80, 0.80, 0.78), Color(0.84, 0.81, 0.74), Color(0.87, 0.86, 0.83), Color(0.76, 0.77, 0.78), Color(0.82, 0.79, 0.76)]
const MODERN_PAL: Array[Color] = [Color(0.93, 0.92, 0.89), Color(0.86, 0.80, 0.70), Color(0.70, 0.72, 0.74), Color(0.80, 0.55, 0.42), Color(0.56, 0.62, 0.70), Color(0.90, 0.84, 0.70)]
const TILE_PAL: Array[Color] = [Color(0.82, 0.78, 0.72), Color(0.70, 0.70, 0.70), Color(0.88, 0.87, 0.84), Color(0.72, 0.52, 0.42), Color(0.55, 0.53, 0.52)]
const METAL_PAL: Array[Color] = [Color(0.80, 0.81, 0.82), Color(0.55, 0.62, 0.70), Color(0.62, 0.66, 0.60), Color(0.80, 0.78, 0.70), Color(0.45, 0.30, 0.24)]
const ROOF_PROFILE_PAL: Array[Color] = [Color(0.36, 0.22, 0.17), Color(0.46, 0.17, 0.14), Color(0.22, 0.36, 0.27), Color(0.24, 0.32, 0.46), Color(0.47, 0.48, 0.49), Color(0.30, 0.18, 0.14)]
const PLINTH_PAL: Array[Color] = [Color(0.42, 0.38, 0.34), Color(0.36, 0.37, 0.38), Color(0.50, 0.44, 0.38), Color(0.30, 0.30, 0.31), Color(0.55, 0.50, 0.44)]
const DOOR_PAL: Array[Color] = [Color(0.18, 0.30, 0.22), Color(0.30, 0.20, 0.15), Color(0.32, 0.33, 0.35), Color(0.20, 0.26, 0.38), Color(0.45, 0.20, 0.15), Color(0.13, 0.13, 0.14), Color(0.40, 0.36, 0.30)]
const GATE_PAL: Array[Color] = [Color(0.25, 0.38, 0.28), Color(0.40, 0.28, 0.20), Color(0.46, 0.47, 0.48), Color(0.28, 0.35, 0.48), Color(0.55, 0.52, 0.40), Color(0.52, 0.20, 0.16)]
const RAIL_PAL: Array[Color] = [Color(0.16, 0.17, 0.17), Color(0.22, 0.30, 0.24), Color(0.32, 0.24, 0.18), Color(0.80, 0.80, 0.78), Color(0.25, 0.30, 0.40)]
## фон вывесок (как в textures/houses/signs_atlas.json) — поля по бокам вывески того же цвета
const SIGN_BG: Array[Color] = [
	Color8(168, 30, 32), Color8(12, 140, 76), Color8(62, 40, 30), Color8(196, 40, 110), Color8(244, 244, 240),
	Color8(240, 196, 40), Color8(24, 24, 26), Color8(24, 84, 170), Color8(128, 36, 30), Color8(246, 170, 20),
	Color8(0, 120, 128), Color8(86, 130, 30), Color8(236, 110, 20), Color8(220, 220, 216), Color8(22, 30, 64),
	Color8(48, 50, 54), Color8(120, 26, 40), Color8(90, 64, 44), Color8(30, 30, 30), Color8(236, 220, 228),
]
const SIGN_N := 20
## комнаты атласа (tools/houses/prep_rooms.py): 0–9 жилые, 10–13 конторы и пустые, 14–15 магазины
const ROOMS_HOME := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
const ROOMS_EMPTY := [10, 11, 13]
const ROOMS_OFFICE := [10, 11, 12, 13, 6, 0]
const ROOMS_SHOP := [14, 15, 14, 15, 12]

# виды проёмов
const T_WIN := 0
const T_BALC := 1
const T_DOOR := 2
const T_SHOPWIN := 3
const T_SHOPDOOR := 4
const T_GATE := 5
const T_STAIR := 6
const T_PDOOR := 7
const T_MAINDOOR := 8
const T_SHUTTER := 9
# виды рам (как в house_glass.gdshader)
const F_TWO := 0
const F_THREE := 1
const F_FAN := 2
const F_ONE := 3
const F_SHOP := 4
const F_BALC_L := 5
const F_BALC_R := 6
const F_GLASSDOOR := 7
const F_LOGGIA := 8

## Буфер одной сетки (методы пишут в свои массивы: упакованные массивы при доступе снаружи копируются).
class Buf:
	var vv := PackedVector3Array()
	var nn := PackedVector3Array()
	var tt := PackedFloat32Array()
	var uu := PackedVector2Array()
	var u2 := PackedVector2Array()
	var cc := PackedColorArray()
	var cu := PackedFloat32Array()
	var ii := PackedInt32Array()

	func vx(p: Vector3, n: Vector3, tg: Vector3, u: Vector2, w: Vector2, c: Color) -> void:
		vv.push_back(p)
		nn.push_back(n)
		tt.push_back(tg.x); tt.push_back(tg.y); tt.push_back(tg.z); tt.push_back(1.0)
		uu.push_back(u)
		u2.push_back(w)
		cc.push_back(c)

	func custom(c: Color, k: int) -> void:
		for _i in k:
			cu.push_back(c.r); cu.push_back(c.g); cu.push_back(c.b); cu.push_back(c.a)

	func quad_idx(k: int, flip: bool) -> void:
		if flip:
			ii.push_back(k); ii.push_back(k + 2); ii.push_back(k + 1)
			ii.push_back(k); ii.push_back(k + 3); ii.push_back(k + 2)
		else:
			ii.push_back(k); ii.push_back(k + 1); ii.push_back(k + 2)
			ii.push_back(k); ii.push_back(k + 2); ii.push_back(k + 3)

	func tri_idx(k: int, flip: bool) -> void:
		if flip:
			ii.push_back(k); ii.push_back(k + 2); ii.push_back(k + 1)
		else:
			ii.push_back(k); ii.push_back(k + 1); ii.push_back(k + 2)

	func tris() -> int:
		return ii.size() / 3

	func mesh(with_custom: bool) -> ArrayMesh:
		if ii.is_empty():
			return null
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = vv
		a[Mesh.ARRAY_NORMAL] = nn
		a[Mesh.ARRAY_TANGENT] = tt
		a[Mesh.ARRAY_TEX_UV] = uu
		a[Mesh.ARRAY_TEX_UV2] = u2
		a[Mesh.ARRAY_COLOR] = cc
		var fl := 0
		if with_custom:
			a[Mesh.ARRAY_CUSTOM0] = cu
			fl = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		a[Mesh.ARRAY_INDEX] = ii
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, fl)
		return m

var shell := Buf.new()
var near := Buf.new()
var mid := Buf.new()
var glass := Buf.new()
var cfaces := PackedVector3Array()
## фонари над входами (местные): квадрат добавит свет ночью — пятно на крыльце и настоящий источник рядом с игроком
var lamps := PackedVector3Array()
## улицы квадрата (местные координаты): Vector4(x0, z0, x1, z1); main — главные и районные (витрины)
var streets_main: Array[Vector4] = []
var streets_all: Array[Vector4] = []
## входы из данных города (местные): [Vector2 точка у стены, поворот, вид 21 подъезд / 22 дверь дома / 23 магазин, учреждение / 24 гараж]
var ent_props: Array = []
var _props_of := {}        # номер дома (по порядку add) → его входы; заполняет assign_props
var _add_i := -1

## Раздать точки входов домам заранее: каждая — ближайшему дому (стена ближе 2 м); гаражные ворота — низким
## постройкам рядом (гараж, сарай), а не высокому дому, к которому они прислонены.
func assign_props(houses: Array) -> void:
	_props_of.clear()
	for ep: Array in ent_props:
		var q: Vector2 = ep[0]
		var t := int(ep[2])
		var best := -1
		var bd := 2.0
		var best_low := -1
		var bdl := 2.6
		for hi_ in houses.size():
			var poly: PackedVector2Array = houses[hi_][0]
			var n := poly.size()
			var d := INF
			for k in n:
				d = minf(d, Geometry2D.get_closest_point_to_segment(q, poly[k], poly[(k + 1) % n]).distance_to(q))
			if d < bd:
				bd = d
				best = hi_
			if t == 24 and float(houses[hi_][2]) < 5.5 and d < bdl:
				bdl = d
				best_low = hi_
		if t == 24 and best_low >= 0:
			best = best_low
		if best >= 0:
			if not _props_of.has(best):
				_props_of[best] = []
			_props_of[best].append(ep)
var count := 0
## проверка: дом с центром ближе 12 м к этой точке (мир) печатает свой разбор (tools/houses/bench.gd --probe=x,z)
static var debug_at := Vector2(INF, INF)

var _org := Vector3.ZERO
var _b: Buf
var _L := 0.0
var _sz := 1.0
var _gy := 0.0
var _uo := 0.0
var _rng := RandomNumberGenerator.new()
# стороны текущего дома: начало (левый край для смотрящего снаружи), вправо, наружу, длина, сдвиг u
var _eO := PackedVector3Array()
var _eR := PackedVector3Array()
var _eN := PackedVector3Array()
var _eL := PackedFloat32Array()
var _eU := PackedFloat32Array()

func _init(org: Vector3 = Vector3.ZERO) -> void:
	_org = org
	_b = shell
	# 10.12: средние детали (кондиционеры, трубы, перила, антенны) — в той же сетке, что стены: на один объект меньше
	# у каждого куска домов (меньше вызовов отрисовки), а видны они столько же, сколько сам подробный дом
	mid = shell

# ======================================================================
#   примитивы
# ======================================================================
func _mat(layer: int) -> void:
	_L = float(layer)
	_sz = SIZE[layer]

func _uv(p: Vector3, tg: Vector3, bn: Vector3) -> Vector2:
	return Vector2((p.dot(tg) + _uo) / _sz, -p.dot(bn) / _sz)

## Четырёхугольник (вершины по кругу в любую сторону), лицом к n; tg — направление u (поперёк n).
func _q(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, tg: Vector3, c0: Color, c1: Color, c2: Color, c3: Color) -> void:
	var b := _b
	var k := b.vv.size()
	var bn := n.cross(tg)
	var w := Vector2(_L, 0.0)
	w.y = p0.y - _gy; b.vx(p0, n, tg, _uv(p0, tg, bn), w, c0)
	w.y = p1.y - _gy; b.vx(p1, n, tg, _uv(p1, tg, bn), w, c1)
	w.y = p2.y - _gy; b.vx(p2, n, tg, _uv(p2, tg, bn), w, c2)
	w.y = p3.y - _gy; b.vx(p3, n, tg, _uv(p3, tg, bn), w, c3)
	var g := (p1 - p0).cross(p2 - p0)
	if g.length_squared() < 1e-12:
		g = (p2 - p0).cross(p3 - p0)
	b.quad_idx(k, g.dot(n) > 0.0)

func _q1(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, tg: Vector3, c: Color) -> void:
	_q(p0, p1, p2, p3, n, tg, c, c, c, c)

func _tri(a: Vector3, b2: Vector3, c2: Vector3, n: Vector3, tg: Vector3, col: Color) -> void:
	var b := _b
	var k := b.vv.size()
	var bn := n.cross(tg)
	var w := Vector2(_L, 0.0)
	w.y = a.y - _gy; b.vx(a, n, tg, _uv(a, tg, bn), w, col)
	w.y = b2.y - _gy; b.vx(b2, n, tg, _uv(b2, tg, bn), w, col)
	w.y = c2.y - _gy; b.vx(c2, n, tg, _uv(c2, tg, bn), w, col)
	b.tri_idx(k, (b2 - a).cross(c2 - a).dot(n) > 0.0)

static func _tan(n: Vector3) -> Vector3:
	if absf(n.y) < 0.9:
		return Vector3.UP.cross(n).normalized()
	return Vector3.RIGHT

## Коробка: центр, полуоси; skip — грани, которых не надо (1 +ax, 2 −ax, 4 +ay, 8 −ay, 16 +az, 32 −az).
func _box(c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, col: Color, skip: int = 0) -> void:
	var axes: Array[Vector3] = [ax, ay, az]
	for f in 6:
		if skip & (1 << f):
			continue
		var a := axes[f >> 1]
		var s := 1.0 if (f & 1) == 0 else -1.0
		var e1 := axes[((f >> 1) + 1) % 3]
		var e2 := axes[((f >> 1) + 2) % 3]
		var n := (a * s).normalized()
		var fc := c + a * s
		_q1(fc - e1 - e2, fc + e1 - e2, fc + e1 + e2, fc - e1 + e2, n, _tan(n), col)

## Труба из a в b.
func _tube(a: Vector3, b: Vector3, r: float, sides: int, col: Color) -> void:
	var d := b - a
	if d.length_squared() < 1e-6:
		return
	d = d.normalized()
	var e1 := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var e2 := d.cross(e1)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var o0 := (e1 * cos(a0) + e2 * sin(a0)) * r
		var o1 := (e1 * cos(a1) + e2 * sin(a1)) * r
		_q1(a + o0, a + o1, b + o1, b + o0, (o0 + o1).normalized(), d, col)

func _coll_q(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3) -> void:
	var g := (p1 - p0).cross(p2 - p0)
	if g.dot(n) > 0.0:
		cfaces.push_back(p0); cfaces.push_back(p2); cfaces.push_back(p1)
		cfaces.push_back(p0); cfaces.push_back(p3); cfaces.push_back(p2)
	else:
		cfaces.push_back(p0); cfaces.push_back(p1); cfaces.push_back(p2)
		cfaces.push_back(p0); cfaces.push_back(p2); cfaces.push_back(p3)

func _coll_box(c: Vector3, ax: Vector3, ay: Vector3, az: Vector3) -> void:
	var axes: Array[Vector3] = [ax, ay, az]
	for f in 6:
		var a := axes[f >> 1]
		var s := 1.0 if (f & 1) == 0 else -1.0
		var e1 := axes[((f >> 1) + 1) % 3]
		var e2 := axes[((f >> 1) + 2) % 3]
		var fc := c + a * s
		_coll_q(fc - e1 - e2, fc + e1 - e2, fc + e1 + e2, fc - e1 + e2, a * s)

## Точка на стороне k: x — вправо от левого края, y — высота (как у квадрата), z — наружу.
func _fp(k: int, x: float, y: float, z: float) -> Vector3:
	return _eO[k] + _eR[k] * x + Vector3(0.0, y, 0.0) + _eN[k] * z

## Прямоугольник на стороне k в плоскости z (лицом наружу).
func _fq(k: int, x0: float, x1: float, y0: float, y1: float, z: float, col: Color) -> void:
	_q1(_fp(k, x0, y0, z), _fp(k, x1, y0, z), _fp(k, x1, y1, z), _fp(k, x0, y1, z), _eN[k], _eR[k], col)

## Брусок вдоль стороны k: x0..x1, y0..y1, z0..z1 (наружу); skip — как у _box в осях (R, UP, N).
func _fbox(k: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, skip: int = 0) -> void:
	var c := _fp(k, (x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	_box(c, _eR[k] * ((x1 - x0) * 0.5), Vector3(0.0, (y1 - y0) * 0.5, 0.0), _eN[k] * ((z1 - z0) * 0.5), col, skip)

static func _lin(c: Color) -> Color:
	return c.srgb_to_linear()

static func _grey(m: float) -> Color:
	return Color(m, m, m, 0.0)

func _pick(a: Array) -> Variant:
	return a[_rng.randi() % a.size()]

# ======================================================================
#   контур
# ======================================================================
static func _area_signed(P: PackedVector2Array) -> float:
	var s := 0.0
	var n := P.size()
	for i in n:
		var a := P[i]
		var b := P[(i + 1) % n]
		s += a.x * b.y - b.x * a.y
	return s * 0.5

## Убрать повторы и почти прямые изломы (в данных длинная стена часто нарезана), обход — против часовой (x, z).
static func _prep(poly: PackedVector2Array) -> PackedVector2Array:
	var P := PackedVector2Array()
	for q in poly:
		if P.is_empty() or P[P.size() - 1].distance_to(q) > 0.08:
			P.push_back(q)
	while P.size() > 3 and P[0].distance_to(P[P.size() - 1]) < 0.08:
		P.remove_at(P.size() - 1)
	var guard := 0
	var changed := true
	while changed and P.size() > 3 and guard < 6:
		changed = false
		guard += 1
		var i := 0
		while i < P.size() and P.size() > 3:
			var n := P.size()
			var a := P[(i - 1 + n) % n]
			var b := P[i]
			var c := P[(i + 1) % n]
			var d1 := b - a
			var d2 := c - b
			if d1.length() < 0.05 or d2.length() < 0.05:
				P.remove_at(i)
				changed = true
				continue
			var ac := c - a
			var dev := absf(ac.normalized().cross(b - a)) if ac.length() > 0.01 else 0.0
			if absf(d1.angle_to(d2)) < deg_to_rad(9.0) and dev < 0.35:
				P.remove_at(i)
				changed = true
				continue
			i += 1
	if P.size() >= 3 and _area_signed(P) < 0.0:
		P.reverse()
	return P

## Смещение контура на d (наружу > 0) с подрезкой острых углов.
static func _offset(P: PackedVector2Array, d: float) -> PackedVector2Array:
	var n := P.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var a := P[(i - 1 + n) % n]
		var b := P[i]
		var c := P[(i + 1) % n]
		var u0 := (b - a).normalized()
		var u1 := (c - b).normalized()
		var n0 := Vector2(u0.y, -u0.x)
		var n1 := Vector2(u1.y, -u1.x)
		var m := n0 + n1
		if m.length_squared() < 1e-6:
			m = n0
		m = m.normalized()
		var k := maxf(m.dot(n0), 0.4)
		out[i] = b + m * (d / k)
	return out

func _triangulate(P: PackedVector2Array) -> PackedInt32Array:
	var t := Geometry2D.triangulate_polygon(P)
	if t.is_empty():
		for i in range(1, P.size() - 1):
			t.push_back(0); t.push_back(i); t.push_back(i + 1)
	return t

# ======================================================================
#   стиль дома
# ======================================================================
func _style(kind: int, H: float, flags: int, lv: int, sr: int, sg: int, sb: int, seed_i: int, n: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_i * 7919 + 101
	var mt := (flags >> 4) & 3
	var has_pc := sr + sg + sb > 0
	var pc := Color(sr / 255.0, sg / 255.0, sb / 255.0)
	var fg := lv if lv > 0 else maxi(1, int(round((H - 1.0) / 3.0)))
	var arch := "small"
	if kind == 1:
		arch = "private" if H < 9.5 else "small"
	elif kind == 4:
		arch = "garage" if H < 5.0 else "small"
	elif kind == 5:
		arch = "public"
	elif kind == 6:
		arch = "shop" if H <= 7.0 else "office"
	elif kind == 7:
		arch = "church"
	else:
		if H < 4.2:
			arch = "garage"
		elif H < 7.5 and kind != 2:
			arch = "small"
		elif fg <= 3:
			arch = "old"
		elif fg <= 5:
			arch = "khrush"
		elif fg <= 10:
			arch = "block9"
		else:
			arch = "tower"
	var s := {"arch": arch}
	var x := r.randf()
	var fam := ""
	if mt == 1:
		fam = "brick"
	elif mt == 2:
		fam = "panel"
	elif mt == 3:
		fam = "plaster"
	else:
		match arch:
			"khrush": fam = "brick" if x < 0.68 else "panel"
			"block9": fam = "panel" if x < 0.55 else "brick"
			"tower":
				if fg >= 16:      # новые высотки (2000-е и позже): штукатурка/вентфасад, реже кирпич
					fam = "modern" if x < 0.7 else "brick"
				else:
					fam = "panel" if x < 0.4 else ("brick" if x < 0.75 else "modern")
			"old": fam = "plaster" if x < 0.7 else "brick"
			"public": fam = "plaster" if x < 0.6 else ("brick" if x < 0.85 else "tiles")
			"office": fam = "plaster" if x < 0.45 else ("tiles" if x < 0.75 else "brick")
			"shop": fam = "plaster" if x < 0.4 else ("tiles" if x < 0.72 else "metal")
			"private": fam = "plaster" if x < 0.6 else "brick"
			"garage": fam = "brick" if x < 0.6 else ("concrete" if x < 0.85 else "metal")
			"church": fam = "plaster"
			_: fam = "plaster" if x < 0.55 else "brick"
	s.fam = fam
	# стены
	var wl := L_STUCCO
	var wc := _grey(1.0)
	match fam:
		"brick":
			var b := L_BRICK_SIL
			var y := r.randf()
			if has_pc:
				if pc.r > 0.7 and pc.g > 0.6 and pc.b < pc.g - 0.1:
					b = L_BRICK_YEL
				elif pc.r - pc.b > 0.18 and pc.r > pc.g + 0.12:
					b = L_BRICK_RED if y < 0.6 else L_BRICK_ORANGE
				elif pc.r > 0.55 and pc.g > 0.45 and pc.b < pc.g - 0.1:
					b = L_BRICK_YEL
				else:
					b = L_BRICK_SIL
			elif arch in ["private", "garage", "old", "public", "small", "office"]:
				b = L_BRICK_RED if y < 0.5 else (L_BRICK_ORANGE if y < 0.72 else (L_BRICK_SIL if y < 0.92 else L_BRICK_YEL))
			else:
				b = L_BRICK_SIL if y < 0.55 else (L_BRICK_RED if y < 0.76 else (L_BRICK_ORANGE if y < 0.9 else L_BRICK_YEL))
			wl = b
			wc = _grey(r.randf_range(0.9, 1.04))
		"panel":
			wl = L_PANEL
			wc = _lin(pc if has_pc else PANEL_PAL[r.randi() % PANEL_PAL.size()])
		"plaster":
			var pal := PRIVATE_PAL if arch == "private" else PLASTER_PAL
			if arch == "old" or arch == "church":
				wl = L_PAINTED if r.randf() < 0.6 else L_PL_OLD
			elif arch == "private":
				wl = L_STUCCO if r.randf() < 0.55 else L_PAINTED
			else:
				wl = [L_STUCCO, L_PAINTED, L_PAINTED, L_PL_OLD][r.randi() % 4]
			wc = _lin(pc if has_pc else pal[r.randi() % pal.size()])
			if not has_pc and arch != "private" and r.randf() < 0.1:
				wl = L_PL_YELLOW
				wc = _grey(r.randf_range(0.9, 1.0))
		"modern":
			wl = L_STUCCO if r.randf() < 0.6 else L_TILES
			wc = _lin(pc if has_pc else MODERN_PAL[r.randi() % MODERN_PAL.size()])
		"tiles":
			wl = L_TILES
			wc = _lin(pc if has_pc else TILE_PAL[r.randi() % TILE_PAL.size()])
		"concrete":
			wl = L_CONC_DIRTY if r.randf() < 0.6 else L_CONC_FORM
			wc = _grey(r.randf_range(0.85, 1.0))
		"metal":
			wl = L_PROFILE
			wc = _lin(METAL_PAL[r.randi() % METAL_PAL.size()])
	s.wl = wl
	s.wc = wc
	# цоколь
	x = r.randf()
	var pl := L_CONC
	var plc := _grey(r.randf_range(0.78, 0.92))
	if fam == "metal" or arch == "garage":
		pl = L_CONC_DIRTY
	elif x < 0.42:
		pl = L_CONC
	elif x < 0.8:
		pl = L_PL_OLD
		plc = _lin(PLINTH_PAL[r.randi() % PLINTH_PAL.size()])
	else:
		pl = L_TILES
		plc = _lin(Color(0.42, 0.40, 0.39) if r.randf() < 0.6 else Color(0.55, 0.36, 0.30))
	s.pl = pl
	s.plc = plc
	s.plinth = {"khrush": 0.9, "block9": 1.0, "tower": 1.1, "old": 0.7, "public": 0.6, "office": 0.5, "shop": 0.3, "small": 0.5, "private": 0.45, "garage": 0.12, "church": 0.6}[arch]
	s.fh = {"khrush": 2.75, "block9": 2.8 if fam == "panel" else 2.9, "tower": 2.9, "old": 3.4, "public": 3.7, "office": 3.3, "shop": 3.8, "small": 3.0, "private": 2.9, "garage": 3.0, "church": 6.0}[arch]
	s.par = {"khrush": 0.45, "block9": 0.9, "tower": 1.0, "old": 0.35, "public": 0.5, "office": 0.7, "shop": 0.6, "small": 0.45, "private": 0.0, "garage": 0.25, "church": 0.3}[arch]
	# крыша
	var roof := "flat"
	if arch == "private" or ((flags & 4) != 0 and n <= 8):
		roof = "gable" if (n == 4 and r.randf() < 0.55) else "hip"
	elif arch == "khrush" and n == 4 and r.randf() < 0.35:
		roof = "low"
	elif arch == "old" and n == 4 and r.randf() < 0.35:
		roof = "hip"
	elif arch == "small" and n <= 6 and r.randf() < 0.3:
		roof = "hip"
	if n > 8 and roof != "flat":
		roof = "flat"
	s.roof = roof
	if roof != "flat":
		s.par = 0.0
	s.slope = deg_to_rad(12.0) if roof == "low" else deg_to_rad(r.randf_range(24.0, 34.0))
	x = r.randf()
	if roof == "low" or (roof != "flat" and x < 0.45):
		s.rl = L_SLATE if r.randf() < 0.6 else L_SLATE_OLD
		s.rc = _grey(r.randf_range(0.8, 1.0))
	elif roof != "flat":
		s.rl = L_PROFILE
		s.rc = _lin(ROOF_PROFILE_PAL[r.randi() % ROOF_PROFILE_PAL.size()])
	else:
		s.rl = L_BITUMEN
		s.rc = _grey(r.randf_range(0.75, 1.0))
	# окна
	s.win_h = {"khrush": 1.45, "block9": 1.45, "tower": 1.5, "old": 1.85, "public": 2.0, "office": 1.7, "shop": 1.6, "small": 1.5, "private": 1.3, "garage": 0.6, "church": 2.6}[arch]
	s.sill = {"public": 0.9, "office": 0.9, "private": 0.8, "church": 1.2}.get(arch, 0.85)
	var bay: float = {"khrush": 3.0, "block9": 3.2 if fam == "panel" else 3.0, "tower": 3.1, "old": 2.9, "public": 3.4, "office": 3.1, "shop": 3.2, "small": 2.9, "private": 2.8, "garage": 3.2, "church": 4.0}[arch]
	s.bay = bay * r.randf_range(0.95, 1.06)
	var pats := {
		"khrush": [[1.5, 1.2, 1.8], [1.8, 1.5], [1.5, 1.2]],
		"block9": [[1.8, 1.5], [1.5, 1.8, 1.2]],
		"tower": [[1.5, 1.8], [1.8, 1.5, 1.2]],
		"old": [[1.3], [1.4, 1.15]],
		"public": [[2.0], [1.8]],
		"office": [[1.8], [2.1], [1.5]],
		"shop": [[1.6]],
		"small": [[1.4, 1.2], [1.5]],
		"private": [[1.2, 0.9], [1.3]],
		"garage": [[0.6]],
		"church": [[1.4]],
	}
	var pl_list: Array = pats[arch]
	s.widths = pl_list[r.randi() % pl_list.size()]
	s.dr = {"brick": 0.2, "panel": 0.14, "plaster": 0.2, "modern": 0.18, "tiles": 0.16, "concrete": 0.16, "metal": 0.08}[fam]
	s.p_pvc = {"old": 0.6, "khrush": 0.74, "block9": 0.8, "tower": 0.86, "public": 0.92, "office": 1.0, "small": 0.75, "private": 0.7, "church": 0.5, "shop": 1.0, "garage": 0.5}[arch]
	s.wood_col = Color(0.84, 0.83, 0.78) if r.randf() < 0.62 else Color(0.36, 0.24, 0.16)
	# балконы
	var blocky: bool = arch in ["khrush", "block9", "tower"]
	s.balc = blocky and ((flags & 2) != 0 or r.randf() < 0.72)
	if arch == "old" and ((flags & 2) != 0 or r.randf() < 0.3):
		s.balc = true
	s.balc_d = r.randf_range(1.0, 1.2)
	s.balc_glazed = r.randf_range(0.5, 0.85)
	s.balc_open = 0.35 if fam == "brick" else 0.12
	var bp: Array = [[L_CONC, _grey(0.9)], [L_SLATE, _grey(0.95)], [L_PAINT, _lin(Color(0.85, 0.85, 0.82))], [L_PROFILE, _lin(METAL_PAL[r.randi() % 4])]]
	if fam == "panel":
		bp.push_back([L_PANEL, wc])
		bp.push_back([L_PANEL, wc])
	elif fam == "brick":
		bp.push_back([wl, wc])
	s.balc_par = bp
	s.rail = _lin(RAIL_PAL[r.randi() % RAIL_PAL.size()])
	# входы
	if blocky or (arch == "old" and kind in [0, 2]) or (arch == "small" and (flags & 8) != 0):
		s.entr = "block"
	elif arch in ["public", "office", "church"]:
		s.entr = "main"
	elif arch == "private" or arch == "small":
		s.entr = "private"
	else:
		s.entr = "none"
	s.sect = {"khrush": 17.0, "block9": 24.0, "tower": 30.0, "old": 16.0, "small": 14.0}.get(arch, 20.0)
	s.door_col = _lin(DOOR_PAL[r.randi() % DOOR_PAL.size()])
	s.shops = {"khrush": 0.55, "block9": 0.45, "tower": 0.35, "old": 0.6, "office": 1.0, "shop": 1.0, "small": 0.5, "public": 0.0}.get(arch, 0.0)
	s.cornice = r.randf() < {"old": 0.8, "public": 0.55, "small": 0.3, "church": 1.0, "office": 0.15}.get(arch, 0.0)
	s.belt = r.randf() < {"old": 0.55, "public": 0.35, "church": 0.6}.get(arch, 0.0)
	s.ac = {"khrush": 0.1, "block9": 0.09, "tower": 0.08, "old": 0.09, "office": 0.16, "public": 0.1, "small": 0.1, "private": 0.08, "shop": 0.2}.get(arch, 0.0) * r.randf_range(0.6, 1.3)
	s.bars = {"khrush": 0.3, "block9": 0.2, "old": 0.3, "small": 0.3, "private": 0.2, "tower": 0.15}.get(arch, 0.0)
	s.pipes = (fam != "panel" and arch in ["khrush", "old", "public", "small", "private", "office"]) or roof != "flat"
	s.pipe_l = L_ALU
	s.pipe_col = _lin(Color(0.62, 0.63, 0.64))
	if r.randf() < 0.3:
		s.pipe_l = L_PAINT
		s.pipe_col = _lin([Color(0.35, 0.24, 0.18), Color(0.85, 0.85, 0.82)][r.randi() % 2])
	s.dirt = r.randf_range(0.35, 0.9)
	s.blank = r.randf() < ({"panel": 0.75, "brick": 0.45}.get(fam, 0.15) as float)
	s.cap_col = _lin(Color(0.60, 0.61, 0.62)) if r.randf() < 0.75 else _lin(Color(0.40, 0.28, 0.22))
	s.door_left = r.randf() < 0.5
	return s

# ======================================================================
#   дом
# ======================================================================
## Один дом (или часть дома) из данных города. Координаты — местные (от угла квадрата).
func add(poly: PackedVector2Array, base_y: float, height: float, kind: int, seed_i: int, sr: int = 0, sg: int = 0, sb: int = 0, flags: int = 0, ent: int = 0, lv: int = 0, bald: int = 0) -> void:
	_add_i += 1
	var P := _prep(poly)
	var n := P.size()
	if n < 3 or height < 1.0:
		return
	count += 1
	var cen := Vector2.ZERO
	for q in P:
		cen += q
	cen /= float(n)
	var wx := _org.x + cen.x
	var wz := _org.z + cen.y
	_rng.seed = hash(Vector3i(seed_i, int(wx * 4.0), int(wz * 4.0)))
	var st := _style(kind, height, flags, lv, sr, sg, sb, seed_i, n)
	var arch: String = st.arch
	var hang := (flags & 128) != 0
	var gy := base_y
	_gy = gy
	var top := base_y + height
	var bot := gy if hang else gy - WALL_DOWN
	var plh: float = 0.0 if hang else float(st.plinth)
	plh = minf(plh, height * 0.3)
	var yp := gy + plh
	var par: float = st.par
	if height - plh < 3.0:
		par = minf(par, 0.25)
	var avail := top - yp - par
	var F := 1
	var fh := avail
	if arch != "garage" and arch != "church":
		F = lv if lv > 0 else maxi(1, int(round(avail / float(st.fh))))
		fh = avail / float(F)
		if fh < 2.45:
			F = maxi(1, int(floor(avail / 2.6)))
			fh = avail / float(F)
		if fh > 4.8 and arch not in ["shop", "public"]:
			F = maxi(1, int(round(avail / float(st.fh))))
			fh = avail / float(F)
	# стороны
	_eO.resize(n); _eR.resize(n); _eN.resize(n); _eL.resize(n); _eU.resize(n)
	var uo := 0.0
	var maxL := 0.0
	for k in n:
		var a := P[k]
		var b := P[(k + 1) % n]
		var L := a.distance_to(b)
		var R := Vector3(a.x - b.x, 0.0, a.y - b.y) / L
		_eO[k] = Vector3(b.x, 0.0, b.y)
		_eR[k] = R
		_eN[k] = Vector3(-R.z, 0.0, R.x)
		_eL[k] = L
		if k > 0:
			uo += _eO[k - 1].dot(_eR[k - 1] - R)
		_eU[k] = uo
		maxL = maxf(maxL, L)
	# --- роли сторон ---
	var street := PackedFloat32Array()
	street.resize(n)
	for k in n:
		street[k] = _street_dist(k, streets_main, 30.0)
	var entr_edges := PackedInt32Array()
	var entr_x := PackedFloat32Array()
	var ekind: String = st.entr
	if hang or F < 1 or avail < 2.2:
		ekind = "none"
	if ekind == "block":
		var cand: Array[int] = []
		if ent != 0:
			for bit in 8:
				if (ent >> bit) & 1 == 0:
					continue
				var dv := ChunkBuilder.DIR8[bit]
				var best := -1
				var bd := 0.6
				for k in n:
					if _eL[k] < 7.0:
						continue
					var d := Vector2(_eN[k].x, _eN[k].z).dot(dv)
					if d > bd + 0.05 or (absf(d - bd) <= 0.05 and best >= 0 and _eL[k] > _eL[best]):
						bd = d
						best = k
				if best >= 0 and best not in cand:
					cand.append(best)
		if cand.is_empty():
			var best := -1
			var bs := -INF
			for k in n:
				if _eL[k] < maxf(7.0, maxL * 0.6):
					continue
				var sc := _eL[k] * 0.1 + (0.0 if street[k] < 1e5 else 6.0) + _rng.randf()
				if sc > bs:
					bs = sc
					best = k
			if best >= 0:
				cand.append(best)
		for k in cand:
			var ne := maxi(1, int(round(_eL[k] / float(st.sect))))
			for i in ne:
				entr_edges.push_back(k)
				entr_x.push_back((i + 0.5) * _eL[k] / ne)
	elif ekind == "main" or ekind == "private":
		var best := -1
		var bs := -INF
		for k in n:
			if _eL[k] < 4.0:
				continue
			var sc := _eL[k] * 0.1 + (8.0 if street[k] < 1e5 else 0.0) * (1.0 if ekind == "main" else 0.2) + _rng.randf() * 2.0
			if sc > bs:
				bs = sc
				best = k
		if best >= 0:
			entr_edges.push_back(best)
			entr_x.push_back(_eL[best] * (0.5 if ekind == "main" else _rng.randf_range(0.25, 0.75)))
	# входы из данных города: точки у стен этого дома (настоящие места подъездов, дверей, ворот)
	var dent: Array = []
	var dgate: Array = []
	if not hang:
		var mine: Array = _props_of.get(_add_i, []) if not _props_of.is_empty() else ent_props
		for ep: Array in mine:
			var q: Vector2 = ep[0]
			if q.distance_to(cen) > maxL + 6.0:
				continue
			var bestk := -1
			var bd := 1.8
			var bx := 0.0
			for k in n:
				var o := Vector2(_eO[k].x, _eO[k].z)
				var x := (q - o).dot(Vector2(_eR[k].x, _eR[k].z))
				if x < 0.5 or x > _eL[k] - 0.5:
					continue
				var d := absf((q - o).dot(Vector2(_eN[k].x, _eN[k].z)))
				if d < bd + 0.6 and int(ep[2]) == 24 and float(height) > 6.0:
					continue
				if d < bd:
					bd = d
					bestk = k
					bx = x
			if bestk >= 0:
				if int(ep[2]) == 24:
					dgate.append([bestk, bx])
				else:
					dent.append([bestk, bx, int(ep[2])])
	var entr_t := PackedInt32Array()       # у каждого входа: 21 подъезд, 22 дверь дома, 23 магазин или учреждение
	if not dent.is_empty() and avail >= 2.2:
		entr_edges.clear()
		entr_x.clear()
		for e: Array in dent:
			entr_edges.push_back(int(e[0]))
			entr_x.push_back(float(e[1]))
			entr_t.push_back(int(e[2]))
		if ekind == "none":
			ekind = "data"
	else:
		for j in entr_edges.size():
			entr_t.push_back(21 if ekind == "block" else (23 if ekind == "main" else 22))
	# балконы
	var balc_edge := PackedByteArray()
	balc_edge.resize(n)
	if st.balc and F >= 3:
		var any := false
		for k in n:
			if _eL[k] < 9.0:
				continue
			var nk := Vector2(_eN[k].x, _eN[k].z)
			var ok := false
			if bald != 0:
				for bit in 8:
					if (bald >> bit) & 1 == 1 and nk.dot(ChunkBuilder.DIR8[bit]) > 0.8:
						ok = true
			else:
				for j in entr_edges.size():
					var e := entr_edges[j]
					if nk.dot(Vector2(_eN[e].x, _eN[e].z)) < -0.8:
						ok = true
				if entr_edges.is_empty() and _eL[k] >= maxL * 0.7:
					ok = true
			if ok:
				balc_edge[k] = 1
				any = true
		if not any:
			for k in n:
				if _eL[k] >= maxL * 0.85 and k not in entr_edges:
					balc_edge[k] = 1
					break
	# витрины
	var shop_edge := PackedByteArray()
	shop_edge.resize(n)
	var has_shops := _rng.randf() < float(st.shops) and not hang
	if has_shops:
		var any := false
		for k in n:
			var has21 := false
			for j in entr_edges.size():
				if entr_edges[j] == k and entr_t[j] == 21:
					has21 = true
			if street[k] < 1e5 and _eL[k] >= 6.0 and not has21:
				shop_edge[k] = 1
				any = true
		if not any and arch in ["shop", "office"]:
			var best := -1
			for k in n:
				if k in entr_edges:
					continue
				if best < 0 or _eL[k] > _eL[best]:
					best = k
			if best >= 0 and _eL[best] >= 4.0:
				shop_edge[best] = 1
	if arch == "shop" and ekind != "data":
		ekind = "none"
		entr_edges.clear()
		entr_x.clear()
		entr_t.clear()
	if Vector2(wx, wz).distance_to(debug_at) < 12.0:
		print("[house] ", arch, " ", st.fam, " F=", F, " fh=%.2f" % fh, " plinth=%.2f par=%.2f roof=" % [plh, par], st.roof, " entr=", ekind, " shops=", has_shops, " streets=", streets_main.size())
		for k in n:
			print("   edge ", k, " L=%.1f n=(%.2f,%.2f) street=%.1f" % [_eL[k], _eN[k].x, _eN[k].z, street[k]], " shop=", shop_edge[k], " balc=", balc_edge[k], " entr=", k in entr_edges)
		print("   входы ", entr_edges, " ", entr_x, " ", entr_t, " ворота ", dgate)
	# --- стены, проёмы, всё на фасаде ---
	var wl: int = st.wl
	var wc: Color = st.wc
	var dirt: float = st.dirt
	var balconies: Array = []
	var gates := arch == "garage" and height >= 2.3 and dgate.is_empty()
	var gate_edges := PackedByteArray()
	gate_edges.resize(n)
	var stair_ok := arch in ["khrush", "block9", "tower", "old", "small"] and F >= 2
	if gates:
		var best := 0
		for k in n:
			if _eL[k] > _eL[best]:
				best = k
		gate_edges[best] = 1
		if _rng.randf() < 0.3:
			for k in n:
				if k != best and _eL[k] > _eL[best] * 0.9:
					gate_edges[k] = 1
	for k in n:
		var L := _eL[k]
		_uo = _eU[k]
		var holes: Array = []
		var is_shop := shop_edge[k] == 1
		var is_balc := balc_edge[k] == 1
		var my_ent: Array[float] = []
		var my_t: Array[int] = []
		for j in entr_edges.size():
			if entr_edges[j] == k:
				my_ent.append(entr_x[j])
				my_t.append(entr_t[j])
		for dg: Array in dgate:
			if int(dg[0]) == k:
				var gxc: float = dg[1]
				holes.append(_hole(gxc - 1.22, gxc + 1.22, gy + 0.03, gy + minf(2.25, height - 0.35), 0.1, T_GATE, gy))
		# глухой торец — только у вытянутого дома (короткая сторона против длинной), у башни окна на все стороны
		var blank: bool = bool(st.blank) and arch in ["khrush", "block9", "tower"] and L < 13.5 and maxL > 2.4 * L and maxL > 30.0 and not is_shop and not is_balc and my_ent.is_empty() and F >= 4
		if gate_edges[k] == 1 or (not dgate.is_empty() and arch == "garage"):
			var ng := int((L - 0.4) / 3.2)
			for i in ng:
				var xc := (L - ng * 3.2) * 0.5 + (i + 0.5) * 3.2
				var gh := minf(2.25, height - 0.35)
				holes.append(_hole(xc - 1.22, xc + 1.22, gy + 0.03, gy + gh, 0.1, T_GATE, gy))
		elif L >= 2.4 and avail >= 2.2 and arch != "garage":
			var m0 := 0.75 if L > 6.0 else 0.45
			var usable := L - 2.0 * m0
			var bay: float = st.bay
			if is_shop:
				bay = maxf(bay, 3.0)
			var nb := maxi(1, int(round(usable / bay))) if usable >= 0.9 else 0
			var bw := usable / maxf(nb, 1)
			var widths: Array = st.widths
			var wmax := 0.0
			for w in widths:
				wmax = maxf(wmax, float(w))
			# двери на этой стороне: в какой пролёт
			var ent_bay := {}
			for j in my_ent.size():
				var bi := clampi(int((my_ent[j] - m0) / bw), 0, maxi(nb - 1, 0))
				if not ent_bay.has(bi) or my_t[j] == 21:
					ent_bay[bi] = my_t[j]
			# витрины первого этажа: магазины по 2–3 пролёта, у каждого дверь и вывеска
			var shop_units: Array = []
			if is_shop and nb >= 1:
				var i := 0
				while i < nb:
					var u := mini(nb - i, _rng.randi_range(2, 3) if nb - i > 1 else 1)
					shop_units.append([i, u])
					i += u
			var door_bay_of_unit := {}
			var sf_top := minf(yp + fh - 0.55, yp + 3.1)
			for su: Array in shop_units:
				var has_e := false
				for bi in range(int(su[0]), int(su[0]) + int(su[1])):
					if ent_bay.has(bi):
						has_e = true
				if has_e:
					continue
				var di: int = int(su[0]) + (_rng.randi() % int(su[1]))
				door_bay_of_unit[di] = su
			for i in nb:
				var xc := m0 + (i + 0.5) * bw
				var pidx := mini(i, nb - 1 - i) % widths.size()
				var ww := minf(float(widths[pidx]), bw - 0.45)
				var wide := (float(widths[pidx]) >= wmax - 0.01 and widths.size() > 1) or (widths.size() == 1 and i % 2 == 1)
				var is_ent := ent_bay.has(i)
				for f in F:
					var yf := yp + f * fh
					if is_ent:
						var et: int = ent_bay[i]
						if et == 21:
							if f == 0:
								var dy0 := gy + minf(0.35, plh * 0.4)
								holes.append(_hole(xc - 0.62, xc + 0.62, dy0, dy0 + 2.15, 0.16, T_DOOR, gy))
							else:
								# окно лестницы между этажами (площадка на полпути)
								var ly := yf - fh * 0.5
								var y0 := ly + 0.8
								if f == 1:
									y0 = maxf(y0, gy + minf(0.35, plh * 0.4) + 2.15 + 0.75)
								var y1 := minf(y0 + minf(1.25, fh - 1.0), top - par - 0.3)
								if not stair_ok:
									holes.append(_window(xc, ww, yf, fh, st, f))
								elif y1 - y0 > 0.6:
									var hw := minf(0.62, ww * 0.5)
									var h := _hole(xc - hw, xc + hw, y0, y1, st.dr, T_STAIR, ly)
									holes.append(h)
						elif f == 0:
							var main := et == 23
							var t := T_MAINDOOR if main else T_PDOOR
							var dw := 0.95 if main else 0.48
							if main and (bw < 2.5 or is_shop):
								t = T_SHOPDOOR
								dw = 0.55
							var dy0 := yp if main else gy + minf(0.3, plh)
							if t == T_SHOPDOOR:
								holes.append(_hole(xc - dw, xc + dw, dy0, minf(dy0 + 2.3, maxf(sf_top, dy0 + 2.1)), 0.12, t, yp))
							else:
								holes.append(_hole(xc - dw, xc + dw, dy0, dy0 + (2.45 if main else 2.05), 0.16, t, gy))
						else:
							holes.append(_window(xc, ww, yf, fh, st, f))
						continue
					if blank:
						continue
					if f == 0 and is_shop:
						if door_bay_of_unit.has(i):
							var sd0 := yp
							holes.append(_hole(xc - 0.55, xc + 0.55, sd0, minf(sd0 + 2.3, sf_top), 0.12, T_SHOPDOOR, yp))
						else:
							var sw := bw - 0.4
							var t2 := T_SHUTTER if _rng.randf() < 0.08 else T_SHOPWIN
							holes.append(_hole(xc - sw * 0.5, xc + sw * 0.5, yp + 0.12, sf_top, 0.12, t2, yp))
						continue
					if is_balc and wide and f >= 1 and F >= 3:
						var wt := minf(0.72 + minf(ww, 1.5), bw - 0.35)
						var hb := _hole(xc - wt * 0.5, xc + wt * 0.5, yf + 0.04, yf + float(st.sill) + float(st.win_h), st.dr, T_BALC, yf)
						holes.append(hb)
						balconies.append([k, xc, minf(wt + 0.5, bw - 0.12), yf, f == F - 1])
						continue
					holes.append(_window(xc, ww, yf, fh, st, f))
			# вывески над витринами
			for su: Array in shop_units:
				var i0: int = su[0]
				var nu: int = su[1]
				var xa := m0 + i0 * bw + 0.15
				var xb := m0 + (i0 + nu) * bw - 0.15
				var sy0 := sf_top + 0.12
				var sy1 := minf(sy0 + 0.66, yp + fh + float(st.sill) - 0.15) if F > 1 else minf(sy0 + 0.72, top - par - 0.05)
				if sy1 - sy0 > 0.3:
					_sign(k, xa, xb, sy0, sy1)
		# стена: цоколь и основная часть
		_b = shell
		if plh > 0.01:
			_mat(int(st.pl))
			_band(k, bot, yp, holes, st.plc, 0.0, false)
		_mat(wl)
		var panel := String(st.fam) == "panel" and F >= 2 and not hang and L >= 2.4
		var m0j := 0.75 if L > 6.0 else 0.45
		var nbj := maxi(1, int(round((L - 2.0 * m0j) / float(st.bay))))
		var bwj := (L - 2.0 * m0j) / nbj
		_band(k, yp if plh > 0.01 else bot, top, holes, wc, dirt, true, [m0j, bwj, yp, fh] if panel else [])
		# панельный дом: швы между панелями — тёмная мастика по этажам и по пролётам (местами перемазана)
		if panel:
			var xsj: Array[float] = []
			for i in range(0, nbj + 1):
				xsj.append(m0j + i * bwj)
			_panel_joints(k, yp, top - par, fh, F, holes, xsj)
		# откосы, стёкла, рамы, двери
		for h: Array in holes:
			_opening(k, h, st, wc, wl, gy)
		# продухи в цоколе
		if plh >= 0.55 and arch in ["khrush", "block9", "tower", "old", "small"] and L > 5.0:
			_b = shell
			_mat(L_DOOR)
			var nv := int(L / 6.0)
			for i in nv:
				var vx := (i + 0.5) * L / nv
				var free := true
				for h: Array in holes:
					if float(h[0]) - 0.4 < vx and float(h[1]) + 0.4 > vx and float(h[2]) < yp:
						free = false
				if free:
					_fq(k, vx - 0.2, vx + 0.2, gy + plh * 0.35, gy + plh * 0.35 + 0.2, 0.004, _lin(Color(0.04, 0.04, 0.04)))
		# слив над цоколем, пояс над первым этажом — с разрывами у проёмов
		if plh > 0.2 and not hang:
			_mat(L_ALU)
			_ledge(k, yp - 0.05, yp, 0.05, st.cap_col, holes)
		if bool(st.belt) and F >= 2:
			_mat(wl)
			_ledge(k, yp + fh - 0.12, yp + fh + 0.12, 0.07, wc, holes)
		_uo = 0.0
		# столкновения: простая стена
		var c0 := _fp(k, 0.0, bot, 0.0)
		_coll_q(c0, _fp(k, L, bot, 0.0), _fp(k, L, top, 0.0), _fp(k, 0.0, top, 0.0), _eN[k])
	# балконы
	for bl: Array in balconies:
		var fl_next := fh
		_balcony(int(bl[0]), float(bl[1]), float(bl[2]), float(bl[3]), fl_next, bool(bl[4]), st)
	# низ висящей части
	if hang:
		_b = shell
		_mat(L_CONC)
		var tri := _triangulate(P)
		for t in range(0, tri.size(), 3):
			_tri(Vector3(P[tri[t]].x, bot, P[tri[t]].y), Vector3(P[tri[t + 1]].x, bot, P[tri[t + 1]].y), Vector3(P[tri[t + 2]].x, bot, P[tri[t + 2]].y), Vector3.DOWN, Vector3.RIGHT, _grey(0.7))
	# крыша
	var flat := String(st.roof) == "flat" or not _pitched(P, top, st, gy)
	var corn := bool(st.cornice) and flat
	if flat:
		_flat_roof(P, top, par, st, F, entr_edges, entr_x, wl, wc, corn)
	if corn:
		_cornice(P, top, wl, wc, st)
	# водостоки
	if bool(st.pipes) and not hang:
		_pipes(P, top, st, gy, String(st.roof) != "flat")
	# решётки, кондиционеры — уже в _opening
	_uo = 0.0

func _hole(x0: float, x1: float, y0: float, y1: float, dr: float, t: int, fy: float) -> Array:
	return [x0, x1, y0, y1, dr, t, fy]

## Обычное окно в пролёте: ширина ww, этаж с отметкой yf.
func _window(xc: float, ww: float, yf: float, fh: float, st: Dictionary, f: int) -> Array:
	var sill: float = st.sill
	var wh := minf(float(st.win_h), fh - sill - 0.3)
	if wh < 0.5:
		wh = maxf(0.4, fh - 0.9)
		sill = 0.5
	return _hole(xc - ww * 0.5, xc + ww * 0.5, yf + sill, yf + sill + wh, st.dr, T_WIN, yf)

## Расстояние от середины стороны k до ближайшей улицы, если сторона смотрит на неё (иначе огромное).
func _street_dist(k: int, list: Array[Vector4], maxd: float) -> float:
	var m2 := Vector2(_eO[k].x, _eO[k].z) + Vector2(_eR[k].x, _eR[k].z) * (_eL[k] * 0.5)
	var n2 := Vector2(_eN[k].x, _eN[k].z)
	var best := 1e9
	for s in list:
		var q := Geometry2D.get_closest_point_to_segment(m2, Vector2(s.x, s.y), Vector2(s.z, s.w))
		var d := q - m2
		var L := d.length()
		if L < maxd and d.dot(n2) > 0.55 * L:
			best = minf(best, L)
	return best

# ======================================================================
#   стена с проёмами
# ======================================================================
## Сторона k в полосе высот [ya, yb]: сетка режется по краям проёмов; под окнами — потёки (альфа цвета),
## у верха — потёки под карнизом.
func _band(k: int, ya: float, yb: float, holes: Array, col: Color, dirt: float, top_streak: bool, pgrid: Array = []) -> void:
	var L := _eL[k]
	var ys := PackedFloat32Array([ya, yb])
	# панели: сетка панелей (x0 пролётов, ширина, y0 этажей, высота этажа) — у каждой панели свой тон
	var pan := pgrid.size() == 4
	if pan:
		var fy: float = pgrid[2]
		var ph: float = pgrid[3]
		var yy := fy + ph
		while yy < yb - 0.01:
			if yy > ya + 0.01:
				ys.push_back(yy)
			yy += ph
	for h: Array in holes:
		var y0: float = h[2]
		var y1: float = h[3]
		if y1 <= ya or y0 >= yb:
			continue
		if y0 > ya:
			ys.push_back(y0)
		if y1 < yb:
			ys.push_back(y1)
	ys.sort()
	var N := _eN[k]
	var R := _eR[k]
	for j in ys.size() - 1:
		var y0 := ys[j]
		var y1 := ys[j + 1]
		if y1 - y0 < 0.004:
			continue
		var ym := (y0 + y1) * 0.5
		var xs := PackedFloat32Array([0.0, L])
		var inb: Array = []
		var above: Array = []
		for h: Array in holes:
			if float(h[2]) < ym and float(h[3]) > ym:
				inb.append(h)
				xs.push_back(h[0]); xs.push_back(h[1])
			elif dirt > 0.0 and absf(float(h[2]) - y1) < 0.004 and int(h[5]) in [T_WIN, T_BALC, T_STAIR, T_SHOPWIN]:
				above.append(h)
				xs.push_back(h[0]); xs.push_back(h[1])
		if pan:
			var px: float = pgrid[0]
			var pw: float = pgrid[1]
			var xx := px
			while xx < L - 0.01:
				if xx > 0.01:
					xs.push_back(xx)
				xx += pw
		xs.sort()
		var fade := clampf(1.0 - (y1 - y0) / 1.7, 0.0, 1.0)
		for i in xs.size() - 1:
			var x0 := maxf(xs[i], 0.0)
			var x1 := minf(xs[i + 1], L)
			if x1 - x0 < 0.004:
				continue
			var xm := (x0 + x1) * 0.5
			var inside := false
			for h: Array in inb:
				if float(h[0]) < xm and float(h[1]) > xm:
					inside = true
					break
			if inside:
				continue
			var at := 0.0
			for h: Array in above:
				if float(h[0]) < xm and float(h[1]) > xm:
					at = dirt
					break
			if top_streak and absf(y1 - yb) < 0.004:
				at = maxf(at, dirt * 0.45)
			var cc := col
			if pan:
				var pi := int(floor((xm - float(pgrid[0])) / float(pgrid[1])))
				var pj := int(floor((ym - float(pgrid[2])) / float(pgrid[3])))
				var hh := absi((pi * 73856093) ^ (pj * 19349663) ^ (k * 83492791) ^ int(_gy * 10.0)) % 1000
				var tone := 0.95 + 0.1 * float(hh) / 1000.0
				cc = Color(col.r * tone, col.g * tone, col.b * tone)
			var cb := Color(cc.r, cc.g, cc.b, at * fade)
			var ct := Color(cc.r, cc.g, cc.b, at)
			_q(_fp(k, x0, y0, 0.0), _fp(k, x1, y0, 0.0), _fp(k, x1, y1, 0.0), _fp(k, x0, y1, 0.0), N, R, cb, cb, ct, ct)

## Откосы проёма: глубина dr, у самой рамы темнее (тень в углу).
func _reveal(k: int, x0: float, x1: float, y0: float, y1: float, dr: float, col: Color, bottom: bool) -> void:
	var N := _eN[k]
	var R := _eR[k]
	var ci := Color(col.r * 0.62, col.g * 0.62, col.b * 0.62, 0.0)
	var co := Color(col.r, col.g, col.b, 0.0)
	_q(_fp(k, x0, y1, 0.0), _fp(k, x1, y1, 0.0), _fp(k, x1, y1, -dr), _fp(k, x0, y1, -dr), Vector3.DOWN, R, co, co, ci, ci)
	if bottom:
		_q(_fp(k, x0, y0, 0.0), _fp(k, x1, y0, 0.0), _fp(k, x1, y0, -dr), _fp(k, x0, y0, -dr), Vector3.UP, R, co, co, ci, ci)
	_q(_fp(k, x0, y0, 0.0), _fp(k, x0, y0, -dr), _fp(k, x0, y1, -dr), _fp(k, x0, y1, 0.0), R, -N, co, ci, ci, co)
	_q(_fp(k, x1, y0, 0.0), _fp(k, x1, y0, -dr), _fp(k, x1, y1, -dr), _fp(k, x1, y1, 0.0), -R, N, co, ci, ci, co)

# ======================================================================
#   проём: откосы, стекло, рамы, отлив, двери, витрины, ворота
# ======================================================================
func _opening(k: int, h: Array, st: Dictionary, wc: Color, wl: int, gy: float) -> void:
	var x0: float = h[0]
	var x1: float = h[1]
	var y0: float = h[2]
	var y1: float = h[3]
	var dr: float = h[4]
	var t: int = h[5]
	var fy: float = h[6]
	var w := x1 - x0
	var xc := (x0 + x1) * 0.5
	var arch: String = st.arch
	# откосы — тем же материалом, что стена (в цоколе — цоколем)
	_b = shell
	var in_plinth := y1 <= gy + float(st.plinth) + 0.01
	_mat(int(st.pl) if in_plinth else wl)
	_reveal(k, x0, x1, y0, y1, dr, st.plc if in_plinth else wc, t != T_DOOR and t != T_GATE and t != T_SHOPDOOR and t != T_MAINDOOR and t != T_PDOOR)
	var zb := -dr
	match t:
		T_WIN, T_STAIR, T_BALC:
			var pvc := _rng.randf() < float(st.p_pvc)
			var fcol := _lin(Color(0.93, 0.93, 0.92))
			var fl := L_PVC
			if not pvc:
				fcol = _lin(st.wood_col)
				fl = L_PAINT
			elif _rng.randf() < 0.09:
				fcol = _lin(Color(0.38, 0.24, 0.15) if _rng.randf() < 0.6 else Color(0.22, 0.22, 0.23))
			var ft := F_TWO
			if t == T_BALC:
				ft = F_BALC_L if st.door_left else F_BALC_R
			elif not pvc or t == T_STAIR:
				ft = F_FAN if w >= 0.9 else F_ONE
			elif w >= 1.7:
				ft = F_THREE
			elif w < 0.95:
				ft = F_ONE
			var room := int(_pick(ROOMS_HOME))
			var depth := _rng.randf_range(3.8, 5.2)
			if t == T_STAIR:
				room = int(_pick(ROOMS_EMPTY))
				depth = 2.4
			elif arch in ["public", "office"]:
				room = int(_pick(ROOMS_OFFICE))
				depth = 5.5
			_glass_q(k, x0, x1, y0, y1, zb + 0.025, room, y0 - fy, ft, fcol, false, depth)
			_b = near
			_frame(k, x0, x1, y0, y1, zb, ft, fcol, fl, float(st.sill) if t == T_BALC else 0.0)
			# отлив
			if t != T_BALC:
				var scol := _lin(Color(0.66, 0.67, 0.68)) if _rng.randf() < 0.65 else fcol
				_mat(L_ALU if scol != fcol else fl)
				_sill(k, x0, x1, y0, zb + 0.075, scol)
			# решётка на первом этаже
			if t == T_WIN and fy < gy + float(st.plinth) + 0.5 and _rng.randf() < float(st.bars):
				_b = near
				_mat(L_PAINT)
				_grille(k, x0, x1, y0, y1, _lin(Color(0.14, 0.14, 0.14)) if _rng.randf() < 0.6 else _lin(Color(0.85, 0.85, 0.82)))
			# кондиционер
			if t != T_STAIR and _rng.randf() < float(st.ac):
				_b = mid
				_ac_unit(k, x0, x1, y0, y1, fy)
		T_SHOPWIN, T_SHOPDOOR:
			var fcol := _lin(Color(0.24, 0.25, 0.26)) if _rng.randf() < 0.6 else (_lin(Color(0.38, 0.24, 0.15)) if _rng.randf() < 0.5 else _lin(Color(0.93, 0.93, 0.92)))
			var ft := F_SHOP if t == T_SHOPWIN else F_GLASSDOOR
			_glass_q(k, x0, x1, y0, y1, zb + 0.03, int(_pick(ROOMS_SHOP)), y0 - fy, ft, fcol, true, 7.0)
			_b = near
			_frame(k, x0, x1, y0, y1, zb, ft, fcol, L_ALU, 0.0)
			if t == T_SHOPDOOR:
				_steps(k, xc, 2.2, y0, gy)
			elif _rng.randf() < 0.35:
				# короб рольставни над витриной
				_b = mid
				_mat(L_PAINT)
				_fbox(k, x0 - 0.05, x1 + 0.05, y1 + 0.02, y1 + 0.27, 0.0, 0.24, _lin(Color(0.80, 0.80, 0.78)), 32)
		T_SHUTTER:
			_b = shell
			_mat(L_SHUTTER)
			_fq(k, x0, x1, y0, y1, zb + 0.05, _lin([Color(0.80, 0.80, 0.78), Color(0.55, 0.57, 0.58), Color(0.70, 0.66, 0.58)][_rng.randi() % 3]))
			_b = mid
			_mat(L_PAINT)
			_fbox(k, x0 - 0.05, x1 + 0.05, y1 + 0.02, y1 + 0.27, 0.0, 0.24, _lin(Color(0.80, 0.80, 0.78)), 32)
		T_DOOR, T_PDOOR:
			# металлическая дверь подъезда (у частного дома — дерево или металл)
			_b = shell
			var dcol: Color = st.door_col
			var lay := L_METAL
			if t == T_PDOOR and _rng.randf() < 0.4:
				lay = L_WOOD
				dcol = _grey(1.0)
			_mat(lay)
			_fq(k, x0, x1, y0, y1, zb + 0.02, dcol)
			_b = near
			_mat(L_DOOR)
			var fc := Color(dcol.r * 0.7, dcol.g * 0.7, dcol.b * 0.7)
			_frame(k, x0, x1, y0, y1, zb, F_ONE, fc, L_DOOR, 0.0)
			_fbox(k, x1 - 0.2, x1 - 0.12, y0 + 0.95, y0 + 1.1, zb + 0.06, zb + 0.11, _lin(Color(0.55, 0.55, 0.55)), 32)
			if t == T_DOOR:
				# домофон справа от двери, козырёк, крыльцо
				_mat(L_ALU)
				_fbox(k, x1 + 0.12, x1 + 0.27, y0 + 1.25, y0 + 1.5, 0.0, 0.035, _lin(Color(0.42, 0.43, 0.45)), 32)
				_canopy(k, xc, 2.5, y1 + 0.35, 1.35)
				_steps(k, xc, 2.6, y0, gy)
				# фонарь над дверью (ночью светится)
				_b = mid
				_mat(L_LAMP)
				_fbox(k, xc - 0.12, xc + 0.12, y1 + 0.08, y1 + 0.24, 0.0, 0.12, Color(0.9, 0.88, 0.8, 1.0), 32)
				lamps.push_back(_fp(k, xc, y1 + 0.05, 0.5))
			else:
				_steps(k, xc, 1.4, y0, gy)
		T_MAINDOOR:
			var fcol := _lin(Color(0.30, 0.22, 0.16)) if _rng.randf() < 0.5 else _lin(Color(0.24, 0.25, 0.26))
			_glass_q(k, x0, x1, y0, y1, zb + 0.03, 12, 0.0, F_GLASSDOOR, fcol, true, 6.0)
			_b = near
			_frame(k, x0, x1, y0, y1, zb, F_TWO, fcol, L_ALU, 0.0)
			_canopy(k, xc, w + 1.6, y1 + 0.3, 1.8)
			_steps(k, xc, w + 2.4, y0, gy)
		T_GATE:
			_b = shell
			var rusty := _rng.randf() < 0.35
			_mat(L_RUSTY if rusty else L_METAL)
			var gc: Color = _grey(1.0) if rusty else _lin(GATE_PAL[_rng.randi() % GATE_PAL.size()])
			_fq(k, x0, x1, y0, y1, zb + 0.02, gc)
			_b = near
			_mat(L_DOOR)
			_fq(k, xc - 0.012, xc + 0.012, y0, y1, zb + 0.025, _grey(0.02))
			_fbox(k, xc - 0.3, xc - 0.1, y0 + 1.0, y0 + 1.06, zb + 0.02, zb + 0.06, _grey(0.25), 32)

## Стекло окна: UV — от середины низа окна в метрах; COLOR — ширина/4, высота/4, подоконник/2, витрина;
## UV2 — комната, случай; CUSTOM0 — цвет рамы и вид рамы + глубина комнаты/100.
func _glass_q(k: int, x0: float, x1: float, y0: float, y1: float, z: float, room: int, sill: float, ft: int, fcol: Color, shop: bool, depth: float) -> void:
	var g := glass
	var N := _eN[k]
	var R := _eR[k]
	var w := x1 - x0
	var hh := y1 - y0
	var xc := (x0 + x1) * 0.5
	var col := Color(w / 4.0, hh / 4.0, clampf(sill, 0.0, 2.0) / 2.0, 1.0 if shop else 0.0)
	var u2 := Vector2(float(room), _rng.randf())
	var cu := Color(fcol.r, fcol.g, fcol.b, float(ft) + clampf(depth, 0.5, 9.5) / 100.0)
	var k0 := g.vv.size()
	var p0 := _fp(k, x0, y0, z)
	var p1 := _fp(k, x1, y0, z)
	var p2 := _fp(k, x1, y1, z)
	var p3 := _fp(k, x0, y1, z)
	g.vx(p0, N, R, Vector2(x0 - xc, 0.0), u2, col)
	g.vx(p1, N, R, Vector2(x1 - xc, 0.0), u2, col)
	g.vx(p2, N, R, Vector2(x1 - xc, hh), u2, col)
	g.vx(p3, N, R, Vector2(x0 - xc, hh), u2, col)
	g.custom(cu, 4)
	g.quad_idx(k0, (p1 - p0).cross(p2 - p0).dot(N) > 0.0)

## Стекло на произвольной плоскости (застеклённый балкон): origin — левый низ, ax — вправо (длина = ширина), ay — вверх.
func _glass_free(o: Vector3, ax: Vector3, ay: Vector3, n: Vector3, room: int, ft: int, fcol: Color, depth: float) -> void:
	var g := glass
	var w := ax.length()
	var hh := ay.length()
	var col := Color(w / 4.0, hh / 4.0, 0.5, 0.0)
	var u2 := Vector2(float(room), _rng.randf())
	var cu := Color(fcol.r, fcol.g, fcol.b, float(ft) + depth / 100.0)
	var k0 := g.vv.size()
	var tg := ax / w
	g.vx(o, n, tg, Vector2(-w * 0.5, 0.0), u2, col)
	g.vx(o + ax, n, tg, Vector2(w * 0.5, 0.0), u2, col)
	g.vx(o + ax + ay, n, tg, Vector2(w * 0.5, hh), u2, col)
	g.vx(o + ay, n, tg, Vector2(-w * 0.5, hh), u2, col)
	g.custom(cu, 4)
	g.quad_idx(k0, ax.cross(ay).dot(n) > 0.0)

## Части рамы (прямоугольники от левого низа проёма): [x0, y0, x1, y1] — так же рисует house_glass.gdshader издали.
static func frame_parts(ft: int, w: float, h: float, bsill: float) -> Array:
	var fw := 0.065
	var mw := 0.09
	var parts: Array = [[0.0, 0.0, fw, h], [w - fw, 0.0, w, h], [fw, 0.0, w - fw, fw], [fw, h - fw, w - fw, h]]
	match ft:
		F_TWO:
			parts.append([w * 0.5 - mw * 0.5, fw, w * 0.5 + mw * 0.5, h - fw])
		F_THREE:
			parts.append([w / 3.0 - mw * 0.5, fw, w / 3.0 + mw * 0.5, h - fw])
			parts.append([w * 2.0 / 3.0 - mw * 0.5, fw, w * 2.0 / 3.0 + mw * 0.5, h - fw])
		F_FAN:
			var ty := h - minf(0.42, h * 0.27)
			parts.append([fw, ty - 0.04, w - fw, ty + 0.04])
			parts.append([w * 0.5 - mw * 0.5, fw, w * 0.5 + mw * 0.5, h - fw])
		F_ONE:
			if h > 1.7:
				var ty2 := h - 0.4
				parts.append([fw, ty2 - 0.04, w - fw, ty2 + 0.04])
		F_SHOP:
			var ty3 := h - 0.45
			parts.append([fw, ty3 - 0.04, w - fw, ty3 + 0.04])
			var np := maxi(1, int(round(w / 1.5)))
			for i in range(1, np):
				var xm := w * i / np
				parts.append([xm - 0.035, fw, xm + 0.035, h - fw])
		F_BALC_L, F_BALC_R:
			var dw := 0.72
			var xm2 := dw if ft == F_BALC_L else w - dw
			parts.append([xm2 - mw * 0.5, fw, xm2 + mw * 0.5, h - fw])
			var wa := (xm2 + mw * 0.5) if ft == F_BALC_L else fw
			var wb := (w - fw) if ft == F_BALC_L else (xm2 - mw * 0.5)
			parts.append([wa, bsill - 0.04, wb, bsill + 0.04])
			if wb - wa > 1.1:
				var xw := (wa + wb) * 0.5
				parts.append([xw - mw * 0.5, bsill + 0.04, xw + mw * 0.5, h - fw])
		F_GLASSDOOR:
			var ty4 := h - 0.4
			parts.append([fw, ty4 - 0.04, w - fw, ty4 + 0.04])
			parts.append([fw, 0.0, w - fw, 0.28])
			if w > 1.4:
				parts.append([w * 0.5 - 0.04, fw, w * 0.5 + 0.04, h - fw])
		F_LOGGIA:
			var nq := maxi(2, int(round(w / 0.68)))
			for i in range(1, nq):
				var xm3 := w * i / nq
				parts.append([xm3 - 0.035, fw, xm3 + 0.035, h - fw])
	return parts

## Рама объёмом (вблизи): бруски толщиной 0.075 от плоскости zb наружу.
func _frame(k: int, x0: float, x1: float, y0: float, y1: float, zb: float, ft: int, fcol: Color, layer: int, bsill: float) -> void:
	_mat(layer)
	var w := x1 - x0
	var h := y1 - y0
	var fd := 0.075
	for p: Array in frame_parts(ft, w, h, bsill):
		var a0: float = p[0]
		var b0: float = p[1]
		var a1: float = p[2]
		var b1: float = p[3]
		# у брусков по краю проёма наружу смотрит только лицо и бока внутрь проёма
		var skip := 32
		if a0 <= 0.001:
			skip |= 2
		if a1 >= w - 0.001:
			skip |= 1
		if b0 <= 0.001:
			skip |= 8
		if b1 >= h - 0.001:
			skip |= 4
		_fbox(k, x0 + a0, x0 + a1, y0 + b0, y0 + b1, zb, zb + fd, fcol, skip)
	# глухая часть балконного блока под окном и низ двери
	if ft == F_BALC_L or ft == F_BALC_R:
		var dw := 0.72
		var xa := x0 + (dw if ft == F_BALC_L else 0.065)
		var xb := x1 - (0.065 if ft == F_BALC_L else dw)
		_fq(k, xa, xb, y0 + 0.065, y0 + bsill - 0.04, zb + 0.035, fcol)
		var da := x0 + (0.065 if ft == F_BALC_L else w - dw)
		_fq(k, da, da + dw - 0.11, y0 + 0.065, y0 + 0.4, zb + 0.035, fcol)
	if ft == F_GLASSDOOR:
		_fq(k, x0 + 0.065, x1 - 0.065, y0, y0 + 0.28, zb + 0.035, fcol)

## Отлив под окном: оцинковка или крашеный, с уклоном наружу.
func _sill(k: int, x0: float, x1: float, y0: float, zf: float, col: Color) -> void:
	var N := _eN[k]
	var R := _eR[k]
	var xa := x0 - 0.03
	var xb := x1 + 0.03
	var zo := 0.055
	var a := _fp(k, xa, y0 + 0.004, zf)
	var b := _fp(k, xb, y0 + 0.004, zf)
	var c := _fp(k, xb, y0 - 0.03, zo)
	var d := _fp(k, xa, y0 - 0.03, zo)
	var nt := (Vector3.UP * 0.95 + N * 0.3).normalized()
	_q1(a, b, c, d, nt, R, col)
	_q1(d, c, _fp(k, xb, y0 - 0.065, zo), _fp(k, xa, y0 - 0.065, zo), N, R, Color(col.r * 0.85, col.g * 0.85, col.b * 0.85))
	_q1(_fp(k, xa, y0 - 0.065, zo), _fp(k, xb, y0 - 0.065, zo), _fp(k, xb, y0 - 0.065, 0.0), _fp(k, xa, y0 - 0.065, 0.0), Vector3.DOWN, R, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6))
	_q1(_fp(k, xa, y0 + 0.004, zf), _fp(k, xa, y0 - 0.03, zo), _fp(k, xa, y0 - 0.065, zo), _fp(k, xa, y0 - 0.065, zf), -R, N, col)
	_q1(_fp(k, xb, y0 + 0.004, zf), _fp(k, xb, y0 - 0.03, zo), _fp(k, xb, y0 - 0.065, zo), _fp(k, xb, y0 - 0.065, zf), R, N, col)

## Решётка на окне первого этажа (в откосе, перед рамой).
func _grille(k: int, x0: float, x1: float, y0: float, y1: float, col: Color) -> void:
	var z0 := -0.05
	var z1 := -0.03
	var w := x1 - x0
	var nb := maxi(3, int(w / 0.14))
	for i in range(1, nb):
		var x := x0 + w * i / nb
		_fbox(k, x - 0.008, x + 0.008, y0, y1, z0, z1, col, 32 | 4 | 8)
	for yy in [y0 + 0.12, (y0 + y1) * 0.5, y1 - 0.12]:
		_fbox(k, x0, x1, float(yy) - 0.012, float(yy) + 0.012, z0 - 0.004, z1 + 0.004, col, 32 | 1 | 2)

## Кондиционер: сбоку окна, если есть место, иначе под окном; на кронштейнах.
func _ac_unit(k: int, x0: float, x1: float, y0: float, y1: float, fy: float) -> void:
	var L := _eL[k]
	var w := 0.78
	var hh := 0.52
	var ax := x1 + 0.18
	var ay := y0 + 0.25
	if ax + w > L - 0.3 or _rng.randf() < 0.4:
		ax = (x0 + x1) * 0.5 - w * 0.5
		ay = y0 - hh - 0.18
		if ay < fy + 0.1 and fy > _gy + 1.5:
			ay = fy + 0.15
		elif ay < _gy + 2.2:
			return
	_mat(L_PVC)
	var body := _lin(Color(0.86, 0.86, 0.84)) * _rng.randf_range(0.88, 1.0)
	_fbox(k, ax, ax + w, ay, ay + hh, 0.06, 0.33, body, 32)
	_mat(L_DOOR)
	_fq(k, ax + w * 0.42, ax + w - 0.05, ay + 0.06, ay + hh - 0.06, 0.332, _grey(0.08))
	_fq(k, ax + 0.05, ax + w * 0.38, ay + 0.06, ay + hh - 0.06, 0.331, _grey(0.55))
	_mat(L_PAINT)
	_fbox(k, ax + 0.08, ax + 0.12, ay - 0.04, ay, 0.0, 0.33, _grey(0.3), 0)
	_fbox(k, ax + w - 0.12, ax + w - 0.08, ay - 0.04, ay, 0.0, 0.33, _grey(0.3), 0)

## Козырёк над входом.
func _canopy(k: int, xc: float, w: float, y: float, d: float) -> void:
	_b = shell
	_mat(L_CONC)
	_fbox(k, xc - w * 0.5, xc + w * 0.5, y, y + 0.14, 0.0, d, _grey(0.85), 32)
	_mat(L_ALU)
	_fbox(k, xc - w * 0.5 - 0.02, xc + w * 0.5 + 0.02, y + 0.14, y + 0.16, 0.0, d + 0.03, _lin(Color(0.55, 0.56, 0.57)), 32 | 8)

## Крыльцо со ступенями от земли до порога y0.
func _steps(k: int, xc: float, w: float, y0: float, gy: float) -> void:
	var p := _fp(k, xc, 0.0, 1.0)
	var ground := minf(gy, CityData.height_at(_org.x + p.x, _org.z + p.z)) if CityData.ok else gy
	var rise := y0 - ground
	if rise < 0.06:
		return
	_b = shell
	_mat(L_CONC_DIRTY)
	var ns := maxi(1, int(ceil(rise / 0.17)))
	var hs := rise / ns
	var land := 1.2
	var c := _grey(0.85)
	# площадка
	_fbox(k, xc - w * 0.5, xc + w * 0.5, ground - 0.4, y0, 0.0, land, c, 32)
	_coll_box(_fp(k, xc, (ground - 0.4 + y0) * 0.5, land * 0.5), _eR[k] * (w * 0.5), Vector3(0, (y0 - ground + 0.4) * 0.5, 0), _eN[k] * (land * 0.5))
	for i in range(1, ns):
		var yt := y0 - i * hs
		var z0 := land + (i - 1) * 0.3
		_fbox(k, xc - w * 0.5 + 0.05, xc + w * 0.5 - 0.05, ground - 0.4, yt, z0, z0 + 0.3, c, 32)
		_coll_box(_fp(k, xc, (ground - 0.4 + yt) * 0.5, z0 + 0.15), _eR[k] * (w * 0.5), Vector3(0, (yt - ground + 0.4) * 0.5, 0), _eN[k] * 0.15)

## Вывеска магазина над витринами: доска с картинкой из атласа, поля по бокам — цветом фона.
func _sign(k: int, xa: float, xb: float, y0: float, y1: float) -> void:
	var id := _rng.randi() % SIGN_N
	var bg := _lin(SIGN_BG[id])
	var h := y1 - y0
	var w := xb - xa
	var z := 0.09
	_b = shell
	_mat(L_PAINT)
	# короб
	_fbox(k, xa, xb, y0, y1, 0.0, z, bg * 0.8, 32 | 16)
	# лицо: в середине картинка 4:1, по бокам — поля фона
	var tw := minf(w - 0.1, h * 4.0)
	var th := tw / 4.0
	var tx0 := xa + (w - tw) * 0.5
	var ty0 := y0 + (h - th) * 0.5
	var lit := 1.0 if _rng.randf() < 0.55 else 0.0
	var bgl := Color(bg.r, bg.g, bg.b, lit)
	_mat(L_SIGN)
	_L = float(L_SIGN)
	# поля (рисуются тем же слоем — в атласе это край клетки, ровный фон)
	var col := id % 2
	var row := id / 2
	var u0 := col * 0.5
	var v0 := row * 0.1
	# центр
	_sign_quad(k, tx0, ty0, tx0 + tw, ty0 + th, z + 0.002, u0 + 0.004, v0 + 0.002, u0 + 0.496, v0 + 0.098, bgl)
	# поля: края клетки (2 % ширины) растянуты
	if tx0 - xa > 0.01:
		_sign_quad(k, xa, y0, tx0, y1, z + 0.002, u0 + 0.01, v0 + 0.03, u0 + 0.012, v0 + 0.07, bgl)
		_sign_quad(k, tx0 + tw, y0, xb, y1, z + 0.002, u0 + 0.488, v0 + 0.03, u0 + 0.49, v0 + 0.07, bgl)
	if ty0 - y0 > 0.01:
		_sign_quad(k, tx0, y0, tx0 + tw, ty0, z + 0.002, u0 + 0.1, v0 + 0.007, u0 + 0.4, v0 + 0.009, bgl)
		_sign_quad(k, tx0, ty0 + th, tx0 + tw, y1, z + 0.002, u0 + 0.1, v0 + 0.091, u0 + 0.4, v0 + 0.093, bgl)

func _sign_quad(k: int, x0: float, y0: float, x1: float, y1: float, z: float, ua: float, va: float, ub: float, vb: float, col: Color) -> void:
	var b := shell
	var N := _eN[k]
	var R := _eR[k]
	var k0 := b.vv.size()
	var w2 := Vector2(float(L_SIGN), 0.0)
	var p0 := _fp(k, x0, y0, z)
	var p1 := _fp(k, x1, y0, z)
	var p2 := _fp(k, x1, y1, z)
	var p3 := _fp(k, x0, y1, z)
	w2.y = p0.y - _gy; b.vx(p0, N, R, Vector2(ua, vb), w2, col)
	w2.y = p1.y - _gy; b.vx(p1, N, R, Vector2(ub, vb), w2, col)
	w2.y = p2.y - _gy; b.vx(p2, N, R, Vector2(ub, va), w2, col)
	w2.y = p3.y - _gy; b.vx(p3, N, R, Vector2(ua, va), w2, col)
	b.quad_idx(k0, (p1 - p0).cross(p2 - p0).dot(N) > 0.0)

# ======================================================================
#   балкон
# ======================================================================
func _balcony(k: int, xc: float, w: float, yf: float, fh: float, top_floor: bool, st: Dictionary) -> void:
	var D: float = st.balc_d
	var hw := w * 0.5
	var x0 := xc - hw
	var x1 := xc + hw
	# плита
	_b = shell
	_mat(L_CONC)
	var sc := _grey(_rng.randf_range(0.78, 0.92))
	_fbox(k, x0, x1, yf - 0.16, yf, 0.0, D, sc, 32)
	var kind := 0
	var x := _rng.randf()
	if x < float(st.balc_glazed):
		kind = 2 if _rng.randf() < 0.72 else (3 if _rng.randf() < 0.5 else 4)
	elif _rng.randf() < float(st.balc_open):
		kind = 0
	else:
		kind = 1
	var ph := 1.0
	if kind == 0:
		# открытый: перила с прутьями
		_b = mid
		_mat(L_PAINT)
		var rc: Color = st.rail
		_fbox(k, x0, x1, yf + ph - 0.05, yf + ph, D - 0.05, D, rc, 0)
		_fbox(k, x0, x0 + 0.05, yf + ph - 0.05, yf + ph, 0.0, D - 0.05, rc, 0)
		_fbox(k, x1 - 0.05, x1, yf + ph - 0.05, yf + ph, 0.0, D - 0.05, rc, 0)
		_fbox(k, x0, x1, yf + 0.06, yf + 0.1, D - 0.04, D - 0.01, rc, 0)
		var nbar := int(w / 0.12)
		for i in range(1, nbar):
			var bx := x0 + w * i / nbar
			_fbox(k, bx - 0.008, bx + 0.008, yf, yf + ph - 0.05, D - 0.035, D - 0.02, rc, 4 | 8 | 32)
		var ns := int(D / 0.12)
		for i in range(1, ns):
			var bz := D * i / ns
			_fbox(k, x0 + 0.017, x0 + 0.033, yf, yf + ph - 0.05, bz - 0.008, bz + 0.008, rc, 4 | 8)
			_fbox(k, x1 - 0.033, x1 - 0.017, yf, yf + ph - 0.05, bz - 0.008, bz + 0.008, rc, 4 | 8)
		return
	# глухое ограждение
	var bp: Array = st.balc_par
	var pp: Array = bp[_rng.randi() % bp.size()]
	if kind == 4:
		pp = [L_PROFILE, _lin(METAL_PAL[_rng.randi() % METAL_PAL.size()])] if _rng.randf() < 0.6 else [L_CORRUG, _grey(0.9)]
	_b = shell
	_mat(int(pp[0]))
	var pc: Color = pp[1]
	_fbox(k, x0, x1, yf, yf + ph, D - 0.06, D, pc, 8 | 32)
	_fbox(k, x0, x0 + 0.06, yf, yf + ph, 0.0, D - 0.06, pc, 8 | 32 | 16)
	_fbox(k, x1 - 0.06, x1, yf, yf + ph, 0.0, D - 0.06, pc, 8 | 32 | 16)
	if kind == 1:
		# бывает: сушилка, тарелка
		if _rng.randf() < 0.06:
			_b = mid
			_dish(_fp(k, xc + hw * 0.5, yf + ph + 0.3, D + 0.05), _eN[k])
		return
	# застеклённый: рамы от ограждения до плиты сверху (на верхнем этаже — со своей крышей)
	var gy0 := yf + ph
	var gy1 := (yf + fh - 0.16) if not top_floor else (yf + 2.45)
	var wood := kind == 3
	var fcol := _lin(st.wood_col) if wood else _lin(Color(0.93, 0.93, 0.92))
	var fl := L_PAINT if wood else L_PVC
	var room := int(_pick([11, 10, 13, 0, 7]))
	var gz := D - 0.05
	_glass_free(_fp(k, x0 + 0.04, gy0, gz), _eR[k] * (w - 0.08), Vector3(0, gy1 - gy0, 0), _eN[k], room, F_LOGGIA, fcol, D)
	# бока
	var Rk := _eR[k]
	var Nk := _eN[k]
	_glass_free(_fp(k, x0 + 0.03, gy0, 0.02), Nk * (D - 0.07), Vector3(0, gy1 - gy0, 0), -Rk, room, F_ONE, fcol, w)
	_glass_free(_fp(k, x1 - 0.03, gy0, D - 0.05), -Nk * (D - 0.07), Vector3(0, gy1 - gy0, 0), Rk, room, F_ONE, fcol, w)
	_b = near
	for p: Array in frame_parts(F_LOGGIA, w - 0.08, gy1 - gy0, 0.0):
		_mat(fl)
		_fbox(k, x0 + 0.04 + float(p[0]), x0 + 0.04 + float(p[2]), gy0 + float(p[1]), gy0 + float(p[3]), gz - 0.02, gz + 0.05, fcol, 32)
	_mat(fl)
	_fbox(k, x0, x0 + 0.07, gy0, gy1, 0.0, D, fcol, 32)
	_fbox(k, x1 - 0.07, x1, gy0, gy1, 0.0, D, fcol, 32)
	if top_floor:
		_b = shell
		_mat(L_PROFILE)
		var rcl := _lin(METAL_PAL[_rng.randi() % METAL_PAL.size()])
		var a := _fp(k, x0 - 0.1, gy1 + 0.32, 0.0)
		var b := _fp(k, x1 + 0.1, gy1 + 0.32, 0.0)
		var c := _fp(k, x1 + 0.1, gy1 + 0.02, D + 0.15)
		var d := _fp(k, x0 - 0.1, gy1 + 0.02, D + 0.15)
		var nr := (Vector3.UP + _eN[k] * 0.3).normalized()
		_q1(a, b, c, d, nr, _eR[k], rcl)
		_q1(a, b, c, d, -nr, _eR[k], rcl * 0.5)
		_fbox(k, x0, x1, gy1, gy1 + 0.04, 0.0, D, _grey(0.5), 32)

## Спутниковая тарелка (в mid).
func _dish(c: Vector3, n: Vector3) -> void:
	_mat(L_PVC)
	var d := (n + Vector3.DOWN * 0.25).normalized()
	var e1 := d.cross(Vector3.UP).normalized()
	var e2 := d.cross(e1)
	var col := _grey(0.82)
	var r := 0.3
	var tip := c + d * 0.08
	for i in 10:
		var a0 := TAU * i / 10.0
		var a1 := TAU * (i + 1) / 10.0
		var p0 := c + (e1 * cos(a0) + e2 * sin(a0)) * r
		var p1 := c + (e1 * cos(a1) + e2 * sin(a1)) * r
		_tri(c - d * 0.06, p0, p1, d, e1, col)
		_tri(c - d * 0.06, p1, p0, -d, e1, col * 0.7)
	_tube(c - d * 0.06, c + d * 0.38 + e2 * 0.12, 0.012, 4, _grey(0.4))
	_tube(c - d * 0.1, c - d * 0.3 - n * 0.05, 0.02, 4, _grey(0.4))

# ======================================================================
#   пояса, карнизы, слив
# ======================================================================
## Куски отрезка [a, b] без интервалов cut ([[от, до], …]).
static func _cut_segments(a: float, b: float, cut: Array) -> Array:
	var segs: Array = [[a, b]]
	for c: Array in cut:
		var ca: float = c[0]
		var cb: float = c[1]
		var nxt: Array = []
		for sg: Array in segs:
			if cb <= float(sg[0]) or ca >= float(sg[1]):
				nxt.append(sg)
				continue
			if ca > float(sg[0]):
				nxt.append([sg[0], ca])
			if cb < float(sg[1]):
				nxt.append([cb, sg[1]])
		segs = nxt
	return segs

## Швы панелей на стороне k: горизонтальные на каждом перекрытии, вертикальные по краям панелей.
func _panel_joints(k: int, ya: float, yb: float, fh: float, F: int, holes: Array, xs: Array[float]) -> void:
	_b = shell
	_mat(L_DOOR)
	var L := _eL[k]
	for f in range(1, F + 1):
		var y := ya + f * fh
		if y > yb + 0.01:
			break
		var hw := 0.022 + 0.022 * _rng.randf()
		var cut: Array = []
		for h: Array in holes:
			if float(h[2]) < y + hw and float(h[3]) > y - hw:
				cut.append([float(h[0]) - 0.02, float(h[1]) + 0.02])
		var col := _joint_col()
		for sg: Array in _cut_segments(0.0, L, cut):
			if float(sg[1]) - float(sg[0]) > 0.05:
				_fq(k, float(sg[0]), float(sg[1]), y - hw, y + hw, 0.004, col)
	for x in xs:
		var hw := 0.02 + 0.018 * _rng.randf()
		var cut: Array = []
		for h: Array in holes:
			if float(h[0]) < x + hw and float(h[1]) > x - hw:
				cut.append([float(h[2]) - 0.02, float(h[3]) + 0.02])
		var col := _joint_col()
		for sg: Array in _cut_segments(ya, yb, cut):
			if float(sg[1]) - float(sg[0]) > 0.05:
				_fq(k, x - hw, x + hw, float(sg[0]), float(sg[1]), 0.005, col)

func _joint_col() -> Color:
	var x := _rng.randf()
	if x < 0.55:
		return _grey(_rng.randf_range(0.05, 0.09))        # старая тёмная мастика
	if x < 0.85:
		return _grey(_rng.randf_range(0.02, 0.04))        # свежая чёрная
	return _grey(_rng.randf_range(0.22, 0.32))            # серый герметик

## Брусок вдоль стороны k (концы заходят за углы на out — углы сходятся), с разрывами у проёмов.
func _ledge(k: int, y0: float, y1: float, out: float, col: Color, cut: Array) -> void:
	_b = shell
	var segs: Array = [[-out, _eL[k] + out]]
	for h: Array in cut:
		if float(h[3]) <= y0 or float(h[2]) >= y1:
			continue
		var a: float = float(h[0]) - 0.02
		var b: float = float(h[1]) + 0.02
		var nxt: Array = []
		for sg: Array in segs:
			if b <= float(sg[0]) or a >= float(sg[1]):
				nxt.append(sg)
				continue
			if a > float(sg[0]):
				nxt.append([sg[0], a])
			if b < float(sg[1]):
				nxt.append([b, sg[1]])
		segs = nxt
	for sg: Array in segs:
		if float(sg[1]) - float(sg[0]) > 0.02:
			_fbox(k, float(sg[0]), float(sg[1]), y0, y1, 0.0, out, col, 32)

func _cornice(P: PackedVector2Array, ytop: float, wl: int, wc: Color, st: Dictionary) -> void:
	_b = shell
	var n := P.size()
	var tiers := [[-0.42, -0.26, 0.1], [-0.26, -0.12, 0.24], [-0.12, 0.0, 0.38]]
	for k in n:
		if _eL[k] < 0.5:
			continue
		_mat(wl)
		for t: Array in tiers:
			_fbox(k, -float(t[2]), _eL[k] + float(t[2]), ytop + float(t[0]), ytop + float(t[1]), 0.0, float(t[2]), Color(wc.r * 0.96, wc.g * 0.96, wc.b * 0.96, 0.0), 32 | 4)
		_mat(L_ALU)
		_fbox(k, -0.4, _eL[k] + 0.4, ytop, ytop + 0.025, -0.3, 0.4, st.cap_col, 32 | 8)

# ======================================================================
#   крыши
# ======================================================================
func _flat_roof(P: PackedVector2Array, top: float, par: float, st: Dictionary, F: int, entr_edges: PackedInt32Array, entr_x: PackedFloat32Array, wl: int, wc: Color, has_cornice: bool) -> void:
	var n := P.size()
	var yr := top - par
	_b = shell
	_mat(L_BITUMEN)
	var tri := _triangulate(P)
	var rc: Color = st.rc if int(st.rl) == L_BITUMEN else _grey(0.9)
	for t in range(0, tri.size(), 3):
		var a := Vector3(P[tri[t]].x, yr, P[tri[t]].y)
		var b := Vector3(P[tri[t + 1]].x, yr, P[tri[t + 1]].y)
		var c := Vector3(P[tri[t + 2]].x, yr, P[tri[t + 2]].y)
		_tri(a, b, c, Vector3.UP, Vector3.RIGHT, rc)
		if (b - a).cross(c - a).dot(Vector3.UP) > 0.0:
			cfaces.push_back(a); cfaces.push_back(c); cfaces.push_back(b)
		else:
			cfaces.push_back(a); cfaces.push_back(b); cfaces.push_back(c)
	# парапет: внутренняя сторона и колпак (оцинковка)
	var pw := 0.25 if String(st.fam) in ["brick", "panel"] else 0.15
	for k in n:
		var L := _eL[k]
		if par > 0.05:
			_mat(wl)
			_q1(_fp(k, -pw, yr, -pw), _fp(k, L + pw, yr, -pw), _fp(k, L + pw, top, -pw), _fp(k, -pw, top, -pw), -_eN[k], -_eR[k], Color(wc.r * 0.85, wc.g * 0.85, wc.b * 0.85, 0.0))
		_mat(L_ALU)
		if not has_cornice:
			_fbox(k, -0.03, L + 0.03, top, top + 0.03, -pw - 0.03, 0.035, st.cap_col, 32 | 8)
		if not has_cornice:
			_fbox(k, -0.035, L + 0.035, top - 0.1, top + 0.03, 0.0, 0.035, st.cap_col, 32 | 4 | 1 | 2)
	if F < 2 and String(st.arch) in ["garage", "shop"]:
		return
	# машинные отделения лифтов (9 этажей и выше) и выходы на крышу над подъездами
	var area := absf(_area_signed(P))
	for j in entr_edges.size():
		var k := entr_edges[j]
		var x := entr_x[j]
		var depth := 4.2
		var p3 := _fp(k, x, yr, -depth)
		var c2 := Vector2(p3.x, p3.z)
		if not Geometry2D.is_point_in_polygon(c2, P):
			continue
		_b = shell
		var R := _eR[k]
		var Nn := _eN[k]
		if F >= 9:
			_mat(wl if String(st.fam) == "brick" else L_BRICK_SIL)
			var mc := wc if String(st.fam) == "brick" else _grey(0.95)
			_box(p3 + Vector3(0, 1.4, 0), R * 2.0, Vector3(0, 1.4, 0), Nn * 1.8, mc, 8)
			_mat(L_BITUMEN)
			_box(p3 + Vector3(0, 2.84, 0), R * 2.1, Vector3(0, 0.04, 0), Nn * 1.9, rc, 8)
			_mat(L_DOOR)
			var dp := p3 + Nn * 1.802 + Vector3(0, 1.0, 0)
			_q1(dp - R * 0.4 - Vector3(0, 1.0, 0), dp + R * 0.4 - Vector3(0, 1.0, 0), dp + R * 0.4 + Vector3(0, 1.0, 0), dp - R * 0.4 + Vector3(0, 1.0, 0), Nn, R, _lin(Color(0.3, 0.3, 0.31)))
		else:
			_mat(L_CONC)
			_box(p3 + Vector3(0, 0.45, 0), R * 0.55, Vector3(0, 0.45, 0), Nn * 0.55, _grey(0.85), 8)
			_mat(L_RUSTY)
			_box(p3 + Vector3(0, 0.92, 0), R * 0.6, Vector3(0, 0.02, 0), Nn * 0.6, _grey(1.0), 8)
	# вентшахты
	var nvent := clampi(int(area / 140.0), 0, 14) if String(st.arch) in ["khrush", "block9", "tower", "old", "small", "public", "office"] else 0
	var placed: Array[Vector2] = []
	var tries := 0
	var bb := Rect2(P[0], Vector2.ZERO)
	for q in P:
		bb = bb.expand(q)
	while placed.size() < nvent and tries < nvent * 12:
		tries += 1
		var c2 := Vector2(_rng.randf_range(bb.position.x, bb.end.x), _rng.randf_range(bb.position.y, bb.end.y))
		if not Geometry2D.is_point_in_polygon(c2, P):
			continue
		var ok := true
		for k in n:
			var q := Geometry2D.get_closest_point_to_segment(c2, P[k], P[(k + 1) % n])
			if q.distance_to(c2) < 1.6:
				ok = false
				break
		for o in placed:
			if o.distance_to(c2) < 3.0:
				ok = false
		if not ok:
			continue
		placed.append(c2)
		var hv := _rng.randf_range(0.7, 1.3)
		var ex := _eR[0] * _rng.randf_range(0.35, 0.7)
		var ez := _eN[0] * _rng.randf_range(0.25, 0.4)
		_b = shell
		_mat(wl if String(st.fam) == "brick" else L_CONC)
		_box(Vector3(c2.x, yr + hv * 0.5, c2.y), ex, Vector3(0, hv * 0.5, 0), ez, wc if String(st.fam) == "brick" else _grey(0.85), 8)
		_mat(L_CONC)
		_box(Vector3(c2.x, yr + hv + 0.04, c2.y), ex * 1.15 + ex.normalized() * 0.04, Vector3(0, 0.04, 0), ez * 1.2 + ez.normalized() * 0.04, _grey(0.8), 0)
	# антенны
	if String(st.arch) in ["khrush", "block9", "tower", "old", "small"]:
		var na := _rng.randi_range(0, 3)
		for i in na:
			var c2 := Vector2(_rng.randf_range(bb.position.x, bb.end.x), _rng.randf_range(bb.position.y, bb.end.y))
			if not Geometry2D.is_point_in_polygon(c2, P):
				continue
			_b = mid
			_mat(L_ALU)
			var hgt := _rng.randf_range(2.2, 3.6)
			var base := Vector3(c2.x, yr, c2.y)
			var gc := _grey(0.45)
			_tube(base, base + Vector3(0, hgt, 0), 0.025, 4, gc)
			var dirv := Vector3(cos(_rng.randf() * TAU), 0, sin(_rng.randf() * TAU))
			for j in _rng.randi_range(2, 4):
				var yy := hgt - 0.25 - j * 0.35
				var ll := _rng.randf_range(0.7, 1.6) * (1.0 - j * 0.12)
				_tube(base + Vector3(0, yy, 0) - dirv * ll * 0.5, base + Vector3(0, yy, 0) + dirv * ll * 0.5, 0.01, 3, gc)
			if _rng.randf() < 0.4:
				_dish(base + Vector3(0, 1.2, 0), Vector3(dirv.z, 0, -dirv.x))

## Скатная крыша: прямоугольник — двускатная или вальмовая; иначе — по выпуклым кускам шатром. false — не вышло.
func _pitched(P: PackedVector2Array, top: float, st: Dictionary, gy: float) -> bool:
	var pieces: Array = []
	if P.size() == 4:
		pieces.append(P)
	else:
		var dec := Geometry2D.decompose_polygon_in_convex(P)
		if dec.is_empty() or dec.size() > 4:
			return false
		for d in dec:
			pieces.append(d)
	var slope: float = st.slope
	var ov := 0.45 if String(st.roof) != "low" else 0.3
	var rl: int = st.rl
	var rc: Color = st.rc
	var gable := String(st.roof) == "gable" and P.size() == 4
	for piece: PackedVector2Array in pieces:
		var Q := piece
		if _area_signed(Q) < 0.0:
			Q = Q.duplicate()
			Q.reverse()
		if Q.size() == 4:
			_roof_quad(Q, top, slope, ov, rl, rc, gable, st)
		else:
			_roof_tent(Q, top, slope, ov, rl, rc, st)
	return true

func _roof_quad(Q: PackedVector2Array, top: float, slope: float, ov: float, rl: int, rc: Color, gable: bool, st: Dictionary) -> void:
	var e0 := (Q[1] - Q[0]).length()
	var e1 := (Q[2] - Q[1]).length()
	var A := Q[0]
	var B := Q[1]
	var C := Q[2]
	var D := Q[3]
	if e0 < e1:
		A = Q[1]; B = Q[2]; C = Q[3]; D = Q[0]
	# A-B и C-D — длинные стороны, конёк вдоль них
	var O := _offset(PackedVector2Array([A, B, C, D]), ov)
	var Ao := O[0]; var Bo := O[1]; var Co := O[2]; var Do := O[3]
	var m1 := (A + D) * 0.5
	var m2 := (B + C) * 0.5
	var short_len := ((D - A).length() + (C - B).length()) * 0.5
	var long_len := (m2 - m1).length()
	var tn := tan(slope)
	var rh := short_len * 0.5 * tn
	var ye := top - ov * tn
	var r1: Vector2
	var r2: Vector2
	var dirl := (m2 - m1) / maxf(long_len, 0.01)
	if gable:
		r1 = m1 - dirl * ov
		r2 = m2 + dirl * ov
	else:
		var inset := minf(short_len * 0.5, long_len * 0.45)
		r1 = m1 + dirl * inset
		r2 = m2 - dirl * inset
	var R1 := Vector3(r1.x, top + rh, r1.y)
	var R2 := Vector3(r2.x, top + rh, r2.y)
	var PA := Vector3(Ao.x, ye, Ao.y)
	var PB := Vector3(Bo.x, ye, Bo.y)
	var PC := Vector3(Co.x, ye, Co.y)
	var PD := Vector3(Do.x, ye, Do.y)
	_b = shell
	_mat(rl)
	var ea := (PB - PA).normalized()
	var ec := (PD - PC).normalized()
	var na := (R1 - PA).cross(ea).normalized()
	if na.y < 0.0:
		na = -na
	var nc := (R2 - PC).cross(ec).normalized()
	if nc.y < 0.0:
		nc = -nc
	var soff := Vector3(0, -0.1, 0)
	var sc := _lin(Color(0.30, 0.26, 0.22))
	if gable:
		# скаты продлеваем на свес у фронтонов: точки свеса уже в O
		_q1(PA, PB, R2, R1, na, ea, rc)
		_q1(PC, PD, R1, R2, nc, ec, rc)
		_mat(L_DOOR)
		_q1(PA + soff, PB + soff, R2 + soff, R1 + soff, -na, ea, sc)
		_q1(PC + soff, PD + soff, R1 + soff, R2 + soff, -nc, ec, sc)
		# фронтоны — стена
		_mat(int(st.wl))
		var wc: Color = st.wc
		var gm1 := Vector3(m1.x, top + rh - 0.12, m1.y)
		var gm2 := Vector3(m2.x, top + rh - 0.12, m2.y)
		var na2 := Vector3(A.x - D.x, 0, A.y - D.y).cross(Vector3.UP).normalized()
		var nb2 := Vector3(C.x - B.x, 0, C.y - B.y).cross(Vector3.UP).normalized()
		var ctr := Vector3((A.x + C.x) * 0.5, 0, (A.y + C.y) * 0.5)
		if na2.dot(Vector3(m1.x, 0, m1.y) - ctr) < 0.0:
			na2 = -na2
		if nb2.dot(Vector3(m2.x, 0, m2.y) - ctr) < 0.0:
			nb2 = -nb2
		_tri(Vector3(A.x, top, A.y), Vector3(D.x, top, D.y), gm1, na2, _tan(na2), wc)
		_tri(Vector3(B.x, top, B.y), Vector3(C.x, top, C.y), gm2, nb2, _tan(nb2), wc)
	else:
		_q1(PA, PB, R2, R1, na, ea, rc)
		_q1(PC, PD, R1, R2, nc, ec, rc)
		var eb := (PC - PB).normalized()
		var nb := (R2 - PB).cross(eb).normalized()
		if nb.y < 0.0:
			nb = -nb
		var ed := (PA - PD).normalized()
		var nd := (R1 - PD).cross(ed).normalized()
		if nd.y < 0.0:
			nd = -nd
		_tri(PB, PC, R2, nb, eb, rc * 0.97)
		_tri(PD, PA, R1, nd, ed, rc * 0.97)
		_mat(L_DOOR)
		_q1(PA + soff, PB + soff, R2 + soff, R1 + soff, -na, ea, sc)
		_q1(PC + soff, PD + soff, R1 + soff, R2 + soff, -nc, ec, sc)
		_tri(PB + soff, PC + soff, R2 + soff, -nb, eb, sc)
		_tri(PD + soff, PA + soff, R1 + soff, -nd, ed, sc)
	# столкновения скатов
	_coll_q(PA, PB, R2, R1, na)
	_coll_q(PC, PD, R1, R2, nc)
	# лобовая доска по свесу
	_mat(L_PAINT)
	var fcol := _lin(Color(0.86, 0.85, 0.82)) if _rng.randf() < 0.5 else _lin(Color(0.33, 0.24, 0.18))
	for pr in [[PA, PB], [PC, PD]] + ([] if gable else [[PB, PC], [PD, PA]]):
		var p0: Vector3 = pr[0]
		var p1: Vector3 = pr[1]
		var en := (p1 - p0).cross(Vector3.UP).normalized()
		var cc := Vector3((A.x + C.x) * 0.5, ye, (A.y + C.y) * 0.5)
		if en.dot((p0 + p1) * 0.5 - cc) < 0.0:
			en = -en
		_q1(p0 + Vector3(0, -0.18, 0), p1 + Vector3(0, -0.18, 0), p1, p0, en, (p1 - p0).normalized(), fcol)
	# жёлоб по длинным свесам
	_b = mid
	_mat(L_ALU)
	var gcol: Color = st.pipe_col
	for pr in [[PA, PB], [PC, PD]]:
		var p0: Vector3 = pr[0]
		var p1: Vector3 = pr[1]
		var en := (p1 - p0).cross(Vector3.UP).normalized()
		var cc := Vector3((A.x + C.x) * 0.5, ye, (A.y + C.y) * 0.5)
		if en.dot((p0 + p1) * 0.5 - cc) < 0.0:
			en = -en
		_tube(p0 + en * 0.07 + Vector3(0, -0.12, 0), p1 + en * 0.07 + Vector3(0, -0.12, 0), 0.065, 5, gcol)
	# дымоход у частного дома
	if String(st.arch) == "private" and _rng.randf() < 0.65:
		_b = shell
		_mat(L_BRICK_RED if _rng.randf() < 0.6 else int(st.wl))
		var cp := r1.lerp(r2, _rng.randf_range(0.2, 0.8)) + (Vector2(-dirl.y, dirl.x) * _rng.randf_range(-0.8, 0.8))
		_box(Vector3(cp.x, top + rh + 0.1, cp.y), Vector3(0.25, 0, 0), Vector3(0, 0.9, 0), Vector3(0, 0, 0.25), _grey(0.9), 8)
		_mat(L_CONC)
		_box(Vector3(cp.x, top + rh + 1.03, cp.y), Vector3(0.3, 0, 0), Vector3(0, 0.03, 0), Vector3(0, 0, 0.3), _grey(0.7), 0)

func _roof_tent(Q: PackedVector2Array, top: float, slope: float, ov: float, rl: int, rc: Color, st: Dictionary) -> void:
	var n := Q.size()
	var cen := Vector2.ZERO
	for q in Q:
		cen += q
	cen /= float(n)
	var rmin := INF
	for k in n:
		var q := Geometry2D.get_closest_point_to_segment(cen, Q[k], Q[(k + 1) % n])
		rmin = minf(rmin, q.distance_to(cen))
	var tn := tan(slope)
	var apex := Vector3(cen.x, top + rmin * tn, cen.y)
	var O := _offset(Q, ov)
	var ye := top - ov * tn
	_b = shell
	_mat(rl)
	var sc := _lin(Color(0.30, 0.26, 0.22))
	for k in n:
		var a := Vector3(O[k].x, ye, O[k].y)
		var b := Vector3(O[(k + 1) % n].x, ye, O[(k + 1) % n].y)
		var e := (b - a).normalized()
		var nn := (apex - a).cross(e).normalized()
		if nn.y < 0.0:
			nn = -nn
		_mat(rl)
		_tri(a, b, apex, nn, e, rc)
		_mat(L_DOOR)
		_tri(a + Vector3(0, -0.1, 0), b + Vector3(0, -0.1, 0), apex + Vector3(0, -0.1, 0), -nn, e, sc)
		cfaces.push_back(a); cfaces.push_back(apex); cfaces.push_back(b)

## Водосточные трубы: по выпуклым углам и по длинным стенам.
func _pipes(P: PackedVector2Array, top: float, st: Dictionary, gy: float, pitched: bool) -> void:
	var n := P.size()
	_b = mid
	_mat(int(st.pipe_l))
	var col: Color = st.pipe_col
	var ytop := top - (0.05 if pitched else 0.15)
	if pitched:
		ytop = top - float(0.45) * tan(float(st.slope)) - 0.15
	for k in n:
		var kp := (k - 1 + n) % n
		var L := _eL[k]
		if L < 5.0:
			continue
		# угол в начале стороны k (по обходу) — это правый край для смотрящего: x = L
		var cross := Vector2(_eR[kp].x, _eR[kp].z).cross(Vector2(_eR[k].x, _eR[k].z))
		var xs: Array[float] = []
		if cross < 0.0 and _eL[kp] >= 4.0:
			xs.append(L - 0.18)
		if L > 26.0 and not pitched:
			var nn := int(L / 22.0)
			for i in range(1, nn + 1):
				xs.append(L * i / (nn + 1))
		for x in xs:
			var a := _fp(k, x, ytop, 0.1)
			var b := _fp(k, x, gy + 0.35, 0.1)
			_tube(a, b, 0.055, 6, col)
			_tube(b, _fp(k, x, gy + 0.12, 0.34), 0.055, 6, col)
			_fbox(k, x - 0.11, x + 0.11, ytop, ytop + 0.24, 0.0, 0.22, col, 32)
			for yy in range(int(gy + 1.5), int(ytop), 2):
				_fbox(k, x - 0.07, x + 0.07, float(yy), float(yy) + 0.03, 0.0, 0.1, col * 0.8, 32)

# ======================================================================
#   выход
# ======================================================================
func result() -> Dictionary:
	var out := {}
	out["house_shell"] = shell.mesh(false)
	out["house_near"] = near.mesh(false)
	if mid != shell:
		out["house_mid"] = mid.mesh(false)
	out["house_glass"] = glass.mesh(true)
	out["tris_houses"] = shell.tris() + near.tris() + (mid.tris() if mid != shell else 0) + glass.tris()
	out["houses"] = count
	return out
