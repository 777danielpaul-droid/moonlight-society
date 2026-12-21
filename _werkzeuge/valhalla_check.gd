extends Node3D
## Prueft den Valhalla im echten Auto-Builder (mit Autoloads). Start als Szene:
##   VAL_OUT=/abs/ordner godot --path . res://_werkzeuge/valhalla_check.tscn --resolution 1400x800
var _vb: CarVisualBuilder
var _cam: Camera3D
var _frame := 0
var _out := ""
var _shots: Array[Dictionary] = []

func _ready() -> void:
	_out = OS.get_environment("VAL_OUT")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60.0, 60.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.25, 0.27)
	ground.material_override = gm
	ground.position.y = -0.35
	add_child(ground)

	# NPC-Sperre: build_car(..., false) darf den Valhalla nie bauen
	var npc := CarVisualBuilder.new()
	add_child(npc)
	npc.build_car("aston_martin_valhalla", GameState.get_car_config("aston_martin_valhalla"), false)
	print("CHECK NPC-Aufruf baut: ", npc._built_car_id, " (erwartet bmw_m4_redeyes)")
	npc.queue_free()

	GameState.selected_car_id = "aston_martin_valhalla"
	_vb = CarVisualBuilder.new()
	add_child(_vb)
	_vb.build_car("aston_martin_valhalla", GameState.get_car_config("aston_martin_valhalla"), true)
	print("CHECK Raeder: ", _vb.wheel_pivots.size(), " Spinner: ", _vb.wheel_spinners.size(), " Lenkrad-Pivot: ", _vb._native_steering_pivot != null)
	for i in range(_vb.wheel_pivots.size()):
		print("CHECK Rad ", i, " Pivot-Pos ", _vb.wheel_pivots[i].position)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)
	_shots = [
		{"n": "front34", "p": Vector3(-5.5, 1.2, -6.0), "l": Vector3(0, 0.3, 0), "steer": 0.0, "cockpit": false},
		{"n": "side_steer", "p": Vector3(-7.5, 0.7, 0.0), "l": Vector3(0, 0.3, 0), "steer": 0.45, "cockpit": false},
		{"n": "rear34", "p": Vector3(5.5, 1.2, 6.0), "l": Vector3(0, 0.3, 0), "steer": 0.0, "cockpit": false},
		{"n": "cockpit", "p": Vector3.ZERO, "l": Vector3.ZERO, "steer": 0.0, "cockpit": true},
		{"n": "cockpit_steer", "p": Vector3.ZERO, "l": Vector3.ZERO, "steer": 0.5, "cockpit": true},
	]


func _process(_d: float) -> void:
	_frame += 1
	var idx := _frame / 14
	if idx >= _shots.size():
		get_tree().quit()
		return
	var sh: Dictionary = _shots[idx]
	var empty: Array[float] = [0.0, 0.0, 0.0, 0.0]
	_vb.set_cockpit_view(bool(sh["cockpit"]))
	_vb.update_visual_effects(float(sh["steer"]), 0.0, empty, false, false, 0.0, 0.0, 0.0)
	_vb.update_cockpit_live(0.016, float(sh["steer"]), 3000.0, 120.0, 3, 30.0, 1.0, false)
	if bool(sh["cockpit"]):
		var xf := _vb.get_driver_eye_world_transform()
		_cam.global_transform = xf
		_cam.fov = 75.0
	else:
		_cam.fov = 50.0
		_cam.position = sh["p"]
		_cam.look_at(sh["l"], Vector3.UP)
	if _frame % 14 == 13:
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, str(sh["n"])])
