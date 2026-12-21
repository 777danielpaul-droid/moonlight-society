class_name TrafficManager
extends Node3D
## Verkehrs-Orchestrator fuer Moonlight Society (organisches Fahren).
## - 20 NPC-Autos in Altstadt + Suedstadt (Strassen-Spuren, Rechtsverkehr, Kreisverkehr gegen den Uhrzeigersinn)
## - 11 NPC-Autos auf der A1 (drei geschlossene Spur-Schleifen inkl. Kehren: Innenfahrbahn -> Kehre West -> Aussenfahrbahn -> Kehre Ost)
## - Jedes Auto folgt einem glatten Pfad (Pure-Pursuit-Lenkung, Fahrradmodell, IDM-Folgeverhalten, Kurven-Vorausplanung)
## - Kreisverkehr: fuer jede Zufahrt/Ausfahrt gibt es einen geschwungenen Verbinder-Pfad (kein Stehenbleiben, kein Drehen auf der Stelle)
## - Vorfahrt: Wer im Kreisel ist, hat Vorfahrt; wartende Autos blockieren sich NICHT gegenseitig
## - Fahrer haben unterschiedliche Faehigkeiten (Profis, Durchschnitt, ein paar Anfaenger mit Pendeln, spaetem Bremsen, vergessenem Blinker)

var city_builder: CityBuilder
var player_car: CarController
var player_character: PlayerCharacter
var car_audio: CarAudio

var traffic_cars: Array[TrafficCar] = []
var plazas: Array[Dictionary] = []
var edges: Array[Dictionary] = []
var highway_loops: Array[Dictionary] = []
var _de: Array[Dictionary] = []          # Fahr-Kopien der Strassen (mit Umfahrung der Autobahn-Kreisel)
var _suspended: bool = false
var _rng := RandomNumberGenerator.new()
var _connectors: Dictionary = {}
var _frame: int = 0

const CAR_LEN: float = 4.7
const STOP_BEFORE_END: float = 3.0
const ROUNDABOUT_SPEED: float = 8.5
const LOOK_STEPS: Array[float] = [4.0, 8.0, 12.0, 17.0, 23.0, 30.0, 38.0, 48.0]
const PLAN_STEPS: Array[float] = [0.0, 6.0, 12.0, 20.0, 32.0, 48.0, 70.0, 100.0, 140.0, 190.0, 250.0]


# ==============================================================================
# AUFBAU
# ==============================================================================
func build_traffic() -> void:
	for tc in traffic_cars:
		if is_instance_valid(tc):
			tc.queue_free()
	traffic_cars.clear()
	plazas.clear()
	edges.clear()
	highway_loops.clear()
	_connectors.clear()
	_de.clear()

	if not city_builder:
		return
	var net := city_builder.get_traffic_network()
	plazas = net.get("plazas", [])
	edges = net.get("edges", [])
	if plazas.is_empty() or edges.is_empty():
		return
	_de.clear()
	for e0 in edges:
		_de.append(e0.duplicate())
	_reroute_around_junctions()

	_rng.seed = 202709
	var player_spawn := city_builder.player_default_spawn

	# 14 NPCs in der Altstadt + 6 weitere auf dem Suedstadt-Rundkurs inkl. Landstrasse
	var altstadt: Array[Dictionary] = []
	var suedstadt: Array[Dictionary] = []
	for e in _de:
		if str(e.get("zone", "altstadt")) == "suedstadt":
			suedstadt.append(e)
		else:
			altstadt.append(e)
	var groups: Array = [[altstadt, 14], [suedstadt, 6]]
	var spawned := 0
	for group in groups:
		var pool: Array[Dictionary] = group[0]
		var want: int = mini(int(group[1]), pool.size())
		for k in range(want):
			var pe := (k * pool.size() / want) % pool.size()
			var edge: Dictionary = pool[pe]
			var curve: Curve3D = edge["curve"]
			var elen: float = float(edge["length"])
			if elen < 26.0:
				continue

			var start_d := clampf(elen * (0.30 + float(k % 3) * 0.18), 10.0, elen - 18.0)
			var pt := curve.sample_baked(start_d, true)
			if pt.distance_to(player_spawn) < 20.0:
				start_d = clampf(start_d + 36.0, 10.0, elen - 18.0)

			var m_id := "vw_atlas" if (spawned % 2 == 0) else "audi_rs4"
			var tc := _make_car(m_id, spawned, false)
			_place_on_path(tc, edge, start_d, 0.0, true)
			spawned += 1

	_build_highway_traffic(spawned)


