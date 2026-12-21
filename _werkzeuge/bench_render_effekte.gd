extends SceneTree
## Render-Profil Teil 2 (robust): misst Einzelmassnahmen gegen die Grundlinie.
## - Tageszeit wird eingefroren (22:00, Nachtszene mit eingeschalteten Lichtern = ungünstigster Fall).
## - Jeder Test laeuft als Grundlinie, Test, Test, Grundlinie (ABBA), damit langsame Drift herausfaellt.
## - V-Sync ist waehrend der Messung aus. Aenderungen gelten nur waehrend der jeweiligen Phase.
## Start (mit Fenster, ca. 2-3 Minuten):  _werkzeuge/bench_render_effekte.sh
## Ergebnis: Konsole und _werkzeuge/bench_render_effekte_ergebnis.txt

const WARMUP := 300
const SETTLE := 45
const SAMPLES := 150
const FREEZE_HOUR := 22.0
const OUT_PATH := "res://_werkzeuge/bench_render_effekte_ergebnis.txt"

# [Schluessel, Anzeigename]
const TESTS: Array = [
	["ssil", "SSIL (indirektes Licht) aus"],
	["volfog", "Volumetrischer Nebel aus"],
	["ssr", "SSR (Spiegelungen) aus"],
	["fx_all", "SSIL + Volumetrik + SSR zusammen aus"],
]

const ENV_PROPS := {
	"ssao": ["ssao_enabled"],
	"ssil": ["ssil_enabled"],
	"volfog": ["volumetric_fog_enabled"],
	"ssr": ["ssr_enabled"],
	"fx_all": ["ssil_enabled", "volumetric_fog_enabled", "ssr_enabled"],
}

var _main: Node
var _frame := 0
var _phase := -1
var _phase_frame := 0
var _plan: Array = [] # je Phase: [Schluessel, Test-Index]
var _dts := PackedFloat64Array()
var _gpu := 0.0
var _cpu := 0.0
var _draw := 0.0
var _lines: PackedStringArray = []
var _saved: Array = []
var _undo: Array[Callable] = []
var _phase_avgs: Array = [] # je Phase: [ms, gpu, cpu, draw]


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	for i in range(TESTS.size()):
		var key: String = (TESTS[i] as Array)[0]
		_plan.append(["base", i])
		_plan.append([key, i])
		_plan.append([key, i])
		_plan.append(["base", i])


func _log(s: String) -> void:
	print(s)
	_lines.append(s)


func _collect(n: Node, lights: Array, envs: Array) -> void:
	if n is Light3D:
		lights.append(n)
	if n is WorldEnvironment and (n as WorldEnvironment).environment != null:
		envs.append((n as WorldEnvironment).environment)
	for c in n.get_children():
		_collect(c, lights, envs)


func _find_by_script(n: Node, file_name: String) -> Node:
	var s := n.get_script() as Script
	if s != null and s.resource_path.ends_with(file_name):
		return n
	for c in n.get_children():
		var r := _find_by_script(c, file_name)
		if r != null:
			return r
	return null


func _apply(key: String) -> void:
	if key == "base":
		return
	var lights: Array = []
	var envs: Array = []
	_collect(_main, lights, envs)
	if ENV_PROPS.has(key):
		var props: Array = ENV_PROPS[key]
		for e in envs:
			for prop in props:
				_saved.append([e, str(prop), e.get(str(prop))])
				e.set(str(prop), false)
	elif key == "taa":
		_saved.append([root, "use_taa", root.use_taa])
		root.use_taa = false
	elif key == "fade_off":
		var lb := _find_by_script(_main, "light_budget.gd")
		if lb != null:
			lb.call("set_enabled", false)
			_undo.append(func() -> void: lb.call("set_enabled", true))
	elif key == "ssao_q1" or key == "ssao_q0":
		var q := RenderingServer.ENV_SSAO_QUALITY_LOW if key == "ssao_q1" else RenderingServer.ENV_SSAO_QUALITY_VERY_LOW
		RenderingServer.environment_set_ssao_quality(q, true, 0.5, 2, 50.0, 300.0)
		_undo.append(func() -> void:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0))
	elif key == "sun_lean":
		for l in lights:
			if l is DirectionalLight3D:
				var sun := l as DirectionalLight3D
				var old_mode := sun.directional_shadow_mode
				var old_dist := sun.directional_shadow_max_distance
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 80.0 if old_dist <= 0.0 else minf(old_dist, 80.0)
				_undo.append(func() -> void:
					if is_instance_valid(sun):
						sun.directional_shadow_mode = old_mode
						sun.directional_shadow_max_distance = old_dist)


