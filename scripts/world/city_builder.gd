class_name CityBuilder
extends Node3D
## Complete Organic European Dream Small Town for Midnight Society.
## Features:
## - Organic curved spline street network (zero rectangular grid!) with varied widths,
##   6 damp-reflective granite cobblestone plazas/roundabouts, and an elevated scenic hillside pass
## - Damp-sheen reflective European asphalt with cool blue-tinted white road markings
## - 100+ non-repetitive classical European houses, cafes, bakeries & villas batched via MeshBatcher
## - Iconic landmarks: Historic Town Hall & Clock Tower, Marktplatz Fountain, Hillside Chapel,
##   42m Historic Stone Viaduct Archway (with Tunnel Hall Reverb), 3 Coachhouse Workshops & 3 Fuel Bays
## - MultiMesh wrought-iron lanterns, bistro string lights, multi-canopy trees, cypresses & hedges
## - 3 zero-runtime-cost UPDATE_ONCE ReflectionProbes + SSR for silky reflections on Mac M4!

const StreetLanternsScript = preload("res://scripts/world/street_lanterns.gd")

var road_segments: Array[Dictionary] = []
var gas_stations: Array[Vector3] = []
var repair_workshops: Array[Dictionary] = []
var reverb_zones: Array[Dictionary] = []
var placed_buildings: Array[Dictionary] = []
var asian_restaurant: AsianRestaurant
var player_home: PlayerHome
var nightclub: Nightclub # wird in country_road.gd (Suedstadt) gebaut
var walkable_venues: WalkableVenues
var garage_showroom_pos: Vector3 = Vector3(0.0, -28.0, 0.0)
# Spawns player centered smoothly in right lane of curved Lindenallee facing Marktplatz Fountain & Rathaus Clock Tower!
var player_default_spawn: Vector3 = Vector3(10.8, 0.72, 102.0)

# Internal spatial registries for 100% road-safe, overlap-free town placement
var _plazas: Array[Dictionary] = []
var _road_splines: Array[Dictionary] = []
var _placed_circles: Array[Dictionary] = [] # [{pos: Vector2, r: float}]
var _lantern_transforms: Array[Transform3D] = []
var _lantern_light_positions: Array[Vector3] = []
var _lantern_lights: Array[OmniLight3D] = []
var _tree_species_xfs: Array[Array] = [[], [], [], []] # 0=Linden, 1=Maple, 2=Beech, 3=Alpine Cypress/Conifer
var _bench_transforms: Array[Transform3D] = []
var _bistro_table_positions: Array[Vector3] = []
var _panorama_pass_samples: Array[Vector3] = []


func build_city() -> void:
	road_segments.clear()
	gas_stations.clear()
	repair_workshops.clear()
	reverb_zones.clear()
	placed_buildings.clear()
	_plazas.clear()
	_road_splines.clear()
	_placed_circles.clear()
	_lantern_transforms.clear()
	_lantern_light_positions.clear()
	_lantern_lights.clear()
	_tree_species_xfs = [[], [], [], []]
	_bench_transforms.clear()
	_bistro_table_positions.clear()
	_panorama_pass_samples.clear()

	# 1. Flat Valley Terrain & Physics Ground Deck
	_build_valley_ground()

	# 2. Define 6 Historic Cobblestone Plazas & 8 Organic Curved Spline Roads
	_define_town_plazas_and_roads()
	_build_cobblestone_plazas()
	_build_curved_spline_roads()
	# Autobahnring mit Anschlussstellen und Zubringern. Wird VOR Landstrasse und
	# Suedstadt gebaut, damit deren Gehwege, Baeume und Gebaeude den Kreiseln ausweichen.
	HighwayNetwork.build(self)
	preload("res://scripts/world/country_road.gd").build(self)
	# Sichtbare, physische Weltgrenzen statt unsichtbarer Wände.
	PhysicalBoundaries.build(self)
	_build_hillside_panorama_pass()

	# 3. Iconic Historic Landmarks, Workshops & Fuel Bays (reserve footprints first!)
	_build_landmarks_and_services()

	# 4. Populate 100+ Curved-Street-Aligned Classical European Townhouses, Shops & Villas
	_build_european_town_buildings()

	# 5. Horizont: Landschafts-Ring (Terrain3D, gebackene Daten) ersetzt die generierten Berge.
	#    Ohne Daten oder mit --no-terrain bleibt die alte Berglandschaft unveraendert.
	if TerrainRing.available():
		TerrainRing.build(self)
	else:
		_build_surrounding_alpine_hills()

	# 6. Streetlife: Classic Wrought-Iron Lanterns, Bistro String Lights, Trees, Cafes & Props
	_populate_street_lanterns_and_trees()
	_commit_instanced_streetlife()
	_build_festoon_string_lights()
	_build_destructible_town_props()

	# 7. World Boundary & Vaulted Collector Garage
	_build_reflection_probes()
	_build_perimeter_boundary()
	_build_garage_showroom()


func get_reverb_zone_at(world_pos: Vector3) -> Dictionary:
	for z in reverb_zones:
		var box: AABB = z["aabb"]
		if box.has_point(world_pos):
			return z
	return {}


func set_day_night_factor(night_factor: float) -> void:
	var light_fac := clampf(night_factor * 1.18 - 0.12, 0.0, 1.0)
	var e := 6.2 * light_fac
	var on := e > 0.08
	for ol in _lantern_lights:
		if is_instance_valid(ol):
			ol.visible = on
			if on:
				ol.light_energy = e
	if player_home:
		player_home.set_day_night_factor(night_factor)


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


