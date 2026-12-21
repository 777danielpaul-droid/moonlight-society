extends SceneTree
## Render-Profil der Stadt: schaltet einzelne Dinge testweise ab und misst, was sich aendert.
## Misst Frame-Zeit sowie CPU- und GPU-Renderzeit getrennt. Aenderungen gelten nur waehrend der Messung.
## Start (mit Fenster, ca. 1-2 Minuten):  _werkzeuge/bench_render.sh
## Ergebnis: Konsole und _werkzeuge/bench_render_ergebnis.txt

const WARMUP := 240
const SETTLE := 60
const SAMPLES := 180
const OUT_PATH := "res://_werkzeuge/bench_render_ergebnis.txt"

# [Schluessel, Anzeigename]
const VARIANTS: Array = [
	["basis", "Ist-Zustand (V-Sync wie im Projekt)"],
	["vsync_off", "V-Sync aus (Grundlinie fuer alles Weitere)"],
	["scale50", "3D-Aufloesung 50 %"],
	["shadows_off", "Alle Schatten aus"],
	["post_off", "Nachbearbeitung aus (SSAO, SSR, SSIL, SDFGI, Glow, Volumetrik)"],
	["aa_off", "Kantenglaettung aus (MSAA, FXAA, TAA)"],
	["all_off", "Schatten + Nachbearbeitung + Kantenglaettung aus"],
]

var _main: Node
var _frame := 0
var _phase := -1
var _phase_frame := 0
var _dts := PackedFloat64Array()
var _cpu := 0.0
var _gpu := 0.0
var _draw := 0.0
var _prims := 0.0
var _lines: PackedStringArray = []
var _saved_lights: Dictionary = {}
var _saved_env: Array = []
var _saved_aa: Dictionary = {}
var _vsync_off_ms := 0.0


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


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


func _snapshot() -> void:
	var lights: Array = []
	var envs: Array = []
	_collect(_main, lights, envs)
	var shadow_lights := 0
	for l in lights:
		if (l as Light3D).shadow_enabled:
			shadow_lights += 1
	_log("=== Render-Profil der Hauptszene ===")
	_log("Fenster %s, Bildwiederholrate Display %.0f Hz, V-Sync-Modus %d, max_fps %d" % [
		str(root.size), DisplayServer.screen_get_refresh_rate(), DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	_log("Lichter: %d, davon mit Schatten: %d | MSAA %d, Screen-AA %d, TAA %s, 3D-Skalierung %.2f" % [
		lights.size(), shadow_lights, root.msaa_3d, root.screen_space_aa, str(root.use_taa), root.scaling_3d_scale])
	for e in envs:
		var env: Environment = e
		_log("Environment: SSAO %s, SSR %s, SSIL %s, SDFGI %s, Glow %s, Volumetrik %s, Nebel %s" % [
			str(env.ssao_enabled), str(env.ssr_enabled), str(env.ssil_enabled), str(env.sdfgi_enabled),
			str(env.glow_enabled), str(env.volumetric_fog_enabled), str(env.fog_enabled)])
	_log("")
	_log("Variante | Frame avg | FPS | p99 | CPU-Render | GPU-Render | Draw-Calls | Dreiecke | Aenderung")


func _apply(key: String) -> void:
	var lights: Array = []
	var envs: Array = []
	_collect(_main, lights, envs)
	if key == "vsync_off":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if key == "scale50":
		root.scaling_3d_scale = 0.5
	if key == "shadows_off" or key == "all_off":
		_saved_lights.clear()
		for l in lights:
			_saved_lights[l] = (l as Light3D).shadow_enabled
			(l as Light3D).shadow_enabled = false
	if key == "post_off" or key == "all_off":
		_saved_env.clear()
		for e in envs:
			var env: Environment = e
			_saved_env.append([env, env.ssao_enabled, env.ssr_enabled, env.ssil_enabled, env.sdfgi_enabled, env.glow_enabled, env.volumetric_fog_enabled])
			env.ssao_enabled = false
			env.ssr_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.glow_enabled = false
			env.volumetric_fog_enabled = false
	if key == "aa_off" or key == "all_off":
		_saved_aa = {"msaa": root.msaa_3d, "ssaa": root.screen_space_aa, "taa": root.use_taa}
		root.msaa_3d = Viewport.MSAA_DISABLED
		root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		root.use_taa = false


func _revert(key: String) -> void:
	if key == "scale50":
		root.scaling_3d_scale = 1.0
	if key == "shadows_off" or key == "all_off":
		for l in _saved_lights:
			if is_instance_valid(l):
				(l as Light3D).shadow_enabled = bool(_saved_lights[l])
	if key == "post_off" or key == "all_off":
		for s in _saved_env:
			var env: Environment = s[0]
			env.ssao_enabled = s[1]
			env.ssr_enabled = s[2]
			env.ssil_enabled = s[3]
			env.sdfgi_enabled = s[4]
			env.glow_enabled = s[5]
			env.volumetric_fog_enabled = s[6]
	if key == "aa_off" or key == "all_off":
		root.msaa_3d = _saved_aa["msaa"]
		root.screen_space_aa = _saved_aa["ssaa"]
		root.use_taa = _saved_aa["taa"]


func _begin_phase() -> void:
	_phase += 1
	_phase_frame = 0
	_dts.clear()
	_cpu = 0.0
	_gpu = 0.0
	_draw = 0.0
	_prims = 0.0
	_apply(str((VARIANTS[_phase] as Array)[0]))


func _end_phase() -> void:
	var key := str((VARIANTS[_phase] as Array)[0])
	var name := str((VARIANTS[_phase] as Array)[1])
	var sorted := _dts.duplicate()
	sorted.sort()
	var sum := 0.0
	for d in _dts:
		sum += d
	var cnt := float(_dts.size())
	var avg := sum / cnt * 1000.0
	var p99: float = sorted[int(float(sorted.size()) * 0.99)] * 1000.0
	if key == "vsync_off":
		_vsync_off_ms = avg
	var delta_txt := ""
	if _phase >= 2 and _vsync_off_ms > 0.0:
		delta_txt = "%+.1f ms (%+.0f %%)" % [avg - _vsync_off_ms, (avg - _vsync_off_ms) / _vsync_off_ms * 100.0]
	_log("%s | %6.2f ms | %5.1f | %6.2f ms | %6.2f ms | %6.2f ms | %6.0f | %9.0f | %s" % [
		name, avg, 1000.0 / avg, p99, _cpu / cnt, _gpu / cnt, _draw / cnt, _prims / cnt, delta_txt])
	_revert(key)


func _finish() -> void:
	_log("")
	_log("Lesehilfe: Bleibt die Zeit bei 50 % Aufloesung fast gleich, begrenzt die CPU. Faellt sie deutlich, begrenzt die GPU.")
	_log("CPU-/GPU-Render sind die vom Renderer gemessenen Zeiten; der groessere Wert ist der Flaschenhals.")
	var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string("\n".join(_lines) + "\n")
		out.close()


func _process(delta: float) -> bool:
	_frame += 1
	if _frame < WARMUP:
		return false
	if _frame == WARMUP:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		_snapshot()
		_begin_phase()
		return false
	_phase_frame += 1
	if _phase_frame > SETTLE:
		var rid := root.get_viewport_rid()
		_dts.append(delta)
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		_draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if _phase_frame >= SETTLE + SAMPLES:
		_end_phase()
		if _phase + 1 >= VARIANTS.size():
			_finish()
			quit()
			return true
		_begin_phase()
	return false
