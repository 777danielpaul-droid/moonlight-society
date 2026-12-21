extends SceneTree
## Kollisions-Audit der echten Hauptszene (headless moeglich):
##  A) FEHLT: sichtbare, hohe Objekte ohne jede Kollision (Mauern, Absperrungen, Laternen ...)
##  B) GEISTER: Kollisionsformen ohne sichtbares Objekt in der Naehe
##  C) Laternen mitten auf der Fahrbahn
## Aufruf:  AUDIT_OUT=/abs/datei.txt godot --headless --path . -s _werkzeuge/audit_collision.gd
## Danach bei Bedarf ein zweites Mal mit  -- --no-terrain  (Altstadt ohne Landschaftsring).

const SETTLE_FRAMES := 45
const CELL := 8.0
var MIN_H := 0.45            # niedrigere Dinge (Bordsteine, Teppiche, Markierungen) ignorieren; per AUDIT_MIN_H aenderbar
const MAX_FOOT := 70.0       # riesige Flaechen (Boden, Haenge) ignorieren
const SKIP_PATHS := ["PlayerCar", "Traffic", "PlayerCharacter", "Jade", "Terrain3D", "Vegetation", "Rain", "NPC", "Society", "Camera", "CheckCam"]

var _main: Node
var _frame := 0
var _out := "/tmp/collision_audit.txt"
var _lines: PackedStringArray = []
var _visuals: Array = []        # [AABB, Node, String]
var _grid := {}                 # Vector2i -> Array[int] (Index in _visuals)
var _colliders: Array = []      # [AABB, Node]
var _hashed := {}
var _vhash := {}                # Vector3i (2-m-Zelle) -> true: Eckpunkte grosser Meshes


func _initialize() -> void:
	if OS.get_environment("AUDIT_MIN_H") != "":
		MIN_H = float(OS.get_environment("AUDIT_MIN_H"))
	if OS.get_environment("AUDIT_OUT") != "":
		_out = OS.get_environment("AUDIT_OUT")
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _p(s: String) -> void:
	_lines.append(s)
	print("AUDIT ", s)


func _process(_d: float) -> bool:
	if _main.get("city_builder") == null or _main.get("chase_camera") == null:
		return false
	_frame += 1
	if _frame < SETTLE_FRAMES:
		return false
	_run()
	return true


func _skipped(n: Node) -> bool:
	# Nur der eigene Knotenname zaehlt (Kinder werden ohnehin nicht besucht, wenn der Vater uebersprungen wird)
	var nm := str(n.name)
	for s in SKIP_PATHS:
		if nm == s or nm.begins_with(s):
			return true
	return false


func _collect(n: Node) -> void:
	if _skipped(n):
		return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree():
			_add_visual(mi.global_transform * mi.get_aabb(), n, "mesh")
	elif n is MultiMeshInstance3D:
		var mm := n as MultiMeshInstance3D
		if mm.multimesh != null and mm.multimesh.mesh != null and mm.is_visible_in_tree():
			var base := mm.multimesh.mesh.get_aabb()
			var cnt := mm.multimesh.visible_instance_count
			if cnt < 0:
				cnt = mm.multimesh.instance_count
			for i in range(cnt):
				_add_visual(mm.global_transform * mm.multimesh.get_instance_transform(i) * base, n, "multi")
	elif n is CollisionShape3D:
		var cs := n as CollisionShape3D
		var par := cs.get_parent()
		if cs.shape != null and not cs.disabled and (par is StaticBody3D or par is AnimatableBody3D or par is DestructibleProp):
			var dm := cs.shape.get_debug_mesh()
			if dm != null:
				_colliders.append([cs.global_transform * dm.get_aabb(), cs])
	for c in n.get_children():
		_collect(c)


func _add_visual(bb: AABB, n: Node, kind: String) -> void:
	var idx := _visuals.size()
	_visuals.append([bb, n, kind])
	var x0 := int(floor(bb.position.x / CELL))
	var x1 := int(floor(bb.end.x / CELL))
	var z0 := int(floor(bb.position.z / CELL))
	var z1 := int(floor(bb.end.z / CELL))
	if (x1 - x0) > 12 or (z1 - z0) > 12:
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and not _hashed.has(n.get_instance_id()):
			_hashed[n.get_instance_id()] = true
			_hash_mesh(n as MeshInstance3D)
		return   # Riesenobjekt (Boden) nicht in den Gitterindex
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var k := Vector2i(gx, gz)
			if not _grid.has(k):
				_grid[k] = []
			(_grid[k] as Array).append(idx)


