class_name DestructibleProp
extends RigidBody3D
## Lightweight, zero-idle-CPU destructible street prop for Midnight Society.
## Stays frozen (freeze = true) at 0.00ms physics cost until struck by a vehicle,
## then launches cleanly with bounded active-body budget and auto-settles after 3.5s.

enum PropType {
	BOLLARD,
	TRAFFIC_CONE,
	TRASH_BIN,
	ROAD_BARRIER,
	STREET_SIGN,
}

const MAX_ACTIVE_DYNAMIC := 16
static var _active_props: Array[DestructibleProp] = []
## Optionaler Beobachter fuer Sachschaden: Callable(position: Vector3, speed_ms: float, body: Node).
## Der SocialBridge nutzt das, damit Augenzeugen den Sachschaden weitererzaehlen koennen.
static var hit_hook: Callable = Callable()

var prop_type: int = PropType.BOLLARD
var _triggered: bool = false
var _settle_timer: float = 0.0
var _trigger_area: Area3D


func setup(p_type: int, world_pos: Vector3, yaw_rad: float = 0.0) -> void:
	prop_type = p_type
	position = world_pos
	rotation.y = yaw_rad
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	can_sleep = true
	linear_damp = 0.35
	angular_damp = 0.45
	collision_layer = 4
	collision_mask = 1 | 4 # Collide with world & other props, never snag car chassis hard

	var col_size := Vector3(0.32, 0.85, 0.32)
	var col_y := 0.425
	mass = 18.0

	var steel_mat := MaterialLibrary.get_dark_steel_material()
	var white_ref := MaterialLibrary.get_reflective_stripe_material(Color(0.95, 0.96, 0.98))
	var amber_ref := MaterialLibrary.get_reflective_stripe_material(Color(1.0, 0.46, 0.08))

	match prop_type:
		PropType.BOLLARD:
			mass = 24.0
			col_size = Vector3(0.26, 0.88, 0.26)
			col_y = 0.44
			_add_cyl(0.095, 0.105, 0.86, Vector3(0.0, 0.43, 0.0), steel_mat)
			_add_cyl(0.100, 0.100, 0.11, Vector3(0.0, 0.72, 0.0), amber_ref)
			_add_cyl(0.102, 0.085, 0.05, Vector3(0.0, 0.87, 0.0), steel_mat)

		PropType.TRAFFIC_CONE:
			mass = 6.0
			col_size = Vector3(0.42, 0.72, 0.42)
			col_y = 0.36
			_add_box(Vector3(0.44, 0.05, 0.44), Vector3(0.0, 0.025, 0.0), steel_mat)
			_add_cyl(0.055, 0.175, 0.68, Vector3(0.0, 0.37, 0.0), amber_ref)
			_add_cyl(0.092, 0.120, 0.14, Vector3(0.0, 0.46, 0.0), white_ref)

		PropType.TRASH_BIN:
			mass = 28.0
			col_size = Vector3(0.58, 0.98, 0.58)
			col_y = 0.49
			_add_box(Vector3(0.54, 0.84, 0.54), Vector3(0.0, 0.42, 0.0), steel_mat)
			_add_box(Vector3(0.60, 0.14, 0.60), Vector3(0.0, 0.91, 0.0), MaterialLibrary.get_concrete_material(Color(0.28, 0.30, 0.34)))
			_add_box(Vector3(0.56, 0.05, 0.56), Vector3(0.0, 0.78, 0.0), amber_ref)

		PropType.ROAD_BARRIER:
			mass = 22.0
			col_size = Vector3(1.65, 0.95, 0.38)
			col_y = 0.475
			for sx in [-0.68, 0.68]:
				_add_box(Vector3(0.08, 0.92, 0.34), Vector3(sx, 0.46, 0.0), steel_mat)
			_add_box(Vector3(1.62, 0.24, 0.06), Vector3(0.0, 0.76, 0.0), amber_ref)
			_add_box(Vector3(1.56, 0.10, 0.07), Vector3(0.0, 0.76, 0.0), white_ref)
			_add_box(Vector3(1.62, 0.14, 0.05), Vector3(0.0, 0.44, 0.0), steel_mat)

		PropType.STREET_SIGN:
			mass = 20.0
			col_size = Vector3(0.55, 2.50, 0.25)
			col_y = 1.25
			_add_cyl(0.036, 0.040, 2.45, Vector3(0.0, 1.225, 0.0), steel_mat)
			var sign_mat := MaterialLibrary.get_reflective_stripe_material(Color(0.14, 0.52, 0.88))
			_add_box(Vector3(0.62, 0.62, 0.03), Vector3(0.0, 2.22, 0.02), sign_mat)
			_add_box(Vector3(0.54, 0.08, 0.036), Vector3(0.0, 2.22, 0.025), white_ref)

	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = col_size
	col.shape = sh
	col.position = Vector3(0.0, col_y, 0.0)
	add_child(col)

	# Lightweight wake-up trigger Area3D (0 physics cost until a vehicle actually overlaps!)
	_trigger_area = Area3D.new()
	_trigger_area.monitoring = true
	_trigger_area.monitorable = false
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 1
	var ac := CollisionShape3D.new()
	var ash := BoxShape3D.new()
	ash.size = col_size + Vector3(0.45, 0.30, 0.45)
	ac.shape = ash
	ac.position = Vector3(0.0, col_y, 0.0)
	_trigger_area.add_child(ac)
	_trigger_area.body_entered.connect(_on_vehicle_hit)
	add_child(_trigger_area)


