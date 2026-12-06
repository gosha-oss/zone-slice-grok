class_name Landmarks
extends Node3D
## Силуэт города: ориентиры, которые видно издалека. Простые формы, точные по месту и высоте.
## Места и высоты — карта OSM (собор 74 м, телевышка 196 м, Митницька труба 165 м, гиперболоидная башня 34 м),
## башни «Азота» — skyscraperpage (М-6 145/158 м, М-3а 85 м); места труб ТЭЦ и башен «Азота» — примерные.
## Строятся один раз при запуске и не зависят от квадратов города, поэтому видны с любого расстояния.
## Коробки этих зданий из данных города больше не строятся (replaces() вызывает ChunkBuilder).

## [x, z, радиус, мин. высота коробки] — коробки из данных города, вместо которых стоят модели.
const REPLACED := [
	[640.0, 87.0, 15.0, 30.0],       # собор (была коробка 74 м)
	[-1064.1, -2989.4, 10.0, 60.0],  # телевышка (была коробка 196 м)
	[3573.4, 125.9, 8.0, 60.0],      # Митницька труба (была коробка 165 м)
	[870.8, 5242.0, 10.0, 0.0],      # градирня ТЭЦ (была коробка цеха)
	[715.9, -1057.8, 6.0, 0.0],      # новогодняя ёлка на Соборной площади (в OSM — 12 вложенных «зданий»), лето — убрана 05.12
]

static func replaces(x: float, z: float, h: float) -> bool:
	if PilotBuildings.covers(x, z) or PilotBuildings.clears(x, z):
		return true
	for r: Array in REPLACED:
		if h >= float(r[3]) and Vector2(x - float(r[0]), z - float(r[1])).length() < float(r[2]):
			return true
	return false

## Сборщик геометрии одного материала.
class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var i := PackedInt32Array()

	## Треугольник; out — куда смотрит наружная сторона (порядок вершин выбирается сам).
	func tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
		var g := (b - a).cross(c - a)
		if g.length_squared() < 1e-10:
			return
		var nn := g.normalized()
		var k := v.size()
		if g.dot(out) > 0.0:
			v.append(a); v.append(c); v.append(b)
		else:
			v.append(a); v.append(b); v.append(c)
			nn = -nn
		n.append(nn); n.append(nn); n.append(nn)
		i.append(k); i.append(k + 1); i.append(k + 2)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
		tri(a, b, c, out)
		tri(a, c, d, out)

	## Балка квадратного сечения от a до b.
	func beam(a: Vector3, b: Vector3, w: float) -> void:
		var d := b - a
		if d.length() < 0.01:
			return
		var f := d.normalized()
		var up := Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT
		var s := f.cross(up).normalized() * w * 0.5
		var t := f.cross(s).normalized() * w * 0.5
		var c := [s + t, -s + t, -s - t, s - t]
		for q in 4:
			var p0: Vector3 = c[q]
			var p1: Vector3 = c[(q + 1) % 4]
			quad(a + p0, a + p1, b + p1, b + p0, p0 + p1)

	## Тело вращения: профиль — точки (радиус, высота) снизу вверх; гладкие нормали.
	func lathe(o: Vector3, prof: PackedVector2Array, seg: int, rot: float = 0.0) -> void:
		var m := prof.size()
		var pn := PackedVector2Array()
		pn.resize(m)
		for j in m:
			var a := prof[maxi(j - 1, 0)]
			var b := prof[mini(j + 1, m - 1)]
			var t := b - a
			pn[j] = Vector2(t.y, -t.x).normalized() if t.length() > 1e-5 else Vector2(1, 0)
		var base := v.size()
		for j in m:
			for s in seg + 1:
				var an := rot + TAU * float(s) / float(seg)
				var dir := Vector3(cos(an), 0.0, sin(an))
				v.append(o + dir * prof[j].x + Vector3(0, prof[j].y, 0))
				n.append((dir * pn[j].x + Vector3(0, pn[j].y, 0)).normalized())
		for j in m - 1:
			for s in seg:
				var a := base + j * (seg + 1) + s
				var b := a + seg + 1
				var pa := v[a]; var pb := v[b]; var pc := v[a + 1]
				var g := (pb - pa).cross(pc - pa)
				var out := n[a] + n[b + 1]
				if g.dot(out) > 0.0:
					for q: int in [a, a + 1, b, a + 1, b + 1, b]:
						i.append(q)
				else:
					for q: int in [a, b, a + 1, a + 1, b, b + 1]:
						i.append(q)

	## Призма по контуру (стены + плоская крыша).
	func prism(poly: PackedVector2Array, y0: float, y1: float) -> void:
		var area := 0.0
		for k in poly.size():
			var p := poly[k]; var q := poly[(k + 1) % poly.size()]
			area += p.x * q.y - q.x * p.y
		var sgn := 1.0 if area > 0.0 else -1.0
		for k in poly.size():
			var p := poly[k]; var q := poly[(k + 1) % poly.size()]
			var e := q - p
			var out := Vector3(e.y, 0, -e.x) * sgn
			quad(Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y), out)
		var tr := Geometry2D.triangulate_polygon(poly)
		for k in range(0, tr.size(), 3):
			var a := poly[tr[k]]; var b := poly[tr[k + 1]]; var c := poly[tr[k + 2]]
			tri(Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(c.x, y1, c.y), Vector3.UP)

