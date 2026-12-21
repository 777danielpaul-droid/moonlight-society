extends SceneTree
## Screenshots der ECHTEN Stadt inkl. Landschafts-Ring (ohne Autoloads/HUD).
## Aufruf (mit Fenster): SHOT_OUT=/abs/ordner godot --path . -s _werkzeuge/game_shots.gd --resolution 1600x900

var _cam: Camera3D
var _shots: Array[Dictionary] = []
var _frame := 0
var _out := ""
var _log: PackedStringArray = []
var _city: CityBuilder


func _initialize() -> void:
	_out = OS.get_environment("SHOT_OUT")
	if _out == "":
		_out = "/tmp"
	_run()


func _run() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.45, 0.80)
	sky_mat.sky_horizon_color = Color(0.70, 0.78, 0.88)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.86)
	env.fog_density = 0.0006
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -50.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 450.0
	root.add_child(sun)

	var t0 := Time.get_ticks_msec()
	_city = CityBuilder.new()
	_city.name = "CityBuilder"
	root.add_child(_city)
	_city.build_city()
	_log.append("build_city: %d ms, TerrainRing.available=%s" % [Time.get_ticks_msec() - t0, str(TerrainRing.available())])

	_cam = Camera3D.new()
	_cam.far = 4000.0
	_cam.fov = 65.0
	root.add_child(_cam)

	var tracks: Array = []
	var jf := FileAccess.open("res://terrain_data/tracks.json", FileAccess.READ)
	if jf != null:
		tracks = JSON.parse_string(jf.get_as_text())
	var gy := func(x: float, z: float) -> float: return TerrainRing.height_at(x, z)
	_shots = []
	if tracks.size() >= 4:
		# Fahrersicht auf einem Feldweg (Rundkurs Ost/West der Nordtasche, dann Suedtasche)
		for ti in [0, 3]:
			var tr: Array = tracks[ti]
			var i0 := int(tr.size() * 0.35)
			var a: Array = tr[i0]
			var b: Array = tr[i0 + 3]
			_shots.append({"name": "weg_%d" % ti, "pos": Vector3(a[0], a[1] + 1.6, a[2]), "look": Vector3(b[0], b[1] + 1.6, b[2]), "fov": 70.0})
	if tracks.size() >= 7:
		var tr2: Array = tracks[4]
		var a2: Array = tr2[int(tr2.size() * 0.6)]
		var b2: Array = tr2[int(tr2.size() * 0.6) + 3]
		_shots.append({"name": "stichweg", "pos": Vector3(a2[0], a2[1] + 1.8, a2[2]), "look": Vector3(b2[0], b2[1] + 1.8, b2[2]), "fov": 70.0})
	_shots.append({"name": "landstrasse", "pos": Vector3(30.0, 3.0, 260.0), "look": Vector3(60.0, 14.0, 520.0), "fov": 70.0})
	_shots.append({"name": "uebersicht", "pos": Vector3(-420.0, 330.0, 150.0), "look": Vector3(0.0, 0.0, 700.0), "fov": 70.0})
	_shots.append({"name": "altstadt_west", "pos": Vector3(-250.0, 30.0, -20.0), "look": Vector3(-640.0, 40.0, -60.0), "fov": 70.0})
	_shots.append({"name": "suedstadt_rand", "pos": Vector3(0.0, 8.0, 1150.0), "look": Vector3(0.0, 20.0, 1500.0), "fov": 70.0})


func _process(_delta: float) -> bool:
	if _cam == null:
		return false
	_frame += 1
	var warm := 40
	var step := 40
	if _frame < warm:
		return false
	var idx := (_frame - warm) / step
	if idx >= _shots.size():
		var ri := RenderingServer.get_rendering_info
		_log.append("Draw-Calls: %d, Objekte: %d, Primitive: %d, FPS: %d" % [
			ri.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			ri.call(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			ri.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			int(Engine.get_frames_per_second())])
		var f := FileAccess.open(_out + "/game_shots_log.txt", FileAccess.WRITE)
		f.store_string("\n".join(_log))
		f.close()
		print("\n".join(_log))
		quit()
		return true
	var sh: Dictionary = _shots[idx]
	_cam.fov = float(sh.get("fov", 65.0))
	_cam.position = sh["pos"]
	_cam.look_at(sh["look"], Vector3.UP)
	if (_frame - warm) % step == step - 1:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/game_%s.png" % [_out, str(sh["name"])])
	return false
