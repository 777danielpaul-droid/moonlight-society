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
var _uses_rigged_model: bool = false
var _skeleton: Skeleton3D
var _bone_l_thigh: int = -1
var _bone_r_thigh: int = -1
var _bone_l_calf: int = -1
var _bone_r_calf: int = -1
var _bone_l_arm: int = -1
var _bone_r_arm: int = -1
var _bone_l_forearm: int = -1
var _bone_r_forearm: int = -1
var _bone_spine: int = -1
var _base_pose: Dictionary = {}
## Drehung (im Skeleton-Raum), die den Oberarm aus der Ruhepose nach unten haengen laesst.
var _arm_down_q: Dictionary = {}
## Schwungachse im Skeleton-Raum: positiver Winkel = Gliedmasse schwingt nach VORN.
var _swing_axis := Vector3(-1.0, 0.0, 0.0)
var _gait_blend: float = 0.0
var _walk_phase: float = 0.0
var _collider: CollisionShape3D

## Koerpergroesse der Spielerfigur (frueher +15 % gegenueber 1,72 m, jetzt 5 % kleiner -> ca. 1,79 m).
const PLAYER_SCALE: float = 1.0379
const PLAYER_HEIGHT: float = 1.72 * PLAYER_SCALE

## Wird gesendet, wenn die Aufsteig-Animation auf den Roller fertig ist.
signal mount_finished

# --- E-Scooter-Fahrer (Koordinaten im lokalen Raum des Fahrzeugs, vorn = -Z) ---
const SCOOTER_DECK_TOP: float = 0.20     # Oberkante Trittbrett
const SCOOTER_RIDE_Z: float = 0.10       # Standposition der Figur auf dem Brett
const SCOOTER_GRIP_X: float = 0.21       # Griffe: seitlicher Abstand von der Mitte
const SCOOTER_GRIP_Y: float = 1.33       # Griffe: Hoehe
const SCOOTER_GRIP_Z: float = -0.31      # Griffe: Position nach vorn

