extends SceneTree
## Headless-Smoketest der Society-Simulation (Phase 1).
## Start:  godot --headless --path . -s scripts/sim/tests/sim_smoke_test.gd
## Beendet mit Exit-Code 0 (alles bestanden) oder 1 (mindestens ein Test fehlgeschlagen).

const TEST_SAVE := "user://society_sim_test.json"
const DAYS := 7
const STEP := 10
const START_WEEKDAY := 4  # Freitag, wie im Spiel
## Heuristik gegen "festgewachsene" NPCs. Vor Einfuehrung von Langeweile/Abwechslung lagen fuenf NPCs bei 68-72%,
## danach der Maximalwert bei 61% - 65% ist ein bewusst gewaehlter Puffer, kein exakt kalibrierter Wert.
const DOMINANCE_LIMIT := 0.65

var _fails: Array[String] = []
var _checks: int = 0


func _initialize() -> void:
	quit(_run())


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("  PASS  ", msg)
	else:
		print("  FAIL  ", msg)
		_fails.append(msg)


func _new_sim(defs: Array) -> SocietySim:
	var s := SocietySim.new()
	s.autosave_enabled = false
	s.save_path = TEST_SAVE
	s.register_citizens(defs)
	return s


## Simuliert die absoluten Minuten [from_min, to_min] in 10-Minuten-Schritten. Optional mit Statistik.
func _simulate(sim: SocietySim, from_min: int, to_min: int, stats: Dictionary) -> void:
	var m := from_min
	while m <= to_min:
		var day := floori(float(m) / 1440.0) + 1
		var hour := float(m % 1440) / 60.0
		var weekday := posmod(START_WEEKDAY + day - 1, 7)
		var weather := "rain" if day % 3 == 0 else "clear"
		sim.advance(day, hour, weekday, weather)
		if not stats.is_empty():
			_sample(sim, stats, hour, day)
		m += STEP


func _sample(sim: SocietySim, stats: Dictionary, hour: float, day: int) -> void:
	var awake := 0
	for id in sim.minds:
		var mind: NPCMind = sim.minds[id]
		var st: Dictionary = stats["npc"].get(id, {"n": 0, "actions": {}, "places": {}, "low": 0, "broke": 0, "cash_max": 0.0, "awake": 0, "work_days": {}, "leisure_places": {}, "leisure_n": 0})
		st["n"] += 1
		var act := str(mind.intent.get("action", "-"))
		var pl := str(mind.intent.get("place_id", "-"))
		st["actions"][act] = int(st["actions"].get(act, 0)) + 1
		if not bool(mind.intent.get("hidden", false)):
			st["places"][pl] = int(st["places"].get(pl, 0)) + 1
			st["awake"] = int(st["awake"]) + 1
			if act != "work":
				st["leisure_places"][pl] = int(st["leisure_places"].get(pl, 0)) + 1
				st["leisure_n"] = int(st["leisure_n"]) + 1
		if act == "work":
			st["work_days"][day] = float(st["work_days"].get(day, 0.0)) + float(STEP) / 60.0
		for need in SimActions.NEED_IDS:
			var v: float = float(mind.needs[need])
			if v < 0.0 or v > 100.0:
				stats["out_of_range"] += 1
			if v < 5.0:
				st["low"] += 1
		if mind.cash <= 0.5:
			st["broke"] += 1
		st["cash_max"] = maxf(float(st["cash_max"]), mind.cash)
		stats["npc"][id] = st
		if not bool(mind.intent.get("hidden", false)):
			awake += 1
	if absf(hour - 1.0) < 0.01:
		stats["night_awake"].append(awake)
	if absf(hour - 13.0) < 0.01:
		stats["noon_awake"].append(awake)


func _pct(part: int, total: int) -> String:
	return "%d%%" % int(round(100.0 * float(part) / float(maxi(total, 1))))


func _top(counts: Dictionary, total: int, n: int) -> String:
	var keys: Array = counts.keys()
	keys.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]))
	var parts: PackedStringArray = []
	for i in range(mini(n, keys.size())):
		parts.append("%s %s" % [str(keys[i]), _pct(int(counts[keys[i]]), total)])
	return ", ".join(parts)


