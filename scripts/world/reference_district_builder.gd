class_name ReferenceDistrictBuilder
extends Node3D
## MIDNIGHT SOCIETY — Stylized Realism Visual Reference District ("Midnight Core").
## Showcases the unified visual & performance reference standard for:
## - Hero architectural buildings (layered PBR facades, recessed storefronts, rooftop props)
## - Realistic wet urban avenue details (crosswalks, granite curbs, cobra streetlamps, manholes)
## - Stylized-realism night vegetation (multi-canopy urban trees in granite planters)
## - Bounded zero-idle-CPU destructible street props (bollards, cones, barriers, bins, signs)

const REF_MIN_X := -64.0
const REF_MAX_X := 64.0
const REF_MIN_Z := -162.0
const REF_MAX_Z := -16.0


static func is_in_reference_footprint(pos_xz: Vector2) -> bool:
	return pos_xz.x >= REF_MIN_X and pos_xz.x <= REF_MAX_X and pos_xz.y >= REF_MIN_Z and pos_xz.y <= REF_MAX_Z


func build_reference_district() -> void:
	name = "MidnightCoreReferenceDistrict"
	_build_reference_sidewalks_and_street_details()
	_build_hero_buildings()
	_build_spectacular_skybridge_and_skybeams()
	_build_reference_repair_workshop()
	_build_street_lighting()
	_build_urban_trees()
	_build_street_furniture()
	_build_destructible_props()


# ==============================================================================
# 1. REALISTIC SIDEWALKS, GRANITE CURBS, CROSSWALKS & ROAD MICRO-DETAILS
# ==============================================================================
func _build_reference_sidewalks_and_street_details() -> void:
	var details := Node3D.new()
	details.name = "ReferenceStreetDetails"
	add_child(details)

	var granite := MaterialLibrary.get_granite_sidewalk_material()
	var curb_mat := MaterialLibrary.get_concrete_material(Color(0.28, 0.30, 0.34))
	var steel := MaterialLibrary.get_dark_steel_material()
	var paint_white := MaterialLibrary.get_reflective_stripe_material(Color(0.76, 0.78, 0.82))

	# Clean wet granite sidewalk pads inside the 4 Reference Block quadrants (zero Z-fighting!)
	var pads: Array[Array] = [
		[Vector3(-42.0, 0.14, -46.0), Vector3(58.0, 0.28, 60.0)],
		[Vector3(42.0, 0.14, -46.0), Vector3(58.0, 0.28, 60.0)],
		[Vector3(-42.0, 0.14, -134.0), Vector3(58.0, 0.28, 60.0)],
		[Vector3(42.0, 0.14, -134.0), Vector3(58.0, 0.28, 60.0)],
	]
	for pd in pads:
		var p_pos: Vector3 = pd[0]
		var p_sz: Vector3 = pd[1]
		_add_static_box(details, p_sz, p_pos, granite, false)
		# Subtle dark stone curb bevel along road-facing edge
		var edge_x := p_pos.x + (p_sz.x * 0.5 + 0.14 if p_pos.x < 0.0 else -(p_sz.x * 0.5 + 0.14))
		_add_mesh_box(details, Vector3(0.28, 0.24, p_sz.z), Vector3(edge_x, 0.12, p_pos.z), curb_mat, false, 180.0)

	# Crisp painted pedestrian crosswalks (Zebrastreifen) at z = -14.5, -77.5, -102.5
	for cz in [-14.5, -77.5, -102.5]:
		for sx in range(-9, 10, 2):
			_add_mesh_box(details, Vector3(0.75, 0.012, 3.4), Vector3(float(sx), 0.022, cz), paint_white, false, 160.0)

	# Recessed cast-iron storm drain grates & road manhole covers
	for mz in [-24.0, -48.0, -68.0, -116.0, -142.0]:
		for side in [-10.8, 10.8]:
			_add_mesh_box(details, Vector3(0.85, 0.014, 1.25), Vector3(side, 0.022, mz), steel, false, 110.0)
		_add_mesh_cyl(details, 0.44, 0.44, 0.014, Vector3(-3.6 if int(absf(mz)) % 4 == 0 else 3.6, 0.022, mz + 6.0), steel, 100.0)


