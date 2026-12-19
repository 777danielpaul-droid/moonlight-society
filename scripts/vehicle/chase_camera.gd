class_name ChaseCamera
extends Camera3D
## Silky-smooth, judder-free 3rd-person streetracing chase camera for Moonlight Society.
## Runs in _physics_process in exact phase lock with RigidBody3D + Godot 4 physics_interpolation
## so there is ZERO frame-pacing stutter or back-and-forth shaking at any refresh rate (60/120Hz)!

enum CameraMode {
	CHASE_DYNAMIC = 0,
	CHASE_FAR = 1,
	COCKPIT = 2,
	HOOD_CAM = 3,
	CINEMATIC = 4,
}

const MODE_NAMES: Array[String] = [
	"Dynamic Chase",
	"Far Chase",
	"Cockpit (Fahrersicht)",
	"Hood Cam",
	"Cinematic",
]

var target_car: CarController
var on_foot_target: Node3D
var on_foot_mode: bool = false
var on_foot_first_person: bool = false
var current_mode: int = CameraMode.CHASE_DYNAMIC
var orbit_mode: bool = false
var inspect_mode: bool = false
var orbit_distance: float = 5.4
var orbit_height: float = 1.60
var orbit_angle: float = 0.65
var orbit_speed: float = 0.28
var orbit_focus_offset: Vector3 = Vector3(0.0, 0.62, 0.0)

# Live Driving Inspect Mode orbit parameters (freely controlled via mouse drag + scroll wheel)
var _inspect_yaw: float = 0.72
var _inspect_pitch: float = 0.24
var _inspect_dist: float = 4.6
var _inspect_target_yaw: float = 0.72
var _inspect_target_pitch: float = 0.24
var _inspect_target_dist: float = 4.6
var _mouse_dragging: bool = false

# On-Foot 3rd-person orbit camera state
var _foot_yaw: float = 0.0
var _foot_pitch: float = 0.22
var _foot_dist: float = 3.6
var _foot_target_yaw: float = 0.0
var _foot_target_pitch: float = 0.22
var _foot_target_dist: float = 3.6
var _impact_shake: float = 0.0

var _current_pos: Vector3 = Vector3.ZERO
var _current_look: Vector3 = Vector3.ZERO
var _smooth_back: Vector3 = Vector3(0.0, 0.0, 1.0)
var _drift_swing: float = 0.0
var _cinematic_time: float = 0.0
var _cockpit_look_yaw: float = 0.0
var _cockpit_head_z: float = 0.0
var _cockpit_head_roll: float = 0.0
var _smooth_accel_g: float = 0.0
var _prev_fwd_spd: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	fov = 58.0
	near = 0.40
	far = 920.0
	current = true


func _sync_cockpit_visibility() -> void:
	var want_cockpit := (current_mode == CameraMode.COCKPIT) and (not orbit_mode) and (not inspect_mode) and (not on_foot_mode)
	near = 0.05 if (want_cockpit or (on_foot_mode and on_foot_first_person)) else (0.18 if on_foot_mode else 0.45)
	if target_car and target_car.visual_builder:
		target_car.visual_builder.set_cockpit_view(want_cockpit)
	if on_foot_target and on_foot_target.has_method("set_first_person_hidden"):
		on_foot_target.call("set_first_person_hidden", on_foot_mode and on_foot_first_person)


func toggle_on_foot_first_person() -> bool:
	on_foot_first_person = not on_foot_first_person
	if on_foot_first_person:
		_foot_target_pitch = clampf(_foot_target_pitch, -1.25, 1.25)
	else:
		_foot_target_pitch = clampf(_foot_target_pitch, -0.22, 0.95)
	_sync_cockpit_visibility()
	return on_foot_first_person


func add_impact_shake(intensity: float) -> void:
	_impact_shake = maxf(_impact_shake, clampf(intensity, 0.0, 1.0))


func set_on_foot_mode(enabled: bool, target: Node3D = null, initial_yaw: float = 0.0) -> void:
	on_foot_mode = enabled
	on_foot_target = target
	_mouse_dragging = false
	if enabled:
		inspect_mode = false
		_foot_target_yaw = initial_yaw
		_foot_yaw = initial_yaw
		_foot_target_pitch = 0.20
		_foot_pitch = 0.20
		_foot_target_dist = 3.6
		_foot_dist = 3.6
		if target:
			var focus := target.global_position + Vector3(0.0, 1.48, 0.0)
			var horiz := cos(_foot_pitch) * _foot_dist
			_current_pos = focus + Vector3(sin(_foot_yaw) * horiz, sin(_foot_pitch) * _foot_dist, cos(_foot_yaw) * horiz)
			_current_look = focus
			global_position = _current_pos
			look_at(_current_look, Vector3.UP)
			reset_physics_interpolation()
	else:
		snap_to_target()
	_sync_cockpit_visibility()


