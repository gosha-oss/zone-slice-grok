extends Node3D
class_name PilotGreen
## Живая зелень площади (формы газонов и клумб — world/pilot/*_green.json, их пишет сборщик площади в Blender).
##  • Газон — объёмный «ворс» (pilot_lawn.gdshader): поверхность газона рисуется слоями, в каждом слое — сечения
##    травинок (тысячи на м², у каждой своя высота, оттенок, наклон, сухой кончик). Нижний слой — подложка; вдали
##    слоёв меньше, за 42 м только подложка, которая там уже совпадает с фото газона (sq_lawn в модели площади).
##  • Сорняки рядом с героем — клевер пятнами, одуванчики, подорожник (настоящие листья из своей текстуры).
##  • Клумбы — земля с мульчей (материал sq_flowers в pilot.gd) и кустики бегонии: 4 формы кустика, у каждого
##    своя окраска цветков (красная/коралловая — по месту на клумбе), поворот и рост. Вблизи полный кустик,
##    дальше облегчённый, за 48 м — картинка клумбы на земле.
## Всё ставится квадратами по 6 м; раз в 0,25 с у квадрата меняется число видимых слоёв/кустиков по расстоянию.

const TILE := 6.0
const SHELLS := 24
const BED_MARGIN := 0.24
const BEGONIA_STEP := 0.20
const BEGONIA_NEAR := 15.0
const BEGONIA_FAR := 48.0
const WEED_FAR := 26.0

var origin := Vector2.ZERO
var u := Vector2.RIGHT
var n := Vector2.DOWN
var base_y := 0.0
var data: Dictionary = {}
var _shell_tiles: Array = []     # [MultiMeshInstance3D, центр]
var _plant_tiles: Array = []     # [MMI ближний, MMI дальний, центр, число]
var _weed_tiles: Array = []      # [MMI, центр, число]
var _t := 0.0
static var _base_mat: ShaderMaterial
static var _wear := PackedVector4Array()

## Материал нижнего слоя газона (подложка/фото вдали) — им же рисуется sq_lawn в модели площади.
static func lawn_base_material() -> ShaderMaterial:
	if _base_mat == null:
		_base_mat = ShaderMaterial.new()
		_base_mat.shader = load("res://world/pilot/pilot_lawn.gdshader")
		_base_mat.set_shader_parameter("is_base", true)
		_base_mat.set_shader_parameter("lawn_far", load("res://textures/pilot/lawn_ph.jpg"))
		_base_mat.set_shader_parameter("blades", load("res://textures/pilot/lawn_blades.png"))
	return _base_mat

func setup(o: Vector2, uu: Vector2, nn: Vector2, y: float, path: String) -> void:
	origin = o; u = uu; n = nn; base_y = y
	if not FileAccess.file_exists(path):
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(path))
	_make_wear()
	_build_lawn()
	_build_weeds()
	_build_beds()

func _w(s: float, d: float) -> Vector2:
	return origin + u * s + n * d

func lawn_z(d: float) -> float:
	var lz: Dictionary = data["lawn_z"]
	var t := clampf((d - float(lz["d0"])) / (float(lz["d1"]) - float(lz["d0"])), 0.0, 1.0)
	return lerpf(float(lz["z0"]), float(lz["z1"]), t)

## Клумба: доля «радиуса» суперэллипса (0 — центр, 1 — край) и высота холмика.
func bed_k(b: Array, s: float, d: float) -> float:
	var cs := (float(b[0]) + float(b[1])) * 0.5
	var cd := (float(b[2]) + float(b[3])) * 0.5
	var rs := (float(b[1]) - float(b[0])) * 0.5
	var rd := (float(b[3]) - float(b[2])) * 0.5
	var e := 2.0 / float(data["bed_exp"])
	return pow(pow(absf((s - cs) / rs), e) + pow(absf((d - cd) / rd), e), 1.0 / e)

