class_name TrafficCar
extends RigidBody3D
## Full RigidBody3D NPC Traffic Vehicle for Midnight Society with the SAME
## collision physics & 4-zone damage model as the Player's CarController!
## Features:
## - True RigidBody3D mass, momentum transfer, 4-wheel RayCast road alignment & zero-bounce suspension
## - Identical 4-zone Vehicle Damage Model (0..100% health, CollisionSparks, dark dent overlays,
##   HoodDamageSmoke steam/smoke, flickering right headlight at >50% front damage)
## - Real LED Headlights, dynamic Red Brake Lights, and blinking Amber Turn Signals / Hazard Lights
## - Shared multi-surface batched ArrayMesh templates for 60 FPS on Apple Silicon M4!

signal impact_occurred(world_pos: Vector3, intensity: float)

enum NavState {
	ROAD,
	YIELD_ENTRY,
	ROUNDABOUT,
}

enum BlinkerMode {
	OFF = 0,
	LEFT = 1,
	RIGHT = 2,
	HAZARD = 3,
}

const WHEEL_OFFSETS: Array[Vector3] = [
	Vector3(-0.88, 0.55, -1.36),
	Vector3(0.88, 0.55, -1.36),
	Vector3(-0.90, 0.55, 1.38),
	Vector3(0.90, 0.55, 1.38),
]

const MODEL_SPECS: Dictionary = {
	"vw_atlas": {
		"path": "res://assets/models/traffic/volkswagen_atlas_teramont_cross_sport_2025.glb",
		"mass": 1840.0,
		"scale": 1.0,
		"rot_y": 0.0,
		# Offset y = -0.346 puts tire bottom flush on asphalt when RigidBody origin rides at ground_y + 0.35!
		"offset": Vector3(0.053, -0.346, -0.026),
		"paint_tokens": ["azul_kingfisher"],
		"headlight_pos": [Vector3(-0.74, 0.59, -2.30), Vector3(0.74, 0.59, -2.30)],
		"taillight_pos": [Vector3(-0.70, 0.63, 2.34), Vector3(0.70, 0.63, 2.34)],
		"blinker_l": [Vector3(-0.84, 0.57, -2.26), Vector3(-0.82, 0.62, 2.30)],
		"blinker_r": [Vector3(0.84, 0.57, -2.26), Vector3(0.82, 0.62, 2.30)],
		"collider_size": Vector3(2.10, 0.92, 4.82),
		"collider_y": 0.62,
	},
	"audi_rs4": {
		"path": "res://assets/models/traffic/2013_audi_rs4_avant.glb",
		"mass": 1660.0,
		"scale": 100.0,
		"rot_y": PI,
		"offset": Vector3(0.0, -0.345, 0.0),
		"paint_tokens": ["car_paint"],
		"headlight_pos": [Vector3(-0.66, 0.37, -2.18), Vector3(0.66, 0.37, -2.18)],
		"taillight_pos": [Vector3(-0.56, 0.49, 2.16), Vector3(0.56, 0.49, 2.16)],
		"blinker_l": [Vector3(-0.74, 0.37, -2.12), Vector3(-0.68, 0.49, 2.14)],
		"blinker_r": [Vector3(0.74, 0.37, -2.12), Vector3(0.68, 0.49, 2.14)],
		"collider_size": Vector3(1.98, 0.78, 4.62),
		"collider_y": 0.56,
	},
}

const SKIP_INTERIOR_TOKENS: Array[String] = [
	"airbag", "leather", "int_carpet", "int_seatbelt", "stitching",
	"speaker", "sun_visor", "display_", "ambilight", "nubs_round",
	"roofliner", "pillars_dark", "windows_int", "cross_sport_my24_text",
]

const EURO_TRAFFIC_PAINTS: Array[Color] = [
	Color(0.44, 0.46, 0.49), # Audi Nardo Grey
	Color(0.74, 0.76, 0.80), # Reflex Silver Metallic
	Color(0.08, 0.09, 0.11), # Deep Black Pearl
	Color(0.11, 0.21, 0.42), # Navarra Blue Metallic
	Color(0.58, 0.10, 0.13), # Misano Red Pearl
	Color(0.84, 0.85, 0.87), # Glacier White Metallic
	Color(0.12, 0.24, 0.18), # Goodwood Dark Forest Green
	Color(0.24, 0.26, 0.30), # Daytona Anthracite Metallic
]

static var _template_cache: Dictionary = {}

# Navigation & Traffic Rule State (driven by TrafficManager)
var model_id: String = "audi_rs4"
var nav_state: int = NavState.ROAD
var current_edge_id: int = 0
var edge_dist: float = 0.0
var current_plaza_id: int = -1
var roundabout_angle: float = 0.0
var roundabout_travelled: float = 0.0
var target_exit_edge_id: int = -1
var yield_wait_timer: float = 0.0
var is_yielding: bool = false
var speed_factor: float = 1.0
var blinker_mode: int = BlinkerMode.OFF

