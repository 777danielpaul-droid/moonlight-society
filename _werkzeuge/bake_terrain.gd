extends SceneTree
## Backt die Landschaft (Terrain3D-Daten, Hoehenraster, Wald, Felsen, Feldwege) nach res://terrain_data/.
## Baut dafuer die echte Stadt headless auf und liest alle Sperrzonen live aus.
##
## Aufruf (im Projektordner):
##   BAKE_OUT=/abs/pfad/fuer/debugbilder BAKE_STAGE=3 godot --headless --path . -s _werkzeuge/bake_terrain.gd
## BAKE_STAGE: 1 = Zonen+Hoehen (nur Debugbild), 2 = + Feldwege, 3 = alles schreiben (Standard)

const CountryRoad := preload("res://scripts/world/country_road.gd")

const S := 2.0              # Hoehenraster (m)
const X0 := -1024.0
const Z0 := -1024.0
const NX := 1024
const NZ := 1792
const CS := 4.0             # Distanzraster (m)
const CNX := 512
const CNZ := 896
const FLAT_Y := -0.03
const KEEP_FLAT := 14.0     # m Abstand zu Strassen/Gebaeuden mit exakt flachem Boden
const DATA_DIR := "res://terrain_data"
const TRACK_HALF := 2.4     # halbe Feldweg-Breite (m)
const TRACK_SHOULDER := 9.0
const MAX_GRADE := 0.10

var city: CityBuilder
var dist := PackedFloat32Array()   # CS-Raster, Meter bis zur naechsten Sperrzone
var hgt := PackedFloat32Array()    # S-Raster, absolute Hoehe (inkl. FLAT_Y)
var trk_w := PackedFloat32Array()  # S-Raster, Feldweg-Anteil 0..1
var trk_d := PackedFloat32Array()  # S-Raster, Abstand zum naechsten Wegpunkt (INF = keiner in der Naehe)
var tracks: Array = []             # Array[PackedVector3Array] (x, y(rel), z)
var stage := 3
var out_dir := "/tmp"
var log_lines: PackedStringArray = []
var zone_count := 0

var n_roll := FastNoiseLite.new()
var n_mid := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_detail := FastNoiseLite.new()
var n_forest := FastNoiseLite.new()
var n_forest2 := FastNoiseLite.new()


func _initialize() -> void:
	_run()


func _say(s: String) -> void:
	log_lines.append(s)
	print(s)