func bed_h(k: float) -> float:
	var r: Array = data["bed_rings"]
	if k >= float(r[0][0]):
		return 0.0
	for i in r.size() - 1:
		var k0 := float(r[i][0]); var k1 := float(r[i + 1][0])
		if k <= k0 and k >= k1:
			return lerpf(float(r[i][1]), float(r[i + 1][1]), (k0 - k) / maxf(0.001, k0 - k1))
	return float(r[r.size() - 1][1])

## 9 — не клумба; иначе доля «радиуса» клумбы (grow — запас вокруг клумбы, м).
func _bed_at(s: float, d: float, grow: float) -> float:
	for b: Array in data["beds"]:
		if s >= float(b[0]) - grow and s <= float(b[1]) + grow and d >= float(b[2]) - grow and d <= float(b[3]) + grow:
			var k := bed_k(b, s, d)
			if k < 1.0 + grow / maxf(0.5, (float(b[1]) - float(b[0])) * 0.5):
				return k
	return 9.0

func _rnd(i: int, j: int, salt: int) -> float:
	var h := (i * 73856093) ^ (j * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0

# ---------- вытоптанное ----------
func _make_wear() -> void:
	_wear = PackedVector4Array()
	# у стволов — круг земли (косилка не достаёт)
	for t: Array in PilotBuildings.TREES:
		var w := _w(float(t[0]), float(t[1]))
		_wear.append(Vector4(w.x, w.y, 0.45, 0.95))
	# у фонарей на газоне
	for l: Array in PilotBuildings.LAMPS:
		var w := _w(float(l[0]), float(l[1]))
		_wear.append(Vector4(w.x, w.y, 0.40, 0.7))
	# углы газонов у входов на площадь — срезают путь
	for c: Array in [[23.4, 34.0, 1.6], [41.5, 33.9, 1.3], [58.1, 33.8, 1.3], [76.3, 33.8, 1.6], [23.4, 61.6, 1.2], [76.3, 61.3, 1.2]]:
		var w := _w(float(c[0]), float(c[1]))
		_wear.append(Vector4(w.x, w.y, float(c[2]), 0.55))
	if _wear.size() > 32:
		_wear.resize(32)
	var m := lawn_base_material()
	m.set_shader_parameter("wear", _wear)
	m.set_shader_parameter("wear_n", _wear.size())

# ---------- газон ----------
func _build_lawn() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/pilot/pilot_lawn.gdshader")
	mat.set_shader_parameter("is_base", false)
	mat.set_shader_parameter("shells", SHELLS)
	mat.set_shader_parameter("blades", load("res://textures/pilot/lawn_blades.png"))
	mat.set_shader_parameter("lawn_far", load("res://textures/pilot/lawn_ph.jpg"))
	mat.set_shader_parameter("wear", _wear)
	mat.set_shader_parameter("wear_n", _wear.size())
	var bv := PackedVector4Array()
	var nb: Array = data["beds"]
	for b: Array in nb:
		var w := _w((float(b[0]) + float(b[1])) * 0.5, (float(b[2]) + float(b[3])) * 0.5)
		bv.append(Vector4(w.x, w.y, (float(b[1]) - float(b[0])) * 0.5, (float(b[3]) - float(b[2])) * 0.5))
	mat.set_shader_parameter("beds", bv)
	mat.set_shader_parameter("beds_n", bv.size())
	mat.set_shader_parameter("bed_e", 2.0 / float(data["bed_exp"]))
	mat.set_shader_parameter("mow_dir", u)
	const C := 0.5
	for lw: Array in data["lawns"]:
		var s0 := float(lw[0]); var s1 := float(lw[1]); var d0 := float(lw[2]); var d1 := float(lw[3])
		var ts := s0
		while ts < s1 - 0.01:
			var td := d0
			while td < d1 - 0.01:
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				var cnt := 0
				var c := Vector3.ZERO
				var a := ts
				while a < minf(ts + TILE, s1) - 0.001:
					var a1 := minf(a + C, minf(ts + TILE, s1))
					var b := td
					while b < minf(td + TILE, d1) - 0.001:
						var b1 := minf(b + C, minf(td + TILE, d1))
						if _bed_at((a + a1) * 0.5, (b + b1) * 0.5, 0.0) > 0.8:   # под серединой клумбы слоёв нет; край режет шейдер
							var q := [Vector2(a, b), Vector2(a1, b), Vector2(a1, b1), Vector2(a, b1)]
							var vs: Array[Vector3] = []
							for p: Vector2 in q:
								var w := _w(p.x, p.y)
								vs.append(Vector3(w.x, base_y + lawn_z(p.y) + 0.004, w.y))
							for idx in [0, 2, 1, 0, 3, 2]:
								st.set_normal(Vector3.UP)
								st.add_vertex(vs[idx])
							c += vs[0]
							cnt += 1
						b = b1
					a = a1
				if cnt > 0:
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = st.commit()
					mm.mesh.surface_set_material(0, mat)
					mm.instance_count = SHELLS
					for k in SHELLS:
						mm.set_instance_transform(k, Transform3D.IDENTITY)
					var mi := MultiMeshInstance3D.new()
					mi.multimesh = mm
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.extra_cull_margin = 0.2
					add_child(mi)
					_shell_tiles.append([mi, c / float(cnt)])
				td += TILE
			ts += TILE

# ---------- сорняки ----------
func _build_weeds() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/pilot/pilot_begonia.gdshader")
	mat.set_shader_parameter("atlas", load("res://textures/pilot/weeds_atlas.png"))
	mat.set_shader_parameter("far", WEED_FAR)
	mat.set_shader_parameter("gloss", 0.0)
	mat.set_shader_parameter("mul", Vector3(0.80, 0.84, 0.74))
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://textures/pilot/weeds_atlas.json"))
	var meshes: Array[ArrayMesh] = [_rosette(info, 0, 11), _rosette(info, 0, 12), _rosette(info, 1, 13), _rosette(info, 2, 14)]
	for m in meshes:
		m.surface_set_material(0, mat)
	# пятна клевера (~0.3 на м²), одуванчики и подорожник (по ~0.05)
	var groups := {}
	for lw: Array in data["lawns"]:
		var s0 := float(lw[0]); var s1 := float(lw[1]); var d0 := float(lw[2]); var d1 := float(lw[3])
		var area := (s1 - s0) * (d1 - d0)
		var count := int(area * 0.30)
		for k in count:
			var i := int(s0 * 10.0) + k
			var s := lerpf(s0 + 0.2, s1 - 0.2, _rnd(i, k, 31))
			var d := lerpf(d0 + 0.2, d1 - 0.2, _rnd(i, k, 32))
			if _bed_at(s, d, 0.15) < 9.0:
				continue
			var r := _rnd(i, k, 33)
			var kind := 0 if r < 0.36 else (1 if r < 0.72 else (2 if r < 0.86 else 3))
			var key := Vector3i(int(floor(s / TILE)), int(floor(d / TILE)), kind)
			if not groups.has(key):
				groups[key] = []
			groups[key].append([s, d, lawn_z(d), _rnd(i, k, 34), 0.0])
	for key: Vector3i in groups:
		var pts: Array = groups[key]
		var mi := _mmi(meshes[key.z], pts, 0.0, false)
		_weed_tiles.append([mi, _center(pts), pts.size()])

## Розетка: 0 — пятно клевера, 1 — одуванчик, 2 — подорожник. Листья лицом вверх, чуть приподняты над землёй.
func _rosette(info: Dictionary, kind: int, seed_: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var cells: Array = info["leaves"]
	if kind == 0:
		var nleaf := rng.randi_range(14, 24)
		for i in nleaf:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * 0.16
			var base := Vector3(cos(a) * r, rng.randf_range(0.05, 0.085), sin(a) * r)
			var face := (Vector3.UP + Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35))).normalized()
			var fwd := Vector3(cos(a + rng.randf_range(-1, 1)), 0.0, sin(a + rng.randf_range(-1, 1))).normalized()
			fwd = (fwd - face * fwd.dot(face)).normalized()
			var side := fwd.cross(face).normalized()
			var c: int = rng.randi_range(0, 9)
			var L := rng.randf_range(0.03, 0.045)
			_leaf(st, base - fwd * L * 0.35, fwd * L, side * L * float(cells[c]["w"]) / maxf(0.01, float(cells[c]["h"])) * 0.5, face, c, info, 0.85 + 0.15 * base.y / 0.085)
	else:
		var nleaf := rng.randi_range(6, 10) if kind == 1 else rng.randi_range(4, 7)
		for i in nleaf:
			var a := float(i) / float(nleaf) * TAU + rng.randf_range(-0.3, 0.3)
			var dir := Vector3(cos(a), 0.0, sin(a))
			# прижатая розетка: листья лежат на подстриженной траве, почти плашмя
			var tilt := deg_to_rad(rng.randf_range(4.0, 14.0))
			var fwd := (dir * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
			var face := (Vector3.UP - fwd * fwd.y).normalized()
			var side := fwd.cross(face).normalized()
			var c: int = rng.randi_range(10, 12) if kind == 1 else rng.randi_range(13, 15)
			var L := (rng.randf_range(0.12, 0.2) if kind == 1 else rng.randf_range(0.09, 0.14))
			var w := L * float(cells[c]["w"]) / maxf(0.01, float(cells[c]["h"]))
			_leaf(st, Vector3(0, 0.045 + 0.008 * float(i % 3), 0), fwd * L, side * w * 0.5, face, c, info, 0.95)
	st.generate_tangents()
	return st.commit()

## Лист из атласа 4×4 (как у деревьев): черенок — середина низа клетки.
func _leaf(st: SurfaceTool, base: Vector3, len_: Vector3, half: Vector3, face: Vector3, cell: int, info: Dictionary, ao: float) -> void:
	var c: Dictionary = info["leaves"][cell]
	var cx := float(cell % 4) / 4.0
	var cy := float(cell / 4) / 4.0
	var w := float(c["w"]); var h := float(c["h"])
	var pts := [base - half, base + half, base + half + len_, base - half + len_]
	var uvs := [Vector2(cx + (0.5 - w * 0.5) / 4.0, cy + 0.996 / 4.0), Vector2(cx + (0.5 + w * 0.5) / 4.0, cy + 0.996 / 4.0),
		Vector2(cx + (0.5 + w * 0.5) / 4.0, cy + (0.996 - h) / 4.0), Vector2(cx + (0.5 - w * 0.5) / 4.0, cy + (0.996 - h) / 4.0)]
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(ao, 0.0, 0.0, 1.0))
		st.set_normal(face)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])