var _geo := {}
var _mats := {}

func _g(key: String) -> Geo:
	if not _geo.has(key):
		_geo[key] = Geo.new()
	return _geo[key]

func _mat(key: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	match key:
		"plaster":
			m.albedo_color = Color(0.84, 0.82, 0.77); m.roughness = 0.92
		"plaster_trim":
			m.albedo_color = Color(0.72, 0.70, 0.66); m.roughness = 0.9
		"roof_green":
			m.albedo_color = Color(0.30, 0.40, 0.34); m.roughness = 0.6; m.metallic = 0.3
		"gold":
			m.albedo_color = Color(0.80, 0.62, 0.28); m.roughness = 0.28; m.metallic = 1.0
		"concrete":
			m.albedo_color = Color(0.58, 0.57, 0.54); m.roughness = 0.95
		"concrete_dark":
			m.albedo_color = Color(0.44, 0.43, 0.41); m.roughness = 0.95
		"paint_red":
			m.albedo_color = Color(0.58, 0.14, 0.11); m.roughness = 0.8
		"paint_white":
			m.albedo_color = Color(0.82, 0.81, 0.78); m.roughness = 0.8
		"steel":
			m.albedo_color = Color(0.40, 0.41, 0.42); m.roughness = 0.6; m.metallic = 0.5
		"steel_light":
			m.albedo_color = Color(0.66, 0.67, 0.66); m.roughness = 0.6; m.metallic = 0.3
		"cooling":
			m.albedo_color = Color(0.60, 0.59, 0.56); m.roughness = 0.95
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _ready() -> void:
	if not CityData.ok:
		return
	_cathedral()
	_shukhov()
	_tv_tower()
	_chimney(Vector2(3573.4, 125.9), 165.0, 5.6, 3.2, true)       # Митницька труба (котельня Митниці, OSM)
	_chimney(Vector2(1171.0, 5129.3), 180.0, 6.5, 3.6, true)      # ТЭЦ, труба №2 — 180 м (skyscraperpage); место по OSM, какая из двух — догадка
	_chimney(Vector2(1265.4, 4943.3), 120.0, 5.0, 3.0, false)     # ТЭЦ, вторая труба — высота догадка
	_cooling_tower(Vector2(870.8, 5242.0), 26.6, 60.0)            # градирня ТЭЦ, высота — догадка
	_prilling_tower(Vector2(1167.0, 5933.0))                       # «Азот», гранбашня цеха М-6 — место примерное (в пределах цеха)
	_m3a_towers(Vector2(374.0, 6072.0))                            # «Азот», башни цеха М-3а — место примерное
	_commit()

func _ground(x: float, z: float) -> float:
	return CityData.height_at(x, z)

func _commit() -> void:
	var all := ArrayMesh.new()
	for key: String in _geo:
		var g: Geo = _geo[key]
		if g.i.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		arr[Mesh.ARRAY_INDEX] = g.i
		all.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		all.surface_set_material(all.get_surface_count() - 1, _mat(key))
	var mi := MeshInstance3D.new()
	mi.name = "LandmarksMesh"
	mi.mesh = all
	mi.extra_cull_margin = 50.0
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = all.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _circle(r: float, y0: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0.0, y0), Vector2(r, y0), Vector2(r, y1), Vector2(0.0, y1)])

