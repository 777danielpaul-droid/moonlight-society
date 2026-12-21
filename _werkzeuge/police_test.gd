extends Node3D
## Rendert das Polizeiauto nach _werkzeuge/_police.png. Aufruf: godot --path . --resolution 1000x600 res://_werkzeuge/police_test.tscn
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
	add_child(PoliceCar.new())
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(-4.6, 2.2, -5.2), Vector3(0.0, 0.7, 0.0))

func _process(_dt: float) -> void:
	_f += 1
	if _f == 15:
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_werkzeuge/_police.png"))
		get_tree().quit()
