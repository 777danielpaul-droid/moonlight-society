extends SceneTree
## Szenen-Profil: welche Unterteile der Stadt kosten bei Nacht die meiste GPU-Zeit?
## Blendet Teilbaeume unter "CityBuilder" (Tiefe 1 und 2) nacheinander aus und misst gegen die Grundlinie
## (8 Phasen je Teil: A B B A A B B A; Nachtszene 22:00 eingefroren, V-Sync aus, AUTO aus). Zusaetzlich: FSR2 gegen
## einfache Hochskalierung.
## Start:  _werkzeuge/bench_scene_parts.sh      (dauert ca. 8-10 Minuten)
## Ergebnis: Konsole und _werkzeuge/bench_scene_parts_ergebnis.txt

const WARMUP := 300
const SETTLE := 40
const SAMPLES := 150
const FREEZE_HOUR := 22.0
const MAX_CANDIDATES := 12
const MIN_MESHES := 20
const MIN_LIGHTS := 3
const SKIP_NAMES := ["EnvironmentController", "GraphicsTuner", "LightBudget"]
const OUT_PATH := "res://_werkzeuge/bench_scene_parts_ergebnis.txt"

var _main: Node
var _frame := 0
var _phase := -1
var _phase_frame := 0
var _plan: Array = [] # je Phase: [test_index, ist_test]
var _tests: Array = [] # je Test: {"name", "node", "meshes", "lights", "kind"}
var _dts := PackedFloat64Array()
var _warm_dts: Array = []
var _gpu := 0.0
var _draw := 0.0
var _lines: PackedStringArray = []
var _avgs: Array = []
var _undo: Array[Callable] = []


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _log(s: String) -> void:
	print(s)
	_lines.append(s)


func _find_by_script(n: Node, file_name: String) -> Node:
	var s := n.get_script() as Script
	if s != null and s.resource_path.ends_with(file_name):
		return n
	for c in n.get_children():
		var r := _find_by_script(c, file_name)
		if r != null:
			return r
	return null


func _count(n: Node, counts: Array) -> void:
	if n is MeshInstance3D:
		counts[0] += 1
	if n is Light3D and not (n is DirectionalLight3D):
		counts[1] += 1
	for c in n.get_children():
		_count(c, counts)


func _gather() -> void:
	var found: Array = []
	var city := _main.get_node_or_null("CityBuilder")
	if city == null:
		city = _main
	for c1 in city.get_children():
		_consider(c1, str(c1.name), found)
		for c2 in c1.get_children():
			_consider(c2, "%s/%s" % [str(c1.name), str(c2.name)], found)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["meshes"]) + 20 * int(a["lights"]) > int(b["meshes"]) + 20 * int(b["lights"]))
	for i in range(mini(MAX_CANDIDATES, found.size())):
		_tests.append(found[i])
	_tests.append({"name": "FSR2 -> einfache Hochskalierung (gleiche Aufloesung)", "node": null, "meshes": 0, "lights": 0, "kind": "fsr"})
	for i in range(_tests.size()):
		# Acht Phasen je Test: Grundlinie, Test, Test, Grundlinie, Grundlinie, Test, Test, Grundlinie
		for flag in [false, true, true, false, false, true, true, false]:
			_plan.append([i, flag])


func _consider(n: Node, path: String, found: Array) -> void:
	if not (n is Node3D) or SKIP_NAMES.has(str(n.name)):
		return
	var counts := [0, 0]
	_count(n, counts)
	if counts[0] >= MIN_MESHES or counts[1] >= MIN_LIGHTS:
		found.append({"name": path, "node": n, "meshes": counts[0], "lights": counts[1], "kind": "hide"})


func _apply(test: Dictionary) -> void:
	if str(test["kind"]) == "fsr":
		var old_mode := root.scaling_3d_mode
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		_undo.append(func() -> void: root.scaling_3d_mode = old_mode)
	else:
		var n := test["node"] as Node3D
		if is_instance_valid(n):
			var old := n.visible
			n.visible = false
			_undo.append(func() -> void:
				if is_instance_valid(n):
					n.visible = old)


func _revert() -> void:
	for u in _undo:
		u.call()
	_undo.clear()


func _begin_phase() -> void:
	_phase += 1
	_phase_frame = 0
	_dts.clear()
	_gpu = 0.0
	_draw = 0.0
	var p: Array = _plan[_phase]
	if bool(p[1]):
		_apply(_tests[int(p[0])])


func _end_phase() -> void:
	var sum := 0.0
	for d in _dts:
		sum += d
	var cnt := float(_dts.size())
	_avgs.append([sum / cnt * 1000.0, _gpu / cnt, _draw / cnt])
	_revert()


