class_name SvjGirlNPC
extends Node3D
## Special-NPC "Teal-Haired Girl" – eine von den Girls.
##
## Faehrt selbststaendig den Lamborghini Aventador SVJ ("lambo") durch das
## vorhandene Strassennetz (CityBuilder.get_traffic_network), haelt ab und zu an
## Tankstellen oder in Parkbuchten am Strassenrand, steigt aus, haengt am Auto
## rum (Lean_Idle), isst Pommes (Eat_Fries), steigt wieder ein und faehrt weiter.
##
## Das Modell ist ein geriggtes GLB (Skelett + Animationen Idle, Walk, Drive,
## Eat_Fries, Lean_Idle), Blick +Z, Fuesse im Ursprung, 1.68 m gross.
## Datei: res://assets/models/special/svj_girl.glb  (fehlt sie, erscheint eine
## einfache Platzhalter-Figur).

const GIRL_MODEL_PATH := "res://assets/models/special/svj_girl.glb"
const CAR_ID := "lambo"
const NPC_NAME := "Teal-Haired Girl"
const NPC_ROLE := "Special Female Character"

## Fahrersitz (chassis-lokal, vorn = -Z).
const SEAT_EYE_LOCAL := Vector3(-0.37, 0.955, 0.0)
const CAR_DOOR_LOCAL := Vector3(-0.95, 0.0, -0.05)
## Auge der Figur in der Drive-Pose (Modellraum, Fuesse = Ursprung, Blick +Z).
const DRIVE_EYE_MODEL := Vector3(-0.04, 1.061, 0.064)
## Staende neben dem Auto (chassis-lokal): Anlehnen / Pommes essen.
const LEAN_SPOT_LOCAL := Vector3(-1.30, 0.0, 0.30)
const EAT_SPOT_LOCAL := Vector3(-1.95, 0.0, -0.80)
## Pommes-Schachtel in der linken Hand (Hand-Knochen-lokal), zum Feinjustieren.
const FRIES_OFFSET := Vector3(0.0, -0.06, 0.03)

const CITY_SPEED_CAP := 13.0     # m/s (~47 km/h) – gemaechliches Cruisen
const RING_SPEED := 6.5
const ACCEL := 3.6
const BRAKE := 6.0
const LANE_Y := 0.03
const WALK_SPEED := 1.25
const MIN_TRIP_LENGTH := 220.0   # kuerzeste Fahrt zwischen zwei Stopps (m)
const MAX_TRIP_LENGTH := 800.0   # laengste Fahrt zwischen zwei Stopps (m)

enum Phase { DRIVING, PARKING, EXITING, HANGOUT, ENTERING }

var city_builder: CityBuilder
var traffic_manager: TrafficManager
var player_car: Node3D

var _plazas: Array = []
var _edges: Array = []
var _stops: Array[Dictionary] = []

var _car: AnimatableBody3D
var _visual: CarVisualBuilder
var _girl: Node3D
var _model: Node3D
var _anim: AnimationPlayer
var _fries: Node3D
var _tag: Label3D
var _clip: StringName = &""
var _clips_ready: bool = false

var _phase: int = Phase.DRIVING
var _rng := RandomNumberGenerator.new()
var _suspended: bool = false
var _started: bool = false

var _pts: PackedVector3Array = PackedVector3Array()
var _cum: PackedFloat32Array = PackedFloat32Array()
var _spd: PackedFloat32Array = PackedFloat32Array()
var _s: float = 0.0
var _speed: float = 0.0
var _yaw: float = 0.0
var _wheel_spin: float = 0.0
var _steer_vis: float = 0.0

var _cur_edge: int = 0
var _cur_dist: float = 0.0
var _stop: Dictionary = {}
var _last_stop_key: String = ""
var _depart_prefix: PackedVector3Array = PackedVector3Array()
var _park_yaw: float = 0.0
var _pending_route: bool = false

var _phase_t: float = 0.0
var _from_pos := Vector3.ZERO
var _girl_yaw: float = 0.0
var _plan: Array[Dictionary] = []
var _plan_idx: int = 0
var _step_t: float = 0.0


var _wheel_offsets: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _debug: bool = OS.get_environment("SVJ_DEBUG") == "1"
var _dbg_t: float = 0.0


func _log(msg: String) -> void:
	if _debug:
		print("[SvjGirl] ", msg)


func _ready() -> void:
	_rng.randomize()
	_build_car()
	_build_girl()
	call_deferred("_start_life")