var _riding: bool = false
var _mount_phase: int = 0                # 0 = keine, 1 = hingehen, 2 = aufsteigen
var _mount_t: float = 0.0
var _mount_from_pos := Vector3.ZERO
var _mount_from_yaw: float = 0.0
var _ride_car: Node3D
var _ride_root_y: float = 0.0
var _foot_rest_h: float = 0.0
var _bone_l_hand: int = -1
var _bone_r_hand: int = -1
var _bone_l_foot: int = -1
var _bone_r_foot: int = -1


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | NPCKnockdown.NPC_LAYER   # NPCs liegen auf eigener Schicht, man laeuft trotzdem nicht durch sie

	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30 * PLAYER_SCALE
	cap.height = PLAYER_HEIGHT
	_collider.shape = cap
	_collider.position = Vector3(0.0, PLAYER_HEIGHT * 0.5, 0.0)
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
	# Falls die Figur gerade auf dem Roller stand: wieder zurueck an den Koerper haengen.
	end_riding()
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
	if _mount_phase != 0:
		_update_mount(dt)
		return
	if _riding:
		return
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

		if _uses_rigged_model:
			var moving := horiz_speed > 0.22 and is_on_floor()
			if moving:
				var stride_freq := lerpf(6.5, 11.2, clampf((horiz_speed - 2.0) / 6.5, 0.0, 1.0))
				_walk_phase += dt * stride_freq
			_gait_blend = lerpf(_gait_blend, 1.0 if moving else 0.0, 1.0 - exp(-10.0 * dt))
			_apply_rig_pose(clampf(horiz_speed / sprint_speed, 0.0, 1.0))
		elif horiz_speed > 0.22 and is_on_floor():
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

	# Echte 3D-Spielerfigur (Wise) mit Skelett - Fallback auf die simple Figur,
	# falls das Asset fehlt.
	var ps := load("res://assets/models/player/wise_zzz.glb") as PackedScene
	if ps:
		var model_root := Node3D.new()
		model_root.name = "WiseModel"
		# Das Modell schaut in +Z, das Spiel nutzt -Z als Vorwärts -> 180° drehen.
		model_root.rotation.y = PI
		_visual_root.add_child(model_root)
		var inst: Node = ps.instantiate()
		model_root.add_child(inst)
		var box := _world_aabb(inst)
		if box.size.y > 0.01:
			var s := PLAYER_HEIGHT / box.size.y
			model_root.scale = Vector3(s, s, s)
			model_root.position.y = -(box.position.y - _visual_root.global_position.y) * s
		# Der glTF-Import legt einen Physik-Simulator an, der die Knochen durch
		# Schwerkraft verzieht (Beine/Huefte zeigen nach oben) -> deaktivieren.
		for s in model_root.find_children("*", "PhysicalBoneSimulator3D", true, false):
			(s as PhysicalBoneSimulator3D).set_active(false)

		var skeletons := model_root.find_children("*", "Skeleton3D", true, false)
		if not skeletons.is_empty():
			_skeleton = skeletons[0] as Skeleton3D
			_bone_l_thigh = _find_bone_idx(_skeleton, "Bip001 L Thigh")
			_bone_r_thigh = _find_bone_idx(_skeleton, "Bip001 R Thigh")
			_bone_l_calf = _find_bone_idx(_skeleton, "Bip001 L Calf")
			_bone_r_calf = _find_bone_idx(_skeleton, "Bip001 R Calf")
			_bone_l_arm = _find_bone_idx(_skeleton, "Bip001 L UpperArm")
			_bone_r_arm = _find_bone_idx(_skeleton, "Bip001 R UpperArm")
			_bone_l_forearm = _find_bone_idx(_skeleton, "Bip001 L Forearm")
			_bone_r_forearm = _find_bone_idx(_skeleton, "Bip001 R Forearm")
			_bone_spine = _find_bone_idx(_skeleton, "Bip001 Spine2")
			_bone_l_hand = _find_bone_idx(_skeleton, "Bip001 L Hand")
			_bone_r_hand = _find_bone_idx(_skeleton, "Bip001 R Hand")
			_bone_l_foot = _find_bone_idx(_skeleton, "Bip001 L Foot")
			_bone_r_foot = _find_bone_idx(_skeleton, "Bip001 R Foot")
			# Die importierte Ruhepose hat wichtige Start-Drehungen - nie mit
			# Identity ueberschreiben, sondern nur relativ dazu schwingen.
			for bi in [_bone_l_thigh, _bone_r_thigh, _bone_l_calf, _bone_r_calf, _bone_l_arm, _bone_r_arm, _bone_l_forearm, _bone_r_forearm]:
				if bi >= 0:
					_base_pose[bi] = _skeleton.get_bone_pose_rotation(bi)
			_setup_rig_axes(model_root)
			_foot_rest_h = _foot_low_y()
		_uses_rigged_model = true
		return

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


func _world_aabb(root: Node3D) -> AABB:
	var total := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		if first:
			total = b
			first = false
		else:
			total = total.merge(b)
	return total


func _find_bone_idx(sk: Skeleton3D, prefix: String) -> int:
	var clean_prefix := prefix.replace(" ", "_")
	for i in range(sk.get_bone_count()):
		var nm := sk.get_bone_name(i)
		if nm.begins_with(prefix) or nm.replace(" ", "_").begins_with(clean_prefix):
			return i
	return -1


