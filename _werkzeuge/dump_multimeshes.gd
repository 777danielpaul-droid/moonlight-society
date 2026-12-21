extends SceneTree
## Gruppiert die MultiMeshes der Stadt nach Namen: Anzahl, Instanzen, Dreiecke je Instanz, Schattenwurf.
var _f := 0
func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
func _process(_d: float) -> bool:
	_f += 1
	if _f < 240:
		return false
	var groups := {}
	for m in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := m as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var key := str(mmi.name).rstrip("0123456789_@")
		if key.begins_with("@"):
			var sz := mmi.multimesh.mesh.get_aabb().size
			var mat := mmi.multimesh.mesh.surface_get_material(0) if mmi.multimesh.mesh.get_surface_count() > 0 else null
			key = "UNNAMED parent=%s mesh=%s aabb=(%.2f,%.2f,%.2f) mat=%s" % [mmi.get_parent().name, mmi.multimesh.mesh.get_class(), sz.x, sz.y, sz.z, (mat.resource_name if mat else "-")]
		var g: Dictionary = groups.get(key, {"n": 0, "inst": 0, "tris": 0, "cast": 0, "tri_per": 0})
		g["n"] += 1
		g["inst"] += mmi.multimesh.instance_count
		var faces := mmi.multimesh.mesh.get_faces().size() / 3
		g["tri_per"] = faces
		g["tris"] += faces * mmi.multimesh.instance_count
		if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			g["cast"] += 1
		groups[key] = g
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a]["tris"] > groups[b]["tris"])
	for k in keys.slice(0, 12):
		var g: Dictionary = groups[k]
		print("MM %-110s nodes=%4d inst=%7d tri/inst=%5d tris_total=%9d cast_shadow_nodes=%4d" % [k, g["n"], g["inst"], g["tri_per"], g["tris"], g["cast"]])
	quit()
	return true
