extends SceneTree
## Messung: laedt die Hauptszene, wartet, misst Frametime / Draw-Calls / VRAM.
## Aufruf (mit Fenster):
##   godot --path . -s _werkzeuge/bench_world.gd --resolution 1600x900            (Original)
##   godot --path . -s _werkzeuge/bench_world.gd --resolution 1600x900 -- --pbr   (PBR-Upgrade)

const WARMUP := 240
const SAMPLES := 600

var _frame := 0
var _t_load := 0
var _dts: PackedFloat64Array = []
var _draw := 0.0
var _prims := 0.0


func _initialize() -> void:
	_t_load = Time.get_ticks_msec()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	print("BENCH pbr=%s Ladezeit_ms=%d" % [str(MaterialUpgrader.enabled), Time.get_ticks_msec() - _t_load])


func _process(delta: float) -> bool:
	_frame += 1
	if _frame > WARMUP:
		_dts.append(delta)
		_draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if _frame >= WARMUP + SAMPLES:
		var sorted := _dts.duplicate()
		sorted.sort()
		var sum := 0.0
		for d in _dts:
			sum += d
		var avg := sum / _dts.size()
		var p99: float = sorted[int(sorted.size() * 0.99)]
		print("BENCH avg_ms=%.2f fps=%.1f p99_ms=%.2f draw_calls=%.0f primitives=%.0f tex_mem_mb=%.0f vram_mb=%.0f" % [
			avg * 1000.0, 1.0 / avg, p99 * 1000.0, _draw / _dts.size(), _prims / _dts.size(),
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
		quit()
		return true
	return false