func get_traffic_network() -> Dictionary:
	# Build a true European StVO Traffic Graph:
	# - 6 Counter-Clockwise Roundabout Plazas (with exact ring_r & cobble_r for right-of-way checks)
	# - 18 Directed Right-Hand Street Lanes connecting Plaza <-> Plaza cleanly!
	var plaza_nodes: Array[Dictionary] = []
	for i in range(_plazas.size()):
		var pl: Dictionary = _plazas[i]
		var ir: float = float(pl["island_r"])
		var cr: float = float(pl["cobble_r"])
		var ring_r := 21.2 if i == 0 else (14.0 if ir < 1.0 else clampf((ir + cr) * 0.52, ir + 4.8, cr - 4.8))
		plaza_nodes.append({
			"idx": i,
			"id": str(pl["id"]),
			"name": str(pl["name"]),
			"center": pl["center"] as Vector2,
			"cobble_r": cr,
			"island_r": ir,
			"ring_r": ring_r,
			"out_edges": [] as Array[int],
		})

	# 5 Metropolitan Suedstadt Plazas/Roundabouts (indices 6..10) matching country_road.gd!
	var suedstadt_plazas: Array[Dictionary] = [
		{"pos": Vector2(0.0, 1260.0),    "cr": 22.0, "ir": 0.0,  "rr": 12.0, "name": "Nordtor-Platz"},
		{"pos": Vector2(0.0, 1620.0),    "cr": 32.0, "ir": 11.5, "rr": 21.5, "name": "Skyline-Platz"},
		{"pos": Vector2(-185.0, 1620.0), "cr": 22.0, "ir": 6.2,  "rr": 14.0, "name": "West-Platz"},
		{"pos": Vector2(185.0, 1620.0),  "cr": 22.0, "ir": 6.2,  "rr": 14.0, "name": "Ost-Platz"},
		{"pos": Vector2(0.0, 1940.0),    "cr": 24.0, "ir": 7.4,  "rr": 15.5, "name": "Suedhafen-Platz"},
	]
	for i in range(suedstadt_plazas.size()):
		var sp: Dictionary = suedstadt_plazas[i]
		plaza_nodes.append({
			"idx": plaza_nodes.size(),
			"id": "suedstadt_%d" % i,
			"name": str(sp["name"]),
			"center": sp["pos"] as Vector2,
			"cobble_r": float(sp["cr"]),
			"island_r": float(sp["ir"]),
			"ring_r": float(sp["rr"]),
			"out_edges": [] as Array[int],
		})

	# Bidirectional European Streets (exact centerlines matching our visual roads!)
	var street_defs: Array[Dictionary] = [
		{"name": "Lindenallee",        "a": 1, "b": 0, "speed": 9.8,  "pts": [Vector3(6.0, 0.0, 155.0), Vector3(14.0, 0.0, 118.0), Vector3(3.0, 0.0, 82.0), Vector3(-7.0, 0.0, 50.0), Vector3(0.0, 0.0, 0.0)]},
		{"name": "Rathausstrasse",     "a": 0, "b": 3, "speed": 10.6, "pts": [Vector3(0.0, 0.0, 0.0), Vector3(-22.0, 0.0, -14.0), Vector3(-54.0, 0.0, -46.0), Vector3(-66.0, 0.0, -90.0), Vector3(-56.0, 0.0, -134.0), Vector3(-32.0, 0.0, -162.0)]},
		{"name": "Baeckergasse",       "a": 0, "b": 2, "speed": 8.4,  "pts": [Vector3(0.0, 0.0, 0.0), Vector3(-24.0, 0.0, 8.0), Vector3(-68.0, 0.0, 26.0), Vector3(-114.0, 0.0, 44.0), Vector3(-158.0, 0.0, 38.0)]},
		{"name": "Kastanienallee",     "a": 0, "b": 4, "speed": 9.8,  "pts": [Vector3(0.0, 0.0, 0.0), Vector3(24.0, 0.0, -6.0), Vector3(70.0, 0.0, -24.0), Vector3(116.0, 0.0, -34.0), Vector3(162.0, 0.0, -26.0)]},
		{"name": "MuehlengasseNord",   "a": 4, "b": 5, "speed": 11.8, "pts": [Vector3(162.0, 0.0, -26.0), Vector3(176.0, 0.0, 34.0), Vector3(164.0, 0.0, 92.0), Vector3(134.0, 0.0, 132.0)]},
		{"name": "MuehlengasseSued",   "a": 5, "b": 1, "speed": 11.8, "pts": [Vector3(134.0, 0.0, 132.0), Vector3(76.0, 0.0, 158.0), Vector3(6.0, 0.0, 155.0)]},
		{"name": "WeinbergRingSued",   "a": 1, "b": 2, "speed": 13.8, "pts": [Vector3(6.0, 0.0, 155.0), Vector3(-76.0, 0.0, 166.0), Vector3(-148.0, 0.0, 132.0), Vector3(-174.0, 0.0, 86.0), Vector3(-158.0, 0.0, 38.0)]},
		{"name": "WeinbergRingNord",   "a": 2, "b": 3, "speed": 13.8, "pts": [Vector3(-158.0, 0.0, 38.0), Vector3(-194.0, 0.0, -34.0), Vector3(-176.0, 0.0, -110.0), Vector3(-116.0, 0.0, -158.0), Vector3(-32.0, 0.0, -162.0)]},
		{"name": "NordringPanorama",   "a": 3, "b": 4, "speed": 13.8, "pts": [Vector3(-32.0, 0.0, -162.0), Vector3(54.0, 0.0, -178.0), Vector3(138.0, 0.0, -152.0), Vector3(184.0, 0.0, -98.0), Vector3(162.0, 0.0, -26.0)]},
		# --- Expanded Suedstadt Metropolis: Landstrasse + 220m Tunnel + Boulevards + Outer Rings ---
		{"name": "LandstrasseSued", "a": 1, "b": 6, "speed": 15.5, "zone": "suedstadt", "pts": [
			Vector3(6.0, 0.0, 155.0), Vector3(6.0, 0.0, 215.0), Vector3(22.0, 0.0, 310.0),
			Vector3(72.0, 0.0, 430.0), Vector3(40.0, 0.0, 565.0), Vector3(-55.0, 0.0, 705.0),
			Vector3(-60.0, 0.0, 845.0), Vector3(8.0, 0.0, 965.0), Vector3(40.0, 0.0, 1080.0),
			Vector3(0.0, 0.0, 1180.0), Vector3(0.0, 0.0, 1260.0),
		]},
		{"name": "TunnelBoulevard", "a": 6, "b": 7, "speed": 14.0, "zone": "suedstadt", "pts": [
			Vector3(0.0, 0.0, 1260.0), Vector3(0.0, 0.0, 1320.0), Vector3(0.0, 0.0, 1430.0),
			Vector3(0.0, 0.0, 1540.0), Vector3(0.0, 0.0, 1620.0),
		]},
		{"name": "SkylineBoulevardSued", "a": 7, "b": 10, "speed": 12.5, "zone": "suedstadt", "pts": [
			Vector3(0.0, 0.0, 1620.0), Vector3(0.0, 0.0, 1780.0), Vector3(0.0, 0.0, 1940.0),
		]},
		{"name": "QuerAlleeWest", "a": 8, "b": 7, "speed": 11.5, "zone": "suedstadt", "pts": [
			Vector3(-185.0, 0.0, 1620.0), Vector3(-92.0, 0.0, 1620.0), Vector3(0.0, 0.0, 1620.0),
		]},
		{"name": "QuerAlleeOst", "a": 7, "b": 9, "speed": 11.5, "zone": "suedstadt", "pts": [
			Vector3(0.0, 0.0, 1620.0), Vector3(92.0, 0.0, 1620.0), Vector3(185.0, 0.0, 1620.0),
		]},
		{"name": "InnenAlleeNW", "a": 6, "b": 8, "speed": 11.5, "zone": "suedstadt", "pts": [
			Vector3(0.0, 0.0, 1260.0), Vector3(-104.0, 0.0, 1296.0), Vector3(-174.0, 0.0, 1412.0), Vector3(-185.0, 0.0, 1620.0),
		]},
		{"name": "InnenAlleeNO", "a": 6, "b": 9, "speed": 11.5, "zone": "suedstadt", "pts": [
			Vector3(0.0, 0.0, 1260.0), Vector3(104.0, 0.0, 1296.0), Vector3(174.0, 0.0, 1412.0), Vector3(185.0, 0.0, 1620.0),
		]},
		{"name": "InnenAlleeSW", "a": 8, "b": 10, "speed": 11.5, "zone": "suedstadt", "pts": [
			Vector3(-185.0, 0.0, 1620.0), Vector3(-174.0, 0.0, 1788.0), Vector3(-104.0, 0.0, 1898.0), Vector3(0.0, 0.0, 1940.0),
		]},
		{"name": "InnenAlleeSO", "a": 9, "b": 10, "speed": 11.5, "zone": "suedstadt", "pts": [
			Vector3(185.0, 0.0, 1620.0), Vector3(174.0, 0.0, 1788.0), Vector3(104.0, 0.0, 1898.0), Vector3(0.0, 0.0, 1940.0),
		]},
		{"name": "PanoramaWestring", "a": 6, "b": 10, "speed": 14.5, "zone": "suedstadt", "pts": [
			Vector3(0.0, 0.0, 1260.0), Vector3(-170.0, 0.0, 1272.0), Vector3(-305.0, 0.0, 1368.0),
			Vector3(-345.0, 0.0, 1495.0), Vector3(-335.0, 0.0, 1620.0), Vector3(-345.0, 0.0, 1758.0),
			Vector3(-295.0, 0.0, 1882.0), Vector3(-165.0, 0.0, 1942.0), Vector3(0.0, 0.0, 1940.0),
		]},
		{"name": "PanoramaOstring", "a": 6, "b": 10, "speed": 14.5, "zone": "suedstadt", "pts": [
			Vector3(0.0, 0.0, 1260.0), Vector3(170.0, 0.0, 1272.0), Vector3(305.0, 0.0, 1368.0),
			Vector3(345.0, 0.0, 1495.0), Vector3(335.0, 0.0, 1620.0), Vector3(345.0, 0.0, 1758.0),
			Vector3(295.0, 0.0, 1882.0), Vector3(165.0, 0.0, 1942.0), Vector3(0.0, 0.0, 1940.0),
		]},
	]

	var edges: Array[Dictionary] = []
	for sd in street_defs:
		var fwd_pts: Array = sd["pts"]
		var rev_pts: Array = fwd_pts.duplicate()
		rev_pts.reverse()
		var a_idx: int = int(sd["a"])
		var b_idx: int = int(sd["b"])
		var spd: float = float(sd["speed"])
		var sname: String = str(sd["name"])
		var zone := str(sd.get("zone", "altstadt"))

		var e_ab := _build_directed_lane_edge(edges.size(), sname + "_AB", a_idx, b_idx, fwd_pts, plaza_nodes, spd)
		if not e_ab.is_empty():
			e_ab["zone"] = zone
			edges.append(e_ab)
			(plaza_nodes[a_idx]["out_edges"] as Array).append(int(e_ab["id"]))

		var e_ba := _build_directed_lane_edge(edges.size(), sname + "_BA", b_idx, a_idx, rev_pts, plaza_nodes, spd)
		if not e_ba.is_empty():
			e_ba["zone"] = zone
			edges.append(e_ba)
			(plaza_nodes[b_idx]["out_edges"] as Array).append(int(e_ba["id"]))

	return {"plazas": plaza_nodes, "edges": edges}


func _build_directed_lane_edge(
	edge_id: int,
	ename: String,
	from_idx: int,
	to_idx: int,
	raw_pts: Array,
	plaza_nodes: Array[Dictionary],
	speed_ms: float
) -> Dictionary:
	var center_curve := _make_smooth_curve(raw_pts)
	var full_len := center_curve.get_baked_length()
	var p_from: Dictionary = plaza_nodes[from_idx]
	var p_to: Dictionary = plaza_nodes[to_idx]
	var c_from: Vector2 = p_from["center"]
	var c_to: Vector2 = p_to["center"]
	var r_from_trim: float = float(p_from["cobble_r"]) + 2.0
	var r_to_trim: float = float(p_to["cobble_r"]) + 2.5

	# Sample strictly outside both roundabout plazas and shift +3.15m RIGHT (Rechtsfahrgebot!)
	var lane_pts: Array[Vector3] = []
	var steps := maxi(16, int(ceilf(full_len / 7.5)))
	for si in range(steps + 1):
		var d := (float(si) / float(steps)) * full_len
		var p := center_curve.sample_baked(d, true)
		var p2 := Vector2(p.x, p.z)
		if p2.distance_to(c_from) < r_from_trim or p2.distance_to(c_to) < r_to_trim:
			continue
		var p_next := center_curve.sample_baked(minf(full_len, d + 1.5), true)
		var p_prev := center_curve.sample_baked(maxf(0.0, d - 1.5), true)
		var fwd := p_next - p_prev
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
		var right := fwd.cross(Vector3.UP).normalized()
		lane_pts.append(Vector3(p.x, 0.03, p.z) + right * 3.15)

	if lane_pts.size() < 2:
		return {}

	var lane_curve := _make_smooth_curve(lane_pts)
	var first_p := lane_pts[0]
	var last_p := lane_pts[lane_pts.size() - 1]
	# Exact polar angle on start roundabout (where car EXITS onto this lane) & end roundabout (where car ENTERS from this lane!)
	var exit_angle := atan2(first_p.z - c_from.y, first_p.x - c_from.x)
	var entry_angle := atan2(last_p.z - c_to.y, last_p.x - c_to.x)

	return {
		"id": edge_id,
		"name": ename,
		"from_plaza": from_idx,
		"to_plaza": to_idx,
		"curve": lane_curve,
		"length": lane_curve.get_baked_length(),
		"speed_limit": speed_ms,
		"exit_angle": exit_angle,
		"entry_angle": entry_angle,
		"yield_pos": last_p,
	}


# ==============================================================================
# SPATIAL VALIDATION (ZERO BUILDINGS/TREES EVER TOUCH A ROAD OR OVERLAP!)
# ==============================================================================
func is_point_on_road_or_plaza(p: Vector2, margin: float = 0.0) -> bool:
	for pl in _plazas:
		var c: Vector2 = pl["center"]
		var r: float = float(pl["cobble_r"]) + margin
		if p.distance_to(c) < r:
			return true
	for seg in road_segments:
		var a: Vector2 = seg["start"]
		var b: Vector2 = seg["end"]
		var hw: float = float(seg["width"]) * 0.5 + margin
		if _point_to_segment_dist(p, a, b) < hw:
			return true
	return false


func _is_on_road_segment(p: Vector2, margin: float = 0.0) -> bool:
	for seg in road_segments:
		var hw: float = float(seg["width"]) * 0.5 + margin
		if _point_to_segment_dist(p, seg["start"], seg["end"]) < hw:
			return true
	return false


func is_box_clear_of_roads(center_xz: Vector2, half_w: float, half_d: float, yaw: float, margin: float = 0.85) -> bool:
	# Exact oriented 5-point (4 corners + center + midpoints) road check -> tight, zero-intrusion European streetscapes!
	var c := cos(yaw)
	var s := sin(yaw)
	var right := Vector2(c, -s)
	var fwd := Vector2(s, c)
	var checks: Array[Vector2] = [
		center_xz,
		center_xz + right * half_w + fwd * half_d,
		center_xz - right * half_w + fwd * half_d,
		center_xz + right * half_w - fwd * half_d,
		center_xz - right * half_w - fwd * half_d,
		center_xz + fwd * half_d,
		center_xz - fwd * half_d,
	]
	for pt in checks:
		if is_point_on_road_or_plaza(pt, margin):
			return false
	return true


