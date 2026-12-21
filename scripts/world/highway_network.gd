class_name HighwayNetwork
extends RefCounted
## COMPLETE HIGH-END NEON STREET RACING HIGHWAY NETWORK ("A1 Neon Ring" +
## "Neon Skyway" + "Harbor Parallel Expressway") fuer Moonlight Society.
##
## Architektur:
## - 8-spuriger Hauptautobahnring A1 (4 Fahrspuren je Richtung, 41 m Gesamtbreite) mit
##   fliessendem 3D-Hoehenprofil, langen Highspeed-Geraden, weiten Kurven, Cyan/Tiffany-
##   und Violett-Neonbeleuchtung, leuchtenden Fahrbahnmarkierungen und Leitplanken.
## - Zwei lange, architektonisch unterschiedliche Neon-Tunnel (Ost: 485 m Bogen-Mega-Tunnel,
##   West: 470 m Twin-Tube-Hexagonal-Tunnel) mit Lichtrippen, Speed-Lines, OmniLights,
##   monumentalen Portalen, Kollision und Hall-Reverb.
## - Zwei echte 3-stoeckige Neon-Autobahnkreuze (Kreuz Sued Ost & Kreuz Sued West):
##   Ebene 0 (0 m): 4-spurige Stadtstrasse unter dem Viadukt + Neon-Kreisel
##   Ebene 1 (10,5 m): 8-spuriges A1-Viadukt
##   Ebene 2 (19,5 m): 4-spuriger "Neon Skyway" quer durch die Hochhausschlucht der Suedstadt
##   inkl. 4 geschwungener Highspeed-Flyover-Rampen zwischen Ebene 1 und Ebene 2!
## - Parallele 4-spurige Hochautobahn ("Harbor Parallel Expressway", 9 m Hoehe) parallel zur
##   Sued-Bruecke fuer echte Mehrrouten-Strassenrennen und taktische Routenwahl.
## - Monumentale "Grand Neon Bridge" im Sueden (14,5 m Hoehe, 8 Spuren, zwei 64 m Pylone mit
##   48 leuchtenden Schraegseilen und zentralem 34 m Neon-Portalbogen).
## - Organische Stadtintegration (4 Anschlussstellen, breite Nord-Zubringer zur Altstadt) sowie
##   beleuchtete urbane Neon-Industrie- & Skyline-Kulisse entlang der Aussenkorridore.

# ---------------------------------------------------------------------------
# Querschnitt (mindestens 4 Fahrspuren pro Fahrtrichtung auf der Hauptlinie)
# ---------------------------------------------------------------------------
const LANE_W := 3.75
const LANES_PER_DIR := 4
const INNER_SHOULDER := 1.25
const OUTER_SHOULDER := 1.75
const MEDIAN := 5.0
const CARRW := LANE_W * float(LANES_PER_DIR) + INNER_SHOULDER + OUTER_SHOULDER  # 18,0 m je Richtung
const OFFSET := MEDIAN * 0.5 + CARRW * 0.5                                       # 11,5 m Achse -> Fahrbahnmitte
const FULL_W := CARRW * 2.0 + MEDIAN                                             # 41,0 m gesamt
const RAMP_W := 9.8            # 2-spurige Highspeed-Rampe
const FLYOVER_W := 10.6        # 2-spurige Autobahnkreuz-Flyover-Rampe
const LANE_ADD := 5.6          # Verzoegerungs-/Beschleunigungsspur
const CROSS_W := 16.0          # 4-spuriger Zubringer / Bruecke
const SKYWAY_W := 18.5         # 4-spurige Hochautobahn (Neon Skyway)
const HARBOR_W := 16.5         # 4-spurige parallele Sued-Autobahn (Harbor Express)
const RING_RO := 34.0          # Kreisverkehr aussen
const RING_RI := 18.0          # Kreisverkehr Insel
const BRIDGE_Y := 7.0
const BRIDGE_HALF := 28.0
const Y_ASPHALT := 0.045
const Y_RING := 0.055
const TAPER_LEN := 80.0
const PARALLEL_LEN := 48.0

# Neon-Farbpalette (Cyan / Tiffany-Blau + Intensives Violett)
const COL_CYAN := Color(0.0, 0.94, 0.96)
const COL_TIFFANY := Color(0.08, 0.88, 0.82)
const COL_VIOLET := Color(0.68, 0.14, 1.0)
const COL_WHITE_NEON := Color(0.84, 0.97, 1.0)

# Kontrollpunkte der 3D-Mittellinie (im Uhrzeigersinn). Y = Fahrbahnhoehe.
const R_N_CENTER := Vector3(262.0, 0.0, 150.0)
const R_NW_CENTER := Vector3(-262.0, 0.0, 150.0)
const RING_CTRL: Array[Vector3] = [
	# Nord-Ost Zufahrt & AS Landstrasse Ost (Ebene 0)
	Vector3(262, 0.0, 176), Vector3(262, 0.0, 330), Vector3(262, 0.0, 500), Vector3(264, 0.0, 660),
	# Ost-Neon-Bogen-Tunnel (z = 840..1280, Ebene 0, weite Highspeed-Kurve)
	Vector3(282, 0.0, 820), Vector3(328, 0.0, 970), Vector3(394, 0.0, 1115), Vector3(464, 0.0, 1255),
	# Sanfter Aufstieg (3,7%) zum Ost-Viadukt & Kreuz Sued Ost (Ebene 1 = 10,5 m)
	Vector3(524, 3.6, 1395), Vector3(566, 8.2, 1535), Vector3(584, 10.5, 1675), Vector3(586, 10.5, 1815),
	# Aufstieg zur Grand Neon Bridge (14,5 m)
	Vector3(574, 11.8, 1955), Vector3(542, 13.4, 2090), Vector3(480, 14.5, 2210), Vector3(382, 14.5, 2295),
	Vector3(248, 14.5, 2348), Vector3(80, 14.5, 2372),
	# Sued-Highspeed-Bruecke "Grand Neon Bridge" (800 m+ auf 14,5 m Hoehe)
	Vector3(-80, 14.5, 2372), Vector3(-248, 14.5, 2348), Vector3(-382, 14.5, 2295), Vector3(-480, 14.5, 2210),
	# Abstieg zum West-Viadukt & Kreuz Sued West (Ebene 1 = 10,5 m)
	Vector3(-542, 13.4, 2090), Vector3(-574, 11.8, 1955), Vector3(-586, 10.5, 1815), Vector3(-584, 10.5, 1675),
	Vector3(-566, 8.2, 1535), Vector3(-524, 3.6, 1395),
	# West-Twin-Tube-Cyber-Tunnel (z = 1320..900, Ebene 0, technische Kurvenpassage)
	Vector3(-464, 0.0, 1255), Vector3(-394, 0.0, 1115), Vector3(-328, 0.0, 970), Vector3(-282, 0.0, 820),
	# Nord-West Zufahrt & AS Landstrasse West (Ebene 0)
	Vector3(-264, 0.0, 660), Vector3(-262, 0.0, 500), Vector3(-262, 0.0, 330), Vector3(-262, 0.0, 176),
]

# Anschlussstellen & Mehrstoeckige Autobahnkreuze (sauber getrennt von Tunneln & Flyovern!)
const ANSCHLUESSE: Array[Dictionary] = [
	{"name": "AS Landstrasse Ost",  "source": "landstrasse", "hint": Vector3(40, 0, 565),   "lr": 235.0, "far": 185.0, "phi_exit": 32.0, "phi_entry": 36.0, "sign": "LANDSTRASSE OST", "elevated": false},
	{"name": "AS Landstrasse West", "source": "landstrasse", "hint": Vector3(-55, 0, 705),  "lr": 220.0, "far": 185.0, "phi_exit": 34.0, "phi_entry": 32.0, "sign": "LANDSTRASSE WEST", "elevated": false},
	{"name": "Kreuz Sued Ost",      "source": "route:9",     "hint": Vector3(341, 0, 1700), "lr": 195.0, "far": 185.0, "phi_exit": 30.0, "phi_entry": 30.0, "sign": "KREUZ SUED OST",  "elevated": true},
	{"name": "Kreuz Sued West",     "source": "route:8",     "hint": Vector3(-341, 0, 1700),"lr": 195.0, "far": 185.0, "phi_exit": 30.0, "phi_entry": 30.0, "sign": "KREUZ SUED WEST", "elevated": true},
]

# ---------------------------------------------------------------------------
# Oeffentliche Daten fuer andere Skripte (Huegel, Gebaeude, Weltgrenzen)
# ---------------------------------------------------------------------------
static var clear_zones: Array[Vector4] = []      # x, z, y, radius (Huegel werden ausgespart)
static var junction_zones: Array[Vector3] = []   # x, z, radius (Kreisel auf bestehenden Strassen)
static var net_points: Array[Vector3] = []       # x, z, radius (Weltgrenzen & Gebaeude halten Abstand)
static var debug_lines: Array[String] = []
static var drivable_paths: Array[Dictionary] = [] # Fuer automatisierte Qualitaetspruefung

# Interne Sammler
static var _deck: RoadKit.Layer                  # Alle befahrbaren Fahrbahnen (mit Kollision!)
static var _paint_white: RoadKit.Layer           # Leuchtende Fahrstreifentrennungen
static var _paint_cyan: RoadKit.Layer            # Cyan/Tiffany-Neon-Linien
static var _paint_violet: RoadKit.Layer          # Violette Neon-Akzentlinien
static var _concrete: RoadKit.Layer              # Betonwaende, Bruestungen, Hohlkaesten
static var _steel: RoadKit.Layer                 # Leitplanken
static var _tunnel_shell: RoadKit.Layer          # Tunnelwaende & -decken (mit Kollision)
static var _grass: RoadKit.Layer                 # Boeschungen
static var _col_layer: RoadKit.Layer             # Leitplanken-Kollisionswaende
static var _deco: MeshBatcher
static var _backdrop: MeshBatcher                # Urbane Neon-Metropol-Kulisse aussen
static var _body: StaticBody3D
static var _root: Node3D
static var _city: Node3D
static var _zones_in: Array[Vector2] = []        # Rampenbereiche auf der Innenfahrbahn (+OFFSET)
static var _zones_out: Array[Vector2] = []       # Rampenbereiche auf der Aussenfahrbahn (-OFFSET)
static var _gantries: Array[Dictionary] = []
static var _lower_decks: Array[Vector4] = []     # x, z, y, radius (Pfeiler oberer Ebenen weichen unteren Fahrbahnen aus!)

# Gecachte Materialien
static var _mat_cyan: StandardMaterial3D
static var _mat_tiffany: StandardMaterial3D
static var _mat_violet: StandardMaterial3D
static var _mat_white_neon: StandardMaterial3D
static var _mat_tunnel_dark: StandardMaterial3D
static var _mat_viaduct_dark: StandardMaterial3D
static var _mat_tower_dark: StandardMaterial3D


static func near_network(p: Vector2, extra: float = 0.0) -> bool:
	for q in net_points:
		var dx := p.x - q.x
		var dz := p.y - q.y
		var r := q.z + extra
		if dx * dx + dz * dz < r * r:
			return true
	return false


static func in_junction(p: Vector2, extra: float = 0.0) -> bool:
	for z in junction_zones:
		var r := z.z + extra
		var dx := p.x - z.x
		var dz := p.y - z.y
		if dx * dx + dz * dz < r * r:
			return true
	return false


static func _make_neon_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.20
	m.metallic = 0.12
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


