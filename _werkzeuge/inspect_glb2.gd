extends SceneTree
## Teile-Masse einer GLB, Kette der Knoten-Transformationen manuell (in Modell-Metern nach x100): GLB=res://x.glb
func _rel(node: Node3D, anc: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != anc:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

func _initialize() -> void:
	var m := (load(OS.get_environment("GLB")) as PackedScene).instantiate()
	root.add_child(m)
	for g in ["group2", "group3", "group4", "group5"]:
		var gn := m.find_child(g, true, false) as Node3D
		print(g, " pos=", gn.position, " rot_deg=", (gn.rotation * 180.0 / PI).snapped(Vector3(0.1, 0.1, 0.1)), " quat=", gn.quaternion)
	var all := AABB()
	var first := true
	for c in m.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var n := mi.name.replace("car_aston_martin_valhalla_", "")
		var bb := _rel(mi, m) * mi.get_aabb()
		bb = AABB(bb.position * 100.0, bb.size * 100.0)
		if "door" in n or "steering_wheel_interior" in n or "diffuser_10_tiled" in n or "chassis_carpaint_LOD2" in n or "wheelFL_tire_tires" in n or "wheelBR_tire_tires" in n or "wing" in n or "glass_glass" in n or "headl" in n or "emissive" in n:
			print(n.substr(0, 40), " pos=", bb.position.snapped(Vector3(0.01, 0.01, 0.01)), " size=", bb.size.snapped(Vector3(0.01, 0.01, 0.01)))
		if first:
			all = bb
			first = false
		else:
			all = all.merge(bb)
	print("GESAMT pos=", all.position.snapped(Vector3(0.01, 0.01, 0.01)), " size=", all.size.snapped(Vector3(0.01, 0.01, 0.01)))
	quit()