func _run() -> void:
	stage = int(OS.get_environment("BAKE_STAGE")) if OS.get_environment("BAKE_STAGE") != "" else 3
	if OS.get_environment("BAKE_OUT") != "":
		out_dir = OS.get_environment("BAKE_OUT")
	_setup_noise()
	var t0 := Time.get_ticks_msec()
	TerrainRing.bake_mode = true
	city = CityBuilder.new()
	city.name = "CityBuilder"
	root.add_child(city)
	city.build_city()
	_say("Stadt gebaut: %d ms" % (Time.get_ticks_msec() - t0))
	t0 = Time.get_ticks_msec()
	_collect_zones()
	_distance_transform()
	_say("Sperrzonen: %d Formen, Distanzfeld: %d ms" % [zone_count, Time.get_ticks_msec() - t0])
	t0 = Time.get_ticks_msec()
	_make_heights()
	_say("Hoehen: %d ms" % (Time.get_ticks_msec() - t0))
	if stage >= 2:
		t0 = Time.get_ticks_msec()
		_make_tracks()
		_say("Feldwege: %d ms" % (Time.get_ticks_msec() - t0))
	var trees := PackedFloat32Array()
	var rocks := PackedFloat32Array()
	var flora := PackedByteArray()
	if stage >= 3:
		t0 = Time.get_ticks_msec()
		trees = _scatter_trees()
		rocks = _scatter_rocks()
		flora = _make_flora_mask()
		_say("Vegetation: %d Baeume, %d Felsen, %d ms" % [trees.size() / 6, rocks.size() / 6, Time.get_ticks_msec() - t0])
	_debug_map(trees, rocks)
	if stage >= 3:
		await _write_all(trees, rocks, flora)
	var f := FileAccess.open(out_dir + "/bake_log.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(log_lines))
		f.close()
	TerrainRing.bake_mode = false
	quit()


func _setup_noise() -> void:
	n_roll.seed = 1701
	n_roll.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_roll.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_roll.fractal_octaves = 4
	n_roll.frequency = 0.0042
	n_mid.seed = 77
	n_mid.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_mid.fractal_octaves = 3
	n_mid.frequency = 0.013
	n_ridge.seed = 4242
	n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_ridge.fractal_octaves = 5
	n_ridge.frequency = 0.0023
	n_detail.seed = 9
	n_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_detail.frequency = 0.07
	n_forest.seed = 31
	n_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_forest.fractal_octaves = 2
	n_forest.frequency = 0.0075
	n_forest2.seed = 313
	n_forest2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_forest2.frequency = 0.03


# ================================================================ Sperrzonen ==
func _stamp_disk(x: float, z: float, r: float) -> void:
	zone_count += 1
	var cx0 := maxi(0, int(floor((x - r - X0) / CS)))
	var cx1 := mini(CNX - 1, int(ceil((x + r - X0) / CS)))
	var cz0 := maxi(0, int(floor((z - r - Z0) / CS)))
	var cz1 := mini(CNZ - 1, int(ceil((z + r - Z0) / CS)))
	var r2 := r * r
	for cz in range(cz0, cz1 + 1):
		var pz := Z0 + (cz + 0.5) * CS
		for cx in range(cx0, cx1 + 1):
			var px := X0 + (cx + 0.5) * CS
			var dx := px - x
			var dz := pz - z
			if dx * dx + dz * dz <= r2:
				dist[cz * CNX + cx] = 0.0


func _stamp_capsule(ax: float, az: float, bx: float, bz: float, r: float) -> void:
	var len := Vector2(bx - ax, bz - az).length()
	var n := maxi(1, int(ceil(len / maxf(r * 0.6, CS * 0.5))))
	for i in range(n + 1):
		var t := float(i) / float(n)
		_stamp_disk(lerpf(ax, bx, t), lerpf(az, bz, t), r)


func _stamp_rect(x0: float, z0: float, x1: float, z1: float) -> void:
	zone_count += 1
	var cx0 := maxi(0, int(floor((x0 - X0) / CS)))
	var cx1 := mini(CNX - 1, int(ceil((x1 - X0) / CS)))
	var cz0 := maxi(0, int(floor((z0 - Z0) / CS)))
	var cz1 := mini(CNZ - 1, int(ceil((z1 - Z0) / CS)))
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			dist[cz * CNX + cx] = 0.0


func _stamp_curve(c: Curve3D, r: float) -> void:
	var total := c.get_baked_length()
	var d := 0.0
	while d <= total:
		var p := c.sample_baked(d, true)
		_stamp_disk(p.x, p.z, r)
		d += 5.0


func _collect_zones() -> void:
	dist.resize(CNX * CNZ)
	dist.fill(1.0e9)
	for seg in city.road_segments:
		var a: Vector2 = seg["start"]
		var b: Vector2 = seg["end"]
		_stamp_capsule(a.x, a.y, b.x, b.y, float(seg["width"]) * 0.5 + 4.0)
	for pl in city._plazas:
		var c: Vector2 = pl["center"]
		_stamp_disk(c.x, c.y, maxf(float(pl["cobble_r"]), float(pl.get("terrace_r", 0.0))) + 6.0)
	for pc in city._placed_circles:
		var p: Vector2 = pc["pos"]
		_stamp_disk(p.x, p.y, float(pc["r"]) + 3.0)
	for pb in city.placed_buildings:
		var p2: Vector2 = pb["pos"]
		_stamp_disk(p2.x, p2.y, maxf(float(pb["half_x"]), float(pb["half_z"])) + 3.0)
	for gs in city.gas_stations:
		_stamp_disk(gs.x, gs.z, 18.0)
	for w in city.repair_workshops:
		var wp: Vector3 = w["pos"]
		_stamp_disk(wp.x, wp.z, maxf(float(w["radius"]), 16.0))
	_stamp_disk(city.player_default_spawn.x, city.player_default_spawn.z, 16.0)
	for pp in city._panorama_pass_samples:
		_stamp_disk(pp.x, pp.z, 24.0)
	_stamp_capsule(-360.0, -310.0, 360.0, -310.0, 8.0)
	# Landstrasse
	var country := city._make_smooth_curve(CountryRoad.PTS)
	_stamp_curve(country, CountryRoad.ROAD_W * 0.5 + 5.0)
	# Suedstadt komplett flach (Granit-Platz, Hochhaeuser, Boulevards, Nightclub)
	_stamp_rect(-660.0, 1190.0, 660.0, 2250.0)
	# Autobahnnetz
	for z in HighwayNetwork.clear_zones:
		_stamp_disk(z.x, z.y, z.w)
	for q in HighwayNetwork.net_points:
		_stamp_disk(q.x, q.y, q.z)
	for j in HighwayNetwork.junction_zones:
		_stamp_disk(j.x, j.y, j.z)


func _distance_transform() -> void:
	var a := 1.0
	var b := 1.41421
	for z in range(CNZ):
		for x in range(CNX):
			var i := z * CNX + x
			var v := dist[i]
			if x > 0:
				v = minf(v, dist[i - 1] + a)
			if z > 0:
				v = minf(v, dist[i - CNX] + a)
				if x > 0:
					v = minf(v, dist[i - CNX - 1] + b)
				if x < CNX - 1:
					v = minf(v, dist[i - CNX + 1] + b)
			dist[i] = v
	for z in range(CNZ - 1, -1, -1):
		for x in range(CNX - 1, -1, -1):
			var i2 := z * CNX + x
			var v2 := dist[i2]
			if x < CNX - 1:
				v2 = minf(v2, dist[i2 + 1] + a)
			if z < CNZ - 1:
				v2 = minf(v2, dist[i2 + CNX] + a)
				if x < CNX - 1:
					v2 = minf(v2, dist[i2 + CNX + 1] + b)
				if x > 0:
					v2 = minf(v2, dist[i2 + CNX - 1] + b)
			dist[i2] = v2
	for i3 in range(dist.size()):
		dist[i3] = minf(dist[i3] * CS, 600.0)


func _d(x: float, z: float) -> float:
	var fx := clampf((x - X0) / CS - 0.5, 0.0, CNX - 1.001)
	var fz := clampf((z - Z0) / CS - 0.5, 0.0, CNZ - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * CNX + ix
	return lerpf(lerpf(dist[i], dist[i + 1], tx), lerpf(dist[i + CNX], dist[i + CNX + 1], tx), tz)


# ================================================================== Hoehen ==
func _make_heights() -> void:
	hgt.resize(NX * NZ)
	var amp_roll := 15.0
	var amp_mount := 105.0
	for pz in range(NZ):
		var z := Z0 + pz * S
		for px in range(NX):
			var x := X0 + px * S
			var d := _d(x, z)
			var h := FLAT_Y
			if d > KEEP_FLAT:
				var k_roll := smoothstep(KEEP_FLAT, 95.0, d)
				var k_mount := smoothstep(170.0, 400.0, d)
				var k_all := smoothstep(KEEP_FLAT, 60.0, d)
				var roll := n_roll.get_noise_2d(x, z) * 0.5 + 0.5
				roll = pow(clampf(roll, 0.0, 1.0), 1.35)
				var mid := n_mid.get_noise_2d(x, z)
				var ridge := n_ridge.get_noise_2d(x, z) * 0.5 + 0.5
				var ex := maxf(0.0, absf(x) - 760.0)
				var ez := maxf(maxf(0.0, -760.0 - z), z - 2480.0)
				var bowl := 100.0 * smoothstep(0.0, 240.0, sqrt(ex * ex + ez * ez))
				var add := roll * amp_roll * k_roll + mid * 1.6 * k_all + pow(clampf(ridge, 0.0, 1.0), 2.2) * amp_mount * k_mount + bowl * smoothstep(KEEP_FLAT, 120.0, d)
				add += n_detail.get_noise_2d(x, z) * 0.35 * k_all
				h = FLAT_Y + maxf(add, 0.0)
			hgt[pz * NX + px] = h


func _hg(x: float, z: float) -> float:
	var fx := clampf((x - X0) / S, 0.0, NX - 1.001)
	var fz := clampf((z - Z0) / S, 0.0, NZ - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * NX + ix
	return lerpf(lerpf(hgt[i], hgt[i + 1], tx), lerpf(hgt[i + NX], hgt[i + NX + 1], tx), tz)


func _slope(x: float, z: float) -> float:
	var gx := (_hg(x + S, z) - _hg(x - S, z)) / (2.0 * S)
	var gz := (_hg(x, z + S) - _hg(x, z - S)) / (2.0 * S)
	return sqrt(gx * gx + gz * gz)


# ================================================================ Feldwege ==
func _make_tracks() -> void:
	trk_w.resize(NX * NZ)
	trk_w.fill(0.0)
	trk_d.resize(NX * NZ)
	trk_d.fill(1.0e9)
	var country := city._make_smooth_curve(CountryRoad.PTS)
	var total := country.get_baked_length()
	var astar := _make_astar()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	for side in [1.0, -1.0]:
		var pockets := _find_pockets(country, total, side)
		for pk in pockets:
			var poly := _plan_track(country, total, side, astar, rng, pk[0], pk[1])
			if poly.size() > 10:
				tracks.append(poly)
	_plan_spurs(astar, rng)
	for t in tracks:
		_carve_track(t)
	_say("Feldwege: %d" % tracks.size())


func _fwd_at(c: Curve3D, d: float, total: float) -> Vector3:
	var a := c.sample_baked(maxf(0.0, d - 2.0), true)
	var b := c.sample_baked(minf(total, d + 2.0), true)
	var f := b - a
	f.y = 0.0
	return f.normalized()


func _make_astar() -> AStarGrid2D:
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, CNX, CNZ)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.update()
	for cz in range(CNZ):
		var z := Z0 + (cz + 0.5) * CS
		for cx in range(CNX):
			var i := cz * CNX + cx
			var d := dist[i]
			if d < 22.0:
				astar.set_point_solid(Vector2i(cx, cz), true)
				continue
			var x := X0 + (cx + 0.5) * CS
			var s := _slope(x, z)
			var w := 1.0 + 60.0 * maxf(0.0, s - 0.05) * maxf(0.0, s - 0.05)
			if d < 45.0:
				w += 1.5 * (1.0 - (d - 22.0) / 23.0)
			astar.set_point_weight_scale(Vector2i(cx, cz), w)
	return astar


func _cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x - X0) / CS), 0, CNX - 1), clampi(int((z - Z0) / CS), 0, CNZ - 1))


