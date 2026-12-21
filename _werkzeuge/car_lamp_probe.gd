extends Node
## Orthografische Front-/Heck-Ansicht (Lichter aus) zum Ablesen der Lampenpositionen:
##   CAR=<id> PROBE_OUT=/abs/ordner godot --path . res://_werkzeuge/car_lamp_probe.tscn --resolution 1280x720
## Bildmitte = x 0 / y 0.8, 240 px pro Meter (Ortho-Hoehe 3 m).
var _b: CarVisualBuilder
var _cam: Camera3D
var _frame := 0
var _shots: Array[Dictionary] = []
var _out := ""


func _ready() -> void:
	_out = OS.get_environment("PROBE_OUT")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.55, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	sun.light_energy = 1.2
	add_child(sun)
	var id := OS.get_environment("CAR")
	GameState.selected_car_id = id
	_b = CarVisualBuilder.new()
	add_child(_b)
	_b.build_car(id, GameState.get_car_config(id), true)
	for sp in _b.headlight_spots:
		sp.visible = false
	for h in _b._headlight_halos:
		h.visible = false
	for bm in _b._headlight_beams:
		bm.visible = false
	for bar in _b._underglow_bars:
		bar.visible = false
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 3.0
	_cam.near = 0.1
	_cam.far = 60.0
	_cam.current = true
	add_child(_cam)
	_shots = [
		{"n": "front", "p": Vector3(0, 0.8, -20.0), "l": Vector3(0, 0.8, 0)},
		{"n": "rear", "p": Vector3(0, 0.8, 20.0), "l": Vector3(0, 0.8, 0)},
		{"n": "side", "p": Vector3(-20.0, 0.8, 0), "l": Vector3(0, 0.8, 0)},
	]


func _process(_d: float) -> void:
	_frame += 1
	var idx := (_frame - 40) / 6
	if _frame < 40:
		return
	if idx >= _shots.size():
		get_tree().quit()
		return
	_cam.position = _shots[idx]["p"]
	_cam.look_at(_shots[idx]["l"], Vector3.UP)
	if (_frame - 40) % 6 == 5:
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_out, OS.get_environment("CAR"), str(_shots[idx]["n"])])
