class_name MaterialUpgrader
extends RefCounted
## Wertet Materialien zur Laufzeit auf (non-destruktiv: Originaldateien bleiben unangetastet).
## Regeln:
##  - Material mit brauchbarer Albedo-Textur bleibt unveraendert.
##  - Emissive Materialien bleiben unveraendert.
##  - Nur Materialien, die der MaterialClassifier einer PbrLib-Klasse zuordnet, werden ersetzt.
## Globaler Schalter (Standard: aus). Einschalten per Kommandozeile:
##   godot --path . -- --pbr        oder        MS_PBR=1 godot --path .

static var enabled: bool = OS.get_environment("MS_PBR") == "1" or OS.get_cmdline_user_args().has("--pbr")
static var _swap_map: Dictionary = {}


## Liefert fuer ein MaterialLibrary-Material (Putz, Dach, Holz) das PBR-Pendant, sonst das Original.
static func swap_material(mat: Material) -> Material:
	if not enabled or mat == null:
		return mat
	if _swap_map.is_empty():
		for i in 3:
			var rm := MaterialLibrary.get_euro_roof_material(i)
			_swap_map[rm] = PbrLib.get_material("roof_slate" if i == 2 else "roof_tile", rm.albedo_color)
		for i in MaterialLibrary.EURO_PLASTER_PALETTE.size():
			_swap_map[MaterialLibrary.get_euro_plaster_material(i)] = PbrLib.get_material("plaster", MaterialLibrary.EURO_PLASTER_PALETTE[i])
		for i in MaterialLibrary.EURO_WOOD_PALETTE.size():
			_swap_map[MaterialLibrary.get_euro_wood_material(i)] = PbrLib.get_material("wood", MaterialLibrary.EURO_WOOD_PALETTE[i])
	return _swap_map.get(mat, mat)


## GLB-/Szenen-Import: setzt surface_override_material, das Quellmesh bleibt unveraendert.
static func upgrade_scene(root: Node) -> int:
	var count := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if not (m is BaseMaterial3D):
				continue
			var b := m as BaseMaterial3D
			if b.albedo_texture != null or b.emission_enabled:
				continue
			var cls := MaterialClassifier.classify(str(b.resource_name), str(mi.name))
			if cls == "":
				continue
			if cls == "roof_tile" and b.albedo_color.b > b.albedo_color.r:
				cls = "roof_slate" # blaeuliche/graue Daecher = Schiefer
			mi.set_surface_override_material(i, PbrLib.get_material(cls, b.albedo_color))
			count += 1
	return count


## Prozedurale Haeuser (MeshBatcher): ersetzt Plaster-, Dach- und Holzmaterial per material_override.
## Stein (Ashlar), Fenster, Eisen usw. bleiben unveraendert.
static func upgrade_procedural(root: Node) -> int:
	var was := enabled
	enabled = true
	var count := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.material_override == null:
			continue
		var sw := swap_material(mi.material_override)
		if sw != mi.material_override:
			mi.material_override = sw
			count += 1
	enabled = was
	return count
