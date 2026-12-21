class_name NPCKnockdown
extends Node
## Fahrzeug trifft NPC: physikalisches Wegschleudern statt Betonwand.
##
## Vorher war die NPC-Kapsel ein fester Koerper auf der Fahrzeug-Schicht: das Auto blieb abrupt stehen (und bekam
## Crash-Schaeden). Jetzt:
##  - Der NPC-Koerper liegt auf einer eigenen Schicht (NPC_LAYER). Autos (Maske 1) stossen nicht mehr daran, der
##    Spieler zu Fuss (Maske 1 | NPC_LAYER) schon, damit man NPCs nicht durchlaufen kann.
##  - Ein Sensor (Area3D) an jedem NPC erkennt Fahrzeuge, die ihn beruehren. Ab MIN_HIT_MS wird der NPC je nach
##    Tempo und Aufprallrichtung weggeschleudert (Flug mit Salto, Aufprall, Rutschen), liegt am Boden und steht auf.
##    Langsamer wird er nur sanft zur Seite geschoben.
##  - Das Auto setzt seine Fahrt fort (nur ein winziger Impulsverlust wie bei einer echten 75-kg-Masse).
##  - Der Treffer wird gemeldet: ueber vehicle_hit_hook (z. B. SocialBridge) oder ersatzweise direkt an Society
##    (Gerucht/Ruf, Augenzeugen) und NPCMemory - aber nur, wenn das Auto des Spielers den NPC getroffen hat.
##
## Der Actor ruft tick() aus update_actor() auf, solange is_active() gilt (dann ueberschreibt der Knockdown
## Position und Pose; auch bei Gruppen-NPCs, die GroupLife sonst jedes Bild setzt).

const NPC_LAYER := 16               # Kollisionsschicht (Bit 5) der NPC-Koerper
const MIN_HIT_MS := 2.0             # Spielerauto: unter ~7 km/h nur sanft zur Seite schieben
const NPC_HIT_MS := 8.0             # NPC-Autos (Verkehr, Gruppen): erst ab ~29 km/h ein Treffer, sonst nur zur Seite schieben
const GRAVITY := 9.8
const NPC_MASS := 75.0
const COM_H := 0.9                  # Schwerpunkthoehe ueber den Fuessen
const LIE_H := 0.14                 # Schwerpunkthoehe am Boden liegend
const SENSOR_COOLDOWN := 3.0        # nach dem Aufstehen kurz nicht erneut treffbar
const REPORT_COOLDOWN := 25.0       # derselbe NPC zaehlt hoechstens alle 25 s als "vom Spieler angefahren"
const WITNESS_RADIUS := 26.0
## Ausweichen: NPCs bemerken Autos auf Kollisionskurs, reagieren nach kurzer Zeit und springen seitlich aus der Fahrlinie.
const AWARE_RANGE := 34.0           # so weit voraus schaut ein NPC mindestens ...
const AWARE_RANGE_MAX := 110.0      # ... bei schnellen Autos hoert/sieht er sie schon frueher (Reichweite waechst mit dem Tempo)
const AWARE_MIN_MS := 4.0           # Spielerauto: langsamere Autos (< ~14 km/h) sind kein Grund auszuweichen
const AWARE_TTC := 3.0              # nur Autos, die in < 3 s bei ihm waeren
const AWARE_MIN_MS_NPC := 2.0       # NPC-Autos faehrt nach Fahrplan und bremst nicht: NPCs weichen frueher aus ...
const AWARE_TTC_NPC := 4.0
const REACT_FACTOR_NPC := 0.55      # ... und reagieren schneller darauf
const CLEAR_HALF := 1.75            # Fahrzeughalbbreite + Spielraum: so weit muss er von der Fahrlinie weg
const DODGE_SPEED := 6.0            # Ausweichtempo (m/s), er rennt los
const SAFE_LAT := 3.6               # so weit (Meter) von der Fahrzeugmitte weg will er mindestens stehen
const FREEZE_TTC := 0.0             # er versucht es immer, auch wenn es fast zu spaet ist

## Optionaler Melder, z. B. SocialBridge: Callable(actor: LivingNPCActor, speed_kmh: float, vehicle: Node3D, launch_dir: Vector3).
## Ist er gesetzt, uebernimmt er die Meldung an Gossip/Beziehung; sonst meldet dieses Skript selbst.
static var vehicle_hit_hook: Callable = Callable()
static var _report_cd: Dictionary = {}
## Debug-Ausgabe (Umgebungsvariable NPC_KNOCK_DEBUG=1 oder von Tests setzbar).
static var debug: bool = OS.get_environment("NPC_KNOCK_DEBUG") != ""


