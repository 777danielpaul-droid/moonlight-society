class_name MaterialLibrary
extends RefCounted
## Stylized-Realism European Small-Town PBR Material Factory for Midnight Society.
## Provides damp-sheen reflective asphalt (with cool blue-white markings),
## granite cobblestone plazas, weathered mineral plasters, dressed ashlar stone,
## scalloped terracotta & slate roof tiles, painted shutters, warm multi-pane windows,
## artisan shopfronts, striped awnings, wrought iron, foliage & vehicle materials.

const PBR_ROOT := "res://assets/textures/pbr/"

static var _cache: Dictionary = {}
static var current_night_factor: float = 0.0
static var current_road_wetness: float = 0.36
static var current_rain_intensity: float = 0.0


static func clear_cache() -> void:
	_cache.clear()


static func set_environment_atmosphere(night_factor: float, road_wetness: float, rain_intensity: float = 0.0) -> void:
	var nf := clampf(night_factor, 0.0, 1.0)
	var wet := clampf(road_wetness, 0.0, 1.0)
	var rain := clampf(rain_intensity, 0.0, 1.0)
	current_night_factor = nf
	current_road_wetness = wet
	current_rain_intensity = rain
	var win_scale := lerpf(0.04, 1.0, nf)
	var shop_scale := lerpf(0.14, 1.0, nf)
	var lantern_scale := lerpf(0.03, 1.0, nf)

	RealisticTreeBuilder.set_atmosphere(wet, 0.42 + rain * 1.45)

	for key in _cache.keys():
		var k := str(key)
		var val: Variant = _cache[key]
		if val is ShaderMaterial:
			var sm := val as ShaderMaterial
			if k.begins_with("euro_asphalt_") or k.begins_with("pbr_asphalt_") or k.begins_with("pbr_road_strip_"):
				sm.set_shader_parameter("road_wetness", wet)
				sm.set_shader_parameter("rain_intensity", rain)
				sm.set_shader_parameter("night_factor", nf)
			elif k.begins_with("euro_cobble_"):
				sm.set_shader_parameter("road_wetness", wet)
				sm.set_shader_parameter("rain_intensity", rain)
			elif k == "euro_meadow_grass":
				sm.set_shader_parameter("wetness", wet)
			elif k.begins_with("sky_facade_"):
				sm.set_shader_parameter("night_factor", nf)
				sm.set_shader_parameter("wetness", wet)
			elif k.begins_with("euro_plaster_") or k.begins_with("euro_stone_"):
				sm.set_shader_parameter("wetness", wet)
			continue
		if not (val is StandardMaterial3D):
			continue
		var m := val as StandardMaterial3D
		if k == "euro_sidewalk":
			m.roughness = lerpf(0.82, 0.34, wet)
			m.clearcoat = lerpf(0.03, 0.56, wet)
			m.clearcoat_roughness = lerpf(0.32, 0.12, wet)
		elif k == "euro_win_0":
			m.emission_energy_multiplier = 1.20 * win_scale
		elif k == "euro_win_1":
			m.emission_energy_multiplier = 0.92 * win_scale
		elif k == "euro_win_2":
			m.emission_energy_multiplier = 0.65 * win_scale
		elif k.begins_with("euro_shopfront_"):
			m.emission_energy_multiplier = 1.42 * shop_scale
		elif k.begins_with("euro_lantern_"):
			var parts := k.split("_")
			var base_e := float(parts[2]) if parts.size() >= 3 else 3.8
			m.emission_energy_multiplier = base_e * lantern_scale
		elif k.begins_with("sky_facade_"):
			m.emission_energy_multiplier = lerpf(0.02, 1.15, nf)
		elif k == "urban_plaza_ground":
			m.roughness = lerpf(0.84, 0.36, wet)
			m.clearcoat = lerpf(0.02, 0.52, wet)


static func _load_tex(rel_path: String) -> Texture2D:
	var full := PBR_ROOT + rel_path
	if _cache.has(full):
		return _cache[full] as Texture2D
	var tex := load(full) as Texture2D
	_cache[full] = tex
	return tex


