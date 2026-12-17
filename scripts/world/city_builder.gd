class_name CityBuilder
extends Node3D
## Logical, Road-Safe Open-World Neon Night Metropolis built from real 3D GLB assets.
## Features:
## - Strict mathematical road-clearance validation so ZERO buildings ever touch a road!
## - Real 3D modern towers, apartment complexes, commercial shops, cyberpunk streetlamps,
##   intersection traffic lights, rooftop antennas, industrial tanks, fences & trees.
## - Dynamic varied urban layout: Downtown High-Rise Core, Central Neon Park Plaza,
##   Midtown Avenues, Perimeter 4-Lane Highway, Enclosed Neon Tunnel, Industrial Refinery,
##   Multi-Level Parking Garage, Open Drift Plaza, Roadside Gas Stations & Pine-Lined
##   Mountain Touge Switchback Road!

var road_segments: Array[Dictionary] = []
var gas_stations: Array[Vector3] = []
var repair_workshops: Array[Dictionary] = []
var reverb_zones: Array[Dictionary] = []
var placed_buildings: Array[Dictionary] = [] # [{pos: Vector2, half_x: float, half_z: float, name: String}] for validation
var garage_showroom_pos: Vector3 = Vector3(0.0, -28.0, 0.0)
var player_default_spawn: Vector3 = Vector3(0.0, 0.65, 24.0)

var _glb_cache: Dictionary = {}
var _mat_cache: Dictionary = {}

const NEON_COLORS: Array[Color] = [
	Color(0.0, 0.94, 1.0),   # Cyan / Turquoise
	Color(1.0, 0.16, 0.64),  # Hot Pink
	Color(0.66, 0.22, 1.0),  # Neon Violet
	Color(0.20, 0.56, 1.0),  # Electric Blue
]

# Real 3D Asset Catalog with exact measured native sizes (width, height, depth) & min_y
const ASSET_DIR := "res://assets/models/city_3d/"

const BUILDING_SPECS: Dictionary = {
	"apartment_modern":     {"file": "apartment_modern.glb",     "size": Vector3(18.00, 19.50, 12.00), "min_y": 0.0},
	"tower_1_large":        {"file": "tower_1_large.glb",        "size": Vector3(7.99,  4.67,  2.74),  "min_y": 0.0},
	"tower_1_small":        {"file": "tower_1_small.glb",        "size": Vector3(3.75,  4.66,  2.74),  "min_y": 0.0},
	"tower_2_large":        {"file": "tower_2_large.glb",        "size": Vector3(5.72,  5.92,  2.22),  "min_y": 0.0},
	"tower_2_small":        {"file": "tower_2_small.glb",        "size": Vector3(3.58,  4.97,  2.49),  "min_y": 0.0},
	"tower_3_big":          {"file": "tower_3_big.glb",          "size": Vector3(4.71,  5.68,  4.39),  "min_y": 0.0},
	"tower_3_small":        {"file": "tower_3_small.glb",        "size": Vector3(3.05,  5.68,  4.40),  "min_y": 0.0},
	"tower_4":              {"file": "tower_4.glb",              "size": Vector3(4.64,  5.49,  3.86),  "min_y": 0.0},
	"block_6story":         {"file": "block_6story.glb",         "size": Vector3(2.16,  7.80,  2.50),  "min_y": 0.0},
	"block_4story_wide":    {"file": "block_4story_wide.glb",    "size": Vector3(6.83,  5.68,  2.70),  "min_y": 0.0},
	"block_4story_center":  {"file": "block_4story_center.glb",  "size": Vector3(2.42,  5.09,  2.53),  "min_y": 0.0},
	"block_4story":         {"file": "block_4story.glb",         "size": Vector3(2.42,  5.09,  2.53),  "min_y": 0.0},
	"block_3story_balcony": {"file": "block_3story_balcony.glb", "size": Vector3(2.16,  4.21,  2.51),  "min_y": 0.0},
	"block_2story_shop":    {"file": "block_2story_shop.glb",    "size": Vector3(2.15,  2.76,  2.15),  "min_y": 0.0},
	"block_2story_columns": {"file": "block_2story_columns.glb", "size": Vector3(2.16,  2.77,  2.49),  "min_y": 0.0},
}

const PROP_LIGHT_1 := ASSET_DIR + "cyber_light_1.glb"
const PROP_LIGHT_2 := ASSET_DIR + "cyber_light_2.glb"
const PROP_TRAFFIC_LIGHT := ASSET_DIR + "traffic_light_2.glb"
const PROP_ANTENNA_1 := ASSET_DIR + "cyber_antenna_1.glb"
const PROP_ANTENNA_2 := ASSET_DIR + "cyber_antenna_2.glb"
const PROP_TANKS := ASSET_DIR + "cyber_tanks.glb"
const PROP_FENCE := ASSET_DIR + "cyber_fence.glb"
const PROP_TREE := ASSET_DIR + "tree_1.glb"
const PROP_PINE := ASSET_DIR + "pine_1.glb"


func build_city() -> void:
	road_segments.clear()
	gas_stations.clear()
	repair_workshops.clear()
	reverb_zones.clear()
	placed_buildings.clear()

	# 1. Build entire road network FIRST so every subsequent district checks exact road clearance!
	_build_base_ground()
	_build_road_network()
	_build_mountain_touge_road()

	# 2. Build logically zoned, 100% road-safe urban districts from real 3D GLB assets
	_build_downtown_and_midtown()
	var ref_district := ReferenceDistrictBuilder.new()
	add_child(ref_district)
	ref_district.build_reference_district()
	_build_intersection_traffic_lights()
	_build_neon_tunnel()
	_build_industrial_district()
	_build_parking_garage()
	_build_drift_parking_lot()
	_build_gas_stations()
	_build_repair_workshops()
	_build_perimeter_boundary()
	_build_garage_showroom()


