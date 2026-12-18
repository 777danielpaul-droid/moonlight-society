class_name RealisticTreeBuilder
extends RefCounted
## AAA Procedural Botanical Tree & Foliage Generator for Moonlight Society.
## Replaces primitive SphereMesh/CylinderMesh trees with:
## - True 3D multi-branching tapered trunks, flared roots & diverging boughs (bark_realistic.gdshader)
## - High-resolution 512x512 procedural botanical leaf-sprig & conifer-bough alpha textures + normals
## - Volume-sculpted curved leaf-cluster canopies with spherical volume normals, baked canopy AO,
##   warm golden subsurface backlight & smooth multi-harmonic GPU wind sway (foliage_realistic.gdshader)
## - 100% GPU-instanced via MultiMeshInstance3D (4 species = just 4 draw calls for 300+ trees!)

const FOLIAGE_SHADER_PATH := "res://shaders/foliage_realistic.gdshader"
const BARK_SHADER_PATH := "res://shaders/bark_realistic.gdshader"

static var _cache: Dictionary = {}
static var _bark_mat: ShaderMaterial
static var _foliage_mats: Array[ShaderMaterial] = []


static func clear_cache() -> void:
	_cache.clear()
	_bark_mat = null
	_foliage_mats.clear()


static func set_atmosphere(wetness: float, wind: float) -> void:
	if _bark_mat:
		_bark_mat.set_shader_parameter("wetness", wetness)
	for fm in _foliage_mats:
		if fm:
			fm.set_shader_parameter("wetness", wetness)
			fm.set_shader_parameter("wind_strength", wind)


static func get_bark_material() -> ShaderMaterial:
	if _bark_mat != null:
		return _bark_mat
	var sh := load(BARK_SHADER_PATH) as Shader
	_bark_mat = ShaderMaterial.new()
	_bark_mat.shader = sh
	_bark_mat.set_shader_parameter("wetness", 0.25)
	return _bark_mat


static func get_foliage_material(species_idx: int) -> ShaderMaterial:
	var si := posmod(species_idx, 4)
	var key := "fol_mat_%d" % si
	if _cache.has(key):
		return _cache[key] as ShaderMaterial

	var is_conifer := (si == 3)
	var tex_pair := _get_or_create_conifer_sprig_textures() if is_conifer else _get_or_create_deciduous_sprig_textures()
	var sh := load(FOLIAGE_SHADER_PATH) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("leaf_albedo", tex_pair["albedo"])
	mat.set_shader_parameter("leaf_normal", tex_pair["normal"])
	mat.set_shader_parameter("wind_strength", 0.42 if is_conifer else 0.70)
	mat.set_shader_parameter("wetness", 0.25)

	# Rich realistic European botanical palettes (ZERO neon plastic greens!)
	match si:
		0: # Lush European Linden (summer deep olive-emerald + sunlit chartreuse tips)
			mat.set_shader_parameter("tint_a", Color(0.68, 0.80, 0.56))
			mat.set_shader_parameter("tint_b", Color(0.88, 0.90, 0.60))
			mat.set_shader_parameter("backlight_col", Color(0.46, 0.58, 0.16))
		1: # Park Maple / Chestnut (rich warm green with subtle golden-hour olive warmth)
			mat.set_shader_parameter("tint_a", Color(0.62, 0.74, 0.48))
			mat.set_shader_parameter("tint_b", Color(0.94, 0.80, 0.46))
			mat.set_shader_parameter("backlight_col", Color(0.56, 0.48, 0.14))
		2: # Late-Summer Beech / Birch (airier crisp birch-green & soft amber flecks)
			mat.set_shader_parameter("tint_a", Color(0.74, 0.82, 0.54))
			mat.set_shader_parameter("tint_b", Color(0.98, 0.76, 0.40))
			mat.set_shader_parameter("backlight_col", Color(0.58, 0.50, 0.16))
		_: # Alpine Cypress & Spruce Conifer (deep evergreen forest needles)
			mat.set_shader_parameter("tint_a", Color(0.46, 0.62, 0.48))
			mat.set_shader_parameter("tint_b", Color(0.58, 0.72, 0.54))
			mat.set_shader_parameter("backlight_col", Color(0.24, 0.40, 0.18))

	_cache[key] = mat
	_foliage_mats.append(mat)
	return mat


