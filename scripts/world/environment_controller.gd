class_name EnvironmentController
extends Node3D
## Dynamic 24-Hour Time-of-Day, Custom Atmospheric Sky Shader & 5-Weather System for Midnight Society.
## Renders painterly drifting clouds with sunset silver-lining, glowing Sun & detailed Full Moon,
## multi-layer twinkling stars & Milky Way ribbon, realistic atmospheric scattering, dynamic fog,
## lightning flashes in storms, and live hooks for city streetlights, road wetness & rain!

signal weather_changed(weather_id: String, weather_label: String)
signal time_preset_jumped(time_hours: float, period_label: String)
signal thunder_triggered(intensity: float)

const WEATHER_ORDER: Array[String] = ["clear", "partly_cloudy", "foggy", "rain", "storm"]
const WEATHER_LABELS: Dictionary = {
	"clear": "Klar",
	"partly_cloudy": "Bewoelkt",
	"foggy": "Nebel",
	"rain": "Regen",
	"storm": "Gewitter",
}

const TIME_PRESETS: Array[Dictionary] = [
	{"hour": 6.25,  "label": "Sonnenaufgang"},
	{"hour": 11.50, "label": "Vormittag"},
	{"hour": 15.75, "label": "Nachmittag"},
	{"hour": 18.60, "label": "Sonnenuntergang"},
	{"hour": 20.35, "label": "Blaue Stunde"},
	{"hour": 23.40, "label": "Sternennacht"},
]

# Weather parameter targets (physically calibrated for authentic dry tarmac vs post-rain puddles vs storm!)
const WEATHER_PARAMS: Dictionary = {
	"clear":         {"cloud_cov": 0.20, "cloud_dens": 0.52, "cloud_dark": 0.00, "cloud_spd": 0.008, "rain": 0.00, "fog_mult": 0.46, "wet": 0.04, "sun_mult": 1.12, "haze": 0.14},
	"partly_cloudy": {"cloud_cov": 0.48, "cloud_dens": 0.80, "cloud_dark": 0.06, "cloud_spd": 0.013, "rain": 0.00, "fog_mult": 0.68, "wet": 0.36, "sun_mult": 1.02, "haze": 0.22},
	"foggy":         {"cloud_cov": 0.72, "cloud_dens": 0.76, "cloud_dark": 0.22, "cloud_spd": 0.007, "rain": 0.00, "fog_mult": 3.05, "wet": 0.62, "sun_mult": 0.56, "haze": 0.70},
	"rain":          {"cloud_cov": 0.88, "cloud_dens": 0.94, "cloud_dark": 0.44, "cloud_spd": 0.022, "rain": 0.78, "fog_mult": 1.60, "wet": 0.94, "sun_mult": 0.42, "haze": 0.48},
	"storm":         {"cloud_cov": 0.96, "cloud_dens": 1.00, "cloud_dark": 0.66, "cloud_spd": 0.036, "rain": 1.00, "fog_mult": 2.10, "wet": 1.00, "sun_mult": 0.28, "haze": 0.62},
}

