extends SceneTree
## Prueft die Gruppenregeln aus npc_groups.gd. Aufruf: godot --headless --path . -s _werkzeuge/check_groups.gd

func _initialize() -> void:
	var problems: Array[String] = NPCGroups.validate()
	for g in NPCGroups.GROUPS:
		print("%-18s %-5s %d Mitglieder, %d Autos" % [str(g["id"]), str(g["kind"]), (g["members"] as Array).size(), (g["cars"] as Array).size()])
	print("Probleme: ", problems if not problems.is_empty() else "keine")
	quit(1 if not problems.is_empty() else 0)
