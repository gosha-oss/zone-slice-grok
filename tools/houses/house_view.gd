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
	get_tree().quit(0)
