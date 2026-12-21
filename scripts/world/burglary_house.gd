class_name BurglaryHouse
extends Node3D
## PROTOTYP: Ein begehbares Haus mit echtem Glas, zwei Wohnungen,
## zerbrechlichen Scheiben und durchsuchbarer Beute (Einbrecher-Spielchen).
## Bewusst als einzelnes, abgeschlossenes Modul - der Rest der Stadt bleibt unberuehrt.

## Optionaler Beobachter fuer Einbruchsereignisse: Callable(kind: String "smash"|"loot", position: Vector3).
## Der SocialBridge macht daraus Vorfaelle mit Augenzeugen.
static var event_hook: Callable = Callable()

const W := 14.0          # Breite (X)
const D := 12.0          # Tiefe (Z)
const H := 3.4           # Geschosshoehe (nur Erdgeschoss im Prototyp)
const T := 0.28          # Wandstaerke

var _body: StaticBody3D
var _windows: Array[Dictionary] = []
var _loots: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _loot_mats: Array[Material] = []
var _glass: Material
var _frame: Material
var _interior: Material


func build(world_pos: Vector3, yaw: float) -> void:
	position = world_pos
	rotation.y = yaw
	_body = StaticBody3D.new()
	_body.name = "HausKollision"
	add_child(_body)

	_glass = _glass_material()
	_frame = MaterialLibrary.get_euro_wood_material(4)
	_interior = MaterialLibrary.get_euro_plaster_material(7)

	# Fussboden + Decke
	_add_solid(Vector3(0.0, 0.06, 0.0), Vector3(W, 0.12, D), MaterialLibrary.get_euro_wood_material(3), true)
	_add_solid(Vector3(0.0, H + 0.12, 0.0), Vector3(W + 0.6, 0.24, D + 0.6), MaterialLibrary.get_euro_roof_material(0), false)

	# Aussenwaende mit echten Oeffnungen (Tuer + Fenster)
	var fh := 2.2
	var fy := 1.3
	var wh := 2.4
	var wy := 1.2
	var front_holes := [
		{"x": 0.0, "y": wy, "w": 1.9, "h": wh},
		{"x": -4.3, "y": fy, "w": 2.3, "h": fh},
		{"x": 4.3, "y": fy, "w": 2.3, "h": fh},
	]
	_wall(Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.0, 0.0, -D * 0.5)), W, front_holes)
	_wall(Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.0, 0.0, D * 0.5)), W, [
		{"x": -4.3, "y": fy, "w": 2.3, "h": fh},
		{"x": 4.3, "y": fy, "w": 2.3, "h": fh},
	])
	_wall(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5, 0.0, 0.0)), D, [
		{"x": 0.0, "y": fy, "w": 2.3, "h": fh},
	])
	_wall(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(W * 0.5, 0.0, 0.0)), D, [
		{"x": 0.0, "y": fy, "w": 2.3, "h": fh},
	])

	# Trennwand zwischen den zwei Wohnungen, mit Durchgang
	_wall(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.0, 0.0)), D, [
		{"x": 2.6, "y": 1.15, "w": 1.7, "h": 2.3},
	])

	# Scheiben in die Oeffnungen setzen (getrennte Meshes -> saubere Transparenz)
	_add_window(Transform3D(Basis(Vector3.UP, 0.0), Vector3(-4.3, fy, -D * 0.5)), 2.3, fh)
	_add_window(Transform3D(Basis(Vector3.UP, 0.0), Vector3(4.3, fy, -D * 0.5)), 2.3, fh)
	_add_window(Transform3D(Basis(Vector3.UP, PI), Vector3(-4.3, fy, D * 0.5)), 2.3, fh)
	_add_window(Transform3D(Basis(Vector3.UP, PI), Vector3(4.3, fy, D * 0.5)), 2.3, fh)
	_add_window(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-W * 0.5, fy, 0.0)), 2.3, fh)
	_add_window(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(W * 0.5, fy, 0.0)), 2.3, fh)

	# Zwei Wohnungen mit Mobiliar und Beute
	_furnish(Vector3(-3.6, 0.0, -2.2), 0)
	_furnish(Vector3(3.6, 0.0, -2.2), 1)
	_furnish(Vector3(-3.6, 0.0, 2.8), 2)
	_furnish(Vector3(3.6, 0.0, 2.8), 3)

	set_physics_process(true)


