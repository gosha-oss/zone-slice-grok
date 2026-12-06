extends Node3D
class_name PilotGreen
## Живая зелень площади: трава пучками на газонах и кустики бегонии на клумбах (формы — world/pilot/*_green.json,
## их пишет сборщик площади в Blender). Рядом с героем густо, дальше реже, вдали трава «уходит» в землю
## (шейдер плавно опускает пучки), за 60 м остаётся только текстура газона. Всё — MultiMesh квадратами 6×6 м,
## каждые 0,25 с у квадрата меняется число видимых пучков по расстоянию до камеры.

const TILE := 6.0
const GRASS_STEP := 0.155         # шаг сетки пучков, м (~40 на м²)
const BEGONIA_STEP := 0.19        # шаг посадки бегонии, м
const GRASS_FAR := 46.0
const BEGONIA_FAR := 38.0

var origin := Vector2.ZERO
var u := Vector2.RIGHT
var n := Vector2.DOWN
var base_y := 0.0
var data: Dictionary = {}
var _tiles: Array = []            # [MultiMeshInstance3D, центр, полное число, дальность]
var _t := 0.0

func setup(o: Vector2, uu: Vector2, nn: Vector2, y: float, path: String) -> void:
	origin = o; u = uu; n = nn; base_y = y
	if not FileAccess.file_exists(path):
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(path))
	_build()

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
	var r: Array = data["bed_rings"]       # [[k, h], …] от края к центру
	if k >= float(r[0][0]):
		return 0.0
	for i in r.size() - 1:
		var k0 := float(r[i][0]); var k1 := float(r[i + 1][0])
		if k <= k0 and k >= k1:
			return lerpf(float(r[i][1]), float(r[i + 1][1]), (k0 - k) / maxf(0.001, k0 - k1))
	return float(r[r.size() - 1][1])

func _in_bed(s: float, d: float) -> Array:
	for b: Array in data["beds"]:
		if s >= float(b[0]) - 0.1 and s <= float(b[1]) + 0.1 and d >= float(b[2]) - 0.1 and d <= float(b[3]) + 0.1:
			var k := bed_k(b, s, d)
			if k < 1.03:
				return [b, k]
	return []

