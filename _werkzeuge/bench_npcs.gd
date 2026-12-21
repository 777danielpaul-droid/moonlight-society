extends SceneTree
## Misst, was zusaetzliche sichtbare 3D-NPCs kosten (Frame-Zeit, Draw-Calls, VRAM).
## Laedt die Hauptszene und setzt nach dem Warmup in Stufen NPCs als Raster vor die Kamera (8..36 m Abstand),
## also im Sichtfeld und damit im unguenstigsten Fall. Die Stufen stehen in STEPS.
## Start (mit Fenster, dauert ca. 1-2 Minuten):  _werkzeuge/bench_npcs.sh
## Ergebnis: Konsole und _werkzeuge/bench_npcs_ergebnis.txt

const WARMUP := 240
const STEPS: Array[int] = [0, 8, 16, 32, 64]
const SETTLE := 90
const SAMPLES := 240
const OUT_PATH := "res://_werkzeuge/bench_npcs_ergebnis.txt"

var _main: Node
var _director: Node
var _frame := 0
var _phase := 0
var _phase_frame := 0
var _spawned: Array[Node] = []
var _dts := PackedFloat64Array()
var _draw := 0.0
var _lines: PackedStringArray = []
var _defs: Array = []
var _base_actors := 0
var _avg_by_step: Array[float] = []


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _is_script(n: Node, file_name: String) -> bool:
	var s := n.get_script() as Script
	return s != null and s.resource_path.ends_with(file_name)


func _find_director(n: Node) -> Node:
	if _is_script(n, "world_director.gd"):
		return n
	for c in n.get_children():
		var r := _find_director(c)
		if r != null:
			return r
	return null


func _count_actors(n: Node) -> int:
	var c := 1 if _is_script(n, "living_npc_actor.gd") else 0
	for ch in n.get_children():
		c += _count_actors(ch)
	return c


func _log(s: String) -> void:
	print(s)
	_lines.append(s)


func _ground_y(pos: Vector3, ref_y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, ref_y + 40.0, pos.z), Vector3(pos.x, ref_y - 60.0, pos.z))
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return ref_y - 1.5
	return float((hit["position"] as Vector3).y)


func _spawn_one(i: int) -> void:
	var cam := root.get_viewport().get_camera_3d()
	if cam == null:
		return
	var citizens: Array = _director.get("_citizens")
	var src: Dictionary = {}
	var activity := "idle"
	if not citizens.is_empty():
		var entry: Dictionary = citizens[i % citizens.size()]
		src = entry["def"]
		activity = str((entry["schedule"] as Dictionary).get("activity", "idle"))
	else:
		src = _defs[i % _defs.size()]
	var def: Dictionary = src.duplicate(true)
	def["id"] = "bench_%d" % i
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var row := int(float(i) / 8.0)
	var col := i % 8
	var pos := origin + fwd * (8.0 + float(row) * 4.0) + right * ((float(col) - 3.5) * 3.0)
	pos.y = _ground_y(pos, origin.y)
	var act = (load("res://scripts/living_city/living_npc_actor.gd") as GDScript).new() # erst zur Laufzeit laden: sonst werden Klassen vor den Autoloads kompiliert
	act.name = "BenchNPC_%d" % i
	_director.add_child(act)
	act.setup(def, pos, false, activity)
	_spawned.append(act)


func _enter_phase() -> void:
	var target := STEPS[_phase]
	while _spawned.size() < target:
		_spawn_one(_spawned.size())
	_phase_frame = 0
	_dts.clear()
	_draw = 0.0


func _report() -> void:
	var sorted := _dts.duplicate()
	sorted.sort()
	var sum := 0.0
	for d in _dts:
		sum += d
	var avg := sum / float(_dts.size())
	var p99: float = sorted[int(float(sorted.size()) * 0.99)]
	_avg_by_step.append(avg * 1000.0)
	_log("%4d | %4d | %6.2f ms | %5.1f | %6.2f ms | %6.0f | %6.0f" % [
		_spawned.size(), _base_actors + _spawned.size(), avg * 1000.0, 1.0 / avg, p99 * 1000.0,
		_draw / float(_dts.size()), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	var cam := root.get_viewport().get_camera_3d()
	var seen := 0
	for a in _spawned:
		if is_instance_valid(a) and cam != null and cam.is_position_in_frustum((a as Node3D).global_position):
			seen += 1
	_log("       (davon im Kamerabild: %d von %d Zusatz-NPCs)" % [seen, _spawned.size()])


func _finish() -> void:
	_log("")
	if _avg_by_step.size() > 1:
		for k in range(1, _avg_by_step.size()):
			var extra := STEPS[k]
			_log("Mehrkosten bei +%d NPCs: %+.2f ms gesamt, im Schnitt %.2f ms pro NPC" % [
				extra, _avg_by_step[k] - _avg_by_step[0], (_avg_by_step[k] - _avg_by_step[0]) / float(extra)])
	_log("Hinweis: NPCs stehen im Sichtfeld vor der Kamera (ungünstigster Fall). Echte Szenen haben auch verdeckte und ferne NPCs.")
	var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string("\n".join(_lines) + "\n")
		out.close()


func _process(delta: float) -> bool:
	_frame += 1
	if _frame < WARMUP:
		return false
	if _frame == WARMUP:
		_director = _find_director(_main)
		if _director == null or root.get_viewport().get_camera_3d() == null:
			print("BENCH_NPCS FEHLER: WorldDirector oder Kamera nicht gefunden")
			quit(1)
			return true
		_defs = (load("res://scripts/living_city/npc_database.gd") as GDScript).call("get_all_citizens")
		_base_actors = _count_actors(_main)
		_log("=== NPC-Skalierungstest mit Fenster (Hauptszene, %d NPCs schon vorhanden) ===" % _base_actors)
		_log("Zusatz | gesamt | Frame avg | FPS | p99 | Draw-Calls | VRAM MB")
		_enter_phase()
		return false
	_phase_frame += 1
	if _phase_frame > SETTLE:
		_dts.append(delta)
		_draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if _phase_frame >= SETTLE + SAMPLES:
		_report()
		_phase += 1
		if _phase >= STEPS.size():
			_finish()
			quit()
			return true
		_enter_phase()
	return false
