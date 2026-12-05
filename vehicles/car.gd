extends VehicleBody3D
## Легковая машина с физикой. Два набора размеров:
## — «Мерседес SLK 55» (тестовая модель, лежит только на ПК в vehicles/slk55/slk55.glb, в GitHub не попадает):
##   длина 4.13 м, база 2.43 м, колея 1.54 м, масса 1610 кг, мотор 5.5 л, 421 л.с., задний привод;
## — ВАЗ-2107 («семёрка»): длина 4.13 м, база 2.42 м, масса 1050 кг, 71 л.с., задний привод.
## Если файла Мерседеса нет — берётся «семёрка» (её модель res://vehicles/vaz2107/vaz2107.glb, а без неё — простой кузов).
## В модели нужны узлы body, wheel_fl, wheel_fr, wheel_rl, wheel_rr; низ шин на высоте 0, перёд машины — +Z.

const MODEL_SLK := "res://vehicles/slk55/slk55.glb"
const MODEL_VAZ := "res://vehicles/vaz2107/vaz2107.glb"
static var model_failed := false   # модель Мерседеса не загрузилась (например, не хватило памяти) — берём «семёрку»

# --- подвеска (одинаковая) ---
const REST := 0.20             # длина пружины без нагрузки, м
const TRAVEL := 0.18
const STIFF := 45.0
const SAG := 0.085             # насколько машина проседает под своим весом (замерено в тесте)

# --- руль ---
const STEER_LOW := 0.58        # рад на месте
const STEER_HIGH := 0.10       # рад на 120 км/ч
const STEER_SPEED := 2.4       # рад/с
const REVERSE_MAX_KMH := 25.0

# --- набор размеров (заполняется в _pick_profile) ---
var model_path := ""
var wheel_center := {}         # центр колеса в покое: имя -> Vector3 (низ шин на высоте 0)
var wheel_r := {}              # радиус колеса
var mass_kg := 1050.0
var power_w := 50000.0         # мощность мотора, Вт
var max_drive := 3000.0        # предел силы на задних колёсах (сцепление шин), Н
var reverse_force := 2200.0
var brake_imp := 32.0          # тормоз на колесо (импульс за шаг физики)
var handbrake_imp := 60.0      # ручник, только задние колёса
var roll_res := 160.0          # сопротивление качению, Н
var drag_k := 0.52             # 0.5 * плотность воздуха * Cx * площадь
var top_kmh := 160.0           # ограничитель скорости
var grip := 4.8                # сцепление шин с асфальтом
var com := Vector3(0, 0.30, -0.05)
var eye := Vector3(0.36, 1.12, -0.25)   # глаза водителя (слева, если смотреть вперёд)
var hull_w := 0.78             # полуширина низа кузова
var hull_y := [0.36, 0.58, 0.93]        # днище, низ бампера, верх крыльев
var hull_z := [1.25, 2.05]              # где кончается ровное днище, где бампер
var cab_size := Vector3(1.40, 0.52, 2.05)
var cab_pos := Vector3(0, 1.17, -0.15)

func _pick_profile() -> void:
	if ResourceLoader.exists(MODEL_SLK) and not model_failed:
		model_path = MODEL_SLK
		wheel_center = {"wheel_fl": Vector3(0.769, 0.321, 1.213), "wheel_fr": Vector3(-0.769, 0.321, 1.213),
			"wheel_rl": Vector3(0.772, 0.316, -1.213), "wheel_rr": Vector3(-0.772, 0.316, -1.213)}
		wheel_r = {"wheel_fl": 0.321, "wheel_fr": 0.321, "wheel_rl": 0.316, "wheel_rr": 0.316}
		mass_kg = 1610.0
		power_w = 310000.0          # 421 л.с.
		max_drive = 7500.0
		reverse_force = 3400.0
		brake_imp = 52.0
		handbrake_imp = 90.0
		roll_res = 220.0
		drag_k = 0.38               # Cx 0.32, площадь 1.95 м²
		top_kmh = 250.0             # заводской ограничитель
		grip = 5.4
		com = Vector3(0, 0.28, 0.05)
		eye = Vector3(0.34, 1.06, -0.30)
		hull_w = 0.86
		hull_y = [0.30, 0.45, 0.85]
		hull_z = [1.20, 2.02]
		cab_size = Vector3(1.30, 0.40, 1.70)
		cab_pos = Vector3(0, 1.05, -0.40)
		return
	model_path = MODEL_VAZ
	var wb := 2.42
	wheel_center = {"wheel_fl": Vector3(1.365 / 2, 0.29, wb / 2), "wheel_fr": Vector3(-1.365 / 2, 0.29, wb / 2),
		"wheel_rl": Vector3(1.321 / 2, 0.29, -wb / 2), "wheel_rr": Vector3(-1.321 / 2, 0.29, -wb / 2)}
	wheel_r = {"wheel_fl": 0.29, "wheel_fr": 0.29, "wheel_rl": 0.29, "wheel_rr": 0.29}   # шина 175/70 R13

