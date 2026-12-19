extends SceneTree
## Listet Materialien der city_3d-Gebaeude: Name, Farbe, Textur, UVs, Groesse.
## Aufruf: godot --headless --path . -s _werkzeuge/dump_building_materials.gd

const FILES := ["block_4story", "block_6story", "block_2story_shop", "tower_1_large", "tower_3_big", "apartment_modern"]

func _initialize() -> void:
	for f in FILES:
		var p := "res://assets/models/city_3d/%s.glb" % f
		print("=== ", f)
		var root := (load(p) as PackedScene).instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var aabb := mi.get_aabb().size
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				var arrays := mi.mesh.surface_get_arrays(i)
				var has_uv: bool = arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() > 0
				var info := "-"
				if m is BaseMaterial3D:
					var b := m as BaseMaterial3D
					info = "col=%s tex=%s rough=%.2f metal=%.2f emis=%s" % [b.albedo_color.to_html(false), str(b.albedo_texture != null), b.roughness, b.metallic, str(b.emission_enabled)]
				print("  %-16s s%d %-26s uv=%s size=(%.1f,%.1f,%.1f) %s" % [str(mi.name).substr(0, 16), i, (m.resource_name if m else "-"), str(has_uv), aabb.x, aabb.y, aabb.z, info])
		root.free()
	quit()