static func _reset() -> void:
	clear_zones = []
	junction_zones = []
	net_points = []
	debug_lines = []
	drivable_paths = []
	_zones_in = []
	_zones_out = []
	_gantries = []
	_lower_decks = []
	_deck = RoadKit.Layer.new(true)
	_paint_white = RoadKit.Layer.new(false)
	_paint_cyan = RoadKit.Layer.new(false)
	_paint_violet = RoadKit.Layer.new(false)
	_concrete = RoadKit.Layer.new(true)
	_steel = RoadKit.Layer.new(true)
	_tunnel_shell = RoadKit.Layer.new(true)
	_grass = RoadKit.Layer.new(true)
	_col_layer = RoadKit.Layer.new(true)
	_deco = MeshBatcher.new()
	_backdrop = MeshBatcher.new()

	_mat_cyan = _make_neon_mat(COL_CYAN, 3.2)
	_mat_tiffany = _make_neon_mat(COL_TIFFANY, 2.9)
	_mat_violet = _make_neon_mat(COL_VIOLET, 3.5)
	_mat_white_neon = _make_neon_mat(COL_WHITE_NEON, 1.4)

	_mat_tunnel_dark = StandardMaterial3D.new()
	_mat_tunnel_dark.albedo_color = Color(0.07, 0.08, 0.12)
	_mat_tunnel_dark.roughness = 0.68
	_mat_tunnel_dark.metallic = 0.28

	_mat_viaduct_dark = StandardMaterial3D.new()
	_mat_viaduct_dark.albedo_color = Color(0.15, 0.16, 0.21)
	_mat_viaduct_dark.roughness = 0.62
	_mat_viaduct_dark.metallic = 0.20

	_mat_tower_dark = StandardMaterial3D.new()
	_mat_tower_dark.albedo_color = Color(0.09, 0.11, 0.16)
	_mat_tower_dark.roughness = 0.38
	_mat_tower_dark.metallic = 0.52


static func _log(s: String) -> void:
	debug_lines.append(s)


static func _register(poly: PackedVector3Array, width: float, major: bool, stride: int, zone_r: float, clear_r: float, track_name: String = "") -> void:
	if track_name != "":
		drivable_paths.append({"name": track_name, "poly": poly, "width": width})
	var i := 0
	while i < poly.size() - 1:
		var j := mini(poly.size() - 1, i + stride)
		_city.road_segments.append({
			"start": Vector2(poly[i].x, poly[i].z),
			"end": Vector2(poly[j].x, poly[j].z),
			"width": width,
			"major": major,
		})
		i = j
	var k := 0
	while k < poly.size():
		net_points.append(Vector3(poly[k].x, poly[k].z, zone_r))
		_lower_decks.append(Vector4(poly[k].x, poly[k].z, poly[k].y, width * 0.5 + 3.5))
		k += stride
	var m := 0
	var cs := maxi(stride * 4, 4)
	while m < poly.size():
		clear_zones.append(Vector4(poly[m].x, poly[m].z, 0.0, clear_r))
		m += cs


static func _idx_at(cum: PackedFloat32Array, d: float) -> int:
	var lo := 0
	var hi := cum.size() - 1
	if d <= cum[0]:
		return 0
	if d >= cum[hi]:
		return hi
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] < d:
			lo = mid
		else:
			hi = mid
	return hi


static func _free_intervals(zones: Array[Vector2], a: float, b: float) -> Array[Vector2]:
	var cuts: Array[Vector2] = []
	for z in zones:
		if z.y > a and z.x < b:
			cuts.append(Vector2(maxf(a, z.x), minf(b, z.y)))
	cuts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var out: Array[Vector2] = []
	var cur := a
	for c in cuts:
		if c.x > cur:
			out.append(Vector2(cur, c.x))
		cur = maxf(cur, c.y)
	if cur < b:
		out.append(Vector2(cur, b))
	return out


# ---------------------------------------------------------------------------
# Haupt-Einstiegspunkt
# ---------------------------------------------------------------------------
static func build(city: Node3D) -> void:
	_reset()
	_city = city
	_root = Node3D.new()
	_root.name = "AutobahnRing"
	city.add_child(_root)
	_body = StaticBody3D.new()
	_body.name = "AutobahnKollision"
	_root.add_child(_body)

	var CR := preload("res://scripts/world/country_road.gd")
	var main := RoadKit.catmull(RING_CTRL, 6.0)
	var mcum := RoadKit.cumulative(main)
	var total: float = mcum[mcum.size() - 1]
	var rr: Array = RoadKit.min_radius(main, 4)
	_log("A1 Neon Ring: Laenge %.0f m, 8 Spuren (%.1f m), min. Radius %.0f m bei Index %d" % [total, FULL_W, rr[0], rr[1]])

	# 1. Anschlussstellen & Mehrstoeckige Autobahnkreuze (registrieren Rampenbereiche!)
	for def in ANSCHLUESSE:
		_build_anschluss(city, CR, main, mcum, def)

	# 2. Ebene 2: "Neon Skyway" (19,5 m) + 4 geschwungene Highspeed-Flyover-Rampen von/zur A1
	_build_neon_skyway_and_flyovers(main, mcum)

	# 3. Parallele Sued-Hochautobahn "Harbor Parallel Expressway" (9 m) mit nahtlosen A1-Einfaedelungen
	_build_harbor_parallel_expressway(main, mcum)

	# 4. 8-spurige A1 Hauptfahrbahnen (nutzt alle gesammelten _zones_in / _zones_out fuer Leitplankenluecken!)
	_build_mainline(main, mcum)

	# 5. Zwei grosse, architektonisch unterschiedliche Neon-Tunnel (Ost: Bogen, West: Twin-Tube)
	_build_tunnels(main)

	# 6. Monumentale "Grand Neon Bridge" im Sueden (64 m Pylone, 48 Schraegseile, 34 m Portalbogen)
	_build_grand_neon_bridge(main, mcum)

	# 7. Nord-Enden (weite Highspeed-Kehren) + 4-spurige Altstadt-Zubringer
	_end_hairpin(R_N_CENTER, "LoopAltstadtOst")
	_end_hairpin(R_NW_CENTER, "LoopAltstadtWest")
	city._reserve_circle(Vector2(R_N_CENTER.x, R_N_CENTER.z), RING_RO + 16.0)
	city._reserve_circle(Vector2(R_NW_CENTER.x, R_NW_CENTER.z), RING_RO + 16.0)
	_build_zubringer(city)

	# 8. Gelaende-Erweiterung, Neon-Metropol-Kulisse, Schilder & Commit
	_build_ground_extension()
	_build_metropolis_backdrop()
	_build_gantries(main, mcum, total)
	_commit()
	for l in debug_lines:
		print("[Autobahn] ", l)


# ---------------------------------------------------------------------------
# 8-spurige Hauptfahrbahnen + Viadukt-Unterbau
# ---------------------------------------------------------------------------
static func _build_mainline(main: PackedVector3Array, mcum: PackedFloat32Array) -> void:
	var total: float = mcum[mcum.size() - 1]
	var carriage: Array[Dictionary] = [
		{"poly": RoadKit.offset(main, OFFSET), "outer": 1.0, "zones": _zones_in, "tag": "A1_Innenfahrbahn_4Spuren"},
		{"poly": RoadKit.offset(main, -OFFSET), "outer": -1.0, "zones": _zones_out, "tag": "A1_Aussenfahrbahn_4Spuren"},
	]
	for cdef in carriage:
		var poly: PackedVector3Array = cdef["poly"]
		var outer: float = cdef["outer"]
		var zlist: Array[Vector2] = cdef["zones"]
		var ccum := RoadKit.cumulative(poly)
		var ctotal: float = ccum[ccum.size() - 1]

		# Befahrbare 4-spurige Fahrbahnflaeche (mit ConcavePolygonShape3D Kollision!)
		RoadKit.strip(_deck, RoadKit.offset(poly, -CARRW * 0.5), RoadKit.offset(poly, CARRW * 0.5), Y_ASPHALT)
		drivable_paths.append({"name": str(cdef["tag"]), "poly": poly, "width": CARRW})

		# 3 innere Fahrstreifentrennungen fuer 4 volle Spuren pro Richtung
		var inner_edge := -outer * (CARRW * 0.5 - INNER_SHOULDER)
		for lane_idx in range(1, LANES_PER_DIR):
			var lane_off := inner_edge + outer * (float(lane_idx) * LANE_W)
			RoadKit.paint_line(_paint_white, poly, ccum, lane_off, 0.16, 16.0, ctotal - 16.0, 6.0, 12.0, Y_ASPHALT + 0.015)

		# Leuchtende Violette Innen-Randlinie zum Mittelstreifen (durchgehend)
		RoadKit.paint_line(_paint_violet, poly, ccum, inner_edge, 0.28, 10.0, ctotal - 10.0, 0.0, 0.0, Y_ASPHALT + 0.016)

		# Leuchtende Cyan/Tiffany-Aussenrandlinie (nur in Rampenzonen der eigenen Seite gestrichelt!)
		var outer_edge := inner_edge + outer * (float(LANES_PER_DIR) * LANE_W)
		var solid := _free_intervals(zlist, 10.0, total - 10.0)
		for iv in solid:
			var d0: float = ccum[_idx_at(mcum, iv.x)]
			var d1: float = ccum[_idx_at(mcum, iv.y)]
			RoadKit.paint_line(_paint_cyan, poly, ccum, outer_edge, 0.28, d0, d1, 0.0, 0.0, Y_ASPHALT + 0.016)
		for z in zlist:
			if z.x >= total - 10.0 or z.y <= 10.0:
				continue
			var z0: float = ccum[_idx_at(mcum, maxf(10.0, z.x))]
			var z1: float = ccum[_idx_at(mcum, minf(total - 10.0, z.y))]
			RoadKit.paint_line(_paint_cyan, poly, ccum, outer_edge, 0.44, z0, z1, 2.5, 2.5, Y_ASPHALT + 0.016)

	# Mittelstreifen-Deck (schliesst Luecke zwischen Richtungsfahrbahnen auf Viadukten)
	RoadKit.strip(_concrete, RoadKit.offset(main, -MEDIAN * 0.5), RoadKit.offset(main, MEDIAN * 0.5), Y_ASPHALT - 0.02)

	# Beton-Schutzwand im Mittelstreifen + leuchtendes violettes Neon-Band obenauf
	var med_prof := PackedVector2Array([Vector2(-0.44, 0.0), Vector2(-0.30, 0.28), Vector2(-0.16, 0.94), Vector2(0.16, 0.94), Vector2(0.30, 0.28), Vector2(0.44, 0.0)])
	var i0 := _idx_at(mcum, 16.0)
	var i1 := _idx_at(mcum, total - 16.0)
	var med_slice := main.slice(i0, i1 + 1)
	RoadKit.extrude(_concrete, med_slice, med_prof, 0.0, 0.3)
	RoadKit.ribbon(_paint_violet, med_slice, 0.0, 0.24, 0.96, 0.2)

	# Beleuchtete Aussen-Leitplanken (getrennte Luecken fuer Innen- und Aussenseite!)
	var steel := MaterialLibrary.get_dark_steel_material()
	for side_def in [{"s": 1.0, "zones": _zones_in}, {"s": -1.0, "zones": _zones_out}]:
		var sgn: float = side_def["s"]
		var zlist2: Array[Vector2] = side_def["zones"]
		var edge := RoadKit.offset(main, sgn * (OFFSET + CARRW * 0.5 + 0.8))
		for iv in _free_intervals(zlist2, 24.0, total - 24.0):
			var a := _idx_at(mcum, iv.x)
			var b := _idx_at(mcum, iv.y)
			if b - a < 3:
				continue
			_neon_guardrail(edge.slice(a, b + 1), steel, _mat_cyan)

	# Viadukt-Unterbau & beleuchtete Pfeiler ueberall dort, wo A1 ueber dem Boden liegt
	_build_viaduct_supports(main, mcum, FULL_W * 0.5 + 1.0, 48.0, true)

	# Futuristische Neon-Mittelmasten (ausser in Tunneln)
	var pole_mat := MaterialLibrary.get_dark_steel_material()
	var d := 44.0
	var idx_lamp := 0
	while d < total - 44.0:
		var i := _idx_at(mcum, d)
		var p := main[i]
		if not _in_tunnel_zone(p):
			var yaw := atan2(RoadKit.tangent_h(main, i).x, RoadKit.tangent_h(main, i).z)
			var xf := Transform3D(Basis(Vector3.UP, yaw), p)
			var accent := _mat_cyan if (idx_lamp % 2 == 0) else _mat_violet
			_deco.add_box(pole_mat, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 5.5, 0.0)), Vector3(0.32, 11.0, 0.32))
			_deco.add_box(accent, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 5.5, 0.19)), Vector3(0.10, 9.4, 0.06))
			for s in [-1.0, 1.0]:
				_deco.add_box(pole_mat, xf * Transform3D(Basis.IDENTITY, Vector3(float(s) * 2.5, 10.7, 0.0)), Vector3(5.0, 0.22, 0.22))
				_deco.add_box(accent, xf * Transform3D(Basis.IDENTITY, Vector3(float(s) * 4.6, 10.52, 0.0)), Vector3(1.9, 0.16, 0.46))
			idx_lamp += 1
		d += 46.0

	_register(main, FULL_W + 4.0, true, 3, FULL_W * 0.5 + 8.0, 46.0)