func _dbg(msg: String) -> void:
	if debug:
		print("[Knockdown %s] %s" % [actor.npc_id if actor != null else "?", msg])   # npc_id -> Ticks (ms) der letzten Meldung

enum S { NONE, FLY, SLIDE, DOWN, RISE, DODGE, HOLD }

var actor: LivingNPCActor
var state: int = S.NONE

var _area: Area3D
var _vel := Vector3.ZERO
var _t := 0.0
var _fly_t := 0.6
var _theta := 0.0              # Drehung um die Querachse (Salto / Fall), 0 = aufrecht
var _theta_total := 0.0
var _lie := -1.0               # +1 Bauchlage (nach vorn gefallen), -1 Rueckenlage
var _target_yaw := 0.0
var _down_left := 0.0
var _rise_t := 0.0
var _bounces := 0
var _cooldown := 0.0
var _src_rid: RID
var _prev_pos: Dictionary = {}  # instance_id -> Position des Fahrzeugs im letzten Physikschritt
var _pose_t := 0.0
var _sev := 0.3

## Ausweichen an/aus und feste Reaktionszeit (< 0 = typabhaengig je NPC, 0,28 bis 0,63 s). Fuer Tests.
var awareness_enabled := true
var reaction_override := -1.0
var _aw_acc := 0.0
var _react_left := -1.0            # >= 0: NPC hat die Gefahr bemerkt, Reaktionszeit laeuft
var _threat: Dictionary = {}
var _aw_prev: Dictionary = {}      # instance_id -> letzte Position (Tempo nicht-physikalischer Fahrzeuge)
var _dodge_cd := 0.0
var _dodge_dir := Vector3.ZERO
var _dodge_left := 0.0
var _resume: Dictionary = {}       # unterbrochener Fussweg (Anreise/Abreise), wird nach dem Ausweichen fortgesetzt
## Nach dem Ausweichen bleibt der NPC stehen (HOLD), bis das Auto vorbei ist - sonst laeuft er sofort zurueck in die Fahrbahn.
var _hold_clear := 0.0             # so lange ist schon keine Gefahr mehr in der Naehe
var _hold_total := 0.0
var _near_dist := INF              # Abstand zum naechsten fahrenden Fahrzeug (Ergebnis von _find_threat)
var _near_dir := Vector3.ZERO      # Richtung vom NPC zu diesem Fahrzeug
var _danger_close := false         # ein Fahrzeug haelt auf die Gegend des NPC zu (auch knapp neben der Fahrlinie)


func setup(a: LivingNPCActor) -> void:
	actor = a
	name = "Knockdown"
	_area = Area3D.new()
	_area.name = "HitSensor"
	_area.collision_layer = 0
	_area.collision_mask = 1
	_area.monitoring = true
	_area.monitorable = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0.0, 0.9, 0.0)
	_area.add_child(cs)
	actor.add_child(_area)


func is_active() -> bool:
	return state != S.NONE


## Fahrzeug-Koerper, die einen NPC umfahren koennen (Spielerauto, Verkehr, Gruppen- und NPC-Autos).
static func is_vehicle(b: Node) -> bool:
	if b is CarController or b is TrafficCar or b is GroupCar:
		return true
	if b.is_in_group("vehicle"):
		return true
	return b is AnimatableBody3D and str(b.name).ends_with("Car")


# ---------------------------------------------------------------------------
#  Erkennung (Physikschritt)
# ---------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	_cooldown = maxf(0.0, _cooldown - dt)
	_dodge_cd = maxf(0.0, _dodge_cd - dt)
	if actor == null or not is_instance_valid(actor):
		return
	# Nur wer im Auto sitzt (Collider aus) kann nicht getroffen werden. GroupLife-NPCs (ctrl_active) schon.
	var vulnerable := actor.is_body_enabled() and (state == S.NONE or state == S.DODGE or state == S.HOLD)
	if vulnerable and _cooldown <= 0.0:
		_detect_hits(dt)
	else:
		_prev_pos.clear()
	if state == S.NONE and awareness_enabled and actor.is_body_enabled() and _dodge_cd <= 0.0:
		_aware(dt)
	elif state == S.HOLD:
		_hold_check(dt)


