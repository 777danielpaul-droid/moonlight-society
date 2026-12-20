class_name GroupRoads
extends RefCounted
## Strassennetz-Helfer fuer die Gruppenautos (Routen, Parkplaetze). Die Logik stammt aus JaceNPC (jace_npc.gd),
## ist hier aber ohne Zustand eines einzelnen Autos wiederverwendbar. Jace selbst bleibt unveraendert.

const LANE_Y := 0.03
const CITY_SPEED_CAP := 13.0
const RING_SPEED := 6.5
const BRAKE := 6.0
const MAX_ANCHOR_DIST := 140.0   # Ziel weiter als das von der naechsten Strasse -> kein Autoziel

var edges: Array = []
var plazas: Array = []
var world: World3D


func setup(network: Dictionary, w: World3D) -> void:
	plazas = network.get("plazas", [])
	edges = network.get("edges", [])
	world = w


func is_ready() -> bool:
	return not edges.is_empty() and world != null


func curve(eid: int) -> Curve3D:
	return edges[eid]["curve"] as Curve3D


func lane_point(eid: int, d: float) -> Vector3:
	return curve(eid).sample_baked(clampf(d, 0.0, float(edges[eid]["length"])), true)


func lane_yaw(eid: int, d: float) -> float:
	var elen := float(edges[eid]["length"])
	var a := lane_point(eid, minf(d, elen - 3.0))
	var b := lane_point(eid, minf(d, elen - 3.0) + 3.0)
	var v := b - a
	v.y = 0.0
	if v.length_squared() < 0.0001:
		return 0.0
	return atan2(-v.x, -v.z)


func lane_right(eid: int, d: float) -> Vector3:
	var yaw := lane_yaw(eid, d)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return fwd.cross(Vector3.UP).normalized()