# 24h keyframe table (smoothly interpolated cyclically across midnight!)
# Columns: hour, zenith, mid_sky, horizon, ground, sun_col, cloud_lit, cloud_shad, amb_col, amb_e, fog_col, sun_e, moon_e, sunset_glow, star_vis, night_fac, exposure
const TIME_KEYS: Array[Dictionary] = [
	{
		"h": 0.0,
		"zen": Color(0.012, 0.022, 0.058), "mid": Color(0.032, 0.054, 0.118),
		"hor": Color(0.085, 0.112, 0.205), "gnd": Color(0.018, 0.024, 0.044),
		"sun": Color(0.74, 0.85, 1.0),     "clit": Color(0.24, 0.30, 0.44), "csha": Color(0.05, 0.06, 0.11),
		"amb": Color(0.36, 0.44, 0.68),    "ambe": 0.86,
		"fog": Color(0.072, 0.095, 0.172), "sune": 0.0, "moone": 1.28,
		"sglow": 0.0, "stars": 1.0, "night": 1.0, "exp": 1.18,
	},
	{
		"h": 4.8,
		"zen": Color(0.022, 0.034, 0.088), "mid": Color(0.062, 0.075, 0.165),
		"hor": Color(0.185, 0.145, 0.245), "gnd": Color(0.032, 0.034, 0.058),
		"sun": Color(0.86, 0.72, 0.92),    "clit": Color(0.38, 0.34, 0.50), "csha": Color(0.09, 0.09, 0.16),
		"amb": Color(0.42, 0.44, 0.68),    "ambe": 0.88,
		"fog": Color(0.135, 0.125, 0.215), "sune": 0.12, "moone": 0.82,
		"sglow": 0.28, "stars": 0.76, "night": 0.86, "exp": 1.15,
	},
	{
		"h": 6.25,
		"zen": Color(0.11, 0.28, 0.62),    "mid": Color(0.46, 0.40, 0.64),
		"hor": Color(1.00, 0.62, 0.44),    "gnd": Color(0.22, 0.16, 0.19),
		"sun": Color(1.00, 0.74, 0.46),    "clit": Color(1.00, 0.80, 0.64), "csha": Color(0.32, 0.28, 0.48),
		"amb": Color(0.76, 0.64, 0.70),    "ambe": 0.94,
		"fog": Color(0.86, 0.60, 0.52),    "sune": 1.80, "moone": 0.0,
		"sglow": 0.95, "stars": 0.0, "night": 0.24, "exp": 1.04,
	},
	{
		"h": 8.5,
		"zen": Color(0.11, 0.38, 0.78),    "mid": Color(0.32, 0.60, 0.92),
		"hor": Color(0.74, 0.86, 0.98),    "gnd": Color(0.22, 0.26, 0.30),
		"sun": Color(1.00, 0.95, 0.86),    "clit": Color(1.00, 0.99, 0.96), "csha": Color(0.54, 0.64, 0.78),
		"amb": Color(0.68, 0.78, 0.94),    "ambe": 0.98,
		"fog": Color(0.66, 0.78, 0.92),    "sune": 2.35, "moone": 0.0,
		"sglow": 0.16, "stars": 0.0, "night": 0.0, "exp": 0.96,
	},
	{
		"h": 13.0,
		"zen": Color(0.08, 0.34, 0.76),    "mid": Color(0.26, 0.56, 0.92),
		"hor": Color(0.68, 0.84, 0.98),    "gnd": Color(0.24, 0.28, 0.32),
		"sun": Color(1.00, 0.98, 0.92),    "clit": Color(1.00, 1.00, 1.00), "csha": Color(0.52, 0.64, 0.80),
		"amb": Color(0.66, 0.78, 0.96),    "ambe": 1.00,
		"fog": Color(0.62, 0.76, 0.92),    "sune": 2.65, "moone": 0.0,
		"sglow": 0.05, "stars": 0.0, "night": 0.0, "exp": 0.92,
	},
	{
		"h": 16.8,
		"zen": Color(0.12, 0.35, 0.72),    "mid": Color(0.38, 0.56, 0.82),
		"hor": Color(0.96, 0.78, 0.58),    "gnd": Color(0.24, 0.22, 0.20),
		"sun": Color(1.00, 0.86, 0.64),    "clit": Color(1.00, 0.92, 0.78), "csha": Color(0.46, 0.50, 0.66),
		"amb": Color(0.76, 0.72, 0.74),    "ambe": 0.96,
		"fog": Color(0.84, 0.74, 0.64),    "sune": 2.15, "moone": 0.0,
		"sglow": 0.45, "stars": 0.0, "night": 0.04, "exp": 0.98,
	},
	{
		"h": 18.6,
		"zen": Color(0.08, 0.14, 0.44),    "mid": Color(0.46, 0.24, 0.50),
		"hor": Color(1.00, 0.42, 0.22),    "gnd": Color(0.16, 0.10, 0.14),
		"sun": Color(1.00, 0.54, 0.24),    "clit": Color(1.00, 0.64, 0.34), "csha": Color(0.24, 0.14, 0.34),
		"amb": Color(0.70, 0.48, 0.58),    "ambe": 0.92,
		"fog": Color(0.80, 0.42, 0.36),    "sune": 1.65, "moone": 0.0,
		"sglow": 1.00, "stars": 0.0, "night": 0.42, "exp": 1.06,
	},
	{
		"h": 20.3,
		"zen": Color(0.025, 0.048, 0.145), "mid": Color(0.125, 0.115, 0.285),
		"hor": Color(0.38, 0.20, 0.36),    "gnd": Color(0.042, 0.040, 0.072),
		"sun": Color(0.72, 0.55, 0.82),    "clit": Color(0.44, 0.32, 0.52), "csha": Color(0.08, 0.08, 0.16),
		"amb": Color(0.44, 0.46, 0.72),    "ambe": 0.90,
		"fog": Color(0.18, 0.14, 0.26),    "sune": 0.18, "moone": 0.88,
		"sglow": 0.38, "stars": 0.72, "night": 0.88, "exp": 1.15,
	},
	{
		"h": 22.0,
		"zen": Color(0.014, 0.024, 0.064), "mid": Color(0.036, 0.058, 0.128),
		"hor": Color(0.092, 0.118, 0.215), "gnd": Color(0.020, 0.026, 0.048),
		"sun": Color(0.74, 0.85, 1.0),     "clit": Color(0.26, 0.32, 0.46), "csha": Color(0.05, 0.06, 0.12),
		"amb": Color(0.38, 0.46, 0.70),    "ambe": 0.88,
		"fog": Color(0.078, 0.102, 0.182), "sune": 0.0, "moone": 1.28,
		"sglow": 0.0, "stars": 1.0, "night": 1.0, "exp": 1.18,
	},
]

var world_env: WorldEnvironment
var env: Environment
var sky_mat: ShaderMaterial
var main_light: DirectionalLight3D # Active Sun by day, Moon by night (single shadow caster = 60 FPS!)
var fill_light: DirectionalLight3D

# Linked world systems (assigned by main.gd)
var city_builder: CityBuilder
var rain_system: RainSystem

# Live Time & Weather State
var time_of_day: float = 16.95 # 0.0 .. 24.0 (default: Photographic Golden Hour!)
var time_speed_hours_per_sec: float = 0.032 # Full 24h cycle ~ 12.5 real minutes
var dynamic_time_enabled: bool = true
var dynamic_weather_enabled: bool = true
var current_weather: String = "partly_cloudy"
var night_factor: float = 0.42
var road_wetness: float = 0.24
var rain_intensity_live: float = 0.0

# Smoothly blended weather scalars
var _w_cloud_cov: float = 0.52
var _w_cloud_dens: float = 0.84
var _w_cloud_dark: float = 0.08
var _w_cloud_spd: float = 0.013
var _w_rain: float = 0.0
var _w_fog_mult: float = 0.72
var _w_wet: float = 0.24
var _w_sun_mult: float = 0.98
var _w_haze: float = 0.22

