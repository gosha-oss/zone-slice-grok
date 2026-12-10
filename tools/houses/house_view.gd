extends Node3D
## Быстрый просмотр района без игры: только ближние квадраты города (те же материалы, свет, площадь пилота),
## камера в заданной точке, один снимок в файл.
## xvfb-run godot --path . --resolution 1280x720 res://tools/houses/house_view.tscn -- \
##   --cam=x,z,высота_над_землёй,поворот,наклон --hour=17 [--radius=300] [--fov=70] [--abs] --out=/tmp/a.png
## --abs — высота камеры над морем игры (для кадров сверху).

@onready var city: Node3D = $City
@onready var cam: Camera3D = $Cam

func _ready() -> void:
	var c := PackedFloat64Array([705.0, -1050.0, 1.7, 0.0, 0.0])
	var hour := 17.0
	var out := "/tmp/house_view.png"
	var radius := 300.0
	var absy := false
	var more: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cam="):
			var f := a.trim_prefix("--cam=").split_floats(",")
			for i in mini(f.size(), 5):
				c[i] = f[i]
		elif a.begins_with("--hour="):
			hour = float(a.trim_prefix("--hour="))
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--radius="):
			radius = float(a.trim_prefix("--radius="))
		elif a.begins_with("--fov="):
			cam.fov = float(a.trim_prefix("--fov="))
		elif a == "--abs":
			absy = true
		elif a.begins_with("--more="):
			# ещё кадры после первого: x,z,h,поворот,наклон[,1 = высота абсолютная];... → out_2.png, out_3.png …
			for part in a.trim_prefix("--more=").split(";", false):
				more.append(part.split_floats(","))
	CityTufts.debug = true
	GameClock.paused = true
	GameClock.minutes = hour * 60.0
	city.view_radius = radius
	var y := c[2] if absy else CityData.height_at(c[0], c[1]) + c[2]
	cam.position = Vector3(c[0], y, c[1])
	cam.rotation = Vector3(deg_to_rad(c[4]), deg_to_rad(c[3]), 0.0)
	cam.make_current()
	# ждём, пока квадраты вокруг построятся
	var t0 := Time.get_ticks_msec()
	while true:
		await get_tree().process_frame
		if city.loaded.size() > 0 and city.queue.is_empty() and city.pending.is_empty():
			break
		if Time.get_ticks_msec() - t0 > 400000:
			break
	for _i in 40:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out)
	print("[view] снимок ", out, " квадратов ", city.loaded.size(), " треуг ", city.tris_total, " за ", (Time.get_ticks_msec() - t0) / 1000.0, " с")
	var k := 2
	for m: PackedFloat64Array in more:
		var my := m[2] if (m.size() > 5 and m[5] > 0.5) else CityData.height_at(m[0], m[1]) + m[2]
		cam.position = Vector3(m[0], my, m[1])
		cam.rotation = Vector3(deg_to_rad(m[4]), deg_to_rad(m[3]), 0.0)
		var t1 := Time.get_ticks_msec()
		for _i in 3:
			await get_tree().process_frame
		while not (city.queue.is_empty() and city.pending.is_empty()):
			await get_tree().process_frame
			if Time.get_ticks_msec() - t1 > 300000:
				break
		for _i in 30:
			await get_tree().process_frame
		var o2 := out.get_basename() + "_%d.png" % k
		get_viewport().get_texture().get_image().save_png(o2)
		print("[view] снимок ", o2)
		k += 1
	get_tree().quit(0)
