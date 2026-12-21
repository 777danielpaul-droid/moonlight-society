class_name GroupLife
extends Node
## Gruppenleben der normalen NPCs: Maedels (3-5) und Jungs (2-3) sind immer gemeinsam unterwegs.
##
## Eine Gruppe entscheidet als Einheit (Ziel = Absicht eines Mitglieds, das reihum "fuehrt"), geht zu Fuss oder faehrt
## im Konvoi (Maedels paarweise, Jungs je ein Auto, im Trio einer als Mitfahrer), parkt, steigt aus und steht im Kreis
## zusammen. Treffen sich zwei Gruppen am selben Ort, mischen sie sich ab und zu zu einem gemeinsamen Gespraechskreis.
##
## Der Zustand (Phase, Orte, Autos, Positionen der Mitglieder) wird IMMER simuliert; Actors und Auto-Knoten gibt es nur,
## solange der Spieler in der Naehe ist. Phasen: init, stay, walk, board, drive, away (unsichtbar unterwegs), sleep.

const WALK_SPEED := 1.35
const SPAWN_DIST := 115.0
const DESPAWN_DIST := 142.0
const MIN_DRIVE_DIST := 60.0      # naeher als das: zu Fuss
const FAR_WALK_DIST := 250.0      # ohne Strassen weiter als das: unsichtbar reisen
const HOLD_MIN := 45.0            # so lange bleibt eine Gruppe mindestens an einem Ort (Sekunden)
const HOLD_MAX := 110.0
const ACCEL := 3.6
const BRAKE := 6.0
const MINGLE_DIST := 34.0
const MINGLE_CHANCE := 0.012      # pro Sekunde, solange zwei Gruppen am selben Ort stehen
const MINGLE_MIN := 45.0
const MINGLE_MAX := 95.0
const MINGLE_COOLDOWN := 180.0

var director: WorldDirector
var roads := GroupRoads.new()
var groups: Array[Dictionary] = []

var _entries: Dictionary = {}     # npc_id -> Eintrag aus WorldDirector._citizens
var _owned: Dictionary = {}       # npc_id -> Gruppenindex
var _occupied: Array = []         # vergebene Parkplaetze [{pos, yaw, gid, k}]
var _time: float = 0.0
var _eval_t: float = 0.0
var _rng := RandomNumberGenerator.new()
var _roads_tried: bool = false

# Test-/Debug-Hilfen (Umgebungsvariablen), im normalen Spiel ohne Wirkung.
var _debug: bool = OS.get_environment("GL_DEBUG") == "1"
var _force: Array[String] = []
var _force_period: float = 60.0
var _force_i: int = 0
var _force_t: float = 0.0
var _dbg_t: float = 0.0
var _shot_dir: String = OS.get_environment("GL_SHOT_DIR")
var _shot_times: Array = []
var _teleport: Vector3 = Vector3.INF
var _teleport_done: bool = false
var _dbg_cam: Camera3D
var _dbg_cam_target: Vector3 = Vector3.ZERO


func setup() -> void:
	_rng.randomize()
	for e in director._citizens:
		_entries[str((e["def"] as Dictionary)["id"])] = e
	for gi in NPCGroups.GROUPS.size():
		var gd: Dictionary = NPCGroups.GROUPS[gi]
		var members: Array[String] = []
		for m in (gd["members"] as Array):
			if _entries.has(str(m)):
				members.append(str(m))
		if members.size() < 2:
			continue
		var g := {
			"idx": groups.size(), "id": str(gd["id"]), "label": str(gd["label"]), "def": gd,
			"members": members, "lead": 0, "phase": "init", "place_id": "", "place_label": "",
			"anchor": Vector3.ZERO, "indoors": false, "arrived_t": 0.0, "hold": 0.0,
			"spots": {}, "mem": {}, "cars": [], "mingle": {}, "mingle_cd": 0.0,
			"speaker": "", "talk_t": 0.0, "board_t": 0.0, "away_t": 0.0, "people_active": false,
		}
		for mid in members:
			g["mem"][mid] = {"mode": "gone", "pos": Vector3.ZERO, "yaw": 0.0, "target": Vector3.ZERO, "car": -1, "seat": 0, "detached": false}
			_owned[mid] = groups.size()
		for cd in (gd["cars"] as Array):
			if not members.has(str(cd["owner"])):
				continue
			var riders: Array[String] = []
			for r in (cd["riders"] as Array):
				if members.has(str(r)):
					riders.append(str(r))
			(g["cars"] as Array).append({
				"owner": str(cd["owner"]), "car": str(cd["car"]), "paint": str(cd["paint"]), "riders": riders,
				"node": null, "pos": Vector3.ZERO, "yaw": 0.0, "state": "parked", "route": {}, "s": 0.0, "speed": 0.0,
				"delay": 0.0, "edge": -1, "dist": 0.0, "prefix": PackedVector3Array(), "stop": {}, "abstract_t": 0.0, "yaw_rate": 0.0,
			})
		groups.append(g)
	var f := OS.get_environment("GL_FORCE_PLACES")
	if f != "":
		for p in f.split(","):
			_force.append(p.strip_edges())
		var per := OS.get_environment("GL_FORCE_PERIOD")
		_force_period = float(per) if per != "" else 60.0
	var sh := OS.get_environment("GL_SHOTS")
	if sh != "" and _shot_dir != "":
		for t in sh.split(","):
			_shot_times.append(float(t))
	var tp := OS.get_environment("GL_TELEPORT")
	if tp != "":
		var c := tp.split(",")
		if c.size() == 3:
			_teleport = Vector3(float(c[0]), float(c[1]), float(c[2]))
	if _debug:
		print("[GroupLife] %d Gruppen, %d NPCs" % [groups.size(), _owned.size()])


