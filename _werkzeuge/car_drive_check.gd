extends Node
## Fahrtest im echten Spiel (Physik auf einer langen Testebene weit unter der Stadt):
##   CAR=<car_id> godot --path . res://_werkzeuge/car_drive_check.tscn --resolution 960x540
## A: Vollgas 45 s (Beschleunigung/Hoechstgeschwindigkeit), B: Kurve bei 200 km/h (Gierrate, Quer-Rutschen),
## C: Handbremsen-Drift bei 120 km/h (maximaler Driftwinkel).
## ACHTUNG: GameState kann waehrend des Tests selbst speichern -> Savegame vorher sichern und danach zurueckspielen.
const PLANE_Y := -1000.0
var _main: Node
var _car: CarController
var _phase := "boot"
var _t := 0.0
var _wait := 0
var _max_kmh := 0.0
var _marks := {}
var _yaw_max := 0.0
var _slip_max := 0.0
var _spd_min := 9999.0
var _drifting_end := false
var _lat_start_speed := 0.0

func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _reset_car() -> void:
	_car.global_position = Vector3(0.0, PLANE_Y + 1.2, 3800.0)
	_car.rotation = Vector3.ZERO
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_t = 0.0

func _process(delta: float) -> void:
	if _phase == "boot":
		_wait += 1
		if _wait < 150 or _main.get("player_car") == null:
			return
		_car = _main.get("player_car")
		var cid := OS.get_environment("CAR")
		GameState.selected_car_id = cid
		_car.apply_game_state_config()
		print("CHECK Auto=", cid, " Vmax=", _car.max_speed_kmh, " accel=", snappedf(_car.accel_rate_base, 0.1), " grip=", snappedf(_car.grip_multiplier, 0.01), " drift=", _car.drift_multiplier, " agility=", _car.agility_mult, " brake=", snappedf(_car.brake_decel_base, 0.1))
		for n in _main.find_children("*", "CanvasLayer", true, false):
			(n as CanvasLayer).visible = false
		var plane := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(400.0, 2.0, 9000.0)
		cs.shape = box
		plane.add_child(cs)
		plane.position = Vector3(0.0, PLANE_Y - 1.0, 0.0)
		add_child(plane)
		_car.controls_enabled = true
		_reset_car()
		Input.action_press("accelerate")
		_phase = "A"
		return
	_t += delta
	var kmh := _car.speed_kmh
	match _phase:
		"A":
			_max_kmh = maxf(_max_kmh, kmh)
			for m in [3, 6, 10, 15, 20, 30, 45]:
				if _t >= m and not _marks.has(m):
					_marks[m] = true
					print("CHECK A t=%ds: %.0f km/h, Strecke %.0f m, Gang %d" % [m, kmh, 3800.0 - _car.global_position.z, _car.current_gear])
			if _t >= 45.0:
				print("CHECK A Max: %.0f km/h" % _max_kmh)
				_reset_car()
				_phase = "B_accel"
		"B_accel":
			_car.linear_velocity = _car.global_transform.basis.z * -minf(kmh + 1.0, 200.0) / 3.6 * 1.0 if _t < 0.05 else _car.linear_velocity
			if kmh >= 200.0:
				Input.action_release("accelerate")
				Input.action_press("steer_left")
				_t = 0.0
				_lat_start_speed = kmh
				_phase = "B_turn"
		"B_turn":
			_yaw_max = maxf(_yaw_max, absf(rad_to_deg(_car.angular_velocity.y)))
			_slip_max = maxf(_slip_max, _car.drift_angle_deg)
			if _t >= 2.0:
				print("CHECK B Kurve bei 200 km/h: max Gierrate %.0f Grad/s, max Rutschwinkel %.1f Grad, Tempo %.0f -> %.0f km/h" % [_yaw_max, _slip_max, _lat_start_speed, kmh])
				Input.action_release("steer_left")
				_reset_car()
				Input.action_press("accelerate")
				_slip_max = 0.0
				_spd_min = 9999.0
				_phase = "C_accel"
		"C_accel":
			if kmh >= 120.0:
				Input.action_press("steer_left")
				Input.action_press("handbrake")
				_t = 0.0
				_lat_start_speed = kmh
				_phase = "C_drift"
		"C_drift":
			if _t > 0.3:
				Input.action_release("handbrake")
			_slip_max = maxf(_slip_max, _car.drift_angle_deg)
			_spd_min = minf(_spd_min, kmh)
			_drifting_end = _car.is_drifting
			if _t >= 2.5:
				print("CHECK C Handbrems-Drift bei 120 km/h: max Driftwinkel %.1f Grad, driftet am Ende: %s, Tempo min %.0f km/h" % [_slip_max, str(_drifting_end), _spd_min])
				Input.action_release("accelerate")
				Input.action_release("steer_left")
				get_tree().quit()