func get_nearest_workshop(world_pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := 1e9
	for w in repair_workshops:
		var wp: Vector3 = w["pos"]
		var d := world_pos.distance_to(wp)
		if d < best_dist:
			best_dist = d
			best = {
				"name": str(w["name"]),
				"pos": wp,
				"radius": float(w["radius"]),
				"dist": d,
			}
	return best


func get_reverb_zone_at(world_pos: Vector3) -> Dictionary:
	for z in reverb_zones:
		var box: AABB = z["aabb"]
		if box.has_point(world_pos):
			return z
	return {}


# ==============================================================================
# MATHEMATICAL ROAD CLEARANCE GUARD (Guarantees 0 buildings ever touch a road!)
# ==============================================================================
func is_footprint_clear_of_roads(center_xz: Vector2, half_extents_xz: Vector2, extra_margin: float = 3.5) -> bool:
	var radius := half_extents_xz.length() + extra_margin
	for seg in road_segments:
		var a: Vector2 = seg["start"]
		var b: Vector2 = seg["end"]
		var road_half_w: float = float(seg["width"]) * 0.5
		var dist := _point_to_segment_dist(center_xz, a, b)
		if dist < (road_half_w + radius):
			return false
	return true


static func _point_to_segment_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# ==============================================================================
# 3D GLB ASSET SPAWNING & NIGHT-NEON MATERIAL PASS
# ==============================================================================
func _load_glb(path: String) -> PackedScene:
	if not _glb_cache.has(path):
		_glb_cache[path] = load(path)
	return _glb_cache[path] as PackedScene


func _spawn_prop_glb(parent: Node3D, path: String, pos: Vector3, rot_y: float, scale_vec: Vector3, cast_shadows: bool = false, night_tint: Color = Color.WHITE) -> Node3D:
	var ps := _load_glb(path)
	if not ps:
		return null
	var wrap := Node3D.new()
	wrap.position = pos
	wrap.rotation.y = rot_y
	parent.add_child(wrap)

	var inst := ps.instantiate() as Node3D
	if inst:
		inst.scale = scale_vec
		_style_glb_meshes(inst, night_tint, cast_shadows, false, 210.0)
		wrap.add_child(inst)
	return wrap


func _spawn_3d_building(
	parent: Node3D,
	spec_key: String,
	pos: Vector3,
	rot_y: float,
	target_width: float,
	target_height: float,
	target_depth: float,
	neon_col: Color,
	add_neon_crown: bool = true,
	add_billboard: bool = false
) -> Node3D:
	var spec: Dictionary = BUILDING_SPECS[spec_key]
	var native_sz: Vector3 = spec["size"]

	# Compute exact rotated bounding footprint in world XZ to validate against roads!
	var rot_90 := absf(sin(rot_y)) > 0.707
	var world_w := target_depth if rot_90 else target_width
	var world_d := target_width if rot_90 else target_depth
	if not is_footprint_clear_of_roads(Vector2(pos.x, pos.z), Vector2(world_w * 0.5, world_d * 0.5), 2.8):
		return null

	var ps := _load_glb(ASSET_DIR + str(spec["file"]))
	if not ps:
		return null

	var wrap := Node3D.new()
	wrap.name = "Bldg_%s" % spec_key
	wrap.position = Vector3(pos.x, 0.08, pos.z) # Sits cleanly on raised sidewalk pad
	wrap.rotation.y = rot_y
	parent.add_child(wrap)

	var sx := target_width / maxf(0.1, native_sz.x)
	var sy := target_height / maxf(0.1, native_sz.y)
	var sz := target_depth / maxf(0.1, native_sz.z)

	var inst := ps.instantiate() as Node3D
	if inst:
		inst.scale = Vector3(sx, sy, sz)
		# Nocturnal architectural tint + glowing window highlights!
		_style_glb_meshes(inst, Color(0.52, 0.54, 0.72), true, true)
		wrap.add_child(inst)

	# Exact box collider matching real 3D building footprint
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(target_width * 0.96, target_height, target_depth * 0.96)
	col.shape = box
	col.position = Vector3(0.0, target_height * 0.5, 0.0)
	sb.add_child(col)
	wrap.add_child(sb)

	# Glowing Cyberpunk Neon Crown & Vertical Edge Accent matching building dimensions
	if add_neon_crown:
		var nmat := MaterialLibrary.get_neon_material(neon_col, 4.4)
		var crown := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(target_width + 0.35, 0.45, target_depth + 0.35)
		crown.mesh = cm
		crown.material_override = nmat
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crown.position = Vector3(0.0, target_height * 0.94, 0.0)
		wrap.add_child(crown)

		# Sleek vertical corner neon strip
		var vstrip := MeshInstance3D.new()
		var vm := BoxMesh.new()
		vm.size = Vector3(0.28, target_height * 0.72, 0.28)
		vstrip.mesh = vm
		vstrip.material_override = nmat
		vstrip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vstrip.position = Vector3(target_width * 0.50, target_height * 0.48, target_depth * 0.50)
		wrap.add_child(vstrip)

	# Real 3D Cyberpunk Rooftop Antenna on taller towers
	if target_height > 32.0:
		var ant_path := PROP_ANTENNA_1 if int(absf(pos.x + pos.z)) % 2 == 0 else PROP_ANTENNA_2
		_spawn_prop_glb(wrap, ant_path, Vector3(0.0, target_height, 0.0), rot_y, Vector3(4.5, 5.5, 4.5), false, Color(0.7, 0.75, 0.9))

	# Glowing Cyberpunk Billboard mounted cleanly on building facade
	if add_billboard:
		var bb := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(minf(12.5, target_width * 0.72), 6.2, 0.38)
		bb.mesh = bbm
		bb.material_override = MaterialLibrary.get_billboard_material(int(absf(pos.x * 0.1 + pos.z * 0.1)))
		bb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bb.position = Vector3(0.0, minf(12.5, target_height * 0.52), target_depth * 0.5 + 0.45)
		wrap.add_child(bb)

	placed_buildings.append({
		"pos": Vector2(pos.x, pos.z),
		"half_x": world_w * 0.5,
		"half_z": world_d * 0.5,
		"name": spec_key,
	})
	return wrap


func _style_glb_meshes(node: Node, night_tint: Color, cast_shadows: bool, glow_windows: bool, vis_range: float = 0.0) -> void:
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_range > 0.0:
			mi.visibility_range_end = vis_range
		if not mi.mesh or night_tint == Color.WHITE:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D:
				var mname := mat.resource_name.to_lower()
				var key := "glb_%d_%s_%s" % [mat.get_instance_id(), night_tint.to_html(false), str(glow_windows)]
				if not _mat_cache.has(key):
					var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					if glow_windows and ("window" in mname or "glass" in mname or "light" in mname or "sign" in mname or "lamp" in mname):
						# Warm amber & muted cool-blue Stylized Realism office windows (no blown-out cyan!)
						var win_col := Color(0.52, 0.78, 0.96) if (mat.get_instance_id() % 3 == 0) else Color(1.0, 0.76, 0.44)
						dup.albedo_color = win_col * 0.72
						dup.emission_enabled = true
						dup.emission = win_col
						dup.emission_energy_multiplier = 1.12
						dup.roughness = 0.14
						dup.metallic = 0.40
					else:
						dup.albedo_color = dup.albedo_color * night_tint
						dup.roughness = clampf(dup.roughness, 0.30, 0.85)
					_mat_cache[key] = dup
				mi.set_surface_override_material(s, _mat_cache[key])


# ==============================================================================
# BASE GROUND & ROAD NETWORK
# ==============================================================================
func _build_base_ground() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "CityGround"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1600.0, 2.0, 1600.0)
	col.shape = box
	col.position = Vector3(0.0, -1.0, 0.0)
	ground_body.add_child(col)

	# Visual base asphalt sits cleanly at y = -0.10 (115mm below road strips) -> ZERO Z-fighting!
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1600.0, 1600.0)
	mi.mesh = plane
	mi.position = Vector3(0.0, -0.10, 0.0)
	mi.material_override = MaterialLibrary.get_wet_asphalt_material(Vector3(140.0, 140.0, 1.0), false)
	ground_body.add_child(mi)
	add_child(ground_body)


