class_name RaceManager
extends Node3D
## Complete Street Racing Manager for Moonlight Society.
## Handles all 5 race modes (Circuit, Sprint, Drag, Drift, Time Trial),
## holographic 3D checkpoints, directional guidance beacon, countdown,
## AI opponents, lap/position tracking, rewards, and Open-World race start beacons.

signal race_started(race_data: Dictionary)
signal race_countdown_tick(text: String)
signal race_finished(result: Dictionary)
signal checkpoint_reached(idx: int, total: int)
signal nearby_world_race_changed(race_data: Dictionary)

var player_car: CarController
var car_audio: CarAudio

var race_active: bool = false
var current_race: Dictionary = {}
var current_lap: int = 1
var current_checkpoint: int = 0
var race_elapsed: float = 0.0
var race_drift_accum: int = 0
var player_position: int = 1
var total_racers: int = 1
var countdown_timer: float = 0.0
var in_countdown: bool = false

var ai_racers: Array[AIRacer] = []
var _checkpoint_gate: Node3D
var _next_gate_preview: Node3D
var _guidance_arrow: Node3D
var _world_beacons: Array[Dictionary] = []
var _last_countdown_int: int = -1
var _nearby_race_id: String = ""


func _ready() -> void:
	_build_checkpoint_visuals()
	_build_world_start_beacons()


func _build_checkpoint_visuals() -> void:
	# Primary glowing neon holographic checkpoint gate
	_checkpoint_gate = Node3D.new()
	_checkpoint_gate.name = "ActiveCheckpointGate"
	_checkpoint_gate.visible = false
	add_child(_checkpoint_gate)

	var cyan_mat := MaterialLibrary.get_neon_material(Color(0.0, 0.95, 1.0), 5.0)
	var pink_mat := MaterialLibrary.get_neon_material(Color(1.0, 0.14, 0.62), 4.5)

	# Tall twin holographic pillars + glowing arch + vertical sky beam
	for sx in [-10.5, 10.5]:
		var p := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.35
		pm.bottom_radius = 0.45
		pm.height = 14.0
		p.mesh = pm
		p.material_override = cyan_mat
		p.position = Vector3(sx, 7.0, 0.0)
		_checkpoint_gate.add_child(p)

	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(22.0, 0.7, 0.7)
	top.mesh = tm
	top.material_override = pink_mat
	top.position = Vector3(0.0, 12.5, 0.0)
	_checkpoint_gate.add_child(top)

	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 1.6
	bm.bottom_radius = 1.6
	bm.height = 55.0
	beam.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.0, 0.9, 1.0, 0.16)
	bmat.emission_enabled = true
	bmat.emission = Color(0.0, 0.9, 1.0)
	bmat.emission_energy_multiplier = 2.4
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.material_override = bmat
	beam.position = Vector3(0.0, 27.5, 0.0)
	_checkpoint_gate.add_child(beam)

	var gl := OmniLight3D.new()
	gl.position = Vector3(0.0, 5.0, 0.0)
	gl.light_color = Color(0.0, 0.92, 1.0)
	gl.light_energy = 7.0
	gl.omni_range = 28.0
	_checkpoint_gate.add_child(gl)

	# Next checkpoint subtle distant beacon
	_next_gate_preview = MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.8
	nm.bottom_radius = 0.8
	nm.height = 38.0
	_next_gate_preview.mesh = nm
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = Color(1.0, 0.18, 0.65, 0.12)
	nmat.emission_enabled = true
	nmat.emission = Color(1.0, 0.18, 0.65)
	nmat.emission_energy_multiplier = 1.8
	nmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_next_gate_preview.material_override = nmat
	_next_gate_preview.visible = false
	add_child(_next_gate_preview)

	# Floating 3D holographic direction arrow above player car
	_guidance_arrow = Node3D.new()
	_guidance_arrow.visible = false
	add_child(_guidance_arrow)
	var arrow_mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.42
	cone.height = 1.15
	arrow_mi.mesh = cone
	arrow_mi.material_override = MaterialLibrary.get_neon_material(Color(0.0, 0.95, 1.0), 4.2)
	arrow_mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_guidance_arrow.add_child(arrow_mi)


