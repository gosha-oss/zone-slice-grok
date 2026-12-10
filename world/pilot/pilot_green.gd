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
##  • Карта газона (textures/pilot/sobornaya_lawn_map.png, её пишет tools/pilot/lawn_map.py): вытоптано, до края,
##    кочки, проплешины — её читают и шейдер, и расстановка здесь, поэтому цветы и сорняки стоят на тех же кочках.
##  • У бордюров и клумб — пучки недокошенной травы (настоящие травинки), свешиваются через край.
##  • Растения — фотосканы Poly Haven (CC0, world/plants): газонная трава бермуда (пучки у края и россыпь у ног),
##    подорожник, одуванчики с цветами, кислица в куртинах клевера; белые головки клевера и «пушки» — свои модели.
## Всё ставится квадратами по 6 м; раз в 0,25 с у квадрата меняется число видимых слоёв/кустиков по расстоянию.

const TILE := 6.0
const DECO_TILE := 18.0
const SHELLS := 24
const BED_MARGIN := 0.24
const BEGONIA_STEP := 0.20
const BEGONIA_NEAR := 15.0
const BEGONIA_FAR := 48.0
const WEED_FAR := 18.0
const TUFT_FAR := 16.0
const CLOVER_FAR := 18.0
const DANDELION_FAR := 24.0
const CLUMP_FAR := 13.0
const CLUMP_DENS := 18.0              # пучков бермуды на м² у ног (поверх объёмного газона)
const BEGONIA_VARIANTS := 6
const BRONZE_BEDS := [2, 6]          # клумбы с бронзовой листвой (длинные боковые)

var origin := Vector2.ZERO
var u := Vector2.RIGHT
var n := Vector2.DOWN
var base_y := 0.0
var data: Dictionary = {}
var _shell_tiles: Array = []     # [MultiMeshInstance3D, центр]
var _plant_tiles: Array = []     # [MMI ближний, MMI дальний, центр, число]
var _weed_tiles: Array = []      # [MMI, центр, число]
var _deco_tiles: Array = []      # [MMI, центр, дальность] — пучки у края, клевер, одуванчики
var _t := 0.0
var _map: Image
var _map_meta: Dictionary = {}
var _clover_spots: Array = []    # [s, d, радиус]
static var _base_mat: ShaderMaterial

## Газон в модели площади (sq_lawn) больше не рисуется: землю газона с кочками рисует нижний слой травы здесь.
static func lawn_base_material() -> ShaderMaterial:
	if _base_mat == null:
		_base_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, shadows_disabled;\nvoid vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }\nvoid fragment() { discard; }\n"
		_base_mat.shader = sh
	return _base_mat

func setup(o: Vector2, uu: Vector2, nn: Vector2, y: float, path: String) -> void:
	origin = o; u = uu; n = nn; base_y = y
	if not FileAccess.file_exists(path):
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(path))
	_load_map()
	_build_lawn()
	_build_weeds()
	_build_tufts()
	_build_flowers()
	_build_beds()
	_build_litter()

func _w(s: float, d: float) -> Vector2:
	return origin + u * s + n * d

## Газоны-откосы справа от площади и сбоку от здания (у ул. Мірошниченка): высота поверхности газона сеткой из модели.
func slope_at(s: float, d: float) -> Dictionary:
	for sl: Dictionary in data.get("slopes", []):
		if s >= float(sl["s0"]) - 0.01 and s <= float(sl["s1"]) + 0.01 and d >= float(sl["d0"]) - 0.01 and d <= float(sl["d1"]) + 0.01:
			return sl
	return {}

func slope_z(sl: Dictionary, s: float, d: float) -> float:
	var ns := int(sl["ns"]); var nd := int(sl["nd"])
	var fx := clampf((s - float(sl["s0"])) / (float(sl["s1"]) - float(sl["s0"])), 0.0, 1.0) * ns
	var fy := clampf((d - float(sl["d0"])) / (float(sl["d1"]) - float(sl["d0"])), 0.0, 1.0) * nd
	var i := mini(int(fx), ns - 1); var j := mini(int(fy), nd - 1)
	fx -= i; fy -= j
	var z: Array = sl["z"]
	var a := lerpf(float(z[j][i]), float(z[j][i + 1]), fx)
	var b := lerpf(float(z[j + 1][i]), float(z[j + 1][i + 1]), fx)
	return lerpf(a, b, fy)

## Высота поверхности газона (от уровня входа): на газонах площади — по d, на откосах — по сетке.
func lawn_y(s: float, d: float) -> float:
	var sl := slope_at(s, d)
	return slope_z(sl, s, d) if not sl.is_empty() else lawn_z(d)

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

## Отступ точки внутрь от края клумбы, м (контур, уменьшенный на отступ, ещё содержит точку).
func bed_off(b: Array, s: float, d: float) -> float:
	var lim := minf(float(b[1]) - float(b[0]), float(b[3]) - float(b[2])) * 0.5 - 0.01
	var lo := 0.0; var hi := lim
	if bed_k(b, s, d) >= 1.0:
		return 0.0
	for it in 14:
		var m := (lo + hi) * 0.5
		if bed_k([float(b[0]) + m, float(b[1]) - m, float(b[2]) + m, float(b[3]) - m], s, d) < 1.0:
			lo = m
		else:
			hi = m
	return lo

## Высота земли клумбы над газоном по отступу от края (кольца — из сборщика площади).
func bed_h_off(off: float, b: Array) -> float:
	var r: Array = data["bed_rings_m"]
	var lim := minf(float(b[1]) - float(b[0]), float(b[3]) - float(b[2])) * 0.5
	for i in r.size() - 1:
		var o0 := float(r[i][0]); var o1 := float(r[i + 1][0])
		if o1 < 0.0:
			o1 = lim
		if off >= o0 and off <= o1:
			return lerpf(float(r[i][1]), float(r[i + 1][1]), (off - o0) / maxf(0.001, o1 - o0))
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

# ---------- карта газона ----------
func _load_map() -> void:
	_map_meta = JSON.parse_string(FileAccess.get_file_as_string("res://world/pilot/sobornaya_lawn_map.json"))
	var tex: Texture2D = load("res://textures/pilot/sobornaya_lawn_map.png")
	_map = tex.get_image()
	if _map.is_compressed():
		_map.decompress()

