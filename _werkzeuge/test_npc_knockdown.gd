extends Node
## Test: Fahrzeug trifft NPC (NPCKnockdown). Aufruf (als Szene, damit die Autoloads laufen):
##   godot --headless --path . --fixed-fps 60 res://_werkzeuge/test_npc_knockdown.tscn
## Prueft: Auto wird nicht gestoppt, NPC wird weggeschleudert (FLY -> SLIDE -> DOWN -> RISE -> NONE),
## Treffer-Hook bekommt Tempo/Fahrzeug, langsames Auto schiebt nur zur Seite. Schreibt nichts in den Spielstand.

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + msg)
	if not ok:
		_fails += 1


func _make_world() -> Node3D:
	var world := Node3D.new()
	add_child(world)
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(1200.0, 1.0, 600.0)
	gs.shape = gb
	ground.add_child(gs)
	ground.position = Vector3(0.0, -0.5, 0.0)
	world.add_child(ground)
	return world


func _make_car(world: Node3D, kinematic: bool, speed: float) -> Node3D:
	var car: Node3D
	if kinematic:
		var ab := AnimatableBody3D.new()
		ab.name = "TestCar"
		ab.sync_to_physics = false
		car = ab
	else:
		var rb := RigidBody3D.new()
		rb.gravity_scale = 0.0
		rb.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE   # sonst bremst die Projekt-Standarddaempfung das Test-Auto
		rb.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		rb.linear_damp = 0.0
		rb.angular_damp = 0.0
		rb.lock_rotation = true
		rb.mass = 1420.0
		rb.add_to_group("vehicle")
		car = rb
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.0, 1.1, 4.6)
	cs.shape = bs
	car.add_child(cs)
	world.add_child(car)
	car.global_position = Vector3(0.0, 0.8, 8.0)
	if not kinematic:
		(car as RigidBody3D).linear_velocity = Vector3(0.0, 0.0, -speed)
	return car