# ==============================================================================
# AUTOBAHN-KREISEL AUF DER LANDSTRASSE: die Spur fuehrt im Kreis um die Insel statt mitten hindurch
# ==============================================================================
func _reroute_around_junctions() -> void:
	var zones := HighwayNetwork.junction_zones
	if zones.is_empty():
		return
	var ring_rd := (HighwayNetwork.RING_RO + HighwayNetwork.RING_RI) * 0.5
	var danger := HighwayNetwork.RING_RI + 6.0
	var near := HighwayNetwork.RING_RO + 5.0
	for e in _de:
		for z in zones:
			var c := Vector2(z.x, z.y)
			var curve: Curve3D = e["curve"]
			var plen: float = float(e["length"])
			var n := int(plen / 2.0)
			var first_hit := -1
			var last_hit := -1
			for i in range(n + 1):
				var p := curve.sample_baked(minf(plen, float(i) * 2.0), true)
				if Vector2(p.x, p.z).distance_to(c) < danger:
					if first_hit < 0:
						first_hit = i
					last_hit = i
			if first_hit < 0:
				continue
			var i0 := first_hit
			while i0 > 0:
				var pp := curve.sample_baked(float(i0) * 2.0, true)
				if Vector2(pp.x, pp.z).distance_to(c) >= near:
					break
				i0 -= 1
			var i1 := last_hit
			while i1 < n:
				var pq := curve.sample_baked(float(i1) * 2.0, true)
				if Vector2(pq.x, pq.z).distance_to(c) >= near:
					break
				i1 += 1
			var d0 := float(i0) * 2.0
			var d1 := minf(plen, float(i1) * 2.0)
			var pin := curve.sample_baked(d0, true)
			var pout := curve.sample_baked(d1, true)
			var tin := curve.sample_baked(minf(plen, d0 + 3.0), true) - pin
			tin.y = 0.0
			tin = tin.normalized() if tin.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
			var tout := pout - curve.sample_baked(maxf(0.0, d1 - 3.0), true)
			tout.y = 0.0
			tout = tout.normalized() if tout.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
			var a_in := atan2(pin.z - c.y, pin.x - c.x)
			var a_ex := atan2(pout.z - c.y, pout.x - c.x)
			var delta := fposmod(a_in - a_ex, TAU)
			if delta < 0.8:
				delta += TAU
			var ph_in := minf(0.6, delta * 0.3)
			var ph_out := minf(0.9, delta * 0.3)
			var ai := a_in - ph_in
			var ao := a_in - delta + ph_out
			var y0 := pin.y
			var rin := Vector3(c.x + cos(ai) * ring_rd, y0, c.y + sin(ai) * ring_rd)
			var tri := Vector3(sin(ai), 0.0, -cos(ai))
			var rout := Vector3(c.x + cos(ao) * ring_rd, y0, c.y + sin(ao) * ring_rd)
			var tro := Vector3(sin(ao), 0.0, -cos(ao))
			var l1 := pin.distance_to(rin)
			var l3 := rout.distance_to(pout)
			var seg1 := RoadKit.hermite(pin, tin * l1, rin, tri * l1, 1.5)
			var seg3 := RoadKit.hermite(rout, tro * l3, Vector3(pout.x, y0, pout.z), tout * l3, 1.5)
			var poly := PackedVector3Array()
			var k := 0.0
			while k < d0 - 0.5:
				poly.append(curve.sample_baked(k, true))
				k += 2.0
			for p1 in seg1:
				poly.append(p1)
			var arc_n := maxi(1, int(ceil((ai - ao) * ring_rd / 1.5)))
			for j in range(1, arc_n + 1):
				var aa := lerpf(ai, ao, float(j) / float(arc_n))
				poly.append(Vector3(c.x + cos(aa) * ring_rd, y0, c.y + sin(aa) * ring_rd))
			for j in range(1, seg3.size()):
				poly.append(seg3[j])
			k = d1 + 2.0
			while k < plen - 0.5:
				poly.append(curve.sample_baked(k, true))
				k += 2.0
			poly.append(curve.sample_baked(plen, true))
			var nc := _curve_from_poly(poly, false, 0.5)
			e["curve"] = nc
			e["length"] = nc.get_baked_length()


func _make_car(m_id: String, paint_idx: int, highway: bool) -> TrafficCar:
	var tc := TrafficCar.new()
	tc.name = "NPC_%s_%d" % [m_id, paint_idx]
	add_child(tc)
	tc.setup(m_id, paint_idx, 1.0)
	tc.is_highway = highway
	_roll_driver(tc)
	tc.impact_occurred.connect(_on_npc_impact)
	traffic_cars.append(tc)
	return tc


