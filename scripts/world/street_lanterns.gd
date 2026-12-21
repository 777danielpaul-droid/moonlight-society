extends Node3D
## Strassenlaternen mit echter Kollision, die man umfahren kann.
##
## Die Laternen werden weiter als MultiMesh gezeichnet (3 Draw-Calls fuer die ganze Stadt). Dieses Skript legt
## um die Kamera herum (ACTIVE_RANGE) fuer jede Laterne einen eingefrorenen RigidBody3D mit duenner Kapsel an:
##  - langsam dagegen gefahren: die Laterne steht fest, das Auto prallt ab (wie eine Wand),
##  - schnell (>= KNOCK_SPEED) : die Laterne kippt um, das Licht daneben geht aus, Society bekommt die Meldung
##    (ueber DestructibleProp.hit_hook, wie bei Pollern und Schildern).
## Umgefallene Laternen bleiben liegen. Ausserhalb der Reichweite kostet eine Laterne nichts.

const ACTIVE_RANGE := 75.0
const RELEASE_RANGE := 95.0
const CHECK_INTERVAL := 0.3
const KNOCK_SPEED := 8.0          # m/s, ca. 29 km/h
const POLE_H := 5.1
const POLE_R := 0.17
const MAX_FALLEN := 48
const PART_OFFSETS: Array[Vector3] = [Vector3(0.0, 2.55, 0.0), Vector3(0.0, 5.25, 0.0), Vector3(0.0, 5.62, 0.0)]
const PART_NAMES: Array[String] = ["LanternPoles", "LanternGlobes", "LanternCaps"]

var _xfs: Array[Transform3D] = []
var _parts: Array[MultiMeshInstance3D] = []
var _lights: Array[OmniLight3D] = []
var _iron: Material
var _active := {}        # Index -> LanternBody
var _knocked := {}       # Index -> true (bleibt umgefallen)
var _fallen: Array[LanternBody] = []
var _timer := 0.0
var _watch := {}         # Index -> Array[RigidBody3D] (Fahrzeuge im Ausloeser)


class LanternBody extends RigidBody3D:
	var index := -1
	var globe: MeshInstance3D
	var iron: Material
	var knocked := false
	var _age := 0.0

	func knock_over(dir: Vector3, speed: float, car_vel: Vector3) -> void:
		knocked = true
		collision_layer = 4          # Auto (Maske 1) sieht die liegende Laterne nicht mehr -> kein Haengenbleiben
		collision_mask = 1
		freeze = false
		var axis := Vector3.UP.cross(dir)
		if axis.length_squared() < 0.001:
			axis = Vector3.RIGHT
		linear_velocity = dir * clampf(speed * 0.22, 1.5, 5.0) + Vector3(0.0, 0.8, 0.0) + car_vel * 0.12
		angular_velocity = axis.normalized() * clampf(speed * 0.28, 2.6, 5.5)
		if globe != null and iron != null:
			globe.material_override = iron      # liegt dunkel da, leuchtet nicht mehr
		_age = 0.0
		set_physics_process(true)

	func _physics_process(delta: float) -> void:
		if not knocked:
			set_physics_process(false)
			return
		_age += delta
		if _age > 6.0 or (_age > 2.0 and linear_velocity.length() < 0.12 and angular_velocity.length() < 0.12):
			freeze = true
			collision_layer = 0          # liegt als Deko am Boden, blockiert keine Strasse
			collision_mask = 0
			set_physics_process(false)


## Baut die drei MultiMesh-Zeichnungen (Pfosten, Kugel, Kappe) und haengt das
## Kollisions-/Umfahr-System unter `parent`. Stadt und Landstrasse nutzen damit
## exakt dieselbe Optik, Kollision und Schadensmeldung.
static func build(parent: Node3D, transforms: Array[Transform3D], lights: Array[OmniLight3D]) -> Node3D:
	if transforms.is_empty():
		return null
	var iron := MaterialLibrary.get_wrought_iron_material()
	var warm_glow := MaterialLibrary.get_warm_lantern_material(4.4)

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.08
	pole_mesh.bottom_radius = 0.16
	pole_mesh.height = 5.1
	pole_mesh.radial_segments = 10
	pole_mesh.material = iron

	var globe_mesh := SphereMesh.new()
	globe_mesh.radius = 0.28
	globe_mesh.height = 0.62
	globe_mesh.radial_segments = 10
	globe_mesh.rings = 6
	globe_mesh.material = warm_glow

	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.04
	cap_mesh.bottom_radius = 0.38
	cap_mesh.height = 0.24
	cap_mesh.radial_segments = 8
	cap_mesh.material = iron

	var pole_xfs: Array[Transform3D] = []
	var globe_xfs: Array[Transform3D] = []
	var cap_xfs: Array[Transform3D] = []
	for xf in transforms:
		pole_xfs.append(xf * Transform3D(Basis.IDENTITY, PART_OFFSETS[0]))
		globe_xfs.append(xf * Transform3D(Basis.IDENTITY, PART_OFFSETS[1]))
		cap_xfs.append(xf * Transform3D(Basis.IDENTITY, PART_OFFSETS[2]))

	_add_multimesh(parent, PART_NAMES[0], pole_mesh, pole_xfs, 230.0)
	_add_multimesh(parent, PART_NAMES[1], globe_mesh, globe_xfs, 290.0)
	_add_multimesh(parent, PART_NAMES[2], cap_mesh, cap_xfs, 220.0)

	var sys_script := load("res://scripts/world/street_lanterns.gd") as GDScript
	var lantern_sys := sys_script.new() as Node3D
	lantern_sys.name = "StreetLanterns"
	parent.add_child(lantern_sys)
	lantern_sys.call("setup", transforms, parent, lights)
	return lantern_sys