func _setup_rig_axes(model_root: Node3D) -> void:
	# Skeleton-Raum relativ zum Modell (dort schaut die Figur nach +Z, Y ist oben).
	var rel := (model_root.global_transform.basis.inverse() * _skeleton.global_transform.basis).orthonormalized()
	var inv := rel.inverse()
	var down: Vector3 = (inv * Vector3.DOWN).normalized()
	var fwd: Vector3 = (inv * Vector3(0.0, 0.0, 1.0)).normalized()
	# Positiver Winkel um diese Achse = Bein/Arm schwingt nach vorn.
	_swing_axis = down.cross(fwd).normalized()

	# Arme: Drehung, die den Oberarm aus der (T-/A-)Pose locker nach unten haengen laesst,
	# minimal vom Koerper weg, damit sie nicht in der Huefte stecken.
	_arm_down_q.clear()
	var arm_pairs := [[_bone_l_arm, _bone_l_forearm], [_bone_r_arm, _bone_r_forearm]]
	for p in arm_pairs:
		var arm_idx: int = p[0]
		if arm_idx < 0:
			continue
		var d := _bone_dir(arm_idx, p[1])
		var lateral := d - down * d.dot(down)
		var target := down
		if lateral.length() > 0.15:
			target = (down + lateral.normalized() * 0.10).normalized()
		_arm_down_q[arm_idx] = Quaternion(d, target)


func _bone_dir(idx: int, child: int) -> Vector3:
	if idx < 0 or child < 0:
		return Vector3.DOWN
	var a := _skeleton.get_bone_global_rest(idx).origin
	var b := _skeleton.get_bone_global_rest(child).origin
	var d := b - a
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.DOWN


## Setzt die Rotation eines Knochens relativ zur importierten Ruhepose.
## q_skel ist eine Drehung im Skeleton-Raum (wird auf die aktuelle globale Ausrichtung
## des Knochens angewendet), dadurch stimmen die Achsen unabhaengig von der Rig-Orientierung.
func _pose_bone(idx: int, q_skel: Quaternion) -> void:
	if idx < 0:
		return
	var base: Quaternion = _base_pose.get(idx, Quaternion.IDENTITY)
	_skeleton.set_bone_pose_rotation(idx, base)
	var g := _skeleton.get_bone_global_pose(idx).basis.orthonormalized().get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(idx, base * g.inverse() * q_skel * g)


## speed_t: 0..1 (Stillstand .. Sprint). Die Phase kommt aus _walk_phase,
## die Staerke wird ueber _gait_blend weich ein-/ausgeblendet.
func _apply_rig_pose(speed_t: float) -> void:
	if not _skeleton:
		return
	var s := sin(_walk_phase)
	var c := cos(_walk_phase)
	var b := _gait_blend

	var leg_amp := lerpf(0.50, 0.85, speed_t) * b
	var knee_amp := lerpf(0.60, 1.10, speed_t) * b
	var arm_amp := lerpf(0.22, 0.55, speed_t) * b

	# Beine: gegenlaeufig. Positiver Winkel = Bein nach vorn.
	var leg_l := s * leg_amp
	var leg_r := -s * leg_amp
	_pose_bone(_bone_l_thigh, Quaternion(_swing_axis, leg_l))
	_pose_bone(_bone_r_thigh, Quaternion(_swing_axis, leg_r))

	# Knie: beugen, wenn das Bein nach vorn durchschwingt (Fuss geht nach hinten/oben).
	var knee_l := maxf(0.0, c) * knee_amp
	var knee_r := maxf(0.0, -c) * knee_amp
	_pose_bone(_bone_l_calf, Quaternion(_swing_axis, -knee_l))
	_pose_bone(_bone_r_calf, Quaternion(_swing_axis, -knee_r))

	# Arme: haengen locker nach unten und schwingen leicht gegenlaeufig zu den Beinen.
	var arm_l := -s * arm_amp
	var arm_r := s * arm_amp
	var down_l: Quaternion = _arm_down_q.get(_bone_l_arm, Quaternion.IDENTITY)
	var down_r: Quaternion = _arm_down_q.get(_bone_r_arm, Quaternion.IDENTITY)
	_pose_bone(_bone_l_arm, Quaternion(_swing_axis, arm_l) * down_l)
	_pose_bone(_bone_r_arm, Quaternion(_swing_axis, arm_r) * down_r)

	# Ellbogen: leicht gebeugt, beim Vorschwingen etwas mehr.
	var elbow_l := 0.14 + maxf(0.0, arm_l) * 0.55
	var elbow_r := 0.14 + maxf(0.0, arm_r) * 0.55
	_pose_bone(_bone_l_forearm, Quaternion(_swing_axis, elbow_l))
	_pose_bone(_bone_r_forearm, Quaternion(_swing_axis, elbow_r))



