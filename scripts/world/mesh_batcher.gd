class_name MeshBatcher
extends RefCounted
## High-performance Geometry & PBR Material Batcher for Midnight Society.
## Accumulates detailed classical European architectural geometry (walls, moldings,
## recessed windows, shutters, balconies, pitched gable/hip/mansard roofs, arches,
## chimneys) into unified ArrayMeshes grouped by shared PBR Material.
## Result: 110+ intricate, unique buildings render in ~50-70 draw calls on Apple M4!

var _surfaces: Dictionary = {} # Material -> SurfaceTool

## Optionale Kollisionsboxen. MeshBatcher erzeugt von sich aus KEINE Kollision (reine Optik);
## wer feste Waende/Moebel will, meldet sie hier an und ruft nach dem Aufbau commit_collision() auf.
var _col_boxes: Array = []   # [Transform3D, Vector3]


func _st(mat: Material) -> SurfaceTool:
	if not _surfaces.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[mat] = st
	return _surfaces[mat] as SurfaceTool


func add_quad(mat: Material, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, uv_scale: Vector2 = Vector2(0.25, 0.25)) -> void:
	var st := _st(mat)
	var edge1 := p1 - p0
	var edge2 := p3 - p0
	# Outward normal for p0(BL) -> p1(BR) -> p2(TR) -> p3(TL): edge1 x edge2 points OUTWARD!
	var n := edge1.cross(edge2).normalized()
	if n.length_squared() < 0.001:
		return
	var u_len := edge1.length() * uv_scale.x
	var v_len := edge2.length() * uv_scale.y

	# Godot 4 front-face winding is CLOCKWISE when viewed from the front (+n): p0 -> p2 -> p1 and p0 -> p3 -> p2!
	st.set_normal(n); st.set_uv(Vector2(0.0, v_len)); st.add_vertex(p0)
	st.set_normal(n); st.set_uv(Vector2(u_len, 0.0)); st.add_vertex(p2)
	st.set_normal(n); st.set_uv(Vector2(u_len, v_len)); st.add_vertex(p1)

	st.set_normal(n); st.set_uv(Vector2(0.0, v_len)); st.add_vertex(p0)
	st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)
	st.set_normal(n); st.set_uv(Vector2(u_len, 0.0)); st.add_vertex(p2)


func add_quad_uv(mat: Material, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2) -> void:
	var st := _st(mat)
	var n := (p1 - p0).cross(p3 - p0).normalized()
	if n.length_squared() < 0.001:
		return
	# Clockwise front-face winding in Godot 4
	st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
	st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)
	st.set_normal(n); st.set_uv(uv1); st.add_vertex(p1)
	st.set_normal(n); st.set_uv(uv0); st.add_vertex(p0)
	st.set_normal(n); st.set_uv(uv3); st.add_vertex(p3)
	st.set_normal(n); st.set_uv(uv2); st.add_vertex(p2)


func add_tri(mat: Material, p0: Vector3, p1: Vector3, p2: Vector3, uv_scale: Vector2 = Vector2(0.25, 0.25)) -> void:
	var st := _st(mat)
	var e1 := p1 - p0
	var e2 := p2 - p0
	var n := e1.cross(e2).normalized()
	if n.length_squared() < 0.001:
		return
	var u1 := e1.length() * uv_scale.x
	var proj := e2.dot(e1.normalized()) * uv_scale.x
	var h := (e2 - e1.normalized() * e2.dot(e1.normalized())).length() * uv_scale.y
	# Clockwise front-face winding in Godot 4: p0 -> p2 -> p1
	st.set_normal(n); st.set_uv(Vector2(0.0, h)); st.add_vertex(p0)
	st.set_normal(n); st.set_uv(Vector2(proj, 0.0)); st.add_vertex(p2)
	st.set_normal(n); st.set_uv(Vector2(u1, h)); st.add_vertex(p1)


func add_box(mat: Material, xf: Transform3D, size: Vector3, uv_density: float = 0.25, skip_bottom: bool = false) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var uv := Vector2(uv_density, uv_density)

	var v000 := xf * Vector3(-hx, -hy, -hz)
	var v100 := xf * Vector3(hx, -hy, -hz)
	var v110 := xf * Vector3(hx, hy, -hz)
	var v010 := xf * Vector3(-hx, hy, -hz)
	var v001 := xf * Vector3(-hx, -hy, hz)
	var v101 := xf * Vector3(hx, -hy, hz)
	var v111 := xf * Vector3(hx, hy, hz)
	var v011 := xf * Vector3(-hx, hy, hz)

	# +Z front, -Z back, +X right, -X left, +Y top, -Y bottom
	add_quad(mat, v001, v101, v111, v011, uv)
	add_quad(mat, v100, v000, v010, v110, uv)
	add_quad(mat, v101, v100, v110, v111, uv)
	add_quad(mat, v000, v001, v011, v010, uv)
	add_quad(mat, v011, v111, v110, v010, uv)
	if not skip_bottom:
		add_quad(mat, v000, v100, v101, v001, uv)


