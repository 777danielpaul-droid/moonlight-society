class_name TerrainRing
extends RefCounted
## Landschafts-Ring (Terrain3D) um und zwischen den Staedten: Huegel, Waldboden, Felsen,
## Feldwege, Waldstuecke. Die Daten werden NICHT zur Laufzeit berechnet, sondern von
## _werkzeuge/bake_terrain.gd gebacken (res://terrain_data/). Fehlen sie, ist dieses Skript
## komplett wirkungslos und die alte flache Welt bleibt unveraendert (Fallback).
##
## Oeffentlich:
##   TerrainRing.available()            -> true, wenn gebackene Daten da sind (und nicht gebacken wird)
##   TerrainRing.height_at(x, z)        -> Gelaendehoehe relativ zur alten Ebene y=0 (0, wenn nicht verfuegbar)
##   TerrainRing.build(city)            -> baut Terrain3D + Vegetation unter `city`

const DATA_DIR := "res://terrain_data"
const READY_FILE := DATA_DIR + "/ready.txt"
const HEIGHT_FILE := DATA_DIR + "/height.bin"
const TREES_FILE := DATA_DIR + "/trees.bin"
const ROCKS_FILE := DATA_DIR + "/rocks.bin"
const FLORA_FILE := DATA_DIR + "/flora_mask.bin"
const TEX := "res://assets/textures/terrain/"

# Raster der gebackenen Hoehendatei (muss zu bake_terrain.gd passen)
const X0 := -1024.0
const Z0 := -1024.0
const STEP := 2.0
const NX := 1024
const NZ := 1792
const FLAT_Y := -0.03     # Hoehe der "flachen" Bereiche (knapp unter der alten Ebene y=0 -> kein Z-Fighting)

static var bake_mode := false
static var _avail := -1
static var _h := PackedFloat32Array()


## Schalter: Ring ausschalten mit `godot --path . -- --no-terrain` oder MS_NO_TERRAIN=1.
## Dann bleibt die alte flache Welt mit den generierten Bergen komplett unveraendert.
static func switched_on() -> bool:
	if OS.get_environment("MS_NO_TERRAIN") != "":
		return false
	return not OS.get_cmdline_user_args().has("--no-terrain")


static func available() -> bool:
	if bake_mode or not switched_on():
		return false
	if _avail < 0:
		_avail = 1 if FileAccess.file_exists(READY_FILE) else 0
	return _avail == 1


static func _load_heights() -> void:
	if _h.size() == NX * NZ:
		return
	var f := FileAccess.open(HEIGHT_FILE, FileAccess.READ)
	if f == null:
		_h = PackedFloat32Array()
		_h.resize(NX * NZ)
		return
	_h = f.get_buffer(NX * NZ * 4).to_float32_array()
	if _h.size() != NX * NZ:
		push_warning("TerrainRing: height.bin hat falsche Groesse (%d)" % _h.size())
		_h = PackedFloat32Array()
		_h.resize(NX * NZ)


## Hoehe ueber der alten Ebene (0 in allen flachen Bereichen, auch ohne Terrain-Daten).
static func height_at(x: float, z: float) -> float:
	if not available():
		return 0.0
	_load_heights()
	var fx := (x - X0) / STEP
	var fz := (z - Z0) / STEP
	if fx < 0.0 or fz < 0.0 or fx >= NX - 1 or fz >= NZ - 1:
		return 0.0
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := _h[iz * NX + ix]
	var h10 := _h[iz * NX + ix + 1]
	var h01 := _h[(iz + 1) * NX + ix]
	var h11 := _h[(iz + 1) * NX + ix + 1]
	var h := lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
	return h - FLAT_Y


static func build(city: Node3D) -> void:
	if not available():
		return
	var root := Node3D.new()
	root.name = "LandschaftsRing"
	city.add_child(root)

	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.vertex_spacing = STEP
	terrain.free_editor_textures = false
	terrain.data_directory = DATA_DIR   # vor dem Einhaengen setzen, damit die Regionen geladen werden
	root.add_child(terrain, true)

	var assets: Terrain3DAssets = terrain.assets
	if assets == null:
		push_warning("TerrainRing: Terrain3D hat keine Assets - Landschaft wird nicht texturiert")
		return
	# Name, UV-Skalierung, Rauheit, Toenung. Die CC0-Texturen sind herbstlich hell (Gras ~151/131/89,
	# Fels rotbraun); die Stadtwiese (terrain_photoreal.gdshader) ist dunkles Gruen. Die Toenung
	# gleicht das an, damit am Rand der alten Bodenplatte keine harte Farbkante entsteht.
	var defs := [
		["grass", 0.07, 0.9, Color(0.46, 0.80, 0.58)],
		["forest_floor", 0.08, 0.9, Color(0.62, 0.84, 0.58)],
		["rock", 0.05, 1.0, Color(1.0, 1.2, 1.45)],
		["gravel", 0.09, 0.9, Color(1.0, 1.15, 1.35)],
		["dirt_track", 0.12, 0.9, Color(1.0, 1.0, 1.0)],
	]
	for i in range(defs.size()):
		var ta := Terrain3DTextureAsset.new()
		ta.name = str(defs[i][0])
		ta.albedo_texture = load(TEX + str(defs[i][0]) + "_alb_ht.png")
		ta.normal_texture = load(TEX + str(defs[i][0]) + "_nrm_rgh.png")
		ta.uv_scale = float(defs[i][1])
		ta.albedo_color = defs[i][3]
		assets.set_texture_asset(i, ta)

	# Kollision erst einschalten, wenn die Kamera als Ziel feststeht (attach_camera). Beim Laden ohne
	# Ziel baut Terrain3D Kollisionsformen um den Ursprung und liest dabei ausserhalb der Regionen.
	terrain.collision_mode = 0   # DISABLED
	print("TerrainRing: Terrain3D eingehaengt, %d Texturen" % assets.get_texture_count())

	var veg := TerrainVegetation.new()
	veg.name = "Vegetation"
	root.add_child(veg)
	veg.load_from_files(TREES_FILE, ROCKS_FILE)

	var flora := TerrainFlora.new()
	flora.name = "Flora"
	root.add_child(flora)
	if not flora.load_mask(FLORA_FILE):
		flora.queue_free()   # alte Bake-Daten ohne Maske: einfach ohne Gras/Blumen


## Muss aufgerufen werden, sobald die Spielkamera existiert: LOD-Clipmap und Kollision folgen ihr.
## (Terrain3D erzeugt Kollision nur rund um das Kollisionsziel, die Kamera ist immer nah an Spieler/Auto.)
static func attach_camera(city: Node3D, cam: Camera3D) -> void:
	if city == null or cam == null:
		return
	var terrain := city.get_node_or_null("LandschaftsRing/Terrain3D") as Terrain3D
	if terrain == null:
		return
	terrain.set_camera(cam)
	terrain.set_clipmap_target(cam)
	terrain.set_collision_target(cam)
	terrain.collision_mode = 1   # DYNAMIC_GAME: Kollision nur rund um das Ziel