## Карта газона в точке площади: r — вытоптано, g — до края (м), b — кочка (м), a — 0,5 трава, меньше — проплешина, больше — клевер.
func map_at(s: float, d: float) -> Color:
	if _map == null:
		return Color(0, 1, 0.5, 0)
	var sl := slope_at(s, d)
	if not sl.is_empty():          # откосы — вне карты: обычная трава, «до края» — до края прямоугольника
		var e := minf(minf(s - float(sl["s0"]), float(sl["s1"]) - s), minf(d - float(sl["d0"]), float(sl["d1"]) - d))
		return Color(0, clampf(e, 0.0, 1.0), 0.0, 0.5)
	var x := clampi(int((s - float(_map_meta["s0"])) / float(_map_meta["px"])), 0, _map.get_width() - 1)
	var y := clampi(int((d - float(_map_meta["d0"])) / float(_map_meta["px"])), 0, _map.get_height() - 1)
	var c := _map.get_pixel(x, y)
	return Color(c.r, c.g, (c.b - 0.5) * 2.0 * float(_map_meta["amp"]), c.a)

func relief(s: float, d: float) -> float:
	return map_at(s, d).b

# ---------- газон ----------
func _build_lawn() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/pilot/pilot_lawn.gdshader")
	mat.set_shader_parameter("is_base", false)
	mat.set_shader_parameter("shells", SHELLS)
	mat.set_shader_parameter("lawn_far", load("res://textures/pilot/lawn_ph.jpg"))
	mat.set_shader_parameter("lawn_map", load("res://textures/pilot/sobornaya_lawn_map.png"))
	mat.set_shader_parameter("map_o", _w(float(_map_meta["s0"]), float(_map_meta["d0"])))
	mat.set_shader_parameter("map_u", u)
	mat.set_shader_parameter("map_n", n)
	mat.set_shader_parameter("map_size", Vector2(float(_map_meta["w_m"]), float(_map_meta["h_m"])))
	mat.set_shader_parameter("relief_amp", float(_map_meta["amp"]))
	var sv := PackedVector4Array()
	var rects: Array = (data["lawns"] as Array).duplicate()
	for sl: Dictionary in data.get("slopes", []):
		sv.append(Vector4(float(sl["s0"]), float(sl["s1"]), float(sl["d0"]), float(sl["d1"])))
		rects.append([float(sl["s0"]), float(sl["s1"]), float(sl["d0"]), float(sl["d1"])])
	mat.set_shader_parameter("sq_o", origin)
	mat.set_shader_parameter("slopes", sv)
	mat.set_shader_parameter("slopes_n", sv.size())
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
	for lw: Array in rects:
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
								vs.append(Vector3(w.x, base_y + lawn_y(p.x, p.y) + 0.004, w.y))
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
					mm.instance_count = SHELLS + 1          # 0 — земля газона, 1..SHELLS — слои травы
					for k in SHELLS + 1:
						mm.set_instance_transform(k, Transform3D.IDENTITY)
					var mi := MultiMeshInstance3D.new()
					mi.multimesh = mm
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.extra_cull_margin = 0.25
					add_child(mi)
					_shell_tiles.append([mi, c / float(cnt)])
				td += TILE
			ts += TILE

# ---------- сорняки ----------
# ---------- растения-фотосканы ----------
var _scan_cache := {}

## Варианты растения из world/plants/<имя>.glb: имя узла → сетка.
func _scan(name_: String) -> Dictionary:
	if _scan_cache.has(name_):
		return _scan_cache[name_]
	var out := {}
	var ps: PackedScene = load("res://world/plants/%s.glb" % name_)
	var root := ps.instantiate()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D:
			out[String(nd.name)] = (nd as MeshInstance3D).mesh
		for c in nd.get_children():
			stack.append(c)
	root.free()
	_scan_cache[name_] = out
	return out

func _scan_list(name_: String, keys: Array) -> Array:
	var all := _scan(name_)
	var res: Array = []
	for k: String in keys:
		if all.has(k):
			res.append(all[k])
	return res

