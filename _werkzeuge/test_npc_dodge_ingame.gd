extends Node
## Integrationstest im ECHTEN Spiel (Hauptszene): Spielerauto faehrt auf echte NPCs zu, Log zeigt, ob sie ausweichen.
##   godot --headless --path . --fixed-fps 60 res://_werkzeuge/test_npc_dodge_ingame.tscn

var main: Node


func _ready() -> void:
	NPCKnockdown.debug = true
	var scene := load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	main = scene.instantiate()
	add_child(main)
	call_deferred("_run")


func _run() -> void:
	for i in range(900):
		await get_tree().physics_frame
	var car: RigidBody3D = main.get("player_car")
	print("Auto: ", car, " Gruppe vehicle: ", car.is_in_group("vehicle") if car else "-")

	# 1) laufender NPC (Anreise zu Fuss)
	var walker: LivingNPCActor = null
	for a in get_tree().get_nodes_in_group("living_npc_actors"):
		var act := a as LivingNPCActor
		if act != null and act.is_body_enabled() and act._walk_active and not act.ctrl_active:
			walker = act
			break
	if walker != null:
		await _trial(car, walker, "laufender NPC (Anreise)")
	else:
		print("(kein laufender NPC gefunden)")

	# 2) GroupLife-NPC: Auto zu den Orten teleportieren, bis eine Gruppe spawnt
	var group_act: LivingNPCActor = null
	for place_id in NPCDatabase.PLACES.keys():
		var pp: Vector3 = (NPCDatabase.PLACES[place_id] as Dictionary)["pos"]
		car.global_position = pp + Vector3(0.0, 1.0, 20.0)
		car.linear_velocity = Vector3.ZERO
		for i in range(300):
			await get_tree().physics_frame
		for a in get_tree().get_nodes_in_group("living_npc_actors"):
			var act2 := a as LivingNPCActor
			if act2 != null and act2.ctrl_active and act2.is_body_enabled() and not act2.is_knocked():
				group_act = act2
				break
		if group_act != null:
			print("GroupLife-NPC gefunden bei Ort ", place_id, ": ", group_act.npc_id)
			break
	if group_act != null:
		await _trial(car, group_act, "GroupLife-NPC (ctrl_active)")
		await _trial(car, group_act, "GroupLife-NPC, schnell (100 km/h)", 28.0, 110.0)
	else:
		print("(kein GroupLife-NPC gefunden)")
	get_tree().quit(0)


func _trial(car: RigidBody3D, act: LivingNPCActor, label: String, speed: float = 14.0, start_dist: float = 40.0) -> void:
	var tgt := act.global_position
	print("== Versuch [", label, "]: Auto faehrt mit ", speed, " m/s auf ", act.npc_id, " zu (ctrl_active=", act.ctrl_active, ") ==")
	var old_mask := car.collision_mask
	car.collision_mask = 0     # Test-Auto soll ungestoert durchfahren (keine Haeuser im Weg)
	car.global_position = tgt + Vector3(0.0, 1.0, start_dist)
	car.rotation = Vector3.ZERO
	car.linear_velocity = Vector3(0.0, 0.0, -speed)
	var dodged := false
	var knocked := false
	var min_dist := 999.0
	for i in range(int(8.0 * 60.0)):
		await get_tree().physics_frame
		car.linear_velocity = Vector3(0.0, 0.0, -speed)
		var st: int = act._knock.state
		if st == NPCKnockdown.S.DODGE:
			dodged = true
		if st in [NPCKnockdown.S.FLY, NPCKnockdown.S.SLIDE, NPCKnockdown.S.DOWN]:
			knocked = true
		min_dist = minf(min_dist, Vector2(car.global_position.x - act.global_position.x, car.global_position.z - act.global_position.z).length())
		if i % 30 == 0:
			var th: Dictionary = act._knock._find_threat(0.066)
			print("   t=%.1fs car.z=%.1f vel=%.1f npc.pos=%s state=%d react=%.2f threat=%s" % [float(i) / 60.0, car.global_position.z - tgt.z, car.linear_velocity.length(), str(act.global_position), st, act._knock._react_left, str(th.get("ttc", "-"))])
	car.collision_mask = old_mask
	print("   Ergebnis: ausgewichen=", dodged, " getroffen=", knocked, " kleinster Abstand=", snappedf(min_dist, 0.01))