func set_suspended(paused: bool) -> void:
	if _debug:
		return
	_suspended = paused
	visible = not paused
	set_physics_process(not paused)


# ---------------------------------------------------------------------------
#  Aufbau: Auto
# ---------------------------------------------------------------------------
func _build_car() -> void:
	_car = AnimatableBody3D.new()
	_car.name = "SvjGirlCar"
	_car.add_to_group("vehicle")
	add_child(_car)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 1.15, 4.4)
	col.shape = box
	col.position = Vector3(0.0, 0.65, 0.0)
	_car.add_child(col)

	_visual = CarVisualBuilder.new()
	_car.add_child(_visual)
	_visual.build_car(CAR_ID, {
		"paint": "midnight_blue",
		"rim_style": "y_spoke",
		"rim_color": "neon_cyan",
		"underglow": "cyan",
		"spoiler": "swan_neck",
		"bodykit": "lbwk_widebody",
		"ride_height": "slammed",
	}, false)


# ---------------------------------------------------------------------------
#  Aufbau: Figur (geriggtes GLB, Platzhalter falls Datei fehlt)
# ---------------------------------------------------------------------------
func _build_girl() -> void:
	_girl = Node3D.new()
	_girl.name = "SvjGirl"
	add_child(_girl)

	_model = Node3D.new()
	_model.name = "Model"
	# Das GLB schaut nach +Z, Godot-Vorwaerts ist -Z.
	_model.rotation.y = PI
	_girl.add_child(_model)

	var packed: PackedScene = null
	if ResourceLoader.exists(GIRL_MODEL_PATH):
		packed = load(GIRL_MODEL_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		_model.add_child(inst)
		var players := inst.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			_anim = players[0] as AnimationPlayer
		_attach_fries(inst)
	else:
		push_warning("SvjGirlNPC: %s fehlt – Platzhalter-Figur wird benutzt." % GIRL_MODEL_PATH)
		_build_placeholder()

	_tag = Label3D.new()
	_tag.font_size = 34
	_tag.pixel_size = 0.0046
	_tag.outline_size = 6
	_tag.outline_modulate = Color(0.04, 0.05, 0.09)
	_tag.position = Vector3(0.0, 2.05, 0.0)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.visibility_range_end = 160.0
	_tag.text = "◆ %s ◆\n%s" % [NPC_ROLE.to_upper(), NPC_NAME]
	_tag.modulate = Color(1.0, 0.62, 0.92)
	_girl.add_child(_tag)


func _build_placeholder() -> void:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.18
	cap.height = 1.6
	mi.mesh = cap
	mi.position = Vector3(0.0, 0.8, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.65, 0.62)
	mi.material_override = m
	_model.add_child(mi)


func _attach_fries(inst: Node) -> void:
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel := skels[0] as Skeleton3D
	if skel.find_bone("LeftHand") < 0:
		return
	var att := BoneAttachment3D.new()
	att.name = "FriesAttachment"
	att.bone_name = "LeftHand"
	skel.add_child(att)
	_fries = Node3D.new()
	_fries.position = FRIES_OFFSET
	att.add_child(_fries)
	var box_mat := StandardMaterial3D.new()
	box_mat.albedo_color = Color(0.85, 0.12, 0.10)
	var carton := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.05, 0.11)   # Hoehe entlang lokaler Z
	carton.mesh = bm
	carton.material_override = box_mat
	_fries.add_child(carton)
	var fry_mat := StandardMaterial3D.new()
	fry_mat.albedo_color = Color(0.98, 0.80, 0.20)
	for i in 9:
		var f := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.012, 0.012, 0.06)
		f.mesh = fm
		f.material_override = fry_mat
		f.position = Vector3(-0.03 + float(i % 3) * 0.03, -0.012 + float(i / 3) * 0.014, 0.07)
		f.rotation = Vector3(_rng.randf_range(-0.25, 0.25), 0.0, _rng.randf_range(-0.25, 0.25))
		_fries.add_child(f)
	_fries.visible = false


# ---------------------------------------------------------------------------
#  Strassennetz, Stopps, Routen
# ---------------------------------------------------------------------------
func _network() -> Dictionary:
	if traffic_manager != null and not traffic_manager.edges.is_empty():
		return {"plazas": traffic_manager.plazas, "edges": traffic_manager.edges}
	if city_builder != null:
		return city_builder.get_traffic_network()
	return {}