static func _add_multimesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xfs: Array[Transform3D],
	vis_end: float
) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	parent.add_child(mmi)


func setup(xfs: Array[Transform3D], life_root: Node3D, lights: Array[OmniLight3D]) -> void:
	_xfs = xfs
	_lights = lights
	for nm in PART_NAMES:
		var n := life_root.get_node_or_null(nm) as MultiMeshInstance3D
		if n == null:
			push_warning("StreetLanterns: MultiMesh '%s' fehlt, Laternen-Kollision aus." % nm)
			_xfs = []
			return
		_parts.append(n)
	_iron = (_parts[0].multimesh.mesh as PrimitiveMesh).material
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	# Jeden Frame: Fahrzeuge im Ausloeser. Wird ein Fahrzeug erst im Ausloeser schnell, faellt die Laterne trotzdem.
	if not _watch.is_empty():
		for i in _watch.keys():
			if _knocked.has(i) or not _active.has(i):
				_watch.erase(i)
				continue
			for rb in (_watch[i] as Array):
				if is_instance_valid(rb) and (rb as RigidBody3D).linear_velocity.length() >= KNOCK_SPEED:
					_knock(i, rb)
					break
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_INTERVAL
	var cam := get_viewport().get_camera_3d()
	if cam == null or _xfs.is_empty():
		return
	var cp := cam.global_position
	for i in range(_xfs.size()):
		if _knocked.has(i):
			continue
		var o := _xfs[i].origin
		var d2 := (o.x - cp.x) * (o.x - cp.x) + (o.z - cp.z) * (o.z - cp.z)
		if _active.has(i):
			if d2 > RELEASE_RANGE * RELEASE_RANGE:
				_despawn(i)
		elif d2 < ACTIVE_RANGE * ACTIVE_RANGE:
			_spawn(i)


func _spawn(i: int) -> void:
	var b := LanternBody.new()
	b.index = i
	b.name = "Laterne_%d" % i
	b.mass = 140.0
	b.freeze = true
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.collision_layer = 1
	b.collision_mask = 1
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0.0, 0.7, 0.0)     # tief, damit sie ueber den Fuss kippt
	b.iron = _iron
	b.transform = _xfs[i]

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = POLE_R
	cap.height = POLE_H
	col.shape = cap
	col.position = Vector3(0.0, POLE_H * 0.5, 0.0)
	b.add_child(col)

	for k in range(3):
		var mi := MeshInstance3D.new()
		mi.mesh = _parts[k].multimesh.mesh
		mi.position = PART_OFFSETS[k]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(mi)
		if k == 1:
			b.globe = mi

	# Ausloeser: etwas groesser als die Kapsel, Messung der Fahrzeuggeschwindigkeit beim Eintritt
	var trig := Area3D.new()
	trig.monitoring = true
	trig.monitorable = false
	trig.collision_layer = 0
	trig.collision_mask = 1
	var ac := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = POLE_R + 1.9      # ~1,9 m Vorlauf: bei 50 km/h bleiben ~0,13 s, um die Stange freizugeben
	cyl.height = 3.2
	ac.shape = cyl
	ac.position = Vector3(0.0, 1.7, 0.0)
	trig.add_child(ac)
	trig.body_entered.connect(_on_body_entered.bind(i))
	trig.body_exited.connect(_on_body_exited.bind(i))
	b.add_child(trig)

	add_child(b)
	_active[i] = b
	_set_instance_visible(i, false)


func _despawn(i: int) -> void:
	var b: LanternBody = _active[i]
	_active.erase(i)
	if is_instance_valid(b):
		b.queue_free()
	_set_instance_visible(i, true)


func _set_instance_visible(i: int, vis: bool) -> void:
	for k in range(3):
		var xf := _xfs[i] * Transform3D(Basis.IDENTITY, PART_OFFSETS[k])
		if not vis:
			xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), xf.origin)
		_parts[k].multimesh.set_instance_transform(i, xf)


func _on_body_entered(body: Node, i: int) -> void:
	if _knocked.has(i) or not _active.has(i) or not (body is RigidBody3D) or body is LanternBody:
		return
	var arr: Array = _watch.get(i, [])
	if not arr.has(body):
		arr.append(body)
	_watch[i] = arr
	if (body as RigidBody3D).linear_velocity.length() >= KNOCK_SPEED:
		_knock(i, body as RigidBody3D)


func _on_body_exited(body: Node, i: int) -> void:
	if _watch.has(i):
		(_watch[i] as Array).erase(body)
		if (_watch[i] as Array).is_empty():
			_watch.erase(i)


func _knock(i: int, rb: RigidBody3D) -> void:
	if _knocked.has(i) or not _active.has(i):
		return
	var lb: LanternBody = _active[i]
	var speed := rb.linear_velocity.length()
	_knocked[i] = true
	_watch.erase(i)
	var dir := rb.linear_velocity
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.01 else (lb.global_position - rb.global_position).normalized()
	_kill_light_near(lb.global_position)
	if DestructibleProp.hit_hook.is_valid():
		DestructibleProp.hit_hook.call(lb.global_position, speed, rb)
	lb.add_collision_exception_with(rb)          # das Auto, das sie umfaehrt, wird nicht von der Stange gebremst
	_fallen.append(lb)
	while _fallen.size() > MAX_FALLEN:
		var old: LanternBody = _fallen.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	lb.call_deferred("knock_over", dir, speed, rb.linear_velocity)


func _kill_light_near(pos: Vector3) -> void:
	var best: OmniLight3D = null
	var best_d := 7.0
	for ol in _lights:
		if not is_instance_valid(ol) or ol.light_energy <= 0.0:
			continue
		var d := Vector2(ol.global_position.x - pos.x, ol.global_position.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = ol
	if best != null:
		best.light_energy = 0.0
