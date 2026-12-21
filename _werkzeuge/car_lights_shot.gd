extends Node
## Licht-Fotos eines Autos bei Nacht:  CAR=<id> LIGHT_OUT=/abs/ordner godot --path . res://_werkzeuge/car_lights_shot.tscn --resolution 1280x720
var _b: CarVisualBuilder
var _cam: Camera3D
var _frame := 0
var _shots: Array[Dictionary] = []
var _out := ""


func _ready() -> void:
	_out = OS.get_environment("LIGHT_OUT")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.016, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.10, 0.11, 0.2)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80.0, 80.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.09, 0.09, 0.10)
	gm.roughness = 0.45
	ground.material_override = gm
	add_child(ground)
	MaterialLibrary.current_night_factor = 1.0
	var id := OS.get_environment("CAR")
	GameState.selected_car_id = id
	_b = CarVisualBuilder.new()
	add_child(_b)
	_b.build_car(id, GameState.get_car_config(id), true)
	_b.chassis_root.position.y = 0.35   # wie im Spiel (Radnabe auf Boden)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	_cam.current = true
	add_child(_cam)
	_shots = [
		{"n": "front", "p": Vector3(-3.2, 0.9, -6.2), "l": Vector3(0, 0.55, -1.5)},
		{"n": "frontlow", "p": Vector3(2.2, 0.5, -4.2), "l": Vector3(0, 0.55, -1.8)},
		{"n": "rear", "p": Vector3(3.6, 1.0, 6.4), "l": Vector3(0, 0.55, 1.6)},
		{"n": "side", "p": Vector3(-6.5, 0.45, 0.0), "l": Vector3(0, 0.3, 0)},
		{"n": "under", "p": Vector3(-3.0, 0.25, -3.6), "l": Vector3(0, 0.1, 0)},
	]


func _process(_d: float) -> void:
	_frame += 1
	var idx := _frame / 14
	if idx >= _shots.size():
		get_tree().quit()
		return
	_cam.position = _shots[idx]["p"]
	_cam.look_at(_shots[idx]["l"], Vector3.UP)
	if _frame % 14 == 13:
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_out, OS.get_environment("CAR"), str(_shots[idx]["n"])])