static func _in_tunnel_zone(p: Vector3) -> bool:
	var east := p.x > 250.0 and p.z >= 820.0 and p.z <= 1245.0
	var west := p.x < -250.0 and p.z >= 885.0 and p.z <= 1270.0
	return east or west


static func _pier_hits_lower_road(p: Vector3) -> bool:
	# 1. Keine Pfeiler auf den 10 Suedstadt-Boulevards (x ≈ 0, ±185, ±335)
	if p.z > 1300.0 and p.z < 1950.0 and (absf(p.x) < 22.0 or absf(absf(p.x) - 185.0) < 22.0 or absf(absf(p.x) - 335.0) < 22.0):
		return true
	# 2. Keine Pfeiler auf tieferliegenden Fahrbahnen, Rampen oder Unterfuehrungen!
	for ld in _lower_decks:
		if ld.z < p.y - 1.2:
			var dx := p.x - ld.x
			var dz := p.z - ld.y
			if dx * dx + dz * dz < ld.w * ld.w:
				return true
	return false


static func _neon_guardrail(path: PackedVector3Array, steel: Material, neon_mat: Material) -> void:
	var beam := PackedVector2Array([Vector2(-0.10, 0.46), Vector2(-0.10, 1.04), Vector2(0.10, 1.04), Vector2(0.10, 0.46)])
	RoadKit.extrude(_steel, path, beam, 0.0, 0.3)
	var layer := _paint_cyan if neon_mat == _mat_cyan else _paint_violet
	RoadKit.ribbon(layer, path, 0.0, 0.16, 1.06, 0.2)
	var block := PackedVector2Array([Vector2(-0.24, 0.0), Vector2(-0.24, 1.15), Vector2(0.24, 1.15), Vector2(0.24, 0.0)])
	RoadKit.extrude(_col_layer, path, block, 0.0, 0.3)
	var cum := RoadKit.cumulative(path)
	var d := 0.0
	var total: float = cum[cum.size() - 1]
	while d <= total:
		var i := _idx_at(cum, d)
		var p := path[i]
		_deco.add_box(steel, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.50, 0.0)), Vector3(0.14, 1.0, 0.14))
		d += 7.0


## Viadukt-Hohlkasten und architektonische Pfeiler fuer alle erhoehten Abschnitte.
static func _build_viaduct_supports(poly: PackedVector3Array, cum: PackedFloat32Array, half_w: float, pier_step: float = 48.0, triple_pier: bool = false) -> void:
	var total: float = cum[cum.size() - 1]
	var in_span := false
	var span_start := 0
	for i in range(poly.size()):
		var elev := poly[i].y > 1.3
		if elev and not in_span:
			in_span = true
			span_start = i
		elif (not elev or i == poly.size() - 1) and in_span:
			in_span = false
			var sub := poly.slice(span_start, i + 1)
			if sub.size() >= 3:
				var girder := PackedVector2Array([
					Vector2(-half_w, 0.0),
					Vector2(-half_w + 1.6, -1.65),
					Vector2(half_w - 1.6, -1.65),
					Vector2(half_w, 0.0),
				])
				RoadKit.extrude(_concrete, sub, girder, 0.0, 0.2)
				RoadKit.ribbon(_paint_cyan, sub, -half_w + 0.35, 0.28, -0.35, 0.2)
				RoadKit.ribbon(_paint_cyan, sub, half_w - 0.35, 0.28, -0.35, 0.2)

	var d := 24.0
	while d < total - 24.0:
		var idx := _idx_at(cum, d)
		var p := poly[idx]
		if p.y > 2.6:
			var tv := RoadKit.tangent_h(poly, idx)
			var rv := tv.cross(Vector3.UP).normalized()
			var yaw := atan2(tv.x, tv.z)
			var h := p.y - 1.3
			var offsets: Array[float] = []
			if triple_pier:
				offsets = [-half_w * 0.56, 0.0, half_w * 0.56]
			elif half_w < 8.0:
				offsets = [0.0]
			else:
				offsets = [-half_w * 0.45, half_w * 0.45]
			var any_placed := false
			for off in offsets:
				var pp := p + rv * off
				if _pier_hits_lower_road(Vector3(pp.x, p.y, pp.z)):
					continue
				pp.y = h * 0.5
				var xf := Transform3D(Basis(Vector3.UP, yaw), pp)
				_deco.add_box(_mat_viaduct_dark, xf, Vector3(2.2, h, 2.2))
				_deco.add_box(_mat_violet, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.14)), Vector3(0.24, h * 0.86, 0.08))
				_deco.add_box(_mat_violet, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -1.14)), Vector3(0.24, h * 0.86, 0.08))
				_box_collider(xf, Vector3(2.2, h, 2.2))
				any_placed = true
			if any_placed:
				var cap_p := p + Vector3(0.0, -1.55, 0.0)
				_deco.add_box(_mat_viaduct_dark, Transform3D(Basis(Vector3.UP, yaw), cap_p), Vector3(half_w * 1.45, 1.25, 2.5))
		d += pier_step


# ---------------------------------------------------------------------------
# Zwei grosse, architektonisch unterschiedliche Neon-Tunnel
# ---------------------------------------------------------------------------
static func _build_tunnels(main: PackedVector3Array) -> void:
	# 1. Ost-Neon-Bogen-Tunnel (z = 830..1235, x > 250) -> 0 Konflikt mit Landstrasse & Skyway Flyover!
	var east_pts := _extract_z_segment(main, true, 830.0, 1235.0)
	if east_pts.size() > 6:
		_build_single_tunnel(east_pts, true, "NEON TUNNEL OST")
		_log("Ost-Neon-Bogen-Tunnel: Laenge %.0f m" % RoadKit.length_of(east_pts))

	# 2. West-Twin-Tube-Cyber-Tunnel (z = 895..1265, x < -250) -> 0 Konflikt mit Landstrasse & Skyway Flyover!
	var west_pts := _extract_z_segment(main, false, 895.0, 1265.0)
	if west_pts.size() > 6:
		_build_single_tunnel(west_pts, false, "TWIN-TUBE WEST")
		_log("West-Twin-Tube-Tunnel: Laenge %.0f m" % RoadKit.length_of(west_pts))


static func _extract_z_segment(main: PackedVector3Array, east: bool, z_min: float, z_max: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in main:
		var side_ok := (p.x > 240.0) if east else (p.x < -240.0)
		if side_ok and p.z >= z_min and p.z <= z_max:
			out.append(p)
	return out


static func _build_single_tunnel(path: PackedVector3Array, is_arch: bool, title: String) -> void:
	var half_w := FULL_W * 0.5 + 1.5
	var h_wall := 7.4
	var h_crown := 12.6 if is_arch else 10.8

	var prof := PackedVector2Array()
	if is_arch:
		var segs := 10
		for k in range(segs + 1):
			var t := float(k) / float(segs)
			var ang := lerpf(PI, 0.0, t)
			var x := cos(ang) * half_w
			var y := maxf(0.0, sin(ang) * h_crown)
			if k == 0 or k == segs:
				y = 0.0
			prof.append(Vector2(x, y))
	else:
		prof = PackedVector2Array([
			Vector2(-half_w, 0.0),
			Vector2(-half_w, h_wall),
			Vector2(-half_w * 0.62, h_crown),
			Vector2(half_w * 0.62, h_crown),
			Vector2(half_w, h_wall),
			Vector2(half_w, 0.0),
		])

	var prof_rev := PackedVector2Array()
	for i in range(prof.size() - 1, -1, -1):
		prof_rev.append(prof[i])
	RoadKit.extrude(_tunnel_shell, path, prof, 0.0, 0.14)
	RoadKit.extrude(_tunnel_shell, path, prof_rev, 0.0, 0.14)

	# Durchgehende Decken-Laserbaender & Speed-Lines in Fahrer-Augenhoehe an den Tunnelwaenden
	var ceiling_main := _paint_cyan if is_arch else _paint_violet
	var ceiling_acc := _paint_violet if is_arch else _paint_cyan
	RoadKit.ribbon(ceiling_main, path, -OFFSET, 0.60, h_crown - 1.15, 0.2)
	RoadKit.ribbon(ceiling_main, path, OFFSET, 0.60, h_crown - 1.15, 0.2)
	RoadKit.ribbon(ceiling_acc, path, 0.0, 0.48, h_crown - 0.55, 0.2)
	# Horizontale Speed-Lines links und rechts (geben bei 300+ km/h maximales Tempogefuehl!)
	for side_x in [-half_w + 0.55, half_w - 0.55]:
		RoadKit.ribbon(_paint_cyan, path, float(side_x), 0.22, 1.55, 0.2)
		RoadKit.ribbon(_paint_violet, path, float(side_x), 0.18, 3.40, 0.2)

	# Wiederkehrende futuristische Neon-Lichtrippen + OmniLight3D Pools (fuer echte Autolack-Reflexionen!)
	var cum := RoadKit.cumulative(path)
	var total: float = cum[cum.size() - 1]
	var d := 12.0
	var rib_idx := 0
	var min_p := Vector3(1e9, 0.0, 1e9)
	var max_p := Vector3(-1e9, h_crown, -1e9)
	for pt in path:
		min_p.x = minf(min_p.x, pt.x - half_w)
		min_p.z = minf(min_p.z, pt.z - half_w)
		max_p.x = maxf(max_p.x, pt.x + half_w)
		max_p.z = maxf(max_p.z, pt.z + half_w)

	while d < total - 12.0:
		var idx := _idx_at(cum, d)
		var p := path[idx]
		var tv := RoadKit.tangent_h(path, idx)
		var yaw := atan2(tv.x, tv.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw), p)
		var is_c := (rib_idx % 2 == 0)
		var mat := _mat_cyan if is_c else _mat_violet
		_deco.add_box(mat, xf * Transform3D(Basis.IDENTITY, Vector3(-half_w + 0.48, h_wall * 0.5, 0.0)), Vector3(0.36, h_wall, 0.48))
		_deco.add_box(mat, xf * Transform3D(Basis.IDENTITY, Vector3(half_w - 0.48, h_wall * 0.5, 0.0)), Vector3(0.36, h_wall, 0.48))
		_deco.add_box(mat, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown - 0.70, 0.0)), Vector3(half_w * 1.48, 0.38, 0.48))
		if not is_arch:
			# Twin-Tube Mittelwand mit beleuchteten Tiffany-Saeulen (trennt die beiden Roehren!)
			_deco.add_box(_mat_tunnel_dark, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown * 0.5, 0.0)), Vector3(1.15, h_crown, 2.2))
			_deco.add_box(_mat_tiffany, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown * 0.5, 1.14)), Vector3(0.26, h_crown * 0.78, 0.12))
			_deco.add_box(_mat_tiffany, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown * 0.5, -1.14)), Vector3(0.26, h_crown * 0.78, 0.12))
		# Dynamische Tunnel-Lichtpunkte (alle 60 m mit Distance Fade fuer optimale Performance)
		if rib_idx % 3 == 0:
			var ol := OmniLight3D.new()
			ol.position = p + Vector3(0.0, h_crown - 2.2, 0.0)
			ol.light_color = COL_CYAN if is_c else COL_VIOLET
			ol.light_energy = 5.2
			ol.omni_range = 42.0
			ol.distance_fade_enabled = true
			ol.distance_fade_begin = 110.0
			ol.distance_fade_length = 45.0
			_root.add_child(ol)
		rib_idx += 1
		d += 20.0

	# Tunnel-Akustik (gleicher dezenter Hall wie im 220m City-Tunnel)
	_city.reverb_zones.append({
		"name": title,
		"aabb": AABB(Vector3(min_p.x, -1.0, min_p.z), Vector3(max_p.x - min_p.x, h_crown + 2.0, max_p.z - min_p.z)),
		"wet": 0.36,
		"room_size": 0.78,
		"damping": 0.24,
	})

	# Monumentale, futuristische Tunnel-Portale an Ein- und Ausfahrt
	for end_idx in [0, path.size() - 1]:
		var ep := path[end_idx]
		var tv := RoadKit.tangent_h(path, end_idx)
		var yaw := atan2(tv.x, tv.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw), ep)
		_deco.add_box(_mat_viaduct_dark, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown + 0.8, 0.0)), Vector3(half_w * 2.25, 2.8, 3.8))
		_deco.add_box(_mat_cyan, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown - 0.55, 1.95)), Vector3(half_w * 2.15, 0.38, 0.22))
		_deco.add_box(_mat_cyan, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown - 0.55, -1.95)), Vector3(half_w * 2.15, 0.38, 0.22))
		_deco.add_box(_mat_violet, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, h_crown + 2.25, 0.0)), Vector3(half_w * 2.25, 0.40, 3.9))
		for sgn in [-1.0, 1.0]:
			var pxf := xf * Transform3D(Basis.IDENTITY, Vector3(float(sgn) * (half_w + 1.1), (h_crown + 2.2) * 0.5, 0.0))
			_deco.add_box(_mat_viaduct_dark, pxf, Vector3(2.6, h_crown + 2.2, 3.8))
			_box_collider(pxf, Vector3(2.6, h_crown + 2.2, 3.8))
			_deco.add_box(_mat_cyan, xf * Transform3D(Basis.IDENTITY, Vector3(float(sgn) * (half_w + 2.45), (h_crown + 2.0) * 0.5, 0.0)), Vector3(0.22, h_crown * 0.88, 0.8))

		var anchor := Node3D.new()
		anchor.position = ep + Vector3(0.0, h_crown + 0.85, 0.0)
		anchor.rotation.y = yaw + (PI if end_idx == 0 else 0.0)
		_root.add_child(anchor)
		var lb := Label3D.new()
		lb.text = title
		lb.font_size = 98
		lb.pixel_size = 0.0155
		lb.outline_size = 8
		lb.modulate = COL_CYAN
		lb.outline_modulate = COL_VIOLET
		lb.position = Vector3(0.0, 0.0, 2.0)
		lb.visibility_range_end = 560.0
		anchor.add_child(lb)