## Gehoert dieser NPC zu einer Gruppe (und wird daher von GroupLife statt vom WorldDirector gefuehrt)?
func owns(npc_id: String) -> bool:
	return _owned.has(npc_id)


func group_of(npc_id: String) -> Dictionary:
	if not _owned.has(npc_id):
		return {}
	return groups[int(_owned[npc_id])]


# ----------------------------------------------------------------------------------------------
#  Hauptschleife
# ----------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if groups.is_empty() or director == null:
		return
	var focus := director._get_focus_pos()
	if focus.y < -10.0:
		return
	if not roads.is_ready():
		_ensure_roads()
	_time += dt
	_debug_tick(dt)
	_eval_t -= dt
	var do_eval := _eval_t <= 0.0
	if do_eval:
		_eval_t = 1.0
	for g in groups:
		_tick_group(g, dt, do_eval)
	if do_eval:
		_try_mingles()
	_sync_visuals(focus)
	for g in groups:
		_apply_actors(g, dt, focus)


func _ensure_roads() -> void:
	if _roads_tried and Engine.get_physics_frames() % 120 != 0:
		return
	_roads_tried = true
	var net := {}
	var parent := director.get_parent()
	var tm: Node = parent.get_node_or_null("TrafficManager") if parent != null else null
	if tm != null and "edges" in tm and not (tm.get("edges") as Array).is_empty():
		net = {"plazas": tm.get("plazas"), "edges": tm.get("edges")}
	elif director.city_builder != null:
		net = director.city_builder.get_traffic_network()
	roads.setup(net, director.get_world_3d())
	if _debug:
		print("[GroupLife] Strassennetz: %d Kanten" % roads.edges.size())


func _tick_group(g: Dictionary, dt: float, do_eval: bool) -> void:
	var phase: String = g["phase"]
	_update_detached(g)
	_tick_members(g, dt)
	match phase:
		"init":
			if _citizens_ready(g) and (roads.is_ready() or _roads_tried):
				_arrive_instant(g, str(_desired(g)["place_id"]))
		"stay", "walk":
			if phase == "walk" and _all_standing(g):
				g["phase"] = "stay"
				g["arrived_t"] = _time
				g["hold"] = _new_hold()
			_tick_talk(g, dt)
			_tick_stroll(g, dt)
			if do_eval:
				_refresh_schedules(g, _desired(g))
				_check_mingle_end(g)
				var d := _desired(g)
				if bool(d.get("hidden", false)):
					_go_to_sleep(g)
				elif str(d["place_id"]) != str(g["place_id"]) and _time - float(g["arrived_t"]) >= float(g["hold"]) \
						and str(g["phase"]) == "stay":
					_start_trip(g, str(d["place_id"]))
		"board":
			_tick_board(g, dt)
		"drive":
			_tick_drive(g, dt)
		"away":
			g["away_t"] = float(g["away_t"]) - dt
			if float(g["away_t"]) <= 0.0:
				_arrive_instant(g, str(g["place_id"]))
		"sleep":
			if do_eval and not bool(_desired(g).get("hidden", false)):
				_arrive_instant(g, str(_desired(g)["place_id"]))


func _new_hold() -> float:
	var h := OS.get_environment("GL_HOLD")   # nur zum Testen: feste Haltezeit in Sekunden
	return float(h) if h != "" else _rng.randf_range(HOLD_MIN, HOLD_MAX)


func _citizens_ready(g: Dictionary) -> bool:
	for id in g["members"]:
		if not _entries.has(id):
			return false
	return true


## Was die Gruppe gerade will: {place_id, place_label, indoors, activity, hidden, lead_id}. Einmal pro Physik-Frame berechnet.
## Ort = Absicht des ersten WACHEN Mitglieds ab dem aktuellen "Anfuehrer" (der reihum wechselt). Schlaeft die Mehrheit,
## schlaeft die ganze Gruppe.
func _desired(g: Dictionary) -> Dictionary:
	var frame := Engine.get_physics_frames()
	if int(g.get("dframe", -1)) == frame:
		return g["dcache"]
	var d := _compute_desired(g)
	g["dframe"] = frame
	g["dcache"] = d
	return d


func _compute_desired(g: Dictionary) -> Dictionary:
	var members: Array = g["members"]
	var n := members.size()
	if not _force.is_empty():
		var pid := _force[_force_i % _force.size()]
		var pinfo: Dictionary = NPCDatabase.PLACES.get(pid, NPCDatabase.PLACES["marktplatz"])
		return {"place_id": pid, "place_label": str(pinfo["label"]), "indoors": bool(pinfo["indoors"]), "activity": "Gruppentest", "hidden": false, "lead_id": str(members[0])}
	var hidden_n := 0
	var awake: Dictionary = {}
	var start := int(g["lead"]) % n
	for i in n:
		var id := str(members[(start + i) % n])
		var e: Dictionary = _entries[id]
		var sch: Dictionary = director._compute_schedule(e["def"], int(e["idx"]))
		if bool(sch.get("hidden", false)):
			hidden_n += 1
		elif awake.is_empty():
			awake = sch.duplicate()
			awake["lead_id"] = id
	if awake.is_empty() or hidden_n * 2 > n:
		var pid2 := str(g["place_id"]) if str(g["place_id"]) != "" else "marktplatz"
		return {"place_id": pid2, "place_label": str(g["place_label"]), "indoors": bool(g["indoors"]), "activity": "schlaeft", "hidden": true, "lead_id": str(members[start])}
	awake["hidden"] = false
	return awake