var _weather_auto_timer: float = 165.0
var _lightning_flash: float = 0.0
var _lightning_timer: float = 6.0
var _material_sync_timer: float = 0.0
var _quality_fog_scale: float = 1.0


func _ready() -> void:
	time_of_day = fposmod(float(GameState.settings.get("time_of_day", 16.95)), 24.0)
	current_weather = str(GameState.settings.get("weather_preset", "partly_cloudy"))
	if not WEATHER_PARAMS.has(current_weather):
		current_weather = "partly_cloudy"
	_snap_weather_scalars(current_weather)

	_setup_environment()
	_setup_lights()
	apply_settings()
	_update_atmosphere(0.0, true)
	GameState.settings_changed.connect(apply_settings)


func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	env = Environment.new()

	var shader := Shader.new()
	shader.code = _get_sky_shader_code()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = shader

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.58, 0.62, 0.78)
	env.ambient_light_energy = 0.94
	env.ambient_light_sky_contribution = 0.74
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Photographic AgX Filmic Tonemapping (natural cinema highlight rolloff, zero cartoon clipping!)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.04
	env.tonemap_white = 8.0

	# Restrained optical lens bloom (never blurs crisp daylight textures or blows out cars!)
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.26
	env.glow_strength = 0.72
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.24
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(1, 0.35)
	env.set_glow_level(2, 0.58)
	env.set_glow_level(3, 0.32)
	env.set_glow_level(4, 0.12)

	# Forward+ Physically Based Reflections (SSR for puddles, wet tarmac & metallic car bodywork!)
	env.ssr_enabled = true
	env.ssr_max_steps = 36
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.22

	# Real Screen-Space Ambient Occlusion (grounds cars, curbs, balconies, facades & tree roots!)
	env.ssao_enabled = true
	env.ssao_radius = 1.55
	env.ssao_intensity = 1.65
	env.ssao_power = 1.50
	env.ssao_detail = 0.72
	env.ssao_horizon = 0.08
	env.ssao_sharpness = 0.94
	env.ssao_light_affect = 0.22

	# Real Screen-Space Indirect Bounce Lighting (HIGH preset: warm facade & wet neon color bounce!)
	env.ssil_enabled = true
	env.ssil_radius = 3.8
	env.ssil_intensity = 0.58
	env.ssil_sharpness = 0.96
	env.ssil_normal_rejection = 0.92

	# Subtle Real Volumetric Fog (HIGH preset: sunlit atmospheric depth & night headlight shafts!)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0024
	env.volumetric_fog_albedo = Color(0.86, 0.89, 0.94)
	env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
	env.volumetric_fog_gi_inject = 0.45
	env.volumetric_fog_anisotropy = 0.62
	env.volumetric_fog_length = 125.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_sky_affect = 0.32

	# Distance atmospheric aerial perspective haze
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.64, 0.62)
	env.fog_light_energy = 0.92
	env.fog_density = 0.00062
	env.fog_aerial_perspective = 0.48

	# Clean cinema color balance (photographic, natural, zero artificial oversaturation!)
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 1.03

	world_env.environment = env
	add_child(world_env)


func _setup_lights() -> void:
	main_light = DirectionalLight3D.new()
	main_light.name = "SunMoonLight"
	main_light.light_color = Color(1.0, 0.84, 0.64)
	main_light.light_energy = 2.15
	main_light.shadow_enabled = true
	main_light.shadow_blur = 1.25
	main_light.shadow_bias = 0.035
	main_light.shadow_normal_bias = 1.35
	main_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	main_light.directional_shadow_blend_splits = true
	main_light.directional_shadow_split_1 = 0.08
	main_light.directional_shadow_split_2 = 0.22
	main_light.directional_shadow_split_3 = 0.50
	main_light.directional_shadow_max_distance = 195.0
	add_child(main_light)

	fill_light = DirectionalLight3D.new()
	fill_light.name = "SkyBounceFillLight"
	fill_light.light_color = Color(0.62, 0.72, 0.92)
	fill_light.light_energy = 0.24
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-30.0, 145.0, 0.0)
	add_child(fill_light)


func apply_settings() -> void:
	dynamic_time_enabled = bool(GameState.settings.get("dynamic_time_cycle", true))
	dynamic_weather_enabled = bool(GameState.settings.get("dynamic_weather_cycle", true))
	var pref_w: String = str(GameState.settings.get("weather_preset", current_weather))
	if WEATHER_PARAMS.has(pref_w) and pref_w != current_weather:
		current_weather = pref_w

	var quality: String = GameState.effective_graphics_quality()
	if env:
		env.glow_enabled = bool(GameState.settings.get("bloom_enabled", true))
		var ssr_pref := bool(GameState.settings.get("ssr_enabled", true))
		match quality:
			"low":
				env.ssr_enabled = false
				env.ssao_enabled = false
				env.ssil_enabled = false
				env.volumetric_fog_enabled = false
				_quality_fog_scale = 0.78
			"medium":
				# Alle Effekte bleiben an, nur guenstigere Qualitaet (SSR-Schritte, SSAO-Stufe, Licht-Reichweite im GraphicsTuner).
				env.ssr_enabled = ssr_pref
				env.ssr_max_steps = 20
				env.ssao_enabled = true
				env.ssil_enabled = true
				env.volumetric_fog_enabled = true
				_quality_fog_scale = 0.95
			_:
				env.ssr_enabled = ssr_pref
				env.ssr_max_steps = 36
				env.ssao_enabled = true
				env.ssil_enabled = true
				env.volumetric_fog_enabled = true
				_quality_fog_scale = 1.0
	if main_light:
		var sh_pref := bool(GameState.settings.get("shadows_enabled", true))
		main_light.shadow_enabled = sh_pref and (quality != "low")
		main_light.directional_shadow_max_distance = 130.0 if quality == "medium" else 195.0


