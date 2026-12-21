extends SceneTree
## Reproduzierbarer Vegetations-Test: Kamera, Zeit und Wetter eingefroren, misst Primitive/Draw-Calls/Frametime
## fuer Varianten von Baum-Schatten und Mesh-LOD.
## Aufruf: godot --path . -s _werkzeuge/bench_trees.gd --resolution 1600x900

const WARM := 60
const SAMPLE := 120

var _main: Node
var _cam: Camera3D
var _cam_xf: Transform3D
var _boot := 0
var _vi := -1
var _frame := 0
var _acc := 0.0
var _n := 0
var _prims := 0.0
var _draws := 0.0
var _variants: Array[Dictionary] = []
var _orig_mesh := {}
var _lod_meshes := {}


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _veg_mms() -> Array:
	var out := []
	var veg := _main.find_children("Vegetation", "", true, false)
	if veg.size() == 0:
		return out
	for m in veg[0].find_children("*", "MultiMeshInstance3D", true, false):
		out.append(m)
	return out


func _lod_for(mesh: Mesh) -> Mesh:
	if _lod_meshes.has(mesh):
		return _lod_meshes[mesh]
	var im := ImporterMesh.new()
	for s in mesh.get_surface_count():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s), [], {}, mesh.surface_get_material(s), "s%d" % s)
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	_lod_meshes[mesh] = out
	return out


func _reset() -> void:
	for m in _veg_mms():
		var mmi := m as MultiMeshInstance3D
		if _orig_mesh.has(mmi):
			mmi.multimesh.mesh = _orig_mesh[mmi]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mmi.has_meta("rock") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _apply(v: Dictionary) -> void:
	_reset()
	var mms := _veg_mms()
	if v.has("shadow_range"):
		var cp := _cam.global_position
		for m in mms:
			var mmi := m as MultiMeshInstance3D
			if mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				continue
			var c := mmi.global_transform * mmi.get_aabb().get_center()
			if c.distance_to(cp) > float(v["shadow_range"]):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if v.get("shadow_all_off", false):
		for m in mms:
			(m as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if v.get("lod", false):
		for m in mms:
			var mmi := m as MultiMeshInstance3D
			if mmi.multimesh.mesh.get_surface_count() > 0 and mmi.multimesh.mesh.get_faces().size() / 3 >= 400:
				mmi.multimesh.mesh = _lod_for(mmi.multimesh.mesh)


func _process(delta: float) -> bool:
	_boot += 1
	if _boot == 300:
		var ec := _main.get_node("EnvironmentController")
		ec.dynamic_time_enabled = false
		ec.dynamic_weather_enabled = false
		ec.set_time_of_day(20.0)
		_cam = root.get_viewport().get_camera_3d()
		_cam.set_process(false)
		_cam.set_physics_process(false)
		_cam_xf = _cam.global_transform
	if _boot < 360:
		if _cam:
			_cam.global_transform = _cam_xf
		return false
	if _vi == -1:
		for m in _veg_mms():
			_orig_mesh[m] = (m as MultiMeshInstance3D).multimesh.mesh
			if (m as MultiMeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				m.set_meta("rock", true)
		_variants = [
			{"name": "Basis"},
			{"name": "Baumschatten nur bis 150 m", "shadow_range": 150.0},
			{"name": "Baumschatten nur bis 100 m", "shadow_range": 100.0},
			{"name": "Baumschatten komplett aus", "shadow_all_off": true},
			{"name": "Mesh-LOD (auto) fuer Baeume", "lod": true},
			{"name": "LOD + Schatten bis 150 m", "lod": true, "shadow_range": 150.0},
			{"name": "Basis (Wiederholung)"},
		]
		print("TRE Vegetation-MMs: ", _veg_mms().size(), "  Kamera: ", _cam_xf.origin)
		_vi = 0
		_apply(_variants[0])
		_frame = 0
		return false
	_cam.global_transform = _cam_xf
	_frame += 1
	if _frame > WARM:
		_acc += delta
		_n += 1
		_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if _frame >= WARM + SAMPLE:
		var avg := _acc / _n
		print("TRE %-34s avg_ms=%6.2f fps=%5.1f draws=%5.0f prims=%8.0f" % [_variants[_vi]["name"], avg * 1000.0, 1.0 / avg, _draws / _n, _prims / _n])
		_vi += 1
		if _vi >= _variants.size():
			quit()
			return true
		_apply(_variants[_vi])
		_frame = 0
		_acc = 0.0
		_n = 0
		_prims = 0.0
		_draws = 0.0
	return false
