extends SceneTree
## Listet Materialien der NPC-VRMs (Name, Typ, Farbe, Textur-Durchschnittsfarbe).
## Aufruf: godot --headless --path . -s _werkzeuge/dump_npc_materials.gd

func _initialize() -> void:
	for p in ["res://assets/models/npc/npc_male.glb", "res://assets/models/npc/npc_female1.glb"]:
		print("=== ", p.get_file())
		var root := (load(p) as PackedScene).instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				var info := "-"
				if m is BaseMaterial3D:
					var b := m as BaseMaterial3D
					var avg := "keine Textur"
					if b.albedo_texture != null:
						var img := b.albedo_texture.get_image()
						if img != null:
							if img.is_compressed():
								img.decompress()
							img.resize(1, 1)
							avg = "tex-avg=" + str(img.get_pixel(0, 0).to_html(false))
					info = "Base albedo=%s %s" % [b.albedo_color.to_html(false), avg]
				elif m is ShaderMaterial:
					info = "ShaderMaterial"
				print("  %-14s s%d %-48s %s" % [str(mi.name).substr(0, 14), i, (m.resource_name if m else "-"), info])
		root.free()
	quit()
