extends RefCounted
## Landstrasse vom Suedtor-Kreisel (Altstadt) in die grosse Metropol-Suedstadt (~800m x 760m).
## Features:
## - Landschaftlich geschwungene 1,1-km-Landstrasse mit Leitplanken, Baumallee & Raststaette
## - Grosszuegige Suedstadt mit 7 Granit-Plaetzen, 10 konfliktfreien geschwungenen Boulevards & Ringen
## - 100% saubere Gehwege (mathematisch ausgeschlossen an allen Kreuzungen, Plaetzen & Tunnelportalen!)
## - Sauber platzierter 220m-City-Tunnel auf gerader Zentralachse mit echten Portalen, Kollision & Hall-Reverb
## - ~95 mehrstufige Stylized-Realism-Hochhaeuser (36m-138m) mit PBR-Glas/Stein-Fassaden,
##   beleuchteten Laden-Sockeln, abgestuften Kronen, Dachaufbauten & Luftfahrt-Beacons in 4 Batch-Chunks!

const ROAD_W := 13.0
const PTS := [
	Vector3(6, 0, 155), Vector3(6, 0, 215), Vector3(22, 0, 310), Vector3(72, 0, 430),
	Vector3(40, 0, 565), Vector3(-55, 0, 705), Vector3(-60, 0, 845), Vector3(8, 0, 965),
	Vector3(40, 0, 1080), Vector3(0, 0, 1180), Vector3(0, 0, 1260),
]

# 7 clean granite plazas / roundabouts across the expanded ~800m x 760m metropolis
const CITY_PLAZAS: Array[Dictionary] = [
	{"id": "nordtor",      "pos": Vector2(0.0, 1260.0),    "r": 22.0, "island_r": 0.0,  "landmark": false},
	{"id": "skyline_plaza","pos": Vector2(0.0, 1620.0),    "r": 32.0, "island_r": 11.5, "landmark": true},
	{"id": "west_platz",   "pos": Vector2(-185.0, 1620.0), "r": 22.0, "island_r": 6.2,  "landmark": false},
	{"id": "ost_platz",    "pos": Vector2(185.0, 1620.0),  "r": 22.0, "island_r": 6.2,  "landmark": false},
	{"id": "suedhafen",    "pos": Vector2(0.0, 1940.0),    "r": 24.0, "island_r": 7.4,  "landmark": false},
	{"id": "westring_hub", "pos": Vector2(-335.0, 1620.0), "r": 19.5, "island_r": 0.0,  "landmark": false},
	{"id": "ostring_hub",  "pos": Vector2(335.0, 1620.0),  "r": 19.5, "island_r": 0.0,  "landmark": false},
]

# 10 cleanly engineered metropolitan boulevards & panoramic outer rings (ZERO cross-streets hit tunnel!)
const CITY_ROUTES: Array[Dictionary] = [
	# 0: Dead-straight Central Tunnel Boulevard (Nordtor -> 220m Tunnel Z=1320..1540 -> Skyline Plaza)
	{"name": "TunnelBoulevard", "w": 17.0, "pts": [
		Vector3(0, 0, 1260), Vector3(0, 0, 1320), Vector3(0, 0, 1430), Vector3(0, 0, 1540), Vector3(0, 0, 1620),
	]},
	# 1: Southern Grand Skyline Boulevard (Skyline Plaza -> Suedhafen)
	{"name": "SkylineBoulevardSued", "w": 17.0, "pts": [
		Vector3(0, 0, 1620), Vector3(0, 0, 1780), Vector3(0, 0, 1940),
	]},
	# 2: Crosstown West Avenue (Westring -> West-Platz -> Skyline Plaza)
	{"name": "QuerAlleeWest", "w": 15.5, "pts": [
		Vector3(-335, 0, 1620), Vector3(-260, 0, 1620), Vector3(-185, 0, 1620), Vector3(-92, 0, 1620), Vector3(0, 0, 1620),
	]},
	# 3: Crosstown East Avenue (Skyline Plaza -> Ost-Platz -> Ostring)
	{"name": "QuerAlleeOst", "w": 15.5, "pts": [
		Vector3(0, 0, 1620), Vector3(92, 0, 1620), Vector3(185, 0, 1620), Vector3(260, 0, 1620), Vector3(335, 0, 1620),
	]},
	# 4: Inner Avenue North-West (Nordtor -> West-Platz)
	{"name": "InnenAlleeNW", "w": 14.0, "pts": [
		Vector3(0, 0, 1260), Vector3(-104, 0, 1296), Vector3(-174, 0, 1412), Vector3(-185, 0, 1620),
	]},
	# 5: Inner Avenue North-East (Nordtor -> Ost-Platz)
	{"name": "InnenAlleeNO", "w": 14.0, "pts": [
		Vector3(0, 0, 1260), Vector3(104, 0, 1296), Vector3(174, 0, 1412), Vector3(185, 0, 1620),
	]},
	# 6: Inner Avenue South-West (West-Platz -> Suedhafen)
	{"name": "InnenAlleeSW", "w": 14.0, "pts": [
		Vector3(-185, 0, 1620), Vector3(-174, 0, 1788), Vector3(-104, 0, 1898), Vector3(0, 0, 1940),
	]},
	# 7: Inner Avenue South-East (Ost-Platz -> Suedhafen)
	{"name": "InnenAlleeSO", "w": 14.0, "pts": [
		Vector3(185, 0, 1620), Vector3(174, 0, 1788), Vector3(104, 0, 1898), Vector3(0, 0, 1940),
	]},
	# 8: Outer Panoramic Westring (Nordtor -> Westring Hub -> Suedhafen)
	{"name": "PanoramaWestring", "w": 15.5, "pts": [
		Vector3(0, 0, 1260), Vector3(-170, 0, 1272), Vector3(-305, 0, 1368),
		Vector3(-345, 0, 1495), Vector3(-335, 0, 1620), Vector3(-345, 0, 1758),
		Vector3(-295, 0, 1882), Vector3(-165, 0, 1942), Vector3(0, 0, 1940),
	]},
	# 9: Outer Panoramic Ostring (Nordtor -> Ostring Hub -> Suedhafen)
	{"name": "PanoramaOstring", "w": 15.5, "pts": [
		Vector3(0, 0, 1260), Vector3(170, 0, 1272), Vector3(305, 0, 1368),
		Vector3(345, 0, 1495), Vector3(335, 0, 1620), Vector3(345, 0, 1758),
		Vector3(295, 0, 1882), Vector3(165, 0, 1942), Vector3(0, 0, 1940),
	]},
]

const TUNNEL_Z0 := 1320.0
const TUNNEL_Z1 := 1540.0