func _detect_hits(dt: float) -> void:
	var seen := {}
	var hit_body: Node3D = null
	var hit_v := Vector3.ZERO
	for b in _area.get_overlapping_bodies():
		if not is_vehicle(b):
			continue
		var body := b as Node3D
		var id := body.get_instance_id()
		seen[id] = true
		var v := _velocity_of(body, dt)
		_prev_pos[id] = body.global_position
		var vh := Vector3(v.x, 0.0, v.z)
		if vh.length() < (MIN_HIT_MS if body is CarController else NPC_HIT_MS):
			if state == S.NONE:
				_nudge(body, dt)
			continue
		if hit_body == null or vh.length() > Vector3(hit_v.x, 0.0, hit_v.z).length():
			hit_body = body
			hit_v = v
	for k in _prev_pos.keys():
		if not seen.has(k):
			_prev_pos.erase(k)
	if hit_body != null:
		_knock(hit_body, Vector3(hit_v.x, 0.0, hit_v.z))


func _velocity_of(b: Node3D, dt: float) -> Vector3:
	if b is RigidBody3D:
		return (b as RigidBody3D).linear_velocity
	var prev: Variant = _prev_pos.get(b.get_instance_id(), null)
	if prev == null or dt <= 0.0:
		return Vector3.ZERO
	return (b.global_position - (prev as Vector3)) / dt


# ---------------------------------------------------------------------------
#  Gefahr bemerken und ausweichen
# ---------------------------------------------------------------------------
func _reaction_time() -> float:
	if reaction_override >= 0.0:
		return reaction_override
	var base := 0.18 + float(absi(hash(actor.npc_id)) % 6) * 0.05
	# Wer gerade quatscht, ist abgelenkt.
	if actor._chat_left > 0.0:
		base += 0.35
	return base


func _aware(dt: float) -> void:
	_aw_acc += dt
	if _aw_acc < 0.066:      # ca. alle 4 Bilder pruefen
		return
	var step := _aw_acc
	_aw_acc = 0.0
	var threat := _find_threat(step)
	if _react_left >= 0.0:
		_react_left -= step
		if threat.is_empty():
			_react_left = -1.0      # Gefahr vorbei
			return
		_threat = threat
		if _react_left <= 0.0:
			_react_left = -1.0
			_start_dodge()
		return
	if threat.is_empty():
		return
	if float(threat["ttc"]) < FREEZE_TTC:
		return                      # viel zu spaet: er erstarrt
	_threat = threat
	_react_left = _reaction_time() * (REACT_FACTOR_NPC if bool(threat.get("npc_car", false)) else 1.0)
	_dbg("Gefahr bemerkt: ttc=%.2f need=%.2f npc_car=%s -> reagiert in %.2f s" % [float(threat["ttc"]), float(threat["need"]), str(threat.get("npc_car")), _react_left])


