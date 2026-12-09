extends Node
## Автопроверка (запуск: godot --path . -- --autotest=ПАПКА). Делает снимки и проверяет ходьбу.

var out_dir := ""
var main: Node
var fails: Array[String] = []

func start(main_node: Node, dir: String) -> void:
	main = main_node
	out_dir = dir
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--radius="):      # для проверки на слабой машине: меньше радиус города
			main.city.view_radius = float(a.trim_prefix("--radius="))
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _wait_city(timeout: float = 90.0) -> void:
	var city: Node = main.city
	var t := 0.0
	while t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
		if city.is_ready and city.queue.is_empty() and city.pending.is_empty() and t > 0.5:
			break
	for _i in 6:
		await get_tree().process_frame

## Сколько памяти занято (для поиска вылетов на слабой видеокарте).
func mem_line() -> String:
	var mb := 1.0 / 1048576.0
	var rss := ""
	if FileAccess.file_exists("/proc/self/status"):      # только на Linux: сколько процесс реально занял
		for l in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
			if l.begins_with("VmRSS") or l.begins_with("VmHWM"):
				rss += " " + l.replace("\t", " ").replace("  ", " ")
	return rss + " · память ОЗУ %.0f МБ · видео %.0f МБ (текстуры %.0f, буферы %.0f)" % [
		Performance.get_monitor(Performance.MEMORY_STATIC) * mb,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) * mb,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) * mb]

