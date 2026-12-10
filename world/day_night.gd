extends Node3D
## День и ночь: солнце, луна, небо и туман по игровым часам.

const LATITUDE := 49.44      # Черкассы
const DECLINATION := 21.0    # наклон солнца: лето, середина июля (решение 05.12; было 12 — поздняя весна)

## Рабочий свет для оценки материалов (F9 — по кругу): 0 — по часам, 1 — ясный полдень, 2 — пасмурно, 3 — вечер.
## Не финальный свет: только чтобы одинаково сравнивать текстуры. Из командной строки: --light=N.
const FOG_DAY := 0.0006       # дымка: на 300 м ≈ 15 %, как в летний день в городе
const VFOG_DAY := 0.0012      # объёмная дымка днём (лучи видны только в тени против солнца)
const VFOG_GOLD := 0.0032      # к закату — гуще, тёплые лучи
const SUN_DAY := 1.5          # солнце в ясный день в 5–8 раз сильнее света неба — тени заметные, не «серые»
const LOOK_NAMES := ["Свет: по часам", "Рабочий свет: ясный полдень", "Рабочий свет: пасмурно", "Рабочий свет: вечер"]
var look := 0

@onready var sun: DirectionalLight3D = $Sun
@onready var moon: DirectionalLight3D = $Moon
@onready var env_node: WorldEnvironment = $WorldEnvironment

## Небо днём — панорама настоящего неба (Poly Haven, CC0, world/sky/*.exr + .json от tools/sky/hdri_prep.py).
const SKY_NAME := "kloofendal_48d_partly_cloudy_puresky"
const SKY_AMB := 0.30         # средняя яркость неба над головой (с весом cos) — свет неба на газоне при солнце SUN_DAY
var _sky: ShaderMaterial
var _sky_info: Dictionary = {}
var _rot_last := 1e9

func _ready() -> void:
	var env := Environment.new()
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://world/sky/sky_hdri.gdshader")
	var ip := "res://world/sky/%s.json" % SKY_NAME
	if FileAccess.file_exists(ip) and not ("--nosky" in OS.get_cmdline_user_args()):
		_sky_info = JSON.parse_string(FileAccess.get_file_as_string(ip))
		_sky.set_shader_parameter("hdri", load("res://world/sky/" + String(_sky_info["file"])))
		_sky.set_shader_parameter("energy", SKY_AMB / float(_sky_info["sky_avg"]))
		_sky.set_shader_parameter("clamp_max", float(_sky_info["clamp"]))
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL     # свет от неба пересчитывается за несколько кадров
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# «как на фото» (06.12): рассеянный свет от неба (сверху голубее, у горизонта светлее — днём), мягкие тени,
	# контактная тень в углах и в траве, лёгкая дымка вдали, плёночная кривая AgX, спокойнее цвет, зерно.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 2.3
	env.tonemap_agx_white = 6.0          # белая точка ниже — полутона светлее, как на фото в солнечный день
	env.tonemap_agx_contrast = 1.3
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.8
	env.ssao_light_affect = 0.25        # контактная тень видна и на солнце
	# отражённый свет (10.12 — включён): от светлой плитки и газона на цоколь, под карнизы и балконы, в арки.
	# Считается в половину разрешения; F10 — выключить, если на слабой видеокарте тяжело (--nossil — сразу без него)
	env.ssil_enabled = not ("--nossil" in OS.get_cmdline_user_args())
	env.ssil_radius = 5.0
	env.ssil_intensity = 1.0
	env.ssil_sharpness = 0.98
	env.ssil_normal_rejection = 1.0
	env.glow_enabled = true             # лёгкое свечение ярких мест (небо, блики)
	env.glow_intensity = 0.35
	env.glow_strength = 0.9
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.0
	env.adjustment_color_correction = _grade_lut()
	env.fog_enabled = true
	env.fog_density = FOG_DAY
	env.fog_aerial_perspective = 0.85
	env.fog_sky_affect = 0.35
	env.fog_sun_scatter = 0.12          # к солнцу дымка теплее и светлее
	# воздух (10.12): объёмная дымка — солнце пробивается лучами между домами и деревьями, к вечеру гуще и теплее;
	# у земли плотнее (высотный спад). Выключить: --novfog (на слабой видеокарте).
	env.volumetric_fog_enabled = not ("--novfog" in OS.get_cmdline_user_args())
	env.volumetric_fog_density = VFOG_DAY
	env.volumetric_fog_albedo = Color(0.92, 0.94, 0.97)
	env.volumetric_fog_anisotropy = 0.55     # свет рассеивается вперёд: против солнца — светлые лучи
	env.volumetric_fog_length = 180.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.12
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	env_node.environment = env
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 260.0
	sun.light_angular_distance = 0.6    # солнце не точка: тень у ствола резкая, дальше от него — мягче
	_add_film()
	moon.shadow_enabled = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--light="):
			look = clampi(int(a.trim_prefix("--light=")), 0, 3)
	_apply()