func _debug_tick(dt: float) -> void:
	if not _force.is_empty():
		_force_t += dt
		if _force_t >= _force_period:
			_force_t = 0.0
			_force_i += 1
	if _teleport != Vector3.INF and not _teleport_done and _time > 1.5:
		_teleport_done = true
		var scene := get_tree().current_scene
		if OS.get_environment("GL_DRIVE") == "1" and scene != null and scene.has_method("_enter_driving"):
			scene.call("_enter_driving")
		if director.player_car != null:
			var yaw_s := OS.get_environment("GL_TELEPORT_YAW")
			director.player_car.reset_to_pose(_teleport, float(yaw_s) if yaw_s != "" else 0.0)
			director.player_car.controls_enabled = false
		var cam_s := OS.get_environment("GL_CAM")
		if cam_s != "":
			var c := cam_s.split(",")
			if c.size() == 6:
				_dbg_cam = Camera3D.new()
				_dbg_cam.fov = 55.0
				director.add_child(_dbg_cam)
				_dbg_cam.global_position = Vector3(float(c[0]), float(c[1]), float(c[2]))
				_dbg_cam_target = Vector3(float(c[3]), float(c[4]), float(c[5]))
				_dbg_cam.current = true
	if _dbg_cam != null:
		_dbg_cam.look_at(_dbg_cam_target)
		if OS.get_environment("GL_CAM_FOLLOW") == "1":
			var ccs := OS.get_environment("GL_CAM").split(",")
			var gsel := OS.get_environment("GL_CAM_GROUP")
			var fg: Dictionary = groups[clampi(int(gsel) if gsel != "" else 0, 0, groups.size() - 1)]
			_dbg_cam_target = _rep_pos(fg) + Vector3(0.0, 0.9, 0.0)
			_dbg_cam.global_position = _rep_pos(fg) + Vector3(float(ccs[0]), float(ccs[1]), float(ccs[2]))
	if not _shot_times.is_empty() and _time >= float(_shot_times[0]):
		_shot_times.pop_front()
		var img := get_viewport().get_texture().get_image()
		var path := "%s/gl_%03d.png" % [_shot_dir, int(_time)]
		img.save_png(path)
		print("[GroupLife] Screenshot ", path)
	if _debug:
		_dbg_t -= dt
		if _dbg_t <= 0.0:
			_dbg_t = 5.0
			for g in groups:
				if _time < 8.0:
					print("[GroupLife]   Anker %s = %s, Autos: %s" % [str(g["id"]), str(g["anchor"]), str((g["cars"] as Array).map(func(c): return (c["pos"] as Vector3).snappedf(0.1)))])
				var cs := ""
				for c in g["cars"]:
					cs += " %s:%s" % [str(c["owner"]).substr(0, 4), str(c["state"])]
				print("[GroupLife] t=%.0f %-16s %-6s %-16s lead=%s cars:%s mingle=%s" % [_time, str(g["id"]), str(g["phase"]), str(g["place_id"]), str(g["members"][int(g["lead"]) % (g["members"] as Array).size()]).substr(0, 5), cs, str((g["mingle"] as Dictionary).get("with", "-"))])


# ----------------------------------------------------------------------------------------------
#  Orte, Stehplaetze, Ankunft
# ----------------------------------------------------------------------------------------------

func _place_info(place_id: String, g: Dictionary) -> Dictionary:
	var pid := place_id if NPCDatabase.PLACES.has(place_id) else "marktplatz"
	var pinfo: Dictionary = NPCDatabase.PLACES[pid]
	var indoors := bool(pinfo["indoors"])
	var venues: WalkableVenues = director.city_builder.walkable_venues if director.city_builder != null else null
	var pos: Vector3 = NPCDatabase._spot_for(pid, pinfo, indoors, venues, int(g["idx"]))
	# Gruppen am selben Ort stehen etwas auseinander (jede in ihrer Ecke).
	var a := float(int(g["idx"])) * 1.26 + 0.4
	var spread := 2.6 if indoors else 6.0
	pos += Vector3(cos(a), 0.0, sin(a)) * spread
	return {"place_id": pid, "label": str(pinfo["label"]), "pos": pos, "indoors": indoors}


func _set_place(g: Dictionary, info: Dictionary) -> void:
	g["place_id"] = info["place_id"]
	g["place_label"] = info["label"]
	g["anchor"] = info["pos"]
	g["home"] = info["pos"]
	g["indoors"] = info["indoors"]
	g["stroll_t"] = _rng.randf_range(15.0, 35.0)
	_set_spots(g, info["pos"])


## Stehkreis der Gruppe um "center" neu berechnen.
func _set_spots(g: Dictionary, center: Vector3) -> void:
	var members: Array = _active_members(g)
	var spots := NPCGroups.ring_spots(center, members.size(), NPCGroups.ring_radius(members.size(), bool(g["indoors"])), float(int(g["idx"])) * 0.7)
	var sp := {}
	for i in members.size():
		sp[members[i]] = spots[i]
	g["spots"] = sp


## Kleiner gemeinsamer Spaziergang im Freien: die Gruppe verlagert ihren Kreis ein paar Meter und geht geschlossen hin.
func _tick_stroll(g: Dictionary, dt: float) -> void:
	if bool(g["indoors"]) or not (g["mingle"] as Dictionary).is_empty() or str(g["phase"]) != "stay":
		return
	g["stroll_t"] = float(g.get("stroll_t", 20.0)) - dt
	if float(g["stroll_t"]) > 0.0:
		return
	g["stroll_t"] = _rng.randf_range(18.0, 40.0)
	var home: Vector3 = g["home"]
	var cur: Vector3 = g["anchor"]
	var a := _rng.randf() * TAU
	var target := home + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(0.0, 10.0)
	if Vector2(cur.x - target.x, cur.z - target.z).length() < 3.0:
		target = home
	g["anchor"] = target
	_set_spots(g, target)
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		if str(m["mode"]) != "gone" and not bool(m["detached"]):
			m["target"] = _spot_of(g, id)
			m["mode"] = "walk"