func get_foot_camera_yaw() -> float:
	return _foot_yaw


func cycle_mode() -> String:
	inspect_mode = false
	current_mode = (current_mode + 1) % MODE_NAMES.size()
	_sync_cockpit_visibility()
	return MODE_NAMES[current_mode]


func toggle_inspect_mode() -> bool:
	inspect_mode = not inspect_mode
	if inspect_mode:
		# Start at a flattering front-3/4 angle so you immediately see the whole Ferrari F8!
		_inspect_target_yaw = 0.72
		_inspect_target_pitch = 0.22
		_inspect_target_dist = 4.5
		_inspect_yaw = _inspect_target_yaw
		_inspect_pitch = _inspect_target_pitch
		_inspect_dist = _inspect_target_dist
		_mouse_dragging = false
	_sync_cockpit_visibility()
	return inspect_mode


func set_inspect_mode(enabled: bool) -> void:
	inspect_mode = enabled
	_mouse_dragging = false
	_sync_cockpit_visibility()


func _input(event: InputEvent) -> void:
	if orbit_mode:
		return
	if on_foot_mode:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_foot_target_dist = clampf(_foot_target_dist - 0.35, 2.0, 6.2)
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_foot_target_dist = clampf(_foot_target_dist + 0.35, 2.0, 6.2)
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			_foot_target_yaw -= mm.relative.x * 0.0038
			var p_min := -1.25 if on_foot_first_person else -0.22
			var p_max := 1.25 if on_foot_first_person else 0.95
			_foot_target_pitch = clampf(_foot_target_pitch + mm.relative.y * 0.0034, p_min, p_max)
		return
	if not inspect_mode:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_inspect_target_dist = clampf(_inspect_target_dist - 0.45, 2.5, 10.5)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_inspect_target_dist = clampf(_inspect_target_dist + 0.45, 2.5, 10.5)
	elif event is InputEventMouseMotion and _mouse_dragging:
		var mm := event as InputEventMouseMotion
		_inspect_target_yaw -= mm.relative.x * 0.0075
		_inspect_target_pitch = clampf(_inspect_target_pitch + mm.relative.y * 0.006, 0.06, 1.18)


func set_orbit_mode(enabled: bool, distance: float = 5.4, height: float = 1.55, speed: float = 0.28) -> void:
	orbit_mode = enabled
	if enabled:
		inspect_mode = false
	orbit_distance = distance
	orbit_height = height
	orbit_speed = speed
	if target_car:
		if enabled:
			var focus := target_car.global_position + orbit_focus_offset
			_current_look = focus
			_current_pos = focus + Vector3(sin(orbit_angle) * orbit_distance, orbit_height, cos(orbit_angle) * orbit_distance)
			global_position = _current_pos
			look_at(_current_look, Vector3.UP)
		reset_physics_interpolation()
	_sync_cockpit_visibility()


func snap_to_target() -> void:
	if not target_car:
		return
	var back := target_car.global_transform.basis.z
	back.y = 0.0
	_smooth_back = back.normalized() if back.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
	_current_pos = target_car.global_position + _smooth_back * 5.8 + Vector3(0.0, 1.95, 0.0)
	_current_look = target_car.global_position + Vector3(0.0, 0.85, 0.0)
	global_position = _current_pos
	look_at(_current_look, Vector3.UP)
	reset_physics_interpolation()
	_initialized = true