## Returns a cached 2-surface ArrayMesh (Surface 0 = Bark Trunk/Branches, Surface 1 = Alpha Leaf Cards)
## ready for ultra-fast MultiMeshInstance3D instancing!
static func get_tree_mesh(species_idx: int) -> ArrayMesh:
	var si := posmod(species_idx, 4)
	var key := "tree_mesh_%d" % si
	if _cache.has(key):
		return _cache[key] as ArrayMesh

	var mesh: ArrayMesh
	if si == 3:
		mesh = _build_cypress_conifer_mesh(9030)
	else:
		mesh = _build_deciduous_tree_mesh(si, 7100 + si * 337)
	_cache[key] = mesh
	return mesh


# ==============================================================================
# 1. MULTI-BRANCHING EUROPEAN DECIDUOUS TREE (LINDEN / MAPLE / BEECH)
# ==============================================================================
static func _build_deciduous_tree_mesh(variant: int, seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_bark := SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_h := 3.15 if variant == 0 else (3.55 if variant == 1 else 2.85)
	var base_r := 0.30 if variant == 0 else (0.34 if variant == 1 else 0.25)
	var crown_r := 3.25 if variant == 0 else (3.75 if variant == 1 else 2.95)
	var crown_center := Vector3(0.0, trunk_h + crown_r * 0.62, 0.0)

	# 1. Organic Flared & Slightly Curved Main Trunk (5 vertical rings)
	var lean := Vector3(rng.randf_range(-0.18, 0.18), 0.0, rng.randf_range(-0.18, 0.18))
	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.18, 0.0),
		lean * 0.25 + Vector3(0.0, trunk_h * 0.22, 0.0),
		lean * 0.60 + Vector3(0.0, trunk_h * 0.56, 0.0),
		lean * 0.90 + Vector3(0.0, trunk_h * 0.85, 0.0),
		lean + Vector3(0.0, trunk_h, 0.0),
	]
	var trunk_rads: Array[float] = [base_r * 1.48, base_r * 1.02, base_r * 0.84, base_r * 0.72, base_r * 0.60]
	_add_branch_tube(st_bark, trunk_pts, trunk_rads, 7)

	# 2. Primary Structural Boughs + Secondary Twigs reaching cleanly into the crown!
	var bough_tips: Array[Vector3] = []
	var bough_count := 6 if variant == 1 else 5
	var top_pt: Vector3 = trunk_pts[trunk_pts.size() - 1]
	for bi in range(bough_count):
		var az := (TAU * float(bi)) / float(bough_count) + rng.randf_range(-0.28, 0.28)
		var elev := rng.randf_range(0.46, 0.88)
		var b_len := crown_r * rng.randf_range(0.72, 1.02)
		var start_p := top_pt.lerp(trunk_pts[trunk_pts.size() - 2], rng.randf_range(0.0, 0.45))
		var dir := Vector3(cos(az) * cos(elev), sin(elev), sin(az) * cos(elev)).normalized()
		var mid_p := start_p + dir * (b_len * 0.52) + Vector3(0.0, 0.24, 0.0)
		var end_p := start_p + dir * b_len + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0.15, 0.45), rng.randf_range(-0.25, 0.25))
		_add_branch_tube(st_bark, [start_p, mid_p, end_p], [base_r * 0.44, base_r * 0.26, base_r * 0.11], 5)
		bough_tips.append(end_p)
		bough_tips.append(mid_p.lerp(end_p, 0.55))

		# 2 diverging secondary twigs per primary bough
		for si in range(2):
			var side_ang := az + (0.58 if si == 0 else -0.58) + rng.randf_range(-0.18, 0.18)
			var sub_dir := Vector3(cos(side_ang) * 0.78, rng.randf_range(0.32, 0.72), sin(side_ang) * 0.78).normalized()
			var sub_origin := mid_p.lerp(end_p, rng.randf_range(0.15, 0.65))
			var sub_end := sub_origin + sub_dir * rng.randf_range(1.15, 1.85)
			_add_branch_tube(st_bark, [sub_origin, sub_end], [base_r * 0.20, base_r * 0.07], 4)
			bough_tips.append(sub_end)

	# Central crown leader branch reaching toward the sunlit apex
	var apex_pt := top_pt + Vector3(rng.randf_range(-0.3, 0.3), crown_r * 1.15, rng.randf_range(-0.3, 0.3))
	_add_branch_tube(st_bark, [top_pt, top_pt.lerp(apex_pt, 0.55) + Vector3(0.15, 0.0, -0.12), apex_pt], [base_r * 0.42, base_r * 0.22, base_r * 0.09], 5)
	bough_tips.append(apex_pt)
	bough_tips.append(top_pt.lerp(apex_pt, 0.65))

	# 3. Sculpted Organic Botanical Leaf-Cluster Canopy around EVERY bough tip!
	# ~95-115 angled curved sprig cards with baked radial AO & spherical lighting normals!
	for tip in bough_tips:
		var cluster_cards := 5 if variant == 1 else 4
		for ci in range(cluster_cards):
			var off := Vector3(
				rng.randf_range(-0.92, 0.92),
				rng.randf_range(-0.58, 0.74),
				rng.randf_range(-0.92, 0.92)
			)
			var card_pos: Vector3 = tip + off
			var card_w := rng.randf_range(1.32, 2.08)
			var card_h := card_w * rng.randf_range(0.88, 1.14)
			var rel := card_pos - crown_center
			var norm_r := clampf(rel.length() / maxf(crown_r * 1.18, 1.0), 0.0, 1.0)
			# Inner shaded core (0.30) -> bright sunlit upper/outer tips (1.00)!
			var top_lift := clampf((card_pos.y - trunk_h) / (crown_r * 1.6), 0.0, 1.0)
			var ao := clampf(0.28 + norm_r * 0.52 + top_lift * 0.30, 0.24, 1.0)
			var hue_var := rng.randf()
			var wind_flex := clampf(norm_r * 0.75 + top_lift * 0.35, 0.15, 1.0)
			_add_curved_leaf_card(st_leaf, card_pos, crown_center, card_w, card_h, ao, hue_var, wind_flex, rng)

	st_bark.generate_normals()
	st_bark.generate_tangents()
	st_leaf.generate_tangents()

	var mesh := ArrayMesh.new()
	st_bark.commit(mesh)
	mesh.surface_set_material(0, get_bark_material())
	st_leaf.commit(mesh)
	mesh.surface_set_material(1, get_foliage_material(variant))
	return mesh