## Gefaehrlichstes Fahrzeug auf Kollisionskurs: {dir, need, ttc, rid} oder leer.
func _find_threat(step: float) -> Dictionary:
	var best: Dictionary = {}
	var best_ttc := INF
	var p := actor.global_position
	var seen := {}
	_near_dist = INF
	_near_dir = Vector3.ZERO
	_danger_close = false
	for n in actor.get_tree().get_nodes_in_group("vehicle"):
		var body := n as Node3D
		if body == null or not is_instance_valid(body):
			continue
		var r := p - body.global_position
		r.y = 0.0
		if r.length() > AWARE_RANGE_MAX + 6.0:
			continue
		var id := body.get_instance_id()
		seen[id] = true
		var v := Vector3.ZERO
		if body is RigidBody3D:
			v = (body as RigidBody3D).linear_velocity
		else:
			var prev: Variant = _aw_prev.get(id, null)
			if prev != null and step > 0.0:
				v = (body.global_position - (prev as Vector3)) / step
		_aw_prev[id] = body.global_position
		var vh := Vector3(v.x, 0.0, v.z)
		var s := vh.length()
		var npc_car := not (body is CarController)
		if s < (AWARE_MIN_MS_NPC if npc_car else AWARE_MIN_MS):
			continue
		var f := vh / s
		var a := r.dot(f)
		var look := clampf(s * (AWARE_TTC_NPC if npc_car else AWARE_TTC) + 8.0, AWARE_RANGE, AWARE_RANGE_MAX)
		var lat_vec := r - f * a
		var lat := lat_vec.length()
		# Fuer HOLD: fahrendes Auto in der Naehe oder noch auf die Gegend zuhaltend (auch knapp neben der Fahrlinie).
		if s >= 1.5 and r.length() < _near_dist:
			_near_dist = r.length()
			_near_dir = -r.normalized() if r.length() > 0.01 else Vector3.ZERO
		if a > -3.0 and a < look and lat < SAFE_LAT + 2.0 and maxf(0.0, a - 2.4) / s < 5.0:
			_danger_close = true   # Auto kommt noch an seiner Position vorbei: nicht zurueckgehen
		# Wer schon einmal ausgewichen ist (HOLD), haelt mehr Abstand ein: ein Auto, das wieder auf ihn zuhaelt, zaehlt
		# schon als Gefahr, wenn seine Bahn naeher als CLEAR_HALF + 0,9 m an ihm vorbeiginge.
		var clear := CLEAR_HALF + (0.9 if state == S.HOLD else 0.0)
		var horizon := AWARE_TTC_NPC if npc_car else AWARE_TTC
		var omega := (body as RigidBody3D).angular_velocity.y if body is RigidBody3D else 0.0
		var d: Vector3
		var ttc: float
		if absf(omega) > 0.04 and s > 1.0:
			# Das Auto lenkt gerade: Bogenbahn vorausberechnen, damit auch ein Einlenken auf den NPC auffaellt.
			var pr := _predict_arc(r, vh, omega, horizon + 0.5)
			if float(pr["min_d"]) > clear:
				continue
			lat = float(pr["min_d"])
			ttc = maxf(0.0, float(pr["t"]) - 2.4 / s)
			d = pr["away"]
		else:
			if a < -1.5 or a > look:
				continue
			if lat > clear:
				continue
			ttc = maxf(0.0, a - 2.4) / s
			d = lat_vec / lat if lat > 0.15 else Vector3(-f.z, 0.0, f.x) * (1.0 if hash(actor.npc_id) % 2 == 0 else -1.0)
		if ttc > horizon or ttc >= best_ttc:
			continue
		if d.length_squared() < 0.01:
			d = Vector3(-f.z, 0.0, f.x)
		best_ttc = ttc
		best = {"dir": d.normalized(), "need": maxf(SAFE_LAT - lat, 0.6), "lat": lat, "ttc": ttc, "npc_car": npc_car,
			"rid": (body as CollisionObject3D).get_rid() if body is CollisionObject3D else RID()}
	for k in _aw_prev.keys():
		if not seen.has(k):
			_aw_prev.erase(k)
	return best


## Voraussichtlicher Fahrweg eines lenkenden Autos (Kreisbogen mit Gierrate omega): kleinster Abstand zum NPC,
## Zeitpunkt dazu und Richtung "weg von der Bahn". rel = NPC-Position minus Autoposition (horizontal).
func _predict_arc(rel: Vector3, v: Vector3, omega: float, horizon: float) -> Dictionary:
	var s := v.length()
	var f := v / s
	var q := Vector3.ZERO
	var dt := 0.05
	var best_d := INF
	var best_t := 0.0
	var best_q := Vector3.ZERO
	var t := 0.0
	while t <= horizon:
		var d := Vector2(rel.x - q.x, rel.z - q.z).length()
		if d < best_d:
			best_d = d
			best_t = t
			best_q = q
		f = f.rotated(Vector3.UP, omega * dt)
		q += f * s * dt
		t += dt
	var away := Vector3(rel.x - best_q.x, 0.0, rel.z - best_q.z)
	return {"min_d": best_d, "t": best_t, "away": away.normalized() if away.length() > 0.05 else Vector3.ZERO}


## Freier Platz in Richtung d (bis maximal "want" Meter): Strahl gegen Waende/Geraender/Fahrzeuge, abzueglich Koerperradius.
func _free_dist(d: Vector3, want: float) -> float:
	var w := actor.get_world_3d()
	if w == null:
		return want
	var from := actor.global_position + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from + d * (want + 0.5))
	q.collision_mask = 1
	var ex: Array[RID] = []
	if _src_rid.is_valid():
		ex.append(_src_rid)
	var body := actor.get_node_or_null("NPCCollision") as CollisionObject3D
	if body != null:
		ex.append(body.get_rid())
	q.exclude = ex
	var hit := w.direct_space_state.intersect_ray(q)
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) >= 0.6:
		return want
	return clampf(from.distance_to(hit["position"] as Vector3) - 0.45, 0.0, want)


