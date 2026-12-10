extends Node3D
class_name CityTufts
## Настоящие растения у ног по всему городу (10.12): поверх объёмной травы (city_grass.gdshader) вокруг камеры
## стоят фотосканы Poly Haven (CC0, world/plants): пучки бермуды, сухие и примятые травинки, кислица пятнами,
## подорожник и розетки одуванчика. Места считаются по сетке травы квадрата (там, где нет дорог, площадок, домов),
## одинаково при каждом заходе (случайность от места). Видны в радиусе RADIUS, у края плавно уменьшаются.

static var RADIUS := 13.0      # качество: низко 9, средне 13, ультра 16
const SCAT_R := 20.0          # кусок травы ближе этого — места растений посчитаны и лежат в памяти
const DROP_R := 70.0
const BUCKET := 8.0           # места разложены по клеткам 8 м: на каждом шаге смотрим только клетки в радиусе
const DENS := {"clump": 2.2, "tall": 0.3, "dry": 0.3, "sorrel": 0.5, "weed": 0.04, "dande": 0.05}

var streamer: Node3D
var _mm: Array[MultiMesh] = []          # по одной на вид сетки
var _kinds: Array = []                  # [вид растения, сетка]
var _by_kind := {}                      # вид растения -> номера сеток
var _cache := {}                        # сетка куска травы -> {клетка 8 м (Vector2i) -> PackedFloat32Array (x, y, z, поворот, размер, сетка, оттенок)}
var _last := Vector3(1e9, 0.0, 0.0)
var _t := 0.0
static var debug := false

func _ready() -> void:
	var groups := [
		["clump", "grass_bermuda_01", ["small_a", "small_b", "small_c", "small_d", "small_e", "small_f", "medium_c", "medium_e", "single_a", "single_b"]],
		["tall", "grass_bermuda_01", ["medium_a", "medium_b", "medium_d", "medium_f", "seedling_a", "seedling_b", "seedling_c"]],
		["dry", "grass_bermuda_01", ["dead_a", "dead_b", "flattened_a"]],
		["sorrel", "shrub_sorrel_01", ["a", "b", "c", "e", "f", "g", "h", "i", "j"]],
		["weed", "weed_plant_02", ["c", "d", "e"]],
		["dande", "dandelion_01", ["d", "e"]]]
	var mats := {
		"grass_bermuda_01": _scan_mat("grass_bermuda_01", Vector3(0.86, 0.88, 0.66), 0.12, 0.012, 0.55),
		"shrub_sorrel_01": _scan_mat("shrub_sorrel_01", Vector3(0.80, 0.85, 0.78), 0.06, 0.004, 0.5),
		"weed_plant_02": _scan_mat("weed_plant_02", Vector3(0.78, 0.83, 0.76), 0.08, 0.004, 0.35),
		"dandelion_01": _scan_mat("dandelion_01", Vector3(0.80, 0.85, 0.78), 0.1, 0.005, 0.35)}
	for g: Array in groups:
		var meshes := _scan(String(g[1]))
		var ids: Array[int] = []
		for key: String in g[2]:
			if not meshes.has(key):
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[key]
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mats.get(String(g[1]))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			ids.append(_mm.size())
			_mm.append(mm)
			_kinds.append([g[0], key])
		_by_kind[g[0]] = ids

func _scan(name_: String) -> Dictionary:
	var out := {}
	var pth := "res://world/plants/%s.glb" % name_
	if not ResourceLoader.exists(pth):
		return out
	var root := (load(pth) as PackedScene).instantiate()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D:
			out[String(nd.name)] = (nd as MeshInstance3D).mesh
		for c in nd.get_children():
			stack.append(c)
	root.free()
	return out

