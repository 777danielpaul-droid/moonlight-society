class_name Nightclub
extends Node3D
## "MOONLIGHT SOCIETY" Nightclub: begehbarer 2-stoeckiger Club (Sketchfab "Night Dance Club Lowpoly",
## 00amza, CC-BY-4.0) mit selbst gebauter Luxus-Fassade aus weissem und schwarzem Marmor.
##
## Das Modell besteht nur aus einseitigen Innenwaenden (von aussen unsichtbar, kein Dach, keine Tuer).
## Darum baut dieses Skript die komplette Aussenhaut: Marmorwaende, Dach, Sockel mit Freitreppe,
## Eingangsportal mit Saeulen und Vordach, Neon-Schriftzug. Die Tuer wird dort ins Modell geschnitten,
## wo der Autor die Wand bereits in Segmente unterteilt hat (x = 0.78 .. 11.15 am Foyer).
##
## Alle Konstanten unten sind in Modell-Koordinaten (Meter). Das Modell hat seinen Boden bei y = 0,
## darum steht der ganze Club auf einem 1,8 m hohen Marmor-Podium (die abgesenkte Tanzflaeche liegt
## im Modell bei y = -1,7).

const CLUB_GLB := "res://assets/models/special/night_dance_club_lowpoly.glb"
const MARBLE_SHADER := "res://shaders/marble_luxury.gdshader"

# Innenflaechen des Modells + Aussenhaut
const IN_W := -19.85
const IN_E := 18.08
const IN_N := -17.47
const IN_FRONT := 19.81
const HALL_S := 14.1
const WALL_T := 1.2
const OUT_W := IN_W - WALL_T
const OUT_E := IN_E + WALL_T
const OUT_N := IN_N - WALL_T
const OUT_FRONT := 21.21

const PORTAL_X0 := 0.78
const PORTAL_X1 := 11.15
const PORTAL_H := 4.36
const PORTAL_CX := 5.965

const BASE_Y := -1.8
const H_SIDE := 11.6
const H_FRONT := 12.6
const ROOF_Y0 := 8.95
const ROOF_Y1 := 9.5
const FOYER_ROOF_Y0 := 4.46
const FOYER_ROOF_Y1 := 4.96

const PODIUM := 1.8
## Verschiebt das Modell so, dass der Node-Ursprung ungefaehr in der Mitte des Grundrisses liegt.
const MODEL_OFFSET := Vector3(1.0, PODIUM, -1.3)

# Freitreppe
const STAIR_X0 := -2.0
const STAIR_X1 := 13.9
const LANDING_Z1 := 23.81
const STEP_RISE := 0.2
const STEP_RUN := 0.6
const STEP_COUNT := 8

## Standort in der Suedstadt (suedoestlich des Skyline-Plaza-Kreisels, Eingang zeigt zum Skyline-Boulevard Sued).
const CITY_POS := Vector3(70.0, 0.0, 1666.0)
const CITY_YAW := 4.712
## Kreis, den die Hochhaus-Platzierung freihalten muss (Mittelpunkt leicht Richtung Eingang verschoben).
const RESERVE_RADIUS := 32.0

static var _mat_cache: Dictionary = {}

var body: Node3D
var model_root: Node3D
var entrance_world: Vector3 = Vector3.ZERO
var club_lights: Array[OmniLight3D] = []
var _light_base: Array[float] = []
var _disco_nodes: Array[Node3D] = []
var _t: float = 0.0


# ==============================================================================
# Oeffentliche API
# ==============================================================================
func build_nightclub(pos: Vector3, yaw: float) -> void:
	position = pos
	rotation.y = yaw
	body = Node3D.new()
	body.name = "ClubBody"
	body.position = MODEL_OFFSET
	add_child(body)

	_build_marble_shell()
	_load_model()
	_build_lights()

	var local_entrance := MODEL_OFFSET + Vector3(PORTAL_CX, 0.1, LANDING_Z1 + 5.4)
	entrance_world = Transform3D(Basis(Vector3.UP, yaw), pos) * local_entrance
	set_process(true)


func is_player_inside(world_pos: Vector3) -> bool:
	if body == null or not is_inside_tree():
		return false
	var lp := body.to_local(world_pos)
	return lp.x > IN_W and lp.x < IN_E and lp.z > IN_N and lp.z < OUT_FRONT and lp.y > -2.4 and lp.y < ROOF_Y0