func _start_life() -> void:
	var net := _network()
	_plazas = net.get("plazas", [])
	_edges = net.get("edges", [])
	if _edges.is_empty():
		push_warning("SvjGirlNPC: kein Strassennetz gefunden – NPC bleibt inaktiv.")
		set_physics_process(false)
		return
	_build_stop_candidates()
	var starts: Array = []
	for e in _edges:
		if str(e.get("zone", "altstadt")) == "altstadt" and float(e["length"]) > 70.0:
			starts.append(e)
	if starts.is_empty():
		starts = _edges
	var se: Dictionary = starts[_rng.randi_range(0, starts.size() - 1)]
	_cur_edge = int(se["id"])
	_cur_dist = float(se["length"]) * 0.35
	# Besser auffindbar: direkt in der Naehe des Spielers starten (~40 m vor ihm auf der naechsten Strasse).
	if player_car != null:
		var near := _nearest_edge_point(player_car.global_position)
		if not near.is_empty():
			var nlen := float(_edges[int(near["edge"])]["length"])
			_cur_edge = int(near["edge"])
			_cur_dist = clampf(float(near["offset"]) + 40.0, 10.0, maxf(10.0, nlen - 10.0))
	_yaw = _lane_yaw(_cur_edge, _cur_dist)
	_place_car(_lane_point(_cur_edge, _cur_dist), _yaw)
	_snap_girl_to_seat()
	_set_clip(&"Drive")
	_phase = Phase.DRIVING
	_started = true
	_pending_route = true
	_log("start edge=%d dist=%.1f stops=%d edges=%d" % [_cur_edge, _cur_dist, _stops.size(), _edges.size()])


func _curve(eid: int) -> Curve3D:
	return _edges[eid]["curve"] as Curve3D


func _lane_point(eid: int, d: float) -> Vector3:
	return _curve(eid).sample_baked(clampf(d, 0.0, float(_edges[eid]["length"])), true)


func _lane_yaw(eid: int, d: float) -> float:
	var elen := float(_edges[eid]["length"])
	var a := _lane_point(eid, minf(d, elen - 3.0))
	var b := _lane_point(eid, minf(d, elen - 3.0) + 3.0)
	var v := b - a
	v.y = 0.0
	if v.length_squared() < 0.0001:
		return 0.0
	return atan2(-v.x, -v.z)


func _lane_right(eid: int, d: float) -> Vector3:
	var yaw := _lane_yaw(eid, d)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return fwd.cross(Vector3.UP).normalized()


func _nearest_edge_point(p: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e9
	for e in _edges:
		var c := e["curve"] as Curve3D
		var off := c.get_closest_offset(p)
		var q := c.sample_baked(off, true)
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if d < best_d:
			best_d = d
			best = {"edge": int(e["id"]), "offset": off, "dist": d}
	return best


func _build_stop_candidates() -> void:
	_stops.clear()
	if city_builder != null:
		for i in city_builder.gas_stations.size():
			var gp: Vector3 = city_builder.gas_stations[i]
			var hit := _nearest_edge_point(gp)
			if hit.is_empty() or float(hit["dist"]) > 45.0:
				continue
			var elen := float(_edges[int(hit["edge"])]["length"])
			if elen < 70.0:
				continue
			_stops.append({
				"key": "gas_%d" % i, "kind": "gas", "edge": int(hit["edge"]),
				"dist": clampf(float(hit["offset"]), 28.0, elen - 28.0), "anchor": gp,
			})
	for e in _edges:
		var elen2 := float(e["length"])
		if elen2 < 90.0:
			continue
		for f in [0.35, 0.7]:
			var d: float = elen2 * float(f)
			_stops.append({
				"key": "curb_%d_%d" % [int(e["id"]), int(float(f) * 100.0)], "kind": "curb",
				"edge": int(e["id"]), "dist": d, "anchor": _lane_point(int(e["id"]), d),
			})


func _choose_stop() -> Dictionary:
	var pool: Array = []
	var gas: Array = []
	for st in _stops:
		if str(st["key"]) == _last_stop_key:
			continue
		if int(st["edge"]) == _cur_edge and float(st["dist"]) <= _cur_dist + 12.0:
			continue
		pool.append(st)
		if str(st["kind"]) == "gas":
			gas.append(st)
	if pool.is_empty():
		return {}
	if not gas.is_empty() and _rng.randf() < 0.45:
		pool = gas
	return pool[_rng.randi_range(0, pool.size() - 1)]


func _pose_is_free(pos: Vector3, yaw: float) -> bool:
	var space := get_world_3d().direct_space_state
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.3, 0.9, 5.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0.0, 0.95, 0.0))
	var exclude: Array[RID] = [_car.get_rid()]
	q.exclude = exclude
	return space.intersect_shape(q, 1).is_empty()


