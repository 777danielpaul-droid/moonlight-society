extends SceneTree
## Listet pro Felgen-GLB alle Meshes (Wurzel-Koordinaten, Groesse, Dreiecke, Materialien):
##   godot --headless --path . -s _werkzeuge/inspect_rims.gd

const DIR := "res://assets/models/cars_realistic/newcars/wheels/"


func _initialize() -> void:
	var da := DirAccess.open(DIR)
	var files: Array[String] = []
	for f in da.get_files():
		if f.ends_with(".glb"):
			files.append(f)
	files.sort()
	for f in files:
		var ps := load(DIR + f) as PackedScene
		if ps == null:
			print("LADEN FEHLGESCHLAGEN: ", f)
			continue
		var m := ps.instantiate() as Node3D
		root.add_child(m)
		print("=== ", f)
		var total := AABB()
		var first := true
		var idx := 0
		for n in m.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var bb: AABB = _rel(mi, m) * mi.get_aabb()
			var tris := 0
			var mats: Array[String] = []
			for s in range(mi.mesh.get_surface_count()):
				var a := mi.mesh.surface_get_arrays(s)
				var ind = a[Mesh.ARRAY_INDEX]
				tris += (ind.size() if ind != null else a[Mesh.ARRAY_VERTEX].size()) / 3
				var mat := mi.mesh.surface_get_material(s)
				mats.append(mat.resource_name if mat else "-")
			print("  #%d %s  c=%s size=%s tris=%d mats=%s" % [idx, mi.name, str(bb.get_center().snapped(Vector3(0.001, 0.001, 0.001))), str(bb.size.snapped(Vector3(0.001, 0.001, 0.001))), tris, str(mats)])
			idx += 1
			total = bb if first else total.merge(bb)
			first = false
		print("  GESAMT c=%s size=%s" % [str(total.get_center().snapped(Vector3(0.001, 0.001, 0.001))), str(total.size.snapped(Vector3(0.001, 0.001, 0.001)))])
		m.queue_free()
	quit()


func _rel(node: Node3D, anc: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != anc:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
