class_name DeliveryManager
extends Node3D
## Hot Food Delivery Mission System for Seoul Lotus Asian Restaurant.

signal delivery_started(target_name: String, time_limit: float)
signal delivery_completed(target_name: String, total_cash: int, xp: int)
signal delivery_failed(target_name: String)

const DELIVERY_SPOTS: Array[Dictionary] = [
	{"name": "Marktplatz Brunnen",        "pos": Vector3(16.0, 0.0, 22.0),    "time": 75.0, "cash": 1400},
	{"name": "Cafe Luna · Baeckergasse",  "pos": Vector3(-88.0, 0.0, 34.0),   "time": 80.0, "cash": 1500},
	{"name": "Weinmarkt Platz",           "pos": Vector3(-148.0, 0.0, 48.0),  "time": 85.0, "cash": 1650},
	{"name": "Kirchplatz · Bergkapelle",  "pos": Vector3(-28.0, 0.0, -148.0), "time": 90.0, "cash": 1750},
	{"name": "Kastanienplatz Promenade",  "pos": Vector3(148.0, 0.0, -24.0),  "time": 85.0, "cash": 1600},
]

var player_car: CarController
var delivery_active: bool = false
var target_name: String = ""
var target_pos: Vector3 = Vector3.ZERO
var time_remaining: float = 0.0
var base_cash: int = 1400

var _beacon: Node3D
var _spot_idx: int = 0


func _ready() -> void:
	_beacon = Node3D.new()
	_beacon.visible = false
	add_child(_beacon)

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.80, 0.22, 0.34)
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(1.0, 0.78, 0.20)
	gold_mat.emission_energy_multiplier = 2.8
	gold_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gold_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.6
	cm.bottom_radius = 4.6
	cm.height = 0.14
	ring.mesh = cm
	ring.material_override = gold_mat
	ring.position = Vector3(0.0, 0.12, 0.0)
	_beacon.add_child(ring)

	var col := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.25
	pm.bottom_radius = 0.45
	pm.height = 9.0
	pm.cap_top = false
	pm.cap_bottom = false
	col.mesh = pm
	col.material_override = gold_mat
	col.position = Vector3(0.0, 4.5, 0.0)
	_beacon.add_child(col)


func start_next_delivery() -> void:
	var sp: Dictionary = DELIVERY_SPOTS[_spot_idx % DELIVERY_SPOTS.size()]
	_spot_idx += 1
	target_name = str(sp["name"])
	target_pos = sp["pos"] as Vector3
	time_remaining = float(sp["time"])
	base_cash = int(sp["cash"])
	delivery_active = true
	_beacon.position = target_pos
	_beacon.visible = true
	delivery_started.emit(target_name, time_remaining)


func cancel_delivery() -> void:
	delivery_active = false
	target_name = ""
	_beacon.visible = false


func _process(delta: float) -> void:
	if not delivery_active or not player_car:
		return
	time_remaining -= delta
	if time_remaining <= 0.0:
		var failed_name := target_name
		cancel_delivery()
		delivery_failed.emit(failed_name)
		return

	var d := Vector2(player_car.global_position.x - target_pos.x, player_car.global_position.z - target_pos.z).length()
	if d <= 10.5:
		var tip := int(clampf(time_remaining * 8.0, 0.0, 450.0))
		var total := base_cash + tip
		var gained_xp := 150
		var done_name := target_name
		GameState.deliveries_completed += 1
		GameState.add_reward(total, gained_xp)
		cancel_delivery()
		delivery_completed.emit(done_name, total, gained_xp)
