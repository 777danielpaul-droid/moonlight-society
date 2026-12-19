class_name MaterialClassifier
extends RefCounted
## Ordnet ein Material anhand seines Namens (und des Mesh-Namens) einer PbrLib-Klasse zu.
## Leerer String = Material unveraendert lassen (Glas, Fenster, Schwarz, Dunkel, Emission ...).
## Reihenfolge ist wichtig: spezifische Treffer vor allgemeinen.

const SKIP_TOKENS := ["glass", "window", "black", "neon", "emis", "sign", "lamp", "light_fix"]


static func classify(mat_name: String, mesh_name: String = "") -> String:
	var m := mat_name.to_lower()
	var full := (mesh_name + " " + mat_name).to_lower()
	# Hartes Ausschliessen: Glas, Fenster, Schilder ...
	for t in SKIP_TOKENS:
		if m.contains(t):
			return ""
	if full.contains("roof"):
		return "roof_tile"
	if m.contains("wood") or m == "brown":
		return "wood"
	if m.contains("brick") or m == "darkred":
		return "brick"
	if m.contains("grey") or m.contains("gray") or m.contains("concrete"):
		return "concrete"
	# Wandtoene der Quaternius-Pakete
	if m in ["main", "beige", "lightyellow", "light", "white"] or full.contains("shell") or m.contains("plaster"):
		return "plaster"
	return ""