func is_footprint_clear_of_roads(center_xz: Vector2, half_extents_xz: Vector2, extra_margin: float = 2.0) -> bool:
	var rad := half_extents_xz.length() + extra_margin
	return not is_point_on_road_or_plaza(center_xz, rad)


func _is_clear_of_placed_objects(center_xz: Vector2, radius: float, pad: float = 0.8) -> bool:
	for obj in _placed_circles:
		var op: Vector2 = obj["pos"]
		var orad: float = float(obj["r"])
		if center_xz.distance_to(op) < (radius + orad + pad):
			return false
	return true


func _reserve_circle(center_xz: Vector2, radius: float, label: String = "") -> void:
	_placed_circles.append({"pos": center_xz, "r": radius})
	if label != "":
		placed_buildings.append({"pos": center_xz, "half_x": radius, "half_z": radius, "name": label})


static func _point_to_segment_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# ==============================================================================
# 1. MOONLIT VALLEY TERRAIN & ROLLING ALPINE HILLS
# ==============================================================================
func _build_valley_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "ValleyGround"
	add_child(ground)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1400.0, 1.0, 1400.0)
	col.shape = shape
	col.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(col)

	# Mit gebackenem Landschafts-Ring zeichnet Terrain3D den Boden (Kollision bleibt hier).
	if TerrainRing.available():
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400.0, 1400.0)
	mi.mesh = pm
	mi.material_override = MaterialLibrary.get_meadow_grass_material()
	ground.add_child(mi)


func _build_surrounding_alpine_hills() -> void:
	# Ersetzt durch den Terrain3D-Landschafts-Ring (TerrainRing), sobald dessen Daten gebacken sind.
	if TerrainRing.available():
		return
	# Sculpted Ridged Alpine Mountain Range ringing the valley horizon — mathematically carved
	# strictly clear of ALL roads, elevated Panoramastrasse bridge, plazas, chapel & townhouses!
	var hills := Node3D.new()
	hills.name = "SurroundingAlpineHills"
	add_child(hills)

	# Build exclusion list covering every road, elevated bridge point, plaza & placed building!
	var clear_zones: Array[Vector4] = []
	for rinfo in _road_splines:
		var rc: Curve3D = rinfo["curve"]
		var rlen: float = float(rinfo["length"])
		var rw_clear: float = float(rinfo["width"]) * 0.5 + 18.0
		var steps := maxi(8, int(ceilf(rlen / 14.0)))
		for si in range(steps + 1):
			var sp := rc.sample_baked(rlen * float(si) / float(steps), true)
			clear_zones.append(Vector4(sp.x, sp.z, 0.0, rw_clear))
	for pp in _panorama_pass_samples:
		clear_zones.append(Vector4(pp.x, pp.z, pp.y, 20.0))
	for pl in _plazas:
		var c2: Vector2 = pl["center"]
		clear_zones.append(Vector4(c2.x, c2.y, 0.0, float(pl["terrace_r"]) + 16.0))
	for pc in _placed_circles:
		var p2: Vector2 = pc["pos"]
		clear_zones.append(Vector4(p2.x, p2.y, 0.0, float(pc["r"]) + 14.0))
	clear_zones.append_array(HighwayNetwork.clear_zones)

	var mountain_mat := MaterialLibrary.get_meadow_grass_material()
	# Outer alpine peaks placed safely outside the Altstadt & Panoramastrasse perimeter!
	var hill_specs: Array[Array] = [
		[Vector3(-440.0, -4.0, -375.0), 165.0, 86.0, 101],
		[Vector3(-155.0, -4.0, -460.0), 175.0, 96.0, 202],
		[Vector3(145.0,  -4.0, -455.0), 170.0, 92.0, 303],
		[Vector3(455.0,  -4.0, -345.0), 165.0, 98.0, 404],
		[Vector3(520.0,  -4.0, -65.0),  175.0, 94.0, 505],
		[Vector3(465.0,  -4.0, 215.0),  160.0, 74.0, 606],
		[Vector3(390.0,  -4.0, 415.0),  165.0, 66.0, 707],
		[Vector3(-390.0, -4.0, 410.0),  165.0, 68.0, 808],
		[Vector3(-460.0, -4.0, 210.0),  165.0, 78.0, 909],
		[Vector3(-490.0, -4.0, -85.0),  175.0, 88.0, 1010],
		# Scenic eastern ridge rising dramatically BEHIND the elevated curved Panoramastrasse bridge!
		[Vector3(415.0,  -4.0, -175.0), 120.0, 58.0, 1111],
	]
	for hs in hill_specs:
		var hpos: Vector3 = hs[0]
		var hmi := MeshInstance3D.new()
		hmi.mesh = _build_sculpted_mountain_mesh(float(hs[1]), float(hs[2]), int(hs[3]), hpos, clear_zones)
		hmi.material_override = mountain_mat
		hmi.position = hpos
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hills.add_child(hmi)


static func _build_sculpted_mountain_mesh(
	radius: float,
	peak_h: float,
	seed_id: int,
	world_pos: Vector3 = Vector3.ZERO,
	clear_zones: Array[Vector4] = []
) -> ArrayMesh:
	var rings := 18
	var segs := 36
	var noise := FastNoiseLite.new()
	noise.seed = seed_id * 73 + 19
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.016
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 4

	var has_clear := not clear_zones.is_empty()
	var grid: Array[Array] = []
	for ri in range(rings + 1):
		var u := float(ri) / float(rings) # 0 = apex, 1 = skirt
		var row: Array[Vector3] = []
		for si in range(segs + 1):
			var a := (TAU * float(si)) / float(segs)
			var r_mod := 1.0 + 0.20 * sin(a * 3.0 + float(seed_id)) + 0.12 * cos(a * 5.0 - float(seed_id) * 0.7)
			var r := radius * u * r_mod
			var px := cos(a) * r
			var pz := sin(a) * r
			var falloff := pow(cos(u * PI * 0.5), 1.45)
			var ridge := (noise.get_noise_2d(px + float(seed_id) * 31.0, pz - float(seed_id) * 17.0) * 0.5 + 0.5)
			var py := peak_h * falloff * lerpf(0.68, 1.22, ridge) * (1.0 - smoothstep(0.84, 1.0, u))

			# Mathematical clearance carving: ZERO mountain terrain can EVER bury a road, bridge or building!
			if has_clear and py > 0.05:
				var wx := world_pos.x + px
				var wz := world_pos.z + pz
				var keep := 1.0
				for cz in clear_zones:
					var dx := wx - cz.x
					var dz := wz - cz.y
					var limit := cz.w + 26.0
					if absf(dx) < limit and absf(dz) < limit:
						var dist := sqrt(dx * dx + dz * dz)
						if dist < limit:
							var k := smoothstep(cz.w, limit, dist)
							if k < keep:
								keep = k
								if keep <= 0.001:
									break
				py *= keep
				if keep < 0.02:
					py = minf(py, -2.5 - world_pos.y)
			row.append(Vector3(px, py, pz))
		grid.append(row)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(rings):
		for si in range(segs):
			var p00: Vector3 = grid[ri][si]
			var p10: Vector3 = grid[ri][si + 1]
			var p01: Vector3 = grid[ri + 1][si]
			var p11: Vector3 = grid[ri + 1][si + 1]
			st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p01)
			st.add_vertex(p00); st.add_vertex(p10); st.add_vertex(p11)
	st.generate_normals()
	return st.commit()


# ==============================================================================
# 2. ORGANIC CURVED ROAD NETWORK & 6 HISTORIC COBBLESTONE PLAZAS
# ==============================================================================
func _define_town_plazas_and_roads() -> void:
	# 6 Distinct Historic Cobblestone Plazas / Roundabouts (ZERO rigid Manhattan grid!)
	_plazas = [
		{"id": "marktplatz",     "name": "Marktplatz",       "center": Vector2(0.0, 0.0),      "cobble_r": 29.0, "island_r": 12.6, "terrace_r": 40.5, "fountain": true},
		{"id": "suedtor",        "name": "Südtor-Kreisel",   "center": Vector2(6.0, 155.0),    "cobble_r": 19.5, "island_r": 6.8,  "terrace_r": 24.5, "fountain": false},
		{"id": "weinmarkt",      "name": "Weinmarkt",        "center": Vector2(-158.0, 38.0),  "cobble_r": 20.5, "island_r": 7.2,  "terrace_r": 26.5, "fountain": false},
		{"id": "kirchplatz",     "name": "Kirchplatz",       "center": Vector2(-32.0, -162.0), "cobble_r": 19.5, "island_r": 6.6,  "terrace_r": 25.0, "fountain": false},
		{"id": "kastanienplatz", "name": "Kastanienplatz",   "center": Vector2(162.0, -26.0),  "cobble_r": 20.5, "island_r": 7.2,  "terrace_r": 26.5, "fountain": false},
		{"id": "alte_muehle",    "name": "Alte Mühle Hof",   "center": Vector2(134.0, 132.0),  "cobble_r": 24.0, "island_r": 0.0,  "terrace_r": 28.5, "fountain": false},
	]

	# 7 Ground-Level Flowing Curved Spline Streets (varied widths, dense shops in core, villas on rings!)
	_road_splines = [
		{
			"name": "Lindenallee",
			"width": 14.5,
			"major": true,
			"zone": "core_shop",
			"points": [
				Vector3(6.0, 0.0, 155.0),
				Vector3(14.0, 0.0, 118.0),
				Vector3(3.0, 0.0, 82.0),
				Vector3(-7.0, 0.0, 50.0),
				Vector3(0.0, 0.0, 22.0),
			],
		},
		{
			"name": "Rathausstrasse",
			"width": 13.5,
			"major": true,
			"zone": "core_shop",
			"points": [
				Vector3(-22.0, 0.0, -14.0),
				Vector3(-54.0, 0.0, -46.0),
				Vector3(-66.0, 0.0, -90.0), # Monumental Stone Viaduct Archway sits smoothly right here!
				Vector3(-56.0, 0.0, -134.0),
				Vector3(-32.0, 0.0, -162.0),
			],
		},
		{
			"name": "Baeckergasse",
			"width": 12.2,
			"major": false,
			"zone": "core_shop",
			"points": [
				Vector3(-24.0, 0.0, 8.0),
				Vector3(-68.0, 0.0, 26.0),
				Vector3(-114.0, 0.0, 44.0),
				Vector3(-158.0, 0.0, 38.0),
			],
		},
		{
			"name": "Kastanienallee",
			"width": 13.8,
			"major": true,
			"zone": "core_shop",
			"points": [
				Vector3(24.0, 0.0, -6.0),
				Vector3(70.0, 0.0, -24.0),
				Vector3(116.0, 0.0, -34.0),
				Vector3(162.0, 0.0, -26.0),
			],
		},
		{
			"name": "Muehlengasse",
			"width": 13.4,
			"major": true,
			"zone": "mixed",
			"points": [
				Vector3(162.0, 0.0, -26.0),
				Vector3(176.0, 0.0, 34.0),
				Vector3(164.0, 0.0, 92.0),
				Vector3(134.0, 0.0, 132.0),
				Vector3(76.0, 0.0, 158.0),
				Vector3(6.0, 0.0, 155.0),
			],
		},
		{
			"name": "WeinbergRingWest",
			"width": 15.0,
			"major": true,
			"zone": "villa",
			"points": [
				Vector3(6.0, 0.0, 155.0),
				Vector3(-76.0, 0.0, 166.0),
				Vector3(-148.0, 0.0, 132.0),
				Vector3(-174.0, 0.0, 86.0),
				Vector3(-158.0, 0.0, 38.0),
				Vector3(-194.0, 0.0, -34.0),
				Vector3(-176.0, 0.0, -110.0),
				Vector3(-116.0, 0.0, -158.0),
				Vector3(-32.0, 0.0, -162.0),
			],
		},
		{
			"name": "NordringPanorama",
			"width": 15.0,
			"major": true,
			"zone": "villa",
			"points": [
				Vector3(-32.0, 0.0, -162.0),
				Vector3(54.0, 0.0, -178.0),
				Vector3(138.0, 0.0, -152.0),
				Vector3(184.0, 0.0, -98.0),
				Vector3(162.0, 0.0, -26.0),
			],
		},
	]


