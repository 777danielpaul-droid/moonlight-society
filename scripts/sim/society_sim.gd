class_name SocietySim
extends Node
## Society-Simulation (Phase 1): autonome Buerger mit Persoenlichkeit, Beduerfnissen, Geld und Zielen.
##
## Als Autoload "Society" registriert. Die Simulation ist unabhaengig vom Spieler und von der Darstellung:
## Sie rechnet in festen Spielzeit-Schritten (STEP_MINUTES), laeuft nach Schlaf/Zeitspruengen nach
## und speichert ihren Zustand getrennt vom Haupt-Spielstand (user://society_sim.json).
## Die Darstellung (LivingNPCActor) fragt nur ab, was ein NPC gerade vorhat: get_intent().

signal decision_made(npc_id: String, entry: Dictionary)

const STEP_MINUTES := 10
const MAX_CATCHUP_STEPS := 6 * 24 * 3  # hoechstens 3 Spieltage nachsimulieren
const SAVE_VERSION := 1
const MAX_GLOBAL_LOG := 80
const AUTOSAVE_SECONDS := 20.0
const DEFAULT_SEED := 1337

var save_path: String = "user://society_sim.json"
var autosave_enabled: bool = true

## id -> NPCMind. Die Einfuegereihenfolge ist die (deterministische) Simulationsreihenfolge.
var minds: Dictionary = {}
var defs: Dictionary = {}
var last_stamp: int = -1
var current_weather: String = "clear"
var rng := RandomNumberGenerator.new()
var global_log: Array[Dictionary] = []

var _saved_minds: Dictionary = {}
var _dirty: bool = false
var _save_timer: float = 0.0


func _init() -> void:
	rng.seed = DEFAULT_SEED


func _ready() -> void:
	load_state()


func _process(delta: float) -> void:
	if not autosave_enabled or not _dirty:
		return
	_save_timer += delta
	if _save_timer >= AUTOSAVE_SECONDS:
		_save_timer = 0.0
		save_state()


func _exit_tree() -> void:
	if autosave_enabled and not minds.is_empty():
		save_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and autosave_enabled and not minds.is_empty():
		save_state()


# ------------------------------------------------------------------
# Oeffentliche API
# ------------------------------------------------------------------

## Legt fehlende Buerger an. Gespeicherte Buerger behalten ihren Zustand (Persoenlichkeit wird nie neu gewuerfelt).
func register_citizens(citizen_defs: Array) -> void:
	for d in citizen_defs:
		var def: Dictionary = d
		var id := str(def["id"])
		defs[id] = def
		if minds.has(id):
			continue
		if _saved_minds.has(id):
			minds[id] = NPCMind.from_saved(def, _saved_minds[id])
		else:
			minds[id] = NPCMind.from_def(def)


func get_mind(npc_id: String) -> NPCMind:
	return minds.get(npc_id) as NPCMind


## Aktuelle Absicht: {action, place_id, activity, hidden, since, why, score}. Leer, solange noch nichts entschieden wurde.
func get_intent(npc_id: String) -> Dictionary:
	var m := get_mind(npc_id)
	if m == null:
		return {}
	return m.intent


func get_recent_decisions(npc_id: String, count: int = 8) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var m := get_mind(npc_id)
	if m == null:
		return out
	var start := maxi(0, m.history.size() - count)
	for i in range(m.history.size() - 1, start - 1, -1):
		out.append(m.history[i])
	return out


## Schaltet die Simulation auf die aktuelle Spielzeit weiter. Guenstig, wenn sich nichts geaendert hat.
func advance(day: int, hour: float, weekday: int, weather: String) -> void:
	if minds.is_empty():
		return
	current_weather = weather
	var stamp := _snap((day - 1) * 1440 + int(floor(hour * 60.0)))
	if last_stamp < 0:
		last_stamp = stamp - STEP_MINUTES
	elif stamp < last_stamp:
		# Zeit wurde zurueckgestellt (z. B. Tageszeit-Preset): neu aufsetzen, Absichten neu bewerten.
		last_stamp = stamp - STEP_MINUTES
		for id in minds:
			(minds[id] as NPCMind).next_decision_stamp = 0
	if stamp <= last_stamp:
		return
	var steps := floori(float(stamp - last_stamp) / float(STEP_MINUTES))
	if steps > MAX_CATCHUP_STEPS:
		last_stamp = stamp - MAX_CATCHUP_STEPS * STEP_MINUTES
	var day_now := floori(float(stamp) / 1440.0)
	var s := last_stamp + STEP_MINUTES
	while s <= stamp:
		var wd := posmod(weekday - (day_now - floori(float(s) / 1440.0)), 7)
		_step(s, wd, weather)
		s += STEP_MINUTES
	last_stamp = stamp
	_dirty = true