# ---------------------------------------------------------------------------
# Monumentale "Grand Neon Bridge" im Sueden (64 m Pylone + 48 Schraegseile)
# ---------------------------------------------------------------------------
static func _build_grand_neon_bridge(main: PackedVector3Array, mcum: PackedFloat32Array) -> void:
	var total: float = mcum[mcum.size() - 1]
	var anchor_half_w := FULL_W * 0.5 + 1.35  # Exakt aussen an der Brueckenkante (ausserhalb der Leitplanke!)
	for px in [230.0, -230.0]:
		var idx := RoadKit.nearest_index(main, Vector3(px, 14.5, 2365.0))
		var s_pylon: float = mcum[idx]
		var p := main[idx]
		var tv := RoadKit.tangent_h(main, idx)
		var rv := tv.cross(Vector3.UP).normalized()
		var yaw := atan2(tv.x, tv.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.0, p.z))
		var tower_h := 64.0
		var half_span := FULL_W * 0.5 + 2.6

		for sgn in [-1.0, 1.0]:
			var txf := xf * Transform3D(Basis.IDENTITY, Vector3(float(sgn) * half_span, tower_h * 0.5, 0.0))
			_deco.add_box(_mat_viaduct_dark, txf, Vector3(3.2, tower_h, 4.0))
			_box_collider(txf, Vector3(3.2, tower_h, 4.0))
			_deco.add_box(_mat_cyan, xf * Transform3D(Basis.IDENTITY, Vector3(float(sgn) * (half_span - 1.65), tower_h * 0.5, 0.0)), Vector3(0.24, tower_h * 0.94, 0.70))
			_deco.add_box(_mat_violet, xf * Transform3D(Basis.IDENTITY, Vector3(float(sgn) * (half_span + 1.65), tower_h * 0.5, 0.0)), Vector3(0.24, tower_h * 0.94, 0.70))
		_deco.add_box(_mat_viaduct_dark, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, tower_h - 3.2, 0.0)), Vector3(half_span * 2.0 + 3.4, 3.6, 3.8))
		_deco.add_box(_mat_cyan, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, tower_h - 1.2, 0.0)), Vector3(half_span * 2.0 + 3.8, 0.52, 4.0))
		_deco.add_box(_mat_violet, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, tower_h - 16.0, 0.0)), Vector3(half_span * 2.0, 1.8, 2.4))

		# Schraegseile exakt der gekruemmten Brueckenaussenkante entlang verankern!
		for dir_s in [-1.0, 1.0]:
			for c_idx in range(1, 7):
				var s_anchor := clampf(s_pylon + float(c_idx) * 24.0 * float(dir_s), 40.0, total - 40.0)
				var p_anc := RoadKit.point_at(main, mcum, s_anchor)
				var tg_anc := RoadKit.tangent_at(main, mcum, s_anchor)
				var rv_anc := tg_anc.cross(Vector3.UP).normalized()
				var yaw_anc := atan2(tg_anc.x, tg_anc.z)
				var top_y := tower_h - 4.5 - float(c_idx) * 2.6
				for sgn in [-1.0, 1.0]:
					var a := Vector3(p.x, top_y, p.z) + rv * (float(sgn) * half_span)
					var b := p_anc + rv_anc * (float(sgn) * anchor_half_w) + Vector3(0.0, 0.65, 0.0)
					# Anker-Konsole an der Brueckenaussenkante
					_deco.add_box(_mat_viaduct_dark, Transform3D(Basis(Vector3.UP, yaw_anc), b + Vector3(0.0, -0.35, 0.0)), Vector3(1.1, 1.2, 1.4))
					var mid := (a + b) * 0.5
					var seg := b - a
					var seg_len := seg.length()
					var up_v := seg / maxf(0.001, seg_len)
					var side_v := up_v.cross(Vector3.RIGHT)
					if side_v.length_squared() < 0.01:
						side_v = up_v.cross(Vector3.FORWARD)
					side_v = side_v.normalized()
					var fwd_v := side_v.cross(up_v).normalized()
					var cable_xf := Transform3D(Basis(side_v, up_v, fwd_v), mid)
					_deco.add_box(_mat_cyan if (c_idx % 2 == 0) else _mat_violet, cable_xf, Vector3(0.20, seg_len, 0.20))

	# Zentraler 34 m Neon-Portalbogen ueber der Sued-Geraden (x = 0, z = 2372)
	var mid_idx := RoadKit.nearest_index(main, Vector3(0.0, 14.5, 2372.0))
	var mp := main[mid_idx]
	var mtv := RoadKit.tangent_h(main, mid_idx)
	var myaw := atan2(mtv.x, mtv.z)
	var mxf := Transform3D(Basis(Vector3.UP, myaw), mp)
	var span_hw := FULL_W * 0.5 + 2.0
	for sgn in [-1.0, 1.0]:
		var axf := mxf * Transform3D(Basis.IDENTITY, Vector3(float(sgn) * span_hw, 10.5, 0.0))
		_deco.add_box(_mat_viaduct_dark, axf, Vector3(2.2, 21.0, 2.8))
		_box_collider(axf, Vector3(2.2, 21.0, 2.8))
		_deco.add_box(_mat_violet, mxf * Transform3D(Basis.IDENTITY, Vector3(float(sgn) * (span_hw - 1.15), 10.5, 0.0)), Vector3(0.25, 19.5, 0.6))
	_deco.add_box(_mat_viaduct_dark, mxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 20.5, 0.0)), Vector3(span_hw * 2.0 + 2.4, 2.6, 3.0))
	_deco.add_box(_mat_cyan, mxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 22.0, 0.0)), Vector3(span_hw * 2.0 + 2.8, 0.45, 3.2))
	_deco.add_box(_mat_tiffany, mxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 19.0, 0.0)), Vector3(span_hw * 2.0, 0.35, 3.1))

	for dir_sgn in [-1.0, 1.0]:
		var anchor := Node3D.new()
		anchor.position = mp + Vector3(0.0, 20.5, 0.0)
		anchor.rotation.y = myaw + (0.0 if dir_sgn > 0.0 else PI)
		_root.add_child(anchor)
		var lb := Label3D.new()
		lb.text = "GRAND NEON BRIDGE  ·  SECTOR SUED"
		lb.font_size = 86
		lb.pixel_size = 0.015
		lb.outline_size = 8
		lb.modulate = COL_CYAN
		lb.outline_modulate = COL_VIOLET
		lb.position = Vector3(0.0, 0.0, 1.65)
		lb.visibility_range_end = 680.0
		anchor.add_child(lb)

	_log("Grand Neon Bridge: 2 Pylone (64 m) + 48 Schraegseile + Zentraler Neon-Portalbogen")