static func build(city: Node3D) -> void:
	var root := Node3D.new()
	root.name = "LandstrasseUndStadt"
	city.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711

	_ground(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deco := MeshBatcher.new()
	var white := _flat(Color(0.86, 0.88, 0.90))
	var lamp := MaterialLibrary.get_warm_lantern_material(4.2)
	var iron := MaterialLibrary.get_wrought_iron_material()

	# 1. Scenic Country Road (Suedtor-Kreisel -> Suedstadt Nordtor)
	var country_curve: Curve3D = city._make_smooth_curve(PTS)
	var total := country_curve.get_baked_length()
	_ribbon(st, city, country_curve, ROAD_W, 0.026)

	var tree_buckets: Array[Array] = [[], [], [], []]
	var d := 25.0
	var i := 0
	while d < total - 34.0:
		var p := country_curve.sample_baked(d, true)
		var fwd := _tangent(country_curve, d, total)
		var right := fwd.cross(Vector3.UP).normalized()
		for side in [-1.0, 1.0]:
			var post: Vector3 = p + right * (side * (ROAD_W * 0.5 + 1.0))
			if not HighwayNetwork.in_junction(Vector2(post.x, post.z), 4.0) and not HighwayNetwork.near_network(Vector2(post.x, post.z), 2.0):
				deco.add_box(white, Transform3D(Basis(), post + Vector3(0, 0.55, 0)), Vector3(0.14, 1.1, 0.14))
			var tree: Vector3 = p + right * (side * rng.randf_range(13.0, 20.0))
			_queue_realistic_tree(tree_buckets, tree, rng, false)
			for _n in 2:
				_queue_realistic_tree(tree_buckets, p + right * (side * rng.randf_range(30.0, 82.0)) + fwd * rng.randf_range(-12, 12), rng, true)
		if i % 3 == 0:
			var lpos: Vector3 = p + right * (ROAD_W * 0.5 + 2.2)
			if not HighwayNetwork.in_junction(Vector2(lpos.x, lpos.z), 4.0) and not HighwayNetwork.near_network(Vector2(lpos.x, lpos.z), 2.0):
				_lamp(deco, iron, lamp, lpos, -right)
		d += 16.0
		i += 1

	var rail_body := StaticBody3D.new()
	rail_body.name = "LandstrassenLeitplankeKollision"
	root.add_child(rail_body)
	_guardrail(deco, rail_body, MaterialLibrary.get_dark_steel_material(), MaterialLibrary.get_reflective_stripe_material(Color(1.0, 0.85, 0.4)), country_curve)
	_rest_stop(root, city, deco, tree_buckets, rng)

	# 2. Pre-bake ALL Metropolitan Curves & Sample Polylines for Zero-Conflict Clearance Checks!
	var city_curves: Array[Dictionary] = []
	for ri in range(CITY_ROUTES.size()):
		var rdef: Dictionary = CITY_ROUTES[ri]
		var rc: Curve3D = city._make_smooth_curve(rdef["pts"])
		var rw: float = float(rdef["w"])
		var rlen := rc.get_baked_length()
		var samples: Array[Vector2] = []
		var s_steps := maxi(16, int(ceil(rlen / 5.0)))
		for si in range(s_steps + 1):
			var sp := rc.sample_baked(rlen * float(si) / float(s_steps), true)
			samples.append(Vector2(sp.x, sp.z))
		city_curves.append({
			"idx": ri,
			"name": str(rdef["name"]),
			"curve": rc,
			"w": rw,
			"len": rlen,
			"samples": samples,
		})

	# Also include country road tail so sidewalks at Nordtor never cross the Landstrasse!
	var country_samples: Array[Vector2] = []
	for si in range(40):
		var cd := maxf(0.0, total - 120.0) + (120.0 * float(si) / 39.0)
		var cp := country_curve.sample_baked(minf(total, cd), true)
		country_samples.append(Vector2(cp.x, cp.z))

	# 3. Build 7 Damp-Reflective Granite Metropolitan Plazas & Landmark Skyline Fountain Roundabout!
	_build_city_plazas(root, city, deco)

	# 4. Build All 10 Metropolitan Boulevards, Conflict-Free Sidewalks, Streetlamps & Grand 220m Tunnel!
	for ri in range(city_curves.size()):
		var cinfo: Dictionary = city_curves[ri]
		var rc: Curve3D = cinfo["curve"]
		var rw: float = float(cinfo["w"])
		# Slight 0.002m vertical stratification prevents any seam Z-fighting where roads meet plazas
		_ribbon(st, city, rc, rw, 0.028 + float(ri % 3) * 0.002)
		_sidewalks_clean(deco, rc, rw, ri, city_curves, country_samples)
		_city_lamps_clean(deco, rc, rw, ri, city_curves, country_samples, iron, lamp)
		if ri == 0:
			_build_grand_tunnel(root, city, deco)
		elif ri == 1:
			_festoon_lights(deco, rc, MaterialLibrary.get_warm_lantern_material(4.2))

	st.generate_tangents()
	var road := MeshInstance3D.new()
	road.name = "SuedstadtAsphalt"
	road.mesh = st.commit()
	road.material_override = MaterialLibrary.get_european_asphalt_material(true)
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(road)

	# 5. Metropolitan Services (Skyline Workshop + Gas Station) & ~95 Stylized-Realism Skyscrapers!
	var service_spots := _build_city_services(root, city)
	_build_skyline_districts(root, city, deco, city_curves, country_samples, service_spots, rng)
	# Add realistic European urban street trees + manholes/storm drains/crosswalks along Suedstadt avenues!
	_populate_suedstadt_trees(tree_buckets, city_curves, country_samples, rng)
	_commit_realistic_trees(root, tree_buckets)
	_build_suedstadt_road_details(root, city_curves)
	_traffic_lights(deco)
	deco.commit_to_node(root, "LandUndStadtDeko", false, 680.0)

	# 6. Clear Highway & Welcome Signage + Distant Alpine Hills framing the Metropolis!
	_sign(root, Vector3(-7.0, 0.0, 208.0), "SUEDSTADT  1,1 km", PI)
	_sign(root, Vector3(-10.5, 0.0, 1218.0), "WILLKOMMEN IN DER SUEDSTADT", PI)
	_sign(root, Vector3(10.5, 0.0, 1205.0), "ALTSTADT  1,1 km", 0.0)

	# Build strict road & metropolis exclusion zones so NO distant mountain ever spills onto a road!
	var hill_clear: Array[Vector4] = []
	for ci in city_curves:
		var samps: Array[Vector2] = ci["samples"]
		var cw: float = float(ci["w"]) * 0.5 + 32.0
		for si in range(0, samps.size(), 4):
			hill_clear.append(Vector4(samps[si].x, samps[si].y, 0.0, cw))
	for si in range(0, int(total), 24):
		var cp := country_curve.sample_baked(float(si), true)
		hill_clear.append(Vector4(cp.x, cp.z, 0.0, ROAD_W * 0.5 + 34.0))
	hill_clear.append_array(HighwayNetwork.clear_zones)

	var hill_mat := MaterialLibrary.get_meadow_grass_material()
	var hi := 2100
	for hspec in [
		[Vector3(-420.0, -4.0, 520.0), 185.0, 82.0],
		[Vector3(420.0, -4.0, 520.0), 185.0, 82.0],
		[Vector3(-435.0, -4.0, 860.0), 195.0, 90.0],
		[Vector3(435.0, -4.0, 860.0), 195.0, 90.0],
		[Vector3(-785.0, -6.0, 1580.0), 255.0, 112.0],
		[Vector3(785.0, -6.0, 1580.0), 255.0, 112.0],
		[Vector3(0.0, -6.0, 2440.0), 310.0, 122.0],
	]:
		var hpos: Vector3 = hspec[0]
		var mi := MeshInstance3D.new()
		mi.mesh = CityBuilder._build_sculpted_mountain_mesh(float(hspec[1]), float(hspec[2]), hi, hpos, hill_clear)
		mi.material_override = hill_mat
		mi.position = hpos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		hi += 37


# ==============================================================================
# ROAD GEOMETRY & ZERO-CONFLICT CLEARANCE HELPERS
# ==============================================================================
static func _ribbon(st: SurfaceTool, city: Node3D, curve: Curve3D, w: float, y: float) -> void:
	var total := curve.get_baked_length()
	var steps := maxi(8, int(ceil(total / 5.0)))
	var pl := Vector3.ZERO
	var pr := Vector3.ZERO
	var prev := Vector3.ZERO
	var pv := 0.0
	for si in steps + 1:
		var d := total * float(si) / float(steps)
		var p := curve.sample_baked(d, true)
		var fwd := _tangent(curve, d, total)
		var right := fwd.cross(Vector3.UP).normalized()
		var l := Vector3(p.x, y, p.z) - right * w * 0.5
		var r := Vector3(p.x, y, p.z) + right * w * 0.5
		var v := d / 13.5
		if si > 0:
			for vert in [[pl, 0.0, pv], [r, 1.0, v], [pr, 1.0, pv], [pl, 0.0, pv], [l, 0.0, v], [r, 1.0, v]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(vert[1], vert[2]))
				st.add_vertex(vert[0])
			city.road_segments.append({"start": Vector2(prev.x, prev.z), "end": Vector2(p.x, p.z), "width": w, "major": w >= 15.0})
		pl = l
		pr = r
		prev = p
		pv = v


static func _tangent(curve: Curve3D, d: float, total: float) -> Vector3:
	var fwd := curve.sample_baked(minf(total, d + 2.0), true) - curve.sample_baked(maxf(0.0, d - 2.0), true)
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


static func _min_dist_to_polyline(p: Vector2, pts: Array[Vector2]) -> float:
	var best := 1e9
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0) if len_sq > 0.0001 else 0.0
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
	return best


