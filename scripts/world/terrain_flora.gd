class_name TerrainFlora
extends Node3D
## Gras, Blumen und Buesche rund um die Kamera. Die Streuung entsteht zur Laufzeit je 32-m-Zelle
## (deterministisch aus der Zellkoordinate), begrenzt durch die gebackene Maske flora_mask.bin
## (keine Pflanzen auf Strassen, Feldwegen, Steilhaengen und Fels). Pro Zelle je ein MultiMesh fuer
## Gras, Blumen und Buesche; pro Frame wird nur ein kleines Zeitbudget fuer neue Zellen verbraucht.

const CELL := 32.0
const GEN_RANGE := 120.0       # Zellen innerhalb dieses Abstands zur Kamera werden gebaut
const GRASS_VIS := 82.0
const FLOWER_VIS := 95.0
const BUSH_VIS := 118.0
const GRASS_TRIES := 900
const FLOWER_TRIES := 1100
const BUSH_TRIES := 20
const BUDGET_USEC := 3000
## Groesse der Wildblumen (Instanz-Skalierung; frueher 1.1-1.9, jetzt etwa ein Drittel kleiner)
const FLOWER_SCALE_MIN := 0.75
const FLOWER_SCALE_MAX := 1.3

const MX := 512
const MZ := 896
const MCS := 4.0
const X0 := -1024.0
const Z0 := -1024.0

const PALETTE := [
	Color(0.96, 0.96, 0.90),  # weiss
	Color(1.00, 0.82, 0.10),  # gelb
	Color(0.95, 0.42, 0.65),  # rosa
	Color(0.60, 0.32, 0.85),  # violett
	Color(0.90, 0.12, 0.10),  # rot
	Color(0.30, 0.50, 0.96),  # blau
	Color(1.00, 0.50, 0.10),  # orange
]

var _mask := PackedByteArray()
var _cells: Dictionary = {}     # Vector2i -> Node3D (oder null, wenn leer)
var _queue: Array[Vector2i] = []
var _timer := 0.0
var _grass_mesh: Mesh
var _flower_mesh: Mesh
var _bush_mesh: Mesh
var _n_flower := FastNoiseLite.new()
var _n_color := FastNoiseLite.new()


