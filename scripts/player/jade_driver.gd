class_name JadeDriver
extends Node3D
## Jade - die Fahrerin des Lamborghini Aventador SVJ (assets/models/special/jade.glb, VRM-Skelett J_Bip_*).
##
## Die Datei hat keine eigenen Animationen: Gehen, Stehen und Sitzen kommen aus der gemeinsamen
## VrmRig-Logik (scripts/living_city/vrm_rig.gd), dieselbe wie bei den NPCs und bei Jace.
## Zustaende: ON_FOOT (steht neben dem Auto, wandert NICHT herum), MOUNTING (geht zur Fahrertuer und
## setzt sich), DRIVING (sitzt im Auto, hat kleine Lenk-/Fahrbewegungen).

signal mount_finished

const MODEL_PATH := "res://assets/models/special/jade.glb"
const STAND_HEIGHT := 1.65
## Fahrersitz des Aventador SVJ (chassis-lokal, vorn = -Z): Auge des Fahrers.
const SEAT_EYE_LOCAL := Vector3(-0.37, 0.955, 0.0)
## Auge der Figur in der Sitzpose (Modellraum, Fuesse = Ursprung, Blick +Z) bei Figurgroesse EYE_REF_HEIGHT.
const DRIVE_EYE_MODEL := Vector3(0.0, 1.57, 0.05)
const EYE_REF_HEIGHT := 1.72
## Stehplatz neben der Fahrertuer (chassis-lokal).
const CAR_DOOR_LOCAL := Vector3(-1.45, 0.0, -0.05)

enum State { ON_FOOT, MOUNTING, DRIVING }

var camera_ref: ChaseCamera
var car_ref: CarController
var state: int = State.ON_FOOT

var visual: Node3D
var _model: Node3D
var _rig := VrmRig.new()
var _pose: StringName = VrmRig.POSE_IDLE
var _time: float = 0.0
var _home_parent: Node
var _ride_car: Node3D
var _mount_phase: int = 0
var _mount_t: float = 0.0
var _mount_from := Transform3D.IDENTITY


func _ready() -> void:
	_home_parent = get_parent()
	visual = Node3D.new()
	visual.name = "JadeVisual"
	add_child(visual)
	_build_model()


func _build_model() -> void:
	var ps := load(MODEL_PATH) as PackedScene
	if ps == null:
		push_warning("JadeDriver: Modell fehlt: " + MODEL_PATH)
		return
	_model = ps.instantiate() as Node3D
	# VRM schaut nach +Z, Godot-Vorwaerts (und die Fahrzeuge) nach -Z: Modell einmal drehen.
	var holder := Node3D.new()
	holder.rotation.y = PI
	visual.add_child(holder)
	holder.add_child(_model)
	var box := _local_mesh_aabb(_model)
	if box.size.y > 0.01:
		var s := STAND_HEIGHT / box.size.y
		_model.scale = Vector3.ONE * s
		_model.position = Vector3(0.0, -box.position.y * s, 0.0)
	_rig.setup(_model)


## AABB aller Meshes relativ zum Modell-Root (funktioniert auch ausserhalb des aktiven Baums).
func _local_mesh_aabb(root: Node3D) -> AABB:
	var total := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := mi.transform
		var p := mi.get_parent()
		while p != null and p != root:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b: AABB = xf * mi.mesh.get_aabb()
		if first:
			total = b
			first = false
		else:
			total = total.merge(b)
	return total


func is_driving() -> bool:
	return state == State.DRIVING


func is_mounting() -> bool:
	return state == State.MOUNTING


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


## Sitz relativ zum Auto-Knoten (beruecksichtigt Neigung/Federung des Chassis). Jade haengt am Auto selbst und
## nicht am Chassis, damit sie einen Umbau des Chassis (Fahrzeugwechsel) ueberlebt.
func _seat_in_car() -> Transform3D:
	var seat := _seat_transform()
	if _ride_car == null or not is_instance_valid(_ride_car):
		return seat
	var ch := _chassis_of(_ride_car)
	if ch == null or ch == _ride_car:
		return seat
	return _ride_car.global_transform.affine_inverse() * ch.global_transform * seat


## Fuesse der sitzenden Figur (chassis-lokal), analog zu GroupCar.seat_local() bei den NPC-Autos.
func _seat_transform() -> Transform3D:
	var k := STAND_HEIGHT / EYE_REF_HEIGHT
	return Transform3D(Basis.IDENTITY, Vector3(
		SEAT_EYE_LOCAL.x,
		SEAT_EYE_LOCAL.y - DRIVE_EYE_MODEL.y * k,
		SEAT_EYE_LOCAL.z + DRIVE_EYE_MODEL.z * k
	))


## Sofort auf den Fahrersitz (nach Garage / Laden / Menue).
func enter_car_instant(car: Node3D) -> void:
	if car == null or state == State.DRIVING:
		return
	_ride_car = car
	if get_parent() != car:
		reparent(car, false)
	transform = _seat_in_car()
	visual.transform = Transform3D.IDENTITY
	state = State.DRIVING
	_mount_phase = 0
	_pose = VrmRig.POSE_DRIVE