func set_time_of_day(hours: float, instant_sync: bool = true) -> void:
	time_of_day = fposmod(hours, 24.0)
	GameState.settings["time_of_day"] = snappedf(time_of_day, 0.01)
	if instant_sync:
		_update_atmosphere(0.0, true)


func cycle_time_preset() -> String:
	var best_idx := 0
	for i in range(TIME_PRESETS.size()):
		if float(TIME_PRESETS[i]["hour"]) > time_of_day + 0.35:
			best_idx = i
			break
	var chosen: Dictionary = TIME_PRESETS[best_idx]
	set_time_of_day(float(chosen["hour"]), true)
	var lbl := "%s (%s)" % [str(chosen["label"]), get_formatted_clock()]
	time_preset_jumped.emit(time_of_day, str(chosen["label"]))
	return lbl


func set_weather(weather_id: String, instant: bool = false) -> void:
	if not WEATHER_PARAMS.has(weather_id):
		return
	current_weather = weather_id
	GameState.settings["weather_preset"] = weather_id
	_weather_auto_timer = randf_range(150.0, 240.0)
	if instant:
		_snap_weather_scalars(weather_id)
		_update_atmosphere(0.0, true)
	weather_changed.emit(weather_id, get_weather_label())


func cycle_weather() -> String:
	var idx := WEATHER_ORDER.find(current_weather)
	var nxt := WEATHER_ORDER[(idx + 1) % WEATHER_ORDER.size()]
	set_weather(nxt, false)
	return get_weather_label()


func get_weather_label() -> String:
	return str(WEATHER_LABELS.get(current_weather, "Bewoelkt"))


func get_period_label() -> String:
	if time_of_day >= 5.2 and time_of_day < 7.6:
		return "Sonnenaufgang"
	elif time_of_day >= 7.6 and time_of_day < 12.0:
		return "Vormittag"
	elif time_of_day >= 12.0 and time_of_day < 16.8:
		return "Nachmittag"
	elif time_of_day >= 16.8 and time_of_day < 19.6:
		return "Goldene Stunde"
	elif time_of_day >= 19.6 and time_of_day < 21.4:
		return "Blaue Stunde"
	else:
		return "Sternennacht"


func get_formatted_clock() -> String:
	var h := int(floor(time_of_day)) % 24
	var m := int(floor((time_of_day - floor(time_of_day)) * 60.0)) % 60
	return "%02d:%02d" % [h, m]


func _snap_weather_scalars(wid: String) -> void:
	var wp: Dictionary = WEATHER_PARAMS.get(wid, WEATHER_PARAMS["partly_cloudy"])
	_w_cloud_cov = float(wp["cloud_cov"])
	_w_cloud_dens = float(wp["cloud_dens"])
	_w_cloud_dark = float(wp["cloud_dark"])
	_w_cloud_spd = float(wp["cloud_spd"])
	_w_rain = float(wp["rain"])
	_w_fog_mult = float(wp["fog_mult"])
	_w_wet = float(wp["wet"])
	_w_sun_mult = float(wp["sun_mult"])
	_w_haze = float(wp["haze"])


func _process(delta: float) -> void:
	if dynamic_time_enabled:
		var prev_h := time_of_day
		time_of_day = fposmod(time_of_day + delta * time_speed_hours_per_sec, 24.0)
		if prev_h > 22.0 and time_of_day < 2.0:
			GameState.advance_day(1)

	if dynamic_weather_enabled:
		_weather_auto_timer -= delta
		if _weather_auto_timer <= 0.0:
			# Natural European small-town weather transitions
			var pool := ["clear", "partly_cloudy", "partly_cloudy", "foggy", "rain", "storm"]
			var pick: String = pool[randi() % pool.size()]
			if pick == current_weather:
				pick = WEATHER_ORDER[(WEATHER_ORDER.find(current_weather) + 1) % WEATHER_ORDER.size()]
			set_weather(pick, false)

	# Storm lightning flash generator!
	if current_weather == "storm" and _w_rain > 0.72:
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			# Etwa 40% grosse Haupt-Blitze, 60% kleinere, nahere Blitze.
			var is_main := randf() < 0.40
			_lightning_flash = randf_range(0.95, 1.35) if is_main else randf_range(0.35, 0.80)
			_lightning_timer = randf_range(7.0, 16.0) if is_main else randf_range(4.0, 10.0)
			thunder_triggered.emit(clampf(_lightning_flash, 0.35, 1.0))
	_lightning_flash = maxf(0.0, _lightning_flash - delta * 3.8)

	_update_atmosphere(delta, false)