func _build_road_network() -> void:
	var roads_node := Node3D.new()
	roads_node.name = "Roads"
	add_child(roads_node)

	# ZERO-OVERLAP ROAD GEOMETRY:
	# All roads sit on ONE unified plane (y = 0.015). E-W roads run continuously;
	# N-S visual road ribbons are cleanly split between E-W edges so NO two road meshes
	# EVER share the same pixels -> 100% eliminates intersection Z-fighting flicker!
	const ROAD_Y := 0.015

	# 1. Continuous E-W Roads (Outer Highway + Main Boulevards + Downtown Cross Streets)
	_add_road_strip(roads_node, Vector2(-374.0, -360.0), Vector2(374.0, -360.0), 28.0, true, ROAD_Y)
	_add_road_strip(roads_node, Vector2(-374.0, 360.0), Vector2(374.0, 360.0), 28.0, true, ROAD_Y)
	for z in [-180.0, 0.0, 180.0]:
		_add_road_strip(roads_node, Vector2(-346.0, z), Vector2(346.0, z), 24.0, true, ROAD_Y)
	for z in [-90.0, 90.0]:
		_add_road_strip(roads_node, Vector2(-168.0, z), Vector2(168.0, z), 16.0, false, ROAD_Y)

	# 2. Segmented N-S Roads (cut cleanly at every E-W road edge -> ZERO coplanar overlap!)
	# Register full logical N-S segments for minimap & building-clearance guard:
	road_segments.append({"start": Vector2(-360.0, -360.0), "end": Vector2(-360.0, 360.0), "width": 28.0, "major": true})
	road_segments.append({"start": Vector2(360.0, -360.0), "end": Vector2(360.0, 360.0), "width": 28.0, "major": true})
	for x in [-180.0, 0.0, 180.0]:
		road_segments.append({"start": Vector2(x, -360.0), "end": Vector2(x, 360.0), "width": 24.0, "major": true})
	for x in [-90.0, 90.0]:
		road_segments.append({"start": Vector2(x, -180.0), "end": Vector2(x, 180.0), "width": 16.0, "major": false})

	# Outer West & East Highway N-S ribbons between z = -346 and +346
	for x in [-360.0, 360.0]:
		_add_road_visual_only(roads_node, Vector2(x, -346.0), Vector2(x, -192.0), 28.0, ROAD_Y)
		_add_road_visual_only(roads_node, Vector2(x, -168.0), Vector2(x, -12.0), 28.0, ROAD_Y)
		_add_road_visual_only(roads_node, Vector2(x, 12.0), Vector2(x, 168.0), 28.0, ROAD_Y)
		_add_road_visual_only(roads_node, Vector2(x, 192.0), Vector2(x, 346.0), 28.0, ROAD_Y)
		# Clean highway corner connectors across z=-180, 0, 180 where E-W stops at +-346
		for z in [-180.0, 0.0, 180.0]:
			_add_road_visual_only(roads_node, Vector2(x, z - 12.0), Vector2(x, z + 12.0), 28.0, ROAD_Y)

	# Main N-S Boulevards (x = -180, 0, 180) split cleanly around z = -360, -180, -90, 0, 90, 180, 360
	var main_ns_spans: Array[Vector2] = [
		Vector2(-346.0, -192.0),
		Vector2(-168.0, -98.0),
		Vector2(-82.0, -12.0),
		Vector2(12.0, 82.0),
		Vector2(98.0, 168.0),
		Vector2(192.0, 346.0),
	]
	for x in [-180.0, 0.0, 180.0]:
		for sp in main_ns_spans:
			_add_road_visual_only(roads_node, Vector2(x, sp.x), Vector2(x, sp.y), 24.0, ROAD_Y)
		# On x = +-180, side streets stop at +-168, so fill the 16m spans at z = +-90 cleanly!
		if absf(x) > 10.0:
			_add_road_visual_only(roads_node, Vector2(x, -98.0), Vector2(x, -82.0), 24.0, ROAD_Y)
			_add_road_visual_only(roads_node, Vector2(x, 82.0), Vector2(x, 98.0), 24.0, ROAD_Y)

	# Side Streets (x = -90, 90) split cleanly around z = -180, -90, 0, 90, 180
	var side_ns_spans: Array[Vector2] = [
		Vector2(-168.0, -98.0),
		Vector2(-82.0, -12.0),
		Vector2(12.0, 82.0),
		Vector2(98.0, 168.0),
	]
	for x in [-90.0, 90.0]:
		for sp in side_ns_spans:
			_add_road_visual_only(roads_node, Vector2(x, sp.x), Vector2(x, sp.y), 16.0, ROAD_Y)

	# Highway Jersey Barriers with Neon Edge Strips
	_add_highway_rail(roads_node, Vector3(-376.0, 0.55, 0.0), Vector3(0.85, 1.15, 740.0), NEON_COLORS[0])
	_add_highway_rail(roads_node, Vector3(376.0, 0.55, 0.0), Vector3(0.85, 1.15, 740.0), NEON_COLORS[2])
	_add_highway_rail(roads_node, Vector3(0.0, 0.55, -376.0), Vector3(740.0, 1.15, 0.85), NEON_COLORS[1])
	_add_highway_rail(roads_node, Vector3(0.0, 0.55, 376.0), Vector3(740.0, 1.15, 0.85), NEON_COLORS[3])

	# Real 3D Streetlamps along main boulevards (leave Reference Avenue z=-162..-16 to ReferenceDistrictBuilder!)
	_place_streetlights_along(roads_node, Vector3(0.0, 0.0, -330.0), Vector3(0.0, 0.0, -172.0), 54.0, 13.6, 0)
	_place_streetlights_along(roads_node, Vector3(0.0, 0.0, 16.0), Vector3(0.0, 0.0, 330.0), 54.0, 13.6, 0)
	_place_streetlights_along(roads_node, Vector3(-330.0, 0.0, 0.0), Vector3(330.0, 0.0, 0.0), 54.0, 13.6, 1)
	_place_streetlights_along(roads_node, Vector3(-180.0, 0.0, -310.0), Vector3(-180.0, 0.0, 310.0), 72.0, 13.6, 2)
	_place_streetlights_along(roads_node, Vector3(180.0, 0.0, -310.0), Vector3(180.0, 0.0, 310.0), 72.0, 13.6, 3)
	_place_streetlights_along(roads_node, Vector3(-310.0, 0.0, -180.0), Vector3(310.0, 0.0, -180.0), 76.0, 13.6, 1)
	_place_streetlights_along(roads_node, Vector3(-310.0, 0.0, 180.0), Vector3(310.0, 0.0, 180.0), 76.0, 13.6, 0)

	# Highway Gantry Arch south of downtown (keep Reference Avenue clean & architectural!)
	_build_neon_arch(roads_node, Vector3(0.0, 0.0, 145.0), 26.0, 9.5, NEON_COLORS[0], NEON_COLORS[1])


func _add_road_strip(parent: Node3D, a: Vector2, b: Vector2, width: float, major: bool, y_off: float) -> void:
	road_segments.append({"start": a, "end": b, "width": width, "major": major})
	_add_road_visual_only(parent, a, b, width, y_off)


