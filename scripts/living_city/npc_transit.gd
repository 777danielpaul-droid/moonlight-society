class_name NPCTransit
extends Node3D
## Anreise und Abreise der Buerger: NPCs poppen nicht mehr neben dem Spieler auf oder verschwinden,
## sondern kommen angelaufen / angefahren und gehen / fahren wieder weg.
##
## - Zu Fuss: ein Gehweg-Pfad entlang der naechsten Strasse (Strassennetz wie bei Jace/GroupRoads).
## - Mit dem Auto: NPCs, die in NPCGroups ein eigenes Auto haben (Besitzer = Fahrer), fahren das Strassennetz
##   bis zu einem Parkplatz nahe ihrem Ziel, parken, steigen aus und laufen zum Treffpunkt. Zum Gehen steigen sie
##   wieder ein und fahren davon. Mitfahrer ohne eigenes Auto kommen zu Fuss.
## - Ohne Strassenanschluss oder bei Innenraum-Zielen faellt alles auf die einfache Variante zurueck.
##
## WorldDirector ruft begin_arrival() nach dem Spawn und begin_leave() statt queue_free() auf.

const FOOT_SPEED := 1.9
const ARRIVE_WALK_LEN := 75.0     # so weit vor dem Ziel faengt der Fussweg an
const LEAVE_WALK_LEN := 110.0
const SIDEWALK := 4.6             # Abstand Gehweg zur Fahrspurmitte
const RELOCATE_MAX := 45.0        # kuerzere Ortswechsel: einfach hinlaufen
const MAX_CARS := 6               # gleichzeitig geparkt oder unterwegs
const ACCEL := 3.6
const BRAKE := 6.0

var city_builder: CityBuilder
var roads := GroupRoads.new()
## Wird vom WorldDirector jeden Frame gesetzt (Spieler bzw. Spielerauto).
var focus: Vector3 = Vector3.ZERO

var _trips: Array[Dictionary] = []
var _parked: Dictionary = {}   # npc_id -> {car: GroupCar, stop: Dictionary}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


## Debug-Ausgabe nur mit Umgebungsvariable NPC_TRANSIT_DEBUG=1 (z. B. fuer Headless-Tests).
func _log(msg: String) -> void:
	if OS.get_environment("NPC_TRANSIT_DEBUG") != "":
		print("[NPCTransit] ", msg)


func _ensure_roads() -> bool:
	if roads.is_ready():
		return true
	if city_builder == null:
		return false
	var net := city_builder.get_traffic_network()
	if net.is_empty() or (net.get("edges", []) as Array).is_empty():
		return false
	roads.setup(net, get_world_3d())
	return roads.is_ready()


static func car_of(npc_id: String) -> Dictionary:
	for g in NPCGroups.GROUPS:
		for c in (g["cars"] as Array):
			if str(c["owner"]) == npc_id:
				return c
	return {}


# ---------------------------------------------------------------------------
#  Oeffentliche Schnittstelle (WorldDirector)
# ---------------------------------------------------------------------------
## Frisch gespawnter Actor kommt zum Ziel "target". true = Anreise laeuft (der Actor wurde dafuer verschoben).
func begin_arrival(act: LivingNPCActor, target: Vector3, p_focus: Vector3) -> bool:
	if act == null or not is_instance_valid(act):
		return false
	focus = p_focus
	if not _ensure_roads():
		return false
	if _try_car_arrival(act, target):
		_log("%s kommt mit dem Auto (Ziel %s)" % [act.npc_id, str(target)])
		return true
	var ok := _foot_arrival(act, target)
	_log("%s kommt zu Fuss, Start %s -> Ziel %s" % [act.npc_id, str(act.global_position), str(target)])
	return ok


## Kurzer Ortswechsel in Sichtweite: der Actor laeuft einfach zum neuen Platz (kein Wegfahren, kein Neu-Anreisen).
func begin_relocate(act: LivingNPCActor, new_pos: Vector3) -> bool:
	if act == null or not is_instance_valid(act) or act.in_transit():
		return false
	if act.global_position.distance_to(new_pos) > RELOCATE_MAX:
		return false
	act.start_walk(PackedVector3Array([new_pos]), FOOT_SPEED, &"relocate")
	_log("%s geht zum neuen Platz %s" % [act.npc_id, str(new_pos)])
	return true