func _hash_mesh(mi: MeshInstance3D) -> void:
	for si in range(mi.mesh.get_surface_count()):
		var arr := mi.mesh.surface_get_arrays(si)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		for v in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var w := mi.global_transform * v
			_vhash[Vector3i(floori(w.x / 2.0), floori(w.y / 2.0), floori(w.z / 2.0))] = true


func _vertex_near(bb: AABB) -> bool:
	var a := Vector3i(floori(bb.position.x / 2.0), floori(bb.position.y / 2.0), floori(bb.position.z / 2.0))
	var b := Vector3i(floori(bb.end.x / 2.0), floori(bb.end.y / 2.0), floori(bb.end.z / 2.0))
	if (b.x - a.x + 1) * (b.y - a.y + 1) * (b.z - a.z + 1) > 20000:
		return true   # riesige Box: nicht pruefbar, nicht als Geist melden
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for z in range(a.z, b.z + 1):
				if _vhash.has(Vector3i(x, y, z)):
					return true
	return false


func _key(n: Node) -> String:
	# Gruppierung: Elternname ohne Zahlen/@-Anhaengsel + eigener Name ohne Zahlen
	var re := RegEx.new()
	re.compile("[@0-9]+")
	var par := n.get_parent()
	var pn := re.sub(str(par.name), "#", true) if par != null else ""
	var gp := par.get_parent() if par != null else null
	var gn := re.sub(str(gp.name), "#", true) if gp != null else ""
	return "%s / %s / %s" % [gn, pn, re.sub(str(n.name), "#", true)]