# ==============================================================================
# 1. PHOTOREALISTIC ASPHALT (DUAL-1K PBR + PUDDLES + CRACKS + RIPPLES) & COBBLES
# ==============================================================================
static func get_european_asphalt_material(with_markings: bool = true) -> Material:
	var key := "euro_asphalt_%s" % ("marked" if with_markings else "plain")
	if _cache.has(key):
		return _cache[key] as Material

	var sh := load("res://shaders/road_photoreal.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("asphalt_albedo_a", _load_tex("Asphalt025C/Asphalt025C_1K-JPG_Color.jpg"))
	mat.set_shader_parameter("asphalt_normal_a", _load_tex("Asphalt025C/Asphalt025C_1K-JPG_NormalGL.jpg"))
	mat.set_shader_parameter("asphalt_rough_a", _load_tex("Asphalt025C/Asphalt025C_1K-JPG_Roughness.jpg"))
	mat.set_shader_parameter("asphalt_albedo_b", _load_tex("Asphalt012/Asphalt012_1K-JPG_Color.jpg"))
	mat.set_shader_parameter("asphalt_normal_b", _load_tex("Asphalt012/Asphalt012_1K-JPG_NormalGL.jpg"))
	mat.set_shader_parameter("show_markings", with_markings)
	mat.set_shader_parameter("road_wetness", 0.36)
	mat.set_shader_parameter("rain_intensity", 0.0)
	mat.set_shader_parameter("night_factor", 0.0)
	_cache[key] = mat
	return mat


static func get_cobblestone_material(uv_scale: Vector3 = Vector3(1.0, 1.0, 1.0)) -> Material:
	var key := "euro_cobble_%s" % str(uv_scale)
	if _cache.has(key):
		return _cache[key] as Material

	var maps := _get_or_create_cobblestone_pbr()
	var sh := load("res://shaders/cobblestone_photoreal.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("cobble_albedo", maps["albedo"])
	mat.set_shader_parameter("cobble_normal", maps["normal"])
	mat.set_shader_parameter("cobble_rough", maps["roughness"])
	mat.set_shader_parameter("tile_scale", 0.30)
	mat.set_shader_parameter("road_wetness", 0.36)
	mat.set_shader_parameter("rain_intensity", 0.0)
	_cache[key] = mat
	return mat


static func get_granite_sidewalk_material() -> StandardMaterial3D:
	if _cache.has("euro_sidewalk"):
		return _cache["euro_sidewalk"]
	var maps := _get_or_create_sidewalk_pbr()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.68, 0.69, 0.72)
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.62
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 0.76
	mat.metallic = 0.02
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.06
	mat.clearcoat_roughness = 0.28
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache["euro_sidewalk"] = mat
	return mat


static func get_wet_asphalt_material(_uv_scale: Vector3 = Vector3(1.0, 1.0, 1.0), _with_lanes: bool = false) -> Material:
	return get_european_asphalt_material(false)


static func get_road_strip_material(_uv_length: float = 10.0) -> Material:
	return get_european_asphalt_material(true)


# ==============================================================================
# 2. CLASSICAL EUROPEAN ARCHITECTURAL MATERIALS (PLASTER, STONE, ROOFS, WOOD)
# ==============================================================================
const EURO_PLASTER_PALETTE: Array[Color] = [
	Color(0.84, 0.79, 0.70), # 0: Warm Limestone Cream
	Color(0.79, 0.64, 0.46), # 1: Soft Tuscan Ochre
	Color(0.73, 0.49, 0.42), # 2: Muted Terracotta Rose
	Color(0.57, 0.64, 0.55), # 3: Provencal Sage Olive
	Color(0.51, 0.59, 0.68), # 4: Heritage Slate Blue
	Color(0.77, 0.69, 0.59), # 5: Antique Sandstone
	Color(0.80, 0.62, 0.51), # 6: Venetian Apricot
	Color(0.87, 0.84, 0.78), # 7: Warm Alpine Ivory
]

static func get_euro_plaster_material(idx: int) -> Material:
	var pi := posmod(idx, EURO_PLASTER_PALETTE.size())
	var key := "euro_plaster_%d" % pi
	if _cache.has(key):
		return _cache[key] as Material

	var sh := load("res://shaders/building_photoreal.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tex_albedo", _get_or_create_plaster_albedo())
	mat.set_shader_parameter("tex_normal", _load_tex("Concrete034/Concrete034_1K-JPG_NormalGL.jpg"))
	mat.set_shader_parameter("tex_rough", _load_tex("Concrete034/Concrete034_1K-JPG_Roughness.jpg"))
	mat.set_shader_parameter("base_tint", EURO_PLASTER_PALETTE[pi])
	mat.set_shader_parameter("base_roughness", 0.88)
	mat.set_shader_parameter("normal_strength", 0.48)
	mat.set_shader_parameter("grime_strength", 0.40)
	mat.set_shader_parameter("wetness", current_road_wetness)
	_cache[key] = mat
	return mat


static func get_euro_stone_material(tint: Color = Color(0.62, 0.60, 0.57)) -> Material:
	var key := "euro_stone_%s" % tint.to_html(false)
	if _cache.has(key):
		return _cache[key] as Material

	var maps := _get_or_create_ashlar_stone_pbr()
	var sh := load("res://shaders/building_photoreal.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tex_albedo", maps["albedo"])
	mat.set_shader_parameter("tex_normal", maps["normal"])
	mat.set_shader_parameter("tex_rough", maps["roughness"])
	mat.set_shader_parameter("base_tint", tint)
	mat.set_shader_parameter("base_roughness", 0.80)
	mat.set_shader_parameter("normal_strength", 0.86)
	mat.set_shader_parameter("grime_strength", 0.48)
	mat.set_shader_parameter("wetness", current_road_wetness)
	_cache[key] = mat
	return mat


static func get_euro_roof_material(style_idx: int) -> StandardMaterial3D:
	var si := posmod(style_idx, 3)
	var key := "euro_roof_%d" % si
	if _cache.has(key):
		return _cache[key]

	var maps := _get_or_create_roof_tile_pbr(si)
	var mat := StandardMaterial3D.new()
	match si:
		0: mat.albedo_color = Color(0.76, 0.37, 0.27) # Classic Terracotta Clay Tiles
		1: mat.albedo_color = Color(0.68, 0.43, 0.29) # Aged Warm Sienna Tiles
		_: mat.albedo_color = Color(0.26, 0.31, 0.39) # Natural Blue-Charcoal Slate
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.95
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 0.46 if si == 2 else 0.58
	mat.metallic = 0.06
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.36 # Subtle night-dew sheen catching moonlight on rooftops!
	mat.clearcoat_roughness = 0.28
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


const EURO_WOOD_PALETTE: Array[Color] = [
	Color(0.18, 0.31, 0.23), # 0: Classic Forest Green Shutters
	Color(0.18, 0.26, 0.37), # 1: Heritage Slate Navy Shutters
	Color(0.39, 0.16, 0.19), # 2: Burgundy Wine Doors/Shutters
	Color(0.34, 0.23, 0.15), # 3: Warm Aged Oak Timber & Beams
	Color(0.86, 0.83, 0.77), # 4: Painted Cream Window Frames
]

static func get_euro_wood_material(idx: int) -> StandardMaterial3D:
	var wi := posmod(idx, EURO_WOOD_PALETTE.size())
	var key := "euro_wood_%d" % wi
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = EURO_WOOD_PALETTE[wi]
	mat.roughness = 0.68
	mat.metallic = 0.04
	_cache[key] = mat
	return mat


static func get_wrought_iron_material() -> StandardMaterial3D:
	if _cache.has("euro_wrought_iron"):
		return _cache["euro_wrought_iron"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.11, 0.13)
	mat.metallic = 0.85
	mat.roughness = 0.38
	_cache["euro_wrought_iron"] = mat
	return mat


static func get_copper_patina_material() -> StandardMaterial3D:
	if _cache.has("euro_copper_patina"):
		return _cache["euro_copper_patina"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.48, 0.44)
	mat.metallic = 0.62
	mat.roughness = 0.42
	_cache["euro_copper_patina"] = mat
	return mat


static func get_warm_lantern_material(energy: float = 3.8) -> StandardMaterial3D:
	var key := "euro_lantern_%.1f" % energy
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.88, 0.66)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.76, 0.42)
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.18
	_cache[key] = mat
	return mat


