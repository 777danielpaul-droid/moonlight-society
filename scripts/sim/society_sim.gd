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
## Liegen mehr Schritte zurueck, wird sofort nachgerechnet statt ueber Frames verteilt (Schlafen, Zeitspruenge).
const SLICE_MAX_BACKLOG := 3
## So viele Buerger werden pro Frame fuer das schrittweise Speichern serialisiert (ca. 0.1 ms je Buerger).
const SAVE_SLICE := 32

var save_path: String = "user://society_sim.json"
var autosave_enabled: bool = true

## id -> NPCMind. Die Einfuegereihenfolge ist die (deterministische) Simulationsreihenfolge.
var minds: Dictionary = {}
var defs: Dictionary = {}
var last_stamp: int = -1
var current_weather: String = "clear"
var rng := RandomNumberGenerator.new()
var global_log: Array[Dictionary] = []

## Beziehungsgraph (NPC <-> NPC) und Geruechte-/Ruf-System (Phase 3). Beide werden zusammen mit den Buergern
## gespeichert, haben aber einen eigenen Zufallsgenerator: die Tagesablauf-Simulation bleibt davon unberuehrt.
var graph := RelationshipGraph.new()
var gossip := GossipSystem.new()

var _saved_minds: Dictionary = {}
var _dirty: bool = false
var _save_timer: float = 0.0

## Frame-Budget: 0 = jeder Schritt wird sofort komplett gerechnet (Tests, Nachsimulation).
## > 0 = pro advance()-Aufruf werden hoechstens so viele Buerger gerechnet, der Rest folgt in den naechsten Aufrufen.
## Ergebnis und Reihenfolge sind identisch, nur zeitlich verteilt (verhindert Ruckler bei vielen Buergern).
var mind_budget: int = 0
var _pend_stamp: int = -1
var _pend_cursor: int = 0
var _pend_ids: Array = []
var _pend_wd: int = 0
var _pend_weather: String = "clear"

## Zustand des schrittweisen Speicherns (siehe begin_async_save).
var _sv_active: bool = false
var _sv_ids: Array = []
var _sv_cursor: int = 0
var _sv_parts: PackedStringArray = PackedStringArray()
var _sv_head: Dictionary = {}
var _sv_log: String = "[]"


func _init() -> void:
	rng.seed = DEFAULT_SEED
	gossip.graph = graph
	gossip.minds = minds


func _ready() -> void:
	load_state()


func _process(delta: float) -> void:
	if not autosave_enabled:
		return
	if _sv_active:
		async_save_step()
		return
	if not _dirty or _pend_stamp >= 0:
		return
	_save_timer += delta
	if _save_timer >= AUTOSAVE_SECONDS:
		_save_timer = 0.0
		begin_async_save()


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
	if _sv_active:
		return # Speichern laeuft gerade (wenige Frames): Zeit wird danach nachgeholt
	current_weather = weather
	var stamp := _snap((day - 1) * 1440 + int(floor(hour * 60.0)))
	if last_stamp < 0:
		last_stamp = stamp - STEP_MINUTES
	elif stamp < last_stamp:
		# Zeit wurde zurueckgestellt (z. B. Tageszeit-Preset): neu aufsetzen, Absichten neu bewerten.
		last_stamp = stamp - STEP_MINUTES
		_pend_stamp = -1
		for id in minds:
			(minds[id] as NPCMind).next_decision_stamp = 0
	if stamp <= last_stamp:
		return
	var steps := floori(float(stamp - last_stamp) / float(STEP_MINUTES))
	if steps > MAX_CATCHUP_STEPS:
		last_stamp = stamp - MAX_CATCHUP_STEPS * STEP_MINUTES
		_pend_stamp = -1
	var day_now := floori(float(stamp) / 1440.0)
	if steps > SLICE_MAX_BACKLOG:
		# Grosser Zeitsprung (Schlafen, Preset): sofort und komplett nachrechnen, nicht ueber Sekunden verteilen.
		_flush_pending()
		_advance_instant(stamp, day_now, weekday, weather)
	elif mind_budget > 0 or _pend_stamp >= 0:
		_advance_sliced(stamp, day_now, weekday, weather)
	else:
		_advance_instant(stamp, day_now, weekday, weather)
	_dirty = true


func _advance_instant(stamp: int, day_now: int, weekday: int, weather: String) -> void:
	var s := last_stamp + STEP_MINUTES
	while s <= stamp:
		var wd := posmod(weekday - (day_now - floori(float(s) / 1440.0)), 7)
		_step(s, wd, weather)
		s += STEP_MINUTES
	last_stamp = stamp