# ==============================================================================
# 2. REALISTIC LAYERED-BOUGH ALPINE CYPRESS / CONIFER (ZERO SMOOTH CONES!)
# ==============================================================================
static func _build_cypress_conifer_mesh(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_bark := SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)

	var total_h := 7.6
	_add_branch_tube(
		st_bark,
		[Vector3(0.0, -0.15, 0.0), Vector3(0.05, 2.2, -0.04), Vector3(-0.04, 4.8, 0.05), Vector3(0.0, total_h - 0.6, 0.0)],
		[0.24, 0.16, 0.09, 0.03],
		6
	)

	var crown_center := Vector3(0.0, 4.2, 0.0)
	var tiers := 16
	for ti in range(tiers):
		var u := float(ti) / float(tiers - 1) # 0=bottom, 1=spire tip
		var y := lerpf(1.25, total_h - 0.30, u)
		# Lush, dense layered alpine spruce / cypress boughs (full volume, zero bare gaps!)
		var tier_r := sin(clampf(pow(1.0 - u * 0.86, 0.72) * PI * 0.86, 0.10, PI)) * 1.48
		var fronds := maxi(4, int(round(lerpf(9.0, 4.0, u))))
		for fi in range(fronds):
			var az := (TAU * float(fi)) / float(fronds) + float(ti) * 0.65 + rng.randf_range(-0.22, 0.22)
			var out := Vector3(cos(az), 0.0, sin(az))
			var pos := out * (tier_r * rng.randf_range(0.32, 0.88)) + Vector3(0.0, y + rng.randf_range(-0.16, 0.16), 0.0)
			var w := lerpf(1.75, 0.88, u) * rng.randf_range(0.90, 1.18)
			var h := lerpf(1.52, 1.05, u) * rng.randf_range(0.92, 1.16)
			var ao := clampf(0.30 + u * 0.45 + rng.randf_range(0.0, 0.24), 0.26, 1.0)
			var flex := clampf(0.18 + u * 0.75, 0.15, 1.0)
			_add_curved_leaf_card(st_leaf, pos, crown_center, w, h, ao, rng.randf(), flex, rng)

	# Feathery apical top sprig cards
	for k in range(3):
		var ap := Vector3(rng.randf_range(-0.14, 0.14), total_h - 0.1 + float(k) * 0.18, rng.randf_range(-0.14, 0.14))
		_add_curved_leaf_card(st_leaf, ap, crown_center, 0.74, 0.95, 0.98, rng.randf(), 0.95, rng)

	st_bark.generate_normals()
	st_bark.generate_tangents()
	st_leaf.generate_tangents()

	var mesh := ArrayMesh.new()
	st_bark.commit(mesh)
	mesh.surface_set_material(0, get_bark_material())
	st_leaf.commit(mesh)
	mesh.surface_set_material(1, get_foliage_material(3))
	return mesh


