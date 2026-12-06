extends Node3D
## Просмотр дерева без города: --tree=путь.glb (грузится напрямую, без импорта), --out=папка.
## Кадры: сбоку с 9 м на уровне глаз, снизу от ствола, вблизи крона, сверху наискось, против солнца.
var outdir := "/tmp/tv"
var tree_path := ""
var frame := 0
var cams := []
var trees_n := 1

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): outdir = a.substr(6)
		if a.begins_with("--tree="): tree_path = a.substr(7)
		if a.begins_with("--n="): trees_n = int(a.substr(4))
	DirAccess.make_dir_recursive_absolute(outdir)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.52, 0.82); sm.sky_horizon_color = Color(0.72, 0.80, 0.88)
	sky.sky_material = sm; env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 145, 0); sun.shadow_enabled = true
	sun.light_energy = 1.4; sun.directional_shadow_max_distance = 60.0; add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(200, 200); g.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.30, 0.36, 0.20); gm.roughness = 1.0; g.material_override = gm
	add_child(g)
	var leaf := ShaderMaterial.new(); leaf.shader = load("res://world/trees/tree_leaves.gdshader")
	leaf.set_shader_parameter("atlas", load("res://textures/pilot/leaf_linden_atlas.png"))
	leaf.set_shader_parameter("tint", Vector3(0.86, 0.94, 0.66))
	var bark := ShaderMaterial.new(); bark.shader = load("res://world/trees/tree_bark.gdshader")
	bark.set_shader_parameter("bark_alb", load("res://textures/pilot/bark_linden_alb.jpg"))
	bark.set_shader_parameter("bark_nrm", load("res://textures/pilot/bark_linden_nrm.png"))
	bark.set_shader_parameter("tint", Vector3(0.86, 0.76, 0.64))
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(tree_path, st) != OK:
		push_error("нет дерева " + tree_path); get_tree().quit(1); return
	for k in trees_n:
		var t := doc.generate_scene(st) as Node3D
		t.position = Vector3(float(k) * 6.5, 0, float(k % 2) * 3.0)
		t.rotation.y = float(k) * 2.1
		add_child(t)
		for mi: MeshInstance3D in t.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(si)
				var nm := m.resource_name if m else ""
				mi.set_surface_override_material(si, leaf if nm.begins_with("tree_leaf") else bark)
	var cam := Camera3D.new(); add_child(cam); cam.current = true; cam.fov = 60
	cams = [[Vector3(0, 1.7, 10.0), Vector3(0, 3.6, 0)], [Vector3(1.6, 1.5, 1.2), Vector3(0, 4.5, 0)],
		[Vector3(2.2, 3.4, 2.4), Vector3(0, 3.8, 0)], [Vector3(9, 9, 9), Vector3(0, 3.2, 0)], [Vector3(-7, 1.7, -7.5), Vector3(0, 3.6, 0)]]
func _process(_d: float) -> void:
	frame += 1
	var k := frame / 30
	if frame % 30 == 1 and k < cams.size():
		var c: Camera3D = get_viewport().get_camera_3d()
		c.global_position = cams[k][0]; c.look_at(cams[k][1])
	if frame % 30 == 29 and k < cams.size():
		get_viewport().get_texture().get_image().save_png(outdir + "/t%d.png" % k)
	if k >= cams.size(): get_tree().quit()