var driver: Node = null        # кто за рулём (игрок)
var view := 0                  # 0 — сзади, 1 — из салона
var _steer := 0.0
var _wheels: Array[VehicleWheel3D] = []
var _cam_chase: Camera3D
var _cam_seat: Camera3D
var _cam_yaw := 0.0            # поворот камеры мышью
var _cam_pitch := -0.12
var _cam_idle := 0.0
var _look_back := false

func _ready() -> void:
	_pick_profile()
	mass = mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = com
	can_sleep = false
	# своё сопротивление воздуха и качению ниже — стандартное «вязкое» торможение движка выключаем
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.4
	continuous_cd = true
	_build_body_shape()
	_build_wheels()
	_build_visual()
	_build_cameras()

# ---------- сборка ----------
func _build_body_shape() -> void:
	# низ кузова со скошенными передом и задом (как у настоящей машины — заезжает на бордюр),
	# сверху кабина
	var low := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for sx in [-hull_w, hull_w]:
		for sz in [-1.0, 1.0]:
			pts.append(Vector3(sx, hull_y[0], sz * hull_z[0]))           # днище между колёсами
			pts.append(Vector3(sx, hull_y[1], sz * hull_z[1]))           # низ бампера
			pts.append(Vector3(sx, hull_y[2], sz * (hull_z[1] + 0.01)))  # верх крыльев
			pts.append(Vector3(sx, hull_y[2], sz * hull_z[0]))
	hull.points = pts
	low.shape = hull
	add_child(low)
	var cab := CollisionShape3D.new()
	var b2 := BoxShape3D.new(); b2.size = cab_size
	cab.shape = b2; cab.position = cab_pos
	add_child(cab)

func _build_wheels() -> void:
	# +Z — перёд машины; крепление пружины выше центра колеса на (длина пружины − просадка)
	for n in ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]:
		var w := VehicleWheel3D.new()
		w.name = n
		w.position = wheel_center[n] + Vector3.UP * (REST - SAG)
		var front: bool = n.begins_with("wheel_f")
		w.use_as_steering = front
		w.use_as_traction = not front           # задний привод
		w.wheel_radius = wheel_r[n]
		w.wheel_rest_length = REST
		w.suspension_travel = TRAVEL
		w.suspension_stiffness = STIFF
		w.suspension_max_force = 12000.0 * mass_kg / 1050.0
		w.damping_compression = 2.6
		w.damping_relaxation = 3.4
		w.wheel_friction_slip = grip
		w.wheel_roll_influence = 0.06
		add_child(w)
		_wheels.append(w)

func _build_visual() -> void:
	var scn: PackedScene = load(model_path) as PackedScene if ResourceLoader.exists(model_path) else null
	if scn:
		var inst := scn.instantiate()
		add_child(inst)
		# колёса модели переносим в узлы колёс физики, чтобы крутились и поворачивались
		for w in _wheels:
			var m := inst.find_child(w.name, true, false) as Node3D
			if m:
				var t := m.global_transform
				m.get_parent().remove_child(m)
				w.add_child(m)
				m.global_transform = t
				m.position = Vector3.ZERO
		return
	# временный кузов
	var paint := StandardMaterial3D.new(); paint.albedo_color = Color(0.55, 0.08, 0.07); paint.roughness = 0.35; paint.metallic = 0.2
	var glass := StandardMaterial3D.new(); glass.albedo_color = Color(0.08, 0.1, 0.12); glass.roughness = 0.05; glass.metallic = 0.4
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.05, 0.05, 0.05); dark.roughness = 0.9
	_box(Vector3(1.62, 0.55, 4.13), Vector3(0, 0.66, 0), paint)
	_box(Vector3(1.40, 0.48, 1.95), Vector3(0, 1.17, -0.15), glass)
	_box(Vector3(1.36, 0.04, 1.80), Vector3(0, 1.42, -0.15), paint)
	_box(Vector3(1.64, 0.12, 0.10), Vector3(0, 0.50, 2.08), dark)     # бамперы
	_box(Vector3(1.64, 0.12, 0.10), Vector3(0, 0.50, -2.08), dark)
	for w in _wheels:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new(); cyl.top_radius = wheel_r[w.name]; cyl.bottom_radius = wheel_r[w.name]; cyl.height = 0.18
		cyl.material = dark
		mi.mesh = cyl
		mi.rotation = Vector3(0, 0, PI / 2)
		w.add_child(mi)

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size; bm.material = mat
	mi.mesh = bm; mi.position = pos
	add_child(mi)

func _build_cameras() -> void:
	_cam_chase = Camera3D.new()
	_cam_chase.fov = 70.0; _cam_chase.near = 0.1; _cam_chase.far = 12000.0
	_cam_chase.top_level = true
	add_child(_cam_chase)
	_cam_seat = Camera3D.new()
	_cam_seat.fov = 74.0; _cam_seat.near = 0.05; _cam_seat.far = 12000.0
	_cam_seat.position = eye   # место водителя слева (если смотреть вперёд)
	_cam_seat.rotation = Vector3(-0.05, PI, 0)
	add_child(_cam_seat)

