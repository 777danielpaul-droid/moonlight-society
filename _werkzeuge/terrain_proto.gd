extends SceneTree
## Terrain3D-Prototyp (nur Werkzeug, aendert das Spiel nicht).
## Baut einen 512x512-m-Ausschnitt WEST der Altstadt (x -512..0, z -256..256) mit:
##  - Sperrzonen-Maske aus _werkzeuge/roads_now.json (Strassen, Plaetze, Gebaeude, Reserve-Kreise):
##    dort bleibt die Hoehe exakt 0, danach steigen Huegel weich an
##  - 4 CC0-Bodentexturen (Poly Haven) mit Hang-/Wald-/Rand-Blending
##  - Baeumen als MultiMesh (pine_1.glb), in 64-m-Zellen mit Sichtweitenlimit
## Aufruf (mit Fenster):
##   TERRAIN_OUT=/pfad/ordner godot --path . -s _werkzeuge/terrain_proto.gd --resolution 1600x900

const PATCH_X0 := -512.0
const PATCH_Z0 := -256.0
const SIZE := 512
const TEX := "res://assets/textures/terrain/"
const KEEP_FLAT := 18.0     # m Abstand zu Strassen/Gebaeuden, in dem die Hoehe exakt 0 bleibt
const KEEP_BLEND := 130.0   # m Abstand, ab dem das Gelaende volle Hoehe hat
const MAX_H := 60.0

var _out := ""
var _frame := 0
var _shots: Array[Dictionary] = []
var _cam: Camera3D
var _terrain: Terrain3D
var _log: PackedStringArray = []
var _mask := PackedFloat32Array() # Distanz in m pro 2-m-Zelle
var _items: Array = []
var _perf_done := false
var _perf_frames := 0
var _perf_t0 := 0


func _initialize() -> void:
	_out = OS.get_environment("TERRAIN_OUT")
	if _out == "":
		_out = "/tmp"
	_start()


func _start() -> void:
	# Terrain3D initialisiert Material/Daten erst, wenn der Baum laeuft -> einen Frame warten
	await process_frame
	var t0 := Time.get_ticks_msec()
	_build_environment()
	_load_items()
	_build_mask()
	_log.append("Maske: %d ms" % (Time.get_ticks_msec() - t0))
	t0 = Time.get_ticks_msec()
	_build_terrain()
	_log.append("Terrain: %d ms" % (Time.get_ticks_msec() - t0))
	t0 = Time.get_ticks_msec()
	_build_markers()
	_build_trees()
	_log.append("Marker+Baeume: %d ms" % (Time.get_ticks_msec() - t0))
	_verify()

	_cam = Camera3D.new()
	_cam.fov = 65.0
	_cam.far = 3000.0
	root.add_child(_cam)
	_terrain.set_camera(_cam)
	var dd: Terrain3DData = _terrain.data
	var gp := Vector3(-300.0, 0.0, -10.0)
	gp.y = dd.get_height(gp) + 2.2
	var gl := Vector3(-440.0, 0.0, -10.0)
	gl.y = dd.get_height(gl) + 12.0
	var hp := Vector3(-250.0, 0.0, 60.0)
	hp.y = dd.get_height(hp) + 4.0
	_shots = [
		{"name": "overview", "pos": Vector3(-150.0, 190.0, 330.0), "look": Vector3(-260.0, 10.0, -40.0)},
		{"name": "west_hills", "pos": hp + Vector3(0, 40, 0), "look": Vector3(-470.0, 30.0, -20.0)},
		{"name": "edge_close", "pos": Vector3(-210.0, 6.0, 150.0), "look": Vector3(-300.0, 12.0, 215.0)},
		{"name": "ground", "pos": gp, "look": gl},
		{"name": "top", "pos": Vector3(-256.0, 640.0, 0.5), "look": Vector3(-256.0, 0.0, 0.0)},
	]


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.45, 0.80)
	sky_mat.sky_horizon_color = Color(0.70, 0.78, 0.88)
	sky_mat.ground_horizon_color = Color(0.62, 0.66, 0.70)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.86)
	env.fog_density = 0.0009
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -50.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 500.0
	root.add_child(sun)