func _roll_driver(tc: TrafficCar) -> void:
	# Verteilung: ~68 % gute Fahrer, ~22 % Durchschnitt, ~10 % schwache Fahrer (die sind ganz lustig)
	var roll := _rng.randf()
	var sk := 0.9
	if roll < 0.68:
		sk = _rng.randf_range(0.80, 1.0)
	elif roll < 0.90:
		sk = _rng.randf_range(0.55, 0.80)
	else:
		sk = _rng.randf_range(0.25, 0.50)
	tc.skill = sk
	tc.drv_accel = lerpf(1.7, 3.0, sk)
	tc.drv_brake = lerpf(2.2, 3.4, sk)
	tc.drv_plan_brake = lerpf(3.6, 2.2, sk)     # schwache Fahrer planen spaet und bremsen dann haerter
	tc.drv_lat_g = lerpf(4.4, 3.1, sk)          # ... und nehmen Kurven zu schnell
	tc.drv_time_gap = lerpf(0.65, 1.35, sk)     # ... und fahren dicht auf
	tc.drv_look = lerpf(0.36, 0.58, sk)
	tc.drv_wobble = lerpf(0.75, 0.06, sk)
	tc.drv_wobble_hz = _rng.randf_range(0.12, 0.30)
	tc.drv_wobble_phase = _rng.randf() * TAU
	tc.drv_lane_bias = _rng.randf_range(-0.2, 0.2) * (1.5 - sk)
	tc.drv_forgets_blinker = sk < 0.5 and _rng.randf() < 0.6
	var pace := 1.0
	if sk >= 0.8:
		pace = _rng.randf_range(0.96, 1.06)
	elif sk >= 0.5:
		pace = _rng.randf_range(0.90, 1.04)
	elif _rng.randf() < 0.5:
		pace = _rng.randf_range(0.80, 0.90)    # Schleicher
	else:
		pace = _rng.randf_range(1.08, 1.16)    # Heizer
	tc.speed_factor = pace


func _place_on_path(tc: TrafficCar, path: Dictionary, d: float, start_speed: float, repair: bool) -> void:
	var curve: Curve3D = path["curve"]
	var plen: float = float(path["length"])
	var closed: bool = bool(path.get("closed", false))
	var d0 := fposmod(d, plen) if closed else clampf(d, 0.0, plen)
	var d1 := fposmod(d0 + 3.0, plen) if closed else minf(plen, d0 + 3.0)
	var pt := curve.sample_baked(d0, true)
	var pa := curve.sample_baked(d1, true)
	var fwd := pa - pt
	fwd.y = 0.0
	var yaw := atan2(-fwd.x, -fwd.z) if fwd.length_squared() > 0.001 else 0.0
	tc.cur_path = path
	tc.next_path = {}
	tc.path_d = d0
	var is_conn := str(path.get("kind", "edge")) == "conn"
	tc.nav_state = TrafficCar.NavState.ROUNDABOUT if is_conn else TrafficCar.NavState.ROAD
	if is_conn:
		tc.current_plaza_id = int(path["plaza"])
	elif path.has("id") and int(path["id"]) >= 0:
		tc.current_edge_id = int(path["id"])
	tc.reset_to_pose(pt, yaw, repair)
	if start_speed > 0.1:
		tc.linear_velocity = Vector3(-sin(yaw), 0.0, -cos(yaw)) * start_speed


func _curve_from_poly(poly: PackedVector3Array, closed: bool, bake: float) -> Curve3D:
	var c := Curve3D.new()
	c.bake_interval = bake
	var n := poly.size()
	for i in range(n):
		var prev := poly[(i - 1 + n) % n] if closed else poly[maxi(i - 1, 0)]
		var nxt := poly[(i + 1) % n] if closed else poly[mini(i + 1, n - 1)]
		var tan_v := (nxt - prev) / 6.0
		c.add_point(poly[i], -tan_v, tan_v)
	if closed:
		var t0 := (poly[1] - poly[n - 1]) / 6.0
		c.add_point(poly[0], -t0, t0)
	return c


