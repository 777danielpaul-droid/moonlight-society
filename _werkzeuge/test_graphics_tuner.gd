extends SceneTree
## Test der AUTO-Logik des GraphicsTuner (ohne Fenster, ohne Szene).
## Start:  godot --headless --path . -s _werkzeuge/test_graphics_tuner.gd

const TARGET := 16.67

var _fails := 0
var _checks := 0
var _t: GDScript


func _initialize() -> void:
	quit(_run())


func _check(name: String, cond: bool) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FEHLER: ", name)


func _decide(level: int, ceiling: int, g_dn: float, d_dn: float, g_up: float, d_up: float, full: bool, since: float) -> int:
	return int(_t.call("decide", level, ceiling, g_dn, d_dn, g_up, d_up, full, since, TARGET))


func _eval(level: int, scale: float, cap: float, gd: float, dd: float, gu: float, du: float, n: int, since_l: float, since_s: float) -> Dictionary:
	return _t.call("evaluate_step", level, 2, scale, cap, gd, dd, gu, du, n, since_l, since_s, TARGET)


## Simuliert AUTO sekundengenau. costs = GPU-ms je Stufe [low, medium, high] bei Aufloesung 0.85; Kosten wachsen mit
## dem Quadrat der Aufloesung. Rueckgabe: [Stufe, Stufenwechsel, Aufloesung, Aufloesungswechsel]
func _simulate(costs: Array, start: int, seconds: int) -> Array:
	var level := start
	var ceiling := 2
	var cap := 0.70 if level == 0 else 0.85
	var scale := cap
	var since_l := 0.0
	var since_s := 0.0
	var l_changes := 0
	var s_changes := 0
	var hist: Array = []
	for sec in range(seconds):
		since_l += 1.0
		since_s += 1.0
		var g: float = float(costs[level]) * pow(scale / 0.85, 2.0)
		var d := maxf(g, TARGET) # mit V-Sync: Frame-Zeit nie unter dem Takt
		hist.append([g, d])
		while hist.size() > 25:
			hist.pop_front()
		if hist.size() < 6:
			continue
		var gd := 0.0
		var dd := 0.0
		for i in range(hist.size() - 6, hist.size()):
			gd += float(hist[i][0])
			dd += float(hist[i][1])
		gd /= 6.0
		dd /= 6.0
		var gu := 0.0
		var du := 0.0
		for h in hist:
			gu += float(h[0])
			du += float(h[1])
		gu /= float(hist.size())
		du /= float(hist.size())
		var r: Dictionary = _t.call("evaluate_step", level, ceiling, scale, cap, gd, dd, gu, du, hist.size(), since_l, since_s, TARGET)
		var ns := float(r["scale"])
		var st := int(r["level"])
		if absf(ns - scale) > 0.0001:
			scale = ns
			since_s = 0.0
			hist.clear()
			s_changes += 1
			continue
		if st != 0:
			level += st
			if st < 0:
				ceiling = level
				cap = 0.70 if level == 0 else 0.85
				scale = minf(scale, cap)
			else:
				cap = 0.85
				scale = cap
			since_l = 0.0
			since_s = 0.0
			hist.clear()
			l_changes += 1
	return [level, l_changes, scale, s_changes]


