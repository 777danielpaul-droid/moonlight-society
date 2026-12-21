class_name SocialBridge
extends Node
## Verbindet das Geruechte-/Ruf-System (GossipSystem in der Society-Simulation) mit der sichtbaren Spielwelt.
##
## Es uebersetzt Spielerhandlungen in Vorfaelle (Auto faehrt NPC an [Erkennung: NPCKnockdown], Sachschaden,
## Diebstahl, Hilfe, Drohung),
## bestimmt die Augenzeugen (nur NPCs in der Naehe!), setzt die Haltung der NPCs gegenueber dem Spieler um
## (Sprechblasen, Abstand halten, Wiedererkennen) und laesst den Spieler Gerede mithoeren.
## Die Entscheidung, wer was glaubt und weitererzaehlt, trifft ausschliesslich das GossipSystem.

signal toast_requested(msg: String, duration: float, color: Color)

## Emoji der Spielergesten und der NPC-Reaktionen. Einfach anpassen oder erweitern (Reihenfolge egal).
const NICE_EMOTES: Array[String] = ["👋", "😊", "👍", "🤝", "✌️", "❤️", "🙌"]
const INSULT_EMOTES: Array[String] = ["🤬", "💢", "😡", "🤡", "🐌", "👎"]
## Von sich aus machen NPCs Gesten je nach Haltung zum Spieler (neutrale NPCs bleiben still).
const STANCE_EMOTES: Dictionary = {
	"hostile": ["🤬💢", "😡", "🤬", "👎💢", "🤡"],
	"rejecting": ["🙄", "😒", "🙄💢", "😤"],
	"avoiding": ["😬", "😒", "😟", "😕"],
	"unfriendly": ["😐", "🙄", "🤨"],
	"fond": ["😊", "👋", "👍"],
	"admiring": ["😍", "👋", "👍", "🙌", "🔥"],
}
const FRIEND_EMOTES: Array[String] = ["👋", "😊", "👍", "✌️"]
## Antworten auf Spielergesten.
const REPLY_ANGRY: Array[String] = ["🤬💢", "😡", "🤡", "👎", "😤"]
const REPLY_HURT: Array[String] = ["😢", "😔", "😮", "🥺"]
const REPLY_COOL: Array[String] = ["🙄", "😒", "🤨"]
const REPLY_THANKS: Array[String] = ["😊", "👍", "😄", "🙂"]
const REPLY_SCARED: Array[String] = ["😱", "🆘", "😨"]
const REPLY_FIGHT: Array[String] = ["🤬👊", "😡👊", "💢👊"]
const TINT_ANGRY := Color(1.0, 0.72, 0.72, 0.97)
const TINT_NICE := Color(0.82, 1.0, 0.86, 0.97)
const GESTURE_RANGE := 14.0      # Meter: so weit reicht eine Geste/ein Schimpfwort
const ATTACK_RANGE := 2.9        # Meter: so nah muss ein NPC fuer einen Schlag sein
const EMOTE_RANGE := 12.5        # Meter: so nah muss der Spieler sein, damit NPCs von sich aus reagieren

const HIT_COOLDOWN := 25.0       # Sekunden, bis derselbe NPC erneut als "angefahren" zaehlt
const WITNESS_RADIUS := 26.0     # Meter: wer so nah ist, sieht es
const OVERHEAR_RADIUS := 24.0    # Meter: Gerede in dieser Naehe hoert der Spieler
const NOTICE_DIST := 10.0        # Meter: so nah erkennt ein NPC den Spieler wieder
const NOTICE_COOLDOWN := 25.0
const STANCE_INTERVAL := 1.5
const PROP_COOLDOWN := 18.0

var director: WorldDirector
var society: SocietySim

var _hit_cd: Dictionary = {}     # npc_id -> verbleibende Sekunden
var _noticed: Dictionary = {}    # npc_id -> Spieltag der letzten Wiedererkennung
var _stance_timer: float = 0.0
var _notice_cd: float = 0.0
var _prop_cd: float = 0.0
var _hear_cd: float = 0.0
var _gesture_cd: float = 0.0
var _emote_global_cd: float = 0.0
var _npc_cd: Dictionary = {}       # "art:npc_id" -> verbleibende Sekunden (Vorfaelle nicht im Sekundentakt melden)
var _nice_day: Dictionary = {}     # npc_id -> Spieltag, an dem die letzte nette Geste gemeldet wurde
var _emote_cd: Dictionary = {}     # npc_id -> Sekunden, bis der NPC von sich aus wieder eine Geste macht
var _player_emote_foot: EmoteBubble
var _player_emote_car: EmoteBubble


