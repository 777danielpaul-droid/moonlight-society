class_name PoliceCar
extends CharacterBody3D
## High-Speed Realistic Police Interceptor (Stealth BMW M3 CS Touring Pursuit Unit).
## Uses the real high-poly 2025_bmw_m3_cs_touring.glb with gloss stealth interceptor black paint,
## front carbon ramming push-bar and an animated flashing red & blue LED roof lightbar
## reflecting off wet asphalt!

const POLICE_CAR_GLB := "res://assets/models/cars_realistic/2025_bmw_m3_cs_touring.glb"
## Lack-Materialien des M3-Modells, die schwarz ueberschrieben werden (Scheiben, Raeder, Lichter bleiben original).
const PAINT_MATERIALS := ["Paint", "Coloured"]
static var _car_scene: PackedScene

var target_car: CarController
var max_pursuit_speed: float = 58.0
var flank_offset: float = 0.0

var _speed: float = 0.0
var _flash_time: float = 0.0
var _red_mat: StandardMaterial3D
var _blue_mat: StandardMaterial3D
var _siren_light: OmniLight3D


func _ready() -> void:
	_build_interceptor_mesh()


func _build_interceptor_mesh() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 1.35, 4.70)
	col.shape = box
	col.position = Vector3(0.0, 0.70, 0.0)
	add_child(col)

	if not _car_scene:
		_car_scene = load(POLICE_CAR_GLB) as PackedScene

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.08, 0.09, 0.13)
	body_mat.metallic = 0.65
	body_mat.roughness = 0.16
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 1.0

	if _car_scene:
		var holder := Node3D.new()
		# Das M3-Modell steht aufrecht und zeigt mit der Nase nach +Z -> 180 Grad drehen, Nase nach -Z (Godot-Vorwaerts).
		holder.rotation.y = PI
		add_child(holder)

		var inst := _car_scene.instantiate()
		holder.add_child(inst)
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			for si in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(si)
				if m != null and PAINT_MATERIALS.has(m.resource_name):
					mi.set_surface_override_material(si, body_mat)

	# Heavy tactical front ramming push-bar
	_add_box(Vector3(1.52, 0.28, 0.18), Vector3(0.0, 0.42, -2.38), MaterialLibrary.get_carbon_fiber_material())

	# Sleek aerodynamic Red & Blue LED Police Roof Lightbar
	_red_mat = StandardMaterial3D.new()
	_red_mat.albedo_color = Color(1.0, 0.06, 0.08)
	_red_mat.emission_enabled = true
	_red_mat.emission = Color(1.0, 0.05, 0.08)
	_red_mat.emission_energy_multiplier = 8.5

	_blue_mat = StandardMaterial3D.new()
	_blue_mat.albedo_color = Color(0.06, 0.44, 1.0)
	_blue_mat.emission_enabled = true
	_blue_mat.emission = Color(0.08, 0.48, 1.0)
	_blue_mat.emission_energy_multiplier = 8.5

	_add_box(Vector3(1.12, 0.05, 0.24), Vector3(0.0, 1.49, 0.05), MaterialLibrary.get_carbon_fiber_material())
	_add_box(Vector3(0.50, 0.12, 0.22), Vector3(-0.30, 1.57, 0.05), _red_mat)
	_add_box(Vector3(0.50, 0.12, 0.22), Vector3(0.30, 1.57, 0.05), _blue_mat)

	_siren_light = OmniLight3D.new()
	_siren_light.position = Vector3(0.0, 2.05, 0.05)
	_siren_light.light_color = Color(1.0, 0.1, 0.12)
	_siren_light.light_energy = 9.5
	_siren_light.omni_range = 32.0
	add_child(_siren_light)


func _physics_process(delta: float) -> void:
	_flash_time += delta * 12.0
	var red_on := int(_flash_time) % 2 == 0
	if _red_mat and _blue_mat and _siren_light:
		_red_mat.emission_energy_multiplier = 10.0 if red_on else 0.5
		_blue_mat.emission_energy_multiplier = 0.5 if red_on else 10.0
		_siren_light.light_color = Color(1.0, 0.08, 0.12) if red_on else Color(0.08, 0.48, 1.0)

	if not target_car:
		return

	var lead_time := clampf(global_position.distance_to(target_car.global_position) / 55.0, 0.1, 1.1)
	var intercept := target_car.global_position + target_car.linear_velocity * lead_time * 0.55
	var right_player := target_car.global_transform.basis.x
	intercept += right_player * flank_offset

	var to_target := intercept - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	var desired_dir := to_target.normalized() if dist > 0.2 else -global_transform.basis.z

	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()

	var angle_err := atan2(fwd.cross(desired_dir).y, clampf(fwd.dot(desired_dir), -1.0, 1.0))
	rotation.y += clampf(angle_err * 3.4, -2.5, 2.5) * delta

	var player_spd := target_car.speed_kmh / 3.6
	var desired_spd := clampf(player_spd + 10.0, 26.0, max_pursuit_speed)
	if dist < 9.0 and player_spd < 10.0:
		desired_spd = 7.0

	desired_spd *= clampf(1.0 - absf(angle_err) * 0.42, 0.45, 1.0)
	if _speed < desired_spd:
		_speed = minf(desired_spd, _speed + 20.0 * delta)
	else:
		_speed = maxf(desired_spd, _speed - 24.0 * delta)

	velocity = (-global_transform.basis.z) * _speed
	velocity.y = -9.8 if not is_on_floor() else -1.5
	move_and_slide()

	if dist < 4.2 and target_car.global_position.distance_to(global_position) < 4.5:
		var push_dir := (target_car.global_position - global_position).normalized()
		push_dir.y = 0.0
		target_car.apply_central_impulse(push_dir * 420.0 * delta * 60.0)


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