## Wand aus Rechtecken um die Oeffnungen herum - echte Loeser, keine Attrappen.
func _wall(xf: Transform3D, width: float, holes: Array) -> void:
	var xs: Array[float] = [-width * 0.5, width * 0.5]
	var ys: Array[float] = [0.0, H]
	for h in holes:
		var hd: Dictionary = h
		xs.append(float(hd["x"]) - float(hd["w"]) * 0.5)
		xs.append(float(hd["x"]) + float(hd["w"]) * 0.5)
		ys.append(float(hd["y"]) - float(hd["h"]) * 0.5)
		ys.append(float(hd["y"]) + float(hd["h"]) * 0.5)
	xs.sort()
	ys.sort()
	for i in range(xs.size() - 1):
		for j in range(ys.size() - 1):
			var ww := xs[i + 1] - xs[i]
			var hh := ys[j + 1] - ys[j]
			if ww < 0.03 or hh < 0.03:
				continue
			var cx := (xs[i] + xs[i + 1]) * 0.5
			var cy := (ys[j] + ys[j + 1]) * 0.5
			var inside := false
			for h in holes:
				var hd: Dictionary = h
				if absf(cx - float(hd["x"])) < float(hd["w"]) * 0.5 - 0.01 and absf(cy - float(hd["y"])) < float(hd["h"]) * 0.5 - 0.01:
					inside = true
					break
			if inside:
				continue
			var part_xf := xf * Transform3D(Basis.IDENTITY, Vector3(cx, cy, 0.0))
			_add_part(part_xf, Vector3(ww, hh, T), _interior)
			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(ww, hh, T)
			col.shape = bs
			col.transform = part_xf
			_body.add_child(col)


func _add_solid(pos: Vector3, size: Vector3, mat: Material, collision: bool) -> void:
	_add_part(Transform3D(Basis.IDENTITY, pos), size, mat)
	if collision:
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		col.shape = bs
		col.transform = Transform3D(Basis.IDENTITY, pos)
		_body.add_child(col)


func _add_part(xf: Transform3D, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.transform = xf
	add_child(mi)


func _glass_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# Niedrige Alpha -> man sieht wirklich in die Raeume; die Spiegelung kommt
	# ueber die geringe Rauheit + Clearcoat und die bereits aktiven SSR der Szene.
	m.albedo_color = Color(0.62, 0.80, 0.92, 0.14)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.055
	m.metallic = 0.0 # Glas ist ein Dielektrikum, kein Metall
	m.metallic_specular = 0.92 # Fresnel-aehnliche, schmale Spiegelung
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.035
	m.emission_enabled = true
	m.emission = Color(0.055, 0.10, 0.16)
	m.emission_energy_multiplier = 0.22
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Eine Scheibe samt Rahmen, Kollision und Aufprall-Sensor.
func _add_window(xf: Transform3D, w: float, h: float) -> void:
	var idx := _windows.size()
	var pane := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(w, h, 0.035)
	pane.mesh = pm
	pane.material_override = _glass
	pane.transform = xf
	add_child(pane)

	# Rahmen (vier schmale Leisten)
	for off in [-1.0, 1.0]:
		_add_part(xf * Transform3D(Basis.IDENTITY, Vector3(off * w * 0.5, 0.0, 0.0)), Vector3(0.10, h + 0.12, 0.16), _frame)
		_add_part(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, off * h * 0.5, 0.0)), Vector3(w + 0.10, 0.10, 0.16), _frame)

	# Glas blockiert zunaechst den Durchgang; nach dem Bruch wird die Kollision entfernt.
	var gc := CollisionShape3D.new()
	var gbs := BoxShape3D.new()
	gbs.size = Vector3(w, h, 0.10)
	gc.shape = gbs
	gc.transform = xf
	_body.add_child(gc)

	var sensor := Area3D.new()
	sensor.collision_layer = 0
	sensor.collision_mask = 1
	var sc := CollisionShape3D.new()
	var sbs := BoxShape3D.new()
	sbs.size = Vector3(w, h, 0.5)
	sc.shape = sbs
	sensor.add_child(sc)
	sensor.transform = xf
	sensor.body_entered.connect(func(b: Node): _on_window_impact(idx, b))
	add_child(sensor)

	var world_pos: Vector3 = to_global(xf.origin)
	_windows.append({"index": idx, "pane": pane, "col": gc, "sensor": sensor,
		"pos": world_pos, "broken": false, "xf": xf, "w": w, "h": h})


