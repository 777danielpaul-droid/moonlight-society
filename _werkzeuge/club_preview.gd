extends SceneTree
## Vorschau-Werkzeug: baut nur den Nightclub in eine kleine Nachtszene und speichert Screenshots.
## Aufruf (mit Fenster, nicht headless):
##   CLUB_OUT=/pfad/ordner godot --path . -s _werkzeuge/club_preview.gd --resolution 1400x800

var _frame := 0
var _shots: Array[Dictionary] = []
var _cam: Camera3D
var _out := ""


func _initialize() -> void:
	_out = OS.get_environment("CLUB_OUT")
	if _out == "":
		_out = "/tmp"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.28, 0.40)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.6, 0.7, 1.0)
	moon.light_energy = 0.9
	moon.rotation_degrees = Vector3(-35.0, 140.0, 0.0)
	moon.shadow_enabled = true
	root.add_child(moon)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400.0, 400.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.12, 0.13, 0.12)
	gm.roughness = 0.9
	ground.material_override = gm
	root.add_child(ground)

	var club := Nightclub.new()
	root.add_child(club)
	club.build_nightclub(Vector3.ZERO, 0.0)

	_cam = Camera3D.new()
	_cam.fov = 60.0
	root.add_child(_cam)

	# Kamera-Positionen im Node-Koordinatensystem des Clubs (Front = +Z)
	_shots = [
		{"name": "front", "pos": Vector3(1.0, 3.2, 44.0), "look": Vector3(1.0, 5.5, 0.0)},
		{"name": "front_high", "pos": Vector3(-24.0, 14.0, 40.0), "look": Vector3(0.0, 5.0, 0.0)},
		{"name": "side_back", "pos": Vector3(46.0, 10.0, -34.0), "look": Vector3(0.0, 4.0, 0.0)},
		{"name": "entrance", "pos": Vector3(6.5, 1.9, 36.0), "look": Vector3(6.0, 2.4, 20.0)},
		{"name": "foyer", "pos": Vector3(6.0, 2.2, 28.0), "look": Vector3(10.0, 1.8, 12.0)},
	]


func _process(_delta: float) -> bool:
	_frame += 1
	var step := 12
	var idx := _frame / step
	if idx >= _shots.size():
		quit()
		return true
	var sh: Dictionary = _shots[idx]
	_cam.position = sh["pos"]
	_cam.look_at(sh["look"], Vector3.UP)
	if _frame % step == step - 1:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/club_%s.png" % [_out, str(sh["name"])])
	return false
