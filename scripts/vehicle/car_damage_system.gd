class_name CarDamageSystem
extends Node3D
## Real 3D Procedural Vehicle Damage System for Moonlight Society.
## Replaces improvised block overlays with:
## - True 3D crumpled sheet-metal vertex deformation (16 independent chassis-local impact sites)
## - Per-pixel bent metallic/clearcoat reflection normals across every dent & crease
## - Directional multi-layer paint scratches (clearcoat scuff -> matte primer -> bare gleaming steel + grime)
## - Coherent bumper/carbon trim crumpling & scuffing
## - Procedural Voronoi spiderweb shattered glass on windshields & windows
## - Per-side individual headlight breakage, exact-point debris/sparks & car-accurate engine steam/smoke

const BODY_SHADER_PATH := "res://shaders/car_body_damage.gdshader"
const GLASS_SHADER_PATH := "res://shaders/car_glass_damage.gdshader"
const MAX_DENTS := 16
const MAX_GLASS_CRACKS := 6

static var _body_shader: Shader
static var _glass_shader: Shader

var body_damage_mat: ShaderMaterial
var trim_damage_mat: ShaderMaterial
var glass_damage_mat: ShaderMaterial

var _car_id: String = ""
var _chassis_root: Node3D
var _dents: Array[Dictionary] = [] # [{pos, rad, dir, depth, scrape_dir, scrape_len, scratch, seed}]
var _glass_cracks: Array[Vector4] = []
var _seed_counter: float = 1.0

var left_headlight_dmg: float = 0.0
var right_headlight_dmg: float = 0.0
var _hood_smoke: GPUParticles3D
var _debris_emitter: GPUParticles3D
var _car_bounds_half: Vector3 = Vector3(0.98, 0.65, 2.24)
var _wheel_zones: Array[Vector4] = [
	Vector4(-0.92, 0.35, -1.32, 0.42),
	Vector4(0.92, 0.35, -1.32, 0.42),
	Vector4(-0.95, 0.35, 1.38, 0.42),
	Vector4(0.95, 0.35, 1.38, 0.42),
]


static func _ensure_shaders() -> void:
	if _body_shader == null:
		_body_shader = load(BODY_SHADER_PATH) as Shader
	if _glass_shader == null:
		_glass_shader = load(GLASS_SHADER_PATH) as Shader


