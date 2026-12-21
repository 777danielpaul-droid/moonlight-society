class_name GraphicsTuner
extends Node
## Grafik-Tuner: setzt die render-seitigen Teile des Grafik-Presets und regelt in der Stufe AUTO selbst nach.
##
## Die Effekte des Presets (SSR, SSAO an/aus, SSIL, Volumetrik, Sonnenschatten) stellt weiterhin der
## EnvironmentController ein. Dieser Tuner ergaenzt, was dort fehlte: 3D-Aufloesung, TAA/FXAA,
## SSAO-Qualitaet und die Reichweite der Punkt-/Spotlichter (LightBudget).
##
## Stufen: "low", "medium", "high" oder "auto". In MITTEL und HOCH sind alle Effekte an, MITTEL nur in
## guenstigerer Qualitaet. NIEDRIG schaltet die teuren Effekte ab.
##
## AUTO waehlt beim ersten Start anhand der Hardware eine Stufe und prueft danach waehrend des Spielens die
## gemessene GPU-Zeit. Bei Druck wird ZUERST die 3D-Aufloesung in kleinen Schritten gesenkt (Effekte bleiben an,
## FSR skaliert hoch). Erst wenn die Aufloesung am Boden ist und es trotzdem nicht reicht, geht es eine Stufe runter.
## Bei viel Luft passiert es umgekehrt: zuerst Aufloesung zurueck, dann eine Stufe hoch.
## Die gewaehlte Stufe wird gespeichert (settings["auto_quality_level"]) und gilt beim naechsten Start sofort.

const LEVELS: Array[String] = ["low", "medium", "high"]

## Pro Stufe: Obergrenze der 3D-Aufloesung (relativ zum Projektwert), TAA an, SSAO-Qualitaet (0 = sehr niedrig,
## 2 = mittel), Licht-Fade [Beginn, Laenge] in Metern. "high" entspricht dem urspruenglichen Aussehen.
const PRESETS := {
	"low": {"scale_cap": 0.70, "taa": false, "ssao": 0, "fade": [60.0, 25.0]},
	"medium": {"scale_cap": 1.00, "taa": true, "ssao": 0, "fade": [90.0, 30.0]},
	"high": {"scale_cap": 1.00, "taa": true, "ssao": 2, "fade": [120.0, 40.0]},
}

# --- Automatik: Stufenwechsel ---
const AUTO_START_DELAY := 20.0 # Sekunden nach Spielstart, bevor gemessen wird (Ladephase)
const WINDOW_DOWN := 6 # Sekunden, die zu langsam sein muessen, bevor es runter geht
const WINDOW_UP := 25 # Sekunden mit viel Luft, bevor es hoch geht
const COOLDOWN_DOWN := 12.0 # Mindestabstand nach einem Wechsel bis zum naechsten Runterschalten
const COOLDOWN_UP := 60.0 # Mindestabstand nach einem Wechsel bis zum Hochschalten
const DOWN_GPU_FRAC := 0.92 # GPU-Zeit ueber 92 % der Frame-Zeit des Ziels = zu langsam (HOCH -> MITTEL)
const DOWN_DELTA_FRAC := 1.20 # echte Frame-Zeit ueber 120 % des Ziels = zu langsam (z. B. CPU-Engpass)
## MITTEL -> NIEDRIG kostet fast alle Effekte. Deshalb erst, wenn das Spiel wirklich ruckelt (unter ca. 48 FPS).
const DOWN_GPU_FRAC_FROM_MEDIUM := 1.25
const DOWN_DELTA_FRAC_FROM_MEDIUM := 1.50
const UP_GPU_FRAC := 0.60 # GPU-Zeit unter 60 % des Ziels = viel Luft (MITTEL -> HOCH)
## NIEDRIG -> MITTEL: MITTEL kostet etwa das 1,4-fache, und erst ab ca. 125 % des Ziels geht es von MITTEL wieder runter.
## Deshalb reicht hier weniger Luft; sonst bliebe man nach einer kurzen Ueberlast dauerhaft auf NIEDRIG haengen.
const UP_GPU_FRAC_FROM_LOW := 0.80
const UP_DELTA_FRAC := 1.08 # und die echte Frame-Zeit trifft das Ziel