func _make_actor(world: Node3D, pos: Vector3) -> LivingNPCActor:
	var def: Dictionary = NPCDatabase.get_all_citizens()[0]
	var act := LivingNPCActor.new()
	world.add_child(act)
	act.setup(def, pos, false, "test")
	act.global_position = pos
	return act


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	print("== Test 1: schnelles Auto (RigidBody, 15 m/s) trifft stehenden NPC ==")
	var world := _make_world()
	var act := _make_actor(world, Vector3(0.0, 0.0, -6.0))
	act._knock.reaction_override = 99.0   # hat das Auto nicht bemerkt -> wird sicher getroffen
	var car := _make_car(world, false, 15.0) as RigidBody3D
	var hook_calls: Array = []
	NPCKnockdown.vehicle_hit_hook = func(a: LivingNPCActor, kmh: float, v: Node3D, launch: Vector3) -> void:
		hook_calls.append({"kmh": kmh, "vehicle": v, "launch": launch})
	var start := act.global_position
	var seen := {}
	var max_dist := 0.0
	var min_car_speed := 999.0
	var car_z_at_hit := 0.0
	for i in range(900):   # 15 s Spielzeit
		await get_tree().physics_frame
		act.update_actor(1.0 / 60.0, Vector3(0.0, 0.0, 30.0))
		if act._knock.state != NPCKnockdown.S.NONE:
			seen[act._knock.state] = true
		if act.is_knocked():
			max_dist = maxf(max_dist, act.global_position.distance_to(start))
			if car_z_at_hit == 0.0:
				car_z_at_hit = car.global_position.z
		if car_z_at_hit != 0.0:
			min_car_speed = minf(min_car_speed, car.linear_velocity.length())
	_check(hook_calls.size() == 1, "Treffer genau einmal gemeldet (%d)" % hook_calls.size())
	if hook_calls.size() > 0:
		_check(absf(float(hook_calls[0]["kmh"]) - 54.0) < 4.0, "gemeldetes Tempo ~54 km/h (%.1f)" % float(hook_calls[0]["kmh"]))
		_check(hook_calls[0]["vehicle"] == car, "Fahrzeug im Hook ist das Test-Auto")
	_check(seen.has(NPCKnockdown.S.FLY) and seen.has(NPCKnockdown.S.SLIDE) and seen.has(NPCKnockdown.S.DOWN) and seen.has(NPCKnockdown.S.RISE),
		"alle Phasen durchlaufen (Flug, Rutschen, Liegen, Aufstehen): %s" % str(seen.keys()))
	_check(max_dist > 4.0, "NPC wurde weggeschleudert (max. %.1f m vom Start)" % max_dist)
	_check(not act.is_knocked(), "NPC ist am Ende wieder auf den Beinen")
	_check(absf(act.global_position.y) < 0.25, "NPC steht wieder am Boden (y=%.2f)" % act.global_position.y)
	_check(act.is_body_enabled(), "Collider nach dem Aufstehen wieder an")
	_check(min_car_speed > 14.0, "Auto wurde nicht gestoppt (min. Tempo nach dem Treffer %.2f m/s)" % min_car_speed)
	_check(car.global_position.z < start.z - 5.0, "Auto ist ueber die Trefferstelle hinausgefahren (z=%.1f)" % car.global_position.z)
	_check(act._body_root.rotation.is_zero_approx() or act._body_root.rotation.length() < 0.05, "Koerper wieder aufrecht")

	print("== Test 2: Auto ohne Geschwindigkeitsvektor (kinematisch, Tempo aus Positionen) ==")
	var world2 := _make_world()
	var act2 := _make_actor(world2, Vector3(60.0, 0.0, -6.0))
	act2._knock.reaction_override = 99.0
	var car2 := _make_car(world2, true, 0.0)
	car2.global_position = Vector3(60.0, 0.8, 8.0)
	hook_calls.clear()
	var knocked2 := false
	for i in range(240):
		await get_tree().physics_frame
		car2.global_position += Vector3(0.0, 0.0, -12.0 / 60.0)
		act2.update_actor(1.0 / 60.0, Vector3(60.0, 0.0, 30.0))
		if act2.is_knocked():
			knocked2 = true
	_check(knocked2, "kinematisches Auto (Name endet auf 'Car') loest ebenfalls den Treffer aus")
	_check(hook_calls.size() == 1, "auch hier genau eine Meldung (%d)" % hook_calls.size())

	print("== Test 3: kriechendes Auto (1 m/s) schiebt nur seitlich, kein Sturz ==")
	var world3 := _make_world()
	var act3 := _make_actor(world3, Vector3(120.0, 0.0, -6.0))
	var car3 := _make_car(world3, false, 1.0) as RigidBody3D
	car3.global_position = Vector3(120.0, 0.8, -2.0)
	hook_calls.clear()
	var knocked3 := false
	for i in range(180):
		await get_tree().physics_frame
		act3.update_actor(1.0 / 60.0, Vector3(120.0, 0.0, 30.0))
		if act3.is_knocked():
			knocked3 = true
	_check(not knocked3, "unter 2 m/s kein Sturz")
	_check(hook_calls.is_empty(), "kein Treffer gemeldet")
	_check(absf(act3.global_position.x - 120.0) > 0.3, "NPC wurde seitlich aus dem Weg geschoben (dx=%.2f)" % (act3.global_position.x - 120.0))

	print("== Test 4: GroupLife-gesteuerter NPC (ctrl_active, Collider an) wird ebenfalls getroffen ==")
	var world4 := _make_world()
	var act4 := _make_actor(world4, Vector3(180.0, 0.0, -6.0))
	act4.ctrl_active = true
	act4._knock.reaction_override = 99.0
	var car4 := _make_car(world4, false, 15.0) as RigidBody3D
	car4.global_position = Vector3(180.0, 0.8, 8.0)
	hook_calls.clear()
	var knocked4 := false
	for i in range(120):
		await get_tree().physics_frame
		act4.update_actor(1.0 / 60.0, Vector3(180.0, 0.0, 30.0))
		if act4.is_knocked():
			knocked4 = true
	_check(knocked4 and hook_calls.size() == 1, "ctrl_active-NPC wird weggeschleudert (Hook %d x)" % hook_calls.size())

	print("== Test 5: rechtzeitig bemerktes Auto (10 m/s, 30 m entfernt) -> NPC weicht aus ==")
	var world5 := _make_world()
	var act5 := _make_actor(world5, Vector3(240.0, 0.0, -6.0))
	var car5 := _make_car(world5, false, 10.0) as RigidBody3D
	car5.global_position = Vector3(240.4, 0.8, 24.0)
	hook_calls.clear()
	var knocked5 := false
	var dodged := false
	var max_dx5 := 0.0
	for i in range(300):
		await get_tree().physics_frame
		act5.update_actor(1.0 / 60.0, Vector3(240.0, 0.0, 60.0))
		if absf(act5.global_position.z - car5.global_position.z) < 3.0:
			max_dx5 = maxf(max_dx5, absf(act5.global_position.x - car5.global_position.x))
		if act5._knock.state == NPCKnockdown.S.DODGE:
			dodged = true
		if act5._knock.state in [NPCKnockdown.S.FLY, NPCKnockdown.S.SLIDE, NPCKnockdown.S.DOWN]:
			knocked5 = true
	_check(dodged, "NPC hat reagiert und ist ausgewichen")
	_check(not knocked5 and hook_calls.is_empty(), "NPC wurde NICHT getroffen")
	_check(max_dx5 > 3.2, "NPC war beim Vorbeifahren weit seitlich der Fahrlinie (max. Abstand %.2f m, Ziel >= 3.6)" % max_dx5)

	print("== Test 6: Spielerauto mit 45 m/s, NPC reagiert erst nach 0,6 s -> zu spaet, wird getroffen ==")
	var world6 := _make_world()
	var act6 := _make_actor(world6, Vector3(300.0, 0.0, -6.0))
	act6._knock.reaction_override = 0.6
	var car6 := CarController.new()
	world6.add_child(car6)
	await get_tree().physics_frame
	car6.global_position = Vector3(300.0, 0.9, 24.0)
	hook_calls.clear()
	var knocked6 := false
	for i in range(200):
		await get_tree().physics_frame
		car6.linear_velocity = Vector3(0.0, 0.0, -45.0)
		act6.update_actor(1.0 / 60.0, Vector3(300.0, 0.0, 60.0))
		if act6.is_knocked() and act6._knock.state in [NPCKnockdown.S.FLY, NPCKnockdown.S.SLIDE, NPCKnockdown.S.DOWN]:
			knocked6 = true
	_check(knocked6 and hook_calls.size() == 1, "zu spaet reagiert -> trotzdem getroffen und weggeschleudert (Hook %d x)" % hook_calls.size())

	print("== Test 7: Anreise-Fussweg wird nach dem Ausweichen fortgesetzt ==")
	var world7 := _make_world()
	var act7 := _make_actor(world7, Vector3(360.0, 0.0, -6.0))
	act7.start_walk(PackedVector3Array([Vector3(360.0, 0.0, -60.0)]), 1.9, &"arrive")
	var car7 := _make_car(world7, false, 10.0) as RigidBody3D
	car7.global_position = Vector3(360.0, 0.8, 24.0)
	var dodged7 := false
	for i in range(420):
		await get_tree().physics_frame
		act7.update_actor(1.0 / 60.0, Vector3(360.0, 0.0, 60.0))
		if act7._knock.state == NPCKnockdown.S.DODGE:
			dodged7 = true
	_check(dodged7, "NPC wich waehrend des Gehens aus")
	_check(act7._walk_active, "Fussweg laeuft nach dem Ausweichen weiter")

	print("== Test 8: echtes Spielerauto (CarController) wird vom Sensor gesehen und loest den Treffer aus ==")
	var world8 := _make_world()
	var act8 := _make_actor(world8, Vector3(420.0, 0.0, -6.0))
	act8._knock.reaction_override = 99.0
	var real_car := CarController.new()
	world8.add_child(real_car)
	await get_tree().physics_frame
	real_car.global_position = Vector3(420.0, 0.9, 10.0)
	_check(NPCKnockdown.is_vehicle(real_car), "CarController gilt als Fahrzeug (Gruppe 'vehicle': %s)" % str(real_car.is_in_group("vehicle")))
	_check(real_car.collision_layer & act8._knock._area.collision_mask != 0, "Auto-Schicht (%d) liegt in der Sensor-Maske (%d)" % [real_car.collision_layer, act8._knock._area.collision_mask])
	hook_calls.clear()
	var knocked8 := false
	for i in range(180):
		await get_tree().physics_frame
		real_car.linear_velocity = Vector3(0.0, 0.0, -14.0)
		act8.update_actor(1.0 / 60.0, Vector3(420.0, 0.0, 60.0))
		if act8.is_knocked():
			knocked8 = true
	_check(knocked8, "echtes CarController-Auto trifft den NPC (Hook %d x, Auto-Tempo %.1f m/s)" % [hook_calls.size(), real_car.linear_velocity.length()])

	print("== Test 9: NPC-Auto mit 6 m/s (unter 29 km/h) faehrt auf stehenden NPC zu -> nur zur Seite geschoben, kein Sturz ==")
	var world9 := _make_world()
	var act9 := _make_actor(world9, Vector3(480.0, 0.0, -6.0))
	act9._knock.reaction_override = 99.0    # bemerkt es nicht
	var car9 := _make_car(world9, false, 6.0) as RigidBody3D
	car9.global_position = Vector3(480.0, 0.8, 8.0)
	hook_calls.clear()
	var knocked9 := false
	for i in range(300):
		await get_tree().physics_frame
		act9.update_actor(1.0 / 60.0, Vector3(480.0, 0.0, 60.0))
		if act9.is_knocked():
			knocked9 = true
	_check(not knocked9 and hook_calls.is_empty(), "langsames NPC-Auto wirft niemanden um")

	print("== Test 10: NPC-Auto mit 10 m/s, 30 m entfernt -> NPC weicht frueh aus ==")
	var world10 := _make_world()
	var act10 := _make_actor(world10, Vector3(540.0, 0.0, -6.0))
	var car10 := _make_car(world10, false, 10.0) as RigidBody3D
	car10.global_position = Vector3(540.0, 0.8, 24.0)
	hook_calls.clear()
	var knocked10 := false
	var dodged10 := false
	for i in range(300):
		await get_tree().physics_frame
		act10.update_actor(1.0 / 60.0, Vector3(540.0, 0.0, 60.0))
		if act10._knock.state == NPCKnockdown.S.DODGE:
			dodged10 = true
		if act10._knock.state in [NPCKnockdown.S.FLY, NPCKnockdown.S.SLIDE, NPCKnockdown.S.DOWN]:
			knocked10 = true
	_check(dodged10 and not knocked10 and hook_calls.is_empty(), "NPC weicht dem NPC-Auto aus und wird nicht getroffen")

	print("== Test 11: Wand auf der Ausweichseite -> NPC weicht zur anderen Seite aus und laeuft nicht durch die Wand ==")
	var world11 := _make_world()
	var act11 := _make_actor(world11, Vector3(600.0, 0.0, -6.0))
	var wall := StaticBody3D.new()
	var wcs := CollisionShape3D.new()
	var wbs := BoxShape3D.new()
	wbs.size = Vector3(0.4, 3.0, 30.0)
	wcs.shape = wbs
	wall.add_child(wcs)
	world11.add_child(wall)
	wall.global_position = Vector3(601.3, 1.5, -6.0)
	var car11 := _make_car(world11, false, 10.0) as RigidBody3D
	car11.global_position = Vector3(599.6, 0.8, 24.0)
	hook_calls.clear()
	var dodged11 := false
	var knocked11 := false
	var max_x11 := -999.0
	for i in range(300):
		await get_tree().physics_frame
		act11.update_actor(1.0 / 60.0, Vector3(600.0, 0.0, 60.0))
		if act11._knock.state == NPCKnockdown.S.DODGE:
			dodged11 = true
		if act11._knock.state in [NPCKnockdown.S.FLY, NPCKnockdown.S.SLIDE, NPCKnockdown.S.DOWN]:
			knocked11 = true
		max_x11 = maxf(max_x11, act11.global_position.x)
	_check(dodged11 and not knocked11, "NPC weicht aus und wird nicht getroffen")
	_check(max_x11 < 601.05, "NPC ist nicht durch die Wand gelaufen (max. x=%.2f, Wand-Innenkante 601.10)" % max_x11)

	print("== Test 12: Gang zwischen zwei Waenden (kaum Platz) -> NPC versucht es trotzdem, laeuft aber nicht durch die Waende ==")
	var world12 := _make_world()
	var act12 := _make_actor(world12, Vector3(660.0, 0.0, -6.0))
	for sx in [-1.2, 1.2]:
		var w2 := StaticBody3D.new()
		var c2 := CollisionShape3D.new()
		var b2 := BoxShape3D.new()
		b2.size = Vector3(0.4, 3.0, 30.0)
		c2.shape = b2
		w2.add_child(c2)
		world12.add_child(w2)
		w2.global_position = Vector3(660.0 + sx, 1.5, -6.0)
	var car12 := _make_car(world12, false, 10.0) as RigidBody3D
	car12.global_position = Vector3(660.1, 0.8, 24.0)
	var dodged12 := false
	var max_dx12 := 0.0
	for i in range(240):
		await get_tree().physics_frame
		act12.update_actor(1.0 / 60.0, Vector3(660.0, 0.0, 60.0))
		if act12._knock.state == NPCKnockdown.S.DODGE:
			dodged12 = true
		max_dx12 = maxf(max_dx12, absf(act12.global_position.x - 660.0))
	_check(dodged12, "NPC versucht auszuweichen (Zucken zur Seite)")
	_check(max_dx12 < 1.05, "NPC bleibt zwischen den Waenden (max. Abweichung %.2f m)" % max_dx12)

	print("== Test 13: Auto lenkt NACH dem ersten Ausweichen wieder auf den NPC zu -> er weicht erneut aus ==")
	var world13 := _make_world()
	var act13 := _make_actor(world13, Vector3(720.0, 0.0, -6.0))
	var car13 := _make_car(world13, false, 10.0) as RigidBody3D
	car13.global_position = Vector3(720.4, 0.8, 24.0)
	hook_calls.clear()
	var steered := false
	var dodge_starts := 0
	var prev_state13 := 0
	var hit13 := false
	for i in range(420):
		await get_tree().physics_frame
		var st13: int = act13._knock.state
		if st13 == NPCKnockdown.S.DODGE and prev_state13 != NPCKnockdown.S.DODGE:
			dodge_starts += 1
		prev_state13 = st13
		# Sobald der NPC das erste Mal ausgewichen ist (steht in HOLD) und das Auto noch 18 m entfernt ist: einmal auf ihn zulenken.
		if not steered and st13 == NPCKnockdown.S.HOLD and car13.global_position.z - act13.global_position.z < 18.0:
			steered = true
			var to := act13.global_position - car13.global_position
			to.y = 0.0
			car13.linear_velocity = to.normalized() * 10.0
		elif not steered:
			car13.linear_velocity = Vector3(0.0, 0.0, -10.0)
		act13.update_actor(1.0 / 60.0, Vector3(720.0, 0.0, 60.0))
		if st13 in [NPCKnockdown.S.FLY, NPCKnockdown.S.SLIDE, NPCKnockdown.S.DOWN]:
			hit13 = true
	_check(steered, "Auto hat auf den NPC eingelenkt")
	_check(dodge_starts >= 2, "NPC ist mindestens zweimal ausgewichen (%d x)" % dodge_starts)
	_check(not hit13 and hook_calls.is_empty(), "NPC wurde nicht getroffen")

	print("== Test 14: Auto faehrt eine Kurve auf den NPC zu (Bogenbahn, anfangs 6 m daneben) -> NPC erkennt das frueh ==")
	var world14 := _make_world()
	var act14 := _make_actor(world14, Vector3(780.0, 0.0, -6.0))
	var car14 := _make_car(world14, false, 10.0) as RigidBody3D
	car14.lock_rotation = false
	car14.global_position = Vector3(786.0, 0.8, 24.0)
	var omega14 := 0.15
	var vel14 := Vector3(0.0, 0.0, -10.0)
	hook_calls.clear()
	var dodged14 := false
	var hit14 := false
	var dodge_dist14 := 0.0
	for i in range(420):
		await get_tree().physics_frame
		vel14 = vel14.rotated(Vector3.UP, omega14 / 60.0)
		car14.linear_velocity = vel14
		car14.angular_velocity = Vector3(0.0, omega14, 0.0)
		act14.update_actor(1.0 / 60.0, Vector3(780.0, 0.0, 60.0))
		var st14: int = act14._knock.state
		if st14 == NPCKnockdown.S.DODGE and not dodged14:
			dodged14 = true
			dodge_dist14 = Vector2(car14.global_position.x - act14.global_position.x, car14.global_position.z - act14.global_position.z).length()
		if st14 in [NPCKnockdown.S.FLY, NPCKnockdown.S.SLIDE, NPCKnockdown.S.DOWN]:
			hit14 = true
	_check(dodged14, "NPC reagiert auf die Kurve (Auto war beim ersten Ausweichen noch %.0f m entfernt)" % dodge_dist14)
	_check(dodge_dist14 > 12.0, "NPC reagiert frueh genug (> 12 m Abstand)")
	_check(not hit14 and hook_calls.is_empty(), "NPC wurde nicht getroffen")

	NPCKnockdown.vehicle_hit_hook = Callable()
	print("== Ergebnis: %s ==" % ("ALLES OK" if _fails == 0 else "%d FEHLER" % _fails))
	get_tree().quit(0 if _fails == 0 else 1)
