extends VehicleBody3D
## Легковая машина с физикой. Размеры, вес и мотор — как у ВАЗ-2107 («семёрка»):
## длина 4.13 м, ширина 1.62 м, база 2.42 м, масса 1050 кг, мотор 1.5 л, 71 л.с., задний привод.
## Внешний вид: res://vehicles/vaz2107/vaz2107.glb (узлы body, wheel_fl, wheel_fr, wheel_rl, wheel_rr).
## Если файла нет — простой временный кузов.

const MODEL_PATH := "res://vehicles/vaz2107/vaz2107.glb"

# --- размеры (м) ---
const WHEELBASE := 2.42
const TRACK_F := 1.365
const TRACK_R := 1.321
const WHEEL_R := 0.29          # шина 175/70 R13
const RIDE := 0.45             # высота крепления подвески над землёй

# --- мотор и трансмиссия ---
const POWER_W := 50000.0       # 71 л.с.
const MAX_DRIVE_FORCE := 3000.0  # предел силы на задних колёсах (сцепление шин), Н
const REVERSE_FORCE := 2200.0
const REVERSE_MAX_KMH := 25.0
const BRAKE := 32.0            # тормоз на колесо (импульс за шаг физики)
const HANDBRAKE := 60.0        # ручник, только задние колёса
const ROLL_RES := 160.0        # сопротивление качению, Н
const DRAG_K := 0.52           # 0.5 * плотность воздуха * Cx 0.46 * площадь 1.9 м²

# --- руль ---
const STEER_LOW := 0.58        # рад на месте
const STEER_HIGH := 0.10       # рад на 120 км/ч
const STEER_SPEED := 2.4       # рад/с
const GRIP := 4.8              # сцепление шин с асфальтом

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
	mass = 1050.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.30, -0.05)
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
	for sx in [-0.78, 0.78]:
		for sz in [-1.0, 1.0]:
			pts.append(Vector3(sx, 0.36, sz * 1.25))     # днище между колёсами
			pts.append(Vector3(sx, 0.58, sz * 2.05))     # низ бампера
			pts.append(Vector3(sx, 0.93, sz * 2.06))     # верх крыльев
			pts.append(Vector3(sx, 0.93, sz * 1.25))
	hull.points = pts
	low.shape = hull
	add_child(low)
	var cab := CollisionShape3D.new()
	var b2 := BoxShape3D.new(); b2.size = Vector3(1.40, 0.52, 2.05)
	cab.shape = b2; cab.position = Vector3(0, 1.17, -0.15)
	add_child(cab)

func _build_wheels() -> void:
	# +Z — перёд машины
	var spots := {
		"wheel_fl": Vector3(TRACK_F / 2, RIDE, WHEELBASE / 2), "wheel_fr": Vector3(-TRACK_F / 2, RIDE, WHEELBASE / 2),
		"wheel_rl": Vector3(TRACK_R / 2, RIDE, -WHEELBASE / 2), "wheel_rr": Vector3(-TRACK_R / 2, RIDE, -WHEELBASE / 2)}
	for n in spots:
		var w := VehicleWheel3D.new()
		w.name = n
		w.position = spots[n]
		var front: bool = n.begins_with("wheel_f")
		w.use_as_steering = front
		w.use_as_traction = not front           # задний привод
		w.wheel_radius = WHEEL_R
		w.wheel_rest_length = 0.20
		w.suspension_travel = 0.18
		w.suspension_stiffness = 45.0
		w.suspension_max_force = 12000.0
		w.damping_compression = 2.6
		w.damping_relaxation = 3.4
		w.wheel_friction_slip = GRIP
		w.wheel_roll_influence = 0.06
		add_child(w)
		_wheels.append(w)

func _build_visual() -> void:
	if ResourceLoader.exists(MODEL_PATH):
		var scn: PackedScene = load(MODEL_PATH)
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
		var cyl := CylinderMesh.new(); cyl.top_radius = WHEEL_R; cyl.bottom_radius = WHEEL_R; cyl.height = 0.18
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
	_cam_seat.position = Vector3(0.36, 1.12, -0.25)   # место водителя слева (если смотреть вперёд)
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
	brake = BRAKE * 0.5
	_cam_chase.current = false
	_cam_seat.current = false
	# выйти слева от водительской двери
	var side := global_basis.x.normalized()
	return global_position + side * 1.6 + Vector3.UP * 0.4

func seat_position() -> Vector3:
	return global_transform * Vector3(0.36, 0.5, -0.25)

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
			brk = BRAKE * gas                     # ехали назад — сначала тормоз
		else:
			force = minf(POWER_W / maxf(absf(v), 4.0), MAX_DRIVE_FORCE) * gas
	elif stop > 0.0:
		if v > 1.0:
			brk = BRAKE * stop
		elif v * 3.6 > -REVERSE_MAX_KMH:
			force = -REVERSE_FORCE * stop
	elif driver == null:
		brk = BRAKE * 0.5
	# сопротивление воздуха и качению — против движения
	if speed > 0.3:
		var res := (DRAG_K * speed * speed + ROLL_RES)
		apply_central_force(-linear_velocity.normalized() * res)
	engine_force = force / 2.0                   # сила на каждое из двух задних колёс
	for w in _wheels:
		w.brake = brk
		if hand and not w.use_as_steering:
			w.brake = HANDBRAKE
	# ручник: задним колёсам меньше сцепления — машину можно развернуть
	for w in _wheels:
		if not w.use_as_steering:
			w.wheel_friction_slip = GRIP * 0.35 if hand else GRIP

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
