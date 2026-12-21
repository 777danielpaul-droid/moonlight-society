class_name CarController
extends RigidBody3D
## Planted, wobble-free RigidBody3D arcade-sim vehicle physics for Moonlight Society.
## Uses 4-wheel RayCast road-surface alignment + critically-damped zero-bounce suspension
## + analytic lateral grip/drift solver so the car feels glued to the wet asphalt,
## responsive at 340+ km/h, and effortlessly controllable in NFS-Heat-style drifts.

signal drift_banked(points: int)
signal gear_shifted(new_gear: int)
signal nitro_refilled()
signal damage_taken(amount: float, new_health: float, zone: String)
signal car_repaired()
signal engine_blown_event()

# Performance & Tuning Parameters (updated live from GameState)
var accel_rate_base: float = 21.5      # m/s^2 (~0-100 km/h in ~3.0s)
var max_speed_kmh: float = 340.0
var brake_decel_base: float = 34.0     # m/s^2
var grip_multiplier: float = 1.0
var drift_multiplier: float = 1.0
var agility_mult: float = 1.0          # Lenkreaktion-Faktor (Katalog "base_agility")
var taper_exp_car: float = 2.6         # Beschleunigungsabfall zur Hoechstgeschwindigkeit (Katalog "taper_exp")
var nitro_accel_bonus: float = 17.5    # m/s^2 boost surge
var nitro_speed_bonus_kmh: float = 52.0
var has_nitro: bool = true
var _is_economy_car: bool = false
var _gear_max_speeds: Array[float] = [68.0, 114.0, 162.0, 212.0, 264.0, 316.0, 390.0]
var ride_height_offset: float = -0.02
var wheel_radius: float = 0.35

const WHEEL_OFFSETS: Array[Vector3] = [
	Vector3(-0.92, 0.55, -1.32), # FL
	Vector3(0.92, 0.55, -1.32),  # FR
	Vector3(-0.95, 0.55, 1.38),  # RL
	Vector3(0.95, 0.55, 1.38),   # RR
]

const GEAR_MAX_SPEEDS: Array[float] = [68.0, 114.0, 162.0, 212.0, 264.0, 316.0, 390.0]
## Drehzahlgrenzen: Serienwert -> Wert mit Motor-Upgrade Stufe 4.
## Valhalla/Ferrari drehen voll getunt bis 11.000, BMW M4/SVJ bis 10.000 U/min.
const CAR_REDLINES: Dictionary = {
	"e_scooter": {"stock": 7000.0, "tuned": 7800.0},
	"peugeot_106_rallye": {"stock": 6800.0, "tuned": 8000.0},
	"ferrari_f8_lbwk": {"stock": 9000.0, "tuned": 11000.0},
	"bmw_m4_redeyes": {"stock": 8200.0, "tuned": 10000.0},
	"lamborghini_aventador": {"stock": 8500.0, "tuned": 10000.0},
	"aston_martin_valhalla": {"stock": 9000.0, "tuned": 11000.0},
	"subaru_wrx_sti": {"stock": 7600.0, "tuned": 8800.0},
	"huracan_falcon": {"stock": 8500.0, "tuned": 10000.0},
	"brabus_g700": {"stock": 6400.0, "tuned": 7600.0},
	"urus_absolut": {"stock": 6800.0, "tuned": 8000.0},
}

# Public telemetry for HUD, Audio, Effects, Camera
var speed_kmh: float = 0.0
var forward_speed: float = 0.0
var lateral_speed: float = 0.0
var rpm: float = 1100.0
var redline_rpm: float = 8450.0
var engine_blow_rpm: float = 10000.0
var current_gear: int = 1
var nitro_amount: float = 100.0
var nitro_active: bool = false
var is_drifting: bool = false
var drift_angle_deg: float = 0.0
var slip_intensity: float = 0.0
var wheel_spin_intensity: float = 0.0   # 0..1 – Reifen durchdrehen / Slides fuer Reifenquietschen
var contact_duration: float = 0.0       # aktive Karosserie-Beruehrung (fuer Crash-Sound-Komposition)
var current_steer_angle: float = 0.0
var is_braking: bool = false
var throttle_input: float = 0.0
var brake_input: float = 0.0
var handbrake_active: bool = false
var grounded_wheels: int = 0
var controls_enabled: bool = true

# Vehicle Damage Model (0..100% health + real 3D localized dents, scratches & glass cracks)
var car_health: float = 100.0
var zone_damage: Dictionary = {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}

# Hochdrehender Ferrari-Motor: im sechsten Gang kein Drehzahlbegrenzer.
# Ueber der dynamischen Ueberdrehgrenze (rote Linie + ~1000 U/min) platzt der Motor.
static var _blown_cars: Dictionary = {}
var engine_blown: bool = false
var _is_performance_car: bool = false
var _prev_horiz_vel: Vector3 = Vector3.ZERO
var _prev_lin_vel: Vector3 = Vector3.ZERO
var _damage_cooldown: float = 0.0
var _scrape_cooldown: float = 0.0
var _last_contact_local: Vector3 = Vector3.ZERO
var _last_contact_inward: Vector3 = Vector3.ZERO
var _has_recent_contact: bool = false
var _no_contact_time: float = 0.0
var _spark_emitter: GPUParticles3D

# Drift scoring
var active_drift_points: float = 0.0
var drift_multiplier_combo: float = 1.0
var drift_grace_timer: float = 0.0
var total_session_drift: int = 0

# Internal state
var _wheel_visual_offsets: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wheel_world_contacts: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _wheel_grounded: Array[bool] = [false, false, false, false]
var _wheel_spin: float = 0.0
var _rear_wheel_spin: float = 0.0
var _smooth_pitch: float = 0.0
var _smooth_roll: float = 0.0
var _current_lat_grip: float = 11.5
var _smooth_steer_input: float = 0.0
var _last_gear: int = 1
var _smooth_yaw_rate: float = 0.0
var _drift_sustain: float = 0.0

var visual_builder: CarVisualBuilder
var _raycasts: Array[RayCast3D] = []
var _smoke_emitters: Array[GPUParticles3D] = []
var _spray_emitters: Array[GPUParticles3D] = []


