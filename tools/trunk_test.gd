extends Node3D
## Проба коры: 7 стволов разных пород (с побелкой и без) на ровной площадке, снимок в папку.
## godot --path . res://tools/trunk_test.tscn -- --out=/tmp/trunks.png

func _ready() -> void:
	var out := "user://trunks.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var root3 := self
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root3.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root3.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(-0.5, -0.7, -0.6), Vector3.UP)
	var b := ChunkBuilder.new()
	var layers: Array[int] = [CityTex.Z01, CityTex.Z02, CityTex.Z03, CityTex.Z04, CityTex.Z05, CityTex.Z06, CityTex.Z07]
	for i in layers.size():
		var lime: bool = layers[i] != CityTex.Z05 and layers[i] != CityTex.Z06
		b._trunk(Vector3(i * 1.6, 0.0, 0.0), 4.0, 0.2, 0.15, layers[i], 1.0, lime, 1000 + i * 37)
	# земля
	b._mt(255, ChunkBuilder.M_GROUND)
	var g0 := b.v.size()
	for q: Vector3 in [Vector3(-4, 0, -6), Vector3(14, 0, -6), Vector3(14, 0, 6), Vector3(-4, 0, 6)]:
		b.v.push_back(q); b.nrm.push_back(Vector3.UP); b.col.push_back(ChunkBuilder.GROUND_W[5])
	b.idx.append_array(PackedInt32Array([g0, g0 + 1, g0 + 2, g0, g0 + 2, g0 + 3]))
	b._sync()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = b.v
	arr[Mesh.ARRAY_NORMAL] = b.nrm
	arr[Mesh.ARRAY_COLOR] = b.col
	arr[Mesh.ARRAY_TEX_UV] = b.uv
	arr[Mesh.ARRAY_TEX_UV2] = b.uv2
	arr[Mesh.ARRAY_INDEX] = b.idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var streamer: Node = load("res://world/city_streamer.gd").new()
	streamer.set("_decal_mat", StandardMaterial3D.new())
	mi.material_override = streamer.call("_city_material", "res://world/city.gdshader")
	root3.add_child(mi)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.look_at_from_position(Vector3(4.8, 1.5, 5.2), Vector3(4.8, 1.0, 0.0), Vector3.UP)
	cam.current = true
	for i in 12:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	print("trunk_test saved ", out)
	streamer.free()
	get_tree().quit()