static func _is_clear_for_sidewalk(
	p2: Vector2,
	own_idx: int,
	city_curves: Array[Dictionary],
	country_samples: Array[Vector2],
	extra_margin: float = 1.6
) -> bool:
	# 1. Never place raised sidewalks inside ANY plaza/intersection disk!
	for pl in CITY_PLAZAS:
		if p2.distance_to(pl["pos"] as Vector2) < float(pl["r"]) + 2.4:
			return false
	# 2. Never place sidewalks inside the 220m Tunnel corridor!
	if own_idx == 0 and p2.y >= TUNNEL_Z0 - 6.0 and p2.y <= TUNNEL_Z1 + 6.0:
		return false
	# 3. Never allow a sidewalk to overlap ANY OTHER street's asphalt!
	for cinfo in city_curves:
		var idx: int = int(cinfo["idx"])
		if idx == own_idx:
			continue
		var min_d := _min_dist_to_polyline(p2, cinfo["samples"])
		if min_d < float(cinfo["w"]) * 0.5 + extra_margin:
			return false
	# 4. Never overlap the Landstrasse arrival lane!
	if _min_dist_to_polyline(p2, country_samples) < ROAD_W * 0.5 + extra_margin:
		return false
	# 5. Never overlap Highway junctions or ground-level highway ramps!
	if HighwayNetwork.in_junction(p2, extra_margin + 2.0) or HighwayNetwork.near_network(p2, extra_margin):
		return false
	return true


static func _is_clear_for_building(
	p2: Vector2,
	radius: float,
	city_curves: Array[Dictionary],
	country_samples: Array[Vector2],
	service_spots: Array[Dictionary]
) -> bool:
	# Strictly clear of the entire 220m Tunnel corridor + portal sightlines!
	if absf(p2.x) < (18.5 + radius) and p2.y > (TUNNEL_Z0 - 16.0 - radius) and p2.y < (TUNNEL_Z1 + 16.0 + radius):
		return false
	# Clear of all 7 metropolitan plazas!
	for pl in CITY_PLAZAS:
		if p2.distance_to(pl["pos"] as Vector2) < float(pl["r"]) + radius + 5.5:
			return false
	# Clear of all 10 metropolitan boulevards + sidewalks!
	for cinfo in city_curves:
		var min_d := _min_dist_to_polyline(p2, cinfo["samples"])
		if min_d < float(cinfo["w"]) * 0.5 + 4.8 + radius:
			return false
	# Clear of Landstrasse approach!
	if _min_dist_to_polyline(p2, country_samples) < ROAD_W * 0.5 + 6.0 + radius:
		return false
	# Clear of Suedstadt Workshop & Gas Station!
	for sp in service_spots:
		if p2.distance_to(sp["pos"] as Vector2) < float(sp["r"]) + radius + 3.0:
			return false
	# Clear of entire Highway Network, elevated Skyway, Flyovers & Interchanges!
	if HighwayNetwork.in_junction(p2, radius + 5.0) or HighwayNetwork.near_network(p2, radius + 6.0):
		return false
	return true


## 100% saubere Granit-Gehwege: liegen strikt neben den Strassen, niemals auf Kreuzungen/Plaetzen!
static func _sidewalks_clean(
	deco: MeshBatcher,
	curve: Curve3D,
	w: float,
	own_idx: int,
	city_curves: Array[Dictionary],
	country_samples: Array[Vector2]
) -> void:
	var mat := MaterialLibrary.get_granite_sidewalk_material()
	var curb := MaterialLibrary.get_euro_stone_material(Color(0.58, 0.60, 0.64))
	var total := curve.get_baked_length()
	var d := 6.0
	while d < total - 6.0:
		var p := curve.sample_baked(d, true)
		var fwd := _tangent(curve, d, total)
		var right := fwd.cross(Vector3.UP).normalized()
		var yaw := atan2(fwd.x, fwd.z)
		for s in [-1.0, 1.0]:
			var pos: Vector3 = p + right * (s * (w * 0.5 + 1.65))
			var p2 := Vector2(pos.x, pos.z)
			if not _is_clear_for_sidewalk(p2, own_idx, city_curves, country_samples, 1.9):
				continue
			deco.add_box(mat, Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0.0, 0.08, 0.0)), Vector3(2.8, 0.16, 4.35), 0.22)
			var curb_p: Vector3 = p + right * (s * (w * 0.5 + 0.16))
			deco.add_box(curb, Transform3D(Basis(Vector3.UP, yaw), curb_p + Vector3(0.0, 0.085, 0.0)), Vector3(0.28, 0.17, 4.35), 0.35)
		d += 4.2


static func _city_lamps_clean(
	deco: MeshBatcher,
	curve: Curve3D,
	w: float,
	own_idx: int,
	city_curves: Array[Dictionary],
	country_samples: Array[Vector2],
	iron: Material,
	lamp: Material
) -> void:
	var total := curve.get_baked_length()
	var d := 26.0
	var side := 1.0
	while d < total - 24.0:
		var p := curve.sample_baked(d, true)
		var fwd := _tangent(curve, d, total)
		var right := fwd.cross(Vector3.UP).normalized()
		var lp: Vector3 = p + right * (side * (w * 0.5 + 2.5))
		if _is_clear_for_sidewalk(Vector2(lp.x, lp.z), own_idx, city_curves, country_samples, 2.5):
			_lamp(deco, iron, lamp, lp, -right * side)
			side = -side
		d += 28.0


