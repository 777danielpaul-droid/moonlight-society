extends SceneTree
## Headless-Test des Geruechte-/Ruf-Systems (Phase 3).
## Start:  godot --headless --path . -s scripts/sim/tests/gossip_test.gd
## Beendet mit Exit-Code 0 (alles bestanden) oder 1 (mindestens eine Pruefung fehlgeschlagen).

const TEST_SAVE := "user://gossip_test.json"
const DAY := 1440
const START_WEEKDAY := 4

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


func _sim() -> SocietySim:
	var s := SocietySim.new()
	s.autosave_enabled = false
	s.save_path = TEST_SAVE
	s.register_citizens(NPCDatabase.get_all_citizens())
	return s


func _pres(ids: Array, place: String, action: String = "socialize") -> Array:
	var out: Array = []
	for id in ids:
		out.append({"id": str(id), "place": place, "action": action})
	return out


func _hit(sim: SocietySim, victim: String, place: String = "tuning_lounge", witnesses: Array = [], sev: float = 0.8) -> String:
	return sim.report_player_incident("vehicle_hit", victim, place, witnesses, sev, GossipSystem.who_phrases("Ferrari F8"))


## Laesst die NPCs ids am Ort place reden, bis cond erfuellt ist. Gibt den Zeitstempel zurueck (-1 = nie).
func _talk_until(sim: SocietySim, ids: Array, place: String, start: int, cond: Callable, max_steps: int = 400) -> int:
	var st := start
	for i in range(max_steps):
		sim.gossip.step(st, _pres(ids, place))
		if cond.call():
			return st
		st += 10
	return -1


## Normale Simulation (inkl. Gerede) fuer absolute Minuten [from_min, to_min].
func _run_to(sim: SocietySim, from_min: int, to_min: int) -> void:
	var m := from_min
	while m <= to_min:
		var day := floori(float(m) / float(DAY)) + 1
		var hour := float(m % DAY) / 60.0
		var weekday := posmod(START_WEEKDAY + day - 1, 7)
		sim.advance(day, hour, weekday, "rain" if day % 3 == 0 else "clear")
		m += 10


## Godots JSON-Parser gibt Kommazahlen nicht bitgenau zurueck (wie im Smoketest: Vergleich mit Toleranz).
func _same(a: Variant, b: Variant, eps: float = 1e-9) -> bool:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da:
			if not db.has(k) or not _same(da[k], db[k], eps):
				return false
		return true
	if a is Array and b is Array:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			return false
		for i in range(aa.size()):
			if not _same(aa[i], ab[i], eps):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) <= eps
	return a == b


func _run() -> int:
	print("=== Gossip-/Ruf-System Test ===")
	_test_graph()
	_test_incident_is_local()
	_test_spread_friend_vs_stranger()
	_test_chain_and_reach()
	_test_credibility_factors()
	_test_repetition()
	_test_stance_escalation()
	_test_positive_and_bias()
	_test_decay()
	_test_organic_spread()
	_test_isolation()
	_test_persistence()
	_test_texts()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("")
	if _fails.is_empty():
		print("ERGEBNIS: alle %d Pruefungen bestanden" % _checks)
		return 0
	print("ERGEBNIS: %d von %d Pruefungen fehlgeschlagen:" % [_fails.size(), _checks])
	for f in _fails:
		print("  - ", f)
	return 1


# ------------------------------------------------------------------