func _active_members(g: Dictionary) -> Array:
	var out: Array = []
	for id in g["members"]:
		out.append(id)
	return out


func _spot_of(g: Dictionary, id: String) -> Vector3:
	return (g["spots"] as Dictionary).get(id, g["anchor"])


## Gruppe steht sofort an "place_id" (Spielstart, Aufwachen, Ende einer unsichtbaren Reise).
func _arrive_instant(g: Dictionary, place_id: String) -> void:
	_end_mingle(g, false)
	var info := _place_info(place_id, g)
	_set_place(g, info)
	var center: Vector3 = g["anchor"]
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		var spot := _spot_of(g, id)
		m["pos"] = spot
		m["target"] = spot
		m["mode"] = "stand"
		m["car"] = -1
		m["yaw"] = atan2(center.x - spot.x, center.z - spot.z)
	var cars: Array = g["cars"]
	for k in cars.size():
		_release_car_node(cars[k], false)
		_park_new(g, k, center)
	g["phase"] = "stay"
	g["arrived_t"] = _time
	g["hold"] = _new_hold()
	g["lead"] = int(g["lead"]) + 1
	_refresh_schedules(g, _desired(g))
	if _debug:
		print("[GroupLife] %s steht jetzt am Ort %s" % [str(g["id"]), place_id])


func _go_to_sleep(g: Dictionary) -> void:
	_end_mingle(g, false)
	g["phase"] = "sleep"
	for id in g["members"]:
		(g["mem"][id] as Dictionary)["mode"] = "gone"
	_refresh_schedules(g, _desired(g))


## Parkt Auto k neu in der Naehe von "center" (Teleport, ohne Fahrt).
func _park_new(g: Dictionary, k: int, center: Vector3) -> void:
	var car: Dictionary = (g["cars"] as Array)[k]
	_free_occ(str(g["id"]), k)
	var stop := {}
	if roads.is_ready():
		var excl: Array[RID] = []
		var node := car["node"] as GroupCar
		if node != null and is_instance_valid(node):
			excl.append(node.get_rid())
		stop = roads.place_stop(center, k, int(g["idx"]), _occupied, excl)
	if stop.is_empty():
		var a := float(k) * 1.9 + float(int(g["idx"])) * 0.8
		car["pos"] = center + Vector3(cos(a), 0.0, sin(a)) * (7.0 + 3.0 * float(k))
		car["yaw"] = a
		car["edge"] = -1
		car["prefix"] = PackedVector3Array()
	else:
		_apply_stop(car, stop)
	car["state"] = "parked"
	car["route"] = {}
	car["speed"] = 0.0
	_add_occ(str(g["id"]), k, car["pos"], float(car["yaw"]))
	var node2 := car["node"] as GroupCar
	if node2 != null and is_instance_valid(node2):
		node2.place(car["pos"], float(car["yaw"]), roads.ground_y(car["pos"], (car["pos"] as Vector3).y))


func _apply_stop(car: Dictionary, stop: Dictionary) -> void:
	var pose: Vector3 = stop["pose_pos"]
	var lane_p: Vector3 = stop["lane_pos"]
	car["pos"] = pose
	car["yaw"] = float(stop["pose_yaw"])
	car["edge"] = int(stop["edge"])
	car["dist"] = float(stop["dist"])
	car["prefix"] = PackedVector3Array([pose, pose.lerp(lane_p, 0.5), lane_p])


func _add_occ(gid: String, k: int, pos: Vector3, yaw: float) -> void:
	_free_occ(gid, k)
	_occupied.append({"pos": pos, "yaw": yaw, "gid": gid, "k": k})


func _free_occ(gid: String, k: int) -> void:
	for i in range(_occupied.size() - 1, -1, -1):
		var o: Dictionary = _occupied[i]
		if str(o["gid"]) == gid and int(o["k"]) == k:
			_occupied.remove_at(i)


# ----------------------------------------------------------------------------------------------
#  Fahrt: zu Fuss, Einsteigen, Fahren, Aussteigen
# ----------------------------------------------------------------------------------------------

func _start_trip(g: Dictionary, place_id: String) -> void:
	var info := _place_info(place_id, g)
	var new_anchor: Vector3 = info["pos"]
	var old_anchor: Vector3 = g["anchor"]
	var dist := Vector2(new_anchor.x - old_anchor.x, new_anchor.z - old_anchor.z).length()
	_end_mingle(g, true)
	var cars: Array = g["cars"]
	var can_drive := roads.is_ready() and not cars.is_empty() and dist >= MIN_DRIVE_DIST
	if can_drive:
		var stops: Array = []
		var reserved: Array = []
		for k in cars.size():
			var excl: Array[RID] = []
			var node := (cars[k] as Dictionary)["node"] as GroupCar
			if node != null and is_instance_valid(node):
				excl.append(node.get_rid())
			var stop := roads.place_stop(new_anchor, k, int(g["idx"]), _occupied + reserved, excl)
			if stop.is_empty():
				can_drive = false
				break
			stops.append(stop)
			reserved.append({"pos": stop["pose_pos"], "yaw": stop["pose_yaw"], "gid": "_r", "k": k})
		if can_drive:
			_set_place(g, info)
			for k in cars.size():
				_plan_car(g, k, stops[k] as Dictionary)
			_begin_boarding(g)
			return
	# Kein Auto-Weg: nah = zu Fuss, weit = unsichtbar reisen.
	_set_place(g, info)
	if dist > FAR_WALK_DIST:
		g["phase"] = "away"
		g["away_t"] = clampf(dist / 9.0, 10.0, 240.0)
		for id in g["members"]:
			(g["mem"][id] as Dictionary)["mode"] = "gone"
		_refresh_schedules(g, {"place_id": place_id, "hidden": true, "activity": "ist unterwegs"})
		return
	g["phase"] = "walk"
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		m["target"] = _spot_of(g, id)
		m["mode"] = "walk"
	if _debug:
		print("[GroupLife] %s geht zu Fuss nach %s (%.0f m)" % [str(g["id"]), place_id, dist])