func setup(dir: WorldDirector, soc: SocietySim) -> void:
	director = dir
	society = soc
	society.gossip.direct_provider = func(npc_id: String) -> float:
		return float(NPCMemory.get_record(npc_id).get("trust", 0))
	if not society.gossip.rumor_told.is_connected(_on_rumor_told):
		society.gossip.rumor_told.connect(_on_rumor_told)
	DestructibleProp.hit_hook = _on_prop_hit
	BurglaryHouse.event_hook = _on_burglary_event
	# Autotreffer erkennt und inszeniert NPCKnockdown (wegschleudern, hinfallen); wir bekommen nur die Meldung.
	NPCKnockdown.vehicle_hit_hook = _on_knockdown_hit


func _exit_tree() -> void:
	if society != null and society.gossip.rumor_told.is_connected(_on_rumor_told):
		society.gossip.rumor_told.disconnect(_on_rumor_told)
	if DestructibleProp.hit_hook == Callable(self, "_on_prop_hit"):
		DestructibleProp.hit_hook = Callable()
	if BurglaryHouse.event_hook == Callable(self, "_on_burglary_event"):
		BurglaryHouse.event_hook = Callable()
	if NPCKnockdown.vehicle_hit_hook == Callable(self, "_on_knockdown_hit"):
		NPCKnockdown.vehicle_hit_hook = Callable()


# ------------------------------------------------------------------
# Reine Hilfsfunktionen (ohne Spielzustand, deshalb testbar)
# ------------------------------------------------------------------

## Schwere eines Treffers (0.15 .. 1.0) aus dem Aufpralltempo; dieselbe Kurve wie in NPCKnockdown.
static func hit_severity(speed_kmh: float) -> float:
	return clampf((speed_kmh - 6.0) / 55.0, 0.15, 1.0)


## Naechster benannter Ort (fuer Stadtviertel und Protokoll).
static func nearest_place(pos: Vector3) -> String:
	var best := "marktplatz"
	var best_d := INF
	for id in NPCDatabase.PLACES:
		var pp: Vector3 = (NPCDatabase.PLACES[id] as Dictionary)["pos"]
		var d := Vector2(pp.x - pos.x, pp.z - pos.z).length_squared()
		if d < best_d:
			best_d = d
			best = str(id)
	return best


## Augenzeugen: alle NPCs (id -> Position) im Umkreis, ohne exclude. Reihenfolge nach ID (deterministisch).
static func witness_ids(positions: Dictionary, pos: Vector3, radius: float, exclude: String = "") -> Array[String]:
	var out: Array[String] = []
	var ids: Array = positions.keys()
	ids.sort()
	for id in ids:
		if str(id) == exclude:
			continue
		var p: Vector3 = positions[id]
		if Vector2(p.x - pos.x, p.z - pos.z).length() <= radius:
			out.append(str(id))
	return out


# ------------------------------------------------------------------
# Spielwelt -> Vorfaelle
# ------------------------------------------------------------------

func witnesses_near(pos: Vector3, exclude: String = "", radius: float = WITNESS_RADIUS) -> Array[String]:
	var positions: Dictionary = {}
	var actors := director.get_spawned_actors()
	for nid in actors:
		positions[nid] = (actors[nid] as Node3D).global_position
	return witness_ids(positions, pos, radius, exclude)


func who_phrases(with_vehicle: bool) -> Dictionary:
	if not with_vehicle:
		return GossipSystem.who_phrases("")
	var car_name := str(GameState.get_current_car_catalog().get("name", ""))
	return GossipSystem.who_phrases(car_name if car_name != "" else "Auto")


func _physics_process(dt: float) -> void:
	for k in _hit_cd.keys():
		_hit_cd[k] = float(_hit_cd[k]) - dt
		if float(_hit_cd[k]) <= 0.0:
			_hit_cd.erase(k)
	_prop_cd = maxf(0.0, _prop_cd - dt)
	_gesture_cd = maxf(0.0, _gesture_cd - dt)
	for k in _npc_cd.keys():
		_npc_cd[k] = float(_npc_cd[k]) - dt
		if float(_npc_cd[k]) <= 0.0:
			_npc_cd.erase(k)