func _build_highway_traffic(first_idx: int) -> void:
	# Drei Spuren der A1 (langsam rechts, Mitte, schnell links). Jede Spur ist eine geschlossene Schleife.
	var lanes: Array[Dictionary] = [
		{"rel": 5.375, "speed": 27.0, "cars": 4},
		{"rel": 1.625, "speed": 31.0, "cars": 4},
		{"rel": -2.125, "speed": 35.0, "cars": 3},
	]
	var idx := first_idx
	var li := 0
	for ln in lanes:
		var poly := HighwayNetwork.get_traffic_loop(float(ln["rel"]))
		if poly.size() < 40:
			continue
		var curve := _curve_from_poly(poly, true, 1.0)
		var plen := curve.get_baked_length()
		var path := {
			"id": -1 - li,
			"kind": "loop",
			"closed": true,
			"curve": curve,
			"length": plen,
			"speed_limit": float(ln["speed"]),
		}
		highway_loops.append(path)
		var count: int = int(ln["cars"])
		for k in range(count):
			var d := (float(k) + 0.15 + _rng.randf() * 0.5) / float(count) * plen + float(li) * plen * 0.083
			var m_id := "vw_atlas" if (idx % 2 == 0) else "audi_rs4"
			var tc := _make_car(m_id, idx, true)
			_place_on_path(tc, path, d, float(ln["speed"]) * 0.85, true)
			idx += 1
		li += 1


func _on_npc_impact(world_pos: Vector3, intensity: float) -> void:
	if not car_audio or not player_car:
		return
	var dist := world_pos.distance_to(player_car.global_position)
	if dist < 48.0:
		var atten := clampf(1.0 - (dist / 48.0), 0.15, 1.0)
		car_audio.play_crash_impact(intensity * atten)


func set_suspended(paused: bool) -> void:
	_suspended = paused
	visible = not paused
	for tc in traffic_cars:
		if is_instance_valid(tc):
			tc.freeze = paused


func get_traffic_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if _suspended:
		return pts
	for tc in traffic_cars:
		if is_instance_valid(tc):
			pts.append(tc.global_position)
	return pts


# ==============================================================================
# KREISVERKEHR: VERBINDER-PFADE (Zufahrt -> Kreisel -> Ausfahrt als eine glatte Kurve)
# ==============================================================================
func _choose_next_exit_edge(plaza_idx: int, came_from_plaza: int, in_edge_id: int) -> int:
	var pl: Dictionary = plazas[plaza_idx]
	var out_list: Array = pl["out_edges"]
	if out_list.is_empty():
		return in_edge_id
	var in_edge: Dictionary = _de[in_edge_id]
	var entry_ang: float = float(in_edge["entry_angle"])
	var good: Array[int] = []
	var ok: Array[int] = []
	for eid in out_list:
		var e: Dictionary = _de[int(eid)]
		var delta := fposmod(entry_ang - float(e["exit_angle"]), TAU)
		var is_uturn := int(e["to_plaza"]) == came_from_plaza
		if not is_uturn and delta >= 0.5:
			good.append(int(eid))
		elif delta >= 0.5:
			ok.append(int(eid))
	if not good.is_empty():
		return good[_rng.randi() % good.size()]
	if not ok.is_empty():
		return ok[_rng.randi() % ok.size()]
	return int(out_list[_rng.randi() % out_list.size()])