func _on_window_impact(idx: int, body: Node) -> void:
	if idx >= _windows.size() or not (body is RigidBody3D):
		return
	var rb := body as RigidBody3D
	if rb.linear_velocity.length() > 3.2:
		smash_window(idx)


func smash_window(idx: int) -> void:
	if idx < 0 or idx >= _windows.size():
		return
	var w: Dictionary = _windows[idx]
	if bool(w["broken"]):
		return
	w["broken"] = true
	var pane: MeshInstance3D = w["pane"]
	if event_hook.is_valid():
		event_hook.call("smash", pane.global_position)
	pane.visible = false
	var col: CollisionShape3D = w["col"]
	if is_instance_valid(col):
		col.set_deferred("disabled", true)
	var sensor: Area3D = w["sensor"]
	if is_instance_valid(sensor):
		sensor.set_deferred("monitoring", false)

	# Ein paar leichte Splitter (keine RigidBodies -> null Physics-Kosten)
	var wp: Vector3 = w["pos"]
	var wxf: Transform3D = w["xf"]
	var normal := -wxf.basis.z
	for k in 6:
		var sm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, randf_range(0.18, 0.42), 0.025)
		sm.mesh = bm
		sm.material_override = _glass
		get_tree().root.add_child(sm)
		sm.global_position = wp + Vector3(randf_range(-1.0, 1.0), randf_range(-0.9, 0.9), 0.0)
		sm.global_rotation.y = randf_range(-PI, PI)
		var vel := normal * randf_range(1.5, 4.0) + Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 3.0), randf_range(-1.5, 1.5))
		_shards.append({"node": sm, "vel": vel, "life": 2.6})
	while _shards.size() > 18:
		var old: Dictionary = _shards.pop_front()
		var node: Node3D = old["node"]
		if is_instance_valid(node):
			node.queue_free()