# ==============================================================================
# GEOMETRY HELPERS (BRANCH TUBES & SPHERICAL-NORMAL CURVED LEAF CARDS)
# ==============================================================================
static func _add_branch_tube(st: SurfaceTool, pts: Array[Vector3], rads: Array[float], segs: int) -> void:
	if pts.size() < 2:
		return
	var rings: Array[Array] = []
	var v_accum := 0.0
	var v_coords: Array[float] = [0.0]

	for i in range(pts.size()):
		var p := pts[i]
		var tang: Vector3
		if i == 0:
			tang = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			tang = (pts[i] - pts[i - 1]).normalized()
		else:
			tang = (pts[i + 1] - pts[i - 1]).normalized()
		if tang.length_squared() < 0.0001:
			tang = Vector3.UP
		if i > 0:
			v_accum += pts[i].distance_to(pts[i - 1]) * 0.55
			v_coords.append(v_accum)

		var ref := Vector3.RIGHT if absf(tang.y) > 0.92 else Vector3.UP
		var right := tang.cross(ref).normalized()
		var fwd := right.cross(tang).normalized()
		var r: float = rads[mini(i, rads.size() - 1)]
		var ring: Array[Vector3] = []
		for s in range(segs + 1):
			var a := (TAU * float(s)) / float(segs)
			# Subtle root flare flutes on ground ring!
			var flute := (1.0 + 0.14 * sin(a * 4.0)) if i == 0 else 1.0
			ring.append(p + (right * cos(a) + fwd * sin(a)) * (r * flute))
		rings.append(ring)

	for i in range(rings.size() - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var v0: float = v_coords[i]
		var v1: float = v_coords[i + 1]
		for s in range(segs):
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var p00: Vector3 = r0[s]
			var p10: Vector3 = r0[s + 1]
			var p01: Vector3 = r1[s]
			var p11: Vector3 = r1[s + 1]
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)


static func _add_curved_leaf_card(
	st: SurfaceTool,
	center: Vector3,
	crown_center: Vector3,
	w: float,
	h: float,
	ao: float,
	hue_var: float,
	wind_flex: float,
	rng: RandomNumberGenerator
) -> void:
	# Orient card organically outward from crown + random tumble so no flat grid edges ever align!
	var out := (center - crown_center)
	out = out.normalized() if out.length_squared() > 0.001 else Vector3.UP
	var rand_rot := Basis.from_euler(Vector3(
		rng.randf_range(-0.95, 0.95),
		rng.randf_range(0.0, TAU),
		rng.randf_range(-0.85, 0.85)
	))
	var right := rand_rot.x
	var up := rand_rot.y
	var face_n := rand_rot.z

	# Gently folded 2-triangle (actually 4-tri V-bent) botanical leaf sprig card for rich 3D volume from ALL angles!
	var hw := w * 0.5
	var hh := h * 0.5
	var bend := face_n * (w * 0.14)
	var p_bl := center - right * hw - up * hh - bend
	var p_bc := center - up * hh + bend * 0.45
	var p_br := center + right * hw - up * hh - bend
	var p_tl := center - right * hw + up * hh - bend
	var p_tc := center + up * hh + bend * 0.45
	var p_tr := center + right * hw + up * hh - bend

	# AAA Volume Shading Trick: Blend 78% spherical outward crown normal + 22% card normal!
	var n_vol := (out * 0.78 + face_n * 0.22).normalized()
	var n_top := (n_vol + Vector3(0.0, 0.28, 0.0)).normalized()
	var col_bot := Color(maxf(0.18, ao * 0.86), hue_var, wind_flex * 0.85, 1.0)
	var col_top := Color(minf(1.0, ao * 1.08), hue_var, wind_flex, 1.0)

	# Left half quad
	st.set_color(col_bot); st.set_normal(n_vol); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
	st.set_color(col_top); st.set_normal(n_top); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p_tc)
	st.set_color(col_bot); st.set_normal(n_vol); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p_bc)

	st.set_color(col_bot); st.set_normal(n_vol); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p_bl)
	st.set_color(col_top); st.set_normal(n_top); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p_tl)
	st.set_color(col_top); st.set_normal(n_top); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p_tc)

	# Right half quad
	st.set_color(col_bot); st.set_normal(n_vol); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p_bc)
	st.set_color(col_top); st.set_normal(n_top); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)
	st.set_color(col_bot); st.set_normal(n_vol); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p_br)

	st.set_color(col_bot); st.set_normal(n_vol); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p_bc)
	st.set_color(col_top); st.set_normal(n_top); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p_tc)
	st.set_color(col_top); st.set_normal(n_top); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p_tr)