func _make_smooth_curve(pts: Array) -> Curve3D:
	var curve := Curve3D.new()
	var n := pts.size()
	for i in range(n):
		var p: Vector3 = pts[i]
		var prev_p: Vector3 = pts[maxi(0, i - 1)]
		var next_p: Vector3 = pts[mini(n - 1, i + 1)]
		var tangent := (next_p - prev_p) * 0.22
		if i == 0:
			tangent = (next_p - p) * 0.28
		elif i == n - 1:
			tangent = (p - prev_p) * 0.28
		curve.add_point(p, -tangent, tangent)
	curve.bake_interval = 1.5
	return curve


func _build_cobblestone_plazas() -> void:
	var plazas_root := Node3D.new()
	plazas_root.name = "CobblestonePlazas"
	add_child(plazas_root)

	var cobble_mat := MaterialLibrary.get_cobblestone_material(Vector3(28.0, 28.0, 1.0))
	var sidewalk_mat := MaterialLibrary.get_granite_sidewalk_material()
	var stone_mat := MaterialLibrary.get_euro_stone_material(Color(0.68, 0.66, 0.62))

	for pl in _plazas:
		var c2: Vector2 = pl["center"]
		var cr: float = float(pl["cobble_r"])
		var ir: float = float(pl["island_r"])
		var tr: float = float(pl["terrace_r"])
		var c3 := Vector3(c2.x, 0.0, c2.y)

		# Register ring road segments on Minimap so plazas draw cleanly as roundabouts!
		var ring_r := maxf(8.0, (cr + ir) * 0.5)
		var ring_segs := 14
		for ri in range(ring_segs):
			var a0 := (TAU * float(ri)) / float(ring_segs)
			var a1 := (TAU * float(ri + 1)) / float(ring_segs)
			road_segments.append({
				"start": c2 + Vector2(cos(a0), sin(a0)) * ring_r,
				"end": c2 + Vector2(cos(a1), sin(a1)) * ring_r,
				"width": maxf(12.0, cr - ir),
				"major": true,
			})

		# Outer pedestrian promenade terrace disk (at y = 0.015 beneath road, or subtle raised curb apron)
		var terr := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = tr
		tm.bottom_radius = tr + 0.35
		tm.height = 0.036
		tm.radial_segments = 32
		terr.mesh = tm
		terr.material_override = sidewalk_mat
		terr.position = c3 + Vector3(0.0, 0.018, 0.0)
		terr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plazas_root.add_child(terr)

		# Damp-reflective Granite Cobblestone driving plaza at y = 0.038 (ZERO Z-fighting over roads!)
		var disk := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = cr
		dm.bottom_radius = cr
		dm.height = 0.020
		dm.radial_segments = 32
		disk.mesh = dm
		disk.material_override = cobble_mat
		disk.position = c3 + Vector3(0.0, 0.038, 0.0)
		disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plazas_root.add_child(disk)

		# Central decorative roundabout island (Fountain on Marktplatz, Statue Garden on others!)
		if bool(pl["fountain"]):
			# Hollow Knight replaces the old fountain entirely and stands in its pool.
			StatuePlacer.build_fountain_statue(plazas_root, c3)
		elif ir > 1.0:
			# Flat island platform under the statue.
			var b := MeshBatcher.new()
			b.add_cylinder(stone_mat, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 0.22, 0.0)), ir, ir - 0.15, 0.44, 20, true)
			b.commit_to_node(plazas_root, "RoundaboutIsland", true, 260.0)

			StatuePlacer.place(plazas_root, StatuePlacer.next_model(), c3 + Vector3(0.0, 0.44, 0.0), 0.0, false)
			StatuePlacer.add_island_ring(plazas_root, c3, ir - 0.2)

			var sb := StaticBody3D.new()
			sb.position = c3 + Vector3(0.0, 0.22, 0.0)
			var col := CollisionShape3D.new()
			var cs := CylinderShape3D.new()
			cs.radius = ir - 0.2
			cs.height = 0.44
			col.shape = cs
			plazas_root.add_child(sb)
			sb.add_child(col)


func _build_curved_spline_roads() -> void:
	var roads_root := Node3D.new()
	roads_root.name = "CurvedEuropeanRoads"
	add_child(roads_root)

	var asphalt_mat := MaterialLibrary.get_european_asphalt_material(true)
	var sidewalk_mat := MaterialLibrary.get_granite_sidewalk_material()
	var curb_mat := MaterialLibrary.get_euro_stone_material(Color(0.60, 0.61, 0.64))

	var asphalt_st := SurfaceTool.new()
	asphalt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sidewalk_batch := MeshBatcher.new()

	for r_idx in range(_road_splines.size()):
		var rinfo: Dictionary = _road_splines[r_idx]
		var curve := _make_smooth_curve(rinfo["points"])
		var total_len := curve.get_baked_length()
		var road_w: float = float(rinfo["width"])
		var half_w := road_w * 0.5
		var step := 4.5
		var steps := maxi(6, int(ceilf(total_len / step)))
		var road_y := 0.022 + float(r_idx % 2) * 0.002 # subtle layer separation eliminates any seam flicker

		# Store baked curve back into rinfo so building & lantern placement follows exact curves!
		rinfo["curve"] = curve
		rinfo["length"] = total_len

		var prev_pt := Vector3.ZERO
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_v := 0.0

		for si in range(steps + 1):
			var d := minf(total_len, float(si) * (total_len / float(steps)))
			var pt := curve.sample_baked(d, true)
			var d_ahead := minf(total_len, d + 1.0)
			var d_behind := maxf(0.0, d - 1.0)
			var fwd := (curve.sample_baked(d_ahead, true) - curve.sample_baked(d_behind, true))
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
			var right := fwd.cross(Vector3.UP).normalized()

			var cur_l := Vector3(pt.x, road_y, pt.z) - right * half_w
			var cur_r := Vector3(pt.x, road_y, pt.z) + right * half_w
			var cur_v := d / 13.5

			if si > 0:
				# Smooth continuous damp-sheen curved asphalt ribbon (Godot 4 CW front-face winding looking from +Y!)
				asphalt_st.set_normal(Vector3.UP); asphalt_st.set_uv(Vector2(0.0, prev_v)); asphalt_st.add_vertex(prev_l)
				asphalt_st.set_normal(Vector3.UP); asphalt_st.set_uv(Vector2(1.0, cur_v)); asphalt_st.add_vertex(cur_r)
				asphalt_st.set_normal(Vector3.UP); asphalt_st.set_uv(Vector2(1.0, prev_v)); asphalt_st.add_vertex(prev_r)

				asphalt_st.set_normal(Vector3.UP); asphalt_st.set_uv(Vector2(0.0, prev_v)); asphalt_st.add_vertex(prev_l)
				asphalt_st.set_normal(Vector3.UP); asphalt_st.set_uv(Vector2(0.0, cur_v)); asphalt_st.add_vertex(cur_l)
				asphalt_st.set_normal(Vector3.UP); asphalt_st.set_uv(Vector2(1.0, cur_v)); asphalt_st.add_vertex(cur_r)

				# Register segment for Minimap & strict building clearance validation
				if si % 2 == 0 or si == steps:
					road_segments.append({
						"start": Vector2(prev_pt.x, prev_pt.z),
						"end": Vector2(pt.x, pt.z),
						"width": road_w,
						"major": bool(rinfo["major"]),
					})

				# Raised stone curbs & European granite sidewalks along both flanks (clipped cleanly outside plazas!)
				var seg_mid := (prev_pt + pt) * 0.5
				var in_plaza := false
				for pl in _plazas:
					if Vector2(seg_mid.x, seg_mid.z).distance_to(pl["center"]) < float(pl["cobble_r"]) + 2.8:
						in_plaza = true
						break
				if not in_plaza:
					var seg_len := prev_pt.distance_to(pt) + 0.55
					var seg_yaw := atan2(fwd.x, fwd.z)
					for side_v in [-1.0, 1.0]:
						var side: float = float(side_v)
						var curb_pos: Vector3 = Vector3(seg_mid.x, 0.09, seg_mid.z) + right * (side * (half_w + 0.20))
						var walk_pos: Vector3 = Vector3(seg_mid.x, 0.08, seg_mid.z) + right * (side * (half_w + 1.85))
						var xfc := Transform3D(Basis(Vector3.UP, seg_yaw), curb_pos)
						var xfw := Transform3D(Basis(Vector3.UP, seg_yaw), walk_pos)
						sidewalk_batch.add_box(curb_mat, xfc, Vector3(0.40, 0.18, seg_len), 0.45, true)
						sidewalk_batch.add_box(sidewalk_mat, xfw, Vector3(3.0, 0.16, seg_len), 0.32, true)

			prev_pt = pt
			prev_l = cur_l
			prev_r = cur_r
			prev_v = cur_v

	asphalt_st.generate_tangents()
	var road_mi := MeshInstance3D.new()
	road_mi.name = "DampAsphaltRoadNetwork"
	road_mi.mesh = asphalt_st.commit()
	road_mi.material_override = asphalt_mat
	road_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roads_root.add_child(road_mi)

	sidewalk_batch.commit_to_node(roads_root, "GraniteCurbsAndSidewalks", false, 290.0)