func _test_graph() -> void:
	print("[1] Beziehungsgraph ist angebunden")
	var sim := _sim()
	var g := sim.graph
	_check(g.edge_count() >= 40, "Startbeziehungen angelegt (%d Kanten)" % g.edge_count())
	var kid := g.label("ivy_local", "special_kleiner_bob")
	_check(kid == "Freunde" or kid == "beste Freunde", "friends-Liste der Kinder wird zu Freundschaft (%s)" % kid)
	var tk := g.label("tarik_mechanic", "kenji_racer")
	_check(tk == "Freunde" or tk == "beste Freunde", "Tarik und Kenji sind Freunde (%s)" % tk)
	var riv1 := g.label("kenji_racer", "rico_drifter")
	var riv2 := g.label("rico_drifter", "kenji_racer")
	_check((riv1 == "Rivalen" or riv1 == "Feinde") and (riv2 == "Rivalen" or riv2 == "Feinde"), "Kenji und Rico sind Rivalen (%s / %s)" % [riv1, riv2])
	_check(g.label("tarik_mechanic", "chloe_tourist") == "Fremde", "Tarik und Chloe kennen sich nicht")
	var n := g.edge_count()
	sim.register_citizens(NPCDatabase.get_all_citizens())
	_check(g.edge_count() == n, "erneutes Registrieren aendert den Graphen nicht")
	var fam0 := g.familiarity("tarik_mechanic", "chloe_tourist")
	for i in range(30):
		sim.gossip.step(i * 10, _pres(["tarik_mechanic", "chloe_tourist"], "cafe_lindenhof"))
	_check(g.familiarity("tarik_mechanic", "chloe_tourist") > fam0 and g.has_edge("chloe_tourist", "tarik_mechanic"),
		"Gespraeche vertiefen Bekanntschaften (neue Kante, Vertrautheit waechst)")
	sim.free()


func _test_incident_is_local() -> void:
	print("[2] Ein Vorfall veraendert nur Betroffene, keinen globalen Ruf")
	var sim := _sim()
	var gs := sim.gossip
	var inc := _hit(sim, "tarik_mechanic", "meisterwerkstatt", ["hanna_local"], 0.8)
	_check(inc != "" and gs.incidents.has(inc), "Vorfall wird mit ID protokolliert")
	var iv: Dictionary = gs.incidents[inc]
	_check(str(iv["victim"]) == "tarik_mechanic" and (iv["witnesses"] as Array) == ["hanna_local"] and str(iv["district"]) == "altstadt",
		"Opfer, Augenzeugen, Ort und Stadtviertel sind festgehalten")
	var mt := gs.find_memory("tarik_mechanic", inc)
	var mh := gs.find_memory("hanna_local", inc)
	_check(str(mt["source"]) == "victim" and float(mt["credibility"]) == 1.0, "Opfer weiss es aus erster Hand (Glaubwuerdigkeit 1.0)")
	_check(str(mh["source"]) == "witness" and float(mh["credibility"]) > 0.9, "Augenzeugin weiss es aus erster Hand")
	var ot := gs.opinion("tarik_mechanic", 0)
	var oh := gs.opinion("hanna_local", 0)
	_check(ot < -20.0 and oh < -10.0 and ot < oh, "Opfer reagiert staerker als Augenzeugin (%.1f / %.1f)" % [ot, oh])
	var untouched := true
	for id in sim.minds:
		if id != "tarik_mechanic" and id != "hanna_local":
			if gs.opinion(str(id), 0) != 0.0 or not gs.memories_of(str(id)).is_empty():
				untouched = false
	_check(untouched, "alle anderen 16 Buerger haben nichts mitbekommen (Meinung exakt 0)")
	var rep := gs.reputation(0)
	_check(int(rep["informed"]) == 2 and absf(float(rep["overall"])) < 5.0,
		"abgeleiteter Gesamtruf bleibt klein (%.2f), nur 2 von 18 wissen Bescheid" % float(rep["overall"]))
	_check(int(sim.social_stance("tarik_mechanic")["rank"]) >= 2, "das Opfer haelt Abstand zum Spieler")
	sim.free()


