class_name PoliceManager
extends Node3D
## Wanted / Heat Level System (0..5) and Police Pursuit Manager.
## Escalates heat during illegal street racing or extreme speeding,
## spawns interceptors, tracks Busted & Escape Cooldown meters, and rewards escapes.

signal heat_changed(heat_level: int, status_text: String)
signal pursuit_escaped(bonus_cash: int, bonus_xp: int)
signal player_busted(fine_cash: int)

var player_car: CarController
var car_audio: CarAudio

var heat_level: int = 0
var pursuit_active: bool = false
var escaping: bool = false
var escape_progress: float = 0.0 # 0.0 .. 1.0
var busted_progress: float = 0.0 # 0.0 .. 1.0
var status_text: String = ""

var police_units: Array[PoliceCar] = []
var _speeding_timer: float = 0.0
var _spawn_cooldown: float = 0.0
var _suspended: bool = false


func set_suspended(paused: bool) -> void:
	_suspended = paused
	if paused:
		for p in police_units:
			if is_instance_valid(p):
				p.visible = false
		if car_audio:
			car_audio.police_siren_intensity = 0.0
	else:
		for p in police_units:
			if is_instance_valid(p):
				p.visible = true


func add_heat(amount: int) -> void:
	var new_heat := clampi(heat_level + amount, 0, 5)
	if new_heat > 0:
		heat_level = new_heat
		pursuit_active = true
		escaping = false
		escape_progress = 0.0
		status_text = "FAHNDUNG STUFE %d — VERFOLGUNG!" % heat_level
		heat_changed.emit(heat_level, status_text)
		_ensure_unit_count()


func toggle_test_pursuit() -> void:
	if pursuit_active:
		clear_pursuit()
	else:
		add_heat(2)


func clear_pursuit() -> void:
	heat_level = 0
	pursuit_active = false
	escaping = false
	escape_progress = 0.0
	busted_progress = 0.0
	status_text = ""
	for p in police_units:
		if is_instance_valid(p):
			p.queue_free()
	police_units.clear()
	if car_audio:
		car_audio.police_siren_intensity = 0.0
	heat_changed.emit(0, "")


func get_police_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for p in police_units:
		if is_instance_valid(p):
			pts.append(p.global_position)
	return pts


func _ensure_unit_count() -> void:
	if not player_car:
		return
	var desired := clampi(heat_level, 1, 4)
	while police_units.size() < desired:
		var idx := police_units.size()
		var cop := PoliceCar.new()
		cop.name = "PoliceUnit_%d" % idx
		cop.target_car = player_car
		cop.max_pursuit_speed = 50.0 + float(heat_level) * 5.2
		cop.flank_offset = 3.5 if (idx % 2 == 0) else -3.5
		add_child(cop)

		# Spawn behind or ahead on road at safe distance
		var back := player_car.global_transform.basis.z
		var right := player_car.global_transform.basis.x
		var spawn_pos := player_car.global_position + back * (48.0 + float(idx) * 16.0) + right * (float(idx - 1) * 5.0)
		spawn_pos.x = clampf(spawn_pos.x, -210.0, 210.0)
		spawn_pos.z = clampf(spawn_pos.z, -200.0, 200.0)
		spawn_pos.y = 0.65
		cop.global_position = spawn_pos
		cop.look_at(player_car.global_position, Vector3.UP)
		police_units.append(cop)


func _process(delta: float) -> void:
	if _suspended or not player_car:
		return

	# Sustained extreme speeding (>250 km/h in free roam) can attract night patrol
	if not pursuit_active and player_car.controls_enabled:
		if player_car.speed_kmh > 250.0:
			_speeding_timer += delta
			if _speeding_timer > 14.0:
				_speeding_timer = 0.0
				add_heat(1)
		else:
			_speeding_timer = maxf(0.0, _speeding_timer - delta * 2.0)
		return

	if not pursuit_active:
		return

	_spawn_cooldown -= delta
	if _spawn_cooldown <= 0.0 and police_units.size() < clampi(heat_level, 1, 4):
		_ensure_unit_count()
		_spawn_cooldown = 6.0

	# Find nearest police interceptor distance
	var nearest := 9999.0
	for p in police_units:
		if is_instance_valid(p):
			var d := p.global_position.distance_to(player_car.global_position)
			if d < nearest:
				nearest = d

	# Update siren volume based on proximity
	if car_audio:
		car_audio.police_siren_intensity = clampf(1.0 - (nearest / 145.0), 0.12, 1.0)

	# Check BUSTED state (player pinned slowly right next to police)
	if nearest < 13.0 and player_car.speed_kmh < 18.0:
		busted_progress = minf(1.0, busted_progress + delta * 0.28)
		escaping = false
		escape_progress = 0.0
		status_text = "FESTNAHME DROHT! GIB GAS!"
		if busted_progress >= 1.0:
			var fine := mini(GameState.money, 1500 * heat_level)
			GameState.add_reward(-fine, 0)
			clear_pursuit()
			player_busted.emit(fine)
			return
	else:
		busted_progress = maxf(0.0, busted_progress - delta * 0.45)

	# Check ESCAPE state (outdistance police > 110m)
	if nearest > 110.0:
		escaping = true
		escape_progress = minf(1.0, escape_progress + delta * 0.16)
		status_text = "FLUCHT LAEUFT... %d%%" % int(escape_progress * 100.0)
		if escape_progress >= 1.0:
			var bonus_cash := 2500 * heat_level
			var bonus_xp := 200 * heat_level
			GameState.pursuits_escaped += 1
			GameState.add_reward(bonus_cash, bonus_xp)
			clear_pursuit()
			pursuit_escaped.emit(bonus_cash, bonus_xp)
			return
	else:
		escaping = false
		escape_progress = maxf(0.0, escape_progress - delta * 0.25)
		if busted_progress < 0.05:
			status_text = "FAHNDUNG STUFE %d — VERFOLGUNG!" % heat_level

	heat_changed.emit(heat_level, status_text)