func _physics_process(delta: float) -> void:
	if not target_car:
		return
	if not _initialized:
		snap_to_target()

	_cinematic_time += delta
	if _impact_shake > 0.0:
		_impact_shake = maxf(0.0, _impact_shake - delta * 2.8)

	if orbit_mode:
		_update_orbit_camera(delta)
		return

	if on_foot_mode and on_foot_target:
		_update_on_foot_camera(delta)
		return

	if inspect_mode:
		_update_inspect_camera(delta)
		return

	if current_mode == CameraMode.COCKPIT:
		_update_cockpit_camera(delta)
		return

	var car_pos := target_car.global_position
	var car_basis := target_car.global_transform.basis
	var car_fwd := -car_basis.z
	var car_back := car_basis.z
	var car_right := car_basis.x
	var speed_ratio := clampf(target_car.speed_kmh / 310.0, 0.0, 1.0)
	var fov_mult: float = float(GameState.settings.get("camera_fov_boost", 1.0))

	# Smoothly align camera trailing vector to car heading (zero slerp edge-case errors!)
	var flat_back := Vector3(car_back.x, 0.0, car_back.z)
	if flat_back.length_squared() > 0.001:
		var cur_yaw := atan2(_smooth_back.x, _smooth_back.z)
		var tgt_yaw := atan2(flat_back.x, flat_back.z)
		var blended_yaw := lerp_angle(cur_yaw, tgt_yaw, 1.0 - exp(-7.5 * delta))
		_smooth_back = Vector3(sin(blended_yaw), 0.0, cos(blended_yaw))

	var smooth_fwd := -_smooth_back
	var smooth_right := smooth_fwd.cross(Vector3.UP).normalized()

	var target_swing := clampf(target_car.lateral_speed * 0.09, -1.4, 1.4)
	_drift_swing = lerpf(_drift_swing, target_swing, 1.0 - exp(-5.0 * delta))

	# Natural automotive longitudinal G-force surge (camera eases back on hard acceleration, leans in on braking!)
	var raw_accel_g := clampf((target_car.forward_speed - _prev_fwd_spd) / maxf(delta, 0.001), -24.0, 24.0)
	_prev_fwd_spd = target_car.forward_speed
	_smooth_accel_g = lerpf(_smooth_accel_g, raw_accel_g, 1.0 - exp(-5.5 * delta))
	var g_pull := clampf(_smooth_accel_g * 0.022, -0.35, 0.42)

	var desired_pos := car_pos
	var desired_look := car_pos + smooth_fwd * 4.5 + Vector3(0.0, 0.85, 0.0)
	var target_fov := 58.0

	match current_mode:
		CameraMode.CHASE_DYNAMIC:
			# Photographic cinema lens framing (56 deg idle -> 72 deg at 300+ km/h — natural proportions!)
			var dist := lerpf(5.05, 5.85, speed_ratio) + g_pull + (0.48 if target_car.nitro_active else 0.0)
			var height := lerpf(1.74, 1.50, speed_ratio) - clampf(g_pull * 0.16, -0.06, 0.08)
			desired_pos = car_pos + _smooth_back * dist + Vector3(0.0, height, 0.0) + smooth_right * (_drift_swing * 0.42)
			desired_look = car_pos + smooth_fwd * (5.2 + speed_ratio * 3.8) + Vector3(0.0, 0.80, 0.0) + smooth_right * (_drift_swing * 0.34)
			target_fov = lerpf(56.0, 72.0, speed_ratio) + (7.5 if target_car.nitro_active else 0.0)

		CameraMode.CHASE_FAR:
			var dist := lerpf(7.1, 8.2, speed_ratio) + g_pull + (0.55 if target_car.nitro_active else 0.0)
			desired_pos = car_pos + _smooth_back * dist + Vector3(0.0, 2.48, 0.0) + smooth_right * (_drift_swing * 0.34)
			desired_look = car_pos + smooth_fwd * 5.2 + Vector3(0.0, 0.92, 0.0)
			target_fov = lerpf(55.0, 70.0, speed_ratio) + (6.5 if target_car.nitro_active else 0.0)

		CameraMode.HOOD_CAM:
			desired_pos = car_pos + car_fwd * 0.45 + Vector3(0.0, 1.18, 0.0)
			desired_look = car_pos + car_fwd * 20.0 + Vector3(0.0, 1.00, 0.0)
			target_fov = lerpf(64.0, 82.0, speed_ratio) + (7.0 if target_car.nitro_active else 0.0)

		CameraMode.CINEMATIC:
			var phase := fmod(_cinematic_time * 0.32, TAU)
			var side := sin(phase) * 3.6
			var back_d := 4.4 + cos(phase) * 1.2
			desired_pos = car_pos + _smooth_back * back_d + smooth_right * side + Vector3(0.0, 1.15 + sin(phase * 2.0) * 0.25, 0.0)
			desired_look = car_pos + smooth_fwd * 2.5 + Vector3(0.0, 0.72, 0.0)
			target_fov = lerpf(50.0, 64.0, speed_ratio) + (6.0 if target_car.nitro_active else 0.0)

	desired_pos.y = maxf(desired_pos.y, car_pos.y + 0.55)

	# Tight phase-locked position tracking eliminates elastic rubber-band stutter!
	if current_mode == CameraMode.HOOD_CAM:
		_current_pos = desired_pos
		_current_look = desired_look
	else:
		var pos_k := 18.0 if current_mode != CameraMode.CINEMATIC else 6.0
		_current_pos = _current_pos.lerp(desired_pos, 1.0 - exp(-pos_k * delta))
		_current_look = _current_look.lerp(desired_look, 1.0 - exp(-20.0 * delta))

	# Subtle physical high-speed asphalt suspension cadence + nitro rumble + crash impact shake
	var nitro_vib := Vector3.ZERO
	if target_car.grounded_wheels >= 2 and target_car.speed_kmh > 110.0:
		var road_m := clampf((target_car.speed_kmh - 110.0) / 200.0, 0.0, 1.0) * 0.0085
		nitro_vib.y += sin(_cinematic_time * 24.0) * road_m + cos(_cinematic_time * 37.0) * road_m * 0.45
	if target_car.nitro_active:
		nitro_vib += Vector3(sin(_cinematic_time * 38.0) * 0.022, cos(_cinematic_time * 44.0) * 0.016, 0.0)
	if _impact_shake > 0.01:
		var s := _impact_shake * _impact_shake * 0.28
		nitro_vib += Vector3(sin(_cinematic_time * 72.0) * s, cos(_cinematic_time * 61.0) * s * 0.75, 0.0)

	global_position = _current_pos + nitro_vib
	if global_position.distance_squared_to(_current_look) > 0.01:
		look_at(_current_look, Vector3.UP)

	var final_fov := clampf(56.0 + (target_fov - 56.0) * fov_mult, 48.0, 92.0)
	fov = lerpf(fov, final_fov, 1.0 - exp(-6.5 * delta))


