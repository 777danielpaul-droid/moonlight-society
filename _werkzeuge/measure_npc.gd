extends SceneTree
## Messwerkzeug: gibt Maße der NPC-Modelle und Kleider aus (Hoehe = Y nach Modell-Transforms).
## Aufruf: godot --headless --path . -s _werkzeuge/measure_npc.gd

func _xf(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root.get_parent():
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _initialize() -> void:
	var base := "res://assets/models/npc/"
	for p in [base + "npc_female1.glb", base + "npc_male.glb", base + "clothes/female_base_model.glb",
			base + "clothes/a_study_in_bloom_-_manekina.glb", base + "clothes/butterfly_resplendence_-_manekina.glb",
			base + "clothes/candlelit_revelry_-_manekina.glb", base + "clothes/dreamkeeper_plush_-_manekina.glb",
			base + "clothes/spiritvessel_tzitzimitl_-_manekina.glb"]:
		var ps := load(p) as PackedScene
		print("=== ", p.get_file())
		if ps == null:
			continue
		var root := ps.instantiate() as Node3D
		var holder := Node3D.new()
		holder.add_child(root)
		var total := AABB()
		var first := true
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var b: AABB = _xf(mi, root) * mi.mesh.get_aabb()
			var nm := mi.name.substr(0, 24)
			print("  %-26s y=%.3f..%.3f  x=%.3f..%.3f z=%.3f..%.3f surf=%d" % [nm, b.position.y, b.end.y, b.position.x, b.end.x, b.position.z, b.end.z, mi.mesh.get_surface_count()])
			if first:
				total = b
				first = false
			else:
				total = total.merge(b)
		print("  TOTAL y=%.3f..%.3f  x=%.3f..%.3f z=%.3f..%.3f" % [total.position.y, total.end.y, total.position.x, total.end.x, total.position.z, total.end.z])
		holder.free()
	quit()
