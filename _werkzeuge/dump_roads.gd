extends SceneTree
## Headless-Hilfswerkzeug: baut die Stadt und schreibt das Strassennetz als JSON.

func _initialize() -> void:
	var city := CityBuilder.new()
	city.name = "CityBuilder"
	root.add_child(city)
	city.build_city()
	var out := {"segments": [], "plazas": [], "circles": [], "buildings": [], "misc": []}
	for seg in city.road_segments:
		var a: Vector2 = seg["start"]
		var b: Vector2 = seg["end"]
		out["segments"].append([a.x, a.y, b.x, b.y, float(seg["width"]), bool(seg["major"])])
	for pl in city._plazas:
		var c: Vector2 = pl["center"]
		out["plazas"].append([c.x, c.y, float(pl["cobble_r"])])
	for pc in city._placed_circles:
		var p: Vector2 = pc["pos"]
		out["circles"].append([p.x, p.y, float(pc["r"])])
	for pb in city.placed_buildings:
		var p2: Vector2 = pb["pos"]
		out["buildings"].append([p2.x, p2.y, float(pb["half_x"]), float(pb["half_z"]), str(pb["name"])])
	for gs in city.gas_stations:
		out["misc"].append([gs.x, gs.z, "gas"])
	for w in city.repair_workshops:
		var wp: Vector3 = w["pos"]
		out["misc"].append([wp.x, wp.z, "workshop:" + str(w["name"])])
	out["misc"].append([city.player_default_spawn.x, city.player_default_spawn.z, "spawn"])
	var f := FileAccess.open(OS.get_environment("DUMP_OUT"), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("DUMP OK segments=", city.road_segments.size(), " circles=", city._placed_circles.size(), " buildings=", city.placed_buildings.size())
	quit()