## Meldung von NPCKnockdown: ein Fahrzeug hat einen NPC getroffen (vehicle: das Fahrzeug, kmh: Aufpralltempo).
## Nur das Auto des Spielers wird dem Spieler angelastet; Verkehr und Gruppenautos nicht.
func _on_knockdown_hit(act: LivingNPCActor, kmh: float, vehicle: Node3D, _launch: Vector3) -> void:
	if director == null or society == null:
		return
	if vehicle == director.player_character:
		return  # Faustschlag/Stoss des Spielers: den Vorfall meldet player_attack()
	if vehicle != director.player_car:
		act.say("Aaah! Pass doch auf!", 3.0)
		return
	var nid := act.npc_id
	if _hit_cd.has(nid):
		return
	_hit_cd[nid] = HIT_COOLDOWN
	var witnesses := witnesses_near(act.global_position, nid)
	act.say("Aaah! Spinnst du?!", 3.0)
	society.report_player_incident("vehicle_hit", nid, nearest_place(act.global_position), witnesses, hit_severity(kmh), who_phrases(true))
	NPCMemory.record_interaction(nid, 0, 0, "vehicle_hit", "fuhr dich an")
	var nm := str(act.npc_def.get("name", nid))
	if witnesses.is_empty():
		toast_requested.emit("%s angefahren! Er wird sich das merken." % nm, 3.6, UITheme.COL_PINK)
	else:
		toast_requested.emit("%s angefahren! %d Augenzeugen - das spricht sich herum." % [nm, witnesses.size()], 3.6, UITheme.COL_PINK)


func _on_prop_hit(pos: Vector3, speed_ms: float, body: Node) -> void:
	if society == null or director == null or _prop_cd > 0.0 or speed_ms < 5.0:
		return
	if body != director.player_car:
		return  # Verkehr oder anderes: nicht dem Spieler anlasten
	var witnesses := witnesses_near(pos)
	if witnesses.is_empty():
		return  # niemand hat es gesehen
	_prop_cd = PROP_COOLDOWN
	society.report_player_incident("property_damage", "", nearest_place(pos), witnesses, clampf(0.2 + speed_ms / 60.0, 0.2, 0.6), who_phrases(true))
	toast_requested.emit("Jemand hat gesehen, wie du Eigentum beschaedigst.", 2.8, Color(1.0, 0.72, 0.30))


func _on_burglary_event(kind: String, pos: Vector3) -> void:
	if society == null or director == null:
		return
	var witnesses := witnesses_near(pos, "", 36.0)
	if witnesses.is_empty():
		return
	var theft := kind == "loot"
	society.report_player_incident("theft" if theft else "property_damage", "", nearest_place(pos), witnesses,
		0.75 if theft else 0.5, who_phrases(false))
	toast_requested.emit("Jemand hat dich beobachtet!", 2.8, Color(1.0, 0.72, 0.30))


## Hilfe, Gefallen oder Schlichten (positive Vorfaelle). Augenzeugen sind NPCs in der Naehe des Beguenstigten.
func player_helped(nid: String, kind: String = "help", severity: float = 0.7) -> void:
	if society == null or director == null:
		return
	var act := director.get_actor(nid)
	var pos := act.global_position if act != null else director.get_focus_position()
	society.report_player_incident(kind, nid, nearest_place(pos), witnesses_near(pos, nid), severity, who_phrases(false))


## Der Spieler schuechtert einen NPC ein (Dialogoption).
func player_threatened(nid: String) -> void:
	if society == null or director == null:
		return
	var act := director.get_actor(nid)
	var pos := act.global_position if act != null else director.get_focus_position()
	var witnesses := witnesses_near(pos, nid)
	society.report_player_incident("threat", nid, nearest_place(pos), witnesses, 0.6, who_phrases(false))
	NPCMemory.record_interaction(nid, 0, 0, "threat", "drohte dir")
	if act != null:
		act.say("Hey! Was soll das?!", 3.0)
	toast_requested.emit("Bedrohung! %s wird sich das merken%s." % [
		str(act.npc_def.get("name", nid)) if act != null else "Er",
		" - und %d Augenzeugen auch" % witnesses.size() if witnesses.size() > 0 else "",
	], 3.4, UITheme.COL_PINK)


