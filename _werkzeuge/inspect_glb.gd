extends SceneTree
## Gibt Knotenbaum, Groessen, Materialien einer GLB aus:
##   GLB=res://pfad.glb godot --headless --path . -s _werkzeuge/inspect_glb.gd

func _initialize() -> void:
	var path := OS.get_environment("GLB")
	var ps := load(path) as PackedScene
	if ps == null:
		print("LADEN FEHLGESCHLAGEN: ", path)
		quit()
		return
	var m := ps.instantiate()
	root.add_child(m)
	var tris := 0
	var mats := {}
	var lines: Array[String] = []
	_walk(m, 0, lines, int(OS.get_environment("DEPTH")) if OS.get_environment("DEPTH") != "" else 4)
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var a := mi.mesh.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else a[Mesh.ARRAY_VERTEX].size()) / 3
			var mat := mi.mesh.surface_get_material(s)
			mats[mat.resource_name if mat else "<keins>"] = true
	for l in lines:
		print(l)
	var box := _aabb(m)
	print("AABB pos=", box.position, " size=", box.size)
	print("Dreiecke: ", tris)
	print("Materialien: ", mats.keys())
	quit()


func _walk(n: Node, depth: int, lines: Array[String], max_depth: int) -> void:
	if depth > max_depth:
		return
	var s := "  ".repeat(depth) + n.name + " [" + n.get_class() + "]"
	if n is Node3D:
		var t := (n as Node3D).transform
		s += " pos=%s scale=%s" % [str(t.origin.snapped(Vector3(0.001, 0.001, 0.001))), str(t.basis.get_scale().snapped(Vector3(0.001, 0.001, 0.001)))]
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var bb := (n as MeshInstance3D).get_aabb()
		s += " aabb=%s/%s" % [str(bb.position.snapped(Vector3(0.01, 0.01, 0.01))), str(bb.size.snapped(Vector3(0.01, 0.01, 0.01)))]
	lines.append(s)
	for c in n.get_children():
		_walk(c, depth + 1, lines, max_depth)


func _aabb(n: Node) -> AABB:
	var res := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var bb := _rel(mi, n) * mi.get_aabb()
		if first:
			res = bb
			first = false
		else:
			res = res.merge(bb)
	return res


func _rel(node: Node3D, anc: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != anc:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