func _get_connector(edge_id: int, exit_id: int) -> Dictionary:
	var key := edge_id * 1000 + exit_id
	if _connectors.has(key):
		return _connectors[key]
	var e: Dictionary = _de[edge_id]
	var x: Dictionary = _de[exit_id]
	var pl: Dictionary = plazas[int(e["to_plaza"])]
	var c: Vector2 = pl["center"]
	var ring_r: float = float(pl["ring_r"])
	var ec: Curve3D = e["curve"]
	var elen: float = float(e["length"])
	var xc: Curve3D = x["curve"]
	var xlen: float = float(x["length"])

	var from_d := maxf(elen - STOP_BEFORE_END, elen * 0.5)
	var s0 := ec.sample_baked(from_d, true)
	var s0_prev := ec.sample_baked(maxf(0.0, from_d - 6.0), true)
	var d_e := s0 - s0_prev
	d_e.y = 0.0
	d_e = d_e.normalized() if d_e.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	var xp := xc.sample_baked(0.0, true)
	var xp_next := xc.sample_baked(minf(xlen, 6.0), true)
	var d_x := xp_next - xp
	d_x.y = 0.0
	d_x = d_x.normalized() if d_x.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)

	var a_e: float = float(e["entry_angle"])
	var delta := fposmod(a_e - float(x["exit_angle"]), TAU)
	var phi_in := minf(0.6, delta * 0.35)
	var phi_out := minf(0.9, delta * 0.55)
	var a_in := a_e - phi_in
	var a_out := a_e - delta + phi_out
	var y0 := s0.y

	var r_in := Vector3(c.x + cos(a_in) * ring_r, y0, c.y + sin(a_in) * ring_r)
	var t_in := Vector3(sin(a_in), 0.0, -cos(a_in))
	var r_out := Vector3(c.x + cos(a_out) * ring_r, y0, c.y + sin(a_out) * ring_r)
	var t_out := Vector3(sin(a_out), 0.0, -cos(a_out))

	var l1 := s0.distance_to(r_in)
	var seg1 := RoadKit.hermite(s0, d_e * l1, r_in, t_in * l1, 1.5)
	var l3 := r_out.distance_to(xp)
	var seg3 := RoadKit.hermite(r_out, t_out * l3, Vector3(xp.x, y0, xp.z), d_x * l3, 1.5)

	var poly := PackedVector3Array()
	for p in seg1:
		poly.append(p)
	var arc_n := maxi(1, int(ceil((a_in - a_out) * ring_r / 1.5)))
	for i in range(1, arc_n + 1):
		var a := lerpf(a_in, a_out, float(i) / float(arc_n))
		poly.append(Vector3(c.x + cos(a) * ring_r, y0, c.y + sin(a) * ring_r))
	for i in range(1, seg3.size()):
		poly.append(seg3[i])

	var curve := _curve_from_poly(poly, false, 0.5)
	var conn := {
		"id": -100,
		"kind": "conn",
		"curve": curve,
		"length": curve.get_baked_length(),
		"from_d": from_d,
		"speed_limit": ROUNDABOUT_SPEED,
		"next": x,
		"plaza": int(e["to_plaza"]),
		"entry_angle": a_e,
		"delta": delta,
	}
	_connectors[key] = conn
	return conn


func _eff_end(path: Dictionary, nxt: Dictionary) -> float:
	if not nxt.is_empty() and nxt.has("from_d"):
		return float(nxt["from_d"])
	return float(path["length"])


func _roundabout_clear(plaza_idx: int, entry_angle: float, me: TrafficCar, waited: float) -> bool:
	# Wer schon im Kreisel faehrt (gegen den Uhrzeigersinn), hat Vorfahrt. Wartende Autos zaehlen NICHT mit.
	var pl: Dictionary = plazas[plaza_idx]
	var center: Vector2 = pl["center"]
	var ring_r: float = float(pl["ring_r"])
	var check_r: float = float(pl["cobble_r"]) + 3.5
	var arc_need := 20.0 - (9.0 if waited > 8.0 else 0.0)

	if player_car and player_car.global_position.y > -4.0:
		var pv := Vector2(player_car.global_position.x, player_car.global_position.z) - center
		if pv.length() < check_r and pv.length() > 3.0:
			var up_arc := fposmod(atan2(pv.y, pv.x) - entry_angle, TAU)
			if up_arc * ring_r < arc_need + 6.0 or up_arc > (TAU - 0.4):
				return false

	for other in traffic_cars:
		if other == me or not is_instance_valid(other):
			continue
		if other.nav_state != TrafficCar.NavState.ROUNDABOUT or other.current_plaza_id != plaza_idx:
			continue
		var ov := Vector2(other.global_position.x, other.global_position.z) - center
		if ov.length() < 2.0:
			continue
		var up := fposmod(atan2(ov.y, ov.x) - entry_angle, TAU)
		if up * ring_r < arc_need or up > (TAU - 5.0 / maxf(ring_r, 6.0)):
			return false
	return true


# ==============================================================================
# PFAD-HILFSFUNKTIONEN
# ==============================================================================
func _progress(curve: Curve3D, plen: float, hint: float, pos: Vector3, closed: bool, ref_y: float) -> float:
	var best_d := hint
	var best_q := 1.0e18
	var d := hint - 5.0
	while d <= hint + 16.0:
		var dd := d
		if closed:
			dd = fposmod(d, plen)
		elif d < 0.0 or d > plen:
			d += 1.25
			continue
		var p := curve.sample_baked(dd, true)
		var dx := p.x - pos.x
		var dz := p.z - pos.z
		var q := dx * dx + dz * dz
		if q < best_q:
			best_q = q
			best_d = d
		d += 1.25
	if best_q > 144.0:
		return curve.get_closest_offset(Vector3(pos.x, ref_y, pos.z))
	if closed:
		return fposmod(best_d, plen)
	return clampf(best_d, 0.0, plen)


