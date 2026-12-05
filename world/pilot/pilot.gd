class_name PilotBuildings
extends Node3D
## Пилот центра: здания высокого уровня, собранные в Blender по фото (tools/pilot, 03_source_assets/blender/pilot).
## Модель стоит вместо коробки из данных города (Landmarks.REPLACED), площадка под ней выровнена
## при сборке города (tools/city_fix.json → flatten). Материалы — свои шейдеры (pilot_facade / glass / flag),
## у каменной оболочки — запечённая в Blender тень и грязь (цвет вершин).

const TEX := "res://textures/pilot/"

## Здания пилота. origin — угол главного фасада (мир x, z), u — направление фасада.
const BUILDINGS := [
	{
		"name": "oblrada",
		"scene": "res://world/pilot/oblrada.glb",
		"origin": Vector2(705.5, -1121.6),
		"u": Vector2(0.7563498, 0.6541674),
		"ground_at": Vector2(742.7, -1088.1),     # у портала: по нему ставим высоту
	},
]

## Материалы по именам из Blender. tex — плитка из textures/pilot, остальное — параметры шейдера.
const MATS := {
	"stone": {"tex": "stone", "color": Color(0.84, 0.79, 0.68), "recolor": 1.0, "tex_meters": 1.6, "block": Vector2(1.2, 0.55), "joint_w": 0.010, "block_var": 0.07},
	"stone_rust": {"tex": "stone", "color": Color(0.82, 0.77, 0.67), "recolor": 1.0, "tex_meters": 1.6, "block": Vector2(1.5, 0.62), "joint_w": 0.034, "block_var": 0.07, "normal_strength": 1.2, "dirt_ao": 0.35, "dirt_ground": 0.3},
	"stone_trim": {"tex": "stone", "color": Color(0.82, 0.78, 0.69), "recolor": 1.0, "tex_meters": 1.4, "dirt_streaks": 0.22},
	"granite": {"tex": "granite", "color": Color(0.40, 0.40, 0.41), "recolor": 1.0, "tex_meters": 1.1, "block": Vector2(1.0, 0.5), "joint_w": 0.004, "block_var": 0.05, "roughness": 0.55, "rough_tex": 0.4, "dirt_ground": 0.25},
	"plaster_court": {"tex": "stucco", "color": Color(0.80, 0.71, 0.52), "recolor": 1.0, "tex_meters": 2.5},
	"plaster_white": {"tex": "plaster", "color": Color(0.88, 0.87, 0.84), "recolor": 1.0, "tex_meters": 3.0},
	"roof_metal": {"tex": "roof", "color": Color(0.46, 0.47, 0.46), "recolor": 1.0, "tex_meters": 2.5, "metallic": 0.35, "roughness": 0.6, "rough_tex": 0.5, "dirt_streaks": 0.0, "dirt_ground": 0.0},
	"brick": {"tex": "brick", "tex_meters": 1.2},
	"court_ground": {"tex": "asphalt", "color": Color(0.36, 0.36, 0.35), "recolor": 1.0, "tex_meters": 3.0, "dirt_streaks": 0.0, "dirt_ground": 0.0},
	"door_wood": {"tex": "wood", "color": Color(0.36, 0.22, 0.12), "recolor": 1.0, "tex_meters": 1.0, "roughness": 0.5, "rough_tex": 0.4, "dirt_ao": 0.2},
	"pvc": {"color": Color(0.87, 0.87, 0.85), "roughness": 0.42, "dirt_streaks": 0.12, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"wood_frame": {"color": Color(0.31, 0.20, 0.12), "roughness": 0.62, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"metal_sill": {"color": Color(0.62, 0.63, 0.62), "roughness": 0.45, "metallic": 0.55, "dirt_streaks": 0.25, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"metal_dark": {"color": Color(0.07, 0.07, 0.07), "roughness": 0.55, "metallic": 0.4, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"ac": {"color": Color(0.84, 0.84, 0.82), "roughness": 0.5, "dirt_streaks": 0.45, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"ac_fan": {"color": Color(0.10, 0.10, 0.10), "roughness": 0.7, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"interior": {"tex": "interior_atlas.png", "tex_meters": 1.0, "flip_v": 0.0, "roughness": 1.0, "rough_tex": 0.0, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0, "normal_strength": 0.0},
	"interior_wall": {"color": Color(0.55, 0.53, 0.49), "roughness": 1.0, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"clock_face": {"tex": "clock.png", "tex_meters": 1.0, "flip_v": 0.0, "roughness": 0.35, "rough_tex": 0.0, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0, "normal_strength": 0.0},
}

## Контуры зданий пилота (мир x, z) — коробки и куски из данных города внутри них не строятся.
const FOOTPRINTS := [
	[Vector2(705.5, -1121.6), Vector2(712.4, -1115.6), Vector2(717.5, -1111.2), Vector2(718.4, -1112.1), Vector2(744.0, -1089.9), Vector2(769.6, -1067.8), Vector2(768.8, -1066.8), Vector2(781.0, -1056.3), Vector2(814.7, -1095.0), Vector2(802.7, -1105.4), Vector2(801.4, -1103.8), Vector2(795.5, -1108.7), Vector2(794.0, -1110.0), Vector2(791.0, -1112.7), Vector2(792.6, -1114.5), Vector2(794.2, -1116.3), Vector2(794.4, -1116.6), Vector2(789.5, -1120.8), Vector2(790.2, -1121.4), Vector2(792.4, -1124.7), Vector2(793.5, -1128.6), Vector2(793.5, -1132.6), Vector2(793.1, -1133.9), Vector2(792.4, -1136.4), Vector2(790.2, -1139.8), Vector2(787.1, -1142.4), Vector2(783.5, -1144.1), Vector2(780.3, -1144.5), Vector2(779.5, -1144.7), Vector2(775.5, -1144.1), Vector2(771.9, -1142.4), Vector2(768.8, -1139.8), Vector2(768.3, -1139.1), Vector2(767.2, -1140.1), Vector2(763.2, -1143.5), Vector2(759.9, -1139.5), Vector2(757.6, -1141.5), Vector2(755.3, -1143.6), Vector2(750.0, -1148.1), Vector2(751.4, -1149.8), Vector2(739.2, -1160.4)],
]
const FOOT_RECTS := [Rect2(704.5, -1161.4, 111.2, 106.1)]

## Вызывается из потоков сборки квадратов: только чтение констант.
static func covers(x: float, z: float) -> bool:
	for k in FOOTPRINTS.size():
		if (FOOT_RECTS[k] as Rect2).has_point(Vector2(x, z)):
			if Geometry2D.is_point_in_polygon(Vector2(x, z), PackedVector2Array(FOOTPRINTS[k])):
				return true
	return false

var _facade := preload("res://world/pilot/pilot_facade.gdshader")
var _glass := preload("res://world/pilot/pilot_glass.gdshader")
var _flag := preload("res://world/pilot/pilot_flag.gdshader")
var _lum := {}
var _tex_cache := {}

func _ready() -> void:
	if not CityData.ok:
		return
	if FileAccess.file_exists(TEX + "lum.json"):
		_lum = JSON.parse_string(FileAccess.get_file_as_string(TEX + "lum.json"))
	for b: Dictionary in BUILDINGS:
		_place(b)

func _tex(name_: String) -> Texture2D:
	if not _tex_cache.has(name_):
		var p := TEX + name_
		_tex_cache[name_] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[name_]

func _material(mname: String, with_ao: bool, ao_tex: Texture2D, base_y: float) -> Material:
	if mname == "glass":
		var g := ShaderMaterial.new(); g.shader = _glass; return g
	if mname == "flag":
		var f := ShaderMaterial.new(); f.shader = _flag; return f
	var d: Dictionary = MATS.get(mname, {"color": Color(0.7, 0.7, 0.7)})
	var m := ShaderMaterial.new()
	m.shader = _facade
	var tex_name: String = d.get("tex", "")
	if tex_name != "":
		if tex_name.ends_with(".png"):
			m.set_shader_parameter("alb_tex", _tex(tex_name))
			m.set_shader_parameter("use_tex", true)
			m.set_shader_parameter("rough_tex", 0.0)
		else:
			m.set_shader_parameter("alb_tex", _tex(tex_name + "_alb.jpg"))
			m.set_shader_parameter("nrm_tex", _tex(tex_name + "_nrm.png"))
			m.set_shader_parameter("orm_tex", _tex(tex_name + "_orm.png"))
			m.set_shader_parameter("use_tex", true)
			m.set_shader_parameter("lum_avg", float(_lum.get(tex_name, 0.5)))
	else:
		m.set_shader_parameter("use_tex", false)
	for k: String in d:
		if k == "tex":
			continue
		var v: Variant = d[k]
		if v is Color:
			v = Vector3(v.r, v.g, v.b)
		m.set_shader_parameter(k, v)
	m.set_shader_parameter("use_vcol", with_ao)      # у каменной оболочки тень и грязь — в цвете вершин
	m.set_shader_parameter("base_y", base_y)
	return m

func _place(b: Dictionary) -> void:
	if not ResourceLoader.exists(b["scene"]):
		push_warning("Пилот: нет модели " + str(b["scene"]))
		return
	var scn: PackedScene = load(b["scene"])
	var inst := scn.instantiate() as Node3D
	var o: Vector2 = b["origin"]
	var u: Vector2 = (b["u"] as Vector2).normalized()
	var n := Vector2(-u.y, u.x)          # наружу от главного фасада
	var g: Vector2 = b["ground_at"]
	var y := CityData.height_at(g.x, g.y)
	var basis := Basis(Vector3(u.x, 0.0, u.y), Vector3.UP, Vector3(n.x, 0.0, n.y))
	inst.transform = Transform3D(basis, Vector3(o.x, y, o.y))
	inst.name = str(b["name"])
	add_child(inst)
	var ao_tex: Texture2D = null
	var cache := {}
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var is_shell := String(mi.name).begins_with("oblrada_shell") or String(mi.mesh.resource_name).begins_with("oblrada_shell")
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var mname := src.resource_name if src else ""
			var key := mname + ("#ao" if is_shell else "")
			if not cache.has(key):
				cache[key] = _material(mname, is_shell, ao_tex, y)
			mi.set_surface_override_material(s, cache[key])
		if is_shell:
			# столкновения по каменной оболочке (окна, колонны, ступени — как есть)
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_trimesh_shape()
			body.add_child(cs)
			mi.add_child(body)
