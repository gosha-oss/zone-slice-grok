extends SceneTree
## Проверка физики машины на ровной площадке (без города): разгон, скорость, тормоз, руль.
## Запуск: godot --headless --path . -s tools/car_test.gd

var car: VehicleBody3D
var t := 0.0
var phase := ""
var log_t := 0.0
var marks := {}

func _initialize() -> void:
	print("старт теста")
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "car_gas", "car_brake", "car_look_back", "car_view", "car_flip"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new(); b.size = Vector3(12000, 2, 12000)
	cs.shape = b; cs.position = Vector3(0, -1, 0)
	ground.add_child(cs)
	root.add_child(ground)
	car = load("res://vehicles/car.gd").new()
	root.add_child(car)
	car.position = Vector3(0, 0.8, 0)
	var d := Node.new(); root.add_child(d); car.driver = d
	phase = "settle"

func _physics_process(delta: float) -> bool:
	t += delta
	var v := car.linear_velocity.dot(car.global_basis.z) * 3.6
	match phase:
		"settle":
			if t > 2.0:
				print("стоит: высота кузова %.2f м, наклон %.1f°" % [car.global_position.y, rad_to_deg(car.global_rotation.x)])
				Input.action_press("move_forward"); phase = "accel"; t = 0.0
		"accel":
			log_t += delta
			if log_t > 2.0:
				log_t = 0.0
				print("  t=%.0f v=%.0f км/ч ef=%.0f slip_rl=%.2f contact=%s" % [t, v, car.engine_force, car.get_node("wheel_rl").get_skidinfo(), str(car.get_node("wheel_rl").is_in_contact())])
			if v >= 100.0 and not marks.has("100"):
				marks["100"] = t; print("0–100 км/ч: %.1f с" % t)
			if t > 30.0:
				print("через 30 с: %.0f км/ч (вперёд по +Z: %s), пройдено %.0f м" % [v, str(car.global_position.z > 0), car.global_position.z])
				Input.action_release("move_forward"); Input.action_press("move_back"); phase = "brake"; t = 0.0
				marks["v0"] = v; marks["p0"] = car.global_position
		"brake":
			if v < 1.0:
				print("тормоз с %.0f км/ч до 0: %.1f с, путь %.0f м" % [marks.v0, t, car.global_position.distance_to(marks.p0)])
				Input.action_release("move_back"); phase = "turn"; t = 0.0
				Input.action_press("move_forward"); phase = "pre"; t = 0.0
		"pre":
			if v > 30.0:
				Input.action_press("move_left"); marks["yaw0"] = car.global_rotation.y; phase = "turn"; t = 0.0
		"turn":
			# держим ~30 км/ч
			if v > 30.0: Input.action_release("move_forward")
			elif v < 28.0: Input.action_press("move_forward")
			log_t += delta
			if log_t > 1.0:
				log_t = 0.0
				print("  поворот t=%.0f v=%.0f крен %.1f° рысканье %.0f°/с" % [t, v, rad_to_deg(car.global_rotation.z), rad_to_deg(car.angular_velocity.y)])
			if t > 6.0:
				var dy := wrapf(car.global_rotation.y - marks.yaw0, -PI, PI)
				print("руль влево 6 с: поворот %.0f° (плюс = влево), скорость %.0f км/ч, крен %.1f°" % [rad_to_deg(dy), v, rad_to_deg(car.global_rotation.z)])
				Input.action_release("move_left"); Input.action_release("move_forward")
				Input.action_press("move_back"); phase = "reverse"; t = 0.0
		"reverse":
			if t > 8.0:
				print("задний ход 8 с: %.0f км/ч" % v)
				Input.action_release("move_back")
				phase = "done"
				quit(0)
	return false
