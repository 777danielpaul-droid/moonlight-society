class_name EnvironmentController
extends Node3D
## Cinematic Stylized-Realism Night Atmosphere for Midnight Society (Godot 4 Forward+).
## Balances deep nocturnal indigo contrast, warm-vs-cool architectural reflections,
## controlled non-blown-out ACES bloom, and scalable Apple Silicon quality presets.

var world_env: WorldEnvironment
var env: Environment
var moon_light: DirectionalLight3D
var neon_fill_light: DirectionalLight3D


func _ready() -> void:
	_setup_environment()
	_setup_lights()
	apply_settings()
	GameState.settings_changed.connect(apply_settings)


func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	env = Environment.new()

	# Deep, believable Stylized-Realism midnight sky (rich dark navy + subtle warm/violet urban horizon haze!)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.015, 0.022, 0.056)
	sky_mat.sky_horizon_color = Color(0.068, 0.082, 0.165)
	sky_mat.ground_bottom_color = Color(0.018, 0.022, 0.042)
	sky_mat.ground_horizon_color = Color(0.052, 0.060, 0.115)
	sky_mat.sky_curve = 0.24
	sky_mat.sun_angle_max = 8.0

	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	# Balanced nocturnal ambient so wet paint, concrete & silhouettes stay readable without washing out!
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.34, 0.40, 0.62)
	env.ambient_light_energy = 0.86
	env.ambient_light_sky_contribution = 0.70
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Cinematic ACES Filmic tonemapping (rich blacks + crisp highlights, zero white blowout!)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.24
	env.tonemap_white = 7.2

	# Restrained, saturated Stylized-Realism Bloom (signs & taillights glow richly without turning white!)
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.48
	env.glow_strength = 0.92
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.06
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(1, 0.50)
	env.set_glow_level(2, 0.72)
	env.set_glow_level(3, 0.42)
	env.set_glow_level(4, 0.20)

	# Forward+ Wet Asphalt Reflections (SSR — TAA-smoothed, scalable by quality preset!)
	env.ssr_enabled = true
	env.ssr_max_steps = 24
	env.ssr_fade_in = 0.18
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.35

	# Keep SSAO off for smooth Apple Silicon 60 FPS performance
	env.ssao_enabled = false

	# Subtle nocturnal urban mist for atmospheric depth & silhouette separation
	env.fog_enabled = true
	env.fog_light_color = Color(0.065, 0.082, 0.155)
	env.fog_light_energy = 0.95
	env.fog_density = 0.00105
	env.fog_aerial_perspective = 0.32

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12

	world_env.environment = env
	add_child(world_env)


func _setup_lights() -> void:
	# Primary cool silver-blue Moonlight with dynamic shadows
	moon_light = DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.light_color = Color(0.68, 0.80, 1.0)
	moon_light.light_energy = 1.38
	moon_light.shadow_enabled = true
	moon_light.shadow_blur = 1.1
	moon_light.directional_shadow_max_distance = 105.0
	moon_light.rotation_degrees = Vector3(-46.0, -35.0, 0.0)
	add_child(moon_light)

	# Subtle opposite nocturnal city-bounce fill light for clean 3D shading readability
	neon_fill_light = DirectionalLight3D.new()
	neon_fill_light.name = "NeonCityFillLight"
	neon_fill_light.light_color = Color(0.66, 0.56, 0.88)
	neon_fill_light.light_energy = 0.44
	neon_fill_light.shadow_enabled = false
	neon_fill_light.rotation_degrees = Vector3(-30.0, 145.0, 0.0)
	add_child(neon_fill_light)


func apply_settings() -> void:
	var quality: String = str(GameState.settings.get("graphics_quality", "high"))
	if env:
		env.glow_enabled = bool(GameState.settings.get("bloom_enabled", true))
		var ssr_pref := bool(GameState.settings.get("ssr_enabled", true))
		match quality:
			"low":
				env.ssr_enabled = false
				env.fog_density = 0.0008
			"medium":
				env.ssr_enabled = ssr_pref
				env.ssr_max_steps = 16
				env.fog_density = 0.00105
			_:
				env.ssr_enabled = ssr_pref
				env.ssr_max_steps = 24
				env.fog_density = 0.00105
	if moon_light:
		var sh_pref := bool(GameState.settings.get("shadows_enabled", true))
		moon_light.shadow_enabled = sh_pref and (quality != "low")
		moon_light.directional_shadow_max_distance = 75.0 if quality == "medium" else 105.0