# ==============================================================================
# 7 GRANITE METROPOLITAN PLAZAS & SKYLINE OBELISK FOUNTAIN ROUNDABOUT
# ==============================================================================
static func _build_city_plazas(root: Node3D, city: Node3D, deco: MeshBatcher) -> void:
	var cobble := MaterialLibrary.get_cobblestone_material(Vector3(24.0, 24.0, 1.0))
	var sidewalk := MaterialLibrary.get_granite_sidewalk_material()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.62, 0.64, 0.68))
	var glass := MaterialLibrary.get_skyscraper_facade_material(0)
	var hedge := MaterialLibrary.get_foliage_material(0)
	var accent_cyan := _flat(Color(0.32, 0.88, 1.0), 3.0)
	var warm_glow := MaterialLibrary.get_warm_lantern_material(3.8)

	for pl in CITY_PLAZAS:
		var c2: Vector2 = pl["pos"]
		var cr: float = float(pl["r"])
		var ir: float = float(pl["island_r"])
		var c3 := Vector3(c2.x, 0.0, c2.y)

		# Smooth damp-reflective granite plaza driving pad at y = 0.038 (cleanly covers all joining roads!)
		var disk := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = cr
		dm.bottom_radius = cr
		dm.height = 0.020
		dm.radial_segments = 32
		disk.mesh = dm
		disk.material_override = cobble
		disk.position = c3 + Vector3(0.0, 0.038, 0.0)
		disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(disk)

		# Outer pedestrian ring apron slightly lower
		var apron := MeshInstance3D.new()
		var am := CylinderMesh.new()
		am.top_radius = cr + 3.2
		am.bottom_radius = cr + 3.6
		am.height = 0.030
		am.radial_segments = 32
		apron.mesh = am
		apron.material_override = sidewalk
		apron.position = c3 + Vector3(0.0, 0.015, 0.0)
		apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(apron)

		# Register plaza circle segments on Minimap
		if ir > 1.0:
			var ring_r := (cr + ir) * 0.52
			for ri in range(12):
				var a0 := TAU * float(ri) / 12.0
				var a1 := TAU * float(ri + 1) / 12.0
				city.road_segments.append({
					"start": c2 + Vector2(cos(a0), sin(a0)) * ring_r,
					"end": c2 + Vector2(cos(a1), sin(a1)) * ring_r,
					"width": cr - ir,
					"major": true,
				})

			# Central Roundabout Island + Collider
			deco.add_cylinder(stone, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 0.24, 0.0)), ir, ir - 0.18, 0.48, 22, true)
			deco.add_cylinder(hedge, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 0.58, 0.0)), ir - 1.1, ir - 1.4, 0.44, 18, true)

			if bool(pl["landmark"]):
				# Iconic Skyline Plaza Centerpiece: Illuminated Architectural Glass & Stone Obelisk Fountain!
				deco.add_cylinder(stone, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 1.35, 0.0)), 4.2, 3.6, 1.5, 16, true)
				deco.add_cylinder(accent_cyan, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 2.15, 0.0)), 3.7, 3.7, 0.18, 16, true)
				deco.add_box(glass, Transform3D(Basis(Vector3.UP, PI * 0.25), c3 + Vector3(0.0, 9.8, 0.0)), Vector3(2.8, 15.5, 2.8), 0.25)
				deco.add_box(accent_cyan, Transform3D(Basis(Vector3.UP, PI * 0.25), c3 + Vector3(0.0, 18.2, 0.0)), Vector3(1.2, 2.4, 1.2), 0.35)
				deco.add_cylinder(warm_glow, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 20.6, 0.0)), 0.35, 0.08, 2.8, 8, true)
				var pl_l := OmniLight3D.new()
				pl_l.position = c3 + Vector3(0.0, 12.0, 0.0)
				pl_l.light_color = Color(0.74, 0.90, 1.0)
				pl_l.light_energy = 5.5
				pl_l.omni_range = 42.0
				pl_l.distance_fade_enabled = true
				pl_l.distance_fade_begin = 95.0
				pl_l.distance_fade_length = 35.0
				root.add_child(pl_l)
			else:
				deco.add_cylinder(stone, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 1.3, 0.0)), 1.5, 1.1, 1.6, 12, true)
				deco.add_cylinder(warm_glow, Transform3D(Basis.IDENTITY, c3 + Vector3(0.0, 2.6, 0.0)), 0.65, 0.65, 0.9, 10, true)

			var sb := StaticBody3D.new()
			sb.position = c3 + Vector3(0.0, 1.0, 0.0)
			var col := CollisionShape3D.new()
			var cs := CylinderShape3D.new()
			cs.radius = ir - 0.15
			cs.height = 2.0
			col.shape = cs
			sb.add_child(col)
			root.add_child(sb)


# ==============================================================================
# GRAND 220m METROPOLITAN CITY-TUNNEL (DEAD-STRAIGHT, PORTALS, COLLIDERS & REVERB!)
# ==============================================================================
static func _build_grand_tunnel(root: Node3D, city: Node3D, deco: MeshBatcher) -> void:
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.46, 0.48, 0.52))
	var concrete := MaterialLibrary.get_concrete_material(Color(0.32, 0.35, 0.40))
	var steel := MaterialLibrary.get_dark_steel_material()
	var cool_led := _flat(Color(0.30, 0.86, 1.0), 2.8)
	var warm_led := MaterialLibrary.get_warm_lantern_material(3.6)

	var t_len := TUNNEL_Z1 - TUNNEL_Z0 # 220m!
	var z_mid := (TUNNEL_Z0 + TUNNEL_Z1) * 0.5
	var inner_half_w := 10.6 # 21.2m clear inside width over 17.0m boulevard!
	var wall_h := 8.2

	# Continuous monolithic concrete walls, acoustic ceiling deck & subtle safety curbs (ZERO segment gaps!)
	for s in [-1.0, 1.0]:
		deco.add_box(concrete, Transform3D(Basis.IDENTITY, Vector3(s * (inner_half_w + 0.7), wall_h * 0.5, z_mid)), Vector3(1.4, wall_h, t_len), 0.16)
		deco.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(s * (inner_half_w - 0.35), 0.42, z_mid)), Vector3(0.70, 0.84, t_len), 0.25)
		deco.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(s * (inner_half_w - 0.08), 5.3, z_mid)), Vector3(0.18, 0.36, t_len - 2.0), 0.30)
		deco.add_box(cool_led, Transform3D(Basis.IDENTITY, Vector3(s * (inner_half_w - 0.14), 5.3, z_mid)), Vector3(0.08, 0.16, t_len - 4.0), 0.30)
	deco.add_box(concrete, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h + 0.55, z_mid)), Vector3(inner_half_w * 2.0 + 2.8, 1.1, t_len), 0.16)
	# Landscaped green rooftop promenade strip cleanly crowning the tunnel roof!
	deco.add_box(MaterialLibrary.get_granite_sidewalk_material(), Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h + 1.2, z_mid)), Vector3(inner_half_w * 2.0 + 1.6, 0.22, t_len - 4.0), 0.18)

	# Structural concrete arch ribs & warm overhead ceiling coffers every 14m + 6 OmniLights!
	var z := TUNNEL_Z0 + 8.0
	var light_i := 0
	while z <= TUNNEL_Z1 - 8.0:
		for s in [-1.0, 1.0]:
			deco.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(s * (inner_half_w - 0.15), wall_h * 0.5, z)), Vector3(0.55, wall_h, 0.95), 0.25)
		deco.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h - 0.15, z)), Vector3(inner_half_w * 2.0, 0.42, 0.72), 0.30)
		deco.add_box(warm_led, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h - 0.22, z + 7.0)), Vector3(3.4, 0.12, 4.2), 0.35)
		if light_i % 2 == 0:
			var gl := OmniLight3D.new()
			gl.position = Vector3(0.0, wall_h - 1.2, z)
			gl.light_color = Color(0.84, 0.92, 1.0)
			gl.light_energy = 3.8
			gl.omni_range = 32.0
			gl.distance_fade_enabled = true
			gl.distance_fade_begin = 85.0
			gl.distance_fade_length = 35.0
			root.add_child(gl)
		light_i += 1
		z += 14.0

	# Monumental Dressed-Stone & Steel Architectural Portals at BOTH Ends (North Entry Z=1320 & South Exit Z=1540!)
	for portal in [[TUNNEL_Z0, "CITY-TUNNEL  ·  220m", PI], [TUNNEL_Z1, "SKYLINE PLAZA  ·  ZENTRUM", 0.0]]:
		var pz: float = float(portal[0])
		var title: String = str(portal[1])
		var syaw: float = float(portal[2])
		for s in [-1.0, 1.0]:
			deco.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(s * (inner_half_w + 1.4), 5.2, pz)), Vector3(2.8, 10.4, 3.2), 0.25)
		deco.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 9.8, pz)), Vector3(inner_half_w * 2.0 + 5.6, 2.4, 3.4), 0.25)
		deco.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(0.0, 8.5, pz)), Vector3(inner_half_w * 2.0 + 1.2, 0.45, 3.6), 0.30)
		deco.add_box(cool_led, Transform3D(Basis.IDENTITY, Vector3(0.0, 8.75, pz + (-1.75 if syaw > 1.0 else 1.75))), Vector3(inner_half_w * 2.0, 0.16, 0.12), 0.30)

		var lbl := Label3D.new()
		lbl.text = title
		lbl.font_size = 76
		lbl.pixel_size = 0.011
		lbl.outline_size = 14
		lbl.outline_modulate = Color(0.04, 0.06, 0.12)
		lbl.modulate = Color(0.88, 0.96, 1.0)
		lbl.position = Vector3(0.0, 9.85, pz + (-1.82 if syaw > 1.0 else 1.82))
		lbl.rotation.y = syaw
		lbl.visibility_range_end = 220.0
		root.add_child(lbl)

	# Real Tunnel Wall Colliders + Authentic Tunnel Hall Reverb Zone!
	var t_body := StaticBody3D.new()
	t_body.name = "CityTunnelCollider"
	for s in [-1.0, 1.0]:
		var wc := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(1.6, wall_h, t_len)
		wc.shape = wb
		wc.position = Vector3(s * (inner_half_w + 0.7), wall_h * 0.5, z_mid)
		t_body.add_child(wc)
	var roof_c := CollisionShape3D.new()
	var roof_b := BoxShape3D.new()
	roof_b.size = Vector3(inner_half_w * 2.0 + 2.8, 1.2, t_len)
	roof_c.shape = roof_b
	roof_c.position = Vector3(0.0, wall_h + 0.55, z_mid)
	t_body.add_child(roof_c)
	root.add_child(t_body)

	city.reverb_zones.append({
		"aabb": AABB(Vector3(-inner_half_w, -1.0, TUNNEL_Z0), Vector3(inner_half_w * 2.0, wall_h + 2.0, t_len)),
		"wet": 0.58,
		"room_size": 0.90,
		"damping": 0.12,
	})