static func get_euro_window_material(variant: int) -> StandardMaterial3D:
	var vi := posmod(variant, 4)
	var key := "euro_win_%d" % vi
	if _cache.has(key):
		return _cache[key]

	var tex := _get_or_create_euro_window_tex(vi)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.85, 0.85, 0.88)
	# Glas-Optik fuer ALLE Euro-Fenster: niedrige Rauheit + Clearcoat liefern
	# echte SSR-Spiegelungen, ohne zusaetzliche Meshes oder Draw-Calls.
	mat.metallic = 0.0 # Dielektrikum wie echtes Glas
	mat.metallic_specular = 0.90 # schmale Fresnel-Reflektion
	mat.roughness = 0.045
	mat.clearcoat_enabled = true
	mat.clearcoat = 1.0
	mat.clearcoat_roughness = 0.035
	if vi < 3:
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission_energy_multiplier = [1.22, 0.95, 0.68][vi]
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_euro_shopfront_material(shop_idx: int) -> StandardMaterial3D:
	var si := posmod(shop_idx, 4)
	var key := "euro_shopfront_%d" % si
	if _cache.has(key):
		return _cache[key]
	var warm_cols: Array[Color] = [
		Color(1.0, 0.78, 0.46), # Bakery / Cafe Golden Warmth
		Color(1.0, 0.68, 0.36), # Trattoria / Wine Bar Amber
		Color(0.98, 0.86, 0.62), # Bookshop / Patisserie Cream Glow
		Color(0.90, 0.84, 0.72), # Florist / Atelier Soft Warm Light
	]
	var tex := _get_or_create_storefront_texture(warm_cols[si])
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.82, 0.80, 0.78)
	mat.metallic = 0.35
	mat.roughness = 0.08
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.96
	mat.emission_enabled = true
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 1.48
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_euro_awning_material(variant: int) -> StandardMaterial3D:
	var vi := posmod(variant, 4)
	var key := "euro_awning_%d" % vi
	if _cache.has(key):
		return _cache[key]
	var stripes: Array[Array] = [
		[Color(0.56, 0.14, 0.18), Color(0.90, 0.86, 0.76)], # Burgundy & Cream
		[Color(0.15, 0.34, 0.24), Color(0.90, 0.87, 0.78)], # Forest Green & Cream
		[Color(0.16, 0.25, 0.42), Color(0.89, 0.87, 0.82)], # Classic Navy & Cream
		[Color(0.68, 0.36, 0.20), Color(0.92, 0.86, 0.74)], # Terracotta & Cream
	]
	var c_a: Color = stripes[vi][0]
	var c_b: Color = stripes[vi][1]
	var img := Image.create(64, 32, false, Image.FORMAT_RGB8)
	for y in range(32):
		for x in range(64):
			var band := (x / 8) % 2 == 0
			var shade := lerpf(0.88, 1.0, float(y) / 32.0)
			img.set_pixel(x, y, (c_a if band else c_b) * shade)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.86
	mat.metallic = 0.0
	_cache[key] = mat
	return mat


static func get_fountain_water_material() -> StandardMaterial3D:
	if _cache.has("euro_fountain_water"):
		return _cache["euro_fountain_water"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.56, 0.68, 0.84)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.06
	mat.metallic = 0.18
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.98
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.68, 0.78)
	mat.emission_energy_multiplier = 0.95
	_cache["euro_fountain_water"] = mat
	return mat