# ---------- клумбы ----------
func _build_beds() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://textures/pilot/begonia_atlas.json"))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/pilot/pilot_begonia.gdshader")
	mat.set_shader_parameter("atlas", load("res://textures/pilot/begonia_atlas.png"))
	mat.set_shader_parameter("far", BEGONIA_FAR)
	mat.set_shader_parameter("gloss", 0.6)
	var near: Array[ArrayMesh] = []
	var far: Array[ArrayMesh] = []
	for v in 4:
		var m0 := _begonia(info, v, false)
		m0.surface_set_material(0, mat)
		near.append(m0)
		var m1 := _begonia(info, v, true)
		m1.surface_set_material(0, mat)
		far.append(m1)
	for b: Array in data["beds"]:
		var groups := {}
		var s := float(b[0]) + 0.10
		var row := 0
		while s < float(b[1]) - 0.06:
			var d := float(b[2]) + 0.10 + (BEGONIA_STEP * 0.5 if row % 2 == 1 else 0.0)
			while d < float(b[3]) - 0.06:
				var i := int(s * 100.0); var j := int(d * 100.0)
				var ss := s + (_rnd(i, j, 5) - 0.5) * 0.07
				var dd := d + (_rnd(i, j, 6) - 0.5) * 0.07
				var k := bed_k(b, ss, dd)
				# кустики до ~25 см от края клумбы (по всему краю одинаково, не долей размера)
				var kin := bed_k([float(b[0]) + BED_MARGIN, float(b[1]) - BED_MARGIN, float(b[2]) + BED_MARGIN, float(b[3]) - BED_MARGIN], ss, dd)
				if kin < 1.0 and _rnd(i, j, 9) > 0.015:          # кое-где кустик выпал — видна земля
					var v := int(_rnd(i, j, 8) * 3.999)
					var key := Vector3i(int(floor(ss / TILE)), int(floor(dd / TILE)), v)
					if not groups.has(key):
						groups[key] = []
					# окраска: середина клумбы — красная, край — коралловая, на границе вперемешку
					var coral := 1.0 if k > 0.55 + (_rnd(i, j, 10) - 0.5) * 0.18 else 0.0
					groups[key].append([ss, dd, lawn_z(dd) + 0.004 + bed_h(k), _rnd(i, j, 7), coral])
				d += BEGONIA_STEP
			s += BEGONIA_STEP * 0.866
			row += 1
		for key: Vector3i in groups:
			var pts: Array = groups[key]
			var m0 := _mmi(near[key.z], pts, 1.0, true)
			var m1 := _mmi(far[key.z], pts, 1.0, false)
			_plant_tiles.append([m0, m1, _center(pts), pts.size()])