func load_mask(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	_mask = f.get_buffer(f.get_length())
	if _mask.size() != MX * MZ * 2:
		push_warning("TerrainFlora: flora_mask.bin hat falsche Groesse (%d)" % _mask.size())
		_mask = PackedByteArray()
		return false
	_n_flower.seed = 909
	_n_flower.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_flower.frequency = 0.018
	_n_flower.fractal_octaves = 2
	_n_color.seed = 4711
	_n_color.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_color.frequency = 0.03
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	_grass_mesh = _make_grass_mesh(rng)
	_flower_mesh = _make_flower_mesh(rng)
	_bush_mesh = _make_bush_mesh(rng)
	return true


## Wiesen-Eignung (x) und Waldanteil (y), bilinear aus der Maske.
func _sample(x: float, z: float) -> Vector2:
	var fx := clampf((x - X0) / MCS - 0.5, 0.0, MX - 1.001)
	var fz := clampf((z - Z0) / MCS - 0.5, 0.0, MZ - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := (iz * MX + ix) * 2
	var j := i + MX * 2
	var a := lerpf(lerpf(_mask[i], _mask[i + 2], tx), lerpf(_mask[j], _mask[j + 2], tx), tz)
	var f := lerpf(lerpf(_mask[i + 1], _mask[i + 3], tx), lerpf(_mask[j + 1], _mask[j + 3], tx), tz)
	return Vector2(a, f) / 255.0


func _process(delta: float) -> void:
	if _mask.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.3
		_refresh(p)
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - t0 < BUDGET_USEC:
		var key: Vector2i = _queue.pop_front()
		if not _cells.has(key):
			_cells[key] = _build_cell(key)


func _refresh(p: Vector3) -> void:
	var r := GEN_RANGE + CELL
	var cx0 := int(floor((p.x - r) / CELL))
	var cx1 := int(floor((p.x + r) / CELL))
	var cz0 := int(floor((p.z - r) / CELL))
	var cz1 := int(floor((p.z + r) / CELL))
	var wanted: Array = []
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			var c := Vector2((cx + 0.5) * CELL, (cz + 0.5) * CELL)
			var d := c.distance_to(Vector2(p.x, p.z))
			if d <= GEN_RANGE:
				var key := Vector2i(cx, cz)
				if not _cells.has(key):
					wanted.append([d, key])
	wanted.sort_custom(func(a, b): return a[0] < b[0])
	_queue.clear()
	for w in wanted:
		_queue.append(w[1])
	for key in _cells.keys():
		var c2 := Vector2((key.x + 0.5) * CELL, (key.y + 0.5) * CELL)
		if c2.distance_to(Vector2(p.x, p.z)) > GEN_RANGE + CELL * 2.0:
			var n = _cells[key]
			if n != null:
				(n as Node).queue_free()
			_cells.erase(key)


func _build_cell(key: Vector2i):
	var ox := key.x * CELL
	var oz := key.y * CELL
	var cx := ox + CELL * 0.5
	var cz := oz + CELL * 0.5
	var cy := TerrainRing.height_at(cx, cz)
	var rng := RandomNumberGenerator.new()
	rng.seed = (key.x * 73856093) ^ (key.y * 19349663) ^ 0x5bd1e995

	var gx: Array[Transform3D] = []
	var gc := PackedColorArray()
	for i in range(GRASS_TRIES):
		var x := ox + rng.randf() * CELL
		var z := oz + rng.randf() * CELL
		var m := _sample(x, z)
		var keep := m.x * (1.0 - 0.5 * m.y)
		var roll := rng.randf()
		var sc := rng.randf_range(0.75, 1.55)
		var yaw := rng.randf() * TAU
		var br := rng.randf_range(0.8, 1.15)
		if roll > keep:
			continue
		var y := TerrainRing.height_at(x, z) - 0.04
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.8, 1.2), sc))
		gx.append(Transform3D(b, Vector3(x - cx, y - cy, z - cz)))
		gc.append(Color(1, 1, 1, br))

	var fx: Array[Transform3D] = []
	var fc := PackedColorArray()
	for i in range(FLOWER_TRIES):
		var x := ox + rng.randf() * CELL
		var z := oz + rng.randf() * CELL
		var m := _sample(x, z)
		var patch := smoothstep(-0.45, 0.10, _n_flower.get_noise_2d(x, z))
		var keep := m.x * (1.0 - 0.8 * m.y) * (0.32 + 0.68 * patch)
		var roll := rng.randf()
		var sc := rng.randf_range(FLOWER_SCALE_MIN, FLOWER_SCALE_MAX)
		var yaw := rng.randf() * TAU
		var jitter := rng.randf()
		if roll > keep:
			continue
		var ci := int(floor((_n_color.get_noise_2d(x, z) * 0.5 + 0.5) * 7.0 + jitter * 1.2)) % PALETTE.size()
		var col: Color = PALETTE[ci]
		var y := TerrainRing.height_at(x, z) - 0.04
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
		fx.append(Transform3D(b, Vector3(x - cx, y - cy, z - cz)))
		fc.append(Color(col.r, col.g, col.b, rng.randf_range(0.9, 1.1)))

	var bx: Array[Transform3D] = []
	var bc := PackedColorArray()
	for i in range(BUSH_TRIES):
		var x := ox + rng.randf() * CELL
		var z := oz + rng.randf() * CELL
		var m := _sample(x, z)
		var keep := m.x * (0.10 + 0.9 * m.y)
		var roll := rng.randf()
		var sc := rng.randf_range(0.9, 2.1)
		var yaw := rng.randf() * TAU
		var br := rng.randf_range(0.75, 1.15)
		if m.x < 0.4 or roll > keep:
			continue
		var y := TerrainRing.height_at(x, z) - 0.12
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.8, 1.1), sc))
		bx.append(Transform3D(b, Vector3(x - cx, y - cy, z - cz)))
		bc.append(Color(1, 1, 1, br))

	if gx.is_empty() and fx.is_empty() and bx.is_empty():
		return null
	var node := Node3D.new()
	node.name = "Flora_%d_%d" % [key.x, key.y]
	node.position = Vector3(cx, cy, cz)
	add_child(node)
	_add_mm(node, _grass_mesh, gx, gc, GRASS_VIS)
	_add_mm(node, _flower_mesh, fx, fc, FLOWER_VIS)
	_add_mm(node, _bush_mesh, bx, bc, BUSH_VIS)
	return node