func _cross(top: Vector3, h: float, rot: float) -> void:
	var g := _g("gold")
	g.beam(top, top + Vector3(0, h, 0), 0.25)
	var dir := Vector3(cos(rot), 0, sin(rot))
	var c := top + Vector3(0, h * 0.68, 0)
	g.beam(c - dir * h * 0.28, c + dir * h * 0.28, 0.22)
	var c2 := top + Vector3(0, h * 0.86, 0)
	g.beam(c2 - dir * h * 0.14, c2 + dir * h * 0.14, 0.18)

## Купол-шлем: барабан → купол → шейка → маковка → крест.
func _dome(o: Vector3, r: float, drum_h: float, dome_h: float, rot: float, cross_h: float) -> float:
	var w := _g("plaster")
	w.lathe(o, PackedVector2Array([Vector2(r * 1.06, 0.0), Vector2(r * 1.06, 0.6), Vector2(r, 0.6), Vector2(r, drum_h), Vector2(r * 1.08, drum_h), Vector2(r * 1.08, drum_h + 0.5), Vector2(0.0, drum_h + 0.5)]), 24, rot)
	var g := _g("gold")
	var prof := PackedVector2Array()
	var y0 := drum_h + 0.5
	var steps := 9
	for k in steps + 1:
		var t := float(k) / float(steps)
		# шлем: чуть шире барабана внизу, сужается к верху
		var rr := r * 1.04 * sqrt(maxf(0.0, 1.0 - t * t)) * (1.0 + 0.08 * sin(t * PI))
		prof.append(Vector2(maxf(rr, r * 0.08), y0 + dome_h * t))
	prof.append(Vector2(0.0, y0 + dome_h))
	g.lathe(o, prof, 24, rot)
	var top := o + Vector3(0, y0 + dome_h, 0)
	g.lathe(top, PackedVector2Array([Vector2(r * 0.09, 0.0), Vector2(r * 0.09, r * 0.25), Vector2(r * 0.16, r * 0.32), Vector2(r * 0.12, r * 0.5), Vector2(0.0, r * 0.56)]), 12, rot)
	var ct := top + Vector3(0, r * 0.56, 0)
	_cross(ct, cross_h, rot)
	return ct.y + cross_h

## Свято-Михайловский собор: контур-крест из OSM, белые стены, золотые купола, верх креста — 74 м.
func _cathedral() -> void:
	var pts := [[613.3, 92.3], [620.4, 93.0], [619.7, 99.5], [634.0, 100.9], [633.2, 108.2], [642.1, 109.0], [651.0, 109.9], [651.7, 102.7], [663.1, 103.8], [666.0, 74.4], [654.7, 73.2], [655.4, 66.1], [637.6, 64.3], [636.9, 71.5], [622.7, 70.0], [621.9, 77.9], [614.8, 77.2]]
	var poly := PackedVector2Array()
	var gmin := 1e9
	var c := Vector2.ZERO
	for p: Array in pts:
		var q := Vector2(p[0], p[1])
		poly.append(q)
		c += q
		gmin = minf(gmin, _ground(q.x, q.y))
	c /= float(pts.size())
	var rot := atan2(0.7, 7.1)          # ось здания по длинной стене
	var ax := Vector2(cos(rot), sin(rot))
	var az := Vector2(-ax.y, ax.x)
	var y0 := gmin - 2.0
	var top_walls := gmin + 26.0
	_g("plaster").prism(poly, y0, top_walls)
	# карниз и парапет
	var inner := Geometry2D.offset_polygon(poly, -0.6)
	if not inner.is_empty():
		_g("plaster_trim").prism(inner[0], top_walls, top_walls + 1.4)
	# центральный купол: барабан подбираем так, чтобы верх креста был ровно 74 м (OSM)
	var r := 9.0
	var dome_h := 15.0
	var cross_h := 6.0
	var drum := 74.0 - (26.0 + 1.4 + 0.5 + dome_h + r * 0.56 + cross_h)
	var cc := Vector3(c.x, top_walls + 1.4, c.y)
	_dome(cc, r, drum, dome_h, rot, cross_h)
	# четыре угловых купола
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var off := ax * sx * 13.0 + az * sz * 11.5
			_dome(Vector3(c.x + off.x, top_walls + 1.4, c.y + off.y), 3.6, 8.0, 6.5, rot, 2.4)
	# четыре малых купола над концами креста
	for k in 4:
		var d := [ax * 22.0, -ax * 22.0, az * 19.0, -az * 19.0][k] as Vector2
		_dome(Vector3(c.x + d.x, top_walls + 1.4, c.y + d.y), 2.4, 3.5, 4.2, rot, 1.8)

