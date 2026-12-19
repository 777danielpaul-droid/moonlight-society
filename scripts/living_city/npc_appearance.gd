class_name NPCAppearance
extends RefCounted
## Individuelles Aussehen fuer die VRM-NPCs: Haarfarbe, Hautton und (bei Maennern) Jacken-/Hosenfarbe
## aus den NPC-Daten ("hair", "skin", "jacket", "pants" in npc_database.gd).
##
## Die VRM-Texturen sind nicht weiss, deshalb wird die Zielfarbe relativ zur Durchschnittsfarbe der
## jeweiligen Textur eingestellt (albedo_color = Ziel / Durchschnitt). So bleiben Schattierung und Details erhalten.

## Durchschnittsfarbe der Original-Texturen ("m:" = maennliches Modell, "f:" = weibliches Modell).
const AVG := {
	"m:N00_000_Hair_00_HAIR": Color("494545"),
	"m:N00_000_00_HairBack_00_HAIR": Color("383535"),
	"m:N00_007_01_Tops_01_CLOTH_02": Color("3d3b3c"),
	"m:N00_001_02_Bottoms_01_CLOTH": Color("474445"),
	"f:N00_000_Hair_00_HAIR_01": Color("bbd2ea"),
	"f:N00_000_Hair_00_HAIR_02": Color("b4cee8"),
	"f:N00_000_Hair_00_HAIR_03": Color("c9ddf0"),
	"f:N00_000_00_HairBack_00_HAIR": Color("b5c6e9"),
	"f:Accessory_FoxTail_01_CLOTH": Color("b9cce7"),
}
## Haut der Original-Modelle (Gesicht), als Bezug fuer den Hautton.
const SKIN_REF_MALE := Color("ffddca")
const SKIN_REF_FEMALE := Color("fff3e5")
const MAX_BOOST := 4.5


static func _is_female(vrm_root: Node) -> bool:
	for n in vrm_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null and m.resource_name.contains("FoxTail"):
				return true
	return false


static func _ratio(target: Color, avg: Color) -> Color:
	return Color(
		minf(target.r / maxf(avg.r, 0.05), MAX_BOOST),
		minf(target.g / maxf(avg.g, 0.05), MAX_BOOST),
		minf(target.b / maxf(avg.b, 0.05), MAX_BOOST), 1.0)


## tint_clothes: Jacken-/Hosenfarbe der Maenner anwenden (bei Frauen mit Outfit nicht noetig).
static func apply(vrm_root: Node, def: Dictionary, tint_clothes: bool = true) -> void:
	var female := _is_female(vrm_root)
	var prefix := "f:" if female else "m:"
	var has_hair := def.has("hair")
	var has_skin := def.has("skin")
	var skin_tint := Color.WHITE
	if has_skin:
		var skin: Color = def["skin"]
		var ref := SKIN_REF_FEMALE if female else SKIN_REF_MALE
		skin_tint = Color(minf(skin.r / ref.r, 1.1), minf(skin.g / ref.g, 1.1), minf(skin.b / ref.b, 1.1), 1.0)
	for n in vrm_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null:
				continue
			var key := prefix + src.resource_name.replace(" (Instance)", "")
			var col := Color.WHITE
			var changed := false
			if has_hair and AVG.has(key) and (key.contains("_HAIR") or key.contains("FoxTail")):
				col = _ratio(def["hair"], AVG[key])
				changed = true
			elif has_skin and (key.contains("_SKIN") or key.contains("FaceMouth")):
				col = skin_tint
				changed = true
			elif tint_clothes and not female and def.has("jacket") and key.ends_with("Tops_01_CLOTH_02"):
				col = _ratio(def["jacket"], AVG[key])
				changed = true
			elif tint_clothes and not female and def.has("pants") and key.ends_with("Bottoms_01_CLOTH"):
				col = _ratio(def["pants"], AVG[key])
				changed = true
			if changed:
				var m := src.duplicate() as BaseMaterial3D
				m.albedo_color = col
				mi.set_surface_override_material(i, m)