func _center(pts: Array) -> Vector3:
	var c := Vector3.ZERO
	for p: Array in pts:
		var w := _w(float(p[0]), float(p[1]))
		c += Vector3(w.x, base_y + float(p[2]), w.y)
	return c / float(maxi(1, pts.size()))

func _mmi(mesh: Mesh, pts: Array, plant: float, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = pts.size()
	for k in pts.size():
		var p: Array = pts[k]
		var w := _w(float(p[0]), float(p[1]))
		var sc := (0.95 + 0.35 * float(p[3])) if plant > 0.5 else (0.82 + 0.36 * float(p[3]))   # кустики бегонии сомкнулись
		var bs := Basis(Vector3.UP, float(p[3]) * 917.0).scaled(Vector3(sc, sc * (0.9 + 0.2 * fposmod(float(p[3]) * 7.0, 1.0)), sc))
		mm.set_instance_transform(k, Transform3D(bs, Vector3(w.x, base_y + float(p[2]), w.y)))
		# x — коралловый цветок (бегония), y — оттенок
		mm.set_instance_custom_data(k, Color(float(p[4]) if plant > 0.5 else 0.0, float(p[3]), 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _process(delta: float) -> void:
	_t += delta
	if _t < 0.25:
		return
	_t = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	for t: Array in _shell_tiles:
		var dist := maxf(0.0, (t[1] as Vector3).distance_to(cp) - TILE * 0.7)
		var k := SHELLS
		if dist > 42.0:
			k = 0
		elif dist > 26.0:
			k = 6
		elif dist > 14.0:
			k = 12
		elif dist > 7.0:
			k = 18
		(t[0] as MultiMeshInstance3D).multimesh.visible_instance_count = k
	for t: Array in _plant_tiles:
		var dist := maxf(0.0, (t[2] as Vector3).distance_to(cp) - TILE * 0.6)
		(t[0] as MultiMeshInstance3D).visible = dist < BEGONIA_NEAR
		(t[1] as MultiMeshInstance3D).visible = dist >= BEGONIA_NEAR and dist < BEGONIA_FAR
	for t: Array in _weed_tiles:
		var dist := (t[1] as Vector3).distance_to(cp)
		(t[0] as MultiMeshInstance3D).visible = dist < WEED_FAR + TILE

## Кустик бегонии (высота 15–20 см, ширина ~24 см): 5–7 сочных стеблей от центра наружу и вверх, на них по 2–4
## гнутых листа (чашечкой, блестят), на концах — соцветия по 2–5 цветков на цветоножках, над листвой.
## lite = облегчённый для 15–48 м: 7 листьев и 4 цветка плоскими пластинками.
func _begonia(info: Dictionary, variant: int, lite: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301 + variant * 131
	var leaves: Array = info["leaves"]
	var flowers: Array = []
	for f: Dictionary in info["flowers"]:
		if bool(f["red"]):
			flowers.append(f)
	if flowers.is_empty():
		flowers = info["flowers"]
	if lite:
		for i in 7:
			var a := float(i) * 2.39996 + rng.randf_range(-0.3, 0.3)
			var dir := Vector3(cos(a), 0.0, sin(a))
			var tilt := deg_to_rad(rng.randf_range(15.0, 45.0))
			var fwd := (dir * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
			var face := (Vector3.UP - fwd * fwd.y).normalized()
			var c: Dictionary = leaves[rng.randi() % leaves.size()]
			var L := rng.randf_range(0.08, 0.11)
			_bquad(st, dir * 0.02 + Vector3(0, 0.05 + 0.02 * float(i % 3), 0), fwd * L, fwd.cross(face).normalized() * L * float(c["w"]) / float(c["h"]) * 0.5, face, c, 0.6)
		for i in 4:
			var a := rng.randf() * TAU
			var p := Vector3(cos(a) * 0.05, 0.14, sin(a) * 0.05)
			var c: Dictionary = flowers[rng.randi() % flowers.size()]
			_bflower(st, p, Vector3.UP, 0.05, c)
		st.generate_tangents()
		return st.commit()
	var nstem := rng.randi_range(5, 7)
	for si in nstem:
		var a := float(si) / float(nstem) * TAU + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var tilt := deg_to_rad(rng.randf_range(35.0, 70.0))
		var Ls := rng.randf_range(0.08, 0.13)
		var tip := dir * cos(tilt) * Ls + Vector3.UP * (0.02 + sin(tilt) * Ls)
		var mid := tip * 0.5 + Vector3.UP * 0.02
		_stem(st, Vector3(0, 0.01, 0), mid, tip, 0.0035, rng.randf() < 0.4)
		# листья по стеблю: снизу крупнее, сверху мельче, поочерёдно
		var nl := rng.randi_range(3, 5)
		for li in nl:
			var t := 0.25 + 0.7 * float(li) / float(nl)
			var p := _bez(Vector3(0, 0.01, 0), mid, tip, t)
			var side := dir.cross(Vector3.UP).normalized() * (1.0 if li % 2 == 0 else -1.0)
			var out := (dir * 0.7 + side * 0.7).normalized()
			var lt := deg_to_rad(rng.randf_range(5.0, 35.0))
			var fwd := (out * cos(lt) + Vector3.UP * sin(lt)).normalized()
			var face := (Vector3.UP * 0.9 + out * 0.3 - fwd * 0.2).normalized()
			face = (face - fwd * face.dot(fwd)).normalized()
			var c: Dictionary = leaves[rng.randi() % leaves.size()]
			var L := rng.randf_range(0.062, 0.088) * (1.15 - 0.40 * t)
			var hw := L * float(c["w"]) / maxf(0.01, float(c["h"])) * 0.5
			_bleaf(st, p, fwd * L, fwd.cross(face).normalized() * hw, face, c, 0.45 + 0.55 * t)
		# соцветие на конце стебля
		var nf := rng.randi_range(1, 3) if rng.randf() < 0.75 else 0
		for fi in nf:
			var fa := rng.randf() * TAU
			var ped := Vector3(cos(fa) * 0.02, rng.randf_range(0.015, 0.035), sin(fa) * 0.02)
			var fp := tip + ped
			_stem(st, tip, tip + ped * 0.5, fp, 0.0012, true)
			var fface := (Vector3.UP * rng.randf_range(0.5, 1.0) + Vector3(cos(fa), 0, sin(fa)) * 0.6 + dir * 0.3).normalized()
			var c: Dictionary = flowers[rng.randi() % flowers.size()]
			var sz := rng.randf_range(0.022, 0.03) if rng.randf() > 0.2 else 0.012        # иногда бутон
			_bflower(st, fp, fface, sz, c)
	st.generate_tangents()
	return st.commit()

func _bez(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)

## Сочный стебель: трёхгранная трубка по кривой (цвет — пятно в углу атласа: зелёный или красноватый).
func _stem(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, r: float, red: bool) -> void:
	var uv := Vector2(0.027, 0.0098) if red else Vector2(0.0098, 0.0098)
	var segs := 3
	var rings: Array = []
	for i in segs + 1:
		var t := float(i) / float(segs)
		var p := _bez(a, b, c, t)
		var d := (_bez(a, b, c, minf(1.0, t + 0.05)) - _bez(a, b, c, maxf(0.0, t - 0.05))).normalized()
		var x := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
		var y := d.cross(x)
		var ring: Array = []
		for k in 3:
			var an := TAU * float(k) / 3.0
			ring.append(p + (x * cos(an) + y * sin(an)) * r * (1.0 - 0.4 * t))
		rings.append(ring)
	for i in segs:
		for k in 3:
			var k2 := (k + 1) % 3
			var q := [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
			var nn: Vector3 = ((q[0] + q[1]) * 0.5 - _bez(a, b, c, float(i) / float(segs))).normalized()
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(0.5, 0.0, 0.0, 1.0))
				st.set_normal(nn)
				st.set_uv(uv)
				st.add_vertex(q[idx])

## Лист бегонии чашечкой: 3×3 точки (8 треугольников), края приподняты, кончик вниз.
func _bleaf(st: SurfaceTool, base: Vector3, len_: Vector3, half: Vector3, face: Vector3, c: Dictionary, ao: float) -> void:
	var u0 := float(c["u0"]); var v0 := float(c["v0"]); var cell := float(c["cell"])
	var w := float(c["w"]); var h := float(c["h"])
	var L := len_.length()
	var g: Array = []
	for j in 3:
		var row: Array = []
		for i in 3:
			var x := float(i - 1)
			var y := float(j) / 2.0
			var p := base + half * x + len_ * y + face * (absf(x) * 0.18 * L - y * y * 0.12 * L + sin(y * PI) * 0.04 * L)
			var uv := Vector2(u0 + cell * (0.5 + x * w * 0.5), v0 + cell * (0.996 - y * h))
			row.append([p, uv])
		g.append(row)
	for j in 2:
		for i in 2:
			var q := [g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(ao, 0.0, 0.0, 1.0))
				st.set_normal((face * 0.8 + Vector3.UP * 0.4).normalized())
				st.set_uv(q[idx][1])
				st.add_vertex(q[idx][0])

func _bquad(st: SurfaceTool, base: Vector3, len_: Vector3, half: Vector3, face: Vector3, c: Dictionary, ao: float) -> void:
	var u0 := float(c["u0"]); var v0 := float(c["v0"]); var cell := float(c["cell"])
	var w := float(c["w"]); var h := float(c["h"])
	var pts := [base - half, base + half, base + half + len_, base - half + len_]
	var uvs := [Vector2(u0 + cell * (0.5 - w * 0.5), v0 + cell * 0.996), Vector2(u0 + cell * (0.5 + w * 0.5), v0 + cell * 0.996),
		Vector2(u0 + cell * (0.5 + w * 0.5), v0 + cell * (0.996 - h)), Vector2(u0 + cell * (0.5 - w * 0.5), v0 + cell * (0.996 - h))]
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(ao, 0.0, 0.0, 1.0))
		st.set_normal(face)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])

## Цветок: квадрат лицом в сторону face, по центру клетки атласа (красные цветки; коралловые — сдвиг в шейдере).
func _bflower(st: SurfaceTool, p: Vector3, face: Vector3, sz: float, c: Dictionary) -> void:
	var x := face.cross(Vector3.FORWARD if absf(face.z) < 0.9 else Vector3.RIGHT).normalized()
	var y := face.cross(x)
	var u0 := float(c["u0"]); var v0 := float(c["v0"]); var cell := float(c["cell"])
	var w := float(c["w"]); var h := float(c["h"])
	var pts := [p - x * sz - y * sz, p + x * sz - y * sz, p + x * sz + y * sz, p - x * sz + y * sz]
	var uvs := [Vector2(u0 + cell * (0.5 - w * 0.5), v0 + cell * (0.5 + h * 0.5)), Vector2(u0 + cell * (0.5 + w * 0.5), v0 + cell * (0.5 + h * 0.5)),
		Vector2(u0 + cell * (0.5 + w * 0.5), v0 + cell * (0.5 - h * 0.5)), Vector2(u0 + cell * (0.5 - w * 0.5), v0 + cell * (0.5 - h * 0.5))]
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(1.0, 1.0, 0.0, 1.0))
		st.set_normal(face)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])