static func get_meadow_grass_material() -> Material:
	if _cache.has("euro_meadow_grass"):
		return _cache["euro_meadow_grass"] as Material
	var sh := load("res://shaders/terrain_photoreal.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("wetness", 0.28)
	_cache["euro_meadow_grass"] = mat
	return mat


static func get_flower_material(idx: int) -> StandardMaterial3D:
	var cols: Array[Color] = [
		Color(0.84, 0.22, 0.26), # Red Geraniums
		Color(0.92, 0.48, 0.64), # Rose Petunias
		Color(0.66, 0.46, 0.88), # Provencal Lavender
		Color(0.95, 0.78, 0.28), # Warm Marigolds
	]
	var fi := posmod(idx, cols.size())
	var key := "euro_flower_%d" % fi
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cols[fi]
	mat.roughness = 0.78
	mat.emission_enabled = true
	mat.emission = cols[fi] * 0.18
	mat.emission_energy_multiplier = 0.45
	_cache[key] = mat
	return mat


# ==============================================================================
# 3. COMPATIBILITY MATERIALS (CARS, GARAGE, UI, RACES, SMOKE, DESTRUCTIBLES)
# ==============================================================================
static func get_concrete_material(tint: Color = Color(0.55, 0.58, 0.64)) -> StandardMaterial3D:
	var key := "pbr_concrete_%s" % tint.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _load_tex("Concrete034/Concrete034_1K-JPG_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex("Concrete034/Concrete034_1K-JPG_NormalGL.jpg")
	mat.normal_scale = 0.75
	mat.roughness_texture = _load_tex("Concrete034/Concrete034_1K-JPG_Roughness.jpg")
	mat.roughness = 0.64
	mat.metallic = 0.06
	mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	_cache[key] = mat
	return mat


static func get_dark_steel_material() -> StandardMaterial3D:
	if _cache.has("sr_dark_steel"):
		return _cache["sr_dark_steel"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.15, 0.18)
	mat.metallic = 0.82
	mat.roughness = 0.34
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.35
	mat.clearcoat_roughness = 0.25
	_cache["sr_dark_steel"] = mat
	return mat


static func get_reflective_stripe_material(col: Color) -> StandardMaterial3D:
	var key := "sr_ref_%s" % col.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.28
	mat.metallic = 0.15
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.38
	_cache[key] = mat
	return mat


static func get_carbon_fiber_material() -> StandardMaterial3D:
	if _cache.has("carbon_fiber"):
		return _cache["carbon_fiber"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in range(64):
		for x in range(64):
			var weave := ((x / 4 + y / 4) % 2) == 0
			var diag := ((x + y) % 8) < 4
			var v := 0.13 if (weave and diag) else (0.08 if weave else 0.055)
			img.set_pixel(x, y, Color(v, v, v * 1.08))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(14.0, 14.0, 14.0)
	mat.metallic = 0.45
	mat.roughness = 0.26
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.90
	mat.clearcoat_roughness = 0.10
	_cache["carbon_fiber"] = mat
	return mat


static func get_neon_material(color: Color, energy: float = 4.2) -> StandardMaterial3D:
	var key := "neon_%s_%.1f" % [color.to_html(false), energy]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.15
	_cache[key] = mat
	return mat


static func get_foliage_material(variant: int = 0) -> StandardMaterial3D:
	var vi := posmod(variant, 3)
	var key := "sr_foliage_%d" % vi
	if _cache.has(key):
		return _cache[key]
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 9091 + vi * 77
	noise.frequency = 0.18
	noise.fractal_octaves = 4
	var base_dark: Color = [Color(0.03, 0.07, 0.04), Color(0.05, 0.08, 0.04), Color(0.025, 0.06, 0.05)][vi]
	var base_lite: Color = [Color(0.11, 0.22, 0.12), Color(0.16, 0.21, 0.10), Color(0.08, 0.16, 0.12)][vi]
	for y in range(size):
		for x in range(size):
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var n2 := noise.get_noise_2d(float(x) * 2.8 + 31.0, float(y) * 2.8 - 17.0) * 0.5 + 0.5
			var leaf := clampf(n * 0.6 + n2 * 0.4, 0.0, 1.0)
			img.set_pixel(x, y, base_dark.lerp(base_lite, leaf))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.88, 0.93, 0.88)
	mat.uv1_scale = Vector3(3.0, 3.0, 3.0)
	mat.roughness = 0.84
	mat.metallic = 0.02
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.backlight_enabled = true
	mat.backlight = Color(0.14, 0.22, 0.14)
	_cache[key] = mat
	return mat


static func get_bark_material() -> StandardMaterial3D:
	if _cache.has("sr_bark"):
		return _cache["sr_bark"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.14, 0.11)
	mat.roughness = 0.92
	mat.metallic = 0.0
	_cache["sr_bark"] = mat
	return mat


static func get_tire_smoke_material() -> StandardMaterial3D:
	if _cache.has("tire_smoke_mat"):
		return _cache["tire_smoke_mat"]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 8088
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.018
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.52
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r >= 1.0:
				img.set_pixel(x, y, Color(0.92, 0.94, 0.98, 0.0))
				continue
			var radial := pow(1.0 - r * r, 2.2)
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var n2 := noise.get_noise_2d(float(x) * 2.1 + 73.0, float(y) * 2.1 - 41.0) * 0.5 + 0.5
			var cloud := clampf((n * 0.68 + n2 * 0.32) * 1.35 - 0.18, 0.0, 1.0)
			var alpha := clampf(radial * (0.45 + 0.75 * cloud), 0.0, 1.0)
			var shade := clampf(0.82 - dy * 0.14 + cloud * 0.16, 0.62, 1.0)
			img.set_pixel(x, y, Color(shade * 0.94, shade * 0.96, shade, alpha))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.88, 0.90, 0.96, 1.0)
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.backlight_enabled = true
	mat.backlight = Color(0.35, 0.36, 0.44)
	mat.roughness = 0.95
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.85
	_cache["tire_smoke_mat"] = mat
	return mat


# ==============================================================================
# 4. PROCEDURAL HIGH-CRAFT PBR TEXTURE GENERATORS (ZERO GENERIC FLAT BOXES!)
# ==============================================================================
static func _get_or_create_damp_sheen_roughness() -> ImageTexture:
	if _cache.has("tex_euro_damp_rough"):
		return _cache["tex_euro_damp_rough"]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 2027
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.020
	noise.fractal_octaves = 4
	for y in range(size):
		for x in range(size):
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var fine := noise.get_noise_2d(float(x) * 3.2 + 51.0, float(y) * 3.2) * 0.5 + 0.5
			# Smooth damp-sheen variation: glossy damp bands (0.09) + satin asphalt (0.32)
			# Looks richly reflective and cinematic WITHOUT looking flooded or mirror-plastic!
			var damp := clampf(n * 0.78 + fine * 0.22, 0.0, 1.0)
			var r := lerpf(0.085, 0.34, smoothstep(0.36, 0.68, damp))
			img.set_pixel(x, y, Color(r, r, r))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["tex_euro_damp_rough"] = tex
	return tex


static func _get_or_create_cool_road_markings() -> ImageTexture:
	if _cache.has("tex_euro_cool_markings"):
		return _cache["tex_euro_cool_markings"]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	# Crisp European cool white with subtle blue tint (NO orange center lines!)
	var edge_col := Color(0.68, 0.78, 0.92)
	var center_col := Color(0.76, 0.86, 1.0)
	for y in range(size):
		for x in range(size):
			var col := Color(0.0, 0.0, 0.0)
			# Clean continuous cool-white shoulder edge lines
			if (x >= 10 and x < 15) or (x >= size - 15 and x < size - 10):
				col = edge_col
			# Classic European dashed center divider in cool blue-tinted white!
			elif abs(x - size / 2) < 3 and (y % 64) < 30:
				col = center_col
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["tex_euro_cool_markings"] = tex
	return tex


static func _get_or_create_plaster_albedo() -> ImageTexture:
	if _cache.has("tex_euro_plaster_alb"):
		return _cache["tex_euro_plaster_alb"]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 4421
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	for y in range(size):
		for x in range(size):
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var streak := noise.get_noise_2d(float(x) * 1.8, float(y) * 0.35) * 0.5 + 0.5
			# Subtle mineral limewash variation + gentle historic weathering patina
			var v := clampf(0.84 + (n - 0.5) * 0.16 + (streak - 0.5) * 0.08, 0.68, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.99, v * 0.97))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["tex_euro_plaster_alb"] = tex
	return tex


