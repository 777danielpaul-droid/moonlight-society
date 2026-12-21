extends SceneTree
## Auto-Profil: woraus besteht ein NPC-Auto und was davon kostet GPU-Zeit?
## Setzt 4 NPC-Autos (Peugeot 106) vor die Kamera, zaehlt Meshes/Oberflaechen/Transparenz und misst im ABBA-Wechsel,
## was sich lohnt (kleine Teile ohne Schatten / ausgeblendet, Schatten ganz aus, Lichter aus).
## Nachtszene 22:00 eingefroren, V-Sync aus, AUTO aus.
## Start:  _werkzeuge/bench_car_lod.sh      (ca. 2 Minuten)
## Ergebnis: Konsole und _werkzeuge/bench_car_lod_ergebnis.txt

const WARMUP := 240
const SETTLE := 40
const SAMPLES := 120
const FREEZE_HOUR := 22.0
const CAR_ID := "peugeot_106_rallye"
const CAR_COUNT := 4
const SMALL_SIZE := 0.45 # Teile, deren Ausdehnung kleiner ist, gelten als Kleinteile (m)
const OUT_PATH := "res://_werkzeuge/bench_car_lod_ergebnis.txt"

const TESTS: Array = [
	["small_noshadow", "Kleinteile werfen keinen Schatten"],
	["small_hidden", "Kleinteile ausgeblendet"],
	["all_noshadow", "Auto wirft gar keinen Schatten"],
	["lights_off", "Lichter der Autos aus"],
	["no_cars", "Autos komplett ausgeblendet (Referenz)"],
]

var _main: Node
var _cars: Array[Node3D] = []
var _frame := 0
var _spawned := false
var _phase := -1
var _phase_frame := 0
var _plan: Array = []
var _dts := PackedFloat64Array()
var _gpu := 0.0
var _draw := 0.0
var _lines: PackedStringArray = []
var _avgs: Array = []
var _undo: Array[Callable] = []


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	for i in range(TESTS.size()):
		_plan.append([i, false])
		_plan.append([i, true])
		_plan.append([i, true])
		_plan.append([i, false])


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


func _ground_y(pos: Vector3, ref_y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, ref_y + 40.0, pos.z), Vector3(pos.x, ref_y - 60.0, pos.z))
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return ref_y - 1.5
	return float((hit["position"] as Vector3).y)


func _spawn() -> void:
	var cam := root.get_viewport().get_camera_3d()
	var script := load("res://scripts/living_city/group_car.gd") as GDScript
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	for i in range(CAR_COUNT):
		var car := script.new() as Node3D
		_main.add_child(car)
		car.call("setup", CAR_ID, "")
		var pos := origin + fwd * (9.0 + float(i) * 7.0) + right * (float(i % 2) * 5.0 - 2.5)
		car.call("place", pos, 0.6 * float(i), _ground_y(pos, origin.y))
		_cars.append(car)


func _meshes() -> Array:
	var out: Array = []
	for car in _cars:
		for m in car.find_children("*", "MeshInstance3D", true, false):
			out.append(m)
	return out


func _size_of(m: MeshInstance3D) -> float:
	if m.mesh == null:
		return 0.0
	var s := m.global_transform.basis.get_scale()
	return m.mesh.get_aabb().size.length() * maxf(s.x, maxf(s.y, s.z))


func _stats() -> void:
	var meshes := _meshes()
	var surfaces := 0
	var small := 0
	var transparent := 0
	var shadow_on := 0
	var skinned := 0
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		surfaces += mi.mesh.get_surface_count()
		if _size_of(mi) < SMALL_SIZE:
			small += 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_on += 1
		if mi.skeleton != NodePath():
			skinned += 1
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				transparent += 1
	var lights := 0
	for car in _cars:
		lights += car.find_children("*", "Light3D", true, false).size()
	_log("%d Autos: %d Meshes (%d pro Auto), %d Oberflaechen, davon Kleinteile (< %.2f m): %d, mit Schatten: %d, transparente Oberflaechen: %d, Lichter: %d" % [
		_cars.size(), meshes.size(), meshes.size() / maxi(1, _cars.size()), surfaces, SMALL_SIZE, small, shadow_on, transparent, lights])


