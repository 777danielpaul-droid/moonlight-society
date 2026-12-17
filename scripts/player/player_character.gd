class_name PlayerCharacter
extends CharacterBody3D
## Playable on-foot street racer character for Moonlight Society.
## Steps out beside the car on [F], explores the Midnight Avenue, shops, workshops
## and inspects cars up close with smooth camera-relative movement & articulated animation.

var walk_speed: float = 4.6
var sprint_speed: float = 8.4
var jump_velocity: float = 5.6
var gravity: float = 16.0
var controls_enabled: bool = false
var camera_ref: ChaseCamera

var _visual_root: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _torso_pivot: Node3D
var _walk_phase: float = 0.0
var _collider: CollisionShape3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1

	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.72
	_collider.shape = cap
	_collider.position = Vector3(0.0, 0.86, 0.0)
	add_child(_collider)

	_build_stylized_character_mesh()
	set_active(false)


func set_active(active: bool) -> void:
	controls_enabled = active
	visible = active
	if _visual_root:
		_visual_root.visible = true
	if _collider:
		_collider.disabled = not active
	set_physics_process(active)
	if not active:
		velocity = Vector3.ZERO


func set_first_person_hidden(hidden: bool) -> void:
	if _visual_root:
		_visual_root.visible = not hidden


func spawn_beside_car(car: Node3D) -> void:
	if not car:
		return
	var car_basis := car.global_transform.basis
	var driver_side := -car_basis.x
	driver_side.y = 0.0
	if driver_side.length_squared() < 0.001:
		driver_side = Vector3.LEFT
	else:
		driver_side = driver_side.normalized()

	var spawn_pos := car.global_position + driver_side * 2.15 + Vector3(0.0, 0.25, 0.0)
	# Raycast down to place feet cleanly on the wet road/sidewalk
	var world3d := car.get_world_3d()
	if world3d:
		var q := PhysicsRayQueryParameters3D.create(spawn_pos + Vector3(0.0, 2.0, 0.0), spawn_pos - Vector3(0.0, 4.0, 0.0))
		if car is CollisionObject3D:
			q.exclude = [(car as CollisionObject3D).get_rid()]
		var hit := world3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"]
			spawn_pos.y = hp.y + 0.04
		else:
			spawn_pos.y = maxf(0.04, car.global_position.y - 0.32)

	global_position = spawn_pos
	var car_fwd := -car_basis.z
	car_fwd.y = 0.0
	if car_fwd.length_squared() > 0.001:
		var yaw := atan2(-car_fwd.x, -car_fwd.z)
		if _visual_root:
			_visual_root.rotation.y = yaw
	velocity = Vector3.ZERO
	set_active(true)