## Гиперболоидная башня (1914): сетка прямых стержней, наверху бак.
func _shukhov() -> void:
	var c := Vector2(654.4, 856.6)
	var y := _ground(c.x, c.y)
	var o := Vector3(c.x, y, c.y)
	var g := _g("steel_light")
	var n := 24
	var h := 25.0
	var r0 := 6.6
	var r1 := 3.9
	var tw := deg_to_rad(52.0)
	for k in n:
		var a := TAU * float(k) / float(n)
		for sgn: float in [-1.0, 1.0]:
			var p0 := o + Vector3(cos(a) * r0, 0.0, sin(a) * r0)
			var p1 := o + Vector3(cos(a + sgn * tw) * r1, h, sin(a + sgn * tw) * r1)
			g.beam(p0, p1, 0.16)
	# кольца по высоте: радиус кольца берём по прямой стержня
	for ring in 7:
		var t := float(ring) / 6.0
		var a0 := 0.0
		var pa := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0).lerp(Vector3(cos(a0 + tw) * r1, h, sin(a0 + tw) * r1), t)
		var rr := Vector2(pa.x, pa.z).length()
		var yy := y + h * t
		for k in n:
			var a1 := TAU * float(k) / float(n)
			var a2 := TAU * float(k + 1) / float(n)
			g.beam(Vector3(c.x + cos(a1) * rr, yy, c.y + sin(a1) * rr), Vector3(c.x + cos(a2) * rr, yy, c.y + sin(a2) * rr), 0.12)
	# фундамент и бак
	_g("concrete").lathe(o + Vector3(0, -1.0, 0), _circle(r0 + 0.5, 0.0, 1.4), 24)
	var t0 := y + h
	_g("steel").lathe(Vector3(c.x, t0, c.y), PackedVector2Array([Vector2(0.0, 0.0), Vector2(4.6, 0.0), Vector2(4.6, 0.5), Vector2(4.4, 0.5), Vector2(4.4, 5.6), Vector2(4.7, 5.6), Vector2(4.7, 6.0), Vector2(1.0, 8.6), Vector2(0.0, 9.0)]), 24)