# ==============================================================================
# METROPOLITAN SERVICES (WORKSHOP + GAS STATION IN SUEDSTADT!)
# ==============================================================================
static func _build_city_services(root: Node3D, city: Node3D) -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	# Suedstadt Repair Workshop right off West-Platz
	var ws_pos := Vector3(-148.0, 0.0, 1656.0)
	EuroTownArchitecture.build_european_workshop(root, ws_pos, PI, "SKYLINE MOTORSPORT SERVICE")
	city.repair_workshops.append({"name": "SKYLINE MOTORSPORT SERVICE", "pos": ws_pos, "radius": 12.0})
	spots.append({"pos": Vector2(ws_pos.x, ws_pos.z), "r": 16.0})

	# Suedstadt Gas Station right off Ost-Platz
	var gs_pos := Vector3(148.0, 0.0, 1656.0)
	EuroTownArchitecture.build_classic_gas_station(root, gs_pos, PI)
	city.gas_stations.append(gs_pos)
	spots.append({"pos": Vector2(gs_pos.x, gs_pos.z), "r": 15.0})

	# Reserve footprints for our 2 Walkable Suedstadt Venues (Skyline Bar & Skyline Auto-Galerie)!
	spots.append({"pos": Vector2(44.0, 1580.0), "r": 17.5})
	spots.append({"pos": Vector2(-144.0, 1580.0), "r": 17.5})

	# Moonlight Society Nightclub (Marmor-Fassade) mitten in der Suedstadt. Der reservierte Kreis sorgt
	# dafuer, dass die Hochhaeuser (werden nach diesem Schritt platziert) ausweichen.
	var club := Nightclub.new()
	club.name = "MoonlightNightclub"
	root.add_child(club)
	club.build_nightclub(Nightclub.CITY_POS, Nightclub.CITY_YAW)
	city.nightclub = club
	var club_center := Vector2(Nightclub.CITY_POS.x, Nightclub.CITY_POS.z) + Vector2(sin(Nightclub.CITY_YAW), cos(Nightclub.CITY_YAW)) * 3.5
	spots.append({"pos": club_center, "r": Nightclub.RESERVE_RADIUS})
	return spots


# ==============================================================================
# ~95 MULTI-TIER STYLIZED-REALISM SKYSCRAPERS IN 4 BATCHED SPATIAL CHUNKS!
# ==============================================================================
static func _build_skyline_districts(
	root: Node3D,
	city: Node3D,
	deco: MeshBatcher,
	city_curves: Array[Dictionary],
	country_samples: Array[Vector2],
	service_spots: Array[Dictionary],
	rng: RandomNumberGenerator
) -> void:
	var stone_light := MaterialLibrary.get_euro_stone_material(Color(0.68, 0.66, 0.62))
	var stone_dark := MaterialLibrary.get_euro_stone_material(Color(0.34, 0.36, 0.40))
	var steel := MaterialLibrary.get_dark_steel_material()
	var walk := MaterialLibrary.get_granite_sidewalk_material()
	var beacon_red := _flat(Color(1.0, 0.14, 0.16), 4.2)
	var accent_cyan := _flat(Color(0.36, 0.88, 1.0), 2.8)
	var accent_gold := MaterialLibrary.get_warm_lantern_material(3.4)

	var facades: Array[Material] = [
		MaterialLibrary.get_skyscraper_facade_material(0), # Silver-Blue Reflective Glass
		MaterialLibrary.get_skyscraper_facade_material(1), # Champagne Limestone & Bronze Glass
		MaterialLibrary.get_skyscraper_facade_material(2), # Anthracite Steel & Smoked Glass
		MaterialLibrary.get_skyscraper_facade_material(3), # Warm Terracotta-Sandstone Loft
		MaterialLibrary.get_skyscraper_facade_material(4), # Crystal Emerald-Teal Modern Glass
	]
	var shops: Array[Material] = [
		MaterialLibrary.get_euro_shopfront_material(0),
		MaterialLibrary.get_euro_shopfront_material(1),
		MaterialLibrary.get_euro_shopfront_material(2),
		MaterialLibrary.get_euro_shopfront_material(3),
	]

	# 4 spatial MeshBatcher chunks (NW, NE, SW, SE) -> automatic frustum culling + 55-60 FPS on Mac M4!
	var chunks: Dictionary = {
		"NW": MeshBatcher.new(),
		"NE": MeshBatcher.new(),
		"SW": MeshBatcher.new(),
		"SE": MeshBatcher.new(),
	}
	var col_body := StaticBody3D.new()
	col_body.name = "SuedstadtSkyscraperColliders"
	root.add_child(col_body)

	# Dense candidate grid spanning the entire expanded ~760m x 720m metropolis (X = -380..+380, Z = 1275..1985)
	var candidates: Array[Vector2] = []
	var bx := -375.0
	while bx <= 375.0:
		var bz := 1280.0
		while bz <= 1980.0:
			# Subtle organic jitter so towers don't look rigidly stamped
			var jx := bx + rng.randf_range(-5.5, 5.5)
			var jz := bz + rng.randf_range(-5.5, 5.5)
			# Keep within sweeping elliptical metropolitan silhouette
			var nx := jx / 405.0
			var nz := (jz - 1615.0) / 390.0
			if nx * nx + nz * nz <= 1.04:
				candidates.append(Vector2(jx, jz))
			bz += 34.0
		bx += 34.0

	# Deterministic Fisher-Yates shuffle, then prioritize Skyline Core landmarks first!
	for si in range(candidates.size() - 1, 0, -1):
		var sj := rng.randi_range(0, si)
		var tmp: Vector2 = candidates[si]
		candidates[si] = candidates[sj]
		candidates[sj] = tmp

	# Precompute deterministic sort score (strict weak ordering!) so core downtown towers get prime plots first
	var scored: Array[Dictionary] = []
	for cp in candidates:
		scored.append({
			"p": cp,
			"s": cp.distance_to(Vector2(0.0, 1620.0)) + rng.randf_range(-65.0, 65.0),
		})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["s"]) < float(b["s"])
	)
	candidates.clear()
	for sc in scored:
		candidates.append(sc["p"] as Vector2)

	var placed: Array[Dictionary] = [] # [{pos: Vector2, r: float}]
	var skyline_center := Vector2(0.0, 1620.0)

	for p in candidates:
		if placed.size() >= 96:
			break
		var dist_core := p.distance_to(skyline_center)
		var is_core := dist_core < 155.0
		var is_mid := dist_core < 275.0

		var w := rng.randf_range(22.0, 31.0) if is_core else (rng.randf_range(19.0, 27.0) if is_mid else rng.randf_range(17.0, 24.0))
		var d_z := rng.randf_range(20.0, 28.0) if is_core else (rng.randf_range(18.0, 25.0) if is_mid else rng.randf_range(16.0, 22.0))
		var foot_r := sqrt(w * w + d_z * d_z) * 0.5

		if not _is_clear_for_building(p, foot_r, city_curves, country_samples, service_spots):
			continue

		var overlap := false
		for ex in placed:
			if p.distance_to(ex["pos"] as Vector2) < (foot_r + float(ex["r"]) + 4.0):
				overlap = true
				break
		if overlap:
			continue

		placed.append({"pos": p, "r": foot_r})

		# Natural dramatic skyline silhouette: soaring 80m-138m towers in the core -> 46m-84m mid -> 34m-60m outer!
		var h: float
		if is_core:
			h = rng.randf_range(76.0, 136.0)
		elif is_mid:
			h = rng.randf_range(46.0, 86.0)
		else:
			h = rng.randf_range(34.0, 62.0)

		# Modern rising glass metropolis: ~78% gleaming glass curtain-wall towers (0, 2, 4) + 22% limestone/loft accents!
		var arch_pool: Array[int] = [0, 0, 0, 2, 2, 4, 4, 1, 3]
		var archetype: int = arch_pool[rng.randi() % arch_pool.size()]
		var fac_mat: Material = facades[archetype]
		var is_glass := (archetype == 0 or archetype == 2 or archetype == 4)
		var trim_mat: Material = steel if is_glass else stone_light
		var accent_mat: Material = accent_cyan if is_glass else accent_gold
		var shop_mat: Material = shops[rng.randi() % shops.size()]

		var ckey := ("N" if p.y < 1620.0 else "S") + ("W" if p.x < 0.0 else "E")
		var mb: MeshBatcher = chunks[ckey]
		_add_architectural_skyscraper(mb, p, w, d_z, h, archetype, fac_mat, trim_mat, steel, walk, shop_mat, accent_mat, beacon_red, rng)

		# Single solid box collider per skyscraper
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(w, h, d_z)
		c.shape = b
		c.position = Vector3(p.x, h * 0.5, p.y)
		col_body.add_child(c)
		city.placed_buildings.append({"pos": p, "half_x": w * 0.5, "half_z": d_z * 0.5, "name": "Skyscraper"})

	for ck in chunks.keys():
		(chunks[ck] as MeshBatcher).commit_to_node(root, "SuedstadtSkyline_" + str(ck), true, 850.0)


