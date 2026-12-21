extends SceneTree
## Prueft den Landschafts-Ring im ECHTEN Spiel (Hauptszene): Aufbau, Kamera/Kollision, Screenshots, Frametime.
## Aufruf (mit Fenster, nicht headless):
##   CHECK_OUT=/abs/ordner godot --path . -s _werkzeuge/terrain_ingame_check.gd --resolution 1600x900
##   (ohne Ring zum Vergleich:  ... -- --no-terrain)

const WARMUP := 90
const VIEW_WAIT := 40
const COLL_WAIT := 20
const SAMPLES := 300

var _out := "/tmp"
var _main: Node
var _cam: Camera3D
var _log: PackedStringArray = []
var _dts: PackedFloat64Array = []
var _views: Array = []
var _coll_pts: Array = []
var _phase := "init"   # init, warmup, views, collision, measure
var _t_load := 0
var _i := 0
var _wait := 0


func _initialize() -> void:
	if OS.get_environment("CHECK_OUT") != "":
		_out = OS.get_environment("CHECK_OUT")
	DirAccess.make_dir_recursive_absolute(_out)
	var t0 := Time.get_ticks_msec()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_t_load = t0
	_phase = "init"


func _setup() -> void:
	_say("Ring eingeschaltet: %s, Daten vorhanden: %s, Weltaufbau: %d ms" % [
		str(TerrainRing.switched_on()), str(TerrainRing.available()), Time.get_ticks_msec() - _t_load])

	for n in _main.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false

	_cam = Camera3D.new()
	_cam.name = "CheckCam"
	_cam.far = 4000.0
	_cam.fov = 70.0
	root.add_child(_cam)
	_cam.make_current()

	var city: Node3D = _main.get("city_builder")
	var ring := city.get_node_or_null("LandschaftsRing")
	_say("LandschaftsRing im Baum: %s" % str(ring != null))
	if ring != null:
		TerrainRing.attach_camera(city, _cam)
		var t3d := ring.get_node_or_null("Terrain3D") as Terrain3D
		_say("Terrain3D: Regionen=%d, Kamera gesetzt=%s, Kollisionsziel gesetzt=%s" % [
			t3d.data.get_region_count(), str(t3d.get_camera() == _cam), str(t3d.get_collision_target() == _cam)])
	var hills := city.get_node_or_null("SurroundingAlpineHills")
	_say("Alte generierte Berge vorhanden: %s (erwartet: %s)" % [str(hills != null), str(ring == null)])

	var env = _main.get("env_controller")
	if env != null:
		env.set_time_of_day(15.0, true)

	# Name, x, z, Augenhoehe ueber Boden, Blickziel x, z, Blickziel-Hoehe ueber Boden
	_views = [
		["spawn_west", 10.8, 102.0, 4.0, -900.0, 150.0, 60.0],
		["spawn_ost", 10.8, 102.0, 4.0, 900.0, 150.0, 60.0],
		["spawn_nord", 10.8, 102.0, 4.0, 0.0, -900.0, 60.0],
		["landstrasse_sued", 0.0, 900.0, 4.0, 0.0, 2100.0, 40.0],
		["rand_hang_west", -560.0, 300.0, 6.0, -900.0, 300.0, 90.0],
		["gipfel_ueberblick", -760.0, 0.0, 60.0, 0.0, 200.0, 0.0],
	]
	_coll_pts = [Vector2(10.8, 102.0), Vector2(-300.0, 150.0), Vector2(-560.0, 300.0), Vector2(-760.0, 0.0), Vector2(600.0, 500.0)]
	_wait = WARMUP


func _say(s: String) -> void:
	_log.append(s)
	print("CHECK ", s)


func _ground(x: float, z: float) -> float:
	return TerrainRing.height_at(x, z)