# ============================================================================
#  E-SCOOTER: Aufsteigen & Fahren
#  Die Figur geht zum Roller, steigt mit einem Schritt aufs Trittbrett und
#  steht dann dort, die Haende am Lenker. Waehrend der Fahrt haengt das
#  Figuren-Modell direkt am Fahrzeug (folgt ihm ohne Ruckeln).
# ============================================================================

func is_riding() -> bool:
	return _riding


func _process(_delta: float) -> void:
	if not _riding or not _visual_root:
		return
	# In Cockpit-/Haubenkamera ausblenden, sonst steckt die Kamera im Kopf.
	var hide_rider := false
	if camera_ref:
		var m: int = camera_ref.current_mode
		hide_rider = (m == ChaseCamera.CameraMode.COCKPIT or m == ChaseCamera.CameraMode.HOOD_CAM) \
			and not camera_ref.orbit_mode and not camera_ref.inspect_mode and not camera_ref.on_foot_mode
	_visual_root.visible = not hide_rider


## Spielt "hingehen + aufsteigen" ab. Mit `await` aufrufen.
func play_mount_scooter(car: Node3D) -> void:
	if car == null or not _uses_rigged_model or _skeleton == null:
		mount_finished.emit()
		return
	_ride_car = car
	controls_enabled = false
	velocity = Vector3.ZERO
	if _collider:
		_collider.set_deferred("disabled", true)
	_ride_root_y = _compute_ride_root_y()
	_mount_phase = 1
	_mount_t = 0.0
	await mount_finished


## Setzt die Figur sofort (ohne Animation) auf den Roller, z.B. beim Spielstart.
func attach_as_rider_instant(car: Node3D) -> void:
	if _riding or car == null or not _uses_rigged_model or _skeleton == null or _visual_root == null:
		return
	_ride_car = car
	_ride_root_y = _compute_ride_root_y()
	_visual_root.reparent(car, false)
	_visual_root.position = Vector3(0.0, _ride_root_y, SCOOTER_RIDE_Z)
	_visual_root.rotation = Vector3.ZERO
	_visual_root.visible = true
	_gait_blend = 0.0
	_apply_ride_pose(car, 1.0, 0.0, 1.0)
	_riding = true


## Nimmt die Figur wieder vom Roller und haengt sie an den Spieler-Koerper zurueck.
func end_riding() -> void:
	if not _riding and _mount_phase == 0:
		return
	if _visual_root and _visual_root.get_parent() != self:
		_visual_root.reparent(self, false)
	if _visual_root:
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3.ZERO
		_visual_root.visible = true
	_riding = false
	_mount_phase = 0
	_ride_car = null
	_gait_blend = 0.0
	_walk_phase = 0.0
	if _skeleton:
		_apply_rig_pose(0.0)


func _abort_mount() -> void:
	end_riding()
	mount_finished.emit()