# ==============================================================================
# 3. HIGH-RES 512x512 PROCEDURAL BOTANICAL LEAF-SPRIG & CONIFER TEXTURES
# ==============================================================================
static func _get_or_create_deciduous_sprig_textures() -> Dictionary:
	if _cache.has("tex_deciduous_sprig"):
		return _cache["tex_deciduous_sprig"] as Dictionary

	var size := 512
	var alb := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(size, size, false, Image.FORMAT_L8)
	# Bleed rich forest-green RGB into transparent pixels so mipmaps NEVER get dark/white fringes!
	alb.fill(Color(0.24, 0.34, 0.16, 0.0))
	hgt.fill(Color(0.5, 0.5, 0.5))

	var rng := RandomNumberGenerator.new()
	rng.seed = 40411

	# 1. Draw delicate branching woody twigs radiating from bottom center
	_draw_twig_line(alb, hgt, Vector2(256, 488), Vector2(256, 86), 5.5, 2.0, Color(0.24, 0.18, 0.12))
	_draw_twig_line(alb, hgt, Vector2(256, 390), Vector2(108, 260), 4.0, 1.5, Color(0.24, 0.18, 0.12))
	_draw_twig_line(alb, hgt, Vector2(256, 380), Vector2(408, 250), 4.0, 1.5, Color(0.24, 0.18, 0.12))
	_draw_twig_line(alb, hgt, Vector2(256, 275), Vector2(126, 145), 3.4, 1.4, Color(0.25, 0.19, 0.13))
	_draw_twig_line(alb, hgt, Vector2(256, 265), Vector2(390, 138), 3.4, 1.4, Color(0.25, 0.19, 0.13))

	# 2. Paint 26 rich overlapping serrated European Linden / Oak leaves along the twigs!
	var leaf_specs: Array[Array] = [
		# [cx, cy, angle_rad, length_px, width_px, shade_mult]
		[176, 412, -2.25, 76, 52, 0.78], [336, 408, -0.88, 78, 54, 0.80],
		[118, 326, -2.55, 84, 58, 0.86], [394, 322, -0.58, 86, 58, 0.88],
		[192, 336, -2.05, 82, 56, 0.84], [322, 330, -1.08, 84, 56, 0.86],
		[96,  248, -2.42, 82, 54, 0.94], [418, 242, -0.72, 82, 54, 0.94],
		[168, 254, -2.18, 88, 60, 0.92], [346, 248, -0.96, 88, 60, 0.94],
		[256, 312, -1.55, 86, 58, 0.88], [256, 232, -1.62, 92, 64, 0.96],
		[126, 170, -2.35, 80, 54, 0.98], [388, 166, -0.80, 80, 54, 1.00],
		[196, 182, -1.95, 86, 58, 1.00], [318, 178, -1.18, 86, 58, 1.02],
		[162, 108, -2.15, 74, 50, 1.04], [352, 106, -1.00, 74, 50, 1.05],
		[222, 118, -1.78, 84, 56, 1.06], [292, 116, -1.36, 84, 56, 1.06],
		[256, 72,  -1.57, 78, 52, 1.12],
		# Extra organic filler leaves for rich realistic sprig silhouette
		[142, 372, -2.45, 72, 48, 0.82], [370, 366, -0.68, 72, 48, 0.84],
		[218, 278, -1.85, 78, 54, 0.92], [296, 274, -1.28, 78, 54, 0.94],
		[256, 162, -1.52, 84, 58, 1.04],
	]
	for sp in leaf_specs:
		var base_c := Color(
			rng.randf_range(0.24, 0.34),
			rng.randf_range(0.42, 0.56),
			rng.randf_range(0.14, 0.22)
		) * float(sp[5])
		_paint_botanical_leaf(alb, hgt, Vector2(float(sp[0]), float(sp[1])), float(sp[2]) + rng.randf_range(-0.14, 0.14), float(sp[3]), float(sp[4]), base_c)

	alb.generate_mipmaps()
	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _build_normal_from_height(hgt, 2.8),
	}
	_cache["tex_deciduous_sprig"] = res
	return res


