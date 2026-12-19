extends SceneTree
## Material-Prototyp (Schritt 1): Vorher/Nachher-Screenshots fuer 5 city_3d-GLB + 2 prozedurale Altstadthaeuser.
## Aufruf (mit Fenster, nicht headless):
##   PROTO_OUT=/pfad/ordner godot --path . -s _werkzeuge/material_proto.gd --resolution 1600x900

const GLBS := ["block_4story", "block_6story", "tower_3_big", "tower_1_large", "apartment_modern"]
const STEP := 8

var _out := ""
var _frame := 0
var _built := false
var _before := Node3D.new()
var _after := Node3D.new()
var _sun := DirectionalLight3D.new()
var _env := Environment.new()
var _cam := Camera3D.new()
var _centers := {}   # name -> Vector3 (Gebaeudemitte, Welt)
var _shots: Array[Dictionary] = []
var _log: PackedStringArray = []


func _initialize() -> void:
	_out = OS.get_environment("PROTO_OUT")
	if _out == "":
		_out = "/tmp/material_proto"
	DirAccess.make_dir_recursive_absolute(_out)

	var we := WorldEnvironment.new()
	we.environment = _env
	root.add_child(we)
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_sun.shadow_enabled = true
	root.add_child(_sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600.0, 600.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.20, 0.20, 0.21)
	gm.roughness = 0.95
	ground.material_override = gm
	root.add_child(ground)

	root.add_child(_before)
	root.add_child(_after)
	_cam.fov = 55.0
	_cam.far = 600.0
	root.add_child(_cam)


func _build_all() -> void:
	_build_row()
	_plan_shots()
	_set_lighting("day")
	print("\n".join(_log))


func _build_row() -> void:
	var cursor := 0.0
	for name in GLBS:
		var w := 0.0
		for variant in 2:
			var holder := Node3D.new()
			(_before if variant == 0 else _after).add_child(holder)
			var inst := (load("res://assets/models/city_3d/%s.glb" % name) as PackedScene).instantiate()
			holder.add_child(inst)
			if variant == 1:
				var n := MaterialUpgrader.upgrade_scene(inst)
				_log.append("%s: %d Oberflaechen aufgewertet" % [name, n])
			var bb := _world_aabb(holder)
			w = bb.size.x
			holder.position = Vector3(cursor - bb.position.x, -bb.position.y, -(bb.position.z + bb.size.z * 0.5))
			if variant == 1:
				_centers[name] = Vector3(cursor + w * 0.5, bb.size.y * 0.5, 0.0)
		cursor += w + 5.0
	# Zwei prozedurale Altstadthaeuser (Laden + Wohnhaus)
	var specs := [
		{"name": "haus_laden", "w": 10.0, "d": 9.0, "f": 3, "seed": 3, "shop": true},
		{"name": "haus_wohn", "w": 9.0, "d": 9.0, "f": 3, "seed": 11, "shop": false},
	]
	for s in specs:
		for variant in 2:
			var holder := Node3D.new()
			(_before if variant == 0 else _after).add_child(holder)
			var batcher := MeshBatcher.new()
			var dummy := Node3D.new()
			holder.add_child(dummy)
			EuroTownArchitecture.add_european_townhouse(batcher, dummy, dummy, Vector3.ZERO, 0.0, s["w"], s["d"], s["f"], s["seed"], s["shop"], 1)
			batcher.commit_to_node(holder, "h")
			if variant == 1:
				var n := MaterialUpgrader.upgrade_procedural(holder)
				_log.append("%s: %d Materialien getauscht" % [s["name"], n])
			holder.position = Vector3(cursor + float(s["w"]) * 0.5, 0.0, 0.0)
		_centers[s["name"]] = Vector3(cursor + float(s["w"]) * 0.5, 6.0, 0.0)
		cursor += float(s["w"]) + 5.0
	_centers["_row"] = Vector3(cursor * 0.5, 8.0, 0.0)
	_centers["_width"] = Vector3(cursor, 0.0, 0.0)


func _world_aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var a := mi.global_transform * mi.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out


func _plan_shots() -> void:
	var row: Vector3 = _centers["_row"]
	var width: float = (_centers["_width"] as Vector3).x
	var close_targets := ["block_4story", "apartment_modern", "haus_laden", "tower_3_big"]
	for light in ["day", "night"]:
		for variant in ["vorher", "nachher"]:
			_shots.append({"name": "%s_%s_uebersicht" % [light, variant], "light": light, "variant": variant,
				"pos": Vector3(row.x, 20.0, width * 0.62), "look": row})
			for t in close_targets:
				var c: Vector3 = _centers[t]
				_shots.append({"name": "%s_%s_%s" % [light, variant, t], "light": light, "variant": variant,
					"pos": Vector3(c.x + 4.0, 5.0, 26.0), "look": Vector3(c.x, minf(c.y, 9.0), 0.0)})


func _set_lighting(mode: String) -> void:
	if mode == "day":
		_env.background_color = Color(0.55, 0.68, 0.85)
		_env.ambient_light_color = Color(0.62, 0.68, 0.78)
		_env.ambient_light_energy = 0.9
		_sun.light_color = Color(1.0, 0.95, 0.85)
		_sun.light_energy = 1.7
		_sun.rotation_degrees = Vector3(-38.0, 25.0, 0.0)
	else:
		_env.background_color = Color(0.03, 0.04, 0.09)
		_env.ambient_light_color = Color(0.25, 0.28, 0.40)
		_env.ambient_light_energy = 0.8
		_sun.light_color = Color(0.6, 0.7, 1.0)
		_sun.light_energy = 0.9
		_sun.rotation_degrees = Vector3(-35.0, 25.0, 0.0)


func _process(_delta: float) -> bool:
	if not _built:
		_built = true
		_build_all()
		_frame = 0
		return false
	_frame += 1
	var idx := _frame / STEP
	if idx >= _shots.size():
		quit()
		return true
	var sh: Dictionary = _shots[idx]
	if _frame % STEP == 1:
		_set_lighting(sh["light"])
		_before.visible = sh["variant"] == "vorher"
		_after.visible = sh["variant"] == "nachher"
		_cam.position = sh["pos"]
		_cam.look_at(sh["look"], Vector3.UP)
	if _frame % STEP == STEP - 1:
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, sh["name"]])
	return false