# ==============================================================================
# Materialien
# ==============================================================================
static func _marble(kind: String) -> ShaderMaterial:
	if _mat_cache.has(kind):
		return _mat_cache[kind] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = load(MARBLE_SHADER) as Shader
	if kind == "white":
		# Carrara / Calacatta: warmes Weiss, graue Adern, ein Hauch Champagner
		m.set_shader_parameter("base_color", Color(0.94, 0.93, 0.915))
		m.set_shader_parameter("vein_color", Color(0.36, 0.38, 0.44))
		m.set_shader_parameter("vein_color2", Color(0.82, 0.72, 0.56))
		m.set_shader_parameter("vein_scale", 0.30)
		m.set_shader_parameter("vein_width", 0.045)
		m.set_shader_parameter("vein_amount", 0.80)
		m.set_shader_parameter("halo_amount", 0.24)
		m.set_shader_parameter("polish_roughness", 0.09)
	else:
		# Nero Marquina: tiefschwarz, feine weisse Adern mit goldenem Schimmer
		m.set_shader_parameter("base_color", Color(0.017, 0.017, 0.022))
		m.set_shader_parameter("vein_color", Color(0.88, 0.88, 0.92))
		m.set_shader_parameter("vein_color2", Color(0.80, 0.62, 0.30))
		m.set_shader_parameter("vein_scale", 0.26)
		m.set_shader_parameter("vein_width", 0.026)
		m.set_shader_parameter("vein_amount", 1.0)
		m.set_shader_parameter("halo_amount", 0.30)
		m.set_shader_parameter("cloud_amount", 0.30)
		m.set_shader_parameter("polish_roughness", 0.06)
	_mat_cache[kind] = m
	return m


static func _gold() -> StandardMaterial3D:
	if _mat_cache.has("gold"):
		return _mat_cache["gold"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.66, 0.30)
	m.metallic = 1.0
	m.roughness = 0.22
	m.clearcoat_enabled = true
	m.clearcoat = 0.4
	_mat_cache["gold"] = m
	return m


