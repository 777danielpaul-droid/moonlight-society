class_name AIRacer
extends CharacterBody3D
## Autonomous AI Street Racer opponent.
## Follows race checkpoints with corner speed modulation, subtle rubberbanding,
## lane offset, and animated wheels/headlights using CarVisualBuilder.

var racer_name: String = "Rival"
var waypoints: Array[Vector3] = []
var total_laps: int = 1
var current_lap: int = 1
var current_wp: int = 0
var finished: bool = false
var racing_enabled: bool = false

var base_max_speed: float = 54.0 # m/s (~195-245 km/h)
var acceleration: float = 18.0
var lane_offset: float = 0.0
var player_ref: CarController

var _speed: float = 0.0
var _wheel_spin: float = 0.0
var _steer_visual: float = 0.0
var _visual: CarVisualBuilder
var _is_drag: bool = false


func setup(
	p_name: String,
	car_id: String,
	paint_key: String,
	rim_key: String,
	ug_key: String,
	wps: Array[Vector3],
	laps: int,
	speed_ms: float,
	offset_x: float,
	is_drag: bool = false
) -> void:
	racer_name = p_name
	waypoints = wps
	total_laps = laps
	base_max_speed = speed_ms
	lane_offset = offset_x
	_is_drag = is_drag
	current_lap = 1
	current_wp = 0
	finished = false
	_speed = 0.0

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 1.15, 4.4)
	col.shape = box
	col.position = Vector3(0.0, 0.65, 0.0)
	add_child(col)

	_visual = CarVisualBuilder.new()
	add_child(_visual)
	var cfg := {
		"paint": paint_key,
		"rim_style": "y_spoke",
		"rim_color": rim_key,
		"underglow": ug_key,
		"spoiler": "swan_neck",
		"bodykit": "lbwk_widebody",
		"ride_height": "slammed",
	}
	_visual.build_car(car_id, cfg, false)


func get_progress_score() -> float:
	if waypoints.is_empty():
		return 0.0
	var wp_idx := mini(current_wp, waypoints.size() - 1)
	var dist := global_position.distance_to(waypoints[wp_idx])
	return float((current_lap - 1) * waypoints.size() + current_wp) * 1000.0 - dist


func _physics_process(delta: float) -> void:
	if not racing_enabled or finished or waypoints.is_empty():
		_speed = move_toward(_speed, 0.0, delta * 24.0)
		velocity = -global_transform.basis.z * _speed
		velocity.y = -6.0
		move_and_slide()
		return

	var target := waypoints[current_wp]
	var to_target := target - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	if dist < 18.0:
		current_wp += 1
		if current_wp >= waypoints.size():
			if current_lap < total_laps:
				current_lap += 1
				current_wp = 0
			else:
				finished = true
				return
		target = waypoints[current_wp]
		to_target = target - global_position
		to_target.y = 0.0
		dist = to_target.length()

	# Offset slightly so AI cars don't stack identically
	var desired_dir := to_target.normalized() if dist > 0.1 else -global_transform.basis.z
	var side_vec := desired_dir.cross(Vector3.UP).normalized()
	var aim_pos := target + side_vec * lane_offset
	var aim_dir := (aim_pos - global_position)
	aim_dir.y = 0.0
	if aim_dir.length() > 0.1:
		aim_dir = aim_dir.normalized()

	var current_fwd := -global_transform.basis.z
	current_fwd.y = 0.0
	current_fwd = current_fwd.normalized()

	var cross_y := current_fwd.cross(aim_dir).y
	var dot_val := clampf(current_fwd.dot(aim_dir), -1.0, 1.0)
	var angle_err := atan2(cross_y, dot_val)

	# Smooth steering
	var turn_rate := clampf(angle_err * 3.8, -2.6, 2.6)
	rotation.y += turn_rate * delta
	_steer_visual = lerpf(_steer_visual, clampf(angle_err, -0.45, 0.45), delta * 10.0)

	# Slow down smoothly for sharp corners
	var corner_factor := clampf(1.0 - absf(angle_err) * 0.55, 0.42, 1.0)
	var target_spd := base_max_speed * corner_factor

	# Subtle competitive rubberbanding (disabled in pure drag duels)
	if player_ref and not _is_drag:
		var player_spd := player_ref.speed_kmh / 3.6
		var d_player := global_position.distance_to(player_ref.global_position)
		if d_player > 75.0:
			target_spd = lerpf(target_spd, clampf(player_spd * 1.05, 36.0, 74.0), 0.35)

	var accel_rate := acceleration * (1.35 if _is_drag else 1.0)
	if _speed < target_spd:
		_speed = minf(target_spd, _speed + accel_rate * delta)
	else:
		_speed = maxf(target_spd, _speed - 28.0 * delta)

	var fwd := -global_transform.basis.z
	velocity = fwd * _speed
	velocity.y = -9.8 if not is_on_floor() else -1.5
	move_and_slide()

	_wheel_spin -= (_speed * delta) / 0.35
	if _visual:
		_visual.update_visual_effects(
			_steer_visual,
			_wheel_spin,
			[0.0, 0.0, 0.0, 0.0],
			_speed > target_spd + 4.0,
			_is_drag and _speed > 38.0,
			0.015,
			clampf(-turn_rate * 0.03, -0.06, 0.06),
			-0.06
		)