# --- Automatik: dynamische 3D-Aufloesung (bevor Effekte geopfert werden) ---
const DYN_FLOOR := 0.70 # tiefste Aufloesung (absolut)
const DYN_STEP := 0.05 # Schrittweite; jede Aenderung baut die Render-Puffer neu auf, deshalb grob und selten
const DYN_DOWN_FRAC := 0.95 # GPU-Zeit ueber 95 % des Ziels -> Aufloesung senken
const DYN_UP_FRAC := 0.78 # GPU-Zeit unter 78 % des Ziels -> Aufloesung wieder anheben
const DYN_COOLDOWN_DOWN := 8.0
const DYN_COOLDOWN_UP := 25.0

var _base_scale := 1.0
var _base_taa := true
var _base_ssaa := Viewport.SCREEN_SPACE_AA_DISABLED
var _applied := ""
var _auto := false
var _uptime := 0.0
var _since_change := 0.0
var _since_scale := 0.0
var _dyn_cap := 1.0 # Obergrenze der Aufloesung in der aktuellen Stufe
var _dyn_scale := 1.0 # aktuelle Aufloesung
var _keep_scale_once := false
var _ceiling_idx := 2 # nach einem Runterschalten wegen Ueberlast wird diese Stufe in dieser Sitzung nicht mehr ueberschritten
var _hist: Array = [] # je Sekunde: [gpu_ms, delta_ms]
var _chunk_gpu := 0.0
var _chunk_delta := 0.0
var _chunk_n := 0
var _chunk_t := 0.0


func _ready() -> void:
	var vp := get_viewport()
	_base_scale = vp.scaling_3d_scale
	_base_taa = vp.use_taa
	_base_ssaa = vp.screen_space_aa
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	_migrate_once()
	if str(GameState.settings.get("graphics_quality", "high")) == "auto" and not _has_learned_level():
		var guess := guess_level(RenderingServer.get_video_adapter_name(), OS.get_processor_name())
		GameState.settings["auto_quality_level"] = guess
		print("[GraphicsTuner] Start-Stufe nach Hardware: %s (%s / %s)" % [guess, RenderingServer.get_video_adapter_name(), OS.get_processor_name()])
	GameState.settings_changed.connect(_sync)
	_sync()
	GameState.settings_changed.emit() # EnvironmentController & Co. uebernehmen die aufgeloeste Stufe sofort


func _migrate_once() -> void:
	# Fassung 2: Die erste Fassung hat zu frueh auf NIEDRIG gestellt und das gespeichert. Gelerntes einmal verwerfen.
	if not bool(GameState.settings.get("graphics_auto_v2", false)):
		GameState.settings["graphics_auto_v2"] = true
		GameState.settings["auto_quality_learned"] = false
	# Einmalig: Wer noch die alte Standardstufe "high" hat, wird auf AUTO umgestellt (im Menue jederzeit aenderbar).
	if bool(GameState.settings.get("graphics_auto_migrated", false)):
		return
	GameState.settings["graphics_auto_migrated"] = true
	if str(GameState.settings.get("graphics_quality", "high")) == "high":
		GameState.settings["graphics_quality"] = "auto"


func _has_learned_level() -> bool:
	# Wurde waehrend des Spielens schon einmal eine Stufe gewechselt und gespeichert, behalten wir sie.
	return bool(GameState.settings.get("auto_quality_learned", false))


func _sync() -> void:
	_auto = str(GameState.settings.get("graphics_quality", "high")) == "auto"
	_apply_level(GameState.effective_graphics_quality())


func current_level() -> String:
	return _applied


## Aktuelle 3D-Aufloesung (fuer Anzeige und Tests).
func current_scale() -> float:
	return _dyn_scale


## Kurzer Text fuer das Menue, z. B. "AUTO (MITTEL)".
func status_text() -> String:
	var names := {"low": "NIEDRIG", "medium": "MITTEL", "high": "HOCH"}
	var lvl := str(names.get(_applied, "HOCH"))
	return "AUTO (%s)" % lvl if _auto else lvl


