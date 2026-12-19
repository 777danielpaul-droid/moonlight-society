class_name EveCharacter
extends Node3D
## Eve — die silberhaarige Exorzistin aus assets/models/player/eve.glb.
##
## Das Asset ist ein statisches Tripo/Sketchfab-Modell: kein Skelett, keine
## importierten Clips. Deshalb erzeugt diese Klasse echte Animation-Ressourcen
## (Idle / Walk / Drive / Mount) und legt eine prozedurale Ueberlagerung fuer
## Lenken, Vibration und Haltung darueber.
##
## Im Fahrzeug wird die Oberkoerper-Variante des GLB benutzt (EveSeated_*),
## damit Beine und Speer nicht durch die Karosserie des SVJ ragen.

signal mount_finished

const MODEL_PATH := "res://assets/models/player/eve.glb"
const STAND_HEIGHT: float = 1.78
const MODEL_EYE_LOCAL_Y: float = 0.43   # Auge in Modell-Lokalkoordinaten (Y: -0.5..0.5)
const BODY_CUT_Y: float = -0.08         # Taille des GLB (nur informativ, Schnitt ist im GLB)

## Fahrersitz der Lamborghini Aventador SVJ (chassis-lokal, vorn = -Z).
## Deckt sich mit CarVisualBuilder._driver_eye_local = (-0.37, 0.955, 0).
const SEAT_EYE_LOCAL := Vector3(-0.37, 0.955, 0.0)
const CAR_DOOR_LOCAL := Vector3(-0.95, 0.0, -0.05)

enum State { ON_FOOT, MOUNTING, DRIVING }

var camera_ref: ChaseCamera
var car_ref: CarController

var state: int = State.ON_FOOT

var _home_parent: Node
var pose_root: Node3D
var visual: Node3D
var model_root: Node3D
var anim_player: AnimationPlayer

var _model_scale: float = 1.0
var _eye_height: float = 1.65
var _current_clip: StringName = &""
var _time: float = 0.0

var _ride_car: Node3D
var _mount_phase: int = 0
var _mount_t: float = 0.0
var _mount_from := Transform3D.IDENTITY

var _wander_home := Vector3.ZERO
var _wander_target := Vector3.ZERO
var _wait_timer: float = 0.0


func _ready() -> void:
	_home_parent = get_parent()
	pose_root = Node3D.new()
	pose_root.name = "EvePose"
	add_child(pose_root)

	visual = Node3D.new()
	visual.name = "EveVisual"
	pose_root.add_child(visual)

	_build_model()
	_build_animations()
	_play(&"idle")


func is_driving() -> bool:
	return state == State.DRIVING


func is_mounting() -> bool:
	return state == State.MOUNTING


# ---------------------------------------------------------------------------
#  Modell
# ---------------------------------------------------------------------------
func _build_model() -> void:
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		push_warning("Eve: %s fehlt – Fallback-Figur wird benutzt." % MODEL_PATH)
		_build_fallback()
		return

	model_root = Node3D.new()
	model_root.name = "EveModel"
	visual.add_child(model_root)
	# Das Modell schaut bereits in -Z (Godot-Vorwaerts), daher keine 180°-Drehung.
	var inst: Node = packed.instantiate()
	model_root.add_child(inst)

	for sim in model_root.find_children("*", "PhysicalBoneSimulator3D", true, false):
		(sim as PhysicalBoneSimulator3D).set_active(false)

	var box := _aabb_of(inst)
	if box.size.y > 0.01:
		_model_scale = STAND_HEIGHT / box.size.y
		model_root.scale = Vector3(_model_scale, _model_scale, _model_scale)
		# AABB.position ist die untere Ecke: Fuss (min.y) exakt auf y = 0 setzen.
		model_root.position.y = -box.position.y * _model_scale
	_eye_height = (MODEL_EYE_LOCAL_Y + 0.5) * _model_scale
	_apply_variant(false)


func _aabb_of(root: Node3D) -> AABB:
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


func _apply_variant(seated: bool) -> void:
	if model_root == null:
		return
	var found := false
	for n in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := mi.name
		if mi.mesh != null and mi.mesh.resource_name != "":
			nm += " " + mi.mesh.resource_name
		var is_seated := nm.begins_with("EveSeated")
		if is_seated:
			found = true
		mi.visible = (is_seated == seated)
	if not found:
		# Fallback, falls der Importer die geschnittenen Meshes umbenennt:
		# Oberkoerper andeuten, statt Beine durch das Auto zu stecken.
		model_root.scale.y = _model_scale * (0.52 if seated else 1.0)


