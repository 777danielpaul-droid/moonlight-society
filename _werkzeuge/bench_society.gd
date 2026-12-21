extends SceneTree
## Skalierungstest der Society-Simulation: wie teuer werden viele NPCs?
## Misst ohne Fenster und ohne 3D-Szene (nur Simulation, Gerede, Ruf, Speichern, Tagesplan-Aufloesung).
## Start:  _werkzeuge/bench_society.sh      (oder: godot --headless --path . -s _werkzeuge/bench_society.gd)
## Ergebnis steht in der Konsole und in _werkzeuge/bench_society_ergebnis.txt
##
## Die zusaetzlichen NPCs sind Kopien der vorhandenen Buerger (andere IDs), Spielstaende werden nicht angefasst.

const EXTRA_SIZES: Array[int] = [50, 150, 300, 600]
const SIM_DAYS := 2
const STEP := 10
const START_WEEKDAY := 4
const REPEATS := 20
const TEST_SAVE := "user://bench_society.json"
const OUT_PATH := "res://_werkzeuge/bench_society_ergebnis.txt"

var _lines: PackedStringArray = []


func _initialize() -> void:
	quit(_run())


func _log(s: String) -> void:
	print(s)
	_lines.append(s)


func _make_defs(base: Array, n: int) -> Array:
	var out: Array = []
	for i in range(n):
		var src: Dictionary = base[i % base.size()]
		var d: Dictionary = src.duplicate(true)
		if i >= base.size():
			d["id"] = "%s_b%d" % [str(src["id"]), i]
			d["name"] = "%s %d" % [str(src.get("name", src["id"])), i]
		out.append(d)
	return out


func _stats(a: PackedFloat64Array) -> Dictionary:
	if a.is_empty():
		return {"avg": 0.0, "p99": 0.0, "max": 0.0}
	var s: PackedFloat64Array = a.duplicate()
	s.sort()
	var sum := 0.0
	for v in a:
		sum += v
	return {"avg": sum / float(a.size()), "p99": s[mini(s.size() - 1, int(float(s.size()) * 0.99))], "max": s[s.size() - 1]}


func _ms(t0_usec: int) -> float:
	return float(Time.get_ticks_usec() - t0_usec) / 1000.0


