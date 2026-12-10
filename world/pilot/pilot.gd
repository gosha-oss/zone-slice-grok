class_name PilotBuildings
extends Node3D
## Пилот центра: здания и площади высокого уровня, собранные в Blender по фото (tools/pilot, 03_source_assets/blender/pilot).
## Модель стоит вместо коробки из данных города (covers), площадка под ней выровнена при сборке города
## (tools/city_fix.json → flatten). Внутри площадей (clears) квадраты города не строят свои дорожки,
## газоны, фонари и прочее — всё это есть в модели. Материалы — свои шейдеры (pilot_facade / ground / glass /
## flag / water / ball), у оболочек — запечённая в Blender тень и грязь (цвет вершин).

const TEX := "res://textures/pilot/"

## Здания пилота. origin — угол главного фасада (мир x, z), u — направление фасада.
const BUILDINGS := [
	{
		"name": "oblrada",
		"scene": "res://world/pilot/oblrada.glb",
		"origin": Vector2(705.5, -1121.6),
		"u": Vector2(0.7563498, 0.6541674),
		"ground_at": Vector2(742.7, -1088.1),     # у портала (если высота не задана — берём землю здесь)
		"y": 31.70,                               # высота пола у входа = ровная площадка (city_fix.json, 108.7 м над морем)
		"vcol": ["oblrada_shell"],                # у этих частей тень и грязь в цвете вершин
		"collide": ["oblrada_shell"],
	},
	{
		"name": "sobornaya",                      # Соборна площа перед Обласною радою
		"scene": "res://world/pilot/sobornaya.glb",
		"origin": Vector2(705.5, -1121.6),        # те же оси, что у здания
		"u": Vector2(0.7563498, 0.6541674),
		"ground_at": Vector2(742.7, -1088.1),
		"y": 31.70,                               # та же отметка, что у здания: все уровни площади — от неё
		"vcol": ["sobor_ground", "sobor_props"],
		"collide": ["sobor_props"],                # фонари, скамейки, фонтаны, урны, остановка
		"walk": "res://world/pilot/sobornaya_walk.json",   # земля для ходьбы — сетка высот 0.5 м
	},
]

## Площади пилота: прямоугольник в осях площади (s вдоль фасада, d от него), внутри — только модель.
const AREAS := [
	{"origin": Vector2(705.5, -1121.6), "u": Vector2(0.7563498, 0.6541674), "s0": -12.5, "s1": 113.5, "d0": 0.3, "d1": 74.55},
	# левый бок здания до ул. Байди Вишневецького и полоса за задней стеной слева (всё — в модели площади)
	{"origin": Vector2(705.5, -1121.6), "u": Vector2(0.7563498, 0.6541674), "s0": -12.5, "s1": 0.0, "d0": -55.3, "d1": 0.3},
	{"origin": Vector2(705.5, -1121.6), "u": Vector2(0.7563498, 0.6541674), "s0": 0.0, "s1": 16.0, "d0": -55.3, "d1": -51.3},
	# правый бок здания до ул. Мірошниченка (тротуар у стены, газон откосом, тротуар улицы — в модели площади)
	{"origin": Vector2(705.5, -1121.6), "u": Vector2(0.7563498, 0.6541674), "s0": 99.8, "s1": 113.5, "d0": -55.3, "d1": 0.3},
	# за задней стеной здания до заднего проезда (полоса по высоте проезда — в модели площади)
	{"origin": Vector2(705.5, -1121.6), "u": Vector2(0.7563498, 0.6541674), "s0": 84.0, "s1": 99.8, "d0": -55.3, "d1": -51.3},
]