func _sample_time_keyframes(h: float) -> Dictionary:
	var n := TIME_KEYS.size()
	var k0: Dictionary = TIME_KEYS[n - 1]
	var k1: Dictionary = TIME_KEYS[0]
	var t := 0.0
	for i in range(n):
		var a: Dictionary = TIME_KEYS[i]
		var b: Dictionary = TIME_KEYS[(i + 1) % n]
		var ha: float = float(a["h"])
		var hb: float = float(b["h"])
		if hb <= ha:
			hb += 24.0
		var hh := h
		if hh < ha:
			hh += 24.0
		if hh >= ha and hh <= hb:
			k0 = a
			k1 = b
			t = clampf((hh - ha) / maxf(0.001, hb - ha), 0.0, 1.0)
			# Smoothstep for buttery sunrise/sunset transitions
			t = t * t * (3.0 - 2.0 * t)
			break

	return {
		"zen": (k0["zen"] as Color).lerp(k1["zen"] as Color, t),
		"mid": (k0["mid"] as Color).lerp(k1["mid"] as Color, t),
		"hor": (k0["hor"] as Color).lerp(k1["hor"] as Color, t),
		"gnd": (k0["gnd"] as Color).lerp(k1["gnd"] as Color, t),
		"sun": (k0["sun"] as Color).lerp(k1["sun"] as Color, t),
		"clit": (k0["clit"] as Color).lerp(k1["clit"] as Color, t),
		"csha": (k0["csha"] as Color).lerp(k1["csha"] as Color, t),
		"amb": (k0["amb"] as Color).lerp(k1["amb"] as Color, t),
		"ambe": lerpf(float(k0["ambe"]), float(k1["ambe"]), t),
		"fog": (k0["fog"] as Color).lerp(k1["fog"] as Color, t),
		"sune": lerpf(float(k0["sune"]), float(k1["sune"]), t),
		"moone": lerpf(float(k0["moone"]), float(k1["moone"]), t),
		"sglow": lerpf(float(k0["sglow"]), float(k1["sglow"]), t),
		"stars": lerpf(float(k0["stars"]), float(k1["stars"]), t),
		"night": lerpf(float(k0["night"]), float(k1["night"]), t),
		"exp": lerpf(float(k0["exp"]), float(k1["exp"]), t),
	}