func _update_mount(dt: float) -> void:
	var car := _ride_car
	if car == null or not is_instance_valid(car) or _visual_root == null:
		_abort_mount()
		return

	if _mount_phase == 1:
		# Phase 1: seitlich zum Trittbrett laufen.
		var local_p := car.to_local(global_position)
		var side := 1.0 if local_p.x >= 0.0 else -1.0
		var tgt := car.to_global(Vector3(side * 0.80, 0.0, SCOOTER_RIDE_Z))
		tgt.y = global_position.y
		var to_t := tgt - global_position
		var d := Vector2(to_t.x, to_t.z).length()
		if d > 0.14:
			var dirn := Vector3(to_t.x, 0.0, to_t.z).normalized()
			global_position += dirn * minf(d, 5.6 * dt)
			var target_yaw := atan2(-dirn.x, -dirn.z)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, 1.0 - exp(-14.0 * dt))
			_walk_phase += dt * 8.5
			_gait_blend = lerpf(_gait_blend, 1.0, 1.0 - exp(-12.0 * dt))
			_apply_rig_pose(0.45)
			return
		# Angekommen: ab jetzt am Fahrzeug haengen und aufsteigen.
		_visual_root.reparent(car, true)
		_mount_from_pos = _visual_root.position
		_mount_from_yaw = _visual_root.rotation.y
		_visual_root.rotation = Vector3(0.0, _mount_from_yaw, 0.0)
		_mount_phase = 2
		_mount_t = 0.0
		return

	# Phase 2: Schritt/Sprung aufs Trittbrett, Haende wandern zum Lenker.
	_mount_t = minf(_mount_t + dt / 0.85, 1.0)
	var t := _mount_t
	var e := t * t * (3.0 - 2.0 * t)
	var to_pos := Vector3(0.0, _ride_root_y, SCOOTER_RIDE_Z)
	var pos := _mount_from_pos.lerp(to_pos, e)
	var u := clampf((t - 0.15) / 0.75, 0.0, 1.0)
	pos.y += sin(PI * u) * 0.28
	_visual_root.position = pos
	_visual_root.rotation.y = lerp_angle(_mount_from_yaw, 0.0, e)
	# Der (unsichtbare) Koerper folgt, damit die Kamera mitgeht.
	global_position = _visual_root.global_position

	_gait_blend = lerpf(_gait_blend, 0.0, 1.0 - exp(-16.0 * dt))
	var step_lift := sin(PI * clampf(t / 0.65, 0.0, 1.0)) * (1.0 - smoothstep(0.55, 1.0, t))
	_apply_ride_pose(car, smoothstep(0.4, 1.0, t), step_lift, smoothstep(0.3, 0.9, t))

	if _mount_t >= 1.0:
		_mount_phase = 0
		_riding = true
		_gait_blend = 0.0
		_apply_ride_pose(car, 1.0, 0.0, 1.0)
		mount_finished.emit()


## Hoehe der Figur ueber dem Fahrzeug-Ursprung, damit die Fuesse genau auf dem Brett stehen.
func _compute_ride_root_y() -> float:
	_gait_blend = 0.0
	_apply_rig_pose(0.0)
	_pose_legs_riding(1.0, 0.0)
	return SCOOTER_DECK_TOP + _ground_off() + (_foot_rest_h - _foot_low_y())


## Hoehe des Roller-Bodens relativ zum Fahrzeug-Ursprung (Chassis sitzt beim Spielerfahrzeug tiefer).
func _ground_off() -> float:
	var c := _ride_car
	if c != null and is_instance_valid(c):
		var vb: Variant = c.get("visual_builder")
		if vb != null and vb.chassis_root != null and is_instance_valid(vb.chassis_root):
			return vb.chassis_root.position.y
	return -0.35


## Tiefste Fuss-Knochen-Hoehe im lokalen Raum der Figur (Fuesse stehen bei Ruhepose auf y = 0).
func _foot_low_y() -> float:
	if _skeleton == null or _visual_root == null:
		return 0.0
	var rel := _visual_root.global_transform.affine_inverse() * _skeleton.global_transform
	var y := INF
	for bi in [_bone_l_foot, _bone_r_foot]:
		if bi >= 0:
			y = minf(y, (rel * _skeleton.get_bone_global_pose(bi).origin).y)
	return y if y < INF else 0.0