func _start_dodge() -> void:
	var d: Vector3 = _threat["dir"]
	var lat := float(_threat.get("lat", 0.0))
	var need := float(_threat["need"]) + 0.2
	_src_rid = _threat.get("rid", RID())
	# Bevorzugt von der Fahrlinie weg. Ist dort eine Wand, Geraender oder Fahrzeug im Weg, bleibt als Alternative die
	# andere Seite (quer ueber die Fahrlinie, also weiter). Geht beides nicht ganz, wird so weit ausgewichen wie moeglich.
	var need_flip := SAFE_LAT + 0.2 + lat
	var free1 := _free_dist(d, need)
	var free2 := _free_dist(-d, need_flip)
	var dist := need
	if free1 >= need * 0.9:
		dist = free1
	elif free2 >= need_flip * 0.9:
		d = -d
		dist = free2
	elif free2 > free1 + 0.8:
		d = -d
		dist = free2
	else:
		dist = free1
	_dbg("Ausweichen: frei %.2f m (weg) / %.2f m (quer), gewaehlt %.2f m" % [free1, free2, dist])
	dist = maxf(dist, 0.25)       # mindestens ein Zucken: er versucht es immer
	_dodge_dir = d
	_dodge_left = dist / DODGE_SPEED
	_target_yaw = atan2(d.x, d.z)
	_pose_t = 0.0
	# Laufenden Weg (Anreise/Abreise) merken und danach fortsetzen.
	if _resume.is_empty() and actor._walk_active:
		_resume = {"pts": actor._walk_pts.slice(actor._walk_i), "speed": actor._walk_speed, "mode": actor._walk_mode}
	actor.stop_walk()
	actor.end_chat()
	state = S.DODGE
	if hash(actor.npc_id + "dodge") % 2 == 0 and _hold_total == 0.0:
		actor.say("Achtung!", 1.5)


func _resume_walk() -> void:
	if _resume.is_empty():
		return
	var pts: PackedVector3Array = _resume["pts"]
	if pts.size() > 0:
		actor.start_walk(pts, float(_resume["speed"]), _resume["mode"])
	_resume = {}


## Langsames Auto: NPC weicht seitlich aus dem Weg (kein Sturz, aber auch keine Wand).
func _nudge(b: Node3D, dt: float) -> void:
	var side := b.global_transform.basis.x
	side.y = 0.0
	side = side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT
	var rel := actor.global_position - b.global_position
	var sg := signf(rel.dot(side))
	if sg == 0.0:
		sg = 1.0
	actor.global_position += side * sg * 1.6 * dt


# ---------------------------------------------------------------------------
#  Treffer
# ---------------------------------------------------------------------------
func _knock(b: Node3D, vh: Vector3) -> void:
	var sp := vh.length()
	var dir := vh / sp
	var rel := actor.global_position - b.global_position
	rel.y = 0.0
	var right := b.global_transform.basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT
	# Seitlicher Versatz des Treffers lenkt den NPC nach aussen ab.
	var lat := clampf(rel.dot(right) / 1.3, -1.0, 1.0)
	var launch := (dir + right * lat * 0.45).normalized()
	var vh_launch := clampf(sp * 0.55 + 1.2, 2.0, 16.0)
	var vy := clampf(2.0 + sp * 0.17, 2.2, 7.0)
	_vel = launch * vh_launch + Vector3.UP * vy
	_fly_t = maxf(0.45, 2.0 * vy / GRAVITY)
	_sev = clampf((sp * 3.6 - 6.0) / 55.0, 0.15, 1.0)

	# Fallrichtung: Kam das Auto von hinten, faellt die Figur nach vorn (Bauchlage), sonst auf den Ruecken.
	var facing := Vector3(sin(actor.rotation.y), 0.0, cos(actor.rotation.y))
	var from_behind := facing.dot(launch) > 0.0
	_lie = 1.0 if from_behind else -1.0
	var launch_yaw := atan2(launch.x, launch.z)
	_target_yaw = launch_yaw if from_behind else launch_yaw + PI
	var flips := mini(int(sp / 11.0), 2)
	_theta_total = _lie * (PI * 0.5 + float(flips) * TAU)
	_theta = 0.0
	_t = 0.0
	_bounces = 0
	_pose_t = 0.0
	_src_rid = (b as CollisionObject3D).get_rid() if b is CollisionObject3D else RID()

	# Ab jetzt gehoert die Figur dem Knockdown: Laufen/Gespraeche beenden, Collider aus, Schild aus.
	if _resume.is_empty() and actor._walk_active:
		_resume = {"pts": actor._walk_pts.slice(actor._walk_i), "speed": actor._walk_speed, "mode": actor._walk_mode}
	actor.stop_walk()
	actor.end_chat()
	actor.set_body_enabled(false)
	actor.set_tag_visible(false)
	actor.global_position += Vector3.UP * COM_H     # Ursprung = Schwerpunkt waehrend des Sturzes
	_react_left = -1.0
	_dodge_left = 0.0
	_hold_total = 0.0
	state = S.FLY
	_apply_visual()

	# Das Auto behaelt (fast) seine Fahrt: nur der winzige Impuls einer 75-kg-Masse.
	if b is RigidBody3D:
		(b as RigidBody3D).apply_central_impulse(-launch * NPC_MASS * vh_launch * 0.6)

	_report(b, sp * 3.6, launch)