func _test_spread_friend_vs_stranger() -> void:
	print("[3] Weitergabe: Freund des Opfers vs. Fremder")
	var sim := _sim()
	var gs := sim.gossip
	var inc := _hit(sim, "tarik_mechanic")
	var t := _talk_until(sim, ["tarik_mechanic", "kenji_racer"], "tuning_lounge", 600,
		func() -> bool: return not gs.find_memory("kenji_racer", inc).is_empty())
	_check(t >= 0, "Kenji erfaehrt es im Gespraech mit Tarik (nach %d min)" % (t - 600 if t >= 0 else -1))
	var mk := gs.find_memory("kenji_racer", inc)
	_check(str(mk["source"]) == "heard" and str(mk["from"]) == "tarik_mechanic" and (mk["chain"] as Array) == ["tarik_mechanic", "kenji_racer"] and int(mk["hops"]) == 1,
		"Quelle und Kette sind nachvollziehbar (Tarik -> Kenji, 1 Station)")
	_check(int(mk["heard_at"]) >= int(mk["stamp"]), "Zeitpunkt des Hoerens liegt nach dem Vorfall")
	var res := gs.force_tell("tarik_mechanic", "chloe_tourist", inc, "cafe_lindenhof", t + 10)
	_check(not res.is_empty(), "Tarik erzaehlt es auch der fremden Chloe")
	var c_friend := float(mk["credibility"])
	var c_stranger := float(res["cred"])
	_check(c_friend > c_stranger + 0.25, "Freund glaubt es deutlich eher (%.2f) als Fremde (%.2f)" % [c_friend, c_stranger])
	_check(GossipSystem.belief_factor(c_stranger) < 0.2, "Fremde bleibt zunaechst skeptisch (Wirkung nahezu 0)")
	var o_kenji := gs.opinion("kenji_racer", t)
	var o_chloe := gs.opinion("chloe_tourist", t)
	_check(o_kenji < -18.0 and o_chloe > -8.0, "Freund des Opfers reagiert stark (%.1f), Fremde kaum (%.1f)" % [o_kenji, o_chloe])
	sim.free()


func _test_chain_and_reach() -> void:
	print("[4] Gerede hat Reichweite: Kette, Stationen, Abschwaechung")
	var sim := _sim()
	var gs := sim.gossip
	var inc := _hit(sim, "tarik_mechanic", "tuning_lounge", [], 0.9)
	var ids := ["tarik_mechanic", "kenji_racer", "lena_enthusiast", "marco_dealer", "nadia_architect", "stefan_business"]
	var last_cred := 1.0
	var stopped := -1
	var max_hops := 0
	var mono := true
	var chains_ok := true
	for i in range(1, ids.size()):
		var res := gs.force_tell(ids[i - 1], ids[i], inc, "tuning_lounge", 600 + i * 30)
		if res.is_empty():
			stopped = i
			break
		var m := gs.find_memory(ids[i], inc)
		if m.is_empty():
			stopped = i + 1  # sofort abgetan: es wird nicht weitererzaehlt
			break
		max_hops = maxi(max_hops, int(m["hops"]))
		if float(m["credibility"]) > last_cred + 1e-9:
			mono = false
		last_cred = float(m["credibility"])
		if int(m["hops"]) != i or (m["chain"] as Array) != ids.slice(0, i + 1) or str(m["from"]) != ids[i - 1]:
			chains_ok = false
	_check(max_hops >= 2, "das Geruecht laeuft ueber mindestens 2 Stationen (%d)" % max_hops)
	_check(chains_ok, "jede Station kennt ihre komplette Quellenkette")
	_check(mono, "Glaubwuerdigkeit nimmt mit jeder Station nicht zu (Hoerensagen-Abschlag)")
	_check(stopped != -1 and max_hops <= GossipSystem.MAX_HOPS, "nach spaetestens %d Stationen ist Schluss (gestoppt bei Glied %d)" % [GossipSystem.MAX_HOPS, stopped])
	var reach := gs.rumor_reach(inc)
	_check(int(reach["holders"]) >= 3 and int(reach["max_hops"]) == max_hops and int(reach["believers"]) <= int(reach["holders"]),
		"Reichweite aus echten Erinnerungen: %d Mitwisser, %d glauben es, max. %d Stationen" % [int(reach["holders"]), int(reach["believers"]), int(reach["max_hops"])])
	sim.free()