func _find_pockets(country: Curve3D, total: float, side: float) -> Array:
	# Freie Abschnitte neben der Landstrasse (zwischen den Autobahn-Anschlussstellen)
	var free: Array[float] = []
	var d := 110.0
	while d < total - 120.0:
		var p := country.sample_baked(d, true)
		var f := _fwd_at(country, d, total)
		var nrm := Vector3(-f.z, 0.0, f.x) * side
		var q := p + nrm * (CountryRoad.ROAD_W * 0.5 + 44.0)
		var q2 := p + nrm * (CountryRoad.ROAD_W * 0.5 + 90.0)
		if _d(q.x, q.z) > 26.0 and _d(q2.x, q2.z) > 26.0:
			free.append(d)
		d += 10.0
	var pockets: Array = []
	var run_start := -1.0
	var prev := -1.0
	for v in free:
		if run_start < 0.0:
			run_start = v
		elif v - prev > 15.0:
			if prev - run_start >= 160.0:
				pockets.append([run_start + 15.0, prev - 15.0])
			run_start = v
		prev = v
	if run_start >= 0.0 and prev - run_start >= 160.0:
		pockets.append([run_start + 15.0, prev - 15.0])
	_say("Seite %.0f: %d freie Taschen %s" % [side, pockets.size(), str(pockets)])
	return pockets


