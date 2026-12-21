extends SceneTree
## Zeigt Groesse/Ausrichtung/Materialien eines Auto-GLB. Aufruf: CAR=res://... godot --headless --path . -s _werkzeuge/inspect_car.gd

func _xf(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	var stop: Node = root.get_parent()
	while cur != null and cur != stop:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

func _initialize() -> void:
	var ps := load(OS.get_environment("CAR")) as PackedScene
	var root := ps.instantiate() as Node3D
	var holder := Node3D.new()
	holder.add_child(root)
	var total := AABB()
	var first := true
	var mats := {}
	var n_mesh := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		n_mesh += 1
		var b: AABB = _xf(mi, root) * mi.mesh.get_aabb()
		total = b if first else total.merge(b)
		first = false
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var nm := m.resource_name if m else "-"
			mats[nm] = int(mats.get(nm, 0)) + 1
			if OS.get_environment("MATS") != "" and OS.get_environment("MATS").split(",").has(nm):
				var c := b.get_center()
				print("   [%s] %-26s mesh=%-28s mitte=(%.2f, %.2f, %.2f) groesse=(%.2f, %.2f, %.2f)" % [nm, str(mi.name).substr(0, 26), str(mi.mesh.resource_name).substr(0, 28), c.x, c.y, c.z, b.size.x, b.size.y, b.size.z])
	print("Meshes: ", n_mesh, "  Root-Transform: ", root.transform)
	print("AABB  x=%.2f..%.2f  y=%.2f..%.2f  z=%.2f..%.2f   (Groesse %.2f x %.2f x %.2f)" % [total.position.x, total.end.x, total.position.y, total.end.y, total.position.z, total.end.z, total.size.x, total.size.y, total.size.z])
	var keys := mats.keys()
	keys.sort()
	for k in keys:
		var m2 := ""
		print("  Material %-40s x%d" % [str(k), int(mats[k])])
	holder.free()
	quit()