# ---------------------------------------------------------------- Maske --
func _load_items() -> void:
	var f := FileAccess.open("res://_werkzeuge/roads_now.json", FileAccess.READ)
	if f == null:
		push_error("roads_now.json fehlt (mit _werkzeuge/dump_roads.gd erzeugen)")
		return
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	var x0 := PATCH_X0 - 250.0
	var x1 := PATCH_X0 + SIZE + 250.0
	var z0 := PATCH_Z0 - 250.0
	var z1 := PATCH_Z0 + SIZE + 250.0
	# Item: [typ, ax, az, bx, bz, radius]  (typ 0 = Kapsel/Segment, 1 = Kreis)
	for s in d["segments"]:
		var ax: float = s[0]
		var az: float = s[1]
		var bx: float = s[2]
		var bz: float = s[3]
		if maxf(ax, bx) < x0 or minf(ax, bx) > x1 or maxf(az, bz) < z0 or minf(az, bz) > z1:
			continue
		_items.append([0, ax, az, bx, bz, float(s[4]) * 0.5 + 4.0])
	for p in d["plazas"]:
		_add_circle(p[0], p[1], float(p[2]) + 14.0, x0, x1, z0, z1)
	for c in d["circles"]:
		_add_circle(c[0], c[1], float(c[2]) + 4.0, x0, x1, z0, z1)
	for b in d["buildings"]:
		_add_circle(b[0], b[1], maxf(float(b[2]), float(b[3])) + 4.0, x0, x1, z0, z1)
	for m in d["misc"]:
		_add_circle(m[0], m[1], 16.0, x0, x1, z0, z1)
	_log.append("Sperrzonen-Objekte im Ausschnitt: %d" % _items.size())


func _add_circle(x: float, z: float, r: float, x0: float, x1: float, z0: float, z1: float) -> void:
	if x < x0 or x > x1 or z < z0 or z > z1:
		return
	_items.append([1, x, z, x, z, r])


func _build_mask() -> void:
	# Distanz (in m) jeder 2-m-Zelle zur naechsten belegten Zelle (Chamfer-Distanztransformation)
	var cs := 2.0
	var n := SIZE / 2
	var inf := 1.0e9
	_mask.resize(n * n)
	_mask.fill(inf)
	for it in _items:
		var ax: float = it[1]
		var az: float = it[2]
		var bx: float = it[3]
		var bz: float = it[4]
		var r: float = it[5]
		var minx := minf(ax, bx) - r
		var maxx := maxf(ax, bx) + r
		var minz := minf(az, bz) - r
		var maxz := maxf(az, bz) + r
		var cx0 := maxi(0, int(floor((minx - PATCH_X0) / cs)))
		var cx1 := mini(n - 1, int(ceil((maxx - PATCH_X0) / cs)))
		var cz0 := maxi(0, int(floor((minz - PATCH_Z0) / cs)))
		var cz1 := mini(n - 1, int(ceil((maxz - PATCH_Z0) / cs)))
		if cx1 < cx0 or cz1 < cz0:
			continue
		var ab := Vector2(bx - ax, bz - az)
		var l2 := ab.length_squared()
		for cz in range(cz0, cz1 + 1):
			for cx in range(cx0, cx1 + 1):
				var px := PATCH_X0 + (cx + 0.5) * cs
				var pz := PATCH_Z0 + (cz + 0.5) * cs
				var tt := 0.0
				if l2 > 0.0001:
					tt = clampf(((px - ax) * ab.x + (pz - az) * ab.y) / l2, 0.0, 1.0)
				var dx := px - (ax + ab.x * tt)
				var dz := pz - (az + ab.y * tt)
				if dx * dx + dz * dz <= r * r:
					_mask[cz * n + cx] = 0.0
	# Zwei Durchlaeufe Chamfer 3-4 (in Zellen, dann mal 2 m)
	var a := 1.0
	var b := 1.41421
	for z in range(n):
		for x in range(n):
			var i := z * n + x
			var v := _mask[i]
			if x > 0:
				v = minf(v, _mask[i - 1] + a)
			if z > 0:
				v = minf(v, _mask[i - n] + a)
				if x > 0:
					v = minf(v, _mask[i - n - 1] + b)
				if x < n - 1:
					v = minf(v, _mask[i - n + 1] + b)
			_mask[i] = v
	for z in range(n - 1, -1, -1):
		for x in range(n - 1, -1, -1):
			var i2 := z * n + x
			var v2 := _mask[i2]
			if x < n - 1:
				v2 = minf(v2, _mask[i2 + 1] + a)
			if z < n - 1:
				v2 = minf(v2, _mask[i2 + n] + a)
				if x < n - 1:
					v2 = minf(v2, _mask[i2 + n + 1] + b)
				if x > 0:
					v2 = minf(v2, _mask[i2 + n - 1] + b)
			_mask[i2] = v2
	for i3 in range(n * n):
		_mask[i3] = minf(_mask[i3] * cs, 400.0)