## Zimmer mit Tisch, Regal, Lampe und einer Beute.
func _furnish(p: Vector3, idx: int) -> void:
	var wood := MaterialLibrary.get_euro_wood_material(3)
	_add_part(Transform3D(Basis.IDENTITY, p + Vector3(-1.6, 0.52, 0.0)), Vector3(2.2, 0.12, 1.0), wood)
	_add_part(Transform3D(Basis.IDENTITY, p + Vector3(-2.5, 0.26, 0.0)), Vector3(0.14, 0.52, 0.14), wood)
	_add_part(Transform3D(Basis.IDENTITY, p + Vector3(-0.7, 0.26, 0.0)), Vector3(0.14, 0.52, 0.14), wood)
	_add_part(Transform3D(Basis.IDENTITY, p + Vector3(2.4, 0.9, -1.4)), Vector3(2.0, 1.8, 0.35), wood)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.78, 0.42)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.72, 0.32)
	glow_mat.emission_energy_multiplier = 3.0
	_add_part(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 2.9, 0.0)), Vector3(0.5, 0.12, 0.5), glow_mat)

	var light := OmniLight3D.new()
	light.position = p + Vector3(0.0, 2.6, 0.0)
	light.light_color = Color(1.0, 0.82, 0.6)
	light.light_energy = 2.2
	light.omni_range = 9.0
	add_child(light)

	var cash := 900 + idx * 375
	var lime := MaterialLibrary.get_neon_material(Color(0.35, 1.0, 0.62), 2.6)
	var loot := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.55, 0.42, 0.42)
	loot.mesh = lb
	loot.material_override = lime
	loot.position = p + Vector3(2.4, 1.16, -1.15)
	add_child(loot)
	var tag := Label3D.new()
	tag.text = "BEUTE  $%d" % cash
	tag.font_size = 40
	tag.pixel_size = 0.008
	tag.modulate = Color(0.5, 1.0, 0.7)
	tag.position = loot.position + Vector3(0.0, 0.7, 0.0)
	add_child(tag)
	_loots.append({"index": idx, "node": loot, "tag": tag, "pos": loot.global_position,
		"cash": cash, "xp": 25 + idx * 10, "taken": false})


func _physics_process(delta: float) -> void:
	for s in _shards:
		var d: Dictionary = s
		var n: Node3D = d["node"]
		if not is_instance_valid(n):
			continue
		var v: Vector3 = d["vel"]
		v.y -= 9.8 * delta
		n.global_position += v * delta
		n.rotate_x(delta * 4.0)
		d["vel"] = v
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0 or n.global_position.y < 0.05:
			n.queue_free()
			d["life"] = -1.0
	var alive: Array[Dictionary] = []
	for s in _shards:
		if float(s["life"]) > 0.0:
			alive.append(s)
	_shards = alive


func is_inside(pos: Vector3) -> bool:
	var lp := to_local(pos)
	return absf(lp.x) < W * 0.5 - 0.4 and absf(lp.z) < D * 0.5 - 0.4 and lp.y > -0.5 and lp.y < H + 0.3


## Naechste Interaktion (Beute hat Vorrang vor Scheibe).
func get_action(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 3.0
	for l in _loots:
		var ld: Dictionary = l
		if bool(ld["taken"]):
			continue
		var dist := pos.distance_to(ld["pos"] as Vector3)
		if dist < best_d:
			best_d = dist
			best = {"kind": "loot", "index": int(ld["index"]),
				"text": "[E] BEUTE NEHMEN ($%d)" % int(ld["cash"]), "color": Color(0.5, 1.0, 0.7)}
	for w in _windows:
		var wd: Dictionary = w
		if bool(wd["broken"]):
			continue
		var dist := pos.distance_to(wd["pos"] as Vector3)
		if dist < best_d:
			best_d = dist
			best = {"kind": "smash", "index": int(wd["index"]),
				"text": "[E] SCHEIBE EINSCHLAGEN", "color": UITheme.COL_CYAN}
	return best


func do_action(action: Dictionary) -> Dictionary:
	if action.is_empty():
		return {}
	if str(action["kind"]) == "loot":
		var l: Dictionary = _loots[int(action["index"])]
		if bool(l["taken"]):
			return {}
		l["taken"] = true
		var node: Node3D = l["node"]
		if is_instance_valid(node):
			node.visible = false
		var tag: Node3D = l["tag"]
		if is_instance_valid(tag):
			tag.visible = false
		GameState.add_reward(int(l["cash"]), int(l["xp"]))
		if event_hook.is_valid():
			event_hook.call("loot", node.global_position if is_instance_valid(node) else global_position)
		return {"text": "BEUTE GESICHERT: $%d" % int(l["cash"]), "color": Color(0.5, 1.0, 0.7)}
	if str(action["kind"]) == "smash":
		smash_window(int(action["index"]))
		return {"text": "SCHEIBE ZERBROCHEN - ZUGANG OFFEN", "color": UITheme.COL_CYAN, "smash": true}
	return {}
