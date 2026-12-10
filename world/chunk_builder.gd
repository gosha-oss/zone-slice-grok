class_name ChunkBuilder
extends RefCounted
## Строит один квадрат города (256×256 м) из компактных данных: земля, дома, дороги, заборы.
## Работает в фоновом потоке. Ничего не знает про сцену.

const COVER_COLORS: Array[Color] = [
	Color(0.52, 0.51, 0.48),  # 0 земля
	Color(0.45, 0.52, 0.40),  # 1 трава, парк
	Color(0.33, 0.42, 0.31),  # 2 лес
	Color(0.27, 0.32, 0.35),  # 3 дно воды
	Color(0.72, 0.68, 0.55),  # 4 песок
	Color(0.56, 0.55, 0.52),  # 5 жилой двор
	Color(0.50, 0.49, 0.50),  # 6 промзона
	Color(0.58, 0.56, 0.44),  # 7 поле
	Color(0.45, 0.48, 0.43),  # 8 кладбище
	Color(0.57, 0.57, 0.57),  # 9 площадка, торговля
]
const BUILDING_COLORS: Array[Color] = [
	Color(0.78, 0.78, 0.78),  # 0 прочее
	Color(0.80, 0.77, 0.72),  # 1 частный дом
	Color(0.74, 0.75, 0.78),  # 2 многоэтажка
	Color(0.62, 0.63, 0.66),  # 3 завод, склад
	Color(0.60, 0.58, 0.56),  # 4 гараж, сарай
	Color(0.80, 0.74, 0.62),  # 5 школа, больница, власть
	Color(0.72, 0.70, 0.78),  # 6 магазин, офис
	Color(0.86, 0.80, 0.60),  # 7 церковь
]
const ROAD_COLORS: Array[Color] = [
	Color(0.21, 0.21, 0.22),  # 0 главная
	Color(0.23, 0.23, 0.24),  # 1 районная
	Color(0.26, 0.26, 0.27),  # 2 жилая улица
	Color(0.31, 0.31, 0.31),  # 3 проезд
	Color(0.46, 0.41, 0.34),  # 4 грунтовка
	Color(0.63, 0.61, 0.57),  # 5 тротуар, тропа
	Color(0.60, 0.60, 0.60),  # 6 пешеходная зона
	Color(0.30, 0.25, 0.22),  # 7 рельсы
]
const BARRIER_COLOR := Color(0.47, 0.46, 0.45)
const WATER_COLOR := Color(0.20, 0.30, 0.38)
const SKIRT := 1.6        # насколько борт дороги уходит вниз, м
const WALL_DOWN := 3.0    # насколько стены домов уходят под землю, м
const U := 0.0625         # единица координат в данных, м

const MARK_COLOR := Color(0.80, 0.80, 0.77)
const CURB_COLOR := Color(0.60, 0.60, 0.58)
const VERGE_COLOR := Color(0.44, 0.47, 0.40)

var v := PackedVector3Array()
var nrm := PackedVector3Array()
var col := PackedColorArray()
var idx := PackedInt32Array()
# разметка, люки, заплаты: отдельная сетка без столкновений и теней
var dv := PackedVector3Array()
var dc := PackedColorArray()
var di := PackedInt32Array()
# мелкие детали (столбики, прутья, перекладины): видны только вблизи, без теней и столкновений
var ev := PackedVector3Array()
var en := PackedVector3Array()
var ec := PackedColorArray()
var ei := PackedInt32Array()
var cv := PackedVector3Array()      # невидимые стенки для столкновений (сетка, прутья)
var _det := false                   # куда сейчас пишет _pq: в детали или в основную сетку
# свет: накладывается сложением, виден только ночью
var gv := PackedVector3Array()
var gc := PackedColorArray()
var gi := PackedInt32Array()
var lamps := PackedVector3Array()   # где висят лампы (для настоящих источников света рядом с игроком)
var rtrees: Array = []              # настоящие деревья в центре (RealTrees): [местная позиция, вид, высота, поворот]
# дома в центре (HouseBuilder): строятся конструктором после дорог (нужны улицы — витрины на них)
var _houses: Array = []
var _streets_main: Array[Vector4] = []
var _streets_all: Array[Vector4] = []
var _house_out := {}
var _ent_props: Array = []
# дороги квадрата (10.12): сначала читаются все, строятся после площадей — чтобы асфальтовые дорожки не налезали на плитку,
# а лавки и знаки вставали к своей дорожке и дороге
var _rlist: Array = []              # [точки, ширина, класс, флаги, покрытие]
var _tile_polys: Array = []         # [Rect2, PackedVector2Array] — плитка (дорожки и площадки)
var _marks := {}                    # клетки 2 м, где уже есть линии разметки из данных
var _curb_runs: Array = []
var _seg_grid := {}                 # клетка 16 м -> куски осей дорог [a, b, полуширина]
var _area_polys: Array = []         # [Rect2, многоугольник] — площадки после подтяжки к дорогам
# объёмная трава (10.12): где земля закрыта (дороги, бордюры, площадки, дома, вода) — травы нет
var _cover: Array = []              # многоугольники XZ
var _cover_cells := {}              # клетка 8 м -> номера многоугольников
const LAWN_TILE := 4                # кусок травы — 4×4 клетки рельефа (32 м)
const HOUSE_CELL := 64.0            # дома — кусками по 64 м: у каждого куска своя ступень (близко — подробно, далеко — коробка)
# живые изгороди в центре — объём из карточек листвы (шейдер листьев деревьев)
var hv := PackedVector3Array()
var hn := PackedVector3Array()
var hu := PackedVector2Array()
var hc := PackedColorArray()
var hi := PackedInt32Array()          # входы из данных (подъезд, дверь, магазин, гараж) у домов конструктора
var _hcf := PackedVector3Array()
var _ck := ""
var _cc := Vector2i.ZERO   # текущий квадрат (вершины внутри него — от его угла)
# текстуры: у каждой вершины UV = (номер слоя, способ), UV2 — координаты карточки (окно, дверь, панель)
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var eu := PackedVector2Array()
var eu2 := PackedVector2Array()
var _cur := Vector2(255, 0)
const M_PLAIN := 0      # просто цвет вершины
const M_TILE := 1       # плитка; цвет вершины × 2 — множитель (0.5 = как есть)
const M_TINT := 2       # серая плитка, цвет вершины — цвет краски по маске
const M_CARD := 3       # карточка целиком на четырёхугольник
const M_GROUND := 4     # земля: цвет вершины — веса травы, земли, песка, хвои
const M_CUT := 5        # плитка с вырезом (только в мелких деталях)
const M_UV := 6         # плитка по своим UV2 (в повторах картинки): панели по сетке панелей, кора по кругу; альфа цвета — побелка (0 = белое)
const M_ROAD := 7       # асфальт с разбитыми кусками: альфа цвета 0 — целый, 0.5 — разбитый кусок (трещины, крошка), 1 — яма
const M_PATH := 8       # плитка вдоль дорожки: UV2 — метры вдоль и поперёк (ряды плитки по направлению дорожки)

## Доля разбитых кусков дороги по классу (решение 05.12): жилые 5–10 %, дворы и проезды 15–25 %.
const DMG_RANGE := {2: Vector2(0.05, 0.10), 3: Vector2(0.15, 0.25)}
const DMG_CELL := 18.0     # длина «куска» разбитой дороги, м (клетка по миру — одинаково на стыках квадратов)
const DMG_ZONE := 120.0    # на сколько метров держится одна доля разбитости (улица то лучше, то хуже)

## Детерминированный «случай» по целым координатам: 0..1.
static func _rnd(ix: int, iz: int, salt: int) -> float:
	var h := (ix * 73856093) ^ (iz * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0
## Веса земли по типу покрытия: трава, вытоптанная земля, песок, хвоя.
const GROUND_W: Array[Color] = [
	Color(0.35, 0.65, 0.0, 0.0),   # 0 земля
	Color(0.90, 0.10, 0.0, 0.0),   # 1 трава, парк
	Color(0.30, 0.20, 0.0, 0.50),  # 2 лес
	Color(0.0, 0.35, 0.65, 0.0),   # 3 дно воды
	Color(0.0, 0.05, 0.95, 0.0),   # 4 песок
	Color(0.70, 0.30, 0.0, 0.0),   # 5 жилой двор
	Color(0.20, 0.75, 0.05, 0.0),  # 6 промзона
	Color(0.80, 0.20, 0.0, 0.0),   # 7 поле
	Color(0.60, 0.30, 0.0, 0.10),  # 8 кладбище
	Color(0.30, 0.70, 0.0, 0.0),   # 9 площадка, торговля
]

## Только сетка из накопленного (для коробок дальней ступени домов).
func _only_mesh() -> ArrayMesh:
	_sync()
	if idx.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

static func build(c: Vector2i, with_shape: bool) -> Dictionary:
	var b := ChunkBuilder.new()
	return b._build(c, with_shape)

static var prof := false
static var debug_xz := Vector2(1e9, 1e9)
var _pt := 0
func _pp(what: String) -> void:
	if prof:
		var t := Time.get_ticks_usec()
		print("[prof] %s %.0f мс" % [what, (t - _pt) / 1000.0])
		_pt = t

func _build(c: Vector2i, with_shape: bool) -> Dictionary:
	_pt = Time.get_ticks_usec()
	var D := CityData
	_ck = "%d_%d" % [c.x, c.y]
	_cc = c
	_clip = PilotBuildings.chunk_touches(c)
	_org = CityData.chunk_origin(c)
	_terrain(c)
	var rec := D.chunk_record(c)
	var water: ArrayMesh = null
	if rec.y > 0:
		water = _features(rec.x)
	_pp("данные")
	for q: Array in D.local_props.get(_ck, []):
		var lp := Vector3(q[1], q[3], q[2])
		if not (_clip and _cleared(lp)):
			_prop(int(q[0]), lp, q[4], int(q[5]))
	if _clip:
		for q: Array in PilotBuildings.props_for_chunk(c):
			_prop(int(q[0]), Vector3(q[1], q[3], q[2]), q[4], int(q[5]))
	# дома центра — конструктором (после дорог и предметов: улицы — для витрин, точки входов — для дверей)
	# 10.12: дома собираются кусками по 64 м (HOUSE_CELL) — у каждого куска две ступени: вблизи дом конструктора
	# (стены с проёмами, рамы, балконы, стёкла с комнатами), вдали — простая коробка с картинкой окон.
	# Ступень выбирает Godot по расстоянию до куска (city_streamer: house_lod).
	if not _houses.is_empty():
		var hb_all := HouseBuilder.new(_org)
		hb_all.ent_props = _ent_props
		hb_all.assign_props(_houses)
		var groups := {}
		for hi_ in _houses.size():
			var poly: PackedVector2Array = _houses[hi_][0]
			var cxz := Vector2.ZERO
			for q in poly:
				cxz += q
			cxz /= maxf(1.0, poly.size())
			var key := Vector2i(int(floor(cxz.x / HOUSE_CELL)), int(floor(cxz.y / HOUSE_CELL)))
			if not groups.has(key):
				groups[key] = []
			groups[key].append(hi_)
		var cells := []
		var tris_h := 0
		var n_h := 0
		for key: Vector2i in groups:
			var hb := HouseBuilder.new(_org)
			hb.streets_main = _streets_main
			hb.streets_all = _streets_all
			hb.ent_props = _ent_props
			var po := {-1: []}
			var li := 0
			for hi_: int in groups[key]:
				if hb_all._props_of.has(hi_):
					po[li] = hb_all._props_of[hi_]
				li += 1
			hb._props_of = po
			var box := ChunkBuilder.new()
			box._cc = _cc
			box._org = _org
			var top := 0.0
			for hi_: int in groups[key]:
				var h: Array = _houses[hi_]
				hb.add(h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8], h[9], h[10], h[11])
				box._building(h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8], h[9], h[10], h[11])
				top = maxf(top, float(h[1]) + float(h[2]))
			var r := hb.result()
			r["house_box"] = box._only_mesh()
			r["center"] = Vector3((key.x + 0.5) * HOUSE_CELL, top * 0.5, (key.y + 0.5) * HOUSE_CELL)
			tris_h += int(r["tris_houses"])
			n_h += int(r["houses"])
			cells.append(r)
			_hcf.append_array(hb.cfaces)
			# фонари над подъездами: пятно света на крыльце и место для настоящего источника ночью
			for q in hb.lamps:
				lamps.push_back(q)
				_glow_pool(Vector3(q.x, q.y - 2.2, q.z) + Vector3(0.0, 0.05, 0.0), 3.0, Color(1.0, 0.80, 0.52) * 0.28)
		_house_out = {"house_cells": cells, "tris_houses": tris_h, "houses": n_h}
	_sync()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for q: Array in D.local_decals.get(_ck, []):
		if _clip and _cleared(Vector3(q[1], 0.0, q[2])):
			continue
		_decal(int(q[0]), Vector3(q[1], q[3], q[2]), q[4], q[5], q[6], q[7])
	var out := {"mesh": mesh, "water": water, "tris": (idx.size() + di.size()) / 3, "decals": null}
	if not dv.is_empty():
		var dn := PackedVector3Array()
		dn.resize(dv.size())
		dn.fill(Vector3.UP)
		var da := []
		da.resize(Mesh.ARRAY_MAX)
		da[Mesh.ARRAY_VERTEX] = dv
		da[Mesh.ARRAY_NORMAL] = dn
		da[Mesh.ARRAY_COLOR] = dc
		da[Mesh.ARRAY_INDEX] = di
		var dm := ArrayMesh.new()
		dm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, da)
		out["decals"] = dm
	if not gv.is_empty():
		var ga := []
		ga.resize(Mesh.ARRAY_MAX)
		ga[Mesh.ARRAY_VERTEX] = gv
		ga[Mesh.ARRAY_COLOR] = gc
		ga[Mesh.ARRAY_INDEX] = gi
		var gm := ArrayMesh.new()
		gm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ga)
		out["glow"] = gm
		out["lamps"] = lamps
	if not ev.is_empty():
		var ea := []
		ea.resize(Mesh.ARRAY_MAX)
		ea[Mesh.ARRAY_VERTEX] = ev
		ea[Mesh.ARRAY_NORMAL] = en
		ea[Mesh.ARRAY_COLOR] = ec
		ea[Mesh.ARRAY_TEX_UV] = eu
		ea[Mesh.ARRAY_TEX_UV2] = eu2
		ea[Mesh.ARRAY_INDEX] = ei
		var em := ArrayMesh.new()
		em.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ea)
		out["detail"] = em
		out["tris_detail"] = ei.size() / 3
	if not rtrees.is_empty():
		out["rtrees"] = rtrees
	_pp("до травы")
	var lawn := _lawn()
	_pp("трава")
	if not lawn.is_empty():
		out["lawn"] = lawn
	if not hi.is_empty():
		var ha := []
		ha.resize(Mesh.ARRAY_MAX)
		ha[Mesh.ARRAY_VERTEX] = hv
		ha[Mesh.ARRAY_NORMAL] = hn
		ha[Mesh.ARRAY_TEX_UV] = hu
		ha[Mesh.ARRAY_TEX_UV2] = hu
		ha[Mesh.ARRAY_COLOR] = hc
		ha[Mesh.ARRAY_INDEX] = hi
		var hm := ArrayMesh.new()
		hm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ha)
		out["hedge"] = hm
	for key: String in _house_out:
		out[key] = _house_out[key]
	if _house_out.has("tris_houses"):
		out["tris"] = int(out["tris"]) + int(_house_out["tris_houses"])
	cv.append_array(_hcf)
	out["cfaces"] = cv
	if with_shape:
		out["shape"] = make_shape(mesh, cv)
	return out

## Форма для столкновений: видимая сетка плюс невидимые стенки.
static func make_shape(mesh: ArrayMesh, extra: PackedVector3Array) -> Shape3D:
	if extra.is_empty():
		return mesh.create_trimesh_shape()
	var faces := mesh.get_faces()
	faces.append_array(extra)
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	return sh

# ---------- площади пилота ----------
## Квадрат задевает площадь пилота: внутри неё свои дорожки, газоны и фонари не строим (там модель).
var _clip := false
var _org := Vector3.ZERO

func _cleared(local: Vector3) -> bool:
	return PilotBuildings.clears(_org.x + local.x, _org.z + local.z)

## Осевая разметка в центре: жилые улицы шириной от 6.5 м (две полосы) без своей линии в данных получают
## прерывистую ось. Не рисуется на перекрёстках (внутри другой проезжей части) и там, где линия уже есть.
func _center_lines() -> void:
	for ri in _rlist.size():
		var r: Array = _rlist[ri]
		if int(r[2]) != 2 or float(r[1]) < 6.5 or int(r[4]) != 0:
			continue
		var pts: PackedVector3Array = r[0]
		var mid := pts[pts.size() / 2]
		if not HouseBuilder.in_region(_org.x + mid.x, _org.z + mid.z):
			continue
		var rmn := Vector2(pts[0].x, pts[0].z)
		var rmx := rmn
		for q in pts:
			rmn = rmn.min(Vector2(q.x, q.z)); rmx = rmx.max(Vector2(q.x, q.z))
		var cand := []      # чужие проезжие части рядом: [a, b, (полуширина + 1.5)²]
		for oj in _rlist.size():
			var o: Array = _rlist[oj]
			var oc: int = o[2]
			if oj == ri or oc > 4 or oc == 7:
				continue
			var op: PackedVector3Array = o[0]
			var ohw := float(o[1]) * 0.5 + 1.5
			for k in op.size() - 1:
				var a := Vector2(op[k].x, op[k].z)
				var b := Vector2(op[k + 1].x, op[k + 1].z)
				if Rect2(rmn, rmx - rmn).grow(ohw).intersects(Rect2(a.min(b), (a - b).abs())):
					cand.append([a, b, ohw * ohw])
		var keep := func(q: Vector2) -> bool:
			var key := Vector2i(int(floor(q.x / 2.0)), int(floor(q.y / 2.0)))
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					if _marks.has(key + Vector2i(dx, dz)):
						return false
			for cs: Array in cand:
				var a: Vector2 = cs[0]
				var ab: Vector2 = (cs[1] as Vector2) - a
				var l2 := ab.length_squared()
				if l2 < 0.0001:
					continue
				var t := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
				if q.distance_squared_to(a + ab * t) < float(cs[2]):
					return false
			return true
		var lifted := PackedVector3Array()
		for q in pts:
			lifted.append(q + Vector3(0.0, 0.02, 0.0))
		for run: PackedVector3Array in _runs_where(lifted, keep):
			if Vector2(run[run.size() - 1].x - run[0].x, run[run.size() - 1].z - run[0].z).length() > 6.0:
				_line(run, 0.12, 1, int(mid.x * 7.0) + int(mid.z * 13.0))