func _mask_dist(x: float, z: float) -> float:
	var n := SIZE / 2
	var fx := clampf((x - PATCH_X0) / 2.0 - 0.5, 0.0, n - 1.001)
	var fz := clampf((z - PATCH_Z0) / 2.0 - 0.5, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var d00 := _mask[iz * n + ix]
	var d10 := _mask[iz * n + ix + 1]
	var d01 := _mask[(iz + 1) * n + ix]
	var d11 := _mask[(iz + 1) * n + ix + 1]
	return lerpf(lerpf(d00, d10, tx), lerpf(d01, d11, tx), tz)


func _height_factor(dist: float) -> float:
	return smoothstep(KEEP_FLAT, KEEP_BLEND, dist)


# -------------------------------------------------------------- Terrain --
func _build_terrain() -> void:
	var hills := FastNoiseLite.new()
	hills.seed = 4711
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	hills.fractal_octaves = 4
	hills.frequency = 0.0045
	var roll := FastNoiseLite.new()
	roll.seed = 99
	roll.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	roll.frequency = 0.014
	roll.fractal_octaves = 3
	var detail := FastNoiseLite.new()
	detail.seed = 7
	detail.frequency = 0.06
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH

	var hm := Image.create(SIZE, SIZE, false, Image.FORMAT_RF)
	var hts := PackedFloat32Array()
	hts.resize(SIZE * SIZE)
	for pz in range(SIZE):
		for px in range(SIZE):
			var wx := PATCH_X0 + px
			var wz := PATCH_Z0 + pz
			var k := _height_factor(_mask_dist(wx, wz))
			var h := 0.0
			if k > 0.0:
				var big := hills.get_noise_2d(wx, wz) * 0.5 + 0.5
				h = (big * big * MAX_H * 1.15 + roll.get_noise_2d(wx, wz) * 5.0 + detail.get_noise_2d(wx, wz) * 1.2) * k
				h = maxf(h, 0.0) if k < 0.999 else h
			hts[pz * SIZE + px] = h
			hm.set_pixel(px, pz, Color(h, 0, 0, 1))

	_terrain = Terrain3D.new()
	_terrain.name = "Terrain3D"
	root.add_child(_terrain, true)
	_terrain.free_editor_textures = false
	# Material und Assets legt Terrain3D beim Einhaengen selbst an (wie in der offiziellen Code-Demo)
	var assets: Terrain3DAssets = _terrain.assets
	var tex_names := ["grass", "forest_floor", "rock", "gravel"]
	var uvs := [0.07, 0.08, 0.05, 0.09]
	for i in range(tex_names.size()):
		var ta := Terrain3DTextureAsset.new()
		ta.name = tex_names[i]
		ta.albedo_texture = load(TEX + tex_names[i] + "_alb_ht.png")
		ta.normal_texture = load(TEX + tex_names[i] + "_nrm_rgh.png")
		ta.uv_scale = uvs[i]
		assets.set_texture_asset(i, ta)

	var data: Terrain3DData = _terrain.data
	data.import_images([hm, null, null], Vector3(PATCH_X0, 0.0, PATCH_Z0), 0.0, 1.0)

	# Texturverteilung: Hang -> Fels, Waldflecken -> Waldboden, Rand der Sperrzone -> Kies, sonst Gras
	var forest := FastNoiseLite.new()
	forest.seed = 31
	forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	forest.frequency = 0.011
	forest.fractal_octaves = 2
	var rocks := 0
	var forests := 0
	for pz in range(1, SIZE - 1):
		for px in range(1, SIZE - 1):
			var i := pz * SIZE + px
			var h := hts[i]
			var gx := (hts[i + 1] - hts[i - 1]) * 0.5
			var gz := (hts[i + SIZE] - hts[i - SIZE]) * 0.5
			var slope := sqrt(gx * gx + gz * gz) # ~ tan(Winkel)
			var wp := Vector3(PATCH_X0 + px, 0.0, PATCH_Z0 + pz)
			var fo := forest.get_noise_2d(wp.x, wp.z)
			var base := 1 if (fo > 0.12 and h > 2.0) else 0
			var overlay := 2
			var blend := smoothstep(0.80, 1.35, slope)
			if blend < 0.05:
				var dm := _mask_dist(wp.x, wp.z)
				if dm < KEEP_FLAT + 10.0:
					overlay = 3
					blend = (1.0 - smoothstep(KEEP_FLAT - 4.0, KEEP_FLAT + 10.0, dm)) * 0.7
				else:
					overlay = 0 if base == 1 else 1
					blend = smoothstep(-0.15, 0.45, fo) * 0.65
			if blend > 0.5 and overlay == 2:
				rocks += 1
			if base == 1:
				forests += 1
			data.set_control_base_id(wp, base)
			data.set_control_overlay_id(wp, overlay)
			data.set_control_blend(wp, clampf(blend, 0.0, 1.0))
	data.update_maps()
	_log.append("Pixel Fels>50%%: %d, Wald-Basis: %d" % [rocks, forests])
	_log.append("Kollisionsmodus (Standard): %d" % _terrain.collision.mode)


# ----------------------------------------------------- Marker (Platzhalter) --
func _build_markers() -> void:
	# Graue Kisten = Gebaeude, dunkle Streifen = Strassen, Zylinder = Plaetze (nur zur Orientierung im Screenshot)
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.13, 0.13, 0.15)
	road_mat.roughness = 0.9
	var bld_mat := StandardMaterial3D.new()
	bld_mat.albedo_color = Color(0.75, 0.72, 0.68)
	var road_mm := MultiMesh.new()
	road_mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(1, 0.3, 1)
	road_mm.mesh = box
	var roads: Array[Transform3D] = []
	var bld: Array[Transform3D] = []
	for it in _items:
		var ax: float = it[1]
		var az: float = it[2]
		var bx: float = it[3]
		var bz: float = it[4]
		var r: float = it[5]
		var a := Vector3(ax, 0.1, az)
		var b := Vector3(bx, 0.1, bz)
		var len := a.distance_to(b)
		if int(it[0]) == 0:
			var dir := (b - a)
			var yaw := atan2(-dir.z, dir.x)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(maxf(len, 0.1) + 1.0, 1.0, (r - 4.0) * 2.0))
			roads.append(Transform3D(basis, (a + b) * 0.5))
		else:
			if r < 40.0 and r > 8.0:
				var bb := Basis().scaled(Vector3((r - 4.0) * 1.2, 1.0, (r - 4.0) * 1.2))
				bb = Basis().scaled(Vector3(1, 1, 1))
				var tr := Transform3D(Basis().scaled(Vector3((r - 4.0) * 1.4, 10.0, (r - 4.0) * 1.4)), Vector3(ax, 5.0, az))
				bld.append(tr)
	road_mm.instance_count = roads.size()
	for i in range(roads.size()):
		road_mm.set_instance_transform(i, roads[i])
	var rmi := MultiMeshInstance3D.new()
	rmi.multimesh = road_mm
	rmi.material_override = road_mat
	root.add_child(rmi)
	var bmm := MultiMesh.new()
	bmm.transform_format = MultiMesh.TRANSFORM_3D
	var bbox := BoxMesh.new()
	bbox.size = Vector3(1, 1, 1)
	bmm.mesh = bbox
	bmm.instance_count = bld.size()
	for i in range(bld.size()):
		bmm.set_instance_transform(i, bld[i])
	var bmi := MultiMeshInstance3D.new()
	bmi.multimesh = bmm
	bmi.material_override = bld_mat
	root.add_child(bmi)
	_log.append("Marker: %d Strassen-Segmente, %d Kreis-Gebaeude" % [roads.size(), bld.size()])