func _scan_mat(name_: String, tint: Vector3, h_ref: float, sway: float, up_n: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/plants/scan_plant.gdshader")
	for ch: String in ["alb", "nrm", "orm"]:
		var p := "res://textures/pilot/scan_%s_%s.png" % [name_, ch]
		if ResourceLoader.exists(p):
			m.set_shader_parameter(ch, load(p))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("h_ref", h_ref)
	m.set_shader_parameter("sway_m", sway)
	m.set_shader_parameter("up_normal", up_n)
	return m

static func _hf(a: int, b: int, salt: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777215.0

static func _vn(x: float, z: float, salt: int) -> float:
	var i := int(floor(x))
	var j := int(floor(z))
	var fx := x - i
	var fz := z - j
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	return lerpf(lerpf(_hf(i, j, salt), _hf(i + 1, j, salt), fx), lerpf(_hf(i, j + 1, salt), _hf(i + 1, j + 1, salt), fx), fz)

## Места растений на куске травы (мировые координаты).
func _scatter(mesh: Mesh, org: Vector3) -> Dictionary:
	var buckets := {}
	if mesh == null:
		return buckets
	var arr := mesh.surface_get_arrays(0)
	var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var ii: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var kinds: Array = DENS.keys()
	for t in range(0, ii.size(), 3):
		var a := vv[ii[t]]; var b := vv[ii[t + 1]]; var c := vv[ii[t + 2]]
		var area := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
		if area < 0.01:
			continue
		var ga := cc[ii[t]].r; var gb := cc[ii[t + 1]].r; var gc := cc[ii[t + 2]].r
		if maxf(ga, maxf(gb, gc)) < 0.2:
			continue
		var sx := int(floor((org.x + a.x) * 4.0)) + t
		var sz := int(floor((org.z + a.z) * 4.0))
		for ki in kinds.size():
			var kind: String = kinds[ki]
			var ids: Array = _by_kind.get(kind, [])
			if ids.is_empty():
				continue
			var exp_n := area * float(DENS[kind])
			var n := int(exp_n)
			if _hf(sx, sz, 900 + ki) < exp_n - n:
				n += 1
			for k in n:
				var r1 := _hf(sx + k, sz, ki * 31 + 1)
				var r2 := _hf(sx, sz + k, ki * 31 + 2)
				if r1 + r2 > 1.0:
					r1 = 1.0 - r1; r2 = 1.0 - r2
				var p := a + (b - a) * r1 + (c - a) * r2
				# сколько травы именно в этой точке (веса земли плавно меняются по треугольнику — без ступенек)
				var gp := ga + (gb - ga) * r1 + (gc - ga) * r2
				if _hf(sx - k, sz - k, ki * 31 + 7) > smoothstep(0.15, 0.65, gp):
					continue
				var wx := org.x + p.x
				var wz := org.z + p.z
				# кислица — куртинами, одуванчики и подорожник — чаще у дорожек и на вытоптанном (тут — пятнами)
				if kind == "sorrel" and _vn(wx * 0.35, wz * 0.35, 7) < 0.62:
					continue
				if (kind == "weed" or kind == "dande") and _vn(wx * 0.2, wz * 0.2, 11) < 0.45:
					continue
				var tall := _vn(wx * 0.5, wz * 0.5, 13)
				if kind == "tall" and tall < 0.45:
					continue
				var sc := lerpf(0.75, 1.2, _hf(sx + k, sz + k, ki * 31 + 3)) * (lerpf(0.85, 1.3, tall) if kind != "sorrel" else 1.0)
				var bk := Vector2i(int(floor(wx / BUCKET)), int(floor(wz / BUCKET)))
				if not buckets.has(bk):
					buckets[bk] = []
				(buckets[bk] as Array).append_array([wx, org.y + p.y - 0.002, wz, _hf(sx + k, sz - k, ki * 31 + 4) * TAU, sc,
					float(ids[int(_hf(sx - k, sz + k, ki * 31 + 5) * ids.size()) % ids.size()]), _hf(sx + 2 * k, sz, ki * 31 + 6)])
	for bk: Variant in buckets.keys():
		buckets[bk] = PackedFloat32Array(buckets[bk])
	return buckets

func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or streamer == null:
		return
	_t = 0.25
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	# места растений: считать для ближних кусков (не больше одного за раз), забыть дальние
	var made := 0
	var half: float = ChunkBuilder.LAWN_TILE * CityData.CELL * 0.5
	var live := {}
	for e: Dictionary in streamer.get("_lawn"):
		var c: Vector3 = e.c
		var d := Vector2(maxf(absf(cp.x - c.x) - half, 0.0), maxf(absf(cp.z - c.z) - half, 0.0)).length()
		var mesh: Mesh = e.mesh
		if d < SCAT_R:
			live[mesh] = true
			if not _cache.has(mesh) and made < 1 and is_instance_valid(e.node):
				_cache[mesh] = _scatter(mesh, (e.node as Node3D).position)
				made += 1
				_last = Vector3(1e9, 0.0, 0.0)
		elif d < DROP_R and _cache.has(mesh):
			live[mesh] = true
	for mesh: Variant in _cache.keys():
		if not live.has(mesh):
			_cache.erase(mesh)
	if cp.distance_to(_last) < 1.5:
		return
	_last = cp
	# выбрать ближние, посчитать по сеткам, разложить одним буфером
	var sel := PackedFloat32Array()     # номер сетки, x, y, z, поворот, размер, оттенок
	var cnt := PackedInt32Array()
	cnt.resize(_mm.size())
	var r2 := RADIUS * RADIUS
	var b0 := Vector2i(int(floor((cp.x - RADIUS) / BUCKET)), int(floor((cp.z - RADIUS) / BUCKET)))
	var b1 := Vector2i(int(floor((cp.x + RADIUS) / BUCKET)), int(floor((cp.z + RADIUS) / BUCKET)))
	var lists: Array[PackedFloat32Array] = []
	for mesh: Variant in _cache.keys():
		var bks: Dictionary = _cache[mesh]
		for bx in range(b0.x, b1.x + 1):
			for bz in range(b0.y, b1.y + 1):
				var key := Vector2i(bx, bz)
				if bks.has(key):
					lists.append(bks[key])
	for pts: PackedFloat32Array in lists:
		for i in range(0, pts.size(), 7):
			var dx := pts[i] - cp.x
			var dz := pts[i + 2] - cp.z
			var dd := dx * dx + dz * dz
			if dd > r2:
				continue
			var fade := 1.0 - smoothstep(RADIUS - 4.0, RADIUS, sqrt(dd))
			var mi := int(pts[i + 5])
			cnt[mi] += 1
			sel.append(mi); sel.append(pts[i]); sel.append(pts[i + 1]); sel.append(pts[i + 2])
			sel.append(pts[i + 3]); sel.append(pts[i + 4] * fade); sel.append(pts[i + 6])
	var off := PackedInt32Array()
	off.resize(_mm.size() + 1)
	for mi in _mm.size():
		off[mi + 1] = off[mi] + cnt[mi]
	var cur := off.duplicate()
	var all := PackedFloat32Array()
	all.resize(off[_mm.size()] * 16)
	for j in range(0, sel.size(), 7):
		var mi := int(sel[j])
		var o := cur[mi] * 16
		cur[mi] += 1
		var s := sel[j + 5]
		var cs := cos(sel[j + 4]) * s
		var sn := sin(sel[j + 4]) * s
		all[o] = cs; all[o + 1] = 0.0; all[o + 2] = sn; all[o + 3] = sel[j + 1]
		all[o + 4] = 0.0; all[o + 5] = s; all[o + 6] = 0.0; all[o + 7] = sel[j + 2]
		all[o + 8] = -sn; all[o + 9] = 0.0; all[o + 10] = cs; all[o + 11] = sel[j + 3]
		all[o + 12] = sel[j + 6]; all[o + 13] = 0.0; all[o + 14] = 0.0; all[o + 15] = 0.0
	if debug:
		print("[tufts] кусков %d, растений рядом %d" % [_cache.size(), sel.size() / 7])
	for mi in _mm.size():
		_mm[mi].instance_count = cnt[mi]
		if cnt[mi] > 0:
			_mm[mi].buffer = all.slice(off[mi] * 16, off[mi + 1] * 16)