## Actor soll weggehen / wegfahren. true = er ist unterwegs und wird nach der Abreise selbst freigegeben.
## false = nichts zu tun (Aufrufer gibt ihn sofort frei).
func begin_leave(act: LivingNPCActor, p_focus: Vector3) -> bool:
	if act == null or not is_instance_valid(act):
		return false
	focus = p_focus
	if act.is_indoors():
		return false
	if not _ensure_roads():
		return false
	if _try_car_departure(act):
		_log("%s faehrt weg" % act.npc_id)
		return true
	_foot_leave(act)
	_log("%s geht weg" % act.npc_id)
	return true


## Actor wird sofort freigegeben (weit weg, unsichtbar): zugehoeriges Auto mit freigeben.
func release(act: LivingNPCActor) -> void:
	if act == null:
		return
	var id := act.npc_id
	for i in range(_trips.size() - 1, -1, -1):
		if _trips[i].get("act") == act:
			var car: Variant = _trips[i].get("car")
			if car != null and is_instance_valid(car):
				(car as Node).queue_free()
			_trips.remove_at(i)
	var rec: Dictionary = _parked.get(id, {})
	if not rec.is_empty():
		if is_instance_valid(rec["car"]):
			(rec["car"] as Node).queue_free()
		_parked.erase(id)


func _car_budget() -> int:
	var used := _parked.size()
	for t in _trips:
		if str(t["mode"]) == "arrive":
			used += 1
	return MAX_CARS - used


func _occupied() -> Array:
	var out: Array = []
	for rec in _parked.values():
		var st: Dictionary = rec["stop"]
		out.append({"pos": st["pose_pos"], "yaw": st["pose_yaw"]})
	for t in _trips:
		var st2: Dictionary = t["stop"]
		out.append({"pos": st2["pose_pos"], "yaw": st2["pose_yaw"]})
	return out