func setup_for_car(
	car_id: String,
	chassis_root: Node3D,
	body_mat_ref: Material,
	carbon_mat_ref: Material,
	glass_mat_ref: Material,
	wheel_pivots: Array[Node3D],
	excluded_roots: Array[Node],
	paint_info: Dictionary,
	y_shift: float = 0.0
) -> void:
	_ensure_shaders()
	_car_id = car_id
	_chassis_root = chassis_root

	var is_compact := (car_id == "peugeot_106_rallye")
	_car_bounds_half = Vector3(0.79, 0.68, 1.84) if is_compact else Vector3(1.01, 0.64, 2.26)

	# 1. Build 3 shared ShaderMaterials (Painted Body, Carbon/Plastic Trim, Automotive Glass)
	body_damage_mat = ShaderMaterial.new()
	body_damage_mat.shader = _body_shader
	body_damage_mat.set_shader_parameter("surface_kind", 0)
	update_paint(paint_info)

	trim_damage_mat = ShaderMaterial.new()
	trim_damage_mat.shader = _body_shader
	trim_damage_mat.set_shader_parameter("surface_kind", 1)
	trim_damage_mat.set_shader_parameter("paint_color", Color(0.085, 0.088, 0.10, 1.0))
	trim_damage_mat.set_shader_parameter("paint_metallic", 0.18)
	trim_damage_mat.set_shader_parameter("paint_roughness", 0.44)
	trim_damage_mat.set_shader_parameter("paint_clearcoat", 0.35)
	trim_damage_mat.set_shader_parameter("paint_clearcoat_roughness", 0.18)
	trim_damage_mat.set_shader_parameter("paint_emission", Color.BLACK)
	trim_damage_mat.set_shader_parameter("paint_emission_energy", 0.0)

	glass_damage_mat = ShaderMaterial.new()
	glass_damage_mat.shader = _glass_shader
	glass_damage_mat.set_shader_parameter("glass_color", Color(0.025, 0.032, 0.052, 1.0))
	glass_damage_mat.set_shader_parameter("glass_metallic", 0.52)
	glass_damage_mat.set_shader_parameter("glass_roughness", 0.04)

	# 2. Measure exact wheel-arch centers in chassis_root meters so crushed fenders never swallow tires
	var wz_r := 0.36 if is_compact else 0.42
	if wheel_pivots.size() >= 4:
		for i in range(4):
			if is_instance_valid(wheel_pivots[i]):
				var wxf := _get_relative_xf(wheel_pivots[i], chassis_root)
				var wp := wxf.origin
				_wheel_zones[i] = Vector4(wp.x, wp.y + y_shift, wp.z, wz_r)
	else:
		var wx := 0.72 if is_compact else 0.94
		var wz := 1.24 if is_compact else 1.36
		_wheel_zones = [
			Vector4(-wx, 0.34, -wz, wz_r),
			Vector4(wx, 0.34, -wz, wz_r),
			Vector4(-wx, 0.34, wz, wz_r),
			Vector4(wx, 0.34, wz, wz_r),
		]

	# 3. Auto-discover exterior body, bumper trim & window meshes and bind exact static m2c/c2m matrices!
	var exclude_set: Array[Node] = []
	for ex in excluded_roots:
		if ex != null and is_instance_valid(ex):
			exclude_set.append(ex)
	for wp in wheel_pivots:
		if wp != null and is_instance_valid(wp):
			exclude_set.append(wp)

	for node in chassis_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi or not mi.mesh or _is_under_any(mi, exclude_set):
			continue
		var nm := mi.name.to_lower()
		# Never deform lights, decals, halos, beams, flames, wheels, or interior steering meshes
		if "wheel" in nm or "tire" in nm or "tyre" in nm or "rim" in nm or "steer" in nm or "flame" in nm or "halo" in nm or "beam" in nm or "shadow" in nm:
			continue

		var matched_any := false
		var matched_glass := false

		if mi.material_override != null:
			if mi.material_override == body_mat_ref:
				mi.material_override = body_damage_mat
				matched_any = true
			elif mi.material_override == carbon_mat_ref:
				mi.material_override = trim_damage_mat
				matched_any = true
			elif mi.material_override == glass_mat_ref:
				mi.material_override = glass_damage_mat
				matched_any = true
				matched_glass = true
		else:
			for s in range(mi.mesh.get_surface_count()):
				var ov := mi.get_surface_override_material(s)
				var src_mat := mi.mesh.surface_get_material(s)
				var mname := src_mat.resource_name.to_lower() if src_mat else ""

				if ov == body_mat_ref or "paint_material" in mname or mname == "body_paint" or "carclr" in mname or mname == "mt_body":
					mi.set_surface_override_material(s, body_damage_mat)
					matched_any = true
				elif ov == glass_mat_ref or (("window" in mname or "windscreen" in mname or "glass" in mname) and not ("red_glass" in mname or "drl" in mname or "light" in mname or "lamp" in mname)):
					mi.set_surface_override_material(s, glass_damage_mat)
					matched_any = true
					matched_glass = true
				elif ov == carbon_mat_ref or ("carbon" in mname and not ("interior" in mname or "steer" in mname)) or ("plastics" in mname and not ("interior" in mname or "steer" in mname)):
					mi.set_surface_override_material(s, trim_damage_mat)
					matched_any = true

		if matched_any:
			_bake_instance_xform(mi, chassis_root, y_shift)

	# 4. Build realistic car-accurate engine steam/smoke + impact paint/metal debris particles
	_build_particles(car_id)

	# 5. Push current damage arrays (clean or restored from previous state)
	_sync_shader_uniforms()