func _report(b: Node3D, kmh: float, launch: Vector3) -> void:
	if vehicle_hit_hook.is_valid():
		vehicle_hit_hook.call(actor, kmh, b, launch)
		return
	if not (b is CarController):
		actor.say("Aaah! Pass doch auf!", 3.0)
		return
	report_player_hit(actor, kmh)


## Naechster benannter Ort (Stadtviertel fuer das Gerucht).
static func _nearest_place(pos: Vector3) -> String:
	var best := "marktplatz"
	var best_d := INF
	for id in NPCDatabase.PLACES:
		var pp: Vector3 = (NPCDatabase.PLACES[id] as Dictionary)["pos"]
		var d := Vector2(pp.x - pos.x, pp.z - pos.z).length_squared()
		if d < best_d:
			best_d = d
			best = str(id)
	return best


## Ersatz-Meldung, falls kein Hook gesetzt ist: Opfer + Augenzeugen erfahren es (Society), NPCMemory merkt es sich.
static func report_player_hit(act: LivingNPCActor, kmh: float) -> void:
	var nid := act.npc_id
	var now := Time.get_ticks_msec()
	if _report_cd.has(nid) and float(now - int(_report_cd[nid])) < REPORT_COOLDOWN * 1000.0:
		return
	_report_cd[nid] = now
	var sev := clampf((kmh - 6.0) / 55.0, 0.15, 1.0)
	act.say("Aaah! Spinnst du?!", 3.0)
	var tree := act.get_tree()
	var witnesses: Array[String] = []
	for n in tree.get_nodes_in_group("living_npc_actors"):
		var o := n as LivingNPCActor
		if o == null or o == act:
			continue
		var d := Vector2(o.global_position.x - act.global_position.x, o.global_position.z - act.global_position.z).length()
		if d <= WITNESS_RADIUS:
			witnesses.append(o.npc_id)
	witnesses.sort()
	var soc := tree.root.get_node_or_null("Society") as SocietySim
	if soc != null:
		var car_name := str(GameState.get_current_car_catalog().get("name", ""))
		soc.report_player_incident("vehicle_hit", nid, _nearest_place(act.global_position), witnesses, sev,
			GossipSystem.who_phrases(car_name if car_name != "" else "Auto"))
	NPCMemory.record_interaction(nid, 0, 0, "vehicle_hit", "fuhr dich an")
	var dir_node := act.get_parent()
	if dir_node is WorldDirector:
		var nm := str(act.npc_def.get("name", nid))
		var msg := "%s angefahren! Er wird sich das merken." % nm
		if not witnesses.is_empty():
			msg = "%s angefahren! %d Augenzeugen - das spricht sich herum." % [nm, witnesses.size()]
		(dir_node as WorldDirector).toast_requested.emit(msg, 3.6, UITheme.COL_PINK)


# ---------------------------------------------------------------------------
#  Bewegung / Darstellung (vom Actor pro Bild aufgerufen)
# ---------------------------------------------------------------------------
func tick(dt: float) -> void:
	if state == S.NONE or actor == null:
		return
	_pose_t += dt
	match state:
		S.FLY:
			_tick_fly(dt)
		S.SLIDE:
			_tick_slide(dt)
		S.DOWN:
			_tick_down(dt)
		S.RISE:
			_tick_rise(dt)
		S.DODGE:
			_tick_dodge(dt)
		S.HOLD:
			_tick_hold(dt)
	if state == S.DODGE:
		actor.rotation.y = lerp_angle(actor.rotation.y, _target_yaw, 1.0 - exp(-14.0 * dt))
		actor.ctrl_pose = VrmRig.POSE_WALK
		actor.update_rig_pose(VrmRig.POSE_WALK, _pose_t * 1.7, dt)
	elif state == S.HOLD:
		actor.rotation.y = lerp_angle(actor.rotation.y, _target_yaw, 1.0 - exp(-8.0 * dt))
		actor.ctrl_pose = VrmRig.POSE_IDLE
		actor.update_rig_pose(VrmRig.POSE_IDLE, _pose_t, dt)
	elif state != S.NONE:
		actor.rotation.y = lerp_angle(actor.rotation.y, _target_yaw, 1.0 - exp(-5.0 * dt))
		_apply_visual()
		_drive_pose(dt)