func _test_credibility_factors() -> void:
	print("[5] Glaubwuerdigkeit haengt von Erzaehler, Quelle, Erfahrung und Persoenlichkeit ab")
	var sim := _sim()
	var gs := sim.gossip
	var inc := _hit(sim, "tarik_mechanic")
	var m := gs.find_memory("tarik_mechanic", inc)
	var c_friend := float(gs.assess_credibility("kenji_racer", "tarik_mechanic", m)["cred"])
	var c_pro := float(gs.assess_credibility("viktor_trader", "tarik_mechanic", m)["cred"])
	var c_str := float(gs.assess_credibility("chloe_tourist", "tarik_mechanic", m)["cred"])
	_check(c_friend > c_pro and c_pro > c_str, "Freund (%.2f) > Kollege (%.2f) > Fremder (%.2f)" % [c_friend, c_pro, c_str])
	_check(bool(gs.assess_credibility("chloe_tourist", "tarik_mechanic", m)["stranger"]), "Fremdheit wird erkannt und mitprotokolliert")
	var base := float(gs.assess_credibility("kenji_racer", "tarik_mechanic", m, 0.0)["cred"])
	var fan := float(gs.assess_credibility("kenji_racer", "tarik_mechanic", m, 80.0)["cred"])
	var foe := float(gs.assess_credibility("kenji_racer", "tarik_mechanic", m, -60.0)["cred"])
	_check(fan < base and foe > base, "wer den Spieler mag, glaubt Schlechtes schwerer (%.2f < %.2f < %.2f)" % [fan, base, foe])
	(gs.minds["chloe_tourist"] as NPCMind).traits["agreeableness"] = 0.95
	var hi := float(gs.assess_credibility("chloe_tourist", "tarik_mechanic", m)["cred"])
	(gs.minds["chloe_tourist"] as NPCMind).traits["agreeableness"] = 0.05
	var lo := float(gs.assess_credibility("chloe_tourist", "tarik_mechanic", m)["cred"])
	_check(hi > lo, "vertraeglichere NPCs sind leichtglaeubiger (%.2f vs %.2f)" % [hi, lo])
	gs.force_tell("tarik_mechanic", "kenji_racer", inc, "tuning_lounge", 700)
	var mk := gs.find_memory("kenji_racer", inc)
	var c_hear := float(gs.assess_credibility("lena_enthusiast", "kenji_racer", mk)["cred"])
	var c_first := float(gs.assess_credibility("lena_enthusiast", "tarik_mechanic", m)["cred"])
	_check(c_hear < c_first, "Hoerensagen wirkt schwaecher als der Bericht des Opfers (%.2f < %.2f)" % [c_hear, c_first])
	sim.free()


func _test_repetition() -> void:
	print("[6] Wiederholte Informationen beeinflussen die Meinung weiter")
	var sim := _sim()
	var gs := sim.gossip
	var inc := _hit(sim, "tarik_mechanic")
	gs.force_tell("tarik_mechanic", "kenji_racer", inc, "tuning_lounge", 700)
	gs.force_tell("tarik_mechanic", "lena_enthusiast", inc, "tuning_lounge", 705)
	gs.force_tell("tarik_mechanic", "viktor_trader", inc, "tuning_lounge", 710)
	var seq: Array[float] = []
	var op: Array[float] = []
	for teller in ["kenji_racer", "lena_enthusiast", "viktor_trader"]:
		var r := gs.force_tell(teller, "chloe_tourist", inc, "marktplatz", 800 + seq.size() * 10)
		_check(not r.is_empty(), "%s erzaehlt es Chloe" % teller)
		seq.append(float(gs.find_memory("chloe_tourist", inc)["credibility"]))
		op.append(gs.opinion("chloe_tourist", 830))
	_check(seq[0] < seq[1] and seq[1] < seq[2], "Glaubwuerdigkeit steigt mit jedem weiteren Erzaehler (%.2f -> %.2f -> %.2f)" % [seq[0], seq[1], seq[2]])
	_check(op[2] < op[0], "Chloes Meinung kippt ins Negative (%.1f -> %.1f)" % [op[0], op[2]])
	_check(GossipSystem.belief_factor(seq[0]) < GossipSystem.belief_factor(seq[2]), "anfaengliche Skepsis weicht dem Glauben")
	var again := gs.force_tell("kenji_racer", "chloe_tourist", inc, "marktplatz", 830)
	_check(again.is_empty(), "derselbe Erzaehler wiederholt sich nicht sofort (Abklingzeit)")
	var d_new := seq[2] - seq[1]
	gs.force_tell("kenji_racer", "chloe_tourist", inc, "marktplatz", 830 + GossipSystem.SHARE_COOLDOWN + 10)
	var after := float(gs.find_memory("chloe_tourist", inc)["credibility"])
	_check(after > seq[2] and (after - seq[2]) < d_new, "dieselbe Quelle wirkt bei Wiederholung schwaecher als ein neuer Erzaehler")
	_check(int(gs.find_memory("chloe_tourist", inc)["times_heard"]) == 4, "Chloe hat es 4-mal gehoert, von 3 verschiedenen Erzaehlern")
	sim.free()


