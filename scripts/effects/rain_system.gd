class_name RainSystem
extends Node3D
## Dynamic weather-coupled GPU rain system for Midnight Society.
## Scales seamlessly from dry clear skies (0%) to gentle rain & slanted windy storm downpours!

var follow_target: Node3D
var is_indoors: bool = false
var _particles: GPUParticles3D
var _process_mat: ParticleProcessMaterial
var _weather_rain: float = 0.0
var _is_storm: bool = false


func _ready() -> void:
	_build_rain()
	apply_settings()
	GameState.settings_changed.connect(apply_settings)


func _build_rain() -> void:
	_particles = GPUParticles3D.new()
	_particles.name = "DynamicRainParticles"
	_particles.amount = 460
	_particles.lifetime = 0.92
	_particles.preprocess = 0.5
	_particles.emitting = false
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

	var streak := QuadMesh.new()
	streak.size = Vector2(0.014, 1.05)
	var mat := StandardMaterial3D.new()
	# Photographic subtle translucent silver-white rain streaks (never thick bright neon cyan!)
	mat.albedo_color = Color(0.84, 0.88, 0.94, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(0.68, 0.74, 0.84)
	mat.emission_energy_multiplier = 0.28
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak.material = mat
	_particles.draw_pass_1 = streak

	add_child(_particles)


func set_weather_rain(intensity: float, is_storm: bool) -> void:
	_weather_rain = clampf(intensity, 0.0, 1.0)
	_is_storm = is_storm
	if _process_mat:
		if _is_storm:
			_process_mat.direction = Vector3(-0.32, -1.0, 0.20)
			_process_mat.initial_velocity_min = 34.0
			_process_mat.initial_velocity_max = 44.0
		else:
			_process_mat.direction = Vector3(-0.10, -1.0, 0.06)
			_process_mat.initial_velocity_min = 25.0
			_process_mat.initial_velocity_max = 33.0
	apply_settings()


func apply_settings() -> void:
	if not _particles:
		return
	var pref_on := bool(GameState.settings.get("rain_enabled", true))
	var pref_scale := clampf(float(GameState.settings.get("rain_intensity", 0.75)), 0.1, 1.0)
	var effective := _weather_rain * pref_scale
	var in_garage := (follow_target != null and follow_target.global_position.y < -10.0) or is_indoors
	_particles.emitting = pref_on and effective > 0.03 and not in_garage
	_particles.amount_ratio = clampf(effective, 0.05, 1.0)


func _process(_delta: float) -> void:
	if follow_target:
		var in_garage := (follow_target.global_position.y < -10.0) or is_indoors
		if _particles:
			var pref_on := bool(GameState.settings.get("rain_enabled", true))
			var want := pref_on and (_weather_rain > 0.03) and not in_garage
			if _particles.emitting != want:
				_particles.emitting = want
		global_position = follow_target.global_position + Vector3(0.0, 20.0, 0.0)