func _build_hillside_panorama_pass() -> void:
	# Scenic Elevated European Mountain Pass climbing cleanly to y = 13.5m above East Town!
	var pass_root := Node3D.new()
	pass_root.name = "PanoramastrasseBergpass"
	add_child(pass_root)

	var pts: Array[Vector3] = [
		Vector3(144.0, 0.03, -150.0),
		Vector3(212.0, 3.8, -178.0),
		Vector3(276.0, 9.6, -134.0),
		Vector3(294.0, 13.5, -54.0), # Romantic Overlook Point viewing the whole town!
		Vector3(268.0, 9.0, 28.0),
		Vector3(222.0, 3.4, 82.0),
		Vector3(168.0, 0.03, 98.0),
	]
	var curve := _make_smooth_curve(pts)
	var total_len := curve.get_baked_length()
	var half_w := 6.8
	var steps := 44

	var asphalt_mat := MaterialLibrary.get_european_asphalt_material(true)
	var stone_mat := MaterialLibrary.get_euro_stone_material(Color(0.56, 0.55, 0.53))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_batch := MeshBatcher.new()
	var col_faces := PackedVector3Array()

	var prev_pt := Vector3.ZERO
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_v := 0.0

	for si in range(steps + 1):
		var d := minf(total_len, float(si) * (total_len / float(steps)))
		var pt := curve.sample_baked(d, true)
		_panorama_pass_samples.append(pt)
		var fwd := (curve.sample_baked(minf(total_len, d + 1.5), true) - curve.sample_baked(maxf(0.0, d - 1.5), true))
		var fwd_flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
		var right := fwd_flat.cross(Vector3.UP).normalized()

		var cur_l := pt - right * half_w
		var cur_r := pt + right * half_w
		var cur_v := d / 13.5

		if si > 0:
			var n := (prev_r - prev_l).cross(cur_r - prev_l).normalized()
			if n.y < 0.0:
				n = -n
			# Godot 4 CW front-face winding looking down from +Y
			st.set_normal(n); st.set_uv(Vector2(0.0, prev_v)); st.add_vertex(prev_l)
			st.set_normal(n); st.set_uv(Vector2(1.0, cur_v)); st.add_vertex(cur_r)
			st.set_normal(n); st.set_uv(Vector2(1.0, prev_v)); st.add_vertex(prev_r)
			st.set_normal(n); st.set_uv(Vector2(0.0, prev_v)); st.add_vertex(prev_l)
			st.set_normal(n); st.set_uv(Vector2(0.0, cur_v)); st.add_vertex(cur_l)
			st.set_normal(n); st.set_uv(Vector2(1.0, cur_v)); st.add_vertex(cur_r)

			# Exact collision triangles for buttery-smooth tire contact climbing the mountain pass!
			col_faces.append(prev_l); col_faces.append(cur_r); col_faces.append(prev_r)
			col_faces.append(prev_l); col_faces.append(cur_l); col_faces.append(cur_r)

			if si % 2 == 0 or si == steps:
				road_segments.append({
					"start": Vector2(prev_pt.x, prev_pt.z),
					"end": Vector2(pt.x, pt.z),
					"width": half_w * 2.0,
					"major": false,
				})

			# True 3D sloped bridge frame so stone deck & parapets flow smoothly with ZERO steps through asphalt!
			var seg_vec := pt - prev_pt
			var seg_len_3d := seg_vec.length()
			var fwd_3d := seg_vec / maxf(0.001, seg_len_3d)
			var up_3d := right.cross(fwd_3d).normalized()
			if up_3d.y < 0.0:
				up_3d = -up_3d
			var sloped_basis := Basis(right, up_3d, fwd_3d)
			var mid := (prev_pt + pt) * 0.5
			var seg_l := seg_len_3d + 0.45
			var yaw := atan2(fwd_flat.x, fwd_flat.z)
			var min_y := minf(prev_pt.y, pt.y)

			# Continuous sloped stone deck belly hugging cleanly 0.08m UNDER the asphalt ribbon
			if mid.y > 0.35:
				var deck_center := mid - up_3d * 0.36
				wall_batch.add_box(stone_mat, Transform3D(sloped_basis, deck_center), Vector3(half_w * 2.18, 0.56, seg_l), 0.22)
				# Continuous sloped left & right stone parapet balustrades (NEVER protruding onto asphalt!)
				for side_v in [-1.0, 1.0]:
					var side: float = float(side_v)
					var ppos: Vector3 = mid + right * (side * (half_w + 0.36)) + up_3d * 0.42
					wall_batch.add_solid_box(stone_mat, Transform3D(sloped_basis, ppos), Vector3(0.56, 0.92, seg_l), 0.35)
			# Solid vertical stone retaining masonry strictly BELOW min_y - 0.30 (0% chance of poking through road!)
			if min_y > 0.65:
				var wall_h := min_y - 0.25
				wall_batch.add_solid_box(stone_mat, Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, wall_h * 0.5, mid.z)), Vector3(half_w * 2.02, wall_h, prev_pt.distance_to(pt) + 0.55), 0.22)
				if si % 4 == 0 and min_y > 2.2:
					for side_v in [-1.0, 1.0]:
						var side: float = float(side_v)
						var pil_pos: Vector3 = Vector3(mid.x, wall_h * 0.5, mid.z) + right * (side * (half_w + 0.52))
						wall_batch.add_solid_box(stone_mat, Transform3D(Basis(Vector3.UP, yaw), pil_pos), Vector3(0.75, wall_h + 0.25, 1.25), 0.28)
			if si % 5 == 0 and mid.y > 1.5:
				var lpos := mid - right * (half_w + 0.36) + Vector3(0.0, 0.85, 0.0)
				_lantern_transforms.append(Transform3D(Basis(Vector3.UP, yaw), lpos))
				if si % 10 == 0:
					_lantern_light_positions.append(lpos + Vector3(0.0, 4.8, 0.0))

			# Grounded alpine cypresses framing the outer viaduct foot (ZERO floating mid-air trees!)
			if si % 3 == 0:
				var cpos := Vector3(mid.x, 0.0, mid.z) + right * (half_w + 5.8)
				if not is_point_on_road_or_plaza(Vector2(cpos.x, cpos.z), 4.0):
					var cyaw := float(si) * 1.15
					var csc := 1.05 + float(si % 3) * 0.18
					_tree_species_xfs[3].append(Transform3D(Basis(Vector3.UP, cyaw).scaled(Vector3(csc, csc * 1.12, csc)), cpos))

		prev_pt = pt
		prev_l = cur_l
		prev_r = cur_r
		prev_v = cur_v

	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "PanoramaPassAsphalt"
	mi.mesh = st.commit()
	mi.material_override = asphalt_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pass_root.add_child(mi)

	wall_batch.commit_to_node(pass_root, "PanoramaStoneWalls", true, 360.0)
	wall_batch.commit_collision(pass_root, "PanoramaWaendeKollision")   # Bruestungen, Stuetzmauern, Pfeiler sind jetzt fest

	var sb := StaticBody3D.new()
	sb.name = "PanoramaPassCollider"
	var col := CollisionShape3D.new()
	var cshape := ConcavePolygonShape3D.new()
	cshape.set_faces(col_faces)
	col.shape = cshape
	sb.add_child(col)
	pass_root.add_child(sb)


# ==============================================================================
# 3. ICONIC LANDMARKS, STONE VIADUCT TUNNEL, WORKSHOPS & FUEL BAYS
# ==============================================================================
func _build_landmarks_and_services() -> void:
	var lm_root := Node3D.new()
	lm_root.name = "HistoricLandmarksAndServices"
	add_child(lm_root)

	# 1. Historisches Rathaus & 28m Clock Tower crowning the North side of Marktplatz!
	EuroTownArchitecture.build_historic_town_hall(lm_root, Vector3(0.0, 0.0, -49.5), 0.0)
	_reserve_circle(Vector2(0.0, -49.5), 18.5, "HistorischesRathaus")

	# 2. Alte Bergkapelle (Historic Stone Chapel overlooking Kirchplatz & Nordring!)
	EuroTownArchitecture.build_hillside_chapel(lm_root, Vector3(-28.0, 0.0, -202.0), 0.12)
	_reserve_circle(Vector2(-28.0, -202.0), 16.0, "AlteBergkapelle")

	# 3. Monumental 42m Stone Viaduct Archway ("Stadttor-Viadukt") spanning Rathausstrasse!
	# Road tangent at (-66, -90) runs almost N-S (slight angle ~0.06 rad)
	var viaduct_aabb := EuroTownArchitecture.build_stone_viaduct_archway(lm_root, Vector3(-66.0, 0.0, -90.0), 0.04)
	_reserve_circle(Vector2(-66.0, -90.0), 24.0, "StadttorViadukt")
	reverb_zones.append({
		"aabb": viaduct_aabb,
		"wet": 0.36,
		"room_size": 0.78,
		"damping": 0.24,
	})

	# 4. 3 Classic European Coachhouse Repair Workshops ("Meisterwerkstätten")!
	var ws_specs: Array[Dictionary] = [
		{"name": "MEISTERWERKSTATT AM SÜDTOR", "pos": Vector3(29.5, 0.0, 108.0),   "yaw": -PI * 0.52, "radius": 11.5},
		{"name": "GARAGE WEINMARKT 24H",       "pos": Vector3(-134.0, 0.0, 64.0),  "yaw": -2.45,      "radius": 11.0},
		{"name": "ALTE MÜHLE SERVICE",         "pos": Vector3(114.0, 0.0, 112.0),  "yaw": 0.65,       "radius": 11.5},
	]
	for ws in ws_specs:
		var wp: Vector3 = ws["pos"]
		EuroTownArchitecture.build_european_workshop(lm_root, wp, float(ws["yaw"]), str(ws["name"]))
		repair_workshops.append({"name": str(ws["name"]), "pos": wp, "radius": float(ws["radius"])})
		_reserve_circle(Vector2(wp.x, wp.z), 10.5, str(ws["name"]))

	# 5. 3 Classic European Roadside Fuel Stations (Nitro Refill — strictly clear of ALL roads & sidewalks!)
	var gs_specs: Array[Array] = [
		[Vector3(-118.0, 0.0, 128.0), -0.45], # Clean roadside forecourt off WeinbergRingWest (~14m clear of asphalt!)
		[Vector3(120.0, 0.0, -138.0), -2.70],
		[Vector3(196.0, 0.0, 24.0), -PI * 0.5],
	]
	for gsp in gs_specs:
		var gp: Vector3 = gsp[0]
		EuroTownArchitecture.build_classic_gas_station(lm_root, gp, float(gsp[1]))
		gas_stations.append(gp)
		_reserve_circle(Vector2(gp.x, gp.z), 10.5, "EuroGasStation")

	# 6. Walkable Asian Restaurant ("Seoul Lotus") + Owner NPC + Parked Peugeot 106 right on Lindenallee!
	asian_restaurant = AsianRestaurant.new()
	asian_restaurant.name = "SeoulLotusRestaurant"
	lm_root.add_child(asian_restaurant)
	asian_restaurant.build_restaurant(Vector3(-18.5, 0.0, 74.0), PI * 0.5)
	_reserve_circle(Vector2(-18.5, 74.0), 13.5, "SeoulLotusRestaurant")

	# 7. Walkable Cozy Player Home ("Dein Zuhause") right along Lindenallee across from spawn!
	player_home = PlayerHome.new()
	player_home.name = "PlayerHome"
	lm_root.add_child(player_home)
	player_home.build_home(Vector3(-9.5, 0.0, 108.0), PI * 0.44)
	_reserve_circle(Vector2(-9.5, 108.0), 14.5, "PlayerHome")

	# 8. 4 Walkable Living City Venues (Cafe Lindenhof, Midnight Tuning, Skyline Bar, Skyline Auto-Galerie)!
	walkable_venues = WalkableVenues.new()
	walkable_venues.name = "WalkableVenues"
	lm_root.add_child(walkable_venues)
	walkable_venues.build_all(self)