func _bench(base: Array, n: int) -> Dictionary:
	var defs := _make_defs(base, n)
	var mem0 := OS.get_static_memory_usage()

	# 1. Aufbau
	var t0 := Time.get_ticks_usec()
	var sim = SocietySim.new() # bewusst ohne Typ: sonst kann der Parser "gossip" im Skript-Modus nicht aufloesen
	sim.autosave_enabled = false
	sim.save_path = TEST_SAVE
	sim.register_citizens(defs)
	var build_ms := _ms(t0)

	# Ein paar Vorfaelle, damit das Gerede etwas zu tun hat.
	var ids: Array = sim.minds.keys()
	for k in range(mini(6, ids.size() - 3)):
		var vid := str(ids[k])
		var place := (sim.minds[vid] as NPCMind).home_place
		sim.gossip.report_incident("vehicle_hit" if k % 2 == 0 else "help", vid, place, 0,
			[str(ids[k + 1]), str(ids[k + 2])], 0.7)

	# 2. Simulation: SIM_DAYS Spieltage in 10-Minuten-Schritten
	var sim_t := PackedFloat64Array()
	var gos_t := PackedFloat64Array()
	var m := 0
	var end_min := SIM_DAYS * 1440
	while m <= end_min:
		var day := floori(float(m) / 1440.0) + 1
		var hour := float(m % 1440) / 60.0
		var weekday := posmod(START_WEEKDAY + day - 1, 7)
		var weather := "rain" if day % 3 == 0 else "clear"
		var ts := Time.get_ticks_usec()
		sim.advance(day, hour, weekday, weather)
		sim_t.append(_ms(ts))
		var tg := Time.get_ticks_usec()
		var presence: Array = []
		for id in sim.minds:
			var mind: NPCMind = sim.minds[id]
			if mind.intent.is_empty() or bool(mind.intent.get("hidden", false)):
				continue
			presence.append({"id": str(id), "place": str(mind.intent.get("place_id", "")), "action": str(mind.intent.get("action", "relax"))})
		sim.gossip.step(m, presence)
		gos_t.append(_ms(tg))
		m += STEP
	var s_sim := _stats(sim_t)
	var s_gos := _stats(gos_t)

	# 3. Ruf-Berechnung (alle Buerger)
	t0 = Time.get_ticks_usec()
	for i in range(REPEATS):
		sim.gossip.reputation(end_min)
	var rep_ms := _ms(t0) / float(REPEATS)

	# 4. Tagesplan-Aufloesung wie in WorldDirector.force_refresh_schedules (alle 3 s)
	t0 = Time.get_ticks_usec()
	for i in range(REPEATS):
		var idx := 0
		for id in sim.minds:
			var mind2: NPCMind = sim.minds[id]
			if not mind2.intent.is_empty():
				NPCDatabase.resolve_for_intent(mind2.intent, null, idx)
			idx += 1
	var refresh_ms := _ms(t0) / float(REPEATS)

	# 5. Speichern und Laden
	t0 = Time.get_ticks_usec()
	sim.save_state()
	var save_ms := _ms(t0)
	var size_kb := 0.0
	var f := FileAccess.open(TEST_SAVE, FileAccess.READ)
	if f != null:
		size_kb = float(f.get_length()) / 1024.0
		f.close()
	# 5b. Schrittweises Speichern (laufender Betrieb): Kosten pro Frame und Gleichheit zum vollstaendigen Speichern
	var blocking_text := FileAccess.get_file_as_string(TEST_SAVE)
	var as_t := PackedFloat64Array()
	var tb := Time.get_ticks_usec()
	sim.begin_async_save()
	as_t.append(_ms(tb)) # der Start (Log + Sozialnetz serialisieren) zaehlt als eigener Frame
	var guard := 0
	while guard < 100000:
		var ta := Time.get_ticks_usec()
		var done: bool = sim.async_save_step()
		as_t.append(_ms(ta))
		guard += 1
		if done:
			break
	var async_text := FileAccess.get_file_as_string(TEST_SAVE)
	var as_same: bool = JSON.stringify(JSON.parse_string(blocking_text), "", true, true) == JSON.stringify(JSON.parse_string(async_text), "", true, true)
	var as_st := _stats(as_t)

	t0 = Time.get_ticks_usec()
	var sim2 = SocietySim.new()
	sim2.autosave_enabled = false
	sim2.save_path = TEST_SAVE
	sim2.load_state()
	sim2.register_citizens(defs)
	var load_ms := _ms(t0)

	var mem_mb := float(OS.get_static_memory_usage() - mem0) / 1048576.0
	var step_avg := float(s_sim["avg"]) + float(s_gos["avg"])
	var step_p99 := float(s_sim["p99"]) + float(s_gos["p99"])
	return {
		"n": sim.minds.size(), "build": build_ms, "sim_avg": s_sim["avg"], "sim_max": s_sim["max"],
		"gos_avg": s_gos["avg"], "gos_max": s_gos["max"], "step_avg": step_avg, "step_p99": step_p99,
		"rep": rep_ms, "refresh": refresh_ms, "save": save_ms, "kb": size_kb, "load": load_ms, "mem": mem_mb,
		"as_max": as_st["max"], "as_frames": as_t.size(), "as_same": as_same,
	}


func _same(a, b) -> bool:
	if a.last_stamp != b.last_stamp or a.rng.state != b.rng.state:
		return false
	for id in a.minds:
		var x: NPCMind = a.minds[id]
		var y: NPCMind = b.minds.get(id)
		if y == null or x.next_decision_stamp != y.next_decision_stamp or absf(x.cash - y.cash) > 1e-6:
			return false
		if str(x.intent.get("action")) != str(y.intent.get("action")) or str(x.intent.get("place_id")) != str(y.intent.get("place_id")):
			return false
		if int(x.intent.get("since", 0)) != int(y.intent.get("since", 0)):
			return false
		for need in SimActions.NEED_IDS:
			if absf(float(x.needs[need]) - float(y.needs[need])) > 1e-6:
				return false
	return true


## Ein Spieltag mit Frame-Budget (60 FPS, Zeitgeschwindigkeit wie im Spiel) gegen dieselbe Zeit ohne Budget.
func _check_sliced(base: Array, n: int) -> Dictionary:
	var defs := _make_defs(base, n)
	var a = SocietySim.new()
	a.autosave_enabled = false
	a.save_path = TEST_SAVE
	a.register_citizens(defs)
	var b = SocietySim.new()
	b.autosave_enabled = false
	b.save_path = TEST_SAVE
	b.register_citizens(defs)
	var budget := maxi(8, ceili(float(b.minds.size()) / 40.0))
	b.mind_budget = budget
	var start_min := 360
	var end_min := 360 + 1440
	var m := start_min
	while m <= end_min:
		var day := floori(float(m) / 1440.0) + 1
		a.advance(day, float(m % 1440) / 60.0, posmod(START_WEEKDAY + day - 1, 7), "rain" if day % 3 == 0 else "clear")
		m += STEP
	var frame_t := PackedFloat64Array()
	var per_frame_min := 0.032 / 60.0 * 60.0 # Spielminuten pro Frame bei 60 FPS
	var abs_min := float(start_min)
	while abs_min < float(end_min):
		var mi := int(abs_min)
		var day2 := floori(float(mi) / 1440.0) + 1
		var t := Time.get_ticks_usec()
		b.advance(day2, float(mi % 1440) / 60.0, posmod(START_WEEKDAY + day2 - 1, 7), "rain" if day2 % 3 == 0 else "clear")
		frame_t.append(_ms(t))
		abs_min += per_frame_min
	var dayf := floori(float(end_min) / 1440.0) + 1
	var guard := 0
	while b.last_stamp != a.last_stamp and guard < 100000:
		b.advance(dayf, float(end_min % 1440) / 60.0, posmod(START_WEEKDAY + dayf - 1, 7), "rain" if dayf % 3 == 0 else "clear")
		guard += 1
	var st := _stats(frame_t)
	return {"n": a.minds.size(), "budget": budget, "same": _same(a, b), "avg": st["avg"], "p99": st["p99"], "max": st["max"]}