func update_paint(paint_info: Dictionary) -> void:
	if not body_damage_mat:
		return
	var paint_col: Color = paint_info.get("color", Color(0.18, 0.04, 0.34))
	body_damage_mat.set_shader_parameter("paint_color", paint_col)
	body_damage_mat.set_shader_parameter("paint_metallic", float(paint_info.get("metallic", 0.85)))
	body_damage_mat.set_shader_parameter("paint_roughness", float(paint_info.get("roughness", 0.14)))
	body_damage_mat.set_shader_parameter("paint_clearcoat", 1.0)
	body_damage_mat.set_shader_parameter("paint_clearcoat_roughness", 0.04)
	body_damage_mat.set_shader_parameter("paint_emission", Color.BLACK)
	body_damage_mat.set_shader_parameter("paint_emission_energy", 0.0)


func apply_impact(
	car_local_pos: Vector3,
	car_local_inward_dir: Vector3,
	impact_speed: float,
	scrape_dir: Vector3,
	scrape_speed: float
) -> void:
	# Project raw physics box contact cleanly onto exterior car bodywork shell
	var pos := _clamp_to_body_shell(car_local_pos)
	var inward := car_local_inward_dir.normalized() if car_local_inward_dir.length_squared() > 0.001 else Vector3(-pos.x, -0.15, -pos.z).normalized()
	var s_dir := scrape_dir.normalized() if scrape_dir.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)

	# Pure grazing wall scrape -> deep long directional scratches (Kratzer) with subtle crease
	# Hard frontal/corner/side collision -> real crumpled inward 3D Beule + scratches!
	var hard_fac := clampf((impact_speed - 3.0) / 17.0, 0.0, 1.0)
	var scrape_fac := clampf((scrape_speed - 2.5) / 18.0, 0.0, 1.0)
	var dent_depth := clampf(hard_fac * 0.112 + scrape_fac * 0.015, 0.012, 0.122)
	var dent_rad := clampf(0.34 + hard_fac * 0.42 + scrape_fac * 0.12, 0.32, 0.82)
	var scrape_len := clampf(0.42 + scrape_fac * 1.30 + hard_fac * 0.35, 0.38, 1.85)
	var scratch_inten := clampf(0.50 + maxf(hard_fac, scrape_fac) * 0.50, 0.48, 1.0)

	# Merge with an existing nearby dent to build progressively deeper crunches instead of wasting slots
	var merged := false
	for i in range(_dents.size()):
		var d: Dictionary = _dents[i]
		if (d["pos"] as Vector3).distance_to(pos) < 0.34:
			d["depth"] = minf(0.23, float(d["depth"]) + dent_depth * 0.62)
			d["rad"] = minf(0.96, maxf(float(d["rad"]), dent_rad) + 0.05)
			d["scrape_len"] = minf(1.90, maxf(float(d["scrape_len"]), scrape_len) + 0.12)
			d["scratch"] = minf(1.0, float(d["scratch"]) + 0.25)
			d["dir"] = ((d["dir"] as Vector3) * 0.65 + inward * 0.35).normalized()
			merged = true
			break

	if not merged:
		_seed_counter += 1.37
		var entry := {
			"pos": pos,
			"rad": dent_rad,
			"dir": inward,
			"depth": dent_depth,
			"scrape_dir": s_dir,
			"scrape_len": scrape_len,
			"scratch": scratch_inten,
			"seed": _seed_counter,
		}
		if _dents.size() < MAX_DENTS:
			_dents.append(entry)
		else:
			# Replace shallowest older dent so dramatic new impacts always register visibly!
			var weakest_idx := 0
			var weakest_score := 999.0
			for i in range(_dents.size()):
				var sc := float(_dents[i]["depth"]) * 3.0 + float(_dents[i]["scratch"]) * 0.3
				if sc < weakest_score:
					weakest_score = sc
					weakest_idx = i
			_dents[weakest_idx] = entry

	# Real per-side headlight damage from front-left / front-right impacts!
	if pos.z < -_car_bounds_half.z * 0.48:
		var hl_hit := clampf(hard_fac * 0.82 + 0.15, 0.0, 1.0)
		if pos.x <= 0.18:
			left_headlight_dmg = minf(1.0, left_headlight_dmg + hl_hit)
		if pos.x >= -0.18:
			right_headlight_dmg = minf(1.0, right_headlight_dmg + hl_hit)

	# Spiderweb glass cracking on hard front/side/rear impacts near windshield or windows!
	if hard_fac > 0.30 or (pos.y > 0.72 and impact_speed > 5.0):
		_register_glass_crack(pos, hard_fac)

	# Burst metallic paint chips & glass shards right from the exact 3D impact point!
	if _debris_emitter and is_instance_valid(_debris_emitter) and (hard_fac > 0.18 or scrape_fac > 0.35):
		_debris_emitter.position = pos
		var pm := _debris_emitter.process_material as ParticleProcessMaterial
		if pm:
			pm.direction = (-inward + Vector3(0.0, 0.55, 0.0)).normalized()
		_debris_emitter.restart()
		_debris_emitter.emitting = true

	_sync_shader_uniforms()


