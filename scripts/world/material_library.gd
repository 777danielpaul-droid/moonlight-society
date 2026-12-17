class_name MaterialLibrary
extends RefCounted
## Photorealistic PBR Material Factory using real downloaded CC0 AmbientCG 1K PBR textures
## (Color, NormalGL, Roughness, Metalness) combined with crisp glowing neon road markings,
## illuminated skyscraper office windows, carbon fiber, and neon signage.

const PBR_ROOT := "res://assets/textures/pbr/"

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func _load_tex(rel_path: String) -> Texture2D:
	var full := PBR_ROOT + rel_path
	if _cache.has(full):
		return _cache[full] as Texture2D
	var tex := load(full) as Texture2D
	_cache[full] = tex
	return tex


static func get_wet_asphalt_material(uv_scale: Vector3 = Vector3(1.0, 1.0, 1.0), _with_lanes: bool = false) -> StandardMaterial3D:
	var key := "pbr_asphalt_%s" % str(uv_scale)
	if _cache.has(key):
		return _cache[key]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.70, 0.74, 0.84)
	mat.albedo_texture = _load_tex("Asphalt012/Asphalt012_1K-JPG_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex("Asphalt012/Asphalt012_1K-JPG_NormalGL.jpg")
	mat.normal_scale = 0.09
	mat.roughness_texture = _get_or_create_wet_puddle_roughness()
	mat.roughness = 0.24
	mat.metallic = 0.10
	mat.metallic_specular = 0.90
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.84
	mat.clearcoat_roughness = 0.11
	mat.uv1_scale = uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_road_strip_material(uv_length: float = 10.0) -> StandardMaterial3D:
	var key := "pbr_road_strip_%d" % int(round(uv_length))
	if _cache.has(key):
		return _cache[key]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.80, 0.90)
	mat.albedo_texture = _load_tex("Asphalt025C/Asphalt025C_1K-JPG_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex("Asphalt025C/Asphalt025C_1K-JPG_NormalGL.jpg")
	mat.normal_scale = 0.08
	mat.roughness_texture = _get_or_create_wet_puddle_roughness()
	mat.roughness = 0.20
	mat.metallic = 0.14
	mat.metallic_specular = 0.94
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.90
	mat.clearcoat_roughness = 0.09
	# Crisp realistic painted lane markings with subtle retro-reflective sheen (Stylized Realism!)
	mat.emission_enabled = true
	mat.emission_texture = _get_or_create_road_lane_emission()
	mat.emission_energy_multiplier = 0.48
	mat.uv1_scale = Vector3(1.0, uv_length, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_concrete_material(tint: Color = Color(0.55, 0.58, 0.68)) -> StandardMaterial3D:
	var key := "pbr_concrete_%s" % tint.to_html(false)
	if _cache.has(key):
		return _cache[key]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _load_tex("Concrete034/Concrete034_1K-JPG_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex("Concrete034/Concrete034_1K-JPG_NormalGL.jpg")
	mat.normal_scale = 0.8
	mat.roughness_texture = _load_tex("Concrete034/Concrete034_1K-JPG_Roughness.jpg")
	mat.roughness = 0.62
	mat.metallic = 0.08
	mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	_cache[key] = mat
	return mat


static func get_industrial_metal_material(tint: Color = Color(0.62, 0.66, 0.78)) -> StandardMaterial3D:
	var key := "pbr_ind_metal_%s" % tint.to_html(false)
	if _cache.has(key):
		return _cache[key]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _load_tex("CorrugatedSteel005/CorrugatedSteel005_1K-JPG_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex("CorrugatedSteel005/CorrugatedSteel005_1K-JPG_NormalGL.jpg")
	mat.roughness_texture = _load_tex("CorrugatedSteel005/CorrugatedSteel005_1K-JPG_Roughness.jpg")
	mat.metallic_texture = _load_tex("CorrugatedSteel005/CorrugatedSteel005_1K-JPG_Metalness.jpg")
	mat.metallic = 0.75
	mat.roughness = 0.45
	mat.uv1_scale = Vector3(4.0, 2.0, 1.0)
	_cache[key] = mat
	return mat


static func get_building_material(palette_idx: int) -> StandardMaterial3D:
	var key := "pbr_skyscraper_%d" % (palette_idx % 4)
	if _cache.has(key):
		return _cache[key]

	var facades: Array[Array] = [
		["Facade001/Facade001_1K-JPG", Color(0.68, 0.76, 0.94), Color(0.08, 0.85, 1.0), Color(0.95, 0.78, 0.48)],
		["Facade003/Facade003_1K-JPG", Color(0.66, 0.64, 0.88), Color(0.75, 0.30, 1.0), Color(0.25, 0.75, 1.0)],
		["Facade005/Facade005_1K-JPG", Color(0.72, 0.74, 0.86), Color(1.0, 0.24, 0.66), Color(0.95, 0.85, 0.62)],
		["Facade018A/Facade018A_1K-JPG", Color(0.62, 0.78, 0.92), Color(0.16, 0.92, 0.86), Color(0.52, 0.36, 1.0)],
	]
	var f: Array = facades[palette_idx % facades.size()]
	var prefix: String = f[0]
	var tint: Color = f[1]
	var win_a: Color = f[2]
	var win_b: Color = f[3]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _load_tex(prefix + "_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex(prefix + "_NormalGL.jpg")
	mat.normal_scale = 0.85
	mat.roughness_texture = _load_tex(prefix + "_Roughness.jpg")
	mat.metallic_texture = _load_tex(prefix + "_Metalness.jpg")
	mat.metallic = 0.62
	mat.roughness = 0.24
	mat.emission_enabled = true
	mat.emission_texture = _get_or_create_window_emission(palette_idx % 4, win_a, win_b)
	mat.emission_energy_multiplier = 1.45
	mat.uv1_scale = Vector3(3.0, 6.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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


static func get_billboard_material(variant: int) -> StandardMaterial3D:
	var key := "billboard_%d" % variant
	if _cache.has(key):
		return _cache[key]

	var themes: Array[Array] = [
		[Color(0.06, 0.02, 0.14), Color(1.0, 0.12, 0.62), Color(0.0, 0.95, 1.0)],
		[Color(0.02, 0.06, 0.16), Color(0.0, 0.95, 1.0), Color(0.62, 0.18, 1.0)],
		[Color(0.10, 0.02, 0.12), Color(0.68, 0.15, 1.0), Color(0.22, 1.0, 0.15)],
		[Color(0.04, 0.03, 0.14), Color(0.15, 0.55, 1.0), Color(1.0, 0.22, 0.70)],
	]
	var t: Array = themes[variant % themes.size()]
	var bg: Color = t[0]
	var c1: Color = t[1]
	var c2: Color = t[2]

	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			var scan := 0.85 if (y % 4 == 0) else 1.0
			var col := bg
			if x < 6 or x >= w - 6 or y < 6 or y >= h - 6:
				col = c1
			elif x < 10 or x >= w - 10 or y < 10 or y >= h - 10:
				col = c2 * 0.65
			else:
				var nx := float(x) / float(w)
				var ny := float(y) / float(h)
				var dist_circle := Vector2(nx - 0.24, (ny - 0.5) * 0.5).length()
				if abs(dist_circle - 0.14) < 0.022:
					col = c2
				elif dist_circle < 0.11 and nx < 0.26:
					col = c1 * 0.85
				elif nx > 0.42 and nx < 0.88:
					if abs(ny - 0.30) < 0.065:
						col = c1
					elif abs(ny - 0.52) < 0.045 and nx < 0.78:
						col = c2
					elif abs(ny - 0.72) < 0.055 and int(x / 12) % 2 == 0:
						col = c1.lerp(c2, nx)
			img.set_pixel(x, y, col * scan)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.emission_enabled = true
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 2.8
	mat.roughness = 0.2
	_cache[key] = mat
	return mat


static func _get_or_create_window_emission(seed_idx: int, col_a: Color, col_b: Color) -> ImageTexture:
	var key := "win_emi_%d" % seed_idx
	if _cache.has(key):
		return _cache[key]

	var w := 128
	var h := 256
	var emi := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040 + seed_idx * 97

	for y in range(h):
		for x in range(w):
			emi.set_pixel(x, y, Color(0, 0, 0))

	for row in range(2, h - 4, 8):
		var floor_active := rng.randf() < 0.72
		for col in range(2, w - 4, 8):
			if floor_active and rng.randf() < 0.38:
				var c := col_a if rng.randf() < 0.55 else col_b
				var br := rng.randf_range(0.32, 0.88)
				for dy in range(5):
					for dx in range(5):
						emi.set_pixel(col + dx, row + dy, c * br)

	emi.generate_mipmaps()
	var tex := ImageTexture.create_from_image(emi)
	_cache[key] = tex
	return tex


static func _get_or_create_road_lane_emission() -> ImageTexture:
	if _cache.has("tex_road_lane_emi"):
		return _cache["tex_road_lane_emi"]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var col := Color(0.0, 0.0, 0.0)
			# Crisp painted off-white shoulder lines
			if (x >= 5 and x < 10) or (x >= size - 10 and x < size - 5):
				col = Color(0.55, 0.58, 0.64)
			# Double amber-gold center divider (classic urban metropolitan boulevard!)
			elif (abs(x - (size / 2 - 4)) < 2 or abs(x - (size / 2 + 4)) < 2) and (y % 56) < 34:
				col = Color(0.76, 0.52, 0.14)
			# Dashed crisp lane dividers
			elif (abs(x - size / 4) < 2 or abs(x - (size * 3) / 4) < 2) and (y % 64) < 22:
				col = Color(0.42, 0.46, 0.52)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["tex_road_lane_emi"] = tex
	return tex


# ==============================================================================
# MIDNIGHT SOCIETY — STYLIZED REALISM REUSABLE PBR MATERIAL LIBRARY
# ==============================================================================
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


static func get_granite_sidewalk_material() -> StandardMaterial3D:
	if _cache.has("sr_granite_sidewalk"):
		return _cache["sr_granite_sidewalk"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.34, 0.39)
	mat.albedo_texture = _load_tex("Concrete034/Concrete034_1K-JPG_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex("Concrete034/Concrete034_1K-JPG_NormalGL.jpg")
	mat.normal_scale = 0.45
	mat.roughness_texture = _load_tex("Concrete034/Concrete034_1K-JPG_Roughness.jpg")
	mat.roughness = 0.44
	mat.metallic = 0.06
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.48
	mat.clearcoat_roughness = 0.18
	mat.uv1_scale = Vector3(5.0, 5.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache["sr_granite_sidewalk"] = mat
	return mat


static func get_architectural_facade_material(style_idx: int) -> StandardMaterial3D:
	var key := "sr_arch_facade_%d" % (style_idx % 4)
	if _cache.has(key):
		return _cache[key]

	# Believable metropolitan night architecture: rich muted masonry/glass + realistic warm/cool interior windows!
	var specs: Array[Array] = [
		["Facade001/Facade001_1K-JPG", Color(0.34, 0.39, 0.48), Color(1.0, 0.78, 0.48), Color(0.68, 0.84, 1.0), 0.55, 0.28],
		["Facade005/Facade005_1K-JPG", Color(0.42, 0.38, 0.36), Color(1.0, 0.72, 0.40), Color(0.92, 0.86, 0.72), 0.25, 0.48],
		["Facade003/Facade003_1K-JPG", Color(0.30, 0.33, 0.42), Color(0.98, 0.80, 0.52), Color(0.54, 0.82, 0.96), 0.48, 0.32],
		["Facade018A/Facade018A_1K-JPG", Color(0.28, 0.36, 0.44), Color(0.95, 0.74, 0.44), Color(0.40, 0.86, 0.92), 0.62, 0.24],
	]
	var sp: Array = specs[style_idx % specs.size()]
	var prefix: String = sp[0]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = sp[1]
	mat.albedo_texture = _load_tex(prefix + "_Color.jpg")
	mat.normal_enabled = true
	mat.normal_texture = _load_tex(prefix + "_NormalGL.jpg")
	mat.normal_scale = 0.65
	mat.roughness_texture = _load_tex(prefix + "_Roughness.jpg")
	mat.metallic_texture = _load_tex(prefix + "_Metalness.jpg")
	mat.metallic = float(sp[4])
	mat.roughness = float(sp[5])
	mat.emission_enabled = true
	mat.emission_texture = _get_or_create_window_emission(20 + (style_idx % 4), sp[2], sp[3])
	mat.emission_energy_multiplier = 1.15
	mat.uv1_scale = Vector3(2.5, 4.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func get_storefront_glass_material(warm_col: Color) -> StandardMaterial3D:
	var key := "sr_storefront_%s" % warm_col.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var tex := _get_or_create_storefront_texture(warm_col)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.75, 0.75, 0.78)
	mat.metallic = 0.42
	mat.roughness = 0.08
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.96
	mat.emission_enabled = true
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 1.05
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func _get_or_create_storefront_texture(warm_col: Color) -> ImageTexture:
	var key := "sr_storefront_tex_%s" % warm_col.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		var ny := float(y) / float(h) # 0=top ceiling, 1=bottom floor
		for x in range(w):
			# Dark interior ceiling & lower display sill with warm recessed interior depth!
			var col := warm_col * lerpf(0.18, 0.72, clampf((ny - 0.14) / 0.55, 0.0, 1.0))
			if ny > 0.78:
				col *= 0.28 # Lower display counter/plinth silhouette
			# Warm glowing interior pendant light pools along ceiling
			var px := float(x % 64) / 64.0 - 0.5
			var lamp_d := Vector2(px * 1.4, (ny - 0.24) * 2.2).length()
			var pool := clampf(1.0 - lamp_d * 2.1, 0.0, 1.0)
			col += warm_col * (pool * pool * 0.75)
			# Interior shelving / showroom column silhouettes for realistic depth
			if (x % 64) > 22 and (x % 64) < 34 and ny > 0.46 and ny < 0.78:
				col *= 0.48
			# Crisp dark architectural window mullions & transom bar
			if (x % 64) < 3 or (x % 64) > 61 or absf(ny - 0.16) < 0.025 or ny < 0.04 or ny > 0.95:
				col = Color(0.05, 0.06, 0.08)
			# Subtle cool night-sky glass reflection diagonal band
			if absf((float(x) / float(w)) * 1.6 - ny - 0.35) < 0.06:
				col = col.lerp(Color(0.32, 0.46, 0.68), 0.22)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func get_foliage_material() -> StandardMaterial3D:
	if _cache.has("sr_foliage"):
		return _cache["sr_foliage"]
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 9091
	noise.frequency = 0.18
	noise.fractal_octaves = 4
	for y in range(size):
		for x in range(size):
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var n2 := noise.get_noise_2d(float(x) * 2.8 + 31.0, float(y) * 2.8 - 17.0) * 0.5 + 0.5
			var leaf := clampf(n * 0.6 + n2 * 0.4, 0.0, 1.0)
			var c := Color(0.04, 0.09, 0.06).lerp(Color(0.18, 0.34, 0.21), leaf)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.85, 0.92, 0.88)
	mat.uv1_scale = Vector3(3.0, 3.0, 3.0)
	mat.roughness = 0.84
	mat.metallic = 0.02
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.backlight_enabled = true
	mat.backlight = Color(0.12, 0.22, 0.15)
	_cache["sr_foliage"] = mat
	return mat


static func get_bark_material() -> StandardMaterial3D:
	if _cache.has("sr_bark"):
		return _cache["sr_bark"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.13, 0.11)
	mat.roughness = 0.92
	mat.metallic = 0.0
	_cache["sr_bark"] = mat
	return mat


static func get_tire_smoke_material() -> StandardMaterial3D:
	if _cache.has("tire_smoke_mat"):
		return _cache["tire_smoke_mat"]

	# Generate a crisp 256x256 multi-octave billowing cloud puff texture with smooth zero-edge alpha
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
			# Smooth radial envelope + multi-lobe FBM cloud density
			var radial := pow(1.0 - r * r, 2.2)
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var n2 := noise.get_noise_2d(float(x) * 2.1 + 73.0, float(y) * 2.1 - 41.0) * 0.5 + 0.5
			var cloud := clampf((n * 0.68 + n2 * 0.32) * 1.35 - 0.18, 0.0, 1.0)
			var alpha := clampf(radial * (0.45 + 0.75 * cloud), 0.0, 1.0)
			# Soft volumetric internal shading (slightly brighter upper puff, cool shadow base)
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
	# Real lit smoke with wrap-diffuse & backlight so it catches taillights, underglow & neon!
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


static func _get_or_create_wet_puddle_roughness() -> ImageTexture:
	if _cache.has("tex_wet_rough"):
		return _cache["tex_wet_rough"]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 1337
	noise.frequency = 0.025
	noise.fractal_octaves = 3
	for y in range(size):
		for x in range(size):
			var v := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var r := 0.035 if v > 0.52 else lerpf(0.14, 0.36, clampf((0.52 - v) * 2.2, 0.0, 1.0))
			img.set_pixel(x, y, Color(r, r, r))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["tex_wet_rough"] = tex
	return tex
