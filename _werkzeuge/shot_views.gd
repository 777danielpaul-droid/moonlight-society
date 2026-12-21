extends SceneTree
## Screenshots von festen Kamerapositionen der Hauptszene.
## Aufruf: SHOT_OUT=/pfad SHOT_HOUR=22 godot --path . -s _werkzeuge/shot_views.gd --resolution 1400x800
## Ansichten unten in VIEWS: [name, Position, Blickziel]

const VIEWS := [
	["sued", Vector3(0, 14, 2250), Vector3(0, 45, 2540)],
	["ost", Vector3(560, 14, 1700), Vector3(760, 40, 1700)],
	["west", Vector3(-560, 14, 1700), Vector3(-760, 40, 1700)],
	["stadtrand_blick", Vector3(0, 40, 1980), Vector3(0, 40, 2400)],
]

var _main: Node
var _cam: Camera3D
var _boot := 0
var _vi := 0
var _wait := 0
var _out := ""


func _initialize() -> void:
	_out = OS.get_environment("SHOT_OUT")
	if _out == "":
		_out = "/tmp/shots"
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(_d: float) -> bool:
	_boot += 1
	if _boot == 300:
		var ec := _main.get_node("EnvironmentController")
		ec.dynamic_time_enabled = false
		ec.dynamic_weather_enabled = false
		var h := OS.get_environment("SHOT_HOUR")
		ec.set_time_of_day(float(h) if h != "" else 22.0)
		_cam = root.get_viewport().get_camera_3d()
		_cam.set_process(false)
		_cam.set_physics_process(false)
		_cam.far = 4000.0
	if _boot < 300:
		return false
	var v: Array = VIEWS[_vi]
	_cam.global_position = v[1]
	_cam.look_at(v[2], Vector3.UP)
	_wait += 1
	if _wait == 90:
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, v[0]])
		print("SHOT ", v[0])
		_vi += 1
		_wait = 0
		if _vi >= VIEWS.size():
			quit()
			return true
	return false