# ------------------------------------------------------------------
# Gerede und Haltung -> sichtbares Verhalten
# ------------------------------------------------------------------

func _process(dt: float) -> void:
	if director == null or society == null:
		return
	_notice_cd = maxf(0.0, _notice_cd - dt)
	_hear_cd = maxf(0.0, _hear_cd - dt)
	_emote_global_cd = maxf(0.0, _emote_global_cd - dt)
	_stance_timer -= dt
	if _stance_timer > 0.0:
		return
	_stance_timer = STANCE_INTERVAL
	refresh_stances()


## Setzt die Haltung aller sichtbaren NPCs und laesst nahe NPCs den Spieler wiedererkennen.
func refresh_stances() -> void:
	var focus := director.get_focus_position()
	var day: int = GameState.current_day
	var actors := director.get_spawned_actors()
	for nid in actors:
		var act: LivingNPCActor = actors[nid]
		var st := NPCMemory.social_stance(str(nid))
		if st.is_empty():
			continue
		act.set_social_stage(str(st["stage"]))
		_npc_emote(str(nid), act, st, focus)
		if _notice_cd <= 0.0 and act.global_position.distance_to(focus) < NOTICE_DIST:
			_maybe_notice(str(nid), act, st, day)


func _maybe_notice(nid: String, act: LivingNPCActor, st: Dictionary, day: int) -> void:
	var rank := int(st["rank"])
	if rank == 0 or rank == 1:
		return  # nur deutliche Haltungen fallen auf
	if int(_noticed.get(nid, -1)) == day:
		return
	_noticed[nid] = day
	_notice_cd = NOTICE_COOLDOWN
	var top: Dictionary = st["top"]
	var nm := str(act.npc_def.get("name", nid))
	if rank >= 2:
		var heard := not top.is_empty() and str(top["source"]) == "heard"
		var msg := "%s starrt dich feindselig an." % nm if rank >= 4 else (
			"%s hat von dir gehoert und wendet sich ab." % nm if heard else "%s erkennt dich wieder und wendet sich ab." % nm)
		toast_requested.emit(msg, 3.4, UITheme.COL_PINK)
		act.say(society.gossip.reason_line(top, maxi(society.last_stamp, 0)), 5.5)
	else:
		toast_requested.emit("%s laechelt dich an - man erzaehlt sich Gutes ueber dich." % nm, 3.2, UITheme.COL_GREEN)


## Gerede zwischen zwei NPCs: Wenn der Spieler in der Naehe ist, hoert er es als Sprechblasen.
func _on_rumor_told(teller: String, listener: String, _entry: Dictionary, _accepted: bool, line: String, reply: String) -> void:
	if director == null:
		return
	var actors := director.get_spawned_actors()
	if not actors.has(teller):
		return
	var ta: LivingNPCActor = actors[teller]
	var focus := director.get_focus_position()
	if ta.global_position.distance_to(focus) > OVERHEAR_RADIUS:
		return
	ta.say(line, 6.5)
	if actors.has(listener):
		var la: LivingNPCActor = actors[listener]
		la.say(reply, 4.5, 2.6)
		ta.start_chat(la, ta.global_position, 7.0)
		la.start_chat(ta, la.global_position, 7.0)
	if _hear_cd <= 0.0 and ta.global_position.distance_to(focus) < 14.0:
		_hear_cd = 20.0
		toast_requested.emit("Du hoerst, wie %s ueber dich tuschelt ..." % str(ta.npc_def.get("name", teller)), 2.8, Color(0.75, 0.82, 1.0))


# ------------------------------------------------------------------
# Gesten, Beschimpfen, Angreifen (Spieler) und Emoji-Reaktionen der NPCs
# ------------------------------------------------------------------

static func _pick(arr: Array) -> String:
	return str(arr[randi() % arr.size()])


func _traits(nid: String) -> Dictionary:
	var m: NPCMind = society.minds.get(nid) as NPCMind
	return m.traits if m != null else {}