func _add_road_visual_only(parent: Node3D, a: Vector2, b: Vector2, width: float, y_off: float) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.5:
		return
	var mid := (a + b) * 0.5
	var angle := atan2(diff.x, diff.y)

	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)
	mi.mesh = plane
	mi.material_override = MaterialLibrary.get_road_strip_material(maxf(1.0, length / 18.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(mid.x, y_off, mid.y)
	mi.rotation.y = angle
	parent.add_child(mi)


func _add_highway_rail(parent: Node3D, pos: Vector3, size: Vector3, neon_col: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = MaterialLibrary.get_concrete_material(Color(0.45, 0.48, 0.58))
	body.add_child(mi)

	var strip := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(size.x + 0.08, 0.16, size.z + 0.08)
	strip.mesh = sbox
	strip.material_override = MaterialLibrary.get_neon_material(neon_col, 4.0)
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip.position = Vector3(0.0, size.y * 0.42, 0.0)
	body.add_child(strip)

	parent.add_child(body)


func _place_streetlights_along(parent: Node3D, start_pt: Vector3, end_pt: Vector3, spacing: float, offset_side: float, color_offset: int) -> void:
	var dir := end_pt - start_pt
	var dist := dir.length()
	var fwd := dir.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var steps := int(dist / spacing)

	for i in range(steps + 1):
		var base := start_pt + fwd * (float(i) * spacing)
		# Keep intersections & cross streets completely clear!
		if (absf(fmod(absf(base.x) + 45.0, 90.0) - 45.0) < 18.0) and (absf(fmod(absf(base.z) + 45.0, 90.0) - 45.0) < 18.0):
			continue
		var neon_col := NEON_COLORS[(i + color_offset) % NEON_COLORS.size()]
		var neon_mat := MaterialLibrary.get_neon_material(neon_col, 5.2)

		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			var pole_pos: Vector3 = base + right * (side * offset_side)
			var inward := -right * side
			var yaw := atan2(inward.x, inward.z)
			var lp := PROP_LIGHT_1 if (i % 2 == 0) else PROP_LIGHT_2
			# Real 3D Cyberpunk Streetlamp scaled to 9m tall
			_spawn_prop_glb(parent, lp, pole_pos, yaw, Vector3(3.1, 3.1, 3.1), false, Color(0.55, 0.60, 0.78))

			var lamp := MeshInstance3D.new()
			var lmesh := BoxMesh.new()
			lmesh.size = Vector3(0.42, 0.12, 1.55)
			lamp.mesh = lmesh
			lamp.material_override = neon_mat
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.position = pole_pos + Vector3(0.0, 8.75, 0.0) + inward * 1.65
			lamp.rotation.y = yaw
			parent.add_child(lamp)

		# Sparse strategic lights on main center avenue to maintain 60 FPS
		if i % 6 == 0 and absf(base.x) <= 20.0:
			var light := OmniLight3D.new()
			light.position = base + Vector3(0.0, 8.2, 0.0)
			light.light_color = neon_col.lerp(Color(0.88, 0.92, 1.0), 0.35)
			light.light_energy = 7.2
			light.omni_range = 34.0
			light.omni_attenuation = 1.25
			parent.add_child(light)


func _build_intersection_traffic_lights() -> void:
	# Real 3D cantilevered traffic lights positioned cleanly on sidewalk corners of major intersections!
	var tl_node := Node3D.new()
	tl_node.name = "TrafficLights"
	add_child(tl_node)

	for ix in [-180.0, 0.0, 180.0]:
		for iz in [-180.0, 0.0, 180.0]:
			_spawn_prop_glb(tl_node, PROP_TRAFFIC_LIGHT, Vector3(ix + 13.5, 0.08, iz + 13.5), -PI * 0.5, Vector3(6.2, 6.2, 6.2), false)
			_spawn_prop_glb(tl_node, PROP_TRAFFIC_LIGHT, Vector3(ix - 13.5, 0.08, iz - 13.5), PI * 0.5, Vector3(6.2, 6.2, 6.2), false)


func _build_neon_arch(parent: Node3D, pos: Vector3, span: float, height: float, col_a: Color, col_b: Color) -> void:
	var arch := Node3D.new()
	arch.position = pos
	parent.add_child(arch)

	var frame_mat := MaterialLibrary.get_concrete_material(Color(0.28, 0.30, 0.38))
	for sx in [-1.0, 1.0]:
		var pillar := _create_solid_box(arch, Vector3(1.1, height, 1.4), Vector3(sx * (span * 0.5), height * 0.5, 0), frame_mat)
		var strip := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.24, height - 0.6, 1.55)
		strip.mesh = sb
		strip.material_override = MaterialLibrary.get_neon_material(col_a, 5.2)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip.position = Vector3(-sx * 0.55, 0, 0)
		pillar.add_child(strip)

	_create_solid_box(arch, Vector3(span + 1.2, 1.4, 1.5), Vector3(0, height + 0.5, 0), frame_mat)
	var top_neon := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(span - 1.5, 0.36, 1.7)
	top_neon.mesh = tb
	top_neon.material_override = MaterialLibrary.get_neon_material(col_b, 5.5)
	top_neon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_neon.position = Vector3(0, height - 0.25, 0)
	arch.add_child(top_neon)

	var l := OmniLight3D.new()
	l.position = Vector3(0, height - 0.8, 0)
	l.light_color = col_a.lerp(col_b, 0.5)
	l.light_energy = 5.5
	l.omni_range = 34.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 95.0
	l.distance_fade_length = 35.0
	arch.add_child(l)


# ==============================================================================
# LOGICAL, DYNAMIC DOWNTOWN & MIDTOWN 3D CITY BLOCKS (100% REAL 3D ASSETS!)
# ==============================================================================
func _build_sidewalk_pad(parent: Node3D, center: Vector3, width: float, depth: float, accent_col: Color) -> void:
	# Raised concrete sidewalk block (top at y = 0.08, well above y = -0.10 ground!)
	var pad := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.18, depth)
	pad.mesh = box
	pad.material_override = MaterialLibrary.get_concrete_material(Color(0.36, 0.38, 0.48))
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.position = Vector3(center.x, -0.01, center.z)
	parent.add_child(pad)

	# 4 non-overlapping outer neon curb strips (ZERO shared top face with sidewalk -> ZERO Z-fighting!)
	var curb_mat := MaterialLibrary.get_neon_material(accent_col, 2.2)
	var half_w := width * 0.5 + 0.12
	var half_d := depth * 0.5 + 0.12
	for sz in [-1.0, 1.0]:
		var edge_x := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(width + 0.44, 0.08, 0.22)
		edge_x.mesh = bx
		edge_x.material_override = curb_mat
		edge_x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		edge_x.position = Vector3(center.x, 0.05, center.z + sz * half_d)
		parent.add_child(edge_x)
	for sx in [-1.0, 1.0]:
		var edge_z := MeshInstance3D.new()
		var bz := BoxMesh.new()
		bz.size = Vector3(0.22, 0.08, depth)
		edge_z.mesh = bz
		edge_z.material_override = curb_mat
		edge_z.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		edge_z.position = Vector3(center.x + sx * half_w, 0.05, center.z)
		parent.add_child(edge_z)


func _build_downtown_and_midtown() -> void:
	var city_node := Node3D.new()
	city_node.name = "City3DBuildings"
	add_child(city_node)

	var rng := RandomNumberGenerator.new()
	rng.seed = 2088

	# --------------------------------------------------------------------------
	# A. 16 DOWNTOWN INNER BLOCKS (strictly between roads at -180, -90, 0, 90, 180)
	# Each block interior is safely 62m x 62m (zero contact with 24m/16m avenues!)
	# --------------------------------------------------------------------------
	var block_centers: Array[float] = [-135.0, -45.0, 45.0, 135.0]
	var highrise_keys: Array[String] = ["tower_3_big", "tower_2_large", "tower_4", "block_6story", "tower_1_large"]
	var midrise_keys: Array[String] = ["apartment_modern", "block_4story_wide", "block_4story_center", "block_3story_balcony", "tower_2_small", "tower_3_small"]
	var shop_keys: Array[String] = ["block_2story_shop", "block_2story_columns", "tower_1_small"]

	var b_idx := 0
	for bx in block_centers:
		for bz in block_centers:
			b_idx += 1
			# Hand over the 4 flagship inner blocks along the starting avenue to ReferenceDistrictBuilder!
			if absf(bx) < 60.0 and (is_equal_approx(bz, -45.0) or is_equal_approx(bz, -135.0)):
				continue
			var col := NEON_COLORS[b_idx % NEON_COLORS.size()]
			var block_pos := Vector3(bx, 0.0, bz)
			_build_sidewalk_pad(city_node, block_pos, 60.0, 60.0, col)

			# DYNAMIC DISTRICT VARIETY:
			# Block (-45, -45) right beside Player Spawn = Open Illuminated Neon Central Plaza & Park!
			if is_equal_approx(bx, -45.0) and is_equal_approx(bz, -45.0):
				_build_central_neon_plaza(city_node, block_pos)
				continue

			# Block (45, -45) = Flagship Neon Shopping Promenade + Hero Glass Corner Tower!
			if is_equal_approx(bx, 45.0) and is_equal_approx(bz, -45.0):
				_spawn_3d_building(city_node, "tower_3_big", block_pos + Vector3(12.0, 0.0, -10.0), PI, 24.0, 62.0, 22.0, NEON_COLORS[0], true, true)
				_spawn_3d_building(city_node, "block_4story_wide", block_pos + Vector3(-11.0, 0.0, 13.0), 0.0, 24.0, 22.0, 14.0, NEON_COLORS[1], true, false)
				_spawn_3d_building(city_node, "block_2story_columns", block_pos + Vector3(-14.0, 0.0, -14.0), PI * 0.5, 14.0, 14.0, 14.0, NEON_COLORS[2], true, false)
				_spawn_prop_glb(city_node, PROP_TREE, block_pos + Vector3(16.0, 0.08, 16.0), 0.4, Vector3(3.4, 3.8, 3.4), false, Color(0.55, 0.72, 0.85))
				continue

			# Varied Organic 3D Block Layouts (3 distinct architectural archetypes so no 2 blocks look identical!)
			var dist_center := Vector2(bx, bz).length()
			var archetype := b_idx % 3
			var face_center_z := 0.0 if bz < 0.0 else PI

			if archetype == 0:
				# Archetype 0: Monumental Corner High-Rise + Modern Apartment + Street Tree Courtyard
				var k1 := highrise_keys[b_idx % highrise_keys.size()]
				var h1 := rng.randf_range(54.0, 86.0) if dist_center < 130.0 else rng.randf_range(38.0, 56.0)
				_spawn_3d_building(city_node, k1, block_pos + Vector3(-12.0, 0.0, -11.0), face_center_z, 22.0, h1, 20.0, col, true, true)
				_spawn_3d_building(city_node, "apartment_modern", block_pos + Vector3(11.0, 0.0, 12.0), face_center_z + PI * 0.5, 18.0, 24.0, 14.0, NEON_COLORS[(b_idx + 1) % 4], true, false)
				_spawn_3d_building(city_node, shop_keys[b_idx % shop_keys.size()], block_pos + Vector3(14.0, 0.0, -14.0), face_center_z, 14.0, 15.0, 14.0, NEON_COLORS[(b_idx + 2) % 4], false, false)
				_spawn_prop_glb(city_node, PROP_TREE, block_pos + Vector3(-16.0, 0.08, 16.0), rng.randf() * TAU, Vector3(3.2, 3.6, 3.2), false, Color(0.50, 0.72, 0.84))

			elif archetype == 1:
				# Archetype 1: Twin Stepped Downtown Towers + Commercial Row
				var k1 := highrise_keys[(b_idx + 2) % highrise_keys.size()]
				var k2 := midrise_keys[b_idx % midrise_keys.size()]
				var h1 := rng.randf_range(48.0, 78.0) if dist_center < 130.0 else rng.randf_range(34.0, 52.0)
				_spawn_3d_building(city_node, k1, block_pos + Vector3(11.0, 0.0, -11.0), face_center_z, 21.0, h1, 20.0, col, true, true)
				_spawn_3d_building(city_node, k2, block_pos + Vector3(-12.0, 0.0, 10.0), face_center_z + PI, 21.0, rng.randf_range(26.0, 42.0), 18.0, NEON_COLORS[(b_idx + 2) % 4], true, false)
				_spawn_prop_glb(city_node, PROP_TREE, block_pos + Vector3(16.0, 0.08, 16.0), rng.randf() * TAU, Vector3(3.0, 3.4, 3.0), false, Color(0.52, 0.70, 0.85))
				_spawn_prop_glb(city_node, PROP_TREE, block_pos + Vector3(-16.0, 0.08, -16.0), rng.randf() * TAU, Vector3(3.0, 3.4, 3.0), false, Color(0.52, 0.70, 0.85))

			else:
				# Archetype 2: Wide Urban Shopping & Apartment Boulevard Block
				_spawn_3d_building(city_node, "block_4story_wide", block_pos + Vector3(0.0, 0.0, -14.0), face_center_z, 34.0, 26.0, 15.0, col, true, true)
				_spawn_3d_building(city_node, "block_6story", block_pos + Vector3(-13.0, 0.0, 12.0), face_center_z + PI, 18.0, rng.randf_range(42.0, 64.0), 18.0, NEON_COLORS[(b_idx + 1) % 4], true, false)
				_spawn_3d_building(city_node, "block_3story_balcony", block_pos + Vector3(13.0, 0.0, 12.0), face_center_z + PI, 16.0, 22.0, 16.0, NEON_COLORS[(b_idx + 3) % 4], false, false)

	# --------------------------------------------------------------------------
	# B. OUTER MIDTOWN REAL 3D BLOCKS — STRICTLY INSIDE SAFE QUADRANTS BETWEEN
	#    180m AVENUES AND 360m HIGHWAY! (NEVER ON x=0, x=±180, z=0, z=±180!)
	# --------------------------------------------------------------------------
	var safe_midtown_blocks: Array[Vector2] = [
		# West Midtown (x = -270, between z=-180..0 and z=0..180)
		Vector2(-270.0, -90.0), Vector2(-270.0, 90.0),
		# East Midtown South (x = 270, between z=0..180 and z=180..360)
		Vector2(270.0, 90.0), Vector2(270.0, 270.0),
		# North Midtown (z = -270, strictly left/right of x=0!)
		Vector2(-90.0, -270.0), Vector2(90.0, -270.0),
		# South Midtown (z = 270, strictly left/right of x=0!)
		Vector2(-90.0, 270.0), Vector2(90.0, 270.0),
	]
	for i in range(safe_midtown_blocks.size()):
		var c := safe_midtown_blocks[i]
		var bp := Vector3(c.x, 0.0, c.y)
		var col := NEON_COLORS[(i + 1) % NEON_COLORS.size()]
		_build_sidewalk_pad(city_node, bp, 118.0, 118.0, col)

		# Logical suburban/midtown campus of 4 varied 3D buildings per large block!
		var rot_base := float(i % 4) * PI * 0.5
		_spawn_3d_building(city_node, highrise_keys[i % highrise_keys.size()], bp + Vector3(-26.0, 0.0, -24.0), rot_base, 28.0, rng.randf_range(44.0, 72.0), 24.0, col, true, true)
		_spawn_3d_building(city_node, "apartment_modern", bp + Vector3(26.0, 0.0, -24.0), rot_base + PI * 0.5, 24.0, 28.0, 18.0, NEON_COLORS[(i + 2) % 4], true, false)
		_spawn_3d_building(city_node, "block_4story_wide", bp + Vector3(-22.0, 0.0, 26.0), rot_base + PI, 34.0, 24.0, 16.0, NEON_COLORS[(i + 3) % 4], true, false)
		_spawn_3d_building(city_node, midrise_keys[(i + 2) % midrise_keys.size()], bp + Vector3(26.0, 0.0, 24.0), rot_base, 22.0, 32.0, 20.0, col, true, false)

		# Trees lining midtown courtyard center
		for tx in [-6.0, 6.0]:
			_spawn_prop_glb(city_node, PROP_TREE, bp + Vector3(tx, 0.08, 0.0), rng.randf() * TAU, Vector3(3.6, 4.0, 3.6), false, Color(0.52, 0.72, 0.85))


func _build_central_neon_plaza(parent: Node3D, center: Vector3) -> void:
	# Iconic open-air Cyberpunk Neon Monument Plaza right next to the player spawn!
	var plaza_mat := MaterialLibrary.get_neon_material(NEON_COLORS[0], 4.6)
	var pink_mat := MaterialLibrary.get_neon_material(NEON_COLORS[1], 4.6)

	# Glowing central holographic ring sculpture
	var base := _create_solid_box(parent, Vector3(12.0, 1.4, 12.0), center + Vector3(0.0, 0.7, 0.0), MaterialLibrary.get_concrete_material(Color(0.32, 0.34, 0.44)))
	for i in range(4):
		var ang := float(i) * PI * 0.5
		var ob := MeshInstance3D.new()
		var om := BoxMesh.new()
		om.size = Vector3(1.2, 14.0, 1.2)
		ob.mesh = om
		ob.material_override = plaza_mat if (i % 2 == 0) else pink_mat
		ob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ob.position = Vector3(cos(ang) * 4.5, 7.5, sin(ang) * 4.5)
		base.add_child(ob)

	# Surrounding trees & low boutique 3D shops framing the plaza
	for corner in [Vector3(-20, 0, -20), Vector3(20, 0, -20), Vector3(-20, 0, 20), Vector3(20, 0, 20)]:
		_spawn_prop_glb(parent, PROP_TREE, center + corner, corner.x, Vector3(3.8, 4.2, 3.8), false, Color(0.48, 0.74, 0.86))

	var pl := OmniLight3D.new()
	pl.position = center + Vector3(0.0, 10.0, 0.0)
	pl.light_color = NEON_COLORS[0].lerp(NEON_COLORS[1], 0.45)
	pl.light_energy = 8.5
	pl.omni_range = 42.0
	parent.add_child(pl)


# ==============================================================================
# NEON TUNNEL, INDUSTRIAL REFINERY, PARKING GARAGE, DRIFT PLAZA, GAS STATIONS
# ==============================================================================
func _build_neon_tunnel() -> void:
	var tunnel := Node3D.new()
	tunnel.name = "NeonTunnel"
	add_child(tunnel)

	var wall_mat := MaterialLibrary.get_concrete_material(Color(0.32, 0.34, 0.44))
	var length := 260.0
	var width := 30.0
	var height := 9.2
	var center := Vector3(0.0, 0.0, 360.0)
	reverb_zones.append({
		"aabb": AABB(center - Vector3(length * 0.5 + 4.0, 2.0, width * 0.5 + 1.0), Vector3(length + 8.0, height + 3.0, width + 2.0)),
		"wet": 0.58,
		"room_size": 0.88,
		"damping": 0.24,
	})

	_create_solid_box(tunnel, Vector3(length, height, 1.5), center + Vector3(0, height * 0.5, -width * 0.5), wall_mat)
	_create_solid_box(tunnel, Vector3(length, height, 1.5), center + Vector3(0, height * 0.5, width * 0.5), wall_mat)
	_create_solid_box(tunnel, Vector3(length, 1.5, width + 1.5), center + Vector3(0, height + 0.5, 0), wall_mat)

	for i in range(13):
		var tx := -120.0 + float(i) * 20.0
		var col := NEON_COLORS[0] if (i % 2 == 0) else NEON_COLORS[2]
		var nmat := MaterialLibrary.get_neon_material(col, 5.4)

		var top_bar := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(0.55, 0.34, width - 2.0)
		top_bar.mesh = tb
		top_bar.material_override = nmat
		top_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		top_bar.position = center + Vector3(tx, height - 0.35, 0)
		tunnel.add_child(top_bar)

		for sz in [-1.0, 1.0]:
			var side_bar := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.45, height - 1.5, 0.25)
			side_bar.mesh = sb
			side_bar.material_override = nmat
			side_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			side_bar.position = center + Vector3(tx, height * 0.5, sz * (width * 0.5 - 0.9))
			tunnel.add_child(side_bar)

		if i % 4 == 0:
			var tl := OmniLight3D.new()
			tl.position = center + Vector3(tx, height - 1.2, 0)
			tl.light_color = col
			tl.light_energy = 8.5
			tl.omni_range = 34.0
			tunnel.add_child(tl)