func _ready() -> void:
	add_to_group("vehicle")   # NPCs erkennen so herannahende Fahrzeuge (NPCKnockdown)
	mass = 1420.0
	gravity_scale = 1.0
	linear_damp = 0.0
	angular_damp = 0.0
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 6

	# Smooth low-friction chassis collider well above road height so it NEVER scrapes asphalt
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.05
	phys_mat.bounce = 0.02
	physics_material_override = phys_mat

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 0.72, 4.42)
	col.shape = box
	col.position = Vector3(0.0, 0.54, 0.0)
	add_child(col)

	# 4 ground-sampling RayCasts for exact road contact & ramp/mountain slope following
	for i in range(4):
		var rc := RayCast3D.new()
		rc.name = "WheelRay_%d" % i
		rc.position = WHEEL_OFFSETS[i]
		rc.target_position = Vector3(0.0, -1.35, 0.0)
		rc.enabled = true
		rc.exclude_parent = true
		add_child(rc)
		_raycasts.append(rc)

	visual_builder = CarVisualBuilder.new()
	visual_builder.name = "VisualBuilder"
	add_child(visual_builder)

	_create_tire_smoke_emitters()
	_create_wet_spray_emitters()
	_create_impact_spark_emitter()
	apply_game_state_config()
	GameState.car_config_changed.connect(apply_game_state_config)


func apply_game_state_config() -> void:
	var cfg := GameState.get_current_car_config()
	var cat := GameState.get_current_car_catalog()

	var eng_lvl: int = int(cfg.get("engine_level", 1))
	var turbo_lvl: int = int(cfg.get("turbo_level", 1))
	var brake_lvl: int = int(cfg.get("brakes_level", 1))
	var tire_lvl: int = int(cfg.get("tires_level", 1))

	var base_power: float = float(cat.get("base_power", 1.0))
	var base_top: float = float(cat.get("base_top_speed", 340.0))
	var base_grip: float = float(cat.get("base_grip", 1.0))
	var base_drift: float = float(cat.get("base_drift", 1.0))
	agility_mult = float(cat.get("base_agility", 1.0))
	taper_exp_car = float(cat.get("taper_exp", 2.6))
	var cid: String = GameState.selected_car_id

	has_nitro = bool(cat.get("has_nitro", true))
	_is_economy_car = (cid == "peugeot_106_rallye" or cid == "e_scooter")
	_is_performance_car = (cid == "ferrari_f8_lbwk")
	engine_blown = bool(_blown_cars.get(cid, false))

	# Rote Linie skaliert mit dem Motor-Upgrade (Stufe 1 = Serie, Stufe 4 = voll getunt).
	var redline_def: Dictionary = CAR_REDLINES.get(cid, {"stock": 8450.0, "tuned": 8450.0})
	var tune_t := clampf(float(eng_lvl - 1) / 3.0, 0.0, 1.0)
	redline_rpm = lerpf(float(redline_def["stock"]), float(redline_def["tuned"]), tune_t)
	engine_blow_rpm = redline_rpm + maxf(1000.0, redline_rpm * 0.06)

	accel_rate_base = 22.0 * base_power * (1.0 + (eng_lvl - 1) * 0.14 + (turbo_lvl - 1) * 0.08)
	var spd_step_eng := 8.0 if _is_economy_car else 18.0
	var spd_step_turbo := 6.0 if _is_economy_car else 14.0
	max_speed_kmh = base_top + (eng_lvl - 1) * spd_step_eng + (turbo_lvl - 1) * spd_step_turbo
	var base_brake := 16.0 if cid == "e_scooter" else (20.5 if cid == "peugeot_106_rallye" else 34.0)
	brake_decel_base = base_brake * float(cat.get("base_brake", 1.0)) * (1.0 + (brake_lvl - 1) * 0.16)
	grip_multiplier = base_grip * (1.0 + (tire_lvl - 1) * 0.10)
	drift_multiplier = base_drift
	nitro_accel_bonus = (18.0 * (1.0 + (turbo_lvl - 1) * 0.14)) if has_nitro else 0.0
	nitro_speed_bonus_kmh = 52.0 if has_nitro else 0.0
	if _is_performance_car and has_nitro:
		# Nitro schiebt den Ferrari erst jenseits der 400 km/h - aber nur,
		# wenn man es im sechsten Gang zum exakten Zeitpunkt zuschaltet.
		nitro_speed_bonus_kmh = 110.0

	if cid == "e_scooter":
		_gear_max_speeds = [52.0]
	elif cid == "peugeot_106_rallye":
		# 5-Gang-Econobox mit moderater Endgeschwindigkeit (~150 km/h):
		# spürbar zügiger als vorher, aber weit entfernt von den Supercars.
		_gear_max_speeds = [38.0, 68.0, 96.0, 124.0, 156.0]
	elif cid == "aston_martin_valhalla":
		_gear_max_speeds = [74.0, 126.0, 184.0, 246.0, 312.0, 368.0, 432.0]
	elif _is_performance_car:
		# Genau SECHS Gaenge - der sechste hat keinen Drehzahlbegrenzer.
		_gear_max_speeds = [76.0, 128.0, 184.0, 244.0, 300.0, 380.0]
	else:
		_gear_max_speeds = GEAR_MAX_SPEEDS.duplicate()

	var rh_key: String = str(cfg.get("ride_height", "slammed"))
	match rh_key:
		"slammed":
			ride_height_offset = -0.025
		"rally":
			ride_height_offset = 0.045
		_:
			ride_height_offset = 0.0

	if visual_builder:
		visual_builder.build_car(GameState.selected_car_id, cfg, true)
		visual_builder.update_damage_visuals(car_health, zone_damage)