func _plan_track(country: Curve3D, total: float, side: float, astar: AStarGrid2D, rng: RandomNumberGenerator, dA: float, dB: float) -> PackedVector3Array:
	# Rundkurs in einer freien Tasche: Abzweig A -> Bogen nach aussen -> Abzweig B
	var frames: Array = []
	var nf := clampi(int((dB - dA) / 60.0), 3, 8)
	for k in range(nf + 1):
		var dk: float = lerpf(dA, dB, float(k) / float(nf))
		var pk := country.sample_baked(dk, true)
		var fk := _fwd_at(country, dk, total)
		frames.append([pk, Vector3(-fk.z, 0.0, fk.x) * side])
	var half := CountryRoad.ROAD_W * 0.5
	var chain: Array[Vector3] = [(frames[0][0] as Vector3) + (frames[0][1] as Vector3) * (half + 1.5)]
	for k in range(1, nf):
		var fr: Array = frames[k]
		var desired := 45.0 + (175.0 - 45.0) * pow(sin(PI * float(k) / float(nf)), 0.8) + rng.randf_range(-12.0, 12.0)
		var wp := _pick_lateral(fr[0], fr[1], half, desired)
		if wp != Vector3.ZERO:
			chain.append(wp)
	chain.append((frames[nf][0] as Vector3) + (frames[nf][1] as Vector3) * (half + 1.5))
	return _route_chain(chain, astar, true, false, "Rundkurs %.0f..%.0f" % [dA, dB])


func _pick_lateral(pos: Vector3, nrm: Vector3, half: float, desired: float) -> Vector3:
	for off in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0, 80.0, -80.0]:
		var L: float = desired + off
		if L < 40.0:
			continue
		var q: Vector3 = pos + nrm * (half + L)
		if _d(q.x, q.z) >= 34.0:
			return q
	return Vector3.ZERO