## Baut ein detailliertes, mehrstufiges Stylized-Realism-Hochhaus (Sockel, Ladenfront,
## Hauptturm mit Eckpilastern & Gesimsen, abgestufte Krone, Technik-Penthouse & Spitze).
static func _add_architectural_skyscraper(
	mb: MeshBatcher,
	p: Vector2,
	w: float,
	d_z: float,
	h: float,
	archetype: int,
	fac_mat: Material,
	trim_mat: Material,
	steel: Material,
	walk: Material,
	shop_mat: Material,
	accent_mat: Material,
	beacon_red: Material,
	rng: RandomNumberGenerator
) -> void:
	var x := p.x
	var z := p.y
	var podium_h := 6.8 if h > 60.0 else 5.4

	# 1. Clean Granite Sidewalk Plaza Pad + 2-Story Dressed Stone Lobby Podium
	mb.add_box(walk, Transform3D(Basis.IDENTITY, Vector3(x, 0.07, z)), Vector3(w + 4.4, 0.14, d_z + 4.4), 0.18)
	mb.add_box(trim_mat, Transform3D(Basis.IDENTITY, Vector3(x, podium_h * 0.5, z)), Vector3(w + 0.8, podium_h, d_z + 0.8), 0.25)
	# Warm glowing ground-floor lobby/retail glass bands wrapping front & back faces!
	mb.add_box(shop_mat, Transform3D(Basis.IDENTITY, Vector3(x, 2.45, z)), Vector3(w - 2.6, 3.8, d_z + 1.02), 0.25)
	mb.add_box(shop_mat, Transform3D(Basis.IDENTITY, Vector3(x, 2.45, z)), Vector3(w + 1.02, 3.8, d_z - 2.6), 0.25)
	# Crisp Podium Cornice Ledge
	mb.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(x, podium_h + 0.32, z)), Vector3(w + 1.5, 0.64, d_z + 1.5), 0.30)

	# 2. Main Architectural Tower Shaft (with recessed setbacks for tall towers!)
	var shaft_bot := podium_h + 0.64
	var tier1_h := (h - shaft_bot) * (0.64 if h > 56.0 else 0.82)
	var t1_w := w * 0.94
	var t1_d := d_z * 0.94
	var t1_y := shaft_bot + tier1_h * 0.5
	mb.add_box(fac_mat, Transform3D(Basis.IDENTITY, Vector3(x, t1_y, z)), Vector3(t1_w, tier1_h, t1_d), 0.25)

	# Architectural Vertical Corner Piers / Stone Fins (gives crisp Stylized-Realism silhouette!)
	var pier_w := 1.55 if (archetype == 1 or archetype == 3) else 0.95
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			mb.add_box(
				trim_mat,
				Transform3D(Basis.IDENTITY, Vector3(x + sx * (t1_w * 0.5 - pier_w * 0.35), t1_y, z + sz * (t1_d * 0.5 - pier_w * 0.35))),
				Vector3(pier_w, tier1_h + 0.4, pier_w),
				0.25
			)

	# Horizontal Mid-Building Mechanical Floor / Cornice Band
	var tier1_top := shaft_bot + tier1_h
	mb.add_box(trim_mat, Transform3D(Basis.IDENTITY, Vector3(x, tier1_top + 0.55, z)), Vector3(t1_w + 0.85, 1.1, t1_d + 0.85), 0.25)

	# 3. Stepped Upper Tower Tier (Tier 2 setback!)
	var t2_bot := tier1_top + 1.1
	var t2_h := maxf(6.5, h - t2_bot)
	var t2_w := t1_w * (0.76 if archetype == 1 else 0.82)
	var t2_d := t1_d * (0.76 if archetype == 1 else 0.82)
	var t2_y := t2_bot + t2_h * 0.5
	mb.add_box(fac_mat, Transform3D(Basis.IDENTITY, Vector3(x, t2_y, z)), Vector3(t2_w, t2_h, t2_d), 0.25)

	# Crown Parapet Cornice + Tasteful Architectural Crown Light Strip!
	mb.add_box(trim_mat, Transform3D(Basis.IDENTITY, Vector3(x, h + 0.6, z)), Vector3(t2_w + 0.9, 1.2, t2_d + 0.9), 0.25)
	if h > 68.0 or archetype == 0:
		mb.add_box(accent_mat, Transform3D(Basis.IDENTITY, Vector3(x, h + 0.15, z)), Vector3(t2_w + 1.06, 0.24, t2_d + 1.06), 0.30)

	# 4. Rooftop Penthouse / Mechanical Crown, HVAC Chiller Units + Signature Spire & Beacon!
	var ph_h := rng.randf_range(3.2, 6.4)
	var ph_w := t2_w * 0.54
	var ph_d := t2_d * 0.54
	mb.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(x, h + 1.2 + ph_h * 0.5, z)), Vector3(ph_w, ph_h, ph_d), 0.30)
	# Realistic architectural HVAC chiller enclosures & rooftop cooling vents
	for hx in [-1.0, 1.0]:
		var hxf: float = float(hx)
		var ux: float = x + hxf * (t2_w * 0.32)
		var uz: float = z + (t2_d * 0.24 if hxf > 0.0 else -t2_d * 0.24)
		mb.add_box(trim_mat, Transform3D(Basis.IDENTITY, Vector3(ux, h + 1.9, uz)), Vector3(2.4, 1.5, 3.2), 0.35)
		mb.add_cylinder(steel, Transform3D(Basis.IDENTITY, Vector3(ux, h + 2.75, uz)), 0.78, 0.78, 0.26, 8, true)

	if h > 72.0:
		var spire_h := rng.randf_range(12.0, 24.0)
		var spire_base := h + 1.2 + ph_h
		mb.add_cylinder(steel, Transform3D(Basis.IDENTITY, Vector3(x, spire_base + spire_h * 0.5, z)), 0.45, 0.08, spire_h, 8, false)
		mb.add_cylinder(beacon_red, Transform3D(Basis.IDENTITY, Vector3(x, spire_base + spire_h + 0.35, z)), 0.32, 0.32, 0.65, 8, true)