## Wie die normale Schleife, aber mit Frame-Budget: ein Schritt kann ueber mehrere Aufrufe verteilt werden.
## last_stamp rueckt erst vor, wenn alle Buerger den Schritt erledigt haben.
func _advance_sliced(stamp: int, day_now: int, weekday: int, weather: String) -> void:
	var budget: int = mind_budget if mind_budget > 0 else (1 << 30)
	while budget > 0:
		if _pend_stamp < 0:
			var nxt := last_stamp + STEP_MINUTES
			if nxt > stamp:
				break
			_pend_stamp = nxt
			_pend_cursor = 0
			_pend_ids = minds.keys()
		var wd := posmod(weekday - (day_now - floori(float(_pend_stamp) / 1440.0)), 7)
		_pend_wd = wd
		_pend_weather = weather
		budget -= _step_slice(_pend_stamp, wd, weather, budget)
		if _pend_cursor >= _pend_ids.size():
			last_stamp = _pend_stamp
			_pend_stamp = -1


## Beendet einen angefangenen, verteilten Schritt sofort (vor dem Speichern, damit kein Buerger ihn doppelt rechnet).
func _flush_pending() -> void:
	if _pend_stamp < 0:
		return
	_step_slice(_pend_stamp, _pend_wd, _pend_weather, 1 << 30)
	last_stamp = _pend_stamp
	_pend_stamp = -1


func reset_all() -> void:
	minds.clear()
	_saved_minds.clear()
	global_log.clear()
	last_stamp = -1
	_pend_stamp = -1
	_sv_active = false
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
		_step_mind(minds[id] as NPCMind, stamp, hour, weekday, weather, raining)


## Rechnet den Schritt fuer hoechstens `budget` Buerger weiter (ab _pend_cursor). Gibt die Anzahl zurueck.
func _step_slice(stamp: int, weekday: int, weather: String, budget: int) -> int:
	var hour := float(stamp % 1440) / 60.0
	var raining := (weather == "rain" or weather == "storm")
	var n := 0
	while _pend_cursor < _pend_ids.size() and n < budget:
		var mind := minds.get(_pend_ids[_pend_cursor]) as NPCMind
		_pend_cursor += 1
		n += 1
		if mind != null:
			_step_mind(mind, stamp, hour, weekday, weather, raining)
	return n


func _step_mind(mind: NPCMind, stamp: int, hour: float, weekday: int, weather: String, raining: bool) -> void:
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
	_flush_pending()
	_sv_active = false # ein angefangenes schrittweises Speichern wird durch dieses vollstaendige ersetzt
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
	_write_save_text(JSON.stringify(data, "", true, true))
	_dirty = false


func _write_save_text(text: String) -> void:
	var tmp_path := save_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("SocietySim: Speichern fehlgeschlagen (%s)" % save_path)
		return
	f.store_string(text)
	f.close()
	if DirAccess.rename_absolute(tmp_path, save_path) != OK:
		# Fallback: direkt schreiben.
		var f2 := FileAccess.open(save_path, FileAccess.WRITE)
		if f2 != null:
			f2.store_string(text)
			f2.close()


## Schrittweises Speichern fuer den laufenden Betrieb: JSON.stringify ist der teuerste Teil (ca. 95 %), deshalb wird
## je Buerger ein Stueck pro Frame erzeugt. Waehrend das laeuft, pausiert advance() kurz (konsistenter Stand);
## die Spielzeit wird danach nachgeholt. Das Ergebnis ist inhaltlich identisch zu save_state().
func begin_async_save() -> void:
	_flush_pending()
	if minds.is_empty():
		return
	var log_out: Array = []
	for i in range(maxi(0, global_log.size() - 40), global_log.size()):
		log_out.append(global_log[i])
	_sv_log = JSON.stringify(log_out, "", true, true)
	_sv_head = {"version": SAVE_VERSION, "last_stamp": last_stamp, "rng_seed": str(rng.seed), "rng_state": str(rng.state)}
	_sv_ids = minds.keys()
	_sv_cursor = 0
	_sv_parts = PackedStringArray()
	_sv_active = true


## Erzeugt das naechste Stueck. Gibt true zurueck, wenn nichts mehr offen ist (fertig oder nichts zu tun).
func async_save_step(budget: int = SAVE_SLICE) -> bool:
	if not _sv_active:
		return true
	var n := 0
	while _sv_cursor < _sv_ids.size() and n < budget:
		var id := str(_sv_ids[_sv_cursor])
		_sv_cursor += 1
		n += 1
		var mind := minds.get(id) as NPCMind
		if mind != null:
			_sv_parts.append("%s:%s" % [JSON.stringify(id), JSON.stringify(mind.to_dict(), "", true, true)])
	if _sv_cursor < _sv_ids.size():
		return false
	_sv_active = false
	var head := JSON.stringify(_sv_head, "", true, true)
	var text := head.substr(0, head.length() - 1) + ",\"minds\":{" + ",".join(_sv_parts) + "},\"log\":" + _sv_log + "}"
	_sv_parts = PackedStringArray()
	_write_save_text(text)
	_dirty = false
	return true


func load_state() -> void:
	_sv_active = false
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