func _plan_spurs(astar: AStarGrid2D, rng: RandomNumberGenerator) -> void:
	# Stichwege von den Altstadt-Strassen in die Huegel (West, Ost, Nord), enden in einem kleinen Wendekreis
	var pass_pts: Array[Vector2] = []
	for pp in city._panorama_pass_samples:
		pass_pts.append(Vector2(pp.x, pp.z))
	var want := {"W": [Vector2(-1, 0), 1.0e9], "E": [Vector2(1, 0), -1.0e9], "N": [Vector2(0, -1), 1.0e9]}
	var best := {}
	for seg in city.road_segments:
		var a: Vector2 = seg["start"]
		var b: Vector2 = seg["end"]
		var wd := float(seg["width"])
		if wd < 5.0 or a.distance_to(b) < 4.0:
			continue
		var m := (a + b) * 0.5
		if absf(m.x) > 420.0 or m.y > 140.0 or m.y < -330.0:
			continue
		var near_pass := false
		for pp2 in pass_pts:
			if pp2.distance_to(m) < 70.0:
				near_pass = true
				break
		if near_pass:
			continue
		var t := (b - a).normalized()
		for sgn in [1.0, -1.0]:
			var n: Vector2 = Vector2(-t.y, t.x) * sgn
			var ok := true
			for L in [44.0, 90.0, 150.0, 220.0]:
				var q: Vector2 = m + n * (wd * 0.5 + L)
				if _d(q.x, q.y) < 26.0:
					ok = false
					break
			if not ok:
				continue
			for key in want:
				var dirw: Vector2 = want[key][0]
				if n.dot(dirw) < 0.75:
					continue
				var score := -m.dot(dirw)   # kleiner = weiter aussen
				if not best.has(key) or score < float(best[key][0]):
					best[key] = [score, m, n, wd]
	for key in best:
		var info: Array = best[key]
		var m2: Vector2 = info[1]
		var n2: Vector2 = info[2]
		var wd2: float = info[3]
		var nrm := Vector3(n2.x, 0.0, n2.y)
		var start := Vector3(m2.x, 0.0, m2.y) + nrm * (wd2 * 0.5 + 1.5)
		var tang := Vector3(-n2.y, 0.0, n2.x)
		var chain: Array[Vector3] = [start]
		var nwp := 5
		var phase := rng.randf() * TAU
		for k in range(1, nwp + 1):
			var L: float = 60.0 + (float(k) / float(nwp)) * 330.0
			var base := Vector3(m2.x, 0.0, m2.y) + nrm * (wd2 * 0.5 + L)
			var wp := base + tang * sin(phase + float(k) * 1.4) * 45.0
			if _d(wp.x, wp.z) < 34.0:
				wp = base
			if _d(wp.x, wp.z) >= 34.0:
				chain.append(wp)
		var poly := _route_chain(chain, astar, false, true, "Stichweg " + str(key))
		if poly.size() > 10:
			tracks.append(poly)


func _route_chain(chain: Array[Vector3], astar: AStarGrid2D, end_on_road: bool, turnaround: bool, label: String) -> PackedVector3Array:
	var empty := PackedVector3Array()
	if chain.size() < 2:
		return empty
	var reopened: Array[Vector2i] = []
	var ends: Array[Vector3] = [chain[0]]
	if end_on_road:
		ends.append(chain[chain.size() - 1])
	for e in ends:
		var ec := _cell_of(e.x, e.z)
		for dz in range(-9, 10):
			for dx in range(-9, 10):
				var cc := ec + Vector2i(dx, dz)
				if cc.x < 0 or cc.y < 0 or cc.x >= CNX or cc.y >= CNZ:
					continue
				if Vector2(dx, dz).length() * CS <= 36.0 and astar.is_point_solid(cc):
					astar.set_point_solid(cc, false)
					reopened.append(cc)
	var path_cells: Array[Vector2i] = []
	var cur := _cell_of(chain[0].x, chain[0].z)
	var failed := false
	for ti in range(1, chain.size()):
		var tgt := _cell_of(chain[ti].x, chain[ti].z)
		var seg := astar.get_id_path(cur, tgt)
		if seg.is_empty():
			if ti == chain.size() - 1 and end_on_road:
				failed = true
				break
			continue
		for c in seg:
			if path_cells.is_empty() or path_cells[path_cells.size() - 1] != c:
				path_cells.append(c)
		cur = tgt
	for rc in reopened:
		astar.set_point_solid(rc, true)
	if failed or path_cells.size() < 20:
		_say("%s: kein Weg gefunden -> verworfen" % label)
		return empty
	var pts: Array[Vector2] = []
	var road_start := Vector2(chain[0].x, chain[0].z)
	pts.append(road_start - (Vector2(chain[1].x, chain[1].z) - road_start).normalized() * 6.0)
	pts.append(road_start)
	for c in path_cells:
		pts.append(Vector2(X0 + (c.x + 0.5) * CS, Z0 + (c.y + 0.5) * CS))
	if end_on_road:
		var road_end := Vector2(chain[chain.size() - 1].x, chain[chain.size() - 1].z)
		pts.append(road_end)
		pts.append(road_end + (road_end - pts[pts.size() - 2]).normalized() * 6.0)
	elif turnaround:
		# Wendekreis (R = 15 m) am Ende
		var last := pts[pts.size() - 1]
		var dir := (last - pts[maxi(0, pts.size() - 4)]).normalized()
		var side_v := Vector2(-dir.y, dir.x)
		var cc2 := last + dir * 4.0 + side_v * 15.0
		for k in range(1, 15):
			var ang := float(k) / 14.0 * TAU
			var off := (last - cc2)
			var rot := off.rotated(ang)
			pts.append(cc2 + rot)
	for it in range(3):
		var np: Array[Vector2] = [pts[0]]
		for i in range(pts.size() - 1):
			np.append(pts[i] * 0.75 + pts[i + 1] * 0.25)
			np.append(pts[i] * 0.25 + pts[i + 1] * 0.75)
		np.append(pts[pts.size() - 1])
		pts = np
	var res: Array[Vector2] = [pts[0]]
	var acc := 0.0
	for i in range(1, pts.size()):
		acc += pts[i].distance_to(pts[i - 1])
		if acc >= 2.0:
			res.append(pts[i])
			acc = 0.0
	var n := res.size()
	var hs := PackedFloat32Array()
	hs.resize(n)
	for i in range(n):
		hs[i] = _hg(res[i].x, res[i].y)
	for pass_i in range(10):
		var tmp := hs.duplicate()
		for i in range(2, n - 2):
			tmp[i] = (hs[i - 2] + hs[i - 1] + hs[i] + hs[i + 1] + hs[i + 2]) / 5.0
		hs = tmp
	hs[0] = FLAT_Y
	if end_on_road:
		hs[n - 1] = FLAT_Y
	for pass_i in range(30):
		var segd := 2.0 * MAX_GRADE
		for i in range(1, n):
			hs[i] = clampf(hs[i], hs[i - 1] - segd, hs[i - 1] + segd)
		for i in range(n - 2, -1, -1):
			hs[i] = clampf(hs[i], hs[i + 1] - segd, hs[i + 1] + segd)
		hs[0] = FLAT_Y
		if end_on_road:
			hs[n - 1] = FLAT_Y
	var out := PackedVector3Array()
	for i in range(n):
		out.append(Vector3(res[i].x, hs[i], res[i].y))
	_say("%s: %d Punkte" % [label, n])
	return out


