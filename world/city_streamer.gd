extends Node3D
## Подгружает квадраты города вокруг игрока и выгружает дальние. Входы в здания и езда — без экранов загрузки.

@export var target_path: NodePath
@export var view_radius: float = 1400.0      # как далеко видны дома и дороги, м
@export var collision_radius: float = 420.0  # где есть физика, м
@export var max_tasks: int = 3               # сколько квадратов строится одновременно
@export var apply_per_frame: int = 2
@export var decal_range: float = 450.0       # как далеко видны разметка и люки, м
@export var detail_range: float = 200.0      # как далеко видны мелкие детали (прутья, столбики), м
@export var glow_range: float = 900.0        # как далеко видны огни и пятна света, м
@export var real_lights: int = 14            # сколько ближайших фонарей светят по-настоящему
@export var build_far: bool = true           # дальний силуэт города (в быстром просмотре домов не нужен)

signal initial_ready

var loaded: Dictionary = {}     # Vector2i -> {node, body, pending_shape}
var pending: Dictionary = {}    # Vector2i -> true
var queue: Array[Vector2i] = []
var is_ready: bool = false
var tris_total: int = 0

var _target: Node3D
var _last_c := Vector2i(-9999, -9999)
var _done: Array = []
var _mutex := Mutex.new()
var _task_ids: Array[int] = []
var _mat: Material               # город: земля, дома, дороги (текстуры из листов)
var _decal_mat: StandardMaterial3D
var _water_mat: StandardMaterial3D
var _far: MeshInstance3D
var _far_mat: ShaderMaterial
var _glow_mat: ShaderMaterial
var _detail_mat: Material
var _house_mat: ShaderMaterial       # дома конструктора (центр): стены, рамы, детали
var _house_glass_mat: ShaderMaterial # их стёкла с комнатами
var _hedge_mat: ShaderMaterial       # живые изгороди в центре (карточки листвы)
var _grass_mat: Material             # объёмная трава слоями (city_grass.gdshader)
var _lawn: Array = []                # куски травы: {mesh, c (мировой центр), node (квадрат), k, mi (узел или null), nl}
var _lawn_t := 0.0
@export var grass_layers: int = 14           # слоёв травы вблизи (дальше меньше)
@export var grass_range: float = 32.0        # дальше травинок нет — только фото земли
@export var house_near_range: float = 95.0    # рамы, отливы, двери, решётки
@export var house_mid_range: float = 160.0    # кондиционеры, трубы, перила, антенны
@export var house_lod: float = 220.0          # дальше — дом простой коробкой (качество: низко 150, средне 220, ультра 320)
var tris_detail: int = 0
var _night := 0.0
var _glow_on := false
var _omni: Array[OmniLight3D] = []
var _omni_t := 0.0

