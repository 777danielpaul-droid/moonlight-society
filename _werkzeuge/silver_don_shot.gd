extends Node3D
## Macht Screenshots von silver_don.glb im ECHTEN Godot-Renderer (mit Import-Einstellungen, LODs, Materialien).
## Aufruf: godot --path . res://_werkzeuge/silver_don_shot.tscn -- glb=res://... out=/pfad/prefix
## Erzeugt <out>_front_nah.png (0,8 m), <out>_34_nah.png, <out>_front_3m.png (3 m, Kopf-Ausschnitt gross), <out>_front_6m.png

var glb := "res://assets/models/special/silver_don.glb"
var out := "/tmp/don_shot"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("glb="):
			glb = a.substr(4)
		elif a.begins_with("out="):
			out = a.substr(4)
	get_window().size = Vector2i(900, 900)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.10, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.80, 0.90)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-25, 35, 0)
	key.light_energy = 1.6
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.55
	add_child(fill)

	var ps := load(glb) as PackedScene
	var inst := ps.instantiate()
	add_child(inst)
	var cam := Camera3D.new()
	cam.current = true
	add_child(cam)

	# [Name, Abstand, Yaw (Grad), Blickhoehe, FOV]
	var shots := [
		["front_nah", 0.8, 0.0, 1.70, 30.0],
		["34_nah", 0.8, 35.0, 1.70, 30.0],
		["front_3m", 3.0, 0.0, 1.70, 8.0],      # 3 m Abstand, stark herangezoomt: zeigt die Detailstufe (LOD) wie im Spiel
		["front_6m", 6.0, 0.0, 1.70, 4.0],
	]
	await get_tree().process_frame
	await get_tree().process_frame
	for s in shots:
		var yaw := deg_to_rad(float(s[2]))
		cam.fov = float(s[4])
		cam.position = Vector3(sin(yaw) * float(s[1]), float(s[3]), cos(yaw) * float(s[1]))
		cam.look_at(Vector3(0, float(s[3]) - 0.01, 0), Vector3.UP)
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%s.png" % [out, s[0]])
	get_tree().quit()
