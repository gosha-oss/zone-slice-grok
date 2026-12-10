extends Node3D
## Главная сцена прототипа: город, герой, часы, интерфейс.

@onready var player: CharacterBody3D = $Player
@onready var city: Node3D = $City
@onready var hud: Control = $UI/HUD
@onready var map: Control = $UI/Map

const CarScript := preload("res://vehicles/car.gd")
var car: VehicleBody3D = null
var _near_car_hint := false

## Качество (F5 / F6 / F7, 10.12): не только дальность — всё, что тяжело для видеокарты.
## radius — дальность города, м; house_lod — до скольки метров дома подробные (дальше коробки);
## grass — до скольки метров объёмная трава и сколько слоёв вблизи; tufts — радиус пучков у ног;
## ssil — отражённый свет; vfog — объёмная дымка; shadow — дальность теней и мягкость; msaa — сглаживание краёв;
## scale — доля разрешения 3D (FSR, остальное дорисовывает), 1 — полное.
const QUALITY := {
	"low": {"name": "низко", "radius": 700.0, "house_lod": 150.0, "grass": [18.0, 9], "tufts": 9.0, "ssil": false,
		"vfog": false, "shadow": [110.0, 0.0], "msaa": 0, "scale": 0.8},
	"mid": {"name": "средне", "radius": 1000.0, "house_lod": 220.0, "grass": [26.0, 12], "tufts": 12.0, "ssil": false,
		"vfog": true, "shadow": [170.0, 0.0], "msaa": 0, "scale": 1.0},
	"ultra": {"name": "ультра", "radius": 1600.0, "house_lod": 320.0, "grass": [34.0, 16], "tufts": 15.0, "ssil": true,
		"vfog": true, "shadow": [260.0, 0.6], "msaa": 1, "scale": 1.0}}
const QUALITY_DEFAULT := "mid"
## Старт — центр города, Соборная площадь (решение 05.12: «начинаем всегда с центра»). Дом героя на Луначарке — CityData.place("home").
const SPAWN_CENTER := Vector2(700.0, -1050.0)
const SPAWN_YAW := -44.0     # лицом к обладминистрации

