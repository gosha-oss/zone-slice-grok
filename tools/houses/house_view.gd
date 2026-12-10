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
		elif a.begins_with("--house-lod="):
			city.house_lod = float(a.trim_prefix("--house-lod="))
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
	if "--breakdown" in OS.get_cmdline_user_args():
		_breakdown()
	var rs := RenderingServer
	print("[view] кадр: вызовов отрисовки ", rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		", треугольников ", rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		", объектов ", rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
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
	if "--unload-test" in OS.get_cmdline_user_args():
		# уехать далеко: ближние квадраты выгружаются — трава и растения не должны ломаться
		cam.position += Vector3(1600.0, 0.0, 0.0)
		var t2 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t2 < 8000:
			await get_tree().process_frame
		print("[view] выгрузка: квадратов ", city.loaded.size(), " кусков травы ", (city.get("_lawn") as Array).size())
	get_tree().quit(0)


## Что видно камере: по видам (имя узла или шейдер) — сколько объектов и треугольников в пределах их дальности.
func _breakdown() -> void:
	var cp := cam.global_position
	var fr := cam.get_frustum()
	var tot := {}
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if not (nd is GeometryInstance3D) or not (nd as Node3D).is_visible_in_tree():
			continue
		var gi := nd as GeometryInstance3D
		var aabb := gi.get_aabb()
		var gt := gi.global_transform
		var wa := gt * aabb
		var d := cp.distance_to(wa.get_center())
		if gi.visibility_range_end > 0.0 and d > gi.visibility_range_end + gi.visibility_range_end_margin:
			continue
		if d < gi.visibility_range_begin - gi.visibility_range_begin_margin:
			continue
		var inside := true
		for pl in fr:
			var px := wa.position + Vector3(wa.size.x if pl.normal.x < 0.0 else 0.0, wa.size.y if pl.normal.y < 0.0 else 0.0, wa.size.z if pl.normal.z < 0.0 else 0.0)
			if pl.is_point_over(px):
				inside = false
				break
		if not inside:
			continue
		var key := String(gi.name)
		if key.begins_with("@") or key.length() < 3:
			var mat := gi.material_override
			key = (mat.shader.resource_path.get_file() if mat is ShaderMaterial and (mat as ShaderMaterial).shader else gi.get_class())
		var tris := 0
		var n := 1
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
			var m := (gi as MeshInstance3D).mesh
			for si in m.get_surface_count():
				tris += m.surface_get_array_index_len(si) / 3 if m is ArrayMesh else 0
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh and (gi as MultiMeshInstance3D).multimesh.mesh:
			var mm := (gi as MultiMeshInstance3D).multimesh
			var m2 := mm.mesh
			var per := 0
			for si in m2.get_surface_count():
				per += m2.surface_get_array_index_len(si) / 3 if m2 is ArrayMesh else 0
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			tris = per * cnt
		if not tot.has(key):
			tot[key] = [0, 0]
		tot[key][0] += n
		tot[key][1] += tris
	var keys := tot.keys()
	keys.sort_custom(func(a, b): return tot[a][1] > tot[b][1])
	for k in keys:
		print("[view] видно: %-28s объектов %5d  треуг %9d" % [k, tot[k][0], tot[k][1]])