func update_health_effects(health_pct: float) -> void:
	if _hood_smoke and is_instance_valid(_hood_smoke):
		var damaged := health_pct < 56.0
		_hood_smoke.emitting = damaged
		if damaged:
			var pm := _hood_smoke.process_material as ParticleProcessMaterial
			if pm:
				# Crisp white radiator steam (30-56%) -> darker oil/engine smoke (<30%)
				pm.color = Color(0.14, 0.14, 0.16, 0.76) if health_pct < 30.0 else Color(0.86, 0.89, 0.94, 0.50)
			_hood_smoke.amount_ratio = clampf((58.0 - health_pct) / 48.0, 0.25, 1.0)


func repair_all() -> void:
	_dents.clear()
	_glass_cracks.clear()
	left_headlight_dmg = 0.0
	right_headlight_dmg = 0.0
	if _hood_smoke and is_instance_valid(_hood_smoke):
		_hood_smoke.emitting = false
	_sync_shader_uniforms()


func export_state() -> Dictionary:
	return {
		"dents": _dents.duplicate(true),
		"glass_cracks": _glass_cracks.duplicate(),
		"left_hl": left_headlight_dmg,
		"right_hl": right_headlight_dmg,
		"seed": _seed_counter,
	}


func import_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	_dents = (state.get("dents", []) as Array).duplicate(true)
	_glass_cracks.clear()
	for gc in state.get("glass_cracks", []):
		if gc is Vector4:
			_glass_cracks.append(gc)
	left_headlight_dmg = float(state.get("left_hl", 0.0))
	right_headlight_dmg = float(state.get("right_hl", 0.0))
	_seed_counter = float(state.get("seed", 1.0))
	_sync_shader_uniforms()


func get_dent_count() -> int:
	return _dents.size()


func get_glass_crack_count() -> int:
	return _glass_cracks.size()


func _register_glass_crack(hit_pos: Vector3, hard_fac: float) -> void:
	# Map impact onto nearest realistic glass zone (windshield, side window, rear glass)
	var is_compact := (_car_id == "peugeot_106_rallye")
	var gp := hit_pos
	if hit_pos.z < -0.55:
		# Front crash propagates stress fracture into lower windshield corner!
		gp = Vector3(clampf(hit_pos.x * 0.65, -0.58, 0.58), 1.02 if is_compact else 0.92, -0.78 if is_compact else -0.92)
	elif hit_pos.z > 0.75:
		gp = Vector3(clampf(hit_pos.x * 0.62, -0.55, 0.55), 1.08 if is_compact else 0.94, 0.98 if is_compact else 0.96)
	else:
		gp = Vector3(signf(hit_pos.x) * (0.68 if is_compact else 0.78), 1.06 if is_compact else 0.94, clampf(hit_pos.z, -0.45, 0.55))

	var rad := clampf(0.26 + hard_fac * 0.34, 0.24, 0.62)
	for i in range(_glass_cracks.size()):
		var cur := _glass_cracks[i]
		if Vector3(cur.x, cur.y, cur.z).distance_to(gp) < 0.28:
			_glass_cracks[i] = Vector4(cur.x, cur.y, cur.z, minf(0.72, cur.w + 0.12))
			return
	if _glass_cracks.size() < MAX_GLASS_CRACKS:
		_glass_cracks.append(Vector4(gp.x, gp.y, gp.z, rad))
	else:
		_glass_cracks[0] = Vector4(gp.x, gp.y, gp.z, rad)