func _build_world_start_beacons() -> void:
	# Place glowing neon event pillars in the open world so player can drive right into races!
	var beacon_root := Node3D.new()
	beacon_root.name = "WorldRaceBeacons"
	add_child(beacon_root)

	var colors: Array[Color] = [
		Color(0.0, 0.95, 1.0),
		Color(1.0, 0.16, 0.62),
		Color(0.22, 1.0, 0.15),
		Color(0.72, 0.22, 1.0),
		Color(1.0, 0.68, 0.12),
	]
	var races := RaceDefinitions.get_all_races()
	for i in range(races.size()):
		var r: Dictionary = races[i]
		var pos: Vector3 = r["start_pos"]
		var col: Color = colors[i % colors.size()]

		var holder := Node3D.new()
		holder.position = Vector3(pos.x, 0.0, pos.z)
		beacon_root.add_child(holder)

		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 4.2
		cyl.bottom_radius = 4.2
		cyl.height = 0.08
		ring.mesh = cyl
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(col.r, col.g, col.b, 0.24)
		rmat.emission_enabled = true
		rmat.emission = col
		rmat.emission_energy_multiplier = 2.0
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = rmat
		ring.position = Vector3(0.0, 0.08, 0.0)
		holder.add_child(ring)

		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.14
		pm.bottom_radius = 0.32
		pm.height = 5.2
		pm.cap_top = false
		pm.cap_bottom = false
		pillar.mesh = pm
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(col.r, col.g, col.b, 0.16)
		pmat.emission_enabled = true
		pmat.emission = col
		pmat.emission_energy_multiplier = 1.6
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pillar.material_override = pmat
		pillar.position = Vector3(0.0, 2.6, 0.0)
		holder.add_child(pillar)

		_world_beacons.append({"race": r, "pos": pos, "node": holder})


func start_race(race_id: String) -> void:
	var data := RaceDefinitions.get_race_by_id(race_id)
	if data.is_empty() or not player_car:
		return

	cancel_race()
	current_race = data
	race_active = true
	current_lap = 1
	current_checkpoint = 0
	race_elapsed = 0.0
	race_drift_accum = 0
	countdown_timer = 3.4
	in_countdown = true
	_last_countdown_int = -1

	# Position player cleanly on start grid
	var start_pos: Vector3 = data["start_pos"]
	var start_yaw: float = float(data["start_yaw"])
	player_car.reset_to_pose(start_pos, start_yaw)
	player_car.refill_nitro()
	player_car.controls_enabled = false

	# Spawn AI opponents on staggered grid
	var ai_count: int = int(data.get("ai_count", 0))
	total_racers = 1 + ai_count
	player_position = total_racers

	var rival_specs: Array[Array] = [
		["Kuro-M4", "bmw_m4_redeyes", "stealth_black", "crimson", "hot_pink", 58.0],
		["Vex-SVJ", "lamborghini_aventador", "cyber_pink", "chrome_white", "hot_pink", 59.0],
		["Nyx-GTR", "gtr_r35_midnight", "midnight_blue", "neon_cyan", "cyan", 57.0],
	]

	var fwd := Vector3(-sin(start_yaw), 0.0, -cos(start_yaw))
	var right := Vector3(cos(start_yaw), 0.0, -sin(start_yaw))
	var wps: Array[Vector3] = []
	for pt in data["checkpoints"]:
		wps.append(pt)
	var is_drag := str(data["type"]) == "drag"

	for i in range(ai_count):
		var spec: Array = rival_specs[i % rival_specs.size()]
		var ai := AIRacer.new()
		ai.name = "AIRacer_%d" % i
		var lane_x := 4.4 if (i % 2 == 0) else -4.4
		var row_back := 6.5 * float(i / 2) if not is_drag else 0.0
		var speed_ms: float = float(spec[5]) + (12.0 if is_drag else 0.0)
		ai.setup(
			spec[0], spec[1], spec[2], spec[3], spec[4],
			wps, int(data["laps"]), speed_ms, lane_x * 0.55, is_drag
		)
		ai.player_ref = player_car
		add_child(ai)
		ai.global_position = start_pos + right * lane_x - fwd * row_back
		ai.global_rotation = Vector3(0.0, start_yaw, 0.0)
		ai_racers.append(ai)

	# Hide world beacons while actively racing
	for b in _world_beacons:
		b["node"].visible = false

	_update_checkpoint_gate_transform()
	race_started.emit(current_race)