func _plan_car(g: Dictionary, k: int, stop: Dictionary) -> void:
	var car: Dictionary = (g["cars"] as Array)[k]
	car["stop"] = stop
	car["route"] = {}
	car["s"] = 0.0
	car["speed"] = 0.0
	car["delay"] = 0.0
	var from_e := int(car["edge"])
	var dist := Vector2((car["pos"] as Vector3).x - (stop["pose_pos"] as Vector3).x, (car["pos"] as Vector3).z - (stop["pose_pos"] as Vector3).z).length()
	car["abstract_t"] = maxf(6.0, dist / 9.0)
	if from_e < 0:
		return
	var seq := roads.edge_sequence(from_e, int(stop["edge"]))
	if seq.size() == 1 and float(stop["dist"]) <= float(car["dist"]) + 6.0:
		seq = roads.edge_sequence_loop(from_e, int(stop["edge"]))
	if seq.is_empty():
		return
	car["route"] = roads.build_route(float(car["dist"]), car["prefix"], seq, stop)
	if _debug:
		print("[GroupLife] %s Auto %d: Route %.0f m ueber %d Kanten" % [str(g["id"]), k, float((car["route"] as Dictionary)["total"]), seq.size()])


func _begin_boarding(g: Dictionary) -> void:
	g["phase"] = "board"
	g["board_t"] = 0.0
	var cars: Array = g["cars"]
	for k in cars.size():
		var car: Dictionary = cars[k]
		var riders: Array = car["riders"]
		for j in riders.size():
			var m: Dictionary = g["mem"][riders[j]]
			m["car"] = k
			m["seat"] = j
			m["target"] = _door_world(car, j > 0)
			m["mode"] = "walk" if not bool(m["detached"]) else "gone"
	if _debug:
		print("[GroupLife] %s steigt ein -> %s" % [str(g["id"]), str(g["place_id"])])


func _tick_board(g: Dictionary, dt: float) -> void:
	g["board_t"] = float(g["board_t"]) + dt
	# Tuerposition folgt dem (stehenden) Auto; fertig, wenn alle am Auto sind (oder nach Zeitlimit).
	var all_there := true
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		if int(m["car"]) >= 0 and str(m["mode"]) == "walk":
			all_there = false
	if all_there or float(g["board_t"]) > 45.0:
		var cars: Array = g["cars"]
		for k in cars.size():
			var car: Dictionary = cars[k]
			car["state"] = "driving"
			car["delay"] = 1.0 + 1.7 * float(k)
			_free_occ(str(g["id"]), k)
			for j in (car["riders"] as Array).size():
				(g["mem"][(car["riders"] as Array)[j]] as Dictionary)["mode"] = "seated"
		g["phase"] = "drive"
		g["drive_t"] = 0.0
		if _debug:
			print("[GroupLife] %s faehrt los" % str(g["id"]))


func _tick_drive(g: Dictionary, dt: float) -> void:
	g["drive_t"] = float(g.get("drive_t", 0.0)) + dt
	var all_parked := true
	for k in (g["cars"] as Array).size():
		var car: Dictionary = (g["cars"] as Array)[k]
		if str(car["state"]) == "driving":
			_drive_car(g, k, car, dt)
		if str(car["state"]) != "parked":
			all_parked = false
	if all_parked:
		g["phase"] = "walk"   # alle ausgestiegen; sobald alle stehen -> "stay"
		g["lead"] = int(g["lead"]) + 1
		if _debug:
			print("[GroupLife] %s angekommen: %s" % [str(g["id"]), str(g["place_id"])])


func _drive_car(g: Dictionary, k: int, car: Dictionary, dt: float) -> void:
	if float(car["delay"]) > 0.0:
		car["delay"] = float(car["delay"]) - dt
		return
	var route: Dictionary = car["route"]
	if route.is_empty():
		# Keine Route (z. B. Auto ohne Strassenanschluss): nach einer Weile am Ziel erscheinen.
		car["abstract_t"] = float(car["abstract_t"]) - dt
		if float(car["abstract_t"]) <= 0.0:
			_car_arrive(g, k, car)
		return
	var total := float(route["total"])
	var tgt := GroupRoads.route_speed(route, float(car["s"]))
	var spd := float(car["speed"])
	if spd < tgt:
		spd = minf(tgt, spd + ACCEL * dt)
	else:
		spd = maxf(tgt, spd - BRAKE * 1.4 * dt)
	var step := maxf(spd, 0.0) * dt
	if tgt <= 0.01 and total - float(car["s"]) < 1.2:
		step = maxf(step, 1.0 * dt)
	var s := minf(float(car["s"]) + step, total)
	var p := GroupRoads.route_sample(route, s)
	var ahead := GroupRoads.route_sample(route, minf(s + 4.0, total))
	var v := ahead - p
	v.y = 0.0
	var yaw := float(car["yaw"])
	var target_yaw := yaw
	if v.length_squared() > 0.01:
		target_yaw = atan2(-v.x, -v.z)
	var prev_yaw := yaw
	yaw = lerp_angle(yaw, target_yaw, 1.0 - exp(-5.0 * dt))
	car["yaw_rate"] = angle_difference(prev_yaw, yaw) / maxf(dt, 0.0001)
	car["yaw"] = yaw
	car["pos"] = p
	car["s"] = s
	car["speed"] = spd
	if s >= total - 0.02 and spd < 0.6:
		_car_arrive(g, k, car)