# ==============================================================================
# 4. 100+ CURVED-STREET-ALIGNED CLASSICAL EUROPEAN TOWNHOUSES, SHOPS & VILLAS
# ==============================================================================
func _build_european_town_buildings() -> void:
	var bld_root := Node3D.new()
	bld_root.name = "EuropeanTownBuildings"
	add_child(bld_root)

	var signs_root := Node3D.new()
	signs_root.name = "ShopSigns"
	bld_root.add_child(signs_root)

	# Spatial chunk batchers (6 geographic districts -> automatic frustum culling + ~60 total draw calls!)
	var chunks: Dictionary = {}
	var seed_counter := 1
	var shop_counter := 0

	# A. Ring the Historic Marktplatz Promenade with Curved Merchant Townhouses & Cafes!
	for i in range(20):
		var ang := (TAU * float(i)) / 20.0
		var dir2 := Vector2(cos(ang), sin(ang))
		var b_pos2 := dir2 * 45.2
		var w := 10.6 + float(i % 3) * 1.1
		var d := 10.2
		var yaw := atan2(-dir2.x, -dir2.y)
		var rad := maxf(w, d) * 0.52
		if not is_box_clear_of_roads(b_pos2, w * 0.5, d * 0.5, yaw, 1.2):
			continue
		if not _is_clear_of_placed_objects(b_pos2, rad, 0.35):
			continue
		var chunk_key := _get_chunk_key(b_pos2)
		if not chunks.has(chunk_key):
			chunks[chunk_key] = MeshBatcher.new()
		EuroTownArchitecture.add_european_townhouse(
			chunks[chunk_key], bld_root, signs_root,
			Vector3(b_pos2.x, 0.0, b_pos2.y), yaw,
			w, d, 2 + (seed_counter % 2), seed_counter, true, shop_counter
		)
		_reserve_circle(b_pos2, rad * 0.88, "MarktplatzHouse_%d" % seed_counter)
		# Place charming outdoor cafe bistro table right in front of Marktplatz shops!
		var bistro_p := b_pos2 - dir2 * (d * 0.5 + 3.2)
		if bistro_p.length() > 30.8:
			_bistro_table_positions.append(Vector3(bistro_p.x, 0.04, bistro_p.y))
		seed_counter += 1
		shop_counter += 1

	# B. Line BOTH Flanks of Every Curved European Avenue, Lane & Scenic Ring!
	for rinfo in _road_splines:
		var curve: Curve3D = rinfo["curve"]
		var total_len: float = float(rinfo["length"])
		var half_w: float = float(rinfo["width"]) * 0.5
		var zone: String = str(rinfo["zone"])
		var spacing := 12.6 if zone == "core_shop" else (14.8 if zone == "mixed" else 19.0)

		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			var dist := 14.0
			while dist < total_len - 14.0:
				var pt := curve.sample_baked(dist, true)
				var fwd := (curve.sample_baked(minf(total_len, dist + 1.5), true) - curve.sample_baked(maxf(0.0, dist - 1.5), true))
				fwd.y = 0.0
				fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
				var right := fwd.cross(Vector3.UP).normalized()
				var out_dir: Vector3 = right * side

				# Vary width, depth & stories naturally so EVERY house has its own silhouette!
				var w := 9.2 + float((seed_counter * 17) % 5) * 1.15
				var d := 8.6 + float((seed_counter * 13) % 4) * 0.85
				var setback := 0.5 if zone == "core_shop" else (1.8 if zone == "mixed" else 3.4)
				var offset := half_w + 3.35 + d * 0.5 + setback
				var b_pos3: Vector3 = Vector3(pt.x, 0.0, pt.z) + out_dir * offset
				var b_pos2 := Vector2(b_pos3.x, b_pos3.z)
				var face_dir: Vector3 = -out_dir
				var yaw := atan2(face_dir.x, face_dir.z)
				var rad := maxf(w, d) * 0.52

				if is_box_clear_of_roads(b_pos2, w * 0.5, d * 0.5, yaw, 1.0) and _is_clear_of_placed_objects(b_pos2, rad * 0.86, 0.35):
					var is_shop := (zone == "core_shop") or (zone == "mixed" and (seed_counter % 2 == 0)) or (zone == "villa" and (seed_counter % 5 == 0))
					var upper_floors := (2 + (seed_counter % 2)) if zone == "core_shop" else (1 + (seed_counter % 2))

					var ck := _get_chunk_key(b_pos2)
					if not chunks.has(ck):
						chunks[ck] = MeshBatcher.new()
					EuroTownArchitecture.add_european_townhouse(
						chunks[ck], bld_root, signs_root,
						b_pos3, yaw, w, d, upper_floors, seed_counter, is_shop, shop_counter
					)
					_reserve_circle(b_pos2, rad * 0.86, "EuroHouse_%d" % seed_counter)

					if is_shop and zone == "core_shop" and (seed_counter % 2 == 0):
						var pat: Vector3 = b_pos3 + face_dir * (d * 0.5 + 1.45)
						if not is_point_on_road_or_plaza(Vector2(pat.x, pat.z), 0.6):
							_bistro_table_positions.append(Vector3(pat.x, 0.16, pat.z))

					if is_shop:
						shop_counter += 1
					seed_counter += 1
				dist += spacing

	# C. Fill Interior Historic Courtyard Blocks & Residential Pockets so the town feels rich and cohesive!
	var pocket_centers: Array[Vector2] = [
		Vector2(-78, -22), Vector2(-108, -82), Vector2(-128, -24), Vector2(-108, 96),
		Vector2(-64, 108), Vector2(68, 78), Vector2(92, 42), Vector2(88, -88),
		Vector2(42, -114), Vector2(-12, -104), Vector2(114, -92), Vector2(-132, -118),
	]
	for pc in pocket_centers:
		var w := 10.4 + float((seed_counter * 11) % 4) * 1.2
		var d := 9.2 + float((seed_counter * 7) % 3) * 1.1
		var half_ext := Vector2(w * 0.5, d * 0.5)
		var rad := half_ext.length()
		if is_footprint_clear_of_roads(pc, half_ext, 2.5) and _is_clear_of_placed_objects(pc, rad, 1.5):
			var ck := _get_chunk_key(pc)
			if not chunks.has(ck):
				chunks[ck] = MeshBatcher.new()
			var yaw := float(seed_counter) * 0.72
			EuroTownArchitecture.add_european_townhouse(
				chunks[ck], bld_root, signs_root,
				Vector3(pc.x, 0.0, pc.y), yaw, w, d, 1 + (seed_counter % 2), seed_counter, false, 0
			)
			_reserve_circle(pc, rad * 0.86, "CourtyardVilla_%d" % seed_counter)
			seed_counter += 1

	# Commit each district chunk as batched ArrayMeshes (fast frustum culling + tiny draw call count!)
	for ck in chunks.keys():
		var chunk_node := Node3D.new()
		chunk_node.name = "District_%s" % str(ck)
		bld_root.add_child(chunk_node)
		var b: MeshBatcher = chunks[ck]
		b.commit_to_node(chunk_node, "EuroBld_" + str(ck), true, 360.0)


func _get_chunk_key(p: Vector2) -> String:
	var gx := int(floor(p.x / 135.0))
	var gz := int(floor(p.y / 135.0))
	return "%d_%d" % [gx, gz]