func _same_state(a: SocietySim, b: SocietySim) -> bool:
	if a.last_stamp != b.last_stamp or a.rng.state != b.rng.state:
		print("    Abweichung: last_stamp/rng.state (%d/%d vs %d/%d)" % [a.last_stamp, a.rng.state, b.last_stamp, b.rng.state])
		return false
	for id in a.minds:
		var x: NPCMind = a.minds[id]
		var y: NPCMind = b.minds.get(id)
		if y == null:
			return false
		if x.next_decision_stamp != y.next_decision_stamp or absf(x.cash - y.cash) > 1e-6:
			print("    Abweichung bei %s: Zeit/Geld" % id)
			return false
		if str(x.intent.get("action")) != str(y.intent.get("action")) or str(x.intent.get("place_id")) != str(y.intent.get("place_id")):
			print("    Abweichung bei %s: Absicht" % id)
			return false
		if int(x.intent.get("since")) != int(y.intent.get("since")):
			print("    Abweichung bei %s: since" % id)
			return false
		for need in SimActions.NEED_IDS:
			if absf(float(x.needs[need]) - float(y.needs[need])) > 1e-6:
				print("    Abweichung bei %s: Beduerfnis %s" % [id, need])
				return false
		for t in NPCMind.TRAIT_IDS:
			if absf(float(x.traits[t]) - float(y.traits[t])) > 1e-9:
				return false
		if x.goals.size() != y.goals.size() or x.goals_completed != y.goals_completed:
			return false
		for i in range(x.goals.size()):
			if str(x.goals[i]["id"]) != str(y.goals[i]["id"]) or absf(float(x.goals[i]["progress"]) - float(y.goals[i]["progress"])) > 1e-9:
				return false
	return true