# ==============================================================================
# Bau-Helfer
# ==============================================================================
func _collider_box(c: Vector3, s: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.position = c
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	sb.add_child(cs)
	body.add_child(sb)


func _slab(b: MeshBatcher, mat: Material, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, collide: bool = false) -> void:
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var s := Vector3(x1 - x0, y1 - y0, z1 - z0)
	b.add_box(mat, Transform3D(Basis.IDENTITY, c), s, 0.25)
	if collide:
		_collider_box(c, s)


## Wandstueck: schwarzer Sockel (BASE_Y..0) + weisser Marmor (0..top), eine gemeinsame Kollisionsbox.
func _wall(b: MeshBatcher, x0: float, x1: float, z0: float, z1: float, top: float, y_start: float = 0.0) -> void:
	var white := _marble("white")
	var black := _marble("black")
	if y_start <= 0.0:
		_slab(b, black, x0, x1, BASE_Y, 0.0, z0, z1)
		_slab(b, white, x0, x1, 0.0, top, z0, z1)
		_collider_box(Vector3((x0 + x1) * 0.5, (BASE_Y + top) * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, top - BASE_Y, z1 - z0))
	else:
		_slab(b, white, x0, x1, y_start, top, z0, z1, true)


func _pilaster_front(b: MeshBatcher, xc: float, w: float, top: float, depth: float) -> void:
	_slab(b, _marble("black"), xc - w * 0.5, xc + w * 0.5, 0.0, top, OUT_FRONT, OUT_FRONT + depth)


func _gold_line_h(b: MeshBatcher, x0: float, x1: float, y: float, z: float, thick: float = 0.06, depth: float = 0.05) -> void:
	_slab(b, _gold(), x0, x1, y, y + thick, z, z + depth)


# ==============================================================================
# Marmor-Aussenhaut
# ==============================================================================
func _build_marble_shell() -> void:
	var b := MeshBatcher.new()
	var white := _marble("white")
	var black := _marble("black")
	var gold := _gold()
	var pink := MaterialLibrary.get_neon_material(Color(1.0, 0.22, 0.74), 3.4)
	var cyan := MaterialLibrary.get_neon_material(Color(0.22, 0.86, 1.0), 3.0)
	var warm := MaterialLibrary.get_warm_lantern_material(3.2)

	# --- Waende ---------------------------------------------------------------
	_wall(b, OUT_W, IN_W, OUT_N, IN_FRONT, H_SIDE)     # West
	_wall(b, IN_E, OUT_E, OUT_N, IN_FRONT, H_SIDE)     # Ost
	_wall(b, IN_W, IN_E, OUT_N, IN_N, H_SIDE)          # Nord (Rueckseite)
	# Front: links / rechts vom Portal + Sturz darueber
	_wall(b, OUT_W, PORTAL_X0, IN_FRONT, OUT_FRONT, H_FRONT)
	_wall(b, PORTAL_X1, OUT_E, IN_FRONT, OUT_FRONT, H_FRONT)
	_slab(b, white, PORTAL_X0, PORTAL_X1, PORTAL_H, H_FRONT, IN_FRONT, OUT_FRONT, true)
	# Obere Hallen-Suedwand ueber dem niedrigeren Foyer
	_slab(b, white, IN_W, IN_E, FOYER_ROOF_Y0, H_SIDE, HALL_S, HALL_S + WALL_T, true)
	# Daecher (schwarzer Marmor)
	_slab(b, black, IN_W, IN_E, ROOF_Y0, ROOF_Y1, IN_N, HALL_S, true)
	_slab(b, black, IN_W, IN_E, FOYER_ROOF_Y0, FOYER_ROOF_Y1, HALL_S + WALL_T, IN_FRONT, true)
	# Tuerschwelle (schwarz) zwischen Foyer-Boden und Treppenabsatz
	_slab(b, black, PORTAL_X0, PORTAL_X1, -0.3, 0.0, IN_FRONT - 0.06, OUT_FRONT, true)

	# --- Sockelleiste rundum (flaches Band, keine Kollision) -------------------
	_slab(b, black, OUT_W - 0.6, OUT_W, BASE_Y, BASE_Y + 0.5, OUT_N - 0.6, OUT_FRONT + 0.6)
	_slab(b, black, OUT_E, OUT_E + 0.6, BASE_Y, BASE_Y + 0.5, OUT_N - 0.6, OUT_FRONT + 0.6)
	_slab(b, black, OUT_W, OUT_E, BASE_Y, BASE_Y + 0.5, OUT_N - 0.6, OUT_N)
	_slab(b, black, OUT_W, STAIR_X0 - 0.7, BASE_Y, BASE_Y + 0.5, OUT_FRONT, OUT_FRONT + 0.6)
	_slab(b, black, STAIR_X1 + 0.7, OUT_E, BASE_Y, BASE_Y + 0.5, OUT_FRONT, OUT_FRONT + 0.6)

	# --- Gesims + Attika (weisses Gesims, schwarze Abdeckung) -------------------
	_slab(b, white, OUT_W - 0.45, OUT_E + 0.45, H_FRONT - 0.75, H_FRONT - 0.3, IN_FRONT, OUT_FRONT + 0.45)
	_slab(b, black, OUT_W - 0.15, OUT_E + 0.15, H_FRONT, H_FRONT + 0.25, IN_FRONT, OUT_FRONT + 0.15)
	_slab(b, white, OUT_W - 0.45, IN_W, H_SIDE - 0.75, H_SIDE - 0.3, OUT_N - 0.45, IN_FRONT)
	_slab(b, black, OUT_W - 0.15, IN_W, H_SIDE, H_SIDE + 0.25, OUT_N - 0.15, IN_FRONT)
	_slab(b, white, IN_E, OUT_E + 0.45, H_SIDE - 0.75, H_SIDE - 0.3, OUT_N - 0.45, IN_FRONT)
	_slab(b, black, IN_E, OUT_E + 0.15, H_SIDE, H_SIDE + 0.25, OUT_N - 0.15, IN_FRONT)
	_slab(b, white, IN_W, IN_E, H_SIDE - 0.75, H_SIDE - 0.3, OUT_N - 0.45, IN_N)
	_slab(b, black, IN_W, IN_E, H_SIDE, H_SIDE + 0.25, OUT_N - 0.15, IN_N)

	# --- Eckpfeiler (schwarz) ---------------------------------------------------
	for corner in [Vector2(OUT_W, OUT_N), Vector2(OUT_E, OUT_N), Vector2(OUT_W, OUT_FRONT), Vector2(OUT_E, OUT_FRONT)]:
		var cp: Vector2 = corner
		_slab(b, black, cp.x - 0.65, cp.x + 0.65, 0.0, H_FRONT - 0.8, cp.y - 0.65, cp.y + 0.65)
		_slab(b, gold, cp.x - 0.7, cp.x + 0.7, H_FRONT - 0.92, H_FRONT - 0.8, cp.y - 0.7, cp.y + 0.7)

	# --- Front: Pilaster, Schmuckband, Paneele, Neon-Klingen -----------------------
	for xc in [-4.4, -9.0, -13.6, -18.2, 15.6]:
		_pilaster_front(b, float(xc), 0.8, H_FRONT - 0.8, 0.4)
	# Portal-Pfeiler (bis unter den Schriftzug)
	_slab(b, black, PORTAL_X0 - 1.3, PORTAL_X0, 0.0, 7.5, OUT_FRONT, OUT_FRONT + 0.55)
	_slab(b, black, PORTAL_X1, PORTAL_X1 + 1.3, 0.0, 7.5, OUT_FRONT, OUT_FRONT + 0.55)
	_slab(b, gold, PORTAL_X0 - 1.36, PORTAL_X0, 7.5, 7.6, OUT_FRONT, OUT_FRONT + 0.61)
	_slab(b, gold, PORTAL_X1, PORTAL_X1 + 1.36, 7.5, 7.6, OUT_FRONT, OUT_FRONT + 0.61)
	# Horizontales Schmuckband ueber die ganze Front (schwarz + Goldlinie)
	_slab(b, black, OUT_W, OUT_E, 4.55, 4.85, OUT_FRONT, OUT_FRONT + 0.12)
	_gold_line_h(b, OUT_W, OUT_E, 4.85, OUT_FRONT, 0.05, 0.14)
	# Schwarze Paneele mit Goldrahmen in den unteren Feldern
	for xc in [-6.7, -11.3, -15.9, 14.0, 17.1]:
		var px: float = float(xc)
		_slab(b, black, px - 1.2, px + 1.2, 0.9, 3.9, OUT_FRONT, OUT_FRONT + 0.07)
		_slab(b, gold, px - 1.26, px + 1.26, 0.84, 0.9, OUT_FRONT, OUT_FRONT + 0.09)
		_slab(b, gold, px - 1.26, px + 1.26, 3.9, 3.96, OUT_FRONT, OUT_FRONT + 0.09)
		_slab(b, gold, px - 1.26, px - 1.2, 0.9, 3.9, OUT_FRONT, OUT_FRONT + 0.09)
		_slab(b, gold, px + 1.2, px + 1.26, 0.9, 3.9, OUT_FRONT, OUT_FRONT + 0.09)
	# Neon-Klingen in den oberen Feldern (pink / cyan im Wechsel)
	var blade_x: Array[float] = [-2.46, -6.7, -11.3, -15.9, 14.0, 17.1]
	for i in range(blade_x.size()):
		var bx: float = blade_x[i]
		var nm: Material = pink if i % 2 == 0 else cyan
		_slab(b, nm, bx - 0.05, bx + 0.05, 5.6, 11.0, OUT_FRONT, OUT_FRONT + 0.07)

	# --- Schriftzug-Tafel ------------------------------------------------------------
	_slab(b, black, STAIR_X0, STAIR_X1, 7.9, 11.3, OUT_FRONT, OUT_FRONT + 0.3)
	_slab(b, gold, STAIR_X0 - 0.12, STAIR_X1 + 0.12, 11.3, 11.42, OUT_FRONT, OUT_FRONT + 0.38)
	_slab(b, gold, STAIR_X0 - 0.12, STAIR_X1 + 0.12, 7.78, 7.9, OUT_FRONT, OUT_FRONT + 0.38)
	_slab(b, gold, STAIR_X0 - 0.12, STAIR_X0, 7.9, 11.3, OUT_FRONT, OUT_FRONT + 0.38)
	_slab(b, gold, STAIR_X1, STAIR_X1 + 0.12, 7.9, 11.3, OUT_FRONT, OUT_FRONT + 0.38)

	# --- Seiten- und Rueckwand: Pilaster ----------------------------------------------
	for zc in [-14.2, -9.6, -5.0, -0.4, 4.2, 8.8, 13.4, 18.0]:
		var pz: float = float(zc)
		_slab(b, black, OUT_W - 0.4, OUT_W, 0.0, H_SIDE - 0.8, pz - 0.4, pz + 0.4)
		_slab(b, black, OUT_E, OUT_E + 0.4, 0.0, H_SIDE - 0.8, pz - 0.4, pz + 0.4)
	for xc in [-16.0, -11.4, -6.8, -2.2, 2.4, 7.0, 11.6, 16.2]:
		var nx: float = float(xc)
		_slab(b, black, nx - 0.4, nx + 0.4, 0.0, H_SIDE - 0.8, OUT_N - 0.4, OUT_N)
	# Schmuckband auch seitlich / hinten
	_slab(b, black, OUT_W - 0.1, OUT_W, 4.55, 4.85, OUT_N, IN_FRONT)
	_slab(b, black, OUT_E, OUT_E + 0.1, 4.55, 4.85, OUT_N, IN_FRONT)
	_slab(b, black, IN_W, IN_E, 4.55, 4.85, OUT_N - 0.1, OUT_N)

	# --- Vordach + Saeulen ---------------------------------------------------------
	var cx0 := STAIR_X0 - 0.4
	var cx1 := STAIR_X1 + 0.4
	_slab(b, white, cx0, cx1, 6.0, 6.7, OUT_FRONT, 24.0, true)
	_slab(b, black, cx0, cx1, 5.85, 6.95, 23.75, 24.0)
	_gold_line_h(b, cx0, cx1, 6.38, 24.0, 0.07, 0.05)
	_slab(b, pink, STAIR_X0, STAIR_X1, 5.76, 5.84, 23.4, 23.48)
	for lx in [1.4, 4.4, 7.4, 10.4]:
		b.add_cylinder(warm, Transform3D(Basis.IDENTITY, Vector3(float(lx), 5.97, 22.6)), 0.2, 0.2, 0.04, 12, true)
	for colx in [STAIR_X0 + 0.5, STAIR_X1 - 0.5]:
		var px2: float = float(colx)
		b.add_cylinder(black, Transform3D(Basis.IDENTITY, Vector3(px2, 3.0, 23.0)), 0.58, 0.5, 6.0, 20, true)
		b.add_cylinder(gold, Transform3D(Basis.IDENTITY, Vector3(px2, 0.11, 23.0)), 0.8, 0.8, 0.22, 20, true)
		b.add_cylinder(gold, Transform3D(Basis.IDENTITY, Vector3(px2, 5.9, 23.0)), 0.74, 0.74, 0.2, 20, true)
		var csb := StaticBody3D.new()
		csb.position = Vector3(px2, 3.0, 23.0)
		var ccs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.6
		cyl.height = 6.0
		ccs.shape = cyl
		csb.add_child(ccs)
		body.add_child(csb)

	# --- Treppenabsatz: Schachbrett aus schwarzem/weissem Marmor ------------------------
	var tile_w := (STAIR_X1 - STAIR_X0) / 12.0
	var tile_d := (LANDING_Z1 - OUT_FRONT) / 2.0
	for ix in range(12):
		for iz in range(2):
			var mat: Material = white if (ix + iz) % 2 == 0 else black
			_slab(b, mat, STAIR_X0 + tile_w * float(ix), STAIR_X0 + tile_w * float(ix + 1), -0.3, 0.0, OUT_FRONT + tile_d * float(iz), OUT_FRONT + tile_d * float(iz + 1))
	_collider_box(Vector3((STAIR_X0 + STAIR_X1) * 0.5, BASE_Y * 0.5 - 0.0, (OUT_FRONT + LANDING_Z1) * 0.5), Vector3(STAIR_X1 - STAIR_X0 + 1.4, -BASE_Y, LANDING_Z1 - OUT_FRONT))
	# Wangen am Absatz
	_slab(b, black, STAIR_X0 - 0.7, STAIR_X0, BASE_Y, 0.95, OUT_FRONT, LANDING_Z1)
	_slab(b, black, STAIR_X1, STAIR_X1 + 0.7, BASE_Y, 0.95, OUT_FRONT, LANDING_Z1)
	_collider_box(Vector3(STAIR_X0 - 0.35, (BASE_Y + 0.95) * 0.5, (OUT_FRONT + LANDING_Z1) * 0.5), Vector3(0.7, 0.95 - BASE_Y, LANDING_Z1 - OUT_FRONT))
	_collider_box(Vector3(STAIR_X1 + 0.35, (BASE_Y + 0.95) * 0.5, (OUT_FRONT + LANDING_Z1) * 0.5), Vector3(0.7, 0.95 - BASE_Y, LANDING_Z1 - OUT_FRONT))

	# --- Stufen (sichtbar als echte Stufen, begehbar ueber eine Rampe) ----------------------
	for k in range(1, STEP_COUNT + 1):
		var top_y := BASE_Y + STEP_RISE * float(k)
		var z_front := LANDING_Z1 + STEP_RUN * float(STEP_COUNT + 1 - k)
		_slab(b, white, STAIR_X0, STAIR_X1, BASE_Y, top_y, OUT_FRONT, z_front)
		_slab(b, black, STAIR_X0 - 0.7, STAIR_X0, BASE_Y, top_y + 0.95, OUT_FRONT, z_front)
		_slab(b, black, STAIR_X1, STAIR_X1 + 0.7, BASE_Y, top_y + 0.95, OUT_FRONT, z_front)
		_slab(b, gold, STAIR_X0, STAIR_X1, top_y - 0.03, top_y, z_front - 0.02, z_front + 0.04)
		# Kollision der Wangen (die Stufen selbst ersetzt die Rampe)
		_collider_box(Vector3(STAIR_X0 - 0.35, (BASE_Y + top_y + 0.95) * 0.5, (OUT_FRONT + z_front) * 0.5), Vector3(0.7, top_y + 0.95 - BASE_Y, z_front - OUT_FRONT))
		_collider_box(Vector3(STAIR_X1 + 0.35, (BASE_Y + top_y + 0.95) * 0.5, (OUT_FRONT + z_front) * 0.5), Vector3(0.7, top_y + 0.95 - BASE_Y, z_front - OUT_FRONT))
	_build_stair_ramp()

	# --- Vorplatz (schwarzer Marmor) auf Bodenhoehe -------------------------------------
	var apron_z0 := LANDING_Z1 + STEP_RUN * float(STEP_COUNT)
	_slab(b, black, STAIR_X0 - 1.0, STAIR_X1 + 1.0, BASE_Y, BASE_Y + 0.05, apron_z0, apron_z0 + 3.0)

	b.commit_to_node(body, "ClubShell", true, 520.0)

	# --- Schriftzug --------------------------------------------------------------------
	var sign_main := Label3D.new()
	sign_main.name = "ClubSign"
	sign_main.text = "MOONLIGHT SOCIETY"
	sign_main.font_size = 160
	sign_main.pixel_size = 0.0082
	sign_main.modulate = Color(1.0, 0.82, 0.55)
	sign_main.outline_size = 14
	sign_main.outline_modulate = Color(0.95, 0.12, 0.62)
	sign_main.shaded = false
	sign_main.position = Vector3(PORTAL_CX, 9.75, OUT_FRONT + 0.4)
	sign_main.visibility_range_end = 260.0
	body.add_child(sign_main)

	var sign_sub := Label3D.new()
	sign_sub.name = "ClubSignSub"
	sign_sub.text = "·  N I G H T   C L U B  ·"
	sign_sub.font_size = 72
	sign_sub.pixel_size = 0.0082
	sign_sub.modulate = Color(0.55, 0.92, 1.0)
	sign_sub.outline_size = 8
	sign_sub.outline_modulate = Color(0.02, 0.16, 0.28)
	sign_sub.shaded = false
	sign_sub.position = Vector3(PORTAL_CX, 8.55, OUT_FRONT + 0.4)
	sign_sub.visibility_range_end = 200.0
	body.add_child(sign_sub)


func _build_stair_ramp() -> void:
	# Unsichtbare Rampe fuer die Spielfigur (Kapsel ohne Stufen-Logik). Verlaeuft knapp unter den Stufenkanten.
	var run := (-BASE_Y - 0.07) / (STEP_RISE / STEP_RUN)
	var pts := PackedVector3Array()
	for x in [STAIR_X0, STAIR_X1]:
		pts.append(Vector3(float(x), -0.07, LANDING_Z1))
		pts.append(Vector3(float(x), BASE_Y, LANDING_Z1))
		pts.append(Vector3(float(x), BASE_Y, LANDING_Z1 + run))
	var shp := ConvexPolygonShape3D.new()
	shp.points = pts
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shp
	sb.add_child(cs)
	body.add_child(sb)


# ==============================================================================
# Modell laden, Tuer schneiden, Materialien, Kollision
# ==============================================================================
func _load_model() -> void:
	var inst: Node3D = null
	if ResourceLoader.exists(CLUB_GLB):
		var ps := load(CLUB_GLB) as PackedScene
		if ps != null:
			inst = ps.instantiate() as Node3D
	if inst == null and FileAccess.file_exists(CLUB_GLB):
		inst = _runtime_import_glb(ProjectSettings.globalize_path(CLUB_GLB))
	if inst == null:
		push_warning("Nightclub: %s nicht gefunden - es gibt nur Fassade und eine leere Halle." % CLUB_GLB)
		_collider_box(Vector3((IN_W + IN_E) * 0.5, -0.15, (IN_N + IN_FRONT) * 0.5), Vector3(IN_E - IN_W, 0.3, IN_FRONT - IN_N))
		return
	inst.name = "ClubModel"
	body.add_child(inst)
	model_root = inst
	_cut_door_and_trim_roof(inst)
	_tune_materials(inst)
	_add_model_collision(inst)
	_find_disco(inst)


func _runtime_import_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)
	if err != OK:
		push_warning("Nightclub: GLB konnte nicht gelesen werden (Fehler %d)." % err)
		return null
	return doc.generate_scene(st) as Node3D