func _clamp_to_body_shell(p: Vector3) -> Vector3:
	var hx := _car_bounds_half.x
	var hz := _car_bounds_half.z
	var cx := clampf(p.x, -hx, hx)
	var cy := clampf(p.y, 0.28, 1.15)
	var cz := clampf(p.z, -hz, hz)
	# Snap softly onto outer perimeter shell if collider reported an interior point
	var nx := absf(cx) / maxf(hx, 0.1)
	var nz := absf(cz) / maxf(hz, 0.1)
	if maxf(nx, nz) < 0.72:
		if nx >= nz:
			cx = signf(cx if absf(cx) > 0.01 else 1.0) * hx * 0.95
		else:
			cz = signf(cz if absf(cz) > 0.01 else -1.0) * hz * 0.95
	return Vector3(cx, cy, cz)


func _sync_shader_uniforms() -> void:
	var pos_rad: Array[Vector4] = []
	var dir_amp: Array[Vector4] = []
	var scrape_arr: Array[Vector4] = []
	var meta_arr: Array[Vector4] = []
	pos_rad.resize(MAX_DENTS)
	dir_amp.resize(MAX_DENTS)
	scrape_arr.resize(MAX_DENTS)
	meta_arr.resize(MAX_DENTS)

	for i in range(MAX_DENTS):
		if i < _dents.size():
			var d: Dictionary = _dents[i]
			var p: Vector3 = d["pos"]
			var dr: Vector3 = d["dir"]
			var sd: Vector3 = d["scrape_dir"]
			pos_rad[i] = Vector4(p.x, p.y, p.z, float(d["rad"]))
			dir_amp[i] = Vector4(dr.x, dr.y, dr.z, float(d["depth"]))
			scrape_arr[i] = Vector4(sd.x, sd.y, sd.z, float(d["scrape_len"]))
			meta_arr[i] = Vector4(float(d["scratch"]), float(d["seed"]), 0.0, 0.0)
		else:
			pos_rad[i] = Vector4.ZERO
			dir_amp[i] = Vector4.ZERO
			scrape_arr[i] = Vector4(0.0, 0.0, 1.0, 0.5)
			meta_arr[i] = Vector4.ZERO

	for sm in [body_damage_mat, trim_damage_mat]:
		if sm:
			sm.set_shader_parameter("dent_count", _dents.size())
			sm.set_shader_parameter("dent_pos_rad", pos_rad)
			sm.set_shader_parameter("dent_dir_amp", dir_amp)
			sm.set_shader_parameter("dent_scrape", scrape_arr)
			sm.set_shader_parameter("dent_meta", meta_arr)
			sm.set_shader_parameter("wheel_zones", _wheel_zones)

	var g_arr: Array[Vector4] = []
	g_arr.resize(MAX_GLASS_CRACKS)
	for i in range(MAX_GLASS_CRACKS):
		g_arr[i] = _glass_cracks[i] if i < _glass_cracks.size() else Vector4.ZERO
	if glass_damage_mat:
		glass_damage_mat.set_shader_parameter("crack_count", _glass_cracks.size())
		glass_damage_mat.set_shader_parameter("glass_hits", g_arr)


