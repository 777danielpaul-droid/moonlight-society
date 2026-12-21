extends SceneTree
## Vorschau einer Auto-GLB: GLB=res://x.glb CAR_OUT=/abs/ordner [DOORS=ident] [SCALE=100] [YAW=180]
##   godot --path . -s _werkzeuge/car_preview.gd --resolution 1400x800
var _frame := 0
var _cam: Camera3D
var _out := ""
var _shots: Array[Dictionary] = []

func _initialize() -> void:
	_out = OS.get_environment("CAR_OUT")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60.0, 60.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.25, 0.27)
	ground.material_override = gm
	root.add_child(ground)

	var holder := Node3D.new()
	var sc := float(OS.get_environment("SCALE")) if OS.get_environment("SCALE") != "" else 100.0
	holder.scale = Vector3(sc, sc, sc)
	holder.rotation_degrees.y = float(OS.get_environment("YAW")) if OS.get_environment("YAW") != "" else 180.0
	root.add_child(holder)
	var model := (load(OS.get_environment("GLB")) as PackedScene).instantiate()
	holder.add_child(model)
	if OS.get_environment("DOORS") == "ident":
		for g in ["group2", "group3"]:
			var gn := model.find_child(g, true, false) as Node3D
			if gn:
				gn.transform = Transform3D.IDENTITY
	_cam = Camera3D.new()
	_cam.fov = 50.0
	root.add_child(_cam)
	_shots = [
		{"n": "front34", "p": Vector3(-5.5, 1.8, -6.0), "l": Vector3(0, 0.6, 0)},
		{"n": "side", "p": Vector3(-8.0, 1.0, 0.0), "l": Vector3(0, 0.6, 0)},
		{"n": "rear34", "p": Vector3(5.5, 1.8, 6.0), "l": Vector3(0, 0.6, 0)},
		{"n": "top", "p": Vector3(0.1, 9.0, 0.1), "l": Vector3(0, 0, 0)},
	]

func _process(_d: float) -> bool:
	_frame += 1
	var idx := _frame / 12
	if idx >= _shots.size():
		quit()
		return true
	_cam.position = _shots[idx]["p"]
	_cam.look_at(_shots[idx]["l"], Vector3.UP)
	if _frame % 12 == 11:
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, str(_shots[idx]["n"])])
	return false