func _chain_point(tc: TrafficCar, ahead: float) -> Vector3:
	var cur: Dictionary = tc.cur_path
	var nxt: Dictionary = tc.next_path
	var d: float = tc.path_d + ahead
	if bool(cur.get("closed", false)):
		return (cur["curve"] as Curve3D).sample_baked(fposmod(d, float(cur["length"])), true)
	for _hop in range(3):
		var end_d := _eff_end(cur, nxt)
		if d <= end_d or nxt.is_empty():
			return (cur["curve"] as Curve3D).sample_baked(minf(d, float(cur["length"])), true)
		d -= end_d
		cur = nxt
		nxt = cur.get("next", {})
	return (cur["curve"] as Curve3D).sample_baked(minf(d, float(cur["length"])), true)


func _advance_path(tc: TrafficCar) -> void:
	var path: Dictionary = tc.cur_path
	if bool(path.get("closed", false)):
		return
	# Kreisel-Ausfahrt rechtzeitig waehlen, damit die Vorausschau die Kurve schon kennt
	if tc.next_path.is_empty() and str(path.get("kind", "edge")) == "edge":
		if tc.path_d > float(path["length"]) - 90.0:
			var exit_id := _choose_next_exit_edge(int(path["to_plaza"]), int(path["from_plaza"]), int(path["id"]))
			tc.next_path = _get_connector(int(path["id"]), exit_id)
	if tc.next_path.is_empty() and str(path.get("kind", "edge")) == "conn":
		tc.next_path = path["next"]
	if tc.next_path.is_empty():
		return
	var end_d := _eff_end(path, tc.next_path)
	var reached := tc.path_d >= end_d - 0.2
	if not reached and str(path.get("kind", "edge")) == "conn":
		var endp := (path["curve"] as Curve3D).sample_baked(end_d, true)
		var ddx := endp.x - tc.global_position.x
		var ddz := endp.z - tc.global_position.z
		reached = ddx * ddx + ddz * ddz < 16.0
	if reached:
		var nxt: Dictionary = tc.next_path
		tc.path_d = maxf(0.0, tc.path_d - end_d)
		tc.cur_path = nxt
		tc.next_path = nxt.get("next", {})
		if str(nxt.get("kind", "edge")) == "conn":
			tc.nav_state = TrafficCar.NavState.ROUNDABOUT
			tc.current_plaza_id = int(nxt["plaza"])
			tc.yield_wait_timer = 0.0
			tc.is_yielding = false
		else:
			tc.nav_state = TrafficCar.NavState.ROAD
			tc.current_edge_id = int(nxt["id"])
			tc.edge_dist = tc.path_d


func _plan_speed(tc: TrafficCar, limit: float) -> float:
	# Vorausplanen: vor jeder Kurve rechtzeitig und weich auf Kurventempo runter
	var best := limit
	var b := tc.drv_plan_brake
	var ay := tc.drv_lat_g
	for s in PLAN_STEPS:
		var pa := _chain_point(tc, s)
		var pb := _chain_point(tc, s + 3.0)
		var pc := _chain_point(tc, s + 6.0)
		var abx := pb.x - pa.x
		var abz := pb.z - pa.z
		var bcx := pc.x - pb.x
		var bcz := pc.z - pb.z
		var acx := pc.x - pa.x
		var acz := pc.z - pa.z
		var lab := sqrt(abx * abx + abz * abz)
		var lbc := sqrt(bcx * bcx + bcz * bcz)
		var lac := sqrt(acx * acx + acz * acz)
		if lab < 0.5 or lbc < 0.5 or lac < 0.5:
			continue
		var cr := absf(abx * bcz - abz * bcx)
		var kappa := 2.0 * cr / (lab * lbc * lac)
		var v_allow := minf(limit, sqrt(ay / maxf(kappa, 0.0004)))
		var v_plan := sqrt(v_allow * v_allow + 2.0 * b * (s + 3.0))
		best = minf(best, v_plan)
	return best


func _corridor_hit(pts: PackedVector3Array, q: Vector3, thresh: float) -> float:
	# Liegt q im Fahrschlauch (Polylinie der Vorausschau-Punkte)? Rueckgabe: Pfad-Entfernung oder -1
	var cum := 0.0
	var t2 := thresh * thresh
	for k in range(pts.size() - 1):
		var a := pts[k]
		var b := pts[k + 1]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var seg2 := abx * abx + abz * abz
		if seg2 < 0.0001:
			continue
		var seg := sqrt(seg2)
		var t := clampf(((q.x - a.x) * abx + (q.z - a.z) * abz) / seg2, 0.0, 1.0)
		var cx := a.x + abx * t - q.x
		var cz := a.z + abz * t - q.z
		if cx * cx + cz * cz < t2:
			var s := cum + t * seg
			if s > 1.0:
				return s
		cum += seg
	return -1.0