func _apply_level(level: String) -> void:
	if level == _applied or not PRESETS.has(level):
		return
	_applied = level
	var p: Dictionary = PRESETS[level]
	var vp := get_viewport()
	_dyn_cap = minf(_base_scale, float(p["scale_cap"]))
	# Manuelle Wahl und Hochschalten: volle Aufloesung der Stufe. Nach automatischem Runterschalten bleibt die tiefe Aufloesung.
	_dyn_scale = minf(_dyn_scale, _dyn_cap) if _keep_scale_once else _dyn_cap
	_keep_scale_once = false
	vp.scaling_3d_scale = _dyn_scale
	if bool(p["taa"]):
		vp.use_taa = _base_taa
		vp.screen_space_aa = _base_ssaa
	else:
		vp.use_taa = false
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	RenderingServer.environment_set_ssao_quality(int(p["ssao"]) as RenderingServer.EnvironmentSSAOQuality, true, 0.5, 2, 50.0, 300.0)
	var lb: Node = null
	if get_parent() != null:
		lb = get_parent().get_node_or_null("LightBudget")
	if lb != null:
		lb.call("set_distances", float((p["fade"] as Array)[0]), float((p["fade"] as Array)[1]))


# ------------------------------------------------------------------
# Hardware-Schaetzung (nur Startwert fuer AUTO) und Entscheidungslogik (rein, ohne Seiteneffekte, testbar)
# ------------------------------------------------------------------

static func guess_level(gpu_name: String, cpu_name: String) -> String:
	var s := (gpu_name + " " + cpu_name).to_lower()
	if s.contains("apple"):
		if s.contains(" max") or s.contains(" ultra"):
			return "high"
		return "medium"
	if s.contains("rtx") or s.contains("geforce") or s.contains("radeon rx") or s.contains("radeon pro"):
		return "high"
	if s.contains("intel") or s.contains("uhd") or s.contains("iris") or s.contains("llvmpipe") or s.contains("software"):
		return "low"
	return "medium"


## Entscheidung ueber einen Stufenwechsel: -1 = eine Stufe runter, 0 = bleiben, +1 = eine Stufe hoch.
## gpu_down/delta_down: Mittel der letzten WINDOW_DOWN Sekunden; gpu_up/delta_up: Mittel ueber WINDOW_UP Sekunden.
static func decide(level_idx: int, ceiling_idx: int, gpu_down: float, delta_down: float, gpu_up: float, delta_up: float,
		up_window_full: bool, since_change: float, target_ms: float) -> int:
	var down_gpu := DOWN_GPU_FRAC if level_idx >= 2 else DOWN_GPU_FRAC_FROM_MEDIUM
	var down_delta := DOWN_DELTA_FRAC if level_idx >= 2 else DOWN_DELTA_FRAC_FROM_MEDIUM
	if level_idx > 0 and since_change >= COOLDOWN_DOWN \
			and (gpu_down > target_ms * down_gpu or delta_down > target_ms * down_delta):
		return -1
	var up_gpu := UP_GPU_FRAC_FROM_LOW if level_idx == 0 else UP_GPU_FRAC
	if level_idx < mini(ceiling_idx, LEVELS.size() - 1) and up_window_full and since_change >= COOLDOWN_UP \
			and gpu_up < target_ms * up_gpu and delta_up < target_ms * UP_DELTA_FRAC:
		return 1
	return 0


## Entscheidung ueber die 3D-Aufloesung: -1 = einen Schritt tiefer, 0 = bleiben, +1 = einen Schritt hoeher.
static func decide_scale(scale: float, cap: float, floor_s: float, gpu_down: float, gpu_up: float, up_samples_ok: bool,
		since: float, target_ms: float) -> int:
	if scale > floor_s + 0.001 and since >= DYN_COOLDOWN_DOWN and gpu_down > target_ms * DYN_DOWN_FRAC:
		return -1
	if scale < cap - 0.001 and up_samples_ok and since >= DYN_COOLDOWN_UP and gpu_up < target_ms * DYN_UP_FRAC:
		return 1
	return 0