func _add_mm(parent: Node3D, mesh: Mesh, xfs: Array[Transform3D], cols: PackedColorArray, vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 18.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# Zelle ist 32 m breit: AABB gross genug, damit kein Instanz-Culling-Fehler entsteht
	mmi.custom_aabb = AABB(Vector3(-CELL * 0.6, -10.0, -CELL * 0.6), Vector3(CELL * 1.2, 40.0, CELL * 1.2))
	parent.add_child(mmi)


# ---------------------------------------------------------------- Meshes ----
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, up_normal := true) -> void:
	var n := Vector3.UP
	if not up_normal:
		n = (b - a).cross(c - a).normalized()
	for pair in [[a, ca], [b, cb], [c, cc]]:
		st.set_uv(Vector2(pair[1].r, pair[1].g))
		st.set_normal(n)
		st.add_vertex(pair[0])


func _make_grass_mesh(rng: RandomNumberGenerator) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_c := Color(0, 0, 0, 0)    # r = Verlauf Basis(0) -> Spitze(1)
	var tip_c := Color(1, 0, 0, 0)
	for i in range(10):
		var ang := rng.randf() * TAU
		var r := rng.randf_range(0.02, 0.26)
		var bp := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var h := rng.randf_range(0.32, 0.62)
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(0.04, 0.18)
		var side := Vector3(-sin(ang), 0.0, cos(ang)) * 0.035
		# gebogenes Blatt aus zwei Dreiecken (Basis -> Mitte -> Spitze)
		var mid := bp + lean * 0.35 + Vector3(0, h * 0.55, 0)
		var tip := bp + lean + Vector3(0, h, 0)
		var mc := base_c.lerp(tip_c, 0.5)
		_tri(st, bp - side, bp + side, mid + side * 0.6, base_c, base_c, mc)
		_tri(st, bp - side, mid + side * 0.6, mid - side * 0.6, base_c, mc, mc)
		_tri(st, mid - side * 0.6, mid + side * 0.6, tip, mc, mc, tip_c)
	return _finish(st, Color(0.13, 0.26, 0.07), Color(0.42, 0.58, 0.17))