func _build_industrial_district() -> void:
	# South-West Industrial & Cyberpunk Refinery District (strictly inside x:-335..-205, z:205..335!)
	var ind := Node3D.new()
	ind.name = "IndustrialDistrict"
	add_child(ind)

	var steel_mat := MaterialLibrary.get_industrial_metal_material(Color(0.54, 0.58, 0.70))
	var neon_cyan := MaterialLibrary.get_neon_material(NEON_COLORS[0], 4.2)

	# PBR Corrugated Steel Logistics Warehouses
	for wh_pos in [Vector3(-285.0, 0.0, 240.0), Vector3(-285.0, 0.0, 302.0)]:
		_create_solid_box(ind, Vector3(44.0, 14.0, 24.0), wh_pos + Vector3(0.0, 7.0, 0.0), steel_mat)
		var trim := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(44.4, 0.45, 24.4)
		trim.mesh = tm
		trim.material_override = neon_cyan
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trim.position = wh_pos + Vector3(0.0, 13.4, 0.0)
		ind.add_child(trim)

	# Real 3D Cyberpunk Refinery Tank Complexes!
	_spawn_prop_glb(ind, PROP_TANKS, Vector3(-232.0, 11.2, 242.0), 0.0, Vector3(2.5, 2.5, 2.5), true)
	_spawn_prop_glb(ind, PROP_TANKS, Vector3(-232.0, 11.2, 298.0), PI * 0.5, Vector3(2.5, 2.5, 2.5), true)
	# Colliders around refinery tanks
	_create_solid_box(ind, Vector3(16.0, 16.0, 16.0), Vector3(-232.0, 8.0, 242.0), null)
	_create_solid_box(ind, Vector3(16.0, 16.0, 16.0), Vector3(-232.0, 8.0, 298.0), null)

	# Cyberpunk Industrial Perimeter Fences along eastern edge
	for fz in range(215, 325, 10):
		_spawn_prop_glb(ind, PROP_FENCE, Vector3(-206.0, 0.0, float(fz)), PI * 0.5, Vector3(5.0, 2.8, 5.0), false)

	# Quarter-Mile Drag Strip Neon Gantries on West Highway (x = -360)
	_build_neon_arch(ind, Vector3(-360.0, 0.0, 280.0), 30.0, 8.5, Color(0.24, 1.0, 0.14), NEON_COLORS[0])
	_build_neon_arch(ind, Vector3(-360.0, 0.0, -220.0), 30.0, 8.5, NEON_COLORS[1], Color(0.24, 1.0, 0.14))