func _resolve_stop_pose(stop: Dictionary) -> bool:
	var eid := int(stop["edge"])
	var d := float(stop["dist"])
	var lane_p := _lane_point(eid, d)
	var yaw := _lane_yaw(eid, d)
	var cands: Array[Vector3] = []
	if str(stop["kind"]) == "gas":
		var anchor: Vector3 = stop["anchor"]
		for r in [0.0, 3.5, 6.0, 8.5]:
			var n := 1 if r == 0.0 else 8
			for k in n:
				var a := TAU * float(k) / float(n)
				cands.append(anchor + Vector3(cos(a), 0.0, sin(a)) * float(r))
	else:
		var right := _lane_right(eid, d)
		for off in [2.7, 3.5]:
			cands.append(lane_p + right * float(off))
	for c in cands:
		if Vector2(c.x - lane_p.x, c.z - lane_p.z).length() > 16.0:
			continue
		var p := Vector3(c.x, _ground_y(c, lane_p.y), c.z)
		if _pose_is_free(p, yaw):
			stop["pose_pos"] = p
			stop["pose_yaw"] = yaw
			stop["lane_pos"] = lane_p
			return true
	return false


func _base_name(eid: int) -> String:
	var n := str(_edges[eid]["name"])
	return n.substr(0, maxi(0, n.length() - 3))


func _is_reverse(a: int, b: int) -> bool:
	var ea: Dictionary = _edges[a]
	var eb: Dictionary = _edges[b]
	return int(ea["from_plaza"]) == int(eb["to_plaza"]) and int(ea["to_plaza"]) == int(eb["from_plaza"]) and _base_name(a) == _base_name(b)


func _edge_sequence(from_e: int, to_e: int) -> Array[int]:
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
		var pl: Dictionary = _plazas[int(_edges[cur]["to_plaza"])]
		for nid in (pl["out_edges"] as Array):
			var n := int(nid)
			if _is_reverse(cur, n):
				continue
			var nd := float(dist[cur]) + float(_edges[n]["length"])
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