func _car_arrive(g: Dictionary, k: int, car: Dictionary) -> void:
	var stop: Dictionary = car["stop"]
	_apply_stop(car, stop)
	car["state"] = "parked"
	car["speed"] = 0.0
	car["route"] = {}
	_add_occ(str(g["id"]), k, car["pos"], float(car["yaw"]))
	var node := car["node"] as GroupCar
	if node != null and is_instance_valid(node):
		node.place(car["pos"], float(car["yaw"]), roads.ground_y(car["pos"], (car["pos"] as Vector3).y, [node.get_rid()]))
		node.update_visual(true, 0.0, 0.0, 0.016)
	var riders: Array = car["riders"]
	for j in riders.size():
		var m: Dictionary = g["mem"][riders[j]]
		if bool(m["detached"]):
			continue
		m["pos"] = _door_world(car, j > 0)
		m["target"] = _spot_of(g, str(riders[j]))
		m["mode"] = "walk"
		m["car"] = -1


func _door_world(car: Dictionary, passenger: bool) -> Vector3:
	return (car["pos"] as Vector3) + Basis(Vector3.UP, float(car["yaw"])) * GroupCar.door_local(passenger)


# ----------------------------------------------------------------------------------------------
#  Mitglieder: Laufen, Reden, Moderation
# ----------------------------------------------------------------------------------------------

func _all_standing(g: Dictionary) -> bool:
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		if str(m["mode"]) == "walk":
			return false
	return true


func _tick_members(g: Dictionary, dt: float) -> void:
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		if str(m["mode"]) != "walk":
			continue
		var pos: Vector3 = m["pos"]
		var tgt: Vector3 = m["target"]
		# Beim Einsteigen steht das Auto still: Tuer neu berechnen (Auto kann kurz vorher noch gerollt sein).
		if str(g["phase"]) == "board" and int(m["car"]) >= 0:
			var car: Dictionary = (g["cars"] as Array)[int(m["car"])]
			tgt = _door_world(car, int(m["seat"]) > 0)
			m["target"] = tgt
		var to := tgt - pos
		to.y = 0.0
		var d := to.length()
		if d < 0.15:
			m["pos"] = tgt
			m["mode"] = "stand"
			continue
		var stepd := minf(WALK_SPEED * dt, d)
		pos += to / d * stepd
		pos.y = lerpf(pos.y, tgt.y, clampf(stepd / maxf(d, 0.01), 0.0, 1.0))
		m["pos"] = pos
		m["yaw"] = atan2(to.x, to.z)


func _tick_talk(g: Dictionary, dt: float) -> void:
	g["talk_t"] = float(g["talk_t"]) - dt
	if float(g["talk_t"]) > 0.0:
		return
	g["talk_t"] = _rng.randf_range(2.5, 6.0)
	var standing: Array[String] = []
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		if str(m["mode"]) == "stand" and not bool(m["detached"]):
			standing.append(id)
	g["speaker"] = "" if standing.is_empty() or _rng.randf() < 0.15 else standing[_rng.randi_range(0, standing.size() - 1)]


func _update_detached(g: Dictionary) -> void:
	var host := str(director.active_encounter.get("npc_id", "")) if not director.active_encounter.is_empty() else ""
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		var is_host: bool = (id == host)
		if is_host and not bool(m["detached"]):
			m["detached"] = true
			if str(m["mode"]) == "seated":
				m["mode"] = "gone"
			var act := (_entries[id] as Dictionary)["actor"] as LivingNPCActor
			if act != null and is_instance_valid(act):
				act.ctrl_active = false
				act.set_body_enabled(true)
				act.set_tag_visible(true)
		elif not is_host and bool(m["detached"]):
			m["detached"] = false
			if str(g["phase"]) == "stay" or str(g["phase"]) == "walk":
				m["pos"] = _spot_of(g, id)
				m["target"] = m["pos"]
				m["mode"] = "stand"
			else:
				m["mode"] = "gone"
	# Wer nach einer Fahrt/Ereignis noch "gone" ist, steht beim naechsten Halt wieder im Kreis.
	if (str(g["phase"]) == "stay" or str(g["phase"]) == "walk"):
		for id in g["members"]:
			var m2: Dictionary = g["mem"][id]
			if str(m2["mode"]) == "gone" and not bool(m2["detached"]):
				m2["pos"] = _spot_of(g, id)
				m2["target"] = m2["pos"]
				m2["mode"] = "stand"


func _refresh_schedules(g: Dictionary, d: Dictionary) -> void:
	var members: Array = g["members"]
	var lead_id := str(d.get("lead_id", members[int(g["lead"]) % members.size()]))
	var lead_name := str(((_entries[lead_id] as Dictionary)["def"] as Dictionary)["name"]).split(" ")[0]
	var phase := str(g["phase"])
	var hidden := phase == "sleep" or phase == "away"
	for id in members:
		var m: Dictionary = g["mem"][id]
		var act_text := str(d.get("activity", "haengt mit der Clique rum"))
		if id != lead_id and phase == "stay":
			act_text = "haengt mit %s und der Clique rum" % lead_name
		elif phase == "board":
			act_text = "steigt mit der Clique ins Auto"
		elif phase == "drive":
			act_text = "faehrt mit der Clique nach %s" % str(g["place_label"])
		var e: Dictionary = _entries[id]
		e["schedule"] = {
			"place_id": str(g["place_id"]), "place_label": str(g["place_label"]),
			"pos": m["pos"], "indoors": bool(g["indoors"]), "activity": act_text, "hidden": hidden,
		}