func _test_stance_escalation() -> void:
	print("[7] Haltung eskaliert: ignorieren, meiden, verweigern, feindselig")
	var order := ["admiring", "fond", "neutral", "unfriendly", "avoiding", "rejecting", "hostile"]
	var scores := [45.0, 20.0, 0.0, -14.0, -28.0, -45.0, -70.0]
	var ok_map := true
	for i in range(scores.size()):
		if GossipSystem.stage_for_score(float(scores[i])) != order[i]:
			ok_map = false
	_check(ok_map, "Punktestand wird eindeutig auf sieben Stufen abgebildet")
	var fu := GossipSystem.flags_for_stage("unfriendly", -14.0)
	var fa := GossipSystem.flags_for_stage("avoiding", -28.0)
	var fr := GossipSystem.flags_for_stage("rejecting", -45.0)
	var fh := GossipSystem.flags_for_stage("hostile", -70.0)
	_check(bool(fu["curt"]) and not bool(fu["avoids_player"]) and not bool(fu["refuses_favors"]), "unfreundlich: knapp, aber noch kein Meiden")
	_check(bool(fa["avoids_player"]) and bool(fa["tells_more"]) and bool(fa["refuses_friendship"]) and not bool(fa["refuses_favors"]), "misstrauisch: haelt Abstand, erzaehlt mehr, keine Freundschaft")
	_check(bool(fr["ignores_player"]) and bool(fr["refuses_favors"]) and not bool(fr["hostile"]), "ablehnend: ignoriert und verweigert Gefallen")
	_check(bool(fh["hostile"]) and bool(fh["refuses_favors"]) and not bool(fh["ignores_player"]), "feindselig: konfrontiert statt zu ignorieren")
	_check(bool(GossipSystem.flags_for_stage("unfriendly", -16.0)["complains"]) and not bool(GossipSystem.flags_for_stage("unfriendly", -11.0)["complains"]), "Beschweren beginnt ab ca. -15")
	var sim := _sim()
	_hit(sim, "rico_drifter", "alte_muehle", [], 0.6)
	_hit(sim, "heinrich_local", "marktplatz", [], 0.6)
	var sr := sim.social_stance("rico_drifter")
	var sh := sim.social_stance("heinrich_local")
	_check(float(sr["reaction_score"]) < float(sh["reaction_score"]), "Heissblut Rico (%.1f) reagiert harscher als der warmherzige Opa Heinrich (%.1f)" % [float(sr["reaction_score"]), float(sh["reaction_score"])])
	sim.report_player_incident("theft", "rico_drifter", "alte_muehle", [], 0.9)
	sim.report_player_incident("threat", "rico_drifter", "alte_muehle", [], 0.9)
	var hot := sim.social_stance("rico_drifter")
	_check(str(hot["stage"]) == "hostile" and bool((hot["flags"] as Dictionary)["hostile"]), "mehrere eigene Erlebnisse machen Rico feindselig (%.0f)" % float(hot["score"]))
	_check(not (hot["top"] as Dictionary).is_empty(), "die einflussreichste Erinnerung ist als Grund abrufbar")
	for i in range(3):
		sim.report_player_incident("help", "rico_drifter", "alte_muehle", [], 0.9)
	var calm := sim.social_stance("rico_drifter")
	_check(int(calm["rank"]) < int(hot["rank"]) and not bool((calm["flags"] as Dictionary)["refuses_favors"]), "Hilfsbereitschaft versoehnt: Rico verweigert keine Gefallen mehr (%s)" % str(calm["stage"]))
	sim.free()