func _ring_connector(a: Dictionary, b: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var pl: Dictionary = _plazas[int(a["to_plaza"])]
	var c: Vector2 = pl["center"]
	var r := float(pl["ring_r"])
	var a_in := float(a["entry_angle"])
	var a_out := float(b["exit_angle"])
	# Kreisverkehr laeuft gegen den Uhrzeigersinn: der Winkel nimmt ab.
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


func _build_route(seq: Array[int], stop: Dictionary) -> void:
	var pts: Array[Vector3] = []
	var spd: Array[float] = []
	for p in _depart_prefix:
		_push_pt(pts, spd, p, 3.5)
	for i in seq.size():
		var eid := seq[i]
		var e: Dictionary = _edges[eid]
		var d0 := _cur_dist if i == 0 else 0.0
		var d1 := float(stop["dist"]) if i == seq.size() - 1 else float(e["length"])
		var vmax := minf(float(e["speed_limit"]), CITY_SPEED_CAP)
		var d := d0
		while d < d1:
			_push_pt(pts, spd, _lane_point(eid, d), vmax)
			d += 2.5
		_push_pt(pts, spd, _lane_point(eid, d1), vmax)
		if i < seq.size() - 1:
			for q in _ring_connector(e, _edges[seq[i + 1]]):
				_push_pt(pts, spd, q, RING_SPEED)
	var pose: Vector3 = stop["pose_pos"]
	var lane_p: Vector3 = stop["lane_pos"]
	_push_pt(pts, spd, lane_p.lerp(pose, 0.5), 3.5)
	_push_pt(pts, spd, pose, 0.0)

	_pts = PackedVector3Array(pts)
	_cum = PackedFloat32Array()
	_cum.resize(pts.size())
	var acc := 0.0
	for i in pts.size():
		if i > 0:
			acc += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
		_cum[i] = acc
	_spd = PackedFloat32Array(spd)
	_spd[_spd.size() - 1] = 0.0
	for i in range(_spd.size() - 2, -1, -1):
		var ds := _cum[i + 1] - _cum[i]
		_spd[i] = minf(_spd[i], sqrt(_spd[i + 1] * _spd[i + 1] + 2.0 * BRAKE * 0.7 * ds))
	_s = 0.0


func _plan_next_trip() -> bool:
	for attempt in 30:
		var stop := _choose_stop()
		if stop.is_empty():
			return false
		if not _resolve_stop_pose(stop):
			continue
		var seq := _edge_sequence(_cur_edge, int(stop["edge"]))
		if seq.is_empty():
			continue
		_build_route(seq, stop)
		var trip_len := _cum[_cum.size() - 1]
		if (trip_len < MIN_TRIP_LENGTH or trip_len > MAX_TRIP_LENGTH) and attempt < 29:
			continue
		_stop = stop
		_log("trip -> %s (%s) edges=%s length=%.0fm" % [str(stop["key"]), str(stop["kind"]), str(seq), _cum[_cum.size() - 1]])
		return true
	return false


func _seg_index(s: float) -> int:
	return clampi(_cum.bsearch(s), 1, _pts.size() - 1)


func _sample(s: float) -> Vector3:
	var n := _pts.size()
	if n == 0:
		return _car.global_position
	if s <= 0.0:
		return _pts[0]
	if s >= _cum[n - 1]:
		return _pts[n - 1]
	var i := _seg_index(s)
	var seg := _cum[i] - _cum[i - 1]
	var t := 0.0 if seg < 0.0001 else (s - _cum[i - 1]) / seg
	return _pts[i - 1].lerp(_pts[i], t)


func _target_speed(s: float) -> float:
	var n := _pts.size()
	if n < 2:
		return 0.0
	if s >= _cum[n - 1]:
		return 0.0
	var i := _seg_index(s)
	var seg := _cum[i] - _cum[i - 1]
	var t := 0.0 if seg < 0.0001 else (s - _cum[i - 1]) / seg
	return lerpf(_spd[i - 1], _spd[i], t)


# ---------------------------------------------------------------------------
#  Fahren
# ---------------------------------------------------------------------------
func _chassis() -> Node3D:
	if _visual != null and _visual.chassis_root != null and is_instance_valid(_visual.chassis_root):
		return _visual.chassis_root
	return _car


func _seat_local() -> Transform3D:
	var p := SEAT_EYE_LOCAL - Vector3(-DRIVE_EYE_MODEL.x, DRIVE_EYE_MODEL.y, -DRIVE_EYE_MODEL.z)
	return Transform3D(Basis.IDENTITY, p)


func _snap_girl_to_seat() -> void:
	_girl.global_transform = _chassis().global_transform * _seat_local()


func _place_car_raw(p: Vector3, yaw: float) -> void:
	_car.global_transform = Transform3D(Basis(Vector3.UP, yaw), p)


func _place_car(p: Vector3, yaw: float) -> void:
	_place_car_raw(Vector3(p.x, _ground_y(p, p.y), p.z), yaw)


func _ground_y(world_pos: Vector3, fallback: float) -> float:
	var world := get_world_3d()
	if world == null:
		return fallback
	var q := PhysicsRayQueryParameters3D.create(
		world_pos + Vector3(0.0, 2.0, 0.0),
		world_pos - Vector3(0.0, 4.0, 0.0)
	)
	var exclude: Array[RID] = [_car.get_rid()]
	if player_car is CollisionObject3D:
		exclude.append((player_car as CollisionObject3D).get_rid())
	q.exclude = exclude
	var hit := world.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return fallback
	return float((hit["position"] as Vector3).y)


func _update_car_visual(braking: bool, yaw_rate: float) -> void:
	if _visual == null:
		return
	_visual.update_visual_effects(
		_steer_vis, _wheel_spin, _wheel_offsets, braking, false,
		0.015, clampf(-yaw_rate * 0.03, -0.06, 0.06), -0.06
	)


func _drive_step(dt: float) -> void:
	if _pts.size() < 2:
		return
	var total := _cum[_cum.size() - 1]
	var tgt := _target_speed(_s)
	if _speed < tgt:
		_speed = minf(tgt, _speed + ACCEL * dt)
	else:
		_speed = maxf(tgt, _speed - BRAKE * 1.4 * dt)
	var step := maxf(_speed, 0.0) * dt
	if tgt <= 0.01 and total - _s < 1.2:
		step = maxf(step, 1.0 * dt)   # die letzten Zentimeter ankriechen
	_s = minf(_s + step, total)

	var p := _sample(_s)
	var ahead := _sample(minf(_s + 4.0, total))
	var v := ahead - p
	v.y = 0.0
	var target_yaw := _yaw
	if v.length_squared() > 0.01:
		target_yaw = atan2(-v.x, -v.z)
	var prev_yaw := _yaw
	_yaw = lerp_angle(_yaw, target_yaw, 1.0 - exp(-5.0 * dt))
	var yaw_rate := angle_difference(prev_yaw, _yaw) / maxf(dt, 0.0001)
	_steer_vis = lerpf(_steer_vis, clampf(yaw_rate * 0.25, -0.45, 0.45), 1.0 - exp(-8.0 * dt))
	_place_car(p, _yaw)
	_snap_girl_to_seat()
	_wheel_spin -= (_speed * dt) / 0.35
	_update_car_visual(_speed > tgt + 0.5, yaw_rate)

	if _s >= total - 0.02 and _speed < 0.6:
		_on_arrived()


func _on_arrived() -> void:
	_speed = 0.0
	_cur_edge = int(_stop["edge"])
	_cur_dist = float(_stop["dist"])
	_last_stop_key = str(_stop["key"])
	var lane_p: Vector3 = _stop["lane_pos"]
	var pose: Vector3 = _stop["pose_pos"]
	_depart_prefix = PackedVector3Array([pose, pose.lerp(lane_p, 0.5), lane_p])
	_park_yaw = float(_stop["pose_yaw"])
	_phase = Phase.PARKING
	_phase_t = 0.0
	_log("arrived at %s pos=%s" % [str(_stop["key"]), str(_car.global_position)])
	_update_car_visual(true, 0.0)


# ---------------------------------------------------------------------------
#  Parken, Aussteigen, Rumhaengen, Einsteigen
# ---------------------------------------------------------------------------
func _door_stand_local() -> Vector3:
	return CAR_DOOR_LOCAL + Vector3(-0.5, 0.0, 0.0)


func _stand_world(local: Vector3) -> Vector3:
	var w := _car.to_global(local)
	return Vector3(w.x, _ground_y(w, _car.global_position.y), w.z)


func _face_dir(kind: String) -> Vector3:
	var b := _car.global_transform.basis
	var out := -b.x
	out.y = 0.0
	out = out.normalized()
	var fwd := -b.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	if kind == "eat":
		return (out * 0.45 + fwd * 0.9).normalized()
	return out


func _turn_girl_to(dir: Vector3, dt: float, rate: float = 8.0) -> void:
	if dir.length_squared() < 0.0001:
		return
	var yaw := atan2(-dir.x, -dir.z)
	_girl.rotation.y = lerp_angle(_girl.rotation.y, yaw, 1.0 - exp(-rate * dt))


func _update_parking(dt: float) -> void:
	_phase_t += dt
	_yaw = lerp_angle(_yaw, _park_yaw, 1.0 - exp(-4.0 * dt))
	_place_car_raw(_car.global_position, _yaw)
	_snap_girl_to_seat()
	if _phase_t >= 1.0:
		_girl.rotation = Vector3(0.0, _yaw, 0.0)
		_phase = Phase.EXITING
		_phase_t = 0.0
		_set_clip(&"Idle")


func _update_exiting(dt: float) -> void:
	_phase_t += dt / 0.9
	var t := minf(_phase_t, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	var seat_w := (_chassis().global_transform * _seat_local()).origin
	var stand := _stand_world(_door_stand_local())
	var pos := seat_w.lerp(stand, e)
	pos.y += sin(PI * t) * 0.25
	_girl.global_position = pos
	_girl.rotation = Vector3(0.0, _yaw, 0.0)
	if t >= 1.0:
		_begin_hangout()


func _begin_hangout() -> void:
	_log("hangout begins")
	_phase = Phase.HANGOUT
	_plan.clear()
	var lean_block: Array[Dictionary] = [
		{"kind": "goto", "local": LEAN_SPOT_LOCAL, "face": "lean"},
		{"kind": "lean", "t": _rng.randf_range(9.0, 16.0)},
	]
	var eat_block: Array[Dictionary] = [
		{"kind": "goto", "local": EAT_SPOT_LOCAL, "face": "eat"},
		{"kind": "eat", "t": _rng.randf_range(10.0, 15.0)},
	]
	var order: Array = [lean_block, eat_block]
	if _rng.randf() < 0.5:
		order.reverse()
	for blk in order:
		for st in blk:
			_plan.append(st)
	_plan.append({"kind": "idle", "t": _rng.randf_range(2.0, 4.0)})
	_plan.append({"kind": "goto", "local": _door_stand_local(), "face": "door"})
	_plan_idx = 0
	_step_t = 0.0


func _update_hangout(dt: float) -> void:
	if _plan_idx >= _plan.size():
		_begin_enter()
		return
	var st: Dictionary = _plan[_plan_idx]
	var kind := str(st["kind"])
	if kind == "goto":
		var target := _stand_world(st["local"] as Vector3)
		var to := target - _girl.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > 0.12:
			var dir := to / dist
			var np := _girl.global_position + dir * minf(dist, WALK_SPEED * dt)
			np.y = _ground_y(np, _girl.global_position.y)
			_girl.global_position = np
			_turn_girl_to(dir, dt, 9.0)
			_set_clip(&"Walk")
		else:
			_plan_idx += 1
			_step_t = 0.0
			_log("step done (goto) -> idx %d" % _plan_idx)
		return
	_step_t += dt
	match kind:
		"lean":
			_set_clip(&"Lean_Idle")
			_turn_girl_to(_face_dir("lean"), dt)
		"eat":
			_set_clip(&"Eat_Fries")
			_turn_girl_to(_face_dir("eat"), dt)
		_:
			_set_clip(&"Idle")
	if _step_t >= float(st["t"]):
		_log("step done (%s)" % kind)
		_plan_idx += 1
		_step_t = 0.0


func _begin_enter() -> void:
	_log("entering car")
	_phase = Phase.ENTERING
	_phase_t = 0.0
	_from_pos = _girl.global_position
	_set_clip(&"Idle")


func _update_entering(dt: float) -> void:
	_phase_t += dt / 0.9
	var t := minf(_phase_t, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	var seat_w := (_chassis().global_transform * _seat_local()).origin
	var pos := _from_pos.lerp(seat_w, e)
	pos.y += sin(PI * t) * 0.25
	_girl.global_position = pos
	_girl.rotation.y = lerp_angle(_girl.rotation.y, _yaw, 1.0 - exp(-10.0 * dt))
	if t > 0.45:
		_set_clip(&"Drive")
	if t >= 1.0:
		_snap_girl_to_seat()
		_phase = Phase.DRIVING
		_pts = PackedVector3Array()
		_pending_route = true


# ---------------------------------------------------------------------------
#  Animationen
# ---------------------------------------------------------------------------
func _prepare_clips() -> void:
	if _clips_ready or _anim == null:
		return
	_clips_ready = true
	for n in _anim.get_animation_list():
		var a := _anim.get_animation(n)
		if a != null:
			a.loop_mode = Animation.LOOP_LINEAR


func _set_clip(clip: StringName) -> void:
	if _fries != null:
		_fries.visible = (clip == &"Eat_Fries")
	if _anim == null or clip == _clip:
		return
	_prepare_clips()
	if not _anim.has_animation(clip):
		return
	_clip = clip
	_anim.play(clip, 0.25)


# ---------------------------------------------------------------------------
#  Hauptschleife
# ---------------------------------------------------------------------------
var _retry_t: float = 0.0


func _physics_process(delta: float) -> void:
	if not _started or _car == null:
		return
	var dt := minf(delta, 0.1)
	if _debug:
		_dbg_t += dt
		if _dbg_t >= 10.0:
			_dbg_t = 0.0
			_log("%s car=%s speed=%.1f clip=%s" % [get_state_name(), str(_car.global_position), _speed, str(_clip)])
	if _pending_route:
		_retry_t -= dt
		if _retry_t > 0.0:
			return
		if _plan_next_trip():
			_pending_route = false
			_phase = Phase.DRIVING
			_set_clip(&"Drive")
		else:
			_retry_t = 3.0
		return
	match _phase:
		Phase.DRIVING:
			_drive_step(dt)
		Phase.PARKING:
			_update_parking(dt)
		Phase.EXITING:
			_update_exiting(dt)
		Phase.HANGOUT:
			_update_hangout(dt)
		Phase.ENTERING:
			_update_entering(dt)


## Fuer Debug-Overlays / Tests.
func get_state_name() -> String:
	return str(Phase.keys()[_phase])