## Телевышка 196 м: решётчатая, квадратная, сужается; верх красно-белый, площадки.
func _tv_tower() -> void:
	var corners := [Vector2(-1072.2, -2991.0), Vector2(-1066.2, -2981.4), Vector2(-1056.0, -2987.8), Vector2(-1062.0, -2997.4)]
	var c := Vector2.ZERO
	for q: Vector2 in corners:
		c += q
	c /= 4.0
	var y := _ground(c.x, c.y)
	var H := 196.0
	var mast_from := 150.0
	var sections := 25
	var top_half := 1.2
	var base: Array[Vector2] = []
	for q: Vector2 in corners:
		base.append(q - c)
	var levels: Array[float] = []
	for s in sections + 1:
		levels.append(mast_from * float(s) / float(sections))
	var ring_at := func(hh: float) -> Array:
		# квадрат сужается от основания (12 м) к верху решётки (2.4 м), чуть выпукло внизу
		var t := hh / mast_from
		var k := lerpf(1.0, top_half / (base[0].length()), pow(t, 0.8))
		var out := []
		for b: Vector2 in base:
			out.append(Vector3(c.x + b.x * k, y + hh, c.y + b.y * k))
		return out
	for s in sections:
		var y0 := levels[s]
		var y1 := levels[s + 1]
		var a: Array = ring_at.call(y0)
		var b: Array = ring_at.call(y1)
		var key := "steel"
		if y0 >= mast_from - 54.0:
			key = "paint_red" if int((y0 - (mast_from - 54.0)) / 18.0) % 2 == 0 else "paint_white"
		var g := _g(key)
		for k in 4:
			var k2 := (k + 1) % 4
			g.beam(a[k], b[k], 0.5)
			g.beam(a[k], a[k2], 0.18)
			g.beam(a[k], b[k2], 0.14)
			g.beam(a[k2], b[k], 0.14)
		# площадки
		if s > 0 and s % 8 == 0:
			var pl := PackedVector2Array()
			for p: Vector3 in a:
				var d := Vector2(p.x - c.x, p.z - c.y)
				pl.append(Vector2(c.x, c.y) + d * 1.25)
			_g("steel").prism(pl, y0 - 0.15, y0 + 0.15)
	# мачта антенн 150 → 196
	var top: Array = ring_at.call(mast_from)
	_g("steel").prism(PackedVector2Array([Vector2(top[0].x, top[0].z), Vector2(top[1].x, top[1].z), Vector2(top[2].x, top[2].z), Vector2(top[3].x, top[3].z)]), y + mast_from - 0.2, y + mast_from + 0.2)
	var segs := 6
	for k in segs:
		var h0 := mast_from + (H - mast_from) * float(k) / float(segs)
		var h1 := mast_from + (H - mast_from) * float(k + 1) / float(segs)
		var key2 := "paint_red" if k % 2 == 0 else "paint_white"
		_g(key2).lathe(Vector3(c.x, y + h0, c.y), PackedVector2Array([Vector2(0.75 - 0.08 * k, 0.0), Vector2(0.72 - 0.08 * k, h1 - h0)]), 8)
	# основания ног
	for b: Vector2 in base:
		_g("concrete").lathe(Vector3(c.x + b.x, y - 0.5, c.y + b.y), _circle(1.2, 0.0, 1.3), 10)
	# служебный домик-будка у основания убран: в данных города он есть отдельным зданием

## Труба: бетон, верх красно-белыми полосами (если striped), площадка наверху.
func _chimney(c: Vector2, H: float, r0: float, r1: float, striped: bool) -> void:
	var y := _ground(c.x, c.y)
	var o := Vector3(c.x, y - 1.0, c.y)
	var band := H * 0.05
	var stripe_from := H * 0.62 if striped else H + 1.0
	var r_at := func(hh: float) -> float: return lerpf(r0, r1, clampf(hh / H, 0.0, 1.0))
	# низ — бетон одним куском
	_g("concrete").lathe(o, PackedVector2Array([Vector2(r0 + 0.3, 0.0), Vector2(r0 + 0.3, 1.5), Vector2(r_at.call(1.5), 1.5), Vector2(r_at.call(minf(stripe_from, H)), minf(stripe_from, H))]), 20)
	if striped:
		var hh := stripe_from
		var k := 0
		while hh < H - 0.01:
			var h2 := minf(hh + band, H)
			_g("paint_red" if k % 2 == 0 else "paint_white").lathe(o, PackedVector2Array([Vector2(r_at.call(hh), hh), Vector2(r_at.call(h2), h2)]), 20)
			hh = h2
			k += 1
	# оголовок и тёмный срез
	var rt: float = r_at.call(H)
	_g("concrete_dark").lathe(o + Vector3(0, H, 0), PackedVector2Array([Vector2(rt, 0.0), Vector2(rt + 0.25, 0.0), Vector2(rt + 0.25, 1.2), Vector2(rt - 0.3, 1.2), Vector2(rt - 0.3, -1.0)]), 20)
	# площадки обслуживания
	for f: float in [0.55, 0.85]:
		var ph := H * f
		var rr: float = r_at.call(ph)
		_g("steel").lathe(o + Vector3(0, ph, 0), PackedVector2Array([Vector2(rr, 0.0), Vector2(rr + 1.2, 0.0), Vector2(rr + 1.2, 0.25), Vector2(rr, 0.25)]), 20)