## Качество (main.gd: QUALITY): отражённый свет, объёмная дымка, дальность и мягкость теней.
func apply_quality(q: Dictionary) -> void:
	var env := env_node.environment
	env.ssil_enabled = bool(q.ssil) and not ("--nossil" in OS.get_cmdline_user_args())
	env.volumetric_fog_enabled = bool(q.vfog) and not ("--novfog" in OS.get_cmdline_user_args())
	sun.directional_shadow_max_distance = float(q.shadow[0])
	sun.light_angular_distance = float(q.shadow[1])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if float(q.shadow[0]) > 150.0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS

func toggle_bounce() -> String:
	var env := env_node.environment
	env.ssil_enabled = not env.ssil_enabled
	return "Отражённый свет: " + ("вкл" if env.ssil_enabled else "выкл")

## Цвет кадра (10.12): как у снимка на хорошую камеру летом — тени чуть холоднее и глубже, свет теплее,
## средние тона чуть насыщеннее, мягкая S-кривая. Таблица 33³ считается один раз при запуске.
func _grade_lut() -> ImageTexture3D:
	const N := 33
	var imgs: Array[Image] = []
	for b in N:
		var img := Image.create(N, N, false, Image.FORMAT_RGB8)
		for g in N:
			for r in N:
				var c := Vector3(r, g, b) / float(N - 1)
				var l := c.dot(Vector3(0.2126, 0.7152, 0.0722))
				# мягкая S-кривая: тени глубже, света не выбиваются
				var sc := c * c * (Vector3(3.0, 3.0, 3.0) - 2.0 * c)
				c = c.lerp(sc, 0.18)
				# тени — к синему, света — к тёплому
				var sh := 1.0 - smoothstep(0.0, 0.45, l)
				var hi := smoothstep(0.45, 1.0, l)
				c += Vector3(-0.012, 0.002, 0.020) * sh + Vector3(0.022, 0.008, -0.020) * hi
				# средние тона насыщеннее
				var l2 := c.dot(Vector3(0.2126, 0.7152, 0.0722))
				var mid := 1.0 - absf(l2 - 0.5) * 2.0
				c = Vector3(l2, l2, l2).lerp(c, 1.0 + 0.10 * mid)
				img.set_pixel(r, g, Color(clampf(c.x, 0.0, 1.0), clampf(c.y, 0.0, 1.0), clampf(c.z, 0.0, 1.0)))
		imgs.append(img)
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, N, N, N, false, imgs)
	return t

func cycle_look() -> String:
	look = (look + 1) % 4
	return LOOK_NAMES[look]

func _process(_delta: float) -> void:
	_apply()

func sun_elevation_azimuth(hours: float) -> Vector2:
	var lat := deg_to_rad(LATITUDE)
	var dec := deg_to_rad(DECLINATION)
	var ha := deg_to_rad((hours - 12.5) * 15.0)   # полдень по солнцу ~12:30
	var sin_el := sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(ha)
	var el := asin(clampf(sin_el, -1.0, 1.0))
	var az := atan2(sin(ha), cos(ha) * sin(lat) - tan(dec) * cos(lat))  # 0 = юг, + к западу
	return Vector2(el, az)

func _dir_from(el: float, az: float) -> Vector3:
	# направление НА светило: юг = +Z, запад = -X, вверх = +Y
	return Vector3(-sin(az) * cos(el), sin(el), cos(az) * cos(el))

func _apply() -> void:
	if look != 0:
		_apply_look()
		return
	var ea := sun_elevation_azimuth(GameClock.hours())
	var to_sun := _dir_from(ea.x, ea.y)
	sun.look_at_from_position(Vector3.ZERO, -to_sun, Vector3.UP if absf(to_sun.y) < 0.99 else Vector3.RIGHT)
	sun.shadow_enabled = true
	env_node.environment.fog_density = FOG_DAY
	var el_deg := rad_to_deg(ea.x)
	var day := smoothstep(-6.0, 8.0, el_deg)          # 0 ночь .. 1 день
	var golden := 1.0 - smoothstep(0.0, 25.0, absf(el_deg))
	sun.light_energy = SUN_DAY * smoothstep(-2.0, 10.0, el_deg)
	sun.light_color = Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.62, 0.38), golden)
	sun.visible = sun.light_energy > 0.01
	var envv := env_node.environment
	envv.volumetric_fog_density = lerpf(VFOG_DAY, VFOG_GOLD, golden * day) + 0.004 * (1.0 - day)
	envv.volumetric_fog_albedo = Color(0.92, 0.94, 0.97).lerp(Color(1.0, 0.86, 0.72), golden * day)
	# луна напротив солнца
	var to_moon := _dir_from(maxf(-ea.x, deg_to_rad(20.0)), ea.y + PI)
	moon.look_at_from_position(Vector3.ZERO, -to_moon, Vector3.UP)
	moon.light_energy = 0.22 * (1.0 - day)
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.visible = moon.light_energy > 0.005
	# небо
	var top_day := Color(0.30, 0.46, 0.72)
	var hor_day := Color(0.66, 0.74, 0.82)
	var top_night := Color(0.02, 0.03, 0.07)
	var hor_night := Color(0.05, 0.065, 0.11)
	var hor_gold := Color(0.95, 0.60, 0.38)
	var top := top_night.lerp(top_day, day)
	var hor := hor_night.lerp(hor_day, day).lerp(hor_gold, golden * day * 0.7)
	_set_sky(top, hor, day, golden, to_sun)
	var env := env_node.environment
	env.fog_light_color = hor
	env.ambient_light_color = Color(0.13, 0.17, 0.30).lerp(Color(0.72, 0.78, 0.88), day)
	env.ambient_light_sky_contribution = 0.85 * day       # днём рассеянный свет от неба, ночью — ровный тёмный
	env.ambient_light_energy = lerpf(0.9, 0.65, day)
	env.background_energy_multiplier = lerpf(0.6, 1.0, day)