func _update_orbit_camera(delta: float) -> void:
	orbit_angle += delta * orbit_speed
	var focus := target_car.global_position + orbit_focus_offset
	var offset := Vector3(
		sin(orbit_angle) * orbit_distance,
		orbit_height + sin(orbit_angle * 1.7) * 0.12,
		cos(orbit_angle) * orbit_distance
	)
	var desired := focus + offset
	_current_pos = _current_pos.lerp(desired, 1.0 - exp(-6.0 * delta))
	_current_look = _current_look.lerp(focus, 1.0 - exp(-8.0 * delta))
	global_position = _current_pos
	if global_position.distance_squared_to(_current_look) > 0.01:
		look_at(_current_look, Vector3.UP)
	fov = lerpf(fov, 54.0, 1.0 - exp(-6.0 * delta))


func _update_inspect_camera(delta: float) -> void:
	# Smooth 360-degree user-controlled orbit & zoom locked cleanly onto the moving car!
	var k := 1.0 - exp(-14.0 * delta)
	_inspect_yaw = lerpf(_inspect_yaw, _inspect_target_yaw, k)
	_inspect_pitch = lerpf(_inspect_pitch, _inspect_target_pitch, k)
	_inspect_dist = lerpf(_inspect_dist, _inspect_target_dist, k)

	var car_yaw := target_car.global_rotation.y
	var total_yaw := car_yaw + _inspect_yaw
	var horiz := cos(_inspect_pitch) * _inspect_dist
	var vert := sin(_inspect_pitch) * _inspect_dist

	var focus := target_car.global_position + Vector3(0.0, 0.56, 0.0)
	var offset := Vector3(sin(total_yaw) * horiz, vert, cos(total_yaw) * horiz)
	var desired := focus + offset
	desired.y = maxf(desired.y, target_car.global_position.y + 0.12)

	# Tight phase-lock so there is ZERO lag/judder even when inspecting at 250 km/h!
	_current_pos = desired
	_current_look = focus
	global_position = _current_pos
	if global_position.distance_squared_to(_current_look) > 0.01:
		look_at(_current_look, Vector3.UP)
	fov = lerpf(fov, 52.0, 1.0 - exp(-8.0 * delta))


