class_name RainSystem
extends Node3D
## Atmospheric GPU-accelerated night rain that follows the active camera/car.

var follow_target: Node3D
var _particles: GPUParticles3D
var _process_mat: ParticleProcessMaterial


func _ready() -> void:
	_build_rain()
	apply_settings()
	GameState.settings_changed.connect(apply_settings)


func _build_rain() -> void:
	_particles = GPUParticles3D.new()
	_particles.name = "NightRainParticles"
	_particles.amount = 380
	_particles.lifetime = 0.95
	_particles.preprocess = 0.6
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.visibility_aabb = AABB(Vector3(-35, -18, -35), Vector3(70, 38, 70))

	_process_mat = ParticleProcessMaterial.new()
	_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_process_mat.emission_box_extents = Vector3(32.0, 2.0, 32.0)
	_process_mat.direction = Vector3(-0.12, -1.0, 0.08)
	_process_mat.spread = 3.0
	_process_mat.initial_velocity_min = 26.0
	_process_mat.initial_velocity_max = 34.0
	_process_mat.gravity = Vector3(0.0, -14.0, 0.0)
	_particles.process_material = _process_mat

	# Thin gleaming rain streaks that catch neon lights
	var streak := QuadMesh.new()
	streak.size = Vector2(0.025, 0.85)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.82, 1.0, 0.34)
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.62, 0.95)
	mat.emission_energy_multiplier = 0.75
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak.material = mat
	_particles.draw_pass_1 = streak

	add_child(_particles)


func apply_settings() -> void:
	if not _particles:
		return
	var enabled := bool(GameState.settings.get("rain_enabled", true))
	var intensity := clampf(float(GameState.settings.get("rain_intensity", 0.85)), 0.1, 1.0)
	_particles.emitting = enabled
	_particles.amount_ratio = intensity


func _process(_delta: float) -> void:
	if follow_target:
		# Disable rain when inside underground garage showroom (y < -10)
		var in_garage := follow_target.global_position.y < -10.0
		if _particles:
			var want := bool(GameState.settings.get("rain_enabled", true)) and not in_garage
			if _particles.emitting != want:
				_particles.emitting = want
		global_position = follow_target.global_position + Vector3(0.0, 20.0, 0.0)