func _ground_y(p: Vector3, off: float = COM_H) -> float:
	var w := actor.get_world_3d()
	if w == null:
		return p.y - off
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 1.5, p.z), Vector3(p.x, p.y - 6.0, p.z))
	q.collision_mask = 1
	var ex: Array[RID] = []
	if _src_rid.is_valid():
		ex.append(_src_rid)
	var body := actor.get_node_or_null("NPCCollision") as CollisionObject3D
	if body != null:
		ex.append(body.get_rid())
	q.exclude = ex
	var hit := w.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return p.y - off
	return float((hit["position"] as Vector3).y)


## Weiche Wand vor der Flugbahn: Geschwindigkeit daran spiegeln und stark daempfen.
func _wall_bounce(step: Vector3) -> void:
	var h := Vector3(step.x, 0.0, step.z)
	if h.length() < 0.001:
		return
	var w := actor.get_world_3d()
	if w == null:
		return
	var from := actor.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + h + h.normalized() * 0.4)
	q.collision_mask = 1
	var ex: Array[RID] = []
	if _src_rid.is_valid():
		ex.append(_src_rid)
	var body := actor.get_node_or_null("NPCCollision") as CollisionObject3D
	if body != null:
		ex.append(body.get_rid())
	q.exclude = ex
	var hit := w.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var n: Vector3 = hit["normal"]
	if absf(n.y) > 0.6:
		return   # Boden/Rampe, keine Wand
	var vh := Vector3(_vel.x, 0.0, _vel.z).bounce(Vector3(n.x, 0.0, n.z).normalized()) * 0.30
	_vel = Vector3(vh.x, _vel.y, vh.z)


func _min_com_height() -> float:
	return LIE_H + (COM_H - LIE_H) * absf(cos(_theta))


func _tick_dodge(dt: float) -> void:
	_dodge_left -= dt
	var p := actor.global_position + _dodge_dir * DODGE_SPEED * dt
	p.y = lerpf(p.y, _ground_y(p, 0.0), 0.35)
	actor.global_position = p
	if _dodge_left <= 0.0:
		# Sicher angekommen: stehen bleiben (HOLD), bis das Auto vorbei ist.
		state = S.HOLD
		_hold_clear = 0.0
		_hold_total = 0.0
		actor.ctrl_pose = VrmRig.POSE_IDLE


func _tick_hold(dt: float) -> void:
	_hold_total += dt
	var p := actor.global_position
	p.y = lerpf(p.y, _ground_y(p, 0.0), 0.35)
	actor.global_position = p
	if _near_dir.length_squared() > 0.01:
		_target_yaw = atan2(_near_dir.x, _near_dir.z)    # schaut dem Auto nach
	if _hold_total > 7.0:
		_release_hold()


## Gefahr voruebergegangen: wieder normal weitermachen (laufenden Weg fortsetzen).
func _release_hold() -> void:
	state = S.NONE
	_dodge_cd = 0.4
	_hold_total = 0.0
	actor.ctrl_pose = VrmRig.POSE_IDLE
	_resume_walk()


## Waehrend HOLD: Lage beobachten. Kommt die Fahrlinie ihm wieder in die Quere -> erneut ausweichen.
func _hold_check(dt: float) -> void:
	_aw_acc += dt
	if _aw_acc < 0.066:
		return
	var step := _aw_acc
	_aw_acc = 0.0
	var th := _find_threat(step)
	if not th.is_empty():
		# Immer wachsam: lenkt das Auto wieder auf ihn zu, weicht er sofort erneut aus (so oft wie noetig).
		_threat = th
		_dbg("erneut Gefahr in HOLD: Abstand der Bahn %.2f m, ttc=%.2f -> weicht nochmals aus" % [float(th["lat"]), float(th["ttc"])])
		_start_dodge()
		return
	if _danger_close or _near_dist < 7.0:
		_hold_clear = 0.0
	else:
		_hold_clear += step
		if _hold_clear >= 0.8:
			_release_hold()


