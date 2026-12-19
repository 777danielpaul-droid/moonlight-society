extends SceneTree
## Backt die Manekina-Kleider einmalig auf das VRM-Skelett der weiblichen NPC-Figur.
## Aufruf (im Projektordner): godot --headless --path . -s _werkzeuge/bake_outfits.gd
## Muss wiederholt werden, wenn sich FIT_SCALE / ARM_DEG oder die Modelle aendern.

const Outfit := preload("res://scripts/living_city/npc_outfit.gd")

## Groessenanpassung Mannequin (ca. 1.55 m) -> VRM-Figur.
const FIT_SCALE := 0.946
## Armwinkel des Mannequins (A-Pose), Grad zur Senkrechten.
const ARM_DEG := 25.0

const OUTFITS := {
	"study_in_bloom": "a_study_in_bloom_-_manekina.glb",
	"butterfly_resplendence": "butterfly_resplendence_-_manekina.glb",
	"candlelit_revelry": "candlelit_revelry_-_manekina.glb",
	"dreamkeeper_plush": "dreamkeeper_plush_-_manekina.glb",
	"spiritvessel": "spiritvessel_tzitzimitl_-_manekina.glb",
}


func _initialize() -> void:
	var ps := load("res://assets/models/npc/npc_female1.glb") as PackedScene
	if ps == null:
		push_error("npc_female1.glb nicht ladbar")
		quit(1)
		return
	var fails := 0
	for id in OUTFITS:
		print("== ", id)
		var vrm := ps.instantiate() as Node3D
		var holder := Node3D.new()
		holder.add_child(vrm)
		var ok: bool = Outfit.bake(vrm, "res://assets/models/npc/clothes/" + str(OUTFITS[id]), Outfit.BAKED_DIR + id + ".res", FIT_SCALE, ARM_DEG)
		if not ok:
			fails += 1
		holder.free()
	quit(1 if fails > 0 else 0)