func nearest_edge_point(p: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e9
	for e in edges:
		var c := e["curve"] as Curve3D
		var off := c.get_closest_offset(p)
		var q := c.sample_baked(off, true)
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if d < best_d:
			best_d = d
			best = {"edge": int(e["id"]), "offset": off, "dist": d}
	return best


func _base_name(eid: int) -> String:
	var n := str(edges[eid]["name"])
	return n.substr(0, maxi(0, n.length() - 3))


func _is_reverse(a: int, b: int) -> bool:
	var ea: Dictionary = edges[a]
	var eb: Dictionary = edges[b]
	return int(ea["from_plaza"]) == int(eb["to_plaza"]) and int(ea["to_plaza"]) == int(eb["from_plaza"]) and _base_name(a) == _base_name(b)


## Kuerzester Weg (Dijkstra) von Kante from_e nach Kante to_e; Wenden nur im Kreisverkehr. Leer = kein Weg.
func edge_sequence(from_e: int, to_e: int) -> Array[int]:
	var result: Array[int] = []
	if from_e == to_e:
		result.append(from_e)
		return result
	var dist: Dictionary = {from_e: 0.0}
	var prev: Dictionary = {}
	var open: Array[int] = [from_e]
	var done: Dictionary = {}
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if float(dist[open[i]]) < float(dist[open[bi]]):
				bi = i
		var cur: int = open[bi]
		open.remove_at(bi)
		if done.has(cur):
			continue
		done[cur] = true
		if cur == to_e:
			break
		var pl: Dictionary = plazas[int(edges[cur]["to_plaza"])]
		for nid in (pl["out_edges"] as Array):
			var n := int(nid)
			var nd := float(dist[cur]) + float(edges[n]["length"])
			if _is_reverse(cur, n):
				# Wenden ist am Kreisverkehr erlaubt (einmal komplett rum), kostet aber etwas.
				nd += TAU * float(pl["ring_r"]) + 30.0
			if not dist.has(n) or nd < float(dist[n]):
				dist[n] = nd
				prev[n] = cur
				open.append(n)
	if not prev.has(to_e):
		return result
	var c := to_e
	result.append(c)
	while c != from_e:
		c = int(prev[c])
		result.push_front(c)
	return result


## Wie edge_sequence, aber das Ziel liegt auf der eigenen Kante hinter dem Auto: einmal rundherum fahren.
func edge_sequence_loop(from_e: int, to_e: int) -> Array[int]:
	var best: Array[int] = []
	var best_len := 1e12
	var pl: Dictionary = plazas[int(edges[from_e]["to_plaza"])]
	for nid in (pl["out_edges"] as Array):
		var n := int(nid)
		if _is_reverse(from_e, n):
			continue
		var tail := edge_sequence(n, to_e)
		if tail.is_empty():
			continue
		var total := 0.0
		for t in tail:
			total += float(edges[t]["length"])
		if total < best_len:
			best_len = total
			best = [from_e]
			best.append_array(tail)
	return best


func _ring_connector(a: Dictionary, b: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var pl: Dictionary = plazas[int(a["to_plaza"])]
	var c: Vector2 = pl["center"]
	var r := float(pl["ring_r"])
	var a_in := float(a["entry_angle"])
	var a_out := float(b["exit_angle"])
	var delta := fposmod(a_in - a_out, TAU)
	var steps := maxi(2, int(ceil(delta / 0.12)))
	for k in range(steps + 1):
		var ang := a_in - delta * float(k) / float(steps)
		out.append(Vector3(c.x + cos(ang) * r, LANE_Y, c.y + sin(ang) * r))
	return out


func _push_pt(pts: Array[Vector3], spd: Array[float], p: Vector3, v: float) -> void:
	if not pts.is_empty():
		var q: Vector3 = pts[pts.size() - 1]
		if Vector2(p.x - q.x, p.z - q.z).length() < 0.05:
			spd[spd.size() - 1] = minf(spd[spd.size() - 1], v)
			return
	pts.append(p)
	spd.append(v)


## Route als {pts, cum, spd, total}: Punkte, kumulierte Laenge, Wunschtempo (bremst vor dem Ziel auf 0).
func build_route(start_dist: float, prefix: PackedVector3Array, seq: Array[int], stop: Dictionary) -> Dictionary:
	var pts: Array[Vector3] = []
	var spd: Array[float] = []
	for p in prefix:
		_push_pt(pts, spd, p, 3.5)
	for i in seq.size():
		var eid := seq[i]
		var e: Dictionary = edges[eid]
		var d0 := start_dist if i == 0 else 0.0
		var d1 := float(stop["dist"]) if i == seq.size() - 1 else float(e["length"])
		var vmax := minf(float(e["speed_limit"]), CITY_SPEED_CAP)
		var d := d0
		while d < d1:
			_push_pt(pts, spd, lane_point(eid, d), vmax)
			d += 2.5
		_push_pt(pts, spd, lane_point(eid, d1), vmax)
		if i < seq.size() - 1:
			for q in _ring_connector(e, edges[seq[i + 1]]):
				_push_pt(pts, spd, q, RING_SPEED)
	var pose: Vector3 = stop["pose_pos"]
	var lane_p: Vector3 = stop["lane_pos"]
	_push_pt(pts, spd, lane_p.lerp(pose, 0.5), 3.5)
	_push_pt(pts, spd, pose, 0.0)

	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	var acc := 0.0
	for i in pts.size():
		if i > 0:
			acc += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
		cum[i] = acc
	var sp := PackedFloat32Array(spd)
	sp[sp.size() - 1] = 0.0
	for i in range(sp.size() - 2, -1, -1):
		var ds := cum[i + 1] - cum[i]
		sp[i] = minf(sp[i], sqrt(sp[i + 1] * sp[i + 1] + 2.0 * BRAKE * 0.7 * ds))
	return {"pts": PackedVector3Array(pts), "cum": cum, "spd": sp, "total": cum[cum.size() - 1]}


# --- Punkte entlang einer Route ---------------------------------------------------------------

static func route_sample(r: Dictionary, s: float) -> Vector3:
	var pts: PackedVector3Array = r["pts"]
	var cum: PackedFloat32Array = r["cum"]
	var n := pts.size()
	if s <= 0.0:
		return pts[0]
	if s >= cum[n - 1]:
		return pts[n - 1]
	var i := clampi(cum.bsearch(s), 1, n - 1)
	var seg := cum[i] - cum[i - 1]
	var t := 0.0 if seg < 0.0001 else (s - cum[i - 1]) / seg
	return pts[i - 1].lerp(pts[i], t)


static func route_speed(r: Dictionary, s: float) -> float:
	var pts: PackedVector3Array = r["pts"]
	var cum: PackedFloat32Array = r["cum"]
	var spd: PackedFloat32Array = r["spd"]
	var n := pts.size()
	if n < 2 or s >= cum[n - 1]:
		return 0.0
	var i := clampi(cum.bsearch(s), 1, n - 1)
	var seg := cum[i] - cum[i - 1]
	var t := 0.0 if seg < 0.0001 else (s - cum[i - 1]) / seg
	return lerpf(spd[i - 1], spd[i], t)


# --- Boden / Platz pruefen --------------------------------------------------------------------

func ground_y(world_pos: Vector3, fallback: float, exclude: Array[RID] = []) -> float:
	if world == null:
		return fallback
	var q := PhysicsRayQueryParameters3D.create(world_pos + Vector3(0.0, 2.0, 0.0), world_pos - Vector3(0.0, 4.0, 0.0))
	q.exclude = exclude
	var hit := world.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return fallback
	return float((hit["position"] as Vector3).y)


func pose_is_free(pos: Vector3, yaw: float, exclude: Array[RID] = []) -> bool:
	if world == null:
		return true
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.3, 0.9, 5.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0.0, 0.95, 0.0))
	q.exclude = exclude
	return world.direct_space_state.intersect_shape(q, 1).is_empty()