func cancel_race() -> void:
	race_active = false
	in_countdown = false
	current_race = {}
	_checkpoint_gate.visible = false
	_next_gate_preview.visible = false
	_guidance_arrow.visible = false
	for ai in ai_racers:
		if is_instance_valid(ai):
			ai.queue_free()
	ai_racers.clear()
	if player_car:
		player_car.controls_enabled = true
	for b in _world_beacons:
		b["node"].visible = true


func on_player_drift_banked(points: int) -> void:
	if race_active and str(current_race.get("type", "")) == "drift":
		race_drift_accum += points


func get_active_checkpoint_world_pos() -> Vector3:
	if not race_active:
		return Vector3.ZERO
	var cps: Array = current_race.get("checkpoints", [])
	if cps.is_empty():
		return Vector3.ZERO
	return cps[mini(current_checkpoint, cps.size() - 1)]


func get_ai_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for ai in ai_racers:
		if is_instance_valid(ai):
			pts.append(ai.global_position)
	return pts


func get_nearby_world_race() -> Dictionary:
	if _nearby_race_id.is_empty():
		return {}
	return RaceDefinitions.get_race_by_id(_nearby_race_id)


func _update_checkpoint_gate_transform() -> void:
	if not race_active:
		return
	var rtype := str(current_race.get("type", ""))
	if rtype == "drift":
		_checkpoint_gate.visible = false
		_next_gate_preview.visible = false
		_guidance_arrow.visible = false
		return

	var cps: Array = current_race["checkpoints"]
	var cur_pos: Vector3 = cps[current_checkpoint]
	var next_idx := (current_checkpoint + 1) % cps.size()
	var next_pos: Vector3 = cps[next_idx]

	_checkpoint_gate.visible = true
	_checkpoint_gate.global_position = cur_pos
	var dir := next_pos - cur_pos
	dir.y = 0.0
	if dir.length() > 0.5:
		_checkpoint_gate.rotation.y = atan2(dir.x, dir.z)

	var has_next := (current_checkpoint + 1 < cps.size()) or (current_lap < int(current_race["laps"]))
	_next_gate_preview.visible = has_next
	if has_next:
		_next_gate_preview.global_position = next_pos + Vector3(0.0, 19.0, 0.0)

	_guidance_arrow.visible = true