# ---------------------------------------------------------------- Baeume --
func _build_trees() -> void:
	var ps := load("res://assets/models/city_3d/pine_1.glb") as PackedScene
	if ps == null:
		_log.append("pine_1.glb nicht ladbar")
		return
	var inst := ps.instantiate()
	var mi := _find_mesh(inst)
	if mi == null:
		_log.append("pine_1: kein MeshInstance3D")
		return
	var mesh: Mesh = mi.mesh
	var mesh_xf := Transform3D.IDENTITY
	var walk: Node = mi
	while walk != null:
		if walk is Node3D:
			mesh_xf = (walk as Node3D).transform * mesh_xf
		walk = walk.get_parent()
	var aabb := mesh.get_aabb()
	var eff_h := aabb.size.y * mesh_xf.basis.get_scale().y
	var scale_to := 11.0 / maxf(eff_h, 0.01)
	_log.append("pine_1 AABB %s -> Skalierung %.2f, Oberflaechen: %d" % [str(aabb.size), scale_to, mesh.get_surface_count()])

	var forest := FastNoiseLite.new()
	forest.seed = 31
	forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	forest.frequency = 0.011
	forest.fractal_octaves = 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var data: Terrain3DData = _terrain.data
	var cell := 64.0
	var cells := {}
	var count := 0
	var step := 5.0
	var z := PATCH_Z0 + 4.0
	while z < PATCH_Z0 + SIZE - 4.0:
		var x := PATCH_X0 + 4.0
		while x < PATCH_X0 + SIZE - 4.0:
			var px := x + rng.randf_range(-3.0, 3.0)
			var pz := z + rng.randf_range(-3.0, 3.0)
			x += step
			var fo := forest.get_noise_2d(px, pz)
			if fo < 0.02 and rng.randf() > 0.01:
				continue
			if _mask_dist(px, pz) < KEEP_FLAT + 24.0:
				continue
			var p := Vector3(px, 0.0, pz)
			var h := data.get_height(p)
			if is_nan(h) or h < 1.0:
				continue
			var n := data.get_normal(p)
			if n.y < 0.78:
				continue
			var s := scale_to * rng.randf_range(0.75, 1.35)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(px, h - 0.3, pz))
			xf = xf * mesh_xf
			var key := Vector2i(int(floor((px - PATCH_X0) / cell)), int(floor((pz - PATCH_Z0) / cell)))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(xf)
			count += 1
		z += step
	for key in cells:
		var arr: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = arr.size()
		for i in range(arr.size()):
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 450.0
		mmi.visibility_range_end_margin = 40.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mmi)
	_log.append("Baeume: %d in %d MultiMesh-Zellen" % [count, cells.size()])
	inst.queue_free()