## Meldet einen Vorfall hoechstens einmal je "key" und Zeitraum (damit Dauerfeuer nicht Hunderte Erinnerungen erzeugt).
func _cooldown_ready(key: String, secs: float) -> bool:
	if _npc_cd.has(key):
		return false
	_npc_cd[key] = secs
	return true


## Naechster sichtbarer, ansprechbarer NPC (nicht im Auto, nicht gerade am Boden).
func nearest_actor(max_dist: float) -> LivingNPCActor:
	var focus := director.get_focus_position()
	var best: LivingNPCActor = null
	var best_d := max_dist
	var actors := director.get_spawned_actors()
	var ids: Array = actors.keys()
	ids.sort()
	for nid in ids:
		var act: LivingNPCActor = actors[nid]
		if not act.is_body_enabled() or (act._knock != null and act._knock.is_active()):
			continue
		var d := act.global_position.distance_to(focus)
		if d < best_d:
			best_d = d
			best = act
	return best


## Emoji-Blase ueber dem Spieler (zu Fuss) bzw. ueber dem Auto.
func player_emote(emoji: String, tint: Color = Color(1, 1, 1, 0.96)) -> void:
	if director == null:
		return
	var on_foot := director.player_character != null and director.player_character.visible
	var holder: Node3D = director.player_character if on_foot else director.player_car
	if holder == null or not is_instance_valid(holder):
		return
	var b: EmoteBubble = _player_emote_foot if on_foot else _player_emote_car
	if b == null or not is_instance_valid(b):
		b = EmoteBubble.new()
		b.position = Vector3(0.0, 2.15 if on_foot else 2.4, 0.0)
		holder.add_child(b)
		if on_foot:
			_player_emote_foot = b
		else:
			_player_emote_car = b
	b.pop(emoji, 2.4, tint)


## kind: "nice" (winken, Daumen hoch ...) oder "insult" (beschimpfen). Ziel: der naechste NPC in Reichweite
## oder target_id. Ohne NPC in der Naehe gibt es nur die Blase ueber dem Spieler.
func player_gesture(kind: String, target_id: String = "") -> void:
	if director == null or society == null or _gesture_cd > 0.0:
		return
	_gesture_cd = 0.45
	var nice := kind == "nice"
	player_emote(_pick(NICE_EMOTES if nice else INSULT_EMOTES), TINT_NICE if nice else TINT_ANGRY)
	var act: LivingNPCActor = director.get_actor(target_id) if target_id != "" else nearest_actor(GESTURE_RANGE)
	if act == null:
		return
	act.gesture(2.2, director.get_focus_position())
	var st := NPCMemory.social_stance(act.npc_id)
	var rank := 0 if st.is_empty() else int(st["rank"])
	if nice:
		_react_to_nice(act, rank)
	else:
		_react_to_insult(act, rank)


func _react_to_nice(act: LivingNPCActor, rank: int) -> void:
	var nid := act.npc_id
	if rank >= 4:
		act.emote(_pick(REPLY_ANGRY), 2.6, TINT_ANGRY, 0.5)
		return
	if rank >= 2:
		act.emote(_pick(REPLY_COOL), 2.6, Color(1, 1, 1, 0.96), 0.5)
		return
	if rank == 1:
		act.emote("🤨", 2.4, Color(1, 1, 1, 0.96), 0.5)
		return
	act.emote(_pick(REPLY_THANKS), 2.6, TINT_NICE, 0.5)
	var day: int = GameState.current_day
	if int(_nice_day.get(nid, -1)) != day:  # hoechstens einmal je Tag und NPC ein "Vorfall"
		_nice_day[nid] = day
		var pos := act.global_position
		society.report_player_incident("compliment", nid, nearest_place(pos), witnesses_near(pos, nid), 0.5, who_phrases(false))
		NPCMemory.record_interaction(nid, 1, 0, "gesture", "gruesste dich freundlich")


