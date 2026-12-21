extends SceneTree
## "Unsichtbare Hindernisse"-Audit: Fuer jede feste Kollisionsbox werden Strahlen von AUSSEN auf ihre Seitenflaechen
## geschossen. An jedem physikalischen Treffer wird geprueft, ob an derselben Stelle SICHTBARE Geometrie sitzt:
##   - sichtbar          : Dreieck der Optik liegt am Treffer und zeigt zum Betrachter (oder Multimesh-Instanz dort)
##   - NUR RUECKSEITE    : Optik liegt dort, zeigt aber vom Betrachter weg (bei Backface-Culling unsichtbar)
##   - UNSICHTBAR        : keine Optik am Treffer -> man faehrt gegen etwas, das man nicht sieht
## Aufruf:  AUDIT_OUT=/abs/datei.txt godot --path . -s _werkzeuge/audit_invisible.gd --resolution 640x360

const SETTLE_FRAMES := 45
const CELL := 8.0
const SKIP_NAMES := ["PlayerCar", "Traffic", "PlayerCharacter", "Jade", "Terrain3D", "Vegetation", "Rain", "NPC", "Society", "Camera", "CheckCam", "Laterne_", "StreetLanterns"]

var _main: Node
var _frame := 0
var _out := "/tmp/invisible_audit.txt"
var _lines: PackedStringArray = []
var _meshes: Array = []       # [MeshInstance3D, AABB, TriangleMesh|null, bool doppelseitig]
var _mm_grid := {}            # Vector2i -> Array[AABB]
var _colliders: Array = []    # [CollisionShape3D, Shape3D, StaticBody3D]


func _initialize() -> void:
	if OS.get_environment("AUDIT_OUT") != "":
		_out = OS.get_environment("AUDIT_OUT")
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _p(s: String) -> void:
	_lines.append(s)
	print("INV ", s)


func _process(_d: float) -> bool:
	if _main.get("city_builder") == null or _main.get("chase_camera") == null:
		return false
	_frame += 1
	if _frame < SETTLE_FRAMES:
		return false
	_run()
	return true


func _skipped(n: Node) -> bool:
	var nm := str(n.name)
	for s in SKIP_NAMES:
		if nm == s or nm.begins_with(s):
			return true
	return false