func _on_vehicle_hit(body: Node) -> void:
	if _triggered or not (body is RigidBody3D):
		return
	var rb := body as RigidBody3D
	var speed := rb.linear_velocity.length()
	if speed < 2.2:
		return

	_triggered = true
	if hit_hook.is_valid():
		hit_hook.call(global_position, speed, body)
	if _trigger_area:
		_trigger_area.set_deferred("monitoring", false)

	# Enforce strict active-physics cap so Apple Silicon M4 stays locked at 60 FPS!
	_prune_active_pool()
	while _active_props.size() >= MAX_ACTIVE_DYNAMIC:
		var oldest: DestructibleProp = _active_props.pop_front()
		if is_instance_valid(oldest):
			oldest._force_sleep()
	_active_props.append(self)

	set_deferred("freeze", false)
	var hit_dir := (global_position - rb.global_position)
	hit_dir.y = 0.0
	if hit_dir.length_squared() < 0.01:
		hit_dir = rb.linear_velocity.normalized()
	else:
		hit_dir = hit_dir.normalized()

	var launch_vel := rb.linear_velocity * 0.85 + hit_dir * clampf(speed * 0.42, 4.0, 16.0) + Vector3(0.0, clampf(speed * 0.24, 2.5, 9.0), 0.0)
	var spin := Vector3(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0), randf_range(-10.0, 10.0))
	call_deferred("_apply_launch", launch_vel, spin)
	_settle_timer = 3.6
	set_physics_process(true)


func _apply_launch(vel: Vector3, spin: Vector3) -> void:
	linear_velocity = vel
	angular_velocity = spin


func _ready() -> void:
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not _triggered:
		set_physics_process(false)
		return
	_settle_timer -= delta
	if _settle_timer <= 0.0:
		_force_sleep()


func _force_sleep() -> void:
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	set_physics_process(false)
	_active_props.erase(self)


static func _prune_active_pool() -> void:
	var kept: Array[DestructibleProp] = []
	for p in _active_props:
		if is_instance_valid(p) and not p.freeze:
			kept.append(p)
	_active_props = kept


func _add_box(sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 135.0
	add_child(mi)


func _add_cyl(r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 10
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 135.0
	add_child(mi)
