extends Node
## Lampen-Analyse: wo sitzen Scheinwerfer/Rueckleuchten wirklich im Modell und wo stehen die Lichter?
##   godot --headless --path . res://_werkzeuge/inspect_lamps.tscn      (optional CAR=<id>)
var _frame := 0
var _ids: Array = []
var _i := 0
var _b: CarVisualBuilder
var _wait := 0
var _cur := ""
const KEYS := ["headl", "drl", "taill", "tailig", "lighta", "lightb", "lamp", "light_emiss", "led_head", "led_tail", "red_glass", "reflector_", "blinker", "indicator", "rear_light", "frontlight", "hl_", "tl_"]


func _ready() -> void:
	var only := OS.get_environment("CAR")
	if only != "":
		_ids = [only]
	else:
		_ids = GameState.CAR_CATALOG.keys()


func _process(_d: float) -> void:
	_frame += 1
	if _frame < 5:
		return
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_report(_cur)
		return
	if _i >= _ids.size():
		get_tree().quit(0)
		return
	var id: String = _ids[_i]
	_i += 1
	if _b and is_instance_valid(_b):
		_b.queue_free()
	_b = CarVisualBuilder.new()
	add_child(_b)
	_b.build_car(id, GameState.get_car_config(id), true)
	_cur = id
	_wait = 40


func _report(id: String) -> void:
	print("==== ", id, " ====")
	for sp in _b.headlight_spots:
		print("  SPOT     pos=", sp.position.snapped(Vector3.ONE * 0.01))
	for h in _b._headlight_halos:
		print("  HALO     pos=", h.position.snapped(Vector3.ONE * 0.01))
	if _b._brake_glow_light:
		print("  BRAKEGLOW pos=", _b._brake_glow_light.position.snapped(Vector3.ONE * 0.01))
	var inv: Transform3D = _b.chassis_root.global_transform.affine_inverse()
	var shown := 0
	for n in _b.chassis_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var t: Transform3D = inv * mi.global_transform
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			var kind := ""
			if mat == _b._headlight_mat:
				kind = "HEADMAT"
			elif mat == _b.brake_light_mat:
				kind = "BRAKEMAT"
			else:
				var mn := (mat.resource_name + " " + String(mi.name)).to_lower()
				for key in KEYS:
					if key in mn:
						kind = "kand:" + key
						break
			if kind == "":
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			# Quadranten: vorne/hinten x links/rechts, in Chassis-Koordinaten
			var q: Dictionary = {}
			for v in verts:
				var p := t * v
				var key2 := ("F" if p.z < 0.0 else "R") + ("L" if p.x < 0.0 else "R")
				if not q.has(key2):
					q[key2] = AABB(p, Vector3.ZERO)
				else:
					q[key2] = (q[key2] as AABB).expand(p)
			var line := "  %-14s %s mat=%s tris=%d |" % [kind, mi.name, mat.resource_name, verts.size() / 3]
			for k in q.keys():
				var bb: AABB = q[k]
				line += " %s c=%s sz=%s;" % [k, str(bb.get_center().snapped(Vector3.ONE * 0.01)), str(bb.size.snapped(Vector3.ONE * 0.01))]
			print(line.substr(0, 420))
			shown += 1
			if shown > 14:
				return