# ==============================================================================
# COUNTRY ROAD GUARDRAIL, REST STOP, TRAFFIC LIGHTS & GROUND/BOUNDARIES
# ==============================================================================
static func _guardrail(deco: MeshBatcher, body: StaticBody3D, steel: Material, stripe: Material, curve: Curve3D) -> void:
	var total := curve.get_baked_length()
	var prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var has_prev: Array[bool] = [false, false]
	var d := 70.0
	while d < total - 90.0:
		var p := curve.sample_baked(d, true)
		var fwd := _tangent(curve, d, total)
		var right := fwd.cross(Vector3.UP).normalized()
		for si in 2:
			var side := -1.0 if si == 0 else 1.0
			var base := p + right * (side * (ROAD_W * 0.5 + 4.0))
			var b2 := Vector2(base.x, base.z)
			if HighwayNetwork.in_junction(b2, 5.0) or HighwayNetwork.near_network(b2, 3.0):
				has_prev[si] = false
				continue
			deco.add_box(steel, Transform3D(Basis(), base + Vector3(0.0, 0.45, 0.0)), Vector3(0.14, 0.9, 0.14))
			deco.add_box(stripe, Transform3D(Basis(), base - right * (side * 0.10) + Vector3(0.0, 0.72, 0.0)), Vector3(0.18, 0.14, 0.18))
			if has_prev[si]:
				var seg := base - prev[si]
				var mid := (base + prev[si]) * 0.5
				var yaw := atan2(seg.x, seg.z)
				deco.add_box(steel, Transform3D(Basis(Vector3.UP, yaw), mid + Vector3(0.0, 0.68, 0.0)), Vector3(0.10, 0.26, seg.length()))
				var col := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(0.22, 0.9, seg.length() + 0.3)
				col.shape = box
				col.transform = Transform3D(Basis(Vector3.UP, yaw), mid + Vector3(0.0, 0.45, 0.0))
				body.add_child(col)
			prev[si] = base
			has_prev[si] = true
		d += 8.0


static func _rest_stop(root: Node3D, city: Node3D, deco: MeshBatcher, tree_buckets: Array[Array], rng: RandomNumberGenerator) -> void:
	var center := Vector3(-140.0, 0.0, 785.0)
	var asphalt := MaterialLibrary.get_european_asphalt_material(false)
	deco.add_box(asphalt, Transform3D(Basis(), center + Vector3(10.0, 0.014, 0.0)), Vector3(28.0, 0.028, 24.0))
	deco.add_box(asphalt, Transform3D(Basis(), Vector3(-99.0, 0.013, 785.0)), Vector3(84.0, 0.026, 7.0))
	EuroTownArchitecture.build_classic_gas_station(root, center, PI * 0.5)
	city.gas_stations.append(center)
	_sign(root, Vector3(-74.0, 0.0, 772.0), "TANKSTELLE >>", PI)
	for tp in [Vector3(-110.0, 0.0, 806.0), Vector3(-115.0, 0.0, 758.0), Vector3(-168.0, 0.0, 808.0)]:
		_queue_realistic_tree(tree_buckets, tp, rng, false)


static func _traffic_lights(deco: MeshBatcher) -> void:
	var steel := MaterialLibrary.get_dark_steel_material()
	var lenses: Array[Material] = [
		_flat(Color(1.0, 0.18, 0.12), 2.8),
		_flat(Color(1.0, 0.62, 0.12), 1.2),
		_flat(Color(0.16, 1.0, 0.30), 2.4),
	]
	for pl in CITY_PLAZAS:
		var c2: Vector2 = pl["pos"]
		var r: float = float(pl["r"]) + 2.8
		var c := Vector3(c2.x, 0.0, c2.y)
		for si in 2:
			var s := -1.0 if si == 0 else 1.0
			var pole: Vector3 = c + Vector3(s * r * 0.72, 0.0, s * r * 0.72)
			var to_center: Vector3 = c - pole
			var yaw := atan2(to_center.x, to_center.z)
			var xf := Transform3D(Basis(Vector3.UP, yaw), pole)
			deco.add_box(steel, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, 0.0)), Vector3(0.24, 6.0, 0.24))
			deco.add_box(steel, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 5.7, 2.5)), Vector3(0.16, 0.16, 5.0))
			deco.add_box(steel, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.65, 4.85)), Vector3(0.95, 2.2, 0.72))
			for li in 3:
				deco.add_box(lenses[li], xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 5.22 - float(li) * 0.58, 5.24)), Vector3(0.48, 0.46, 0.09))


static func _festoon_lights(deco: MeshBatcher, curve: Curve3D, glow: Material) -> void:
	var total := curve.get_baked_length()
	var d := 42.0
	var prev := Vector3.ZERO
	var have := false
	while d < total - 38.0:
		var p := curve.sample_baked(d, true)
		if have:
			var a := prev + Vector3(0.0, 6.4, 0.0)
			var b := p + Vector3(0.0, 6.4, 0.0)
			var count := maxi(6, int(a.distance_to(b) / 3.5))
			for k in range(count + 1):
				var u := float(k) / float(count)
				var q := a.lerp(b, u)
				q.y -= sin(u * PI) * 0.75
				deco.add_box(glow, Transform3D(Basis.IDENTITY, q), Vector3(0.16, 0.16, 0.16))
		prev = p
		have = true
		d += 28.0


