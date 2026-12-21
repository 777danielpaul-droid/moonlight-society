extends SceneTree
## Fahrtest fuer Strassenlaternen: schnell -> faellt um, langsam -> bleibt stehen und das Auto prallt ab.
## Aufruf: godot --path . -s _werkzeuge/lantern_test.gd --resolution 640x360

var _main: Node
var _city: Node3D
var _car: RigidBody3D
var _sys: Node
var _phase := "init"
var _frames := 0
var _tests: Array = []        # [Geschwindigkeit, Laternenindex]
var _t := 0
var _idx := -1
var _lantern_pos := Vector3.ZERO
var _dir_in := Vector3.ZERO
var _speed := 0.0
var _report: PackedStringArray = []


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _say(s: String) -> void:
	_report.append(s)
	print("TEST ", s)


func _nearest_road_point(p: Vector2) -> Vector2:
	var best := 1e9
	var bp := Vector2.ZERO
	for seg in _city.get("road_segments"):
		var a: Vector2 = seg["start"]
		var b: Vector2 = seg["end"]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var q := a + ab * t
		var d := p.distance_to(q)
		if d < best:
			best = d
			bp = q
	return bp


func _process(_d: float) -> bool:
	if _phase == "init":
		if _main.get("city_builder") == null or _main.get("player_car") == null:
			return false
		_city = _main.get("city_builder")
		_car = _main.get("player_car")
		_sys = _city.find_child("StreetLanterns", true, false)
		if _sys == null:
			_say("FEHLER: StreetLanterns nicht gefunden")
			quit(1)
			return true
		for n in _main.find_children("*", "CanvasLayer", true, false):
			(n as CanvasLayer).visible = false
		_frames = 0
		_phase = "settle"
		return false

	_frames += 1
	match _phase:
		"settle":
			if _frames > 60:
				var xfs: Array = _sys.get("_xfs")
				_say("Laternen gesamt: %d" % xfs.size())
				# Zwei Laternen nahe dem Marktplatz-Zentrum, abseits vom Spawn
				var order: Array = []
				for i in range(xfs.size()):
					order.append(i)
				order.sort_custom(func(a, b):
					return Vector2((xfs[a] as Transform3D).origin.x, (xfs[a] as Transform3D).origin.z).length() < Vector2((xfs[b] as Transform3D).origin.x, (xfs[b] as Transform3D).origin.z).length())
				# Index 8+ ueberspringt die Ring-Laternen, deren Umfeld voller Baenke/Baeume sein kann
				var free_idx: Array = []
				var space := root.get_world_3d().direct_space_state
				for oi in order:
					var lx0: Vector3 = (xfs[oi] as Transform3D).origin
					var rp0 := _nearest_road_point(Vector2(lx0.x, lx0.z))
					var out0 := Vector3(rp0.x - lx0.x, 0.0, rp0.y - lx0.z)
					if out0.length_squared() < 0.01:
						continue
					out0 = out0.normalized()
					var side0 := out0.cross(Vector3.UP)
					var ok := true
					for off in [-1.0, 0.0, 1.0]:
						var from: Vector3 = lx0 + out0 * 9.0 + side0 * float(off) + Vector3(0, 0.6, 0)
						var to: Vector3 = lx0 + side0 * float(off) + Vector3(0, 0.6, 0)
						var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
						if not hit.is_empty() and from.distance_to(hit["position"]) < 8.0 and not (hit["collider"] is RigidBody3D):
							ok = false
							break
					if ok:
						free_idx.append(oi)
					if free_idx.size() >= 2:
						break
				_say("Laternen mit freier Anfahrt: %s" % str(free_idx))
				_tests = [[14.0, free_idx[0]], [4.0, free_idx[1]]]
				_t = 0
				_phase = "place"
		"place":
			var xfs2: Array = _sys.get("_xfs")
			_speed = _tests[_t][0]
			_idx = _tests[_t][1]
			var lx: Vector3 = (xfs2[_idx] as Transform3D).origin
			_lantern_pos = lx
			var rp := _nearest_road_point(Vector2(lx.x, lx.z))
			var out := Vector3(rp.x - lx.x, 0.0, rp.y - lx.z)
			out = out.normalized() if out.length_squared() > 0.001 else Vector3.RIGHT
			_dir_in = -out
			var start := lx + out * 9.0
			var yaw := atan2(-_dir_in.x, -_dir_in.z)
			_car.set("controls_enabled", false)
			_car.call("reset_to_pose", Vector3(start.x, 0.75, start.z), yaw)
			_say("--- Test %d: Laterne #%d bei (%.1f, %.1f), Anfahrt mit %.0f m/s (%.0f km/h)" % [_t + 1, _idx, lx.x, lx.z, _speed, _speed * 3.6])
			_frames = 0
			_phase = "wait_spawn"
		"wait_spawn":
			if _frames > 50:
				var active: Dictionary = _sys.get("_active")
				if not active.has(_idx):
					_say("FEHLER: Laternenkoerper nicht erzeugt")
					quit(1)
					return true
				_car.linear_velocity = _dir_in * _speed
				_frames = 0
				_phase = "drive"
		"drive":
			# Gas halten: Geschwindigkeit nur bis zum Aufprall vorgeben
			var dist := Vector2(_car.global_position.x - _lantern_pos.x, _car.global_position.z - _lantern_pos.z).length()
			if dist > 2.6 and _frames < 90:
				var v := _car.linear_velocity
				_car.linear_velocity = Vector3(_dir_in.x * _speed, v.y, _dir_in.z * _speed)
			if _frames % 15 == 0:
				var act: Dictionary = _sys.get("_active")
				var lb0 := act.get(_idx) as RigidBody3D
				if lb0 != null and is_instance_valid(lb0):
					_say("   f%03d Auto %.1f m/s bei (%.1f,%.1f) | Laterne Neigung %.0f, Pos (%.1f,%.1f,%.1f), v=%.1f, frozen=%s" % [
						_frames, _car.linear_velocity.length(), _car.global_position.x, _car.global_position.z,
						rad_to_deg(acos(clampf(lb0.global_transform.basis.y.dot(Vector3.UP), -1.0, 1.0))),
						lb0.global_position.x, lb0.global_position.y, lb0.global_position.z, lb0.linear_velocity.length(), str(lb0.freeze)])
			if _frames == 40 or _frames == 75:
				var out_dir := OS.get_environment("TEST_SHOTS")
				if out_dir != "":
					root.get_viewport().get_texture().get_image().save_png("%s/laterne_t%d_f%d.png" % [out_dir, _t + 1, _frames])
			if _frames > 120:
				var knocked: Dictionary = _sys.get("_knocked")
				var active2: Dictionary = _sys.get("_active")
				var lb := active2.get(_idx) as RigidBody3D
				var tilt := 0.0
				var moved := 0.0
				if lb != null and is_instance_valid(lb):
					tilt = rad_to_deg(acos(clampf(lb.global_transform.basis.y.dot(Vector3.UP), -1.0, 1.0)))
					moved = Vector2(lb.global_position.x - _lantern_pos.x, lb.global_position.z - _lantern_pos.z).length()
				_say("Ergebnis: umgefallen=%s, Neigung %.0f Grad, verschoben %.2f m, Autotempo danach %.1f m/s" % [
					str(knocked.has(_idx)), tilt, moved, _car.linear_velocity.length()])
				_t += 1
				_phase = "place" if _t < _tests.size() else "done"
		"done":
			var f := FileAccess.open(OS.get_environment("TEST_OUT") if OS.get_environment("TEST_OUT") != "" else "/tmp/lantern_test.txt", FileAccess.WRITE)
			f.store_string("\n".join(_report) + "\n")
			f.close()
			quit()
			return true
	return false