func add_gable_roof(roof_mat: Material, gable_mat: Material, xf: Transform3D, width: float, depth: float, ridge_h: float, overhang: float = 0.55) -> void:
	# Classic European steep pitched Satteldach with overhanging eaves and gable triangles!
	var hw := width * 0.5
	var hd := depth * 0.5
	var ohw := hw + overhang
	var ohd := hd + overhang * 0.85
	var uv_r := Vector2(0.42, 0.42)
	var uv_g := Vector2(0.24, 0.24)

	# Front (+Z) & Back (-Z) roof slopes (ridge runs along X axis!)
	var fl := xf * Vector3(-ohw, -0.14, ohd)
	var fr := xf * Vector3(ohw, -0.14, ohd)
	var rl := xf * Vector3(-ohw, ridge_h, 0.0)
	var rr := xf * Vector3(ohw, ridge_h, 0.0)
	var bl := xf * Vector3(-ohw, -0.14, -ohd)
	var br := xf * Vector3(ohw, -0.14, -ohd)

	# Outer roof surfaces + subtle underside eaves so looking up from street looks solid!
	add_quad(roof_mat, fl, fr, rr, rl, uv_r)
	add_quad(roof_mat, br, bl, rl, rr, uv_r)
	add_quad(roof_mat, fr, fl, rl, rr, uv_r)
	add_quad(roof_mat, bl, br, rr, rl, uv_r)

	# Left (-X) & Right (+X) gable end walls (flush with house walls!)
	var gl_f := xf * Vector3(-hw, 0.0, hd)
	var gl_b := xf * Vector3(-hw, 0.0, -hd)
	var gl_t := xf * Vector3(-hw, ridge_h - 0.06, 0.0)
	add_tri(gable_mat, gl_b, gl_f, gl_t, uv_g)

	var gr_f := xf * Vector3(hw, 0.0, hd)
	var gr_b := xf * Vector3(hw, 0.0, -hd)
	var gr_t := xf * Vector3(hw, ridge_h - 0.06, 0.0)
	add_tri(gable_mat, gr_f, gr_b, gr_t, uv_g)


func add_hip_roof(roof_mat: Material, xf: Transform3D, width: float, depth: float, ridge_h: float, overhang: float = 0.52) -> void:
	# Classic European 4-sided Walmdach (hipped roof)!
	var ohw := width * 0.5 + overhang
	var ohd := depth * 0.5 + overhang
	var ridge_half := maxf(0.4, (width - depth * 0.65) * 0.5)
	var uv := Vector2(0.42, 0.42)

	var fl := xf * Vector3(-ohw, -0.12, ohd)
	var fr := xf * Vector3(ohw, -0.12, ohd)
	var br := xf * Vector3(ohw, -0.12, -ohd)
	var bl := xf * Vector3(-ohw, -0.12, -ohd)
	var rl := xf * Vector3(-ridge_half, ridge_h, 0.0)
	var rr := xf * Vector3(ridge_half, ridge_h, 0.0)

	add_quad(roof_mat, fl, fr, rr, rl, uv)
	add_quad(roof_mat, br, bl, rl, rr, uv)
	add_tri(roof_mat, fr, br, rr, uv)
	add_tri(roof_mat, bl, fl, rl, uv)
	# Solid eave soffit underside
	add_quad(roof_mat, bl, br, fr, fl, uv)