func _xf_to_body(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != body:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Schneidet die Eingangstuer (zwei Dreiecke der Foyer-Frontwand) heraus und stutzt die
## ueberstehende Dach-Unterseite (Modell reicht bis x = -23.5) auf die Wandflaeche zurueck.
func _cut_door_and_trim_roof(root: Node3D) -> void:
	for n in root.find_children("BaseRoom_Array*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		var to_body := _xf_to_body(mi)
		var inv := to_body.affine_inverse()
		var surfaces: Array = []
		for s in range(mesh.get_surface_count()):
			surfaces.append({
				"arrays": mesh.surface_get_arrays(s),
				"prim": mesh.surface_get_primitive_type(s),
				"mat": mesh.surface_get_material(s),
			})
		mesh.clear_surfaces()
		var removed := 0
		for sd in surfaces:
			var arrays: Array = sd["arrays"]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx_var: Variant = arrays[Mesh.ARRAY_INDEX]
			var idx := PackedInt32Array()
			if idx_var is PackedInt32Array and (idx_var as PackedInt32Array).size() > 0:
				idx = idx_var as PackedInt32Array
			else:
				idx.resize(verts.size())
				for i in range(verts.size()):
					idx[i] = i
			# Roof-Underside zurueckschneiden (Vertices in Modell-Koordinaten klemmen)
			for vi in range(verts.size()):
				var p := to_body * verts[vi]
				if absf(p.y - 8.85) < 0.06:
					p.x = clampf(p.x, -19.79, 18.02)
					p.z = clampf(p.z, -17.41, 14.05)
					verts[vi] = inv * p
			var keep := PackedInt32Array()
			var ti := 0
			while ti + 2 < idx.size():
				var a := to_body * verts[idx[ti]]
				var bb := to_body * verts[idx[ti + 1]]
				var c := to_body * verts[idx[ti + 2]]
				var cen := (a + bb + c) / 3.0
				var in_door := absf(cen.z - 19.75) < 0.08 and cen.x > PORTAL_X0 - 0.2 and cen.x < PORTAL_X1 + 0.2 and cen.y > -0.2 and cen.y < PORTAL_H + 0.1
				if in_door:
					removed += 1
				else:
					keep.append(idx[ti])
					keep.append(idx[ti + 1])
					keep.append(idx[ti + 2])
				ti += 3
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_INDEX] = keep
			mesh.add_surface_from_arrays(int(sd["prim"]), arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, sd["mat"] as Material)
		if removed != 2:
			push_warning("Nightclub: Tuer-Schnitt hat %d statt 2 Dreiecke entfernt - Modell anders als erwartet?" % removed)


func _tune_materials(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var bm := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if bm == null:
				continue
			match String(bm.resource_name):
				"Array":
					# Rohbau-Huelle: dunkles Violett statt weissem Gips
					bm.albedo_color = Color(0.11, 0.095, 0.15)
					bm.roughness = 0.55
				"Interior", "Interior_Baked", "DJSet", "DJSet_Baked":
					if bm.albedo_texture != null:
						bm.emission_enabled = true
						bm.emission_texture = bm.albedo_texture
						bm.emission_energy_multiplier = 0.85
				"Tile":
					if bm.albedo_texture != null:
						bm.emission_enabled = true
						bm.emission_texture = bm.albedo_texture
						bm.emission_energy_multiplier = 0.45
						bm.roughness = 0.25
				"neon":
					if bm.albedo_texture != null:
						bm.emission_enabled = true
						bm.emission_texture = bm.albedo_texture
						bm.emission_energy_multiplier = 2.8
				"Glass":
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					bm.albedo_color.a = 0.40
					bm.roughness = 0.05
				"TVScreen":
					bm.emission_enabled = true
					bm.emission = Color(0.25, 0.55, 1.0)
					bm.emission_energy_multiplier = 1.6
				"SpotLight":
					bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
				"DiscoAura":
					bm.emission_enabled = true
					bm.emission = Color(1.0, 0.43, 0.93)
					bm.emission_energy_multiplier = 2.2
				"Disco":
					bm.metallic = 0.9
					bm.roughness = 0.12


## Eine einzige Kollisionsform fuer das ganze Modell, direkt in Modell-Koordinaten gebacken
## (die Knoten des Modells tragen Skalierung 0,01 und teils Spiegelungen - das vermeidet Physik-Probleme).
func _add_model_collision(root: Node3D) -> void:
	var faces := PackedVector3Array()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var skip := false
		for s in range(mi.mesh.get_surface_count()):
			var m := mi.mesh.surface_get_material(s)
			if m != null:
				var nm := String(m.resource_name)
				if nm == "SpotLight" or nm == "DiscoAura":
					skip = true
		if skip:
			continue
		var to_body := _xf_to_body(mi)
		var local_faces := mi.mesh.get_faces()
		for f in local_faces:
			faces.append(to_body * f)
	if faces.size() < 3:
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var sb := StaticBody3D.new()
	sb.name = "ClubModelCollision"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	body.add_child(sb)


func _find_disco(root: Node) -> void:
	_disco_nodes.clear()
	for n in root.find_children("Disco*", "Node3D", true, false):
		var nd := n as Node3D
		if nd is MeshInstance3D:
			continue
		_disco_nodes.append(nd)


# ==============================================================================
# Licht
# ==============================================================================
func _add_omni(pos: Vector3, col: Color, energy: float, rng: float, animated: bool) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 85.0
	l.distance_fade_length = 25.0
	body.add_child(l)
	if animated:
		club_lights.append(l)
		_light_base.append(energy)


func _build_lights() -> void:
	# Innen: wandernde Party-Farben
	_add_omni(Vector3(-6.0, 3.2, -2.0), Color(1.0, 0.25, 0.80), 5.5, 16.0, true)
	_add_omni(Vector3(-12.0, 2.8, 6.0), Color(0.25, 0.80, 1.0), 4.5, 14.0, true)
	_add_omni(Vector3(3.0, 3.0, -8.0), Color(0.60, 0.30, 1.0), 4.0, 14.0, true)
	_add_omni(Vector3(10.0, 3.0, 3.0), Color(0.30, 0.45, 1.0), 4.0, 12.0, true)
	_add_omni(Vector3(-4.0, 7.2, -4.0), Color(1.0, 0.30, 0.75), 5.0, 18.0, true)
	# Foyer: warmes Willkommenslicht
	_add_omni(Vector3(PORTAL_CX, 3.4, 17.5), Color(1.0, 0.78, 0.50), 5.0, 12.0, false)
	# Aussen: Fassade, Treppe, Neon-Schriftzug
	_add_omni(Vector3(PORTAL_CX, 5.2, 25.5), Color(1.0, 0.80, 0.55), 3.6, 14.0, false)
	_add_omni(Vector3(PORTAL_CX, 9.0, OUT_FRONT + 3.0), Color(1.0, 0.25, 0.70), 3.0, 14.0, false)
	_add_omni(Vector3(OUT_W - 3.0, 4.0, 8.0), Color(0.25, 0.80, 1.0), 2.2, 11.0, false)
	_add_omni(Vector3(OUT_E + 3.0, 4.0, 8.0), Color(1.0, 0.30, 0.75), 2.2, 11.0, false)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(global_position) > 150.0 * 150.0:
		return
	_t += delta
	for i in range(club_lights.size()):
		var l := club_lights[i]
		var hue := 0.72 + 0.22 * sin(_t * 0.35 + float(i) * 1.7)
		l.light_color = Color.from_hsv(fposmod(hue, 1.0), 0.78, 1.0)
		l.light_energy = _light_base[i] * (0.82 + 0.18 * sin(_t * 3.1 + float(i) * 2.3))
	for d in _disco_nodes:
		if is_instance_valid(d):
			d.rotate_object_local(Vector3.BACK, delta * 0.8)