## Einsteigen mit Animation: zur Fahrertuer gehen -> in den Sitz gleiten. Mit await nutzbar.
func play_mount(car: Node3D) -> void:
	if car == null or state != State.ON_FOOT:
		mount_finished.emit()
		return
	_ride_car = car
	state = State.MOUNTING
	_mount_phase = 1
	_mount_t = 0.0
	_pose = VrmRig.POSE_WALK
	await mount_finished


## Wieder neben dem Auto abstellen (Aussteigen / Menue).
func dismount_to_car_side(car: Node3D) -> void:
	if state == State.ON_FOOT:
		return
	if car == null:
		car = _ride_car
	if _home_parent != null and get_parent() != _home_parent:
		reparent(_home_parent, false)
	visual.transform = Transform3D.IDENTITY
	state = State.ON_FOOT
	_mount_phase = 0
	_place_beside(car)
	_pose = VrmRig.POSE_IDLE
	_ride_car = null
	mount_finished.emit()


func spawn_beside_car(car: Node3D) -> void:
	if car == null:
		car = car_ref
	if _home_parent != null and get_parent() != _home_parent:
		reparent(_home_parent, false)
	visual.transform = Transform3D.IDENTITY
	state = State.ON_FOOT
	_mount_phase = 0
	_place_beside(car)
	_pose = VrmRig.POSE_IDLE


func _place_beside(car: Node3D) -> void:
	var side := Vector3.LEFT
	var fwd := Vector3.FORWARD
	var p := global_position
	if car != null and is_instance_valid(car):
		var b := car.global_transform.basis
		side = -b.x
		side.y = 0.0
		side = side.normalized() if side.length_squared() > 0.001 else Vector3.LEFT
		fwd = -b.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
		p = car.global_position + side * 2.55 - fwd * 0.75
	p.y = _ground_y(p, p.y)
	global_position = p
	rotation = Vector3(0.0, atan2(-fwd.x, -fwd.z), 0.0)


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
			var np := global_position + dir * minf(dist, 2.6 * dt)
			np.y = _ground_y(np, global_position.y)
			global_position = np
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-10.0 * dt))
			return
		# Phase 2: am Fahrzeug haengen und in den Sitz gleiten.
		reparent(car, true)
		_mount_from = transform
		_mount_phase = 2
		_mount_t = 0.0
		_pose = VrmRig.POSE_DRIVE
		return
	_mount_t = minf(_mount_t + dt / 0.95, 1.0)
	var e := _mount_t * _mount_t * (3.0 - 2.0 * _mount_t)
	var target := _seat_in_car()
	var pos := _mount_from.origin.lerp(target.origin, e)
	pos.y += sin(PI * _mount_t) * 0.22
	var q := _mount_from.basis.get_rotation_quaternion().slerp(target.basis.get_rotation_quaternion(), e)
	transform = Transform3D(Basis(q), pos)
	if _mount_t >= 1.0:
		transform = target
		state = State.DRIVING
		_mount_phase = 0
		_pose = VrmRig.POSE_DRIVE
		mount_finished.emit()


func _update_drive(dt: float) -> void:
	if _ride_car == null or not is_instance_valid(_ride_car):
		dismount_to_car_side(null)
		return
	transform = _seat_in_car()
	var speed := maxf(0.0, float(_ride_car.get("speed_kmh")))
	var steer := float(_ride_car.get("current_steer_angle"))
	var speed_t := clampf(speed / 260.0, 0.0, 1.0)
	# Oberkoerper neigt sich leicht in die Kurve, bei hohem Tempo vibriert sie minimal.
	var k := 1.0 - exp(-7.0 * dt)
	visual.rotation.z = lerp_angle(visual.rotation.z, clampf(steer * 0.22, -0.10, 0.10), k)
	visual.rotation.x = lerp_angle(visual.rotation.x, -0.02 - speed_t * 0.055, k)
	visual.position.y = sin(_time * 31.0) * 0.0022 * speed_t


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
	_time += delta
	_update_visibility()
	match state:
		State.DRIVING:
			_update_drive(delta)
		State.MOUNTING:
			_update_mount(delta)
	if _rig.is_ready():
		_rig.update(_pose, _time, delta)


## In Cockpit- und Motorhaubenkamera blockiert der Kopf die Sicht: dann ausblenden.
func _update_visibility() -> void:
	if visual == null:
		return
	if camera_ref == null:
		visual.visible = true
		return
	var m: int = camera_ref.current_mode
	var hide := (m == ChaseCamera.CameraMode.COCKPIT or m == ChaseCamera.CameraMode.HOOD_CAM) \
		and not camera_ref.orbit_mode and not camera_ref.inspect_mode and not camera_ref.on_foot_mode
	visual.visible = not hide