static func _build_normal_from_height(h_img: Image, strength: float) -> ImageTexture:
	var w := h_img.get_width()
	var h := h_img.get_height()
	var n_img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		var ym := (y - 1 + h) % h
		var yp := (y + 1) % h
		for x in range(w):
			var xm := (x - 1 + w) % w
			var xp := (x + 1) % w
			var dx := (h_img.get_pixel(xp, y).r - h_img.get_pixel(xm, y).r) * strength
			var dy := (h_img.get_pixel(x, yp).r - h_img.get_pixel(x, ym).r) * strength
			var nv := Vector3(-dx, dy, 1.0).normalized()
			n_img.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	n_img.generate_mipmaps()
	return ImageTexture.create_from_image(n_img)


static func _get_or_create_cobblestone_pbr() -> Dictionary:
	if _cache.has("pbr_euro_cobble"):
		return _cache["pbr_euro_cobble"]
	var size := 256
	var alb := Image.create(size, size, false, Image.FORMAT_RGB8)
	var hgt := Image.create(size, size, false, Image.FORMAT_L8)
	var rgh := Image.create(size, size, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 7711
	noise.frequency = 0.05
	var rows := 16
	var cols := 8
	var row_h := float(size) / float(rows)
	var col_w := float(size) / float(cols)

	for y in range(size):
		var ri := int(float(y) / row_h)
		var ry := fmod(float(y), row_h) / row_h
		var x_off := (col_w * 0.5) if (ri % 2 == 1) else 0.0
		for x in range(size):
			var sx := fmod(float(x) + x_off, float(size))
			var ci := int(sx / col_w)
			var rx := fmod(sx, col_w) / col_w
			var ex := minf(rx, 1.0 - rx) * 2.0
			var ey := minf(ry, 1.0 - ry) * 2.0
			var edge := minf(ex, ey)
			var stone_mask := smoothstep(0.06, 0.22, edge)
			var cell_hash := fposmod(sin(float(ri * 37 + ci * 91)) * 43758.5, 1.0)
			var grain := noise.get_noise_2d(float(x) * 2.2, float(y) * 2.2) * 0.5 + 0.5
			var damp := noise.get_noise_2d(float(x) * 0.55 + 19.0, float(y) * 0.55) * 0.5 + 0.5

			# Cool-warm granite stone tonal variety + dark mortar joints
			var stone_col := Color(0.24, 0.26, 0.31).lerp(Color(0.42, 0.41, 0.44), cell_hash)
			stone_col *= lerpf(0.88, 1.08, grain)
			var mortar_col := Color(0.11, 0.12, 0.15)
			alb.set_pixel(x, y, mortar_col.lerp(stone_col, stone_mask))

			var hv := stone_mask * (0.65 + 0.25 * sqrt(clampf(edge, 0.0, 1.0)) + 0.10 * grain)
			hgt.set_pixel(x, y, Color(hv, hv, hv))

			# Damp-polished cobble crowns reflect streetlamps & fountain beautifully!
			var rv := lerpf(0.68, lerpf(0.11, 0.32, damp), stone_mask)
			rgh.set_pixel(x, y, Color(rv, rv, rv))

	alb.generate_mipmaps()
	rgh.generate_mipmaps()
	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _build_normal_from_height(hgt, 2.8),
		"roughness": ImageTexture.create_from_image(rgh),
	}
	_cache["pbr_euro_cobble"] = res
	return res


static func _get_or_create_sidewalk_pbr() -> Dictionary:
	if _cache.has("pbr_euro_sidewalk"):
		return _cache["pbr_euro_sidewalk"]
	var size := 256
	var alb := Image.create(size, size, false, Image.FORMAT_RGB8)
	var hgt := Image.create(size, size, false, Image.FORMAT_L8)
	var rgh := Image.create(size, size, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 5519
	noise.frequency = 0.06
	var grid := 4
	var cell := float(size) / float(grid)
	for y in range(size):
		var ri := int(float(y) / cell)
		var ry := fmod(float(y), cell) / cell
		for x in range(size):
			var ci := int(float(x) / cell)
			var rx := fmod(float(x), cell) / cell
			var edge := minf(minf(rx, 1.0 - rx), minf(ry, 1.0 - ry)) * 2.0
			var slab := smoothstep(0.03, 0.09, edge)
			var hsh := fposmod(sin(float(ri * 19 + ci * 53)) * 21341.7, 1.0)
			var n := noise.get_noise_2d(float(x) * 1.5, float(y) * 1.5) * 0.5 + 0.5
			var c := Color(0.46, 0.47, 0.50).lerp(Color(0.58, 0.57, 0.56), hsh) * lerpf(0.90, 1.08, n)
			alb.set_pixel(x, y, Color(0.18, 0.19, 0.22).lerp(c, slab))
			var hv := slab * (0.75 + 0.25 * n)
			hgt.set_pixel(x, y, Color(hv, hv, hv))
			var rv := lerpf(0.75, lerpf(0.28, 0.48, n), slab)
			rgh.set_pixel(x, y, Color(rv, rv, rv))
	alb.generate_mipmaps()
	rgh.generate_mipmaps()
	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _build_normal_from_height(hgt, 2.0),
		"roughness": ImageTexture.create_from_image(rgh),
	}
	_cache["pbr_euro_sidewalk"] = res
	return res


