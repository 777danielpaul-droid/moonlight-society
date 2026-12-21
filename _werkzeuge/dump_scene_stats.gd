extends SceneTree
## Dumpt Szenenstruktur der Hauptszene: Top-Level-Knoten mit Zahl der Nachkommen, Licht-/MultiMesh-Statistik.
## Aufruf: godot --path . -s _werkzeuge/dump_scene_stats.gd --resolution 1600x900

var _frame := 0


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func _process(_d: float) -> bool:
	_frame += 1
	if _frame < 200:
		return false
	var main := root.get_child(root.get_child_count() - 1)
	print("STAT === Top-Level unter ", main.name)
	for c in main.get_children():
		var n := c.find_children("*", "", true, false).size()
		var mm := 0
		var inst := 0
		for m in c.find_children("*", "MultiMeshInstance3D", true, false):
			mm += 1
			inst += (m as MultiMeshInstance3D).multimesh.instance_count if (m as MultiMeshInstance3D).multimesh else 0
		var mi := c.find_children("*", "MeshInstance3D", true, false).size()
		var lights := 0
		var shadow_lights := 0
		for l in c.find_children("*", "Light3D", true, false):
			lights += 1
			if (l as Light3D).shadow_enabled:
				shadow_lights += 1
		print("STAT %-28s %-22s nodes=%6d meshinst=%5d multimesh=%4d (inst=%7d) lights=%3d shadow_lights=%2d" % [c.name, c.get_class(), n, mi, mm, inst, lights, shadow_lights])
	var vp := root.get_viewport()
	print("STAT MSAA3D=%s scaling=%s scale=%.2f taa=%s ssao=%s ssr=%s sdfgi=%s glow=%s" % [vp.msaa_3d, vp.scaling_3d_mode, vp.scaling_3d_scale, vp.use_taa, "?", "?", "?", "?"])
	var we := main.find_children("*", "WorldEnvironment", true, false)
	if we.size() > 0:
		var e := (we[0] as WorldEnvironment).environment
		if e:
			print("STAT env: ssao=%s ssil=%s ssr=%s sdfgi=%s glow=%s volfog=%s fog=%s" % [e.ssao_enabled, e.ssil_enabled, e.ssr_enabled, e.sdfgi_enabled, e.glow_enabled, e.volumetric_fog_enabled, e.fog_enabled])
	print("STAT draw=%d objs=%d prims=%d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
	return true