# --- Parkplaetze ------------------------------------------------------------------------------

## Parkplatz fuer Auto Nr. "k" nahe "anchor" (Treffpunkt). "occupied" = [{pos, yaw}] bereits vergebene Plaetze.
## Liefert {edge, dist, lane_pos, pose_pos, pose_yaw} oder {} (kein Platz / Strasse zu weit weg).
func place_stop(anchor: Vector3, k: int, slot: int, occupied: Array, exclude: Array[RID] = []) -> Dictionary:
	var hit := nearest_edge_point(anchor)
	if hit.is_empty() or float(hit["dist"]) > MAX_ANCHOR_DIST:
		return {}
	var eid := int(hit["edge"])
	var elen := float(edges[eid]["length"])
	# Autos nebeneinander entlang der Strasse verteilen (je Gruppe/Auto ein anderer Versatz).
	var offsets: Array[float] = [0.0]
	for i in range(1, 11):
		offsets.append(7.0 * float(i))
		offsets.append(-7.0 * float(i))
	var order: Array[float] = []
	var start_i := (k + slot * 3) % offsets.size()
	for i in offsets.size():
		order.append(offsets[(start_i + i) % offsets.size()])
	for off in order:
		var d := clampf(float(hit["offset"]) + off, 24.0, maxf(24.0, elen - 24.0))
		var lane_p := lane_point(eid, d)
		var yaw := lane_yaw(eid, d)
		var cands: Array[Vector3] = []
		if float(hit["dist"]) <= 45.0:
			for r in [0.0, 3.5, 6.0, 8.5, 12.0]:
				var n := 1 if r == 0.0 else 8
				for j in n:
					var a := TAU * float(j) / float(n)
					cands.append(anchor + Vector3(cos(a), 0.0, sin(a)) * float(r))
		var right := lane_right(eid, d)
		for off_m in [2.7, 3.5]:
			cands.append(lane_p + right * float(off_m))
		var reach := 26.0 if float(hit["dist"]) <= 45.0 else 16.0
		for c in cands:
			if Vector2(c.x - lane_p.x, c.z - lane_p.z).length() > reach:
				continue
			var p := Vector3(c.x, ground_y(c, lane_p.y, exclude), c.z)
			var taken := false
			for o in occupied:
				var op: Vector3 = o["pos"]
				if Vector2(op.x - p.x, op.z - p.z).length() < 5.4:
					taken = true
					break
			if taken or not pose_is_free(p, yaw, exclude):
				continue
			return {"edge": eid, "dist": d, "lane_pos": lane_p, "pose_pos": p, "pose_yaw": yaw}
	return {}