# ==============================================================================
# 5. CLASSIC WROUGHT-IRON LANTERNS, TREES, BISTRO TERRACES & STRING LIGHTS
# ==============================================================================
func _populate_street_lanterns_and_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202705

	# Place lanterns & multi-canopy linden/chestnut trees smoothly along EVERY curved street!
	for rinfo in _road_splines:
		var curve: Curve3D = rinfo["curve"]
		var total_len: float = float(rinfo["length"])
		var half_w: float = float(rinfo["width"]) * 0.5
		var zone: String = str(rinfo["zone"])
		var step := 22.0 if zone == "core_shop" else 28.0

		var idx := 0
		var dist := 14.0
		while dist < total_len - 14.0:
			var pt := curve.sample_baked(dist, true)
			var fwd := (curve.sample_baked(minf(total_len, dist + 1.5), true) - curve.sample_baked(maxf(0.0, dist - 1.5), true))
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
			var right := fwd.cross(Vector3.UP).normalized()
			var yaw := atan2(fwd.x, fwd.z)

			# Alternate sides for rhythmic European warm lantern pools & zero clutter!
			var side := 1.0 if (idx % 2 == 0) else -1.0
			var lpos3 := Vector3(pt.x, 0.16, pt.z) + right * (side * (half_w + 1.05))
			var lpos2 := Vector2(lpos3.x, lpos3.z)
			if not is_point_on_road_or_plaza(lpos2, 0.3):
				var face_in := yaw + (PI * 0.5 if side < 0.0 else -PI * 0.5)
				_lantern_transforms.append(Transform3D(Basis(Vector3.UP, face_in), lpos3))
				# Strategic bounded warm OmniLights (every other lantern in core, every 2nd on outer rings!)
				if (zone == "core_shop" and idx % 2 == 0) or (zone != "core_shop" and idx % 3 == 0):
					_lantern_light_positions.append(Vector3(pt.x, 5.4, pt.z) + right * (side * (half_w * 0.55)))

			# Lush European Linden/Chestnut Street Trees on opposite curb + scenic verges!
			var t_side := -side
			var tpos3 := Vector3(pt.x, 0.16, pt.z) + right * (t_side * (half_w + 2.25))
			var tpos2 := Vector2(tpos3.x, tpos3.z)
			if not is_point_on_road_or_plaza(tpos2, 0.5) and _is_clear_of_placed_objects(tpos2, 2.0, 0.3):
				_add_multi_canopy_tree(tpos3, rng.randf_range(0.88, 1.18), idx % 3, rng)
				_reserve_circle(tpos2, 1.8)

			# Occasional wooden park benches tucked along core sidewalks
			if zone == "core_shop" and idx % 3 == 1:
				var bpos := Vector3(pt.x, 0.16, pt.z) + right * (side * (half_w + 2.5))
				if not is_point_on_road_or_plaza(Vector2(bpos.x, bpos.z), 0.4):
					var byaw := atan2(-right.x * side, -right.z * side)
					_bench_transforms.append(Transform3D(Basis(Vector3.UP, byaw), bpos))

			idx += 1
			dist += step

	# Ring Marktplatz promenade with 8 classic wrought-iron lanterns, 6 park benches & 6 chestnut trees!
	for i in range(8):
		var a := (TAU * float(i)) / 8.0 + 0.18
		# Der Ring wird von Strassen gekreuzt: Laterne entlang des Rings verschieben, bis sie neben der Fahrbahn steht.
		var placed := false
		for shift in [0.0, 0.1, -0.1, 0.2, -0.2, 0.3, -0.3, 0.4, -0.4, 0.5, -0.5]:
			var aa: float = a + float(shift)
			var cand := Vector2(cos(aa) * 30.8, sin(aa) * 30.8)
			if not _is_on_road_segment(cand, 0.9):
				a = aa
				placed = true
				break
		if not placed:
			continue
		var p3 := Vector3(cos(a) * 30.8, 0.04, sin(a) * 30.8)
		_lantern_transforms.append(Transform3D(Basis(Vector3.UP, -a), p3))
		if i % 2 == 0:
			_lantern_light_positions.append(Vector3(cos(a) * 26.0, 5.4, sin(a) * 26.0))
	for i in range(6):
		var a := (TAU * float(i)) / 6.0 + 0.45
		var p2 := Vector2(cos(a) * 34.5, sin(a) * 34.5)
		if not is_point_on_road_or_plaza(p2, 1.2) and _is_clear_of_placed_objects(p2, 2.2, 0.5):
			_add_multi_canopy_tree(Vector3(p2.x, 0.04, p2.y), 1.08, i % 3, rng)
			_reserve_circle(p2, 2.2)

	# Romantic cypress groves & deciduous parks dotting green pockets and outer hills!
	for i in range(155):
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(52.0, 275.0)
		var tp2 := Vector2(cos(ang) * r, sin(ang) * r)
		if is_point_on_road_or_plaza(tp2, 5.5) or not _is_clear_of_placed_objects(tp2, 3.0, 0.9):
			continue
		if rng.randf() < 0.40:
			var sc := rng.randf_range(0.85, 1.48)
			var rot := rng.randf_range(0.0, TAU)
			_tree_species_xfs[3].append(Transform3D(Basis(Vector3.UP, rot).scaled(Vector3(sc, sc * rng.randf_range(0.95, 1.15), sc)), Vector3(tp2.x, 0.0, tp2.y)))
		else:
			_add_multi_canopy_tree(Vector3(tp2.x, 0.0, tp2.y), rng.randf_range(0.92, 1.42), i % 3, rng)
		_reserve_circle(tp2, 2.8)


func _add_multi_canopy_tree(pos: Vector3, sc: float, species_idx: int, rng: RandomNumberGenerator) -> void:
	var rot := rng.randf_range(0.0, TAU)
	var tilt_x := rng.randf_range(-0.04, 0.04)
	var tilt_z := rng.randf_range(-0.04, 0.04)
	var sy := sc * rng.randf_range(0.94, 1.12)
	var b := Basis.from_euler(Vector3(tilt_x, rot, tilt_z)).scaled(Vector3(sc, sy, sc))
	_tree_species_xfs[posmod(species_idx, 3)].append(Transform3D(b, pos))


func _commit_instanced_streetlife() -> void:
	var life_root := Node3D.new()
	life_root.name = "InstancedTownStreetlife"
	add_child(life_root)

	# 1. Classic Wrought-Iron European Street Lanterns (3 MultiMesh draw calls for the ENTIRE town!)
	# Strategic Warm Golden-Amber Streetlamp OmniLights (bounded + distance_fade for smooth M4 FPS!)
	var max_lights := mini(_lantern_light_positions.size(), 30)
	for i in range(max_lights):
		var ol := OmniLight3D.new()
		ol.position = _lantern_light_positions[i]
		ol.light_color = Color(1.0, 0.77, 0.44)
		ol.light_energy = 6.2
		ol.omni_range = 27.0
		ol.omni_attenuation = 1.28
		ol.shadow_enabled = false
		ol.distance_fade_enabled = true
		ol.distance_fade_begin = 88.0
		ol.distance_fade_length = 32.0
		life_root.add_child(ol)
		_lantern_lights.append(ol)

	# Optik + Kollision + Umfahr-Mechanik fuer alle Laternen (siehe street_lanterns.gd)
	if not _lantern_transforms.is_empty():
		StreetLanternsScript.build(life_root, _lantern_transforms, _lantern_lights)

	# 2. Photorealistic Multi-Branching European Trees & Layered-Bough Cypresses (4 MultiMesh draw calls total!)
	var species_names := ["RealisticLindenTrees", "RealisticMapleTrees", "RealisticBeechTrees", "RealisticAlpineCypresses"]
	for si in range(4):
		var raw_arr: Array = _tree_species_xfs[si]
		if raw_arr.is_empty():
			continue
		var typed: Array[Transform3D] = []
		for t in raw_arr:
			typed.append(t as Transform3D)
		var tree_mesh := RealisticTreeBuilder.get_tree_mesh(si)
		# Real dappled alpha-tested leaf shadows on roads, facades & cars!
		_make_multimesh(life_root, species_names[si], tree_mesh, typed, true, 320.0)
		if si == 3:
			# Zypressen standen bisher ohne Stamm-Kollision: man konnte durch die Baeume fahren.
			var cyp_body := StaticBody3D.new()
			cyp_body.name = "ZypressenKollision"
			for tx in typed:
				var sc3 := tx.basis.get_scale()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.55 * sc3.x
				cyl.height = 6.0 * sc3.y
				var ccs := CollisionShape3D.new()
				ccs.shape = cyl
				ccs.position = tx.origin + Vector3(0.0, cyl.height * 0.5, 0.0)
				cyp_body.add_child(ccs)
			life_root.add_child(cyp_body)

	# 4. Outdoor Cafe Bistro Tables, Chairs, Warm Table Candles & Park Benches (batched cleanly!)
	if not _bistro_table_positions.is_empty() or not _bench_transforms.is_empty():
		var b := MeshBatcher.new()
		var iron := MaterialLibrary.get_wrought_iron_material()
		var wood := MaterialLibrary.get_euro_wood_material(3)
		var cloth := MaterialLibrary.get_euro_wood_material(4)
		var candle := MaterialLibrary.get_warm_lantern_material(3.2)
		var umb := MaterialLibrary.get_euro_awning_material(0)

		for bp in _bistro_table_positions:
			var txf := Transform3D(Basis.IDENTITY, bp)
			# Kollision: Tisch + zwei Stuehle (Schirmstange ist duenn, bleibt ohne)
			b.add_collision_box(txf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0)), Vector3(1.05, 0.84, 1.05))
			for csx in [-0.72, 0.72]:
				b.add_collision_box(txf * Transform3D(Basis.IDENTITY, Vector3(csx, 0.45, 0.0)), Vector3(0.5, 0.9, 0.5))
			b.add_cylinder(iron, txf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.38, 0.0)), 0.24, 0.06, 0.76, 8, true)
			b.add_cylinder(cloth, txf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.78, 0.0)), 0.56, 0.56, 0.06, 12, true)
			b.add_cylinder(candle, txf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.89, 0.0)), 0.05, 0.05, 0.16, 6, true)
			# 2 bistro chairs flanking each table
			for sx in [-0.72, 0.72]:
				b.add_box(iron, txf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.24, 0.0)), Vector3(0.42, 0.46, 0.42), 0.5)
				b.add_box(wood, txf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.48, 0.0)), Vector3(0.44, 0.05, 0.44), 0.5)
				b.add_box(iron, txf * Transform3D(Basis.IDENTITY, Vector3(sx + signf(sx) * 0.20, 0.76, 0.0)), Vector3(0.05, 0.54, 0.42), 0.5)
			# Classic cafe parasol overhead!
			b.add_cylinder(wood, txf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.55, 0.0)), 0.04, 0.04, 1.8, 6, false)
			b.add_cylinder(umb, txf * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.48, 0.0)), 1.35, 0.08, 0.42, 10, false)

		for bxf in _bench_transforms:
			b.add_collision_box(bxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, -0.05)), Vector3(1.85, 1.0, 0.55))
			b.add_box(wood, bxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, 0.0)), Vector3(1.85, 0.08, 0.48), 0.5)
			b.add_box(wood, bxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.84, -0.22)), Vector3(1.85, 0.36, 0.07), 0.5)
			for sx in [-0.76, 0.76]:
				b.add_box(iron, bxf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.25, 0.0)), Vector3(0.08, 0.48, 0.46), 0.5)

		b.commit_to_node(life_root, "CafesAndBenches", false, 145.0)
		b.commit_collision(life_root, "CafesAndBenchesKollision")

	# 5. Real-World Urban Road Infrastructure (Manhole Covers, Curbside Storm Drains & Pedestrian Crosswalks!)
	_build_urban_road_infrastructure(life_root)