func _rate(v: float, good: float, ok: float) -> String:
	if v <= good:
		return "gut"
	if v <= ok:
		return "ok"
	return "kritisch"


func _run() -> int:
	var base: Array = NPCDatabase.get_all_citizens()
	var sizes: Array[int] = [base.size()]
	for s in EXTRA_SIZES:
		if s > base.size():
			sizes.append(s)
	_log("=== Society-Skalierungstest (%d Spieltage, %d-Min-Schritte, Mac headless) ===" % [SIM_DAYS, STEP])
	_log("Alle Zeiten in Millisekunden. Frame-Budget bei 60 FPS: 16.7 ms.")
	_log("")
	var rows: Array[Dictionary] = []
	for n in sizes:
		_log("... messe %d NPCs" % n)
		rows.append(_bench(base, n))
	_log("")
	_log("NPCs | Schritt Sim+Gerede (avg / p99) | davon Gerede avg | Ruf | Tagesplan alle 3s | Speichern | Datei KB | Laden | RAM MB")
	for r in rows:
		_log("%4d | %6.2f / %6.2f | %6.2f | %6.2f | %7.2f | %7.1f | %7.0f | %7.1f | %6.1f" % [
			int(r["n"]), float(r["step_avg"]), float(r["step_p99"]), float(r["gos_avg"]), float(r["rep"]),
			float(r["refresh"]), float(r["save"]), float(r["kb"]), float(r["load"]), float(r["mem"])])
	_log("")
	_log("Schrittweises Speichern (Autosave im Spiel, 32 Buerger pro Frame):")
	_log("NPCs | Frames | schlimmster Frame | vollstaendiges Speichern | Inhalt identisch")
	var save_same := true
	for r in rows:
		if not bool(r["as_same"]):
			save_same = false
		_log("%4d | %6d | %7.2f ms | %7.1f ms | %s" % [int(r["n"]), int(r["as_frames"]), float(r["as_max"]), float(r["save"]),
			"JA" if bool(r["as_same"]) else "NEIN (FEHLER)"])
	_log("Speicher-Gleichheits-Check: %s" % ("BESTANDEN" if save_same else "FEHLGESCHLAGEN"))
	_log("")
	_log("Einschaetzung (Richtwerte: Schritt < 1 ms gut, Tagesplan < 1 ms gut, Speichern < 20 ms gut):")
	for r in rows:
		_log("%4d NPCs: Simulationsschritt %s, Tagesplan-Refresh %s, Speichern %s, Ruf-Berechnung %s" % [
			int(r["n"]), _rate(float(r["step_p99"]), 1.0, 4.0), _rate(float(r["refresh"]), 1.0, 4.0),
			_rate(float(r["save"]), 20.0, 60.0), _rate(float(r["rep"]), 0.5, 2.0)])
	_log("")
	_log("Mit Frame-Budget (WorldDirector-Einstellung), ein Spieltag bei 60 FPS, Zeit wie im Spiel:")
	_log("NPCs | Buerger/Frame | Frame-Kosten Sim (avg / p99 / max) | Ergebnis identisch zu Sofort-Berechnung")
	var all_same := true
	for n in sizes:
		var c := _check_sliced(base, n)
		if not bool(c["same"]):
			all_same = false
		_log("%4d | %5d | %6.3f / %6.3f / %6.3f | %s | %s" % [int(c["n"]), int(c["budget"]), float(c["avg"]), float(c["p99"]),
			float(c["max"]), "JA" if bool(c["same"]) else "NEIN (FEHLER)", _rate(float(c["max"]), 4.0, 8.0)])
	_log("Gleichheits-Check: %s" % ("BESTANDEN" if all_same else "FEHLGESCHLAGEN"))
	_log("")
	_log("Nicht enthalten: 3D-Figuren (VRM-Rig, Animation), Verkehr, Rendering. Die Obergrenze sichtbarer NPCs misst bench_world.gd mit Fenster.")

	var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string("\n".join(_lines) + "\n")
		out.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	return 0