func _update_cockpit_camera(delta: float) -> void:
	if not target_car or not target_car.visual_builder:
		return
	var speed_ratio := clampf(target_car.speed_kmh / 310.0, 0.0, 1.0)
	var fov_mult: float = float(GameState.settings.get("camera_fov_boost", 1.0))

	# Authentic driver head G-force dynamics: push back under throttle/nitro, dip on brake,
	# lean slightly into corners & look naturally toward the drift/turn apex!
	var target_head_z := (0.045 if target_car.nitro_active else 0.022) * target_car.throttle_input - (0.028 if target_car.is_braking else 0.0)
	var target_look_yaw := clampf(target_car.current_steer_angle * 0.22 - target_car.lateral_speed * 0.0085, -0.22, 0.22)
	var target_head_roll := clampf(-target_car.current_steer_angle * 0.045 - target_car.lateral_speed * 0.0022, -0.048, 0.048)

	var k := 1.0 - exp(-10.0 * delta)
	_cockpit_head_z = lerpf(_cockpit_head_z, target_head_z, k)
	_cockpit_look_yaw = lerpf(_cockpit_look_yaw, target_look_yaw, 1.0 - exp(-7.5 * delta))
	_cockpit_head_roll = lerpf(_cockpit_head_roll, target_head_roll, k)

	# Subtle high-speed chassis micro-vibration so 260+ km/h feels raw and alive
	var vib_amp := (0.0022 * speed_ratio) + (0.0045 if target_car.nitro_active else 0.0)
	var vib := Vector3(
		sin(_cinematic_time * 43.0) * vib_amp,
		cos(_cinematic_time * 57.0) * vib_amp,
		0.0
	)

	var eye_xf := target_car.visual_builder.get_driver_eye_world_transform()
	var head_offset_xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, _cockpit_head_z) + vib)
	var head_rot := Basis.from_euler(Vector3(-0.045, _cockpit_look_yaw, _cockpit_head_roll))
	var final_xf := eye_xf * head_offset_xf * Transform3D(head_rot, Vector3.ZERO)

	global_transform = final_xf
	_current_pos = final_xf.origin
	_current_look = final_xf.origin - final_xf.basis.z * 10.0

	var target_fov := lerpf(64.0, 77.0, speed_ratio) + (7.5 if target_car.nitro_active else 0.0)
	var final_fov := clampf(64.0 + (target_fov - 64.0) * fov_mult, 58.0, 88.0)
	fov = lerpf(fov, final_fov, 1.0 - exp(-7.0 * delta))


func _update_on_foot_camera(delta: float) -> void:
	var k := 1.0 - exp(-22.0 * delta)
	_foot_yaw = lerpf(_foot_yaw, _foot_target_yaw, k)
	_foot_pitch = lerpf(_foot_pitch, _foot_target_pitch, k)
	_foot_dist = lerpf(_foot_dist, _foot_target_dist, 1.0 - exp(-12.0 * delta))

	if on_foot_first_person:
		# Crisp First-Person Eye-Level Camera with subtle natural walking head-bob!
		var bob := 0.0
		if on_foot_target is CharacterBody3D:
			var cb := on_foot_target as CharacterBody3D
			var hspd := Vector2(cb.velocity.x, cb.velocity.z).length()
			if hspd > 0.35 and cb.is_on_floor():
				bob = sin(_cinematic_time * (11.5 if hspd > 6.0 else 7.5)) * 0.035
		var eye_pos := on_foot_target.global_position + Vector3(0.0, 1.77 + bob, 0.0)
		global_position = eye_pos
		global_rotation = Vector3(-_foot_pitch, _foot_yaw, 0.0)
		_current_pos = eye_pos
		_current_look = eye_pos - global_transform.basis.z * 10.0
		fov = lerpf(fov, 72.0, 1.0 - exp(-10.0 * delta))
		return

	var focus := on_foot_target.global_position + Vector3(0.0, 1.62, 0.0)
	var horiz := cos(_foot_pitch) * _foot_dist
	var vert := sin(_foot_pitch) * _foot_dist
	var desired := focus + Vector3(sin(_foot_yaw) * horiz, vert, cos(_foot_yaw) * horiz)
	desired.y = maxf(desired.y, on_foot_target.global_position.y + 0.35)

	_current_pos = _current_pos.lerp(desired, 1.0 - exp(-18.0 * delta))
	_current_look = _current_look.lerp(focus, 1.0 - exp(-20.0 * delta))
	global_position = _current_pos
	if global_position.distance_squared_to(_current_look) > 0.01:
		look_at(_current_look, Vector3.UP)
	fov = lerpf(fov, 66.0, 1.0 - exp(-8.0 * delta))