func _run() -> int:
	print("=== Society-Simulation Smoketest ===")
	var defs: Array = NPCDatabase.get_all_citizens()
	var total_min := DAYS * 1440

	print("[1] Aufbau")
	var a := _new_sim(defs)
	_check(a.minds.size() == defs.size() and defs.size() > 0, "%d Buerger angelegt" % a.minds.size())
	var traits_ok := true
	for id in a.minds:
		var m: NPCMind = a.minds[id]
		for t in NPCMind.TRAIT_IDS:
			var tv: float = float(m.traits[t])
			if tv < 0.0 or tv > 1.0:
				traits_ok = false
	_check(traits_ok, "alle Persoenlichkeitswerte liegen in 0..1")
	var a2 := _new_sim(defs)
	var same_person := true
	for id in a.minds:
		if JSON.stringify((a.minds[id] as NPCMind).traits) != JSON.stringify((a2.minds[id] as NPCMind).traits):
			same_person = false
	_check(same_person, "Persoenlichkeiten sind reproduzierbar (feste Seeds je NPC)")

	print("[2] Sieben Spieltage am Stueck")
	var stats := {"npc": {}, "out_of_range": 0, "night_awake": [], "noon_awake": []}
	_simulate(a, 0, total_min, stats)
	_check(int(stats["out_of_range"]) == 0, "Beduerfnisse bleiben immer in 0..100")

	var night_sum := 0
	for v in stats["night_awake"]:
		night_sum += int(v)
	var night_avg := float(night_sum) / float(maxi(stats["night_awake"].size(), 1))
	var noon_sum := 0
	for v in stats["noon_awake"]:
		noon_sum += int(v)
	var noon_avg := float(noon_sum) / float(maxi(stats["noon_awake"].size(), 1))
	print("    Wache NPCs: um 01:00 im Schnitt %.1f, um 13:00 im Schnitt %.1f (von %d)" % [night_avg, noon_avg, defs.size()])
	_check(night_avg >= 4.0, "nachts (01:00) sind mindestens 4 NPCs wach und im Stadtleben")
	_check(noon_avg >= float(defs.size()) * 0.6, "mittags (13:00) sind mindestens 60% der NPCs wach")

	var sleep_share_sum := 0.0
	var place_dominated := PackedStringArray()
	var max_work_day := 0.0
	var eat_share_sum := 0.0
	var everyone_sleeps := true
	var varied := true
	var low_total := 0
	var broke_total := 0
	var n_total := 0
	print("    Tagesverteilung je NPC:")
	for id in a.minds:
		var st: Dictionary = stats["npc"][id]
		var n: int = st["n"]
		var m: NPCMind = a.minds[id]
		var sleep_share: float = float(st["actions"].get("sleep", 0)) / float(n)
		sleep_share_sum += sleep_share
		eat_share_sum += float(st["actions"].get("eat", 0)) / float(n)
		if sleep_share < 0.15:
			everyone_sleeps = false
			print("    -> %s schlaeft nur %d%%" % [m.display_name, int(round(sleep_share * 100.0))])
		if st["places"].size() < 3 or st["actions"].size() < 4:
			varied = false
		var awake_n: int = maxi(int(st["awake"]), 1)
		var leisure_n: int = maxi(int(st["leisure_n"]), 1)
		for pv in st["leisure_places"].values():
			if float(pv) / float(leisure_n) > DOMINANCE_LIMIT:
				place_dominated.append("%s (%d%%)" % [m.display_name, int(100.0 * float(pv) / float(leisure_n))])
				break
		for wh in st["work_days"].values():
			max_work_day = maxf(max_work_day, float(wh))
		low_total += int(st["low"])
		broke_total += int(st["broke"])
		n_total += n
		print("      %-16s %-14s %s | %s | Geld %d | Ziele erreicht %d" % [
			m.display_name.substr(0, 16), m.role_id,
			_top(st["actions"], n, 6), _top(st["places"], awake_n, 3), int(m.cash), m.goals_completed,
		])
	var sleep_avg := sleep_share_sum / float(a.minds.size())
	print("    Durchschnittlicher Schlafanteil: %d%%" % int(round(sleep_avg * 100.0)))
	_check(sleep_avg >= 0.2 and sleep_avg <= 0.42, "Schlafanteil im Schnitt zwischen 20% und 42%")
	_check(everyone_sleeps, "kein NPC verzichtet dauerhaft auf Schlaf (jeder mind. 15%)")
	var eat_avg := eat_share_sum / float(a.minds.size())
	print("    Durchschnittlicher Essensanteil: %d%%" % int(round(eat_avg * 100.0)))
	_check(eat_avg <= 0.12, "Essen nimmt im Schnitt hoechstens 12% der Zeit ein")
	_check(place_dominated.is_empty(), "kein NPC verbringt mehr als 65% seiner Freizeit (wach, ohne Arbeit) an einem Ort" + ("" if place_dominated.is_empty() else " -> " + ", ".join(place_dominated)))
	print("    Maximale Arbeitsstunden an einem Tag: %.1f" % max_work_day)
	_check(max_work_day <= 9.0, "Arbeitszeit pro Tag bleibt gedeckelt (max. 9 h)")
	_check(varied, "jeder NPC besucht mindestens 3 Orte und nutzt mindestens 4 Aktionsarten")
	_check(float(low_total) / float(n_total * SimActions.NEED_IDS.size()) < 0.03, "kaum NPC-Zeit mit voellig leerem Beduerfnis (<5) (unter 3%)")
	_check(float(broke_total) / float(n_total) < 0.1, "kaum NPC-Zeit voellig pleite (unter 10%)")
	var cash_ok := true
	for id in a.minds:
		var c: float = (a.minds[id] as NPCMind).cash
		if c < 0.0 or c > 20000.0:
			cash_ok = false
	_check(cash_ok, "Geldwerte bleiben plausibel (0..20000)")

	var explained := true
	var count_logged := 0
	for e in a.global_log:
		count_logged += 1
		if str(e["why"]).strip_edges() == "":
			explained = false
	_check(count_logged > 0 and explained, "Entscheidungen werden mit Begruendung protokolliert (%d im Log)" % count_logged)
	var sample_mind: NPCMind = a.minds[a.minds.keys()[0]]
	var last_dec: Array = a.get_recent_decisions(sample_mind.id, 1)
	if last_dec.size() > 0:
		print("    Beispiel: %s %s -> %s@%s | %s | Alternative: %s" % [
			str(last_dec[0]["time"]), sample_mind.display_name, str(last_dec[0]["action"]),
			str(last_dec[0]["place"]), str(last_dec[0]["why"]), str(last_dec[0]["alt"]),
		])

	print("[3] Speichern, Laden und Fortsetzen (Determinismus)")
	var b := _new_sim(defs)
	var half := (total_min / 2 / STEP) * STEP
	_simulate(b, 0, half, {})
	b.save_state()
	var c := _new_sim(defs)
	c.load_state()
	_check(c.last_stamp == b.last_stamp, "Zeitstand nach dem Laden identisch")
	_simulate(c, half + STEP, total_min, {})
	_check(_same_state(a, c), "Lauf mit Speichern/Laden in der Mitte ergibt exakt denselben Endzustand wie ein Lauf am Stueck")
	var mem_ok := true
	for id in b.minds:
		if JSON.stringify((b.minds[id] as NPCMind).traits) != JSON.stringify((c.minds[id] as NPCMind).traits):
			mem_ok = false
	_check(mem_ok, "Persoenlichkeiten bleiben nach Speichern/Laden unveraendert")

	print("[4] Zeitspruenge")
	var d := _new_sim(defs)
	_simulate(d, 0, 1440, {})
	d.advance(40, 12.0, 2, "clear")  # ueber 5 Wochen Sprung (z. B. langes Schlafen/Debug)
	var ok_range := true
	for id in d.minds:
		for need in SimActions.NEED_IDS:
			var v: float = float((d.minds[id] as NPCMind).needs[need])
			if v < 0.0 or v > 100.0:
				ok_range = false
	_check(ok_range, "grosser Zeitsprung vorwaerts bleibt stabil (Nachsimulation gedeckelt)")
	var stamp_before := d.last_stamp
	d.advance(40, 6.0, 2, "clear")  # Zeit zurueckgestellt (Tageszeit-Preset)
	_check(d.last_stamp < stamp_before, "Zeit zurueckgestellt: Simulation setzt neu auf, ohne zu haengen")
	var intents_ok := true
	for id in d.minds:
		if (d.minds[id] as NPCMind).intent.is_empty():
			intents_ok = false
	_check(intents_ok, "nach dem Zeitsprung hat jeder NPC eine Absicht")

	for node in [a, a2, b, c, d]:
		node.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("")
	if _fails.is_empty():
		print("ERGEBNIS: alle %d Pruefungen bestanden" % _checks)
		return 0
	print("ERGEBNIS: %d von %d Pruefungen fehlgeschlagen:" % [_fails.size(), _checks])
	for f in _fails:
		print("  - ", f)
	return 1
