class_name RealTrees
extends RefCounted
## Настоящие деревья вместо «многогранников» в центре: взрослые липы и каштаны из tools/trees/tree_build.py
## (ветки трубками + карточки-грозди листвы, ~10 тыс. треугольников, дальний вариант ~5 тыс.).
## Квадраты города (ChunkBuilder._tree, в потоках) внутри круга REGION не строят свою простую крону, а отдают
## список деревьев; здесь (в главном потоке) они ставятся пачками MultiMesh по клеткам 48 м — так ближние
## клетки показывают полный вариант, дальние — облегчённый. Ствол для столкновений — невидимая стенка в квадрате.
## Породы: каштан (3) → каштан; липа/клён/акация и «не знаю» (0, 7) → липа. Тополь, сосна, берёза, ель,
## плодовые пока остаются простыми (следующий шаг).

const CENTER := Vector2(752.0, -1095.0)     # Соборна площа
const RADIUS := 430.0
const TILE := 48.0
const LOD_NEAR := 45.0       # ближе — полный вариант (~10 тыс. треуг.)
const LOD_MID := 140.0       # до сюда — облегчённый (~3 тыс.), дальше — дальний (~0,7 тыс.)
const LOD_FAR := 900.0
const KINDS := ["linden_mature", "chestnut_mature", "poplar_mature", "birch_mature", "pine_mature", "spruce_mature", "thuja_mature", "fruit_mature"]
## листва и кора по породе: оттенок карточек, файл коры, оттенок коры
const LEAF_TINT := {"linden": Vector3(0.86, 0.94, 0.70), "chestnut": Vector3(0.84, 0.92, 0.72), "poplar": Vector3(0.74, 0.86, 0.66),
	"birch": Vector3(0.90, 0.98, 0.76), "pine": Vector3(0.80, 0.88, 0.76), "spruce": Vector3(0.50, 0.62, 0.52),
	"thuja": Vector3(0.80, 0.88, 0.70), "fruit": Vector3(0.88, 0.94, 0.78)}
const BARK := {"birch": "res://textures/trees/bark_birch_%s", "pine": "res://textures/trees/bark_pine_%s",
	"spruce": "res://textures/trees/bark_pine_%s", "thuja": "res://textures/trees/bark_pine_%s"}
const BARK_TINT := {"linden": Vector3(0.78, 0.70, 0.62), "chestnut": Vector3(0.62, 0.58, 0.54), "poplar": Vector3(0.70, 0.68, 0.64),
	"birch": Vector3(0.96, 0.96, 0.94), "pine": Vector3(0.95, 0.88, 0.82), "spruce": Vector3(0.60, 0.55, 0.52),
	"thuja": Vector3(0.74, 0.60, 0.52), "fruit": Vector3(0.62, 0.56, 0.50)}
const VARIANTS := 3

static var _meshes := {}      # "linden_mature_1" -> {"bark": Mesh, "leaf": Mesh, "bark_lod1": Mesh, "leaf_lod1": Mesh, "h": float}
static var _mats := {}

## Вызывается из потоков сборки квадратов: только арифметика.
static func in_region(x: float, z: float) -> bool:
	return Vector2(x, z).distance_to(CENTER) < RADIUS

## Порода дерева города → вид настоящего дерева (-1 — оставить простое). hgt — высота по карте крон, м.
## 10.12: теперь все породы настоящие — берёза, сосна, ель (ниже 7,5 м — туя), плодовые.
static func kind_for(species: int, hgt: float = 10.0) -> int:
	match species:
		3: return 1
		1: return 2          # пирамидальный тополь
		4: return 3          # берёза
		2: return 4          # сосна
		6: return 5 if hgt >= 7.5 else 6   # ель / туя
		5: return 7          # плодовые
	return 0