# ---------- объёмная трава ----------
func _add_cover(poly: PackedVector2Array) -> void:
	if poly.size() < 3:
		return
	var id := _cover.size()
	_cover.append(poly)
	var r := _rect_of(poly)
	var C := CityData.CELL
	for gi in range(int(floor(r.position.x / C)), int(floor(r.end.x / C)) + 1):
		for gj in range(int(floor(r.position.y / C)), int(floor(r.end.y / C)) + 1):
			var key := Vector2i(gi, gj)
			if not _cover_cells.has(key):
				_cover_cells[key] = PackedInt32Array()
			(_cover_cells[key] as PackedInt32Array).append(id)

## Кусок клетки без покрытий. Если покрытие лежит внутри куска целиком (дыра), кусок делится на 4 и так до 1 м.
func _open_parts(sq: PackedVector2Array, ids: PackedInt32Array, depth: int) -> Array:
	var parts: Array = [sq]
	for id in ids:
		var cp: PackedVector2Array = _cover[id]
		var nxt: Array = []
		for pc: PackedVector2Array in parts:
			var res := Geometry2D.clip_polygons(pc, cp)
			var hole := false
			for q: PackedVector2Array in res:
				if Geometry2D.is_polygon_clockwise(q):
					hole = true
			if not hole:
				nxt.append_array(res)
				continue
			if depth >= 3:
				continue      # дыра в куске меньше метра — кусок без травы
			var r := _rect_of(pc)
			var h := r.size * 0.5
			for qx in 2:
				for qz in 2:
					var sub := PackedVector2Array([r.position + Vector2(qx * h.x, qz * h.y), r.position + Vector2((qx + 1) * h.x, qz * h.y),
						r.position + Vector2((qx + 1) * h.x, (qz + 1) * h.y), r.position + Vector2(qx * h.x, (qz + 1) * h.y)])
					for sp: PackedVector2Array in Geometry2D.intersect_polygons(sub, pc):
						if not Geometry2D.is_polygon_clockwise(sp):
							nxt.append_array(_open_parts(sp, PackedInt32Array([id]), depth + 1))
		parts = nxt
		if parts.is_empty():
			break
	return parts

## Трава слоями поверх земли: по кускам 32 м — сетка той же формы, что земля (те же треугольники рельефа),
## без мест под дорогами, площадками, домами. Цвет вершины — веса земли (сколько здесь травы).
func _lawn() -> Array:
	var D := CityData
	var C := D.CELL
	var i0 := _cc.x * D.CPC
	var j0 := _cc.y * D.CPC
	var tiles := []
	for tj in range(0, D.CPC, LAWN_TILE):
		for ti in range(0, D.CPC, LAWN_TILE):
			var lv := PackedVector3Array()
			var lc := PackedColorArray()
			var li := PackedInt32Array()
			for j in range(tj, tj + LAWN_TILE):
				for i in range(ti, ti + LAWN_TILE):
					var w00: Color = GROUND_W[mini(D.cover_at_cell(i0 + i, j0 + j), GROUND_W.size() - 1)]
					var w10: Color = GROUND_W[mini(D.cover_at_cell(i0 + i + 1, j0 + j), GROUND_W.size() - 1)]
					var w01: Color = GROUND_W[mini(D.cover_at_cell(i0 + i, j0 + j + 1), GROUND_W.size() - 1)]
					var w11: Color = GROUND_W[mini(D.cover_at_cell(i0 + i + 1, j0 + j + 1), GROUND_W.size() - 1)]
					if maxf(maxf(w00.r, w10.r), maxf(w01.r, w11.r)) < 0.3:
						continue
					var x0 := i * C
					var z0 := j * C
					var sq := PackedVector2Array([Vector2(x0, z0), Vector2(x0 + C, z0), Vector2(x0 + C, z0 + C), Vector2(x0, z0 + C)])
					# квадрат режется по диагонали рельефа (как треугольники земли), чтобы трава лежала ровно на них
					var tris := [PackedVector2Array([sq[0], sq[1], sq[3]]), PackedVector2Array([sq[1], sq[2], sq[3]])]
					var ids: PackedInt32Array = _cover_cells.get(Vector2i(i, j), PackedInt32Array())
					var dbg := prof and Vector2(_org.x + x0 + 4.0, _org.z + z0 + 4.0).distance_to(debug_xz) < 12.0
					if dbg:
						for id in ids:
							print("[lawn] клетка ", Vector2i(i, j), " покрытие ", id, " ", _cover[id])
					for tr: PackedVector2Array in tris:
						if dbg:
							for pc: PackedVector2Array in _open_parts(tr, ids, 0):
								print("[lawn]   кусок ", pc, " треуг ", Geometry2D.triangulate_polygon(pc).size() / 3)
						for pc: PackedVector2Array in _open_parts(tr, ids, 0):
							if _clip:
								var cc := Vector2.ZERO
								for q in pc:
									cc += q
								cc /= pc.size()
								if _cleared(Vector3(cc.x, 0.0, cc.y)):
									continue
							var tri := Geometry2D.triangulate_polygon(pc)
							if tri.is_empty():
								continue
							var b0 := lv.size()
							for q in pc:
								var fx := (q.x - x0) / C
								var fz := (q.y - z0) / C
								lv.push_back(Vector3(q.x, D.height_at(_org.x + q.x, _org.z + q.y) + 0.004, q.y))
								var wc: Color
								if fx + fz <= 1.0:
									wc = w00 + (w10 - w00) * fx + (w01 - w00) * fz
								else:
									wc = w11 + (w01 - w11) * (1.0 - fx) + (w10 - w11) * (1.0 - fz)
								lc.push_back(wc)
							for t in range(0, tri.size(), 3):
								var a := pc[tri[t]]
								var b := pc[tri[t + 1]]
								var d := pc[tri[t + 2]]
								if (b.x - a.x) * (d.y - a.y) - (b.y - a.y) * (d.x - a.x) > 0.0:
									li.push_back(b0 + tri[t]); li.push_back(b0 + tri[t + 1]); li.push_back(b0 + tri[t + 2])
								else:
									li.push_back(b0 + tri[t]); li.push_back(b0 + tri[t + 2]); li.push_back(b0 + tri[t + 1])
			if li.is_empty():
				continue
			var ln := PackedVector3Array()
			ln.resize(lv.size())
			ln.fill(Vector3.UP)
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = lv
			arr[Mesh.ARRAY_NORMAL] = ln
			arr[Mesh.ARRAY_COLOR] = lc
			arr[Mesh.ARRAY_INDEX] = li
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			tiles.append([Vector2((ti + LAWN_TILE * 0.5) * C, (tj + LAWN_TILE * 0.5) * C), m])
	return tiles

## Куски осей дорог (без рельсов) в прямоугольнике: [a, b, полуширина] (a, b — точки с высотой).
func _segs_near(rc: Rect2) -> Array:
	var out := []
	for r: Array in _rlist:
		if int(r[2]) == 7:
			continue
		var pts: PackedVector3Array = r[0]
		var hw := float(r[1]) * 0.5
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			if rc.intersects(Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(b.x - a.x), absf(b.z - a.z))).grow(hw)):
				out.append([a, b, hw])
	return out

## Высота площади (стоянки, площадки) в точке: у дорог — по их полотну (стоянка между проезжими частями лежит
## вровень с ними, а не на земле метром ниже), вдали от дорог — по земле. Ниже земли не опускается.
func _area_y(q: Vector2, segs: Array, org: Vector3) -> float:
	var ty := CityData.height_at(org.x + q.x, org.z + q.y)
	var sw := 1.0 / 144.0
	var sy := ty * sw
	for sg: Array in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var l2 := ab.length_squared()
		var t := 0.0 if l2 < 0.0001 else clampf((q - Vector2(a.x, a.z)).dot(ab) / l2, 0.0, 1.0)
		var c := a.lerp(b, t)
		var d := maxf(q.distance_to(Vector2(c.x, c.z)) - float(sg[2]), 0.5)
		if d > 20.0:
			continue
		var w := 1.0 / (d * d)
		sw += w
		sy += c.y * w
	return maxf(ty + 0.06, sy / sw - 0.02)

## Дорога, до края которой от q щель 0.1–maxd м (самая широкая щель): [щель, единичный вектор от оси к q] или [].
func _gap_road(q: Vector2, maxd: float) -> Array:
	var best := []
	for r: Array in _rlist:
		if int(r[2]) == 7:
			continue
		var pts: PackedVector3Array = r[0]
		var hw := float(r[1]) * 0.5
		var rd := 1e9
		var rs := Vector2.ZERO
		for k in pts.size() - 1:
			var a := Vector2(pts[k].x, pts[k].z)
			var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			var ab := b - a
			var l2 := ab.length_squared()
			if l2 < 0.0001:
				continue
			var c := a + ab * clampf((q - a).dot(ab) / l2, 0.0, 1.0)
			var d := q.distance_to(c) - hw
			if d < rd:
				rd = d
				rs = (q - c).normalized() if q.distance_to(c) > 0.05 else Vector2(-ab.y, ab.x).normalized()
		if rd > 0.1 and rd < maxd and (best.is_empty() or rd > float(best[0])):
			best = [rd, rs]
	return best

## Ближняя дорога к точке q: kind 0 — проезжая часть (классы 0–4), 1 — дорожка (5, 6, плитка).
## Ответ: [расстояние до оси, точка на оси, единичный вектор от оси к q, полуширина, класс] или [] если дальше maxd.
func _nearest_road(q: Vector2, kind: int, maxd: float, outside_only := false) -> Array:
	var best := []
	var bd := maxd
	for r: Array in _rlist:
		var cls: int = r[2]
		if cls == 7:
			continue
		var foot := cls >= 5 or _is_tile_road(cls, int(r[4]))
		if (kind == 0 and foot) or (kind == 1 and not foot):   # 2 — любая
			continue
		var pts: PackedVector3Array = r[0]
		var hw := float(r[1]) * 0.5
		for k in pts.size() - 1:
			var a := Vector2(pts[k].x, pts[k].z)
			var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			var ab := b - a
			var l2 := ab.length_squared()
			if l2 < 0.0001:
				continue
			var t := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
			var c := a + ab * t
			var d := q.distance_to(c) - hw
			if outside_only and d <= 0.0:
				continue
			if d < bd:
				bd = d
				var sd := q - c
				if sd.length() < 0.05:
					sd = Vector2(-ab.y, ab.x)
				best = [d, pts[k].lerp(pts[k + 1], t), sd.normalized(), hw, cls]
	return best

static func _is_tile_road(cls: int, surf: int) -> bool:
	return cls != 7 and (surf == 1 or surf == 2 or (cls == 6 and surf != 3 and surf != 0))

static func _rect_of(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	return r

## Плиточная дорожка — в список плитки: по куску на каждый отрезок.
func _add_tile_poly(pts: PackedVector3Array, width: float) -> void:
	var hw := width * 0.5
	for k in pts.size() - 1:
		var a := Vector2(pts[k].x, pts[k].z)
		var b := Vector2(pts[k + 1].x, pts[k + 1].z)
		var d := b - a
		if d.length_squared() < 0.0001:
			continue
		d = d.normalized()
		var nn := Vector2(-d.y, d.x) * hw
		var q := PackedVector2Array([a - d * 0.3 + nn, b + d * 0.3 + nn, b + d * 0.3 - nn, a - d * 0.3 - nn])
		_tile_polys.append([_rect_of(q), q])

func _on_tile(q: Vector2) -> bool:
	for tp: Array in _tile_polys:
		var r: Rect2 = tp[0]
		if r.has_point(q) and Geometry2D.is_point_in_polygon(q, tp[1]):
			return true
	return false

## Куски линии вне плитки (шаг 0.5 м): асфальтовая дорожка обрывается у края плиточной, а не лежит на ней.
func _runs_off_tiles(pts: PackedVector3Array) -> Array:
	return _runs_where(pts, func(q: Vector2) -> bool: return not _on_tile(q))

## Куски ломаной (шаг 0.5 м), где keep(точка) — истина; прямые участки прорежены.
func _runs_where(pts: PackedVector3Array, keep: Callable) -> Array:
	var runs := []
	var cur := PackedVector3Array()
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z).length()
		var ns := maxi(1, int(ceil(seg / 0.5)))
		for i in ns + 1:
			if i == 0 and k > 0:
				continue
			var q := a.lerp(b, float(i) / ns)
			if not keep.call(Vector2(q.x, q.z)):
				if cur.size() >= 2:
					runs.append(cur)
				cur = PackedVector3Array()
			else:
				cur.append(q)
	if cur.size() >= 2:
		runs.append(cur)
	# точки 0.5 м — проредить по прямым кускам
	var out := []
	for rr: PackedVector3Array in runs:
		var kp := PackedVector3Array([rr[0]])
		for i in range(1, rr.size() - 1):
			var d0 := Vector2(rr[i].x - kp[kp.size() - 1].x, rr[i].z - kp[kp.size() - 1].z)
			var d1 := Vector2(rr[i + 1].x - rr[i].x, rr[i + 1].z - rr[i].z)
			if d0.length() > 0.01 and d1.length() > 0.01 and absf(d0.normalized().cross(d1.normalized())) > 0.02:
				kp.append(rr[i])
		kp.append(rr[rr.size() - 1])
		if Vector2(kp[kp.size() - 1].x - kp[0].x, kp[kp.size() - 1].z - kp[0].z).length() > 0.6:
			out.append(kp)
	return out

## Куски ломаной вне площадей: отрезок, который входит в площадь, обрезается точно по её краю.
func _outside_runs(pts: PackedVector3Array) -> Array:
	var runs := []
	var cur := PackedVector3Array()
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var ia := _cleared(a)
		var ib := _cleared(b)
		if ia and ib:
			if cur.size() >= 2:
				runs.append(cur)
			cur = PackedVector3Array()
			continue
		if not ia and not ib:
			if cur.is_empty():
				cur.append(a)
			cur.append(b)
			continue
		# край площади между a и b — делением пополам
		var lo := 0.0
		var hi := 1.0
		for _i in 10:
			var mid := (lo + hi) * 0.5
			if _cleared(a.lerp(b, mid)) == ia:
				lo = mid
			else:
				hi = mid
		var e := a.lerp(b, (lo + hi) * 0.5)
		if ia:
			if cur.size() >= 2:
				runs.append(cur)
			cur = PackedVector3Array([e, b])
		else:
			if cur.is_empty():
				cur.append(a)
			cur.append(e)
			runs.append(cur)
			cur = PackedVector3Array()
	if cur.size() >= 2:
		runs.append(cur)
	return runs

# ---------- текстуры ----------
## Дописать слой и способ всем вершинам, добавленным с прошлого вызова.
func _sync() -> void:
	var n0 := uv.size()
	if n0 < v.size():
		uv.resize(v.size())
		uv2.resize(v.size())
		for i in range(n0, v.size()):
			uv[i] = _cur
			uv2[i] = Vector2.ZERO
	var e0 := eu.size()
	if e0 < ev.size():
		eu.resize(ev.size())
		eu2.resize(ev.size())
		for i in range(e0, ev.size()):
			eu[i] = _cur
			eu2[i] = Vector2.ZERO

## Дальше рисуем слоем layer способом mode.
func _mt(layer: int, mode: int) -> void:
	_sync()
	_cur = Vector2(layer, mode)

func _plain() -> void:
	_mt(255, M_PLAIN)

static func _lin(x: float) -> float:
	return x / 12.92 if x <= 0.04045 else pow((x + 0.055) / 1.055, 2.4)

## Множитель для плитки: яркость к цели (линейная), shade — небольшой разброс.
static func _tm(layer: int, target: float, shade: float = 1.0) -> Color:
	var m: Color = CityTex.MEANS[layer]
	var lum := (m.r + m.g + m.b) / 3.0
	var k := clampf(target / maxf(lum, 0.01) * shade * 0.5, 0.0, 1.0)
	return Color(k, k, k)

## Множитель, который сдвигает цвет плитки к цвету c (sRGB) на долю amount.
static func _rc(layer: int, c: Color, amount: float, shade: float = 1.0) -> Color:
	var m: Color = CityTex.MEANS[layer]
	var r := lerpf(1.0, _lin(c.r) / maxf(m.r, 0.01), amount) * shade * 0.5
	var g := lerpf(1.0, _lin(c.g) / maxf(m.g, 0.01), amount) * shade * 0.5
	var b := lerpf(1.0, _lin(c.b) / maxf(m.b, 0.01), amount) * shade * 0.5
	return Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0))

## Карточка: картинка слоя целиком на четырёхугольник, верх картинки — вверх, без зеркала снаружи.
func _card(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, want: Vector3, layer: int) -> void:
	_mt(layer, M_CARD)
	_pq(a, b, c, d, color, want)
	_sync()
	# упакованные массивы копируются при присваивании, поэтому пишем прямо в eu2 / uv2
	var vv := ev if _det else v
	var n0 := vv.size() - 4
	var nn := want.normalized()
	var t := Vector3.UP.cross(nn)
	t = t.normalized() if t.length_squared() > 0.000001 else Vector3.RIGHT
	var bb := nn.cross(t)
	var s0 := INF; var s1 := -INF; var t0 := INF; var t1 := -INF
	for i in 4:
		var p := vv[n0 + i]
		s0 = minf(s0, p.dot(t)); s1 = maxf(s1, p.dot(t))
		t0 = minf(t0, p.dot(bb)); t1 = maxf(t1, p.dot(bb))
	for i in 4:
		var p := vv[n0 + i]
		var q := Vector2((p.dot(t) - s0) / maxf(s1 - s0, 0.001), (t1 - p.dot(bb)) / maxf(t1 - t0, 0.001))
		if _det:
			eu2[n0 + i] = q
		else:
			uv2[n0 + i] = q

static func _h(x: float, z: float, salt: int = 0) -> int:
	return absi((int(floor(x * 3.0)) * 73856093) ^ (int(floor(z * 3.0)) * 19349663) ^ (salt * 83492791))

# ---------- земля ----------
func _terrain(c: Vector2i) -> void:
	var D := CityData
	var n := D.CPC + 1
	var i0 := c.x * D.CPC
	var j0 := c.y * D.CPC
	_mt(255, M_GROUND)
	var base := v.size()
	for j in n:
		for i in n:
			var gi := i0 + i
			var gj := j0 + j
			var y := D.h(gi, gj)
			v.push_back(Vector3(i * D.CELL, y, j * D.CELL))
			var dx := D.h(gi + 1, gj) - D.h(gi - 1, gj)
			var dz := D.h(gi, gj + 1) - D.h(gi, gj - 1)
			nrm.push_back(Vector3(-dx, 2.0 * D.CELL, -dz).normalized())
			col.push_back(GROUND_W[mini(D.cover_at_cell(gi, gj), GROUND_W.size() - 1)])
	for j in D.CPC:
		for i in D.CPC:
			var a := base + j * n + i
			idx.push_back(a); idx.push_back(a + 1); idx.push_back(a + n)
			idx.push_back(a + 1); idx.push_back(a + n + 1); idx.push_back(a + n)