func _build_fallback() -> void:
	model_root = Node3D.new()
	model_root.name = "EveFallback"
	visual.add_child(model_root)
	var hair := StandardMaterial3D.new()
	hair.albedo_color = Color(0.87, 0.88, 0.93)
	var coat := StandardMaterial3D.new()
	coat.albedo_color = Color(0.20, 0.03, 0.07)
	for spec in [
		[Vector3(0.0, 1.44, 0.0), Vector3(0.34, 0.38, 0.26), hair],
		[Vector3(0.0, 1.02, 0.0), Vector3(0.32, 0.52, 0.22), coat],
		[Vector3(0.0, 0.43, 0.0), Vector3(0.28, 0.72, 0.20), coat],
	]:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.16
		cap.height = 1.0
		mi.mesh = cap
		mi.position = spec[0]
		mi.scale = spec[1]
		mi.material_override = spec[2]
		model_root.add_child(mi)
	_model_scale = 1.0
	_eye_height = 1.65


# ---------------------------------------------------------------------------
#  Echte Animation-Ressourcen (im Code erzeugt, damit das Projekt keine
#  zusaetzlichen .tres-Dateien braucht).
# ---------------------------------------------------------------------------
func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "EveAnimationPlayer"
	add_child(anim_player)

	var lib := AnimationLibrary.new()
	lib.add_animation(&"idle", _clip("idle", 3.2, true, {
		"EvePose/EveVisual:position": [
			[0.0, Vector3.ZERO], [0.8, Vector3(0.0, 0.014, 0.0)],
			[1.6, Vector3.ZERO], [2.4, Vector3(0.0, 0.011, 0.0)],
			[3.2, Vector3.ZERO],
		],
		"EvePose/EveVisual:rotation": [
			[0.0, Vector3(0.0, 0.0, 0.0)],
			[0.8, Vector3(-0.008, 0.0, 0.013)],
			[1.6, Vector3(0.0, 0.0, 0.0)],
			[2.4, Vector3(-0.006, 0.0, -0.012)],
			[3.2, Vector3(0.0, 0.0, 0.0)],
		],
	}))
	lib.add_animation(&"walk", _clip("walk", 0.82, true, {
		"EvePose/EveVisual:position": [
			[0.0, Vector3(0.0, 0.006, 0.0)], [0.205, Vector3(0.0, 0.039, 0.0)],
			[0.41, Vector3(0.0, 0.006, 0.0)], [0.615, Vector3(0.0, 0.039, 0.0)],
			[0.82, Vector3(0.0, 0.006, 0.0)],
		],
		"EvePose/EveVisual:rotation": [
			[0.0, Vector3(-0.055, 0.028, 0.030)],
			[0.205, Vector3(-0.035, 0.0, 0.0)],
			[0.41, Vector3(-0.055, -0.028, -0.030)],
			[0.615, Vector3(-0.035, 0.0, 0.0)],
			[0.82, Vector3(-0.055, 0.028, 0.030)],
		],
	}))
	lib.add_animation(&"drive", _clip("drive", 2.0, true, {
		"EvePose/EveVisual:position": [
			[0.0, Vector3.ZERO], [0.5, Vector3(0.0, 0.004, 0.0)],
			[1.0, Vector3.ZERO], [1.5, Vector3(0.0, 0.004, 0.0)],
			[2.0, Vector3.ZERO],
		],
		"EvePose/EveVisual:rotation": [
			[0.0, Vector3(-0.030, 0.0, 0.0)],
			[0.5, Vector3(-0.035, 0.003, 0.005)],
			[1.0, Vector3(-0.030, 0.0, 0.0)],
			[1.5, Vector3(-0.035, -0.003, -0.005)],
			[2.0, Vector3(-0.030, 0.0, 0.0)],
		],
	}))
	lib.add_animation(&"mount", _clip("mount", 1.0, false, {
		"EvePose/EveVisual:position": [
			[0.0, Vector3.ZERO], [0.45, Vector3(0.0, 0.045, 0.0)],
			[1.0, Vector3.ZERO],
		],
		"EvePose/EveVisual:rotation": [
			[0.0, Vector3(0.0, 0.0, 0.0)],
			[0.45, Vector3(-0.16, 0.0, 0.0)],
			[1.0, Vector3(-0.03, 0.0, 0.0)],
		],
	}))
	anim_player.add_animation_library(&"eve", lib)