func _scan_mat(name_: String, tint: Vector3, h_ref: float, sway: float, up_n: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/plants/scan_plant.gdshader")
	m.set_shader_parameter("alb", load("res://textures/pilot/scan_%s_alb.png" % name_))
	m.set_shader_parameter("nrm", load("res://textures/pilot/scan_%s_nrm.png" % name_))
	m.set_shader_parameter("orm", load("res://textures/pilot/scan_%s_orm.png" % name_))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("h_ref", h_ref)
	m.set_shader_parameter("sway_m", sway)
	m.set_shader_parameter("up_normal", up_n)
	return m

func _yaw(i: int, k: int, salt: int) -> Vector2:
	var a := _rnd(i, k, salt) * TAU
	return Vector2(cos(a), sin(a))

## Сорняки газона (фотосканы): кислица в куртинах клевера (листья-трилистники, как у клевера), подорожник,
## розетки одуванчика без цветов. Стоят на кочках по карте газона.
func _build_weeds() -> void:
	_clover_spots = _map_meta.get("clover", [])
	# куртины клевера: плотные, ~30 пучков кислицы на м²
	var sorrel := _scan_list("shrub_sorrel_01", ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"])
	var gs := {}
	for sp: Array in _clover_spots:
		var r := float(sp[2])
		var nros := int(PI * r * r * 30.0)
		for k in nros:
			var i := int(float(sp[0]) * 31.0 + float(sp[1]) * 7.0) + k
			var a := _rnd(i, k, 64) * TAU
			var rr := sqrt(_rnd(i, k, 65)) * r
			var s := float(sp[0]) + cos(a) * rr
			var d := float(sp[1]) + sin(a) * rr
			var m := map_at(s, d)
			if m.g < 0.15 or not _in_lawns(s, d):
				continue
			# к краю куртины — реже и мельче
			var edge_k := 1.0 - smoothstep(0.6, 1.0, rr / r)
			if _rnd(i, k, 67) > 0.35 + 0.65 * edge_k:
				continue
			_put(gs, int(_rnd(i, k, 68) * (float(sorrel.size()) - 0.001)), s, d, lawn_y(s, d) + 0.004 + m.b,
				_yaw(i, k, 69), lerpf(0.9, 1.5, _rnd(i, k, 70)) * lerpf(0.75, 1.0, edge_k), 1.0, _rnd(i, k, 66))
	_deco_mmis(gs, sorrel, WEED_FAR, _scan_mat("shrub_sorrel_01", Vector3(0.82, 0.86, 0.80), 0.06, 0.004, 0.5))
	# подорожник и розетки одуванчика: по газону редко
	var weed := _scan_list("weed_plant_02", ["a", "b", "c", "d", "e"])
	var dros := _scan_list("dandelion_01", ["c", "d", "e"])
	var gw := {}
	var gd_ := {}
	for lw: Array in _lawn_rects():
		var s0 := float(lw[0]); var s1 := float(lw[1]); var d0 := float(lw[2]); var d1 := float(lw[3])
		var count := int((s1 - s0) * (d1 - d0) * 0.22)
		for k in count:
			var i := int(s0 * 10.0 + d0) + k
			var s := lerpf(s0 + 0.15, s1 - 0.15, _rnd(i, k, 31))
			var d := lerpf(d0 + 0.15, d1 - 0.15, _rnd(i, k, 32))
			if _bed_at(s, d, 0.15) < 9.0:
				continue
			var mp := map_at(s, d)
			if mp.g < 0.12:
				continue
			# у тропинок и вытоптанных мест подорожника больше (он любит утоптанную землю)
			var r := _rnd(i, k, 33) * (1.0 - 0.5 * mp.r)
			var y := lawn_y(s, d) + 0.004 + mp.b
			if r < 0.62:
				_put(gw, int(_rnd(i, k, 35) * 4.999), s, d, y, _yaw(i, k, 36), lerpf(0.8, 1.25, _rnd(i, k, 37)), lerpf(0.7, 1.0, _rnd(i, k, 38)), _rnd(i, k, 34))
			else:
				_put(gd_, int(_rnd(i, k, 39) * 2.999), s, d, y, _yaw(i, k, 40), lerpf(0.8, 1.2, _rnd(i, k, 41)), lerpf(0.6, 0.9, _rnd(i, k, 42)), _rnd(i, k, 34))
	_deco_mmis(gw, weed, WEED_FAR, _scan_mat("weed_plant_02", Vector3(0.80, 0.84, 0.78), 0.08, 0.004, 0.35))
	_deco_mmis(gd_, dros, WEED_FAR, _scan_mat("dandelion_01", Vector3(0.82, 0.86, 0.80), 0.1, 0.005, 0.35))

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

## Все газоны: прямоугольники газонов площади и откосов справа (s0, s1, d0, d1).
func _lawn_rects() -> Array:
	var r: Array = (data["lawns"] as Array).duplicate()
	for sl: Dictionary in data.get("slopes", []):
		r.append([float(sl["s0"]), float(sl["s1"]), float(sl["d0"]), float(sl["d1"])])
	return r

# ---------- пучки у края, клевер, одуванчики ----------
func _in_lawns(s: float, d: float) -> bool:
	for lw: Array in _lawn_rects():
		if s >= float(lw[0]) and s <= float(lw[1]) and d >= float(lw[2]) and d <= float(lw[3]):
			return true
	return false

## Плавный «шум» вдоль края: где трава у бордюра подстрижена, где отросла.
func _n1(x: float) -> float:
	return clampf(0.5 + 0.25 * sin(x * 1.3) + 0.15 * sin(x * 3.7 + 1.1) + 0.12 * sin(x * 0.55 + 2.0), 0.0, 1.0)

## Поставить «декор» (пучок/цветок) в группу квадрата: s, d, высота, направление «наружу» (мир), масштаб.
func _put(groups: Dictionary, v: int, s: float, d: float, y: float, out: Vector2, sc: float, sy: float, rnd: float) -> void:
	# 10.12: мелочь (сорняки, пучки, одуванчики) — пачками по 18 м, а не по 6 м: вызовов отрисовки в 9 раз меньше
	var key := Vector3i(int(floor(s / DECO_TILE)), int(floor(d / DECO_TILE)), v)
	if not groups.has(key):
		groups[key] = []
	var w := _w(s, d)
	var th := atan2(-out.y, out.x)
	var bs := Basis(Vector3.UP, th).scaled(Vector3(sc, sc * sy, sc))
	groups[key].append([Transform3D(bs, Vector3(w.x, base_y + y, w.y)), rnd])

func _deco_mmis(groups: Dictionary, meshes: Array, far_: float, mat: Material = null) -> void:
	for key: Vector3i in groups:
		var pts: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[key.z]
		mm.instance_count = pts.size()
		var c := Vector3.ZERO
		for k in pts.size():
			mm.set_instance_transform(k, pts[k][0])
			mm.set_instance_custom_data(k, Color(float(pts[k][1]), 0, 0, 0))
			c += (pts[k][0] as Transform3D).origin
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mat != null:
			mi.material_override = mat
		add_child(mi)
		_deco_tiles.append([mi, c / float(pts.size()), far_])

func _deco_mat(rough: float, sway: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/pilot/pilot_deco.gdshader")
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("sway_m", sway)
	return m

## Недокошенная трава у бордюров и у клумб: пучки по 9–14 настоящих травинок длиной 7–17 см, у края ложатся
## наружу — через бордюр и в канавку клумбы. Местами подстрижено короче, местами отросло.
func _build_tufts() -> void:
	# фотоскан газонной травы бермуда: пучки средние и «рассада» (7–15 см), отдельные травинки
	var meshes := _scan_list("grass_bermuda_01", ["medium_a", "medium_b", "medium_c", "medium_d", "medium_e", "medium_f",
		"seedling_a", "seedling_b", "seedling_c", "seedling_d", "single_a", "single_b"])
	var nv := float(meshes.size()) - 0.001
	var groups := {}
	const STEP := 0.05
	# края газонов (у бордюров); общая граница двух прямоугольников одного газона — не край
	for lw: Array in _lawn_rects():
		var s0 := float(lw[0]); var s1 := float(lw[1]); var d0 := float(lw[2]); var d1 := float(lw[3])
		for e in 4:
			var L := (s1 - s0) if e < 2 else (d1 - d0)
			var cnt := int(L / STEP)
			for k in cnt:
				var i := int(s0 * 13.0 + d0 * 7.0) + e * 100000 + k
				var t := (float(k) + _rnd(i, k, 71)) * STEP
				var s := 0.0; var d := 0.0; var os_ := 0.0; var od := 0.0
				match e:
					0: s = s0 + t; d = d0; od = -1.0
					1: s = s0 + t; d = d1; od = 1.0
					2: s = s0; d = d0 + t; os_ = -1.0
					3: s = s1; d = d0 + t; os_ = 1.0
				if _in_lawns(s + os_ * 0.06, d + od * 0.06):
					continue
				var grown := _n1((s + d) * 1.7 + float(e) * 3.0)
				if grown < 0.3 and _rnd(i, k, 72) < 0.6:
					continue
				var inset := _rnd(i, k, 73) * 0.03
				var ps := s - os_ * inset; var pd := d - od * inset
				var out := u * os_ + n * od
				var sc := lerpf(0.7, 1.25, grown) * lerpf(0.85, 1.15, _rnd(i, k, 74))
				_put(groups, int(_rnd(i, k, 75) * nv), ps, pd, lawn_y(ps, pd) + 0.004, _yaw(i, k, 82), sc, 1.0, _rnd(i, k, 76))
	# края клумб: трава свешивается внутрь, в канавку
	var e_ := 2.0 / float(data["bed_exp"])
	var bi := 0
	for b: Array in data["beds"]:
		bi += 1
		var cs := (float(b[0]) + float(b[1])) * 0.5; var cd := (float(b[2]) + float(b[3])) * 0.5
		var rs := (float(b[1]) - float(b[0])) * 0.5; var rd := (float(b[3]) - float(b[2])) * 0.5
		var N := 2400
		var prev := Vector2(cs + rs, cd)
		var acc := 0.0
		var k := 0
		for j in range(1, N + 1):
			var a := TAU * float(j) / float(N)
			var c := cos(a); var sn := sin(a)
			var pt := Vector2(cs + rs * signf(c) * pow(absf(c), float(data["bed_exp"])), cd + rd * signf(sn) * pow(absf(sn), float(data["bed_exp"])))
			acc += pt.distance_to(prev)
			prev = pt
			if acc < STEP:
				continue
			acc = 0.0
			k += 1
			var i := bi * 7919 + k
			# наружу — по наклону контура
			var gx := pow(absf((pt.x - cs) / rs), e_ - 1.0) * signf(pt.x - cs) / rs
			var gy := pow(absf((pt.y - cd) / rd), e_ - 1.0) * signf(pt.y - cd) / rd
			var nrm := Vector2(gx, gy).normalized()
			var grown := _n1(float(k) * STEP * 1.7 + float(bi) * 5.0)
			if grown < 0.25 and _rnd(i, k, 77) < 0.5:
				continue
			var off := 0.004 + _rnd(i, k, 78) * 0.025
			var ps := pt.x + nrm.x * off; var pd := pt.y + nrm.y * off
			var inw := -(u * nrm.x + n * nrm.y)
			var sc := lerpf(0.7, 1.2, grown) * lerpf(0.85, 1.15, _rnd(i, k, 79))
			var dir := inw.rotated(_rnd(i, k, 83) * 2.0 - 1.0)
			_put(groups, int(_rnd(i, k, 80) * nv), ps, pd, lawn_y(ps, pd) + 0.004, dir, sc, 1.0, _rnd(i, k, 81))
	_deco_mmis(groups, meshes, TUFT_FAR, _bermuda_mat())
	_build_clumps()

func _bermuda_mat() -> ShaderMaterial:
	return _scan_mat("grass_bermuda_01", Vector3(0.92, 0.90, 0.68), 0.12, 0.012, 0.55)

## Россыпь мелких пучков бермуды и сухих травинок поверх объёмного газона у ног — фото-травинки над «ворсом».
func _build_clumps() -> void:
	var meshes := _scan_list("grass_bermuda_01", ["small_a", "small_b", "small_c", "small_d", "small_e", "small_f",
		"flattened_a", "medium_c", "medium_e", "dead_a", "dead_b"])
	var groups := {}
	for lw: Array in _lawn_rects():
		var s0 := float(lw[0]); var s1 := float(lw[1]); var d0 := float(lw[2]); var d1 := float(lw[3])
		var count := int((s1 - s0) * (d1 - d0) * CLUMP_DENS)
		for k in count:
			var i := int(s0 * 3.0 + d0 * 5.0) * 100003 + k
			var s := lerpf(s0, s1, _rnd(i, k, 84))
			var d := lerpf(d0, d1, _rnd(i, k, 85))
			var mp := map_at(s, d)
			if mp.g < 0.04 or _bed_at(s, d, 0.0) < 1.02:
				continue
			# на вытоптанном и в проплешинах — реже
			if _rnd(i, k, 86) < mp.r * 0.8:
				continue
			var r := _rnd(i, k, 87)
			var v := int(r * 8.999) if r < 0.92 else (9 if r < 0.96 else 10)     # 8 % — сухие
			_put(groups, v, s, d, lawn_y(s, d) + 0.002 + mp.b, _yaw(i, k, 88), lerpf(0.7, 1.05, _rnd(i, k, 89)),
				lerpf(0.6, 0.95, _rnd(i, k, 90)), _rnd(i, k, 91))
	_deco_mmis(groups, meshes, CLUMP_FAR, _bermuda_mat())

## Пучок травинок: корни в кружке ~5 см, листья уходят вверх и ложатся «наружу» (+X), длинные — почти до земли.
func _tuft(seed_: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var nb := rng.randi_range(9, 14)
	for bi in nb:
		var root := Vector3(rng.randf_range(-0.03, 0.015), 0.0, rng.randf_range(-0.03, 0.03))
		var ang := rng.randf_range(-1.0, 1.0)
		var hd := Vector3(cos(ang), 0.0, sin(ang))
		var L := rng.randf_range(0.07, 0.17)
		var a0 := deg_to_rad(rng.randf_range(8.0, 35.0))
		var a1 := a0 + deg_to_rad(rng.randf_range(25.0, 80.0)) * clampf(L / 0.12, 0.6, 1.4)
		var w0 := rng.randf_range(0.0022, 0.004)
		var tip := Color(0.30, 0.44, 0.13).lerp(Color(0.43, 0.54, 0.18), rng.randf())
		if rng.randf() < 0.12:
			tip = Color(0.60, 0.57, 0.36)                       # сухой кончик
		var basec := Color(0.10, 0.15, 0.05)
		var side := Vector3.UP.cross(hd).normalized().rotated(hd, rng.randf_range(-0.6, 0.6))
		const SEG := 4
		var pts: Array[Vector3] = [root]
		var p := root
		for i in SEG:
			var a := lerpf(a0, a1, (float(i) + 0.5) / float(SEG))
			p += (hd * sin(a) + Vector3.UP * cos(a)) * (L / float(SEG))
			pts.append(p)
		for i in SEG:
			var t0 := float(i) / float(SEG); var t1 := float(i + 1) / float(SEG)
			var wa := w0 * (1.0 - t0 * 0.8)
			var wb := 0.0 if i == SEG - 1 else w0 * (1.0 - t1 * 0.8)
			var q := [pts[i] - side * wa, pts[i] + side * wa, pts[i + 1] + side * wb, pts[i + 1] - side * wb]
			var fn := (pts[i + 1] - pts[i]).cross(side).normalized()
			if fn.y < 0.0:
				fn = -fn
			var nn := (fn * 0.45 + Vector3.UP * 0.55).normalized()
			var cs_ := [basec.lerp(tip, pow(t0, 0.6)), basec.lerp(tip, pow(t0, 0.6)), basec.lerp(tip, pow(t1, 0.6)), basec.lerp(tip, pow(t1, 0.6))]
			var hs := [t0, t0, t1, t1]
			for idx in [0, 1, 2, 0, 2, 3]:
				var cc: Color = cs_[idx]
				cc.a = clampf(float(hs[idx]) * L / 0.12, 0.0, 1.0)
				st.set_color(cc)
				st.set_normal(nn)
				st.add_vertex(q[idx])
	return st.commit()

## Клевер (белые головки над травой в куртинах), одуванчики (жёлтые, кучками) и «пушки».
func _build_flowers() -> void:
	var mat := _deco_mat(0.7, 0.01)
	var cl: Array = [_clover_head(false), _clover_head(true)]
	var puff := _dandelion(2)
	for m in cl + [puff]:
		(m as ArrayMesh).surface_set_material(0, mat)
	var dn: Array = _scan_list("dandelion_01", ["a", "b"])
	# клевер
	var gc := {}
	for sp: Array in _clover_spots:
		var r := float(sp[2])
		var cnt := int(PI * r * r * 32.0)
		for k in cnt:
			var i := int(float(sp[0]) * 53.0 + float(sp[1]) * 11.0) + k
			var a := _rnd(i, k, 82) * TAU
			var rr := sqrt(_rnd(i, k, 83)) * r
			var s := float(sp[0]) + cos(a) * rr; var d := float(sp[1]) + sin(a) * rr
			var m := map_at(s, d)
			if m.g < 0.12 or m.r > 0.4 or not _in_lawns(s, d):
				continue
			var v := 1 if _rnd(i, k, 84) < 0.22 else 0
			_put(gc, v, s, d, lawn_y(s, d) + 0.004 + m.b, Vector2(cos(a), sin(a)), lerpf(0.85, 1.15, _rnd(i, k, 85)), lerpf(0.8, 1.25, _rnd(i, k, 86)), _rnd(i, k, 87))
	_deco_mmis(gc, cl, CLOVER_FAR)
	# одуванчики (фотоскан, с цветами и бутонами): кучками (1 на ~26 м², по 4–12); 15 % — отцветшие «пушки»
	var gd_ := {}
	var gp := {}
	for lw: Array in _lawn_rects():
		var s0 := float(lw[0]); var s1 := float(lw[1]); var d0 := float(lw[2]); var d1 := float(lw[3])
		var ncl := int((s1 - s0) * (d1 - d0) / 26.0)
		for c in ncl:
			var i := int(s0 * 17.0 + d0) + c * 31
			var cs := lerpf(s0 + 0.4, s1 - 0.4, _rnd(i, c, 88)); var cd := lerpf(d0 + 0.4, d1 - 0.4, _rnd(i, c, 89))
			var nf := 4 + int(_rnd(i, c, 90) * 8.99)
			for k in nf:
				var a := _rnd(i, k, 91) * TAU
				var rr := sqrt(_rnd(i, k, 92)) * 0.8
				var s := cs + cos(a) * rr; var d := cd + sin(a) * rr
				var m := map_at(s, d)
				if m.g < 0.12 or m.r > 0.5 or not _in_lawns(s, d) or _bed_at(s, d, 0.1) < 9.0:
					continue
				var r := _rnd(i, k, 93)
				var y := lawn_y(s, d) + 0.004 + m.b
				if r < 0.85:
					_put(gd_, 0 if r < 0.45 else 1, s, d, y, _yaw(i, k, 97), lerpf(0.75, 1.1, _rnd(i, k, 94)), lerpf(0.8, 1.2, _rnd(i, k, 95)), _rnd(i, k, 96))
				else:
					_put(gp, 0, s, d, y, _yaw(i, k, 97), lerpf(0.85, 1.2, _rnd(i, k, 94)), lerpf(0.75, 1.3, _rnd(i, k, 95)), _rnd(i, k, 96))
	_deco_mmis(gd_, dn, DANDELION_FAR, _scan_mat("dandelion_01", Vector3(0.84, 0.88, 0.80), 0.16, 0.01, 0.3))
	_deco_mmis(gp, [puff], DANDELION_FAR)

## Головка белого клевера на цветоносе: шарик ~1,8 см (снизу буреет), над травой на 7–10 см.
func _clover_head(withered: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Color(0.62, 0.52, 0.42) if withered else Color(0.94, 0.94, 0.89)
	var bot := Color(0.45, 0.36, 0.28) if withered else Color(0.80, 0.70, 0.62)
	var h := 0.085
	_tube(st, Vector3.ZERO, Vector3(0.006, h * 0.5, 0.0), Vector3(0.004, h, 0.0), 0.0012, Color(0.25, 0.36, 0.12), Color(0.33, 0.45, 0.16))
	_ball(st, Vector3(0.004, h + 0.008, 0.0), Vector3(0.011, 0.0095, 0.011), top, bot)
	return st.commit()

## Одуванчик: 0 — раскрытый жёлтый цветок (≈3 см), 1 — бутон, 2 — белый «пушок».
func _dandelion(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4400 + kind
	var h := 0.09 if kind != 2 else 0.13
	var top := Vector3(0.012, h, 0.004)
	_tube(st, Vector3.ZERO, Vector3(0.01, h * 0.5, 0.0), top, 0.0016, Color(0.30, 0.40, 0.14), Color(0.38, 0.48, 0.18))
	match kind:
		0:
			# чашечка снизу
			_ball(st, top + Vector3(0, 0.003, 0), Vector3(0.007, 0.004, 0.007), Color(0.30, 0.42, 0.12), Color(0.22, 0.32, 0.09))
			# корзинка: неровный край, середина чуть выше
			var c := top + Vector3(0, 0.007, 0)
			var nrim := 16
			var rim: Array[Vector3] = []
			for i in nrim:
				var a := TAU * float(i) / float(nrim)
				var r := 0.015 * rng.randf_range(0.82, 1.12)
				rim.append(c + Vector3(cos(a) * r, -0.002 + rng.randf_range(-0.0015, 0.0015), sin(a) * r))
			var mid := c + Vector3(0, 0.004, 0)
			for i in nrim:
				var j := (i + 1) % nrim
				for pp: Array in [[mid, Color(0.93, 0.66, 0.07)], [rim[i], Color(1.0, 0.84, 0.16)], [rim[j], Color(1.0, 0.84, 0.16)]]:
					var cc: Color = pp[1]
					cc.a = 1.0
					st.set_color(cc)
					st.set_normal(Vector3.UP)
					st.add_vertex(pp[0])
		1:
			_ball(st, top + Vector3(0, 0.008, 0), Vector3(0.0055, 0.011, 0.0055), Color(0.55, 0.60, 0.16), Color(0.28, 0.40, 0.12))
		2:
			_ball(st, top + Vector3(0, 0.016, 0), Vector3(0.017, 0.016, 0.017), Color(0.95, 0.95, 0.92), Color(0.80, 0.80, 0.76))
	return st.commit()

## Тонкий стебель: трёхгранная трубка по кривой, цвет снизу вверх.
func _tube(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, r: float, c0: Color, c1: Color) -> void:
	const SEG := 4
	var rings: Array = []
	for i in SEG + 1:
		var t := float(i) / float(SEG)
		var p := _bez(a, b, c, t)
		var d := (_bez(a, b, c, minf(1.0, t + 0.05)) - _bez(a, b, c, maxf(0.0, t - 0.05))).normalized()
		var x := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
		var y := d.cross(x)
		var ring: Array = []
		for k in 3:
			var an := TAU * float(k) / 3.0
			ring.append([p + (x * cos(an) + y * sin(an)) * r, (x * cos(an) + y * sin(an)), t])
		rings.append(ring)
	for i in SEG:
		for k in 3:
			var k2 := (k + 1) % 3
			var q := [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
			for idx in [0, 1, 2, 0, 2, 3]:
				var v: Array = q[idx]
				var cc := c0.lerp(c1, float(v[2]))
				cc.a = float(v[2])
				st.set_color(cc)
				st.set_normal(v[1])
				st.add_vertex(v[0])

## Шарик (6 долек × 4 пояса): сверху цвет top, снизу bot.
func _ball(st: SurfaceTool, c: Vector3, r: Vector3, top: Color, bot: Color) -> void:
	const NA := 7
	const NB := 4
	var g: Array = []
	for j in NB + 1:
		var th := PI * float(j) / float(NB)
		var row: Array = []
		for i in NA:
			var ph := TAU * float(i) / float(NA)
			var nrm := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			row.append([c + nrm * r, nrm, top.lerp(bot, float(j) / float(NB))])
		g.append(row)
	for j in NB:
		for i in NA:
			var i2 := (i + 1) % NA
			var q := [g[j][i], g[j][i2], g[j + 1][i2], g[j + 1][i]]
			for idx in [0, 1, 2, 0, 2, 3]:
				var v: Array = q[idx]
				var cc: Color = v[2]
				cc.a = 1.0
				st.set_color(cc)
				st.set_normal(v[1])
				st.add_vertex(v[0])

# ---------- клумбы ----------
func _build_beds() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://textures/pilot/begonia_atlas.json"))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/pilot/pilot_begonia.gdshader")
	mat.set_shader_parameter("atlas", load("res://textures/pilot/begonia_atlas.png"))
	mat.set_shader_parameter("far", BEGONIA_FAR)
	mat.set_shader_parameter("gloss", 0.7)
	var near: Array[ArrayMesh] = []
	var far: Array[ArrayMesh] = []
	for v in BEGONIA_VARIANTS:
		var m0 := _begonia(info, v, false)
		m0.surface_set_material(0, mat)
		near.append(m0)
		var m1 := _begonia(info, v, true)
		m1.surface_set_material(0, mat)
		far.append(m1)
	var bidx := -1
	for b: Array in data["beds"]:
		bidx += 1
		var bronze := 1.0 if bidx in BRONZE_BEDS else 0.0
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
					var v := int(_rnd(i, j, 8) * (float(BEGONIA_VARIANTS) - 0.001))
					var key := Vector3i(int(floor(ss / TILE)), int(floor(dd / TILE)), v)
					if not groups.has(key):
						groups[key] = []
					# окраска: середина клумбы — красная, край — коралловая, на границе вперемешку
					var coral := 1.0 if k > 0.55 + (_rnd(i, j, 10) - 0.5) * 0.18 else 0.0
					var y := lawn_z(dd) + 0.004 + bed_h_off(bed_off(b, ss, dd), b)
					groups[key].append([ss, dd, y, _rnd(i, j, 7), 0.0 if bronze > 0.5 else coral, bronze])
				d += BEGONIA_STEP
			s += BEGONIA_STEP * 0.866
			row += 1
		for key: Vector3i in groups:
			var pts: Array = groups[key]
			# полный кустик тень не отбрасывает (в 5 проходах теней он дорогой) — тень даёт облегчённый кустик-«тень»
			var m0 := _mmi(near[key.z], pts, 1.0, false)
			var m1 := _mmi(far[key.z], pts, 1.0, false)
			var ms := _mmi(far[key.z], pts, 1.0, true)
			ms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			_plant_tiles.append([m0, m1, _center(pts), pts.size(), ms])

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
		# кустики разной высоты: одни приземистые, другие вытянулись
		var sy := (0.78 + 0.5 * fposmod(float(p[3]) * 7.0, 1.0)) if plant > 0.5 else (0.9 + 0.2 * fposmod(float(p[3]) * 7.0, 1.0))
		var bs := Basis(Vector3.UP, float(p[3]) * 917.0).scaled(Vector3(sc, sc * sy, sc))
		mm.set_instance_transform(k, Transform3D(bs, Vector3(w.x, base_y + float(p[2]), w.y)))
		# x — коралловый цветок (бегония), y — оттенок, z — бронзовая листва
		mm.set_instance_custom_data(k, Color(float(p[4]) if plant > 0.5 else 0.0, float(p[3]), float(p[5]) if p.size() > 5 else 0.0, 0.0))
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
		# слои травы: рядом все, дальше меньше, за 20 м — только земля с фото газона (травинка там мельче пикселя)
		var k := SHELLS
		if dist > 20.0:
			k = 0
		elif dist > 12.0:
			k = 8
		elif dist > 6.0:
			k = 16
		(t[0] as MultiMeshInstance3D).multimesh.visible_instance_count = 1 + k
	for t: Array in _plant_tiles:
		var dist := maxf(0.0, (t[2] as Vector3).distance_to(cp) - TILE * 0.6)
		(t[0] as MultiMeshInstance3D).visible = dist < BEGONIA_NEAR
		(t[1] as MultiMeshInstance3D).visible = dist >= BEGONIA_NEAR and dist < BEGONIA_FAR
		(t[4] as MultiMeshInstance3D).visible = dist < BEGONIA_FAR
	for t: Array in _weed_tiles:
		var dist := (t[1] as Vector3).distance_to(cp)
		(t[0] as MultiMeshInstance3D).visible = dist < WEED_FAR + TILE
	for t: Array in _deco_tiles:
		var dist := (t[1] as Vector3).distance_to(cp)
		(t[0] as MultiMeshInstance3D).visible = dist < float(t[2]) + DECO_TILE * 0.7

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
		var nl := rng.randi_range(4, 6)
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
			var L := rng.randf_range(0.066, 0.094) * (1.15 - 0.40 * t)
			var hw := L * float(c["w"]) / maxf(0.01, float(c["h"])) * 0.5
			_bleaf(st, p, fwd * L, fwd.cross(face).normalized() * hw, face, c, 0.45 + 0.55 * t)
		# соцветие на конце стебля: гроздь из 3–5 цветков и бутонов на коротких цветоножках, над листвой
		var nf := rng.randi_range(3, 5) if rng.randf() < 0.62 else 0
		for fi in nf:
			var fa := float(fi) / float(maxi(1, nf)) * TAU + rng.randf_range(-0.5, 0.5)
			var spread := rng.randf_range(0.008, 0.022)
			var ped := Vector3(cos(fa) * spread, rng.randf_range(0.02, 0.04), sin(fa) * spread)
			var fp := tip + ped
			_stem(st, tip, tip + ped * 0.5, fp, 0.0012, true)
			var fface := (Vector3.UP * rng.randf_range(0.5, 1.0) + Vector3(cos(fa), 0, sin(fa)) * 0.6 + dir * 0.3).normalized()
			var c: Dictionary = flowers[rng.randi() % flowers.size()]
			var sz := rng.randf_range(0.02, 0.028) if rng.randf() > 0.25 else 0.011       # в грозди и бутоны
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


# ---------- мелочи жизни (10.12) ----------
## Окурки у урн, у остановки, у скамеек и у входа; бумажки и чеки у урн и остановки; редкие сухие листья липы под
## деревьями (лето); крышки от бутылок. Всё лежит на мощении: высота — по сетке ходьбы площади. Видно до 18 м.
const LITTER_FAR := 18.0
const L_BINS := [[23.9, 41.2], [23.9, 52.2], [75.7, 41.2], [75.8, 52.2], [40.5, 34.6], [59.5, 34.5], [75.5, 70.5], [83.0, 70.5], [24.0, 70.6]]
const L_BENCHES := [[23.6, 38.5], [23.6, 44.0], [23.6, 49.5], [23.6, 55.0], [28.5, 34.1], [36.0, 34.1], [76.1, 38.5], [76.1, 44.0],
	[76.1, 49.5], [76.1, 55.0], [63.5, 34.0], [71.0, 34.0]]
const L_SPOTS := [[79.1, 70.0, 2.8, 30, 4], [50.0, 4.0, 5.0, 16, 1], [79.1, 72.6, 2.0, 10, 1], [10.0, 72.0, 6.0, 6, 1], [100.5, 40.0, 3.0, 5, 0]]   # s, d, радиус, окурков, бумажек
var _walk: Dictionary = {}

func _walk_z(s: float, d: float) -> float:
	if _walk.is_empty():
		_walk = JSON.parse_string(FileAccess.get_file_as_string("res://world/pilot/sobornaya_walk.json"))
	var st := float(_walk["step"]); var w := int(_walk["w"]); var h := int(_walk["h"])
	var fx := clampf((s - float(_walk["s0"])) / st, 0.0, w - 1.001)
	var fy := clampf((d - float(_walk["d0"])) / st, 0.0, h - 1.001)
	var i := int(fx); var j := int(fy); fx -= i; fy -= j
	var z: Array = _walk["z"]
	var a := lerpf(float(z[j * w + i]), float(z[j * w + i + 1]), fx)
	var b := lerpf(float(z[(j + 1) * w + i]), float(z[(j + 1) * w + i + 1]), fx)
	return lerpf(a, b, fy)

func _litter_meshes() -> Array:
	var out: Array = []
	# 0 окурок: цилиндр 0,8 × 2,5 см, лежит вдоль X; фильтр рыжий, остальное — серо-белое, кончик обгорелый
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var segs := [[-0.0125, -0.003, Color(0.70, 0.48, 0.24, 0)], [-0.003, 0.010, Color(0.86, 0.85, 0.81, 0)], [0.010, 0.0125, Color(0.30, 0.28, 0.26, 0)]]
	for sg: Array in segs:
		for k in sides:
			var a0 := TAU * k / sides; var a1 := TAU * (k + 1) / sides
			var p := [Vector3(sg[0], sin(a0) * 0.004, cos(a0) * 0.004), Vector3(sg[1], sin(a0) * 0.004, cos(a0) * 0.004),
				Vector3(sg[1], sin(a1) * 0.004, cos(a1) * 0.004), Vector3(sg[0], sin(a1) * 0.004, cos(a1) * 0.004)]
			var nm := Vector3(0, sin((a0 + a1) * 0.5), cos((a0 + a1) * 0.5))
			for q in [0, 1, 2, 0, 2, 3]:
				st.set_color(sg[2]); st.set_normal(nm); st.add_vertex(p[q])
	out.append(st.commit())
	# 1 бумажка / чек: смятый прямоугольник 6 × 9 см (средняя складка приподнята)
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pp := [Vector3(-0.03, 0.0, -0.045), Vector3(0.03, 0.0, -0.045), Vector3(0.03, 0.006, 0.0), Vector3(-0.03, 0.004, 0.0),
		Vector3(-0.03, 0.0, 0.045), Vector3(0.03, 0.0, 0.045)]
	for tri in [[0, 1, 2], [0, 2, 3], [3, 2, 5], [3, 5, 4]]:
		for q: int in tri:
			st.set_color(Color(0.88, 0.88, 0.85, 0)); st.set_normal(Vector3.UP); st.add_vertex(pp[q])
	out.append(st.commit())
	# 2 сухой лист липы: сердцевидный многоугольник 6 × 7 см, к краю светлее, чуть свёрнут
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array = []
	for k in 10:
		var a := TAU * k / 10.0
		var r := 0.032 * (1.0 + 0.18 * cos(a * 2.0)) * (0.85 if absf(sin(a)) < 0.3 and cos(a) < 0 else 1.0)
		ring.append(Vector3(cos(a) * r, 0.004 * absf(sin(a)), sin(a) * r * 1.1))
	for k in 10:
		for v: Vector3 in [Vector3(0, 0.002, 0), ring[k], ring[(k + 1) % 10]]:
			st.set_color(Color(0.46, 0.38, 0.16, 0) if v.length() < 0.005 else Color(0.62, 0.52, 0.24, 0))
			st.set_normal(Vector3.UP); st.add_vertex(v)
	out.append(st.commit())
	# 3 крышка от бутылки: низкий цилиндр Ø 3 см
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var a0 := TAU * k / 8.0; var a1 := TAU * (k + 1) / 8.0
		for v: Vector3 in [Vector3(0, 0.006, 0), Vector3(cos(a0) * 0.015, 0.006, sin(a0) * 0.015), Vector3(cos(a1) * 0.015, 0.006, sin(a1) * 0.015)]:
			st.set_color(Color(0.62, 0.60, 0.56, 0)); st.set_normal(Vector3.UP); st.add_vertex(v)
		var q := [Vector3(cos(a0) * 0.015, 0, sin(a0) * 0.015), Vector3(cos(a1) * 0.015, 0, sin(a1) * 0.015),
			Vector3(cos(a1) * 0.015, 0.006, sin(a1) * 0.015), Vector3(cos(a0) * 0.015, 0.006, sin(a0) * 0.015)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(0.50, 0.48, 0.45, 0)); st.set_normal(Vector3(cos(a0), 0, sin(a0))); st.add_vertex(q[i])
	out.append(st.commit())
	return out

func _build_litter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1012
	var groups: Dictionary = {}
	var put := func(s: float, d: float, kind: int, lift: float) -> void:
		if _in_lawns(s, d):
			return
		var w := _w(s, d)
		var y := base_y + _walk_z(s, d) + lift
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12))
		var key := Vector3i(int(floor(w.x / 12.0)), int(floor(w.y / 12.0)), kind)
		if not groups.has(key):
			groups[key] = []
		groups[key].append([Transform3D(b, Vector3(w.x, y, w.y)), rng.randf()])
	var scatter := func(cs: float, cd: float, rad: float, nb: int, np: int) -> void:
		for k in nb:
			var a := rng.randf() * TAU; var r := lerpf(0.3, rad, sqrt(rng.randf()))
			put.call(cs + cos(a) * r, cd + sin(a) * r, 0, 0.004)
		for k in np:
			var a := rng.randf() * TAU; var r := lerpf(0.4, rad, sqrt(rng.randf()))
			put.call(cs + cos(a) * r, cd + sin(a) * r, 1 if rng.randf() < 0.8 else 3, 0.001)
	for b: Array in L_BINS:
		scatter.call(float(b[0]), float(b[1]), 1.6, rng.randi_range(6, 12), rng.randi_range(0, 2))
	for b: Array in L_BENCHES:
		scatter.call(float(b[0]), float(b[1]), 1.4, rng.randi_range(2, 5), 1 if rng.randf() < 0.25 else 0)
	for sp: Array in L_SPOTS:
		scatter.call(float(sp[0]), float(sp[1]), float(sp[2]), int(sp[3]), int(sp[4]))
	for t: Array in PilotBuildings.TREES:      # редкие сухие листья под липами (лето)
		for k in rng.randi_range(4, 9):
			var a := rng.randf() * TAU; var r := lerpf(0.5, 3.5, sqrt(rng.randf()))
			put.call(float(t[0]) + cos(a) * r, float(t[1]) + sin(a) * r, 2, 0.002)
	_deco_mmis(groups, _litter_meshes(), LITTER_FAR, _deco_mat(0.8, 0.0))