func _create_tire_smoke_emitters() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = MaterialLibrary.get_tire_smoke_material()

	# Smooth fade-in -> lush billowing mid-cloud -> gradual vapor dissipation
	var color_grad := Gradient.new()
	color_grad.offsets = PackedFloat32Array([0.0, 0.14, 0.55, 1.0])
	color_grad.colors = PackedColorArray([
		Color(0.95, 0.96, 1.0, 0.0),
		Color(0.92, 0.94, 1.0, 0.48),
		Color(0.82, 0.86, 0.96, 0.24),
		Color(0.75, 0.80, 0.92, 0.0),
	])
	var color_tex := GradientTexture1D.new()
	color_tex.gradient = color_grad

	# Organic cloud expansion from tight tire patch (0.45m) -> large soft billowing plume (3.1m)
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.42))
	scale_curve.add_point(Vector2(0.25, 1.15))
	scale_curve.add_point(Vector2(0.65, 2.25))
	scale_curve.add_point(Vector2(1.0, 3.10))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve

	for rear_idx in [2, 3]:
		var p := GPUParticles3D.new()
		p.name = "TireSmoke_%d" % rear_idx
		# Emit right at the rear tire-to-asphalt contact patch in world space!
		p.position = Vector3(WHEEL_OFFSETS[rear_idx].x * 0.96, -0.26, WHEEL_OFFSETS[rear_idx].z + 0.12)
		p.local_coords = false
		p.amount = 64
		p.lifetime = 1.65
		p.randomness = 0.28
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-30, -6, -30), Vector3(60, 18, 60))
		p.draw_pass_1 = quad

		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.22
		pm.direction = Vector3(0.0, 0.38, 1.0)
		pm.spread = 34.0
		pm.initial_velocity_min = 1.2
		pm.initial_velocity_max = 3.2
		pm.damping_min = 1.8
		pm.damping_max = 3.4
		pm.gravity = Vector3(0.0, 0.85, 0.0)
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		pm.angular_velocity_min = -48.0
		pm.angular_velocity_max = 48.0
		pm.scale_min = 0.85
		pm.scale_max = 1.25
		pm.scale_curve = scale_tex
		pm.color_ramp = color_tex
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.45
		pm.turbulence_noise_scale = 2.8
		p.process_material = pm

		add_child(p)
		_smoke_emitters.append(p)


func _create_wet_spray_emitters() -> void:
	# Fine aerodynamic rooster-tail water spray behind rear tires when driving fast on wet/rainy asphalt!
	var quad := QuadMesh.new()
	quad.size = Vector2(0.75, 0.75)
	quad.material = MaterialLibrary.get_tire_smoke_material()

	var color_grad := Gradient.new()
	color_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	color_grad.colors = PackedColorArray([
		Color(0.84, 0.88, 0.94, 0.0),
		Color(0.80, 0.86, 0.94, 0.30),
		Color(0.76, 0.82, 0.90, 0.14),
		Color(0.72, 0.78, 0.86, 0.0),
	])
	var color_tex := GradientTexture1D.new()
	color_tex.gradient = color_grad

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.30))
	scale_curve.add_point(Vector2(0.45, 0.95))
	scale_curve.add_point(Vector2(1.0, 1.85))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve

	for rear_idx in [2, 3]:
		var sp := GPUParticles3D.new()
		sp.name = "WetTireSpray_%d" % rear_idx
		sp.position = Vector3(WHEEL_OFFSETS[rear_idx].x * 0.96, -0.22, WHEEL_OFFSETS[rear_idx].z + 0.36)
		sp.local_coords = false
		sp.amount = 42
		sp.lifetime = 0.62
		sp.randomness = 0.25
		sp.emitting = false
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.visibility_aabb = AABB(Vector3(-25, -4, -25), Vector3(50, 12, 50))
		sp.draw_pass_1 = quad

		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.14
		pm.direction = Vector3(0.0, 0.42, 1.0)
		pm.spread = 24.0
		pm.initial_velocity_min = 2.5
		pm.initial_velocity_max = 6.2
		pm.gravity = Vector3(0.0, -4.5, 0.0)
		pm.damping_min = 2.4
		pm.damping_max = 4.2
		pm.scale_min = 0.7
		pm.scale_max = 1.15
		pm.scale_curve = scale_tex
		pm.color_ramp = color_tex
		sp.process_material = pm

		add_child(sp)
		_spray_emitters.append(sp)