func _clip(clip_name: String, length: float, loop: bool, tracks: Dictionary) -> Animation:
	var anim := Animation.new()
	anim.resource_name = clip_name
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for path in tracks.keys():
		var keys: Array = tracks[path]
		var idx := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(idx, NodePath(String(path)))
		anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_CUBIC)
		anim.value_track_set_update_mode(idx, Animation.UPDATE_CONTINUOUS)
		for key in keys:
			anim.track_insert_key(idx, float(key[0]), key[1])
	return anim


func _play(clip: StringName) -> void:
	if _current_clip == clip:
		return
	_current_clip = clip
	if anim_player:
		anim_player.play(StringName("eve/" + String(clip)), 0.22)


# ---------------------------------------------------------------------------
#  Fahrzeug: Einsteigen / Fahren / Aussteigen
# ---------------------------------------------------------------------------
func _chassis_of(car: Node3D) -> Node3D:
	if car == null:
		return null
	var vb: Variant = car.get("visual_builder")
	if vb != null and vb.chassis_root != null and is_instance_valid(vb.chassis_root):
		return vb.chassis_root as Node3D
	return car


func _seat_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(
		SEAT_EYE_LOCAL.x,
		SEAT_EYE_LOCAL.y - _eye_height,
		SEAT_EYE_LOCAL.z
	))


## Sofortiges Platzieren auf dem Fahrersitz (z. B. nach Garage / Laden).
func enter_car_instant(car: Node3D) -> void:
	if car == null or state == State.DRIVING:
		return
	_ride_car = car
	var chassis := _chassis_of(car)
	if get_parent() != chassis:
		reparent(chassis, false)
	transform = _seat_transform()
	pose_root.transform = Transform3D.IDENTITY
	_apply_variant(true)
	state = State.DRIVING
	_play(&"drive")


## Einsteigen mit Animation: hingehen -> Tuer -> reinsetzen. Mit await nutzbar.
func play_mount(car: Node3D) -> void:
	if car == null or state != State.ON_FOOT:
		mount_finished.emit()
		return
	_ride_car = car
	state = State.MOUNTING
	_mount_phase = 1
	_mount_t = 0.0
	_wait_timer = 0.0
	_play(&"walk")
	await mount_finished


## Wieder neben dem Auto abstellen (beim Verlassen des Fahrzeugs / Menue).
func dismount_to_car_side(car: Node3D) -> void:
	if state == State.ON_FOOT:
		return
	if car == null:
		car = _ride_car
	if _home_parent != null and get_parent() != _home_parent:
		reparent(_home_parent, false)
	pose_root.transform = Transform3D.IDENTITY
	_apply_variant(false)
	state = State.ON_FOOT
	_mount_phase = 0
	_spawn_beside(car)
	_play(&"idle")
	_ride_car = null
	mount_finished.emit()


func _update_mount(dt: float) -> void:
	var car := _ride_car
	if car == null or not is_instance_valid(car):
		dismount_to_car_side(null)
		return

	if _mount_phase == 1:
		# Phase 1: zuegig zur Fahrertuer gehen.
		var door := car.to_global(CAR_DOOR_LOCAL)
		var to := door - global_position
		to.y = 0.0
		var dist := to.length()
		if dist > 0.16:
			var dir := to / dist
			var step := minf(dist, 3.8 * dt)
			var np := global_position + dir * step
			np.y = _ground_y(np, global_position.y)
			global_position = np
			var yaw := atan2(-dir.x, -dir.z)
			rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-12.0 * dt))
			return
		# Phase 2: am Fahrzeug haengen und in den Sitz gleiten.
		var chassis := _chassis_of(car)
		reparent(chassis, true)
		_mount_from = transform
		_mount_phase = 2
		_mount_t = 0.0
		_apply_variant(true)
		_play(&"mount")
		return

	_mount_t = minf(_mount_t + dt / 0.95, 1.0)
	var t := _mount_t
	var e := t * t * (3.0 - 2.0 * t)
	var target := _seat_transform()
	var pos := _mount_from.origin.lerp(target.origin, e)
	pos.y += sin(PI * t) * 0.26
	var q_from := _mount_from.basis.get_rotation_quaternion()
	var q_to := target.basis.get_rotation_quaternion()
	transform = Transform3D(Basis(q_from.slerp(q_to, e)), pos)
	if _mount_t >= 1.0:
		transform = target
		state = State.DRIVING
		_mount_phase = 0
		_play(&"drive")
		mount_finished.emit()


