extends SceneTree
## Verkehrs-Test ohne Fenster: laesst die NPC-Autos SIM_SECONDS Sekunden fahren und meldet,
## wer haengen bleibt, wie weit jedes Auto gekommen ist, ob Autos auf der Autobahn fahren und wie ruckartig gelenkt wird.
## Start:  _werkzeuge/traffic_check.sh      Ergebnis: Konsole
const WARMUP := 200
const SIM_SECONDS := 200.0
const TIME_SCALE := 3.0
const LOG_EVERY := 60.0

var _main: Node
var _tm: Node
var _frame := 0
var _t := 0.0
var _next_log := 0.0
var _started := false
var _last_pos: Dictionary = {}
var _dist: Dictionary = {}
var _stuck_t: Dictionary = {}
var _stuck_max: Dictionary = {}
var _yaw_prev: Dictionary = {}
var _yawrate_prev: Dictionary = {}
var _jerk_sum: Dictionary = {}
var _jerk_n: Dictionary = {}
var _spin_events: Dictionary = {}
var _min_hp: Dictionary = {}


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(delta: float) -> bool:
	_frame += 1
	if _frame < WARMUP:
		return false
	if not _started:
		_tm = _main.get("traffic_manager")
		if _tm == null:
			if _frame > WARMUP + 600:
				print("TRAFFIC: kein traffic_manager gefunden")
				quit(1)
			return false
		var player = _main.get("player_car")
		if player != null:
			# Spieler weit weg parken, damit er nichts blockiert
			player.global_position = Vector3(0.0, -500.0, 0.0)
			player.freeze = true
		Engine.time_scale = TIME_SCALE
		_started = true
		print("TRAFFIC: Start, Autos=", _tm.traffic_cars.size())
		for tc in _tm.traffic_cars:
			_last_pos[tc] = tc.global_position
			_dist[tc] = 0.0
			_stuck_t[tc] = 0.0
			_stuck_max[tc] = 0.0
			_jerk_sum[tc] = 0.0
			_jerk_n[tc] = 0
			_spin_events[tc] = 0
			_min_hp[tc] = 100.0
		return false

	var dt := delta
	_t += dt
	for tc in _tm.traffic_cars:
		if not is_instance_valid(tc):
			continue
		var p: Vector3 = tc.global_position
		var step := Vector2(p.x - _last_pos[tc].x, p.z - _last_pos[tc].z).length()
		if step < 30.0:
			_dist[tc] += step
		_last_pos[tc] = p
		if tc.speed_kmh < 2.0:
			_stuck_t[tc] += dt
			_stuck_max[tc] = maxf(_stuck_max[tc], _stuck_t[tc])
		else:
			_stuck_t[tc] = 0.0
		var yr: float = tc.angular_velocity.y
		var prev_yr: float = _yawrate_prev.get(tc, yr)
		if dt > 0.0:
			_jerk_sum[tc] += absf(yr - prev_yr) / dt
			_jerk_n[tc] += 1
		_yawrate_prev[tc] = yr
		# Drehen auf der Stelle
		if tc.speed_kmh < 4.0 and absf(yr) > 0.35:
			_spin_events[tc] += 1
		if tc.car_health < _min_hp[tc] - 0.5:
			var near_s := ""
			for o in _tm.traffic_cars:
				if o != tc and o.global_position.distance_to(p) < 7.0:
					near_s += " %s(%s,%.0fkmh)" % [o.name, str(o.cur_path.get("kind", "?")), o.speed_kmh]
			print("CRASH %s hp=%.0f kind=%s st=%d kmh=%.0f d=%.0f/%.0f pos=(%.0f,%.0f) nah:%s" % [tc.name, tc.car_health, str(tc.cur_path.get("kind", "?")), tc.nav_state, tc.speed_kmh, tc.path_d, float(tc.cur_path.get("length", 0.0)), p.x, p.z, near_s])
			var q := PhysicsShapeQueryParameters3D.new()
			var sp := SphereShape3D.new()
			sp.radius = 3.4
			q.shape = sp
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.8, 0.0))
			q.exclude = [tc.get_rid()]
			var hits := root.get_world_3d().direct_space_state.intersect_shape(q, 8)
			for h in hits:
				var col: Object = h["collider"]
				var cn: Node = col as Node
				print("     Kollision mit: ", cn.name if cn else "?", " / Eltern: ", cn.get_parent().name if cn and cn.get_parent() else "?", " / ", cn.get_class() if cn else "?")
		_min_hp[tc] = minf(_min_hp[tc], tc.car_health)

	if _t >= _next_log:
		_next_log += LOG_EVERY
		var line := "t=%4.0fs " % _t
		var moving := 0
		for tc in _tm.traffic_cars:
			if is_instance_valid(tc) and tc.speed_kmh > 5.0:
				moving += 1
		line += "fahrend=%d/%d" % [moving, _tm.traffic_cars.size()]
		print(line)
		var dbg := OS.get_environment("DBG_CAR")
		if dbg != "":
			var dc = _tm.traffic_cars[int(dbg)]
			var pth: Dictionary = dc.cur_path
			var cv: Curve3D = pth["curve"]
			var near := cv.sample_baked(dc.path_d, true)
			print("   DBG %s st=%d kind=%s d=%.1f/%.1f kmh=%.1f steer=%.2f pos=(%.1f,%.1f) pathpt=(%.1f,%.1f) hp=%.0f" % [dc.name, dc.nav_state, str(pth.get("kind","?")), dc.path_d, float(pth["length"]), dc.speed_kmh, dc._steer, dc.global_position.x, dc.global_position.z, near.x, near.z, dc.car_health])

	if _t >= SIM_SECONDS:
		_report()
		quit(0)
	return false