func _bake_instance_xform(mi: MeshInstance3D, ancestor: Node3D, y_shift: float = 0.0) -> void:
	var m := _get_relative_xf(mi, ancestor)
	var bx := m.basis.x
	var by := m.basis.y
	var bz := m.basis.z
	var o := m.origin
	mi.set_instance_shader_parameter("m2c_r0", Vector4(bx.x, by.x, bz.x, o.x))
	mi.set_instance_shader_parameter("m2c_r1", Vector4(bx.y, by.y, bz.y, o.y + y_shift))
	mi.set_instance_shader_parameter("m2c_r2", Vector4(bx.z, by.z, bz.z, o.z))
	var mi_inv := m.affine_inverse()
	var ix := mi_inv.basis.x
	var iy := mi_inv.basis.y
	var iz := mi_inv.basis.z
	mi.set_instance_shader_parameter("c2m_r0", Vector3(ix.x, iy.x, iz.x))
	mi.set_instance_shader_parameter("c2m_r1", Vector3(ix.y, iy.y, iz.y))
	mi.set_instance_shader_parameter("c2m_r2", Vector3(ix.z, iy.z, iz.z))


func _build_particles(car_id: String) -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()

	var is_mid_engine := (car_id == "ferrari_f8_lbwk" or car_id == "lamborghini_aventador" or car_id == "aston_martin_valhalla" or car_id == "huracan_falcon")
	var is_compact := (car_id == "peugeot_106_rallye")
	var smoke_pos := Vector3(0.0, 0.88, 1.12) if is_mid_engine else Vector3(0.0, 0.86, -1.22 if is_compact else -1.52)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.82, 0.82)
	quad.material = MaterialLibrary.get_tire_smoke_material()

	_hood_smoke = GPUParticles3D.new()
	_hood_smoke.name = "EngineDamageSteam"
	_hood_smoke.position = smoke_pos
	_hood_smoke.local_coords = false
	_hood_smoke.amount = 34
	_hood_smoke.lifetime = 1.35
	_hood_smoke.emitting = false
	_hood_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hood_smoke.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 10, 16))
	_hood_smoke.draw_pass_1 = quad

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.48, 0.06, 0.32)
	pm.direction = Vector3(0.0, 1.0, 0.30)
	pm.spread = 26.0
	pm.initial_velocity_min = 1.1
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.0, 1.15, 0.0)
	pm.scale_min = 0.55
	pm.scale_max = 1.35
	pm.color = Color(0.86, 0.89, 0.94, 0.50)
	_hood_smoke.process_material = pm
	add_child(_hood_smoke)

	# Flying metallic paint-flake / glass-shard impact debris emitter
	var chip_mesh := BoxMesh.new()
	chip_mesh.size = Vector3(0.045, 0.012, 0.055)
	var chip_mat := StandardMaterial3D.new()
	chip_mat.albedo_color = Color(0.76, 0.80, 0.86)
	chip_mat.metallic = 0.85
	chip_mat.roughness = 0.25
	chip_mesh.material = chip_mat

	_debris_emitter = GPUParticles3D.new()
	_debris_emitter.name = "ImpactDebris"
	_debris_emitter.local_coords = false
	_debris_emitter.one_shot = true
	_debris_emitter.explosiveness = 0.94
	_debris_emitter.amount = 24
	_debris_emitter.lifetime = 0.95
	_debris_emitter.emitting = false
	_debris_emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debris_emitter.visibility_aabb = AABB(Vector3(-10, -4, -10), Vector3(20, 10, 20))
	_debris_emitter.draw_pass_1 = chip_mesh

	var dpm := ParticleProcessMaterial.new()
	dpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	dpm.emission_sphere_radius = 0.18
	dpm.direction = Vector3(0.0, 0.7, -1.0)
	dpm.spread = 65.0
	dpm.initial_velocity_min = 4.0
	dpm.initial_velocity_max = 11.5
	dpm.gravity = Vector3(0.0, -14.0, 0.0)
	dpm.angular_velocity_min = -360.0
	dpm.angular_velocity_max = 360.0
	dpm.scale_min = 0.65
	dpm.scale_max = 1.55
	_debris_emitter.process_material = dpm
	add_child(_debris_emitter)


static func _get_relative_xf(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _is_under_any(node: Node, roots: Array[Node]) -> bool:
	var cur: Node = node
	while cur:
		if cur in roots:
			return true
		cur = cur.get_parent()
	return false
