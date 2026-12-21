extends SceneTree
## Misst 3D-Skalierung (Bilinear / FSR 1 / FSR 2) mit eingefrorener Kamera und speichert Screenshots.
## Aufruf: FSR_OUT=/pfad godot --path . -s _werkzeuge/bench_fsr.gd --resolution 1600x900

const WARM := 70
const SAMPLE := 120

var _main: Node
var _cam: Camera3D
var _cam_xf: Transform3D
var _boot := 0
var _vi := -1
var _frame := 0
var _acc := 0.0
var _n := 0
var _out := ""
var _variants: Array[Dictionary] = []


func _initialize() -> void:
	_out = OS.get_environment("FSR_OUT")
	if _out == "":
		_out = "/tmp/fsr"
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _apply(v: Dictionary) -> void:
	var vp := root.get_viewport()
	vp.scaling_3d_mode = v["mode"]
	vp.scaling_3d_scale = v["scale"]


func _process(delta: float) -> bool:
	_boot += 1
	if _boot == 300:
		var ec := _main.get_node("EnvironmentController")
		ec.dynamic_time_enabled = false
		ec.dynamic_weather_enabled = false
		ec.set_time_of_day(20.0)
		_cam = root.get_viewport().get_camera_3d()
		_cam.set_process(false)
		_cam.set_physics_process(false)
		_cam_xf = _cam.global_transform
	if _boot < 360:
		if _cam:
			_cam.global_transform = _cam_xf
		return false
	if _vi == -1:
		_variants = [
			{"name": "native", "mode": Viewport.SCALING_3D_MODE_BILINEAR, "scale": 1.0},
			{"name": "bilinear_85", "mode": Viewport.SCALING_3D_MODE_BILINEAR, "scale": 0.85},
			{"name": "fsr1_85", "mode": Viewport.SCALING_3D_MODE_FSR, "scale": 0.85},
			{"name": "fsr1_77", "mode": Viewport.SCALING_3D_MODE_FSR, "scale": 0.77},
			{"name": "fsr2_85", "mode": Viewport.SCALING_3D_MODE_FSR2, "scale": 0.85},
			{"name": "fsr2_67", "mode": Viewport.SCALING_3D_MODE_FSR2, "scale": 0.67},
			{"name": "native_wiederholung", "mode": Viewport.SCALING_3D_MODE_BILINEAR, "scale": 1.0},
		]
		_vi = 0
		_apply(_variants[0])
		_frame = 0
		return false
	_cam.global_transform = _cam_xf
	_frame += 1
	if _frame > WARM:
		_acc += delta
		_n += 1
	if _frame >= WARM + SAMPLE:
		var avg := _acc / _n
		var name: String = _variants[_vi]["name"]
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, name])
		print("FSR %-22s avg_ms=%6.2f fps=%5.1f" % [name, avg * 1000.0, 1.0 / avg])
		_vi += 1
		if _vi >= _variants.size():
			quit()
			return true
		_apply(_variants[_vi])
		_frame = 0
		_acc = 0.0
		_n = 0
	return false
