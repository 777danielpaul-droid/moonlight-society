class_name TrafficManager
extends Node3D
## European StVO Traffic Orchestrator for Midnight Society.
## Manages 14 full RigidBody3D NPC vehicles (7x VW Atlas Cross Sport 2025 + 7x Audi RS4 Avant)
## obeying authentic German/European traffic rules:
## - Strict Right-Hand Lane Driving (Rechtsfahrgebot) on all 18 directed curved street lanes
## - Counter-Clockwise Roundabout Circulation (Kreisverkehr) across all 6 cobblestone plazas
## - Roundabout Right-of-Way (StVO §8 Abs. 1a): entering NPCs stop at the yield line & wait
##   for circulating NPCs AND the Player's Car approaching from the left inside the roundabout!
## - StVO §9a Exit Turn Signals: amber right blinker flashes before exiting every roundabout!
## - Zone Speed Limits (Tempo 30-38 Old Town, Tempo 50 Outer Ring, Tempo 24 Roundabouts)
## - Polite Pedestrian Yielding when the Player walks on foot ([F]) + real RigidBody3D crash recovery!

var city_builder: CityBuilder
var player_car: CarController
var player_character: PlayerCharacter
var car_audio: CarAudio

var traffic_cars: Array[TrafficCar] = []
var plazas: Array[Dictionary] = []
var edges: Array[Dictionary] = []
var _suspended: bool = false
var _rng := RandomNumberGenerator.new()


func build_traffic() -> void:
	for tc in traffic_cars:
		if is_instance_valid(tc):
			tc.queue_free()
	traffic_cars.clear()
	plazas.clear()
	edges.clear()

	if not city_builder:
		return
	var net := city_builder.get_traffic_network()
	plazas = net.get("plazas", [])
	edges = net.get("edges", [])
	if plazas.is_empty() or edges.is_empty():
		return

	_rng.seed = 202709
	var player_spawn := city_builder.player_default_spawn

	# 14 NPCs in der Altstadt + 6 weitere auf dem Suedstadt-Rundkurs inkl. Landstrasse!
	var altstadt: Array[Dictionary] = []
	var suedstadt: Array[Dictionary] = []
	for e in edges:
		if str(e.get("zone", "altstadt")) == "suedstadt":
			suedstadt.append(e)
		else:
			altstadt.append(e)
	var groups: Array = [[altstadt, 14], [suedstadt, 6]]
	var spawned := 0
	for group in groups:
		var pool: Array[Dictionary] = group[0]
		var want: int = mini(int(group[1]), pool.size())
		for k in range(want):
			var pe := (k * pool.size() / want) % pool.size()
			var edge: Dictionary = pool[pe]
			var ei: int = int(edge["id"])
			var curve: Curve3D = edge["curve"]
			var elen: float = float(edge["length"])
			if elen < 26.0:
				continue

			var start_d := clampf(elen * (0.30 + float(k % 3) * 0.18), 10.0, elen - 18.0)
			var pt := curve.sample_baked(start_d, true)
			if pt.distance_to(player_spawn) < 20.0:
				start_d = clampf(start_d + 36.0, 10.0, elen - 18.0)
				pt = curve.sample_baked(start_d, true)

			var pt_ahead := curve.sample_baked(minf(elen, start_d + 3.5), true)
			var fwd := pt_ahead - pt
			fwd.y = 0.0
			var yaw := atan2(-fwd.x, -fwd.z) if fwd.length_squared() > 0.001 else 0.0

			var m_id := "vw_atlas" if (spawned % 2 == 0) else "audi_rs4"
			var tc := TrafficCar.new()
			tc.name = "NPC_%s_%d" % [m_id, spawned]
			add_child(tc)
			tc.setup(m_id, spawned, _rng.randf_range(0.92, 1.08))
			tc.nav_state = TrafficCar.NavState.ROAD
			tc.current_edge_id = ei
			tc.edge_dist = start_d
			tc.reset_to_pose(pt, yaw, true)
			tc.impact_occurred.connect(_on_npc_impact)
			traffic_cars.append(tc)
			spawned += 1


