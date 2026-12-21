extends Node3D
## Testet Rotationen eines Auto-GLB. ROT="x,y,z" in Grad, CAR=res://...  Aufruf: godot --path . res://_werkzeuge/rot_test.tscn
var _f := 0

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.55, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.9, 0.95)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30.0, 30.0)
	fl.mesh = pm
	add_child(fl)
	# Achsenmarker: rot = +X, gruen = +Y, blau = +Z
	for a in [[Vector3.RIGHT, Color.RED], [Vector3.UP, Color.GREEN], [Vector3.BACK, Color.BLUE]]:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.height = 0.24
		m.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = a[1]
		m.material_override = mat
		m.position = (a[0] as Vector3) * 3.0
		add_child(m)
	var holder := Node3D.new()
	var r := OS.get_environment("ROT").split(",")
	holder.rotation_degrees = Vector3(float(r[0]), float(r[1]), float(r[2]))
	add_child(holder)
	holder.add_child((load(OS.get_environment("CAR")) as PackedScene).instantiate())
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(7.0, 4.0, 7.0), Vector3(0.0, 1.0, 0.0))

func _process(_dt: float) -> void:
	_f += 1
	if _f == 15:
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_werkzeuge/_rot.png"))
		get_tree().quit()