func _test_positive_and_bias() -> void:
	print("[8] Positives Gerede und Negativ-Neigung")
	var sim := _sim()
	var gs := sim.gossip
	var good := sim.report_player_incident("help", "hanna_local", "cafe_lindenhof", [], 0.8, GossipSystem.who_phrases(""))
	var bad := _hit(sim, "hanna_local", "cafe_lindenhof", [], 0.8)
	var r := gs.force_tell("hanna_local", "heinrich_local", good, "cafe_lindenhof", 600)
	_check(not r.is_empty() and gs.opinion("heinrich_local", 600) > 3.0, "Gutes spricht sich auch herum: Hannas Freund Heinrich denkt besser ueber den Spieler (%.1f)" % gs.opinion("heinrich_local", 600))
	var mp := gs.find_memory("hanna_local", good)
	var mn := gs.find_memory("hanna_local", bad)
	_check(gs._tell_probability("hanna_local", "heinrich_local", mn, false) > gs._tell_probability("hanna_local", "heinrich_local", mp, false), "Schlechtes wird wahrscheinlicher weitererzaehlt als Gutes")
	var st := gs.stance_for("heinrich_local", 600)
	_check(GossipSystem.stage_rank(str(st["stage"])) <= 0, "positive Meinung fuehrt zu Neutral oder Wohlwollen (%s)" % str(st["stage"]))
	sim.free()


func _test_decay() -> void:
	print("[9] Zeitliche Entwicklung: Erinnerungen verblassen")
	var sim := _sim()
	var gs := sim.gossip
	_hit(sim, "tarik_mechanic", "tuning_lounge", [], 0.8)
	gs.step(0, [])
	var o0 := absf(gs.opinion("tarik_mechanic", 0))
	var o10 := absf(gs.opinion("tarik_mechanic", 10 * DAY))
	var o30 := absf(gs.opinion("tarik_mechanic", 30 * DAY))
	_check(absf(o10 - o0 * 0.5) < 0.5, "nach der Halbwertszeit (10 Tage) ist die Haelfte uebrig (%.1f -> %.1f)" % [o0, o10])
	_check(o30 < o0 * 0.2, "nach 30 Tagen ist der Groll weitgehend verflogen (%.1f)" % o30)
	gs.step(60 * DAY, [])
	_check(gs.memories.is_empty() and gs.incidents.is_empty(), "uralte Erinnerungen und Vorfaelle werden vergessen")
	_check(str(sim.social_stance("tarik_mechanic")["stage"]) == "neutral", "danach ist Tarik wieder neutral")
	sim.free()


func _test_organic_spread() -> void:
	print("[10] Organische Ausbreitung in der laufenden Simulation")
	var sim := _sim()
	var gs := sim.gossip
	_run_to(sim, 0, 8 * 60)
	var inc := _hit(sim, "tarik_mechanic", "meisterwerkstatt", ["heinrich_local"], 0.9)
	var t0 := sim.last_stamp
	var counts: Array[int] = []
	for hours in [3, 24, 96]:
		_run_to(sim, sim.last_stamp + 10, t0 + hours * 60)
		counts.append(int(gs.rumor_reach(inc)["holders"]))
	print("    Mitwisser nach 3 h / 1 Tag / 4 Tagen: %d / %d / %d (von %d)" % [counts[0], counts[1], counts[2], sim.minds.size()])
	_check(counts[0] <= counts[1] and counts[1] <= counts[2], "das Wissen waechst nur (kein Zurueckrollen)")
	_check(counts[2] >= 4, "das Geruecht erreicht organisch auch Unbeteiligte (mindestens 4 Mitwisser)")
	var causal := true
	var valid := true
	var hearsay := 0
	for npc in gs.memories:
		for m in (gs.memories[npc] as Array):
			if str(m["incident"]) != inc or str(m["source"]) != "heard":
				continue
			hearsay += 1
			var chain: Array = m["chain"]
			var teller := str(m["from"])
			if teller == "" or chain.size() != int(m["hops"]) + 1 or str(chain[chain.size() - 1]) != str(npc) or int(m["hops"]) > GossipSystem.MAX_HOPS:
				valid = false
			if int(m["heard_at"]) < int(m["stamp"]):
				causal = false
			var tm := gs.find_memory(teller, inc)
			if tm.is_empty() or int(tm["heard_at"]) > int(m["heard_at"]):
				causal = false
			var cr := float(m["credibility"])
			if cr < 0.0 or cr > 1.0:
				valid = false
	_check(hearsay >= 2 and valid, "alle %d Hoerensagen-Erinnerungen haben eine gueltige Quellenkette" % hearsay)
	_check(causal, "kein NPC erzaehlt etwas, das er selbst noch nicht wusste (Kausalitaet)")
	var rep := gs.reputation(sim.last_stamp)
	print("    Ruf nach 4 Tagen: %s (Gesamt %.1f, Eingeweihte %.1f, %d von %d wissen davon)" % [
		str(rep["label"]), float(rep["overall"]), float(rep["informed_mean"]), int(rep["informed"]), int(rep["citizens"])])
	_check(int(rep["informed"]) < int(rep["citizens"]), "nicht alle Buerger glauben es (%d von %d)" % [int(rep["informed"]), int(rep["citizens"])])
	_check(float(rep["overall"]) > -15.0, "ein einzelner Vorfall ruiniert nicht die ganze Stadt (Gesamtruf %.1f)" % float(rep["overall"]))
	var log_ok := true
	for e in gs.chatter_log:
		if not gs.incidents.has(str(e["incident"])) or str(e["line"]) == "":
			log_ok = false
	_check(log_ok and gs.chatter_log.size() > 0, "jede Weitergabe ist mit Zeit, Ort und Wortlaut protokolliert (%d Eintraege)" % gs.chatter_log.size())
	sim.free()


