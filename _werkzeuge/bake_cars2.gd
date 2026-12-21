extends SceneTree
## Bereitet die Autos aus assets/models/cars_realistic/newcars2/ fuer das Spiel auf:
##  - Auto in Spielkoordinaten: Meter, Nase -Z, Reifen auf y=0, Radstand-Mitte im Ursprung
##  - Karosserie ohne Raeder -> res://assets/models/cars_baked/<id>_body.scn (Meta: hubs, radius ...)
##  - 4 Raeder [FL, FR, RL, RR] um die Nabe zentriert, reduziert -> <id>_wheel_<0..3>.res
##    (Surfaces "tire" / "rim" / "other")
##   godot --headless --path . -s _werkzeuge/bake_cars2.gd           (ONLY=<id> fuer ein Auto)
##   PREVIEW=1 godot --path . -s _werkzeuge/bake_cars2.gd --resolution 640x640   (Material-Farbblatt eines Rads)

const SRC := "res://assets/models/cars_realistic/newcars2/"
const OUT := "res://assets/models/cars_baked/"
const BUDGET := {"tire": 9000, "rim": 30000, "other": 9000}

# scale: GLB -> Meter, yaw: Drehung (PI wenn die Nase nach +Z zeigt),
# wheel: Pfad-Teilstrings der Rad-Meshes, drop: Pfad-Teilstrings die entfernt werden,
# tire/rim: Material-Teilstrings (klein) fuer die Radklassen, alles andere = "other"
const CARS := {
	"subaru_wrx_sti": {
		"glb": "2012_varis_subaru_impreza_wrx_sti_grb_ver..glb", "scale": 100.0, "yaw": PI,
		"wheel": ["Wheel1A_3D_00/"], "drop": [],
		"tire": ["3dwheel3a_material1"], "rim": ["rim_c"],
	},
	"huracan_falcon": {
		"glb": "huracan_falcontm.glb", "scale": 1.0, "yaw": 0.0,
		"wheel": ["Plane_003_4/", "Plane_001_5/"], "drop": [],
		"tire": ["pneu", "pzeo"], "rim": ["material.013"],
	},
	"brabus_g700": {
		"glb": "mercedes-benz_amg_brabus_g700__the_obsidian.glb", "scale": 0.69, "yaw": PI,
		"wheel": ["RootNode_001_448/", "RootNode_003_466/", "RootNode_004_473/", "RootNode_005_480/", "Tire_001_462", "Tire_002_469", "Tire_003_476", "Tire_004_461"], "drop": [],
		"tire": ["tire_shader"], "rim": ["monoblock_m_black", "monoblock_m_silver"],
	},
	"urus_absolut": {
		"glb": "urus_absoluttm.glb", "scale": 1.0, "yaw": PI,
		"wheel": ["<Wheel_001/", "<Wheel_002/"], "drop": ["<Wheel_006/"],
		"tire": ["material.072"], "rim": ["material"],
	},
}

var _legend: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var only := OS.get_environment("ONLY")
	for id in CARS.keys():
		if only != "" and only != id:
			continue
		await _bake(id, CARS[id])
	quit()