func _physics_process(delta: float) -> void:
	var dt := maxf(delta, 0.001)
	if not is_on_floor():
		velocity.y -= gravity * dt
	else:
		if controls_enabled and Input.is_action_just_pressed("handbrake"):
			velocity.y = jump_velocity

	var move_fwd := 0.0
	var move_right := 0.0
	var sprinting := false
	if controls_enabled:
		move_fwd = Input.get_action_strength("accelerate") - Input.get_action_strength("brake")
		move_right = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
		sprinting = Input.is_action_pressed("nitro")

	var cam_yaw := 0.0
	if camera_ref:
		cam_yaw = camera_ref.get_foot_camera_yaw()

	var fwd_vec := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right_vec := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var wish_dir := fwd_vec * move_fwd + right_vec * move_right
	var has_input := wish_dir.length_squared() > 0.01
	if has_input:
		wish_dir = wish_dir.normalized()

	var target_spd := sprint_speed if sprinting else walk_speed
	var target_vx := wish_dir.x * target_spd if has_input else 0.0
	var target_vz := wish_dir.z * target_spd if has_input else 0.0
	var accel_k := 14.0 if has_input else 18.0
	velocity.x = lerpf(velocity.x, target_vx, 1.0 - exp(-accel_k * dt))
	velocity.z = lerpf(velocity.z, target_vz, 1.0 - exp(-accel_k * dt))

	move_and_slide()

	# Safety floor clamp so character never falls out of the world
	if global_position.y < -1.5:
		global_position.y = 0.2
		velocity.y = 0.0

	# Smooth facing rotation & articulated walk/sprint limb swing
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if _visual_root:
		if horiz_speed > 0.25:
			var target_yaw := atan2(-velocity.x, -velocity.z)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, 1.0 - exp(-12.0 * dt))

		if horiz_speed > 0.22 and is_on_floor():
			var stride_freq := lerpf(6.5, 11.2, clampf((horiz_speed - 2.0) / 6.5, 0.0, 1.0))
			_walk_phase += dt * stride_freq
			var swing := sin(_walk_phase) * lerpf(0.32, 0.68, clampf(horiz_speed / sprint_speed, 0.0, 1.0))
			if _left_leg: _left_leg.rotation.x = swing
			if _right_leg: _right_leg.rotation.x = -swing
			if _left_arm: _left_arm.rotation.x = -swing * 0.78
			if _right_arm: _right_arm.rotation.x = swing * 0.78
			if _torso_pivot:
				_torso_pivot.position.y = 1.06 + absf(sin(_walk_phase)) * 0.045
				_torso_pivot.rotation.x = -0.08 if sprinting else -0.02
		else:
			var rest_k := 1.0 - exp(-10.0 * dt)
			if _left_leg: _left_leg.rotation.x = lerpf(_left_leg.rotation.x, 0.0, rest_k)
			if _right_leg: _right_leg.rotation.x = lerpf(_right_leg.rotation.x, 0.0, rest_k)
			if _left_arm: _left_arm.rotation.x = lerpf(_left_arm.rotation.x, 0.0, rest_k)
			if _right_arm: _right_arm.rotation.x = lerpf(_right_arm.rotation.x, 0.0, rest_k)
			if _torso_pivot:
				_torso_pivot.position.y = lerpf(_torso_pivot.position.y, 1.06, rest_k)
				_torso_pivot.rotation.x = lerpf(_torso_pivot.rotation.x, 0.0, rest_k)