# ---------------------------------------------------------------------------
# Ebene 2: "Neon Skyway" (19,5 m) + 4 geschwungene Highspeed-Flyover-Rampen
# ---------------------------------------------------------------------------
static func _build_neon_skyway_and_flyovers(main: PackedVector3Array, mcum: PackedFloat32Array) -> void:
	# Hauptabschnitt des Neon Skyway quer durch die Suedstadt-Hochhausschlucht (z = 1580, y = 19,5 m)
	# Liegt exakt zwischen dem 220m City-Tunnel (Ende z=1540) und Skyline Plaza (z=1620)!
	var sky_ctrl: Array[Vector3] = [
		Vector3(415.0, 19.5, 1605.0),
		Vector3(280.0, 19.5, 1585.0),
		Vector3(140.0, 19.5, 1578.0),
		Vector3(0.0,   19.5, 1576.0),
		Vector3(-140.0, 19.5, 1578.0),
		Vector3(-280.0, 19.5, 1585.0),
		Vector3(-415.0, 19.5, 1605.0),
	]
	var poly := RoadKit.catmull(sky_ctrl, 6.0)
	var cum := RoadKit.cumulative(poly)
	var total: float = cum[cum.size() - 1]

	RoadKit.strip(_deck, RoadKit.offset(poly, -SKYWAY_W * 0.5), RoadKit.offset(poly, SKYWAY_W * 0.5), Y_ASPHALT)
	RoadKit.paint_line(_paint_violet, poly, cum, 0.0, 0.30, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_white, poly, cum, -4.1, 0.16, 10.0, total - 10.0, 6.0, 12.0, Y_ASPHALT + 0.015)
	RoadKit.paint_line(_paint_white, poly, cum, 4.1, 0.16, 10.0, total - 10.0, 6.0, 12.0, Y_ASPHALT + 0.015)
	RoadKit.paint_line(_paint_cyan, poly, cum, -(SKYWAY_W * 0.5 - 0.55), 0.26, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_cyan, poly, cum, (SKYWAY_W * 0.5 - 0.55), 0.26, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)

	var parapet := PackedVector2Array([Vector2(-0.28, 0.0), Vector2(-0.22, 1.08), Vector2(0.22, 1.08), Vector2(0.28, 0.0)])
	RoadKit.extrude(_concrete, RoadKit.offset(poly, -(SKYWAY_W * 0.5 + 0.32)), parapet, 0.0, 0.3)
	RoadKit.extrude(_concrete, RoadKit.offset(poly, (SKYWAY_W * 0.5 + 0.32)), parapet, 0.0, 0.3)
	RoadKit.ribbon(_paint_violet, poly, -(SKYWAY_W * 0.5 + 0.32), 0.22, 1.10, 0.2)
	RoadKit.ribbon(_paint_violet, poly, (SKYWAY_W * 0.5 + 0.32), 0.22, 1.10, 0.2)

	_build_viaduct_supports(poly, cum, SKYWAY_W * 0.5 + 0.6, 56.0, false)

	# Futuristische Neon-Torboegen ueber dem gesamten Neon Skyway (Spektakulaere Skyline-Fahrt!)
	var d := 60.0
	var arch_i := 0
	while d < total - 60.0:
		var idx := _idx_at(cum, d)
		var p := poly[idx]
		var tv := RoadKit.tangent_h(poly, idx)
		var yaw := atan2(tv.x, tv.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw), p)
		var hw := SKYWAY_W * 0.5 + 0.55
		var mat := _mat_cyan if (arch_i % 2 == 0) else _mat_violet
		_deco.add_box(_mat_viaduct_dark, xf * Transform3D(Basis.IDENTITY, Vector3(-hw, 4.6, 0.0)), Vector3(0.65, 9.2, 0.65))
		_deco.add_box(_mat_viaduct_dark, xf * Transform3D(Basis.IDENTITY, Vector3(hw, 4.6, 0.0)), Vector3(0.65, 9.2, 0.65))
		_deco.add_box(mat, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 9.1, 0.0)), Vector3(hw * 2.0 + 0.9, 0.44, 0.58))
		arch_i += 1
		d += 58.0

	_register(poly, SKYWAY_W + 2.0, true, 4, SKYWAY_W * 0.5 + 5.0, 26.0, "Neon_Skyway_Ebene2")
	_log("Neon Skyway (Ebene 2, 19.5 m): Laenge %.0f m durch Suedstadt-Skyline" % total)

	# 4 nahtlose Highspeed-Flyover-Rampen verbinden Ebene 1 (A1) mit Ebene 2 (Neon Skyway)!
	# Tangentiale Anbindung an die A1-Innenfahrbahn (mit echten Leitplankenluecken in _zones_in!)
	var in_fwd := RoadKit.offset(main, OFFSET)
	var in_cum := RoadKit.cumulative(in_fwd)
	var in_rev := RoadKit.reversed_poly(in_fwd)
	var in_rev_cum := RoadKit.cumulative(in_rev)
	var in_total: float = in_cum[in_cum.size() - 1]

	# Ost-Ende des Skyway: poly[0] = (415, 19.5, 1605), West-Richtung = (-1, 0, 0)
	var east_end := poly[0]
	var east_in_dir := RoadKit.tangent_h(poly, 0)         # zeigt nach Westen (in Skyway hinein)
	# West-Ende des Skyway: poly[last] = (-415, 19.5, 1605)
	var west_end := poly[poly.size() - 1]
	var west_out_dir := RoadKit.tangent_h(poly, poly.size() - 1) # zeigt nach Westen (aus Skyway hinaus)

	# Stationen auf der A1 fuer die 4 Flyover-Rampen (100% getrennt von den Bodenrampen bei lr=195 m!):
	# Kreuz Sued Ost/West liegen bei s_c (~z=1700), Bodenrampen bei s_c ± 195 m (z ≈ 1505..1895).
	# Die 4 Skyway-Flyover starten weit davor/dahinter (s_c ± 365 m -> z ≈ 1320 & z ≈ 2060)!
	var ic_e := RoadKit.nearest_index(main, Vector3(345.0, 0.0, 1700.0))
	var ic_w := RoadKit.nearest_index(main, Vector3(-345.0, 0.0, 1700.0))
	var se_c: float = mcum[ic_e]
	var sw_c: float = mcum[ic_w]
	var idx_e_n := _idx_at(mcum, se_c - 395.0)
	var idx_e_s := _idx_at(mcum, se_c + 365.0)
	var idx_w_s := _idx_at(mcum, sw_c - 365.0)
	var idx_w_n := _idx_at(mcum, sw_c + 395.0)

	_flyover_ramp(in_fwd, in_cum, 1.0, in_cum[idx_e_n], mcum[idx_e_n], true, east_end + Vector3(0.0, 0.0, -4.4), east_in_dir, "Flyover Ost-Nord -> Skyway")
	_flyover_ramp(in_rev, in_rev_cum, -1.0, in_total - in_cum[idx_e_s], mcum[idx_e_s], false, east_end + Vector3(0.0, 0.0, 4.4), east_in_dir, "Flyover Skyway -> Ost-Sued")
	_flyover_ramp(in_fwd, in_cum, 1.0, in_cum[idx_w_s], mcum[idx_w_s], true, west_end + Vector3(0.0, 0.0, 4.4), -west_out_dir, "Flyover West-Sued -> Skyway")
	_flyover_ramp(in_rev, in_rev_cum, -1.0, in_total - in_cum[idx_w_n], mcum[idx_w_n], false, west_end + Vector3(0.0, 0.0, -4.4), -west_out_dir, "Flyover Skyway -> West-Nord")

	# Schilder fuer Neon Skyway Abzweigungen
	_gantries.append({"s": mcum[idx_e_n] - 110.0, "side": 1.0, "text1": "NEON SKYWAY  EBENE 2", "text2": "EXPRESS  >>>"})
	_gantries.append({"s": mcum[idx_w_s] - 150.0, "side": 1.0, "text1": "NEON SKYWAY  EBENE 2", "text2": "EXPRESS  >>>"})


static func _flyover_ramp(
	trav: PackedVector3Array,
	tcum: PackedFloat32Array,
	side: float,
	s0: float,
	main_s: float,
	forward_on_main: bool,
	end_pt: Vector3,
	end_heading: Vector3,
	tag: String
) -> void:
	# Registriere Leitplankenluecke auf der Innenfahrbahn!
	var zlen := TAPER_LEN + PARALLEL_LEN + 16.0
	if forward_on_main:
		_zones_in.append(Vector2(main_s - 8.0, main_s + zlen))
	else:
		_zones_in.append(Vector2(main_s - zlen, main_s + 8.0))

	var par_end := s0 + TAPER_LEN + PARALLEL_LEN
	var n_a := int(ceil((par_end - s0) / 4.0))
	var path := PackedVector3Array()
	var widths := PackedFloat32Array()
	for k in range(n_a + 1):
		var d := lerpf(s0, par_end, float(k) / float(n_a))
		var q := RoadKit.point_at(trav, tcum, d)
		var tg := RoadKit.tangent_at(trav, tcum, d)
		var rg := tg.cross(Vector3.UP).normalized()
		var w := maxf(0.15, LANE_ADD * RoadKit.smooth01((d - s0) / TAPER_LEN))
		path.append(q + rg * side * (CARRW * 0.5 + w * 0.5))
		widths.append(w)

	var c_e := path[path.size() - 1]
	var tg_e := RoadKit.tangent_at(trav, tcum, par_end)
	var chord := Vector2(c_e.x - end_pt.x, c_e.z - end_pt.z).length()
	var h := RoadKit.hermite(
		Vector3(c_e.x, 0.0, c_e.z),
		tg_e * chord * 0.68,
		Vector3(end_pt.x, 0.0, end_pt.z),
		end_heading.normalized() * chord * 0.68,
		4.0
	)
	var first_h := path.size()
	for i in range(1, h.size()):
		var t := float(i) / float(h.size() - 1)
		var pt := h[i]
		pt.y = lerpf(c_e.y, end_pt.y, RoadKit.smooth01(t))
		path.append(pt)
		widths.append(lerpf(LANE_ADD, FLYOVER_W, RoadKit.smooth01(float(i) / maxf(1.0, float(h.size()) * 0.25))))

	var rr: Array = RoadKit.min_radius(path.slice(first_h - 1), 3)
	_log("  %s: Laenge %.0f m, min. Radius %.0f m, Y %.1f -> %.1f m" % [tag, RoadKit.length_of(path), rr[0], c_e.y, end_pt.y])

	var half := PackedFloat32Array()
	var neg := PackedFloat32Array()
	for w in widths:
		half.append(w * 0.5)
		neg.append(-w * 0.5)
	RoadKit.strip(_deck, RoadKit.offset_var(path, neg), RoadKit.offset_var(path, half), Y_ASPHALT)

	# Neon-Markierungen & beleuchtete Bruestungen auf dem Flyover
	var pcum := RoadKit.cumulative(path)
	var ptotal: float = pcum[pcum.size() - 1]
	var i_start := _idx_at(pcum, TAPER_LEN * 0.65)
	var sub_f := path.slice(i_start)
	var parapet := PackedVector2Array([Vector2(-0.24, 0.0), Vector2(-0.18, 1.02), Vector2(0.18, 1.02), Vector2(0.24, 0.0)])
	var gr_out := PackedFloat32Array()
	var gr_in := PackedFloat32Array()
	for k in range(i_start, path.size()):
		gr_out.append(side * (widths[k] * 0.5 + 0.30))
		gr_in.append(-side * (widths[k] * 0.5 + 0.30))
	RoadKit.extrude(_concrete, RoadKit.offset_var(sub_f, gr_out), parapet, 0.0, 0.3)
	RoadKit.ribbon(_paint_violet, RoadKit.offset_var(sub_f, gr_out), 0.0, 0.20, 1.05, 0.2)
	var i_in := _idx_at(pcum, par_end - s0 + 18.0)
	if path.size() - i_in > 4:
		var sub_in := path.slice(i_in)
		var gr_in2 := PackedFloat32Array()
		for k in range(i_in, path.size()):
			gr_in2.append(-side * (widths[k] * 0.5 + 0.30))
		RoadKit.extrude(_concrete, RoadKit.offset_var(sub_in, gr_in2), parapet, 0.0, 0.3)
		RoadKit.ribbon(_paint_cyan, RoadKit.offset_var(sub_in, gr_in2), 0.0, 0.20, 1.05, 0.2)

	var fsub := path.slice(first_h - 1)
	_build_viaduct_supports(fsub, RoadKit.cumulative(fsub), FLYOVER_W * 0.5 + 0.4, 44.0, false)
	_register(path, FLYOVER_W + 2.0, true, 3, FLYOVER_W * 0.5 + 4.0, 20.0, tag)