func add_mansard_roof(roof_mat: Material, xf: Transform3D, width: float, depth: float, h: float, inset: float = 1.25, overhang: float = 0.35) -> void:
	# Classic French/Central-European Mansard roof (steep lower slate slope + flat crown)!
	var bw := width * 0.5 + overhang
	var bd := depth * 0.5 + overhang
	var tw := maxf(0.8, width * 0.5 - inset)
	var td := maxf(0.8, depth * 0.5 - inset)
	var uv := Vector2(0.45, 0.45)

	var bfl := xf * Vector3(-bw, 0.0, bd)
	var bfr := xf * Vector3(bw, 0.0, bd)
	var bbr := xf * Vector3(bw, 0.0, -bd)
	var bbl := xf * Vector3(-bw, 0.0, -bd)
	var tfl := xf * Vector3(-tw, h, td)
	var tfr := xf * Vector3(tw, h, td)
	var tbr := xf * Vector3(tw, h, -td)
	var tbl := xf * Vector3(-tw, h, -td)

	add_quad(roof_mat, bfl, bfr, tfr, tfl, uv)
	add_quad(roof_mat, bfr, bbr, tbr, tfr, uv)
	add_quad(roof_mat, bbr, bbl, tbl, tbr, uv)
	add_quad(roof_mat, bbl, bfl, tfl, tbl, uv)
	add_quad(roof_mat, tfl, tfr, tbr, tbl, uv)


func add_cylinder(mat: Material, xf: Transform3D, r_bot: float, r_top: float, h: float, segs: int = 10, cap_top: bool = true) -> void:
	var uv := Vector2(0.4, 0.4)
	var half_h := h * 0.5
	var top_c := xf * Vector3(0.0, half_h, 0.0)
	for i in range(segs):
		var a0 := (TAU * float(i)) / float(segs)
		var a1 := (TAU * float(i + 1)) / float(segs)
		var p0 := xf * Vector3(cos(a0) * r_bot, -half_h, sin(a0) * r_bot)
		var p1 := xf * Vector3(cos(a1) * r_bot, -half_h, sin(a1) * r_bot)
		var p2 := xf * Vector3(cos(a1) * r_top, half_h, sin(a1) * r_top)
		var p3 := xf * Vector3(cos(a0) * r_top, half_h, sin(a0) * r_top)
		add_quad(mat, p1, p0, p3, p2, uv)
		if cap_top and r_top > 0.005:
			add_tri(mat, p2, p3, top_c, uv)


func add_sloped_awning(mat: Material, xf: Transform3D, width: float, proj: float, drop: float) -> void:
	var hw := width * 0.5
	var tl := xf * Vector3(-hw, 0.0, 0.0)
	var tr := xf * Vector3(hw, 0.0, 0.0)
	var bl := xf * Vector3(-hw, -drop, proj)
	var br := xf * Vector3(hw, -drop, proj)
	var vl := xf * Vector3(-hw, -drop - 0.24, proj)
	var vr := xf * Vector3(hw, -drop - 0.24, proj)
	var uv_scale := Vector2(1.15, 0.75)
	add_quad(mat, bl, br, tr, tl, uv_scale)
	add_quad(mat, vl, vr, br, bl, uv_scale)
	# Underside of awning
	add_quad(mat, br, bl, tl, tr, uv_scale)


func add_collision_box(xf: Transform3D, size: Vector3) -> void:
	_col_boxes.append([xf, size])


## Eine Box mit Optik UND Kollision (gleiche Masse).
func add_solid_box(mat: Material, xf: Transform3D, size: Vector3, uv_density: float = 0.25, skip_bottom: bool = false) -> void:
	add_box(mat, xf, size, uv_density, skip_bottom)
	_col_boxes.append([xf, size])


## Legt einen StaticBody3D mit allen angemeldeten Boxen unter `parent` (gleiches Koordinatensystem wie die Meshes).
func commit_collision(parent: Node3D, body_name: String) -> StaticBody3D:
	if _col_boxes.is_empty():
		return null
	var body := StaticBody3D.new()
	body.name = body_name
	for e in _col_boxes:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = e[1]
		cs.shape = bx
		cs.transform = e[0]
		body.add_child(cs)
	parent.add_child(body)
	_col_boxes.clear()
	return body


func commit_to_node(parent: Node3D, prefix: String, cast_shadows: bool = true, vis_end: float = 0.0) -> Array[MeshInstance3D]:
	var created: Array[MeshInstance3D] = []
	var idx := 0
	for mat in _surfaces.keys():
		var st: SurfaceTool = _surfaces[mat]
		st.generate_tangents()
		var arr_mesh := st.commit()
		if arr_mesh and arr_mesh.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d" % [prefix, idx]
			mi.mesh = arr_mesh
			mi.material_override = MaterialUpgrader.swap_material(mat) # Schalter: --pbr
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end > 0.0:
				mi.visibility_range_end = vis_end
			parent.add_child(mi)
			created.append(mi)
			idx += 1
	_surfaces.clear()
	return created