func _test_isolation() -> void:
	print("[11] Wer niemandem begegnet, erfaehrt nichts")
	var sim := _sim()
	var gs := sim.gossip
	var inc := _hit(sim, "tarik_mechanic", "tuning_lounge", [], 0.9)
	var ids: Array = []
	for id in sim.minds.keys():
		if str(id) != "special_kiki":
			ids.append(str(id))
	var places := ["cafe_lindenhof", "marktplatz", "tuning_lounge", "alte_muehle", "skyline_bar", "seoul_lotus"]
	for i in range(3 * 144):
		var pres: Array = []
		for j in range(ids.size()):
			pres.append({"id": ids[j], "place": places[(j + floori(i / 6.0)) % places.size()], "action": "socialize"})
		gs.step(i * 10, pres)
	var holders := int(gs.rumor_reach(inc)["holders"])
	_check(gs.memories_of("special_kiki").is_empty() and gs.opinion("special_kiki", 3 * DAY) == 0.0,
		"Kiki war nie dabei und hat nichts mitbekommen (Mitwisser insgesamt: %d)" % holders)
	_check(holders >= 3, "waehrenddessen verbreitet es sich unter denen, die sich treffen")
	sim.free()


func _test_persistence() -> void:
	print("[12] Speichern, Laden, Determinismus")
	var total := 3 * DAY
	var half := (total / 2 / 10) * 10
	var a := _sim()
	_run_to(a, 0, 480)
	_hit(a, "tarik_mechanic", "meisterwerkstatt", ["hanna_local"], 0.9)
	_run_to(a, 490, total)
	var b := _sim()
	_run_to(b, 0, 480)
	_hit(b, "tarik_mechanic", "meisterwerkstatt", ["hanna_local"], 0.9)
	_run_to(b, 490, half)
	b.save_state()
	var c := _sim()
	c.load_state()
	_check(_same(c.gossip.to_dict(), b.gossip.to_dict()), "Gerede-Zustand ueberlebt Speichern/Laden unveraendert (JSON-Rundlauf)")
	_check(_same(c.graph.to_dict(), b.graph.to_dict()), "Beziehungsgraph ueberlebt Speichern/Laden unveraendert")
	_run_to(c, half + 10, total)
	_check(_same(c.gossip.to_dict(), a.gossip.to_dict()), "Lauf mit Speichern/Laden in der Mitte endet identisch zum Lauf am Stueck (Gerede)")
	_check(_same(c.graph.to_dict(), a.graph.to_dict()), "... und identisch im Beziehungsgraphen")
	_check(a.gossip.chatter_log.size() > 0 and a.gossip.memories.size() >= 3, "der Vergleich ist nicht trivial (%d Mitwisser)" % a.gossip.memories.size())
	var d := _sim()
	b.begin_async_save()
	var guard := 0
	while not b.async_save_step() and guard < 100:
		guard += 1
	d.load_state()
	_check(_same(d.gossip.to_dict(), b.gossip.to_dict()) and _same(d.graph.to_dict(), b.graph.to_dict()), "auch das schrittweise Speichern enthaelt das soziale Netz")
	var f := FileAccess.open(TEST_SAVE, FileAccess.READ)
	var parsed: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	parsed.erase("social")
	var f2 := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f2.store_string(JSON.stringify(parsed))
	f2.close()
	var e := _sim()
	e.load_state()
	_check(e.gossip.memories.is_empty() and e.graph.edge_count() >= 40, "alte Speicherstaende ohne soziales Netz laden problemlos (Startbeziehungen bleiben)")
	var fresh := _sim()
	var edges_fresh := fresh.graph.edge_count()
	a.reset_all()
	_check(a.gossip.memories.is_empty() and a.gossip.incidents.is_empty() and a.graph.edge_count() == edges_fresh, "Neues Spiel setzt Gerede zurueck und saet den Graphen neu")
	for n in [a, b, c, d, e, fresh]:
		n.free()