func _carve_track(t: PackedVector3Array) -> void:
	var r := TRACK_SHOULDER + 1.0
	var best_c := {}   # Index -> Hoehe der naechsten Mittellinie
	var touched := PackedInt32Array()
	for p in t:
		var ix0 := maxi(0, int(floor((p.x - r - X0) / S)))
		var ix1 := mini(NX - 1, int(ceil((p.x + r - X0) / S)))
		var iz0 := maxi(0, int(floor((p.z - r - Z0) / S)))
		var iz1 := mini(NZ - 1, int(ceil((p.z + r - Z0) / S)))
		for iz in range(iz0, iz1 + 1):
			var z := Z0 + iz * S
			for ix in range(ix0, ix1 + 1):
				var x := X0 + ix * S
				var q := Vector2(x - p.x, z - p.z).length()
				if q > r:
					continue
				var i := iz * NX + ix
				if q < trk_d[i]:
					if trk_d[i] > 1.0e8:
						touched.append(i)
					trk_d[i] = q
					best_c[i] = p.y
	for i in touched:
		var q2 := trk_d[i]
		var c: float = best_c[i]
		var wh := 1.0 - smoothstep(TRACK_HALF + 0.6, TRACK_SHOULDER, q2)
		hgt[i] = lerpf(hgt[i], c, wh)
		var wt := 1.0 - smoothstep(1.3, TRACK_HALF + 0.9, q2)
		trk_w[i] = maxf(trk_w[i], wt)
	# Kontrolle: Steigung und Abstand zu Sperrzonen
	var max_g := 0.0
	var min_clear := 1.0e9
	var length := 0.0
	for i in range(1, t.size()):
		var seg := Vector2(t[i].x - t[i - 1].x, t[i].z - t[i - 1].z).length()
		length += seg
		if seg > 0.01:
			max_g = maxf(max_g, absf(t[i].y - t[i - 1].y) / seg)
		if i > 25 and i < t.size() - 25:
			min_clear = minf(min_clear, _d(t[i].x, t[i].z))
	_say("Feldweg: %.0f m lang, max. Steigung %.1f %%, min. Abstand zu Sperrzonen %.0f m" % [length, max_g * 100.0, min_clear])


# ============================================================== Vegetation ==
func _trk_dist_at(x: float, z: float) -> float:
	if trk_d.is_empty():
		return 1.0e9
	var ix := clampi(int(round((x - X0) / S)), 0, NX - 1)
	var iz := clampi(int(round((z - Z0) / S)), 0, NZ - 1)
	return trk_d[iz * NX + ix]


func _scatter_trees() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8128
	var step := 7.0
	var z := Z0 + 8.0
	while z < Z0 + NZ * S - 8.0:
		var x := X0 + 8.0
		while x < X0 + NX * S - 8.0:
			var px := x + rng.randf_range(-3.0, 3.0)
			var pz := z + rng.randf_range(-3.0, 3.0)
			x += step
			var d := _d(px, pz)
			if d < KEEP_FLAT + 12.0:
				continue
			if _trk_dist_at(px, pz) < 6.5:
				continue
			var h := _hg(px, pz)
			var hrel := h - FLAT_Y
			if hrel > 90.0:
				continue
			var sl := _slope(px, pz)
			if sl > 0.62:
				continue
			var fo := n_forest.get_noise_2d(px, pz) + n_forest2.get_noise_2d(px, pz) * 0.18
			var p := 0.025
			if fo > 0.16:
				p = 0.82
			elif fo > 0.0:
				p = 0.08 + 0.74 * (fo / 0.16)
			if _trk_dist_at(px, pz) < 16.0:
				p = maxf(p, 0.20)
			if rng.randf() > p:
				continue
			var sp := rng.randi() % 3
			var conifer_p := clampf((hrel - 12.0) / 45.0 + (0.35 if fo > 0.3 else 0.0), 0.0, 0.95)
			if rng.randf() < conifer_p:
				sp = 3
			var sc := rng.randf_range(1.15, 2.0) if fo > 0.05 else rng.randf_range(0.95, 1.5)
			if sp == 3:
				sc *= 1.15
			out.append_array(PackedFloat32Array([px, pz, h - 0.15, sc, rng.randf() * TAU, float(sp)]))
		z += step
	return out