func _mean(p: Array, ids: Array, col: int) -> float:
	var s := 0.0
	for i in ids:
		s += float(p[int(i)][col])
	return s / float(ids.size())


## Spannweite (groesster minus kleinster Wert) der gewaehlten Phasen: ehrliches Mass fuer das Messrauschen.
func _spread(p: Array, ids: Array, col: int) -> float:
	var lo := INF
	var hi := -INF
	for i in ids:
		lo = minf(lo, float(p[int(i)][col]))
		hi = maxf(hi, float(p[int(i)][col]))
	return hi - lo


func _finish() -> void:
	_log("")
	_log("Teil der Szene | Meshes | Lichter | Grundlinie | ohne diesen Teil | Ersparnis | GPU-Ersparnis | Streuung | Draw-Calls gespart")
	var rows: Array = []
	for i in range(_tests.size()):
		var p := _avgs.slice(i * 8, i * 8 + 8)
		var base_ids := [0, 3, 4, 7]
		var test_ids := [1, 2, 5, 6]
		var base := _mean(p, base_ids, 0)
		var test := _mean(p, test_ids, 0)
		var gb := _mean(p, base_ids, 1)
		var gt := _mean(p, test_ids, 1)
		var dcb := _mean(p, base_ids, 2)
		var dct := _mean(p, test_ids, 2)
		var noise := maxf(_spread(p, base_ids, 0), _spread(p, test_ids, 0))
		rows.append({"t": _tests[i], "base": base, "test": test, "saving": base - test, "gpu": gb - gt, "noise": noise, "dc": dcb - dct})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["saving"]) > float(b["saving"]))
	for r in rows:
		var t: Dictionary = r["t"]
		_log("%-52s | %5d | %4d | %6.2f ms | %6.2f ms | %+6.2f ms | %+6.2f ms | +-%.2f | %5.0f" % [
			str(t["name"]), int(t["meshes"]), int(t["lights"]), float(r["base"]), float(r["test"]), float(r["saving"]),
			float(r["gpu"]), float(r["noise"]), float(r["dc"])])
	_log("")
	_log("Belastbar ist nur, was deutlich ueber der Streuung liegt. Teile ueberlappen (Eltern/Kinder), die Werte duerfen nicht addiert werden.")
	var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string("\n".join(_lines) + "\n")
		out.close()


func _process(delta: float) -> bool:
	_frame += 1
	if _frame == 5:
		# Fenster im Vordergrund halten: ein verdecktes Fenster wird von macOS gedrosselt und liefert falsche Zeiten.
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
		DisplayServer.window_move_to_foreground()
	if _frame > WARMUP - 60 and _frame < WARMUP:
		_warm_dts.append(delta)
	if _frame < WARMUP:
		if _frame == 30:
			var ec := _find_by_script(_main, "environment_controller.gd")
			if ec != null:
				ec.set("time_speed_hours_per_sec", 0.0)
				ec.set("time_of_day", FREEZE_HOUR)
			var gs := root.get_node_or_null("GameState")
			if gs != null:
				gs.settings["graphics_quality"] = "medium" # AUTO aus, damit die Aufloesung waehrend der Messung konstant bleibt
				gs.settings_changed.emit()
		return false
	if _frame == WARMUP:
		var warm := 0.0
		for d in _warm_dts:
			warm += d
		var warm_ms := warm / maxf(1.0, float(_warm_dts.size())) * 1000.0
		if warm_ms < 10.0:
			_log("ABBRUCH: Das Fenster wird offenbar nicht gerendert (Frame-Zeit %.1f ms, in dieser Szene sind es sonst 17+ ms)." % warm_ms)
			_log("Meist ist der Bildschirm gesperrt oder das Fenster verdeckt. Bitte entsperren und noch einmal starten.")
			quit(2)
			return true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		_gather()
		_log("=== Szenen-Profil (V-Sync aus, %.0f:00 eingefroren, AUTO aus, Aufloesung %.2f) ===" % [FREEZE_HOUR, root.scaling_3d_scale])
		_log("%d Tests (je 8 Phasen)" % _tests.size())
		_begin_phase()
		return false
	_phase_frame += 1
	if _phase_frame > SETTLE:
		var rid := root.get_viewport_rid()
		_dts.append(delta)
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		_draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if _phase_frame >= SETTLE + SAMPLES:
		_end_phase()
		if _phase + 1 >= _plan.size():
			_finish()
			quit()
			return true
		_begin_phase()
	return false