func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null


# --------------------------------------------------------------- Pruefung --
func _verify() -> void:
	var data: Terrain3DData = _terrain.data
	var worst := 0.0
	var checked := 0
	for it in _items:
		var cx: float = (float(it[1]) + float(it[3])) * 0.5
		var cz: float = (float(it[2]) + float(it[4])) * 0.5
		if cx < PATCH_X0 + 2 or cx > PATCH_X0 + SIZE - 2 or cz < PATCH_Z0 + 2 or cz > PATCH_Z0 + SIZE - 2:
			continue
		var h := data.get_height(Vector3(cx, 0, cz))
		if not is_nan(h):
			worst = maxf(worst, absf(h))
			checked += 1
	_log.append("PRUEFUNG Sperrzonen: %d Objekte im Ausschnitt, max |Hoehe| = %.4f m" % [checked, worst])
	var hmax := -1000.0
	var hmin := 1000.0
	for pz in range(0, SIZE, 4):
		for px in range(0, SIZE, 4):
			var h2 := data.get_height(Vector3(PATCH_X0 + px, 0, PATCH_Z0 + pz))
			if not is_nan(h2):
				hmax = maxf(hmax, h2)
				hmin = minf(hmin, h2)
	_log.append("Hoehe min/max: %.2f / %.2f m, Regionen: %d" % [hmin, hmax, data.get_region_count()])


