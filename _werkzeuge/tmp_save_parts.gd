extends SceneTree

func _initialize() -> void:
	var base: Array = NPCDatabase.get_all_citizens()
	for n in [150, 300, 600]:
		var defs: Array = []
		for i in range(n):
			var d: Dictionary = (base[i % base.size()] as Dictionary).duplicate(true)
			if i >= base.size():
				d["id"] = "%s_b%d" % [str(d["id"]), i]
			defs.append(d)
		var sim = SocietySim.new()
		sim.autosave_enabled = false
		sim.save_path = "user://tmp_parts.json"
		sim.register_citizens(defs)
		for k in range(3 * 144):
			var m := 360 + k * 10
			sim.advance(floori(float(m) / 1440.0) + 1, float(m % 1440) / 60.0, 4, "clear")
		var t := Time.get_ticks_usec()
		var mdata: Dictionary = {}
		for id in sim.minds:
			mdata[id] = (sim.minds[id] as NPCMind).to_dict()
		var t_dict := float(Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		var txt := JSON.stringify({"minds": mdata}, "", true, true)
		var t_str := float(Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		var f := FileAccess.open("user://tmp_parts.json", FileAccess.WRITE)
		f.store_string(txt)
		f.close()
		var t_write := float(Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		var per := 0
		for id in sim.minds:
			per += JSON.stringify((sim.minds[id] as NPCMind).to_dict(), "", true, true).length()
		var t_per := float(Time.get_ticks_usec() - t) / 1000.0
		print("N=%d to_dict=%.1f stringify=%.1f write=%.1f (%d KB) | pro-NPC to_dict+stringify gesamt=%.1f" % [n, t_dict, t_str, t_write, txt.length() / 1024, t_per])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tmp_parts.json"))
	quit(0)