## Деревья на газонах площади (своя модель молодой липы linden_young.glb, ~6.5 м, как на фото 2015 г.):
## [s, d, высота у земли (от уровня входа), не используется]. Деревья из карты крон внутри площади не строятся.
const TREES := [
	[5.0, 31.0, 0.12, 32], [13.0, 31.0, 0.12, 32], [21.0, 31.0, 0.12, 32], [29.0, 31.0, 0.12, 32], [37.0, 31.0, 0.12, 32],
	[62.0, 31.0, 0.12, 32], [70.0, 31.0, 0.12, 32], [78.0, 31.0, 0.12, 32], [86.0, 31.0, 0.12, 32], [94.0, 31.0, 0.12, 32],
	[8.0, 50.0, -0.25, 32], [16.0, 56.0, -0.33, 32], [84.0, 40.0, -0.08, 32], [91.0, 52.0, -0.22, 32],
	# газоны-откосы справа (у ул. Мірошниченка): перед зданием и сбоку; высота — земля откоса в этой точке
	[106.8, 29.5, 0.64, 32], [107.2, 37.5, 0.47, 32], [106.6, 45.5, 0.08, 32], [107.0, 53.5, -0.07, 32],
	[106.9, -7.0, 1.17, 32], [107.3, -16.0, 1.26, 32], [106.7, -25.0, 1.06, 32], [107.1, -45.5, 1.55, 32],
]
## Фонари площади: [s, d] — свет ночью (шары светятся, ближние дают настоящий источник)
const LAMPS := [[1.9, 25.7], [2.0, 37.6], [2.2, 43.2], [2.0, 60.8], [22.6, 60.8], [22.6, 46.8], [22.6, 33.2], [40.6, 33.0],
	[40.7, 25.6], [59.2, 25.6], [59.4, 32.7], [98.0, 60.4], [77.1, 61.1], [78.1, 57.4], [97.8, 38.2], [97.8, 43.2],
	[77.2, 46.4], [77.2, 32.8], [98.1, 25.7]]