func _process(_delta: float) -> bool:
	if _cam == null:
		return false
	_frame += 1
	var warm := 20
	var step := 25
	if _frame < warm:
		return false
	var idx := (_frame - warm) / step
	if idx >= _shots.size():
		if not _perf_done:
			_measure()
			return false
		var ri := RenderingServer.get_rendering_info
		_log.append("Draw-Calls letzter Frame: %d, Objekte: %d, Primitive: %d, FPS: %d" % [
			ri.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			ri.call(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			ri.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			int(Engine.get_frames_per_second())])
		_log.append("VRAM Texturen (MB): %.1f" % (float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0))
		var f := FileAccess.open(_out + "/terrain_log.txt", FileAccess.WRITE)
		f.store_string("\n".join(_log))
		f.close()
		print("\n".join(_log))
		quit()
		return true
	var sh: Dictionary = _shots[idx]
	_cam.position = sh["pos"]
	_cam.look_at(sh["look"], Vector3.UP)
	if (_frame - warm) % step == step - 1:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/terrain_%s.png" % [_out, str(sh["name"])])
	return false


func _measure() -> void:
	# Kollision: Strahl von oben auf Punkte nahe der Kamera, Vergleich mit der Terrain-Hoehe
	if _perf_frames == 0:
		_cam.position = Vector3(-300.0, 120.0, 0.0)
		_cam.look_at(Vector3(-400.0, 20.0, 0.0), Vector3.UP)
		_perf_t0 = Time.get_ticks_msec()
	_perf_frames += 1
	if _perf_frames == 20:
		var space := _terrain.get_world_3d().direct_space_state
		var worst := 0.0
		var hits := 0
		var misses := 0
		for p in [Vector2(-300, 0), Vector2(-340, 30), Vector2(-370, -40), Vector2(-390, 10), Vector2(-420, -20), Vector2(-260, 80), Vector2(-330, -80)]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 300.0, p.y), Vector3(p.x, -50.0, p.y))
			var r := space.intersect_ray(q)
			var th := _terrain.data.get_height(Vector3(p.x, 0.0, p.y))
			if r.is_empty():
				misses += 1
			else:
				hits += 1
				worst = maxf(worst, absf(float(r["position"].y) - th))
		_log.append("PRUEFUNG Kollision: %d Treffer, %d ohne Treffer, max Abweichung zur Hoehe %.3f m" % [hits, misses, worst])
		_perf_t0 = Time.get_ticks_msec()
		_perf_start = _perf_frames
	if _perf_frames >= 20 + 180:
		var ms := float(Time.get_ticks_msec() - _perf_t0) / 180.0
		_log.append("Frametime ueber 180 Frames (Fenster 1600x900, evtl. VSync): %.2f ms" % ms)
		_perf_done = true


var _perf_start := 0