func _scatter_rocks() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var step := 11.0
	var z := Z0 + 8.0
	while z < Z0 + NZ * S - 8.0:
		var x := X0 + 8.0
		while x < X0 + NX * S - 8.0:
			var px := x + rng.randf_range(-5.0, 5.0)
			var pz := z + rng.randf_range(-5.0, 5.0)
			x += step
			if _d(px, pz) < KEEP_FLAT + 10.0:
				continue
			var td := _trk_dist_at(px, pz)
			if td < 4.0:
				continue
			var hrel := _hg(px, pz) - FLAT_Y
			var sl := _slope(px, pz)
			var p := 0.02
			if sl > 0.30:
				p = 0.28
			if hrel > 60.0:
				p = 0.30
			if td < 14.0:
				p = maxf(p, 0.07)
			if rng.randf() > p:
				continue
			var sc := exp(rng.randf_range(log(0.7), log(3.4)))
			out.append_array(PackedFloat32Array([px, pz, _hg(px, pz) - 0.1, sc, rng.randf() * TAU, float(rng.randi() % 3)]))
		z += step
	return out

## Maske fuer Gras/Blumen/Buesche (4-m-Raster, 2 Byte je Zelle): R = Wiesen-Eignung 0..255 (Abstand zu Strassen/Wegen,
## Steigung, Hoehe), G = Waldanteil 0..255. Die eigentliche Streuung passiert zur Laufzeit rund um die Kamera.
func _make_flora_mask() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(CNX * CNZ * 2)
	var n_cnt := 0
	for iz in range(CNZ):
		var z := Z0 + (iz + 0.5) * CS
		for ix in range(CNX):
			var x := X0 + (ix + 0.5) * CS
			var d := _d(x, z)
			var td := _trk_dist_at(x, z)
			var hrel := _hg(x, z) - FLAT_Y
			var sl := _slope(x, z)
			var a := smoothstep(KEEP_FLAT + 1.5, KEEP_FLAT + 7.0, d)
			a *= smoothstep(2.7, 5.5, td)
			a *= 1.0 - smoothstep(0.34, 0.56, sl)
			a *= 1.0 - smoothstep(55.0, 88.0, hrel)
			var fo := n_forest.get_noise_2d(x, z) + n_forest2.get_noise_2d(x, z) * 0.18
			var forest := clampf((fo - 0.0) / 0.2, 0.0, 1.0)
			var i := (iz * CNX + ix) * 2
			out[i] = int(clampf(a, 0.0, 1.0) * 255.0)
			out[i + 1] = int(forest * 255.0)
			if a > 0.5:
				n_cnt += 1
	_say("Flora-Maske: %d von %d Zellen Wiese" % [n_cnt, CNX * CNZ])
	return out