static func _get_or_create_conifer_sprig_textures() -> Dictionary:
	if _cache.has("tex_conifer_sprig"):
		return _cache["tex_conifer_sprig"] as Dictionary

	var size := 512
	var alb := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(size, size, false, Image.FORMAT_L8)
	alb.fill(Color(0.14, 0.24, 0.13, 0.0))
	hgt.fill(Color(0.5, 0.5, 0.5))

	var rng := RandomNumberGenerator.new()
	rng.seed = 60677

	# Woody central cypress/pine shoot + lateral sub-shoots
	var shoots: Array[Array] = [
		[Vector2(256, 486), Vector2(256, 46)],
		[Vector2(256, 410), Vector2(96, 276)],
		[Vector2(256, 406), Vector2(418, 270)],
		[Vector2(256, 325), Vector2(90, 185)],
		[Vector2(256, 320), Vector2(424, 182)],
		[Vector2(256, 232), Vector2(126, 106)],
		[Vector2(256, 228), Vector2(388, 102)],
		[Vector2(256, 152), Vector2(174, 68)],
		[Vector2(256, 148), Vector2(338, 66)],
	]
	for sh in shoots:
		var a: Vector2 = sh[0]
		var b: Vector2 = sh[1]
		_draw_twig_line(alb, hgt, a, b, 4.2, 1.4, Color(0.24, 0.16, 0.11))
		var dir := (b - a).normalized()
		var base_ang := atan2(dir.y, dir.x)
		var steps := 34
		for k in range(steps):
			var t := float(k) / float(steps - 1)
			var p := a.lerp(b, t)
			var nlen := lerpf(68.0, 34.0, t) * rng.randf_range(0.85, 1.20)
			for side in [-1.0, 1.0]:
				var sf: float = float(side)
				var ang: float = base_ang + sf * rng.randf_range(0.38, 0.98)
				var tip := p + Vector2(cos(ang), sin(ang)) * nlen
				var ncol := Color(
					rng.randf_range(0.13, 0.21),
					rng.randf_range(0.28, 0.42),
					rng.randf_range(0.13, 0.21)
				) * lerpf(0.76, 1.14, t)
				_draw_twig_line(alb, hgt, p, tip, 5.8, 2.0, ncol, 0.98)

	alb.generate_mipmaps()
	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"normal": _build_normal_from_height(hgt, 3.0),
	}
	_cache["tex_conifer_sprig"] = res
	return res