static func _get_or_create_ashlar_stone_pbr() -> Dictionary:
	if _cache.has("pbr_euro_ashlar"):
		return _cache["pbr_euro_ashlar"]
	var size := 256
	var alb := Image.create(size, size, false, Image.FORMAT_RGB8)
	var hgt := Image.create(size, size, false, Image.FORMAT_L8)
	var rgh := Image.create(size, size, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 6102
	noise.frequency = 0.07
	var rows := 8
	var cols := 4
	var rh := float(size) / float(rows)
	var cw := float(size) / float(cols)
	for y in range(size):
		var ri := int(float(y) / rh)
		var ry := fmod(float(y), rh) / rh
		var xo := (cw * 0.5) if (ri % 2 == 1) else 0.0
		for x in range(size):
			var sx := fmod(float(x) + xo, float(size))
			var ci := int(sx / cw)
			var rx := fmod(sx, cw) / cw
			var edge := minf(minf(rx, 1.0 - rx), minf(ry, 1.0 - ry)) * 2.0
			var blk := smoothstep(0.04, 0.14, edge)
			var hsh := fposmod(sin(float(ri * 41 + ci * 73)) * 18931.3, 1.0)
			var n := noise.get_noise_2d(float(x) * 1.8, float(y) * 1.8) * 0.5 + 0.5
			var v := lerpf(0.76, 0.98, hsh) * lerpf(0.88, 1.06, n)
			alb.set_pixel(x, y, Color(0.45, 0.44, 0.42).lerp(Color(v, v * 0.98, v * 0.94), blk))
			var hv := blk * (0.72 + 0.28 * n)
			hgt.set_pixel(x, y, Color(hv, hv, hv))
			var rv := lerpf(0.88, lerpf(0.62, 0.80, n), blk)
			rgh.set_pixel(x, y, Color(rv, rv, rv))
	alb.generate_mipmaps()
	rgh.generate_mipmaps()
	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _build_normal_from_height(hgt, 2.6),
		"roughness": ImageTexture.create_from_image(rgh),
	}
	_cache["pbr_euro_ashlar"] = res
	return res


static func _get_or_create_roof_tile_pbr(style_idx: int) -> Dictionary:
	var key := "pbr_euro_roof_%d" % style_idx
	if _cache.has(key):
		return _cache[key]
	var size := 256
	var alb := Image.create(size, size, false, Image.FORMAT_RGB8)
	var hgt := Image.create(size, size, false, Image.FORMAT_L8)
	var rgh := Image.create(size, size, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 8820 + style_idx * 43
	noise.frequency = 0.08
	var rows := 12
	var cols := 10
	var rh := float(size) / float(rows)
	var cw := float(size) / float(cols)
	for y in range(size):
		var ri := int(float(y) / rh)
		var ry := fmod(float(y), rh) / rh
		var xo := (cw * 0.5) if (style_idx == 2 and ri % 2 == 1) else 0.0
		for x in range(size):
			var sx := fmod(float(x) + xo, float(size))
			var ci := int(sx / cw)
			var rx := fmod(sx, cw) / cw
			var hsh := fposmod(sin(float(ri * 29 + ci * 67)) * 31987.1, 1.0)
			var n := noise.get_noise_2d(float(x) * 1.4, float(y) * 1.4) * 0.5 + 0.5
			var arch := 0.5 + 0.5 * sin(rx * PI) if style_idx < 2 else smoothstep(0.05, 0.14, minf(rx, 1.0 - rx))
			var lap := smoothstep(0.0, 0.15, ry) * (1.0 - smoothstep(0.88, 1.0, ry) * 0.45)
			var hv := clampf(arch * 0.55 + lap * 0.45, 0.0, 1.0)
			var shade := lerpf(0.70, 1.08, hsh) * lerpf(0.78, 1.04, hv) * lerpf(0.92, 1.06, n)
			alb.set_pixel(x, y, Color(shade, shade * 0.98, shade * 0.96))
			hgt.set_pixel(x, y, Color(hv, hv, hv))
			var rv := clampf(lerpf(0.42, 0.72, 1.0 - hv * 0.5) + (n - 0.5) * 0.14, 0.25, 0.85)
			rgh.set_pixel(x, y, Color(rv, rv, rv))
	alb.generate_mipmaps()
	rgh.generate_mipmaps()
	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _build_normal_from_height(hgt, 3.2),
		"roughness": ImageTexture.create_from_image(rgh),
	}
	_cache[key] = res
	return res