func _build_parking_garage() -> void:
	# Strictly inside East Midtown North block (x: 205..335, z: -155..-25) — ZERO road overlap!
	var pg := Node3D.new()
	pg.name = "ParkingGarage"
	add_child(pg)

	var conc := MaterialLibrary.get_concrete_material(Color(0.50, 0.52, 0.60))
	var center := Vector3(268.0, 0.0, -95.0)
	reverb_zones.append({
		"aabb": AABB(center - Vector3(33.0, 1.0, 35.0), Vector3(66.0, 6.4, 70.0)),
		"wet": 0.44,
		"room_size": 0.74,
		"damping": 0.34,
	})

	_create_solid_box(pg, Vector3(64.0, 0.8, 68.0), center + Vector3(0.0, 5.6, 0.0), conc)

	for px in [-28.0, 0.0, 28.0]:
		for pz in [-30.0, 0.0, 30.0]:
			_create_solid_box(pg, Vector3(1.6, 5.4, 1.6), center + Vector3(px, 2.7, pz), conc)

	# Smooth South Access Ramp (ends at z = -27, well north of z = 0 road!)
	var ramp := StaticBody3D.new()
	ramp.position = center + Vector3(-16.0, 2.95, 50.0)
	ramp.rotation_degrees.x = 9.5
	var rcol := CollisionShape3D.new()
	var rshape := BoxShape3D.new()
	rshape.size = Vector3(14.0, 0.6, 35.0)
	rcol.shape = rshape
	ramp.add_child(rcol)
	var rmi := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = rshape.size
	rmi.mesh = rbox
	rmi.material_override = MaterialLibrary.get_road_strip_material(3.0)
	ramp.add_child(rmi)
	pg.add_child(ramp)

	var neon_pink := MaterialLibrary.get_neon_material(NEON_COLORS[1], 4.6)
	var neon_cyan := MaterialLibrary.get_neon_material(NEON_COLORS[0], 4.6)
	for z_off in [-18.0, 0.0, 18.0]:
		var tube := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(44.0, 0.16, 0.35)
		tube.mesh = tb
		tube.material_override = neon_cyan
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tube.position = center + Vector3(0.0, 5.1, z_off)
		pg.add_child(tube)

	_create_solid_box(pg, Vector3(64.0, 1.1, 0.7), center + Vector3(0.0, 6.5, -33.8), conc)
	_create_solid_box(pg, Vector3(0.7, 1.1, 68.0), center + Vector3(31.8, 6.5, 0.0), conc)
	_create_solid_box(pg, Vector3(0.7, 1.1, 68.0), center + Vector3(-31.8, 6.5, 0.0), conc)

	var top_strip := MeshInstance3D.new()
	var tsm := BoxMesh.new()
	tsm.size = Vector3(64.4, 0.26, 0.9)
	top_strip.mesh = tsm
	top_strip.material_override = neon_pink
	top_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_strip.position = center + Vector3(0.0, 7.15, -33.8)
	pg.add_child(top_strip)

	var ug_light := OmniLight3D.new()
	ug_light.position = center + Vector3(0.0, 4.4, 0.0)
	ug_light.light_color = NEON_COLORS[0]
	ug_light.light_energy = 9.0
	ug_light.omni_range = 44.0
	pg.add_child(ug_light)