func _create_impact_spark_emitter() -> void:
	var sp := GPUParticles3D.new()
	sp.name = "CollisionSparks"
	sp.position = Vector3(0.0, 0.55, -1.8)
	sp.local_coords = false
	sp.one_shot = true
	sp.explosiveness = 0.92
	sp.amount = 36
	sp.lifetime = 0.55
	sp.emitting = false
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 10, 24))

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.05, 0.05, 0.24)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.78, 0.22)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.62, 0.14)
	smat.emission_energy_multiplier = 6.0
	spark_mesh.material = smat
	sp.draw_pass_1 = spark_mesh

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.35
	pm.direction = Vector3(0.0, 0.5, 0.0)
	pm.spread = 85.0
	pm.initial_velocity_min = 6.5
	pm.initial_velocity_max = 15.0
	pm.gravity = Vector3(0.0, -16.0, 0.0)
	pm.damping_min = 1.2
	pm.damping_max = 2.8
	pm.scale_min = 0.6
	pm.scale_max = 1.35
	sp.process_material = pm

	add_child(sp)
	_spark_emitter = sp


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var n_contacts := state.get_contact_count()
	if n_contacts <= 0 or not visual_builder or not visual_builder.chassis_root:
		_has_recent_contact = false
		_no_contact_time += state.step
		if _no_contact_time > 0.18:
			contact_duration = 0.0
		return

	var ch := visual_builder.chassis_root
	var ch_inv_basis := ch.global_transform.basis.inverse()
	var pre_vel := _prev_lin_vel if _prev_lin_vel.length_squared() > state.linear_velocity.length_squared() else state.linear_velocity

	var best_impact := 0.0
	var best_scrape := 0.0
	var best_pos := Vector3.ZERO
	var best_inward := Vector3.ZERO
	var best_scrape_dir := Vector3(0.0, 0.0, 1.0)
	var found_body_hit := false

	for i in range(n_contacts):
		var world_n := state.get_contact_local_normal(i)
		# Skip flat road / ramp surface contacts (only wall, barrier, pole & vehicle collisions!)
		if absf(world_n.y) > 0.62:
			continue

		var world_pt := state.get_contact_collider_position(i)
		var local_pt := ch.to_local(world_pt)
		var inward_local := (ch_inv_basis * world_n).normalized()
		# Guarantee inward_local ALWAYS points into the chassis so dents crush INWARD!
		var to_center := Vector3(-local_pt.x, 0.55 - local_pt.y, -local_pt.z)
		if inward_local.dot(to_center) < 0.0:
			inward_local = -inward_local
			world_n = -world_n

		var col_vel := state.get_contact_collider_velocity_at_position(i)
		var rel_vel := pre_vel - col_vel
		var v_norm := maxf(0.0, -rel_vel.dot(world_n))
		var tang_vel := rel_vel - world_n * rel_vel.dot(world_n)
		var v_tang := tang_vel.length()

		found_body_hit = true
		if v_norm > best_impact or (v_norm >= best_impact - 0.5 and v_tang > best_scrape):
			best_impact = v_norm
			best_scrape = v_tang
			best_pos = local_pt
			best_inward = inward_local
			if v_tang > 0.4:
				best_scrape_dir = (ch_inv_basis * tang_vel).normalized()
			else:
				best_scrape_dir = Vector3(0.0, 0.0, 1.0)

	if not found_body_hit:
		_has_recent_contact = false
		_no_contact_time += state.step
		if _no_contact_time > 0.18:
			contact_duration = 0.0
		return

	# Kontaktdauer fuer den Crash-Sound: laufendes Streifen/Kraechen wird laenger
	# und intensiver abgemischt als ein kurzer Aufprall.
	_no_contact_time = 0.0
	contact_duration = minf(contact_duration + state.step, 6.0)

	_last_contact_local = best_pos
	_last_contact_inward = best_inward
	_has_recent_contact = true

	# Hard / medium impact -> real 3D crumpled dent (Beule) + deep scratches!
	if _damage_cooldown <= 0.0 and best_impact >= 4.0:
		apply_localized_impact(best_pos, best_inward, best_impact, best_scrape_dir, best_scrape)
	# Grazing wall / guardrail / car side-scrape -> elongated directional Kratzer + side sparks!
	elif _scrape_cooldown <= 0.0 and best_scrape >= 4.5:
		apply_localized_impact(best_pos, best_inward, maxf(best_impact, 2.2), best_scrape_dir, best_scrape, true)


func apply_localized_impact(
	car_local_pos: Vector3,
	car_local_inward: Vector3,
	impact_speed: float,
	scrape_dir: Vector3 = Vector3(0.0, 0.0, 1.0),
	scrape_speed: float = 0.0,
	is_scrape_only: bool = false
) -> void:
	var zone := "front"
	if absf(car_local_pos.z) >= absf(car_local_pos.x) * 1.45:
		zone = "front" if car_local_pos.z < 0.0 else "rear"
	else:
		zone = "left" if car_local_pos.x < 0.0 else "right"

	var dmg := 0.0
	if is_scrape_only:
		dmg = clampf((scrape_speed - 3.5) * 0.28, 1.2, 4.5)
		_scrape_cooldown = 0.24
	else:
		dmg = clampf((impact_speed - 3.2) * 1.55, 3.5, 26.0)
		_damage_cooldown = 0.28
		_scrape_cooldown = 0.22

	car_health = maxf(5.0, car_health - dmg)
	zone_damage[zone] = clampf(float(zone_damage.get(zone, 0.0)) + dmg / 58.0, 0.0, 1.0)

	if _spark_emitter:
		# Emit sparks right at the exact 3D impact/scrape contact point!
		_spark_emitter.position = Vector3(
			clampf(car_local_pos.x, -1.08, 1.08),
			clampf(car_local_pos.y - 0.35, 0.05, 0.85),
			clampf(car_local_pos.z, -2.28, 2.28)
		)
		_spark_emitter.restart()
		_spark_emitter.emitting = true

	if visual_builder:
		visual_builder.apply_localized_damage(car_local_pos, car_local_inward, impact_speed, scrape_dir, scrape_speed, car_health)
	damage_taken.emit(dmg, car_health, zone)


func apply_collision_damage(impact_dv: float, local_impulse: Vector3) -> void:
	if impact_dv < 5.8 or _damage_cooldown > 0.0:
		return
	var pos := _last_contact_local
	var inward := _last_contact_inward
	if not _has_recent_contact:
		var imp_dir := local_impulse.normalized() if local_impulse.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
		# Impulse points opposite the wall into the car -> contact sits on the opposite exterior face!
		pos = Vector3(-imp_dir.x * 1.0, 0.56, -imp_dir.z * 2.18)
		inward = imp_dir
	var local_vel := global_transform.basis.inverse() * _prev_lin_vel
	var scrape_vec := local_vel - inward * local_vel.dot(inward)
	var scrape_spd := scrape_vec.length()
	var scrape_dir := scrape_vec.normalized() if scrape_spd > 0.4 else Vector3(0.0, 0.0, 1.0)
	apply_localized_impact(pos, inward, impact_dv, scrape_dir, scrape_spd, false)