static func _get_or_create_euro_window_tex(variant: int) -> ImageTexture:
	var key := "tex_euro_win_%d" % variant
	if _cache.has(key):
		return _cache[key]
	var w := 128
	var h := 160
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var warm_cols: Array[Color] = [
		Color(1.0, 0.68, 0.28), # 0: Rich Golden-Amber Living Room
		Color(0.96, 0.56, 0.22), # 1: Cozy Candlelit Study
		Color(0.92, 0.70, 0.38), # 2: Soft Warm Bedroom / Curtains
		Color(0.07, 0.11, 0.20), # 3: Unlit Moonlit Glass Reflection
	]
	var base: Color = warm_cols[variant % 4]
	for y in range(h):
		var ny := float(y) / float(h)
		for x in range(w):
			var nx := float(x) / float(w)
			var col := base
			if variant < 3:
				# Soft warm ceiling lamp gradient + subtle side curtain drapery!
				var lamp_d := Vector2((nx - 0.5) * 1.3, (ny - 0.34) * 1.4).length()
				var glow := clampf(1.05 - lamp_d * 0.85, 0.26, 1.15)
				var curtain := smoothstep(0.0, 0.24, minf(nx, 1.0 - nx))
				col = base * glow * lerpf(0.52, 1.0, curtain)
				if ny > 0.76:
					col *= 0.68 # Subtle interior sill shadow
			else:
				# Unlit moonlit window pane with soft cool alpine sky reflection gradient
				col = Color(0.05, 0.08, 0.15).lerp(Color(0.16, 0.22, 0.36), clampf(1.0 - ny * 0.85 + nx * 0.2, 0.0, 1.0))

			# Authentic European 6-pane wooden muntin grid (outer frame + vertical center + 2 horizontal bars)
			var is_frame: bool = (x < 7 or x >= w - 7 or y < 7 or y >= h - 7)
			var is_mullion: bool = (absi(x - int(w / 2)) < 3) or (absi(y - int(h * 0.36)) < 3) or (absi(y - int(h * 0.68)) < 2)
			if is_frame:
				col = Color(0.14, 0.13, 0.12)
			elif is_mullion:
				col = Color(0.18, 0.16, 0.15)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _get_or_create_storefront_texture(warm_col: Color) -> ImageTexture:
	var key := "sr_storefront_tex_%s" % warm_col.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var w := 512
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var bay_w := 128
	for y in range(h):
		var ny := float(y) / float(h)
		for x in range(w):
			var bx := x % bay_w
			var bay_idx := int(x / bay_w)
			var u := float(bx) / float(bay_w) # 0..1 inside each display window bay

			# Deep recessed European boutique interior wall gradient (rich warm amber depth!)
			var back_wall := warm_col * lerpf(0.16, 0.58, smoothstep(0.08, 0.62, ny)) * lerpf(0.78, 1.08, sin(u * PI))
			var col := back_wall

			# Warm hanging brass pendant lamp + soft glowing light cone inside each bay
			var lamp_x := 0.5 + (0.04 if (bay_idx % 2 == 0) else -0.04)
			var lamp_y := 0.28
			var lamp_d := Vector2((u - lamp_x) * 1.45, (ny - lamp_y) * 1.95).length()
			var bulb := smoothstep(0.12, 0.02, lamp_d)
			var cone_glow := clampf(1.0 - Vector2((u - lamp_x) * 1.2, (ny - 0.44) * 1.5).length() * 1.35, 0.0, 1.0)
			col += warm_col * (cone_glow * cone_glow * 0.68) + Color(1.0, 0.94, 0.80) * (bulb * 0.95)
			# Delicate dark pendant wire & shade above bulb
			if absf(u - lamp_x) < 0.012 and ny > 0.04 and ny < lamp_y - 0.04:
				col = Color(0.06, 0.05, 0.045)
			elif absf(u - lamp_x) < 0.065 and ny >= lamp_y - 0.055 and ny <= lamp_y - 0.01:
				col = Color(0.16, 0.12, 0.08)

			# Interior wooden display counter (bottom 28%) + horizontal artisan shelf with varied items!
			if ny > 0.72 and ny < 0.94:
				var counter_shade := lerpf(0.42, 0.22, (ny - 0.72) / 0.22)
				col = Color(0.28, 0.19, 0.12) * counter_shade + warm_col * (cone_glow * 0.18)
				if absf(ny - 0.73) < 0.016:
					col = col.lerp(warm_col * 0.85, 0.45) # Lit marble/oak counter lip
			elif ny > 0.46 and ny <= 0.72:
				# Horizontal wooden shelf rails + subtle organic bottle/pastry/book silhouettes!
				if absf(ny - 0.56) < 0.012 or absf(ny - 0.68) < 0.012:
					col = Color(0.16, 0.11, 0.08)
				else:
					var slot := int(floor(u * 9.0))
					var hsh := fposmod(sin(float(slot * 37 + bay_idx * 71)) * 18431.7, 1.0)
					var item_h := 0.04 + hsh * 0.065
					var on_top_shelf := (ny > 0.56 - item_h and ny < 0.555)
					var on_bot_shelf := (ny > 0.68 - item_h * 0.9 and ny < 0.675)
					var in_gap := fmod(u * 9.0, 1.0) < 0.22
					if (on_top_shelf or on_bot_shelf) and not in_gap and hsh > 0.28:
						col *= lerpf(0.42, 0.68, hsh)

			# Soft diagonal glass sky reflection across display pane (photographic glass depth!)
			var refl_band := exp(-pow((float(x) / float(w) * 1.8 - ny - 0.28) * 6.5, 2.0))
			var refl_band2 := exp(-pow((float(x) / float(w) * 1.8 - ny - 0.92) * 8.0, 2.0))
			col = col.lerp(Color(0.56, 0.66, 0.78), clampf(refl_band * 0.22 + refl_band2 * 0.16, 0.0, 0.30))

			# Crisp dark architectural timber/bronze shopfront frame, transom bar & mullions
			var is_frame := (bx < 4 or bx >= bay_w - 4 or ny < 0.05 or ny > 0.94)
			var is_transom := absf(ny - 0.19) < 0.022
			var is_mullion := absf(u - 0.5) < 0.014 and ny < 0.19
			if is_frame or is_transom or is_mullion:
				col = Color(0.09, 0.075, 0.065)

			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# ==============================================================================