func _find_lead(idx: int, tc: TrafficCar, pts: PackedVector3Array) -> Vector2:
	var best_gap := INF
	var best_v := 0.0
	var my_pos := pts[0]
	var my_fwd := -tc.global_transform.basis.z
	my_fwd.y = 0.0
	my_fwd = my_fwd.normalized() if my_fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)

	for j in range(traffic_cars.size()):
		if j == idx:
			continue
		var o := traffic_cars[j]
		if not is_instance_valid(o):
			continue
		var op := o.global_position
		var dx := op.x - my_pos.x
		var dz := op.z - my_pos.z
		if dx * dx + dz * dz > 2704.0 or absf(op.y - my_pos.y) > 6.0:
			continue
		var hit := _corridor_hit(pts, op, 2.3)
		if hit >= 0.0:
			var gap := hit - CAR_LEN
			if gap < best_gap:
				best_gap = gap
				var ov := Vector3(o.linear_velocity.x, 0.0, o.linear_velocity.z)
				best_v = maxf(0.0, ov.dot(my_fwd))

	if player_car and player_car.global_position.y > -4.0:
		var pp := player_car.global_position
		var pdx := pp.x - my_pos.x
		var pdz := pp.z - my_pos.z
		if pdx * pdx + pdz * pdz < 2704.0 and absf(pp.y - my_pos.y) < 6.0:
			var phit := _corridor_hit(pts, pp, 2.5)
			if phit >= 0.0:
				var pgap := phit - CAR_LEN
				if pgap < best_gap:
					best_gap = pgap
					var pvv := Vector3(player_car.linear_velocity.x, 0.0, player_car.linear_velocity.z)
					best_v = maxf(0.0, pvv.dot(my_fwd))

	# Fussgaenger (Spieler zu Fuss): hoeflich anhalten
	if player_character and player_character.visible:
		var cp := player_character.global_position
		var cdx := cp.x - my_pos.x
		var cdz := cp.z - my_pos.z
		if cdx * cdx + cdz * cdz < 900.0 and absf(cp.y - my_pos.y) < 4.0:
			var chit := _corridor_hit(pts, cp, 1.8)
			if chit >= 0.0:
				var cgap := chit - 2.6
				if cgap < best_gap:
					best_gap = cgap
					best_v = 0.0
	return Vector2(best_gap, best_v)


# ==============================================================================
# SIMULATION
# ==============================================================================
func _maybe_recycle(tc: TrafficCar) -> bool:
	if tc.car_health < 18.0 and player_car and tc.global_position.distance_to(player_car.global_position) > 95.0:
		if tc.is_highway:
			_place_on_path(tc, tc.cur_path, tc.path_d + 80.0, 18.0, true)
		else:
			var resp_edge: Dictionary = _de[tc.current_edge_id]
			_place_on_path(tc, resp_edge, float(resp_edge["length"]) * 0.35, 0.0, true)
		return true
	return false


func _physics_process(delta: float) -> void:
	if _suspended or traffic_cars.is_empty():
		return
	var dt := maxf(delta, 0.001)
	_frame += 1
	for i in range(traffic_cars.size()):
		var tc := traffic_cars[i]
		if not is_instance_valid(tc) or tc.cur_path.is_empty():
			continue
		if _maybe_recycle(tc):
			continue
		_drive_car(i, tc, dt)


