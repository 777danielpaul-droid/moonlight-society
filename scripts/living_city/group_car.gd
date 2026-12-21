class_name GroupCar
extends AnimatableBody3D
## Auto einer NPC-Gruppe: Karosserie (CarVisualBuilder wie beim Spieler/Jace) + Kollision.
## Wird von GroupLife nur erzeugt, solange der Spieler in der Naehe ist; sonst lebt das Auto nur als Zustand.

## Fahrersitz (chassis-lokal, vorn = -Z): Auge des Fahrers. Beifahrer = x gespiegelt. (Werte vom BMW M4 aus JaceNPC.)
const SEAT_EYE_LOCAL := Vector3(-0.37, 1.045, 0.12)
## Auge der Figur in der Sitzpose (Modellraum, Fuesse = Ursprung, Blick +Z) bei Figurgroesse EYE_REF_HEIGHT.
const DRIVE_EYE_MODEL := Vector3(0.0, 1.57, 0.05)
const EYE_REF_HEIGHT := 1.72

var car_id: String = ""
var paint: String = ""
var visual: CarVisualBuilder
var wheel_spin: float = 0.0
var steer_vis: float = 0.0
var _wheel_offsets: Array[float] = [0.0, 0.0, 0.0, 0.0]


func setup(p_car_id: String, p_paint: String) -> void:
	add_to_group("vehicle")   # NPCs erkennen so herannahende Fahrzeuge (NPCKnockdown)
	car_id = p_car_id
	paint = p_paint
	name = "GroupCar_" + p_car_id
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.15, 4.8)
	col.shape = box
	col.position = Vector3(0.0, 0.65, 0.0)
	add_child(col)
	visual = CarVisualBuilder.new()
	add_child(visual)
	var cat: Dictionary = GameState.CAR_CATALOG.get(p_car_id, {})
	visual.build_car(p_car_id, {
		"paint": p_paint if p_paint != "" else cat.get("default_paint", "stealth_black"),
		"rim_style": cat.get("default_rim_style", "y_spoke"),
		"rim_color": cat.get("default_rim_color", "chrome_white"),
		"underglow": "off",
		"spoiler": cat.get("default_spoiler", "none"),
		"bodykit": cat.get("default_bodykit", "street_clean"),
		"ride_height": cat.get("default_ride_height", "street"),
	}, false)


func chassis() -> Node3D:
	if visual != null and visual.chassis_root != null and is_instance_valid(visual.chassis_root):
		return visual.chassis_root
	return self


## Sitzabstand von der Mitte je Auto (schmale Autos naeher an die Mitte, sonst ragen Arme durch die Tueren).
const SEAT_X := {"peugeot_106_rallye": 0.26, "bmw_m4_redeyes": 0.31}
const SEAT_DY := {"peugeot_106_rallye": -0.04}


## Position der Figur (Fuesse) im Auto, chassis-lokal. "height" = Koerpergroesse der Figur.
static func seat_local(passenger: bool, height: float, p_car_id: String = "") -> Vector3:
	var k := height / EYE_REF_HEIGHT
	var eye := SEAT_EYE_LOCAL
	eye.x = -float(SEAT_X.get(p_car_id, 0.33))
	if passenger:
		eye.x = -eye.x
	return Vector3(eye.x, eye.y - DRIVE_EYE_MODEL.y * k + float(SEAT_DY.get(p_car_id, 0.0)), eye.z + DRIVE_EYE_MODEL.z * k)


## Wo man neben dem Auto steht (chassis-lokal): Fahrertuer links, Beifahrertuer rechts.
static func door_local(passenger: bool) -> Vector3:
	return Vector3(1.55 if passenger else -1.55, 0.0, -0.1)


## Setzt das Auto (Bodenhoehe per Raycast); "yaw" wie bei Jace: Vorwaerts = -Z.
func place(p: Vector3, yaw: float, ground_y: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, ground_y, p.z))


func update_visual(braking: bool, yaw_rate: float, speed: float, dt: float) -> void:
	if visual == null:
		return
	steer_vis = lerpf(steer_vis, clampf(yaw_rate * 0.25, -0.45, 0.45), 1.0 - exp(-8.0 * dt))
	wheel_spin -= (speed * dt) / 0.35
	visual.update_visual_effects(
		steer_vis, wheel_spin, _wheel_offsets, braking, false,
		0.015, clampf(-yaw_rate * 0.03, -0.06, 0.06), -0.06
	)