# 6. STYLIZED-REALISM METROPOLITAN SKYSCRAPER & URBAN PLAZA PBR MATERIALS
# ==============================================================================
static func get_urban_plaza_material() -> StandardMaterial3D:
	if _cache.has("urban_plaza_ground"):
		return _cache["urban_plaza_ground"]
	var maps := _get_or_create_sidewalk_pbr()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.39, 0.44)
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 0.35
	mat.roughness_texture = maps["roughness"]
	mat.roughness = 0.56
	mat.metallic = 0.06
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.24
	mat.clearcoat_roughness = 0.24
	mat.uv1_scale = Vector3(110.0, 110.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache["urban_plaza_ground"] = mat
	return mat


static func get_skyscraper_facade_material(variant: int) -> Material:
	var vi := posmod(variant, 5)
	var key := "sky_facade_%d" % vi
	if _cache.has(key):
		return _cache[key] as Material

	var maps := _get_or_create_skyscraper_facade_pbr(vi)
	var sh := load("res://shaders/skyscraper_glass_photoreal.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("facade_albedo", maps["albedo"])
	mat.set_shader_parameter("facade_normal", maps["normal"])
	mat.set_shader_parameter("facade_rough", maps["roughness"])
	mat.set_shader_parameter("facade_emission", maps["emission"])
	var is_glass_tower := (vi == 0 or vi == 2 or vi == 4)
	mat.set_shader_parameter("base_metallic", 0.68 if is_glass_tower else 0.28)
	mat.set_shader_parameter("base_roughness", 0.11 if is_glass_tower else (0.28 if vi == 1 else 0.36))
	mat.set_shader_parameter("base_clearcoat", 0.96 if is_glass_tower else 0.58)
	mat.set_shader_parameter("night_factor", current_night_factor)
	mat.set_shader_parameter("wetness", current_road_wetness)
	_cache[key] = mat
	return mat


static func _get_or_create_skyscraper_facade_pbr(variant: int) -> Dictionary:
	var key := "pbr_sky_facade_%d" % variant
	if _cache.has(key):
		return _cache[key]

	var size := 256
	var alb := Image.create(size, size, false, Image.FORMAT_RGB8)
	var emi := Image.create(size, size, false, Image.FORMAT_RGB8)
	var hgt := Image.create(size, size, false, Image.FORMAT_L8)
	var rgh := Image.create(size, size, false, Image.FORMAT_L8)

	# Harmonious Stylized-Realism European Metropolitan Palettes
	var frame_cols: Array[Color] = [
		Color(0.58, 0.66, 0.76), # 0: Brushed Silver-Aluminum Glass Curtain Wall
		Color(0.76, 0.71, 0.62), # 1: Dressed Champagne Limestone Piers
		Color(0.18, 0.22, 0.29), # 2: Deep Anthracite Steel & Smoked Glass
		Color(0.66, 0.49, 0.40), # 3: Warm European Terracotta-Sandstone Loft
		Color(0.42, 0.58, 0.64), # 4: Sleek Modern Emerald-Teal Crystal Glass Tower
	]
	var glass_cols: Array[Color] = [
		Color(0.28, 0.44, 0.62), # 0: Crisp Sky-Blue Reflective Glass
		Color(0.26, 0.31, 0.36), # 1: Warm Bronze-Tinted Glass
		Color(0.16, 0.26, 0.38), # 2: Deep Smoked Sapphire Glass
		Color(0.18, 0.23, 0.30), # 3: Heritage Slate Loft Glass
		Color(0.18, 0.42, 0.48), # 4: Modern Crystal Emerald-Cyan Glass
	]
	var fcol: Color = frame_cols[variant]
	var gcol: Color = glass_cols[variant]

	var cols := 8 if (variant == 0 or variant == 2 or variant == 4) else 6
	var rows := 6
	var cw := float(size) / float(cols)
	var rh := float(size) / float(rows)

	var rng := RandomNumberGenerator.new()
	rng.seed = 9101 + variant * 317

	# Pre-roll per-office lighting & blind height so each floor looks authentically inhabited!
	var lit_grid: Array = []
	var col_grid: Array = []
	var blind_grid: Array = []
	for r in range(rows):
		var floor_busy := rng.randf_range(0.22, 0.68)
		for c in range(cols):
			var is_lit := rng.randf() < floor_busy
			lit_grid.append(is_lit)
			var pick := rng.randf()
			var lc := Color(1.0, 0.80, 0.48) # Warm office amber
			if pick > 0.78:
				lc = Color(0.78, 0.90, 1.0) # Crisp cool modern studio white-blue
			elif pick > 0.48:
				lc = Color(0.98, 0.88, 0.68) # Warm ivory chandelier/ceiling light
			col_grid.append(lc * rng.randf_range(0.55, 1.0))
			blind_grid.append(rng.randf_range(0.0, 0.34))

	var spandrel_h := 0.30 if (variant == 1 or variant == 3) else 0.14
	var mullion_w := 0.17 if (variant == 1 or variant == 3) else 0.075

	for y in range(size):
		var ri := mini(rows - 1, int(float(y) / rh))
		var ry := fmod(float(y), rh) / rh
		for x in range(size):
			var ci := mini(cols - 1, int(float(x) / cw))
			var rx := fmod(float(x), cw) / cw
			var idx := ri * cols + ci

			var is_spandrel := ry < spandrel_h or ry > 0.95
			var is_mullion := rx < mullion_w or rx > (1.0 - mullion_w * 0.65)
			if is_spandrel or is_mullion:
				var bevel := 1.0 - 0.14 * absf(rx - 0.5)
				var sp_tint := fcol * (0.86 if (is_spandrel and ry < spandrel_h * 0.35) else 1.0) * bevel
				alb.set_pixel(x, y, sp_tint)
				emi.set_pixel(x, y, Color.BLACK)
				hgt.set_pixel(x, y, Color(0.85, 0.85, 0.85))
				rgh.set_pixel(x, y, Color(0.76, 0.76, 0.76))
			else:
				var wy := (ry - spandrel_h) / maxf(0.01, 0.95 - spandrel_h)
				var wx := (rx - mullion_w) / maxf(0.01, 1.0 - mullion_w * 1.65)
				# Realistic reflective architectural glass pane with subtle ceiling/sky reflection gradient!
				var sky_grad := lerpf(1.22, 0.72, wy)
				var pane_col := gcol * sky_grad
				# Subtle horizontal Venetian blind at top of window
				var blind_h: float = float(blind_grid[idx])
				var in_blind := wy < blind_h
				if in_blind:
					pane_col = pane_col.lerp(fcol * 0.72, 0.42)
				alb.set_pixel(x, y, pane_col)
				hgt.set_pixel(x, y, Color(0.18, 0.18, 0.18))
				rgh.set_pixel(x, y, Color(0.10, 0.10, 0.10))

				if bool(lit_grid[idx]):
					var base_l: Color = col_grid[idx]
					# Soft ceiling fixture gradient inside office room + subtle furniture silhouette at bottom
					var ceiling_g := clampf(1.12 - absf(wy - 0.28) * 0.95 - absf(wx - 0.5) * 0.38, 0.28, 1.15)
					var desk_dim := 0.48 if wy > 0.78 else 1.0
					var blind_dim := 0.35 if in_blind else 1.0
					emi.set_pixel(x, y, base_l * ceiling_g * desk_dim * blind_dim)
				else:
					emi.set_pixel(x, y, Color.BLACK)

	alb.generate_mipmaps()
	emi.generate_mipmaps()
	rgh.generate_mipmaps()
	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"emission": ImageTexture.create_from_image(emi),
		"normal": _build_normal_from_height(hgt, 2.4),
		"roughness": ImageTexture.create_from_image(rgh),
	}
	_cache[key] = res
	return res