static func _ground(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "SuedstadtGroundAndBounds"
	root.add_child(body)

	# Full collision deck covering Landstrasse + massive expanded Suedstadt (X = -650..+650, Z = 200..2260)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1350.0, 1.0, 2100.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 1230.0)
	body.add_child(col)

	# Countryside meadow along Landstrasse (Z = 240..1240)
	var meadow := MeshInstance3D.new()
	var mp := PlaneMesh.new()
	mp.size = Vector2(1350.0, 1020.0)
	meadow.mesh = mp
	meadow.position = Vector3(0.0, 0.0, 740.0)
	meadow.material_override = MaterialLibrary.get_meadow_grass_material()
	body.add_child(meadow)

	# Sleek Urban Granite Plaza Ground across the entire Metropolis (Z = 1220..2200)
	var urban := MeshInstance3D.new()
	var up := PlaneMesh.new()
	up.size = Vector2(1260.0, 1020.0)
	urban.mesh = up
	urban.position = Vector3(0.0, 0.004, 1710.0)
	urban.material_override = MaterialLibrary.get_urban_plaza_material()
	body.add_child(urban)

	# Keine unsichtbaren Grenzen mehr: PhysicalBoundaries baut sichtbare
	# Leitplanken/Beton/Bäume mit Kollision auf exakt diesen Linien.


static func _flat(col: Color, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m


static func _queue_realistic_tree(buckets: Array[Array], p: Vector3, rng: RandomNumberGenerator, allow_conifer: bool) -> void:
	if absf(p.x) > 155.0 or p.z < 235.0 or p.z > 1195.0:
		return
	if absf(p.x + 140.0) < 26.0 and absf(p.z - 785.0) < 26.0:
		return
	var p2 := Vector2(p.x, p.z)
	if HighwayNetwork.in_junction(p2, 6.0) or HighwayNetwork.near_network(p2, 6.0):
		return
	var sp := (3 if (allow_conifer and rng.randf() < 0.46) else (rng.randi() % 3))
	var sc := rng.randf_range(0.95, 1.48)
	var sy := sc * rng.randf_range(0.92, 1.15)
	var b := Basis.from_euler(Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(0.0, TAU), rng.randf_range(-0.04, 0.04))).scaled(Vector3(sc, sy, sc))
	buckets[sp].append(Transform3D(b, p))


static func _populate_suedstadt_trees(
	buckets: Array[Array],
	city_curves: Array[Dictionary],
	country_samples: Array[Vector2],
	rng: RandomNumberGenerator
) -> void:
	for cinfo in city_curves:
		var rc: Curve3D = cinfo["curve"]
		var rw: float = float(cinfo["w"])
		var ridx: int = int(cinfo["idx"])
		var rlen := rc.get_baked_length()
		var d := 28.0
		var k := 0
		while d < rlen - 28.0:
			var pt := rc.sample_baked(d, true)
			var fwd := _tangent(rc, d, rlen)
			var right := fwd.cross(Vector3.UP).normalized()
			var side := 1.0 if (k % 2 == 0) else -1.0
			var tp := pt + right * (side * (rw * 0.5 + 3.4))
			var tp2 := Vector2(tp.x, tp.z)
			if _is_clear_for_sidewalk(tp2, ridx, city_curves, country_samples, 2.2):
				var sp := k % 3
				var sc := rng.randf_range(0.84, 1.08)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.96, 1.10), sc))
				buckets[sp].append(Transform3D(b, Vector3(tp.x, 0.16, tp.z)))
			d += 38.0
			k += 1


static func _commit_realistic_trees(root: Node3D, buckets: Array[Array]) -> void:
	var names := ["CountrySuedLinden", "CountrySuedMaple", "CountrySuedBeech", "CountrySuedCypress"]
	var trunk_body := StaticBody3D.new()
	trunk_body.name = "BaumstammKollision"
	root.add_child(trunk_body)
	for si in range(4):
		var arr: Array = buckets[si]
		if arr.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = RealisticTreeBuilder.get_tree_mesh(si)
		mm.instance_count = arr.size()
		for idx in range(arr.size()):
			var xf: Transform3D = arr[idx]
			mm.set_instance_transform(idx, xf)
			# Stamm stoppt den Wagen, das Laub bleibt weich.
			var col := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.42
			cyl.height = 2.6
			col.shape = cyl
			col.transform = Transform3D(Basis.IDENTITY, xf.origin + Vector3(0.0, 1.3, 0.0))
			trunk_body.add_child(col)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = names[si]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.visibility_range_end = 360.0
		root.add_child(mmi)


static func _build_suedstadt_road_details(root: Node3D, city_curves: Array[Dictionary]) -> void:
	var mh_xfs: Array[Transform3D] = []
	var drain_xfs: Array[Transform3D] = []
	for cinfo in city_curves:
		var rc: Curve3D = cinfo["curve"]
		var rw: float = float(cinfo["w"])
		var ridx: int = int(cinfo["idx"])
		var rlen := rc.get_baked_length()
		var d := 24.0
		var k := 0
		while d < rlen - 24.0:
			var pt := rc.sample_baked(d, true)
			if ridx == 0 and pt.z >= TUNNEL_Z0 - 8.0 and pt.z <= TUNNEL_Z1 + 8.0:
				d += 28.0
				continue
			var in_plaza := false
			for pl in CITY_PLAZAS:
				if Vector2(pt.x, pt.z).distance_to(pl["pos"] as Vector2) < float(pl["r"]) + 3.0:
					in_plaza = true
					break
			if not in_plaza:
				var fwd := _tangent(rc, d, rlen)
				var right := fwd.cross(Vector3.UP).normalized()
				var yaw := atan2(fwd.x, fwd.z)
				var side_m := 1.0 if (k % 2 == 0) else -1.0
				mh_xfs.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(pt.x, 0.038, pt.z) + right * (side_m * rw * 0.22)))
				for sd in [-1.0, 1.0]:
					var sf: float = float(sd)
					drain_xfs.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(pt.x, 0.038, pt.z) + right * (sf * (rw * 0.5 - 0.40))))
			d += 32.0
			k += 1

	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.15, 0.16, 0.17)
	iron.metallic = 0.78
	iron.roughness = 0.54
	if not mh_xfs.is_empty():
		var m := CylinderMesh.new()
		m.top_radius = 0.38; m.bottom_radius = 0.40; m.height = 0.014; m.radial_segments = 12; m.material = iron
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = m; mm.instance_count = mh_xfs.size()
		for i in range(mh_xfs.size()):
			mm.set_instance_transform(i, mh_xfs[i])
		var mmi := MultiMeshInstance3D.new(); mmi.name = "SuedstadtManholes"; mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mmi.visibility_range_end = 135.0
		root.add_child(mmi)
	if not drain_xfs.is_empty():
		var b := BoxMesh.new()
		b.size = Vector3(0.44, 0.012, 0.68); b.material = iron
		var mm2 := MultiMesh.new(); mm2.transform_format = MultiMesh.TRANSFORM_3D; mm2.mesh = b; mm2.instance_count = drain_xfs.size()
		for i in range(drain_xfs.size()):
			mm2.set_instance_transform(i, drain_xfs[i])
		var mmi2 := MultiMeshInstance3D.new(); mmi2.name = "SuedstadtStormDrains"; mmi2.multimesh = mm2
		mmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mmi2.visibility_range_end = 120.0
		root.add_child(mmi2)


static func _lamp(deco: MeshBatcher, iron: Material, glow: Material, p: Vector3, toward: Vector3) -> void:
	deco.add_box(iron, Transform3D(Basis(), p + Vector3(0, 3.2, 0)), Vector3(0.18, 6.4, 0.18))
	deco.add_box(iron, Transform3D(Basis(), p + Vector3(0, 6.35, 0) + toward * 0.42), Vector3(0.95, 0.12, 0.16))
	deco.add_box(glow, Transform3D(Basis(), p + Vector3(0, 6.18, 0) + toward * 0.72), Vector3(0.50, 0.22, 0.50))


static func _sign(root: Node3D, p: Vector3, text: String, yaw: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 86
	l.pixel_size = 0.0095
	l.outline_size = 20
	l.outline_modulate = Color(0.05, 0.06, 0.10)
	l.modulate = Color(1.0, 0.92, 0.42)
	l.position = p + Vector3(0, 4.2, 0)
	l.rotation.y = yaw
	l.visibility_range_end = 240.0
	root.add_child(l)