func _rnd(i: int, j: int, salt: int) -> float:
	var h := (i * 73856093) ^ (j * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0

func _build() -> void:
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = load("res://world/pilot/pilot_grass.gdshader")
	grass_mat.set_shader_parameter("tufts", load("res://textures/pilot/grass_tufts.png"))
	grass_mat.set_shader_parameter("far", GRASS_FAR)
	var flower_mat := ShaderMaterial.new()
	flower_mat.shader = load("res://world/pilot/pilot_begonia.gdshader")
	flower_mat.set_shader_parameter("atlas", load("res://textures/pilot/begonia_atlas.png"))
	flower_mat.set_shader_parameter("far", BEGONIA_FAR)
	var grass_mesh := _grass_clump()
	grass_mesh.surface_set_material(0, grass_mat)
	var plants: Array[ArrayMesh] = []
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://textures/pilot/begonia_atlas.json"))
	for v in 3:
		var m := _begonia(info, v)
		m.surface_set_material(0, flower_mat)
		plants.append(m)
	# --- трава: квадраты TILE×TILE в координатах площади (s, d) ---
	for lw: Array in data["lawns"]:
		var s0 := float(lw[0]); var s1 := float(lw[1]); var d0 := float(lw[2]); var d1 := float(lw[3])
		var ts := s0
		while ts < s1:
			var td := d0
			while td < d1:
				var pts: Array = []
				var a := ts
				var i0 := int(floor(ts / GRASS_STEP))
				for i in range(i0, int(ceil(minf(ts + TILE, s1) / GRASS_STEP))):
					for j in range(int(floor(td / GRASS_STEP)), int(ceil(minf(td + TILE, d1) / GRASS_STEP))):
						var s := (float(i) + _rnd(i, j, 1)) * GRASS_STEP
						var d := (float(j) + _rnd(i, j, 2)) * GRASS_STEP
						if s < ts or s >= minf(ts + TILE, s1) or d < td or d >= minf(td + TILE, d1):
							continue
						if s < s0 + 0.05 or s > s1 - 0.05 or d < d0 + 0.05 or d > d1 - 0.05:
							continue
						var bd := _in_bed(s, d)
						if not bd.is_empty() and float(bd[1]) < 1.06:
							continue
						pts.append([s, d, lawn_z(d), _rnd(i, j, 3), _rnd(i, j, 4)])
				if not pts.is_empty():
					_add_tile(grass_mesh, pts, GRASS_FAR, 0)
				td += TILE
			ts += TILE
	# --- бегония: ряды по клумбам ---
	var vi := 0
	for b: Array in data["beds"]:
		var pts: Array = []
		var s := float(b[0]) + 0.08
		var row := 0
		while s < float(b[1]) - 0.05:
			var d := float(b[2]) + 0.08 + (BEGONIA_STEP * 0.5 if row % 2 == 1 else 0.0)
			while d < float(b[3]) - 0.05:
				var i := int(s * 100.0); var j := int(d * 100.0)
				var ss := s + (_rnd(i, j, 5) - 0.5) * 0.06
				var dd := d + (_rnd(i, j, 6) - 0.5) * 0.06
				var k := bed_k(b, ss, dd)
				if k < 0.93:
					pts.append([ss, dd, lawn_z(dd) + 0.004 + bed_h(k), _rnd(i, j, 7), _rnd(i, j, 8)])
				d += BEGONIA_STEP
			s += BEGONIA_STEP * 0.866
			row += 1
		# клумба делится на куски по 6 м, у каждого куска — свой вариант кустика по очереди
		var groups := {}
		for p: Array in pts:
			var key := Vector2i(int(floor(float(p[0]) / TILE)), int(floor(float(p[1]) / TILE)))
			if not groups.has(key):
				groups[key] = [[], [], []]
			groups[key][int(float(p[4]) * 2.999)].append(p)
		for key in groups:
			for v in 3:
				if not groups[key][v].is_empty():
					_add_tile(plants[v], groups[key][v], BEGONIA_FAR, 1)
		vi += 1

func _add_tile(mesh: Mesh, pts: Array, far: float, kind: int) -> void:
	# случайный порядок: при уменьшении числа видимых пучков трава редеет равномерно
	pts.shuffle()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = pts.size()
	var c := Vector3.ZERO
	for k in pts.size():
		var p: Array = pts[k]
		var w := _w(float(p[0]), float(p[1]))
		var pos := Vector3(w.x, base_y + float(p[2]), w.y)
		c += pos
		var yaw := float(p[3]) * TAU
		var sc := 0.85 + 0.35 * float(p[4]) if kind == 0 else 0.85 + 0.3 * float(p[3])
		var bs := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * (0.8 + 0.4 * float(p[3])) if kind == 0 else sc, sc))
		mm.set_instance_transform(k, Transform3D(bs, pos))
		# x — какая полоса пучков (0 подстрижен, 1 длиннее), y — оттенок, z — фаза ветра
		mm.set_instance_custom_data(k, Color(1.0 if float(p[4]) > 0.92 else 0.0, float(p[3]), float(p[4]), 0.0))
	c /= float(pts.size())
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = far + TILE
	add_child(mi)
	_tiles.append([mi, c, pts.size(), far])

func _process(delta: float) -> void:
	_t += delta
	if _t < 0.25:
		return
	_t = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	for t: Array in _tiles:
		var dist := (t[1] as Vector3).distance_to(cp) - TILE * 0.7
		var f := clampf(1.0 - (dist - 12.0) / (float(t[3]) - 12.0) * 0.8, 0.12, 1.0)
		if dist > float(t[3]):
			f = 0.0
		(t[0] as MultiMeshInstance3D).multimesh.visible_instance_count = int(float(t[2]) * f)

## Пучок травы: две скрещённые карточки 30×9,5 см, низ — у земли. UV.x — по ширине, UV.y: 0 верх, 1 низ (полоса атласа выбирается в шейдере).
func _grass_clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var a := float(k) * PI * 0.5 + 0.3
		var dx := Vector3(cos(a), 0.0, sin(a)) * 0.15
		var h := 0.095
		var q := [Vector3.ZERO - dx, Vector3.ZERO + dx, dx + Vector3(0, h, 0), -dx + Vector3(0, h, 0)]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[idx])
			st.add_vertex(q[idx])
	return st.commit()