func _double_sided(mi: MeshInstance3D) -> bool:
	# Doppelseitig, wenn JEDE Oberflaeche ein BaseMaterial3D ohne Back-Culling ist (ShaderMaterial: unbekannt -> einseitig)
	var n := mi.mesh.get_surface_count()
	if n == 0:
		return false
	for si in range(n):
		var m: Material = mi.get_active_material(si)
		if m == null:
			return false
		if m is BaseMaterial3D:
			if (m as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_BACK:
				return false
		elif m is ShaderMaterial:
			var sh := (m as ShaderMaterial).shader
			if sh == null or not sh.code.contains("cull_disabled"):
				return false
		else:
			return false
	return true


func _collect(n: Node) -> void:
	if _skipped(n):
		return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree() and mi.mesh.get_surface_count() > 0:
			_meshes.append([mi, mi.global_transform * mi.get_aabb(), null, _double_sided(mi)])
	elif n is MultiMeshInstance3D:
		var mm := n as MultiMeshInstance3D
		if mm.multimesh != null and mm.multimesh.mesh != null and mm.is_visible_in_tree():
			var base := mm.multimesh.mesh.get_aabb()
			var cnt := mm.multimesh.visible_instance_count
			if cnt < 0:
				cnt = mm.multimesh.instance_count
			for i in range(cnt):
				var bb := mm.global_transform * mm.multimesh.get_instance_transform(i) * base
				if bb.size.x > 60.0 or bb.size.z > 60.0:
					continue
				for gx in range(int(floor(bb.position.x / CELL)), int(floor(bb.end.x / CELL)) + 1):
					for gz in range(int(floor(bb.position.z / CELL)), int(floor(bb.end.z / CELL)) + 1):
						var k := Vector2i(gx, gz)
						if not _mm_grid.has(k):
							_mm_grid[k] = []
						(_mm_grid[k] as Array).append(bb)
	elif n is CollisionShape3D:
		var cs := n as CollisionShape3D
		var par := cs.get_parent()
		if cs.shape != null and not cs.disabled and par is StaticBody3D and (cs.shape is BoxShape3D or cs.shape is CylinderShape3D):
			_colliders.append([cs, cs.shape, par])
	for c in n.get_children():
		_collect(c)


func _in_multimesh(p: Vector3) -> bool:
	for bb in (_mm_grid.get(Vector2i(int(floor(p.x / CELL)), int(floor(p.z / CELL))), []) as Array):
		if (bb as AABB).grow(0.4).has_point(p):
			return true
	return false


## 0 = unsichtbar, 1 = nur Rueckseite, 2 = sichtbar. `tag` bekommt den Namen der Optik (fuer Rueckseiten-Meldungen).
func _visibility_at(hit_pos: Vector3, from: Vector3, dir: Vector3, out_tag: Array) -> int:
	if _in_multimesh(hit_pos):
		return 2
	var best := 0
	var seg_aabb := AABB(hit_pos - Vector3.ONE * 0.45, Vector3.ONE * 0.9)
	for m in _meshes:
		var bb: AABB = m[1]
		if not bb.intersects(seg_aabb):
			continue
		if m[2] == null:
			m[2] = (m[0] as MeshInstance3D).mesh.generate_triangle_mesh()
		var tm: TriangleMesh = m[2]
		if tm == null:
			continue
		var inv: Transform3D = (m[0] as MeshInstance3D).global_transform.affine_inverse()
		# Strahl bis knapp hinter den Treffer; Treffer muss nahe am physikalischen Treffer liegen
		var lf := inv * (hit_pos - dir * 0.6)
		var ld := (inv.basis * dir).normalized()
		var r := tm.intersect_ray(lf, ld)
		if r.is_empty():
			continue
		var gp: Vector3 = (m[0] as MeshInstance3D).global_transform * (r["position"] as Vector3)
		if gp.distance_to(hit_pos) > 0.45:
			continue
		var gn: Vector3 = ((m[0] as MeshInstance3D).global_transform.basis * (r["normal"] as Vector3)).normalized()
		var front: bool = gn.dot(dir) < 0.0
		if front or m[3]:
			return 2
		best = 1
		out_tag.clear()
		out_tag.append(str((m[0] as MeshInstance3D).get_parent().name) + "/" + str((m[0] as MeshInstance3D).name))
	return best


func _key(n: Node) -> String:
	var re := RegEx.new()
	re.compile("[@0-9]+")
	var par := n.get_parent()
	var gp := par.get_parent() if par != null else null
	return "%s / %s" % [re.sub(str(gp.name), "#", true) if gp != null else "", re.sub(str(par.name), "#", true) if par != null else ""]


func _run() -> void:
	_collect(root)
	_p("Optik-Meshes: %d, Kollisionsboxen/-zylinder: %d" % [_meshes.size(), _colliders.size()])
	var space := root.get_world_3d().direct_space_state
	var groups := {}
	var total_rays := 0
	for c in _colliders:
		var cs: CollisionShape3D = c[0]
		var body: StaticBody3D = c[2]
		var xf := cs.global_transform
		var ext := Vector3.ZERO
		if c[1] is BoxShape3D:
			ext = (c[1] as BoxShape3D).size
		else:
			var cy := c[1] as CylinderShape3D
			ext = Vector3(cy.radius * 2.0, cy.height, cy.radius * 2.0)
		if ext.x > 120.0 or ext.z > 120.0 or ext.y < 0.3:
			continue
		var faces := [[Vector3(1, 0, 0), Vector3(0, 0, 1), ext.z], [Vector3(-1, 0, 0), Vector3(0, 0, 1), ext.z], [Vector3(0, 0, 1), Vector3(1, 0, 0), ext.x], [Vector3(0, 0, -1), Vector3(1, 0, 0), ext.x]]
		for f in faces:
			var nl: Vector3 = f[0]
			var tl: Vector3 = f[1]
			var flen: float = f[2]
			var off_n: float = (ext.x if absf(nl.x) > 0.5 else ext.z) * 0.5
			var nu := clampi(int(ceil(flen / 4.0)), 1, 5)
			var levels: Array = []
			var yy := -ext.y * 0.5 + 0.25
			while yy < ext.y * 0.5 - 0.05 and levels.size() < 6:
				levels.append(yy)
				yy += maxf(0.45, ext.y / 6.0)
			for ui in range(nu):
				var u := (float(ui) + 0.5) / float(nu) * flen - flen * 0.5
				for yl in levels:
					var local_pt: Vector3 = nl * off_n + tl * u + Vector3(0, yl, 0)
					var surf: Vector3 = xf * local_pt
					var out_dir: Vector3 = (xf.basis * nl).normalized()
					var from: Vector3 = surf + out_dir * 2.5
					var to: Vector3 = surf - out_dir * 0.4
					var q := PhysicsRayQueryParameters3D.create(from, to)
					var hit := space.intersect_ray(q)
					if hit.is_empty() or hit["collider"] != body:
						continue
					total_rays += 1
					var hp: Vector3 = hit["position"]
					var dir := (to - from).normalized()
					var tag: Array = []
					var vis := _visibility_at(hp, from, dir, tag)
					var key := _key(cs)
					if not groups.has(key):
						groups[key] = {"n": 0, "inv": 0, "back": 0, "ymin": 1e9, "ymax": -1e9, "ex": [], "backname": "", "bexp": []}
					var g: Dictionary = groups[key]
					g["n"] += 1
					if vis == 0:
						g["inv"] += 1
						g["ymin"] = minf(g["ymin"], hp.y)
						g["ymax"] = maxf(g["ymax"], hp.y)
						if (g["ex"] as Array).size() < 3:
							(g["ex"] as Array).append("(%.0f, %.1f, %.0f)" % [hp.x, hp.y, hp.z])
					elif vis == 1:
						g["back"] += 1
						g["backname"] = tag[0] if not tag.is_empty() else ""
						if (g["bexp"] as Array).size() < 3:
							(g["bexp"] as Array).append("(%.0f, %.1f, %.0f)" % [hp.x, hp.y, hp.z])
	_p("Geprueft: %d Strahlen von aussen" % total_rays)
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return int(groups[a]["inv"]) + int(groups[a]["back"]) > int(groups[b]["inv"]) + int(groups[b]["back"]))
	_p("")
	_p("=== Gruppen mit unsichtbaren Treffern ===")
	for k in keys:
		var g2: Dictionary = groups[k]
		if int(g2["inv"]) == 0:
			continue
		_p("UNSICHTBAR %4d von %4d (%.0f%%)  %s  Hoehe %.1f..%.1f m  z.B. %s" % [g2["inv"], g2["n"], 100.0 * float(g2["inv"]) / float(g2["n"]), k, g2["ymin"], g2["ymax"], ", ".join(g2["ex"])])
	_p("")
	_p("=== Gruppen mit sichtbarer Optik nur auf der RUECKSEITE (bei Culling unsichtbar) ===")
	for k in keys:
		var g3: Dictionary = groups[k]
		if int(g3["back"]) == 0:
			continue
		_p("NUR RUECKSEITE %4d von %4d  %s  Optik: %s  z.B. %s" % [g3["back"], g3["n"], k, g3["backname"], ", ".join(g3["bexp"])])
	var f2 := FileAccess.open(_out, FileAccess.WRITE)
	f2.store_string("\n".join(_lines) + "\n")
	f2.close()
	quit()