static func _paint_botanical_leaf(
	alb: Image,
	hgt: Image,
	center: Vector2,
	angle: float,
	length_px: float,
	width_px: float,
	base_col: Color
) -> void:
	var ca := cos(angle)
	var sa := sin(angle)
	var half_l := length_px * 0.5
	var half_w := width_px * 0.5
	var r_bound := int(ceil(maxf(half_l, half_w) * 1.15))
	var x0 := maxi(0, int(center.x) - r_bound)
	var x1 := mini(alb.get_width() - 1, int(center.x) + r_bound)
	var y0 := maxi(0, int(center.y) - r_bound)
	var y1 := mini(alb.get_height() - 1, int(center.y) + r_bound)

	for py in range(y0, y1 + 1):
		var dy := float(py) - center.y
		for px in range(x0, x1 + 1):
			var dx := float(px) - center.x
			# Transform into leaf-local coordinates: u along stem (-1..+1), v across blade (-1..+1)
			var u := (dx * ca + dy * sa) / half_l
			var v := (-dx * sa + dy * ca) / half_w
			if u < -1.0 or u > 1.0 or absf(v) > 1.1:
				continue
			# Classic European linden/beech ovate pointed silhouette + subtle serrated edge teeth!
			var t := (u + 1.0) * 0.5 # 0 = petiole base, 1 = pointed leaf tip
			var env := sin(pow(t, 0.72) * PI) * (1.0 - 0.12 * t)
			var serration := 1.0 + 0.055 * sin(t * 28.0) * smoothstep(0.15, 0.85, t)
			var half_blade := env * serration
			if absf(v) > half_blade:
				continue

			var edge_d := (half_blade - absf(v)) / maxf(half_blade, 0.01)
			var alpha := smoothstep(0.0, 0.14, edge_d)

			# Crisp midrib & herringbone lateral leaf veins!
			var midrib := smoothstep(0.09, 0.0, absf(v)) * (1.0 - t * 0.65)
			var lat_wave := absf(sin((t * 8.5 - absf(v) * 2.4) * PI))
			var lat_vein := smoothstep(0.14, 0.0, lat_wave) * 0.45 * (1.0 - edge_d * 0.3)
			var vein := maxf(midrib, lat_vein)

			# Natural leaf shading: darker near base/center fold, brighter fresh green toward tip & edges
			var fold_shade := 0.84 + 0.24 * (1.0 - absf(v)) + 0.14 * t
			var col := base_col * fold_shade
			col = col.lerp(base_col * 1.28 + Color(0.06, 0.08, 0.02), vein * 0.48)
			col.a = alpha

			var prev := alb.get_pixel(px, py)
			if alpha > 0.45 or alpha > prev.a:
				var out_c := prev.lerp(col, alpha)
				out_c.a = maxf(prev.a, alpha)
				alb.set_pixel(px, py, out_c)
				var hv := clampf(0.45 + edge_d * 0.32 + vein * 0.22 + (0.08 if v > 0.0 else -0.08), 0.0, 1.0)
				hgt.set_pixel(px, py, Color(hv, hv, hv))


static func _draw_twig_line(
	alb: Image,
	hgt: Image,
	a: Vector2,
	b: Vector2,
	r0: float,
	r1: float,
	col: Color,
	alpha_val: float = 1.0
) -> void:
	var dist := a.distance_to(b)
	var steps := maxi(4, int(ceil(dist * 1.2)))
	var w := alb.get_width()
	var h := alb.get_height()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p := a.lerp(b, t)
		var rad := lerpf(r0, r1, t)
		var ir := int(ceil(rad)) + 1
		var cx := int(p.x)
		var cy := int(p.y)
		for dy in range(-ir, ir + 1):
			var py := cy + dy
			if py < 0 or py >= h:
				continue
			for dx in range(-ir, ir + 1):
				var px := cx + dx
				if px < 0 or px >= w:
					continue
				var d := sqrt(float(dx * dx + dy * dy))
				if d <= rad:
					var al := smoothstep(rad, rad * 0.35, d) * alpha_val
					var c := col * (0.88 + 0.20 * (1.0 - d / maxf(rad, 0.1)))
					c.a = al
					var prev := alb.get_pixel(px, py)
					if al > prev.a * 0.5:
						var o := prev.lerp(c, al)
						o.a = maxf(prev.a, al)
						alb.set_pixel(px, py, o)
						var hv := clampf(0.55 + 0.35 * (1.0 - d / maxf(rad, 0.1)), 0.0, 1.0)
						hgt.set_pixel(px, py, Color(hv, hv, hv))


static func _build_normal_from_height(hgt: Image, strength: float) -> ImageTexture:
	var w := hgt.get_width()
	var h := hgt.get_height()
	var nrm := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		var ym := maxi(0, y - 1)
		var yp := mini(h - 1, y + 1)
		for x in range(w):
			var xm := maxi(0, x - 1)
			var xp := mini(w - 1, x + 1)
			var hl := hgt.get_pixel(xm, y).r
			var hr := hgt.get_pixel(xp, y).r
			var hu := hgt.get_pixel(x, ym).r
			var hd := hgt.get_pixel(x, yp).r
			var v := Vector3((hl - hr) * strength, (hu - hd) * strength, 1.0).normalized()
			nrm.set_pixel(x, y, Color(v.x * 0.5 + 0.5, v.y * 0.5 + 0.5, v.z * 0.5 + 0.5))
	nrm.generate_mipmaps()
	return ImageTexture.create_from_image(nrm)