func _on_npc_impact(world_pos: Vector3, intensity: float) -> void:
	if not car_audio or not player_car:
		return
	var dist := world_pos.distance_to(player_car.global_position)
	if dist < 48.0:
		var atten := clampf(1.0 - (dist / 48.0), 0.15, 1.0)
		car_audio.play_crash_impact(intensity * atten)


func set_suspended(paused: bool) -> void:
	_suspended = paused
	visible = not paused
	for tc in traffic_cars:
		if is_instance_valid(tc):
			tc.freeze = paused


func get_traffic_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if _suspended:
		return pts
	for tc in traffic_cars:
		if is_instance_valid(tc):
			pts.append(tc.global_position)
	return pts


func is_roundabout_clear_for_entry(plaza_idx: int, entry_angle: float, entering_car: TrafficCar) -> bool:
	# StVO §8 Abs. 1a: Vehicles ALREADY INSIDE the roundabout approaching from the LEFT have right-of-way!
	# In Godot XZ (+X East, +Z South), counter-clockwise circulation decreases angle (West 180° -> South 90° -> East 0°).
	# Therefore upstream left-approaching traffic sits at positive delta: fposmod(other_angle - entry_angle, TAU) in [0, ~110°].
	var pl: Dictionary = plazas[plaza_idx]
	var center: Vector2 = pl["center"]
	var check_r: float = float(pl["cobble_r"]) + 3.5

	# 1. Check Player Car inside roundabout (NPCs yield right-of-way to YOU too!!)
	if player_car and player_car.global_position.y > -4.0:
		var pv := Vector2(player_car.global_position.x, player_car.global_position.z) - center
		if pv.length() < check_r and pv.length() > 3.0:
			var p_ang := atan2(pv.y, pv.x)
			var up_arc := fposmod(p_ang - entry_angle, TAU)
			if up_arc < 2.05 or up_arc > (TAU - 0.32):
				return false

	# 2. Check ALL other NPC cars circulating inside this roundabout!
	for other in traffic_cars:
		if other == entering_car or not is_instance_valid(other):
			continue
		var ov := Vector2(other.global_position.x, other.global_position.z) - center
		if ov.length() < check_r and ov.length() > 3.0:
			var o_ang := atan2(ov.y, ov.x)
			var up_arc := fposmod(o_ang - entry_angle, TAU)
			if up_arc < 1.92 or up_arc > (TAU - 0.30):
				return false
	return true


func _choose_next_exit_edge(plaza_idx: int, came_from_plaza: int) -> int:
	var pl: Dictionary = plazas[plaza_idx]
	var out_list: Array = pl["out_edges"]
	if out_list.is_empty():
		return 0
	var preferred: Array[int] = []
	for eid in out_list:
		var e: Dictionary = edges[int(eid)]
		if int(e["to_plaza"]) != came_from_plaza:
			preferred.append(int(eid))
	if not preferred.is_empty():
		return preferred[_rng.randi() % preferred.size()]
	return int(out_list[_rng.randi() % out_list.size()])