# ----------------------------------------------------------------------------------------------
#  Zufallstreffen zwischen Gruppen
# ----------------------------------------------------------------------------------------------

func _try_mingles() -> void:
	for i in groups.size():
		for j in range(i + 1, groups.size()):
			var a: Dictionary = groups[i]
			var b: Dictionary = groups[j]
			if str(a["phase"]) != "stay" or str(b["phase"]) != "stay":
				continue
			if not (a["mingle"] as Dictionary).is_empty() or not (b["mingle"] as Dictionary).is_empty():
				continue
			if _time < float(a["mingle_cd"]) or _time < float(b["mingle_cd"]):
				continue
			if _time - float(a["arrived_t"]) < 8.0 or _time - float(b["arrived_t"]) < 8.0:
				continue
			var pa: Vector3 = a["anchor"]
			var pb: Vector3 = b["anchor"]
			var close := Vector2(pa.x - pb.x, pa.z - pb.z).length()
			if close > MINGLE_DIST or (str(a["place_id"]) != str(b["place_id"]) and close > 22.0):
				continue
			var chance := 1.0 if OS.get_environment("GL_MINGLE_NOW") == "1" else MINGLE_CHANCE
			if _rng.randf() < chance:
				_start_mingle(a, b)


func _start_mingle(a: Dictionary, b: Dictionary) -> void:
	var center: Vector3 = ((a["anchor"] as Vector3) + (b["anchor"] as Vector3)) * 0.5
	var order: Array[String] = []
	var ma: Array = a["members"]
	var mb: Array = b["members"]
	var n := maxi(ma.size(), mb.size())
	for i in n:
		if i < ma.size():
			order.append(str(ma[i]))
		if i < mb.size():
			order.append(str(mb[i]))
	var spots := NPCGroups.ring_spots(center, order.size(), NPCGroups.ring_radius(order.size(), bool(a["indoors"])) + 0.15, _rng.randf() * TAU)
	var until := _time + _rng.randf_range(MINGLE_MIN, MINGLE_MAX)
	for i in order.size():
		var gi := int(_owned[order[i]])
		var m: Dictionary = (groups[gi]["mem"] as Dictionary)[order[i]]
		if bool(m["detached"]):
			continue
		m["target"] = spots[i]
		m["mode"] = "walk"
	a["mingle"] = {"with": int(b["idx"]), "until": until, "center": center}
	b["mingle"] = {"with": int(a["idx"]), "until": until, "center": center}
	if _debug:
		print("[GroupLife] %s und %s treffen sich am Ort %s und quatschen" % [str(a["id"]), str(b["id"]), str(a["place_id"])])


func _check_mingle_end(g: Dictionary) -> void:
	var mg: Dictionary = g["mingle"]
	if mg.is_empty():
		return
	var other: Dictionary = groups[int(mg["with"])]
	var om: Dictionary = other["mingle"]
	if _time >= float(mg["until"]) or str(other["phase"]) != "stay" or om.is_empty() or int(om["with"]) != int(g["idx"]):
		_end_mingle(g, true)


## Beendet einen Gespraechskreis; "walk_back": Mitglieder gehen zurueck in ihren eigenen Kreis.
func _end_mingle(g: Dictionary, walk_back: bool) -> void:
	var mg: Dictionary = g["mingle"]
	if mg.is_empty():
		return
	var other: Dictionary = groups[int(mg["with"])]
	for grp in [g, other]:
		(grp as Dictionary)["mingle"] = {}
		(grp as Dictionary)["mingle_cd"] = _time + MINGLE_COOLDOWN
		if walk_back and str((grp as Dictionary)["phase"]) == "stay":
			for id in (grp as Dictionary)["members"]:
				var m: Dictionary = (grp as Dictionary)["mem"][id]
				if str(m["mode"]) != "gone" and not bool(m["detached"]):
					m["target"] = _spot_of(grp as Dictionary, id)
					m["mode"] = "walk"


# ----------------------------------------------------------------------------------------------
#  Darstellung: Auto-Knoten und Actors nur in der Naehe des Spielers
# ----------------------------------------------------------------------------------------------

func _sync_visuals(focus: Vector3) -> void:
	for g in groups:
		# Autos einzeln nach Entfernung.
		for k in (g["cars"] as Array).size():
			var car: Dictionary = (g["cars"] as Array)[k]
			var node := car["node"] as GroupCar
			var has_node := node != null and is_instance_valid(node)
			var d := focus.distance_to(car["pos"])
			if not has_node and d <= SPAWN_DIST and str(g["phase"]) != "init":
				_spawn_car(g, car)
			elif has_node and d > DESPAWN_DIST:
				node.queue_free()
				car["node"] = null
		# Personen als Gruppe.
		var phase := str(g["phase"])
		var hidden := phase == "init" or phase == "sleep" or phase == "away"
		var rep := _rep_pos(g)
		var active := bool(g["people_active"])
		var want := (not hidden) and focus.distance_to(rep) <= (DESPAWN_DIST if active else SPAWN_DIST)
		if want and not active:
			_spawn_actors(g)
		elif not want and active:
			_despawn_actors(g)
		g["people_active"] = want


func _rep_pos(g: Dictionary) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		if str(m["mode"]) != "gone":
			sum += m["pos"]
			n += 1
	return sum / float(n) if n > 0 else (g["anchor"] as Vector3)