static func _load() -> void:
	if not _meshes.is_empty():
		return
	for kind: String in KINDS:
		for v in VARIANTS:
			var key := "%s_%d" % [kind, v + 1]
			var p := "res://world/trees/%s.glb" % key
			if not ResourceLoader.exists(p):
				continue
			var root := (load(p) as PackedScene).instantiate()
			var e := {}
			for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				var nm := String(mi.name)
				for part in ["bark_lod2", "leaf_lod2", "bark_lod1", "leaf_lod1", "bark", "leaf"]:
					if nm.ends_with(part) and not e.has(part):
						e[part] = mi.mesh
						break
			root.free()
			if e.has("bark"):
				e["h"] = (e["bark"] as Mesh).get_aabb().end.y
			_meshes[key] = e
	var tex := func(n: String) -> Texture2D: return load(n) if ResourceLoader.exists(n) else null
	for kind: String in KINDS:
		var leaf := ShaderMaterial.new()
		leaf.shader = load("res://world/trees/tree_leaves.gdshader")
		var short := kind.split("_")[0]
		var atl := "linden" if short == "poplar" else short       # у тополя пока гроздья липы (издали не отличить), темнее и холоднее
		leaf.set_shader_parameter("atlas", tex.call("res://textures/trees/%s_clusters.png" % atl))
		leaf.set_shader_parameter("tint", LEAF_TINT.get(short, Vector3(0.84, 0.92, 0.72)))
		leaf.set_shader_parameter("ao_floor", 0.22)
		var bark := ShaderMaterial.new()
		bark.shader = load("res://world/trees/tree_bark.gdshader")
		var bk: String = BARK.get(short, "res://textures/pilot/bark_linden_%s")
		bark.set_shader_parameter("bark_alb", tex.call(bk % "alb.jpg"))
		bark.set_shader_parameter("bark_nrm", tex.call(bk % "nrm.png"))
		bark.set_shader_parameter("tint", BARK_TINT.get(short, Vector3(0.70, 0.68, 0.64)))
		_mats[kind] = {"leaf": leaf, "bark": bark}

## list: [[местная позиция Vector3, вид 0/1, высота м, поворот рад], ...] — от ChunkBuilder.
## 10.12: вблизи (полный вариант) — три облика каждой породы; облегчённый и дальний — один облик породы на клетку
## (издали разницы не видно), так пачек MultiMesh втрое меньше — меньше вызовов отрисовки для слабой видеокарты.
static func attach(node: Node3D, list: Array) -> void:
	_load()
	if _meshes.is_empty():
		return
	var near_g := {}       # "липа_2|клетка" -> [ключ сетки, [деревья]]
	var far_g := {}        # "липа|клетка" -> [ключ сетки (облик 1), [деревья]]
	for t: Array in list:
		var p: Vector3 = t[0]
		var kind := int(t[1])
		var var_ := int(absf(p.x * 7.3 + p.z * 3.1)) % VARIANTS
		var key := "%s_%d" % [KINDS[kind], var_ + 1]
		if not _meshes.has(key):
			continue
		var tile := "%d_%d" % [int(floor(p.x / TILE)), int(floor(p.z / TILE))]
		var gs := key + "|" + tile
		if not near_g.has(gs):
			near_g[gs] = [key, []]
		near_g[gs][1].append(t)
		var key1 := "%s_1" % KINDS[kind]
		var fk := key1 if _meshes.has(key1) else key
		var fs := fk + "|" + tile
		if not far_g.has(fs):
			far_g[fs] = [fk, []]
		far_g[fs][1].append(t)
	for pass_ in 2:
		var groups: Dictionary = near_g if pass_ == 0 else far_g
		var parts: Array = ["bark", "leaf"] if pass_ == 0 else ["bark_lod1", "leaf_lod1", "bark_lod2", "leaf_lod2"]
		for gs: String in groups:
			var key: String = groups[gs][0]
			var e: Dictionary = _meshes[key]
			var kind := key.substr(0, key.length() - 2)
			var trs: Array[Transform3D] = []
			for t: Array in groups[gs][1]:
				var sc := clampf(float(t[2]) / maxf(1.0, float(e["h"])), 0.55, 1.35)
				trs.append(Transform3D(Basis(Vector3.UP, float(t[3])).scaled(Vector3(sc, sc, sc)), (t[0] as Vector3) - Vector3(0, 0.05, 0)))
			for part: String in parts:
				if not e.has(part):
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = e[part]
				mm.instance_count = trs.size()
				for i in trs.size():
					mm.set_instance_transform(i, trs[i])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.material_override = _mats[kind]["leaf" if part.begins_with("leaf") else "bark"]
				var lv := 2 if part.ends_with("_lod2") else (1 if part.ends_with("_lod1") else 0)
				var has2 := e.has("leaf_lod2")
				mi.visibility_range_begin = [0.0, LOD_NEAR, LOD_MID][lv]
				mi.visibility_range_end = [LOD_NEAR, LOD_MID if has2 else LOD_FAR, LOD_FAR][lv]
				mi.visibility_range_begin_margin = 0.0 if lv == 0 else 6.0
				mi.visibility_range_end_margin = 6.0 if lv < 2 else 0.0
				if lv == 2:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				node.add_child(mi)