func _run() -> int:
	_t = load("res://scripts/world/graphics_tuner.gd") as GDScript

	# Hardware-Schaetzung
	_check("M4 Pro -> medium", str(_t.call("guess_level", "Apple M4 Pro", "Apple M4 Pro")) == "medium")
	_check("M3 Max -> high", str(_t.call("guess_level", "Apple M3 Max", "Apple M3 Max")) == "high")
	_check("M1 -> medium", str(_t.call("guess_level", "Apple M1", "Apple M1")) == "medium")
	_check("RTX 4070 -> high", str(_t.call("guess_level", "NVIDIA GeForce RTX 4070", "AMD Ryzen 7")) == "high")
	_check("Intel UHD -> low", str(_t.call("guess_level", "Intel(R) UHD Graphics 620", "Intel Core i5")) == "low")
	_check("unbekannt -> medium", str(_t.call("guess_level", "Foo GPU", "Bar CPU")) == "medium")

	# Stufenwechsel (Ziel 16,67 ms)
	_check("ueberlastet auf high -> runter", _decide(2, 2, 20.0, 20.0, 20.0, 20.0, false, 30.0) == -1)
	_check("Abkuehlzeit nach Wechsel -> bleiben", _decide(2, 2, 20.0, 20.0, 20.0, 20.0, false, 5.0) == 0)
	_check("niedrigste Stufe bleibt", _decide(0, 2, 30.0, 40.0, 30.0, 40.0, true, 99.0) == 0)
	_check("CPU-Engpass (Frame 21 ms, GPU 10 ms) -> runter", _decide(2, 2, 10.0, 21.0, 10.0, 21.0, false, 30.0) == -1)
	_check("viel Luft -> hoch", _decide(1, 2, 7.0, 16.7, 7.0, 16.7, true, 70.0) == 1)
	_check("Deckel nach Ueberlast -> nicht hoch", _decide(1, 1, 7.0, 16.7, 7.0, 16.7, true, 70.0) == 0)
	_check("Fenster noch nicht voll -> nicht hoch", _decide(1, 2, 7.0, 16.7, 7.0, 16.7, false, 70.0) == 0)
	_check("zu frueh nach Wechsel -> nicht hoch", _decide(1, 2, 7.0, 16.7, 7.0, 16.7, true, 30.0) == 0)
	_check("nur etwas Luft (GPU 12 ms) -> nicht hoch", _decide(1, 2, 12.0, 16.7, 12.0, 16.7, true, 70.0) == 0)
	_check("hoechste Stufe bleibt", _decide(2, 2, 5.0, 16.7, 5.0, 16.7, true, 99.0) == 0)
	_check("MITTEL bei 19 ms bleibt MITTEL (Effekte erhalten)", _decide(1, 2, 19.0, 19.5, 19.0, 19.5, true, 99.0) == 0)
	_check("MITTEL bei 22 ms (echtes Ruckeln) -> NIEDRIG", _decide(1, 2, 22.0, 22.0, 22.0, 22.0, false, 30.0) == -1)
	_check("MITTEL mit Frame-Zeit 26 ms -> NIEDRIG", _decide(1, 2, 14.0, 26.0, 14.0, 26.0, false, 30.0) == -1)
	_check("NIEDRIG bei GPU 13 ms -> wieder MITTEL", _decide(0, 2, 13.0, 16.7, 13.0, 16.7, true, 70.0) == 1)
	_check("NIEDRIG bei GPU 14,5 ms -> bleibt", _decide(0, 2, 14.5, 16.7, 14.5, 16.7, true, 70.0) == 0)

	# Gesamtentscheidung: Aufloesung zuerst
	var a := _eval(2, 0.85, 0.85, 20.0, 20.0, 20.0, 20.0, 8, 99.0, 99.0)
	_check("Druck: zuerst Aufloesung runter (0.80), Stufe bleibt", absf(float(a["scale"]) - 0.80) < 0.001 and int(a["level"]) == 0)
	var b := _eval(2, 0.70, 0.85, 20.0, 20.0, 20.0, 20.0, 8, 99.0, 99.0)
	_check("Aufloesung am Boden: jetzt Stufe runter", absf(float(b["scale"]) - 0.70) < 0.001 and int(b["level"]) == -1)
	var c := _eval(2, 0.85, 0.85, 10.0, 30.0, 10.0, 30.0, 8, 99.0, 99.0)
	_check("CPU-Engpass (GPU unauffaellig): Stufe runter, ohne Aufloesung zu opfern", int(c["level"]) == -1 and absf(float(c["scale"]) - 0.85) < 0.001)
	var d := _eval(1, 0.75, 0.85, 7.0, 16.7, 7.0, 16.7, 25, 99.0, 99.0)
	_check("viel Luft bei reduzierter Aufloesung: zuerst Aufloesung hoch", absf(float(d["scale"]) - 0.80) < 0.001 and int(d["level"]) == 0)
	var e := _eval(1, 0.85, 0.85, 7.0, 16.7, 7.0, 16.7, 25, 99.0, 99.0)
	_check("viel Luft bei voller Aufloesung: Stufe hoch", int(e["level"]) == 1)
	var f := _eval(2, 0.85, 0.85, 20.0, 20.0, 20.0, 20.0, 8, 99.0, 3.0)
	_check("Aufloesungs-Pause nach Aenderung: nichts tun, Stufe wartet auf die Aufloesung", absf(float(f["scale"]) - 0.85) < 0.001 and int(f["level"]) == 0)

	# Verlaeufe
	var weak := _simulate([12.0, 32.0, 40.0], 2, 1200)
	_check("sehr schwach: Aufloesung am Boden, dann bis NIEDRIG", int(weak[0]) == 0 and int(weak[1]) == 2 and absf(float(weak[2]) - 0.70) < 0.001)
	var ok := _simulate([10.0, 17.0, 24.0], 2, 1200)
	_check("ausreichend: HOCH zu schwer -> MITTEL, Aufloesung 0.70-0.80", int(ok[0]) == 1 and int(ok[1]) == 1 and float(ok[2]) >= 0.699 and float(ok[2]) <= 0.801)
	var mid := _simulate([9.0, 13.0, 18.0], 2, 1200)
	_check("mittel: bleibt HOCH, nur Aufloesung auf 0.75 (Effekte erhalten)", int(mid[0]) == 2 and int(mid[1]) == 0 and absf(float(mid[2]) - 0.75) < 0.001 and int(mid[3]) == 2)
	var stuck := _simulate([12.0, 17.0, 24.0], 0, 1200)
	_check("haengt auf NIEDRIG (alter Spielstand), erholt sich auf MITTEL", int(stuck[0]) == 1 and int(stuck[1]) == 1)
	var strong := _simulate([6.0, 8.0, 10.0], 0, 1200)
	_check("stark: landet auf HOCH bei voller Aufloesung", int(strong[0]) == 2 and int(strong[1]) == 2 and absf(float(strong[2]) - 0.85) < 0.001)
	var edge := _simulate([6.0, 9.5, 16.0], 1, 1500)
	_check("Grenzfall: HOCH probiert, bleibt mit leicht reduzierter Aufloesung", int(edge[0]) == 2 and int(edge[1]) == 1 and int(edge[3]) <= 2)
	var steady := _simulate([6.0, 9.0, 14.0], 0, 1500)
	_check("stabil auf HOCH bei GPU 14 ms (kein Flattern)", int(steady[0]) == 2 and int(steady[1]) == 2 and int(steady[3]) == 0)

	print("TEST GraphicsTuner: %d Pruefungen, %d Fehler" % [_checks, _fails])
	return 0 if _fails == 0 else 1