## w: 0 = Ruhepose .. 1 = Fahrpose. step: 0..1 hebt das linke Bein beim Aufsteigen an.
func _pose_legs_riding(w: float, step: float) -> void:
	if w <= 0.001 and step <= 0.001:
		return
	var ax := _swing_axis
	_pose_bone(_bone_l_thigh, Quaternion(ax, 0.30 * w + 0.95 * step))
	_pose_bone(_bone_l_calf, Quaternion(ax, -(0.35 * w + 1.00 * step)))
	_pose_bone(_bone_r_thigh, Quaternion(ax, -0.28 * w))
	_pose_bone(_bone_r_calf, Quaternion(ax, -0.30 * w))


func _apply_ride_pose(car: Node3D, w: float, step: float, arm_w: float) -> void:
	_apply_rig_pose(0.0)
	_pose_legs_riding(w, step)
	if arm_w > 0.001:
		var gy := SCOOTER_GRIP_Y + _ground_off()
		_pose_arm_ik(car, _bone_l_arm, _bone_l_forearm, _bone_l_hand,
			Vector3(-SCOOTER_GRIP_X, gy, SCOOTER_GRIP_Z), -1.0, arm_w)
		_pose_arm_ik(car, _bone_r_arm, _bone_r_forearm, _bone_r_hand,
			Vector3(SCOOTER_GRIP_X, gy, SCOOTER_GRIP_Z), 1.0, arm_w)


## Zwei-Knochen-IK: Hand zum Lenkergriff (blend 0 = Arm haengt, 1 = Hand am Griff).
func _pose_arm_ik(car: Node3D, upper: int, fore: int, hand: int, grip_car: Vector3, side: float, blend: float) -> void:
	if upper < 0 or fore < 0 or hand < 0:
		return
	_skeleton.set_bone_pose_rotation(upper, _base_pose.get(upper, Quaternion.IDENTITY))
	_skeleton.set_bone_pose_rotation(fore, _base_pose.get(fore, Quaternion.IDENTITY))
	var s_pos := _skeleton.get_bone_global_pose(upper).origin
	var e_pos := _skeleton.get_bone_global_pose(fore).origin
	var h_pos := _skeleton.get_bone_global_pose(hand).origin
	var a := s_pos.distance_to(e_pos)
	var b := e_pos.distance_to(h_pos)
	if a < 0.001 or b < 0.001:
		return

	var down_s := _skel_from_car(car, Vector3.DOWN, false).normalized()
	var hang_t := s_pos + down_s * (a + b) * 0.95
	var grip_s := _skel_from_car(car, grip_car, true)
	var target := hang_t.lerp(grip_s, clampf(blend, 0.0, 1.0))

	var to_t := target - s_pos
	var dist := clampf(to_t.length(), absf(a - b) + 0.005, (a + b) * 0.998)
	var dir := to_t.normalized()
	var cos_s := clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	var ang_s := acos(cos_s)
	# Ellbogen zeigt nach hinten/aussen/leicht unten.
	var pole := _skel_from_car(car, Vector3(side * 0.5, -0.3, 0.8), false)
	pole = pole - dir * pole.dot(dir)
	if pole.length_squared() < 0.0001:
		pole = down_s - dir * down_s.dot(dir)
	pole = pole.normalized()
	var upper_dir := (dir * cos(ang_s) + pole * sin(ang_s)).normalized()

	_pose_bone(upper, Quaternion((e_pos - s_pos).normalized(), upper_dir))
	var e2 := _skeleton.get_bone_global_pose(fore).origin
	var h2 := _skeleton.get_bone_global_pose(hand).origin
	var fore_from := (h2 - e2).normalized()
	var fore_to := (target - e2).normalized()
	_pose_bone(fore, Quaternion(fore_from, fore_to))


## Rechnet einen Punkt/Richtung aus dem Raum des Fahrzeugs in den Skeleton-Raum um.
func _skel_from_car(car: Node3D, v: Vector3, as_point: bool) -> Vector3:
	var skel_to_car := car.global_transform.affine_inverse() * _skeleton.global_transform
	var inv := skel_to_car.affine_inverse()
	return inv * v if as_point else inv.basis * v