# ---------------------------------------------------------------------------
# Parallele Sued-Hochautobahn "Harbor Parallel Expressway" (9 m Hoehe)
# ---------------------------------------------------------------------------
static func _build_harbor_parallel_expressway(main: PackedVector3Array, mcum: PackedFloat32Array) -> void:
	# Verlaeuft parallel noerdlich der Grand Neon Bridge (z ≈ 2110, y = 9.0 m) und
	# zweigt sanft von der A1 Ost/West Suedkurve ab und muendet dort wieder ein!
	var in_fwd := RoadKit.offset(main, OFFSET)
	var in_cum := RoadKit.cumulative(in_fwd)
	var in_rev := RoadKit.reversed_poly(in_fwd)
	var in_rev_cum := RoadKit.cumulative(in_rev)
	var in_total: float = in_cum[in_cum.size() - 1]

	var ctrl: Array[Vector3] = [
		Vector3(310.0, 9.5, 2215.0),
		Vector3(170.0, 9.0, 2205.0),
		Vector3(0.0,   9.0, 2202.0),
		Vector3(-170.0, 9.0, 2205.0),
		Vector3(-310.0, 9.5, 2215.0),
	]
	var poly := RoadKit.catmull(ctrl, 6.0)
	var cum := RoadKit.cumulative(poly)
	var total: float = cum[cum.size() - 1]

	RoadKit.strip(_deck, RoadKit.offset(poly, -HARBOR_W * 0.5), RoadKit.offset(poly, HARBOR_W * 0.5), Y_ASPHALT)
	RoadKit.paint_line(_paint_cyan, poly, cum, -(HARBOR_W * 0.5 - 0.5), 0.24, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_cyan, poly, cum, (HARBOR_W * 0.5 - 0.5), 0.24, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_violet, poly, cum, 0.0, 0.24, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_white, poly, cum, -3.75, 0.15, 10.0, total - 10.0, 6.0, 12.0, Y_ASPHALT + 0.015)
	RoadKit.paint_line(_paint_white, poly, cum, 3.75, 0.15, 10.0, total - 10.0, 6.0, 12.0, Y_ASPHALT + 0.015)

	var parapet := PackedVector2Array([Vector2(-0.26, 0.0), Vector2(-0.20, 1.0), Vector2(0.20, 1.0), Vector2(0.26, 0.0)])
	RoadKit.extrude(_concrete, RoadKit.offset(poly, -(HARBOR_W * 0.5 + 0.30)), parapet, 0.0, 0.3)
	RoadKit.extrude(_concrete, RoadKit.offset(poly, (HARBOR_W * 0.5 + 0.30)), parapet, 0.0, 0.3)
	RoadKit.ribbon(_paint_cyan, poly, -(HARBOR_W * 0.5 + 0.30), 0.18, 1.03, 0.2)
	RoadKit.ribbon(_paint_cyan, poly, (HARBOR_W * 0.5 + 0.30), 0.18, 1.03, 0.2)

	_build_viaduct_supports(poly, cum, HARBOR_W * 0.5 + 0.5, 48.0, false)
	_register(poly, HARBOR_W + 2.0, true, 4, HARBOR_W * 0.5 + 5.0, 24.0, "Harbor_Parallel_Expressway")

	# Tangentiale Highspeed-Einfaedelung an die A1 Sued-Ost- und Sued-West-Kurve (weiter noerdlich als z=2215 -> R > 110 m!)
	var ic_e := RoadKit.nearest_index(main, Vector3(345.0, 0.0, 1700.0))
	var ic_w := RoadKit.nearest_index(main, Vector3(-345.0, 0.0, 1700.0))
	var idx_e := _idx_at(mcum, mcum[ic_e] + 405.0)
	var idx_w := _idx_at(mcum, mcum[ic_w] - 405.0)
	var e_tan := RoadKit.tangent_h(poly, 0)
	var w_tan := RoadKit.tangent_h(poly, poly.size() - 1)
	_flyover_ramp(in_fwd, in_cum, 1.0, in_cum[idx_e], mcum[idx_e], true, poly[0], e_tan, "Harbor Express Einfahrt Ost")
	_flyover_ramp(in_rev, in_rev_cum, -1.0, in_total - in_cum[idx_w], mcum[idx_w], false, poly[poly.size() - 1], -w_tan, "Harbor Express Einfahrt West")
	_log("Harbor Parallel Expressway (9.0 m): Laenge %.0f m parallel zur Grand Neon Bridge" % total)


# ---------------------------------------------------------------------------
# Anschlussstellen & Ebene 0 der Autobahnkreuze
# ---------------------------------------------------------------------------
static func _existing_road_point(city: Node3D, CR: GDScript, def: Dictionary) -> Dictionary:
	var pts: Array
	var src := str(def["source"])
	if src == "landstrasse":
		pts = CR.PTS
	else:
		var idx := int(src.split(":")[1])
		pts = (CR.CITY_ROUTES[idx] as Dictionary)["pts"]
	var curve: Curve3D = city._make_smooth_curve(pts)
	var hint: Vector3 = def["hint"]
	var best := 1e20
	var best_d := 0.0
	var clen := curve.get_baked_length()
	var d := 0.0
	while d <= clen:
		var p := curve.sample_baked(d, true)
		var dd := Vector2(p.x - hint.x, p.z - hint.z).length_squared()
		if dd < best:
			best = dd
			best_d = d
		d += 2.0
	var pos := curve.sample_baked(best_d, true)
	var tg := curve.sample_baked(minf(clen, best_d + 3.0), true) - curve.sample_baked(maxf(0.0, best_d - 3.0), true)
	tg.y = 0.0
	tg = tg.normalized()
	return {"pos": Vector3(pos.x, 0.0, pos.z), "tan": tg}


static func _build_anschluss(city: Node3D, CR: GDScript, main: PackedVector3Array, mcum: PackedFloat32Array, def: Dictionary) -> void:
	var nm := str(def["name"])
	var elevated: bool = bool(def["elevated"])
	var ex := _existing_road_point(city, CR, def)
	var rw: Vector3 = ex["pos"]
	var ic := RoadKit.nearest_index(main, rw)
	var pc := main[ic]
	var pc_flat := Vector3(pc.x, 0.0, pc.z)
	var to_rw := Vector3(rw.x - pc.x, 0.0, rw.z - pc.z)
	var dist := to_rw.length()
	var rv := to_rw / maxf(0.001, dist)
	var tv := RoadKit.tangent_h(main, ic)
	var s_c: float = mcum[ic]
	var lr: float = def["lr"]
	var far: float = def["far"]
	_log("%s: Kreisel (%.0f, %.0f), Abstand %.0f m, A1-Hoehe %.1f m" % [nm, rw.x, rw.z, dist, pc.y])
	var re := pc_flat - rv * far

	# Rampenbereiche fuer Innen- UND Aussenfahrbahn getrennt eintragen
	var zone_len := TAPER_LEN + PARALLEL_LEN + 16.0
	_zones_in.append(Vector2(s_c - lr - 8.0, s_c - lr + zone_len))
	_zones_in.append(Vector2(s_c + lr - zone_len, s_c + lr + 8.0))
	_zones_out.append(Vector2(s_c - lr - 8.0, s_c - lr + zone_len))
	_zones_out.append(Vector2(s_c + lr - zone_len, s_c + lr + 8.0))

	# Neon-Kreisverkehre
	_roundabout(rw, RING_RO, RING_RI, true, "Kreisel_" + nm.replace(" ", "_"))
	_roundabout(re, RING_RO, RING_RI, false, "KreiselFern_" + nm.replace(" ", "_"))
	junction_zones.append(Vector3(rw.x, rw.z, RING_RO + 10.0))

	# Querstrasse: Bei erhoehter A1 (10,5 m) Unterfuehrung auf 0 m, sonst Neon-Bruecke auf 7 m
	_cross_road(pc_flat, rv, dist, far, not elevated, nm + " Querstrasse")

	# 4 breite 2-spurige Rampen mit sanftem 3D-Uebergang
	var in_fwd := RoadKit.offset(main, OFFSET)
	var in_cum := RoadKit.cumulative(in_fwd)
	var in_rev := RoadKit.reversed_poly(in_fwd)
	var in_rev_cum := RoadKit.cumulative(in_rev)
	var out_fwd := RoadKit.offset(main, -OFFSET)
	var out_cum := RoadKit.cumulative(out_fwd)
	var out_rev := RoadKit.reversed_poly(out_fwd)
	var out_rev_cum := RoadKit.cumulative(out_rev)
	var in_total: float = in_cum[in_cum.size() - 1]
	var out_total: float = out_cum[out_cum.size() - 1]
	var d_in_lo: float = in_cum[_idx_at(mcum, s_c - lr)]
	var d_in_hi: float = in_cum[_idx_at(mcum, s_c + lr)]
	var d_out_lo: float = out_cum[_idx_at(mcum, s_c - lr)]
	var d_out_hi: float = out_cum[_idx_at(mcum, s_c + lr)]
	var pe := deg_to_rad(float(def["phi_exit"]))
	var pn := deg_to_rad(float(def["phi_entry"]))
	var ring_in := RING_RO - 2.5

	var a_exit := (-tv * sin(pe) - rv * cos(pe)).normalized()
	_ramp(in_fwd, in_cum, 1.0, d_in_lo, rw + a_exit * ring_in, -a_exit, nm + " Ausfahrt innen")
	var a_entry := (tv * sin(pn) - rv * cos(pn)).normalized()
	_ramp(in_rev, in_rev_cum, -1.0, in_total - d_in_hi, rw + a_entry * ring_in, -a_entry, nm + " Auffahrt innen")
	var b_exit := (tv * sin(pe) + rv * cos(pe)).normalized()
	_ramp(out_rev, out_rev_cum, 1.0, out_total - d_out_hi, re + b_exit * ring_in, -b_exit, nm + " Ausfahrt aussen")
	var b_entry := (-tv * sin(pn) + rv * cos(pn)).normalized()
	_ramp(out_fwd, out_cum, -1.0, d_out_lo, re + b_entry * ring_in, -b_entry, nm + " Auffahrt aussen")

	_gantries.append({"s": s_c - lr - 300.0, "side": 1.0, "text1": str(def["sign"]), "text2": "AUSFAHRT  300 m"})
	_gantries.append({"s": s_c - lr - 18.0,  "side": 1.0, "text1": str(def["sign"]), "text2": "AUSFAHRT  >>>"})
	_gantries.append({"s": s_c + lr + 300.0, "side": -1.0, "text1": str(def["sign"]), "text2": "AUSFAHRT  300 m"})
	_gantries.append({"s": s_c + lr + 18.0,  "side": -1.0, "text1": str(def["sign"]), "text2": "AUSFAHRT  >>>"})


static func _ramp(trav: PackedVector3Array, tcum: PackedFloat32Array, side: float, s0: float, end_pt: Vector3, end_heading: Vector3, tag: String) -> void:
	var par_end := s0 + TAPER_LEN + PARALLEL_LEN
	var n_a := int(ceil((par_end - s0) / 4.0))
	var path := PackedVector3Array()
	var widths := PackedFloat32Array()
	for k in range(n_a + 1):
		var d := lerpf(s0, par_end, float(k) / float(n_a))
		var q := RoadKit.point_at(trav, tcum, d)
		var tg := RoadKit.tangent_at(trav, tcum, d)
		var rg := tg.cross(Vector3.UP).normalized()
		var w := maxf(0.12, LANE_ADD * RoadKit.smooth01((d - s0) / TAPER_LEN))
		path.append(q + rg * side * (CARRW * 0.5 + w * 0.5))
		widths.append(w)

	var c_e := path[path.size() - 1]
	var tg_e := RoadKit.tangent_at(trav, tcum, par_end)
	var e := Vector3(end_pt.x, 0.0, end_pt.z)
	var chord := Vector2(c_e.x - e.x, c_e.z - e.z).length()
	var h := RoadKit.hermite(
		Vector3(c_e.x, 0.0, c_e.z),
		tg_e * chord * 0.64,
		e,
		end_heading * chord * 0.64,
		4.0
	)
	var first_h := path.size()
	for i in range(1, h.size()):
		var t := float(i) / float(h.size() - 1)
		var pt := h[i]
		pt.y = lerpf(c_e.y, 0.0, RoadKit.smooth01(t))
		path.append(pt)
		widths.append(lerpf(LANE_ADD, RAMP_W, RoadKit.smooth01(float(i) / maxf(1.0, float(h.size()) * 0.28))))

	var rr: Array = RoadKit.min_radius(path.slice(first_h - 1), 3)
	_log("  %s: Laenge %.0f m, min. Radius %.0f m" % [tag, RoadKit.length_of(path), rr[0]])

	var half := PackedFloat32Array()
	var neg := PackedFloat32Array()
	for w in widths:
		half.append(w * 0.5)
		neg.append(-w * 0.5)
	RoadKit.strip(_deck, RoadKit.offset_var(path, neg), RoadKit.offset_var(path, half), Y_ASPHALT)

	var pcum := RoadKit.cumulative(path)
	var ptotal: float = pcum[pcum.size() - 1]
	var o_out_a := PackedFloat32Array()
	var o_out_b := PackedFloat32Array()
	var o_in_a := PackedFloat32Array()
	var o_in_b := PackedFloat32Array()
	for i in range(path.size()):
		var w: float = widths[i]
		o_out_a.append(side * (w * 0.5 - 0.35) - 0.13)
		o_out_b.append(side * (w * 0.5 - 0.35) + 0.13)
		o_in_a.append(-side * (w * 0.5 - 0.35) - 0.13)
		o_in_b.append(-side * (w * 0.5 - 0.35) + 0.13)
	var i_paint0 := _idx_at(pcum, TAPER_LEN * 0.55)
	var i_end := _idx_at(pcum, ptotal - 12.0)
	var i_inner0 := _idx_at(pcum, par_end - s0 + 8.0)
	RoadKit.strip(_paint_cyan, RoadKit.offset_var(path, o_out_a).slice(i_paint0, i_end + 1), RoadKit.offset_var(path, o_out_b).slice(i_paint0, i_end + 1), Y_ASPHALT + 0.016, 0.2)
	RoadKit.strip(_paint_violet, RoadKit.offset_var(path, o_in_a).slice(i_inner0, i_end + 1), RoadKit.offset_var(path, o_in_b).slice(i_inner0, i_end + 1), Y_ASPHALT + 0.016, 0.2)

	var gr_off := PackedFloat32Array()
	for i in range(path.size()):
		gr_off.append(side * (widths[i] * 0.5 + 0.78))
	var outer_path := RoadKit.offset_var(path, gr_off)
	var g0 := _idx_at(pcum, TAPER_LEN * 0.55)
	var g1 := _idx_at(pcum, ptotal - 16.0)
	if g1 - g0 > 3:
		_neon_guardrail(outer_path.slice(g0, g1 + 1), MaterialLibrary.get_dark_steel_material(), _mat_cyan)

	if c_e.y > 1.5:
		var fsub := path.slice(first_h - 1)
		_build_viaduct_supports(fsub, RoadKit.cumulative(fsub), RAMP_W * 0.5 + 0.4, 42.0, false)

	_register(path, RAMP_W + 3.0, false, 3, RAMP_W * 0.5 + 4.0, 18.0, tag)


