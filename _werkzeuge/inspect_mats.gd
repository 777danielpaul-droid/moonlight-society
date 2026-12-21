extends Node
## Alle Materialnamen + Meshes mit Flaechen vorn/hinten ausgeben:  CAR=<id> godot --headless --path . res://_werkzeuge/inspect_mats.tscn
var _b: CarVisualBuilder
var _wait := 0


func _ready() -> void:
	var id := OS.get_environment("CAR")
	_b = CarVisualBuilder.new()
	add_child(_b)
	_b.build_car(id, GameState.get_car_config(id), true)
	_wait = 45


func _process(_d: float) -> void:
	if _wait <= 0:
		return
	_wait -= 1
	if _wait > 0:
		return
	var inv: Transform3D = _b.chassis_root.global_transform.affine_inverse()
	var total := AABB()
	var first := true
	var rows: Array[String] = []
	for n in _b.chassis_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var bb: AABB = (inv * mi.global_transform) * mi.get_aabb()
		if bb.size.x > 1.2 and bb.size.z > 3.0 and bb.size.x < 3.0 and bb.size.z < 6.5:
			total = bb if first else total.merge(bb)
			first = false
		var mats: Array[String] = []
		for s in range(mi.mesh.get_surface_count()):
			var m: Material = mi.get_surface_override_material(s)
			if m == null:
				m = mi.mesh.surface_get_material(s)
			var tag := "-"
			if m:
				tag = m.resource_name
				if m == _b._headlight_mat:
					tag += "[HEADMAT]"
				if m == _b.brake_light_mat:
					tag += "[BRAKEMAT]"
				if m is StandardMaterial3D and (m as StandardMaterial3D).emission_enabled:
					tag += "[EMISS]"
			mats.append(tag)
		if bb.size.x < 1.0 and bb.size.y < 1.0 and bb.size.length() > 0.05:
			rows.append("  %s c=%s sz=%s mats=%s" % [mi.name, str(bb.get_center().snapped(Vector3.ONE * 0.01)), str(bb.size.snapped(Vector3.ONE * 0.01)), str(mats)])
	print("==== ", OS.get_environment("CAR"), " body aabb ", str(total.position.snapped(Vector3.ONE * 0.01)), " .. ", str(total.end.snapped(Vector3.ONE * 0.01)))
	for r in rows:
		if "[HEADMAT]" in r or "[BRAKEMAT]" in r or "[EMISS]" in r or "light" in r.to_lower() or "lamp" in r.to_lower() or "led" in r.to_lower() or "emiss" in r.to_lower() or "glass" in r.to_lower() or "drl" in r.to_lower() or "tail" in r.to_lower() or "head" in r.to_lower():
			print(r.substr(0, 260))
	get_tree().quit()