## Gesamtentscheidung einer Auswertung. Rueckgabe: {"scale": neue Aufloesung, "level": -1/0/+1}.
## Reihenfolge: Aufloesung zuerst. Eine Stufe runter nur, wenn die Aufloesung am Boden ist (oder die GPU gar nicht
## der Engpass ist); eine Stufe hoch nur, wenn die Aufloesung wieder voll ist.
static func evaluate_step(level_idx: int, ceiling_idx: int, scale: float, cap: float, gd: float, dd: float, gu: float, du: float,
		hist_n: int, since_level: float, since_scale: float, target_ms: float) -> Dictionary:
	var floor_s := minf(DYN_FLOOR, cap)
	var s_step := decide_scale(scale, cap, floor_s, gd, gu, hist_n >= 10, since_scale, target_ms)
	if s_step != 0:
		return {"scale": clampf(scale + float(s_step) * DYN_STEP, floor_s, cap), "level": 0}
	var step := decide(level_idx, ceiling_idx, gd, dd, gu, du, hist_n >= WINDOW_UP, since_level, target_ms)
	if step < 0 and gd > target_ms * DYN_DOWN_FRAC and scale > floor_s + 0.001:
		step = 0 # erst die Aufloesung ausreizen
	if step > 0 and scale < cap - 0.001:
		step = 0 # erst die Aufloesung wieder voll
	return {"scale": scale, "level": step}


# ------------------------------------------------------------------
# Laufende Messung (nur in AUTO)
# ------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _auto:
		return
	_uptime += delta
	_since_change += delta
	_since_scale += delta
	if _uptime < AUTO_START_DELAY:
		return
	if get_tree().paused or not DisplayServer.window_is_focused() or delta > 0.25:
		return # Pause, anderes Fenster oder Laderuckler zaehlen nicht
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	var dms := delta * 1000.0
	if gpu <= 0.0:
		gpu = dms # Plattform liefert keine GPU-Zeit: dann zaehlt nur die echte Frame-Zeit
	_chunk_gpu += gpu
	_chunk_delta += dms
	_chunk_n += 1
	_chunk_t += delta
	if _chunk_t < 1.0:
		return
	if _chunk_n >= 10:
		_hist.append([_chunk_gpu / float(_chunk_n), _chunk_delta / float(_chunk_n)])
		while _hist.size() > WINDOW_UP:
			_hist.pop_front()
		_evaluate()
	_chunk_gpu = 0.0
	_chunk_delta = 0.0
	_chunk_n = 0
	_chunk_t = 0.0


func _evaluate() -> void:
	if _hist.size() < WINDOW_DOWN:
		return
	var refresh := DisplayServer.screen_get_refresh_rate()
	var target_ms := 1000.0 / clampf(refresh if refresh > 0.0 else 60.0, 30.0, 60.0)
	var gd := 0.0
	var dd := 0.0
	for i in range(_hist.size() - WINDOW_DOWN, _hist.size()):
		gd += float(_hist[i][0])
		dd += float(_hist[i][1])
	gd /= float(WINDOW_DOWN)
	dd /= float(WINDOW_DOWN)
	var gu := 0.0
	var du := 0.0
	for h in _hist:
		gu += float(h[0])
		du += float(h[1])
	gu /= float(_hist.size())
	du /= float(_hist.size())
	var idx := LEVELS.find(_applied)
	var r := evaluate_step(idx, _ceiling_idx, _dyn_scale, _dyn_cap, gd, dd, gu, du, _hist.size(), _since_change, _since_scale, target_ms)
	var new_scale := float(r["scale"])
	var step := int(r["level"])
	if absf(new_scale - _dyn_scale) > 0.0001:
		print("[GraphicsTuner] AUTO: Aufloesung %.2f -> %.2f (GPU %.1f ms, Ziel %.1f ms, Stufe %s)" % [_dyn_scale, new_scale, gd, target_ms, _applied])
		_dyn_scale = new_scale
		get_viewport().scaling_3d_scale = new_scale
		_since_scale = 0.0
		_hist.clear()
		return
	if step == 0:
		return
	var new_idx := idx + step
	if step < 0:
		_ceiling_idx = new_idx # diese Stufe war zu viel: in dieser Sitzung nicht wieder darueber
		_keep_scale_once = true
	print("[GraphicsTuner] AUTO: Stufe %s -> %s (GPU %.1f ms, Frame %.1f ms, Ziel %.1f ms, Aufloesung %.2f)" % [LEVELS[idx], LEVELS[new_idx], gd, dd, target_ms, _dyn_scale])
	_since_change = 0.0
	_since_scale = 0.0
	_hist.clear()
	GameState.settings["auto_quality_learned"] = true
	GameState.update_setting("auto_quality_level", LEVELS[new_idx]) # speichert und loest _sync + EnvironmentController aus