func reset_all() -> void:
	minds.clear()
	_saved_minds.clear()
	global_log.clear()
	last_stamp = -1
	rng.seed = DEFAULT_SEED
	var keep: Array = defs.values()
	register_citizens(keep)
	save_state()


func format_stamp(stamp: int) -> String:
	var d := floori(float(stamp) / 1440.0) + 1
	var mins := stamp % 1440
	var h := floori(float(mins) / 60.0)
	return "Tag %d %02d:%02d" % [d, h, mins % 60]


func time_label() -> String:
	return format_stamp(maxi(last_stamp, 0))


# ------------------------------------------------------------------
# Simulation
# ------------------------------------------------------------------

func _snap(minutes: int) -> int:
	return floori(float(minutes) / float(STEP_MINUTES)) * STEP_MINUTES


func _step(stamp: int, weekday: int, weather: String) -> void:
	var hour := float(stamp % 1440) / 60.0
	var raining := (weather == "rain" or weather == "storm")
	for id in minds:
		var mind: NPCMind = minds[id]
		_apply_step(mind, stamp)
		if mind.intent.is_empty() or stamp >= mind.next_decision_stamp or _needs_redecision(mind):
			_decide(mind, stamp, hour, weekday, weather, raining)


func _apply_step(mind: NPCMind, stamp: int) -> void:
	var dt := float(STEP_MINUTES) / 60.0
	var action := str(mind.intent.get("action", "relax"))
	var place := str(mind.intent.get("place_id", ""))
	for need in SimActions.NEED_IDS:
		var v: float = float(mind.needs[need]) + SimActions.rate_for(action, need) * dt
		mind.needs[need] = clampf(v, 0.0, 100.0)
	# Arbeitszeit des Tages mitzaehlen (Feierabend-Logik in UtilityBrain).
	var day := floori(float(stamp) / 1440.0)
	if mind.worked_day != day:
		mind.worked_day = day
		mind.worked_h = 0.0
	if action == "work":
		mind.worked_h += dt
	# Geld: Einkommen, Grundkosten + vermoegensabhaengiger Lebensstil, Ausgaben beim Essen/Ausgehen (pro Stunde).
	var earn: float = mind.income if action == "work" else 0.0
	var living: float = SimActions.LIVING_COST_PER_HOUR + mind.cash * SimActions.WEALTH_COST_FACTOR
	var spending := 0.0
	if action == "eat" or action == "socialize":
		spending = SimActions.place_spend(place) * (1.0 + mind.cash / 3000.0) * SimActions.SPEND_RATE
	mind.cash = maxf(0.0, mind.cash + (earn + mind.passive_income - living - spending) * dt)
	if mind.intent.is_empty():
		return
	var ptags: Array = SimActions.place_tags(place)
	for i in range(mind.goals.size()):
		var g: Dictionary = mind.goals[i]
		if NPCMind.goal_matches(g, action, ptags):
			g["progress"] = float(g["progress"]) + float(g["rate"]) * dt
			if float(g["progress"]) >= 1.0:
				var old_label := mind.replace_goal(i, rng)
				_record_event(mind, "Ziel erreicht: %s" % old_label)


## Sofort neu entscheiden: Schichtende oder ein Beduerfnis ist am Boden und die aktuelle Aktion hilft nicht.
func _needs_redecision(mind: NPCMind) -> bool:
	var action := str(mind.intent.get("action", "relax"))
	if action == "work" and mind.worked_h >= 8.0:
		return true
	for need in SimActions.NEED_IDS:
		if float(mind.needs[need]) < 10.0 and SimActions.rate_for(action, need) <= 0.0:
			return true
	return false