func repair_vehicle() -> void:
	car_health = 100.0
	zone_damage = {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
	if visual_builder:
		visual_builder.repair_damage_visuals()
	car_repaired.emit()


func get_repair_cost() -> int:
	if car_health >= 99.5:
		return 0
	return maxi(150, int(ceilf((100.0 - car_health) * 18.0)))


func reset_to_pose(pos: Vector3, yaw_rad: float) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = Vector3(pos.x, pos.y, pos.z)
	global_rotation = Vector3(0.0, yaw_rad, 0.0)
	reset_physics_interpolation()
	active_drift_points = 0.0
	drift_multiplier_combo = 1.0
	is_drifting = false
	_smooth_yaw_rate = 0.0
	_smooth_steer_input = 0.0
	_prev_horiz_vel = Vector3.ZERO
	_prev_lin_vel = Vector3.ZERO
	_damage_cooldown = 0.65
	_scrape_cooldown = 0.65
	_has_recent_contact = false
	contact_duration = 0.0
	_no_contact_time = 0.0
	wheel_spin_intensity = 0.0


func refill_nitro() -> void:
	nitro_amount = 100.0
	nitro_refilled.emit()


func get_rear_wheel_contacts() -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for idx in [2, 3]:
		res.append({
			"grounded": _wheel_grounded[idx],
			"position": _wheel_world_contacts[idx],
			"slip": slip_intensity,
		})
	return res


func _physics_process(delta: float) -> void:
	var dt := maxf(delta, 0.001)
	if _damage_cooldown > 0.0:
		_damage_cooldown = maxf(0.0, _damage_cooldown - dt)
	if _scrape_cooldown > 0.0:
		_scrape_cooldown = maxf(0.0, _scrape_cooldown - dt)

	# Fallback delta-V impact detection (complements _integrate_forces exact 3D contact sampling)
	var cur_horiz_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if _damage_cooldown <= 0.0 and get_contact_count() > 0:
		var dv_vec := cur_horiz_vel - _prev_horiz_vel
		var dv_mag := dv_vec.length()
		if dv_mag > 6.2 and _prev_horiz_vel.length() > 6.5:
			var local_dv := global_transform.basis.inverse() * dv_vec
			apply_collision_damage(dv_mag, local_dv)

	# 1. Read player input smoothly
	var raw_accel := 0.0
	var raw_brake := 0.0
	var raw_steer := 0.0
	handbrake_active = false
	var want_nitro := false

	if controls_enabled:
		raw_accel = Input.get_action_strength("accelerate")
		raw_brake = Input.get_action_strength("brake")
		raw_steer = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
		handbrake_active = Input.is_action_pressed("handbrake") or Input.is_key_pressed(KEY_SPACE)
		want_nitro = Input.is_action_pressed("nitro")

	throttle_input = raw_accel
	brake_input = raw_brake

	# Smooth responsive steering ramp (no jerky digital snap!)
	var steer_resp := 10.5 if absf(raw_steer) > 0.05 else 13.0
	_smooth_steer_input = lerpf(_smooth_steer_input, raw_steer, 1.0 - exp(-steer_resp * dt))

	# 2. Sample 4-wheel road contacts & average road normal
	grounded_wheels = 0
	var sum_ground_y := 0.0
	var sum_normal := Vector3.ZERO

	for i in range(4):
		var rc := _raycasts[i]
		rc.force_raycast_update()
		if rc.is_colliding():
			_wheel_grounded[i] = true
			grounded_wheels += 1
			var hit_pt := rc.get_collision_point()
			var hit_n := rc.get_collision_normal()
			_wheel_world_contacts[i] = hit_pt
			sum_ground_y += hit_pt.y
			sum_normal += hit_n
			_wheel_visual_offsets[i] = clampf(hit_pt.y - (global_position.y - 0.35), -0.06, 0.06)
		else:
			_wheel_grounded[i] = false
			_wheel_visual_offsets[i] = lerpf(_wheel_visual_offsets[i], -0.04, 1.0 - exp(-10.0 * dt))

	var car_basis := global_transform.basis
	var car_fwd := -car_basis.z
	var car_right := car_basis.x
	var car_up := car_basis.y

	# Project velocity into car forward & lateral axes
	forward_speed = linear_velocity.dot(car_fwd)
	lateral_speed = linear_velocity.dot(car_right)
	speed_kmh = Vector2(linear_velocity.x, linear_velocity.z).length() * 3.6

	# Visual front wheel steer angle
	var speed_ratio := clampf(speed_kmh / 260.0, 0.0, 1.0)
	current_steer_angle = _smooth_steer_input * lerpf(0.46, 0.16, pow(speed_ratio, 0.7))

	# Nitro logic (disabled on starter E-Scooter & stock 60 PS Peugeot 106 Kruecke!)
	nitro_active = has_nitro and want_nitro and nitro_amount > 1.5 and controls_enabled and raw_accel > 0.1
	if nitro_active:
		nitro_amount = maxf(0.0, nitro_amount - dt * 25.0)
	else:
		var regen := 4.0 + (15.0 if is_drifting else 0.0) + (3.0 if speed_kmh > 180.0 else 0.0)
		nitro_amount = minf(100.0, nitro_amount + dt * regen)

	# 3. Planted Ground Handling, Zero-Bounce Suspension & Analytic Drift Solver
	is_braking = false
	if grounded_wheels >= 1:
		var avg_ground_y := sum_ground_y / float(grounded_wheels)
		var road_normal := (sum_normal / float(grounded_wheels)).normalized()
		if road_normal.y < 0.65:
			road_normal = Vector3.UP

		# Critically damped vertical suspension holding car flush at exact tire height (avg_ground_y + 0.35)!
		# Zero gravity sag while grounded -> tires kiss asphalt at exact 0.00mm precision!
		gravity_scale = 0.0
		var target_y := avg_ground_y + 0.35
		var height_err := target_y - global_position.y
		var target_vy := clampf(height_err * 18.0, -10.0, 10.0)
		var new_vy := lerpf(linear_velocity.y, target_vy, 1.0 - exp(-24.0 * dt))

		# Align car pitch & roll smoothly to road slope (ramps, parking garage, mountain touge!)
		var desired_fwd := (car_fwd - road_normal * car_fwd.dot(road_normal)).normalized()
		if desired_fwd.length_squared() < 0.01:
			desired_fwd = car_fwd
		var desired_right := desired_fwd.cross(road_normal).normalized()
		var desired_basis := Basis(desired_right, road_normal, -desired_fwd).orthonormalized()
		var cur_q := global_transform.basis.get_rotation_quaternion()
		var tgt_q := desired_basis.get_rotation_quaternion()
		var aligned_q := cur_q.slerp(tgt_q, 1.0 - exp(-14.0 * dt))
		global_transform.basis = Basis(aligned_q)

		# Recompute basis vectors after clean slope alignment
		car_basis = global_transform.basis
		car_fwd = -car_basis.z
		car_right = car_basis.x
		car_up = car_basis.y

		# Capture total horizontal speed before lateral damping so full-throttle drifts NEVER slow down!
		var pre_drift_speed := Vector2(forward_speed, lateral_speed).length()

		# Longitudinal acceleration, braking, reverse & aerodynamic drag
		var dmg_power_mult := lerpf(0.76, 1.0, clampf(car_health / 35.0, 0.0, 1.0)) if car_health < 35.0 else 1.0
		var max_spd_ms := ((max_speed_kmh * lerpf(0.84, 1.0, clampf(car_health / 35.0, 0.0, 1.0))) + (nitro_speed_bonus_kmh if nitro_active else 0.0)) / 3.6
		var torque_span := maxf(2600.0, redline_rpm - 1200.0)
		var torque_curve := clampf(0.82 + 0.28 * sin(clampf((rpm - 1200.0) / torque_span, 0.0, 1.0) * PI), 0.78, 1.12)

		var new_fwd := forward_speed
		if raw_accel > 0.05:
			if new_fwd < -1.5:
				new_fwd = move_toward(new_fwd, 0.0, brake_decel_base * raw_accel * dt)
				is_braking = true
			elif new_fwd < max_spd_ms:
				var taper_exp := 1.25 if _is_economy_car else taper_exp_car
				var taper_floor := 0.20 if _is_performance_car else 0.08
				var top_taper := clampf(1.0 - pow(maxf(0.0, new_fwd) / max_spd_ms, taper_exp), taper_floor, 1.0)
				new_fwd += accel_rate_base * dmg_power_mult * raw_accel * torque_curve * top_taper * dt
				if _is_economy_car and car_fwd.y > 0.03:
					# Economy 60 PS motor genuinely feels uphill slopes!
					new_fwd = maxf(0.0, new_fwd - car_fwd.y * 5.2 * dt)
		elif raw_brake > 0.05:
			if new_fwd > 1.5:
				new_fwd = move_toward(new_fwd, 0.0, brake_decel_base * raw_brake * dt)
				is_braking = true
			else:
				new_fwd = maxf(-24.0, new_fwd - accel_rate_base * 0.55 * raw_brake * dt)
				is_braking = true
		else:
			# Smooth coasting & rolling resistance
			new_fwd = move_toward(new_fwd, 0.0, (4.2 + absf(new_fwd) * 0.08) * dt)

		if handbrake_active:
			is_braking = true
			# Strong rear handbrake lockup when going straight; lighter scrub when initiating a corner drift!
			var hb_decel := 28.0 if absf(_smooth_steer_input) < 0.2 else 11.5
			new_fwd = move_toward(new_fwd, 0.0, hb_decel * dt)

		if nitro_active:
			new_fwd = minf(max_spd_ms, new_fwd + nitro_accel_bonus * dt)

		# True Handbrake & Throttle-Steered Sustain-Drift State Machine
		# (Normal non-drift driving stays 100% IDENTICAL to original planted handling!)
		var slip_angle := 0.0
		if absf(new_fwd) > 3.0:
			slip_angle = rad_to_deg(atan2(absf(lateral_speed), absf(new_fwd)))
		drift_angle_deg = slip_angle

		var drift_dir := signf(lateral_speed) if absf(lateral_speed) > 1.0 else signf(_smooth_steer_input)
		var steer_with_drift := _smooth_steer_input * drift_dir # >0 into curve, <0 counter-steering

		if handbrake_active and speed_kmh > 20.0:
			_drift_sustain = 1.0
		elif _drift_sustain > 0.0:
			# Stay cleanly in drift as long as throttle is pressed (even with neutral steering or counter-steer!);
			# lifting off gas or counter-steering straight exits cleanly!
			if raw_accel > 0.25 and speed_kmh > 24.0 and (slip_angle > 6.5 or absf(_smooth_steer_input) > 0.25):
				if steer_with_drift < -0.35 and slip_angle < 11.5:
					_drift_sustain = maxf(0.0, _drift_sustain - dt * 4.2)
				else:
					_drift_sustain = lerpf(_drift_sustain, 0.92, 1.0 - exp(-4.0 * dt))
			else:
				_drift_sustain = maxf(0.0, _drift_sustain - dt * 3.8)

		var want_drift := _drift_sustain > 0.15 or (speed_kmh > 55.0 and absf(_smooth_steer_input) > 0.85 and slip_angle > 13.0)

		# Lateral grip: 100% unchanged planted grip (12.0) normally; in drift, gas controls rear looseness!
		var drift_grip := lerpf(3.4, 1.38, clampf(raw_accel, 0.0, 1.0))
		var target_grip := (0.95 if handbrake_active else (drift_grip if want_drift else 12.0)) * grip_multiplier
		var grip_blend_rate := 24.0 if target_grip < _current_lat_grip else 5.5
		_current_lat_grip = lerpf(_current_lat_grip, target_grip, 1.0 - exp(-grip_blend_rate * dt))

		# Analytic exponential lateral damping -> ZERO sideways wobble/shimmy!
		var new_lat := lateral_speed * exp(-_current_lat_grip * dt)

		# Smooth speed-sensitive steering yaw rate + Throttle-Steering inside active drifts!
		var speed_steer_factor := clampf(absf(new_fwd) / 6.5, 0.0, 1.0)
		var dir_sign := 1.0 if new_fwd >= -0.1 else -1.0
		var max_yaw_rate := lerpf(2.35, 0.96, pow(speed_ratio, 0.65)) * lerpf(1.0, agility_mult, clampf(speed_ratio * 2.0, 0.0, 1.0))
		var target_yaw := _smooth_steer_input * dir_sign * max_yaw_rate * speed_steer_factor

		if handbrake_active:
			target_yaw = _smooth_steer_input * dir_sign * max_yaw_rate * 1.85 * drift_multiplier * speed_steer_factor
		elif want_drift and new_fwd > 4.0 and absf(lateral_speed) > 1.2:
			# Throttle-Steering in Drift:
			# - More gas -> nose rotates tighter into the curve & deepens drift angle
			# - Feathering / lifting gas -> car widens out and straightens cleanly
			# - Counter-steering + gas -> holds wide sweeping arc or transitions smoothly!
			var throttle_yaw := drift_dir * raw_accel * clampf(slip_angle / 26.0, 0.25, 1.0) * lerpf(0.95, 0.55, speed_ratio) * drift_multiplier
			var steer_yaw := _smooth_steer_input * dir_sign * max_yaw_rate * 1.18 * drift_multiplier * speed_steer_factor
			var anti_spin := 0.0
			if slip_angle > 33.0:
				anti_spin = -drift_dir * clampf((slip_angle - 33.0) / 10.0, 0.0, 1.5) * 1.85
			target_yaw = clampf(throttle_yaw + steer_yaw + anti_spin, -2.6, 2.6)

		_smooth_yaw_rate = lerpf(_smooth_yaw_rate, target_yaw, 1.0 - exp(-(15.0 if handbrake_active else (9.5 if want_drift else 11.5)) * dt))

		# Real Handbrake Tail-Whip & Throttle-Controlled Drift Angle Balance!
		if handbrake_active and absf(_smooth_steer_input) > 0.12 and new_fwd > 6.0:
			new_lat += _smooth_steer_input * clampf(new_fwd * 0.55, 5.5, 22.0) * dt * 6.5
		elif want_drift and raw_accel > 0.25 and new_fwd > 6.0 and absf(drift_dir) > 0.5:
			# Gas holds & deepens drift angle; steering modulates angle (into turn = deeper, counter-steer = flatter!)
			var tgt_deg := lerpf(16.0, 28.0, clampf(raw_accel * drift_multiplier, 0.0, 1.0))
			if steer_with_drift > 0.12:
				tgt_deg += 8.0 * steer_with_drift
			elif steer_with_drift < -0.12:
				tgt_deg = maxf(6.0, tgt_deg + 22.0 * steer_with_drift)
			var desired_lat := drift_dir * new_fwd * tan(deg_to_rad(clampf(tgt_deg, 5.0, 38.0)))
			var bal_rate := 2.6 if steer_with_drift >= -0.1 else 4.0
			new_lat = lerpf(new_lat, desired_lat, 1.0 - exp(-bal_rate * dt))

		# Cap drift angle to an ultra-satisfying, controllable ~38 deg max slide
		var max_lat := maxf(5.0, absf(new_fwd) * 0.78)
		new_lat = clampf(new_lat, -max_lat, max_lat)

		# NEVER lose speed while drifting on Gas! Preserve momentum + gentle forward drive!
		if want_drift and raw_accel > 0.25 and not handbrake_active and new_fwd > 3.5:
			var post_drift_speed := Vector2(new_fwd, new_lat).length()
			if post_drift_speed > 1.0:
				var drift_cap := max_spd_ms * 0.90
				var extra_pull := (1.8 * raw_accel * drift_multiplier * dt) if post_drift_speed < drift_cap else 0.0
				var target_spd := minf(drift_cap, maxf(post_drift_speed, pre_drift_speed + extra_pull))
				var s_ratio := target_spd / post_drift_speed
				new_fwd *= s_ratio
				new_lat *= s_ratio

		var horiz_vel := car_fwd * new_fwd + car_right * new_lat
		linear_velocity = Vector3(horiz_vel.x, new_vy, horiz_vel.z)
		angular_velocity = car_up * _smooth_yaw_rate

		var post_slip := rad_to_deg(atan2(absf(new_lat), maxf(3.0, absf(new_fwd))))
		drift_angle_deg = post_slip
		is_drifting = speed_kmh > 24.0 and post_slip > 10.5 and new_fwd > 4.0
		slip_intensity = clampf((post_slip - 7.0) / 24.0 + (0.85 if handbrake_active and speed_kmh > 14.0 else 0.0), 0.0, 1.0)
	else:
		# Airborne off ramp/parking garage — restore gravity & keep stable upright attitude
		gravity_scale = 1.0
		angular_velocity *= exp(-3.5 * dt)
		is_drifting = false
		slip_intensity = 0.0

	_update_gearbox_and_rpm(dt)
	_update_drift_scoring(dt)
	_update_visuals_and_smoke(dt, raw_accel, raw_brake, _smooth_steer_input)
	_prev_horiz_vel = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	_prev_lin_vel = linear_velocity


func _update_gearbox_and_rpm(dt: float) -> void:
	if engine_blown:
		rpm = lerpf(rpm, 0.0, 1.0 - exp(-6.0 * dt))
		return
	if forward_speed < -1.5 and brake_input > 0.1:
		current_gear = -1
		var target_rpm := clampf(1400.0 + absf(forward_speed) * 180.0, 1100.0, 7200.0)
		rpm = lerpf(rpm, target_rpm, 1.0 - exp(-8.0 * dt))
		return

	var abs_kmh := maxf(0.0, forward_speed * 3.6)
	var last_gear := _gear_max_speeds.size()
	var target_gear := 1
	for g in range(_gear_max_speeds.size()):
		if abs_kmh > _gear_max_speeds[g] * 0.92 and g < _gear_max_speeds.size() - 1:
			target_gear = g + 2
	current_gear = target_gear
	if current_gear != _last_gear:
		_last_gear = current_gear
		gear_shifted.emit(current_gear)

	var gidx := mini(current_gear - 1, last_gear - 1)
	var gear_min := 0.0 if gidx == 0 else _gear_max_speeds[gidx - 1] * 0.72
	var gear_max := _gear_max_speeds[gidx]
	var low_rpm := 1050.0 if gidx == 0 else 1600.0
	var base_rpm := low_rpm
	if _is_performance_car and gidx == last_gear - 1:
		# Kurz übersetzter sechster Gang des Ferrari: dreht bis zur roten Linie
		# (Serie 9.000, voll getunt 11.000 U/min) und laeuft darueber hinaus
		# langsam in den Ueberdrehbereich -> Motorschaden.
		var over := maxf(0.0, abs_kmh - gear_min)
		var stage_t := clampf((redline_rpm - 9000.0) / 2000.0, 0.0, 1.0)
		if over <= 84.0:
			base_rpm = 1600.0 + over * ((redline_rpm - 1600.0) / 84.0)
		else:
			var over_slope := lerpf(9.5, 5.5, stage_t)
			base_rpm = redline_rpm + (over - 84.0) * over_slope
	elif gidx < last_gear - 1:
		# Hochgeschaltet wird bei 92% der Gang-Endgeschwindigkeit; die rote Linie
		# wird kurz davor (90%) erreicht, damit der Motor vor dem Schalten kurz
		# voll ausdreht, egal wie hoch das Motor-Upgrade dreht.
		var shift_speed := gear_max * 0.90
		var ratio := (abs_kmh - gear_min) / maxf(10.0, shift_speed - gear_min)
		base_rpm = lerpf(low_rpm, redline_rpm, clampf(ratio, 0.0, 1.0))
	else:
		# Letzter Gang: rote Linie bei der effektiven Endgeschwindigkeit.
		var top_speed := maxf(gear_max, max_speed_kmh)
		var ratio := (abs_kmh - gear_min) / maxf(10.0, top_speed - gear_min)
		base_rpm = lerpf(low_rpm, redline_rpm, clampf(ratio, 0.0, 1.0))
	if throttle_input > 0.1 and abs_kmh < 10.0:
		base_rpm = maxf(base_rpm, minf(3600.0, redline_rpm * 0.45))
	if nitro_active and not _is_performance_car:
		base_rpm = minf(redline_rpm + 350.0, base_rpm + 650.0)
	rpm = lerpf(rpm, base_rpm, 1.0 - exp(-11.0 * dt))
	if _is_performance_car and gidx == last_gear - 1 and rpm >= engine_blow_rpm:
		_blow_engine()


func _blow_engine() -> void:
	if engine_blown:
		return
	engine_blown = true
	_blown_cars[str(GameState.selected_car_id)] = true
	controls_enabled = false
	nitro_active = false
	linear_velocity *= 0.22
	angular_velocity = Vector3.ZERO
	engine_blown_event.emit()


func repair_engine() -> void:
	_blown_cars.erase(str(GameState.selected_car_id))
	engine_blown = false
	rpm = 1100.0
	controls_enabled = true
	repair_vehicle()


func _update_drift_scoring(dt: float) -> void:
	if is_drifting:
		drift_grace_timer = 1.15
		var angle_factor := clampf(drift_angle_deg / 26.0, 0.4, 2.2)
		var speed_factor := clampf(speed_kmh / 95.0, 0.5, 2.6)
		drift_multiplier_combo = minf(5.0, drift_multiplier_combo + dt * 0.45)
		active_drift_points += dt * 450.0 * angle_factor * speed_factor * drift_multiplier_combo
	elif active_drift_points > 0.0:
		drift_grace_timer -= dt
		if drift_grace_timer <= 0.0:
			var banked := int(round(active_drift_points))
			if banked >= 100:
				total_session_drift += banked
				if banked > GameState.best_drift_score:
					GameState.best_drift_score = banked
				GameState.add_reward(int(banked / 8.0), int(banked / 12.0))
				drift_banked.emit(banked)
			active_drift_points = 0.0
			drift_multiplier_combo = 1.0


func _update_visuals_and_smoke(dt: float, accel: float, brake: float, steer: float) -> void:
	_wheel_spin -= (forward_speed * dt) / wheel_radius
	if not handbrake_active:
		_rear_wheel_spin -= (forward_speed * dt) / wheel_radius

	# Reifen durchdrehen (Burnout/Ampeln-Start) oder seitlicher Slide -> Quietschen.
	var launch_spin := clampf((throttle_input - 0.32) / 0.68, 0.0, 1.0) \
		* clampf((34.0 - speed_kmh) / 34.0, 0.0, 1.0)
	if nitro_active:
		launch_spin = maxf(launch_spin, 0.55 * clampf((45.0 - speed_kmh) / 45.0, 0.0, 1.0))
	var slide_spin := clampf((slip_intensity - 0.18) / 0.82, 0.0, 1.0)
	wheel_spin_intensity = clampf(maxf(launch_spin, slide_spin), 0.0, 1.0)
	var target_pitch := (0.030 if nitro_active else 0.016) * accel - (0.032 if is_braking else 0.0) * maxf(brake, 0.60 if handbrake_active else 0.0)
	var target_roll := clampf(-steer * clampf(speed_kmh / 150.0, 0.0, 1.0) * 0.042 - lateral_speed * 0.0045, -0.062, 0.062)
	_smooth_pitch = lerpf(_smooth_pitch, target_pitch, 1.0 - exp(-9.0 * dt))
	_smooth_roll = lerpf(_smooth_roll, target_roll, 1.0 - exp(-9.0 * dt))

	if visual_builder:
		visual_builder.update_visual_effects(
			current_steer_angle,
			_wheel_spin,
			_wheel_visual_offsets,
			is_braking,
			nitro_active,
			_smooth_pitch,
			_smooth_roll,
			ride_height_offset,
			_rear_wheel_spin
		)
		visual_builder.update_cockpit_live(
			dt,
			current_steer_angle,
			rpm,
			speed_kmh,
			current_gear,
			forward_speed,
			nitro_amount,
			nitro_active,
			redline_rpm
		)

	var emit_smoke := grounded_wheels >= 2 and (slip_intensity > 0.18 or handbrake_active) and speed_kmh > 14.0
	var smoke_density := clampf(slip_intensity * 1.15 + (0.35 if handbrake_active else 0.0), 0.25, 1.0)
	for emitter in _smoke_emitters:
		emitter.emitting = emit_smoke
		if emit_smoke:
			emitter.amount_ratio = smoke_density

	var wet := MaterialLibrary.current_road_wetness
	var emit_spray := grounded_wheels >= 2 and wet > 0.48 and speed_kmh > 34.0 and global_position.y > -5.0
	var spray_ratio := clampf(((speed_kmh - 32.0) / 145.0) * ((wet - 0.45) / 0.55), 0.08, 1.0)
	for sp in _spray_emitters:
		sp.emitting = emit_spray
		if emit_spray:
			sp.amount_ratio = spray_ratio
