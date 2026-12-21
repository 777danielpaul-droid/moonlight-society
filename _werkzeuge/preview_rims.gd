extends SceneTree
## Rendert pro Felgen-GLB ein Kontaktblatt (Original-Materialien + Mesh-Farbcode) nach
## _werkzeuge/preview_rims/<name>.png und druckt die Farblegende.
##   godot --path . -s _werkzeuge/preview_rims.gd --resolution 640x640

const DIR := "res://assets/models/cars_realistic/newcars/wheels/"
const OUT := "res://_werkzeuge/preview_rims/"
const TILE := 380
const PALETTE: Array[Color] = [
	Color(1, 0.1, 0.1), Color(0.1, 0.9, 0.1), Color(0.2, 0.3, 1), Color(1, 0.9, 0.1),
	Color(1, 0.2, 1), Color(0.1, 0.9, 1), Color(1, 0.55, 0.05), Color(0.6, 0.2, 0.9),
	Color(1, 1, 1), Color(0.45, 0.45, 0.45), Color(0.55, 0.3, 0.1), Color(1, 0.6, 0.7),
	Color(0.6, 1, 0.2), Color(0.1, 0.5, 0.5), Color(0.8, 0.8, 0.3), Color(0.3, 0.1, 0.1),
	Color(0.9, 0.5, 0.9), Color(0.5, 0.7, 1), Color(0.7, 0.9, 0.7),
]
const VIEWS: Array[Vector3] = [
	Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(1, 0.7, 1.2),
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var da := DirAccess.open(DIR)
	var files: Array[String] = []
	for f in da.get_files():
		if f.ends_with(".glb"):
			files.append(f)
	files.sort()
	var only := OS.get_environment("ONLY")
	for f in files:
		if only != "" and not (only in f):
			continue
		await _render_file(f)
	quit()


func _render_file(f: String) -> void:
	var ps := load(DIR + f) as PackedScene
	if ps == null:
		print("LADEN FEHLGESCHLAGEN: ", f)
		return
	var sheet := Image.create_empty(TILE * VIEWS.size(), TILE * 2, false, Image.FORMAT_RGBA8)
	for row in range(2):
		var vp := SubViewport.new()
		vp.size = Vector2i(TILE, TILE)
		vp.own_world_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.16, 0.17, 0.2)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.75, 0.75, 0.8)
		e.ambient_light_energy = 0.9
		env.environment = e
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-35, 30, 0)
		sun.light_energy = 1.1
		vp.add_child(sun)
		var inst := ps.instantiate() as Node3D
		vp.add_child(inst)
		var legend: Array[String] = []
		var i := 0
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			if row == 1:
				var m := StandardMaterial3D.new()
				m.albedo_color = PALETTE[i % PALETTE.size()]
				m.metallic = 0.2
				m.roughness = 0.5
				mi.material_override = m
				legend.append("#%d=%s" % [i, _color_name(i)])
			i += 1
		var box := _aabb(inst)
		var ext := maxf(box.size.x, maxf(box.size.y, box.size.z))
		var k := 1.0 / ext
		inst.scale = Vector3.ONE * k
		inst.position = -box.get_center() * k
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 1.15
		cam.near = 0.01
		cam.far = 20.0
		vp.add_child(cam)
		cam.current = true
		for v in range(VIEWS.size()):
			var dir := VIEWS[v].normalized()
			cam.position = dir * 4.0
			cam.look_at(Vector3.ZERO, Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
			await process_frame
			await process_frame
			await process_frame
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(0, 0, TILE, TILE), Vector2i(v * TILE, row * TILE))
		if row == 1:
			print(f, " Legende: ", ", ".join(legend))
		vp.queue_free()
		await process_frame
	var out := ProjectSettings.globalize_path(OUT + f.get_basename() + ".png")
	sheet.save_png(out)
	print("OK ", out)


func _color_name(i: int) -> String:
	var names := ["rot", "gruen", "blau", "gelb", "magenta", "cyan", "orange", "lila", "weiss", "grau", "braun", "rosa", "lime", "petrol", "khaki", "dunkelrot", "hellmagenta", "hellblau", "hellgruen"]
	return names[i % names.size()]


func _aabb(n: Node) -> AABB:
	var res := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var bb := _rel(mi, n) * mi.get_aabb()
		res = bb if first else res.merge(bb)
		first = false
	return res


func _rel(node: Node3D, anc: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != anc:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