func _build_stylized_character_mesh() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "CharacterVisual"
	add_child(_visual_root)

	var jacket_mat := StandardMaterial3D.new()
	jacket_mat.albedo_color = Color(0.08, 0.09, 0.13)
	jacket_mat.roughness = 0.42
	jacket_mat.metallic = 0.15

	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = Color(0.06, 0.07, 0.10)
	pants_mat.roughness = 0.72

	var sneaker_mat := StandardMaterial3D.new()
	sneaker_mat.albedo_color = Color(0.86, 0.88, 0.94)
	sneaker_mat.roughness = 0.38

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.76, 0.58, 0.47)
	skin_mat.roughness = 0.55

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.07, 0.06, 0.08)
	hair_mat.roughness = 0.65

	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.04, 0.06, 0.10)
	visor_mat.metallic = 0.85
	visor_mat.roughness = 0.08

	var accent_cyan := MaterialLibrary.get_neon_material(Color(0.0, 0.92, 1.0), 2.8)
	var accent_pink := MaterialLibrary.get_neon_material(Color(1.0, 0.16, 0.64), 2.4)

	# Upper body pivot (torso + collar + head + arms)
	_torso_pivot = Node3D.new()
	_torso_pivot.position = Vector3(0.0, 1.06, 0.0)
	_visual_root.add_child(_torso_pivot)

	# Rounded athletic leather racing jacket torso + shoulders (Stylized Realism, zero blocky cubes!)
	var chest_cap := _make_capsule(_torso_pivot, 0.175, 0.56, Vector3(0.0, 0.17, 0.0), jacket_mat)
	chest_cap.scale = Vector3(1.22, 1.0, 0.72)
	var collar := CylinderMesh.new()
	collar.top_radius = 0.12
	collar.bottom_radius = 0.15
	collar.height = 0.09
	var collar_mi := MeshInstance3D.new()
	collar_mi.mesh = collar
	collar_mi.material_override = jacket_mat
	collar_mi.position = Vector3(0.0, 0.43, 0.0)
	_torso_pivot.add_child(collar_mi)
	# Subtle Midnight Society reflective neon jacket piping (back & shoulders)
	_make_part(_torso_pivot, BoxMesh.new(), Vector3(0.28, 0.028, 0.02), Vector3(0.0, 0.27, 0.128), accent_cyan, false)
	_make_part(_torso_pivot, BoxMesh.new(), Vector3(0.18, 0.025, 0.02), Vector3(0.0, 0.21, 0.128), accent_pink, false)

	# Neck & Head
	var neck := CylinderMesh.new()
	neck.top_radius = 0.06
	neck.bottom_radius = 0.072
	neck.height = 0.12
	var neck_mi := MeshInstance3D.new()
	neck_mi.mesh = neck
	neck_mi.material_override = skin_mat
	neck_mi.position = Vector3(0.0, 0.50, 0.0)
	_torso_pivot.add_child(neck_mi)

	var head := SphereMesh.new()
	head.radius = 0.118
	head.height = 0.255
	var head_mi := MeshInstance3D.new()
	head_mi.mesh = head
	head_mi.material_override = skin_mat
	head_mi.position = Vector3(0.0, 0.64, 0.0)
	_torso_pivot.add_child(head_mi)

	# Hair cap & sleek night sunglasses
	var hair := SphereMesh.new()
	hair.radius = 0.126
	hair.height = 0.175
	var hair_mi := MeshInstance3D.new()
	hair_mi.mesh = hair
	hair_mi.material_override = hair_mat
	hair_mi.position = Vector3(0.0, 0.70, 0.015)
	_torso_pivot.add_child(hair_mi)

	_make_part(_torso_pivot, BoxMesh.new(), Vector3(0.18, 0.048, 0.045), Vector3(0.0, 0.65, -0.102), visor_mat)

	# Articulated Rounded Left & Right Arms (pivoted at shoulder)
	for side_idx in range(2):
		var sx := -0.255 if side_idx == 0 else 0.255
		var arm_pivot := Node3D.new()
		arm_pivot.position = Vector3(sx, 0.37, 0.0)
		_torso_pivot.add_child(arm_pivot)
		_make_capsule(arm_pivot, 0.058, 0.50, Vector3(0.0, -0.22, 0.0), jacket_mat)
		_make_capsule(arm_pivot, 0.044, 0.11, Vector3(0.0, -0.49, 0.0), skin_mat)
		if side_idx == 0:
			_left_arm = arm_pivot
		else:
			_right_arm = arm_pivot

	# Articulated Rounded Left & Right Legs + Sneakers (pivoted at hip)
	for side_idx in range(2):
		var sx := -0.108 if side_idx == 0 else 0.108
		var leg_pivot := Node3D.new()
		leg_pivot.position = Vector3(sx, 0.89, 0.0)
		_visual_root.add_child(leg_pivot)
		_make_capsule(leg_pivot, 0.076, 0.76, Vector3(0.0, -0.37, 0.0), pants_mat)
		var shoe := _make_capsule(leg_pivot, 0.062, 0.22, Vector3(0.0, -0.80, -0.045), sneaker_mat)
		shoe.rotation.x = PI * 0.5
		if side_idx == 0:
			_left_leg = leg_pivot
		else:
			_right_leg = leg_pivot


func _make_capsule(parent: Node3D, rad: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = rad
	cm.height = h
	cm.radial_segments = 14
	cm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _make_part(parent: Node3D, mesh: BoxMesh, sz: Vector3, pos: Vector3, mat: Material, shadows: bool = true) -> MeshInstance3D:
	mesh.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