func _run() -> void:
	var city: Node3D = _main.get("city_builder")
	_p("Ring aktiv: %s" % str(TerrainRing.available()))
	var names := []
	for ch in root.get_children():
		names.append(str(ch.name))
	_p("Wurzel-Kinder: %s" % str(names))
	_p("Main-Kinder: %s" % str((_main.get_children().map(func(c): return str(c.name)))))
	for mmn in root.find_children("CountrySued*", "MultiMeshInstance3D", true, false):
		var mmi2 := mmn as MultiMeshInstance3D
		var info := "n=%d mesh=%s visible_in_tree=%s vis_count=%d" % [mmi2.multimesh.instance_count, str(mmi2.multimesh.mesh != null), str(mmi2.is_visible_in_tree()), mmi2.multimesh.visible_instance_count]
		if mmi2.multimesh.instance_count > 0:
			info += " erste Instanz bei %s, Eltern %s" % [str(mmi2.multimesh.get_instance_transform(0).origin), str(mmi2.get_parent().get_path())]
		_p("DEBUG %s: %s" % [str(mmi2.name), info])
	_collect(root)
	_p("Sichtbare Mesh-Teile (inkl. Instanzen): %d, Kollisionsformen: %d" % [_visuals.size(), _colliders.size()])

	# ---------------- B) Geister ----------------
	var ghosts := {}
	for c in _colliders:
		var bb: AABB = c[0]
		var node: Node = c[1]
		if bb.size.x > 150.0 or bb.size.z > 150.0:
			continue
		var probe := bb.grow(0.7)
		var found := false
		var x0 := int(floor(probe.position.x / CELL))
		var x1 := int(floor(probe.end.x / CELL))
		var z0 := int(floor(probe.position.z / CELL))
		var z1 := int(floor(probe.end.z / CELL))
		for gx in range(x0, x1 + 1):
			if found:
				break
			for gz in range(z0, z1 + 1):
				var lst: Array = _grid.get(Vector2i(gx, gz), [])
				for vi in lst:
					if (_visuals[vi][0] as AABB).intersects(probe):
						found = true
						break
				if found:
					break
		if not found and _vertex_near(probe):
			found = true
		if not found:
			var k := _key(node)
			if not ghosts.has(k):
				ghosts[k] = []
			(ghosts[k] as Array).append(bb)
	_p("")
	_p("=== B) GEISTER-KOLLISION (keine Optik in 0,7 m Umgebung): %d Gruppen ===" % ghosts.size())
	var gk := ghosts.keys()
	gk.sort_custom(func(a, b): return (ghosts[a] as Array).size() > (ghosts[b] as Array).size())
	for k in gk:
		var arr: Array = ghosts[k]
		var s := ""
		for i in range(mini(3, arr.size())):
			var bb2: AABB = arr[i]
			var c2 := bb2.get_center()
			s += " (%.0f,%.1f,%.0f; %.1fx%.1fx%.1f)" % [c2.x, c2.y, c2.z, bb2.size.x, bb2.size.y, bb2.size.z]
		_p("%4d x  %s  z.B.%s" % [arr.size(), k, s])
		# Diagnose: naechste sichtbare Optik zu den ersten 2 Geistern der Gruppe
		for gi in range(mini(2, arr.size())):
			var gb: AABB = arr[gi]
			var gc := gb.get_center()
			var best := 1e9
			var bestv: Array = []
			for vv in _visuals:
				var d2 := ((vv[0] as AABB).get_center() - gc).length()
				if d2 < best:
					best = d2
					bestv = vv
			if not bestv.is_empty():
				var vb: AABB = bestv[0]
				_p("      naechste Optik: %.1f m entfernt: %s/%s [%s] Mitte (%.1f,%.1f,%.1f) Groesse %.1fx%.1fx%.1f" % [
					best, str((bestv[1] as Node).get_parent().name), str((bestv[1] as Node).name), bestv[2],
					vb.get_center().x, vb.get_center().y, vb.get_center().z, vb.size.x, vb.size.y, vb.size.z])

	# ---------------- B2) Zu hohe/zu grosse Kollisionsboxen (Optik nur im unteren Teil) ----------------
	var tall := {}
	for c2 in _colliders:
		var bbt: AABB = c2[0]
		if bbt.size.y < 3.0 or bbt.size.x > 150.0 or bbt.size.z > 150.0:
			continue
		# obere Haelfte der Box: gibt es dort irgendeine sichtbare Geometrie?
		var upper := AABB(Vector3(bbt.position.x, bbt.position.y + bbt.size.y * 0.5, bbt.position.z), Vector3(bbt.size.x, bbt.size.y * 0.5, bbt.size.z)).grow(0.5)
		var vis_up := _vertex_near(upper)
		if not vis_up:
			# auch Einzel-AABBs (Baeume, Instanzen) pruefen
			var x0 := int(floor(upper.position.x / CELL))
			var x1 := int(floor(upper.end.x / CELL))
			var z0 := int(floor(upper.position.z / CELL))
			var z1 := int(floor(upper.end.z / CELL))
			for gx in range(x0, x1 + 1):
				if vis_up:
					break
				for gz in range(z0, z1 + 1):
					for vi in (_grid.get(Vector2i(gx, gz), []) as Array):
						if (_visuals[vi][0] as AABB).intersects(upper):
							vis_up = true
							break
					if vis_up:
						break
		if not vis_up:
			var kk := _key(c2[1])
			if not tall.has(kk):
				tall[kk] = []
			(tall[kk] as Array).append(bbt)
	_p("")
	_p("=== B2) UNSICHTBARE HOHE KOLLISIONSWAENDE (obere Haelfte der Box ohne Optik): %d Gruppen ===" % tall.size())
	for k4 in tall.keys():
		var arr4: Array = tall[k4]
		var s4 := ""
		for i in range(mini(3, arr4.size())):
			var b5: AABB = arr4[i]
			var c5 := b5.get_center()
			s4 += " (%.0f,%.1f,%.0f; %.1fx%.1fx%.1f)" % [c5.x, c5.y, c5.z, b5.size.x, b5.size.y, b5.size.z]
		_p("%4d x  %s  z.B.%s" % [arr4.size(), k4, s4])

	# ---------------- A) Fehlende Kollision ----------------
	var space := root.get_world_3d().direct_space_state
	var missing := {}
	var tested := 0
	for v in _visuals:
		var bb3: AABB = v[0]
		var n3: Node = v[1]
		if bb3.size.y < MIN_H or bb3.size.x > MAX_FOOT or bb3.size.z > MAX_FOOT:
			continue
		if bb3.size.x < 0.05 or bb3.size.z < 0.05:
			continue
		if bb3.position.y < -2.0 or bb3.position.y > 3.0:
			continue   # nur Dinge, die auf dem Boden stehen
		tested += 1
		var lift := minf(0.30, bb3.size.y * 0.35)
		var h := maxf(bb3.size.y - lift - 0.05, 0.05)
		var shp := BoxShape3D.new()
		shp.size = Vector3(maxf(bb3.size.x * 0.8, 0.04), h, maxf(bb3.size.z * 0.8, 0.04))
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shp
		q.transform = Transform3D(Basis.IDENTITY, Vector3(bb3.get_center().x, bb3.position.y + lift + h * 0.5, bb3.get_center().z))
		q.collision_mask = 0xFFFFFFFF
		var hits := space.intersect_shape(q, 1)
		if hits.is_empty():
			var k2 := _key(n3)
			if not missing.has(k2):
				missing[k2] = []
			(missing[k2] as Array).append(bb3)
	_p("")
	_p("=== A) OPTIK OHNE KOLLISION (>= %.2f m hoch, %d geprueft): %d Gruppen ===" % [MIN_H, tested, missing.size()])
	var mk := missing.keys()
	mk.sort_custom(func(a, b): return (missing[a] as Array).size() > (missing[b] as Array).size())
	for k in mk:
		var arr2: Array = missing[k]
		var s2 := ""
		for i in range(mini(3, arr2.size())):
			var b4: AABB = arr2[i]
			var c4 := b4.get_center()
			s2 += " (%.0f,%.1f,%.0f; %.1fx%.1fx%.1f)" % [c4.x, c4.y, c4.z, b4.size.x, b4.size.y, b4.size.z]
		_p("%4d x  %s  z.B.%s" % [arr2.size(), k, s2])

	# ---------------- D) Zusammengefasste Meshes: senkrechte Flaechen ohne Kollision ----------------
	_p("")
	_p("=== D) ZUSAMMENGEFASSTE MESHES: Anteil senkrechter Flaechen (0,45-6 m ueber Boden) MIT Kollision ===")
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	var drows: Array = []
	for v2 in _visuals:
		if v2[2] != "mesh":
			continue
		var mi2 := v2[1] as MeshInstance3D
		var bbm: AABB = v2[0]
		if bbm.size.x < 20.0 and bbm.size.z < 20.0:
			continue   # kleine Einzelteile deckt Teil A ab
		var tot := 0
		var cov := 0
		var rayc := 0
		var xmin := 1e9
		var xmax := -1e9
		var stride := 1
		for si in range(mi2.mesh.get_surface_count()):
			var arr := mi2.mesh.surface_get_arrays(si)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ids = arr[Mesh.ARRAY_INDEX]
			var ntri: int = (ids.size() if ids != null else vs.size()) / 3
			stride = maxi(1, ntri / 250)
			var t := 0
			while t < ntri:
				var a: Vector3
				var b: Vector3
				var c: Vector3
				if ids != null and ids.size() > 0:
					a = vs[ids[t * 3]]
					b = vs[ids[t * 3 + 1]]
					c = vs[ids[t * 3 + 2]]
				else:
					a = vs[t * 3]
					b = vs[t * 3 + 1]
					c = vs[t * 3 + 2]
				t += stride
				var nrm := (b - a).cross(c - a)
				var area := nrm.length() * 0.5
				if area < 0.25:
					continue
				nrm = nrm.normalized()
				if absf(nrm.y) > 0.3:
					continue
				var ctr := mi2.global_transform * ((a + b + c) / 3.0)
				if ctr.y < 0.45 or ctr.y > 6.0:
					continue
				tot += 1
				var wn := (mi2.global_transform.basis * nrm).normalized()
				var q2 := PhysicsShapeQueryParameters3D.new()
				q2.shape = sph
				q2.transform = Transform3D(Basis.IDENTITY, ctr)
				if not space.intersect_shape(q2, 1).is_empty():
					cov += 1
				# Strahl von aussen (Godot-Windung: berechnete Normale zeigt nach innen -> aussen = -wn)
				var rq := PhysicsRayQueryParameters3D.create(ctr - wn * 0.6, ctr + wn * 0.4)
				if not space.intersect_ray(rq).is_empty():
					rayc += 1
				xmin = minf(xmin, ctr.x)
				xmax = maxf(xmax, ctr.x)
		if tot >= 5:
			drows.append([float(rayc) / float(tot), mi2, tot, cov, rayc])
	drows.sort_custom(func(a, b): return a[0] < b[0])
	for r in drows:
		var m3: MeshInstance3D = r[1]
		var ab: AABB = m3.global_transform * m3.get_aabb()
		_p("von aussen %3.0f %%  (Strahl %d / Kugel %d von %d)  %s  [%s] Mitte (%.0f,%.0f) Groesse %.0fx%.0f" % [
			float(r[0]) * 100.0, r[4], r[3], r[2], str(m3.get_parent().name) + "/" + str(m3.name), m3.get_class(),
			ab.get_center().x, ab.get_center().z, ab.size.x, ab.size.z])

	# ---------------- C) Laternen auf der Fahrbahn ----------------
	_p("")
	var lanterns: Array = city.get("_lantern_transforms")
	var segs: Array = city.get("road_segments")
	var on_road := 0
	for xf in lanterns:
		var p2 := Vector2((xf as Transform3D).origin.x, (xf as Transform3D).origin.z)
		for seg in segs:
			var hw: float = float(seg["width"]) * 0.5
			if city.call("_point_to_segment_dist", p2, seg["start"], seg["end"]) < hw:
				on_road += 1
				_p("C) Laterne AUF Fahrbahn bei (%.1f, %.1f), Strasse breit %.1f m" % [p2.x, p2.y, float(seg["width"])])
				break
	_p("=== C) Laternen gesamt: %d, davon auf der Fahrbahn: %d ===" % [lanterns.size(), on_road])

	var f := FileAccess.open(_out, FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	quit()