func _rel(node: Node3D, anc: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != anc:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _matches(path: String, parts: Array) -> bool:
	for p in parts:
		if str(p) in path:
			return true
	return false


func _cls_of(matkey: String, cfg: Dictionary) -> String:
	for t in cfg["tire"]:
		if str(t) in matkey:
			return "tire"
	for r in cfg["rim"]:
		if str(r) in matkey:
			return "rim"
	return "other"


func _bake(id: String, cfg: Dictionary) -> void:
	var ps := load(SRC + str(cfg["glb"])) as PackedScene
	if ps == null:
		print("FEHLER laden: ", id)
		return
	var model := ps.instantiate() as Node3D
	root.add_child(model)
	var rs := Transform3D(Basis(Vector3.UP, float(cfg["yaw"])) * Basis.from_scale(Vector3.ONE * float(cfg["scale"])), Vector3.ZERO)

	# 1) Rad-Meshes einsammeln, in Spielkoordinaten (noch ohne Verschiebung) umrechnen
	var recs: Array = []
	var wheel_nodes: Array[MeshInstance3D] = []
	var drop_nodes: Array[MeshInstance3D] = []
	var wmin := Vector3(INF, INF, INF)
	var wmax := Vector3(-INF, -INF, -INF)
	var ground := INF
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var path := str(model.get_path_to(mi))
		if _matches(path, cfg["drop"]):
			drop_nodes.append(mi)
			continue
		if not _matches(path, cfg["wheel"]):
			continue
		wheel_nodes.append(mi)
		var xf := rs * _rel(mi, model.get_parent())
		for s in range(mi.mesh.get_surface_count()):
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var a := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ns = a[Mesh.ARRAY_NORMAL]
			var ix = a[Mesh.ARRAY_INDEX]
			var mat := mi.mesh.surface_get_material(s)
			var key := mat.resource_name.to_lower() if mat else ""
			var cls := _cls_of(key, cfg)
			var gv := PackedVector3Array()
			gv.resize(vs.size())
			var gn := PackedVector3Array()
			gn.resize(vs.size())
			for i in range(vs.size()):
				var p := xf * vs[i]
				gv[i] = p
				gn[i] = (xf.basis * (ns[i] as Vector3)).normalized() if ns != null else Vector3.UP
				wmin = wmin.min(p)
				wmax = wmax.max(p)
				if cls == "tire":
					ground = minf(ground, p.y)
			recs.append({"v": gv, "n": gn, "i": ix, "key": key})
	if recs.is_empty():
		print("FEHLER: keine Rad-Meshes gefunden: ", id)
		return
	var cx := (wmin.x + wmax.x) * 0.5
	var cz := (wmin.z + wmax.z) * 0.5
	if ground == INF:
		ground = wmin.y
	var offset := Vector3(-cx, -ground, -cz)
	print("== ", id, " Radsatz-AABB min=", wmin, " max=", wmax, " Boden y=", ground)

	# 2) Dreiecke in 4 Quadranten [FL, FR, RL, RR] und nach Material sortieren
	var buckets: Array = [{}, {}, {}, {}]
	for r in recs:
		var gv: PackedVector3Array = r["v"]
		var gn: PackedVector3Array = r["n"]
		var ix = r["i"]
		var indexed: bool = ix != null and ix.size() > 0
		var ntri: int = (ix.size() if indexed else gv.size()) / 3
		var qi0 := PackedInt32Array()
		var qi1 := PackedInt32Array()
		var qi2 := PackedInt32Array()
		var qi3 := PackedInt32Array()
		for t in range(ntri):
			var i0: int = ix[t * 3] if indexed else t * 3
			var i1: int = ix[t * 3 + 1] if indexed else t * 3 + 1
			var i2: int = ix[t * 3 + 2] if indexed else t * 3 + 2
			var c := (gv[i0] + gv[i1] + gv[i2]) / 3.0
			var q := (1 if c.x > cx else 0) + (2 if c.z > cz else 0)
			match q:
				0:
					qi0.append(i0)
					qi0.append(i1)
					qi0.append(i2)
				1:
					qi1.append(i0)
					qi1.append(i1)
					qi1.append(i2)
				2:
					qi2.append(i0)
					qi2.append(i1)
					qi2.append(i2)
				_:
					qi3.append(i0)
					qi3.append(i1)
					qi3.append(i2)
		var lists: Array = [qi0, qi1, qi2, qi3]
		for q in range(4):
			var li: PackedInt32Array = lists[q]
			if li.is_empty():
				continue
			var vv := PackedVector3Array()
			vv.resize(li.size())
			var nn := PackedVector3Array()
			nn.resize(li.size())
			for j in range(li.size()):
				vv[j] = gv[li[j]]
				nn[j] = gn[li[j]]
			var bk: Dictionary = buckets[q]
			if not bk.has(r["key"]):
				bk[r["key"]] = {"vs": [], "ns": []}
			(bk[r["key"]]["vs"] as Array).append(vv)
			(bk[r["key"]]["ns"] as Array).append(nn)
	recs.clear()

	if OS.get_environment("PREVIEW") != "":
		await _preview_wheel(id, buckets[0], cfg)
		model.queue_free()
		return

	# 3) Pro Rad: Nabe/Radius messen, auf Nabe zentrieren, reduzieren, speichern
	var hubs: Array = []
	var radii: Array = []
	var widths: Array = []
	for q in range(4):
		var bk: Dictionary = buckets[q]
		var tmin := Vector3(INF, INF, INF)
		var tmax := Vector3(-INF, -INF, -INF)
		var cat_v := {}
		var cat_n := {}
		for key in bk.keys():
			cat_v[key] = _cat(bk[key]["vs"])
			cat_n[key] = _cat(bk[key]["ns"])
			if _cls_of(str(key), cfg) != "tire":
				continue
			for p in (cat_v[key] as PackedVector3Array):
				tmin = tmin.min(p)
				tmax = tmax.max(p)
		if tmin.x == INF:
			print("FEHLER: Rad ", q, " ohne Reifen-Klasse")
			continue
		var hub := (tmin + tmax) * 0.5
		hubs.append(hub + offset)
		radii.append(maxf(tmax.y - tmin.y, tmax.z - tmin.z) * 0.5)
		widths.append(tmax.x - tmin.x)
		var tv := PackedVector3Array()
		var tn := PackedVector3Array()
		var rv := PackedVector3Array()
		var rn := PackedVector3Array()
		var ov := PackedVector3Array()
		var on := PackedVector3Array()
		for key in bk.keys():
			var vv: PackedVector3Array = cat_v[key]
			var nn: PackedVector3Array = cat_n[key]
			for i in range(vv.size()):
				vv[i] = vv[i] - hub
			match _cls_of(str(key), cfg):
				"tire":
					tv.append_array(vv)
					tn.append_array(nn)
				"rim":
					rv.append_array(vv)
					rn.append_array(nn)
				_:
					ov.append_array(vv)
					on.append_array(nn)
		var parts := {"tire": [tv, tn], "rim": [rv, rn], "other": [ov, on]}
		var mesh := ArrayMesh.new()
		var info := ""
		for cls in ["tire", "rim", "other"]:
			var pv: PackedVector3Array = parts[cls][0]
			if pv.is_empty():
				continue
			var red := _reduce(pv, parts[cls][1], int(BUDGET[cls]))
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = red[0]
			arr[Mesh.ARRAY_NORMAL] = red[1]
			arr[Mesh.ARRAY_INDEX] = red[2]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_name(mesh.get_surface_count() - 1, cls)
			info += " %s %d->%d" % [cls, pv.size() / 3, (red[2] as PackedInt32Array).size() / 3]
		var err := ResourceSaver.save(mesh, OUT + id + "_wheel_%d.res" % q)
		print("  Rad %d nabe=%s r=%.3f b=%.3f%s (err=%d)" % [q, str(hubs[hubs.size() - 1].snapped(Vector3.ONE * 0.001)), radii[radii.size() - 1], widths[widths.size() - 1], info, err])
	buckets.clear()

	# 4) Karosserie ohne Raeder speichern
	for mi in wheel_nodes:
		if is_instance_valid(mi) and mi.get_parent():
			mi.get_parent().remove_child(mi)
			mi.free()
	for mi in drop_nodes:
		if is_instance_valid(mi) and mi.get_parent():
			mi.get_parent().remove_child(mi)
			mi.free()
	var body := Node3D.new()
	body.name = "Body"
	body.transform = Transform3D(rs.basis, offset)
	model.get_parent().remove_child(model)
	body.add_child(model)
	_set_owner(body, body)
	var bb := AABB()
	var first := true
	var mats := {}
	var tris := 0
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var box: AABB = body.transform * _rel(mi, body) * mi.get_aabb()
		bb = box if first else bb.merge(box)
		first = false
		for s in range(mi.mesh.get_surface_count()):
			var a := mi.mesh.surface_get_arrays(s)
			var ind = a[Mesh.ARRAY_INDEX]
			var t: int = (ind.size() if ind != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			tris += t
			var mat := mi.mesh.surface_get_material(s)
			var k := mat.resource_name if mat else "-"
			mats[k] = int(mats.get(k, 0)) + t
	body.set_meta("hubs", hubs)
	body.set_meta("radius", float(radii[0]) if radii.size() > 0 else 0.35)
	body.set_meta("tire_width", float(widths[0]) if widths.size() > 0 else 0.25)
	body.set_meta("bounds_min", bb.position)
	body.set_meta("bounds_max", bb.end)
	var out_ps := PackedScene.new()
	out_ps.pack(body)
	var e2 := ResourceSaver.save(out_ps, OUT + id + "_body.scn")
	print("  Karosserie: %d Dreiecke, AABB min=%s max=%s (err=%d)" % [tris, str(bb.position.snapped(Vector3.ONE * 0.001)), str(bb.end.snapped(Vector3.ONE * 0.001)), e2])
	var mk := mats.keys()
	mk.sort_custom(func(a, b): return mats[a] > mats[b])
	print("  Materialien: ", ", ".join(PackedStringArray(mk.slice(0, 30).map(func(k): return "%s(%d)" % [k, mats[k]]))))
	body.queue_free()


func _set_owner(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_set_owner(c, owner_node)


func _reduce(v: PackedVector3Array, n: PackedVector3Array, budget: int) -> Array:
	var count := v.size()
	var idx := PackedInt32Array()
	idx.resize(count)
	for i in range(count):
		idx[i] = i
	if count / 3 <= budget:
		return [v, n, idx]
	var im := ImporterMesh.new()
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = idx
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(25.0, 60.0, [])
	var lods := im.get_surface_lod_count(0)
	var best := -1
	var best_size := -1
	var smallest := -1
	var smallest_size := 1 << 30
	for l in range(lods):
		var sz := im.get_surface_lod_indices(0, l).size() / 3
		if sz <= budget and sz > best_size:
			best = l
			best_size = sz
		if sz > 0 and sz < smallest_size:
			smallest = l
			smallest_size = sz
	if best < 0:
		best = smallest
	if best < 0:
		return [v, n, idx]
	var li := im.get_surface_lod_indices(0, best)
	var arrs := im.get_surface_arrays(0)
	var sv: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] if arrs[Mesh.ARRAY_NORMAL] != null else n
	var remap := PackedInt32Array()
	remap.resize(sv.size())
	remap.fill(-1)
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var ni := PackedInt32Array()
	ni.resize(li.size())
	for j in range(li.size()):
		var o := li[j]
		var m := remap[o]
		if m < 0:
			m = nv.size()
			remap[o] = m
			nv.append(sv[o])
			nn.append(sn[o])
		ni[j] = m
	return [nv, nn, ni]


func _preview_wheel(id: String, bk: Dictionary, cfg: Dictionary) -> void:
	var palette: Array[Color] = [Color(1, 0.1, 0.1), Color(0.1, 0.9, 0.1), Color(0.2, 0.3, 1), Color(1, 0.9, 0.1), Color(1, 0.2, 1), Color(0.1, 0.9, 1), Color(1, 0.55, 0.05), Color(0.6, 0.2, 0.9), Color(1, 1, 1), Color(0.45, 0.45, 0.45), Color(0.55, 0.3, 0.1), Color(1, 0.6, 0.7), Color(0.6, 1, 0.2), Color(0.1, 0.5, 0.5)]
	var names := ["rot", "gruen", "blau", "gelb", "magenta", "cyan", "orange", "lila", "weiss", "grau", "braun", "rosa", "lime", "petrol"]
	var tile := 420
	var views: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(1, 0.5, 0.8)]
	var vp := SubViewport.new()
	vp.size = Vector2i(tile, tile)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.17, 0.2)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	e.ambient_light_energy = 0.9
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	vp.add_child(sun)
	var holder := Node3D.new()
	vp.add_child(holder)
	var box := AABB()
	var first := true
	var i := 0
	var legend: Array[String] = []
	for key in bk.keys():
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		var pvv := _cat(bk[key]["vs"])
		arr[Mesh.ARRAY_VERTEX] = pvv
		arr[Mesh.ARRAY_NORMAL] = _cat(bk[key]["ns"])
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = palette[i % palette.size()]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		holder.add_child(mi)
		box = m.get_aabb() if first else box.merge(m.get_aabb())
		first = false
		legend.append("%s=%s(%d Dreiecke, Klasse %s)" % [names[i % names.size()], key, pvv.size() / 3, _cls_of(str(key), cfg)])
		i += 1
	var ext := maxf(box.size.x, maxf(box.size.y, box.size.z))
	holder.scale = Vector3.ONE / ext
	holder.position = -box.get_center() / ext
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.15
	cam.near = 0.01
	cam.far = 20.0
	vp.add_child(cam)
	cam.current = true
	var sheet := Image.create_empty(tile * views.size(), tile, false, Image.FORMAT_RGBA8)
	for v in range(views.size()):
		cam.position = views[v].normalized() * 4.0
		cam.look_at(Vector3.ZERO, Vector3.UP)
		for k in range(4):
			await process_frame
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(0, 0, tile, tile), Vector2i(v * tile, 0))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_werkzeuge/preview_cars2/"))
	var out := ProjectSettings.globalize_path("res://_werkzeuge/preview_cars2/%s_wheel.png" % id)
	sheet.save_png(out)
	print("OK ", out)
	for l in legend:
		print("  ", l)
	vp.queue_free()


func _cat(parts: Array) -> PackedVector3Array:
	var res := PackedVector3Array()
	for p in parts:
		res.append_array(p as PackedVector3Array)
	return res