func _apply(key: String) -> void:
	if key == "no_cars":
		for car in _cars:
			var c := car
			var old := c.visible
			c.visible = false
			_undo.append(func() -> void: c.visible = old)
	elif key == "lights_off":
		for car in _cars:
			for l in car.find_children("*", "Light3D", true, false):
				var li := l as Light3D
				var old := li.visible
				li.visible = false
				_undo.append(func() -> void: li.visible = old)
	else:
		for m in _meshes():
			var mi := m as MeshInstance3D
			if key == "all_noshadow" or _size_of(mi) < SMALL_SIZE:
				if key == "small_hidden":
					var oldv := mi.visible
					mi.visible = false
					_undo.append(func() -> void: mi.visible = oldv)
				else:
					var olds := mi.cast_shadow
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					_undo.append(func() -> void: mi.cast_shadow = olds)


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
		_apply(str((TESTS[int(p[0])] as Array)[0]))


func _end_phase() -> void:
	var sum := 0.0
	for d in _dts:
		sum += d
	var cnt := float(_dts.size())
	_avgs.append([sum / cnt * 1000.0, _gpu / cnt, _draw / cnt])
	_revert()


func _finish() -> void:
	_log("")
	_log("Massnahme | Grundlinie | mit Massnahme | Ersparnis | GPU-Ersparnis | Streuung | Draw-Calls gespart")
	for i in range(TESTS.size()):
		var p := _avgs.slice(i * 4, i * 4 + 4)
		var base := (float(p[0][0]) + float(p[3][0])) / 2.0
		var test := (float(p[1][0]) + float(p[2][0])) / 2.0
		var gb := (float(p[0][1]) + float(p[3][1])) / 2.0
		var gt := (float(p[1][1]) + float(p[2][1])) / 2.0
		var dcb := (float(p[0][2]) + float(p[3][2])) / 2.0
		var dct := (float(p[1][2]) + float(p[2][2])) / 2.0
		var noise := maxf(absf(float(p[0][0]) - float(p[3][0])), absf(float(p[1][0]) - float(p[2][0])))
		_log("%-40s | %6.2f ms | %6.2f ms | %+6.2f ms | %+6.2f ms | +-%.2f | %5.0f" % [
			str((TESTS[i] as Array)[1]), base, test, base - test, gb - gt, noise, dcb - dct])
	_log("")
	_log("Ersparnis gilt fuer %d Autos zusammen. Belastbar ist nur, was deutlich ueber der Streuung liegt." % _cars.size())
	var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string("\n".join(_lines) + "\n")
		out.close()


func _process(delta: float) -> bool:
	_frame += 1
	if _frame == 30:
		var ec := _find_by_script(_main, "environment_controller.gd")
		if ec != null:
			ec.set("time_speed_hours_per_sec", 0.0)
			ec.set("time_of_day", FREEZE_HOUR)
		var gs := root.get_node_or_null("GameState")
		if gs != null:
			gs.settings["graphics_quality"] = "medium"
			gs.settings_changed.emit()
	if _frame < WARMUP:
		return false
	if not _spawned:
		var cvb := load("res://scripts/vehicle/car_visual_builder.gd") as GDScript
		if not bool(cvb.call("is_car_ready", CAR_ID)) and _frame < 1500:
			return false # Auto-Modell wird noch im Hintergrund geladen
		_spawned = true
		_spawn()
		return false
	if _phase < 0:
		if _frame < WARMUP + 120:
			return false # Autos einschwingen lassen
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		_log("=== Auto-Profil (V-Sync aus, %.0f:00 eingefroren, AUTO aus, Aufloesung %.2f) ===" % [FREEZE_HOUR, root.scaling_3d_scale])
		_stats()
		_log("Massnahme | Grundlinie | mit Massnahme | Ersparnis ...")
		_begin_phase()
		return false
	_phase_frame += 1
	if _phase_frame > SETTLE:
		_dts.append(delta)
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		_draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if _phase_frame >= SETTLE + SAMPLES:
		_end_phase()
		if _phase + 1 >= _plan.size():
			_finish()
			quit()
			return true
		_begin_phase()
	return false
