class_name TerrainVegetation
extends Node3D
## Baeume und Felsen des Landschafts-Rings: pro 96-m-Zelle ein MultiMesh je Art (GPU-Instancing,
## Sichtweitenlimit). Stamm-/Felskollision gibt es nur fuer Zellen in Spielernaehe (wird laufend
## an- und abgeschaltet), damit nicht Zehntausende Kollisionsformen gleichzeitig existieren.

const CELL := 96.0
const VIS_TREES := 430.0
const VIS_ROCKS := 260.0
const COLLIDE_RANGE := 150.0
const SHADOW_RANGE := 150.0   # Baumschatten nur in Spielernaehe (weiter weg ist der Schatten kaum zu sehen)
const SHADOW_HYST := 15.0     # Hysterese gegen Flackern an der Grenze
const TREE_STRIDE := 6   # x, z, y, scale, yaw, species
const ROCK_STRIDE := 6   # x, z, y, scale, yaw, variant

var _cells: Dictionary = {}          # Vector2i -> {"trees": Array[[xform, species]], "rocks": Array[[xform, variant]]}
var _bodies: Dictionary = {}         # Vector2i -> StaticBody3D
var _timer := 0.0
var _wanted: Dictionary = {}
var _pending: Array[Vector2i] = []
var _tree_mms: Array[MultiMeshInstance3D] = []   # Baum-MultiMeshes, deren Schattenwurf nach Entfernung geschaltet wird
var _tree_mm_center: Dictionary = {}             # MultiMeshInstance3D -> lokaler AABB-Mittelpunkt


func load_from_files(trees_path: String, rocks_path: String) -> void:
	var n_trees := 0
	var n_rocks := 0
	var tf := FileAccess.open(trees_path, FileAccess.READ)
	if tf != null:
		var a := tf.get_buffer(tf.get_length()).to_float32_array()
		for i in range(0, a.size() - TREE_STRIDE + 1, TREE_STRIDE):
			var s := a[i + 3]
			var b := Basis(Vector3.UP, a[i + 4]).scaled(Vector3(s, s, s))
			_cell(a[i], a[i + 1])["trees"].append([Transform3D(b, Vector3(a[i], a[i + 2], a[i + 1])), int(a[i + 5])])
			n_trees += 1
	var rf := FileAccess.open(rocks_path, FileAccess.READ)
	if rf != null:
		var r := rf.get_buffer(rf.get_length()).to_float32_array()
		for i in range(0, r.size() - ROCK_STRIDE + 1, ROCK_STRIDE):
			var s2 := r[i + 3]
			var b2 := Basis(Vector3.UP, r[i + 4]).scaled(Vector3(s2, s2 * 0.8, s2))
			_cell(r[i], r[i + 1])["rocks"].append([Transform3D(b2, Vector3(r[i], r[i + 2], r[i + 1])), int(r[i + 5])])
			n_rocks += 1
	_build_multimeshes()
	print("TerrainVegetation: %d Baeume, %d Felsen in %d Zellen" % [n_trees, n_rocks, _cells.size()])


func _cell(x: float, z: float) -> Dictionary:
	var key := Vector2i(int(floor(x / CELL)), int(floor(z / CELL)))
	if not _cells.has(key):
		_cells[key] = {"trees": [], "rocks": []}
	return _cells[key]


func _build_multimeshes() -> void:
	var tree_meshes: Array[Mesh] = []
	for si in range(4):
		tree_meshes.append(RealisticTreeBuilder.get_tree_mesh(si))
	var rock_meshes := _make_rock_meshes()
	for key in _cells:
		var c: Dictionary = _cells[key]
		var by_sp: Array = [[], [], [], []]
		for t in c["trees"]:
			by_sp[clampi(int(t[1]), 0, 3)].append(t[0])
		for si in range(4):
			var xs: Array = by_sp[si]
			if not xs.is_empty():
				_add_mm(tree_meshes[si], xs, VIS_TREES, true)
		var by_v: Array = [[], [], []]
		for r in c["rocks"]:
			by_v[clampi(int(r[1]), 0, 2)].append(r[0])
		for vi in range(3):
			var rs: Array = by_v[vi]
			if not rs.is_empty():
				_add_mm(rock_meshes[vi], rs, VIS_ROCKS, false)