func _decide(mind: NPCMind, stamp: int, hour: float, weekday: int, weather: String, raining: bool) -> void:
	var def: Dictionary = defs.get(mind.id, {})
	var sched_place := "marktplatz"
	if not def.is_empty():
		sched_place = NPCDatabase.scheduled_place_id(def, hour, weekday)
	var ctx := {
		"stamp": stamp,
		"hour": hour,
		"weekday": weekday,
		"weather": weather,
		"raining": raining,
		"scheduled_place": sched_place,
	}
	var res: Dictionary = UtilityBrain.decide(mind, ctx, rng)
	var action: String = str(res["action"])
	var place: String = str(res["place"])
	var changed: bool = str(mind.intent.get("action", "")) != action or str(mind.intent.get("place_id", "")) != place
	var old_place := str(mind.intent.get("place_id", ""))
	if old_place != place:
		mind.place_since = stamp
		if old_place != "":
			mind.recent_places.erase(old_place)
			mind.recent_places.append(old_place)
			if mind.recent_places.size() > 3:
				mind.recent_places.pop_front()
	if changed:
		mind.intent = {
			"action": action,
			"place_id": place,
			"activity": SimActions.activity_text(action, mind.role_id, place, hour),
			"hidden": action == "sleep",
			"since": stamp,
			"why": str(res["why"]),
			"score": float(res["score"]),
		}
		_log_decision(mind, stamp, res)
	else:
		mind.intent["why"] = str(res["why"])
		mind.intent["score"] = float(res["score"])
	mind.next_decision_stamp = stamp + STEP_MINUTES * rng.randi_range(2, 5)


func _log_decision(mind: NPCMind, stamp: int, res: Dictionary) -> void:
	var entry: Dictionary = {
		"stamp": stamp,
		"time": format_stamp(stamp),
		"npc": mind.id,
		"name": mind.display_name,
		"action": str(res["action"]),
		"place": str(res["place"]),
		"score": snappedf(float(res["score"]), 0.01),
		"why": str(res["why"]),
		"alt": str(res["alt"]),
	}
	_push_history(mind, entry)
	global_log.append(entry)
	if global_log.size() > MAX_GLOBAL_LOG:
		global_log.pop_front()
	decision_made.emit(mind.id, entry)


func _record_event(mind: NPCMind, text: String) -> void:
	var entry: Dictionary = {
		"stamp": maxi(last_stamp, 0),
		"time": format_stamp(maxi(last_stamp, 0)),
		"npc": mind.id,
		"name": mind.display_name,
		"action": "event",
		"place": "",
		"score": 0.0,
		"why": text,
		"alt": "-",
	}
	_push_history(mind, entry)
	global_log.append(entry)
	if global_log.size() > MAX_GLOBAL_LOG:
		global_log.pop_front()


func _push_history(mind: NPCMind, entry: Dictionary) -> void:
	mind.history.append(entry)
	if mind.history.size() > NPCMind.MAX_HISTORY:
		mind.history.pop_front()


# ------------------------------------------------------------------
# Persistenz
# ------------------------------------------------------------------

func save_state() -> void:
	var mdata: Dictionary = {}
	for id in minds:
		mdata[id] = (minds[id] as NPCMind).to_dict()
	var log_out: Array = []
	for i in range(maxi(0, global_log.size() - 40), global_log.size()):
		log_out.append(global_log[i])
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"last_stamp": last_stamp,
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
		"minds": mdata,
		"log": log_out,
	}
	var tmp_path := save_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("SocietySim: Speichern fehlgeschlagen (%s)" % save_path)
		return
	f.store_string(JSON.stringify(data, "", true, true))
	f.close()
	if DirAccess.rename_absolute(tmp_path, save_path) != OK:
		# Fallback: direkt schreiben.
		var f2 := FileAccess.open(save_path, FileAccess.WRITE)
		if f2 != null:
			f2.store_string(JSON.stringify(data, "", true, true))
			f2.close()
	_dirty = false


func load_state() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SocietySim: Speicherdatei unlesbar, starte frisch.")
		return
	var data: Dictionary = parsed
	if int(data.get("version", 0)) != SAVE_VERSION:
		push_warning("SocietySim: unbekannte Speicherversion, starte frisch.")
		return
	last_stamp = int(data.get("last_stamp", -1))
	rng.seed = str(data.get("rng_seed", str(DEFAULT_SEED))).to_int()
	rng.state = str(data.get("rng_state", str(rng.state))).to_int()
	_saved_minds = data.get("minds", {})
	global_log.clear()
	for e in (data.get("log", []) as Array):
		var ed: Dictionary = e
		ed["stamp"] = int(ed.get("stamp", 0))
		global_log.append(ed)
	# Bereits registrierte Buerger sofort mit gespeichertem Zustand ueberschreiben.
	for id in minds.keys():
		if _saved_minds.has(id):
			minds[id] = NPCMind.from_saved(defs[id], _saved_minds[id])
