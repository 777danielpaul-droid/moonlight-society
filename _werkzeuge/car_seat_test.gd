extends Node3D
## Sitz-Test: Gruppenautos mit Fahrer + Beifahrer, Screenshots nach _werkzeuge/_seat_*.png
## Aufruf: godot --path . --resolution 1500x700 res://_werkzeuge/car_seat_test.tscn
## Umgebung: SEAT_CAM="x,y,z,tx,ty,tz"  SEAT_DY / SEAT_DZ (Feintuning der Sitzhoehe/-tiefe, Meter)

const CARS := [["bmw_m4_redeyes", "midnight_blue"], ["peugeot_106_rallye", "midnight_blue"], ["peugeot_106_rallye", "cyber_pink"]]
var _frame := 0
var _cam: Camera3D
var _seated: Array = []   # [actor, car, passenger]


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.55, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.9, 0.95)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40.0, 20.0)
	floor_mi.mesh = pm
	add_child(floor_mi)
	var defs := {}
	for d in NPCDatabase.get_all_citizens():
		defs[str(d["id"])] = d
	var drivers := ["tarik_mechanic", "kenji_racer", "lena_enthusiast"]
	var pass_ids := ["marco_dealer", "viktor_trader", "chloe_tourist"]
	var x := -5.0
	for i in CARS.size():
		var car := GroupCar.new()
		car.setup(CARS[i][0], CARS[i][1])
		add_child(car)
		car.place(Vector3(x, 0.0, 0.0), 0.0, 0.0)
		for p in 2:
			var id: String = drivers[i] if p == 0 else pass_ids[i]
			var a := LivingNPCActor.new()
			add_child(a)
			a.setup(defs[id], Vector3(x, 0, 0), false, "test")
			a.ctrl_active = true
			a.ctrl_pose = VrmRig.POSE_DRIVE if p == 0 else VrmRig.POSE_SIT
			a.set_body_enabled(false)
			a.set_tag_visible(false)
			_seated.append([a, car, p == 1, float(defs[id].get("model_height", 1.72))])
		x += 5.0
	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	var cs := OS.get_environment("SEAT_CAM")
	var c := (cs if cs != "" else "0,6,9,0,0.8,0").split(",")
	_cam.position = Vector3(float(c[0]), float(c[1]), float(c[2]))
	_cam.look_at_from_position(_cam.position, Vector3(float(c[3]), float(c[4]), float(c[5])))


func _process(_dt: float) -> void:
	_frame += 1
	var dy := float(OS.get_environment("SEAT_DY")) if OS.get_environment("SEAT_DY") != "" else 0.0
	var dz := float(OS.get_environment("SEAT_DZ")) if OS.get_environment("SEAT_DZ") != "" else 0.0
	for s in _seated:
		var a: LivingNPCActor = s[0]
		var car: GroupCar = s[1]
		var local := Transform3D(Basis(Vector3.UP, PI), GroupCar.seat_local(bool(s[2]), float(s[3]), car.car_id) + Vector3(0.0, dy, dz))
		a.global_transform = car.chassis().global_transform * local
		a.update_actor(1.0 / 60.0, Vector3(0.0, 0.0, 500.0))
	if _frame == 12:
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://_werkzeuge/_seat_a.png"))
		print("shot")
		get_tree().quit()