func _ready() -> void:
	if not CityData.ok:
		hud.show_message("Нет данных города. Запусти tools/build_city.py")
		return
	var spawn := Vector3(SPAWN_CENTER.x, CityData.height_at(SPAWN_CENTER.x, SPAWN_CENTER.y), SPAWN_CENTER.y)
	player.teleport(spawn + Vector3(0, 1.2, 0))
	player.rotation.y = deg_to_rad(SPAWN_YAW)
	hud.setup(player, city)
	map.setup(player, city)
	hud.show_message("Строю город…")
	city.initial_ready.connect(_on_city_ready)
	var q0 := QUALITY_DEFAULT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			q0 = a.trim_prefix("--quality=")
	apply_quality(String(q0) if QUALITY.has(q0) else QUALITY_DEFAULT, false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--radius="):     # проверки: город поменьше — быстрее строится (м)
			city.view_radius = float(a.trim_prefix("--radius="))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest="):
			var t: Node = load("res://tools/auto_test.gd").new()
			add_child(t)
			t.start(self, a.trim_prefix("--autotest="))

func _on_city_ready() -> void:
	player.frozen = false
	hud.show_message("")
	hud.show_hint()
	# машина рядом с героем (ждём, пока у ближних квадратов появится физика)
	for i in 90:
		await get_tree().physics_frame
	await _load_car_model()
	spawn_car_near_player()

var _car_scene: Resource = null   # держим загруженную модель, чтобы машина взяла её из памяти, а не грузила второй раз

## Модель машины тяжёлая (десятки текстур). Грузим её в фоне и только когда город вокруг уже достроен,
## чтобы не складывать пик памяти города и машины. Не загрузилась — машина будет с простым кузовом.
func _load_car_model() -> void:
	var t := 0.0
	while t < 20.0 and not (city.queue.is_empty() and city.pending.is_empty()):
		await get_tree().process_frame
		t += get_process_delta_time()
	var path: String = CarScript.MODEL_SLK
	if not ResourceLoader.exists(path):
		return
	if ResourceLoader.load_threaded_request(path) != OK:
		CarScript.model_failed = true
		return
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		_car_scene = ResourceLoader.load_threaded_get(path)
	if _car_scene == null:
		CarScript.model_failed = true
		push_warning("Модель машины не загрузилась — ставлю простой кузов")

## Качество целиком: город, дома, трава, свет, тени, сглаживание.
func apply_quality(key: String, flash := true) -> void:
	var q: Dictionary = QUALITY[key]
	city.set_quality(float(q.radius))
	city.house_lod = float(q.house_lod)
	city.call("_apply_house_lod")
	city.grass_range = float(q.grass[0])
	city.grass_layers = int(q.grass[1])
	if city.get("_grass_mat") is ShaderMaterial:
		(city.get("_grass_mat") as ShaderMaterial).set_shader_parameter("far_end", float(q.grass[0]))
	for e: Dictionary in city.get("_lawn"):
		e.nl = -1        # пересчитать слои у всех кусков
	CityTufts.RADIUS = float(q.tufts)
	$DayNight.apply_quality(q)
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if int(q.msaa) > 0 else Viewport.MSAA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if float(q.scale) < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = float(q.scale)
	if flash:
		hud.flash("Качество: " + String(q.name))

## Поставить машину на свободное место у героя: земля под колёсами, не на крыше и не в стене.
func spawn_car_near_player() -> void:
	if car == null:
		car = CarScript.new()
		car.name = "Car"
		add_child(car)
	var space := get_world_3d().direct_space_state
	var base := player.global_position
	var yaw := player.global_rotation.y
	var box := BoxShape3D.new(); box.size = Vector3(2.0, 1.4, 4.6)
	for r: float in [6.0, 9.0, 12.0, 16.0, 22.0, 30.0, 40.0]:
		for k in 16:
			var a: float = yaw + PI * 0.5 + k * TAU / 16.0     # сначала сбоку от героя, а не прямо перед ним (не загораживает путь)
			var p: Vector3 = base + Vector3(-sin(a), 0.0, -cos(a)) * float(r)
			var ground: float = CityData.height_at(p.x, p.z)
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, ground + 40.0, p.z), Vector3(p.x, ground - 5.0, p.z))
			q.exclude = [car.get_rid(), player.get_rid()]
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty() or absf(hit.position.y - ground) > 0.8 or hit.normal.y < 0.94:
				continue
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = box
			sq.transform = Transform3D(Basis(Vector3.UP, a), hit.position + Vector3.UP * 1.0)
			sq.exclude = [car.get_rid(), player.get_rid()]
			if not space.intersect_shape(sq, 1).is_empty():
				continue
			# нос машины — туда, где впереди дольше всего свободно (обычно вдоль проезда)
			var best_yaw := yaw
			var best_free := -1.0
			for j in 8:
				var cy: float = a + j * TAU / 8.0
				var dir := Vector3(sin(cy), 0.0, cos(cy))
				var from: Vector3 = hit.position + Vector3.UP * 0.8
				var rq := PhysicsRayQueryParameters3D.create(from, from + dir * 25.0)
				rq.exclude = [car.get_rid(), player.get_rid()]
				var rh: Dictionary = space.intersect_ray(rq)
				var free: float = 25.0 if rh.is_empty() else from.distance_to(rh.position)
				if free > best_free + 0.5:
					best_free = free
					best_yaw = cy
			car.global_transform = Transform3D(Basis(Vector3.UP, best_yaw), hit.position + Vector3.UP * 0.6)
			car.linear_velocity = Vector3.ZERO
			car.angular_velocity = Vector3.ZERO
			hud.flash("Машина рядом — подойди и нажми E")
			return
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 2.0, 0) - player.global_basis.z * 6.0)
	hud.flash("Машина рядом — подойди и нажми E")

func _process(_delta: float) -> void:
	if car == null or player.vehicle != null:
		return
	var near := player.global_position.distance_to(car.global_position) < 3.6
	if near and not _near_car_hint:
		hud.flash("E — сесть за руль")
	_near_car_hint = near

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		map.toggle()
	elif event.is_action_pressed("pause"):
		if map.visible:
			map.toggle()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("interact") and car != null:
		if player.vehicle != null:
			player.exit_vehicle()
			hud.flash("")
		elif player.global_position.distance_to(car.global_position) < 3.6:
			player.enter_vehicle(car)
			hud.show_text("W/S — газ, тормоз и задний ход · A/D — руль · Пробел — ручник · C — вид из салона · Q — назад · R — поставить на колёса · E — выйти", 12.0)
	elif event.is_action_pressed("car_here"):
		if player.vehicle == null:
			spawn_car_near_player()
	elif event.is_action_pressed("debug_hour"):
		GameClock.advance(60.0)
	elif event.is_action_pressed("debug_time_faster"):
		GameClock.time_scale = minf(GameClock.time_scale * 4.0, 128.0)
	elif event.is_action_pressed("debug_time_slower"):
		GameClock.time_scale = maxf(GameClock.time_scale / 4.0, GameClock.DEFAULT_SCALE)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F5: apply_quality("low")
			KEY_F6: apply_quality("mid")
			KEY_F7: apply_quality("ultra")
			KEY_F9: hud.flash($DayNight.cycle_look())
			KEY_F10: hud.flash($DayNight.toggle_bounce())
