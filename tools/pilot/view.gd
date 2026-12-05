extends Node3D

## Быстрый просмотр здания пилота без города: камера, солнце, небо → PNG.
var cams := []
var outdir := "/tmp/pv"
var frame := 0
var pilot: Node3D
func _ready():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): outdir = a.substr(6)
		if a.begins_with("--mod="):
			var kv := a.substr(6).split(":")   # mat:param:value
	DirAccess.make_dir_recursive_absolute(outdir)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new(); env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-55, 160, 0); sun.shadow_enabled = true; sun.light_energy = 1.3; add_child(sun)
	pilot = load("res://world/pilot/pilot.gd").new(); add_child(pilot)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(600, 600); g.mesh = pm
	g.position = Vector3(750, CityData.height_at(742.7, -1088.1) - 0.02, -1100); add_child(g)
	var cam := Camera3D.new(); add_child(cam); cam.current = true; cam.fov = 60
	cams = [[Vector3(731.5, 33.4, -1075.3), Vector3(745, 40, -1093)], [Vector3(737, 33.5, -1082), Vector3(744, 38, -1090)], [Vector3(779.5, 33.4, -1039), Vector3(795, 42, -1065)]]
func _process(_d):
	frame += 1
	var k := frame / 40
	if frame % 40 == 1 and k < cams.size():
		var c: Camera3D = get_viewport().get_camera_3d()
		c.global_position = cams[k][0]; c.look_at(cams[k][1])
	if frame % 40 == 39 and k < cams.size():
		get_viewport().get_texture().get_image().save_png(outdir + "/v%d.png" % k)
	if k >= cams.size(): get_tree().quit()