# ---------------------------------------------------------------------------
#  Zu Fuss
# ---------------------------------------------------------------------------
## Gehweg-Punkte ab dem Strassenpunkt nahe "anchor", in Richtung dir (+1 / -1) ueber "length" Meter.
func _road_walk(anchor: Vector3, dir: float, length: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var hit := roads.nearest_edge_point(anchor)
	if hit.is_empty() or float(hit["dist"]) > 35.0:
		return out
	var eid := int(hit["edge"])
	var elen := float(roads.edges[eid]["length"])
	var d0 := float(hit["offset"])
	var n := int(length / 5.0)
	for i in range(n + 1):
		var d := d0 + dir * 5.0 * float(i)
		if d < 0.0 or d > elen:
			break
		out.append(roads.lane_point(eid, d) + roads.lane_right(eid, d) * SIDEWALK)
	return out


func _far_end(a: PackedVector3Array, b: PackedVector3Array) -> PackedVector3Array:
	if a.size() < 3:
		return b
	if b.size() < 3:
		return a
	return a if a[a.size() - 1].distance_to(focus) >= b[b.size() - 1].distance_to(focus) else b


func _away_dir(from: Vector3) -> Vector3:
	var away := from - focus
	away.y = 0.0
	if away.length_squared() < 1.0:
		return Vector3.RIGHT
	return away.normalized()


func _foot_arrival(act: LivingNPCActor, target: Vector3) -> bool:
	var pick := _far_end(_road_walk(target, 1.0, ARRIVE_WALK_LEN), _road_walk(target, -1.0, ARRIVE_WALK_LEN))
	var path := PackedVector3Array()
	if pick.size() >= 3:
		for i in range(pick.size() - 1, -1, -1):
			path.append(pick[i])
	else:
		path.append(target + _away_dir(target) * 40.0)
	path.append(target)
	act.global_position = path[0]
	act.start_walk(path, FOOT_SPEED, &"arrive")
	return true


func _foot_leave(act: LivingNPCActor) -> void:
	var p := act.global_position
	var pick := _far_end(_road_walk(p, 1.0, LEAVE_WALK_LEN), _road_walk(p, -1.0, LEAVE_WALK_LEN))
	var path := PackedVector3Array()
	if pick.size() >= 3:
		path = pick
	else:
		path.append(p + _away_dir(p) * 70.0)
	_start_walk(act, path, FOOT_SPEED, &"leave")


## Startet einen Fussweg; bei "leave" und "to_car" wird am Ende reagiert, sonst nicht.
func _start_walk(act: LivingNPCActor, path: PackedVector3Array, speed: float, mode: StringName) -> void:
	if mode == &"leave" or mode == &"to_car":
		act.walk_finished.connect(_on_walk_finished.bind(act), CONNECT_ONE_SHOT)
	act.start_walk(path, speed, mode)


func _on_walk_finished(mode: StringName, act: LivingNPCActor) -> void:
	if act == null or not is_instance_valid(act):
		return
	if mode == &"leave":
		release(act)
		act.queue_free()
	elif mode == &"to_car":
		_begin_enter(act)


# ---------------------------------------------------------------------------
#  Mit dem Auto: Anreise
# ---------------------------------------------------------------------------
func _try_car_arrival(act: LivingNPCActor, target: Vector3) -> bool:
	var info := car_of(act.npc_id)
	if info.is_empty() or _parked.has(act.npc_id) or _car_budget() <= 0:
		return false
	var stop := roads.place_stop(target, absi(hash(act.npc_id)) % 3, 0, _occupied())
	if stop.is_empty():
		return false
	var ids: Array = []
	for e in roads.edges:
		ids.append(int(e["id"]))
	ids.shuffle()
	var route: Dictionary = {}
	var tries := 0
	for eid in ids:
		tries += 1
		if tries > 30:
			break
		var elen := float(roads.edges[eid]["length"])
		if elen < 50.0:
			continue
		var sd := elen * _rng.randf_range(0.2, 0.7)
		var sp := roads.lane_point(eid, sd)
		var dt := sp.distance_to(target)
		if dt < 70.0 or dt > 300.0 or focus.distance_to(sp) < 50.0:
			continue
		var seq := roads.edge_sequence(eid, int(stop["edge"]))
		if seq.is_empty():
			continue
		if seq.size() == 1 and float(stop["dist"]) < sd + 10.0:
			continue
		var r := roads.build_route(sd, PackedVector3Array(), seq, stop)
		var total := float(r["total"])
		if total < 60.0 or total > 500.0:
			continue
		route = r
		break
	if route.is_empty():
		return false

	var car := _spawn_car(info)
	var p0 := GroupRoads.route_sample(route, 0.0)
	var p1 := GroupRoads.route_sample(route, 4.0)
	var yaw := atan2(-(p1.x - p0.x), -(p1.z - p0.z))
	car.place(p0, yaw, roads.ground_y(p0, p0.y, _ex(car)))
	_seat_driver(act, car)
	_trips.append({
		"mode": "arrive", "act": act, "car": car, "route": route, "stop": stop,
		"s": 0.0, "speed": 0.0, "yaw": yaw, "phase": "drive", "t": 0.0, "target": target,
	})
	return true


## Typisiertes Ausschluss-Array fuer Boden-Raycasts (das Auto selbst).
func _ex(car: GroupCar) -> Array[RID]:
	var a: Array[RID] = [car.get_rid()]
	return a


func _spawn_car(info: Dictionary) -> GroupCar:
	var car := GroupCar.new()
	add_child(car)
	car.setup(str(info["car"]), str(info.get("paint", "")))
	return car


func _seat_local_of(act: LivingNPCActor) -> Transform3D:
	var h := float(act.npc_def.get("model_height", 1.72))
	# Figur schaut +Z, das Auto vorwaerts -Z: einmal um PI drehen.
	return Transform3D(Basis(Vector3.UP, PI), GroupCar.seat_local(false, h))


func _seat_driver(act: LivingNPCActor, car: GroupCar) -> void:
	act.stop_walk()
	act.set_body_enabled(false)
	act.ctrl_active = true
	act.ctrl_pose = VrmRig.POSE_DRIVE
	act.reparent(car.chassis(), false)
	act.transform = _seat_local_of(act)


# ---------------------------------------------------------------------------
#  Mit dem Auto: Abreise
# ---------------------------------------------------------------------------
func _door_stand(car: GroupCar) -> Vector3:
	var w := car.to_global(GroupCar.door_local(false))
	return Vector3(w.x, roads.ground_y(w, car.global_position.y, _ex(car)), w.z)


func _try_car_departure(act: LivingNPCActor) -> bool:
	var rec: Dictionary = _parked.get(act.npc_id, {})
	if rec.is_empty() or not is_instance_valid(rec["car"]):
		_parked.erase(act.npc_id)
		return false
	_start_walk(act, PackedVector3Array([_door_stand(rec["car"] as GroupCar)]), 2.2, &"to_car")
	return true


func _begin_enter(act: LivingNPCActor) -> void:
	var rec: Dictionary = _parked.get(act.npc_id, {})
	if rec.is_empty() or not is_instance_valid(rec["car"]):
		_foot_leave(act)
		return
	var car := rec["car"] as GroupCar
	var stop: Dictionary = rec["stop"]
	var route := _plan_departure(stop)
	if route.is_empty():
		_foot_leave(act)
		return
	act.ctrl_active = true
	act.ctrl_pose = VrmRig.POSE_IDLE
	act.set_body_enabled(false)
	_parked.erase(act.npc_id)
	_trips.append({
		"mode": "depart", "act": act, "car": car, "route": route, "stop": stop,
		"s": 0.0, "speed": 0.0, "yaw": float(stop["pose_yaw"]), "phase": "enter", "t": 0.0,
		"from": act.global_position,
	})


## Route vom Parkplatz zu einer weit entfernten Strassenstelle (moeglichst weg vom Spieler).
func _plan_departure(stop: Dictionary) -> Dictionary:
	var ids: Array = []
	for e in roads.edges:
		ids.append(int(e["id"]))
	ids.shuffle()
	var pose: Vector3 = stop["pose_pos"]
	var lane: Vector3 = stop["lane_pos"]
	var prefix := PackedVector3Array([pose, pose.lerp(lane, 0.5), lane])
	var tries := 0
	for eid in ids:
		tries += 1
		if tries > 30:
			break
		var elen := float(roads.edges[eid]["length"])
		var dd := elen * 0.6
		var dp := roads.lane_point(eid, dd)
		if elen < 50.0 or focus.distance_to(dp) < 120.0:
			continue
		var seq := roads.edge_sequence(int(stop["edge"]), eid)
		if seq.size() < 2:
			continue
		var dest := {"edge": eid, "dist": dd, "lane_pos": dp, "pose_pos": dp, "pose_yaw": 0.0}
		var r := roads.build_route(float(stop["dist"]), prefix, seq, dest)
		var total := float(r["total"])
		if total < 100.0 or total > 600.0:
			continue
		return r
	return {}


# ---------------------------------------------------------------------------
#  Fahrt-Simulation
# ---------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	for i in range(_trips.size() - 1, -1, -1):
		if not _tick_trip(_trips[i], dt):
			_trips.remove_at(i)


func _tick_trip(t: Dictionary, dt: float) -> bool:
	var car: GroupCar = t["car"] as GroupCar
	var act: LivingNPCActor = t["act"] as LivingNPCActor
	if car == null or not is_instance_valid(car):
		return false
	if act == null or not is_instance_valid(act):
		car.queue_free()
		return false
	match str(t["phase"]):
		"drive":
			return _tick_drive(t, act, car, dt)
		"park":
			return _tick_park(t, act, car, dt)
		"exit":
			return _tick_exit(t, act, car, dt)
		"enter":
			return _tick_enter(t, act, car, dt)
	return false


func _tick_drive(t: Dictionary, act: LivingNPCActor, car: GroupCar, dt: float) -> bool:
	var route: Dictionary = t["route"]
	var total := float(route["total"])
	var s := float(t["s"])
	var speed := float(t["speed"])
	var yaw := float(t["yaw"])
	var tgt := GroupRoads.route_speed(route, s)
	if speed < tgt:
		speed = minf(tgt, speed + ACCEL * dt)
	else:
		speed = maxf(tgt, speed - BRAKE * 1.4 * dt)
	var step := maxf(speed, 0.0) * dt
	if tgt <= 0.01 and total - s < 1.2:
		step = maxf(step, 1.0 * dt)   # die letzten Zentimeter ankriechen
	s = minf(s + step, total)
	var p := GroupRoads.route_sample(route, s)
	var ahead := GroupRoads.route_sample(route, minf(s + 4.0, total))
	var v := ahead - p
	v.y = 0.0
	var target_yaw := yaw
	if v.length_squared() > 0.01:
		target_yaw = atan2(-v.x, -v.z)
	var prev_yaw := yaw
	yaw = lerp_angle(yaw, target_yaw, 1.0 - exp(-5.0 * dt))
	var yaw_rate := angle_difference(prev_yaw, yaw) / maxf(dt, 0.0001)
	car.place(p, yaw, roads.ground_y(p, p.y, _ex(car)))
	car.update_visual(speed > tgt + 0.5, yaw_rate, speed, dt)
	t["s"] = s
	t["speed"] = speed
	t["yaw"] = yaw

	if str(t["mode"]) == "depart":
		# Weit genug weg oder am Ende der Route: Auto und Fahrer verschwinden unbemerkt.
		if focus.distance_to(p) > 135.0 or (s >= total - 0.02 and speed < 0.6):
			_log("%s: Abfahrt beendet, frei bei %s" % [act.npc_id, str(p)])
			act.queue_free()
			car.queue_free()
			return false
	elif s >= total - 0.02 and speed < 0.6:
		t["phase"] = "park"
		t["t"] = 0.0
		_log("%s: Ziel erreicht, parkt bei %s" % [act.npc_id, str(car.global_position)])
	return true


func _tick_park(t: Dictionary, act: LivingNPCActor, car: GroupCar, dt: float) -> bool:
	t["t"] = float(t["t"]) + dt
	var stop: Dictionary = t["stop"]
	var yaw := lerp_angle(float(t["yaw"]), float(stop["pose_yaw"]), 1.0 - exp(-4.0 * dt))
	t["yaw"] = yaw
	car.place(car.global_position, yaw, car.global_position.y)
	car.update_visual(true, 0.0, 0.0, dt)
	if float(t["t"]) >= 1.0:
		t["phase"] = "exit"
		t["t"] = 0.0
		act.ctrl_pose = VrmRig.POSE_IDLE
	return true


func _seat_world(car: GroupCar, act: LivingNPCActor) -> Vector3:
	return (car.chassis().global_transform * _seat_local_of(act)).origin


func _tick_exit(t: Dictionary, act: LivingNPCActor, car: GroupCar, dt: float) -> bool:
	t["t"] = float(t["t"]) + dt / 0.9
	var u := minf(float(t["t"]), 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var pos := _seat_world(car, act).lerp(_door_stand(car), e)
	pos.y += sin(PI * u) * 0.25
	act.global_position = pos
	if u < 1.0:
		return true
	# Ausgestiegen: Figur geht zum Treffpunkt, das Auto bleibt geparkt.
	var target: Vector3 = t["target"]
	_log("%s ist ausgestiegen und geht zum Treffpunkt" % act.npc_id)
	act.reparent(get_parent(), true)
	act.ctrl_active = false
	act.ctrl_pose = VrmRig.POSE_IDLE
	act.set_body_enabled(true)
	act.rotation = Vector3.ZERO
	act.start_walk(PackedVector3Array([target]), FOOT_SPEED, &"arrive")
	_parked[act.npc_id] = {"car": car, "stop": t["stop"]}
	return false


func _tick_enter(t: Dictionary, act: LivingNPCActor, car: GroupCar, dt: float) -> bool:
	t["t"] = float(t["t"]) + dt / 0.9
	var u := minf(float(t["t"]), 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var from: Vector3 = t["from"]
	var pos := from.lerp(_seat_world(car, act), e)
	pos.y += sin(PI * u) * 0.25
	act.global_position = pos
	if u < 1.0:
		return true
	act.reparent(car.chassis(), false)
	act.transform = _seat_local_of(act)
	act.ctrl_pose = VrmRig.POSE_DRIVE
	_log("%s sitzt, fahrt beginnt" % act.npc_id)
	t["phase"] = "drive"
	t["s"] = 0.0
	t["speed"] = 0.0
	return true