func _test_texts() -> void:
	print("[13] Aussagen der NPCs")
	var sim := _sim()
	var gs := sim.gossip
	var inc := _hit(sim, "tarik_mechanic", "tuning_lounge", ["hanna_local"], 0.8)
	var mt := gs.find_memory("tarik_mechanic", inc)
	var line := gs.compose_line(mt, "tarik_mechanic", 20)
	print("    Opfer:       \"%s\"" % line)
	_check(line.begins_with("Pass auf den Typen mit dem Ferrari F8") and line.contains("umgefahren") and line.contains("vorhin"), "Opfer: Pass auf den Typen mit dem Auto auf! Der hat mich vorhin umgefahren!")
	var mh := gs.find_memory("hanna_local", inc)
	var wl := gs.compose_line(mh, "hanna_local", DAY + 60)
	print("    Augenzeugin: \"%s\"" % wl)
	_check(wl.contains("Tarik Kaya") and wl.contains("gestern"), "Augenzeugin nennt das Opfer und die Zeit (gestern)")
	gs.force_tell("hanna_local", "heinrich_local", inc, "marktplatz", 100)
	var mhe := gs.find_memory("heinrich_local", inc)
	var hl := gs.compose_line(mhe, "heinrich_local", 200)
	print("    Hoerensagen: \"%s\"" % hl)
	_check(hl.contains("Hanna Lindner") and hl.contains("Tarik Kaya"), "Hoerensagen nennt die Quelle (Hanna) und das Opfer")
	var rl := gs.reason_line(mhe, 200)
	print("    Begruendung: \"%s\"" % rl)
	_check(rl.begins_with("Man erzaehlt sich") and not rl.contains("mich"), "gegenueber dem Spieler wird Hoerensagen als solches benannt")
	_check(gs.reason_line(mt, 20).begins_with("Du hast mich"), "Opfer begruendet aus eigener Erfahrung")
	_check(gs.compose_reply(mhe, "heinrich_local", 0.9) != gs.compose_reply(mhe, "heinrich_local", 0.1), "Zuhoerer reagiert je nach Glaubwuerdigkeit unterschiedlich")
	_check(GossipSystem.when_text(0, 30) == "vorhin" and GossipSystem.when_text(0, 600) == "heute" and GossipSystem.when_text(0, DAY + 5) == "gestern"
		and GossipSystem.when_text(0, 3 * DAY) == "vor ein paar Tagen" and GossipSystem.when_text(0, 12 * DAY) == "neulich", "Zeitangaben: vorhin / heute / gestern / vor ein paar Tagen / neulich")
	var all_kinds := true
	for kind in GossipSystem.KINDS:
		var iid := sim.report_player_incident(str(kind), "tarik_mechanic", "tuning_lounge", ["hanna_local"], 0.5)
		for who in ["tarik_mechanic", "hanna_local"]:
			if gs.compose_line(gs.find_memory(who, iid), who, 100) == "" or gs.reason_line(gs.find_memory(who, iid), 100) == "":
				all_kinds = false
	_check(all_kinds, "alle %d Vorfallarten haben Aussagen fuer Opfer und Augenzeugen" % GossipSystem.KINDS.size())
	sim.free()