func _report() -> void:
	print("================ ERGEBNIS nach %.0f s ================" % _t)
	var i := 0
	var highway := 0
	var worst_stuck := 0.0
	var total_jerk := 0.0
	var spins := 0
	for tc in _tm.traffic_cars:
		if not is_instance_valid(tc):
			continue
		var jerk: float = _jerk_sum[tc] / maxf(1.0, float(_jerk_n[tc]))
		total_jerk += jerk
		spins += int(_spin_events[tc])
		worst_stuck = maxf(worst_stuck, _stuck_max[tc])
		var on_hw := bool(tc.get("is_highway")) if tc.get("is_highway") != null else false
		if on_hw:
			highway += 1
		print("Auto %2d %-9s Weg=%6.0f m  laengster Stillstand=%5.1f s  Ruck=%5.2f  Drehen-auf-Stelle=%d  HP=%3.0f  Autobahn=%s  Zustand=%s" % [
			i, tc.model_id, _dist[tc], _stuck_max[tc], jerk, _spin_events[tc], _min_hp[tc], str(on_hw), str(tc.nav_state)])
		i += 1
	print("--- Details fuer stehende Autos ---")
	for tc in _tm.traffic_cars:
		if not is_instance_valid(tc) or tc.speed_kmh > 1.5 or tc.is_highway:
			continue
		var pk := str(tc.cur_path.get("kind", "?"))
		print("STEHT %s state=%d plaza=%d kind=%s d=%.1f/%.1f wait=%.1f yielding=%s hp=%.0f pos=(%.0f,%.0f)" % [tc.name, tc.nav_state, tc.current_plaza_id, pk, tc.path_d, float(tc.cur_path.get("length", 0.0)), tc.yield_wait_timer, str(tc.is_yielding), tc.car_health, tc.global_position.x, tc.global_position.z])
		for o in _tm.traffic_cars:
			if o != tc and not o.is_highway and o.global_position.distance_to(tc.global_position) < 40.0:
				print("    nah: %s state=%d plaza=%d kmh=%.1f dist=%.1f kind=%s" % [o.name, o.nav_state, o.current_plaza_id, o.speed_kmh, o.global_position.distance_to(tc.global_position), str(o.cur_path.get("kind", "?"))])
	print("Autobahn-Autos: ", highway, "   laengster Stillstand: %.1f s" % worst_stuck, "   mittlerer Ruck: %.2f" % (total_jerk / maxf(1.0, float(i))), "   Dreh-Ereignisse: ", spins)