func _add_mm(mesh: Mesh, xfs: Array, vis_end: float, shadows: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 30.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mmi)
	if shadows:
		_tree_mms.append(mmi)
		_tree_mm_center[mmi] = mmi.get_aabb().get_center()


func _process(delta: float) -> void:
	# Pro Frame hoechstens ein neuer Kollisionskoerper (vermeidet Ruckler beim Betreten einer Zelle)
	while not _pending.is_empty():
		var nk: Vector2i = _pending.pop_front()
		if _wanted.has(nk) and not _bodies.has(nk):
			_bodies[nk] = _make_body(nk)
			break
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.4
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	_update_tree_shadows(p)
	var cx0 := int(floor((p.x - COLLIDE_RANGE) / CELL))
	var cx1 := int(floor((p.x + COLLIDE_RANGE) / CELL))
	var cz0 := int(floor((p.z - COLLIDE_RANGE) / CELL))
	var cz1 := int(floor((p.z + COLLIDE_RANGE) / CELL))
	_wanted = {}
	_pending.clear()
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			var key := Vector2i(cx, cz)
			if _cells.has(key):
				_wanted[key] = true
				if not _bodies.has(key):
					_pending.append(key)
	for key in _bodies.keys():
		if not _wanted.has(key):
			(_bodies[key] as Node).queue_free()
			_bodies.erase(key)


func _update_tree_shadows(cam_pos: Vector3) -> void:
	for mmi in _tree_mms:
		var c: Vector3 = mmi.global_transform * (_tree_mm_center[mmi] as Vector3)
		var d := c.distance_to(cam_pos)
		var casting := mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Zellen sind 96 m breit: Mittelpunkt-Abstand minus halbe Zellbreite ~ naechster Baum
		if casting and d > SHADOW_RANGE + CELL * 0.5 + SHADOW_HYST:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif not casting and d < SHADOW_RANGE + CELL * 0.5:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _make_body(key: Vector2i) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Kollision_%d_%d" % [key.x, key.y]
	var c: Dictionary = _cells[key]
	for t in c["trees"]:
		var xf: Transform3D = t[0]
		var s := xf.basis.get_scale().y
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.40 * s
		cyl.height = 2.8
		col.shape = cyl
		col.position = xf.origin + Vector3(0.0, 1.4, 0.0)
		body.add_child(col)
	for r in c["rocks"]:
		var xf2: Transform3D = r[0]
		var sc := xf2.basis.get_scale()
		if sc.x < 1.2:
			continue
		var col2 := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = sc.x * 0.85
		col2.shape = sph
		col2.position = xf2.origin + Vector3(0.0, sc.y * 0.35, 0.0)
		body.add_child(col2)
	add_child(body)
	return body


func _make_rock_meshes() -> Array[Mesh]:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(TerrainRing.TEX + "rock_alb_ht.png")
	mat.normal_enabled = true
	mat.normal_texture = load(TerrainRing.TEX + "rock_nrm_rgh.png")
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.18, 0.18, 0.18)
	mat.albedo_color = Color(0.82, 0.80, 0.78)
	mat.roughness = 0.92
	var out: Array[Mesh] = []
	for v in range(3):
		var noise := FastNoiseLite.new()
		noise.seed = 500 + v * 37
		noise.frequency = 0.9
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		var sm := SphereMesh.new()
		sm.radial_segments = 12
		sm.rings = 7
		sm.radius = 1.0
		sm.height = 2.0
		var arrays := sm.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var squash := Vector3(1.0 + 0.25 * v, 0.7 + 0.1 * v, 1.0 - 0.12 * v)
		for i in range(verts.size()):
			var d := verts[i].normalized()
			var n := noise.get_noise_3dv(d * 1.6)
			verts[i] = d * (1.0 + n * 0.38) * squash
		arrays[Mesh.ARRAY_VERTEX] = verts
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var st := SurfaceTool.new()
		st.create_from(am, 0)
		st.generate_normals()
		var final_mesh := st.commit()
		final_mesh.surface_set_material(0, mat)
		out.append(final_mesh)
	return out