func _process(delta: float) -> void:
	if not player_car:
		return

	if not race_active:
		_check_nearby_world_beacons()
		return

	# Countdown phase (3... 2... 1... GO!)
	if in_countdown:
		countdown_timer -= delta
		var sec := int(ceil(countdown_timer))
		if sec != _last_countdown_int:
			_last_countdown_int = sec
			if sec >= 1:
				race_countdown_tick.emit(str(sec))
				if car_audio:
					car_audio.play_ui_tone(520.0, 0.15)
			else:
				race_countdown_tick.emit("GO!")
				if car_audio:
					car_audio.play_ui_tone(980.0, 0.28)
		if countdown_timer <= 0.0:
			in_countdown = false
			player_car.controls_enabled = true
			for ai in ai_racers:
				ai.racing_enabled = true
		return

	race_elapsed += delta
	var rtype := str(current_race["type"])

	# Drift competition mode
	if rtype == "drift":
		var live_total := race_drift_accum + int(player_car.active_drift_points)
		var limit := float(current_race.get("time_limit", 75.0))
		if race_elapsed >= limit:
			var target_score := int(current_race.get("target_score", 15000))
			var won := live_total >= target_score
			_complete_race(won, 1 if won else 2, "Drift-Punkte: %d / %d" % [live_total, target_score])
		return

	# Time trial timeout check
	if rtype == "time_trial":
		var limit := float(current_race.get("time_limit", 48.0))
		if race_elapsed > limit:
			_complete_race(false, 2, "Zeit abgelaufen! Limit: %.1fs" % limit)
			return

	# Checkpoint detection
	var cps: Array = current_race["checkpoints"]
	var cp_pos: Vector3 = cps[current_checkpoint]
	var flat_dist := Vector2(player_car.global_position.x - cp_pos.x, player_car.global_position.z - cp_pos.z).length()

	# Update 3D guidance arrow above player car
	if _guidance_arrow.visible:
		_guidance_arrow.global_position = player_car.global_position + Vector3(0.0, 2.55, 0.0)
		var look_pt := Vector3(cp_pos.x, _guidance_arrow.global_position.y, cp_pos.z)
		if _guidance_arrow.global_position.distance_squared_to(look_pt) > 0.5:
			_guidance_arrow.look_at(look_pt, Vector3.UP)

	if flat_dist < 17.5:
		current_checkpoint += 1
		if car_audio:
			car_audio.play_checkpoint_tone()
		checkpoint_reached.emit(current_checkpoint, cps.size())

		if current_checkpoint >= cps.size():
			if current_lap < int(current_race["laps"]):
				current_lap += 1
				current_checkpoint = 0
				_update_checkpoint_gate_transform()
			else:
				_update_race_position()
				var won := (player_position == 1)
				var detail := "Platz %d / %d  |  Zeit: %.2fs" % [player_position, total_racers, race_elapsed]
				if rtype == "time_trial":
					won = true
					detail = "Bestzeit geschafft: %.2fs!" % race_elapsed
				_complete_race(won, player_position, detail)
				return
		else:
			_update_checkpoint_gate_transform()

	_update_race_position()


func _update_race_position() -> void:
	if ai_racers.is_empty():
		player_position = 1
		return
	var cps: Array = current_race["checkpoints"]
	var cp_idx := mini(current_checkpoint, cps.size() - 1)
	var player_score := float((current_lap - 1) * cps.size() + current_checkpoint) * 1000.0 - player_car.global_position.distance_to(cps[cp_idx])
	var rank := 1
	for ai in ai_racers:
		if is_instance_valid(ai):
			if ai.finished or ai.get_progress_score() > player_score:
				rank += 1
	player_position = rank


func _complete_race(won: bool, place: int, summary: String) -> void:
	var cash_base := int(current_race.get("reward_cash", 6000))
	var xp_base := int(current_race.get("reward_xp", 350))
	var cash_earned := cash_base if won else int(cash_base * (0.45 if place == 2 else 0.22))
	var xp_earned := xp_base if won else int(xp_base * 0.45)

	if won:
		GameState.races_won += 1
	var rid := str(current_race.get("id", ""))
	if not rid.is_empty():
		var prev_best := float(GameState.race_records.get(rid, 9999.0))
		if race_elapsed < prev_best and won:
			GameState.race_records[rid] = snappedf(race_elapsed, 0.01)

	GameState.add_reward(cash_earned, xp_earned)

	var result := {
		"race_name": str(current_race.get("name", "Rennen")),
		"won": won,
		"position": place,
		"total_racers": total_racers,
		"time": race_elapsed,
		"cash": cash_earned,
		"xp": xp_earned,
		"heat_gain": int(current_race.get("heat_gain", 1)),
		"summary": summary,
	}
	cancel_race()
	race_finished.emit(result)


func _check_nearby_world_beacons() -> void:
	var found := ""
	var found_data: Dictionary = {}
	for b in _world_beacons:
		var p: Vector3 = b["pos"]
		var d := Vector2(player_car.global_position.x - p.x, player_car.global_position.z - p.z).length()
		if d < 14.0:
			found = str(b["race"]["id"])
			found_data = b["race"]
			break
	if found != _nearby_race_id:
		_nearby_race_id = found
		nearby_world_race_changed.emit(found_data)