func _spawn_car(g: Dictionary, car: Dictionary) -> void:
	var node := GroupCar.new()
	node.setup(str(car["car"]), str(car["paint"]))
	director.add_child(node)
	var gy := roads.ground_y(car["pos"], (car["pos"] as Vector3).y, [node.get_rid()])
	node.place(car["pos"], float(car["yaw"]), gy)
	car["node"] = node


func _spawn_actors(g: Dictionary) -> void:
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		var e: Dictionary = _entries[id]
		if bool(m["detached"]) or str(m["mode"]) == "gone":
			continue
		var act := e["actor"] as LivingNPCActor
		if act == null or not is_instance_valid(act):
			act = LivingNPCActor.new()
			act.name = "Citizen_" + str(id)
			director.add_child(act)
			act.setup(e["def"], m["pos"], false, str((e["schedule"] as Dictionary).get("activity", "")))
			e["actor"] = act
		act.ctrl_active = true
		act.global_position = m["pos"]


func _despawn_actors(g: Dictionary) -> void:
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		if bool(m["detached"]):
			continue
		var e: Dictionary = _entries[id]
		var act := e["actor"] as LivingNPCActor
		if act != null and is_instance_valid(act):
			act.queue_free()
		e["actor"] = null


func _release_car_node(car: Dictionary, _keep: bool) -> void:
	# Beim Umparken (Teleport) bleibt der Knoten bestehen und wird in _park_new verschoben.
	pass


func _height_of(id: String) -> float:
	return float(((_entries[id] as Dictionary)["def"] as Dictionary).get("model_height", 1.72))


func _apply_actors(g: Dictionary, dt: float, focus: Vector3) -> void:
	# Autos: Knoten dem Zustand nachfuehren.
	for k in (g["cars"] as Array).size():
		var car: Dictionary = (g["cars"] as Array)[k]
		var node := car["node"] as GroupCar
		if node == null or not is_instance_valid(node):
			continue
		if str(car["state"]) == "driving" and float(car["delay"]) <= 0.0 and not (car["route"] as Dictionary).is_empty():
			var gy := roads.ground_y(car["pos"], (car["pos"] as Vector3).y, [node.get_rid()])
			node.place(car["pos"], float(car["yaw"]), gy)
			node.update_visual(float(car["speed"]) > 0.5 and float(car["speed"]) < 4.0, float(car["yaw_rate"]), float(car["speed"]), dt)
	if not bool(g["people_active"]):
		return
	var center: Vector3 = g["anchor"]
	var mg: Dictionary = g["mingle"]
	if not mg.is_empty():
		center = mg["center"]
	var speaker := str(g["speaker"])
	var speaker_pos := Vector3.INF
	if speaker != "" and (g["mem"] as Dictionary).has(speaker):
		speaker_pos = (g["mem"][speaker] as Dictionary)["pos"]
	for id in g["members"]:
		var m: Dictionary = g["mem"][id]
		var e: Dictionary = _entries[id]
		var act := e["actor"] as LivingNPCActor
		if bool(m["detached"]) or act == null or not is_instance_valid(act):
			continue
		var mode := str(m["mode"])
		if mode == "gone":
			continue
		act.ctrl_active = true
		if mode == "seated":
			var car: Dictionary = (g["cars"] as Array)[int(m["car"])]
			var local := Transform3D(Basis(Vector3.UP, PI), GroupCar.seat_local(int(m["seat"]) > 0, _height_of(id), str(car["car"])))
			var xf: Transform3D
			var node := car["node"] as GroupCar
			if node != null and is_instance_valid(node):
				xf = node.chassis().global_transform * local
			else:
				xf = Transform3D(Basis(Vector3.UP, float(car["yaw"])), car["pos"]) * local
			act.global_transform = xf
			m["pos"] = xf.origin
			act.ctrl_pose = VrmRig.POSE_DRIVE if int(m["seat"]) == 0 else VrmRig.POSE_SIT
			act.set_body_enabled(false)
			act.set_tag_visible(false)
			continue
		if act.is_knocked():
			# Vom Auto angefahren: Position gehoert der Knockdown-Physik; die Gruppe uebernimmt sie, wo er landet.
			m["pos"] = act.global_position
			continue
		act.set_body_enabled(true)
		act.set_tag_visible(true)
		var pos: Vector3 = m["pos"]
		act.global_position = pos
		var want_yaw := float(m["yaw"])
		if mode == "walk":
			act.ctrl_pose = VrmRig.POSE_WALK
		else:
			var face := center
			if speaker_pos != Vector3.INF and speaker != id:
				face = speaker_pos
			var to_f := face - pos
			to_f.y = 0.0
			if to_f.length_squared() > 0.04:
				want_yaw = atan2(to_f.x, to_f.z)
			var to_p := focus - pos
			to_p.y = 0.0
			if to_p.length() < 4.2:
				want_yaw = atan2(to_p.x, to_p.z)
				act.ctrl_pose = VrmRig.POSE_IDLE
			else:
				act.ctrl_pose = VrmRig.POSE_TALK if speaker == id else VrmRig.POSE_IDLE
			m["yaw"] = want_yaw
		act.rotation.y = lerp_angle(act.rotation.y, want_yaw, 1.0 - exp(-8.0 * dt))


func _exit_tree() -> void:
	for g in groups:
		for car in (g["cars"] as Array):
			var node := car["node"] as GroupCar
			if node != null and is_instance_valid(node):
				node.queue_free()
			car["node"] = null
		for id in g["members"]:
			var e: Dictionary = _entries[id]
			var act := e["actor"] as LivingNPCActor
			if act != null and is_instance_valid(act):
				act.queue_free()
			e["actor"] = null