## Кустик бегонии (высота ~16 см, ширина ~22 см): розетка листьев на черешках, сверху 5–8 цветков.
## Вариант 0 — красная, 1 — розовая, 2 — смесь. UV — клетки атласа begonia_atlas.png.
func _begonia(info: Dictionary, variant: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021 + variant * 17
	var leaves: Array = info["leaves"]
	var flowers: Array = info["flowers"]
	var nl := 14
	for i in nl:
		var a := float(i) * 2.39996 + rng.randf_range(-0.3, 0.3)
		var tier := float(i) / float(nl)                       # нижние листья шире и положе, верхние — ближе к центру
		var dir := Vector3(cos(a), 0.0, sin(a))
		var L := rng.randf_range(0.055, 0.075) * (1.15 - 0.35 * tier)
		var base := dir * (0.02 + 0.03 * (1.0 - tier)) + Vector3(0, 0.03 + 0.08 * tier, 0)
		var tilt := deg_to_rad(lerpf(15.0, 55.0, tier) + rng.randf_range(-10.0, 10.0))
		var blade := (dir * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
		var side := blade.cross(Vector3.UP).normalized()
		var c: Dictionary = leaves[rng.randi() % leaves.size()]
		var lw := L * float(c["w"]) / maxf(0.01, float(c["h"]))
		_quad(st, base, blade * L, side * lw * 0.5, c, 0.45 + 0.55 * tier, 0.0)
	var nf := 5 + variant + rng.randi() % 3
	for i in nf:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.07)
		var p := Vector3(cos(a) * r, rng.randf_range(0.12, 0.17), sin(a) * r)
		var red := variant == 0 or (variant == 2 and rng.randf() < 0.5)
		var pool: Array = []
		for f: Dictionary in flowers:
			if bool(f["red"]) == red:
				pool.append(f)
		if pool.is_empty():
			pool = flowers
		var c: Dictionary = pool[rng.randi() % pool.size()]
		var face := (Vector3(cos(a), 0.0, sin(a)) * 0.6 + Vector3.UP * rng.randf_range(0.5, 1.0)).normalized()
		var s1 := face.cross(Vector3(0, 0, 1) if absf(face.z) < 0.9 else Vector3(1, 0, 0)).normalized()
		var s2 := face.cross(s1).normalized()
		var sz := rng.randf_range(0.022, 0.03)
		_quad(st, p - s2 * sz, s2 * sz * 2.0, s1 * sz, c, 1.0, 1.0)
	st.generate_tangents()
	return st.commit()

## Пластинка: от base вдоль len на длину, в стороны ±half. Цвет вершин: R — тень (низ кустика темнее), G — 1 у цветка.
func _quad(st: SurfaceTool, base: Vector3, len_: Vector3, half: Vector3, c: Dictionary, ao: float, flower: float) -> void:
	var u0 := float(c["u0"]); var v0 := float(c["v0"]); var cell := float(c["cell"])
	var w := float(c["w"]); var h := float(c["h"])
	var nrm := len_.cross(half).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
	var pts := [base - half, base + half, base + half + len_, base - half + len_]
	var uv_b := v0 + cell * (0.996 if flower < 0.5 else 0.5 + h * 0.5)
	var uv_t := v0 + cell * ((0.996 - h) if flower < 0.5 else 0.5 - h * 0.5)
	var uvs := [Vector2(u0 + cell * (0.5 - w * 0.5), uv_b), Vector2(u0 + cell * (0.5 + w * 0.5), uv_b),
		Vector2(u0 + cell * (0.5 + w * 0.5), uv_t), Vector2(u0 + cell * (0.5 - w * 0.5), uv_t)]
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(ao if idx < 2 else minf(1.0, ao + 0.25), flower, 0.0, 1.0))
		st.set_normal((nrm + Vector3.UP * 0.6).normalized())
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])