func _react_to_insult(act: LivingNPCActor, rank: int) -> void:
	var nid := act.npc_id
	var traits := _traits(nid)
	var reply: String
	var tint := Color(1, 1, 1, 0.96)
	if rank >= 3 or float(traits.get("temper", 0.5)) > 0.65:
		reply = _pick(REPLY_ANGRY)       # Heissblut oder Feind: schimpft zurueck
		tint = TINT_ANGRY
	elif float(traits.get("agreeableness", 0.5)) > 0.65:
		reply = _pick(REPLY_HURT)        # Sanftmuetig: getroffen
	else:
		reply = _pick(REPLY_COOL)        # Unbeeindruckt
	act.emote(reply, 2.8, tint, 0.45)
	if _cooldown_ready("insult:" + nid, 20.0):
		var pos := act.global_position
		var witnesses := witnesses_near(pos, nid)
		society.report_player_incident("insult", nid, nearest_place(pos), witnesses, 0.45, who_phrases(false))
		NPCMemory.record_interaction(nid, 0, 0, "insult", "beschimpfte dich")
		if witnesses.size() > 0:
			toast_requested.emit("Du beschimpfst %s. %d Augenzeugen." % [str(act.npc_def.get("name", nid)), witnesses.size()], 2.6, UITheme.COL_PINK)


## Schlag gegen den naechsten NPC in Reichweite (oder target_id): wirft ihn um, Vorfall "assault" mit Augenzeugen.
func player_attack(target_id: String = "") -> void:
	if director == null or society == null or _gesture_cd > 0.0:
		return
	var pc := director.player_character
	if pc == null or not pc.visible:
		toast_requested.emit("Zum Zuschlagen musst du aussteigen.", 2.2, UITheme.COL_MUTED)
		return
	_gesture_cd = 0.7
	player_emote("👊", Color(1.0, 0.82, 0.8, 0.97))
	var act: LivingNPCActor = director.get_actor(target_id) if target_id != "" else nearest_actor(ATTACK_RANGE)
	if act == null:
		toast_requested.emit("Niemand in Reichweite.", 1.6, UITheme.COL_MUTED)
		return
	var nid := act.npc_id
	var pos := act.global_position
	var dir := pos - pc.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.05 else -pc.global_transform.basis.z
	director.sound_requested.emit(120.0, 0.14)
	if act._knock != null and not act._knock.is_active():
		act._knock._knock(pc, dir * 5.5)
	var witnesses := witnesses_near(pos, nid)
	if _cooldown_ready("assault:" + nid, 6.0):
		society.report_player_incident("assault", nid, nearest_place(pos), witnesses, 0.6, who_phrases(false))
		NPCMemory.record_interaction(nid, 0, 0, "assault", "schlug dich")
	var traits := _traits(nid)
	var fights := float(traits.get("temper", 0.5)) > 0.7 and float(traits.get("agreeableness", 0.5)) < 0.5
	act.emote(_pick(REPLY_FIGHT if fights else REPLY_SCARED), 3.0, TINT_ANGRY, 0.4)
	var nm := str(act.npc_def.get("name", nid))
	toast_requested.emit("%s niedergeschlagen!%s" % [nm, " %d Augenzeugen." % witnesses.size() if witnesses.size() > 0 else ""], 3.0, UITheme.COL_PINK)


## NPCs reagieren von sich aus auf den Spieler in ihrer Naehe: Feinde beschimpfen ihn mit Emojis, Freunde winken.
## Neutrale Fremde bleiben still. Selten und mit Abklingzeit, damit es nicht nervt.
func _npc_emote(nid: String, act: LivingNPCActor, st: Dictionary, focus: Vector3) -> void:
	var cd := float(_emote_cd.get(nid, randf_range(0.0, 6.0))) - STANCE_INTERVAL
	_emote_cd[nid] = cd
	if cd > 0.0 or _emote_global_cd > 0.0 or act.global_position.distance_to(focus) > EMOTE_RANGE:
		return
	if act._knock != null and act._knock.is_active():
		return
	var pool: Array = STANCE_EMOTES.get(str(st["stage"]), [])
	if pool.is_empty() and float(NPCMemory.get_record(nid).get("trust", 0)) >= 25.0:
		pool = FRIEND_EMOTES
	if pool.is_empty() or randf() > 0.5:
		_emote_cd[nid] = randf_range(5.0, 10.0)
		return
	_emote_cd[nid] = randf_range(16.0, 30.0)
	_emote_global_cd = 1.5
	var rank := int(st["rank"])
	act.emote(_pick(pool), 2.8, TINT_ANGRY if rank >= 3 else (TINT_NICE if rank < 0 or pool == FRIEND_EMOTES else Color(1, 1, 1, 0.96)))
	act.gesture(2.0, focus)