func _update_atmosphere(delta: float, force_world_sync: bool) -> void:
	# Smoothly blend weather parameters over ~5 seconds so weather shifts feel magical & natural
	var wp: Dictionary = WEATHER_PARAMS.get(current_weather, WEATHER_PARAMS["partly_cloudy"])
	var blend := 1.0 if (delta <= 0.0 or force_world_sync) else (1.0 - exp(-0.45 * delta))
	_w_cloud_cov = lerpf(_w_cloud_cov, float(wp["cloud_cov"]), blend)
	_w_cloud_dens = lerpf(_w_cloud_dens, float(wp["cloud_dens"]), blend)
	_w_cloud_dark = lerpf(_w_cloud_dark, float(wp["cloud_dark"]), blend)
	_w_cloud_spd = lerpf(_w_cloud_spd, float(wp["cloud_spd"]), blend)
	_w_rain = lerpf(_w_rain, float(wp["rain"]), blend)
	_w_fog_mult = lerpf(_w_fog_mult, float(wp["fog_mult"]), blend)
	_w_wet = lerpf(_w_wet, float(wp["wet"]), blend)
	_w_sun_mult = lerpf(_w_sun_mult, float(wp["sun_mult"]), blend)
	_w_haze = lerpf(_w_haze, float(wp["haze"]), blend)

	var k := _sample_time_keyframes(time_of_day)
	night_factor = float(k["night"])
	# Authentic dry sunlit tarmac in Clear weather; natural evening dampness at night; full puddles in rain/storm!
	road_wetness = clampf(maxf(_w_wet, night_factor * 0.28), 0.03, 1.0)
	rain_intensity_live = _w_rain

	# Compute realistic Sun & Moon orbital directions across our European valley
	# Sun rises ~06:00 in East (+X), peaks ~13:00 high South-West, sets ~19:15 in West (-X/-Z)
	var sun_phase := ((time_of_day - 6.0) / 13.2) * PI # 0 = sunrise, PI/2 = noon, PI = sunset
	var sun_elev := sin(sun_phase) * 1.08 # up to ~62 deg elevation
	var sun_azim := lerpf(-1.25, 1.38, clampf((time_of_day - 5.0) / 15.0, 0.0, 1.0))
	var sun_dir := Vector3(
		-sin(sun_azim) * cos(sun_elev),
		sin(sun_elev),
		-cos(sun_azim) * cos(sun_elev)
	).normalized()
	if time_of_day < 5.0 or time_of_day > 20.5:
		sun_dir.y = -absf(sun_dir.y) - 0.25
		sun_dir = sun_dir.normalized()

	# Moon arcs gracefully across the northern alpine night sky above the Rathaus Clock Tower!
	var moon_t := fposmod(time_of_day + 12.0, 24.0)
	var moon_u := clampf((moon_t - 5.5) / 13.5, 0.0, 1.0)
	var moon_elev := clampf(sin(moon_u * PI) * 0.44 + 0.24, 0.22, 0.68)
	var moon_azim := lerpf(-0.48, 0.52, moon_u)
	var moon_dir := Vector3(
		sin(moon_azim) * cos(moon_elev),
		sin(moon_elev),
		-cos(moon_azim) * cos(moon_elev)
	).normalized()

	# Overcast / Storm tinting on sky & clouds
	var overcast_gray := Color(0.22, 0.25, 0.31).lerp(Color(0.05, 0.06, 0.10), night_factor)
	var zen_col: Color = (k["zen"] as Color).lerp(overcast_gray * 0.78, _w_cloud_dark * 0.85)
	var mid_col: Color = (k["mid"] as Color).lerp(overcast_gray * 0.92, _w_cloud_dark * 0.82)
	var hor_col: Color = (k["hor"] as Color).lerp(overcast_gray * 1.15, _w_cloud_dark * 0.78)
	var gnd_col: Color = (k["gnd"] as Color).lerp(overcast_gray * 0.45, _w_cloud_dark * 0.75)
	var clit_col: Color = (k["clit"] as Color).lerp(overcast_gray * 1.15, _w_cloud_dark * 0.86)
	var csha_col: Color = (k["csha"] as Color).lerp(overcast_gray * 0.48, _w_cloud_dark * 0.88)

	var sun_vis := clampf(smoothstep(-0.08, 0.10, sun_dir.y), 0.0, 1.0) * (1.0 - _w_cloud_dark * 0.78)
	var moon_vis := clampf(float(k["stars"]) * (1.0 - _w_cloud_dark * 0.75), 0.0, 1.0)
	var star_vis := float(k["stars"]) * (1.0 - _w_cloud_dark * 0.85)

	if sky_mat:
		sky_mat.set_shader_parameter("zenith_color", zen_col)
		sky_mat.set_shader_parameter("mid_sky_color", mid_col)
		sky_mat.set_shader_parameter("horizon_color", hor_col)
		sky_mat.set_shader_parameter("ground_color", gnd_col)
		sky_mat.set_shader_parameter("sun_dir", sun_dir)
		sky_mat.set_shader_parameter("moon_dir", moon_dir)
		sky_mat.set_shader_parameter("sun_color", k["sun"] as Color)
		sky_mat.set_shader_parameter("sun_strength", sun_vis)
		sky_mat.set_shader_parameter("moon_strength", moon_vis)
		sky_mat.set_shader_parameter("star_visibility", star_vis)
		sky_mat.set_shader_parameter("sunset_glow", float(k["sglow"]) * (1.0 - _w_cloud_dark * 0.65))
		sky_mat.set_shader_parameter("cloud_coverage", _w_cloud_cov)
		sky_mat.set_shader_parameter("cloud_density", _w_cloud_dens)
		sky_mat.set_shader_parameter("cloud_speed", _w_cloud_spd)
		sky_mat.set_shader_parameter("cloud_lit_color", clit_col)
		sky_mat.set_shader_parameter("cloud_shadow_color", csha_col)
		sky_mat.set_shader_parameter("haze_amount", _w_haze)
		sky_mat.set_shader_parameter("lightning_flash", _lightning_flash)

	# Drive single DirectionalLight3D cleanly as Sun (day/sunset) or Moon (night)
	if main_light:
		var use_sun := float(k["sune"]) >= float(k["moone"])
		var active_dir := sun_dir if use_sun else moon_dir
		# Clamp pitch so shadow rays never go completely horizontal
		var safe_dir := Vector3(active_dir.x, maxf(0.16, active_dir.y), active_dir.z).normalized()
		main_light.look_at_from_position(safe_dir * 50.0, Vector3.ZERO, Vector3.UP)
		var base_e := float(k["sune"]) if use_sun else float(k["moone"])
		var target_col: Color = (k["sun"] as Color) if use_sun else Color(0.72, 0.84, 1.0)
		if _lightning_flash > 0.05:
			target_col = target_col.lerp(Color(0.84, 0.92, 1.0), clampf(_lightning_flash, 0.0, 1.0))
		main_light.light_color = target_col
		main_light.light_energy = base_e * _w_sun_mult + _lightning_flash * 2.4

	if fill_light:
		fill_light.light_color = (k["hor"] as Color).lerp(Color(0.92, 0.76, 0.58), night_factor * 0.55)
		fill_light.light_energy = lerpf(0.45, 0.34, night_factor) * (1.0 - _w_cloud_dark * 0.25)

	if env:
		env.ambient_light_color = (k["amb"] as Color).lerp(overcast_gray * 1.3, _w_cloud_dark * 0.45)
		env.ambient_light_energy = float(k["ambe"]) * lerpf(0.86, 0.70, _w_cloud_dark) + _lightning_flash * 0.55
		env.tonemap_exposure = float(k["exp"]) * 1.02
		var fog_col := (k["fog"] as Color).lerp(overcast_gray * 1.2, _w_cloud_dark * 0.75)
		env.fog_light_color = fog_col
		env.fog_density = 0.00064 * _w_fog_mult * _quality_fog_scale
		env.fog_aerial_perspective = lerpf(0.40, 0.62, clampf(_w_haze, 0.0, 1.0))
		env.glow_intensity = lerpf(0.18, 0.34, night_factor)
		if env.volumetric_fog_enabled:
			env.volumetric_fog_albedo = fog_col.lerp(Color(0.92, 0.90, 0.88), 0.38)
			env.volumetric_fog_density = clampf(0.0018 * _w_fog_mult + _w_rain * 0.0038 + night_factor * 0.0012, 0.0010, 0.0115)

	# Sync live rain particles
	if rain_system:
		rain_system.set_weather_rain(_w_rain, current_weather == "storm")

	# Throttle shared material & city-light updates to ~6 Hz (zero CPU overhead!)
	_material_sync_timer -= delta
	if force_world_sync or _material_sync_timer <= 0.0:
		_material_sync_timer = 0.16
		MaterialLibrary.set_environment_atmosphere(night_factor, road_wetness, rain_intensity_live)
		if city_builder:
			city_builder.set_day_night_factor(night_factor)