# ==============================================================================
# 2. FOUR REPRESENTATIVE STYLIZED-REALISM HERO ARCHITECTURE BUILDINGS
# ==============================================================================
func _build_hero_buildings() -> void:
	var bld_root := Node3D.new()
	bld_root.name = "HeroReferenceBuildings"
	add_child(bld_root)

	# Building A (West South Flagship): "MIDNIGHT TOWER" — 34m glass & dark granite tower
	_build_midnight_tower(bld_root, Vector3(-36.0, 0.28, -44.0))

	# Building B (East South Corner): "KUROGANE MOTORS / LOFT" — 20m concrete & brick tuner mid-rise
	_build_kurogane_loft(bld_root, Vector3(36.0, 0.28, -44.0))

	# Building C (West North Block): "AETHER PLAZA HOTEL" — 28m stepped contemporary tower
	_build_aether_hotel(bld_root, Vector3(-38.0, 0.28, -130.0))

	# Building D (East North Block): "BAYSIDE EXCHANGE" — 24m commercial glass & steel annex
	_build_bayside_exchange(bld_root, Vector3(38.0, 0.28, -130.0))


func _build_midnight_tower(parent: Node3D, base_pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "RefBld_MidnightTower"
	root.position = base_pos
	parent.add_child(root)

	var facade := MaterialLibrary.get_architectural_facade_material(0)
	var stone := MaterialLibrary.get_concrete_material(Color(0.20, 0.22, 0.27))
	var steel := MaterialLibrary.get_dark_steel_material()
	var lobby_glass := MaterialLibrary.get_storefront_glass_material(Color(0.95, 0.72, 0.40))
	var accent_cyan := MaterialLibrary.get_neon_material(Color(0.08, 0.78, 0.92), 2.1)
	var beacon_red := MaterialLibrary.get_neon_material(Color(1.0, 0.14, 0.14), 3.2)

	# Ground-floor double-height recessed showroom podium (26 x 6.5 x 28m)
	_add_static_box(root, Vector3(26.0, 6.5, 28.0), Vector3(0.0, 3.25, 0.0), stone, true)
	# Warm-lit recessed lobby glass facing avenue (+X) & cross-street (+Z)
	_add_mesh_box(root, Vector3(0.35, 4.6, 22.0), Vector3(13.05, 2.5, 0.0), lobby_glass, false, 260.0)
	_add_mesh_box(root, Vector3(18.0, 4.6, 0.35), Vector3(1.0, 2.5, 14.05), lobby_glass, false, 260.0)
	# Structural dark-steel entrance columns & cantilevered steel canopy
	for cz in [-10.0, -5.0, 0.0, 5.0, 10.0]:
		_add_mesh_box(root, Vector3(0.65, 6.2, 0.65), Vector3(13.4, 3.1, cz), steel, false, 200.0)
	_add_mesh_box(root, Vector3(3.6, 0.38, 25.0), Vector3(14.5, 5.6, 0.0), steel, false, 220.0)
	_add_mesh_box(root, Vector3(0.14, 0.10, 24.4), Vector3(16.25, 5.45, 0.0), accent_cyan, false, 220.0)

	# Main sleek architectural tower shaft (22 x 26 x 24m)
	_add_static_box(root, Vector3(22.0, 26.0, 24.0), Vector3(-1.0, 19.5, 0.0), facade, true)
	# Horizontal architectural floor spandrel bands & corner pilasters
	for fy in [12.5, 19.0, 25.5, 32.0]:
		_add_mesh_box(root, Vector3(22.8, 0.55, 24.8), Vector3(-1.0, fy, 0.0), stone, false, 240.0)
	for cx in [-12.0, 10.0]:
		for cz in [-12.0, 12.0]:
			_add_mesh_box(root, Vector3(1.1, 26.4, 1.1), Vector3(cx, 19.5, cz), steel, false, 240.0)
	# Subtle signature vertical cyan architectural light spine on avenue corner
	_add_mesh_box(root, Vector3(0.22, 24.0, 0.22), Vector3(10.55, 19.8, 12.25), accent_cyan, false, 320.0)

	# Rooftop parapet, mechanical penthouse, HVAC chillers & aviation mast
	_add_mesh_box(root, Vector3(23.2, 1.3, 25.2), Vector3(-1.0, 33.1, 0.0), stone, false, 260.0)
	_add_mesh_box(root, Vector3(11.0, 4.2, 12.0), Vector3(-2.5, 35.6, -1.0), steel, false, 260.0)
	_add_mesh_box(root, Vector3(3.4, 1.8, 4.2), Vector3(5.2, 34.4, 4.5), MaterialLibrary.get_industrial_metal_material(Color(0.32, 0.35, 0.40)), false, 180.0)
	_add_mesh_cyl(root, 0.10, 0.16, 7.5, Vector3(-2.5, 41.2, -1.0), steel, 260.0)
	_add_mesh_box(root, Vector3(0.35, 0.35, 0.35), Vector3(-2.5, 45.0, -1.0), beacon_red, false, 380.0)

	# Crisp backlit architectural facade sign + wrap-around glowing LED Media Wall!
	_add_building_sign(root, "MIDNIGHT TOWER", Vector3(10.65, 9.2, 0.0), Vector3(0.0, PI * 0.5, 0.0), Color(0.75, 0.94, 1.0), 140)
	_add_mesh_box(root, Vector3(0.28, 12.5, 11.5), Vector3(10.35, 19.5, 6.2), MaterialLibrary.get_billboard_material(0), false, 290.0)
	_add_mesh_box(root, Vector3(11.5, 12.5, 0.28), Vector3(4.6, 19.5, 12.15), MaterialLibrary.get_billboard_material(1), false, 290.0)


func _build_kurogane_loft(parent: Node3D, base_pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "RefBld_KuroganeLoft"
	root.position = base_pos
	parent.add_child(root)

	var brick_facade := MaterialLibrary.get_architectural_facade_material(1)
	var concrete := MaterialLibrary.get_concrete_material(Color(0.25, 0.25, 0.29))
	var steel := MaterialLibrary.get_dark_steel_material()
	var shop_glass := MaterialLibrary.get_storefront_glass_material(Color(1.0, 0.68, 0.32))
	var sign_amber := MaterialLibrary.get_neon_material(Color(1.0, 0.52, 0.16), 2.3)
	var sign_rose := MaterialLibrary.get_neon_material(Color(0.95, 0.22, 0.52), 2.2)

	# Ground-floor tuner garage & retail base (26 x 5.8 x 28m)
	_add_static_box(root, Vector3(26.0, 5.8, 28.0), Vector3(0.0, 2.9, 0.0), concrete, true)
	# Warm-lit tuner shopfront bay windows facing avenue (-X)
	for bz in [-8.5, 0.0, 8.5]:
		_add_mesh_box(root, Vector3(0.32, 3.8, 6.2), Vector3(-13.05, 2.2, bz), shop_glass, false, 240.0)
		_add_mesh_box(root, Vector3(0.50, 4.3, 0.38), Vector3(-13.15, 2.2, bz - 3.3), steel, false, 180.0)
		_add_mesh_box(root, Vector3(0.50, 4.3, 0.38), Vector3(-13.15, 2.2, bz + 3.3), steel, false, 180.0)
	# Cantilevered corrugated-steel shop awning
	_add_mesh_box(root, Vector3(3.4, 0.32, 26.5), Vector3(-14.4, 4.85, 0.0), steel, false, 220.0)
	_add_mesh_box(root, Vector3(0.14, 0.10, 25.8), Vector3(-16.05, 4.72, 0.0), sign_amber, false, 220.0)

	# Upper 4-story brick/concrete industrial loft block (24 x 15.5 x 26m)
	_add_static_box(root, Vector3(24.0, 15.5, 26.0), Vector3(0.8, 13.55, 0.0), brick_facade, true)
	# Concrete floor ledges & industrial parapet
	for fy in [9.5, 13.5, 17.5, 21.4]:
		_add_mesh_box(root, Vector3(24.8, 0.45, 26.8), Vector3(0.8, fy, 0.0), concrete, false, 220.0)

	# Vertical Tokyo-style dark acrylic blade sign with rose neon edge & crisp vertical typography!
	_add_mesh_box(root, Vector3(2.1, 8.8, 0.40), Vector3(-12.6, 13.8, 9.8), steel, false, 240.0)
	_add_mesh_box(root, Vector3(0.14, 8.6, 0.46), Vector3(-13.65, 13.8, 9.8), sign_rose, false, 260.0)
	_add_mesh_box(root, Vector3(2.15, 0.14, 0.46), Vector3(-12.6, 18.2, 9.8), sign_rose, false, 260.0)
	_add_mesh_box(root, Vector3(2.15, 0.14, 0.46), Vector3(-12.6, 9.4, 9.8), sign_rose, false, 260.0)
	_add_building_sign(root, "M\nI\nD\nN\nI\nG\nH\nT", Vector3(-12.6, 13.8, 10.06), Vector3.ZERO, Color(1.0, 0.42, 0.68), 88)
	_add_building_sign(root, "M\nI\nD\nN\nI\nG\nH\nT", Vector3(-12.6, 13.8, 9.54), Vector3(0.0, PI, 0.0), Color(1.0, 0.42, 0.68), 88)

	# Rooftop HVAC units & classic cylindrical rooftop water tank
	_add_mesh_box(root, Vector3(5.2, 2.2, 4.4), Vector3(3.0, 22.7, -5.0), MaterialLibrary.get_industrial_metal_material(Color(0.30, 0.32, 0.36)), false, 180.0)
	_add_mesh_cyl(root, 1.65, 1.65, 3.2, Vector3(-3.5, 24.4, 4.5), MaterialLibrary.get_industrial_metal_material(Color(0.34, 0.30, 0.28)), 200.0)
	_add_mesh_cyl(root, 0.15, 1.85, 1.1, Vector3(-3.5, 26.5, 4.5), steel, 200.0)

	_add_building_sign(root, "KUROGANE GARAGE", Vector3(-13.25, 6.2, 0.0), Vector3(0.0, -PI * 0.5, 0.0), Color(1.0, 0.76, 0.42), 120)


func _build_aether_hotel(parent: Node3D, base_pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "RefBld_AetherHotel"
	root.position = base_pos
	parent.add_child(root)

	var facade := MaterialLibrary.get_architectural_facade_material(2)
	var stone := MaterialLibrary.get_concrete_material(Color(0.22, 0.24, 0.30))
	var steel := MaterialLibrary.get_dark_steel_material()
	var glass := MaterialLibrary.get_storefront_glass_material(Color(0.96, 0.78, 0.46))
	var warm_trim := MaterialLibrary.get_neon_material(Color(1.0, 0.72, 0.32), 1.9)

	# 4-story wide podium + recessed warm hotel entrance
	_add_static_box(root, Vector3(26.0, 11.0, 28.0), Vector3(0.0, 5.5, 0.0), stone, true)
	_add_mesh_box(root, Vector3(0.32, 4.4, 18.0), Vector3(13.05, 2.4, 0.0), glass, false, 240.0)
	_add_mesh_box(root, Vector3(3.4, 0.36, 16.0), Vector3(14.4, 5.0, 0.0), steel, false, 200.0)
	_add_mesh_box(root, Vector3(0.14, 0.10, 15.6), Vector3(16.05, 4.86, 0.0), warm_trim, false, 220.0)

	# Setback upper hotel tower (20 x 18 x 22m)
	_add_static_box(root, Vector3(20.0, 18.0, 22.0), Vector3(-2.0, 20.0, 0.0), facade, true)
	for fy in [15.5, 20.5, 25.5, 29.1]:
		_add_mesh_box(root, Vector3(20.8, 0.42, 22.8), Vector3(-2.0, fy, 0.0), stone, false, 240.0)
	_add_mesh_box(root, Vector3(8.5, 3.0, 9.5), Vector3(-2.0, 30.6, 0.0), steel, false, 220.0)

	_add_building_sign(root, "AETHER HOTEL", Vector3(13.25, 7.6, 0.0), Vector3(0.0, PI * 0.5, 0.0), Color(1.0, 0.85, 0.56), 130)


func _build_bayside_exchange(parent: Node3D, base_pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "RefBld_BaysideExchange"
	root.position = base_pos
	parent.add_child(root)

	var facade := MaterialLibrary.get_architectural_facade_material(3)
	var steel := MaterialLibrary.get_dark_steel_material()
	var metal := MaterialLibrary.get_industrial_metal_material(Color(0.28, 0.32, 0.38))
	var glass := MaterialLibrary.get_storefront_glass_material(Color(0.42, 0.84, 0.94))
	var cyan_trim := MaterialLibrary.get_neon_material(Color(0.10, 0.80, 0.95), 2.0)

	_add_static_box(root, Vector3(25.0, 6.0, 28.0), Vector3(0.0, 3.0, 0.0), metal, true)
	_add_mesh_box(root, Vector3(0.32, 4.2, 22.0), Vector3(-12.55, 2.3, 0.0), glass, false, 240.0)
	_add_mesh_box(root, Vector3(3.2, 0.34, 24.0), Vector3(-13.8, 5.1, 0.0), steel, false, 200.0)

	_add_static_box(root, Vector3(23.0, 18.5, 25.0), Vector3(0.5, 15.25, 0.0), facade, true)
	_add_mesh_box(root, Vector3(23.8, 0.85, 25.8), Vector3(0.5, 24.7, 0.0), steel, false, 240.0)
	_add_mesh_box(root, Vector3(0.18, 0.16, 25.0), Vector3(-11.45, 24.3, 0.0), cyan_trim, false, 280.0)

	_add_building_sign(root, "BAYSIDE TECH", Vector3(-12.65, 7.2, 0.0), Vector3(0.0, -PI * 0.5, 0.0), Color(0.56, 0.92, 1.0), 125)
	_add_mesh_box(root, Vector3(0.26, 9.2, 12.0), Vector3(-11.35, 15.5, 5.0), MaterialLibrary.get_billboard_material(2), false, 290.0)


# ==============================================================================
# 2B. SPECTACULAR ARCHITECTURAL SKYBRIDGE & VOLUMETRIC NIGHT SKY BEAMS
# ==============================================================================
func _build_spectacular_skybridge_and_skybeams() -> void:
	var spec := Node3D.new()
	spec.name = "SpectacularLandmarks"
	add_child(spec)

	var steel := MaterialLibrary.get_dark_steel_material()
	var glass := MaterialLibrary.get_storefront_glass_material(Color(0.22, 0.72, 0.96))
	var cyan_line := MaterialLibrary.get_neon_material(Color(0.08, 0.88, 1.0), 2.8)
	var amber_line := MaterialLibrary.get_neon_material(Color(1.0, 0.62, 0.18), 2.4)

	# Elevated Glass-and-Steel Skybridge spanning across the Reference Avenue at z = -44, y = 14.5m!
	var br := Node3D.new()
	br.position = Vector3(0.0, 14.2, -44.0)
	spec.add_child(br)
	# Main structural deck & roof trusses (26m span clearing the road easily!)
	_add_mesh_box(br, Vector3(26.0, 0.75, 5.4), Vector3(0.0, 0.0, 0.0), steel, false, 320.0)
	_add_mesh_box(br, Vector3(26.0, 0.65, 5.6), Vector3(0.0, 4.4, 0.0), steel, false, 320.0)
	# Illuminated glass corridor walls & structural steel ribs
	for sz in [-2.45, 2.45]:
		_add_mesh_box(br, Vector3(25.2, 3.6, 0.18), Vector3(0.0, 2.2, sz), glass, false, 300.0)
		_add_mesh_box(br, Vector3(25.6, 0.14, 0.16), Vector3(0.0, -0.35, sz * 1.06), cyan_line, false, 320.0)
		_add_mesh_box(br, Vector3(25.6, 0.14, 0.16), Vector3(0.0, 4.72, sz * 1.06), amber_line, false, 320.0)
		for rx in range(-10, 11, 4):
			_add_mesh_box(br, Vector3(0.28, 4.4, 0.34), Vector3(float(rx), 2.2, sz), steel, false, 240.0)
	# Iconic crisp signage mounted on both faces of the Skybridge!
	_add_building_sign(br, "MIDNIGHT SOCIETY", Vector3(0.0, 2.2, 2.75), Vector3.ZERO, Color(0.86, 0.96, 1.0), 145)
	_add_building_sign(br, "MIDNIGHT SOCIETY", Vector3(0.0, 2.2, -2.75), Vector3(0.0, PI, 0.0), Color(0.86, 0.96, 1.0), 145)

	# 4 Dramatic Soft-Faded Volumetric Night Sky Searchlight Shafts (cinematic horizon depth!)
	var sky_beam_shader := Shader.new()
	sky_beam_shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 beam_color : source_color = vec4(0.14, 0.80, 1.0, 0.14);
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.4);
	float vfade = pow(clamp(UV.y, 0.0, 1.0), 1.4) * smoothstep(0.0, 0.12, 1.0 - UV.y);
	ALBEDO = beam_color.rgb;
	ALPHA = edge * vfade * beam_color.a;
}
"""
	var beam_colors: Array[Color] = [
		Color(0.12, 0.80, 1.0, 0.16),
		Color(0.95, 0.22, 0.65, 0.14),
		Color(1.0, 0.68, 0.24, 0.13),
		Color(0.45, 0.30, 1.0, 0.15),
	]
	var beam_specs: Array[Array] = [
		[Vector3(-38.0, 34.0, -44.0), Vector3(0.16, 0.0, -0.22)],
		[Vector3(38.0, 23.0, -44.0), Vector3(-0.14, 0.0, 0.20)],
		[Vector3(-40.0, 30.0, -130.0), Vector3(0.12, 0.0, 0.18)],
		[Vector3(40.0, 25.0, -130.0), Vector3(-0.15, 0.0, -0.16)],
	]
	for i in range(beam_specs.size()):
		var b_mat := ShaderMaterial.new()
		b_mat.shader = sky_beam_shader
		b_mat.set_shader_parameter("beam_color", beam_colors[i])

		var cone := CylinderMesh.new()
		cone.top_radius = 10.5
		cone.bottom_radius = 1.0
		cone.height = 95.0
		cone.radial_segments = 18
		cone.cap_top = false
		cone.cap_bottom = false
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = b_mat
		mi.position = (beam_specs[i][0] as Vector3) + Vector3(0.0, 44.0, 0.0)
		mi.rotation = beam_specs[i][1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spec.add_child(mi)


# ==============================================================================
# 2C. FLAGSHIP DRIVE-IN REPAIR WORKSHOP BAY (RIGHT ON THE REFERENCE AVENUE!)
# ==============================================================================
func _build_reference_repair_workshop() -> void:
	# Open roadside Drive-In Service Bay right at (17.5, 0.0, -44.0) — drive or walk straight in!
	var ws := Node3D.new()
	ws.name = "KuroganeRepairWorkshop"
	ws.position = Vector3(18.5, 0.0, -44.0)
	add_child(ws)

	var steel := MaterialLibrary.get_dark_steel_material()
	var emerald := MaterialLibrary.get_neon_material(Color(0.14, 0.96, 0.45), 2.8)
	var amber := MaterialLibrary.get_neon_material(Color(1.0, 0.62, 0.14), 2.2)
	var white_tube := MaterialLibrary.get_neon_material(Color(0.95, 0.98, 1.0), 3.0)
	var red_tool := MaterialLibrary.get_reflective_stripe_material(Color(0.86, 0.12, 0.14))

	# Clean drive-in service canopy & steel frame (leaves wide 8m open bay facing the avenue!)
	_add_mesh_box(ws, Vector3(9.0, 0.42, 12.0), Vector3(0.0, 4.9, 0.0), steel, false, 240.0)
	_add_mesh_box(ws, Vector3(0.18, 0.18, 12.1), Vector3(-4.52, 4.82, 0.0), emerald, false, 260.0)
	for sz in [-5.6, 5.6]:
		_add_mesh_box(ws, Vector3(0.36, 4.8, 0.36), Vector3(-4.2, 2.4, sz), steel, false, 200.0)
		_add_mesh_box(ws, Vector3(0.36, 4.8, 0.36), Vector3(4.2, 2.4, sz), steel, false, 200.0)

	# Glowing floor repair zone guide strips (y = 0.03 above sidewalk/road)
	_add_mesh_box(ws, Vector3(7.6, 0.03, 0.16), Vector3(0.0, 0.30, -4.4), emerald, false, 180.0)
	_add_mesh_box(ws, Vector3(7.6, 0.03, 0.16), Vector3(0.0, 0.30, 4.4), emerald, false, 180.0)
	_add_mesh_box(ws, Vector3(0.16, 0.03, 8.8), Vector3(3.8, 0.30, 0.0), amber, false, 180.0)

	# Bright overhead workshop fluorescent LED tubes + red tool cabinets along back wall
	for tz in [-2.8, 0.0, 2.8]:
		_add_mesh_box(ws, Vector3(5.5, 0.08, 0.22), Vector3(0.0, 4.65, tz), white_tube, false, 180.0)
	_add_mesh_box(ws, Vector3(1.1, 1.35, 2.4), Vector3(3.4, 0.95, -2.5), red_tool, false, 160.0)
	_add_mesh_box(ws, Vector3(1.1, 1.15, 2.0), Vector3(3.4, 0.85, 2.5), red_tool, false, 160.0)

	# Crisp illuminated REPAIR / WERKSTATT marquee sign
	_add_building_sign(ws, "WERKSTATT  |  REPAIR 24H", Vector3(-4.62, 5.45, 0.0), Vector3(0.0, -PI * 0.5, 0.0), Color(0.24, 1.0, 0.54), 110)

	var bay_light := OmniLight3D.new()
	bay_light.position = Vector3(0.0, 4.1, 0.0)
	bay_light.light_color = Color(0.85, 1.0, 0.90)
	bay_light.light_energy = 5.2
	bay_light.omni_range = 16.0
	bay_light.omni_attenuation = 1.3
	bay_light.shadow_enabled = false
	bay_light.distance_fade_enabled = true
	bay_light.distance_fade_begin = 85.0
	bay_light.distance_fade_length = 25.0
	ws.add_child(bay_light)


# ==============================================================================
# 4B. URBAN STREET FURNITURE (BUS SHELTER & TOKYO VENDING MACHINES)
# ==============================================================================
func _build_street_furniture() -> void:
	var furn := Node3D.new()
	furn.name = "ReferenceStreetFurniture"
	add_child(furn)

	var steel := MaterialLibrary.get_dark_steel_material()
	var glass := MaterialLibrary.get_storefront_glass_material(Color(0.28, 0.78, 0.96))

	# Modern illuminated glass Bus Shelter on West Sidewalk (z = -66)
	var bus := Node3D.new()
	bus.position = Vector3(-15.0, 0.28, -66.0)
	furn.add_child(bus)
	_add_mesh_box(bus, Vector3(2.2, 0.14, 5.4), Vector3(0.0, 2.65, 0.0), steel, false, 140.0)
	_add_mesh_box(bus, Vector3(0.10, 2.5, 5.0), Vector3(-0.95, 1.3, 0.0), glass, false, 140.0)
	_add_mesh_box(bus, Vector3(1.5, 2.3, 0.22), Vector3(0.0, 1.3, 2.55), MaterialLibrary.get_billboard_material(3), false, 160.0)
	_add_mesh_box(bus, Vector3(0.55, 0.48, 3.2), Vector3(-0.35, 0.24, -0.4), steel, false, 120.0)

	# Glowing Tokyo-style Street Vending Machines flanking the sidewalks
	var vm_colors: Array[Color] = [Color(0.15, 0.85, 1.0), Color(1.0, 0.35, 0.55), Color(0.28, 1.0, 0.52)]
	var vm_spots: Array[Vector3] = [
		Vector3(-19.5, 0.28, -26.0),
		Vector3(-19.5, 0.28, -27.5),
		Vector3(19.5, 0.28, -64.0),
	]
	for i in range(vm_spots.size()):
		var vm := Node3D.new()
		vm.position = vm_spots[i]
		furn.add_child(vm)
		_add_mesh_box(vm, Vector3(0.92, 2.05, 1.15), Vector3(0.0, 1.025, 0.0), steel, false, 130.0)
		var face_x := 0.47 if vm_spots[i].x < 0.0 else -0.47
		_add_mesh_box(vm, Vector3(0.05, 1.35, 0.95), Vector3(face_x, 1.22, 0.0), MaterialLibrary.get_storefront_glass_material(vm_colors[i]), false, 140.0)


# ==============================================================================
# 3. REALISTIC COBRA-HEAD STREETLAMPS & WARM AMBER LIGHT POOLS
# ==============================================================================
func _build_street_lighting() -> void:
	var lamps := Node3D.new()
	lamps.name = "ReferenceStreetlamps"
	add_child(lamps)

	var steel := MaterialLibrary.get_dark_steel_material()
	var warm_bulb := MaterialLibrary.get_neon_material(Color(1.0, 0.80, 0.48), 2.8)

	# Staggered modern cobra-head streetlamps along both sides of the Reference Avenue
	var lamp_zs: Array[float] = [-24.0, -54.0, -112.0, -142.0]
	for i in range(lamp_zs.size()):
		var lz: float = lamp_zs[i]
		for side in [-1.0, 1.0]:
			var pole_x: float = side * 13.4
			var arm_dir: float = -side
			var lp := Node3D.new()
			lp.position = Vector3(pole_x, 0.24, lz)
			lamps.add_child(lp)

			# Tapered brushed steel pole + base flange + curved overhang arm + luminaire head
			_add_mesh_cyl(lp, 0.22, 0.26, 0.55, Vector3(0.0, 0.275, 0.0), steel, 160.0)
			_add_mesh_cyl(lp, 0.08, 0.13, 8.2, Vector3(0.0, 4.1, 0.0), steel, 190.0)
			_add_mesh_box(lp, Vector3(2.8, 0.11, 0.11), Vector3(arm_dir * 1.35, 8.15, 0.0), steel, false, 190.0)
			_add_mesh_box(lp, Vector3(0.75, 0.14, 0.34), Vector3(arm_dir * 2.55, 8.08, 0.0), steel, false, 190.0)
			_add_mesh_box(lp, Vector3(0.56, 0.05, 0.24), Vector3(arm_dir * 2.55, 7.99, 0.0), warm_bulb, false, 220.0)

		# Only 1 strategic warm OmniLight per pair (4 lights total for entire avenue!) with distance fade!
		var omni := OmniLight3D.new()
		omni.position = Vector3(0.0, 7.6, lz)
		omni.light_color = Color(1.0, 0.76, 0.46)
		omni.light_energy = 4.6
		omni.omni_range = 26.0
		omni.omni_attenuation = 1.35
		omni.shadow_enabled = false
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 95.0
		omni.distance_fade_length = 35.0
		lamps.add_child(omni)


# ==============================================================================
# 4. STYLIZED-REALISM MULTI-CANOPY URBAN TREES IN GRANITE PLANTERS
# ==============================================================================
func _build_urban_trees() -> void:
	var trees := Node3D.new()
	trees.name = "ReferenceUrbanTrees"
	add_child(trees)

	var granite := MaterialLibrary.get_concrete_material(Color(0.26, 0.28, 0.32))
	var steel := MaterialLibrary.get_dark_steel_material()
	var bark := MaterialLibrary.get_bark_material()
	var foliage := MaterialLibrary.get_foliage_material()

	var tree_spots: Array[Vector3] = [
		Vector3(-15.6, 0.28, -32.0),
		Vector3(-15.6, 0.28, -62.0),
		Vector3(15.6, 0.28, -32.0),
		Vector3(15.6, 0.28, -62.0),
		Vector3(-15.6, 0.28, -118.0),
		Vector3(-15.6, 0.28, -148.0),
		Vector3(15.6, 0.28, -118.0),
		Vector3(15.6, 0.28, -148.0),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for pos in tree_spots:
		var t := Node3D.new()
		t.position = pos
		t.rotation.y = rng.randf_range(0.0, TAU)
		trees.add_child(t)

		# Granite planter surround + cast-iron tree grate
		_add_mesh_box(t, Vector3(2.2, 0.24, 2.2), Vector3(0.0, 0.12, 0.0), granite, false, 140.0)
		_add_mesh_box(t, Vector3(1.85, 0.04, 1.85), Vector3(0.0, 0.25, 0.0), steel, false, 120.0)

		# Tapered organic trunk + 2 fork branches
		var h := rng.randf_range(3.2, 3.8)
		_add_mesh_cyl(t, 0.14, 0.24, h, Vector3(0.0, h * 0.5, 0.0), bark, 150.0)

		# Soft layered multi-lobe organic night foliage crown (SphereMesh smooth shading — zero faceted low-poly look!)
		var lobes: Array[Array] = [
			[Vector3(0.0, h + 1.15, 0.0), Vector3(2.1, 1.6, 2.1)],
			[Vector3(-0.95, h + 0.55, 0.55), Vector3(1.55, 1.25, 1.55)],
			[Vector3(0.90, h + 0.65, -0.50), Vector3(1.60, 1.30, 1.50)],
			[Vector3(0.35, h + 1.65, 0.45), Vector3(1.35, 1.10, 1.35)],
			[Vector3(-0.55, h + 0.45, -0.85), Vector3(1.40, 1.15, 1.45)],
		]
		for lb in lobes:
			var mi := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 1.0
			sph.height = 2.0
			sph.radial_segments = 14
			sph.rings = 8
			mi.mesh = sph
			mi.scale = lb[1]
			mi.position = lb[0]
			mi.material_override = foliage
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 155.0
			t.add_child(mi)


# ==============================================================================
# 5. BOUNDED ZERO-IDLE-CPU DESTRUCTIBLE STREET PROPS
# ==============================================================================
func _build_destructible_props() -> void:
	var props := Node3D.new()
	props.name = "ReferenceDestructibles"
	add_child(props)

	# Sidewalk safety bollards flanking crosswalk corners
	for bz in [-18.5, -20.5, -73.5, -75.5, -106.5, -108.5]:
		for sx in [-12.6, 12.6]:
			_spawn_destructible(props, DestructibleProp.PropType.BOLLARD, Vector3(sx, 0.28, bz), 0.0)

	# Roadside construction cones & caution barriers along shoulder zone (fun to clip in drifts!)
	for cz in [-36.0, -39.5, -43.0]:
		_spawn_destructible(props, DestructibleProp.PropType.TRAFFIC_CONE, Vector3(-11.4, 0.02, cz), 0.0)
	_spawn_destructible(props, DestructibleProp.PropType.ROAD_BARRIER, Vector3(-11.4, 0.02, -46.5), 0.15)
	_spawn_destructible(props, DestructibleProp.PropType.ROAD_BARRIER, Vector3(11.4, 0.02, -124.0), -0.12)
	for cz in [-127.5, -130.5]:
		_spawn_destructible(props, DestructibleProp.PropType.TRAFFIC_CONE, Vector3(11.4, 0.02, cz), 0.0)

	# Urban trash bins & street signs on sidewalks
	_spawn_destructible(props, DestructibleProp.PropType.TRASH_BIN, Vector3(-13.8, 0.28, -50.0), 0.0)
	_spawn_destructible(props, DestructibleProp.PropType.TRASH_BIN, Vector3(13.8, 0.28, -48.0), 0.0)
	_spawn_destructible(props, DestructibleProp.PropType.TRASH_BIN, Vector3(-13.8, 0.28, -132.0), 0.0)
	_spawn_destructible(props, DestructibleProp.PropType.STREET_SIGN, Vector3(13.2, 0.28, -21.5), PI)
	_spawn_destructible(props, DestructibleProp.PropType.STREET_SIGN, Vector3(-13.2, 0.28, -109.5), 0.0)


func _spawn_destructible(parent: Node3D, p_type: int, pos: Vector3, yaw: float) -> void:
	var dp := DestructibleProp.new()
	parent.add_child(dp)
	dp.setup(p_type, pos, yaw)


# ==============================================================================
# HELPERS
# ==============================================================================
func _add_building_sign(parent: Node3D, text: String, pos: Vector3, rot: Vector3, col: Color, fsize: int) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = fsize
	lbl.pixel_size = 0.0085
	lbl.modulate = col
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.02, 0.03, 0.06, 0.92)
	lbl.position = pos
	lbl.rotation = rot
	lbl.visibility_range_end = 180.0
	parent.add_child(lbl)


func _add_static_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, cast_sh: bool) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	col.shape = sh
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	parent.add_child(sb)


func _add_mesh_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, cast_sh: bool, vis_end: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	parent.add_child(mi)


func _add_mesh_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, vis_end: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	parent.add_child(mi)