func _update_drive(dt: float) -> void:
	if _ride_car == null or not is_instance_valid(_ride_car):
		dismount_to_car_side(null)
		return
	var speed := maxf(0.0, float(_ride_car.get("speed_kmh")))
	var steer := float(_ride_car.get("current_steer_angle"))
	var speed_t := clampf(speed / 260.0, 0.0, 1.0)
	_time += dt

	# Oberkoerper lenkt leicht gegen die Kurve, bei Speed vibriert sie minimal.
	var roll_target := clampf(steer * 0.22, -0.10, 0.10)
	var lean_target := -0.02 - speed_t * 0.055
	var k := 1.0 - exp(-7.0 * dt)
	pose_root.rotation.z = lerp_angle(pose_root.rotation.z, roll_target, k)
	pose_root.rotation.x = lerp_angle(pose_root.rotation.x, lean_target, k)
	pose_root.position.y = sin(_time * 31.0) * 0.0022 * speed_t


# ---------------------------------------------------------------------------
#  Zu Fuss: kleiner Spaziergang um das Auto, damit Idle + Walk sichtbar sind.
# ---------------------------------------------------------------------------
func spawn_beside_car(car: Node3D) -> void:
	if car == null:
		car = car_ref
	if _home_parent != null and get_parent() != _home_parent:
		reparent(_home_parent, false)
	pose_root.transform = Transform3D.IDENTITY
	_apply_variant(false)
	state = State.ON_FOOT
	_mount_phase = 0
	_spawn_beside(car)
	_play(&"idle")


func _spawn_beside(car: Node3D) -> void:
	var side := Vector3.LEFT
	var fwd := Vector3.FORWARD
	if car != null and is_instance_valid(car):
		var basis := car.global_transform.basis
		side = -basis.x
		side.y = 0.0
		side = side.normalized() if side.length_squared() > 0.001 else Vector3.LEFT
		fwd = -basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var p := Vector3.ZERO
	if car != null and is_instance_valid(car):
		# Etwas weiter hinten als der Spieler-Spawn, damit sich beide nicht ueberlappen.
		p = car.global_position + side * 2.55 - fwd * 0.75
	else:
		p = global_position
	p.y = _ground_y(p, p.y)
	global_position = p
	rotation.y = atan2(-fwd.x, -fwd.z)
	_wander_home = p
	_wander_target = Vector3.ZERO
	_wait_timer = randf_range(0.5, 1.5)


func _pick_wander_target() -> void:
	for i in 8:
		var a := randf() * TAU
		var r := randf_range(1.3, 3.4)
		var p := _wander_home + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if car_ref == null or not is_instance_valid(car_ref) or p.distance_to(car_ref.global_position) > 2.4:
			_wander_target = p
			return
	_wander_target = _wander_home + Vector3.RIGHT * 2.6


func _update_wander(dt: float) -> void:
	if _wait_timer > 0.0:
		_wait_timer -= dt
		_play(&"idle")
		return
	if _wander_target == Vector3.ZERO:
		_pick_wander_target()
	var to := _wander_target - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 0.28:
		_wander_target = Vector3.ZERO
		_wait_timer = randf_range(1.8, 4.0)
		_play(&"idle")
		return
	var dir := to / dist
	var np := global_position + dir * minf(dist, 1.25 * dt)
	np.y = _ground_y(np, global_position.y)
	global_position = np
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * dt))
	_play(&"walk")


func _ground_y(world_pos: Vector3, fallback: float) -> float:
	var world := get_world_3d()
	if world == null:
		return fallback
	var q := PhysicsRayQueryParameters3D.create(
		world_pos + Vector3(0.0, 2.0, 0.0),
		world_pos - Vector3(0.0, 4.0, 0.0)
	)
	var exclude: Array[RID] = []
	if car_ref is CollisionObject3D:
		exclude.append((car_ref as CollisionObject3D).get_rid())
	q.exclude = exclude
	var hit := world.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return fallback
	return float((hit["position"] as Vector3).y)


func _process(delta: float) -> void:
	_update_visibility()
	match state:
		State.DRIVING:
			_update_drive(delta)
		State.MOUNTING:
			_update_mount(delta)
		State.ON_FOOT:
			_update_wander(delta)


func _update_visibility() -> void:
	if visual == null:
		return
	if camera_ref == null:
		visual.visible = true
		return
	var hide := false
	var m: int = camera_ref.current_mode
	hide = (m == ChaseCamera.CameraMode.COCKPIT or m == ChaseCamera.CameraMode.HOOD_CAM) \
		and not camera_ref.orbit_mode and not camera_ref.inspect_mode and not camera_ref.on_foot_mode
	visual.visible = not hide