## Градирня: гиперболическая оболочка, открытая сверху, на опорах.
func _cooling_tower(c: Vector2, r_base: float, H: float) -> void:
	var y := _ground(c.x, c.y)
	var o := Vector3(c.x, y, c.y)
	var prof := PackedVector2Array()
	var waist := 0.72
	var rw := r_base * 0.64
	var rtop := r_base * 0.70
	for k in 13:
		var t := float(k) / 12.0
		var r := 0.0
		if t <= waist:
			var u := (waist - t) / waist
			r = rw + (r_base - rw) * u * u
		else:
			var u := (t - waist) / (1.0 - waist)
			r = rw + (rtop - rw) * u * u
		prof.append(Vector2(r, 4.0 + (H - 4.0) * t))
	_g("cooling").lathe(o, prof, 32)
	# опоры по низу
	for k in 24:
		var a := TAU * float(k) / 24.0
		var p := o + Vector3(cos(a), 0, sin(a)) * (r_base - 0.3)
		_g("concrete_dark").beam(p + Vector3(0, -0.5, 0), p + Vector3(0, 4.2, 0), 0.6)
	_g("concrete_dark").lathe(o + Vector3(0, 3.6, 0), PackedVector2Array([Vector2(r_base - 0.6, 0.0), Vector2(r_base + 0.2, 0.0), Vector2(r_base + 0.2, 0.6), Vector2(r_base - 0.6, 0.6)]), 32)

## «Азот», гранбашня цеха М-6: 145 м по крыше, 158 м по шпилю (skyscraperpage). Место — примерное.
func _prilling_tower(c: Vector2) -> void:
	var y := _ground(c.x, c.y)
	var o := Vector3(c.x, y - 1.0, c.y)
	_g("concrete").lathe(o, _circle(10.0, 0.0, 132.0), 28)
	# верхняя часть шире (грануляционная голова)
	_g("concrete_dark").lathe(o + Vector3(0, 132.0, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(11.4, 0.0), Vector2(11.4, 14.0), Vector2(0.0, 14.0)]), 28)
	_g("steel").lathe(o + Vector3(0, 146.0, 0), PackedVector2Array([Vector2(3.0, 0.0), Vector2(3.0, 4.0), Vector2(0.6, 4.0), Vector2(0.4, 13.0), Vector2(0.0, 13.0)]), 10)
	# шахта лифта сбоку
	var side := Vector2(c.x + 12.0, c.y)
	_g("concrete_dark").prism(PackedVector2Array([side + Vector2(-2.2, -2.2), side + Vector2(2.2, -2.2), side + Vector2(2.2, 2.2), side + Vector2(-2.2, 2.2)]), y - 1.0, y + 140.0)

## «Азот», цех М-3а: башни 85 м (бетонные цилиндры Ø12.9 м), 12-гранная часть Ø22.6 м на 46–71 м,
## вспомогательная башня 68 м (skyscraperpage). Расстановка и место — примерные.
func _m3a_towers(c: Vector2) -> void:
	var y := _ground(c.x, c.y)
	var o := Vector3(c.x, y - 1.0, c.y)
	_g("concrete").lathe(o, _circle(6.45, 0.0, 86.0), 24)
	_g("concrete_dark").lathe(o + Vector3(0, 47.0, 0), _circle(11.3, 0.0, 25.0), 12, PI / 12.0)
	var o2 := o + Vector3(15.0, 0, 0)
	_g("concrete").lathe(o2, _circle(6.45, 0.0, 86.0), 24)
	var o3 := o + Vector3(7.5, 0, 13.0)
	_g("concrete").lathe(o3, _circle(4.0, 0.0, 69.0), 16)
	# связи-галереи между башнями
	_g("steel").beam(o + Vector3(0, 60, 0), o2 + Vector3(0, 60, 0), 2.2)
	_g("steel").beam(o + Vector3(0, 80, 0), o2 + Vector3(0, 80, 0), 2.2)