func _build_urban_road_infrastructure(parent: Node3D) -> void:
	var manhole_xfs: Array[Transform3D] = []
	var drain_xfs: Array[Transform3D] = []
	var crosswalk_xfs: Array[Transform3D] = []

	for rinfo in _road_splines:
		var curve: Curve3D = rinfo["curve"]
		var total_len: float = float(rinfo["length"])
		var half_w: float = float(rinfo["width"]) * 0.5
		var dist := 18.0
		var idx := 0
		while dist < total_len - 18.0:
			var pt := curve.sample_baked(dist, true)
			var fwd := (curve.sample_baked(minf(total_len, dist + 1.5), true) - curve.sample_baked(maxf(0.0, dist - 1.5), true))
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
			var right := fwd.cross(Vector3.UP).normalized()
			var yaw := atan2(fwd.x, fwd.z)

			# Skip inside plaza cobble circles
			var in_plaza := false
			for pl in _plazas:
				if Vector2(pt.x, pt.z).distance_to(pl["center"]) < float(pl["cobble_r"]) + 2.5:
					in_plaza = true
					break
			if not in_plaza:
				# Cast-iron sewer manhole cover offset inside right/left lane
				if idx % 2 == 0:
					var side_m := 1.0 if (idx % 4 == 0) else -1.0
					var mp := Vector3(pt.x, 0.036, pt.z) + right * (side_m * (half_w * 0.42))
					manhole_xfs.append(Transform3D(Basis(Vector3.UP, yaw), mp))
				# Roadside storm drain grate tucked flush against the stone curb
				for side_d in [-1.0, 1.0]:
					var sf: float = float(side_d)
					var dp: Vector3 = Vector3(pt.x, 0.036, pt.z) + right * (sf * (half_w - 0.34))
					drain_xfs.append(Transform3D(Basis(Vector3.UP, yaw), dp))

			dist += 24.0
			idx += 1

		# Weathered pedestrian crosswalk stripes near both plaza approaches of every street!
		for end_d in [26.0, total_len - 26.0]:
			if end_d <= 10.0 or end_d >= total_len - 10.0:
				continue
			var pt := curve.sample_baked(end_d, true)
			var in_plaza := false
			for pl in _plazas:
				if Vector2(pt.x, pt.z).distance_to(pl["center"]) < float(pl["cobble_r"]) + 1.8:
					in_plaza = true
					break
			if in_plaza:
				continue
			var fwd := (curve.sample_baked(minf(total_len, end_d + 1.5), true) - curve.sample_baked(maxf(0.0, end_d - 1.5), true))
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
			var right := fwd.cross(Vector3.UP).normalized()
			var yaw := atan2(fwd.x, fwd.z)
			var bars := maxi(4, int(floor((half_w * 2.0 - 1.4) / 1.05)))
			for bi in range(bars):
				var lat := -((float(bars) - 1.0) * 0.5) * 1.05 + float(bi) * 1.05
				var cp := Vector3(pt.x, 0.034, pt.z) + right * lat
				crosswalk_xfs.append(Transform3D(Basis(Vector3.UP, yaw), cp))

	var cast_iron := StandardMaterial3D.new()
	cast_iron.albedo_color = Color(0.16, 0.165, 0.175)
	cast_iron.metallic = 0.78
	cast_iron.roughness = 0.56

	if not manhole_xfs.is_empty():
		var mh := CylinderMesh.new()
		mh.top_radius = 0.36
		mh.bottom_radius = 0.38
		mh.height = 0.014
		mh.radial_segments = 14
		mh.material = cast_iron
		_make_multimesh(parent, "RoadManholeCovers", mh, manhole_xfs, false, 115.0)

	if not drain_xfs.is_empty():
		var dg := BoxMesh.new()
		dg.size = Vector3(0.42, 0.012, 0.62)
		dg.material = cast_iron
		_make_multimesh(parent, "RoadStormDrains", dg, drain_xfs, false, 105.0)

	if not crosswalk_xfs.is_empty():
		var cw_mat := StandardMaterial3D.new()
		cw_mat.albedo_color = Color(0.76, 0.78, 0.80, 0.82)
		cw_mat.roughness = 0.68
		cw_mat.metallic = 0.0
		cw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var cw_m := BoxMesh.new()
		cw_m.size = Vector3(0.48, 0.008, 2.85)
		cw_m.material = cw_mat
		_make_multimesh(parent, "PedestrianCrosswalks", cw_m, crosswalk_xfs, false, 160.0)


func _make_multimesh(parent: Node3D, node_name: String, mesh: Mesh, xfs: Array[Transform3D], shadows: bool, vis_end: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
	parent.add_child(mmi)


func _build_festoon_string_lights() -> void:
	# Romantic warm European overhead festoon string lights across Marktplatz & Baeckergasse!
	var bulb_xfs: Array[Transform3D] = []
	var strands: Array[Array] = [
		[Vector3(-31.0, 6.2, 8.0),   Vector3(-24.0, 6.2, 22.0)],
		[Vector3(31.0, 6.2, 8.0),    Vector3(24.0, 6.2, 22.0)],
		[Vector3(-24.0, 6.2, -22.0), Vector3(-31.0, 6.2, -8.0)],
		[Vector3(24.0, 6.2, -22.0),  Vector3(31.0, 6.2, -8.0)],
		[Vector3(-12.0, 6.4, 34.0),  Vector3(12.0, 6.4, 34.0)],
		[Vector3(-8.0, 6.4, 62.0),   Vector3(10.0, 6.4, 62.0)],
		[Vector3(-56.0, 6.2, 16.0),  Vector3(-48.0, 6.2, 34.0)],
		[Vector3(-96.0, 6.2, 30.0),  Vector3(-88.0, 6.2, 48.0)],
	]
	for st in strands:
		var a: Vector3 = st[0]
		var b: Vector3 = st[1]
		var count := 11
		for i in range(count):
			var u := float(i) / float(count - 1)
			var p := a.lerp(b, u)
			p.y -= sin(u * PI) * 0.85 # natural graceful catenary sag!
			bulb_xfs.append(Transform3D(Basis.IDENTITY, p))

	var bulb := SphereMesh.new()
	bulb.radius = 0.095
	bulb.height = 0.19
	bulb.radial_segments = 6
	bulb.rings = 4
	bulb.material = MaterialLibrary.get_warm_lantern_material(4.8)
	_make_multimesh(self, "WarmFestoonStringLights", bulb, bulb_xfs, false, 170.0)


func _build_destructible_town_props() -> void:
	# Bounded zero-idle-CPU destructible stone bollards & street signs around Marktplatz & Lindenallee!
	var props := Node3D.new()
	props.name = "DestructibleTownProps"
	add_child(props)

	var spots: Array[Array] = [
		[DestructibleProp.PropType.BOLLARD, Vector3(-15.8, 0.16, 48.0)],
		[DestructibleProp.PropType.BOLLARD, Vector3(-15.8, 0.16, 45.0)],
		[DestructibleProp.PropType.BOLLARD, Vector3(8.5, 0.16, 48.0)],
		[DestructibleProp.PropType.BOLLARD, Vector3(8.5, 0.16, 45.0)],
		[DestructibleProp.PropType.STREET_SIGN, Vector3(12.2, 0.16, 76.0)],
		[DestructibleProp.PropType.TRASH_BIN, Vector3(-11.2, 0.16, 78.0)],
		[DestructibleProp.PropType.TRAFFIC_CONE, Vector3(22.5, 0.04, 102.0)],
		[DestructibleProp.PropType.TRAFFIC_CONE, Vector3(22.5, 0.04, 105.0)],
	]
	for sp in spots:
		var spos: Vector3 = sp[1] as Vector3
		if is_point_on_road_or_plaza(Vector2(spos.x, spos.z), 0.6):
			continue
		var p := DestructibleProp.new()
		props.add_child(p)
		p.setup(int(sp[0]), spos, 0.0)


# ==============================================================================
# 6. PRE-BAKED REFLECTION PROBES, WORLD BOUNDARY & COLLECTOR GARAGE SHOWROOM
# ==============================================================================
func _build_reflection_probes() -> void:
	# Disabled static UPDATE_ONCE probes so Forward+ uses 100% LIVE dynamic Sky Radiance + SSR
	# across all 24h times of day (Sunrise, Sunny Day, Golden Hour Sunset, Starry Night & Storms)
	# with ZERO stale baked color mismatch on asphalt & cobblestones!
	pass


func _build_perimeter_boundary() -> void:
	# Ersetzt durch PhysicalBoundaries: sichtbare Leitplanken, Betonwände und
	# Baumreihen mit echter Kollision. Hier gibt es keine unsichtbaren Wände mehr.
	pass


func _build_garage_showroom() -> void:
	# Classy Vaulted European Collector's Underground Garage Showroom!
	var grg := Node3D.new()
	grg.name = "UndergroundGarageShowroom"
	grg.position = garage_showroom_pos
	add_child(grg)
	reverb_zones.append({
		"aabb": AABB(garage_showroom_pos - Vector3(14.0, 2.0, 14.0), Vector3(28.0, 10.0, 28.0)),
		"wet": 0.36,
		"room_size": 0.62,
		"damping": 0.40,
	})

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.11, 0.12, 0.15)
	floor_mat.metallic = 0.22
	floor_mat.roughness = 0.10
	floor_mat.clearcoat_enabled = true
	floor_mat.clearcoat = 0.94

	var wall_mat := MaterialLibrary.get_euro_stone_material(Color(0.42, 0.41, 0.40))
	var warm_strip := MaterialLibrary.get_warm_lantern_material(3.8)
	var cool_strip := MaterialLibrary.get_neon_material(Color(0.55, 0.80, 1.0), 3.4)

	_create_solid_box(grg, Vector3(26.0, 1.0, 26.0), Vector3(0.0, -0.5, 0.0), floor_mat)
	_create_solid_box(grg, Vector3(26.0, 1.0, 26.0), Vector3(0.0, 7.2, 0.0), wall_mat)
	_create_solid_box(grg, Vector3(26.0, 8.0, 1.0), Vector3(0.0, 3.6, -13.0), wall_mat)
	_create_solid_box(grg, Vector3(26.0, 8.0, 1.0), Vector3(0.0, 3.6, 13.0), wall_mat)
	_create_solid_box(grg, Vector3(1.0, 8.0, 26.0), Vector3(-13.0, 3.6, 0.0), wall_mat)
	_create_solid_box(grg, Vector3(1.0, 8.0, 26.0), Vector3(13.0, 3.6, 0.0), wall_mat)

	for i in range(24):
		var a := (TAU / 24.0) * float(i)
		var seg := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.82, 0.05, 0.14)
		seg.mesh = sm
		seg.material_override = warm_strip
		seg.position = Vector3(cos(a) * 3.6, 0.03, sin(a) * 3.6)
		seg.rotation.y = -a + PI * 0.5
		grg.add_child(seg)

	for sx in [-3.6, 0.0, 3.6]:
		var tube := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.24, 0.14, 14.0)
		tube.mesh = tm
		tube.material_override = warm_strip if sx == 0.0 else cool_strip
		tube.position = Vector3(sx, 6.4, 0.0)
		grg.add_child(tube)

	var key_light := OmniLight3D.new()
	key_light.position = Vector3(0.0, 5.4, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.90)
	key_light.light_energy = 11.5
	key_light.omni_range = 28.0
	grg.add_child(key_light)

	var rim_l := OmniLight3D.new()
	rim_l.position = Vector3(-6.2, 2.8, -5.0)
	rim_l.light_color = Color(0.68, 0.84, 1.0)
	rim_l.light_energy = 6.5
	rim_l.omni_range = 20.0
	grg.add_child(rim_l)

	var rim_r := OmniLight3D.new()
	rim_r.position = Vector3(6.2, 2.8, 5.0)
	rim_r.light_color = Color(1.0, 0.80, 0.52)
	rim_r.light_energy = 6.5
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