# ---------- посадка ----------
func enter(who: Node) -> void:
	driver = who
	_cam_yaw = 0.0
	_cam_chase.global_position = global_position - global_basis.z * 6.0 + Vector3.UP * 2.2
	_apply_view()

func leave() -> Vector3:
	driver = null
	engine_force = 0.0
	brake = brake_imp * 0.5
	_cam_chase.current = false
	_cam_seat.current = false
	# выйти слева от водительской двери
	var side := global_basis.x.normalized()
	return global_position + side * 1.6 + Vector3.UP * 0.4

func seat_position() -> Vector3:
	return global_transform * Vector3(eye.x, 0.5, eye.z)

func speed_kmh() -> float:
	return linear_velocity.length() * 3.6

func _apply_view() -> void:
	_cam_chase.current = driver != null and view == 0
	_cam_seat.current = driver != null and view == 1

func flip_upright() -> void:
	var yaw := global_rotation.y
	global_transform = Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3.UP * 1.5)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func _unhandled_input(event: InputEvent) -> void:
	if driver == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_cam_yaw = wrapf(_cam_yaw - event.relative.x * 0.004, -PI, PI)
		_cam_pitch = clampf(_cam_pitch - event.relative.y * 0.003, -0.9, 0.35)
		_cam_idle = 0.0
	elif event.is_action_pressed("car_view"):
		view = 1 - view
		_apply_view()
	elif event.is_action_pressed("car_flip"):
		flip_upright()

# ---------- езда ----------
func _physics_process(delta: float) -> void:
	var fwd := global_basis.z
	var v := linear_velocity.dot(fwd)            # скорость вперёд, м/с (минус — назад)
	var speed := linear_velocity.length()
	var gas := 0.0
	var stop := 0.0
	var steer_in := 0.0
	var hand := false
	if driver != null:
		gas = maxf(Input.get_action_strength("move_forward"), Input.get_action_strength("car_gas"))
		stop = maxf(Input.get_action_strength("move_back"), Input.get_action_strength("car_brake"))
		steer_in = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
		hand = Input.is_action_pressed("jump")
		_look_back = Input.is_action_pressed("car_look_back")
	# руль: чем быстрее, тем меньше угол
	var steer_max := maxf(STEER_LOW / (1.0 + speed / 9.0), STEER_HIGH)
	_steer = move_toward(_steer, steer_in * steer_max, STEER_SPEED * delta)
	steering = _steer
	# газ / тормоз / задний ход
	var force := 0.0
	var brk := 0.0
	if gas > 0.0:
		if v < -1.0:
			brk = brake_imp * gas                 # ехали назад — сначала тормоз
		elif v * 3.6 < top_kmh:
			force = minf(power_w / maxf(absf(v), 4.0), max_drive) * gas
	elif stop > 0.0:
		if v > 1.0:
			brk = brake_imp * stop
		elif v * 3.6 > -REVERSE_MAX_KMH:
			force = -reverse_force * stop
	elif driver == null:
		brk = brake_imp * 0.5
	# сопротивление воздуха и качению — против движения
	if speed > 0.3:
		var res := (drag_k * speed * speed + roll_res)
		apply_central_force(-linear_velocity.normalized() * res)
	engine_force = force / 2.0                   # сила на каждое из двух задних колёс
	for w in _wheels:
		w.brake = brk
		if hand and not w.use_as_steering:
			w.brake = handbrake_imp
	# ручник: задним колёсам меньше сцепления — машину можно развернуть
	for w in _wheels:
		if not w.use_as_steering:
			w.wheel_friction_slip = grip * 0.35 if hand else grip

func _process(delta: float) -> void:
	if driver == null or view != 0:
		return
	# камера сзади: мягко догоняет машину, мышью можно оглядеться
	_cam_idle += delta
	if _cam_idle > 2.0:
		_cam_yaw = lerp_angle(_cam_yaw, 0.0, 1.0 - exp(-2.0 * delta))
	var yaw := global_rotation.y + _cam_yaw + (PI if _look_back else 0.0)
	var dist := 6.2 + clampf(speed_kmh() / 60.0, 0.0, 1.5)
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var target := global_position + Vector3.UP * 1.3
	var want := target - back * dist * cos(_cam_pitch) + Vector3.UP * (1.0 - dist * sin(_cam_pitch))
	var cd := get_node_or_null("/root/CityData")
	var ground: float = (cd.height_at(want.x, want.z) + 0.6) if cd else -1.0e9
	want.y = maxf(want.y, ground)
	_cam_chase.global_position = _cam_chase.global_position.lerp(want, 1.0 - exp(-8.0 * delta))
	_cam_chase.look_at(target, Vector3.UP)