# Vehicle Physics & Damage Model State (identical architecture to CarController!)
var forward_speed: float = 0.0
var speed_kmh: float = 0.0
var is_braking: bool = false
var car_health: float = 100.0
var zone_damage: Dictionary = {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
var crash_recovery_timer: float = 0.0

var _raycasts: Array[RayCast3D] = []
var _mesh_instance: MeshInstance3D
var _wheel_pivots: Array[Node3D] = [] # [FL, FR, RL, RR]
var _wheel_spinners: Array[MeshInstance3D] = []
var _wheel_radius: float = 0.36
var _wheel_spin: float = 0.0
var _smooth_steer: float = 0.0
var _taillight_mat: StandardMaterial3D
var _blinker_l_mat: StandardMaterial3D
var _blinker_r_mat: StandardMaterial3D
var _headlight_spot: SpotLight3D
var _headlight_halos: Array[MeshInstance3D] = []
var _damage_system: CarDamageSystem
var _spark_emitter: GPUParticles3D
var _hood_smoke: GPUParticles3D
var _paint_mat_ref: StandardMaterial3D
var _paint_color_val: Color = Color(0.7, 0.7, 0.72)
var _prev_horiz_vel: Vector3 = Vector3.ZERO
var _damage_cooldown: float = 0.8
var _damage_front_ratio: float = 0.0
var _smooth_yaw_rate: float = 0.0

# --- Fahrer & Fahrdynamik (organisches Fahren: Fahrradmodell + IDM-Folgeverhalten) ---
const WHEELBASE: float = 2.8
const MAX_STEER: float = 0.55          # rad (~31 Grad)
var skill: float = 0.9                 # 0 = Fahranfaenger, 1 = Profi
var is_highway: bool = false
var cur_path: Dictionary = {}          # aktueller Pfad (Strassen-Spur, Kreisel-Verbinder oder Autobahn-Schleife)
var next_path: Dictionary = {}
var path_d: float = 0.0                # Fortschritt auf cur_path in Metern
var drv_accel: float = 2.6             # Komfort-Beschleunigung m/s2
var drv_brake: float = 3.0             # Komfort-Bremsung m/s2
var drv_plan_brake: float = 2.4        # mit dieser Bremsung wird vor Kurven vorausgeplant
var drv_lat_g: float = 3.4             # tolerierte Querbeschleunigung in Kurven m/s2
var drv_time_gap: float = 1.3          # Folgeabstand in Sekunden
var drv_look: float = 0.55             # Vorausschau-Faktor (Sekunden)
var drv_wobble: float = 0.1            # seitliches Pendeln in Metern
var drv_wobble_hz: float = 0.2
var drv_wobble_phase: float = 0.0
var drv_lane_bias: float = 0.0
var drv_forgets_blinker: bool = false
var plan_speed: float = 10.0
var stuck_timer: float = 0.0
var lost_timer: float = 0.0
var spawn_speed: float = 0.0
var _steer: float = 0.0                # Lenkwinkel, positiv = links
var _accel_cmd: float = 0.0
var _life_t: float = 0.0


static func clear_template_cache() -> void:
	_template_cache.clear()


static func _get_or_build_template(m_id: String) -> Dictionary:
	if _template_cache.has(m_id):
		return _template_cache[m_id]

	var spec: Dictionary = MODEL_SPECS.get(m_id, MODEL_SPECS["audi_rs4"])
	var ps := load(str(spec["path"])) as PackedScene
	if not ps:
		return {}

	var root := ps.instantiate() as Node3D
	var norm_xf := Transform3D(
		Basis(Vector3.UP, float(spec["rot_y"])).scaled(Vector3.ONE * float(spec["scale"])),
		spec["offset"] as Vector3
	)
	var paint_tokens: Array = spec["paint_tokens"]
	var mat_groups: Dictionary = {}
	var wheel_entries: Array[Array] = [[], [], [], []] # [FL, FR, RL, RR]
	_collect_exterior_surfaces(root, norm_xf, m_id, paint_tokens, mat_groups, wheel_entries)

	var merged := ArrayMesh.new()
	var paint_surfaces: Array[int] = []
	for key in mat_groups.keys():
		var grp: Dictionary = mat_groups[key]
		var st: SurfaceTool = grp["st"]
		var mat: Material = grp["mat"]
		if mat:
			st.set_material(mat)
		var prev_cnt := merged.get_surface_count()
		st.commit(merged)
		if merged.get_surface_count() > prev_cnt and bool(grp["is_paint"]):
			paint_surfaces.append(prev_cnt)

	# Build 4 shared centered wheel ArrayMeshes [FL, FR, RL, RR] so every NPC spins & steers real 3D wheels!
	var wheel_templates: Array[Dictionary] = []
	var avg_radius := 0.36
	var rad_count := 0
	for wi in range(4):
		var entries: Array = wheel_entries[wi]
		if entries.is_empty():
			wheel_templates.append({})
			continue
		# Compute exact geometric wheel center & tire radius from tire mesh bounds (or union of parts)
		var hub_pos := Vector3.ZERO
		var found_tire := false
		var w_rad := 0.36
		for e in entries:
			if bool(e["is_tire"]):
				var b: AABB = e["aabb"]
				hub_pos = b.get_center()
				w_rad = maxf(0.24, b.size.y * 0.5)
				found_tire = true
				break
		if not found_tire:
			var ubox: AABB = entries[0]["aabb"]
			for e in entries:
				ubox = ubox.merge(e["aabb"] as AABB)
			hub_pos = ubox.get_center()
			w_rad = maxf(0.24, ubox.size.y * 0.5)
		avg_radius = (avg_radius * float(rad_count) + w_rad) / float(rad_count + 1)
		rad_count += 1

		var w_groups: Dictionary = {}
		var recenter_xf := Transform3D(Basis.IDENTITY, -hub_pos)
		for e in entries:
			var wmi: MeshInstance3D = e["mi"]
			var wxf: Transform3D = recenter_xf * (e["xf"] as Transform3D)
			for si in range(wmi.mesh.get_surface_count()):
				var mat := wmi.get_active_material(si)
				var gkey := str(mat.get_instance_id() if mat else 0)
				if not w_groups.has(gkey):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					w_groups[gkey] = {"st": st, "mat": mat}
				(w_groups[gkey]["st"] as SurfaceTool).append_from(wmi.mesh, si, wxf)

		var w_mesh := ArrayMesh.new()
		for gk in w_groups.keys():
			var wg: Dictionary = w_groups[gk]
			var wst: SurfaceTool = wg["st"]
			if wg["mat"]:
				wst.set_material(wg["mat"] as Material)
			wst.commit(w_mesh)

		wheel_templates.append({"mesh": w_mesh, "hub": hub_pos, "radius": w_rad})

	root.free()

	var tpl := {
		"mesh": merged,
		"paint_surfaces": paint_surfaces,
		"wheels": wheel_templates,
		"wheel_radius": avg_radius,
	}
	_template_cache[m_id] = tpl
	return tpl


static func _classify_wheel_slot(m_id: String, node_name: String, parent_name: String) -> int:
	if m_id == "vw_atlas":
		var p := parent_name.to_lower()
		if ("rim_" in p) or ("tire_" in p) or ("brake_disc_" in p):
			if "_fl" in p:
				return 0
			elif "_fr" in p:
				return 1
			elif "_rl" in p:
				return 2
			elif "_rr" in p:
				return 3
	elif m_id == "audi_rs4":
		var full := (node_name + " " + parent_name).to_lower()
		if "wheelfl" in full:
			return 0
		elif "wheelfr" in full:
			return 1
		elif "wheelrl" in full:
			return 2
		elif "wheelrr" in full:
			return 3
	return -1


static func _world_aabb(mesh: Mesh, xf: Transform3D) -> AABB:
	var aabb := mesh.get_aabb()
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for i in range(8):
		var p := xf * aabb.get_endpoint(i)
		mn = mn.min(p)
		mx = mx.max(p)
	return AABB(mn, mx - mn)


static func _collect_exterior_surfaces(node: Node, acc_xf: Transform3D, m_id: String, paint_tokens: Array, mat_groups: Dictionary, wheel_entries: Array[Array]) -> void:
	var nxf := acc_xf
	if node is Node3D:
		nxf = acc_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			var p_name: String = str(mi.get_parent().name) if mi.get_parent() else ""
			var w_slot := _classify_wheel_slot(m_id, str(mi.name), p_name)
			if w_slot >= 0:
				var low_all: String = (str(mi.name) + " " + p_name).to_lower()
				var is_tire: bool = ("tire" in low_all) or ("tyre" in low_all)
				wheel_entries[w_slot].append({
					"mi": mi,
					"xf": nxf,
					"aabb": _world_aabb(mi.mesh, nxf),
					"is_tire": is_tire,
				})
				for ch in node.get_children():
					_collect_exterior_surfaces(ch, nxf, m_id, paint_tokens, mat_groups, wheel_entries)
				return
			for si in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(si)
				var mname := mat.resource_name.to_lower() if mat else ""
				var skip := false
				for tok in SKIP_INTERIOR_TOKENS:
					if tok in mname:
						skip = true
						break
				if skip:
					continue

				var is_paint := false
				for pt in paint_tokens:
					if str(pt) in mname:
						is_paint = true
						break

				var final_mat: Material = mat
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					if "windows_ext" in mname or mname == "glass":
						var gmat := sm.duplicate() as StandardMaterial3D
						gmat.albedo_color = Color(0.04, 0.06, 0.09, 0.92)
						gmat.metallic = 0.35
						gmat.roughness = 0.06
						gmat.clearcoat_enabled = true
						gmat.clearcoat = 0.95
						gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						final_mat = gmat
					elif "glass_red" in mname or "reflector_red" in mname:
						var rmat := sm.duplicate() as StandardMaterial3D
						rmat.emission_enabled = true
						rmat.emission = Color(0.95, 0.06, 0.06)
						rmat.emission_energy_multiplier = 2.4
						final_mat = rmat
					elif "reflector_white" in mname or mname == "glow":
						var wmat := sm.duplicate() as StandardMaterial3D
						wmat.emission_enabled = true
						wmat.emission = Color(0.96, 0.96, 1.0)
						wmat.emission_energy_multiplier = 2.6
						final_mat = wmat

				var gkey: String = ("PAINT" if is_paint else (mname if mname != "" else str(mat.get_instance_id() if mat else 0)))
				if not mat_groups.has(gkey):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					mat_groups[gkey] = {"st": st, "is_paint": is_paint, "mat": final_mat}
				var target_st: SurfaceTool = mat_groups[gkey]["st"]
				target_st.append_from(mi.mesh, si, nxf)

	for ch in node.get_children():
		_collect_exterior_surfaces(ch, nxf, m_id, paint_tokens, mat_groups, wheel_entries)


func setup(m_id: String, paint_idx: int, spd_mult: float = 1.0) -> void:
	add_to_group("vehicle")   # NPCs erkennen so herannahende Fahrzeuge (NPCKnockdown)
	model_id = m_id
	speed_factor = spd_mult
	var spec: Dictionary = MODEL_SPECS.get(m_id, MODEL_SPECS["audi_rs4"])

	# Identical RigidBody3D configuration as CarController!
	mass = float(spec["mass"])
	gravity_scale = 1.0
	linear_damp = 0.0
	angular_damp = 0.0
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = 1
	collision_mask = 1

	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.05
	phys_mat.bounce = 0.04
	physics_material_override = phys_mat

	# Chassis collider elevated above asphalt so tires ride on 4-wheel RayCasts without scraping!
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = spec["collider_size"]
	col.shape = box
	col.position = Vector3(0.0, float(spec["collider_y"]), 0.0)
	add_child(col)

	# 4-wheel RayCasts for exact road-hugging suspension (same as CarController!)
	for i in range(4):
		var rc := RayCast3D.new()
		rc.name = "NPCWheelRay_%d" % i
		rc.position = WHEEL_OFFSETS[i]
		rc.target_position = Vector3(0.0, -1.25, 0.0)
		rc.enabled = true
		rc.exclude_parent = true
		add_child(rc)
		_raycasts.append(rc)

	# Shared batched multi-surface exterior ArrayMesh + individual metallic paint
	var tpl := _get_or_build_template(m_id)
	if not tpl.is_empty():
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "TrafficCarMesh"
		_mesh_instance.mesh = tpl["mesh"]
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_mesh_instance.visibility_range_end = 175.0
		add_child(_mesh_instance)

		var paint_col: Color = EURO_TRAFFIC_PAINTS[posmod(paint_idx, EURO_TRAFFIC_PAINTS.size())]
		_paint_color_val = paint_col
		var paint_mat := StandardMaterial3D.new()
		paint_mat.albedo_color = paint_col
		paint_mat.metallic = 0.65
		paint_mat.roughness = 0.16
		paint_mat.clearcoat_enabled = true
		paint_mat.clearcoat = 0.96
		paint_mat.clearcoat_roughness = 0.07
		_paint_mat_ref = paint_mat
		for s_idx in tpl["paint_surfaces"]:
			_mesh_instance.set_surface_override_material(int(s_idx), paint_mat)

		# Attach 4 real animated spinning & front-steering 3D wheels!
		_wheel_radius = float(tpl.get("wheel_radius", 0.36))
		var w_list: Array = tpl.get("wheels", [])
		for wi in range(mini(4, w_list.size())):
			var wd: Dictionary = w_list[wi]
			if wd.is_empty():
				continue
			var piv := Node3D.new()
			piv.name = "NPCWheelPivot_%d" % wi
			piv.position = wd["hub"] as Vector3
			add_child(piv)

			var spin_mi := MeshInstance3D.new()
			spin_mi.name = "NPCWheelMesh_%d" % wi
			spin_mi.mesh = wd["mesh"] as ArrayMesh
			spin_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spin_mi.visibility_range_end = 155.0
			piv.add_child(spin_mi)

			_wheel_pivots.append(piv)
			_wheel_spinners.append(spin_mi)

	_build_lights_and_blinkers(spec)
	_build_damage_rig(spec)


func _build_lights_and_blinkers(spec: Dictionary) -> void:
	# LED Headlight Halos + Distance-Faded Projector SpotLight3D
	var hl_mat := StandardMaterial3D.new()
	hl_mat.albedo_color = Color(1.0, 0.97, 0.90, 0.82)
	hl_mat.emission_enabled = true
	hl_mat.emission = Color(1.0, 0.95, 0.84)
	hl_mat.emission_energy_multiplier = 4.6
	hl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hl_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hl_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var hl_mesh := SphereMesh.new()
	hl_mesh.radius = 0.11
	hl_mesh.height = 0.14
	hl_mesh.radial_segments = 8
	hl_mesh.rings = 5
	hl_mesh.material = hl_mat

	for hp in spec["headlight_pos"]:
		var mi := MeshInstance3D.new()
		mi.mesh = hl_mesh
		mi.position = hp
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 165.0
		add_child(mi)
		_headlight_halos.append(mi)

	_headlight_spot = SpotLight3D.new()
	_headlight_spot.position = Vector3(0.0, 0.44, -2.32)
	_headlight_spot.rotation_degrees = Vector3(-9.0, 0.0, 0.0)
	_headlight_spot.light_color = Color(1.0, 0.94, 0.84)
	_headlight_spot.light_energy = 16.5
	_headlight_spot.spot_range = 42.0
	_headlight_spot.spot_angle = 44.0
	_headlight_spot.spot_attenuation = 1.05
	_headlight_spot.shadow_enabled = false
	_headlight_spot.distance_fade_enabled = true
	_headlight_spot.distance_fade_begin = 54.0
	_headlight_spot.distance_fade_length = 18.0
	add_child(_headlight_spot)

	# Dynamic Red Taillight / Brake Light Bars
	_taillight_mat = StandardMaterial3D.new()
	_taillight_mat.albedo_color = Color(1.0, 0.08, 0.06)
	_taillight_mat.emission_enabled = true
	_taillight_mat.emission = Color(1.0, 0.07, 0.05)
	_taillight_mat.emission_energy_multiplier = 2.2
	_taillight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var tl_mesh := BoxMesh.new()
	tl_mesh.size = Vector3(0.28, 0.08, 0.05)
	for tp in spec["taillight_pos"]:
		var mi := MeshInstance3D.new()
		mi.mesh = tl_mesh
		mi.material_override = _taillight_mat
		mi.position = tp
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 165.0
		add_child(mi)

	# Real European Amber Left & Right Blinkers (Turn Signals + Post-Crash Hazard Lights!)
	_blinker_l_mat = StandardMaterial3D.new()
	_blinker_l_mat.albedo_color = Color(0.28, 0.16, 0.02)
	_blinker_l_mat.emission_enabled = true
	_blinker_l_mat.emission = Color(1.0, 0.56, 0.04)
	_blinker_l_mat.emission_energy_multiplier = 0.0
	_blinker_l_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_blinker_r_mat = _blinker_l_mat.duplicate() as StandardMaterial3D

	var blk_mesh := BoxMesh.new()
	blk_mesh.size = Vector3(0.14, 0.07, 0.07)
	for lp in spec["blinker_l"]:
		var mi := MeshInstance3D.new()
		mi.mesh = blk_mesh
		mi.material_override = _blinker_l_mat
		mi.position = lp
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 140.0
		add_child(mi)
	for rp in spec["blinker_r"]:
		var mi := MeshInstance3D.new()
		mi.mesh = blk_mesh
		mi.material_override = _blinker_r_mat
		mi.position = rp
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 140.0
		add_child(mi)


func _build_damage_rig(_spec: Dictionary) -> void:
	# 1. Real 3D Procedural Dent & Scratch Deformation on NPC Traffic Cars (ZERO black boxes!)
	_damage_system = CarDamageSystem.new()
	_damage_system.name = "TrafficDamageSystem"
	add_child(_damage_system)
	var p_info := {"color": _paint_color_val, "metallic": 0.65, "roughness": 0.16}
	var excluded: Array[Node] = []
	for h in _headlight_halos:
		excluded.append(h)
	_damage_system.setup_for_car(model_id, self, _paint_mat_ref, null, null, _wheel_pivots, excluded, p_info, 0.35)
	# Keep NPC paint emission subtle so traffic cars don't self-glow at night
	if _damage_system.body_damage_mat:
		_damage_system.body_damage_mat.set_shader_parameter("paint_emission_energy", 0.08)

	# 2. Golden metallic impact sparks emitter
	_spark_emitter = GPUParticles3D.new()
	_spark_emitter.local_coords = false
	_spark_emitter.one_shot = true
	_spark_emitter.explosiveness = 0.92
	_spark_emitter.amount = 24
	_spark_emitter.lifetime = 0.50
	_spark_emitter.emitting = false
	_spark_emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spark_emitter.visibility_aabb = AABB(Vector3(-10, -4, -10), Vector3(20, 10, 20))
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.05, 0.05, 0.22)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.78, 0.22)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.62, 0.14)
	smat.emission_energy_multiplier = 5.8
	spark_mesh.material = smat
	_spark_emitter.draw_pass_1 = spark_mesh
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spm.emission_sphere_radius = 0.32
	spm.direction = Vector3(0.0, 0.5, 0.0)
	spm.spread = 85.0
	spm.initial_velocity_min = 5.5
	spm.initial_velocity_max = 13.0
	spm.gravity = Vector3(0.0, -16.0, 0.0)
	_spark_emitter.process_material = spm
	add_child(_spark_emitter)

	# 3. Hood Engine Steam / Dark Smoke when damaged (< 58% / < 30%)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.80, 0.80)
	quad.material = MaterialLibrary.get_tire_smoke_material()
	_hood_smoke = GPUParticles3D.new()
	_hood_smoke.position = Vector3(0.0, 0.58, -1.55)
	_hood_smoke.local_coords = false
	_hood_smoke.amount = 24
	_hood_smoke.lifetime = 1.3
	_hood_smoke.emitting = false
	_hood_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hood_smoke.draw_pass_1 = quad
	var hpm := ParticleProcessMaterial.new()
	hpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	hpm.emission_box_extents = Vector3(0.50, 0.08, 0.32)
	hpm.direction = Vector3(0.0, 1.0, 0.25)
	hpm.spread = 26.0
	hpm.initial_velocity_min = 1.1
	hpm.initial_velocity_max = 2.4
	hpm.gravity = Vector3(0.0, 1.1, 0.0)
	hpm.scale_min = 0.55
	hpm.scale_max = 1.30
	hpm.color = Color(0.86, 0.88, 0.92, 0.52)
	_hood_smoke.process_material = hpm
	add_child(_hood_smoke)