func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name_ + ".png"))
	print("[autotest] ", "%.0f с " % (Time.get_ticks_msec() / 1000.0), "снимок ", name_, " кадров/с ", Engine.get_frames_per_second(), " квадратов ", main.city.loaded.size(), " треуг ", main.city.tris_total, " деталей ", main.city.tris_detail, " нарисовано ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("[autotest] ", mem_line())

func _goto(x: float, z: float, up: float, yaw_deg: float, pitch_deg: float, hour: float, fly: bool) -> void:
	var p: CharacterBody3D = main.player
	p.fly = fly
	p.frozen = true
	main.city.is_ready = false
	# в полёте «вверх» больше 20 — это высота над морем игры (для кадров у самой земли на площади)
	p.teleport(Vector3(x, up if (fly and up > 20.0) else CityData.height_at(x, z) + up, z))
	p.rotation.y = deg_to_rad(yaw_deg)
	p.head.rotation.x = deg_to_rad(pitch_deg)
	GameClock.minutes = hour * 60.0
	await _wait_city()
	p.frozen = false

func _check(cond: bool, text: String) -> void:
	print("[autotest] ", "OK   " if cond else "FAIL ", text)
	if not cond:
		fails.append(text)

## Только снимки: --shots=x,z,вверх,поворот,наклон,час,лёт(0/1)[,свет 0–3];… (вместе с --autotest=ПАПКА)
func _only_shots(spec: String) -> void:
	GameClock.paused = true
	await _wait_city()
	print("[autotest] город готов: ", mem_line())
	var k := 0
	for part in spec.split(";", false):
		var f := part.split_floats(",")
		if f.size() < 7:
			continue
		if f.size() >= 8:
			main.get_node("DayNight").look = clampi(int(f[7]), 0, 3)
		await _goto(f[0], f[1], f[2], f[3], f[4], f[5], f[6] > 0.5)
		k += 1
		await _shot("shot_%02d" % k)
	get_tree().quit(0)

## Проверка ходьбы по месту: --walk=x,z,поворот,секунды[,бег 0/1];… — герой идёт вперёд, каждые 0.5 с
## печатается, где он и на какой высоте (застрял на ступеньке — видно сразу).
func _walk(spec: String) -> void:
	GameClock.paused = true
	await _wait_city()
	var p: CharacterBody3D = main.player
	for part in spec.split(";", false):
		var f := part.split_floats(",")
		if f.size() < 4:
			continue
		await _goto(f[0], f[1], 1.0, f[2], 0.0, 13.0, false)
		for _i in 40:
			await get_tree().physics_frame
		var start := p.global_position
		print("[autotest] ходьба от (%.1f, %.1f), y=%.2f" % [start.x, start.z, start.y])
		Input.action_press("move_forward")
		if f.size() >= 5 and f[4] > 0.5:
			Input.action_press("sprint")
		var frames := int(f[3] * 60.0)
		var last := start
		var stuck := 0
		for i in frames:
			await get_tree().physics_frame
			if i % 30 == 29:
				var q := p.global_position
				var dist := Vector2(q.x - last.x, q.z - last.z).length()
				if dist < 0.3:
					stuck += 1
				print("[autotest]   t=%.1f с  пройдено %.1f м  y=%.2f  на земле %s" % [(i + 1) / 60.0, Vector2(q.x - start.x, q.z - start.z).length(), q.y, p.is_on_floor()])
				last = q
		Input.action_release("move_forward")
		Input.action_release("sprint")
		_check(stuck == 0, "ходьба без застреваний (%d остановок)" % stuck)
	get_tree().quit(0)

## Проверка машины в городе: --drive=x,z (вместе с --autotest=ПАПКА)
func _drive(spec: String) -> void:
	GameClock.paused = true
	var f := spec.split_floats(",")
	await _goto(f[0], f[1], 1.2, 70.0, 0.0, 13.0, false)
	for _i in 120:
		await get_tree().physics_frame
	print("[autotest] до машины: ", mem_line())
	main.spawn_car_near_player()
	for _i in 60:
		await get_tree().physics_frame
	print("[autotest] после машины: ", mem_line())
	var car: VehicleBody3D = main.car
	car.contact_monitor = true
	car.max_contacts_reported = 8
	print("[autotest] машина стоит: ", car.global_position, " игрок ", main.player.global_position)
	main.player.teleport(car.global_position + car.global_basis.x * 1.6)
	main.player.enter_vehicle(car)
	await _shot("drive_00_sit")
	# сбоку (колёса в арках) и из салона
	car._cam_yaw = PI / 2.0
	car._cam_pitch = -0.05
	car._cam_idle = -1000.0
	for _i in 6:
		await get_tree().process_frame
	await _shot("drive_00_side")
	car.view = 1
	car._apply_view()
	await _shot("drive_00_seat")
	car.view = 0
	car._apply_view()
	car._cam_yaw = 0.0
	car._cam_pitch = -0.12
	car._cam_idle = 0.0
	Input.action_press("move_forward")
	var t := 0.0
	var k := 0
	while t < 12.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if t > 4.0 * (k + 1):
			k += 1
			print("[autotest] едем t=%.0f с: %.0f км/ч, позиция %s, крен %.1f°" % [t, car.speed_kmh(), str(car.global_position), rad_to_deg(car.global_rotation.z)])
			var info := []
			for w in car.get_children():
				if w is VehicleWheel3D:
					info.append("%s:%s" % [w.name, "земля" if w.is_in_contact() else "в воздухе"])
			var sp := car.get_world_3d().direct_space_state
			for hgt in [0.2, 0.45, 0.8, 1.2]:
				var fr: Vector3 = car.global_position + car.global_basis.z * 1.9 + Vector3.UP * hgt
				var rq := PhysicsRayQueryParameters3D.create(fr, fr + car.global_basis.z * 3.0)
				rq.exclude = [car.get_rid(), main.player.get_rid()]
				var rh: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(rq)
				info.append("луч %.1f м: %s" % [hgt, "свободно" if rh.is_empty() else "%.2f м, нормаль %s" % [fr.distance_to(rh.position), str(rh.normal)]])
			var st := PhysicsServer3D.body_get_direct_state(car.get_rid())
			for ci in st.get_contact_count():
				info.append("касание кузова в %s" % str(car.global_transform.affine_inverse() * st.get_contact_collider_position(ci)))
			print("[autotest]   ", " · ".join(info), " · вперёд ", car.global_basis.z, " газ ", car.engine_force)
			await _shot("drive_%02d" % k)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	for _i in 180:
		await get_tree().physics_frame
	Input.action_release("move_back")
	print("[autotest] после тормоза: %.0f км/ч" % car.speed_kmh())
	main.player.exit_vehicle()
	print("[autotest] вышел: игрок ", main.player.global_position)
	get_tree().quit(0)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--drive="):
			await _drive(a.trim_prefix("--drive="))
			return
		if a.begins_with("--shots="):
			await _only_shots(a.trim_prefix("--shots="))
			return
		if a.begins_with("--walk="):
			await _walk(a.trim_prefix("--walk="))
			return
	GameClock.paused = true
	var p: CharacterBody3D = main.player
	await _wait_city()
	_check(main.city.is_ready, "город построен вокруг героя")
	print("[autotest] город готов: ", mem_line())
	var home := CityData.place("home")
	# 1. ходьба: 4 секунды вперёд
	p.frozen = false
	for _i in 30:
		await get_tree().physics_frame
	_check(p.is_on_floor(), "герой стоит на земле (y=%.2f, земля=%.2f)" % [p.global_position.y, CityData.height_at(p.global_position.x, p.global_position.z)])
	var start := p.global_position
	Input.action_press("move_forward")
	for _i in 240:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var walked := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	_check(walked > 8.0 and walked < 16.0, "ходьба: за 4 с пройдено %.1f м" % walked)
	Input.action_press("move_forward"); Input.action_press("sprint")
	start = p.global_position
	for _i in 240:
		await get_tree().physics_frame
	Input.action_release("move_forward"); Input.action_release("sprint")
	var ran := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	_check(ran > walked * 1.5, "бег быстрее шага: %.1f м за 4 с" % ran)
	Input.action_press("jump")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("jump")
	var y0 := p.global_position.y
	var peak := y0
	for _i in 60:
		await get_tree().physics_frame
		peak = maxf(peak, p.global_position.y)
	_check(peak - y0 > 0.5, "прыжок: высота %.2f м" % (peak - y0))
	# 2. часы
	GameClock.paused = false
	var d0 := GameClock.day
	GameClock.minutes = 22.0 * 60.0 + 50.0
	GameClock.advance(20.0)
	_check(GameClock.curfew, "комендантский час включается в 23:00")
	GameClock.advance(60.0)
	_check(GameClock.day == d0 + 1, "после полуночи наступает следующий день")
	GameClock.advance(6.0 * 60.0)
	_check(not GameClock.curfew, "комендантский час заканчивается в 05:00")
	GameClock.paused = true
	# 3. снимки
	await _goto(home.x, home.z, 1.0, float(CityData.meta.get("spawn_yaw", 0.0)), 0.0, 10.0, false)
	await _shot("01_home_street_day")
	await _goto(home.x, home.z, 1.0, float(CityData.meta.get("spawn_yaw", 0.0)) + 90.0, 0.0, 19.6, false)
	await _shot("02_home_evening")
	await _goto(home.x, home.z, 1.0, float(CityData.meta.get("spawn_yaw", 0.0)), 5.0, 1.0, false)
	await _shot("03_home_night")
	await _goto(home.x, home.z, 120.0, -100.0, -22.0, 14.0, true)
	await _shot("04_lunacharka_from_above")
	await _goto(370.0, -1140.0, 1.0, 45.0, 0.0, 12.0, false)
	await _shot("05_center_street")
	await _goto(370.0, -1140.0, 260.0, -45.0, -30.0, 16.0, true)
	await _shot("06_center_from_above")
	var e: Dictionary = CityData.meta.exits[2]
	await _goto(float(e.x) + 22.0, float(e.z) + 22.0, 9.0, 45.0, -18.0, 9.0, true)
	await _shot("07_checkpoint_dam")
	# дороги: переход со светофором на бульваре, вид с земли, сверху и план
	await _goto(680.3, -1121.1, 0.9, 319.2, -6.0, 11.0, false)
	await _shot("08_crossing_ground")
	await _goto(672.0, -1111.0, 16.0, 319.2, -28.0, 15.0, true)
	await _shot("09_crossing_above")
	await _goto(652.0, -1097.0, 1.7, 139.2, 6.0, 11.0, true)
	await _shot("12_signals")
	await _goto(652.0, -1097.0, 1.7, 139.2, 6.0, 23.0, true)
	await _shot("15_signals_night")
	await _goto(672.0, -1111.0, 40.0, 319.2, -22.0, 23.0, true)
	await _shot("16_boulevard_night_above")
	await _goto(652.0, -1097.0, 1.7, 139.2, 6.0, 20.6, true)
	await _shot("17_signals_dusk")
	await _goto(790.0, 3100.0, 7.0, 304.5, -14.0, 12.0, true)
	await _shot("18_private_fences_above")
	await _goto(809.0, 3084.8, 1.7, 48.7, 0.0, 12.0, true)
	await _shot("19_private_street")
	await _goto(694.0, -1222.0, 1.7, 133.0, -5.0, 12.0, true)
	await _shot("20_playground")
	await _goto(660.0, -1180.0, 1.7, 141.0, -5.0, 12.0, true)
	await _shot("21_containers")
	await _goto(599.0, -1221.0, 1.7, 45.0, 0.0, 12.0, true)
	await _shot("22_bar_fence")
	await _goto(671.5, -1167.0, 1.7, 228.9, 2.0, 12.0, true)
	await _shot("23_entrance")
	await _goto(671.5, -1167.0, 1.7, 228.9, 2.0, 22.5, true)
	await _shot("23b_entrance_night")
	await _goto(644.5, -1090.0, 1.7, 48.8, 2.0, 12.0, true)
	await _shot("24_shop_entrance")
	await _goto(651.0, -1191.0, 1.7, 138.7, 0.0, 12.0, true)
	await _shot("25_garages")
	await _goto(-5843.9, 7704.4, 22.0, 0.0, -28.0, 12.0, true)
	await _shot("26_exit_road_trees")
	await _goto(503.5, -1165.0, 1.7, 139.3, 0.0, 11.0, true)
	await _shot("13_bus_stop")
	await _goto(1346.0, 1925.0, 1.7, 139.2, 5.0, 13.0, true)
	await _shot("14_junction_low")
	await _goto(694.7, -1137.7, 70.0, 319.2, -89.0, 12.0, true)
	await _shot("10_crossing_plan")
	await _goto(1339.0, 1944.0, 45.0, 0.0, -50.0, 13.0, true)
	await _shot("11_junction_south")




	print("[autotest] ИТОГ: ", "все проверки пройдены" if fails.is_empty() else "провалено: " + str(fails))
	get_tree().quit(0 if fails.is_empty() else 1)