# ---------- дома, дороги, заборы ----------
func _features(p: int) -> ArrayMesh:
	var g := CityData.geo
	# вода: по каждому уровню — маска клеток 32×32
	var wv := PackedVector3Array()
	var nlev := g[p]; p += 1
	for _l in nlev:
		var wy := g.decode_s16(p) * 0.01; p += 2
		for j in CityData.CPC:
			var row := g.decode_u32(p + j * 4)
			var i := 0
			while i < 32:
				if (row >> i) & 1 == 0:
					i += 1
					continue
				var i1 := i
				while i1 < 32 and (row >> i1) & 1 == 1:
					i1 += 1
				var xa := i * CityData.CELL
				var xb := i1 * CityData.CELL
				var za := j * CityData.CELL
				var zb := za + CityData.CELL
				if _clip and _cleared(Vector3((xa + xb) * 0.5, 0.0, (za + zb) * 0.5)):
					i = i1
					continue
				_add_cover(PackedVector2Array([Vector2(xa, za), Vector2(xb, za), Vector2(xb, zb), Vector2(xa, zb)]))
				wv.push_back(Vector3(xa, wy, za)); wv.push_back(Vector3(xb, wy, za)); wv.push_back(Vector3(xa, wy, zb))
				wv.push_back(Vector3(xb, wy, za)); wv.push_back(Vector3(xb, wy, zb)); wv.push_back(Vector3(xa, wy, zb))
				i = i1
		p += 128
	# дома
	var nb := g.decode_u16(p); p += 2
	for _b in nb:
		var kind := g[p]
		var npts := g[p + 1]
		var base_y := g.decode_s16(p + 2) * 0.01
		var height := g.decode_u16(p + 4) * 0.1
		var seed_b := g.decode_u16(p + 6)   # случайность дома: одна на все его куски (двор, арка, части)
		var sp := p + 8      # 7 байт стиля из паспорта
		p += 15
		var poly := PackedVector2Array()
		poly.resize(npts)
		for k in npts:
			poly[k] = Vector2(g.decode_s16(p) * U, g.decode_s16(p + 2) * U)
			p += 4
		# ориентиры силуэта (собор, телевышка, трубы…) стоят отдельными моделями — их коробки не строим
		var cxz := Vector2.ZERO
		for q in poly:
			cxz += q
		cxz /= float(maxi(npts, 1))
		var org := CityData.chunk_origin(_cc)
		if Landmarks.replaces(org.x + cxz.x, org.z + cxz.y, height):
			continue
		if HouseBuilder.in_region(org.x + cxz.x, org.z + cxz.y):
			_houses.append([poly, base_y, height, kind, seed_b, g[sp], g[sp + 1], g[sp + 2], g[sp + 3], g[sp + 4], g[sp + 5], g[sp + 6]])
			_add_cover(poly)
			continue
		_building(poly, base_y, height, kind, seed_b, g[sp], g[sp + 1], g[sp + 2], g[sp + 3], g[sp + 4], g[sp + 5], g[sp + 6])
		_add_cover(poly)
	# дороги
	var nr := g.decode_u16(p); p += 2
	for _r in nr:
		var cls := g[p]
		var width := g[p + 1] * 0.25
		var flags := g[p + 2]
		var surf := g[p + 3]
		var npts := g.decode_u16(p + 4)
		p += 6
		var pts := PackedVector3Array()
		pts.resize(npts)
		for k in npts:
			pts[k] = Vector3(g.decode_s16(p) * U, g.decode_s16(p + 4) * 0.01, g.decode_s16(p + 2) * U)
			p += 6
		if cls <= 3 and not _houses.is_empty():
			for k in npts - 1:
				var sv := Vector4(pts[k].x, pts[k].z, pts[k + 1].x, pts[k + 1].z)
				_streets_all.append(sv)
				if cls <= 1:
					_streets_main.append(sv)
		_rlist.append([pts, width, cls, flags, surf])
	_pp("чтение дорог")
	# заборы и стены
	var nbar := g.decode_u16(p); p += 2
	for _w in nbar:
		var height := g[p + 1] * 0.1
		var ftype := g[p] & 15
		var fvar := g[p] >> 4
		var npts := g.decode_u16(p + 2)
		p += 4
		var fpts := PackedVector3Array()
		fpts.resize(npts)
		for k in npts:
			fpts[k] = Vector3(g.decode_s16(p) * U, g.decode_s16(p + 4) * 0.01, g.decode_s16(p + 2) * U)
			p += 6
		if _clip:
			for run: PackedVector3Array in _outside_runs(fpts):
				_fence(run, ftype, fvar, height)
		else:
			_fence(fpts, ftype, fvar, height)
	# линии: разметка, бордюры, парковки
	var nl := g.decode_u16(p); p += 2
	for _l in nl:
		var ltype := g[p]
		var lw := g[p + 1] * 0.01
		var npts := g.decode_u16(p + 2)
		p += 4
		var pts := PackedVector3Array()
		pts.resize(npts)
		for k in npts:
			pts[k] = Vector3(g.decode_s16(p) * U, g.decode_s16(p + 4) * 0.01, g.decode_s16(p + 2) * U)
			p += 6
		if ltype == 0 or ltype == 1:
			for q in pts:
				_marks[Vector2i(int(floor(q.x / 2.0)), int(floor(q.z / 2.0)))] = true
		var lruns: Array = _outside_runs(pts) if _clip else [pts]
		for run: PackedVector3Array in lruns:
			if ltype == 10:
				_curb_runs.append(run)     # бордюры — после площадей: им нужно знать, что за ними
			else:
				_line(run, lw, ltype, p)
	# наклейки: зебры, стоп-линии, люки, решётки, заплаты
	var nd := g.decode_u16(p); p += 2
	for _d in nd:
		var dpos := Vector3(g.decode_s16(p + 1) * U, g.decode_s16(p + 5) * 0.01, g.decode_s16(p + 3) * U)
		if not (_clip and _cleared(dpos)):
			_decal(g[p], dpos, g.decode_s16(p + 7) * 0.1, g.decode_s8(p + 9) * 0.01, g[p + 10] * 0.1, g[p + 11] * 0.1)
		p += 12
	# уличные предметы
	var np := g.decode_u16(p); p += 2
	for _q in np:
		var ppos := Vector3(g.decode_s16(p + 1) * U, g.decode_s16(p + 5) * 0.01, g.decode_s16(p + 3) * U)
		if not (_clip and _cleared(ppos)):
			_prop(g[p], ppos, g.decode_s16(p + 7) * 0.1, g[p + 9])
		p += 10
	# площади, пешеходные зоны, стоянки — покрытие областью
	var na := g.decode_u16(p); p += 2
	for _a in na:
		var asurf := g[p]
		var anp := g.decode_u16(p + 1)
		p += 3
		var apoly := PackedVector2Array()
		apoly.resize(anp)
		for k in anp:
			apoly[k] = Vector2(g.decode_s16(p) * U, g.decode_s16(p + 2) * U)
			p += 4
		if _clip:
			var ac := Vector2.ZERO
			for q in apoly:
				ac += q
			ac /= float(maxi(anp, 1))
			if _cleared(Vector3(ac.x, 0.0, ac.y)):
				continue
		_area(apoly, asurf)
		if asurf >= 1:
			_tile_polys.append([_rect_of(apoly), apoly])
	_pp("площади")
	# дороги: плитка — как есть; асфальтовые дорожки — без кусков, что лежат на плитке
	for r: Array in _rlist:
		if _is_tile_road(int(r[2]), int(r[4])):
			_add_tile_poly(r[0], float(r[1]))
	for r: Array in _rlist:
		var rp: PackedVector3Array = r[0]
		var runs: Array = _outside_runs(rp) if _clip else [rp]
		for run: PackedVector3Array in runs:
			if int(r[2]) >= 4 and not _is_tile_road(int(r[2]), int(r[4])) and not _tile_polys.is_empty():
				for run2: PackedVector3Array in _runs_off_tiles(run):
					_road(run2, r[1], r[2], r[3], r[4])
			else:
				_road(run, r[1], r[2], r[3], r[4])
	for run: PackedVector3Array in _curb_runs:
		_curb(run)
	_pp("дороги")
	_center_lines()
	_pp("оси")
	if wv.is_empty():
		return null
	var wn := PackedVector3Array()
	wn.resize(wv.size())
	wn.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = wv
	arrays[Mesh.ARRAY_NORMAL] = wn
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

const DIR8: Array[Vector2] = [Vector2(0, -1), Vector2(0.7071, -0.7071), Vector2(1, 0), Vector2(0.7071, 0.7071), Vector2(0, 1), Vector2(-0.7071, 0.7071), Vector2(-1, 0), Vector2(-0.7071, -0.7071)]
const ROOF_COLORS: Array[Color] = [Color(0.42, 0.22, 0.18), Color(0.36, 0.36, 0.38), Color(0.30, 0.24, 0.20), Color(0.46, 0.30, 0.22), Color(0.25, 0.30, 0.27)]
const GLASS := Color(0.13, 0.17, 0.22)

## Дом. Стиль из паспорта: цвет стен (sr,sg,sb; 0 = нет), flags (1 паспорт, 2 балконы, 4 скатная крыша, 8 жилой, биты 4–5 материал: 1 кирпич, 2 панель, 3 штукатурка),
## ent — стороны входа (бит 0 север, дальше по часовой через 45°), lv — этажи, bald — стороны балконов.
func _building(poly: PackedVector2Array, base_y: float, height: float, kind: int, seed_i: int, sr: int = 0, sg: int = 0, sb: int = 0, flags: int = 0, ent: int = 0, lv: int = 0, bald: int = 0) -> void:
	var n := poly.size()
	if n < 3:
		return
	var c := BUILDING_COLORS[mini(kind, BUILDING_COLORS.size() - 1)]
	if sr + sg + sb > 0:
		c = Color(sr / 255.0, sg / 255.0, sb / 255.0)
	var hsh := (seed_i * 2654435761) & 0xFFFF
	var shade := 0.94 + 0.10 * float(hsh & 0xFF) / 255.0
	c = Color(c.r * shade, c.g * shade, c.b * shade)
	var top := base_y + height
	# 128 — кусок висит (над аркой, консоль, верх башни на стилобате): стены не уходят в землю, снизу — потолок
	var hang := (flags & 128) != 0
	var bot := base_y if hang else base_y - WALL_DOWN
	if hang:
		var tri0 := Geometry2D.triangulate_polygon(poly)
		_mt(CityTex.G01, M_TILE)
		var cb := _tm(CityTex.G01, 0.22, 1.0)
		var b0 := v.size()
		for k in n:
			v.push_back(Vector3(poly[k].x, base_y, poly[k].y))
			nrm.push_back(Vector3.DOWN)
			col.push_back(cb)
		for t in range(0, tri0.size(), 3):
			var a := poly[tri0[t]]
			var b := poly[tri0[t + 1]]
			var d := poly[tri0[t + 2]]
			# снизу видно — порядок обратный крыше
			if (b.x - a.x) * (d.y - a.y) - (b.y - a.y) * (d.x - a.x) > 0.0:
				idx.push_back(b0 + tri0[t]); idx.push_back(b0 + tri0[t + 2]); idx.push_back(b0 + tri0[t + 1])
			else:
				idx.push_back(b0 + tri0[t]); idx.push_back(b0 + tri0[t + 1]); idx.push_back(b0 + tri0[t + 2])
	var wm := _wall_mat(kind, (flags >> 4) & 3, Color(sr / 255.0, sg / 255.0, sb / 255.0), sr + sg + sb > 0, height, hsh, shade)
	var wl: int = wm[0]
	var wmode: int = wm[1]
	var wcol: Color = wm[2]
	if wl == CityTex.B05 or wl == CityTex.B06:
		# панельный дом: картинка панели ложится ровно на сетку этажей и пролётов (там же швы),
		# у каждой панели свой тон и часть зеркально — повтор не бросается в глаза
		var pfl := lv if lv > 0 else maxi(1, int(round((height - 0.8) / 3.0)))
		var pfh := height / float(pfl)
		if pfh < 2.4 or pfh > 6.0:
			pfl = maxi(1, int(round(height / 3.0)))
			pfh = height / float(pfl)
		_mt(wl, M_UV)
		var wc1 := Color(wcol.r, wcol.g, wcol.b, 1.0)
		for k in n:
			var a := poly[k]
			var b := poly[(k + 1) % n]
			var L := a.distance_to(b)
			var bw := L / float(maxi(1, int(L / 3.2)))
			var u0 := float((hsh + k * 7) % 37)
			var v0 := float((hsh >> 5) % 29)
			var vb := (top - bot) / pfh
			var nb := v.size()
			_wall(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), bot, bot, top, top, wc1)
			if v.size() - nb != 4:
				continue
			_sync()
			var n0 := v.size() - 4
			# снаружи a справа, b слева: u растёт от b к a
			uv2[n0] = Vector2(u0 + L / bw, v0 + vb); uv2[n0 + 1] = Vector2(u0, v0 + vb)
			uv2[n0 + 2] = Vector2(u0, v0); uv2[n0 + 3] = Vector2(u0 + L / bw, v0)
	else:
		_mt(wl, wmode)
		for k in n:
			var a := poly[k]
			var b := poly[(k + 1) % n]
			_wall(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), bot, bot, top, top, wcol)
	var pitched := (kind == 1 or (flags & 4) != 0) and height < 12.5
	# крыша: скатная — шифер, металлочерепица или профлист; плоская — рубероид
	var rr := (hsh >> 8) % 100
	var rcol: Color = ROOF_COLORS[(hsh >> 8) % ROOF_COLORS.size()]
	if not pitched:
		_mt(CityTex.V04, M_TILE)
		rcol = Color(0.5, 0.5, 0.5) * shade
	elif rr < 45:
		_mt(CityTex.V01, M_TILE)
		rcol = Color(0.5, 0.5, 0.5) * shade
	elif rr < 80:
		_mt(CityTex.V02, M_TINT)
	else:
		_mt(CityTex.V03, M_TINT)
		rcol = [Color(0.62, 0.62, 0.60), Color(0.50, 0.40, 0.34), Color(0.40, 0.46, 0.52)][rr % 3]
	if pitched and n == 4 and _hip_roof(poly, top, rcol):
		pass
	else:
		var tri := Geometry2D.triangulate_polygon(poly)
		if tri.is_empty():
			return
		var base := v.size()
		var rc := rcol
		for k in n:
			v.push_back(Vector3(poly[k].x, top, poly[k].y))
			nrm.push_back(Vector3.UP)
			col.push_back(rc)
		for t in range(0, tri.size(), 3):
			var a := poly[tri[t]]
			var b := poly[tri[t + 1]]
			var d := poly[tri[t + 2]]
			if (b.x - a.x) * (d.y - a.y) - (b.y - a.y) * (d.x - a.x) > 0.0:
				idx.push_back(base + tri[t]); idx.push_back(base + tri[t + 1]); idx.push_back(base + tri[t + 2])
			else:
				idx.push_back(base + tri[t]); idx.push_back(base + tri[t + 2]); idx.push_back(base + tri[t + 1])
	# фасад: окна, входы, балконы (видны только вблизи)
	var has_pp := (flags & 1) != 0
	if kind == 4 or (kind == 3 and not has_pp) or (height < 7.5 and not has_pp):
		return
	var floors := lv if lv > 0 else maxi(1, int(round((height - 0.8) / 3.0)))
	var fh := height / float(floors)
	if fh < 2.4 or fh > 6.0:
		floors = maxi(1, int(round(height / 3.0)))
		fh = height / float(floors)
	var was := _det
	_det = true
	# стороны: наружная нормаль каждой стены (x, z)
	var norms := PackedVector2Array()
	var lens := PackedFloat32Array()
	for k in n:
		var d := poly[(k + 1) % n] - poly[k]
		lens.push_back(d.length())
		norms.push_back(Vector2(d.y, -d.x).normalized() if d.length_squared() > 0.0001 else Vector2.ZERO)
	# балконы: стороны из паспорта, иначе напротив входов
	var bmask := 0
	if (flags & 2) != 0 and floors >= 2:
		bmask = bald
		if bmask == 0:
			for bit in 8:
				if (ent >> bit) & 1 == 1:
					bmask |= 1 << ((bit + 4) % 8)
	var bc := Color(c.r * 0.9, c.g * 0.9, c.b * 0.9)
	for k in n:
		var L := lens[k]
		if L < 5.0:
			continue
		var nn := Vector3(norms[k].x, 0.0, norms[k].y)
		var u := Vector3(-nn.z, 0.0, nn.x)
		var a := Vector3(poly[k].x, base_y, poly[k].y)
		var b2 := Vector3(poly[(k + 1) % n].x, base_y, poly[(k + 1) % n].y)
		var along := (b2 - a) / L
		var bays := maxi(1, int(L / 3.2))
		var balc := false
		for bit in 8:
			if (bmask >> bit) & 1 == 1 and norms[k].dot(DIR8[bit]) > 0.8 and L > 9.0:
				balc = true
		# цоколь и швы панелей / пояса этажей — тёмные полоски (рисунок без текстур)
		var mt := (flags >> 4) & 3
		if L > 6.0 and floors >= 2:
			var p0 := a + nn * 0.03
			var p1 := b2 + nn * 0.03
			_mt(CityTex.B12, M_TILE)
			_pq(p0 - Vector3.UP * 0.2, p1 - Vector3.UP * 0.2, p1 + Vector3.UP * 0.7, p0 + Vector3.UP * 0.7, Color(0.5, 0.5, 0.5) * shade, nn)
			if wl == CityTex.B05 or wl == CityTex.B06:
				_mt(wl, wmode)
				var seam := wcol * 0.66
				for fl in range(1, floors):
					var ys := Vector3.UP * (fl * fh)
					_pq(p0 + ys - Vector3.UP * 0.04, p1 + ys - Vector3.UP * 0.04, p1 + ys + Vector3.UP * 0.04, p0 + ys + Vector3.UP * 0.04, seam, nn)
				for q in range(1, bays):
					var ps := a + along * (q * L / float(bays)) + nn * 0.03
					_pq(ps - along * 0.035 + Vector3.UP * 0.7, ps + along * 0.035 + Vector3.UP * 0.7, ps + along * 0.035 + Vector3.UP * height, ps - along * 0.035 + Vector3.UP * height, seam, nn)
		for fl in floors:
			var y := base_y + fl * fh + minf(1.0, fh * 0.33)
			var wh := minf(1.45, fh * 0.5)
			for q in bays:
				var pos := a + along * ((q + 0.5) * L / float(bays))
				# первый этаж: окно почти в плоскости стены, чтобы дверь и козырёк подъезда его закрывали
				var w0 := pos + nn * (0.012 if fl == 0 else 0.05) + Vector3.UP * (y - base_y)
				var wsh := 0.42 + 0.1 * float(_h(w0.x, w0.z + y, 3) % 8) / 7.0
				_card(w0 - along * 0.7, w0 + along * 0.7, w0 + along * 0.7 + Vector3.UP * wh, w0 - along * 0.7 + Vector3.UP * wh, Color(wsh, wsh, wsh), nn, _win_layer(kind, fl, hsh, q, k))
				if balc and fl >= 1 and q % 2 == 0:
					_mt(CityTex.G01, M_TILE)
					_pbox(w0 + nn * 0.5 + Vector3.UP * 0.4, along * 1.4, nn * 0.5, Vector3.UP * 0.55, _rc(CityTex.G01, bc, 0.4, 1.0))
	_plain()
	_det = was