func _tick_fly(dt: float) -> void:
	_t += dt
	_vel.y -= GRAVITY * dt
	var step := _vel * dt
	_wall_bounce(step)
	step = _vel * dt
	actor.global_position += step
	_theta = _theta_total * smoothstep(0.0, 1.0, clampf(_t / _fly_t, 0.0, 1.0))
	var gy := _ground_y(actor.global_position)
	var floor_y := gy + _min_com_height()
	if actor.global_position.y <= floor_y and _vel.y <= 0.0:
		var p := actor.global_position
		p.y = floor_y
		actor.global_position = p
		if _vel.y < -3.5 and _bounces < 2:
			_bounces += 1
			_vel.y = -_vel.y * 0.30
			_vel.x *= 0.75
			_vel.z *= 0.75
		else:
			_vel.y = 0.0
			state = S.SLIDE
			_t = 0.0


func _tick_slide(dt: float) -> void:
	_t += dt
	_vel.y = 0.0
	var vh := Vector3(_vel.x, 0.0, _vel.z)
	var spd := vh.length()
	var step := maxf(0.0, spd - 7.5 * dt)
	vh = vh.normalized() * step if spd > 0.001 else Vector3.ZERO
	_vel = Vector3(vh.x, 0.0, vh.z)
	_wall_bounce(_vel * dt)
	actor.global_position += _vel * dt
	# Winkel gleitet auf die Liegelage (Rest der Salto-Drehung wird abgebaut).
	var target := _lie * PI * 0.5
	_theta = target + wrapf(_theta - target, -PI, PI) * exp(-9.0 * dt)
	var p := actor.global_position
	p.y = lerpf(p.y, _ground_y(p) + LIE_H, 1.0 - exp(-18.0 * dt))
	actor.global_position = p
	if step < 0.35:
		state = S.DOWN
		_down_left = 2.6 + _sev * 3.2
		_vel = Vector3.ZERO


func _tick_down(dt: float) -> void:
	_down_left -= dt
	var target := _lie * PI * 0.5
	_theta = target + wrapf(_theta - target, -PI, PI) * exp(-9.0 * dt)
	var p := actor.global_position
	p.y = _ground_y(p) + LIE_H
	actor.global_position = p
	if _down_left <= 0.0:
		state = S.RISE
		_rise_t = 0.0


func _tick_rise(dt: float) -> void:
	_rise_t = minf(_rise_t + dt / 1.2, 1.0)
	var e := _rise_t * _rise_t * (3.0 - 2.0 * _rise_t)
	_theta = _lie * PI * 0.5 * (1.0 - e)
	var p := actor.global_position
	p.y = _ground_y(p) + lerpf(LIE_H, COM_H, e)
	actor.global_position = p
	if _rise_t >= 1.0:
		_finish()


func _finish() -> void:
	var p := actor.global_position
	p.y = _ground_y(p)     # Ursprung wieder an den Fuessen
	actor.global_position = p
	state = S.NONE
	_cooldown = SENSOR_COOLDOWN
	_theta = 0.0
	var br: Node3D = actor.get_body_root()
	if br != null:
		br.rotation = Vector3.ZERO
		br.position = Vector3(0.0, actor.get_model_base_y(), 0.0)
	actor.ctrl_pose = VrmRig.POSE_IDLE
	actor.set_body_enabled(true)
	actor.set_tag_visible(true)
	actor.say("Au... Pass doch auf!", 3.5)
	_resume_walk()


## Koerper um den Schwerpunkt (Ursprung) drehen: Salto, Fall und Liegen.
func _apply_visual() -> void:
	var br: Node3D = actor.get_body_root()
	if br == null:
		return
	var b := Basis(Vector3.RIGHT, _theta)
	br.rotation = Vector3(_theta, 0.0, 0.0)
	br.position = Vector3(0.0, actor.get_model_base_y(), 0.0) - b * Vector3(0.0, COM_H, 0.0)


func _drive_pose(dt: float) -> void:
	var pose := VrmRig.POSE_FALL
	match state:
		S.SLIDE, S.DOWN:
			pose = VrmRig.POSE_DOWN
		S.RISE:
			pose = VrmRig.POSE_IDLE
	actor.ctrl_pose = pose
	actor.update_rig_pose(pose, _pose_t, dt)