# ---------------------------------------------------------------------------
# Neon-Kreisverkehr
# ---------------------------------------------------------------------------
static func _circle_pts(c: Vector3, r: float, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(n + 1):
		var a := TAU * float(i) / float(n)
		out.append(Vector3(c.x + cos(a) * r, 0.0, c.z + sin(a) * r))
	return out


static func _roundabout(c: Vector3, ro: float, ri: float, on_existing: bool, nm: String) -> void:
	var n := 56
	RoadKit.strip(_deck, _circle_pts(c, ro, n), _circle_pts(c, ri, n), Y_RING, 0.05)
	RoadKit.strip(_paint_cyan, _circle_pts(c, ri + 0.65, n), _circle_pts(c, ri + 0.30, n), Y_RING + 0.016, 0.2)
	RoadKit.strip(_paint_violet, _circle_pts(c, ro - 0.30, n), _circle_pts(c, ro - 0.65, n), Y_RING + 0.016, 0.2)

	var island := Node3D.new()
	island.name = nm
	island.position = c
	_root.add_child(island)
	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = ri - 0.1
	rim_mesh.bottom_radius = ri
	rim_mesh.height = 0.55
	rim_mesh.radial_segments = 40
	rim.mesh = rim_mesh
	rim.material_override = _mat_viaduct_dark
	rim.position = Vector3(0.0, 0.275, 0.0)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	island.add_child(rim)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = ri - 0.2
	cyl.height = 0.55
	col.shape = cyl
	col.position = c + Vector3(0.0, 0.275, 0.0)
	_body.add_child(col)

	StatuePlacer.place(island, StatuePlacer.next_model(), Vector3(0.0, 0.55, 0.0), 0.0, false)
	StatuePlacer.add_island_ring(island, Vector3(0.0, 0.45, 0.0), ri - 0.5)

	var ring_pts := _circle_pts(c, (ro + ri) * 0.5, 16)
	_register(ring_pts, ro - ri + 2.0, true, 1, ro + 12.0, ro + 18.0, nm)
	clear_zones.append(Vector4(c.x, c.z, 0.0, ro + 20.0))
	if on_existing:
		_log("  Neon-Kreisel auf bestehender Strasse: (%.0f, %.0f)" % [c.x, c.z])


# ---------------------------------------------------------------------------
# Querstrasse (Neon-Bruecke ueber A1 oder ebenerdige Unterfuehrung)
# ---------------------------------------------------------------------------
static func _cross_road(pc: Vector3, rv: Vector3, d_near: float, d_far: float, over_bridge: bool, tag: String) -> void:
	var u_start := d_near - (RING_RO - 3.0)
	var u_end := -(d_far - (RING_RO - 3.0))
	var run_near := maxf(44.0, (d_near - RING_RO) - BRIDGE_HALF)
	var run_far := maxf(44.0, (d_far - RING_RO) - BRIDGE_HALF)
	var n := int(ceil((u_start - u_end) / 3.0))
	var poly := PackedVector3Array()
	for i in range(n + 1):
		var u := lerpf(u_start, u_end, float(i) / float(n))
		var y := 0.0
		if over_bridge:
			var run := run_near if u > 0.0 else run_far
			y = BRIDGE_Y * (1.0 - RoadKit.smooth01((absf(u) - BRIDGE_HALF) / run))
		poly.append(pc + rv * u + Vector3(0.0, y, 0.0))

	var cum := RoadKit.cumulative(poly)
	var total: float = cum[cum.size() - 1]
	RoadKit.strip(_deck, RoadKit.offset(poly, -CROSS_W * 0.5), RoadKit.offset(poly, CROSS_W * 0.5), Y_ASPHALT)
	RoadKit.paint_line(_paint_cyan, poly, cum, -(CROSS_W * 0.5 - 0.55), 0.24, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_cyan, poly, cum, (CROSS_W * 0.5 - 0.55), 0.24, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_violet, poly, cum, 0.0, 0.20, 12.0, total - 12.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_white, poly, cum, -3.75, 0.15, 14.0, total - 14.0, 4.0, 8.0, Y_ASPHALT + 0.015)
	RoadKit.paint_line(_paint_white, poly, cum, 3.75, 0.15, 14.0, total - 14.0, 4.0, 8.0, Y_ASPHALT + 0.015)

	if over_bridge:
		var parapet := PackedVector2Array([Vector2(-0.28, 0.0), Vector2(-0.22, 1.02), Vector2(0.22, 1.02), Vector2(0.28, 0.0)])
		var lift: Array[int] = []
		for i in range(poly.size()):
			if poly[i].y > 0.45:
				lift.append(i)
		if lift.size() > 3:
			var sub := poly.slice(lift[0], lift[lift.size() - 1] + 1)
			RoadKit.extrude(_concrete, RoadKit.offset(sub, -(CROSS_W * 0.5 + 0.45)), parapet, 0.0, 0.3)
			RoadKit.extrude(_concrete, RoadKit.offset(sub, CROSS_W * 0.5 + 0.45), parapet, 0.0, 0.3)
			RoadKit.ribbon(_paint_cyan, sub, -(CROSS_W * 0.5 + 0.45), 0.20, 1.05, 0.2)
			RoadKit.ribbon(_paint_cyan, sub, CROSS_W * 0.5 + 0.45, 0.20, 1.05, 0.2)

		var yaw := atan2(rv.x, rv.z)
		var slab := Transform3D(Basis(Vector3.UP, yaw), pc + Vector3(0.0, BRIDGE_Y - 0.6, 0.0))
		_deco.add_box(_mat_viaduct_dark, slab, Vector3(CROSS_W + 2.0, 1.1, BRIDGE_HALF * 2.0))
		for sgn in [-1.0, 1.0]:
			var wp := pc + rv * (float(sgn) * BRIDGE_HALF) + Vector3(0.0, BRIDGE_Y * 0.5 - 0.1, 0.0)
			var xf := Transform3D(Basis(Vector3.UP, yaw), wp)
			_deco.add_box(_mat_viaduct_dark, xf, Vector3(CROSS_W + 4.0, BRIDGE_Y + 0.2, 1.8))
			_box_collider(xf, Vector3(CROSS_W + 4.0, BRIDGE_Y + 0.2, 1.8))

	_register(poly, CROSS_W + 2.0, false, 4, CROSS_W * 0.5 + 4.0, 20.0, tag)


static func _box_collider(xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = xf
	_body.add_child(cs)


# ---------------------------------------------------------------------------
# Nord-Kehren & 4-spurige Altstadt-Zubringer
# ---------------------------------------------------------------------------
static func _road_between(poly: PackedVector3Array, width: float, tag: String) -> void:
	var cum := RoadKit.cumulative(poly)
	var total: float = cum[cum.size() - 1]
	RoadKit.strip(_deck, RoadKit.offset(poly, -width * 0.5), RoadKit.offset(poly, width * 0.5), Y_ASPHALT)
	RoadKit.paint_line(_paint_cyan, poly, cum, -(width * 0.5 - 0.45), 0.24, 4.0, total - 4.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_cyan, poly, cum, (width * 0.5 - 0.45), 0.24, 4.0, total - 4.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	RoadKit.paint_line(_paint_violet, poly, cum, 0.0, 0.18, 6.0, total - 6.0, 0.0, 0.0, Y_ASPHALT + 0.016)
	var rr: Array = RoadKit.min_radius(poly, 3)
	_log("%s: Laenge %.0f m, min. Radius %.0f m" % [tag, total, rr[0]])
	_register(poly, width + 2.0, false, 3, width * 0.5 + 4.0, 20.0, tag)


static func _end_hairpin(c: Vector3, nm: String) -> void:
	var ctrl := PackedVector3Array([
		c + Vector3(-OFFSET, 0.0, 34.0),
		c + Vector3(-42.0, 0.0, -4.0),
		c + Vector3(-40.0, 0.0, -38.0),
		c + Vector3(0.0, 0.0, -56.0),
		c + Vector3(40.0, 0.0, -38.0),
		c + Vector3(42.0, 0.0, -4.0),
		c + Vector3(OFFSET, 0.0, 34.0),
	])
	var poly := RoadKit.catmull(ctrl, 5.0)
	_road_between(poly, CROSS_W, nm)


static func _build_zubringer(city: Node3D) -> void:
	var plaza := Vector3(134.0, 0.0, 132.0)
	var a := deg_to_rad(24.0)
	var p0 := plaza + Vector3(cos(a), 0.0, sin(a)) * 21.0
	var p1 := R_N_CENTER + Vector3(-(RING_RO - 1.0), 0.0, 0.0)
	var chord := p0.distance_to(p1)
	var z1 := RoadKit.hermite(p0, Vector3(cos(a), 0.0, sin(a)) * chord * 0.9, p1, Vector3(1.0, 0.0, 0.0) * chord * 0.9, 4.0)
	_road_between(z1, 15.0, "Zubringer Alte Muehle")

	var ring_curve: Curve3D = city._road_splines[5]["curve"]
	var best := 1e20
	var best_d := 0.0
	var clen := ring_curve.get_baked_length()
	var d := 0.0
	var target_hint := Vector3(-150.0, 0.0, 138.0)
	while d <= clen:
		var q := ring_curve.sample_baked(d, true)
		var dd := Vector2(q.x - target_hint.x, q.z - target_hint.z).length_squared()
		if dd < best:
			best = dd
			best_d = d
		d += 2.0
	var pr := ring_curve.sample_baked(best_d, true)
	pr.y = 0.0
	var s0 := R_NW_CENTER + Vector3(RING_RO - 1.0, 0.0, 0.0)
	var chord2 := s0.distance_to(pr)
	var dir2 := (pr - s0).normalized()
	var z2 := RoadKit.hermite(pr, -dir2 * chord2 * 0.9, s0, Vector3(-1.0, 0.0, 0.0) * chord2 * 0.9, 4.0)
	_road_between(z2, 15.0, "Zubringer Weinberg-Ring")


# ---------------------------------------------------------------------------
# Gelaende-Erweiterung & Beleuchtete Neon-Metropol-Kulisse
# ---------------------------------------------------------------------------
static func _build_ground_extension() -> void:
	var mat := MaterialLibrary.get_urban_plaza_material()
	var plates: Array[Array] = [
		[Vector3(0.0, 0.0, 2480.0), Vector2(2200.0, 480.0)],
		[Vector3(840.0, 0.0, 1700.0), Vector2(480.0, 1750.0)],
		[Vector3(-840.0, 0.0, 1700.0), Vector2(480.0, 1750.0)],
	]
	var body := StaticBody3D.new()
	body.name = "ErweiterungsGelaende"
	_root.add_child(body)
	for pl in plates:
		var c: Vector3 = pl[0]
		var sz: Vector2 = pl[1]
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(sz.x, 1.0, sz.y)
		cs.shape = box
		cs.position = c + Vector3(0.0, -0.5, 0.0)
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = sz
		mi.mesh = pm
		mi.material_override = mat
		mi.position = c + Vector3(0.0, -0.02, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)


## Futuristische Neon-Industriegebiete & Skyline-Tuerme entlang der Aussenflanken der Autobahn
## (strikt ausserhalb aller Fahrbahnen & Rampen!).
static func _build_metropolis_backdrop() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2077
	var glass := MaterialLibrary.get_skyscraper_facade_material(2)
	var teal_glass := MaterialLibrary.get_skyscraper_facade_material(4)
	var spots: Array[Vector2] = []

	# Ost- & West-Industrie- und Cyber-Distrikt (x = ±680..±840, z = 1100..2350)
	for side in [-1.0, 1.0]:
		var z := 1080.0
		while z <= 2340.0:
			spots.append(Vector2(float(side) * rng.randf_range(685.0, 825.0), z + rng.randf_range(-18.0, 18.0)))
			z += 85.0
	# Sued-Metropol-Horizont hinter der Grand Neon Bridge (z = 2475..2610, x = -720..+720)
	var x := -700.0
	while x <= 700.0:
		spots.append(Vector2(x + rng.randf_range(-18.0, 18.0), rng.randf_range(2480.0, 2600.0)))
		x += 82.0

	var count := 0
	for p2 in spots:
		var w := rng.randf_range(24.0, 44.0)
		var d := rng.randf_range(24.0, 42.0)
		var rad := sqrt(w * w + d * d) * 0.5
		if near_network(p2, rad + 18.0) or in_junction(p2, rad + 18.0):
			continue
		var is_ind := rng.randf() < 0.35
		var h := rng.randf_range(18.0, 34.0) if is_ind else rng.randf_range(48.0, 128.0)
		var base_mat: Material = _mat_tower_dark if is_ind else (glass if rng.randf() < 0.55 else teal_glass)
		var neon_mat: Material = _mat_cyan if (count % 2 == 0) else _mat_violet
		var c3 := Vector3(p2.x, h * 0.5, p2.y)
		var bxf := Transform3D(Basis.IDENTITY, c3)
		_backdrop.add_box(base_mat, bxf, Vector3(w, h, d))
		_box_collider(bxf, Vector3(w, h, d))
		# Leuchtende Dachkrone & vertikale Neon-Kantenlinien
		_backdrop.add_box(neon_mat, Transform3D(Basis.IDENTITY, Vector3(p2.x, h + 0.45, p2.y)), Vector3(w + 0.6, 0.85, d + 0.6))
		_backdrop.add_box(neon_mat, Transform3D(Basis.IDENTITY, Vector3(p2.x - w * 0.5 - 0.15, h * 0.5, p2.y)), Vector3(0.35, h * 0.88, 0.9))
		_backdrop.add_box(neon_mat, Transform3D(Basis.IDENTITY, Vector3(p2.x + w * 0.5 + 0.15, h * 0.5, p2.y)), Vector3(0.35, h * 0.88, 0.9))
		clear_zones.append(Vector4(p2.x, p2.y, 0.0, rad + 12.0))
		count += 1
	_log("Metropol-Neon-Kulisse: %d beleuchtete Tuerme & Industrie-Komplexe platziert" % count)


# ---------------------------------------------------------------------------
# Futuristische Neon-Auslegerschilder (ueber alle 4 Spuren)
# ---------------------------------------------------------------------------
static func _build_gantries(main: PackedVector3Array, mcum: PackedFloat32Array, total: float) -> void:
	var steel := MaterialLibrary.get_dark_steel_material()
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.04, 0.06, 0.14)
	panel_mat.roughness = 0.35
	panel_mat.emission_enabled = true
	panel_mat.emission = Color(0.05, 0.10, 0.24)
	panel_mat.emission_energy_multiplier = 0.65

	for g in _gantries:
		var s: float = g["s"]
		if s < 60.0 or s > total - 60.0:
			continue
		var side: float = g["side"]
		var i := _idx_at(mcum, s)
		var p := main[i]
		if _in_tunnel_zone(p):
			continue
		var tv := RoadKit.tangent_h(main, i)
		var rv := tv.cross(Vector3.UP).normalized()
		var fwd := tv * side
		var yaw := atan2(fwd.x, fwd.z)
		var post_out := p + rv * side * (OFFSET + CARRW * 0.5 + 2.2)
		var post_in := p + rv * side * (MEDIAN * 0.5 - 0.4)
		var lane_c := p + rv * side * OFFSET
		var span := (post_out - post_in).length()

		var b := MeshBatcher.new()
		var p_out_xf := Transform3D(Basis(Vector3.UP, yaw), post_out + Vector3(0.0, 4.9, 0.0))
		var p_in_xf := Transform3D(Basis(Vector3.UP, yaw), post_in + Vector3(0.0, 4.9, 0.0))
		b.add_box(steel, p_out_xf, Vector3(0.6, 9.8, 0.6))
		b.add_box(steel, p_in_xf, Vector3(0.55, 9.8, 0.55))
		_box_collider(p_out_xf, Vector3(0.6, 9.8, 0.6))
		_box_collider(p_in_xf, Vector3(0.55, 9.8, 0.55))
		b.add_box(steel, Transform3D(Basis(Vector3.UP, yaw), lane_c + Vector3(0.0, 9.4, 0.0)), Vector3(span + 1.0, 0.55, 0.55))
		b.add_box(_mat_cyan, Transform3D(Basis(Vector3.UP, yaw), lane_c + Vector3(0.0, 9.75, 0.0)), Vector3(span + 1.2, 0.18, 0.62))
		b.add_box(panel_mat, Transform3D(Basis(Vector3.UP, yaw), lane_c + Vector3(0.0, 7.3, 0.0)), Vector3(12.2, 3.2, 0.24))
		b.add_box(_mat_violet, Transform3D(Basis(Vector3.UP, yaw), lane_c + Vector3(0.0, 5.68, 0.0)), Vector3(12.4, 0.20, 0.30))
		b.commit_to_node(_root, "NeonAusleger_%d" % int(s), false, 840.0)

		var anchor := Node3D.new()
		anchor.position = lane_c + Vector3(0.0, 7.3, 0.0) - fwd * 0.18
		anchor.rotation.y = yaw + PI
		_root.add_child(anchor)
		for li in range(2):
			var lb := Label3D.new()
			lb.text = str(g["text1"]) if li == 0 else str(g["text2"])
			lb.font_size = 82
			lb.pixel_size = 0.0112
			lb.outline_size = 6
			lb.modulate = COL_CYAN if li == 0 else COL_WHITE_NEON
			lb.outline_modulate = COL_VIOLET
			lb.position = Vector3(0.0, 0.65 if li == 0 else -0.60, 0.0)
			lb.visibility_range_end = 480.0
			anchor.add_child(lb)


# ---------------------------------------------------------------------------
# Meshes + Kollision einsetzen
# ---------------------------------------------------------------------------
static func _add_mesh(layer: RoadKit.Layer, nm: String, mat: Material, tangents: bool, shadows: bool) -> void:
	if layer.tri_count == 0:
		return
	if tangents:
		layer.st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = layer.st.commit()
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)


static func _add_collision(faces: PackedVector3Array, nm: String) -> void:
	if faces.size() < 3:
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.name = nm
	cs.shape = shape
	_body.add_child(cs)


static func _commit() -> void:
	var asphalt := MaterialLibrary.get_european_asphalt_material(false)
	_add_mesh(_deck, "AutobahnAsphalt", asphalt, true, false)
	_add_collision(_deck.faces, "AutobahnFahrbahnKollision")
	_add_mesh(_paint_white, "MarkierungenWeiss", _mat_white_neon, false, false)
	_add_mesh(_paint_cyan, "NeonLinienCyan", _mat_cyan, false, false)
	_add_mesh(_paint_violet, "NeonLinienViolett", _mat_violet, false, false)
	_add_mesh(_concrete, "BetonViadukteWaende", _mat_viaduct_dark, true, true)
	_add_collision(_concrete.faces, "BetonKollision")
	_add_mesh(_steel, "Leitplanken", MaterialLibrary.get_dark_steel_material(), false, false)
	_add_collision(_col_layer.faces, "LeitplankenKollision")
	_add_mesh(_tunnel_shell, "NeonTunnel", _mat_tunnel_dark, true, true)
	_add_collision(_tunnel_shell.faces, "TunnelKollision")
	_add_mesh(_grass, "Boeschungen", MaterialLibrary.get_meadow_grass_material(), false, false)
	_add_collision(_grass.faces, "BoeschungKollision")
	_deco.commit_to_node(_root, "AutobahnNeonDeko", false, 1150.0)
	_backdrop.commit_to_node(_root, "AutobahnMetropolKulisse", false, 1450.0)

# ---------------------------------------------------------------------------
# NPC-Verkehr: geschlossene Fahrspur-Schleifen auf der A1
# ---------------------------------------------------------------------------
## Liefert eine geschlossene Spur als Polylinie (ca. 6 m Punktabstand):
## Innenfahrbahn in Hauptrichtung -> Kehre West -> Aussenfahrbahn zurueck -> Kehre Ost -> Anfang.
## lane_rel = Abstand der Spur zur Fahrbahnmitte in Fahrtrichtung nach rechts (+) bzw. links (-).
## Spuren der Fahrbahn: +5.375 (rechts, langsam), +1.625, -2.125, -5.875 (links, schnell).
static func get_traffic_loop(lane_rel: float) -> PackedVector3Array:
	var main := RoadKit.catmull(RING_CTRL, 6.0)
	var inner := RoadKit.offset(main, OFFSET + lane_rel)
	var outer_fwd := RoadKit.offset(main, -(OFFSET + lane_rel))
	var outer := PackedVector3Array()
	for i in range(outer_fwd.size() - 1, -1, -1):
		outer.append(outer_fwd[i])
	var na := inner.size()
	var nb := outer.size()
	var hw := _traffic_hairpin(inner[na - 3], inner[na - 1], R_NW_CENTER, lane_rel, outer[0], outer[2])
	var he := _traffic_hairpin(outer[nb - 3], outer[nb - 1], R_N_CENTER, lane_rel, inner[0], inner[2])
	var out := PackedVector3Array()
	for i in range(3, na - 3):
		out.append(inner[i])
	for p in hw:
		out.append(p)
	for i in range(3, nb - 3):
		out.append(outer[i])
	for p in he:
		out.append(p)
	return out


static func _traffic_hairpin(a0: Vector3, a1: Vector3, c: Vector3, lane_rel: float, b0: Vector3, b1: Vector3) -> PackedVector3Array:
	# Linkskehre ueber das Nordende: Ost-Seite -> Nordspitze -> West-Seite (rechte Spur liegt aussen!)
	var rel: Array[Vector3] = [Vector3(42.0, 0.0, -4.0), Vector3(40.0, 0.0, -38.0), Vector3(0.0, 0.0, -56.0), Vector3(-40.0, 0.0, -38.0), Vector3(-42.0, 0.0, -4.0)]
	var h := Vector3(c.x, 0.0, c.z - 22.0)
	var ctrl: Array[Vector3] = [a0, a1]
	for r in rel:
		var p := c + r
		var dir := p - h
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
		ctrl.append(p + dir * lane_rel * 0.8)
	ctrl.append(b0)
	ctrl.append(b1)
	return RoadKit.catmull(ctrl, 4.0)