func _place_view(v: Array) -> void:
	var gx: float = v[1]
	var gz: float = v[2]
	var tx: float = v[4]
	var tz: float = v[5]
	_cam.global_position = Vector3(gx, _ground(gx, gz) + float(v[3]), gz)
	_cam.look_at(Vector3(tx, _ground(tx, tz) + float(v[6]), tz), Vector3.UP)


func _process(delta: float) -> bool:
	if _phase == "init":
		if _main.get("city_builder") == null or _main.get("chase_camera") == null:
			return false
		_setup()
		_phase = "warmup"
		return false
	if _wait > 0:
		_wait -= 1
		if _wait > 0:
			return false
		# Wartezeit eben abgelaufen -> Aktion der aktuellen Phase
		if _phase == "views":
			var nm: String = _views[_i][0]
			root.get_viewport().get_texture().get_image().save_png("%s/ingame_%s.png" % [_out, nm])
			_say("Screenshot: ingame_%s.png" % nm)
			_i += 1
		elif _phase == "collision":
			_collision_probe(_coll_pts[_i])
			_i += 1
	match _phase:
		"warmup":
			_phase = "views"
			_i = 0
		"views":
			if _i < _views.size():
				_place_view(_views[_i])
				_wait = VIEW_WAIT
			else:
				_phase = "collision"
				_i = 0
		"collision":
			if _i < _coll_pts.size():
				var p: Vector2 = _coll_pts[_i]
				_cam.global_position = Vector3(p.x, _ground(p.x, p.y) + 6.0, p.y)
				_cam.look_at(Vector3(p.x + 50.0, _ground(p.x, p.y), p.y), Vector3.UP)
				_wait = COLL_WAIT
			else:
				# Messpunkt: mitten auf einem Feldweg (dichteste Vegetation/Blumen), Blick entlang des Wegs
				var tj = JSON.parse_string(FileAccess.get_file_as_string("res://terrain_data/tracks.json"))
				var tr: Array = tj[3]
				var pa: Array = tr[10]
				var pb: Array = tr[16]
				_cam.global_position = Vector3(pa[0], pa[1] + 1.6, pa[2])
				_cam.look_at(Vector3(pb[0], pb[1] + 1.4, pb[2]), Vector3.UP)
				_phase = "measure"
				_wait = 240
		"measure":
			_dts.append(delta)
			if _dts.size() >= SAMPLES:
				_finish()
				return true
	return false


# Senkrechter Strahl unter der Kamera: trifft er die Gelaendehoehe?
func _collision_probe(p: Vector2) -> void:
	var space := root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.y), Vector3(p.x, -50.0, p.y))
	var hit := space.intersect_ray(q)
	var exp := _ground(p.x, p.y)
	if hit.is_empty():
		_say("Kollision (%.0f, %.0f): KEIN Treffer (erwartet y=%.2f)" % [p.x, p.y, exp])
	else:
		var hy: float = (hit["position"] as Vector3).y
		_say("Kollision (%.0f, %.0f): Treffer y=%.2f, Terrain %.2f, Abweichung %.2f m, Objekt '%s'" % [
			p.x, p.y, hy, exp, hy - exp, str((hit["collider"] as Node).name)])


func _finish() -> void:
	var sum := 0.0
	for d in _dts:
		sum += d
	var avg := sum / _dts.size()
	var sorted := _dts.duplicate()
	sorted.sort()
	_say("Frametime: avg %.2f ms (%.1f FPS), p99 %.2f ms | Draw-Calls %.0f, Primitive %.0f, VRAM %.0f MB, Texturen %.0f MB" % [
		avg * 1000.0, 1.0 / avg, float(sorted[int(sorted.size() * 0.99)]) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0])
	var fl := _main.find_child("Flora", true, false)
	if fl != null:
		var inst := 0
		for c in fl.get_children():
			for m in c.get_children():
				if m is MultiMeshInstance3D:
					inst += (m as MultiMeshInstance3D).multimesh.instance_count
		_say("Flora: %d Zellen, %d Instanzen" % [fl.get_child_count(), inst])
	var f := FileAccess.open(_out + "/ingame_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	quit()
