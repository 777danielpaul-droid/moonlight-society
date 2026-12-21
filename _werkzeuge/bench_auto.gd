extends SceneTree
## AUTO-Praxistest: laesst die Hauptszene mit Fenster (V-Sync wie im Spiel) in der Stufe AUTO laufen und protokolliert,
## wie der GraphicsTuner Aufloesung und Stufe nachregelt. Nachtszene 22:00 eingefroren (ungünstigster Fall).
## Start:  _werkzeuge/bench_auto.sh      (dauert ca. 3 Minuten)
## Ergebnis: Konsole und _werkzeuge/bench_auto_ergebnis.txt

const FREEZE_HOUR := 22.0
const RUN_SECONDS := 170.0
const REPORT_EVERY := 10.0
const OUT_PATH := "res://_werkzeuge/bench_auto_ergebnis.txt"

var _main: Node
var _tuner: Node
var _t := 0.0
var _next_report := REPORT_EVERY
var _frames: Array = [] # Frame-Zeiten (ms) seit letztem Report
var _all: Array = [] # [t, delta_ms]
var _lines: PackedStringArray = []
var _last_scale := -1.0
var _hitch_watch := 0
var _hitch_max := 0.0
var _hitches: Array = []


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _find_by_script(n: Node, file_name: String) -> Node:
	var s := n.get_script() as Script
	if s != null and s.resource_path.ends_with(file_name):
		return n
	for c in n.get_children():
		var r := _find_by_script(c, file_name)
		if r != null:
			return r
	return null


func _log(s: String) -> void:
	print(s)
	_lines.append(s)


func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += float(v)
	return s / float(a.size())


func _process(delta: float) -> bool:
	_t += delta
	if _tuner == null:
		if _t > 0.5:
			_tuner = _find_by_script(_main, "graphics_tuner.gd")
			DisplayServer.window_move_to_foreground()
			var ec := _find_by_script(_main, "environment_controller.gd")
			if ec != null:
				ec.set("time_speed_hours_per_sec", 0.0)
				ec.set("time_of_day", FREEZE_HOUR)
			_log("=== AUTO-Praxistest (V-Sync %d, Nachtszene %.0f:00, Fenster im Vordergrund: %s) ===" % [
				DisplayServer.window_get_vsync_mode(), FREEZE_HOUR, str(DisplayServer.window_is_focused())])
			if _tuner == null:
				_log("FEHLER: GraphicsTuner nicht gefunden")
				quit(1)
				return true
			_log("Zeit | Stufe | Aufloesung | FPS (Mittel) | schlechtester Frame | GPU ms")
		return false
	var ms := delta * 1000.0
	_frames.append(ms)
	_all.append([_t, ms])
	var sc := float(_tuner.call("current_scale"))
	if _last_scale >= 0.0 and absf(sc - _last_scale) > 0.0001:
		_hitch_watch = 30
		_hitch_max = 0.0
	_last_scale = sc
	if _hitch_watch > 0:
		_hitch_max = maxf(_hitch_max, ms)
		_hitch_watch -= 1
		if _hitch_watch == 0:
			_hitches.append(_hitch_max)
	if _t >= _next_report:
		_next_report += REPORT_EVERY
		var avg_ms := _avg(_frames)
		var worst := 0.0
		for f in _frames:
			worst = maxf(worst, float(f))
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		_log("%4.0f s | %-6s | %.2f | %5.1f | %6.1f ms | %5.1f" % [_t, str(_tuner.call("current_level")), sc, 1000.0 / avg_ms, worst, gpu])
		_frames.clear()
	if _t >= RUN_SECONDS:
		_finish()
		quit()
		return true
	return false


func _finish() -> void:
	var early: Array = []
	var late: Array = []
	for e in _all:
		if float(e[0]) >= 22.0 and float(e[0]) < 42.0:
			early.append(e[1])
		if float(e[0]) >= RUN_SECONDS - 40.0:
			late.append(e[1])
	_log("")
	_log("FPS vorher (22-42 s, AUTO hat noch kaum geregelt): %.1f | nachher (letzte 40 s): %.1f" % [1000.0 / _avg(early), 1000.0 / _avg(late)])
	if _hitches.is_empty():
		_log("Aufloesungswechsel waehrend des Tests: keine")
	else:
		var worst := 0.0
		for h in _hitches:
			worst = maxf(worst, float(h))
		_log("Aufloesungswechsel: %d, schlechtester Frame direkt danach: %.0f ms" % [_hitches.size(), worst])
	var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string("\n".join(_lines) + "\n")
		out.close()