func _build_drift_parking_lot() -> void:
	# Strictly inside North-West Quadrant (x: -335..-205, z: -335..-205)
	var lot := Node3D.new()
	lot.name = "DriftParkingLot"
	add_child(lot)

	var center := Vector3(-270.0, 0.028, -265.0)
	var pad := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(128.0, 128.0)
	pad.mesh = pm
	pad.material_override = MaterialLibrary.get_wet_asphalt_material(Vector3(14.0, 14.0, 1.0), false)
	pad.position = center
	lot.add_child(pad)

	var ring_mat := MaterialLibrary.get_neon_material(NEON_COLORS[1], 4.8)
	for i in range(16):
		var ang := (TAU / 16.0) * float(i)
		var b := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.22
		bm.bottom_radius = 0.26
		bm.height = 0.85
		b.mesh = bm
		b.material_override = ring_mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.position = center + Vector3(cos(ang) * 18.0, 0.42, sin(ang) * 18.0)
		lot.add_child(b)

	var l := OmniLight3D.new()
	l.position = center + Vector3(0.0, 15.0, 0.0)
	l.light_color = NEON_COLORS[1].lerp(Color.WHITE, 0.3)
	l.light_energy = 10.5
	l.omni_range = 75.0
	lot.add_child(l)


func _build_gas_stations() -> void:
	# Placed safely in roadside pull-in bays BESIDE main avenues (never obstructing traffic!)
	var stations_node := Node3D.new()
	stations_node.name = "GasStations"
	add_child(stations_node)

	var spots: Array[Vector3] = [
		Vector3(208.0, 0.0, 140.0),
		Vector3(-208.0, 0.0, -140.0),
		Vector3(28.0, 0.0, -330.0),
	]
	var conc := MaterialLibrary.get_concrete_material(Color(0.45, 0.48, 0.58))

	for i in range(spots.size()):
		var pos := spots[i]
		gas_stations.append(pos)
		var col := NEON_COLORS[0] if (i % 2 == 0) else NEON_COLORS[1]
		var nmat := MaterialLibrary.get_neon_material(col, 5.2)

		_create_solid_box(stations_node, Vector3(16.0, 0.7, 14.0), pos + Vector3(0.0, 5.2, 0.0), conc)
		var rim := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(16.4, 0.34, 14.4)
		rim.mesh = rm
		rim.material_override = nmat
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim.position = pos + Vector3(0.0, 5.2, 0.0)
		stations_node.add_child(rim)

		for sx in [-6.8, 6.8]:
			for sz in [-5.8, 5.8]:
				_create_solid_box(stations_node, Vector3(0.65, 5.2, 0.65), pos + Vector3(sx, 2.6, sz), conc)

		var gl := OmniLight3D.new()
		gl.position = pos + Vector3(0.0, 4.4, 0.0)
		gl.light_color = col.lerp(Color.WHITE, 0.25)
		gl.light_energy = 9.5
		gl.omni_range = 32.0
		stations_node.add_child(gl)


func _build_repair_workshops() -> void:
	# 1. Register flagship Drive-In Workshop already built on Midnight Reference Avenue
	repair_workshops.append({
		"name": "KUROGANE REPAIR 24H (MIDNIGHT AVE)",
		"pos": Vector3(18.5, 0.0, -44.0),
		"radius": 10.5,
	})

	# 2. Build 2 additional illuminated Drive-In Repair Bays across the open world
	var ws_root := Node3D.new()
	ws_root.name = "RepairWorkshops"
	add_child(ws_root)

	var extra_specs: Array[Dictionary] = [
		{"name": "MIDTOWN SERVICE & BODYSHOP", "pos": Vector3(154.0, 0.0, 140.0), "rot_y": PI * 0.5},
		{"name": "WEST INDUSTRIAL REPAIR BAY", "pos": Vector3(-206.0, 0.0, 218.0), "rot_y": -PI * 0.5},
	]
	var dark_steel := StandardMaterial3D.new()
	dark_steel.albedo_color = Color(0.11, 0.13, 0.17)
	dark_steel.metallic = 0.78
	dark_steel.roughness = 0.32
	var conc := MaterialLibrary.get_concrete_material(Color(0.32, 0.35, 0.42))
	var emerald_neon := MaterialLibrary.get_neon_material(Color(0.08, 1.0, 0.58), 4.6)
	var warm_tube := MaterialLibrary.get_neon_material(Color(0.95, 1.0, 0.94), 3.6)

	for spec in extra_specs:
		var wp: Vector3 = spec["pos"]
		var rot_y: float = float(spec["rot_y"])
		repair_workshops.append({
			"name": str(spec["name"]),
			"pos": wp,
			"radius": 10.5,
		})

		var bay := Node3D.new()
		bay.position = wp
		bay.rotation.y = rot_y
		ws_root.add_child(bay)

		# Clean drive-in concrete pad & open steel canopy
		var pad := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(11.0, 0.08, 12.5)
		pad.mesh = pm
		pad.material_override = conc
		pad.position = Vector3(0.0, 0.04, 0.0)
		bay.add_child(pad)

		# Open roof canopy + 4 corner steel pillars + rear service wall
		_create_solid_box(bay, Vector3(11.4, 0.55, 12.6), Vector3(0.0, 5.1, 0.0), dark_steel)
		_create_solid_box(bay, Vector3(11.0, 5.0, 0.65), Vector3(0.0, 2.5, -6.0), conc)
		for sx in [-5.1, 5.1]:
			for sz in [-5.6, 5.6]:
				_create_solid_box(bay, Vector3(0.45, 5.0, 0.45), Vector3(sx, 2.5, sz), dark_steel)

		# Glowing emerald fascia strip & floor guide strips
		var fascia := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(11.6, 0.28, 12.8)
		fascia.mesh = fm
		fascia.material_override = emerald_neon
		fascia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fascia.position = Vector3(0.0, 5.15, 0.0)
		bay.add_child(fascia)

		for gx in [-2.5, 2.5]:
			var guide := MeshInstance3D.new()
			var gm := BoxMesh.new()
			gm.size = Vector3(0.18, 0.03, 9.2)
			guide.mesh = gm
			guide.material_override = emerald_neon
			guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			guide.position = Vector3(gx, 0.09, 0.3)
			bay.add_child(guide)

		var ceiling_tube := MeshInstance3D.new()
		var ctm := BoxMesh.new()
		ctm.size = Vector3(6.8, 0.14, 0.35)
		ceiling_tube.mesh = ctm
		ceiling_tube.material_override = warm_tube
		ceiling_tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ceiling_tube.position = Vector3(0.0, 4.72, 0.0)
		bay.add_child(ceiling_tube)

		var sign_lbl := Label3D.new()
		sign_lbl.text = "WERKSTATT  |  REPAIR 24H"
		sign_lbl.font_size = 76
		sign_lbl.pixel_size = 0.011
		sign_lbl.modulate = Color(0.20, 1.0, 0.65)
		sign_lbl.outline_size = 10
		sign_lbl.outline_modulate = Color(0.02, 0.14, 0.09)
		sign_lbl.position = Vector3(0.0, 5.85, 6.45)
		bay.add_child(sign_lbl)

		var bl := OmniLight3D.new()
		bl.position = Vector3(0.0, 4.2, 0.5)
		bl.light_color = Color(0.58, 1.0, 0.80)
		bl.light_energy = 9.0
		bl.omni_range = 24.0
		bay.add_child(bl)