## Материал стен: [слой, способ, цвет вершины]. mt из паспорта: 1 кирпич, 2 панель, 3 штукатурка, 0 — не знаем.
static func _wall_mat(kind: int, mt: int, pc: Color, has_pc: bool, height: float, hsh: int, shade: float) -> Array:
	var r := hsh % 100
	var r2 := (hsh / 100) % 100
	if mt == 0:
		match kind:
			1:
				mt = 3 if r < 55 else 1
			2:
				if height > 22.0:
					mt = 2 if r < 70 else 1
				else:
					mt = 1 if r < 65 else (2 if r < 90 else 3)
			3:
				mt = 4 if (r < 35 and height < 14.0) else (2 if r < 70 else 1)
			4:
				mt = 1 if r < 60 else 4
			5:
				mt = 3 if r < 55 else (1 if r < 85 else 5)
			6:
				mt = 5 if r < 25 else (3 if r < 70 else 2)
			7:
				mt = 3
			_:
				mt = 3 if r < 40 else (1 if r < 80 else 2)
	match mt:
		1:  # кирпич: вид по цвету из паспорта, иначе по жребию
			var L := CityTex.B02
			if has_pc:
				var lum := (pc.r + pc.g + pc.b) / 3.0
				if pc.r - pc.b > 0.18 and pc.r > pc.g + 0.08:
					L = CityTex.B01
				elif pc.r > 0.55 and pc.g > 0.45 and pc.b < pc.g - 0.1:
					L = CityTex.B03
				elif lum < 0.35:
					L = CityTex.B04
				return [L, M_TILE, _rc(L, pc, 0.3, shade)]
			if kind == 4:
				L = CityTex.B04 if r2 < 45 else CityTex.B02
			elif r2 < 45:
				L = CityTex.B02
			elif r2 < 80:
				L = CityTex.B01
			elif r2 < 90:
				L = CityTex.B03
			else:
				L = CityTex.B04
			return [L, M_TILE, Color(0.5, 0.5, 0.5) * shade]
		2:  # панель
			var L := CityTex.B05 if r2 < 50 else CityTex.B06
			var tc := pc if has_pc else Color(0.74, 0.75, 0.76)
			return [L, M_TILE, _rc(L, tc, 0.55, shade)]
		4:  # профлист на складах и сараях
			var pal: Array[Color] = [Color(0.75, 0.76, 0.78), Color(0.55, 0.62, 0.70), Color(0.62, 0.66, 0.60), Color(0.72, 0.70, 0.64)]
			return [CityTex.B10, M_TINT, pal[r2 % 4] * shade]
		5:  # плитка на фасаде
			return [CityTex.B07, M_TILE, Color(0.5, 0.5, 0.5) * shade]
		_:  # штукатурка, цвет из паспорта или из обычной для города гаммы
			var pal: Array[Color] = [Color(0.86, 0.80, 0.66), Color(0.90, 0.86, 0.70), Color(0.84, 0.76, 0.72), Color(0.78, 0.82, 0.74), Color(0.86, 0.86, 0.84), Color(0.82, 0.72, 0.56)]
			var tc := pc if has_pc else pal[r2 % pal.size()]
			if kind == 7 and not has_pc:
				tc = pal[1] if r2 < 50 else pal[4]
			return [CityTex.B08 if r2 % 3 != 0 else CityTex.B09, M_TINT, tc * shade]

## Какое окно: у каждого дома своя доля пластиковых, на первом этаже бывают решётки, на заводах — стеклоблоки.
static func _win_layer(kind: int, fl: int, hsh: int, q: int, side: int) -> int:
	var r := _h(float(q * 7 + side * 131), float(hsh % 9973 + fl * 17), 5) % 100
	if kind == 3:
		return CityTex.WIN6 if r < 55 else (CityTex.WIN1 if r < 80 else CityTex.WIN3)
	if fl == 0 and r < 20 and kind != 6:
		return CityTex.WIN5
	var plast := 30 + (hsh % 45)
	if r < plast:
		return CityTex.WIN3 if r % 5 != 0 else CityTex.WIN4
	return CityTex.WIN1 if r % 3 != 0 else CityTex.WIN2

## Вальмовая крыша на четырёхугольном доме. Возвращает false, если контур не подходит.
func _hip_roof(poly: PackedVector2Array, top: float, rc: Color) -> bool:
	var e0 := (poly[1] - poly[0]).length()
	var e1 := (poly[2] - poly[1]).length()
	if e0 < 2.5 or e1 < 2.5 or e0 > 40.0 or e1 > 40.0:
		return false
	var A := poly[0]; var B := poly[1]; var C := poly[2]; var D := poly[3]
	if e0 < e1:
		A = poly[1]; B = poly[2]; C = poly[3]; D = poly[0]
	# A-B и C-D — длинные стороны; конёк вдоль них
	var m1 := (A + D) * 0.5
	var m2 := (B + C) * 0.5
	var short_len := (D - A).length()
	var long_len := (m2 - m1).length()
	var inset := minf(short_len * 0.5, long_len * 0.45) / maxf(long_len, 0.01)
	var rh := clampf(short_len * 0.28, 1.2, 3.2)
	var r1 := m1.lerp(m2, inset)
	var r2 := m2.lerp(m1, inset)
	var ov := 0.35
	var cen := (A + B + C + D) * 0.25
	var P: Array[Vector3] = []
	for q: Vector2 in [A, B, C, D]:
		var o := q + (q - cen).normalized() * ov
		P.push_back(Vector3(o.x, top, o.y))
	var R1 := Vector3(r1.x, top + rh, r1.y)
	var R2 := Vector3(r2.x, top + rh, r2.y)
	var was := _det
	_det = false
	_pq(P[0], P[1], R2, R1, rc, Vector3.UP)
	_pq(P[2], P[3], R1, R2, Color(rc.r * 0.9, rc.g * 0.9, rc.b * 0.9), Vector3.UP)
	_pq(P[1], P[2], R2, R2, Color(rc.r * 0.8, rc.g * 0.8, rc.b * 0.8), Vector3.UP)
	_pq(P[3], P[0], R1, R1, Color(rc.r * 0.85, rc.g * 0.85, rc.b * 0.85), Vector3.UP)
	_det = was
	return true

## Вертикальная стенка от p к q. Лицом наружу, если контур идёт «по часовой» при взгляде сверху.
func _wall(p: Vector3, q: Vector3, pb: float, qb: float, pt: float, qt: float, c: Color) -> void:
	var d := Vector2(q.x - p.x, q.z - p.z)
	if d.length_squared() < 0.0001:
		return
	d = d.normalized()
	var nn := Vector3(d.y, 0.0, -d.x)
	var base := v.size()
	v.push_back(Vector3(p.x, pb, p.z)); v.push_back(Vector3(q.x, qb, q.z))
	v.push_back(Vector3(q.x, qt, q.z)); v.push_back(Vector3(p.x, pt, p.z))
	for _k in 4:
		nrm.push_back(nn)
		col.push_back(c)
	idx.push_back(base); idx.push_back(base + 1); idx.push_back(base + 2)
	idx.push_back(base); idx.push_back(base + 2); idx.push_back(base + 3)

func _road(pts: PackedVector3Array, width: float, cls: int, flags: int, surf: int = 0) -> void:
	var n := pts.size()
	if n < 2:
		return
	_plain()
	var c := ROAD_COLORS[mini(cls, ROAD_COLORS.size() - 1)]
	if cls == 7:
		_rails(pts)
		width = 3.2
		c = Color(0.40, 0.38, 0.36)
	elif surf == 1:
		c = Color(0.55, 0.52, 0.50)      # плитка, брусчатка
	elif surf == 2:
		c = Color(0.52, 0.52, 0.51)      # бетон
	elif surf == 3:
		c = Color(0.50, 0.49, 0.47)      # достроенный тротуар (асфальт)
	elif cls <= 3:
		# у каждой улицы свой оттенок асфальта
		var sh := 0.92 + 0.16 * float((int(pts[0].x * 3.0) * 73856093 ^ int(pts[0].z * 3.0) * 19349663) & 0xFF) / 255.0
		c = Color(c.r * sh, c.g * sh, c.b * sh)
	# покрытие: асфальт трёх видов, грунт, плитка, бетон, щебень под рельсами
	var hr := _h(pts[0].x, pts[0].z, cls) % 100
	var sh2 := 0.9 + 0.2 * float(hr % 10) / 9.0
	var L := CityTex.A01
	var target := 0.13
	var dmg := Vector2.ZERO
	if cls == 7:
		L = CityTex.A05; target = 0.16
	elif surf == 4:
		L = CityTex.A03; target = 0.10          # бульвар Шевченка — ровный новый асфальт
	elif surf == 1:
		L = CityTex.A08 if cls == 6 and hr < 50 else CityTex.A07; target = 0.24
	elif surf == 2:
		L = CityTex.A09; target = 0.26
	elif cls == 4:
		L = CityTex.A04; target = 0.17
	elif cls == 6:
		L = CityTex.A07 if hr < 60 else CityTex.A08; target = 0.24
	elif cls <= 1:
		L = CityTex.A01; target = 0.11          # главные — старый асфальт, заплаты наклейками
	elif cls <= 3:
		L = CityTex.A01; target = 0.12          # жилые и дворы — старый асфальт, местами разбитые куски с ямами
		if (flags & 1) == 0:
			dmg = DMG_RANGE[cls]
	else:
		L = CityTex.A01; target = 0.14          # тротуары — асфальт без ям
	var damaged := dmg.y > 0.0
	var path_uv := _is_tile_road(cls, surf)
	_mt(L, M_ROAD if damaged else (M_PATH if path_uv else M_TILE))
	c = _tm(L, target, sh2)
	# кто сверху на перекрёстке: главная над второстепенной, дорога над тротуаром — без мерцания и чересполосицы
	var lift := 0.035 if cls <= 1 else (0.025 if cls <= 3 else (0.018 if cls == 4 else (0.014 if path_uv else 0.01)))
	var org := CityData.chunk_origin(_cc)
	var wk := PackedFloat32Array()
	wk.resize(n)
	if damaged:
		for k in n:
			var wx := org.x + pts[k].x
			var wz := org.z + pts[k].z
			var share := lerpf(dmg.x, dmg.y, _rnd(int(floor(wx / DMG_ZONE)), int(floor(wz / DMG_ZONE)), cls))
			wk[k] = 1.0 if _rnd(int(floor(wx / DMG_CELL)), int(floor(wz / DMG_CELL)), 7 + cls) < share else 0.0
	var hw := width * 0.5
	var skirt := cls <= 3 or (flags & 1) != 0
	var base := v.size()
	var sides := PackedVector3Array()
	sides.resize(n * 2)
	var cov := PackedVector2Array()
	var cov2 := PackedVector2Array()
	for k in n:
		var d0 := Vector2.ZERO
		var d1 := Vector2.ZERO
		if k > 0:
			d0 = Vector2(pts[k].x - pts[k - 1].x, pts[k].z - pts[k - 1].z).normalized()
		if k < n - 1:
			d1 = Vector2(pts[k + 1].x - pts[k].x, pts[k + 1].z - pts[k].z).normalized()
		var d := (d0 + d1)
		if d.length_squared() < 0.0001:
			d = d1 if d1 != Vector2.ZERO else d0
		d = d.normalized()
		var scale := 1.0
		if k > 0 and k < n - 1:
			scale = 1.0 / maxf(0.5, d.dot(d1))
		var off := Vector3(d.y, 0.0, -d.x) * (hw * scale)
		var cw_off := Vector3(d.y, 0.0, -d.x) * ((hw + 0.12) * scale)
		cov.append(Vector2(pts[k].x + cw_off.x, pts[k].z + cw_off.z))
		cov2.append(Vector2(pts[k].x - cw_off.x, pts[k].z - cw_off.z))
		var a := pts[k] + off + Vector3(0.0, lift, 0.0)
		var b := pts[k] - off + Vector3(0.0, lift, 0.0)
		sides[k * 2] = a
		sides[k * 2 + 1] = b
		v.push_back(a); v.push_back(b)
		nrm.push_back(Vector3.UP); nrm.push_back(Vector3.UP)
		var cw := Color(c.r, c.g, c.b, wk[k] * 0.5)      # 0.5 — разбитый кусок, 1.0 — внутри ямы
		col.push_back(cw); col.push_back(cw)
	for k in n - 1:
		var a := base + k * 2
		# a = левый, a+1 = правый, a+2 = следующий левый, a+3 = следующий правый
		if damaged and wk[k] > 0.5 and wk[k + 1] > 0.5 and _pothole(a, c, width, org):
			continue
		idx.push_back(a); idx.push_back(a + 2); idx.push_back(a + 1)
		idx.push_back(a + 1); idx.push_back(a + 2); idx.push_back(a + 3)
	for k in n - 1:
		_add_cover(PackedVector2Array([cov[k], cov[k + 1], cov2[k + 1], cov2[k]]))
	if path_uv:
		# метры вдоль оси (ряды плитки по дорожке) и поперёк
		_sync()
		var s_al := 0.0
		for k in n:
			if k > 0:
				s_al += Vector2(pts[k].x - pts[k - 1].x, pts[k].z - pts[k - 1].z).length()
			uv2[base + k * 2] = Vector2(s_al, hw)
			uv2[base + k * 2 + 1] = Vector2(s_al, -hw)
	if skirt:
		# борт дороги — бетон бордюра (раньше асфальт с альфой 0.8 = «яма»: чёрная полоса вдоль края над газоном)
		_mt(CityTex.G01, M_TILE)
		var sc := _tm(CityTex.G01, 0.27)
		for k in n - 1:
			var a := sides[k * 2]
			var a2 := sides[k * 2 + 2]
			var b := sides[k * 2 + 1]
			var b2 := sides[k * 2 + 3]
			_wall(a, a2, a.y - SKIRT, a2.y - SKIRT, a.y, a2.y, sc)
			_wall(b2, b, b2.y - SKIRT, b.y - SKIRT, b2.y, b.y, sc)

## Площадь, пешеходная зона, стоянка: многоугольник режется сеткой 8 м, каждая точка — по земле (+6 см, ниже дорог).
## surf: 0 асфальт, 1 серая плитка, 2 фигурная плитка, 3 бетон.
const AREA_LAYERS := [[0, 0.12], [6, 0.24], [7, 0.24], [8, 0.26]]
func _area(poly: PackedVector2Array, surf: int) -> void:
	if poly.size() < 3:
		return
	var lt: Array = AREA_LAYERS[mini(surf, 3)]
	var L: int = lt[0]
	var tiled := surf >= 1
	_mt(L, M_PATH if tiled else M_TILE)
	var c := _tm(L, float(lt[1]), 1.0)
	# плитка площадки — рядами вдоль её самой длинной стороны
	var ax := Vector2(1.0, 0.0)
	var bl := 0.0
	for i in poly.size():
		var e := poly[(i + 1) % poly.size()] - poly[i]
		if e.length() > bl:
			bl = e.length()
			ax = e / maxf(e.length(), 0.001)
	var ay := Vector2(-ax.y, ax.x)
	var org := CityData.chunk_origin(_cc)
	# углы, не дошедшие до соседней дороги на 2.5 м, дотягиваются под её край — без щели с землёй между ними
	poly = poly.duplicate()
	# угол может стоять на краю одной дороги и не доходить до другой: тянем к самой дальней из недотянутых (до 2.5 м)
	for i in poly.size():
		for _it in 2:
			var fr := _gap_road(poly[i], 2.5)
			if fr.is_empty():
				break
			poly[i] -= (fr[1] as Vector2) * (float(fr[0]) + 0.3)
	var mn := poly[0]; var mx := poly[0]
	for q in poly:
		mn = mn.min(q); mx = mx.max(q)
	var segs := _segs_near(Rect2(mn, mx - mn).grow(20.0))
	_add_cover(poly)
	_area_polys.append([Rect2(mn, mx - mn), poly])
	const CS := 8.0
	for gx in range(int(floor(mn.x / CS)), int(ceil(mx.x / CS))):
		for gz in range(int(floor(mn.y / CS)), int(ceil(mx.y / CS))):
			var cell := PackedVector2Array([Vector2(gx * CS, gz * CS), Vector2((gx + 1) * CS, gz * CS), Vector2((gx + 1) * CS, (gz + 1) * CS), Vector2(gx * CS, (gz + 1) * CS)])
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, cell):
				var tri := Geometry2D.triangulate_polygon(piece)
				if tri.is_empty():
					continue
				var base := v.size()
				for q in piece:
					v.push_back(Vector3(q.x, _area_y(q, segs, org), q.y))
					nrm.push_back(Vector3.UP)
					col.push_back(c)
				if tiled:
					_sync()
					for i in piece.size():
						uv2[base + i] = Vector2(piece[i].dot(ax), piece[i].dot(ay))
				for t in range(0, tri.size(), 3):
					var a := piece[tri[t]]
					var b := piece[tri[t + 1]]
					var d := piece[tri[t + 2]]
					if (b.x - a.x) * (d.y - a.y) - (b.y - a.y) * (d.x - a.x) > 0.0:
						idx.push_back(base + tri[t]); idx.push_back(base + tri[t + 1]); idx.push_back(base + tri[t + 2])
					else:
						idx.push_back(base + tri[t]); idx.push_back(base + tri[t + 2]); idx.push_back(base + tri[t + 1])
	_plain()

