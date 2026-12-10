extends Node
## Проверка конструктора домов без окна: собирает квадраты в круге домов, печатает время и треугольники.
## godot --headless --path . res://tools/houses/bench.tscn [-- --one]

var _done := false

func _process(_d: float) -> void:
	if _done:
		return
	_done = true
	var cd := get_node_or_null("/root/CityData")
	if cd == null or not cd.ok:
		print("[bench] нет CityData")
		get_tree().quit(1)
		return
	var one := "--one" in OS.get_cmdline_user_args()
	ChunkBuilder.prof = "--prof" in OS.get_cmdline_user_args()
	var c0: Vector2i = cd.chunk_of(Vector3(HouseBuilder.CENTER.x, 0, HouseBuilder.CENTER.y))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--probe="):
			var f := a.trim_prefix("--probe=").split_floats(",")
			HouseBuilder.debug_at = Vector2(f[0], f[1])
			ChunkBuilder.debug_xz = Vector2(f[0], f[1])
			c0 = cd.chunk_of(Vector3(f[0], 0, f[1]))
			one = true
	var tot_ms := 0.0
	var tot := {"house_shell": 0, "house_near": 0, "house_mid": 0, "house_glass": 0, "house_box": 0}
	var nh := 0
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var c := c0 + Vector2i(dx, dz)
			if one and c != c0:
				continue
			if not cd.chunk_valid(c):
				continue
			var t0 := Time.get_ticks_usec()
			var res := ChunkBuilder.build(c, false)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			tot_ms += ms
			var line := "[bench] %s %.0f мс домов %d трава кусков %d" % [str(c), ms, int(res.get("houses", 0)), (res.get("lawn", []) as Array).size()]
			nh += int(res.get("houses", 0))
			for key: String in tot:
				var ti := 0
				for cell: Dictionary in res.get("house_cells", []):
					var m: ArrayMesh = cell.get(key)
					if m:
						ti += m.surface_get_array_index_len(0) / 3
				tot[key] += ti
				line += " %s %d" % [key.trim_prefix("house_"), ti]
			print(line)
	print("[bench] всего %.0f мс, домов %d, треугольники %s" % [tot_ms, nh, str(tot)])
	get_tree().quit(0)