func _build_mountain_touge_road() -> void:
	var mtn := Node3D.new()
	mtn.name = "MountainTougeRoad"
	add_child(mtn)

	var waypoints: Array[Vector3] = [
		Vector3(240.0, 0.0, -360.0),
		Vector3(310.0, 3.2, -410.0),
		Vector3(390.0, 8.0, -455.0),
		Vector3(475.0, 14.0, -470.0),
		Vector3(525.0, 18.0, -425.0),
		Vector3(510.0, 15.0, -345.0),
		Vector3(450.0, 10.0, -295.0),
		Vector3(405.0, 5.0, -255.0),
		Vector3(360.0, 0.0, -225.0),
	]

	var rock_mat := MaterialLibrary.get_concrete_material(Color(0.24, 0.22, 0.34))
	var road_mat := MaterialLibrary.get_road_strip_material(4.0)
	var chevron_mat := MaterialLibrary.get_neon_material(Color(1.0, 0.28, 0.72), 5.0)

	var peak := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 18.0
	cone.bottom_radius = 125.0
	cone.height = 98.0
	cone.radial_segments = 16
	peak.mesh = cone
	peak.material_override = rock_mat
	peak.position = Vector3(560.0, 48.0, -520.0)
	mtn.add_child(peak)

	# Pine forest lining the scenic mountain switchbacks!
	var pine_spots: Array[Vector3] = [
		Vector3(285, 0, -435), Vector3(355, 0, -485), Vector3(435, 0, -505),
		Vector3(545, 0, -455), Vector3(545, 0, -370), Vector3(475, 0, -265),
		Vector3(425, 0, -225), Vector3(310, 0, -325), Vector3(415, 0, -380),
	]
	for ps_pos in pine_spots:
		_spawn_prop_glb(mtn, PROP_PINE, ps_pos, ps_pos.x * 0.1, Vector3(4.5, 5.8, 4.5), false, Color(0.42, 0.62, 0.74))

	for i in range(waypoints.size() - 1):
		var a := waypoints[i]
		var b := waypoints[i + 1]
		road_segments.append({"start": Vector2(a.x, a.z), "end": Vector2(b.x, b.z), "width": 16.0, "major": false})

		var mid := (a + b) * 0.5
		var diff := b - a
		var length := diff.length() + 4.5
		var seg := StaticBody3D.new()
		seg.position = mid + Vector3(0.0, -0.35, 0.0)
		seg.look_at_from_position(seg.position, b + Vector3(0.0, -0.35, 0.0), Vector3.UP)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(16.5, 0.8, length)
		col.shape = shape
		seg.add_child(col)

		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = shape.size
		mi.mesh = box
		mi.material_override = road_mat
		seg.add_child(mi)

		if mid.y > 1.5:
			var sup := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(4.0, mid.y, 4.0)
			sup.mesh = sm
			sup.material_override = rock_mat
			sup.position = Vector3(0.0, -mid.y * 0.5 - 0.3, 0.0)
			seg.add_child(sup)

		var sign_mi := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.32, 1.4, 3.6)
		sign_mi.mesh = sbox
		sign_mi.material_override = chevron_mat
		sign_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_mi.position = Vector3(8.4, 1.15, 0.0)
		seg.add_child(sign_mi)

		if i % 3 == 0:
			var tl := OmniLight3D.new()
			tl.position = Vector3(0.0, 5.5, 0.0)
			tl.light_color = NEON_COLORS[i % NEON_COLORS.size()]
			tl.light_energy = 6.5
			tl.omni_range = 30.0
			seg.add_child(tl)

		mtn.add_child(seg)


func _build_perimeter_boundary() -> void:
	var bounds := Node3D.new()
	bounds.name = "WorldBoundary"
	add_child(bounds)
	var specs: Array[Array] = [
		[Vector3(0, 10, -590), Vector3(1200, 24, 4)],
		[Vector3(0, 10, 590), Vector3(1200, 24, 4)],
		[Vector3(-590, 10, 0), Vector3(4, 24, 1200)],
		[Vector3(590, 10, 0), Vector3(4, 24, 1200)],
	]
	for sp in specs:
		var sb := StaticBody3D.new()
		sb.position = sp[0]
		var col := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = sp[1]
		col.shape = b
		sb.add_child(col)
		bounds.add_child(sb)


func _build_garage_showroom() -> void:
	var grg := Node3D.new()
	grg.name = "UndergroundGarageShowroom"
	grg.position = garage_showroom_pos
	add_child(grg)
	reverb_zones.append({
		"aabb": AABB(garage_showroom_pos - Vector3(14.0, 2.0, 14.0), Vector3(28.0, 10.0, 28.0)),
		"wet": 0.34,
		"room_size": 0.62,
		"damping": 0.42,
	})

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.11, 0.12, 0.16)
	floor_mat.metallic = 0.25
	floor_mat.roughness = 0.08
	floor_mat.clearcoat_enabled = true
	floor_mat.clearcoat = 0.96

	var wall_mat := MaterialLibrary.get_concrete_material(Color(0.35, 0.37, 0.46))

	_create_solid_box(grg, Vector3(26.0, 1.0, 26.0), Vector3(0.0, -0.5, 0.0), floor_mat)
	_create_solid_box(grg, Vector3(26.0, 1.0, 26.0), Vector3(0.0, 7.2, 0.0), wall_mat)
	_create_solid_box(grg, Vector3(26.0, 8.0, 1.0), Vector3(0.0, 3.6, -13.0), wall_mat)
	_create_solid_box(grg, Vector3(26.0, 8.0, 1.0), Vector3(0.0, 3.6, 13.0), wall_mat)
	_create_solid_box(grg, Vector3(1.0, 8.0, 26.0), Vector3(-13.0, 3.6, 0.0), wall_mat)
	_create_solid_box(grg, Vector3(1.0, 8.0, 26.0), Vector3(13.0, 3.6, 0.0), wall_mat)

	var ring_neon := MaterialLibrary.get_neon_material(NEON_COLORS[2], 4.2)
	var cyan_neon := MaterialLibrary.get_neon_material(NEON_COLORS[0], 4.6)
	var pink_neon := MaterialLibrary.get_neon_material(NEON_COLORS[1], 4.6)

	for i in range(24):
		var a := (TAU / 24.0) * float(i)
		var seg := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.82, 0.05, 0.16)
		seg.mesh = sm
		seg.material_override = ring_neon
		seg.position = Vector3(cos(a) * 3.6, 0.03, sin(a) * 3.6)
		seg.rotation.y = -a + PI * 0.5
		grg.add_child(seg)

	for sx in [-3.5, 0.0, 3.5]:
		var tube := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.24, 0.14, 14.0)
		tube.mesh = tm
		tube.material_override = cyan_neon if sx <= 0.0 else pink_neon
		tube.position = Vector3(sx, 6.4, 0.0)
		grg.add_child(tube)

	var key_light := OmniLight3D.new()
	key_light.position = Vector3(0.0, 5.4, 0.0)
	key_light.light_color = Color(1.0, 0.98, 1.0)
	key_light.light_energy = 11.5
	key_light.omni_range = 28.0
	grg.add_child(key_light)

	var rim_l := OmniLight3D.new()
	rim_l.position = Vector3(-6.2, 2.8, -5.0)
	rim_l.light_color = NEON_COLORS[0]
	rim_l.light_energy = 7.5
	rim_l.omni_range = 20.0
	grg.add_child(rim_l)

	var rim_r := OmniLight3D.new()
	rim_r.position = Vector3(6.2, 2.8, 5.0)
	rim_r.light_color = NEON_COLORS[1]
	rim_r.light_energy = 7.5
	rim_r.omni_range = 20.0
	grg.add_child(rim_r)


func _create_solid_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	if mat != null:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mi.mesh = box
		mi.material_override = mat
		body.add_child(mi)

	parent.add_child(body)
	return body