## Постоянный свет для проверки материалов — не зависит от часов.
func _apply_look() -> void:
	var env := env_node.environment
	moon.visible = false
	var el := 62.0; var az := 15.0           # ясный полдень июля: солнце высоко, чуть к западу
	var sun_e := SUN_DAY; var sun_c := Color(1.0, 0.96, 0.9)
	var top := Color(0.30, 0.46, 0.72); var hor := Color(0.66, 0.74, 0.82)
	var amb := Color(0.72, 0.78, 0.88); var amb_e := 0.45
	var fog := FOG_DAY
	var shadows := true
	match look:
		2:   # пасмурно: ровный рассеянный свет, мягкие слабые тени, серое небо
			el = 50.0; az = 0.0
			sun_e = 0.18; sun_c = Color(0.92, 0.94, 0.98)
			top = Color(0.56, 0.58, 0.61); hor = Color(0.70, 0.71, 0.72)
			amb = Color(0.78, 0.80, 0.83); amb_e = 1.05
			fog = 0.0012
			shadows = false
		3:   # вечер: низкое солнце с северо-запада (лето, ~20:00), тёплый свет, длинные тени
			el = 8.0; az = 115.0
			sun_e = 0.85; sun_c = Color(1.0, 0.70, 0.46)
			top = Color(0.26, 0.38, 0.62); hor = Color(0.93, 0.66, 0.46)
			amb = Color(0.55, 0.55, 0.66); amb_e = 0.5
			fog = 0.0008
	var to_sun := _dir_from(deg_to_rad(el), deg_to_rad(az))
	sun.look_at_from_position(Vector3.ZERO, -to_sun, Vector3.UP)
	sun.visible = true
	sun.light_energy = sun_e
	sun.light_color = sun_c
	sun.shadow_enabled = shadows
	_set_sky(top, hor, 1.0 if look != 2 else 0.0, 1.0 - smoothstep(0.0, 25.0, el), to_sun)
	env.fog_light_color = hor
	env.fog_density = fog
	env.volumetric_fog_density = VFOG_GOLD if look == 3 else (0.006 if look == 2 else VFOG_DAY)
	env.ambient_light_color = amb
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = amb_e * 1.45
	env.background_energy_multiplier = 1.0

## Небо: панорама днём (повёрнута так, чтобы её солнце совпало с игровым), заливка ночью и в пасмурный «рабочий свет».
func _set_sky(top: Color, hor: Color, day: float, golden: float, to_sun: Vector3) -> void:
	_sky.set_shader_parameter("top_col", Vector3(top.r, top.g, top.b))
	_sky.set_shader_parameter("hor_col", Vector3(hor.r, hor.g, hor.b))
	_sky.set_shader_parameter("day_k", day if not _sky_info.is_empty() else 0.0)
	_sky.set_shader_parameter("golden", golden * day)
	if not _sky_info.is_empty():
		var rot := float(_sky_info["phi"]) - atan2(to_sun.x, -to_sun.z)
		if absf(wrapf(rot - _rot_last, -PI, PI)) > 0.004:
			_rot_last = rot
			_sky.set_shader_parameter("rot", rot)

## Плёнка поверх кадра (под интерфейсом): еле заметное зерно и затемнение к углам, как у фотокамеры.
func _add_film() -> void:
	var cl := CanvasLayer.new()
	cl.layer = -1
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://world/film.gdshader")
	r.material = m
	cl.add_child(r)
	add_child(cl)

func is_night() -> bool:
	if look != 0:
		return false
	return sun_elevation_azimuth(GameClock.hours()).x < 0.0

## Насколько включено уличное освещение: 0 днём, 1 ночью (зажигается в сумерках).
func night_amount() -> float:
	if look != 0:
		return 0.0
	var el := rad_to_deg(sun_elevation_azimuth(GameClock.hours()).x)
	return 1.0 - smoothstep(-5.0, 2.0, el)