## Яма внутри куска дороги a..a+3 (левый, правый, следующий левый, следующий правый): кусок режется на рамку
## и чашу 5×5 точек, середина опускается на 5–12 см. Края куска не делятся — швов с соседями нет.
## Место, размер и глубина — случайные по миру. Возвращает false, если ямы здесь нет.
func _pothole(a: int, c: Color, width: float, org: Vector3) -> bool:
	var L0 := v[a]; var R0 := v[a + 1]; var L1 := v[a + 2]; var R1 := v[a + 3]
	var mid := (L0 + R0 + L1 + R1) * 0.25
	var ix := int(floor((org.x + mid.x) * 2.0))
	var iz := int(floor((org.z + mid.z) * 2.0))
	if _rnd(ix, iz, 101) > 0.55:
		return false
	var seg := (Vector2(L1.x + R1.x, L1.z + R1.z) - Vector2(L0.x + R0.x, L0.z + R0.z)).length() * 0.5
	if seg < 2.0 or width < 2.5:
		return false
	var plen := minf(0.5 + 0.9 * _rnd(ix, iz, 102), seg * 0.6)
	var pwid := minf(0.4 + 0.7 * _rnd(ix, iz, 103), width * 0.45)
	var uc := 0.5 + (_rnd(ix, iz, 104) - 0.5) * (1.0 - plen / seg - 0.2)
	var tc := 0.5 + (_rnd(ix, iz, 105) - 0.5) * (1.0 - (pwid + 0.8) / width)
	var u0 := uc - plen / seg * 0.5; var u1 := uc + plen / seg * 0.5
	var t0 := tc - pwid / width * 0.5; var t1 := tc + pwid / width * 0.5
	var depth := 0.05 + 0.07 * _rnd(ix, iz, 106)
	const G := 4
	var gi := PackedInt32Array()
	gi.resize((G + 1) * (G + 1))
	var pos := PackedVector3Array()
	pos.resize((G + 1) * (G + 1))
	for i in G + 1:
		for j in G + 1:
			var u := lerpf(u0, u1, float(i) / G)
			var t := lerpf(t0, t1, float(j) / G)
			var p := L0.lerp(L1, u).lerp(R0.lerp(R1, u), t)
			if i > 0 and i < G and j > 0 and j < G:
				var ri := (float(i) / G - 0.5) * 2.0
				var rj := (float(j) / G - 0.5) * 2.0
				var f := clampf(1.0 - (ri * ri + rj * rj) * 0.9, 0.3, 1.0) * (0.75 + 0.5 * _rnd(ix + i, iz + j, 107))
				p.y -= depth * f
			pos[i * (G + 1) + j] = p
	for i in G + 1:
		for j in G + 1:
			var p := pos[i * (G + 1) + j]
			var nn := Vector3.UP
			if i > 0 and i < G and j > 0 and j < G:
				var du := pos[(i + 1) * (G + 1) + j] - pos[(i - 1) * (G + 1) + j]
				var dt := pos[i * (G + 1) + j + 1] - pos[i * (G + 1) + j - 1]
				nn = du.cross(dt).normalized()
				if nn.y < 0.0:
					nn = -nn
			gi[i * (G + 1) + j] = v.size()
			v.push_back(p)
			nrm.push_back(nn)
			var dk := 1.0 - 0.28 * clampf((L0.lerp(L1, lerpf(u0, u1, float(i) / G)).lerp(R0.lerp(R1, lerpf(u0, u1, float(i) / G)), lerpf(t0, t1, float(j) / G)).y - p.y) / 0.1, 0.0, 1.0)
			col.push_back(Color(c.r * dk, c.g * dk, c.b * dk, 1.0))
	var ref := signf((L1 - L0).cross(R0 - L0).y)
	var tri := func(i0: int, i1: int, i2: int) -> void:
		var sgn := signf((v[i1] - v[i0]).cross(v[i2] - v[i0]).y)
		idx.push_back(i0)
		if sgn == ref:
			idx.push_back(i1); idx.push_back(i2)
		else:
			idx.push_back(i2); idx.push_back(i1)
	# чаша
	for i in G:
		for j in G:
			var q00 := gi[i * (G + 1) + j]; var q10 := gi[(i + 1) * (G + 1) + j]
			var q11 := gi[(i + 1) * (G + 1) + j + 1]; var q01 := gi[i * (G + 1) + j + 1]
			tri.call(q00, q10, q11)
			tri.call(q00, q11, q01)
	# рамка: каждая сторона ямы соединяется со своим краем куска веером от двух углов
	var h := G / 2
	var iL0 := a; var iR0 := a + 1; var iL1 := a + 2; var iR1 := a + 3
	for j in G:      # сторона u0 ↔ край L0–R0
		tri.call(iL0 if j < h else iR0, gi[0 * (G + 1) + j], gi[0 * (G + 1) + j + 1])
	tri.call(iL0, iR0, gi[0 * (G + 1) + h])
	for i in G:      # сторона t1 ↔ край R0–R1
		tri.call(iR0 if i < h else iR1, gi[i * (G + 1) + G], gi[(i + 1) * (G + 1) + G])
	tri.call(iR0, iR1, gi[h * (G + 1) + G])
	for j in G:      # сторона u1 ↔ край L1–R1
		tri.call(iL1 if j < h else iR1, gi[G * (G + 1) + j], gi[G * (G + 1) + j + 1])
	tri.call(iL1, iR1, gi[G * (G + 1) + h])
	for i in G:      # сторона t0 ↔ край L0–L1
		tri.call(iL0 if i < h else iL1, gi[i * (G + 1)], gi[(i + 1) * (G + 1)])
	tri.call(iL0, iL1, gi[h * (G + 1)])
	return true

# ---------- детали дорог ----------
func _dquad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var base := dv.size()
	# разметка — над поднятым полотном (главные дороги подняты на 3.5 см, см. _road)
	var lift := Vector3(0.0, 0.03, 0.0)
	dv.push_back(a + lift); dv.push_back(b + lift); dv.push_back(c + lift); dv.push_back(d + lift)
	for _k in 4:
		dc.push_back(color)
	di.push_back(base); di.push_back(base + 1); di.push_back(base + 2)
	di.push_back(base); di.push_back(base + 2); di.push_back(base + 3)
	di.push_back(base); di.push_back(base + 2); di.push_back(base + 1)
	di.push_back(base); di.push_back(base + 3); di.push_back(base + 2)

## Нормаль влево в точке k ломаной (в плоскости XZ).
func _left(pts: PackedVector3Array, k: int) -> Vector3:
	var a := pts[maxi(k - 1, 0)]
	var b := pts[mini(k + 1, pts.size() - 1)]
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length_squared() < 0.000001:
		return Vector3.ZERO
	d = d.normalized()
	return Vector3(d.y, 0.0, -d.x)

## Линия разметки: 0 сплошная, 1 прерывистая, 5 контур парковки.
func _line(pts: PackedVector3Array, width: float, ltype: int, seed_i: int) -> void:
	var n := pts.size()
	if n < 2:
		return
	var wear := 0.72 + 0.28 * float((seed_i * 2654435761) & 0xFF) / 255.0
	var c := Color(MARK_COLOR.r * wear, MARK_COLOR.g * wear, MARK_COLOR.b * wear)
	if ltype == 5:
		c = Color(0.66, 0.66, 0.64)
	var hw := width * 0.5
	var dash := 2.5
	var gap := 5.0
	var s := 0.0
	for k in n - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var la := _left(pts, k) * hw
		var lb := _left(pts, k + 1) * hw
		if ltype != 1:
			_dquad(a + la, b + lb, b - lb, a - la, c)
			continue
		var seg := Vector2(b.x - a.x, b.z - a.z).length()
		if seg < 0.001:
			continue
		var t := 0.0
		while t < seg:
			var ph := fmod(s + t, dash + gap)
			if ph < dash:
				var t1 := minf(seg, t + dash - ph)
				var p0 := a.lerp(b, t / seg)
				var p1 := a.lerp(b, t1 / seg)
				_dquad(p0 + la, p1 + la, p1 - la, p0 - la, c)
				t = t1 + 0.0001
			else:
				t += dash + gap - ph
		s += seg

## Бордюр: дорога слева от линии. Скат к дороге, полка, откос наружу.
## Бордюр: дорога слева от линии. Камень (скат к дороге, полка), за ним полоса земли с откосом и стенка вниз.
## Если за бордюром не газон, а площадка или другая дорога вровень с полотном (стоянка между проезжими частями,
## тротуар), — полосы и откоса нет: у камня только задняя грань до уровня площадки.
func _curb(pts: PackedVector3Array) -> void:
	var n := pts.size()
	if n < 2:
		return
	var flush := PackedByteArray()
	flush.resize(n)
	for k in n:
		var r := -_left(pts, k)
		flush[k] = 1 if _paved_at(Vector2(pts[k].x + r.x * 0.75, pts[k].z + r.z * 0.75)) else 0
	for k in n - 1:
		var r0 := -_left(pts, k)
		var r1 := -_left(pts, k + 1)
		_add_cover(PackedVector2Array([Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z),
			Vector2(pts[k + 1].x + r1.x * 1.1, pts[k + 1].z + r1.z * 1.1), Vector2(pts[k].x + r0.x * 1.1, pts[k].z + r0.z * 1.1)]))
	# профиль точки k: 0 у дороги, 1 верх ската, 2 задний верх камня, 3 задний низ камня, 4 конец полосы земли
	var prof := func(k: int) -> Array:
		if flush[k] == 1:
			return [[0.0, 0.0], [0.17, 0.13], [0.36, 0.13], [0.36, -0.05], [0.36, -0.05]]
		return [[0.0, 0.0], [0.17, 0.13], [0.36, 0.13], [0.36, 0.13], [1.05, -0.30]]
	# камень — бетон
	_mt(CityTex.G01, M_TILE)
	var cc := _tm(CityTex.G01, 0.30, 1.0)
	var base := v.size()
	for k in n:
		var r := -_left(pts, k)
		var pr: Array = prof.call(k)
		for m in 4:
			v.push_back(pts[k] + r * float(pr[m][0]) + Vector3(0.0, float(pr[m][1]), 0.0))
			nrm.push_back(Vector3.UP)
			col.push_back(cc if m < 2 else cc * 1.06)
	for k in n - 1:
		for m in 3:
			var a := base + k * 4 + m
			idx.push_back(a); idx.push_back(a + 4); idx.push_back(a + 1)
			idx.push_back(a + 1); idx.push_back(a + 4); idx.push_back(a + 5)
	for e: int in [base, base + (n - 1) * 4]:
		idx.push_back(e); idx.push_back(e + 1); idx.push_back(e + 2)
		idx.push_back(e); idx.push_back(e + 2); idx.push_back(e + 1)
		idx.push_back(e); idx.push_back(e + 2); idx.push_back(e + 3)
		idx.push_back(e); idx.push_back(e + 3); idx.push_back(e + 2)
	# полоса земли за камнем (там, где за ним газон)
	_mt(255, M_GROUND)
	var vb := v.size()
	for k in n:
		var r := -_left(pts, k)
		var pr: Array = prof.call(k)
		for m in [3, 4]:
			v.push_back(pts[k] + r * float(pr[m][0]) + Vector3(0.0, float(pr[m][1]), 0.0))
			nrm.push_back(Vector3.UP)
			col.push_back(GROUND_W[5])
	for k in n - 1:
		if flush[k] == 1 and flush[k + 1] == 1:
			continue
		var a := vb + k * 2
		idx.push_back(a); idx.push_back(a + 2); idx.push_back(a + 1)
		idx.push_back(a + 1); idx.push_back(a + 2); idx.push_back(a + 3)
	# торцы полосы и стенка вниз — земля по стене (не растянутая картинка травы)
	_mt(CityTex.A11, M_TILE)
	var soil := Color(0.42, 0.42, 0.42)
	for k: int in [0, n - 1]:
		if flush[k] == 1:
			continue
		var r := -_left(pts, k)
		var pr: Array = prof.call(k)
		var p0 := pts[k] + Vector3(0.0, -0.3, 0.0)
		var p1 := pts[k] + r * float(pr[3][0]) + Vector3(0.0, float(pr[3][1]), 0.0)
		var p2 := pts[k] + r * float(pr[4][0]) + Vector3(0.0, float(pr[4][1]), 0.0)
		var e := v.size()
		for q in [p0, p1, p2]:
			v.push_back(q)
			nrm.push_back(Vector3.UP)
			col.push_back(soil)
		idx.push_back(e); idx.push_back(e + 1); idx.push_back(e + 2)
		idx.push_back(e); idx.push_back(e + 2); idx.push_back(e + 1)
	for k in n - 1:
		if flush[k] == 1 and flush[k + 1] == 1:
			continue
		var o := v[vb + k * 2 + 1]
		var o2 := v[vb + k * 2 + 3]
		_wall(o2, o, o2.y - 1.2, o.y - 1.2, o2.y, o.y, soil)
	_plain()

## Точка лежит на площадке или на полотне дороги (не на газоне).
func _paved_at(q: Vector2) -> bool:
	for ap: Array in _area_polys:
		if (ap[0] as Rect2).grow(0.5).has_point(q) and Geometry2D.is_point_in_polygon(q, ap[1]):
			return true
	if _seg_grid.is_empty():
		for r: Array in _rlist:
			if int(r[2]) == 7:
				continue
			var pts: PackedVector3Array = r[0]
			var hw := float(r[1]) * 0.5
			for k in pts.size() - 1:
				var a := Vector2(pts[k].x, pts[k].z)
				var b := Vector2(pts[k + 1].x, pts[k + 1].z)
				var rc := Rect2(a.min(b), (a - b).abs()).grow(hw)
				for gi in range(int(floor(rc.position.x / 16.0)), int(floor(rc.end.x / 16.0)) + 1):
					for gj in range(int(floor(rc.position.y / 16.0)), int(floor(rc.end.y / 16.0)) + 1):
						var key := Vector2i(gi, gj)
						if not _seg_grid.has(key):
							_seg_grid[key] = []
						(_seg_grid[key] as Array).append([a, b, hw])
	for sg: Array in _seg_grid.get(Vector2i(int(floor(q.x / 16.0)), int(floor(q.y / 16.0))), []):
		var a: Vector2 = sg[0]
		var ab: Vector2 = (sg[1] as Vector2) - a
		var l2 := ab.length_squared()
		var t := 0.0 if l2 < 0.0001 else clampf((q - a).dot(ab) / l2, 0.0, 1.0)
		if q.distance_to(a + ab * t) < float(sg[2]):
			return true
	return false

## Наклейка на дороге. yaw — направление дороги в градусах, slope — уклон вдоль неё.
func _decal(dtype: int, c: Vector3, yaw: float, slope: float, a: float, b: float) -> void:
	var th := deg_to_rad(yaw)
	var f := Vector3(sin(th), 0.0, cos(th))       # вдоль дороги
	var r := Vector3(f.z, 0.0, -f.x)              # поперёк
	var up := Vector3(0.0, slope, 0.0)
	match dtype:
		1:  # зебра: полосы вдоль движения, a — ширина дороги, b — длина полос
			var cnt := maxi(2, int(a / 1.0))
			var step := a / cnt
			var hl := b * 0.5
			for i in cnt:
				var o := r * (-a * 0.5 + (i + 0.5) * step)
				var w := r * 0.25
				_dquad(c + o - w - f * hl - up * hl, c + o - w + f * hl + up * hl, c + o + w + f * hl + up * hl, c + o + w - f * hl - up * hl, MARK_COLOR * 0.95)
		2:  # стоп-линия: a поперёк, b вдоль
			_rect(c, f, r, up, b * 0.5, a * 0.5, MARK_COLOR * 0.9)
		3:  # люк
			var rad := a * 0.5
			var base := dv.size()
			var cc := Color(0.17, 0.16, 0.15)
			dv.push_back(c); dc.push_back(cc * 1.25)
			for i in 10:
				var an := TAU * i / 10.0
				dv.push_back(c + Vector3(cos(an) * rad, 0.0, sin(an) * rad)); dc.push_back(cc)
			for i in 10:
				di.push_back(base); di.push_back(base + 1 + i); di.push_back(base + 1 + (i + 1) % 10)
				di.push_back(base); di.push_back(base + 1 + (i + 1) % 10); di.push_back(base + 1 + i)
		4:  # ливневая решётка
			_rect(c, f, r, up, b * 0.5, a * 0.5, Color(0.13, 0.13, 0.13))
		5:  # заплата на асфальте
			var hsh := float((int(c.x * 5.0) * 73856093 ^ int(c.z * 5.0) * 19349663) & 0xFF) / 255.0
			var g := 0.17 + 0.13 * hsh
			_rect(c, f, r, up, a * 0.5, b * 0.5, Color(g, g, g * 1.03))

func _rect(c: Vector3, f: Vector3, r: Vector3, up: Vector3, hl: float, hwid: float, color: Color) -> void:
	_dquad(c - r * hwid - f * hl - up * hl, c - r * hwid + f * hl + up * hl, c + r * hwid + f * hl + up * hl, c + r * hwid - f * hl - up * hl, color)

## Рельсы и шпалы поверх щебня.
func _rails(pts: PackedVector3Array) -> void:
	var n := pts.size()
	var steel := Color(0.34, 0.33, 0.33)
	var wood := Color(0.24, 0.20, 0.17)
	var s := 0.0
	for k in n - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z).length()
		if seg < 0.001:
			continue
		var f := Vector3(b.x - a.x, 0.0, b.z - a.z) / seg
		var r := Vector3(f.z, 0.0, -f.x)
		var la := _left(pts, k)
		var lb := _left(pts, k + 1)
		for side: float in [-0.76, 0.76]:
			var p0 := a + la * side + Vector3(0, 0.17, 0)
			var p1 := b + lb * side + Vector3(0, 0.17, 0)
			_dquad(p0 + la * 0.04, p1 + lb * 0.04, p1 - lb * 0.04, p0 - la * 0.04, steel * 1.25)
			_dquad(p0 + la * 0.04 - Vector3(0, 0.13, 0), p1 + lb * 0.04 - Vector3(0, 0.13, 0), p1 + lb * 0.04, p0 + la * 0.04, steel)
			_dquad(p0 - la * 0.04 - Vector3(0, 0.13, 0), p1 - lb * 0.04 - Vector3(0, 0.13, 0), p1 - lb * 0.04, p0 - la * 0.04, steel)
		var t := fmod(0.7 - fmod(s, 0.7), 0.7)
		while t < seg:
			var m := a.lerp(b, t / seg) + Vector3(0, 0.05, 0)
			_dquad(m - r * 1.3 - f * 0.12, m - r * 1.3 + f * 0.12, m + r * 1.3 + f * 0.12, m + r * 1.3 - f * 0.12, wood)
			t += 0.7
		s += seg

# ---------- уличные предметы: фонари, столбы, светофоры, знаки, остановки ----------
const POLE_COLOR := Color(0.50, 0.50, 0.49)
const METAL_DARK := Color(0.13, 0.14, 0.15)
const SIGN_BACK := Color(0.42, 0.43, 0.44)
const SIGN_RED := Color(0.72, 0.10, 0.09)
const SIGN_BLUE := Color(0.10, 0.27, 0.62)
const SIGN_WHITE := Color(0.88, 0.88, 0.86)
const SIGN_YELLOW := Color(0.88, 0.68, 0.08)