func _revert() -> void:
	for s in _saved:
		var obj: Object = s[0]
		if is_instance_valid(obj):
			obj.set(s[1], s[2])
	_saved.clear()
	for u in _undo:
		u.call()
	_undo.clear()


func _begin_phase() -> void:
	_phase += 1
	_phase_frame = 0
	_dts.clear()
	_gpu = 0.0
	_cpu = 0.0
	_draw = 0.0
	_apply(str((_plan[_phase] as Array)[0]))


func _end_phase() -> void:
	var sum := 0.0
	for d in _dts:
		sum += d
	var cnt := float(_dts.size())
	_phase_avgs.append([sum / cnt * 1000.0, _gpu / cnt, _cpu / cnt, _draw / cnt])
	_revert()


func _finish() -> void:
	_log("")
	_log("Test | Grundlinie (2x) | Test (2x) | Differenz | GPU-Differenz | Streuung innerhalb Paar")
	for i in range(TESTS.size()):
		var p := _phase_avgs.slice(i * 4, i * 4 + 4)
		var b1: float = p[0][0]
		var t1: float = p[1][0]
		var t2: float = p[2][0]
		var b2: float = p[3][0]
		var base := (b1 + b2) / 2.0
		var test := (t1 + t2) / 2.0
		var gpu_d: float = (float(p[1][1]) + float(p[2][1])) / 2.0 - (float(p[0][1]) + float(p[3][1])) / 2.0
		var noise := maxf(absf(b1 - b2), absf(t1 - t2))
		_log("%-48s | %6.2f ms | %6.2f ms | %+6.2f ms (%+5.1f %%) | %+6.2f ms | +-%.2f ms" % [
			str((TESTS[i] as Array)[1]), base, test, test - base, (test - base) / base * 100.0, gpu_d, noise])
	_log("")
	_log("Ein Ergebnis ist nur belastbar, wenn die Differenz deutlich groesser ist als die Streuung innerhalb des Paars.")
	_log("Ziel fuer stabile 60 FPS: unter 16,7 ms pro Frame.")
	var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string("\n".join(_lines) + "\n")
		out.close()


func _process(delta: float) -> bool:
	_frame += 1
	if _frame < WARMUP:
		if _frame == 30:
			var ec := _find_by_script(_main, "environment_controller.gd")
			if ec != null:
				ec.set("time_speed_hours_per_sec", 0.0)
				ec.set("time_of_day", FREEZE_HOUR)
		return false
	if _frame == WARMUP:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		var lights: Array = []
		var envs: Array = []
		_collect(_main, lights, envs)
		var spot_omni := 0
		for l in lights:
			if not (l is DirectionalLight3D):
				spot_omni += 1
		var lb := _find_by_script(_main, "light_budget.gd")
		var tuned := int(lb.call("tuned_count")) if lb != null else -1
		_log("=== Render-Profil Teil 2, robust (V-Sync aus, Tageszeit %.0f:00 eingefroren) ===" % FREEZE_HOUR)
		_log("Lichter: %d, davon Punkt-/Spotlichter: %d, davon vom Licht-Budget gesteuert: %d" % [lights.size(), spot_omni, tuned])
		_begin_phase()
		return false
	_phase_frame += 1
	if _phase_frame > SETTLE:
		var rid := root.get_viewport_rid()
		_dts.append(delta)
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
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