func _make_flower_mesh(rng: RandomNumberGenerator) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem_b := Color(0, 0, 0, 0)
	var stem_t := Color(1, 0, 0, 0)
	var petal_in := Color(0, 1, 0, 0)   # g = 1: Bluetenblatt (Instanzfarbe)
	var center_c := Color(0, 2, 0, 0)   # g = 2: Bluetenmitte
	for k in range(4):
		var ang := rng.randf() * TAU
		var rr := rng.randf_range(0.02, 0.30)
		var base := Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		var hh := rng.randf_range(0.30, 0.52)
		var top := base + Vector3(rng.randf_range(-0.04, 0.04), hh, rng.randf_range(-0.04, 0.04))
		var side := Vector3(1, 0, 0) * 0.012
		_tri(st, base - side, base + side, top + side * 0.6, stem_b, stem_b, stem_t)
		_tri(st, base - side, top + side * 0.6, top - side * 0.6, stem_b, stem_t, stem_t)
		# zwei Blaetter am Stiel
		for lf in range(1):
			var la := rng.randf() * TAU
			var lp := base + (top - base) * 0.25
			var ld := Vector3(cos(la), 0.35, sin(la)) * 0.11
			var ls := Vector3(-sin(la), 0, cos(la)) * 0.025
			_tri(st, lp - ls, lp + ls, lp + ld, stem_b, stem_b, stem_t)
		# Blueten: gekippt, damit sie vom Boden aus gut sichtbar sind
		var head_basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.7, 1.15))
		var hr := rng.randf_range(0.075, 0.11)
		var n_pet := 5
		var phase := rng.randf() * TAU
		for pi in range(n_pet):
			var a0 := phase + float(pi) * TAU / n_pet
			var p_in := head_basis * Vector3(cos(a0), 0, sin(a0)) * 0.012
			var p_l := head_basis * Vector3(cos(a0 - 0.45), 0, sin(a0 - 0.45)) * hr * 0.62
			var p_t := head_basis * Vector3(cos(a0), 0.0, sin(a0)) * hr
			var p_r := head_basis * Vector3(cos(a0 + 0.45), 0, sin(a0 + 0.45)) * hr * 0.62
			_tri(st, top + p_in, top + p_l, top + p_t, petal_in, petal_in, petal_in)
			_tri(st, top + p_in, top + p_t, top + p_r, petal_in, petal_in, petal_in)
		for pi in range(5):
			var a1 := float(pi) * TAU / 5.0
			var a2 := float(pi + 1) * TAU / 5.0
			var c0 := top + head_basis * Vector3(0, 0.006, 0)
			_tri(st, c0, top + head_basis * Vector3(cos(a1), 0.004, sin(a1)) * 0.026, top + head_basis * Vector3(cos(a2), 0.004, sin(a2)) * 0.026, center_c, center_c, center_c)
	return _finish(st, Color(0.10, 0.24, 0.06), Color(0.24, 0.44, 0.11))


func _make_bush_mesh(rng: RandomNumberGenerator) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 1.3
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var dark := Color(0, 0, 0, 0)
	var light := Color(1, 0, 0, 0)
	var rings := 6
	var segs := 9
	for blob in range(4):
		var off := Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35))
		var rad := rng.randf_range(0.38, 0.55)
		var cy := rad * 0.75 + rng.randf_range(0.0, 0.15)
		var grid: Array = []
		for ri in range(rings + 1):
			var row: Array = []
			var v := float(ri) / rings
			var phi := v * PI
			for si in range(segs):
				var th := float(si) * TAU / segs
				var dir := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
				var rr := rad * (1.0 + noise.get_noise_3dv(dir * 2.0 + off * 3.0) * 0.35)
				var pos := off + Vector3(0, cy, 0) + dir * rr * Vector3(1.0, 0.85, 1.0)
				if pos.y < 0.0:
					pos.y = 0.0
				row.append([pos, dir])
			grid.append(row)
		for ri in range(rings):
			for si in range(segs):
				var s2 := (si + 1) % segs
				var a: Array = grid[ri][si]
				var b: Array = grid[ri][s2]
				var c: Array = grid[ri + 1][si]
				var d: Array = grid[ri + 1][s2]
				var ca := dark.lerp(light, clampf(a[0].y / 1.0, 0.0, 1.0))
				var cb := dark.lerp(light, clampf(b[0].y / 1.0, 0.0, 1.0))
				var cc := dark.lerp(light, clampf(c[0].y / 1.0, 0.0, 1.0))
				var cd := dark.lerp(light, clampf(d[0].y / 1.0, 0.0, 1.0))
				for tri in [[a, c, b, ca, cc, cb], [b, c, d, cb, cc, cd]]:
					for q in range(3):
						st.set_uv(Vector2((tri[3 + q] as Color).r, 0.0))
						st.set_normal((tri[q][1] as Vector3).normalized())
						st.add_vertex(tri[q][0])
	return _finish(st, Color(0.08, 0.19, 0.05), Color(0.26, 0.42, 0.12))



func _finish(st: SurfaceTool, dark: Color, light: Color) -> Mesh:
	var m := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/flora.gdshader")
	mat.set_shader_parameter("dark_col", dark)
	mat.set_shader_parameter("light_col", light)
	m.surface_set_material(0, mat)
	return m