func _ready() -> void:
	_target = get_node_or_null(target_path)
	_decal_mat = StandardMaterial3D.new()
	_decal_mat.vertex_color_use_as_albedo = true
	_decal_mat.vertex_color_is_srgb = true
	_decal_mat.albedo_color = Color(0.7, 0.7, 0.7)
	_decal_mat.roughness = 0.92
	_mat = _city_material("res://world/city.gdshader")
	_detail_mat = _city_material("res://world/city_detail.gdshader")
	_grass_mat = _city_material("res://world/city_grass.gdshader")
	if _grass_mat is ShaderMaterial:
		(_grass_mat as ShaderMaterial).set_shader_parameter("far_end", grass_range)
		var tf := CityTufts.new()
		tf.name = "Tufts"
		tf.streamer = self
		add_child(tf)
	_house_materials()
	_water_mat = StandardMaterial3D.new()
	_water_mat.albedo_color = ChunkBuilder.WATER_COLOR
	_water_mat.roughness = 0.12
	_water_mat.metallic = 0.1
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float night = 0.0;
void fragment() {
	ALBEDO = COLOR.rgb * night;
}
"""
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = sh
	for _i in real_lights:
		var o := OmniLight3D.new()
		o.omni_range = 22.0
		o.omni_attenuation = 1.3
		o.shadow_enabled = false
		o.light_color = Color(1.0, 0.78, 0.50)
		o.visible = false
		add_child(o)
		_omni.append(o)
	if CityData.ok and build_far:
		_build_far_async()

## Материал города с текстурами. Если листов текстур нет — прежний простой материал по цвету вершин.
func _city_material(shader_path: String) -> Material:
	var alb: TextureLayered = load("res://textures/city/city_alb.webp") if ResourceLoader.exists("res://textures/city/city_alb.webp") else null
	var nrm: TextureLayered = load("res://textures/city/city_nrm.webp") if ResourceLoader.exists("res://textures/city/city_nrm.webp") else null
	var orm: TextureLayered = load("res://textures/city/city_orm.webp") if ResourceLoader.exists("res://textures/city/city_orm.webp") else null
	if alb == null or nrm == null or orm == null:
		push_warning("Нет текстур города (textures/city): рисую цветом")
		var m := _decal_mat.duplicate() as StandardMaterial3D
		if shader_path.ends_with("detail.gdshader"):
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m
	var sm := ShaderMaterial.new()
	sm.shader = load(shader_path)
	sm.set_shader_parameter("alb_arr", alb)
	sm.set_shader_parameter("nrm_arr", nrm)
	sm.set_shader_parameter("orm_arr", orm)
	var sc := PackedVector2Array()
	var lu := PackedFloat32Array()
	sc.resize(56)
	lu.resize(56)
	for i in 56:
		sc[i] = CityTex.SCALES[i] if i < CityTex.SCALES.size() else Vector2.ONE
		var m2: Color = CityTex.MEANS[i] if i < CityTex.MEANS.size() else Color(0.3, 0.3, 0.3)
		lu[i] = (m2.r + m2.g + m2.b) / 3.0
	sm.set_shader_parameter("scales", sc)
	sm.set_shader_parameter("lums", lu)
	# панели домов: у каждой панели свой тон и свой кусок картинки (стыки — в швах панелей)
	var cv := PackedFloat32Array()
	cv.resize(56)
	for i in [CityTex.B05, CityTex.B06]:
		cv[i] = 2.0
	sm.set_shader_parameter("cellvar", cv)
	return sm

## Материалы домов конструктора: атласы сканов (A — стены 2K, B — кровля и металл 1K), комнаты, вывески.
func _house_materials() -> void:
	var need := ["res://textures/houses/house_A_alb.jpg", "res://textures/houses/house_B_alb.jpg", "res://textures/houses/rooms_atlas.jpg", "res://textures/houses/signs_atlas.png"]
	for pth: String in need:
		if not ResourceLoader.exists(pth):
			push_warning("Нет текстур домов (textures/houses): " + pth)
	_house_mat = ShaderMaterial.new()
	_house_mat.shader = load("res://world/houses/house_shell.gdshader")
	for set_: String in ["A", "B"]:
		for ch: String in ["alb", "nrm", "arm"]:
			var pth := "res://textures/houses/house_%s_%s.jpg" % [set_, ch]
			if ResourceLoader.exists(pth):
				_house_mat.set_shader_parameter("tex_%s_%s" % [set_.to_lower(), ch], load(pth))
	if ResourceLoader.exists("res://textures/houses/signs_atlas.png"):
		_house_mat.set_shader_parameter("signs", load("res://textures/houses/signs_atlas.png"))
	# тонируемые слои (house_textures.json → tint): A — панель, штукатурки, плитка; B — профлист, рольставни, металл
	_house_mat.set_shader_parameter("tint_mask_a", (1 << 4) | (1 << 5) | (1 << 6) | (1 << 8) | (1 << 9))
	_house_mat.set_shader_parameter("tint_mask_b", (1 << 3) | (1 << 5) | (1 << 7))
	_hedge_mat = ShaderMaterial.new()
	_hedge_mat.shader = load("res://world/trees/tree_leaves.gdshader")
	if ResourceLoader.exists("res://textures/trees/linden_clusters.png"):
		_hedge_mat.set_shader_parameter("atlas", load("res://textures/trees/linden_clusters.png"))
	_hedge_mat.set_shader_parameter("tint", Vector3(0.62, 0.78, 0.50))
	_hedge_mat.set_shader_parameter("ao_floor", 0.35)
	_house_glass_mat = ShaderMaterial.new()
	_house_glass_mat.shader = load("res://world/houses/house_glass.gdshader")
	if ResourceLoader.exists("res://textures/houses/rooms_atlas.jpg"):
		_house_glass_mat.set_shader_parameter("rooms", load("res://textures/houses/rooms_atlas.jpg"))

func focus() -> Vector3:
	return _target.global_position if _target else Vector3.ZERO

func _process(_delta: float) -> void:
	if not CityData.ok:
		return
	var pos := focus()
	var c := CityData.chunk_of(pos)
	if c != _last_c:
		_last_c = c
		_replan(c)
	_start_tasks()
	_apply_done()
	_update_collision(pos)
	_update_lights(pos, _delta)
	_update_lawn(_delta)
	if _far_mat:
		_far_mat.set_shader_parameter("cam_pos", pos)
		_far_mat.set_shader_parameter("near_r", maxf(0.0, view_radius - 420.0) if is_ready else 0.0)
	if not is_ready and loaded.has(c) and loaded[c].body != null:
		is_ready = true
		initial_ready.emit()

func _replan(c: Vector2i) -> void:
	var r := int(ceil(view_radius / CityData.CHUNK))
	var want: Array[Vector2i] = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if Vector2(dx, dz).length() * CityData.CHUNK > view_radius:
				continue
			var k := Vector2i(c.x + dx, c.y + dz)
			if CityData.chunk_valid(k) and not loaded.has(k) and not pending.has(k):
				want.append(k)
	want.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	queue = want
	# выгрузка дальних
	var limit := view_radius + CityData.CHUNK * 1.5
	for k: Vector2i in loaded.keys():
		if Vector2(k - c).length() * CityData.CHUNK > limit:
			var e: Dictionary = loaded[k]
			tris_total -= e.tris
			tris_detail -= int(e.get("tris_detail", 0))
			e.node.queue_free()
			loaded.erase(k)
			_lawn = _lawn.filter(func(le: Dictionary) -> bool: return le.k != k)

func _start_tasks() -> void:
	while pending.size() < max_tasks and not queue.is_empty():
		var k: Vector2i = queue.pop_front()
		if loaded.has(k) or pending.has(k):
			continue
		pending[k] = true
		var near := Vector2(k - _last_c).length() * CityData.CHUNK <= collision_radius + CityData.CHUNK
		_task_ids.append(WorkerThreadPool.add_task(_task.bind(k, near)))

func _task(k: Vector2i, with_shape: bool) -> void:
	var res := ChunkBuilder.build(k, with_shape)
	_mutex.lock()
	_done.append([k, res])
	_mutex.unlock()

func _shape_task(k: Vector2i, mesh: ArrayMesh, cfaces: PackedVector3Array) -> void:
	var shape := ChunkBuilder.make_shape(mesh, cfaces)
	_mutex.lock()
	_done.append([k, {"shape_only": shape}])
	_mutex.unlock()

func _apply_done() -> void:
	for _i in apply_per_frame:
		_mutex.lock()
		var item: Variant = _done.pop_front() if not _done.is_empty() else null
		_mutex.unlock()
		if item == null:
			return
		var k: Vector2i = item[0]
		var res: Dictionary = item[1]
		if res.has("shape_only"):
			if loaded.has(k):
				loaded[k].pending_shape = false
				_attach_body(k, res.shape_only)
			continue
		pending.erase(k)
		var node := Node3D.new()
		node.name = "c_%d_%d" % [k.x, k.y]
		node.position = CityData.chunk_origin(k)
		var mi := MeshInstance3D.new()
		mi.mesh = res.mesh
		mi.material_override = _mat
		node.add_child(mi)
		if res.water != null:
			var w := MeshInstance3D.new()
			w.mesh = res.water
			w.material_override = _water_mat
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(w)
		if res.get("decals") != null:
			var dm := MeshInstance3D.new()
			dm.mesh = res.decals
			dm.material_override = _decal_mat
			dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dm.visibility_range_end = decal_range
			node.add_child(dm)
		if res.get("detail") != null:
			var em := MeshInstance3D.new()
			em.mesh = res.detail
			em.material_override = _detail_mat
			em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			em.visibility_range_end = detail_range
			node.add_child(em)
		var lamps := PackedVector3Array()
		if res.get("glow") != null:
			var gm := MeshInstance3D.new()
			gm.mesh = res.glow
			gm.material_override = _glow_mat
			gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gm.visibility_range_end = glow_range
			gm.visible = _glow_on
			gm.add_to_group("city_glow")
			node.add_child(gm)
			lamps = res.lamps
		if res.has("rtrees"):
			RealTrees.attach(node, res.rtrees)
		if res.has("lawn") and _grass_mat is ShaderMaterial:
			# сетки травы лежат в памяти; узлы со слоями создаются только у кусков рядом с героем (_update_lawn)
			for lt: Array in res.lawn:
				var c2: Vector2 = lt[0]
				_lawn.append({"mesh": lt[1], "c": Vector3(node.position.x + c2.x, 0.0, node.position.z + c2.y),
					"node": node, "k": k, "mi": null, "nl": 0})
		_attach_houses(node, res)
		add_child(node)
		loaded[k] = {"node": node, "mesh": res.mesh, "body": null, "pending_shape": false, "tris": res.tris, "lamps": lamps, "cfaces": res.get("cfaces", PackedVector3Array()), "tris_detail": int(res.get("tris_detail", 0))}
		tris_total += res.tris
		tris_detail += int(res.get("tris_detail", 0))
		if res.has("shape"):
			_attach_body(k, res.shape)

## Дома конструктора кусками по 64 м, у каждого куска ступени по расстоянию:
## ближе house_lod — дом конструктора (оболочка с тенью, стёкла с комнатами; рамы и мелочь — ближе house_near_range,
## кондиционеры, трубы, перила — ближе house_mid_range); дальше house_lod — простая коробка с картинкой окон.
## Ступени меняются с запасом 20 м (без мигания на границе). Живые изгороди — до 300 м.
func _attach_houses(node: Node3D, res: Dictionary) -> void:
	for cell: Dictionary in res.get("house_cells", []):
		var parts := [["house_shell", _house_mat, 0.0, house_lod, true, "house_lod_detail"],
			["house_glass", _house_glass_mat, 0.0, house_lod, false, "house_lod_detail"],
			["house_near", _house_mat, 0.0, house_near_range, false, ""],
			["house_mid", _house_mat, 0.0, minf(house_mid_range, house_lod), false, "house_lod_mid"],
			["house_box", _mat, house_lod, 0.0, true, "house_lod_box"]]
		for p: Array in parts:
			var m: ArrayMesh = cell.get(p[0])
			if m == null:
				continue
			var mi := MeshInstance3D.new()
			mi.name = p[0]
			mi.mesh = m
			mi.material_override = p[1]
			if float(p[2]) > 0.0:
				mi.visibility_range_begin = float(p[2])
				mi.visibility_range_begin_margin = 20.0
			if float(p[3]) > 0.0:
				mi.visibility_range_end = float(p[3])
				mi.visibility_range_end_margin = 20.0 if p[0] != "house_near" else 8.0
			# растворение (FADE_SELF) с нашими шейдерами прячет стены совсем — ступени меняются без него, с запасом 20 м
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if not bool(p[4]):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if String(p[5]) != "":
				mi.add_to_group(String(p[5]))
			node.add_child(mi)
	var hm: ArrayMesh = res.get("hedge")
	if hm != null:
		var hi := MeshInstance3D.new()
		hi.name = "hedge"
		hi.mesh = hm
		hi.material_override = _hedge_mat
		hi.visibility_range_end = 300.0
		hi.visibility_range_end_margin = 20.0
		hi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		hi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(hi)

## Трава слоями: у ближних кусков все слои, дальше меньше (та же высота, реже слои), за grass_range — узла нет.
## Доля высоты слоя — в INSTANCE_CUSTOM.r каждого экземпляра MultiMesh.
func _update_lawn(delta: float) -> void:
	_lawn_t -= delta
	if _lawn_t > 0.0:
		return
	_lawn_t = 0.2
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam else focus()
	var half := ChunkBuilder.LAWN_TILE * CityData.CELL * 0.5
	for e: Dictionary in _lawn:
		var c: Vector3 = e.c
		var dx := maxf(absf(cp.x - c.x) - half, 0.0)
		var dz := maxf(absf(cp.z - c.z) - half, 0.0)
		var d := sqrt(dx * dx + dz * dz)
		var nl := 0
		if d < grass_range:
			nl = grass_layers if d < 8.0 else (maxi(4, grass_layers * 2 / 3) if d < 16.0 else (maxi(3, grass_layers / 3) if d < 24.0 else 3))
		if nl == int(e.nl):
			continue
		e.nl = nl
		var mi: MultiMeshInstance3D = null
		if is_instance_valid(e.mi):
			mi = e.mi as MultiMeshInstance3D
		if nl == 0:
			if mi:
				mi.queue_free()
			e.mi = null
			continue
		if mi == null:
			if not is_instance_valid(e.node):
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = e.mesh
			mi = MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = _grass_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 0.3
			(e.node as Node3D).add_child(mi)
			e.mi = mi
		var m := mi.multimesh
		m.instance_count = nl
		for li in nl:
			m.set_instance_transform(li, Transform3D.IDENTITY)
			m.set_instance_custom_data(li, Color(float(li + 1) / float(nl), 0.0, 0.0, 0.0))

## Дальность подробных домов поменялась (качество F5/F6/F7) — перенастроить уже стоящие куски.
func _apply_house_lod() -> void:
	for mi: Node in get_tree().get_nodes_in_group("house_lod_detail"):
		(mi as GeometryInstance3D).visibility_range_end = house_lod
	for mi: Node in get_tree().get_nodes_in_group("house_lod_mid"):
		(mi as GeometryInstance3D).visibility_range_end = minf(house_mid_range, house_lod)
	for mi: Node in get_tree().get_nodes_in_group("house_lod_box"):
		(mi as GeometryInstance3D).visibility_range_begin = house_lod

func _attach_body(k: Vector2i, shape: Shape3D) -> void:
	var e: Dictionary = loaded[k]
	if e.body != null:
		return
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	e.node.add_child(body)
	e.body = body

func _update_collision(pos: Vector3) -> void:
	var c := _last_c
	var r := int(ceil(collision_radius / CityData.CHUNK)) + 1
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not loaded.has(k):
				continue
			var e: Dictionary = loaded[k]
			var center := CityData.chunk_origin(k) + Vector3(128, 0, 128)
			var d := Vector2(center.x - pos.x, center.z - pos.z).length()
			if d <= collision_radius and e.body == null and not e.pending_shape:
				e.pending_shape = true
				_task_ids.append(WorkerThreadPool.add_task(_shape_task.bind(k, e.mesh, e.cfaces)))
			elif d > collision_radius + CityData.CHUNK * 2.0 and e.body != null:
				e.body.queue_free()
				e.body = null

# ---------- дальняя земля: весь город одним грубым листом ----------
func _build_far_async() -> void:
	_task_ids.append(WorkerThreadPool.add_task(_far_task))

func _far_task() -> void:
	var D := CityData
	var step := 8
	var w := (D.grid_w - 1) / step + 1
	var hh := (D.grid_h - 1) / step + 1
	var vv := PackedVector3Array(); vv.resize(w * hh)
	var nn := PackedVector3Array(); nn.resize(w * hh)
	var cc := PackedColorArray(); cc.resize(w * hh)
	var ii := PackedInt32Array(); ii.resize((w - 1) * (hh - 1) * 6)
	for j in hh:
		for i in w:
			var gi := i * step
			var gj := j * step
			var cov := D.cover_at_cell(gi, gj)
			var y := D.h(gi, gj)
			var color := ChunkBuilder.COVER_COLORS[mini(cov, ChunkBuilder.COVER_COLORS.size() - 1)]
			if cov == 3:
				y += 1.5
				color = ChunkBuilder.WATER_COLOR
			var p := j * w + i
			vv[p] = Vector3(D.x0 + gi * D.CELL, y, D.z0 + gj * D.CELL)
			var dx := D.h(gi + step, gj) - D.h(gi - step, gj)
			var dz := D.h(gi, gj + step) - D.h(gi, gj - step)
			nn[p] = Vector3(-dx, 2.0 * D.CELL * step, -dz).normalized()
			cc[p] = color
	var q := 0
	for j in hh - 1:
		for i in w - 1:
			var a := j * w + i
			ii[q] = a; ii[q + 1] = a + 1; ii[q + 2] = a + w
			ii[q + 3] = a + 1; ii[q + 4] = a + w + 1; ii[q + 5] = a + w
			q += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vv
	arrays[Mesh.ARRAY_NORMAL] = nn
	arrays[Mesh.ARRAY_COLOR] = cc
	arrays[Mesh.ARRAY_INDEX] = ii
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_attach_far.call_deferred(mesh)

func _attach_far(mesh: ArrayMesh) -> void:
	_far_mat = ShaderMaterial.new()
	_far_mat.shader = load("res://world/far_terrain.gdshader")
	_far = MeshInstance3D.new()
	_far.mesh = mesh
	_far.material_override = _far_mat
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_far.extra_cull_margin = 100000.0
	add_child(_far)

func set_quality(radius: float) -> void:
	view_radius = radius
	_last_c = Vector2i(-9999, -9999)

func _exit_tree() -> void:
	for id in _task_ids:
		WorkerThreadPool.wait_for_task_completion(id)

## Ночной свет: огни и пятна на земле по всему городу, настоящие источники — только у ближайших фонарей.
func _update_lights(pos: Vector3, delta: float) -> void:
	var dn := get_node_or_null("../DayNight")
	_night = dn.night_amount() if dn and dn.has_method("night_amount") else 0.0
	_glow_mat.set_shader_parameter("night", _night)
	if _house_glass_mat:
		_house_glass_mat.set_shader_parameter("night", _night)
		_house_mat.set_shader_parameter("night", _night)
	var on := _night > 0.02
	if on != _glow_on:
		_glow_on = on
		get_tree().call_group("city_glow", "set_visible", on)
	_omni_t -= delta
	if _omni_t > 0.0:
		for o in _omni:
			o.light_energy = 4.5 * _night
		return
	_omni_t = 0.3
	var found: Array = []
	if on:
		var cam := get_viewport().get_camera_3d()
		var cp := cam.global_position if cam else pos
		var c := CityData.chunk_of(cp)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var e: Variant = loaded.get(c + Vector2i(dx, dz))
				if e == null:
					continue
				var org: Vector3 = e.node.position
				for lp: Vector3 in e.lamps:
					var w := org + lp
					var d := w.distance_squared_to(cp)
					if d < 110.0 * 110.0:
						found.append([d, w])
		for lp: Vector3 in PilotBuildings.lamp_points:      # фонари площадей пилота (свои модели)
			var d2 := lp.distance_squared_to(cp)
			if d2 < 110.0 * 110.0:
				found.append([d2, lp])
		found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _omni.size():
		var o := _omni[i]
		if i < found.size():
			o.global_position = found[i][1] - Vector3(0.0, 0.25, 0.0)
			o.light_energy = 4.5 * _night
			o.visible = true
		else:
			o.visible = false