const LAMP_TOP := 4.33     # высота верхнего шара над землёй
static var lamp_points := PackedVector3Array()    # мир, заполняется при установке площади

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
	"door_wood": {"color": Color(0.27, 0.15, 0.08), "roughness": 0.34, "dirt_streaks": 0.0, "dirt_ground": 0.15, "dirt_ao": 0.25},   # дуб под лаком: гладкий, тёмный (филёнки читаются светом, без «досок»)
	"pvc": {"color": Color(0.87, 0.87, 0.85), "roughness": 0.42, "dirt_streaks": 0.12, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"wood_frame": {"color": Color(0.31, 0.20, 0.12), "roughness": 0.62, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"metal_sill": {"color": Color(0.62, 0.63, 0.62), "roughness": 0.45, "metallic": 0.55, "dirt_streaks": 0.25, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"metal_dark": {"color": Color(0.07, 0.07, 0.07), "roughness": 0.55, "metallic": 0.4, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"ac": {"color": Color(0.84, 0.84, 0.82), "roughness": 0.5, "dirt_streaks": 0.45, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"ac_fan": {"color": Color(0.10, 0.10, 0.10), "roughness": 0.7, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"interior": {"tex": "interior_atlas.png", "tex_meters": 1.0, "flip_v": 0.0, "roughness": 1.0, "rough_tex": 0.0, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0, "normal_strength": 0.0},
	"interior_wall": {"color": Color(0.55, 0.53, 0.49), "roughness": 1.0, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0},
	# --- Соборна площа: покрытия (шейдер pilot_ground), a/b — плитки из textures/pilot
	"sq_slab": {"shader": "ground", "pattern": 0, "a": "granite", "b": "granite_red", "tint_a": Color(0.72, 0.72, 0.74), "tint_b": Color(0.88, 0.78, 0.76), "tex_m": 1.1, "unit": Vector2(0.75, 0.75), "joint": 0.004, "band_per": Vector2(9.0, 9.0), "band_w": 0.75, "red_rand": 0.0, "tone_var": 0.07, "hue_var": 0.25, "stain": 0.06, "gum_k": 0.006, "rough": 0.74, "bevel": 0.12, "dirt": 0.55},
	"sq_paver": {"shader": "ground", "pattern": 1, "a": "plaster", "b": "plaster", "tint_a": Color(0.74, 0.73, 0.71), "tint_b": Color(0.72, 0.46, 0.42), "tex_m": 1.6, "unit": Vector2(0.2, 0.2), "joint": 0.0035, "band_per": Vector2(2.8, 2.0), "band_w": 0.4, "center_sq": 0.4, "tone_var": 0.10, "hue_var": 0.15, "stain": 0.07, "gum_k": 0.008, "rough": 0.85, "bevel": 0.2, "dirt": 0.85, "macro": 0.18},
	"sq_apron": {"shader": "ground", "pattern": 0, "a": "granite", "b": "granite", "tint_a": Color(0.72, 0.72, 0.74), "tex_m": 1.1, "unit": Vector2(0.6, 0.4), "joint": 0.004, "tone_var": 0.07, "hue_var": 0.25, "stain": 0.05, "rough": 0.72, "bevel": 0.1, "dirt": 0.55},
	"sq_setts": {"shader": "ground", "pattern": 2, "a": "granite", "b": "granite", "tint_a": Color(0.62, 0.62, 0.64), "tex_m": 0.7, "unit": Vector2(0.11, 0.11), "joint": 0.011, "joint_col": Color(0.22, 0.21, 0.19), "tone_var": 0.2, "hue_var": 0.7, "stain": 0.08, "rough": 0.7, "bevel": 0.65, "tilt": 0.35, "dirt": 0.5, "macro": 0.08},
	"sq_step": {"shader": "ground", "pattern": 0, "a": "granite", "b": "granite", "tint_a": Color(0.80, 0.80, 0.82), "tex_m": 1.0, "unit": Vector2(1.2, 0.6), "joint": 0.003, "tone_var": 0.04, "rough": 0.7, "bevel": 0.1, "dirt": 0.45},
	"sq_curb": {"shader": "ground", "pattern": 0, "a": "granite", "b": "granite", "tint_a": Color(0.78, 0.78, 0.80), "tex_m": 1.0, "unit": Vector2(1.0, 1.0), "joint": 0.003, "tone_var": 0.05, "rough": 0.7, "bevel": 0.05, "dirt": 0.5},
	"sq_curb_red": {"shader": "ground", "pattern": 3, "a": "granite_red", "tint_a": Color(0.95, 0.85, 0.82), "tex_m": 1.0, "rough": 0.32, "dirt": 0.3, "macro": 0.04},
	"sq_basin": {"shader": "ground", "pattern": 3, "a": "granite", "tint_a": Color(0.45, 0.47, 0.46), "tex_m": 1.0, "rough": 0.4, "dirt": 0.2, "wet": 0.7},
	"sq_lawn": {"shader": "ground", "pattern": 3, "a": "lawn", "tex_m": 2.4, "rough": 0.92, "nrm_k": 0.7, "macro": 0.16, "dirt": 0.15, "dirt_col": Color(0.36, 0.33, 0.20)},
	"sq_flowers": {"shader": "ground", "pattern": 3, "a": "bed_soil_ph", "tex_m": 0.9, "rough": 0.9, "nrm_k": 1.1, "macro": 0.10, "dirt": 0.0},   # земля клумбы — фотоскан Poly Haven farm_soil (CC0); сверху — бегонии (pilot_green.gd)
	"sq_lamp": {"color": Color(0.86, 0.86, 0.84), "roughness": 0.42, "metallic": 0.2, "dirt_streaks": 0.15, "dirt_ground": 0.25, "dirt_ao": 0.2},
	"sq_iron": {"color": Color(0.07, 0.07, 0.07), "roughness": 0.55, "metallic": 0.4, "dirt_streaks": 0.0, "dirt_ground": 0.1, "dirt_ao": 0.0},
	"sq_wood": {"tex": "wood", "color": Color(0.40, 0.25, 0.13), "recolor": 1.0, "tex_meters": 1.0, "roughness": 0.6, "rough_tex": 0.4, "dirt_ao": 0.2, "dirt_streaks": 0.0},
	"sq_urn": {"color": Color(0.52, 0.09, 0.07), "roughness": 0.5, "metallic": 0.3, "dirt_streaks": 0.2, "dirt_ground": 0.3, "dirt_ao": 0.1},
	"sq_steel": {"color": Color(0.17, 0.18, 0.19), "roughness": 0.45, "metallic": 0.55, "dirt_streaks": 0.15, "dirt_ground": 0.25, "dirt_ao": 0.2},   # трубы остановки (антрацит)
	"sq_adpanel": {"color": Color(0.86, 0.86, 0.84), "roughness": 0.18, "dirt_streaks": 0.1, "dirt_ground": 0.0, "dirt_ao": 0.0},   # пустой световой короб
	"sq_roof": {"color": Color(0.24, 0.26, 0.27), "roughness": 0.5, "metallic": 0.4, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0},
	"clock_face": {"tex": "clock.png", "tex_meters": 1.0, "flip_v": 0.0, "roughness": 0.35, "rough_tex": 0.0, "dirt_streaks": 0.0, "dirt_ground": 0.0, "dirt_ao": 0.0, "normal_strength": 0.0},
}

## Контуры зданий пилота (мир x, z) — коробки и куски из данных города внутри них не строятся.
const FOOTPRINTS := [
	[Vector2(705.5, -1121.6), Vector2(712.4, -1115.6), Vector2(717.5, -1111.2), Vector2(718.4, -1112.1), Vector2(744.0, -1089.9), Vector2(769.6, -1067.8), Vector2(768.8, -1066.8), Vector2(781.0, -1056.3), Vector2(814.7, -1095.0), Vector2(802.7, -1105.4), Vector2(801.4, -1103.8), Vector2(795.5, -1108.7), Vector2(794.0, -1110.0), Vector2(791.0, -1112.7), Vector2(792.6, -1114.5), Vector2(794.2, -1116.3), Vector2(794.4, -1116.6), Vector2(789.5, -1120.8), Vector2(790.2, -1121.4), Vector2(792.4, -1124.7), Vector2(793.5, -1128.6), Vector2(793.5, -1132.6), Vector2(793.1, -1133.9), Vector2(792.4, -1136.4), Vector2(790.2, -1139.8), Vector2(787.1, -1142.4), Vector2(783.5, -1144.1), Vector2(780.3, -1144.5), Vector2(779.5, -1144.7), Vector2(775.5, -1144.1), Vector2(771.9, -1142.4), Vector2(768.8, -1139.8), Vector2(768.3, -1139.1), Vector2(767.2, -1140.1), Vector2(763.2, -1143.5), Vector2(759.9, -1139.5), Vector2(757.6, -1141.5), Vector2(755.3, -1143.6), Vector2(750.0, -1148.1), Vector2(751.4, -1149.8), Vector2(739.2, -1160.4)],
]
const FOOT_RECTS := [Rect2(704.5, -1161.4, 111.2, 106.1)]

## Земля за Обласною радою (09.12): площадка под зданием опущена до уровня входа, а задние проезды (по данным города)
## идут на 0,3–2,2 м выше — за ними была земля на дне и чёрные «юбки» проездов высотой в метр-два. Здесь земля за
## проездами поднимается к их уровню (на 10 см ниже) и за 14 м плавно возвращается к прежней. Внутри площади и здания —
## без изменений (там своя модель). Таблицы — высоты осей проездов от уровня входа (s — вдоль фасада).
const REAR_R := [[76.6, 0.35], [81.5, 0.45], [86.5, 0.57], [91.4, 0.74], [96.3, 0.95], [101.2, 1.21], [105.2, 1.43],
	[109.1, 1.69], [113.0, 1.95], [116.9, 2.20], [122.0, 2.3]]
const REAR_L := [[-26.0, 0.40], [-18.74, 0.36], [-14.09, 0.35], [-9.48, 0.33], [-5.40, 0.31], [-1.37, 0.30], [3.59, 0.27],
	[8.51, 0.25], [13.43, 0.23], [18.35, 0.21], [24.0, 0.20]]

static func _interp(tab: Array, x: float) -> float:
	if x <= float(tab[0][0]):
		return float(tab[0][1])
	for k in range(1, tab.size()):
		if x <= float(tab[k][0]):
			var a: Array = tab[k - 1]
			var b: Array = tab[k]
			return lerpf(float(a[1]), float(b[1]), (x - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])))
	return float(tab[tab.size() - 1][1])

static func patch_terrain() -> void:
	var D := CityData
	var o := Vector2(705.5, -1121.6)
	var uu := Vector2(0.7563498, 0.6541674)
	var y0 := 31.70
	var changed := 0
	for patch: Array in [[REAR_R, 70.0, 124.0], [REAR_L, -28.0, 24.0]]:
		var tab: Array = patch[0]
		var sa: float = patch[1]
		var sb: float = patch[2]
		# рамка участка в клетках сетки
		var mn := Vector2(INF, INF); var mx := Vector2(-INF, -INF)
		for sv in [sa, sb]:
			for dv in [-54.0, -82.0]:
				var w := o + uu * float(sv) + Vector2(-uu.y, uu.x) * float(dv)
				mn = mn.min(w); mx = mx.max(w)
		for j in range(int(floor((mn.y - D.z0) / D.CELL)), int(ceil((mx.y - D.z0) / D.CELL)) + 1):
			for i in range(int(floor((mn.x - D.x0) / D.CELL)), int(ceil((mx.x - D.x0) / D.CELL)) + 1):
				if i < 0 or j < 0 or i >= D.grid_w or j >= D.grid_h:
					continue
				var r := Vector2(D.x0 + i * D.CELL, D.z0 + j * D.CELL) - o
				var s := r.dot(uu)
				var d := r.dot(Vector2(-uu.y, uu.x))
				var w := smoothstep(0.0, 1.0, (-54.0 - d) / 2.0) * smoothstep(0.0, 1.0, (d + 80.0) / 14.0)
				w *= smoothstep(0.0, 1.0, (s - sa) / 6.0) * smoothstep(0.0, 1.0, (sb - s) / 6.0)
				if w <= 0.001:
					continue
				var k := (j * D.grid_w + i) * 2
				var h := D.heights.decode_s16(k) * 0.01
				var t := y0 + _interp(tab, s) - 0.10
				D.heights.encode_s16(k, int(round(lerpf(h, t, w) * 100.0)))
				changed += 1
	print("земля за Обласною радою: поправлено клеток ", changed)

## Точка внутри площади пилота? (квадраты города там ничего своего не строят). Из потоков — только константы.
static func clears(x: float, z: float) -> bool:
	for a: Dictionary in AREAS:
		var o: Vector2 = a["o"] if a.has("o") else a["origin"]
		var u: Vector2 = a["u"]
		var dx := x - o.x
		var dz := z - o.y
		var s := dx * u.x + dz * u.y
		var d := dx * -u.y + dz * u.x
		if s >= float(a["s0"]) and s <= float(a["s1"]) and d >= float(a["d0"]) and d <= float(a["d1"]):
			return true
	return false

## Задевает ли квадрат города c какую-нибудь площадь пилота (чтобы не проверять каждую точку зря).
static func chunk_touches(c: Vector2i) -> bool:
	if not CityData.ok:
		return false
	var org := CityData.chunk_origin(c)
	var r := Rect2(org.x - 2.0, org.z - 2.0, CityData.CHUNK + 4.0, CityData.CHUNK + 4.0)
	for a: Dictionary in AREAS:
		var o: Vector2 = a["origin"]
		var u: Vector2 = a["u"]
		var n := Vector2(-u.y, u.x)
		var bb := Rect2(o + u * float(a["s0"]) + n * float(a["d0"]), Vector2.ZERO)
		for sv in [a["s0"], a["s1"]]:
			for dv in [a["d0"], a["d1"]]:
				bb = bb.expand(o + u * float(sv) + n * float(dv))
		if r.intersects(bb):
			return true
	return false

## Свои предметы площадей для квадрата c: [тип, x, y, z (местные), поворот, вид] — как local_props.
## Сейчас пусто: деревья площади — своя модель (_plant_trees), остальное — в sobornaya.glb.
static func props_for_chunk(_c: Vector2i) -> Array:
	return []

static func _base_y(b: Dictionary) -> float:
	if b.has("y"):
		return float(b["y"])
	var g: Vector2 = b["ground_at"]
	return CityData.height_at(g.x, g.y)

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
var _ground := preload("res://world/pilot/pilot_ground.gdshader")
var _water := preload("res://world/pilot/pilot_water.gdshader")
var _ball := preload("res://world/pilot/pilot_ball.gdshader")
var _leaves := preload("res://world/pilot/pilot_leaves.gdshader")
var _globes: Array[StandardMaterial3D] = []
var _night := -1.0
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
	if mname == "glass" or mname == "sq_glass":
		var g := ShaderMaterial.new(); g.shader = _glass; return g
	if mname == "sq_water":
		var w := ShaderMaterial.new(); w.shader = _water; return w
	if mname == "sq_ball":
		var bm := ShaderMaterial.new(); bm.shader = _ball
		bm.set_shader_parameter("alb", _tex("granite_red_alb.jpg")); bm.set_shader_parameter("nrm", _tex("granite_red_nrm.png"))
		return bm
	if mname == "sq_globe":
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.93, 0.93, 0.91)
		gm.roughness = 0.12
		gm.emission_enabled = true
		gm.emission = Color(1.0, 0.92, 0.78)
		gm.emission_energy_multiplier = 0.0
		gm.rim_enabled = true
		gm.rim = 0.4
		_globes.append(gm)
		return gm
	if mname == "sq_lawn" or mname == "sq_bank":   # газон и газон-откос справа — землю и траву рисует pilot_green.gd
		return PilotGreen.lawn_base_material()          # подложка объёмного газона (вдали — фото газона)
	if MATS.has(mname) and MATS[mname].get("shader", "") == "ground":
		return _ground_mat(MATS[mname], with_ao)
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

func _ground_mat(d: Dictionary, with_ao: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _ground
	for side in ["a", "b"]:
		var t: String = d.get(side, d.get("a", "granite"))
		m.set_shader_parameter(side + "_alb", _tex(t + "_alb.jpg"))
		m.set_shader_parameter(side + "_nrm", _tex(t + "_nrm.png"))
		m.set_shader_parameter(side + "_orm", _tex(t + "_orm.png"))
	for k: String in d:
		if k in ["shader", "a", "b"]:
			continue
		var v: Variant = d[k]
		if v is Color:
			v = Vector3(v.r, v.g, v.b)
		m.set_shader_parameter(k, v)
	m.set_shader_parameter("use_vcol", 1.0 if with_ao else 0.0)
	return m

## Земля площади для ходьбы: сетка высот (верх мощения, снятый в Blender лучами сверху). Ступени и бордюры
## в ней — пологие скаты между точками сетки, поэтому игрок поднимается по ним без застреваний.
func _walk_surface(inst: Node3D, path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var w := int(j["w"])
	var h := int(j["h"])
	var st := float(j["step"])
	var data := PackedFloat32Array()
	data.resize(w * h)
	var zs: Array = j["z"]
	for k in w * h:
		data[k] = float(zs[k]) / st       # фигура масштабируется на шаг сетки — высоты в тех же единицах
	var hm := HeightMapShape3D.new()
	hm.map_width = w
	hm.map_depth = h
	hm.map_data = data
	var body := StaticBody3D.new()
	body.name = "walk"
	var cs := CollisionShape3D.new()
	cs.shape = hm
	cs.scale = Vector3(st, st, st)
	# сетка начинается в (s0, d0) и идёт по +s (локальный X) и +d (локальный Z); фигура — по центру
	cs.position = Vector3(float(j["s0"]) + st * (w - 1) * 0.5, 0.0, float(j["d0"]) + st * (h - 1) * 0.5)
	body.add_child(cs)
	inst.add_child(body)

## Молодые липы на газонах площади: три варианта (tools/trees/tree_build.py), у каждого дерева свой поворот и рост.
## В модели две ступени: вблизи (до 32 м) каждый лист отдельно, дальше — облегчённая (крупнее и реже листья, без тонких побегов).
const LOD_NEAR := 32.0
const LOD_FAR := 260.0
func _plant_trees(o: Vector2, u: Vector2, n: Vector2, y: float) -> void:
	var scns: Array[PackedScene] = []
	for k in 3:
		var p := "res://world/trees/linden_young_%d.glb" % (k + 1)
		if ResourceLoader.exists(p):
			scns.append(load(p))
	if scns.is_empty():
		return
	var leaf_m := ShaderMaterial.new()
	leaf_m.shader = load("res://world/trees/tree_leaves.gdshader")
	leaf_m.set_shader_parameter("atlas", _tex("leaf_linden_atlas.png"))
	leaf_m.set_shader_parameter("tint", Vector3(0.86, 0.94, 0.66))
	var bark_m := ShaderMaterial.new()
	bark_m.shader = load("res://world/trees/tree_bark.gdshader")
	bark_m.set_shader_parameter("bark_alb", _tex("bark_linden_alb.jpg"))
	bark_m.set_shader_parameter("bark_nrm", _tex("bark_linden_nrm.png"))
	bark_m.set_shader_parameter("tint", Vector3(0.86, 0.76, 0.64))
	var k := 0
	for t: Array in TREES:
		var w := o + u * float(t[0]) + n * float(t[1])
		var tr := scns[(k * 7 + 1) % scns.size()].instantiate() as Node3D
		var yaw := float(k) * 2.39996
		var sc := 0.88 + 0.20 * fposmod(float(k) * 0.618, 1.0)
		tr.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(w.x, y + float(t[2]) - 0.03, w.y))
		tr.name = "linden_%d" % k
		add_child(tr)
		for mi: MeshInstance3D in tr.find_children("*", "MeshInstance3D", true, false):
			var far := mi.name.ends_with("_lod1")
			mi.visibility_range_begin = LOD_NEAR if far else 0.0
			mi.visibility_range_end = LOD_FAR if far else LOD_NEAR
			mi.visibility_range_begin_margin = 3.0 if far else 0.0
			mi.visibility_range_end_margin = 0.0 if far else 3.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			for si in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(si)
				var nm := src.resource_name if src else ""
				mi.set_surface_override_material(si, leaf_m if nm.begins_with("tree_leaf") else bark_m)
		k += 1

func _process(_delta: float) -> void:
	if _globes.is_empty():
		return
	var dn := get_node_or_null("../DayNight")
	var nt: float = dn.night_amount() if dn and dn.has_method("night_amount") else 0.0
	if absf(nt - _night) < 0.01:
		return
	_night = nt
	for g in _globes:
		g.emission_energy_multiplier = 5.0 * nt

func _place(b: Dictionary) -> void:
	if not ResourceLoader.exists(b["scene"]):
		push_warning("Пилот: нет модели " + str(b["scene"]))
		return
	var scn: PackedScene = load(b["scene"])
	var inst := scn.instantiate() as Node3D
	var o: Vector2 = b["origin"]
	var u: Vector2 = (b["u"] as Vector2).normalized()
	var n := Vector2(-u.y, u.x)          # наружу от главного фасада
	var y := _base_y(b)
	var basis := Basis(Vector3(u.x, 0.0, u.y), Vector3.UP, Vector3(n.x, 0.0, n.y))
	inst.transform = Transform3D(basis, Vector3(o.x, y, o.y))
	inst.name = str(b["name"])
	add_child(inst)
	var ao_tex: Texture2D = null
	var cache := {}
	var vcol: Array = b.get("vcol", [])
	var collide: Array = b.get("collide", [])
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name) + "|" + String(mi.mesh.resource_name)
		var is_shell := false
		var solid := false
		for p_: String in vcol:
			if nm.contains(p_):
				is_shell = true
		for p_: String in collide:
			if nm.contains(p_):
				solid = true
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var mname := src.resource_name if src else ""
			var key := mname + ("#ao" if is_shell else "")
			if not cache.has(key):
				cache[key] = _material(mname, is_shell, ao_tex, y)
			mi.set_surface_override_material(s, cache[key])
		if solid:
			# столкновения по оболочке (окна, колонны, ступени, бордюры, скамейки — как есть)
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_trimesh_shape()
			body.add_child(cs)
			mi.add_child(body)
	if b.has("walk"):
		_walk_surface(inst, str(b["walk"]))
	if str(b["name"]) == "sobornaya":
		_plant_trees(o, u, n, y)
		var green := PilotGreen.new()
		green.name = "green"
		add_child(green)
		green.setup(o, u, n, y, "res://world/pilot/sobornaya_green.json")
		var pts := PackedVector3Array()
		for l: Array in LAMPS:
			var w := o + u * float(l[0]) + n * float(l[1])
			pts.append(Vector3(w.x, y + LAMP_TOP, w.y))
		lamp_points = pts