func _get_sky_shader_code() -> String:
	return """
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.08, 0.16, 0.42);
uniform vec3 mid_sky_color : source_color = vec3(0.42, 0.28, 0.50);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.46, 0.26);
uniform vec3 ground_color : source_color = vec3(0.14, 0.10, 0.14);

uniform vec3 sun_dir = vec3(-0.7, 0.14, -0.7);
uniform vec3 moon_dir = vec3(0.5, 0.55, -0.66);
uniform vec3 sun_color : source_color = vec3(1.0, 0.62, 0.32);
uniform float sun_strength = 1.0;
uniform float moon_strength = 0.0;
uniform float star_visibility = 0.15;
uniform float sunset_glow = 0.9;

uniform float cloud_coverage = 0.52;
uniform float cloud_density = 0.84;
uniform float cloud_speed = 0.013;
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.68, 0.42);
uniform vec3 cloud_shadow_color : source_color = vec3(0.26, 0.18, 0.34);
uniform float haze_amount = 0.22;
uniform float lightning_flash = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i + vec2(0.0, 0.0)), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = rot * p * 2.04 + vec2(11.7, 23.1);
		a *= 0.50;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float ey = dir.y;
	vec3 sdir = normalize(sun_dir);
	vec3 mdir = normalize(moon_dir);

	// 1. Rich Multi-Stop Atmospheric Scattering Dome
	vec3 col;
	if (ey >= 0.0) {
		float t_mid = pow(ey, 0.36);
		float t_zen = pow(ey, 0.78);
		col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.52, t_mid));
		col = mix(col, zenith_color, smoothstep(0.18, 1.0, t_zen));
	} else {
		col = mix(horizon_color, ground_color, smoothstep(0.0, 0.28, -ey));
	}

	float sun_dot = max(dot(dir, sdir), 0.0);
	float moon_dot = max(dot(dir, mdir), 0.0);

	// Lush warm azimuthal sunrise/sunset glow band + subtle Belt-of-Venus rose tint!
	if (ey > -0.08 && sunset_glow > 0.01) {
		float horiz_mask = pow(1.0 - clamp(ey, 0.0, 1.0), 2.4);
		float glow_band = pow(sun_dot, 2.8) * horiz_mask * sunset_glow;
		col += sun_color * glow_band * 0.72;
		// Opposite horizon soft rose-violet twilight blush
		float anti_dot = max(dot(dir, -sdir), 0.0);
		col += vec3(0.55, 0.24, 0.42) * pow(anti_dot, 2.0) * horiz_mask * sunset_glow * 0.22;
	}

	// 2. Crisp Luminous Sun Disk + Radiant Mie Corona
	if (sun_strength > 0.01 && ey > -0.04) {
		float above_h = smoothstep(-0.03, 0.03, ey);
		float sun_disk = smoothstep(0.99962, 0.99985, sun_dot);
		float sun_core = pow(sun_dot, 320.0) * 1.9;
		float sun_inner = pow(sun_dot, 38.0) * 0.68;
		float sun_halo = pow(sun_dot, 7.0) * 0.34;
		vec3 core_col = mix(sun_color, vec3(1.0, 0.99, 0.94), 0.72);
		col += (sun_color * (sun_halo + sun_inner) + core_col * (sun_core + sun_disk * 8.5)) * sun_strength * above_h;
	}

	// 3. Sculpted Painterly Billowing Clouds (Cumulus + Wispy High Cirrus)
	float cloud_alpha = 0.0;
	vec3 cloud_col = vec3(0.0);

	if (ey > 0.005) {
		// Projected curved-dome perspective plane
		vec2 wind = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.32);
		vec2 p_uv = dir.xz / (ey + 0.18);

		// Billowing Makoto-Shinkai / Forza-Horizon style sculpted cumulus puffs!
		float n_base = fbm(p_uv * 0.92 + wind);
		float n_billow = fbm(p_uv * 2.35 + wind * 1.45 + vec2(3.7, -5.2));
		float n_fine = noise2(p_uv * 6.4 + wind * 2.1);
		float shape = n_base * 0.66 + n_billow * 0.25 + n_fine * 0.09;

		// Delicate high-altitude wind-swept cirrus ribbons
		float cirrus = fbm(p_uv * vec2(1.8, 0.52) + wind * 0.45 + vec2(-8.1, 5.9));
		cirrus = smoothstep(0.58, 0.85, cirrus) * 0.28;

		// Sharper sculpted cloud silhouettes (distinct fluffy edges instead of uniform haze!)
		float cov_thresh = mix(0.68, 0.32, clamp(cloud_coverage, 0.0, 1.0));
		float cum_alpha = smoothstep(cov_thresh, cov_thresh + 0.145, shape);
		float horizon_fade = smoothstep(0.01, 0.14, ey);
		cloud_alpha = clamp((cum_alpha * cloud_density + cirrus * (0.40 + cloud_coverage * 0.50)) * horizon_fade, 0.0, 0.98);

		// Crisp 3D directional self-shadowing along Sun/Moon direction (bright sunlit tops, rich undersides!)
		vec3 light_ref = (sun_strength >= moon_strength) ? sdir : mdir;
		vec2 sample_off = light_ref.xz / max(0.32, light_ref.y + 0.42) * 0.075;
		float n_toward_sun = fbm((p_uv + sample_off) * 0.92 + wind);
		float height_lit = clamp(0.46 + (n_base - n_toward_sun) * 4.2 + (1.0 - cum_alpha) * 0.32, 0.0, 1.0);

		cloud_col = mix(cloud_shadow_color, cloud_lit_color, smoothstep(0.12, 0.88, height_lit));

		// Dramatic golden/rose forward-scattering silver lining around the Sun!
		float edge_rim = (1.0 - cum_alpha * 0.58) * cum_alpha;
		float silver = pow(sun_dot, 5.0) * (0.35 + edge_rim * 1.45) * sun_strength;
		cloud_col += sun_color * silver * (0.75 + sunset_glow * 1.45);

		// Warm horizon sunset under-glow kissing cloud undersides!
		if (sunset_glow > 0.05) {
			float under = (1.0 - height_lit) * pow(1.0 - clamp(ey, 0.0, 1.0), 1.4) * sunset_glow;
			cloud_col += mix(sun_color, vec3(1.0, 0.38, 0.34), 0.45) * under * 0.55;
		}

		// Silver lunar edge glow on night clouds near the Moon!
		float moon_rim = pow(moon_dot, 8.0) * (1.0 - cum_alpha * 0.5) * moon_strength;
		cloud_col += vec3(0.68, 0.82, 1.0) * moon_rim * 0.65;

		// Internal storm sheet-lightning illumination!
		if (lightning_flash > 0.01) {
			float bolt_spot = smoothstep(0.38, 0.82, n_billow);
			cloud_col += vec3(0.80, 0.90, 1.0) * lightning_flash * (0.50 + bolt_spot * 1.35);
		}
	}

	// 4. Pinpoint Twinkling Starfield & Luminous Milky Way Band (behind clouds!)
	if (star_visibility > 0.02 && ey > 0.02) {
		float sky_clear = (1.0 - cloud_alpha * 0.94) * smoothstep(0.02, 0.20, ey) * star_visibility;
		if (sky_clear > 0.01) {
			// Sweeping glowing Milky Way cosmic nebula band across the alpine zenith
			vec3 mw_axis = normalize(vec3(0.48, 0.32, 0.81));
			float mw_band = exp(-pow(dot(dir, mw_axis) * 3.4, 2.0));
			float mw_dust = fbm(dir.xz / (ey + 0.52) * 3.2 + vec2(3.1, 7.2));
			float mw_rift = fbm(dir.xz / (ey + 0.52) * 6.5 + vec2(-2.4, 4.1));
			vec3 mw_col = mix(vec3(0.16, 0.22, 0.42), vec3(0.34, 0.28, 0.54), mw_dust);
			col += mw_col * mw_band * smoothstep(0.28, 0.76, mw_dust) * (0.65 + 0.55 * mw_rift) * sky_clear * 0.68;

			// Layer 1: Crisp pinpoint hero stars with realistic color temperatures & soft twinkle
			vec3 grid1 = floor(dir * 320.0);
			float r1 = hash31(grid1);
			if (r1 > 0.991) {
				vec3 cell_center = normalize(grid1 + 0.5);
				float d = length(dir - cell_center) * 320.0;
				float mag = pow(fract(r1 * 173.1), 2.4);
				float pt = smoothstep(0.22 + mag * 0.14, 0.02, d);
				float twk = 0.74 + 0.26 * sin(TIME * (1.8 + fract(r1 * 97.0) * 3.0) + r1 * 80.0);
				vec3 tint = mix(vec3(0.74, 0.88, 1.0), vec3(1.0, 0.90, 0.72), fract(r1 * 43.0));
				col += tint * pt * twk * (0.9 + mag * 2.6) * sky_clear;
			}
			// Layer 2: Delicate pinpoint background star dust (denser inside Milky Way!)
			vec3 grid2 = floor(dir * 520.0);
			float r2 = hash31(grid2 + 13.7);
			float thresh2 = mix(0.9935, 0.986, mw_band);
			if (r2 > thresh2) {
				vec3 cc2 = normalize(grid2 + 0.5);
				float d2 = length(dir - cc2) * 520.0;
				float pt2 = smoothstep(0.20, 0.02, d2);
				col += vec3(0.82, 0.89, 1.0) * pt2 * 0.95 * sky_clear;
			}
		}
	}

	// 5. Crisp Detailed Full Moon with Realistic Maria & Silver Aureole Halo!
	if (moon_strength > 0.05 && ey > 0.03) {
		float moon_clear = (1.0 - cloud_alpha * 0.84) * moon_strength * smoothstep(0.03, 0.10, ey);
		float m_halo = pow(moon_dot, 36.0) * 0.45 + pow(moon_dot, 8.0) * 0.09;
		col += vec3(0.64, 0.78, 1.0) * m_halo * moon_clear;
		if (moon_dot > 0.99935) {
			float m_disk = smoothstep(0.99942, 0.99962, moon_dot);
			vec3 right_m = normalize(cross(vec3(0.0, 1.0, 0.0), mdir));
			vec3 up_m = cross(mdir, right_m);
			vec2 m_uv = vec2(dot(dir - mdir, right_m), dot(dir - mdir, up_m)) * 68.0;
			float maria = fbm(m_uv + vec2(2.4, 1.8));
			vec3 lunar_tex = mix(vec3(0.68, 0.74, 0.86), vec3(1.0, 0.99, 0.94), smoothstep(0.32, 0.66, maria));
			col = mix(col, lunar_tex * 2.8, m_disk * moon_clear);
		}
	}

	// Composite clouds cleanly over sky, stars & moon
	col = mix(col, cloud_col, cloud_alpha);

	// Soft horizon atmospheric haze blending sky into distant hills
	if (ey > -0.05) {
		float h_haze = pow(1.0 - clamp(abs(ey), 0.0, 1.0), 4.5) * haze_amount;
		col = mix(col, horizon_color * 0.96, clamp(h_haze, 0.0, 0.68));
	}

	// Subtle lightning ambient sky bounce
	col += vec3(0.45, 0.55, 0.72) * lightning_flash * 0.35;

	COLOR = col;
}
"""