func reset_to_pose(pos: Vector3, yaw_rad: float, repair: bool = false) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = Vector3(pos.x, pos.y + 0.35, pos.z)
	global_rotation = Vector3(0.0, yaw_rad, 0.0)
	reset_physics_interpolation()
	_prev_horiz_vel = Vector3.ZERO
	_smooth_yaw_rate = 0.0
	_steer = 0.0
	_accel_cmd = 0.0
	stuck_timer = 0.0
	_damage_cooldown = 0.8
	crash_recovery_timer = 0.0
	if repair:
		car_health = 100.0
		zone_damage = {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
		_damage_front_ratio = 0.0
		if _damage_system and is_instance_valid(_damage_system):
			_damage_system.repair_all()
		_update_damage_visuals()


func apply_collision_damage(impact_dv: float, local_impulse: Vector3) -> void:
	if impact_dv < 5.2 or _damage_cooldown > 0.0:
		return
	var dmg := clampf((impact_dv - 4.6) * 1.75, 5.0, 28.0)
	var zone := "front"
	if absf(local_impulse.z) >= absf(local_impulse.x):
		zone = "front" if local_impulse.z > 0.0 else "rear"
	else:
		zone = "right" if local_impulse.x < 0.0 else "left"

	car_health = maxf(5.0, car_health - dmg)
	zone_damage[zone] = clampf(float(zone_damage.get(zone, 0.0)) + dmg / 52.0, 0.0, 1.0)
	_damage_front_ratio = float(zone_damage.get("front", 0.0))
	_damage_cooldown = 0.45
	# Enter authentic post-crash momentum coast + hazard-light blinking (real RigidBody3D reaction!)
	crash_recovery_timer = maxf(crash_recovery_timer, clampf(1.8 + impact_dv * 0.14, 2.2, 4.5))

	var imp_pos := Vector3(0.0, 0.62, -2.10)
	var imp_inward := local_impulse.normalized() if local_impulse.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
	match zone:
		"front": imp_pos = Vector3(clampf(-imp_inward.x * 0.7, -0.75, 0.75), 0.62, -2.10)
		"rear":  imp_pos = Vector3(clampf(-imp_inward.x * 0.7, -0.75, 0.75), 0.64, 2.10)
		"left":  imp_pos = Vector3(-1.02, 0.64, clampf(-imp_inward.z * 1.1, -1.2, 1.2))
		"right": imp_pos = Vector3(1.02, 0.64, clampf(-imp_inward.z * 1.1, -1.2, 1.2))

	if _spark_emitter:
		_spark_emitter.position = imp_pos - Vector3(0.0, 0.35, 0.0)
		_spark_emitter.restart()
		_spark_emitter.emitting = true

	if _damage_system and is_instance_valid(_damage_system):
		_damage_system.apply_impact(imp_pos, imp_inward, impact_dv, Vector3(0.0, 0.0, 1.0), impact_dv * 0.6)

	_update_damage_visuals()
	impact_occurred.emit(global_position, clampf(dmg / 18.0, 0.3, 1.0))


func _update_damage_visuals() -> void:
	if _hood_smoke and is_instance_valid(_hood_smoke):
		var damaged := car_health < 58.0
		_hood_smoke.emitting = damaged
		if damaged:
			var pm := _hood_smoke.process_material as ParticleProcessMaterial
			if pm:
				pm.color = Color(0.14, 0.14, 0.16, 0.78) if car_health < 30.0 else Color(0.86, 0.88, 0.92, 0.52)
			_hood_smoke.amount_ratio = clampf((60.0 - car_health) / 50.0, 0.25, 1.0)


func drive_physics(dt: float, steer_target_world: Vector3, target_speed_ms: float, lead_gap: float, lead_speed: float, want_blinker: int) -> void:
	_life_t += dt
	if _damage_cooldown > 0.0:
		_damage_cooldown = maxf(0.0, _damage_cooldown - dt)

	# 1. Echte RigidBody3D-Kollisionen erkennen (Spieler rammt NPC, Gebaeude, NPC-Kontakt)
	var cur_horiz_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if _damage_cooldown <= 0.0 and get_contact_count() > 0:
		var dv_vec := cur_horiz_vel - _prev_horiz_vel
		var dv_mag := dv_vec.length()
		if dv_mag > 5.4:
			var local_dv := global_transform.basis.inverse() * dv_vec
			apply_collision_damage(dv_mag, local_dv)

	# 2. 4-Rad-RayCast Bodenkontakt & kritisch gedaempfte Federung (wie CarController)
	var grounded := 0
	var sum_y := 0.0
	var sum_n := Vector3.ZERO
	for rc in _raycasts:
		rc.force_raycast_update()
		if rc.is_colliding():
			grounded += 1
			sum_y += rc.get_collision_point().y
			sum_n += rc.get_collision_normal()

	var car_basis := global_transform.basis
	var car_fwd := -car_basis.z
	var car_right := car_basis.x
	var car_up := car_basis.y
	forward_speed = linear_velocity.dot(car_fwd)
	var lat_speed := linear_velocity.dot(car_right)
	speed_kmh = cur_horiz_vel.length() * 3.6

	if grounded >= 1:
		var avg_y := sum_y / float(grounded)
		var road_n := (sum_n / float(grounded)).normalized()
		if road_n.y < 0.70:
			road_n = Vector3.UP

		gravity_scale = 0.0
		var target_vy := clampf(((avg_y + 0.35) - global_position.y) * 18.0, -8.0, 8.0)
		var new_vy := lerpf(linear_velocity.y, target_vy, 1.0 - exp(-22.0 * dt))

		# Fahrzeug parallel zur Fahrbahn ausrichten (kein Ueberschlag)
		var d_fwd := (car_fwd - road_n * car_fwd.dot(road_n)).normalized()
		if d_fwd.length_squared() < 0.01:
			d_fwd = car_fwd
		var d_right := d_fwd.cross(road_n).normalized()
		var d_basis := Basis(d_right, road_n, -d_fwd).orthonormalized()
		var aligned_q := global_transform.basis.get_rotation_quaternion().slerp(d_basis.get_rotation_quaternion(), 1.0 - exp(-12.0 * dt))
		global_transform.basis = Basis(aligned_q)

		car_basis = global_transform.basis
		car_fwd = -car_basis.z
		car_right = car_basis.x
		car_up = car_basis.y

		if crash_recovery_timer > 0.0:
			# Nach dem Unfall: ausrollen, Warnblinker
			crash_recovery_timer = maxf(0.0, crash_recovery_timer - dt)
			blinker_mode = BlinkerMode.HAZARD
			is_braking = true
			var damped_horiz := cur_horiz_vel * exp(-2.4 * dt)
			linear_velocity = Vector3(damped_horiz.x, new_vy, damped_horiz.z)
			angular_velocity = Vector3(0.0, angular_velocity.y * exp(-3.2 * dt), 0.0)
			_steer = move_toward(_steer, 0.0, 1.5 * dt)
		else:
			blinker_mode = want_blinker

			# ---- LENKUNG: Pure-Pursuit + Fahrradmodell (Gierrate haengt immer an der Geschwindigkeit!) ----
			var fwd_flat := Vector3(car_fwd.x, 0.0, car_fwd.z)
			fwd_flat = fwd_flat.normalized() if fwd_flat.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
			var right_flat := fwd_flat.cross(Vector3.UP)
			var to_tgt := steer_target_world - global_position
			to_tgt.y = 0.0
			var tx := to_tgt.dot(right_flat)
			var tz := to_tgt.dot(fwd_flat)
			var l2 := maxf(tx * tx + tz * tz, 1.0)
			var curv_left := -2.0 * tx / l2
			if tz < 0.0:
				curv_left = -signf(tx if absf(tx) > 0.01 else 1.0) * 0.3
			var v_abs := absf(forward_speed)
			var grip_cap := atan(WHEELBASE * 9.0 / maxf(v_abs * v_abs, 4.0))
			var steer_goal := clampf(atan(WHEELBASE * curv_left), -minf(MAX_STEER, grip_cap), minf(MAX_STEER, grip_cap))
			var head_err := atan2(tx, maxf(tz, 0.001)) if tz > 0.0 else PI * signf(tx if absf(tx) > 0.01 else 1.0)
			# Lenkrad dreht weich: schnell bei Schritttempo, langsam bei Autobahntempo; Anfaenger ruckeliger
			var max_rate := lerpf(1.7, 0.30, clampf(v_abs / 30.0, 0.0, 1.0)) * lerpf(0.75, 1.15, skill)
			var smooth_k := lerpf(4.5, 8.0, skill)
			var steer_soft := lerpf(_steer, steer_goal, 1.0 - exp(-smooth_k * dt))
			_steer = move_toward(_steer, steer_soft, max_rate * dt)
			var yaw_rate := forward_speed * tan(_steer) / WHEELBASE
			_smooth_yaw_rate = lerpf(_smooth_yaw_rate, yaw_rate, 1.0 - exp(-14.0 * dt))

			# ---- LAENGSREGELUNG: IDM (Intelligent Driver Model) = weiches Folgen, Anhalten, Anfahren ----
			var v0 := maxf(target_speed_ms, 0.0)
			if absf(head_err) > 0.9:
				v0 = minf(v0, 3.0)    # stark falsch ausgerichtet: langsam rangieren statt rasen
			var a_max := drv_accel
			var b_c := drv_brake
			var acc := 0.0
			if v0 < 0.15:
				acc = -b_c * 1.5 if forward_speed > 0.1 else 0.0
			else:
				var ratio := maxf(forward_speed, 0.0) / v0
				acc = a_max * (1.0 - pow(ratio, 4.0))
				acc = maxf(acc, -b_c * 1.4)
			if lead_gap < 120.0:
				var dv := forward_speed - lead_speed
				var s_star := 2.0 + maxf(0.0, forward_speed * drv_time_gap + forward_speed * dv / (2.0 * sqrt(a_max * b_c)))
				var gap := maxf(lead_gap, 0.25)
				acc -= a_max * pow(s_star / gap, 2.0)
			if car_health < 18.0:
				acc = -6.0 if forward_speed > 0.2 else 0.0
			acc = clampf(acc, -9.0, a_max)
			# Beschleunigung weich aufbauen (kein Ruck), Notbremsung sofort
			var k_acc := 14.0 if acc < _accel_cmd else 4.5
			_accel_cmd = lerpf(_accel_cmd, acc, 1.0 - exp(-k_acc * dt))
			var new_fwd := forward_speed + _accel_cmd * dt
			if _accel_cmd < 0.0 and new_fwd < 0.0 and forward_speed >= -0.05:
				new_fwd = 0.0
			is_braking = _accel_cmd < -0.8 or (lead_gap < 3.0 and forward_speed < 1.0 and v0 < 0.5)

			# Seitenhaftung: Auto rollt in Blickrichtung (leichtes Ausdruecken ist erlaubt)
			var new_lat := lat_speed * exp(-9.0 * dt)
			var horiz := car_fwd * new_fwd + car_right * new_lat
			linear_velocity = Vector3(horiz.x, new_vy, horiz.z)
			angular_velocity = car_up * _smooth_yaw_rate
	else:
		gravity_scale = 1.0
		angular_velocity *= exp(-3.0 * dt)

	_prev_horiz_vel = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	_update_wheels_live(dt)
	_update_lights_live()


func _update_wheels_live(dt: float) -> void:
	if _wheel_pivots.is_empty():
		return
	# Exact 1:1 ground rolling rotation around X (-Z is forward -> negative X rolls top forward!)
	_wheel_spin = fmod(_wheel_spin - (forward_speed * dt) / maxf(0.22, _wheel_radius), TAU)
	var target_steer := clampf(_steer, -0.5, 0.5)
	_smooth_steer = lerpf(_smooth_steer, target_steer, 1.0 - exp(-18.0 * dt))
	for i in range(mini(4, _wheel_pivots.size())):
		if i < 2:
			_wheel_pivots[i].rotation.y = _smooth_steer
		_wheel_spinners[i].rotation.x = _wheel_spin


func _update_lights_live() -> void:
	if _taillight_mat:
		_taillight_mat.emission_energy_multiplier = 6.2 if is_braking else 2.2

	# Crisp European ~1.4 Hz blinker rhythm (amber on/off pulse)
	var pulse_on := ((Time.get_ticks_msec() / 360) % 2) == 0
	var left_on := pulse_on and (blinker_mode == BlinkerMode.LEFT or blinker_mode == BlinkerMode.HAZARD or car_health < 18.0)
	var right_on := pulse_on and (blinker_mode == BlinkerMode.RIGHT or blinker_mode == BlinkerMode.HAZARD or car_health < 18.0)
	if _blinker_l_mat:
		_blinker_l_mat.emission_energy_multiplier = 5.4 if left_on else 0.0
		_blinker_l_mat.albedo_color = Color(1.0, 0.62, 0.06) if left_on else Color(0.24, 0.14, 0.02)
	if _blinker_r_mat:
		_blinker_r_mat.emission_energy_multiplier = 5.4 if right_on else 0.0
		_blinker_r_mat.albedo_color = Color(1.0, 0.62, 0.06) if right_on else Color(0.24, 0.14, 0.02)

	# Flickering damaged right headlight when heavily crashed (>50% front damage!)
	if _damage_front_ratio > 0.50 and _headlight_halos.size() >= 2:
		var flick := sin(float(Time.get_ticks_msec()) * 0.031) > -0.15
		_headlight_halos[1].visible = flick
		if _headlight_spot:
			_headlight_spot.light_energy = 12.0 if flick else 6.5
	elif _headlight_halos.size() >= 2:
		_headlight_halos[1].visible = true
		if _headlight_spot:
			_headlight_spot.light_energy = 16.5