## Четырёхугольник, развёрнутый лицом в сторону want.
func _pq(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, want: Vector3) -> void:
	var n := (c - b).cross(b - a).normalized()
	if n.dot(want) < 0.0:
		n = -n
		var t := a; a = d; d = t
		t = b; b = c; c = t
	if _det:
		var base := ev.size()
		ev.push_back(a); ev.push_back(b); ev.push_back(c); ev.push_back(d)
		for _k in 4:
			en.push_back(n)
			ec.push_back(color)
		ei.push_back(base); ei.push_back(base + 1); ei.push_back(base + 2)
		ei.push_back(base); ei.push_back(base + 2); ei.push_back(base + 3)
	else:
		var base := v.size()
		v.push_back(a); v.push_back(b); v.push_back(c); v.push_back(d)
		for _k in 4:
			nrm.push_back(n)
			col.push_back(color)
		idx.push_back(base); idx.push_back(base + 1); idx.push_back(base + 2)
		idx.push_back(base); idx.push_back(base + 2); idx.push_back(base + 3)

## Коробка: центр и три полуоси.
func _pbox(c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, color: Color) -> void:
	for s: float in [-1.0, 1.0]:
		_pq(c + ax * s - ay - az, c + ax * s + ay - az, c + ax * s + ay + az, c + ax * s - ay + az, color, ax * s)
		_pq(c + ay * s - ax - az, c + ay * s + ax - az, c + ay * s + ax + az, c + ay * s - ax + az, color * (1.05 if s > 0.0 else 0.8), ay * s)
		_pq(c + az * s - ax - ay, c + az * s + ax - ay, c + az * s + ax + ay, c + az * s - ax + ay, color, az * s)

## Круглый столб от точки a до точки b.
func _ppole(a: Vector3, b: Vector3, r0: float, r1: float, color: Color, sides: int = 5) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3(0.3, 0.1, 0.9)).normalized()
	var w := ax.cross(u)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := u * cos(a0) + w * sin(a0)
		var d1 := u * cos(a1) + w * sin(a1)
		_pq(a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, color * (0.85 + 0.15 * absf(cos(a0 + 0.7))), d0 + d1)

## Ствол: 6 граней с гладкими нормалями (на вид круглый), расширение у корней, кора по кругу без шва,
## низ темнее (сырость), у побелённых — известь до ~1 м с рваным краем. h — высота ствола, r0/r1 — радиусы.
const BARK_M := {36: 0.8, 37: 0.6, 38: 0.7, 39: 0.6, 40: 0.7, 41: 0.9, 42: 0.8}   # метров на картинку коры по слою Z01..Z07
func _trunk(p: Vector3, h: float, r0: float, r1: float, layer: int, sc: float, lime: bool, hsh_i: int) -> void:
	_mt(layer, M_UV)
	var sides := 6
	var rs := r0 * clampf(sc, 0.5, 1.8)
	var re := r1 * clampf(sc, 0.5, 1.8)
	var ys: Array[float] = [-0.15, 0.32, 1.35, h]
	var rads: Array[float] = [rs * 1.28, rs * 1.02, lerpf(rs, re, 1.35 / maxf(h, 1.4)), re]
	var shades: Array[float] = [0.36, 0.44, 0.5, 0.5]
	var lim: Array[float] = [1.0, 1.0, 1.0, 1.0]
	if lime:
		lim = [0.0, 0.0, 1.0, 1.0]
	var m: float = BARK_M.get(layer, 0.7)
	var tiles := maxf(1.0, round(TAU * rs / m))   # целое число картинок по кругу — без шва
	var u0 := float(absi(hsh_i) % 13) * 0.37
	var v0 := float(absi(hsh_i / 13) % 11) * 0.29
	var tw := 0.9 + 0.2 * float(absi(hsh_i / 5) % 8) / 7.0
	var base := v.size()
	for ri in 4:
		for k in sides + 1:
			var an := TAU * float(k) / float(sides) + float(hsh_i % 7)
			var d := Vector3(cos(an), 0.0, sin(an))
			v.push_back(p + d * rads[ri] + Vector3.UP * ys[ri])
			nrm.push_back(d)
			var s := shades[ri] * tw
			col.push_back(Color(s, s, s, lim[ri]))
	_sync()
	# u растёт против угла (так ложится «вправо» на виде снаружи), v — вниз
	for ri in 4:
		for k in sides + 1:
			uv2[base + ri * (sides + 1) + k] = Vector2(u0 - tiles * float(k) / float(sides), v0 - ys[ri] / m)
	for ri in 3:
		for k in sides:
			var a := base + ri * (sides + 1) + k
			var b := a + sides + 1
			# по часовой, если смотреть снаружи (лицевая сторона в Godot)
			idx.push_back(a); idx.push_back(a + 1); idx.push_back(b)
			idx.push_back(a + 1); idx.push_back(b + 1); idx.push_back(b)

## Плоская фигура: c — центр, ux/uy — оси в плоскости, лицом в сторону want.
func _ppoly(c: Vector3, ux: Vector3, uy: Vector3, pts: PackedVector2Array, color: Color, want: Vector3) -> void:
	var base := v.size()
	v.push_back(c); nrm.push_back(want); col.push_back(color)
	for q in pts:
		v.push_back(c + ux * q.x + uy * q.y); nrm.push_back(want); col.push_back(color)
	var n := pts.size()
	var flip := (uy.cross(ux)).dot(want) < 0.0
	for k in n:
		var i1 := base + 1 + k
		var i2 := base + 1 + (k + 1) % n
		idx.push_back(base)
		if flip:
			idx.push_back(i2); idx.push_back(i1)
		else:
			idx.push_back(i1); idx.push_back(i2)