func _physics_process(delta: float) -> void:
	if _suspended or traffic_cars.is_empty():
		return
	var dt := maxf(delta, 0.001)
	var car_count := traffic_cars.size()

	for i in range(car_count):
		var tc := traffic_cars[i]
		if not is_instance_valid(tc):
			continue

		# Recycle totaled / badly knocked off-road NPC once player is safely out of view (>95m)
		if tc.car_health < 18.0 and player_car and tc.global_position.distance_to(player_car.global_position) > 95.0:
			var resp_edge: Dictionary = edges[tc.current_edge_id]
			var rc: Curve3D = resp_edge["curve"]
			var rd := float(resp_edge["length"]) * 0.35
			var rp := rc.sample_baked(rd, true)
			var ra := rc.sample_baked(rd + 3.0, true)
			var rf := ra - rp
			tc.nav_state = TrafficCar.NavState.ROAD
			tc.edge_dist = rd
			tc.reset_to_pose(rp, atan2(-rf.x, -rf.z), true)
			continue

		var my_pos := tc.global_position
		var my_fwd := -tc.global_transform.basis.z
		var my_right := tc.global_transform.basis.x
		var steer_target := my_pos + my_fwd * 8.0
		var target_spd := 9.5
		var force_brake := false
		var want_blinker := TrafficCar.BlinkerMode.OFF
		tc.is_yielding = false

		# ======================================================================
		# STVO NAVIGATION STATE MACHINE: ROAD -> YIELD_ENTRY -> ROUNDABOUT -> ROAD
		# ======================================================================
		if tc.nav_state == TrafficCar.NavState.ROAD:
			var edge: Dictionary = edges[tc.current_edge_id]
			var curve: Curve3D = edge["curve"]
			var elen: float = float(edge["length"])
			var close_d := curve.get_closest_offset(Vector3(my_pos.x, 0.03, my_pos.z))
			tc.edge_dist = maxf(tc.edge_dist, close_d)
			# Allow smooth recovery if knocked backwards by a crash
			if absf(close_d - tc.edge_dist) > 12.0:
				tc.edge_dist = close_d

			var look_d := minf(elen, tc.edge_dist + 9.5)
			steer_target = curve.sample_baked(look_d, true)
			target_spd = float(edge["speed_limit"]) * tc.speed_factor

			# Adapt smoothly to curved bends ahead
			var p1 := curve.sample_baked(minf(elen, tc.edge_dist + 6.0), true)
			var p2 := curve.sample_baked(minf(elen, tc.edge_dist + 14.0), true)
			var d1 := Vector2(p1.x - my_pos.x, p1.z - my_pos.z).normalized()
			var d2 := Vector2(p2.x - p1.x, p2.z - p1.z).normalized()
			if d1.length_squared() > 0.1 and d2.length_squared() > 0.1:
				target_spd *= lerpf(0.62, 1.0, smoothstep(0.72, 0.97, clampf(d1.dot(d2), -1.0, 1.0)))

			# Approach Roundabout Yield Zone (last 17m before entering roundabout!)
			if tc.edge_dist >= elen - 17.0:
				tc.nav_state = TrafficCar.NavState.YIELD_ENTRY
				tc.current_plaza_id = int(edge["to_plaza"])
				tc.yield_wait_timer = 0.0

		elif tc.nav_state == TrafficCar.NavState.YIELD_ENTRY:
			var edge: Dictionary = edges[tc.current_edge_id]
			var curve: Curve3D = edge["curve"]
			var elen: float = float(edge["length"])
			var yield_pt: Vector3 = edge["yield_pos"]
			var dist_to_yield := Vector2(yield_pt.x - my_pos.x, yield_pt.z - my_pos.z).length()
			var entry_ang: float = float(edge["entry_angle"])
			var pl: Dictionary = plazas[tc.current_plaza_id]
			var ring_r: float = float(pl["ring_r"])
			var p_center: Vector2 = pl["center"]

			# Aim smoothly along the entry tangent into counter-clockwise roundabout circulation
			var merge_ang := entry_ang - 0.28
			steer_target = Vector3(p_center.x + cos(merge_ang) * ring_r, 0.03, p_center.y + sin(merge_ang) * ring_r)
			if dist_to_yield > 5.0:
				steer_target = yield_pt

			var clear := is_roundabout_clear_for_entry(tc.current_plaza_id, entry_ang, tc)
			if not clear and tc.yield_wait_timer < 8.5:
				tc.is_yielding = true
				tc.yield_wait_timer += dt
				if dist_to_yield < 9.0:
					force_brake = true
					target_spd = 0.0
				else:
					target_spd = clampf(dist_to_yield * 0.55, 1.5, 6.0)
			else:
				# Roundabout is CLEAR -> merge smoothly into counter-clockwise Kreisverkehr!
				target_spd = 6.8
				if dist_to_yield < 4.5 or Vector2(my_pos.x, my_pos.z).distance_to(p_center) < float(pl["cobble_r"]) + 1.5:
					tc.nav_state = TrafficCar.NavState.ROUNDABOUT
					tc.roundabout_angle = atan2(my_pos.z - p_center.y, my_pos.x - p_center.x)
					tc.roundabout_travelled = 0.0
					tc.target_exit_edge_id = _choose_next_exit_edge(tc.current_plaza_id, int(edge["from_plaza"]))

		elif tc.nav_state == TrafficCar.NavState.ROUNDABOUT:
			var pl: Dictionary = plazas[tc.current_plaza_id]
			var p_center: Vector2 = pl["center"]
			var ring_r: float = float(pl["ring_r"])
			var cur_ang := atan2(my_pos.z - p_center.y, my_pos.x - p_center.x)
			# Measure counter-clockwise progress (angle decreasing!)
			var step_ccw := fposmod(tc.roundabout_angle - cur_ang, TAU)
			if step_ccw < 1.2:
				tc.roundabout_travelled += step_ccw
			tc.roundabout_angle = cur_ang

			var exit_edge: Dictionary = edges[tc.target_exit_edge_id]
			var exit_ang: float = float(exit_edge["exit_angle"])
			var rem_ccw := fposmod(cur_ang - exit_ang, TAU)

			# StVO §9a: Flash AMBER RIGHT BLINKER (~45° before exiting roundabout!)
			if tc.roundabout_travelled > 0.30 and rem_ccw < 0.85:
				want_blinker = TrafficCar.BlinkerMode.RIGHT

			# Exit smoothly onto the chosen outgoing street's right-hand lane!
			if tc.roundabout_travelled > 0.35 and rem_ccw < 0.28:
				tc.nav_state = TrafficCar.NavState.ROAD
				tc.current_edge_id = tc.target_exit_edge_id
				tc.edge_dist = 0.0
				var out_c: Curve3D = exit_edge["curve"]
				steer_target = out_c.sample_baked(minf(float(exit_edge["length"]), 10.0), true)
				target_spd = 7.8
			else:
				# Continue circulating cleanly counter-clockwise around the cobblestone ring!
				var look_ang := cur_ang - (8.0 / maxf(8.0, ring_r))
				steer_target = Vector3(p_center.x + cos(look_ang) * ring_r, 0.03, p_center.y + sin(look_ang) * ring_r)
				target_spd = 6.8 * tc.speed_factor # ~24 km/h authentic roundabout pace

		# ======================================================================
		# UNIVERSAL FORWARD SAFETY: SAFE FOLLOWING DISTANCE & PEDESTRIAN BRAKING
		# ======================================================================
		if tc.crash_recovery_timer <= 0.0:
			# 1. Player Car ahead in our path
			if player_car and player_car.global_position.y > -4.0:
				var to_p := player_car.global_position - my_pos
				to_p.y = 0.0
				var dp := to_p.length()
				if dp < 18.0:
					var fp := to_p.dot(my_fwd)
					var lp := absf(to_p.dot(my_right))
					if fp > 1.0 and lp < 3.2:
						if fp < 8.8:
							force_brake = true
						else:
							target_spd = minf(target_spd, clampf((fp - 8.0) * 0.9, 1.0, target_spd))

			# 2. Player walking on foot ([F]) — yield politely so pedestrian can cross!
			if not force_brake and player_character and player_character.visible:
				var to_c := player_character.global_position - my_pos
				to_c.y = 0.0
				var fc := to_c.dot(my_fwd)
				var lc := absf(to_c.dot(my_right))
				if fc > 0.5 and fc < 13.5 and lc < 2.8:
					force_brake = true

			# 3. Other NPC vehicles ahead in same lane / roundabout
			if not force_brake:
				for j in range(car_count):
					if i == j:
						continue
					var other := traffic_cars[j]
					if not is_instance_valid(other):
						continue
					var to_o := other.global_position - my_pos
					to_o.y = 0.0
					if to_o.length_squared() > 360.0:
						continue
					var fo := to_o.dot(my_fwd)
					var lo := absf(to_o.dot(my_right))
					if fo > 1.2 and lo < 3.0:
						if fo < 9.5:
							force_brake = true
							break
						else:
							target_spd = minf(target_spd, minf(other.forward_speed + 0.4, target_spd * 0.65))

		tc.drive_physics(dt, steer_target, target_spd, force_brake, want_blinker)