# ================================================================ Schreiben ==
func _write_all(trees: PackedFloat32Array, rocks: PackedFloat32Array, flora: PackedByteArray) -> void:
	var abs_dir := ProjectSettings.globalize_path(DATA_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var hf := FileAccess.open(DATA_DIR + "/height.bin", FileAccess.WRITE)
	hf.store_buffer(hgt.to_byte_array())
	hf.close()
	var tf := FileAccess.open(DATA_DIR + "/trees.bin", FileAccess.WRITE)
	tf.store_buffer(trees.to_byte_array())
	tf.close()
	var rf := FileAccess.open(DATA_DIR + "/rocks.bin", FileAccess.WRITE)
	rf.store_buffer(rocks.to_byte_array())
	rf.close()
	var ff := FileAccess.open(DATA_DIR + "/flora_mask.bin", FileAccess.WRITE)
	ff.store_buffer(flora)
	ff.close()
	var tjs := []
	for t in tracks:
		var arr := []
		for i in range(0, t.size(), 5):
			arr.append([snappedf(t[i].x, 0.1), snappedf(t[i].y, 0.01), snappedf(t[i].z, 0.1)])
		tjs.append(arr)
	var jf := FileAccess.open(DATA_DIR + "/tracks.json", FileAccess.WRITE)
	jf.store_string(JSON.stringify(tjs))
	jf.close()

	await process_frame
	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.vertex_spacing = S
	terrain.free_editor_textures = false
	root.add_child(terrain, true)
	await process_frame
	var hm := Image.create(NX, NZ, false, Image.FORMAT_RF)
	for pz in range(NZ):
		for px in range(NX):
			hm.set_pixel(px, pz, Color(hgt[pz * NX + px], 0.0, 0.0, 1.0))
	var data: Terrain3DData = terrain.data
	data.import_images([hm, null, null], Vector3(X0, 0.0, Z0), 0.0, 1.0)
	_say("Terrain3D-Regionen: %d" % data.get_region_count())

	var t0 := Time.get_ticks_msec()
	var counts := [0, 0, 0, 0, 0]
	for pz in range(NZ):
		var z := Z0 + pz * S
		for px in range(NX):
			var i := pz * NX + px
			var x := X0 + px * S
			var d := _d(x, z)
			var hrel := hgt[i] - FLAT_Y
			var wp := Vector3(x, 0.0, z)
			var base := 0
			var overlay := 0
			var blend := 0.0
			if d > KEEP_FLAT - 4.0:
				var fo := n_forest.get_noise_2d(x, z) + n_forest2.get_noise_2d(x, z) * 0.18
				if fo > 0.10 and hrel > 1.5:
					base = 1
				var sl := 0.0
				if px > 0 and px < NX - 1 and pz > 0 and pz < NZ - 1:
					var gx := (hgt[i + 1] - hgt[i - 1]) / (2.0 * S)
					var gz := (hgt[i + NX] - hgt[i - NX]) / (2.0 * S)
					sl = sqrt(gx * gx + gz * gz)
				var rock := maxf(smoothstep(0.50, 0.95, sl), smoothstep(55.0, 95.0, hrel) * 0.8)
				if rock > 0.04:
					overlay = 2
					blend = rock
				else:
					overlay = 1 if base == 0 else 0
					blend = smoothstep(-0.05, 0.5, fo) * 0.5
				if d < KEEP_FLAT + 6.0 and rock < 0.2:
					overlay = 3
					blend = 0.7 * (1.0 - smoothstep(KEEP_FLAT - 2.0, KEEP_FLAT + 6.0, d))
			var tw := trk_w[i] if not trk_w.is_empty() else 0.0
			if tw > 0.03:
				overlay = 4
				blend = tw
			counts[overlay if blend > 0.5 else base] += 1
			data.set_control_base_id(wp, base)
			data.set_control_overlay_id(wp, overlay)
			data.set_control_blend(wp, clampf(blend, 0.0, 1.0))
	data.update_maps()
	_say("Control-Karte: %d ms, dominant Gras/Wald/Fels/Kies/Weg = %s" % [Time.get_ticks_msec() - t0, str(counts)])
	data.save_directory(DATA_DIR)
	var rd := FileAccess.open(DATA_DIR + "/ready.txt", FileAccess.WRITE)
	rd.store_string("baked %s\nspacing %.1f origin %.0f,%.0f size %dx%d\n" % [Time.get_datetime_string_from_system(), S, X0, Z0, NX, NZ])
	rd.close()
	_say("Gespeichert nach %s" % DATA_DIR)


# ================================================================ Debugbild ==
func _debug_map(trees: PackedFloat32Array, rocks: PackedFloat32Array) -> void:
	var w := CNX
	var h := CNZ
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for cz in range(h):
		for cx in range(w):
			var x := X0 + (cx + 0.5) * CS
			var z := Z0 + (cz + 0.5) * CS
			var hh := _hg(x, z) - FLAT_Y
			var sh := clampf(0.5 + (_hg(x - CS, z - CS) - _hg(x + CS, z + CS)) * 0.04, 0.15, 1.0)
			var col := Color(0.30, 0.46, 0.25) * sh
			if hh > 35.0:
				col = col.lerp(Color(0.55, 0.50, 0.45) * sh, clampf((hh - 35.0) / 60.0, 0.0, 1.0))
			if dist[cz * CNX + cx] < 1.0:
				col = Color(0.15, 0.15, 0.2)
			elif dist[cz * CNX + cx] < KEEP_FLAT:
				col = Color(0.26, 0.26, 0.30)
			img.set_pixel(cx, cz, col)
	for i in range(0, trees.size() - 5, 6):
		var cx2 := int((trees[i] - X0) / CS)
		var cz2 := int((trees[i + 1] - Z0) / CS)
		if cx2 >= 0 and cx2 < w and cz2 >= 0 and cz2 < h:
			img.set_pixel(cx2, cz2, Color(0.05, 0.25, 0.08))
	for t in tracks:
		for p in t:
			var cx3 := int((p.x - X0) / CS)
			var cz3 := int((p.z - Z0) / CS)
			if cx3 >= 0 and cx3 < w and cz3 >= 0 and cz3 < h:
				img.set_pixel(cx3, cz3, Color(1.0, 0.2, 0.1))
	img.save_png(out_dir + "/bake_map.png")
