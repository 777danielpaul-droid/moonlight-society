extends SceneTree
## Kompakte Auto-Analyse: GLB=res://... godot --headless --path . -s _werkzeuge/inspect_car2.gd
## Gibt pro MeshInstance: Elternkette (3 Ebenen), Mitte/Groesse in Wurzel-Koordinaten, Dreiecke, Materialien.


func _initialize() -> void:
	var ps := load(OS.get_environment("GLB")) as PackedScene
	if ps == null:
		print("LADEN FEHLGESCHLAGEN")
		quit()
		return
	var m := ps.instantiate() as Node3D
	root.add_child(m)
	var total := AABB()
	var first := true
	var tris := 0
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var bb: AABB = _rel(mi, m) * mi.get_aabb()
		var t := 0
		var mats: Array[String] = []
		for s in range(mi.mesh.get_surface_count()):
			var a := mi.mesh.surface_get_arrays(s)
			var ind = a[Mesh.ARRAY_INDEX]
			t += (ind.size() if ind != null else a[Mesh.ARRAY_VERTEX].size()) / 3
			var mat := mi.mesh.surface_get_material(s)
			mats.append(mat.resource_name if mat else "-")
		tris += t
		total = bb if first else total.merge(bb)
		first = false
		var chain := mi.name
		var p := mi.get_parent()
		for k in range(3):
			if p == null or p == m:
				break
			chain = p.name + "/" + chain
			p = p.get_parent()
		print("M|%s|c=%s|s=%s|t=%d|%s|vis=%s" % [chain, str(bb.get_center().snapped(Vector3.ONE * 0.001)), str(bb.size.snapped(Vector3.ONE * 0.001)), t, str(mats), str(mi.visible)])
	print("TOTAL c=%s size=%s min=%s tris=%d" % [str(total.get_center().snapped(Vector3.ONE * 0.001)), str(total.size.snapped(Vector3.ONE * 0.001)), str(total.position.snapped(Vector3.ONE * 0.001)), tris])
	quit()


func _rel(node: Node3D, anc: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != anc:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