func _ngon(n: int, rad: float, rot: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n:
		var an := rot + TAU * k / n
		out.push_back(Vector2(cos(an) * rad, sin(an) * rad))
	return out

func _prop(ptype: int, p: Vector3, yaw: float, pvar: int) -> void:
	# входы у домов конструктора строит сам конструктор — точка из данных говорит ему, где дверь
	if ptype >= 21 and ptype <= 24 and HouseBuilder.in_region(_org.x + p.x, _org.z + p.z):
		_ent_props.append([Vector2(p.x, p.z), yaw, ptype])
		return
	# лавка — к ближней дорожке, сиденьем к ней; знак — на край ближней проезжей части, лицом к встречным машинам
	if ptype == 7 or ptype == 5:
		var nr := _nearest_road(Vector2(p.x, p.z), 1 if ptype == 7 else 0, 8.0 if ptype == 7 else 12.0)
		if not nr.is_empty():
			var ax: Vector3 = nr[1]
			var side: Vector2 = nr[2]
			var q := Vector2(ax.x, ax.z) + side * (float(nr[3]) + (0.6 if ptype == 7 else 0.45))
			var gy := CityData.height_at(_org.x + q.x, _org.z + q.y)
			p = Vector3(q.x, maxf(gy, ax.y - 0.05), q.y)
			var fv := -side if ptype == 7 else Vector2(-side.y, side.x)
			yaw = rad_to_deg(atan2(fv.x, fv.y))
	var th := deg_to_rad(yaw)
	var f := Vector3(sin(th), 0.0, cos(th))
	var r := Vector3(f.z, 0.0, -f.x)
	var up := Vector3.UP
	p.y -= 0.15
	_plain()
	match ptype:
		1:  # фонарь
			if pvar == 1:   # парковый
				_ppole(p, p + up * 3.9, 0.06, 0.045, METAL_DARK)
				_pbox(p + up * 4.05, r * 0.16, up * 0.14, f * 0.16, Color(0.85, 0.83, 0.74))
				_lamp_glow(p + up * 4.05, p.y + 0.15, 7.5, 0.40, pvar + int(p.x * 3.0))
			else:
				var top := p + up * 9.0
				_ppole(p, top, 0.14, 0.08, POLE_COLOR)
				var tip := top + f * 1.9 + up * 0.5
				_ppole(top - up * 0.1, tip, 0.05, 0.04, POLE_COLOR, 4)
				_pbox(tip + f * 0.25 - up * 0.02, r * 0.14, up * 0.06, f * 0.36, Color(0.80, 0.80, 0.76))
				_lamp_glow(tip + f * 0.25 - up * 0.10, p.y + 0.15, 14.0, 0.62, int(p.x * 0.05) + int(p.z * 0.05))
		2:  # столб ЛЭП
			var top := p + up * 8.6
			_mt(CityTex.G01, M_TILE)
			_pbox(p + up * 4.3, r * 0.11, up * 4.3, f * 0.11, _tm(CityTex.G01, 0.32))
			_plain()
			_pbox(top - up * 0.5, r * 0.05, up * 0.05, f * 0.75, METAL_DARK * 2.0)
			if pvar == 1:
				_pbox(top - up * 1.2, r * 0.05, up * 0.05, f * 0.55, METAL_DARK * 2.0)
		3:  # светофор
			_ppole(p, p + up * 3.6, 0.065, 0.055, METAL_DARK * 1.6)
			var hc := p + up * 3.05 + f * 0.02
			_pbox(hc, r * 0.16, up * 0.48, f * 0.11, METAL_DARK)
			var tl: Array[Color] = [Color(0.30, 0.06, 0.05), Color(0.30, 0.22, 0.04), Color(0.04, 0.24, 0.10)]
			var lit := 0 if (int(absf(yaw) / 45.0 + 0.5) % 2) == 0 else 2   # пока без переключения: одна ось красная, другая зелёная
			var bright: Array[Color] = [Color(1.0, 0.16, 0.10), Color(1.0, 0.72, 0.10), Color(0.12, 0.95, 0.35)]
			for k in 3:
				var lc := hc + up * (0.31 - 0.31 * k) + f * 0.115
				_ppoly(lc, r, up, _ngon(8, 0.105), bright[k] if k == lit else tl[k], f)
				if k == lit:
					_glow_quad(lc + f * 0.02, r * 0.11, up * 0.11, bright[k] * 0.8)
			_pbox(p + up * 2.25, r * 0.10, up * 0.20, f * 0.07, METAL_DARK)
		4:  # пешеходный светофор
			_ppole(p, p + up * 2.7, 0.05, 0.045, METAL_DARK * 1.6)
			var hc := p + up * 2.45
			_pbox(hc, r * 0.13, up * 0.27, f * 0.09, METAL_DARK)
			_ppoly(hc + up * 0.13 + f * 0.095, r, up, _ngon(4, 0.12, PI / 4.0), Color(0.55, 0.08, 0.06), f)
			_ppoly(hc - up * 0.13 + f * 0.095, r, up, _ngon(4, 0.12, PI / 4.0), Color(0.06, 0.42, 0.16), f)
		5:  # дорожный знак
			_ppole(p, p + up * 2.95, 0.032, 0.032, SIGN_WHITE * 0.8, 4)
			var c := p + up * 2.5 + f * 0.04
			var sq := PI / 4.0
			var back: PackedVector2Array
			match pvar:
				0, 8, 9:  # синий квадрат: переход, парковка, остановка
					back = _ngon(4, 0.5, sq)
					_ppoly(c, r, up, back, SIGN_BLUE, f)
					if pvar == 0:
						_ppoly(c + f * 0.006 - up * 0.04, r, up, _ngon(3, 0.30, PI / 2.0), SIGN_WHITE, f)
					else:
						_ppoly(c + f * 0.006, r, up, _ngon(4, 0.26, sq), SIGN_WHITE, f)
				1:  # уступи дорогу
					back = _ngon(3, 0.52, -PI / 2.0)
					_ppoly(c, r, up, back, SIGN_RED, f)
					_ppoly(c + f * 0.006, r, up, _ngon(3, 0.33, -PI / 2.0), SIGN_WHITE, f)
				2:  # главная дорога
					back = _ngon(4, 0.48)
					_ppoly(c, r, up, back, SIGN_WHITE, f)
					_ppoly(c + f * 0.006, r, up, _ngon(4, 0.33), SIGN_YELLOW, f)
				3:  # стоп
					back = _ngon(8, 0.40, PI / 8.0)
					_ppoly(c, r, up, back, SIGN_WHITE, f)
					_ppoly(c + f * 0.006, r, up, _ngon(8, 0.36, PI / 8.0), SIGN_RED, f)
				4:  # въезд запрещён
					back = _ngon(12, 0.36)
					_ppoly(c, r, up, back, SIGN_RED, f)
					_ppoly(c + f * 0.006, r * 2.6, up * 0.55, _ngon(4, 0.14, sq), SIGN_WHITE, f)
				5:  # запрещающий
					back = _ngon(12, 0.36)
					_ppoly(c, r, up, back, SIGN_RED, f)
					_ppoly(c + f * 0.006, r, up, _ngon(12, 0.26), SIGN_WHITE, f)
				6:  # предписывающий
					back = _ngon(12, 0.36)
					_ppoly(c, r, up, back, SIGN_BLUE, f)
					_ppoly(c + f * 0.006 + up * 0.02, r * 0.6, up, _ngon(3, 0.22, PI / 2.0), SIGN_WHITE, f)
				_:  # предупреждающий
					back = _ngon(3, 0.52, PI / 2.0)
					_ppoly(c, r, up, back, SIGN_RED, f)
					_ppoly(c + f * 0.006, r, up, _ngon(3, 0.34, PI / 2.0), SIGN_WHITE, f)
			_ppoly(c - f * 0.004, r, up, back, SIGN_BACK, -f)
		6:  # остановка: навес лицом к дороге
			var glass := Color(0.30, 0.36, 0.40) if pvar == 0 else Color(0.40, 0.34, 0.26)
			var frame := METAL_DARK * 1.8
			_pbox(p + up * 1.25 - f * 0.75, r * 2.0, up * 1.1, f * 0.03, glass)
			for s: float in [-1.0, 1.0]:
				_pbox(p + up * 1.25 + r * 2.0 * s - f * 0.15, r * 0.03, up * 1.1, f * 0.6, glass)
				_ppole(p + r * 2.0 * s + f * 0.45, p + r * 2.0 * s + f * 0.45 + up * 2.4, 0.04, 0.04, frame, 4)
				_ppole(p + r * 2.0 * s - f * 0.75, p + r * 2.0 * s - f * 0.75 + up * 2.4, 0.04, 0.04, frame, 4)
			_pbox(p + up * 2.45 - f * 0.1, r * 2.2, up * 0.05, f * 0.85, frame)
			_pbox(p + up * 0.6 - f * 0.5, r * 1.5, up * 0.03, f * 0.2, Color(0.45, 0.33, 0.20))
			_pbox(p + up * 0.3 - f * 0.5, r * 1.4, up * 0.3, f * 0.03, frame)
		7:  # лавка
			var wood := Color(0.46, 0.34, 0.21)
			_mt(CityTex.G08, M_TILE)
			_pbox(p + up * 0.58, r * 0.85, up * 0.03, f * 0.22, _rc(CityTex.G08, wood, 0.6))
			_pbox(p + up * 0.88 - f * 0.22, r * 0.85, up * 0.16, f * 0.025, _rc(CityTex.G08, wood, 0.6))
			_plain()
			for s: float in [-1.0, 1.0]:
				_pbox(p + up * 0.36 + r * 0.7 * s, r * 0.03, up * 0.36, f * 0.2, METAL_DARK * 1.5)
		8:  # урна; вид 1 — зелёный бак на колёсах у ворот
			if pvar == 1:
				_pbox(p + up * 0.70, r * 0.27, up * 0.50, f * 0.30, Color(0.14, 0.36, 0.20))
				_pbox(p + up * 1.23, r * 0.29, up * 0.03, f * 0.33, Color(0.11, 0.28, 0.16))
			else:
				_pbox(p + up * 0.55, r * 0.17, up * 0.40, f * 0.17, Color(0.16, 0.26, 0.18))
		9:  # качели
			var pc: Color = [Color(0.70, 0.16, 0.12), Color(0.16, 0.36, 0.62), Color(0.80, 0.62, 0.10)][pvar % 3]
			for s: float in [-1.0, 1.0]:
				_ppole(p + r * 1.3 * s + f * 0.7, p + r * 1.3 * s + up * 2.2, 0.04, 0.04, pc, 3)
				_ppole(p + r * 1.3 * s - f * 0.7, p + r * 1.3 * s + up * 2.2, 0.04, 0.04, pc, 3)
				_ppole(p + r * 0.45 * s + up * 2.2, p + r * 0.45 * s + up * 0.5, 0.012, 0.012, METAL_DARK * 2.0, 3)
			_ppole(p - r * 1.3 + up * 2.2, p + r * 1.3 + up * 2.2, 0.04, 0.04, pc, 3)
			_pbox(p + up * 0.5, r * 0.5, up * 0.02, f * 0.12, Color(0.45, 0.33, 0.20))
		10:  # горка
			var pc: Color = [Color(0.16, 0.36, 0.62), Color(0.70, 0.16, 0.12), Color(0.20, 0.50, 0.25)][pvar % 3]
			_pbox(p + up * 0.75 - f * 1.2, r * 0.45, up * 0.75, f * 0.45, pc * 0.8)
			_pq(p + up * 1.5 - f * 0.75 - r * 0.35, p + up * 1.5 - f * 0.75 + r * 0.35, p + up * 0.15 + f * 1.9 + r * 0.35, p + up * 0.15 + f * 1.9 - r * 0.35, Color(0.70, 0.72, 0.74), up + f * 0.5)
			_pq(p + up * 1.5 - f * 0.75 - r * 0.35, p + up * 1.5 - f * 0.75 + r * 0.35, p + up * 0.15 + f * 1.9 + r * 0.35, p + up * 0.15 + f * 1.9 - r * 0.35, pc, -up - f * 0.5)
		11:  # песочница
			var wood := _rc(CityTex.G08, Color(0.62, 0.45, 0.20), 0.5)
			_mt(CityTex.G08, M_TILE)
			for s: float in [-1.0, 1.0]:
				_pbox(p + up * 0.22 + r * 1.5 * s, r * 0.05, up * 0.14, f * 1.5, wood)
				_pbox(p + up * 0.22 + f * 1.5 * s, r * 1.5, up * 0.14, f * 0.05, wood)
			_mt(CityTex.A06, M_TILE)
			_pq(p + up * 0.26 - r * 1.45 - f * 1.45, p + up * 0.26 + r * 1.45 - f * 1.45, p + up * 0.26 + r * 1.45 + f * 1.45, p + up * 0.26 - r * 1.45 + f * 1.45, _tm(CityTex.A06, 0.40), up)
			_plain()
		12:  # турники
			var pc := Color(0.20, 0.42, 0.26)
			var hs: Array[float] = [2.3, 1.8, 1.3]
			for k in 4:
				_ppole(p + r * (k - 1.5) * 1.3, p + r * (k - 1.5) * 1.3 + up * (hs[mini(k, 2)] + 0.1), 0.04, 0.04, pc, 3)
			for k in 3:
				_ppole(p + r * (k - 1.5) * 1.3 + up * hs[k], p + r * (k - 0.5) * 1.3 + up * hs[k], 0.022, 0.022, METAL_DARK * 3.0, 3)
		13:  # футбольные ворота
			var hw := 2.5 if pvar == 0 else 3.66
			var gh := 2.0 if pvar == 0 else 2.44
			var wc := Color(0.86, 0.86, 0.84)
			for s: float in [-1.0, 1.0]:
				_ppole(p + r * hw * s, p + r * hw * s + up * gh, 0.05, 0.05, wc, 4)
				_ppole(p + r * hw * s + up * gh, p + r * hw * s - f * 1.2 + up * 0.15, 0.025, 0.025, wc, 3)
			_ppole(p - r * hw + up * gh, p + r * hw + up * gh, 0.05, 0.05, wc, 4)
		14:  # баскетбольное кольцо
			_ppole(p - f * 0.6, p - f * 0.6 + up * 3.3, 0.07, 0.06, METAL_DARK * 2.0, 4)
			_pbox(p - f * 0.45 + up * 3.25, r * 0.9, up * 0.52, f * 0.03, Color(0.84, 0.84, 0.82))
			_ppoly(p - f * 0.15 + up * 3.05, r, f, _ngon(8, 0.23), Color(0.85, 0.35, 0.10), up)
			_ppoly(p - f * 0.15 + up * 3.05, r, f, _ngon(8, 0.23), Color(0.85, 0.35, 0.10), -up)
		15:  # мусорные контейнеры у бетонной стенки
			var wallc := _tm(CityTex.G01, 0.30)
			_mt(CityTex.G01, M_TILE)
			_pbox(p + up * 0.9 - f * 0.9, r * 2.3, up * 0.9, f * 0.06, wallc)
			_pbox(p + up * 0.9 - r * 2.3, r * 0.06, up * 0.9, f * 0.9, wallc)
			_pbox(p + up * 0.9 + r * 2.3, r * 0.06, up * 0.9, f * 0.9, wallc)
			_mt(CityTex.G05, M_TILE)
			var bins: Array[Color] = [Color(0.15, 0.32, 0.20), Color(0.18, 0.26, 0.40), Color(0.34, 0.35, 0.36)]
			for k in 3:
				var bc: Color = _rc(CityTex.G05, bins[(k + pvar) % 3], 0.85)
				_pbox(p + up * 0.62 + r * (k - 1.0) * 1.4 - f * 0.2, r * 0.6, up * 0.55, f * 0.42, bc)
				_pbox(p + up * 1.21 + r * (k - 1.0) * 1.4 - f * 0.2, r * 0.63, up * 0.04, f * 0.45, bc * 0.75)
		16:  # бетонный блок
			_mt(CityTex.G01, M_TILE)
			_pbox(p + up * 0.42, r * 0.9, up * 0.30, f * 0.30, _tm(CityTex.G01, 0.30 if pvar == 0 else 0.42))
		17:  # столбик
			_ppole(p, p + up * 0.95, 0.07, 0.06, Color(0.30, 0.31, 0.32), 4)
		20:  # дерево
			_tree(p, pvar, yaw)
		21:  # подъезд многоэтажки: дверь, крыльцо, козырёк, боковая стенка, лампа
			var dc: Color = [Color(0.30, 0.31, 0.33), Color(0.36, 0.22, 0.15), Color(0.16, 0.30, 0.22)][pvar % 3]
			var conc := _tm(CityTex.G01, 0.34)
			_pbox(p + up * 1.22 + f * 0.03, r * 0.55, up * 1.05, f * 0.04, dc)
			_card(p + f * 0.071 - r * 0.55 + up * 0.17, p + f * 0.071 + r * 0.55 + up * 0.17, p + f * 0.071 + r * 0.55 + up * 2.27, p + f * 0.071 - r * 0.55 + up * 2.27, Color(0.5, 0.5, 0.5), f, CityTex.DOOR1)
			_mt(CityTex.G01, M_TILE)
			_pbox(p + up * 1.22 + f * 0.02, r * 0.68, up * 1.18, f * 0.02, conc * 0.8)
			_pbox(p + up * 0.14 + f * 0.8, r * 1.35, up * 0.14, f * 0.8, conc)
			_pbox(p + up * 2.62 + f * 0.85, r * 1.5, up * 0.07, f * 0.85, conc * 0.95)
			_pbox(p + up * 1.4 - r * 1.38 + f * 0.8, r * 0.07, up * 1.2, f * 0.8, conc * 0.9)
			_plain()
			_ppole(p + r * 1.36 + f * 1.5 + up * 0.25, p + r * 1.36 + f * 1.5 + up * 2.56, 0.045, 0.045, METAL_DARK * 1.6, 4)
			_glow_quad(p + up * 2.46 + f * 0.5, r * 0.12, f * 0.12, Color(1.0, 0.82, 0.55))
			_glow_pool(p + f * 1.2 + up * 0.36, 3.2, Color(1.0, 0.80, 0.52) * 0.30)
		22:  # дверь частного дома с крылечком
			_det = true
			var dc: Color = [Color(0.36, 0.22, 0.15), Color(0.80, 0.80, 0.77), Color(0.22, 0.26, 0.34), Color(0.20, 0.34, 0.24)][pvar % 4]
			_pbox(p + up * 1.2 + f * 0.03, r * 0.45, up * 1.0, f * 0.03, dc)
			_card(p + f * 0.062 - r * 0.45 + up * 0.2, p + f * 0.062 + r * 0.45 + up * 0.2, p + f * 0.062 + r * 0.45 + up * 2.2, p + f * 0.062 - r * 0.45 + up * 2.2, Color(0.5, 0.5, 0.5), f, CityTex.DOOR2 if pvar % 3 != 2 else CityTex.DOOR1)
			_mt(CityTex.G01, M_TILE)
			_pbox(p + up * 0.2 + f * 0.5, r * 0.75, up * 0.15, f * 0.5, _tm(CityTex.G01, 0.32))
			_plain()
			_pq(p + up * 2.45 - r * 0.85, p + up * 2.45 + r * 0.85, p + up * 2.2 + r * 0.85 + f * 0.9, p + up * 2.2 - r * 0.85 + f * 0.9, dc * 0.7, up)
			_det = false
		23:  # вход в магазин или учреждение: стеклянные двери, ступени, козырёк
			var cc: Color = [Color(0.20, 0.30, 0.52), Color(0.50, 0.14, 0.13), Color(0.16, 0.38, 0.24), Color(0.30, 0.31, 0.33)][pvar % 4]
			var conc := _tm(CityTex.G01, 0.36)
			_pbox(p + up * 1.3 + f * 0.03, r * 0.95, up * 1.15, f * 0.04, Color(0.16, 0.22, 0.28))
			_pbox(p + up * 1.3 + f * 0.02, r * 1.1, up * 1.3, f * 0.02, Color(0.75, 0.76, 0.78))
			for s: float in [-1.0, 1.0]:
				var o := r * 0.47 * s
				_card(p + f * 0.072 + o - r * 0.47 + up * 0.15, p + f * 0.072 + o + r * 0.47 + up * 0.15, p + f * 0.072 + o + r * 0.47 + up * 2.45, p + f * 0.072 + o - r * 0.47 + up * 2.45, Color(0.5, 0.5, 0.5), f, CityTex.DOOR3)
			_mt(CityTex.G01, M_TILE)
			_pbox(p + up * 0.22 + f * 0.9, r * 1.7, up * 0.14, f * 0.9, conc)
			_pbox(p + up * 0.07 + f * 1.05, r * 2.0, up * 0.10, f * 1.25, conc * 0.93)
			_plain()
			_pbox(p + up * 2.95 + f * 0.9, r * 1.9, up * 0.09, f * 0.95, cc)
		24:  # гаражные ворота
			_det = true
			var gc_: Color = [Color(0.40, 0.25, 0.18), Color(0.20, 0.34, 0.24), Color(0.42, 0.43, 0.44), Color(0.36, 0.24, 0.17), Color(0.22, 0.30, 0.42)][pvar % 5]
			var hg := _h(p.x, p.z, 24) % 100
			if hg < 25:
				_card(p + f * 0.03 - r * 1.2 + up * 0.15, p + f * 0.03 + r * 1.2 + up * 0.15, p + f * 0.03 + r * 1.2 + up * 2.27, p + f * 0.03 - r * 1.2 + up * 2.27, Color(0.5, 0.5, 0.5), f, CityTex.DOOR4)
			else:
				var gl := CityTex.G05 if hg < 70 else CityTex.G07
				_mt(gl, M_TILE)
				var gcol := _rc(gl, gc_, 0.85 if gl == CityTex.G05 else 0.2)
				_pq(p + f * 0.03 - r * 1.2 + up * 0.15, p + f * 0.03 + r * 1.2 + up * 0.15, p + f * 0.03 + r * 1.2 + up * 2.15, p + f * 0.03 - r * 1.2 + up * 2.15, gcol, f)
				_pq(p + f * 0.05 - r * 0.02 + up * 0.15, p + f * 0.05 + r * 0.02 + up * 0.15, p + f * 0.05 + r * 0.02 + up * 2.15, p + f * 0.05 - r * 0.02 + up * 2.15, gcol * 0.55, f)
				_pq(p + f * 0.05 - r * 1.26 + up * 2.15, p + f * 0.05 + r * 1.26 + up * 2.15, p + f * 0.05 + r * 1.26 + up * 2.27, p + f * 0.05 - r * 1.26 + up * 2.27, gcol * 0.6, f)
			_plain()
			_det = false
		25:  # клумба из покрышек
			_det = true
			var tyre := Color(0.07, 0.07, 0.08)
			var paint: Color = [tyre, Color(0.80, 0.80, 0.78), Color(0.20, 0.36, 0.60)][pvar % 3]
			for k in 3:
				var o := r * (k - 1.0) * 0.75 + f * (0.25 if k == 1 else 0.0)
				_pbox(p + o + up * 0.25, r * 0.33, up * 0.10, f * 0.33, paint)
				_pq(p + o + up * 0.36 - r * 0.24 - f * 0.24, p + o + up * 0.36 + r * 0.24 - f * 0.24, p + o + up * 0.36 + r * 0.24 + f * 0.24, p + o + up * 0.36 - r * 0.24 + f * 0.24, Color(0.24, 0.42, 0.20) if k != 1 else Color(0.62, 0.30, 0.36), up)
			_det = false
		26:  # сушилка для белья: два Т-образных столба и верёвки
			var pc := Color(0.30, 0.42, 0.50)
			for s: float in [-1.0, 1.0]:
				_ppole(p + r * 2.2 * s, p + r * 2.2 * s + up * 2.1, 0.04, 0.04, pc, 4)
				_ppole(p + r * 2.2 * s + up * 2.08 - f * 0.7, p + r * 2.2 * s + up * 2.08 + f * 0.7, 0.03, 0.03, pc, 3)
			_det = true
			for k in 3:
				var o := f * (k - 1.0) * 0.6 + up * 2.08
				_pq(p - r * 2.2 + o, p + r * 2.2 + o, p + r * 2.2 + o + up * 0.02, p - r * 2.2 + o + up * 0.02, Color(0.80, 0.80, 0.78), f)
			_det = false

# ---------- свет ----------
func _glow_quad(c: Vector3, a: Vector3, b: Vector3, color: Color) -> void:
	var base := gv.size()
	gv.push_back(c - a - b); gv.push_back(c + a - b); gv.push_back(c + a + b); gv.push_back(c - a + b)
	for _k in 4:
		gc.push_back(color)
	gi.push_back(base); gi.push_back(base + 1); gi.push_back(base + 2)
	gi.push_back(base); gi.push_back(base + 2); gi.push_back(base + 3)

## Только пятно света на земле (лампа у подъезда).
func _glow_pool(g: Vector3, radius: float, c: Color) -> void:
	var base := gv.size()
	gv.push_back(g); gc.push_back(c)
	for k in 8:
		var an := TAU * k / 8.0
		gv.push_back(g + Vector3(cos(an) * radius, 0.0, sin(an) * radius)); gc.push_back(Color(0, 0, 0))
	for k in 8:
		gi.push_back(base); gi.push_back(base + 1 + k); gi.push_back(base + 1 + (k + 1) % 8)

## Лампа: яркая точка и пятно света на земле. Часть ламп тёплые (натриевые), часть белые.
func _lamp_glow(head: Vector3, ground_y: float, radius: float, power: float, seed_i: int) -> void:
	var warm := (seed_i * 7 + 3) % 10 < 7
	var c := Color(1.0, 0.70, 0.36) if warm else Color(0.82, 0.90, 1.0)
	lamps.push_back(head)
	_glow_quad(head, Vector3(0.22, 0.0, 0.0), Vector3(0.0, 0.0, 0.22), c)
	_glow_quad(head, Vector3(0.22, 0.0, 0.0), Vector3(0.0, 0.16, 0.0), c)
	_glow_quad(head, Vector3(0.0, 0.0, 0.22), Vector3(0.0, 0.16, 0.0), c)
	var base := gv.size()
	var g := Vector3(head.x, ground_y + 0.26, head.z)
	gv.push_back(g); gc.push_back(c * power)
	for k in 12:
		var an := TAU * k / 12.0
		gv.push_back(g + Vector3(cos(an) * radius * 0.45, 0.0, sin(an) * radius * 0.45)); gc.push_back(c * power * 0.55)
	for k in 12:
		var an := TAU * k / 12.0
		gv.push_back(g + Vector3(cos(an) * radius, 0.0, sin(an) * radius)); gc.push_back(Color(0, 0, 0))
	for k in 12:
		var k2 := (k + 1) % 12
		gi.push_back(base); gi.push_back(base + 1 + k); gi.push_back(base + 1 + k2)
		gi.push_back(base + 1 + k); gi.push_back(base + 13 + k); gi.push_back(base + 13 + k2)
		gi.push_back(base + 1 + k); gi.push_back(base + 13 + k2); gi.push_back(base + 1 + k2)

# ---------- заборы ----------
const PROF_COLORS: Array[Color] = [Color(0.16, 0.33, 0.22), Color(0.36, 0.24, 0.17), Color(0.42, 0.13, 0.14), Color(0.45, 0.46, 0.47), Color(0.20, 0.30, 0.45)]
const WOOD_COLORS: Array[Color] = [Color(0.22, 0.40, 0.26), Color(0.40, 0.29, 0.19), Color(0.50, 0.47, 0.42)]
const BRICK_COLORS: Array[Color] = [Color(0.55, 0.25, 0.18), Color(0.78, 0.77, 0.73), Color(0.72, 0.60, 0.38)]
const BAR_COLORS: Array[Color] = [Color(0.10, 0.10, 0.11), Color(0.30, 0.20, 0.14), Color(0.14, 0.28, 0.18)]
const CONCRETE_COLORS: Array[Color] = [Color(0.55, 0.55, 0.53), Color(0.80, 0.80, 0.77), Color(0.78, 0.66, 0.62)]

## Точки вдоль линии примерно через step метров (концы отрезков сохраняются).
func _stations(pts: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.push_back(pts[0])
	for k in range(1, pts.size()):
		var a := pts[k - 1]
		var b := pts[k]
		var n := maxi(1, int(round(Vector2(b.x - a.x, b.z - a.z).length() / step)))
		for i in range(1, n + 1):
			out.push_back(a.lerp(b, float(i) / n))
	return out

## Стенка с двух сторон от y0 до y1 над землёй.
func _panel(a: Vector3, b: Vector3, y0: float, y1: float, color: Color) -> void:
	_wall(a, b, a.y + y0, b.y + y0, a.y + y1, b.y + y1, color)
	_wall(b, a, b.y + y0, a.y + y0, b.y + y1, a.y + y1, color)

## Стенка-карточка с двух сторон: картинка целиком на пролёт, низ картинки — на уровне земли.
func _panel_card(a: Vector3, b: Vector3, y0: float, y1: float, color: Color) -> void:
	var vb := (y1 - y0) / maxf(y1 - maxf(y0, 0.0), 0.01)   # низ картинки — у земли, ниже — повтор (не видно)
	for side in 2:
		var p := a if side == 0 else b
		var q := b if side == 0 else a
		var nb := v.size()
		_wall(p, q, p.y + y0, q.y + y0, p.y + y1, q.y + y1, color)
		if v.size() - nb != 4:
			continue
		_sync()
		var n0 := v.size() - 4
		# снаружи p справа, q слева
		uv2[n0] = Vector2(1.0, vb); uv2[n0 + 1] = Vector2(0.0, vb)
		uv2[n0 + 2] = Vector2(0.0, 0.0); uv2[n0 + 3] = Vector2(1.0, 0.0)

## Тонкая полоса (перекладина, проволока), видна с двух сторон.
func _strip(a: Vector3, b: Vector3, y0: float, y1: float, color: Color) -> void:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var n := Vector3(d.z, 0.0, -d.x)
	var up0 := Vector3(0.0, y0, 0.0)
	var up1 := Vector3(0.0, y1, 0.0)
	_pq(a + up0, b + up0, b + up1, a + up1, color, n)

func _cwall(a: Vector3, b: Vector3, h: float) -> void:
	var a1 := a + Vector3(0.0, h, 0.0)
	var b1 := b + Vector3(0.0, h, 0.0)
	var a0 := a - Vector3(0.0, 0.4, 0.0)
	var b0 := b - Vector3(0.0, 0.4, 0.0)
	for t: Array in [[a0, b0, b1], [a0, b1, a1], [b0, a0, a1], [b0, a1, b1]]:
		cv.push_back(t[0]); cv.push_back(t[1]); cv.push_back(t[2])

## Столбик. Тонкий — трёхгранный, толстый — четыре стенки и крышка, развёрнут вдоль забора.
func _post(p: Vector3, half: float, h: float, color: Color, dir: Vector3 = Vector3.RIGHT) -> void:
	if half < 0.06:
		_ppole(p - Vector3(0.0, 0.2, 0.0), p + Vector3(0.0, h, 0.0), half, half, color, 3)
		return
	var c := p + Vector3(0.0, h * 0.5 - 0.1, 0.0)
	var ax := dir * half
	var az := Vector3(dir.z, 0.0, -dir.x) * half
	var ay := Vector3(0.0, h * 0.5 + 0.1, 0.0)
	for s: float in [-1.0, 1.0]:
		_pq(c + ax * s - ay - az, c + ax * s + ay - az, c + ax * s + ay + az, c + ax * s - ay + az, color, ax * s)
		_pq(c + az * s - ax - ay, c + az * s + ax - ay, c + az * s + ax + ay, c + az * s - ax + ay, color * 0.9, az * s)
	_pq(c + ay - ax - az, c + ay + ax - az, c + ay + ax + az, c + ay - ax + az, color * 1.08, Vector3.UP)

func _dir_at(st: PackedVector3Array, k: int) -> Vector3:
	var a := st[maxi(k - 1, 0)]
	var b := st[mini(k + 1, st.size() - 1)]
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.RIGHT

## Живая изгородь: карточки веточек (атлас гроздей 2×2) по бокам и сверху, лицом наружу с разбросом.
func _hedge_cards(a: Vector3, b: Vector3, h: float) -> void:
	var L := Vector2(b.x - a.x, b.z - a.z).length()
	if L < 0.2:
		return
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z) / L
	var nside := Vector3(d.z, 0.0, -d.x)
	var hh := maxf(h, 0.6)
	var ns := maxi(1, int(L / 0.3))
	var rows := maxi(1, int(hh / 0.36))
	for i in ns:
		var t := (i + 0.5) / ns
		var base := a.lerp(b, t)
		var hs := _h(base.x, base.z, 61)
		for side: float in [-1.0, 1.0]:
			for r in rows:
				var z := (r + 0.55) * hh / rows
				var rr := float((hs >> (r * 3 + (4 if side > 0 else 0))) & 63) / 63.0
				var c := base + nside * side * (0.40 + 0.08 * rr) + Vector3(0.0, z, 0.0) + d * (rr - 0.5) * 0.2
				var out := (nside * side + Vector3(0.0, 0.25, 0.0) + d * (rr - 0.5) * 0.8).normalized()
				_hedge_card(c, out, 0.62 + 0.18 * rr, hs + r * 7 + int(side), 0.55 + 0.45 * (z / hh))
		# верх
		for j in 2:
			var rr2 := float((hs >> (j * 5 + 9)) & 63) / 63.0
			var c2 := base + nside * ((rr2 - 0.5) * 0.6) + Vector3(0.0, hh + 0.05, 0.0)
			var up := (Vector3.UP + nside * (rr2 - 0.5) * 0.9 + d * 0.2).normalized()
			_hedge_card(c2, up, 0.7, hs + j * 13, 1.0)

func _hedge_card(c: Vector3, face: Vector3, sz: float, seed_i: int, ao: float) -> void:
	var g := Vector3.UP - face * face.y
	if g.length_squared() < 0.01:
		g = Vector3(face.z, 0.0, -face.x) if absf(face.y) < 0.99 else Vector3.RIGHT
	g = g.normalized()
	var tw := float(absi(seed_i * 7919) % 100) / 100.0
	g = g.rotated(face, (tw - 0.5) * 1.6)
	var rt := g.cross(face).normalized()
	var ci := absi(seed_i) % 4
	var u0 := float(ci % 2) * 0.5
	var v0 := float(ci / 2) * 0.5
	var k := hv.size()
	var p0 := c - rt * sz * 0.5 - g * sz * 0.5
	hv.push_back(p0); hv.push_back(p0 + rt * sz); hv.push_back(p0 + rt * sz + g * sz); hv.push_back(p0 + g * sz)
	hu.push_back(Vector2(u0 + 0.002, v0 + 0.498)); hu.push_back(Vector2(u0 + 0.498, v0 + 0.498))
	hu.push_back(Vector2(u0 + 0.498, v0 + 0.002)); hu.push_back(Vector2(u0 + 0.002, v0 + 0.002))
	var nn := (face * 0.7 + Vector3.UP * 0.3).normalized()
	var col := Color(clampf(ao, 0.3, 1.0), 0.12, tw, 1.0)
	for _i in 4:
		hn.push_back(nn)
		hc.push_back(col)
	hi.push_back(k); hi.push_back(k + 1); hi.push_back(k + 2)
	hi.push_back(k); hi.push_back(k + 2); hi.push_back(k + 3)

func _fence(pts: PackedVector3Array, ftype: int, fvar: int, h: float) -> void:
	if pts.size() < 2:
		return
	var seed_i := int(pts[0].x * 7.0) + int(pts[0].z * 13.0)
	var shade := 0.92 + 0.12 * float(seed_i & 7) / 7.0
	_plain()
	match ftype:
		1:  # бетонные плиты: каждая плита — картинка панели с узором
			var st := _stations(pts, 2.5)
			var c := _rc(CityTex.G02, CONCRETE_COLORS[fvar % 3], 0.35, shade)
			_mt(CityTex.G02, M_CARD)
			for k in range(1, st.size()):
				_panel_card(st[k - 1], st[k], -0.5, h, c * (1.0 if k % 2 == 0 else 0.95))
			_plain()
		2, 7:  # профнастил или кирпич со столбами
			var st := _stations(pts, 3.0)
			var c: Color = (PROF_COLORS[fvar % 5] if ftype == 2 else BRICK_COLORS[fvar % 3]) * shade
			var metal := ftype == 2 and fvar == 3
			var BL: Array[int] = [CityTex.B01, CityTex.B02, CityTex.B03]
			if ftype == 2:
				_mt(CityTex.G03, M_TINT)
			else:
				_mt(BL[fvar % 3], M_TILE)
				c = Color(0.5, 0.5, 0.5) * shade
			for k in range(1, st.size()):
				_panel(st[k - 1], st[k], -0.5, h, c)
			_det = true
			var pl: int = BL[absi(fvar + seed_i) % 3] if ftype == 2 else BL[fvar % 3]
			if metal:
				_plain()
			else:
				_mt(pl, M_TILE)
			var pc: Color = METAL_DARK * 1.6 if metal else Color(0.46, 0.46, 0.46)
			for k in st.size():
				_post(st[k], 0.05 if metal else 0.20, h + 0.14, pc, _dir_at(st, k))
			_plain()
			_det = false
		3:  # штакетник (пока сплошной: старые доски)
			var st := _stations(pts, 2.5)
			var c := _rc(CityTex.G08, WOOD_COLORS[fvar % 3], 0.5, shade)
			_mt(CityTex.G08, M_TILE)
			for k in range(1, st.size()):
				_panel(st[k - 1], st[k], 0.08, h, c * (1.0 if k % 2 == 0 else 0.95))
			_det = true
			for q in st:
				_post(q, 0.05, h + 0.08, c * 0.75)
			_plain()
			_det = false
		4, 5, 9:  # сетка, прутья, низкое ограждение: видно насквозь
			var step := 2.5 if ftype != 9 else 2.0
			var st := _stations(pts, step)
			var c := Color(0.42, 0.44, 0.45)
			if ftype == 5:
				c = BAR_COLORS[fvar % 3]
			elif ftype == 9:
				c = Color(0.82, 0.82, 0.80) if fvar % 2 == 0 else Color(0.20, 0.42, 0.26)
			for k in range(1, pts.size()):
				_cwall(pts[k - 1], pts[k], h)
			_det = true
			for q in st:
				_post(q, 0.035 if ftype != 5 else 0.05, h + 0.05, c)
			for k in range(1, st.size()):
				var a := st[k - 1]
				var b := st[k]
				_strip(a, b, h - 0.07, h - 0.02, c)
				if ftype == 9:
					_strip(a, b, h * 0.45, h * 0.45 + 0.04, c)
					continue
				_strip(a, b, 0.12, 0.17, c)
				if ftype == 4:
					_strip(a, b, h * 0.5, h * 0.5 + 0.03, c)
					# сетка-рабица: полотно с вырезом (видно насквозь)
					_mt(CityTex.G06, M_CUT)
					_strip(a, b, 0.12, h - 0.05, Color(0.55, 0.55, 0.55))
					_plain()
				else:
					var nb := maxi(2, int(a.distance_to(b) / 0.42))
					var dn := (b - a) / nb
					var wd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized() * 0.015
					for i in range(1, nb):
						var q := a + dn * i
						_strip(q - wd, q + wd, 0.17, h - 0.07, c)
			_det = false
		6:  # живая изгородь
			var leafy := HouseBuilder.in_region(_org.x + pts[0].x, _org.z + pts[0].z)
			var c := Color(0.17, 0.32, 0.16) * shade
			if leafy:
				c = Color(0.06, 0.13, 0.05)          # тёмная сердцевина, снаружи — листва карточками
			for k in range(1, pts.size()):
				var a := pts[k - 1]
				var b := pts[k]
				var d := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
				var n := Vector3(d.z, 0.0, -d.x) * (0.36 if leafy else 0.45)
				if leafy:
					_hedge_cards(a, b, h)
				var up := Vector3(0.0, h, 0.0)
				var dn := Vector3(0.0, 0.4, 0.0)
				_pq(a + n - dn, b + n - dn, b + n + up, a + n + up, c, n)
				_pq(a - n - dn, b - n - dn, b - n + up, a - n + up, c * 0.9, -n)
				_pq(a - n + up, b - n + up, b + n + up, a + n + up, c * 1.1, Vector3.UP)
		8:  # отбойник
			var c := Color(0.62, 0.64, 0.65)
			for k in range(1, pts.size()):
				_panel(pts[k - 1], pts[k], 0.45, 0.78, c)
			_det = true
			for q in _stations(pts, 2.0):
				_post(q, 0.04, 0.7, c * 0.7)
			_det = false
		10:  # ворота с калиткой: кованые (картинка) или профлист
			var c := PROF_COLORS[fvar % 5] * 0.82
			var a := pts[0]
			var b := pts[pts.size() - 1]
			if _h(a.x, a.z, 10) % 100 < 35:
				_mt(CityTex.DOOR5, M_CARD)
				for k in range(1, pts.size()):
					_panel_card(pts[k - 1], pts[k], 0.06, h, Color(0.5, 0.5, 0.5))
			else:
				_mt(CityTex.G03, M_TINT)
				for k in range(1, pts.size()):
					_panel(pts[k - 1], pts[k], 0.06, h, c)
			_plain()
			var gd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
			_post(a, 0.09, h + 0.18, METAL_DARK * 1.4, gd)
			_post(b, 0.09, h + 0.18, METAL_DARK * 1.4, gd)
			_post(a.lerp(b, 0.76), 0.07, h + 0.18, METAL_DARK * 1.4, gd)
			_det = true
			_strip(a, b, h - 0.25, h - 0.19, c * 1.5)
			_strip(a, b, 0.35, 0.41, c * 1.5)
			_det = false
		12:  # жёлтая газовая труба на опорах; над воротами поднимается аркой
			_det = true
			var c := Color(0.82, 0.66, 0.10)
			var uph := Vector3(0.0, h, 0.0)
			for k in range(1, pts.size()):
				_ppole(pts[k - 1] + uph, pts[k] + uph, 0.035, 0.035, c, 3)
			if h > 3.0:
				_ppole(pts[0] + Vector3(0.0, 2.3, 0.0), pts[0] + uph, 0.035, 0.035, c, 3)
				_ppole(pts[pts.size() - 1] + Vector3(0.0, 2.3, 0.0), pts[pts.size() - 1] + uph, 0.035, 0.035, c, 3)
			else:
				for q in _stations(pts, 6.0):
					_ppole(q - Vector3(0.0, 0.2, 0.0), q + uph, 0.025, 0.025, Color(0.40, 0.40, 0.40), 3)
			_det = false
		_:  # стена, подпорная стена: бетон или старый кирпич
			var wl := CityTex.G01 if _h(pts[0].x, pts[0].z, 11) % 100 < 65 else CityTex.B04
			_mt(wl, M_TILE)
			var c := _tm(wl, 0.28 if wl == CityTex.G01 else 0.12, shade)
			for k in range(1, pts.size()):
				_panel(pts[k - 1], pts[k], -0.5, h, c)
			_plain()

# ---------- деревья (пока простыми формами) ----------
## Крона-«капля»: верхушка, два кольца и низ. Нормали наружу, верх светлее.
func _crown(c: Vector3, rx: float, ry: float, color: Color, rot: float) -> void:
	_plain()
	var base := v.size()
	var rings: Array = [[0.0, 1.0], [0.72, 0.50], [1.0, -0.12], [0.55, -0.80]]
	var shades: Array[float] = [1.18, 1.06, 0.92, 0.72]
	var seg := 5
	v.push_back(c + Vector3(0.0, ry, 0.0)); nrm.push_back(Vector3.UP); col.push_back(color * shades[0])
	for ri in range(1, 4):
		for k in seg:
			var an := rot + TAU * (k + 0.5 * (ri % 2)) / seg
			var d := Vector3(cos(an), 0.0, sin(an))
			var rr: float = rings[ri][0]
			var yy: float = rings[ri][1]
			v.push_back(c + d * rx * rr + Vector3(0.0, ry * yy, 0.0))
			nrm.push_back((d * rr + Vector3(0.0, yy * 0.8, 0.0)).normalized())
			col.push_back(color * shades[ri])
	for k in seg:
		idx.push_back(base); idx.push_back(base + 1 + (k + 1) % seg); idx.push_back(base + 1 + k)
	for ri in range(1, 3):
		var a0 := base + 1 + (ri - 1) * seg
		var b0 := a0 + seg
		for k in seg:
			var k2 := (k + 1) % seg
			var kb := k if ri % 2 == 1 else k2
			var kb2 := (kb + seg - 1) % seg if ri % 2 == 0 else (k + 1) % seg
			# две полосы треугольников между соседними кольцами (кольца сдвинуты на полшага)
			if ri % 2 == 1:
				idx.push_back(a0 + k); idx.push_back(a0 + k2); idx.push_back(b0 + k2)
				idx.push_back(a0 + k); idx.push_back(b0 + k2); idx.push_back(b0 + k)
			else:
				idx.push_back(a0 + k); idx.push_back(a0 + k2); idx.push_back(b0 + k)
				idx.push_back(a0 + k2); idx.push_back(b0 + k2); idx.push_back(b0 + k)
	# низ кроны
	var l0 := base + 1 + 2 * seg
	for k in range(1, seg - 1):
		idx.push_back(l0); idx.push_back(l0 + k); idx.push_back(l0 + k + 1)

const TREE_NOM: Array[float] = [8.9, 17.0, 13.6, 11.6, 11.8, 5.2, 9.5]

## Дерево. species: младшие 3 бита — порода, старшие 5 — высота по карте крон (метры минус 2; 0 = нет данных).
func _tree(p: Vector3, species: int, yaw: float) -> void:
	var hsh_i := int(absf(p.x) * 31.0 + absf(p.z) * 17.0 + yaw)
	var sc := 0.82 + 0.40 * float(hsh_i % 16) / 15.0
	var hk := species >> 3
	species = species & 7
	if hk > 0:
		sc = clampf(float(hk + 2) / TREE_NOM[mini(species, 6)], 0.35, 2.4)
	var tint := 0.88 + 0.24 * float((hsh_i / 16) % 8) / 7.0
	var rot := deg_to_rad(yaw)
	# в центре — настоящее дерево (RealTrees), здесь только невидимый ствол для столкновений
	var hgt := float(hk + 2) if hk > 0 else TREE_NOM[mini(species, 6)] * sc
	var rk := RealTrees.kind_for(species, hgt)
	if rk >= 0 and RealTrees.in_region(_org.x + p.x, _org.z + p.z):
		rtrees.append([p, rk, hgt, rot + float(hsh_i % 628) * 0.01])
		var tr := 0.22 + 0.10 * clampf((hgt - 8.0) / 10.0, 0.0, 1.0)
		_cwall(p + Vector3(-tr, 0, 0), p + Vector3(tr, 0, 0), 2.5)
		_cwall(p + Vector3(0, 0, -tr), p + Vector3(0, 0, tr), 2.5)
		return
	var up := Vector3.UP
	# кора по породе; крона пока простой формой
	var BK: Array[int] = [CityTex.Z04, CityTex.Z01, CityTex.Z06, CityTex.Z03, CityTex.Z05, CityTex.Z04, CityTex.Z06]
	var bl: int = BK[mini(species, 6)]
	if species == 0 or species > 6:
		bl = [CityTex.Z04, CityTex.Z02, CityTex.Z07][absi(hsh_i) % 3]
	if species == 5:
		bl = CityTex.Z02
	# побелка низа ствола: у дворовых, уличных и парковых деревьев примерно у половины, в лесу и в поле нет
	var cov := CityData.cover_at_cell(_cc.x * CityData.CPC + int(floor(p.x / CityData.CELL)), _cc.y * CityData.CPC + int(floor(p.z / CityData.CELL)))
	var lime := (cov == 0 or cov == 1 or cov == 5 or cov == 9) and (hsh_i / 7) % 100 < 55 and bl != CityTex.Z05 and bl != CityTex.Z06
	match species:
		1:  # пирамидальный тополь
			_trunk(p, 3.0 * sc, 0.20, 0.14, bl, sc, lime, hsh_i)
			_crown(p + up * 9.5 * sc, 1.5 * sc, 7.5 * sc, Color(0.20, 0.36, 0.17) * tint, rot)
		2:  # сосна
			_trunk(p, 10.0 * sc, 0.19, 0.11, bl, sc, false, hsh_i)
			_crown(p + up * 11.0 * sc, 2.9 * sc, 2.6 * sc, Color(0.12, 0.27, 0.17) * tint, rot)
		3:  # каштан, старое большое дерево
			_trunk(p, 3.4 * sc, 0.32, 0.22, bl, sc, lime, hsh_i)
			_crown(p + up * 7.2 * sc, 4.4 * sc, 4.4 * sc, Color(0.17, 0.33, 0.14) * tint, rot)
		4:  # берёза
			_trunk(p, 5.5 * sc, 0.12, 0.08, bl, sc, lime, hsh_i)
			_crown(p + up * 8.2 * sc, 2.2 * sc, 3.6 * sc, Color(0.30, 0.46, 0.20) * tint, rot)
		5:  # плодовое, невысокое
			_trunk(p, 1.7 * sc, 0.10, 0.08, bl, sc, lime, hsh_i)
			_crown(p + up * 3.3 * sc, 2.0 * sc, 1.9 * sc, Color(0.24, 0.42, 0.18) * tint, rot)
		6:  # ель
			_trunk(p, 1.4 * sc, 0.14, 0.12, bl, sc, false, hsh_i)
			_plain()
			var cb := v.size()
			var cc := Color(0.10, 0.24, 0.16) * tint
			v.push_back(p + up * 9.5 * sc); nrm.push_back(up); col.push_back(cc * 1.15)
			for k in 6:
				var an := rot + TAU * k / 6.0
				var d := Vector3(cos(an), 0.0, sin(an))
				v.push_back(p + d * 2.3 * sc + up * 1.0 * sc); nrm.push_back((d + up * 0.3).normalized()); col.push_back(cc * 0.8)
			for k in 6:
				idx.push_back(cb); idx.push_back(cb + 1 + (k + 1) % 6); idx.push_back(cb + 1 + k)
		_:  # липа, клён, акация
			_trunk(p, 2.8 * sc, 0.20, 0.15, bl, sc, lime, hsh_i)
			_crown(p + up * 5.6 * sc, 3.1 * sc, 3.3 * sc, Color(0.19, 0.37, 0.16) * tint, rot)