func _drive_car(idx: int, tc: TrafficCar, dt: float) -> void:
	var my_pos := tc.global_position
	var path: Dictionary = tc.cur_path
	var closed: bool = bool(path.get("closed", false))
	var is_conn := str(path.get("kind", "edge")) == "conn"

	# 1. Fortschritt auf dem Pfad + Pfadwechsel (Strasse -> Kreisel-Verbinder -> Strasse)
	tc.path_d = _progress(path["curve"], float(path["length"]), tc.path_d, my_pos, closed, my_pos.y if tc.is_highway else 0.03)
	_advance_path(tc)
	path = tc.cur_path
	is_conn = str(path.get("kind", "edge")) == "conn"
	tc.edge_dist = tc.path_d

	# 2. Zielgeschwindigkeit: Limit, Kurven (vorausgeplant)
	var pace := clampf(tc.speed_factor, 0.85, 1.05) if is_conn else tc.speed_factor
	var limit: float = float(path.get("speed_limit", 10.0)) * pace
	if (_frame + idx) % 4 == 0:
		tc.plan_speed = _plan_speed(tc, limit)
	var target_spd := minf(limit, tc.plan_speed)

	# 3. Vorfahrt am Kreisel: an der Haltelinie warten, wenn im Kreisel jemand Vorfahrt hat
	var stop_gap := INF
	tc.is_yielding = false
	if not is_conn and not tc.next_path.is_empty() and str(tc.next_path.get("kind", "")) == "conn":
		var conn: Dictionary = tc.next_path
		var dist_stop: float = float(conn["from_d"]) - tc.path_d
		var v_entry := 4.6 * lerpf(0.8, 1.0, tc.skill)
		target_spd = minf(target_spd, sqrt(v_entry * v_entry + 2.0 * tc.drv_plan_brake * maxf(dist_stop, 0.0)))
		if dist_stop < 32.0:
			tc.nav_state = TrafficCar.NavState.YIELD_ENTRY
			tc.current_plaza_id = int(conn["plaza"])
			if not _roundabout_clear(int(conn["plaza"]), float(conn["entry_angle"]), tc, tc.yield_wait_timer):
				tc.is_yielding = true
				tc.yield_wait_timer += dt
				stop_gap = maxf(dist_stop - 2.6, 0.0)
			else:
				tc.yield_wait_timer = 0.0
		elif tc.nav_state == TrafficCar.NavState.YIELD_ENTRY:
			tc.nav_state = TrafficCar.NavState.ROAD

	# 4. Hindernisse / Vordermann entlang des eigenen Pfads (auch in Kurven und im Kreisel)
	var look_pts := PackedVector3Array()
	look_pts.append(my_pos)
	for s in LOOK_STEPS:
		look_pts.append(_chain_point(tc, s))
	var lead := _find_lead(idx, tc, look_pts)
	var gap := lead.x
	var lead_v := lead.y
	if stop_gap < gap:
		gap = stop_gap
		lead_v = 0.0

	# 5. Lenkziel: Vorausschau-Punkt (Pure Pursuit) + Spurversatz/Pendeln je nach Fahrer
	var v := maxf(tc.forward_speed, 0.0)
	var look_dist := clampf(3.0 + v * tc.drv_look, 4.5, 26.0)
	var tgt := _chain_point(tc, look_dist)
	var tgt2 := _chain_point(tc, look_dist + 2.0)
	var wob := tc.drv_wobble * sin(TAU * tc.drv_wobble_hz * tc._life_t + tc.drv_wobble_phase)
	var lat := tc.drv_lane_bias + wob
	if is_conn:
		lat *= 0.2
	elif tc.is_highway:
		lat *= 0.6
	var dir := tgt2 - tgt
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		tgt += dir.normalized().cross(Vector3.UP) * lat

	# 6. Blinker: im Kreisel vor der Ausfahrt rechts
	var want_blinker := TrafficCar.BlinkerMode.OFF
	if is_conn and not tc.drv_forgets_blinker:
		if float(path["length"]) - tc.path_d < 24.0 and tc.path_d > 8.0:
			want_blinker = TrafficCar.BlinkerMode.RIGHT

	# 7. Festgefahren? (nur wenn nichts im Weg ist und niemand Vorfahrt hat)
	if tc.speed_kmh < 1.5 and gap > 8.0 and not tc.is_yielding and tc.crash_recovery_timer <= 0.0:
		tc.stuck_timer += dt
	else:
		tc.stuck_timer = 0.0
	var on_pt := (path["curve"] as Curve3D).sample_baked(minf(tc.path_d, float(path["length"])), true)
	var off_x := on_pt.x - my_pos.x
	var off_z := on_pt.z - my_pos.z
	if off_x * off_x + off_z * off_z > 49.0 and tc.crash_recovery_timer <= 0.0:
		tc.lost_timer += dt
	else:
		tc.lost_timer = 0.0
	if tc.lost_timer > 5.0:
		var far_pl := (not player_car) or my_pos.distance_to(player_car.global_position) > 40.0
		if far_pl:
			_place_on_path(tc, tc.cur_path, tc.path_d + 2.0, 2.0, false)
			tc.lost_timer = 0.0
		else:
			tc.lost_timer = 3.0
	if tc.stuck_timer > 9.0:
		var far_from_player := (not player_car) or my_pos.distance_to(player_car.global_position) > 40.0
		if far_from_player:
			_place_on_path(tc, tc.cur_path, tc.path_d + 2.0, 2.0, false)
		tc.stuck_timer = 4.0

	tc.drive_physics(dt, tgt, target_spd, gap, lead_v, want_blinker)
