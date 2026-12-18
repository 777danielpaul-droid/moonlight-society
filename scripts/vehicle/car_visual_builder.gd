class_name CarVisualBuilder
extends Node3D
## High-poly realistic supercar visual builder for Moonlight Society.
## Zero low-poly models — uses 3 real high-detail 3D supercar GLBs:
## 1. Ferrari F8 Tributo LBWK (ferrari_godot.glb — 51 meshes, live dark purple metallic,
##    glowing toxic green rims, black tinted glass, wide stance + sculpted Liberty Walk
##    carbon front splitter, canards, side skirts, rear diffuser & swan-neck GT wing).
## 2. Lamborghini Aventador SVJ (lamborghini_aventador.glb — full showroom V12 hypercar
##    with live paint, rim colors, steering/spinning wheel hubs, glass & glowing lights).
## 3. Nissan GT-R R35 Midnight (nissan_gtr.glb — real CAD GT-R R35 with metallic paint,
##    quad glowing ring taillights, LED headlights & carbon GT aero).

const FERRARI_GLB := "res://assets/models/ferrari/ferrari_f8_real.glb"
const BMW_M4_GLB := "res://assets/models/cars_realistic/bmw_m4_redeyes.glb"
const AVENTADOR_GLB := "res://assets/models/cars_realistic/lamborghini_aventador.glb"
const GTR_GLB := "res://assets/models/cars_realistic/nissan_gtr.glb"
const PEUGEOT_106_GLB := "res://assets/models/story/peugeot_106_rallye.glb"
const E_SCOOTER_GLB := "res://assets/models/story/e_scooter.glb"

static var _scene_cache: Dictionary = {}
static var _threaded_started: Dictionary = {}
static var _f8_wheel_class_cache: Dictionary = {}
static var _f8_batched_wheels: Dictionary = {}
static var _split_interior_cache: Dictionary = {}

var chassis_root: Node3D
var cockpit_rig: CockpitRig
var _spoiler_root: Node3D
var _underglow_bars: Array[MeshInstance3D] = []
var _cockpit_hidden_nodes: Array[Node3D] = []
var _cockpit_glass_overrides: Array[Dictionary] = []
var _cabin_lights_root: Node3D
var _cabin_ambient_light: OmniLight3D
var _native_steering_pivot: Node3D
var _native_steering_base_rot: Vector3 = Vector3.ZERO
var _native_dash_cluster: Node3D
var _native_gear_lbl: Label3D
var _native_speed_lbl: Label3D
var _native_shift_leds: Array[StandardMaterial3D] = []
var _has_native_interior: bool = false
var _driver_eye_local: Vector3 = Vector3(-0.34, 0.945, 0.08)
var _cockpit_glass_mat: StandardMaterial3D
var _cockpit_view_active: bool = false
var _smooth_native_steer: float = 0.0
var _shift_led_flash: float = 0.0
var _pop_flame_timer: float = 0.0
var _pop_flame_intensity: float = 0.0
var _built_car_id: String = ""
var _built_bodykit: String = ""
var _built_spoiler: String = ""
var _built_is_player: bool = false
var wheel_pivots: Array[Node3D] = [] # [FL, FR, RL, RR]
var wheel_spinners: Array[Node3D] = []
var _wheel_base_y: Array[float] = [0.35, 0.35, 0.35, 0.35]
var _wheel_spin_axis: String = "x"
var _wheel_spin_sign: float = 1.0
var brake_light_mat: StandardMaterial3D
var headlight_spots: Array[SpotLight3D] = []
var _headlight_fill_spot: SpotLight3D
var _headlight_beams: Array[MeshInstance3D] = []
var _headlight_halos: Array[MeshInstance3D] = []
var _brake_glow_light: OmniLight3D
var headlight_mode: int = 1 # 0=Aus, 1=Abblendlicht, 2=Fernlicht
var damage_system: CarDamageSystem
var _saved_damage_states: Dictionary = {} # car_id -> exported CarDamageSystem state
var _headlight_flicker_t: float = 0.0
var underglow_light: OmniLight3D
var underglow_mat: StandardMaterial3D
var exhaust_flames: Array[MeshInstance3D] = []
var exhaust_light: OmniLight3D
var hero_rim_light: OmniLight3D

var _body_mat: StandardMaterial3D
var _carbon_mat: StandardMaterial3D
var _glass_mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D
var _tire_mat: StandardMaterial3D
var _brake_disc_mat: StandardMaterial3D
var _headlight_mat: StandardMaterial3D
var _is_player_rig: bool = true
var _has_native_suspension_wheels: bool = false


static func get_glb_path_for_car(car_id: String) -> String:
	match car_id:
		"e_scooter":
			return E_SCOOTER_GLB
		"peugeot_106_rallye":
			return PEUGEOT_106_GLB
		"bmw_m4_redeyes":
			return BMW_M4_GLB
		"lamborghini_aventador":
			return AVENTADOR_GLB
		"gtr_r35_midnight":
			return GTR_GLB
		_:
			return FERRARI_GLB


static func start_background_preload() -> void:
	for path in [E_SCOOTER_GLB, PEUGEOT_106_GLB, FERRARI_GLB, BMW_M4_GLB, AVENTADOR_GLB, GTR_GLB]:
		if not _scene_cache.has(path) and not _threaded_started.has(path):
			if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
				_threaded_started[path] = true


static func is_car_ready(car_id: String) -> bool:
	var path := get_glb_path_for_car(car_id)
	if _scene_cache.has(path):
		return true
	if _threaded_started.has(path):
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var res := ResourceLoader.load_threaded_get(path)
			if res is PackedScene:
				_scene_cache[path] = res
			return true
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_threaded_started.erase(path)
			return true
		return false
	return false


static func _get_packed_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	if _threaded_started.has(path):
		var res := ResourceLoader.load_threaded_get(path)
		if res is PackedScene:
			_scene_cache[path] = res
			return res as PackedScene
	var loaded := load(path)
	if loaded is PackedScene:
		_scene_cache[path] = loaded
	return loaded as PackedScene


func build_car(car_id: String, config: Dictionary, is_player: bool = true) -> void:
	var bodykit: String = str(config.get("bodykit", "lbwk_widebody"))
	var spoiler: String = str(config.get("spoiler", "lbwk_gt_wing"))
	var underglow_key: String = str(config.get("underglow", "violet"))

	# Pure high-poly models unaffected by bodykit mesh changes
	var effective_bodykit: String = "pure" if (car_id == "ferrari_f8_lbwk" or car_id == "bmw_m4_redeyes" or car_id == "peugeot_106_rallye" or car_id == "e_scooter") else bodykit

	# Fast-path: in-place live material/spoiler/underglow update (< 0.2ms, zero GLB rebuild!)
	if chassis_root != null and is_instance_valid(chassis_root) and car_id == _built_car_id and effective_bodykit == _built_bodykit and is_player == _built_is_player:
		_apply_live_materials(config)
		_apply_live_underglow(underglow_key)
		if spoiler != _built_spoiler:
			_built_spoiler = spoiler
			_rebuild_spoiler_node(spoiler, car_id)
		return

	# Preserve existing dents & scratches per car across Garage visits until repaired at a workshop!
	if damage_system and is_instance_valid(damage_system) and _built_car_id != "":
		_saved_damage_states[_built_car_id] = damage_system.export_state()

	_is_player_rig = is_player
	_built_car_id = car_id
	_built_bodykit = effective_bodykit
	_built_spoiler = spoiler
	_built_is_player = is_player
	_has_native_suspension_wheels = false
	_wheel_spin_axis = "x"
	_wheel_spin_sign = 1.0

	for child in get_children():
		remove_child(child)
		child.queue_free()
	wheel_pivots.clear()
	wheel_spinners.clear()
	headlight_spots.clear()
	_headlight_beams.clear()
	_headlight_halos.clear()
	_headlight_fill_spot = null
	_brake_glow_light = null
	damage_system = null
	exhaust_flames.clear()
	_underglow_bars.clear()
	_cockpit_hidden_nodes.clear()
	_cockpit_glass_overrides.clear()
	_native_shift_leds.clear()
	_spoiler_root = null
	cockpit_rig = null
	_cabin_lights_root = null
	_cabin_ambient_light = null
	_native_steering_pivot = null
	_native_dash_cluster = null
	_native_gear_lbl = null
	_native_speed_lbl = null
	_has_native_interior = false
	_driver_eye_local = CockpitRig.DRIVER_EYE_LOCAL
	_wheel_base_y = [0.35, 0.35, 0.35, 0.35]

	chassis_root = Node3D.new()
	chassis_root.name = "ChassisVisual"
	add_child(chassis_root)

	_prepare_materials(config)

	match car_id:
		"e_scooter":
			_build_real_e_scooter()
		"peugeot_106_rallye":
			_build_real_peugeot_106()
		"bmw_m4_redeyes":
			_build_real_bmw_m4()
		"lamborghini_aventador":
			_build_real_aventador(bodykit)
		"gtr_r35_midnight":
			_build_real_gtr(bodykit)
		_:
			_build_real_ferrari_lbwk(bodykit)

	_spoiler_root = Node3D.new()
	_spoiler_root.name = "SpoilerRoot"
	chassis_root.add_child(_spoiler_root)
	if car_id != "e_scooter":
		_rebuild_spoiler_node(spoiler, car_id)
		_build_lights_and_hero_illumination(is_player)
		_build_exhaust_and_flames()
		_build_underglow(underglow_key)
		_build_damage_visual_rig(is_player, config)
	else:
		_build_scooter_lights()

	if is_player:
		var ug_info: Dictionary = GameState.UNDERGLOW_OPTIONS.get(
			underglow_key, GameState.UNDERGLOW_OPTIONS["violet"]
		)
		var ug_col: Color = ug_info["color"]
		if _has_native_interior:
			_build_native_cabin_lighting_and_hud(car_id, ug_col)
		else:
			cockpit_rig = CockpitRig.new()
			cockpit_rig.name = "CockpitRig"
			chassis_root.add_child(cockpit_rig)
			cockpit_rig.set_car_theme(car_id, ug_col)
		set_cockpit_view(_cockpit_view_active)


func _apply_live_materials(config: Dictionary) -> void:
	var paint_key: String = str(config.get("paint", "dark_purple_metallic"))
	var paint_info: Dictionary = GameState.PAINT_OPTIONS.get(
		paint_key, GameState.PAINT_OPTIONS["dark_purple_metallic"]
	)
	if _body_mat:
		var paint_col: Color = paint_info["color"]
		_body_mat.albedo_color = paint_col
		_body_mat.metallic = float(paint_info["metallic"])
		_body_mat.roughness = float(paint_info["roughness"])
		_body_mat.emission_enabled = false
	if damage_system and is_instance_valid(damage_system):
		damage_system.update_paint(paint_info)

	var rim_key: String = str(config.get("rim_color", "toxic_green"))
	var rim_info: Dictionary = GameState.RIM_COLOR_OPTIONS.get(
		rim_key, GameState.RIM_COLOR_OPTIONS["toxic_green"]
	)
	if _rim_mat:
		_rim_mat.albedo_color = rim_info["color"]
		var rim_emi: Color = rim_info["emission"]
		if rim_emi.r + rim_emi.g + rim_emi.b > 0.01:
			_rim_mat.emission_enabled = true
			_rim_mat.emission = rim_emi
			_rim_mat.emission_energy_multiplier = 0.42
		else:
			_rim_mat.emission_enabled = false


func _apply_live_underglow(underglow_key: String) -> void:
	var ug_info: Dictionary = GameState.UNDERGLOW_OPTIONS.get(
		underglow_key, GameState.UNDERGLOW_OPTIONS["violet"]
	)
	var col: Color = ug_info["color"]
	var energy: float = float(ug_info["energy"])
	var show_bars: bool = energy > 0.01

	if underglow_mat:
		underglow_mat.albedo_color = col
		underglow_mat.emission_enabled = show_bars
		underglow_mat.emission = col
		underglow_mat.emission_energy_multiplier = 4.8
	for bar in _underglow_bars:
		if is_instance_valid(bar):
			bar.visible = show_bars
	if underglow_light:
		underglow_light.light_color = col
		underglow_light.light_energy = energy
	if cockpit_rig:
		cockpit_rig.set_car_theme(_built_car_id, col)
	if _cabin_ambient_light:
		var glow_col := col if (col.r + col.g + col.b > 0.08) else Color(0.55, 0.18, 1.0)
		_cabin_ambient_light.light_color = glow_col


func _build_native_cabin_lighting_and_hud(car_id: String, ug_col: Color) -> void:
	_cabin_lights_root = Node3D.new()
	_cabin_lights_root.name = "NativeCabinLights"
	_cabin_lights_root.visible = false
	chassis_root.add_child(_cabin_lights_root)

	# Delicate, realistic luxury night cabin dome light (reveals stitching & carbon WITHOUT washing out!)
	var dash_key := OmniLight3D.new()
	dash_key.position = _driver_eye_local + Vector3(0.24, 0.04, -0.22)
	dash_key.light_color = Color(0.86, 0.90, 1.0)
	dash_key.light_energy = 0.42
	dash_key.omni_range = 2.1
	dash_key.omni_attenuation = 1.6
	dash_key.shadow_enabled = false
	_cabin_lights_root.add_child(dash_key)

	# Subtle cyber-neon interior ambient glow (matches your Garage underglow color!)
	var glow_col := ug_col if (ug_col.r + ug_col.g + ug_col.b > 0.08) else Color(0.55, 0.18, 1.0)
	_cabin_ambient_light = OmniLight3D.new()
	_cabin_ambient_light.position = Vector3(0.06, _driver_eye_local.y - 0.34, -0.20)
	_cabin_ambient_light.light_color = glow_col
	_cabin_ambient_light.light_energy = 0.34
	_cabin_ambient_light.omni_range = 1.9
	_cabin_ambient_light.omni_attenuation = 1.7
	_cabin_ambient_light.shadow_enabled = false
	_cabin_lights_root.add_child(_cabin_ambient_light)

	# Sleek floating translucent Windshield Head-Up Display cleanly above the dash cowl (ZERO wheel overlap!)
	var hud_pos := Vector3(-0.34, 0.915, -0.68)
	if car_id == "bmw_m4_redeyes":
		hud_pos = Vector3(-0.37, 1.015, -0.70)
	elif car_id == "lamborghini_aventador":
		hud_pos = Vector3(-0.37, 0.910, -0.78)

	_native_dash_cluster = Node3D.new()
	_native_dash_cluster.name = "WindshieldHUD"
	_native_dash_cluster.position = hud_pos
	_native_dash_cluster.rotation = Vector3(-0.06, 0.0, 0.0)
	_cabin_lights_root.add_child(_native_dash_cluster)

	# 7 crisp glowing shift-light LED pips (Windshield HUD projection style!)
	_native_shift_leds.clear()
	for i in range(7):
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.08, 0.16, 0.22, 0.25)
		lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lm.emission_enabled = true
		lm.emission = Color(0.0, 0.95, 1.0)
		lm.emission_energy_multiplier = 0.15
		_native_shift_leds.append(lm)
		var u := (float(i) / 6.0) - 0.5
		var pip := _add_box(_native_dash_cluster, Vector3(0.015, 0.0045, 0.002), Vector3(u * 0.125, 0.022, 0.0), lm)
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_native_speed_lbl = Label3D.new()
	_native_speed_lbl.text = "0"
	_native_speed_lbl.font_size = 34
	_native_speed_lbl.pixel_size = 0.00078
	_native_speed_lbl.modulate = Color(0.84, 0.97, 1.0, 0.88)
	_native_speed_lbl.outline_size = 6
	_native_speed_lbl.outline_modulate = Color(0.0, 0.05, 0.12, 0.70)
	_native_speed_lbl.position = Vector3(-0.030, 0.0, 0.0)
	_native_dash_cluster.add_child(_native_speed_lbl)

	_native_gear_lbl = Label3D.new()
	_native_gear_lbl.text = "1"
	_native_gear_lbl.font_size = 36
	_native_gear_lbl.pixel_size = 0.00078
	_native_gear_lbl.modulate = Color(0.0, 0.96, 1.0, 0.92)
	_native_gear_lbl.outline_size = 6
	_native_gear_lbl.outline_modulate = Color(0.0, 0.05, 0.12, 0.70)
	_native_gear_lbl.position = Vector3(0.042, 0.0, 0.0)
	_native_dash_cluster.add_child(_native_gear_lbl)


func set_cockpit_view(enabled: bool) -> void:
	_cockpit_view_active = enabled
	if cockpit_rig and is_instance_valid(cockpit_rig):
		cockpit_rig.visible = enabled and (not _has_native_interior)
	if _cabin_lights_root and is_instance_valid(_cabin_lights_root):
		_cabin_lights_root.visible = enabled and _has_native_interior
	if hero_rim_light and is_instance_valid(hero_rim_light):
		hero_rim_light.light_energy = 0.20 if enabled else 0.45
	for n in _cockpit_hidden_nodes:
		if is_instance_valid(n):
			n.visible = not enabled
	for entry in _cockpit_glass_overrides:
		var mi: MeshInstance3D = entry["mi"]
		if is_instance_valid(mi):
			var s: int = int(entry["surface"])
			if enabled:
				mi.set_surface_override_material(s, _cockpit_glass_mat)
			else:
				mi.set_surface_override_material(s, entry["ext_mat"])


func get_driver_eye_world_transform() -> Transform3D:
	if chassis_root and is_instance_valid(chassis_root):
		return chassis_root.global_transform * Transform3D(Basis.IDENTITY, _driver_eye_local)
	return global_transform * Transform3D(Basis.IDENTITY, _driver_eye_local - Vector3(0.0, 0.35, 0.0))


func update_cockpit_live(
	dt: float,
	steer_angle: float,
	rpm: float,
	speed_kmh: float,
	gear: int,
	forward_speed: float,
	nitro_amount: float,
	nitro_active: bool
) -> void:
	if not _cockpit_view_active:
		return
	if cockpit_rig and cockpit_rig.visible:
		cockpit_rig.update_cockpit(dt, steer_angle, rpm, speed_kmh, gear, forward_speed, nitro_amount, nitro_active)
		return

	# Native 3D interior live updates: rotating real steering wheel purely around its tilted column axis!
	if _native_steering_pivot and is_instance_valid(_native_steering_pivot):
		_smooth_native_steer = lerpf(_smooth_native_steer, steer_angle * 2.4, 1.0 - exp(-18.0 * dt))
		_native_steering_pivot.basis = Basis.from_euler(_native_steering_base_rot) * Basis(Vector3(0.0, 0.0, 1.0), _smooth_native_steer)

	_shift_led_flash += dt * 18.0
	var rpm_ratio := clampf((rpm - 4800.0) / 3600.0, 0.0, 1.0)
	var redline := rpm > 8000.0 and sin(_shift_led_flash) > 0.0
	for i in range(_native_shift_leds.size()):
		var thr := float(i + 1) / float(_native_shift_leds.size() + 1)
		var lit := (rpm_ratio >= thr) or redline
		var col := Color(0.08, 0.96, 0.32)
		if i >= 5:
			col = Color(1.0, 0.10, 0.24)
		elif i >= 3:
			col = Color(1.0, 0.80, 0.08)
		if redline:
			col = Color(0.0, 0.96, 1.0) if (i % 2 == 0) else Color(1.0, 0.10, 0.38)
		_native_shift_leds[i].emission = col
		_native_shift_leds[i].emission_energy_multiplier = 3.8 if lit else 0.05
		_native_shift_leds[i].albedo_color = Color(col.r, col.g, col.b, 0.92 if lit else 0.18)

	if _native_speed_lbl:
		_native_speed_lbl.text = "%d" % int(roundf(speed_kmh))
	if _native_gear_lbl:
		_native_gear_lbl.text = "R" if forward_speed < -1.0 else ("N" if speed_kmh < 2.0 else str(gear))
		_native_gear_lbl.modulate = Color(1.0, 0.20, 0.52, 0.96) if rpm > 7700.0 else Color(0.0, 0.96, 1.0, 0.95)


func trigger_exhaust_pop_flame(intensity: float = 1.0) -> void:
	_pop_flame_timer = maxf(_pop_flame_timer, 0.085)
	_pop_flame_intensity = maxf(_pop_flame_intensity, clampf(intensity, 0.4, 1.35))


func _prepare_materials(config: Dictionary) -> void:
	var paint_key: String = str(config.get("paint", "dark_purple_metallic"))
	var paint_info: Dictionary = GameState.PAINT_OPTIONS.get(
		paint_key, GameState.PAINT_OPTIONS["dark_purple_metallic"]
	)

	var paint_col: Color = paint_info["color"]
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = paint_col
	_body_mat.metallic = float(paint_info["metallic"])
	_body_mat.roughness = float(paint_info["roughness"])
	_body_mat.clearcoat_enabled = true
	_body_mat.clearcoat = 1.0
	_body_mat.clearcoat_roughness = 0.04
	# Pure physically based automotive lacquer (ZERO artificial self-glow!)
	_body_mat.emission_enabled = false

	_carbon_mat = MaterialLibrary.get_carbon_fiber_material()

	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.025, 0.03, 0.05)
	_glass_mat.metallic = 0.50
	_glass_mat.roughness = 0.04
	_glass_mat.clearcoat_enabled = true
	_glass_mat.clearcoat = 1.0

	# Crystal-clear subtly reflective automotive windshield glass used ONLY in Cockpit View!
	_cockpit_glass_mat = StandardMaterial3D.new()
	_cockpit_glass_mat.albedo_color = Color(0.68, 0.84, 0.98, 0.055)
	_cockpit_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cockpit_glass_mat.metallic = 0.12
	_cockpit_glass_mat.roughness = 0.03
	_cockpit_glass_mat.clearcoat_enabled = true
	_cockpit_glass_mat.clearcoat = 1.0
	_cockpit_glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var rim_key: String = str(config.get("rim_color", "toxic_green"))
	var rim_info: Dictionary = GameState.RIM_COLOR_OPTIONS.get(
		rim_key, GameState.RIM_COLOR_OPTIONS["toxic_green"]
	)
	_rim_mat = StandardMaterial3D.new()
	_rim_mat.albedo_color = rim_info["color"]
	_rim_mat.metallic = 0.62
	_rim_mat.roughness = 0.20
	_rim_mat.clearcoat_enabled = true
	_rim_mat.clearcoat = 0.9
	# Subtle controlled tint glow so metallic rims stay saturated green/gold/cyan and NEVER blow out to white!
	var rim_emi: Color = rim_info["emission"]
	if rim_emi.r + rim_emi.g + rim_emi.b > 0.01:
		_rim_mat.emission_enabled = true
		_rim_mat.emission = rim_emi
		_rim_mat.emission_energy_multiplier = 0.42

	_tire_mat = StandardMaterial3D.new()
	_tire_mat.albedo_color = Color(0.045, 0.045, 0.052)
	_tire_mat.roughness = 0.84
	_tire_mat.metallic = 0.02

	# Realistic brushed metallic carbon-ceramic brake rotor (never tinted by rim color!)
	_brake_disc_mat = StandardMaterial3D.new()
	_brake_disc_mat.albedo_color = Color(0.36, 0.38, 0.42)
	_brake_disc_mat.metallic = 0.88
	_brake_disc_mat.roughness = 0.32

	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(0.95, 0.98, 1.0)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(0.88, 0.96, 1.0)
	_headlight_mat.emission_energy_multiplier = 5.5

	brake_light_mat = StandardMaterial3D.new()
	brake_light_mat.albedo_color = Color(0.82, 0.02, 0.03)
	brake_light_mat.emission_enabled = true
	brake_light_mat.emission = Color(0.95, 0.02, 0.03)
	brake_light_mat.emission_energy_multiplier = 2.2
	brake_light_mat.roughness = 0.08
	brake_light_mat.clearcoat_enabled = true


func _build_real_ferrari_lbwk(bodykit: String) -> void:
	_has_native_suspension_wheels = true
	_has_native_interior = true
	_driver_eye_local = Vector3(-0.34, 0.965, 0.14)
	# Native F8 nose faces +Z -> holder rotates 180 deg (PI) so nose faces -Z (Godot forward),
	# which means wheel spin around local X is inverted (-1.0)
	_wheel_spin_axis = "x"
	_wheel_spin_sign = -1.0

	var packed := _get_packed_scene(FERRARI_GLB)
	if not packed:
		push_error("Could not load 2020 Ferrari F8 GLB!")
		return

	var holder := Node3D.new()
	holder.name = "FerrariF8Holder"
	holder.rotation.y = PI
	# Exact 1:1 original 2020 Ferrari F8 proportions (FBX cm -> meters = 100.0x, zero distortion!)
	holder.scale = Vector3(100.0, 100.0, 100.0)
	chassis_root.add_child(holder)

	var model := packed.instantiate()
	model.name = "FerrariF8RealGLB"
	holder.add_child(model)

	# Apply exact per-part realistic materials on the 2020 Ferrari F8:
	# - Paint_Material -> Dark Purple Metallic (live Garage paint)
	# - Window_Material -> Black Tinted Glass
	# - Carbon2_Material -> Carbon Fiber
	# - CalliperGloss_Material -> Metallic Rim Accent Calipers
	# - phong1 -> Real Crimson Red Ferrari Taillight Lenses (brighten on brake, ZERO white glow!)
	# - LightA_Material -> Keep untouched natural headlight/taillight optics housing (NO white blowout!)
	# - 3DWheel1C_Material -> Surgically split by exact vertex radius:
	#     max_r > 0.270m = Deep Matte Black Rubber Tire (_tire_mat)
	#     max_r <= 0.270m = Metallic Forged Rim Spokes (_rim_mat, e.g. Toxic Green!)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var nm := mi.name.to_lower()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if "paint_geo" in nm else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not mi.mesh:
			continue
		if ("window_geo" in nm or "windowinside" in nm) and not ("phong1" in nm):
			_cockpit_hidden_nodes.append(mi)

		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s)
			var mname := mat.resource_name.to_lower() if mat else ""

			if "paint_material" in mname:
				mi.set_surface_override_material(s, _body_mat)
			elif "window_material" in mname:
				mi.set_surface_override_material(s, _glass_mat)
			elif "interiora_material" in mname and mat is StandardMaterial3D:
				# Rich deep Italian leather/carbon tone so cockpit stays dramatic & razor-sharp at night
				var im := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				im.albedo_color = Color(0.56, 0.56, 0.60)
				im.metallic = 0.12
				im.roughness = 0.56
				mi.set_surface_override_material(s, im)
				if _is_player_rig:
					_attach_split_steering_wheel(mi, holder, Vector3(-0.3426, 0.7462, -0.3527), 0.212, -0.062, 0.14, "ferrari_f8_sw", im, -0.21)
			elif "carbon" in mname:
				mi.set_surface_override_material(s, _carbon_mat)
			elif "calliper" in mname:
				mi.set_surface_override_material(s, _rim_mat)
			elif mname == "phong1":
				# Real Ferrari F8 crimson red taillight lenses!
				mi.set_surface_override_material(s, brake_light_mat)
			elif "3dwheel1c_material" in mname:
				var p3d := mi.get_parent() as Node3D
				var parent_pos: Vector3 = p3d.position if p3d else Vector3.ZERO
				var is_left_side: bool = parent_pos.x >= 0.0
				var cache_key := "%d_%d_%s" % [mi.mesh.get_rid().get_id(), s, "L" if is_left_side else "R"]
				var part_class: int = -1
				if _f8_wheel_class_cache.has(cache_key):
					part_class = int(_f8_wheel_class_cache[cache_key])
				else:
					var metrics := _get_wheel_mesh_metrics(mi.mesh, s, is_left_side)
					var max_r: float = metrics.x
					var outward_x: float = metrics.y
					if max_r > 0.270:
						part_class = 0
					elif max_r <= 0.215 and outward_x < 0.087:
						part_class = 1
					else:
						part_class = 2
					_f8_wheel_class_cache[cache_key] = part_class
				if part_class == 0:
					mi.set_surface_override_material(s, _tire_mat)
				elif part_class == 1:
					mi.set_surface_override_material(s, _brake_disc_mat)
				else:
					mi.set_surface_override_material(s, _rim_mat)

	# Group the 4 real F8 wheel clusters into clean [FL, FR, RL, RR] steer + spin pivots!
	var wroot := model.find_child("Combined3DWheel_3DWheel_Front_L Instance1_Src4", true, false) as Node3D
	if wroot:
		var buckets: Array[Array] = [[], [], [], []] # 0=FL, 1=FR, 2=RL, 3=RR
		var centers: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
		var children_copy := wroot.get_children()
		for ch in children_copy:
			if ch is Node3D:
				var n3 := ch as Node3D
				var is_front := n3.position.z > 0.0
				var is_left := n3.position.x > 0.0
				var idx := (0 if is_left else 1) + (0 if is_front else 2)
				buckets[idx].append(n3)
				centers[idx] += n3.position

		for i in range(4):
			if buckets[i].is_empty():
				continue
			var avg_pos: Vector3 = centers[i] / float(buckets[i].size())
			var pivot := Node3D.new()
			pivot.name = "F8SteerPivot_%d" % i
			pivot.position = avg_pos
			wroot.add_child(pivot)

			var spinner := Node3D.new()
			spinner.name = "F8SpinHub_%d" % i
			pivot.add_child(spinner)

			# Batch all ~104 sub-meshes of wheel i into 1 single multi-surface ArrayMesh (416 -> 12 draw calls!)
			var merged_mesh: ArrayMesh
			if _f8_batched_wheels.has(i):
				merged_mesh = _f8_batched_wheels[i] as ArrayMesh
			else:
				var sts: Array[SurfaceTool] = [SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new()]
				for st in sts:
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
				var has_surf: Array[bool] = [false, false, false]
				for n3 in buckets[i]:
					var rel_pos: Vector3 = (n3 as Node3D).position - avg_pos
					var sub_xf := Transform3D((n3 as Node3D).basis, rel_pos)
					for sub_n in (n3 as Node3D).find_children("*", "MeshInstance3D", true, false):
						var smi := sub_n as MeshInstance3D
						if not smi.mesh:
							continue
						# Compute local transform relative to n3
						var s_xf := Transform3D.IDENTITY
						var cur: Node = smi
						while cur and cur != n3:
							if cur is Node3D:
								s_xf = (cur as Node3D).transform * s_xf
							cur = cur.get_parent()
						var final_xf := sub_xf * s_xf
						for s in range(smi.mesh.get_surface_count()):
							var ov := smi.get_surface_override_material(s)
							var cls := 2
							if ov == _tire_mat:
								cls = 0
							elif ov == _brake_disc_mat:
								cls = 1
							sts[cls].append_from(smi.mesh, s, final_xf)
							has_surf[cls] = true
				merged_mesh = ArrayMesh.new()
				for cls in range(3):
					if has_surf[cls]:
						sts[cls].commit(merged_mesh)
				_f8_batched_wheels[i] = merged_mesh

			for n3 in buckets[i]:
				wroot.remove_child(n3)
				(n3 as Node).queue_free()

			var wheel_mi := MeshInstance3D.new()
			wheel_mi.name = "F8BatchedWheel_%d" % i
			wheel_mi.mesh = merged_mesh
			wheel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mats_by_cls: Array[Material] = [_tire_mat, _brake_disc_mat, _rim_mat]
			for s in range(mini(3, merged_mesh.get_surface_count())):
				wheel_mi.set_surface_override_material(s, mats_by_cls[s])
			spinner.add_child(wheel_mi)

			wheel_pivots.append(pivot)
			wheel_spinners.append(spinner)
			_wheel_base_y[i] = avg_pos.y
	# Pure, clean 2020 Ferrari F8 model — zero extra bolted-on boxes or offset taillights!


func _get_wheel_mesh_metrics(mesh: Mesh, surface_idx: int, is_left_side: bool) -> Vector2:
	# Returns Vector2(max_yz_radius, max_outward_x) so we separate Tire, Brake Disc & Alloy Rim cleanly!
	var arr := mesh.surface_get_arrays(surface_idx)
	if arr.is_empty():
		return Vector2.ZERO
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var max_r := 0.0
	var max_out_x := -999.0
	for v in verts:
		var r := sqrt(v.y * v.y + v.z * v.z)
		if r > max_r:
			max_r = r
		var out_x := v.x if is_left_side else -v.x
		if out_x > max_out_x:
			max_out_x = out_x
	return Vector2(max_r, max_out_x)


func _build_real_e_scooter() -> void:
	# Real 3D Xiaomi Electric Scooter 4 Pro (clean starter vehicle — zero car neon/parts!)
	var ps := _get_packed_scene(E_SCOOTER_GLB)
	if ps:
		var inst := ps.instantiate() as Node3D
		inst.name = "EScooterModel"
		# chassis_root already sits at ground y = 0.0! Measured min.y = -0.605 * 1.12 = -0.678 -> y = +0.682 sits tires flush ON asphalt!
		# Rotate 180 deg (PI) so handlebar/front wheel faces forward (-Z)!
		inst.scale = Vector3.ONE * 1.12
		inst.position = Vector3(0.0, 0.682, 0.0)
		inst.rotation.y = PI
		chassis_root.add_child(inst)
	_driver_eye_local = Vector3(0.0, 1.42, 0.10)
	_has_native_interior = false


func _build_scooter_lights() -> void:
	# Single compact handlebar LED headlight + subtle overhead rim light (zero wide car halos/neon tubes!)
	var spot := SpotLight3D.new()
	spot.position = Vector3(0.0, 1.18, -0.44)
	spot.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	spot.light_color = Color(0.95, 0.98, 1.0)
	spot.light_energy = 18.0
	spot.spot_range = 42.0
	spot.spot_angle = 44.0
	spot.spot_attenuation = 1.0
	spot.shadow_enabled = false
	chassis_root.add_child(spot)
	headlight_spots.append(spot)

	hero_rim_light = OmniLight3D.new()
	hero_rim_light.position = Vector3(0.0, 2.05, 0.15)
	hero_rim_light.light_color = Color(0.90, 0.92, 1.0)
	hero_rim_light.light_energy = 1.6
	hero_rim_light.omni_range = 6.5
	hero_rim_light.omni_attenuation = 1.35
	chassis_root.add_child(hero_rim_light)
	_apply_headlight_mode()


func _build_real_peugeot_106() -> void:
	# Real 3D Peugeot 106 Rallye — full studio-grade rig matching Ferrari F8 & BMW M4!
	# Exact measured GLB bounds: Front (+Z) -> needs PI yaw to face -Z; X center = +1.0323,
	# wheelbase Z midpoint = -0.066, min.y = +0.0419 -> centered 0.00mm flush on asphalt!
	var ps := _get_packed_scene(PEUGEOT_106_GLB)
	if not ps:
		return

	var holder := Node3D.new()
	holder.name = "Peugeot106Holder"
	holder.scale = Vector3.ONE * 1.08
	holder.rotation.y = PI
	chassis_root.add_child(holder)

	var model := ps.instantiate() as Node3D
	model.name = "Peugeot106Model"
	model.position = Vector3(-1.0323, -0.0419, 0.066)
	holder.add_child(model)

	var oem_plastic := StandardMaterial3D.new()
	oem_plastic.albedo_color = Color(0.08, 0.085, 0.095)
	oem_plastic.roughness = 0.56
	oem_plastic.metallic = 0.08

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.88, 0.90, 0.94)
	chrome_mat.metallic = 0.94
	chrome_mat.roughness = 0.14

	var hl_optic_mat := StandardMaterial3D.new()
	hl_optic_mat.albedo_color = Color(0.98, 0.97, 0.92)
	hl_optic_mat.emission_enabled = true
	hl_optic_mat.emission = Color(1.0, 0.96, 0.86)
	hl_optic_mat.emission_energy_multiplier = 3.8
	hl_optic_mat.roughness = 0.08

	# Bucket the 4 real wheel meshes [FL, FR, RL, RR] while styling every exterior material cleanly!
	var wheel_buckets: Array[Array] = [[], [], [], []]
	var wheel_centers: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var wheel_counts: Array[int] = [0, 0, 0, 0]

	var all_meshes := model.find_children("*", "MeshInstance3D", true, false)
	for node in all_meshes:
		var mi := node as MeshInstance3D
		if not mi or not mi.mesh:
			continue
		var nm_low := mi.name.to_lower()
		var is_wheel_part := ("tire" in nm_low) or ("steelie_rim" in nm_low)

		for s in range(mi.mesh.get_surface_count()):
			var src_mat := mi.get_active_material(s)
			var mname := src_mat.resource_name.to_lower() if src_mat else ""
			if "carclr" in mname:
				mi.set_surface_override_material(s, _body_mat)
			elif "tire" in mname or "tire" in nm_low:
				mi.set_surface_override_material(s, _tire_mat)
			elif "steelie_rim" in nm_low and "chrome" in mname:
				# Iconic Peugeot 106 Rallye steelie rims — recolorable in Garage without touching tires/emblems!
				mi.set_surface_override_material(s, _rim_mat)
			elif "glass" in mname:
				mi.set_surface_override_material(s, _glass_mat)
			elif "flights" in mname:
				mi.set_surface_override_material(s, hl_optic_mat)
			elif "material_130" in mname or "material_131" in mname:
				# Connected live to brake_light_mat so taillights glow red & brighten when braking!
				mi.set_surface_override_material(s, brake_light_mat)
			elif "plastics" in mname or "black" in mname:
				mi.set_surface_override_material(s, oem_plastic)
			elif "chrome" in mname:
				mi.set_surface_override_material(s, chrome_mat)

		if is_wheel_part:
			# Compute world-space center relative to chassis_root to bucket cleanly into [FL, FR, RL, RR]!
			var c_xf := _get_relative_xf(mi, chassis_root)
			var c_pos := c_xf * mi.mesh.get_aabb().get_center()
			var is_front := c_pos.z < 0.0
			var is_left := c_pos.x < 0.0
			var w_idx := (0 if is_left else 1) + (0 if is_front else 2)
			wheel_buckets[w_idx].append({"mi": mi, "xf": c_xf})
			if "tire" in nm_low:
				wheel_centers[w_idx] = c_pos
				wheel_counts[w_idx] += 1

	# Build real turning front wheel pivots & 4 spinning wheel hubs (exact same rig as Ferrari F8 & BMW M4!)
	for i in range(4):
		if wheel_buckets[i].is_empty():
			continue
		var hub_pos: Vector3 = wheel_centers[i]
		var pivot := Node3D.new()
		pivot.name = "PeugeotSteerPivot_%d" % i
		pivot.position = hub_pos
		chassis_root.add_child(pivot)

		var spinner := Node3D.new()
		spinner.name = "PeugeotSpinHub_%d" % i
		pivot.add_child(spinner)

		# The raw GLB poses the front wheels pre-steered by -15.0 deg!
		# Un-rotate front wheels (+15.0 deg around Y) inside the spinner so they point 0.00 deg dead straight & spin with ZERO wobble!
		var unsteer_xf := Transform3D(Basis(Vector3.UP, deg_to_rad(15.0)), Vector3.ZERO) if i < 2 else Transform3D.IDENTITY
		for entry in wheel_buckets[i]:
			var src_mi: MeshInstance3D = entry["mi"]
			var rel_xf: Transform3D = unsteer_xf * Transform3D(Basis.IDENTITY, -hub_pos) * (entry["xf"] as Transform3D)
			var dup := MeshInstance3D.new()
			dup.mesh = src_mi.mesh
			for si in range(src_mi.mesh.get_surface_count()):
				var ov := src_mi.get_surface_override_material(si)
				if ov:
					dup.set_surface_override_material(si, ov)
			dup.transform = rel_xf
			dup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spinner.add_child(dup)
			src_mi.visible = false

		wheel_pivots.append(pivot)
		wheel_spinners.append(spinner)
		_wheel_base_y[i] = hub_pos.y

	_wheel_spin_axis = "x"
	_wheel_spin_sign = 1.0
	_has_native_suspension_wheels = true
	_driver_eye_local = Vector3(-0.34, 1.10, 0.04)
	_has_native_interior = false


func _get_relative_xf(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _build_real_bmw_m4() -> void:
	_has_native_suspension_wheels = true
	_has_native_interior = true
	_driver_eye_local = Vector3(-0.37, 1.045, 0.12)
	_wheel_spin_axis = "x"
	_wheel_spin_sign = -1.0

	var packed := _get_packed_scene(BMW_M4_GLB)
	if not packed:
		push_error("Could not load BMW M4 RedEyes GLB!")
		return

	var holder := Node3D.new()
	holder.name = "BMWM4Holder"
	# Native BMW M4 nose faces +Z -> rotate 180 deg (PI) so nose points -Z (Godot forward)
	holder.rotation.y = PI
	holder.scale = Vector3(1.0, 1.0, 1.0)
	chassis_root.add_child(holder)

	var model := packed.instantiate()
	model.name = "BMWM4RedEyesGLB"
	holder.add_child(model)

	# Keep native Red Eyes DRL crimson glow, tires realistic black, and apply live Garage paint & rims!
	var red_drl_mat := StandardMaterial3D.new()
	red_drl_mat.albedo_color = Color(0.95, 0.04, 0.06)
	red_drl_mat.emission_enabled = true
	red_drl_mat.emission = Color(1.0, 0.03, 0.05)
	red_drl_mat.emission_energy_multiplier = 3.2
	red_drl_mat.roughness = 0.08

	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.mesh:
			continue
		var is_body_shadow := false
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s)
			var mname := mat.resource_name if mat else ""

			if mname == "BODY_Paint":
				mi.set_surface_override_material(s, _body_mat)
				is_body_shadow = true
			elif mname == "rims" or mname == "Brake_Caliper":
				mi.set_surface_override_material(s, _rim_mat)
			elif mname == "Tyre":
				mi.set_surface_override_material(s, _tire_mat)
			elif mname == "LED_Tailight" or mname == "RED_GLASS.001":
				mi.set_surface_override_material(s, brake_light_mat)
			elif mname == "LED_Headlight_L" or mname == "LED_Headlight_R" or mname == "EXT_HL_DRL_GLASS":
				mi.set_surface_override_material(s, red_drl_mat)
			elif mname == "BMW_M4CoupeRewardRecycled_2021Window_Material":
				_cockpit_hidden_nodes.append(mi)
			elif mname == "BMW_M4CoupeRewardRecycled_2021InteriorA_Material" and mat is StandardMaterial3D:
				# Deep luxury dark BMW Merino black leather & crisp carbon weave (ZERO white washout!)
				var im := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				im.albedo_color = Color(0.28, 0.30, 0.34)
				im.metallic = 0.16
				im.roughness = 0.62
				mi.set_surface_override_material(s, im)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_body_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Split ALL steering-wheel meshes (leather rim + carbon trim + BMW Roundel + M buttons!) onto one rotating pivot!
	if _is_player_rig:
		var sw_center := Vector3(-0.3731, 0.8154, -0.3848)
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if not mi.mesh or mi.mesh.get_surface_count() == 0:
				continue
			if mi in _cockpit_hidden_nodes:
				continue
			var mat0: Material = mi.get_surface_override_material(0)
			if mat0 == null:
				mat0 = mi.mesh.surface_get_material(0)
			_attach_split_steering_wheel(mi, holder, sw_center, 0.215, -0.068, 0.15, "bmw_m4_sw_" + mi.name, mat0, -0.296)

	# Hook up the 4 real pre-rigged BMW M4 wheel hubs [FL, FR, RL, RR] for live steering & spin!
	# Native coords (before 180 deg Y flip): WHEEL_LF_5 is at (+X, +Z) -> becomes (-X, -Z) = Front-Left!
	var m4_wheel_names := ["WHEEL_LF_5", "WHEEL_RF_7", "WHEEL_LR_6", "WHEEL_RR_8"]
	for i in range(4):
		var wn := model.find_child(m4_wheel_names[i], true, false) as Node3D
		if wn:
			var p := wn.get_parent()
			var orig_pos := wn.position
			var pivot := Node3D.new()
			pivot.name = "M4SteerPivot_%d" % i
			pivot.position = orig_pos
			p.add_child(pivot)
			wn.owner = null
			p.remove_child(wn)
			pivot.add_child(wn)
			wn.position = Vector3.ZERO
			wheel_pivots.append(pivot)
			wheel_spinners.append(wn)
			_wheel_base_y[i] = orig_pos.y


func _build_real_aventador(bodykit: String) -> void:
	_has_native_interior = true
	_driver_eye_local = Vector3(-0.37, 0.955, 0.00)
	_wheel_spin_axis = "z"
	_wheel_spin_sign = 1.0
	var packed := _get_packed_scene(AVENTADOR_GLB)
	if not packed:
		return

	var holder := Node3D.new()
	holder.name = "AventadorHolder"
	# Aventador nose faces -X natively -> rotate -90 deg around Y to face -Z (Godot forward)
	holder.rotation.y = -PI * 0.5
	var wide_x := 1.06 if bodykit == "lbwk_widebody" else 1.0
	# Native GLB has 5x internal scale (27.16m -> 0.174 gives exact 4.72m real Aventador length)
	holder.scale = Vector3(0.174, 0.174, 0.174 * wide_x)
	chassis_root.add_child(holder)

	var model := packed.instantiate()
	holder.add_child(model)

	# Hide baked floor shadow quad and recolor body, alloy rims, glass, & emissive lights!
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var nm := mi.name.to_lower()
		if "shadow" in nm:
			mi.visible = false
			continue
		if "interrior_glass" in nm or "windscreen" in nm or "rollcage" in nm:
			_cockpit_hidden_nodes.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ("bumper" in nm or "hood" in nm or "gruppe" in nm) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not mi.mesh:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s)
			var mname := mat.resource_name if mat else ""
			if mname == "Mt_Body":
				mi.set_surface_override_material(s, _body_mat)
			elif mname == "Mt_AlloyWheels" or mname == "Mt_BrakeCaliper":
				mi.set_surface_override_material(s, _rim_mat)
			elif mname == "Mt_Glass_Translucent" or mname == "Mt_WindScreens":
				mi.set_surface_override_material(s, _glass_mat)
			elif mname == "Mt_Interior_Black" and mat is StandardMaterial3D:
				var im := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				im.albedo_color = Color(0.24, 0.25, 0.29)
				im.roughness = 0.65
				im.metallic = 0.12
				mi.set_surface_override_material(s, im)
			elif mname == "Mt_Light_Emissive":
				mi.set_surface_override_material(s, _headlight_mat)
			elif mname == "Mt_Reflector_TL" or mname == "Mt_Reflector_BL":
				mi.set_surface_override_material(s, brake_light_mat)
			elif mname == "Mt_Tyres":
				mi.set_surface_override_material(s, _tire_mat)

	# Connect Aventador's 4 real WheelHub nodes for steering & rolling
	for hub_name in ["Obj_WheelHub_FL", "Obj_WheelHub_FR", "Obj_WheelHub_RL", "Obj_WheelHub_RR"]:
		var hub := model.find_child(hub_name, true, false) as Node3D
		if hub:
			wheel_pivots.append(hub)
			wheel_spinners.append(hub)

	# Group Aventador's 7 real steering wheel meshes into a live rotating steering pivot!
	if _is_player_rig:
		var sw_pivot := Node3D.new()
		sw_pivot.name = "AventadorSteeringPivot"
		sw_pivot.position = Vector3(-0.3739, 0.7422, -0.4899)
		sw_pivot.rotation = Vector3(-0.285, 0.0, 0.0)
		chassis_root.add_child(sw_pivot)
		_native_steering_pivot = sw_pivot
		_native_steering_base_rot = sw_pivot.rotation
		var inv_piv := sw_pivot.transform.affine_inverse()
		for sw_name in ["Obj_Steering_Leather", "Obj_Steering_Stitching", "Obj_SteeringCover", "Obj_SteeringWheel_Metals", "Obj_SteeringWheel_Plastics", "Obj_Interior_Steering_Btns", "Obj_Interior_Steering_Emblem"]:
			var sw_node := model.find_child(sw_name, true, false) as Node3D
			if sw_node and sw_node.get_parent():
				# Compute node's transform relative to chassis_root
				var rel_xf := Transform3D.IDENTITY
				var cur: Node = sw_node
				while cur and cur != chassis_root:
					if cur is Node3D:
						rel_xf = (cur as Node3D).transform * rel_xf
					cur = cur.get_parent()
				sw_node.owner = null
				sw_node.get_parent().remove_child(sw_node)
				sw_pivot.add_child(sw_node)
				sw_node.transform = inv_piv * rel_xf

	if bodykit != "street_clean":
		_add_box(chassis_root, Vector3(2.14, 0.035, 0.42), Vector3(0.0, 0.11, -2.26), _carbon_mat)
		for sx in [-1.0, 1.0]:
			_add_box(chassis_root, Vector3(0.15, 0.035, 2.24), Vector3(sx * 1.04, 0.12, 0.0), _carbon_mat)


func _build_real_gtr(bodykit: String) -> void:
	var packed := _get_packed_scene(GTR_GLB)
	if not packed:
		return

	var holder := Node3D.new()
	holder.name = "NissanGTRHolder"
	# CAD GT-R faces +Z natively -> rotate 180 deg so nose points -Z (Godot forward)
	holder.rotation.y = PI
	var wide_x := 1.06 if bodykit == "lbwk_widebody" else 1.0
	holder.scale = Vector3(4.70 * wide_x, 4.65, 4.68)
	chassis_root.add_child(holder)

	var model := packed.instantiate()
	holder.add_child(model)

	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.material_override = _body_mat

	# Signature glowing LED headlights & quad round GT-R crimson ring taillights!
	for sx in [-0.66, 0.66]:
		_add_box(chassis_root, Vector3(0.36, 0.08, 0.10), Vector3(sx, 0.60, -2.26), _headlight_mat)
	for sx in [-1.0, 1.0]:
		for ox in [0.54, 0.76]:
			var ring := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.085
			cyl.bottom_radius = 0.085
			cyl.height = 0.07
			ring.mesh = cyl
			ring.material_override = brake_light_mat
			ring.position = Vector3(sx * ox, 0.76, 2.28)
			ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			chassis_root.add_child(ring)

	if bodykit != "street_clean":
		_add_box(chassis_root, Vector3(2.08 * wide_x, 0.04, 0.44), Vector3(0.0, 0.12, -2.24), _carbon_mat)
		for sx in [-1.0, 1.0]:
			_add_box(chassis_root, Vector3(0.16, 0.04, 2.22), Vector3(sx * 1.01 * wide_x, 0.13, 0.0), _carbon_mat)


func _rebuild_spoiler_node(spoiler: String, car_id: String) -> void:
	if not _spoiler_root:
		return
	for ch in _spoiler_root.get_children():
		_spoiler_root.remove_child(ch)
		ch.queue_free()
	if spoiler == "none":
		return
	var is_compact := (car_id == "peugeot_106_rallye")
	var wing_z := 1.72 if is_compact else (2.18 if car_id != "ferrari_f8_lbwk" else 2.10)
	if spoiler == "ducktail":
		var dw := 1.40 if is_compact else 1.86
		var dh := 1.36 if is_compact else 0.88
		_add_box(_spoiler_root, Vector3(dw, 0.12 if is_compact else 0.14, 0.24 if is_compact else 0.30), Vector3(0.0, dh, wing_z + 0.04), _carbon_mat, Vector3(0.45, 0.0, 0.0))
		return

	var wing_w := (1.50 if spoiler == "lbwk_gt_wing" else 1.62) if is_compact else (2.22 if spoiler == "lbwk_gt_wing" else 2.38)
	var wing_h := (1.46 if spoiler == "lbwk_gt_wing" else 1.54) if is_compact else (1.15 if spoiler == "lbwk_gt_wing" else 1.24)
	var strut_x := 0.38 if is_compact else 0.52
	var strut_base := 1.24 if is_compact else 0.74
	# Sleek curved-profile carbon GT airfoil blade
	_add_box(_spoiler_root, Vector3(wing_w, 0.048, 0.28 if is_compact else 0.32), Vector3(0.0, wing_h, wing_z), _carbon_mat, Vector3(-0.09, 0.0, 0.0))
	for sx in [-strut_x, strut_x]:
		_add_box(_spoiler_root, Vector3(0.038, wing_h - strut_base, 0.20 if is_compact else 0.22), Vector3(sx, strut_base + (wing_h - strut_base) * 0.5, wing_z - 0.02), _carbon_mat, Vector3(-0.14, 0.0, 0.0))
	for sx in [-1.0, 1.0]:
		_add_box(_spoiler_root, Vector3(0.036, 0.26 if is_compact else 0.30, 0.36 if is_compact else 0.44), Vector3(sx * (wing_w * 0.5), wing_h - 0.02, wing_z + 0.02), _carbon_mat, Vector3(-0.08, 0.0, 0.0))


func cycle_headlights() -> String:
	headlight_mode = (headlight_mode + 1) % 3
	_apply_headlight_mode()
	match headlight_mode:
		0:
			return "Scheinwerfer: AUS"
		2:
			return "Scheinwerfer: FERNLICHT"
		_:
			return "Scheinwerfer: ABBLENDLICHT"


func set_parked_mode(parked: bool) -> void:
	# Parked vehicles switch off bright headlights/underglow so they rest authentically at the curb!
	for sp in headlight_spots:
		if is_instance_valid(sp):
			sp.visible = not parked
	if _headlight_fill_spot and is_instance_valid(_headlight_fill_spot):
		_headlight_fill_spot.visible = not parked
	for b in _headlight_beams:
		if is_instance_valid(b):
			b.visible = not parked
	for h in _headlight_halos:
		if is_instance_valid(h):
			h.visible = not parked
	if hero_rim_light and is_instance_valid(hero_rim_light):
		hero_rim_light.visible = not parked
	if underglow_light and is_instance_valid(underglow_light):
		underglow_light.visible = not parked
	for bar in _underglow_bars:
		if is_instance_valid(bar):
			bar.visible = not parked
	if _brake_glow_light and is_instance_valid(_brake_glow_light):
		_brake_glow_light.visible = not parked
	if brake_light_mat:
		brake_light_mat.emission_energy_multiplier = 0.25 if parked else 2.2


func _apply_headlight_mode() -> void:
	var on := headlight_mode > 0
	var high := headlight_mode == 2
	var main_e := 48.0 if high else (28.0 if on else 0.0)
	var main_r := 150.0 if high else 108.0
	var main_ang := 54.0 if high else 48.0
	var pitch_deg := -5.2 if high else -8.2
	for i in range(headlight_spots.size()):
		var sp := headlight_spots[i]
		if not is_instance_valid(sp):
			continue
		sp.light_energy = main_e
		sp.spot_range = main_r
		sp.spot_angle = main_ang
		sp.rotation_degrees.x = pitch_deg
	if _headlight_fill_spot and is_instance_valid(_headlight_fill_spot):
		_headlight_fill_spot.light_energy = 18.0 if high else (12.5 if on else 0.0)
	for b in _headlight_beams:
		if is_instance_valid(b):
			b.visible = on
			b.scale = Vector3(1.14, 1.28, 1.14) if high else Vector3.ONE
	for h in _headlight_halos:
		if is_instance_valid(h):
			h.visible = on


func _build_lights_and_hero_illumination(is_player: bool) -> void:
	# Silky Fresnel + Longitudinal Fade volumetric xenon mist cone shader (ZERO hard polygon edges!)
	var beam_shader := Shader.new()
	beam_shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 beam_color : source_color = vec4(0.84, 0.93, 1.0, 0.16);
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float near_fade = smoothstep(0.0, 0.14, UV.y);
	float far_fade = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.9);
	float alpha = edge * near_fade * far_fade * beam_color.a;
	ALBEDO = beam_color.rgb;
	ALPHA = alpha;
}
"""
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = beam_shader
	beam_mat.set_shader_parameter("beam_color", Color(0.84, 0.93, 1.0, 0.28))

	# Soft optical radial lens-flare sprite shader (replaces opaque floating white spheres!)
	var flare_shader := Shader.new()
	flare_shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 flare_color : source_color = vec4(0.95, 0.97, 1.0, 0.75);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = exp(-r * r * 14.0);
	float halo = pow(clamp(1.0 - r, 0.0, 1.0), 3.4) * 0.55;
	float streak = exp(-abs(p.y) * 16.0) * exp(-abs(p.x) * 2.8) * 0.35;
	float a = clamp(core + halo + streak, 0.0, 1.0) * flare_color.a;
	ALBEDO = flare_color.rgb * (1.2 + core * 2.2);
	ALPHA = a;
}
"""
	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = flare_shader
	halo_mat.set_shader_parameter("flare_color", Color(0.95, 0.97, 1.0, 0.62))

	var is_compact := (_built_car_id == "peugeot_106_rallye")
	var hl_x := 0.56 if is_compact else (0.72 if _built_car_id != "ferrari_f8_lbwk" else 0.74)
	var hl_z := -1.80 if is_compact else (-2.12 if _built_car_id == "ferrari_f8_lbwk" else -2.22)
	var hl_halo_z := -1.78 if is_compact else (-1.92 if _built_car_id == "ferrari_f8_lbwk" else -2.14)
	var hl_halo_y := 0.58 if is_compact else (0.64 if _built_car_id == "ferrari_f8_lbwk" else 0.62)
	var rear_z := 1.92 if is_compact else 2.48

	if is_player:
		# Grounded Ambient Contact Shadow Decal underneath the car chassis!
		_build_grounded_contact_shadow(is_compact)

		for sx in [-hl_x, hl_x]:
			var spot := SpotLight3D.new()
			spot.position = Vector3(sx, 0.66, hl_z)
			spot.rotation_degrees = Vector3(-6.8, -2.2 if sx < 0.0 else 2.2, 0.0)
			spot.light_color = Color(0.95, 0.97, 1.0)
			spot.light_energy = 28.0
			spot.spot_range = 108.0
			spot.spot_angle = 48.0
			spot.spot_attenuation = 0.85
			spot.shadow_enabled = false
			chassis_root.add_child(spot)
			headlight_spots.append(spot)

			# Open-ended smooth volumetric light beam cone cutting through night rain mist!
			var cone := CylinderMesh.new()
			cone.top_radius = 0.14
			cone.bottom_radius = 1.55
			cone.height = 11.5
			cone.radial_segments = 20
			cone.cap_top = false
			cone.cap_bottom = false
			var b_mi := MeshInstance3D.new()
			b_mi.mesh = cone
			b_mi.material_override = beam_mat
			b_mi.position = Vector3(sx, 0.44, hl_z - 5.7)
			b_mi.rotation_degrees = Vector3(85.0, 0.0, 0.0)
			b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chassis_root.add_child(b_mi)
			_headlight_beams.append(b_mi)

			# Crisp optical lens flare centered inside actual headlamp lens (ZERO floating white eggs!)
			var h_mi := MeshInstance3D.new()
			var fq := QuadMesh.new()
			fq.size = Vector2(0.46, 0.46) if is_compact else Vector2(0.56, 0.56)
			h_mi.mesh = fq
			h_mi.material_override = halo_mat
			h_mi.position = Vector3(sx, hl_halo_y, hl_halo_z)
			h_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chassis_root.add_child(h_mi)
			_headlight_halos.append(h_mi)

		# Wide near-road projector fill so wet asphalt directly ahead of the nose gleams brilliantly!
		_headlight_fill_spot = SpotLight3D.new()
		_headlight_fill_spot.position = Vector3(0.0, 0.72, hl_z + 0.08)
		_headlight_fill_spot.rotation_degrees = Vector3(-14.5, 0.0, 0.0)
		_headlight_fill_spot.light_color = Color(0.95, 0.97, 1.0)
		_headlight_fill_spot.light_energy = 12.5
		_headlight_fill_spot.spot_range = 30.0
		_headlight_fill_spot.spot_angle = 68.0
		_headlight_fill_spot.spot_attenuation = 0.95
		_headlight_fill_spot.shadow_enabled = false
		chassis_root.add_child(_headlight_fill_spot)

		# Rear red taillight / brake glow onto wet road behind car
		_brake_glow_light = OmniLight3D.new()
		_brake_glow_light.position = Vector3(0.0, 0.56, rear_z)
		_brake_glow_light.light_color = Color(1.0, 0.08, 0.08)
		_brake_glow_light.light_energy = 1.6
		_brake_glow_light.omni_range = 7.5
		_brake_glow_light.omni_attenuation = 1.4
		_brake_glow_light.shadow_enabled = false
		chassis_root.add_child(_brake_glow_light)

		# Restrained overhead fill (gentle night sheen only — zero daylight spotlight blowout!)
		hero_rim_light = OmniLight3D.new()
		hero_rim_light.position = Vector3(0.0, 2.75, 0.35)
		hero_rim_light.light_color = Color(0.88, 0.92, 1.0)
		hero_rim_light.light_energy = 0.45
		hero_rim_light.omni_range = 9.5
		hero_rim_light.omni_attenuation = 1.35
		chassis_root.add_child(hero_rim_light)

		_apply_headlight_mode()
	else:
		# Real forward headlights on AI Racers, Police Cars & Parked Vehicles (fitted cleanly to compact/full bounds!)
		var ai_spot := SpotLight3D.new()
		ai_spot.position = Vector3(0.0, 0.64, hl_z)
		ai_spot.rotation_degrees = Vector3(-7.0, 0.0, 0.0)
		ai_spot.light_color = Color(0.92, 0.96, 1.0)
		ai_spot.light_energy = 14.0 if is_compact else 26.0
		ai_spot.spot_range = 42.0 if is_compact else 68.0
		ai_spot.spot_angle = 48.0
		ai_spot.spot_attenuation = 0.75
		ai_spot.shadow_enabled = false
		ai_spot.distance_fade_enabled = true
		ai_spot.distance_fade_begin = 75.0
		ai_spot.distance_fade_length = 25.0
		chassis_root.add_child(ai_spot)
		headlight_spots.append(ai_spot)

		var ai_hx := 0.56 if is_compact else 0.68
		for sx in [-ai_hx, ai_hx]:
			var h_mi := MeshInstance3D.new()
			var fq := QuadMesh.new()
			fq.size = Vector2(0.40, 0.40) if is_compact else Vector2(0.50, 0.50)
			h_mi.mesh = fq
			h_mi.material_override = halo_mat
			h_mi.position = Vector3(sx, hl_halo_y, hl_halo_z)
			h_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h_mi.visibility_range_end = 140.0
			chassis_root.add_child(h_mi)


func _build_grounded_contact_shadow(is_compact: bool) -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Soft rounded rectangular chassis shadow + darker tire-track occlusion
	vec2 q = abs(p) - vec2(0.56, 0.68);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	float core = smoothstep(0.28, -0.18, d);
	float rim = smoothstep(0.44, 0.0, d) * 0.48;
	ALBEDO = vec3(0.01, 0.012, 0.018);
	ALPHA = clamp(core * 0.76 + rim * 0.34, 0.0, 0.84);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.30, 4.45) if is_compact else Vector2(2.75, 5.40)
	var mi := MeshInstance3D.new()
	mi.name = "GroundedContactShadow"
	mi.mesh = pm
	mi.material_override = sm
	mi.position = Vector3(0.0, 0.042, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chassis_root.add_child(mi)


func _build_damage_visual_rig(is_player: bool, config: Dictionary) -> void:
	if not is_player:
		return
	damage_system = CarDamageSystem.new()
	damage_system.name = "CarDamageSystem"
	chassis_root.add_child(damage_system)

	var paint_key: String = str(config.get("paint", "dark_purple_metallic"))
	var paint_info: Dictionary = GameState.PAINT_OPTIONS.get(
		paint_key, GameState.PAINT_OPTIONS["dark_purple_metallic"]
	)

	var excluded: Array[Node] = []
	if _spoiler_root:
		excluded.append(_spoiler_root)
	if _native_steering_pivot:
		excluded.append(_native_steering_pivot)
	if _cabin_lights_root:
		excluded.append(_cabin_lights_root)
	if cockpit_rig:
		excluded.append(cockpit_rig)
	for b in _underglow_bars:
		excluded.append(b)
	for fl in exhaust_flames:
		excluded.append(fl)
	for bm in _headlight_beams:
		excluded.append(bm)
	for hl in _headlight_halos:
		excluded.append(hl)

	damage_system.setup_for_car(
		_built_car_id,
		chassis_root,
		_body_mat,
		_carbon_mat,
		_glass_mat,
		wheel_pivots,
		excluded,
		paint_info
	)
	if _saved_damage_states.has(_built_car_id):
		damage_system.import_state(_saved_damage_states[_built_car_id])


func apply_localized_damage(
	car_local_pos: Vector3,
	car_local_inward_dir: Vector3,
	impact_speed: float,
	scrape_dir: Vector3,
	scrape_speed: float,
	health_pct: float
) -> void:
	if damage_system and is_instance_valid(damage_system):
		damage_system.apply_impact(car_local_pos, car_local_inward_dir, impact_speed, scrape_dir, scrape_speed)
		damage_system.update_health_effects(health_pct)


func update_damage_visuals(health_pct: float, _zone_dmg: Dictionary = {}) -> void:
	if damage_system and is_instance_valid(damage_system):
		damage_system.update_health_effects(health_pct)


func repair_damage_visuals() -> void:
	if damage_system and is_instance_valid(damage_system):
		damage_system.repair_all()
	if _built_car_id != "":
		_saved_damage_states.erase(_built_car_id)
	_apply_headlight_mode()


func _build_exhaust_and_flames() -> void:
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(0.35, 0.78, 1.0, 0.88)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(0.25, 0.72, 1.0)
	flame_mat.emission_energy_multiplier = 8.0
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var is_compact := (_built_car_id == "peugeot_106_rallye")
	var flame_xs: Array = [-0.42] if is_compact else [-0.36, 0.36]
	var flame_z := 2.04 if is_compact else 2.66
	for sx in flame_xs:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.01
		cone.bottom_radius = 0.065 if is_compact else 0.08
		cone.height = 0.68 if is_compact else 0.88
		var flame_mi := MeshInstance3D.new()
		flame_mi.mesh = cone
		flame_mi.material_override = flame_mat
		flame_mi.position = Vector3(sx, 0.25 if is_compact else 0.28, flame_z)
		flame_mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		flame_mi.visible = false
		chassis_root.add_child(flame_mi)
		exhaust_flames.append(flame_mi)

	exhaust_light = OmniLight3D.new()
	exhaust_light.position = Vector3(0.0, 0.36, flame_z + 0.10)
	exhaust_light.light_color = Color(0.28, 0.72, 1.0)
	exhaust_light.light_energy = 0.0
	exhaust_light.omni_range = 10.0
	chassis_root.add_child(exhaust_light)


func _build_underglow(underglow_key: String) -> void:
	var ug_info: Dictionary = GameState.UNDERGLOW_OPTIONS.get(
		underglow_key, GameState.UNDERGLOW_OPTIONS["violet"]
	)
	var col: Color = ug_info["color"]
	var energy: float = float(ug_info["energy"])

	underglow_mat = StandardMaterial3D.new()
	underglow_mat.albedo_color = col
	underglow_mat.emission_enabled = energy > 0.01
	underglow_mat.emission = col
	underglow_mat.emission_energy_multiplier = 4.8

	_underglow_bars.clear()
	var is_compact := (_built_car_id == "peugeot_106_rallye")
	var ug_x := 0.74 if is_compact else 0.98
	var ug_len := 2.02 if is_compact else 2.55
	var ug_w := 1.20 if is_compact else 1.50
	var ug_zf := -1.46 if is_compact else -1.80
	var ug_zr := 1.48 if is_compact else 1.84
	for sx in [-ug_x, ug_x]:
		_underglow_bars.append(_add_box(chassis_root, Vector3(0.04, 0.035, ug_len), Vector3(sx, 0.10, 0.0), underglow_mat))
	_underglow_bars.append(_add_box(chassis_root, Vector3(ug_w, 0.035, 0.04), Vector3(0.0, 0.10, ug_zf), underglow_mat))
	_underglow_bars.append(_add_box(chassis_root, Vector3(ug_w, 0.035, 0.04), Vector3(0.0, 0.10, ug_zr), underglow_mat))
	for bar in _underglow_bars:
		bar.visible = energy > 0.01

	underglow_light = OmniLight3D.new()
	underglow_light.position = Vector3(0.0, 0.22, 0.0)
	underglow_light.light_color = col
	underglow_light.light_energy = energy
	underglow_light.omni_range = 8.5
	underglow_light.omni_attenuation = 1.25
	chassis_root.add_child(underglow_light)


func update_visual_effects(
	steer_angle: float,
	wheel_spin: float,
	wheel_offsets: Array[float],
	braking: bool,
	nitro_active: bool,
	chassis_pitch: float,
	chassis_roll: float,
	ride_height_offset: float,
	rear_wheel_spin: float = NAN
) -> void:
	var r_spin := wheel_spin if is_nan(rear_wheel_spin) else rear_wheel_spin
	if chassis_root:
		var base_y := -0.35 if _is_player_rig else 0.0
		chassis_root.position.y = base_y + ride_height_offset
		chassis_root.rotation.x = lerpf(chassis_root.rotation.x, chassis_pitch, 0.18)
		chassis_root.rotation.z = lerpf(chassis_root.rotation.z, chassis_roll, 0.18)

	for i in range(mini(4, wheel_pivots.size())):
		if i < 2:
			wheel_pivots[i].rotation.y = steer_angle
		if i < wheel_offsets.size() and _is_player_rig and _has_native_suspension_wheels:
			var travel := clampf(wheel_offsets[i], -0.05, 0.05)
			wheel_pivots[i].position.y = _wheel_base_y[i] + travel
		var spin_val := wheel_spin if i < 2 else r_spin
		if _wheel_spin_axis == "z":
			wheel_spinners[i].rotation.z = spin_val * _wheel_spin_sign
		else:
			wheel_spinners[i].rotation.x = spin_val * _wheel_spin_sign

	if brake_light_mat:
		brake_light_mat.emission_energy_multiplier = 5.4 if braking else 2.2
	if _brake_glow_light and is_instance_valid(_brake_glow_light):
		_brake_glow_light.light_energy = 5.8 if braking else 1.5

	# Adapt headlight optical flares & mist cones smoothly to twilight/night/rain (invisible in bright noon sun!)
	var dusk_vis := clampf(MaterialLibrary.current_night_factor * 1.35 + MaterialLibrary.current_rain_intensity * 0.45, 0.0, 1.0)
	if headlight_mode > 0:
		for bm in _headlight_beams:
			if is_instance_valid(bm):
				bm.visible = dusk_vis > 0.22
		for hm in _headlight_halos:
			if is_instance_valid(hm):
				hm.visible = dusk_vis > 0.12
				var sm := hm.material_override as ShaderMaterial
				if sm:
					sm.set_shader_parameter("flare_color", Color(0.95, 0.97, 1.0, clampf(dusk_vis * 0.72, 0.0, 0.72)))
	if hero_rim_light and is_instance_valid(hero_rim_light) and not _cockpit_view_active:
		hero_rim_light.light_energy = lerpf(0.0, 0.52, MaterialLibrary.current_night_factor)

	# Per-side realistic headlight flickering (>42%) or complete blowout (>86%) from front impacts!
	if headlight_mode > 0 and damage_system and is_instance_valid(damage_system) and headlight_spots.size() >= 2:
		_headlight_flicker_t += 0.18
		var base_e := 48.0 if headlight_mode == 2 else 28.0
		var hl_dmgs: Array[float] = [damage_system.left_headlight_dmg, damage_system.right_headlight_dmg]
		for hi in range(2):
			var hd: float = hl_dmgs[hi]
			if hd > 0.86:
				headlight_spots[hi].light_energy = 0.0
				if _headlight_beams.size() > hi:
					_headlight_beams[hi].visible = false
				if _headlight_halos.size() > hi:
					_headlight_halos[hi].visible = false
			elif hd > 0.42:
				var phase := _headlight_flicker_t + float(hi) * 2.1
				var flick_on := sin(phase * 23.0) * sin(phase * 7.3) > -0.10
				headlight_spots[hi].light_energy = base_e * 0.85 if flick_on else 1.5
				if _headlight_beams.size() > hi:
					_headlight_beams[hi].visible = flick_on
				if _headlight_halos.size() > hi:
					_headlight_halos[hi].visible = flick_on

	if _pop_flame_timer > 0.0:
		_pop_flame_timer = maxf(0.0, _pop_flame_timer - (1.0 / 60.0))
	var pop_active := _pop_flame_timer > 0.0
	var show_flame := nitro_active or pop_active
	var flame_scale := randf_range(0.85, 1.40) if nitro_active else (randf_range(0.55, 1.05) * _pop_flame_intensity if pop_active else 0.0)
	for flame in exhaust_flames:
		flame.visible = show_flame
		if show_flame:
			flame.scale = Vector3(1.0, flame_scale, 1.0)
	if exhaust_light:
		if nitro_active:
			exhaust_light.light_color = Color(0.28, 0.72, 1.0)
			exhaust_light.light_energy = randf_range(6.0, 9.5)
		elif pop_active:
			exhaust_light.light_color = Color(1.0, 0.48, 0.14)
			exhaust_light.light_energy = randf_range(5.5, 9.0) * _pop_flame_intensity
		else:
			exhaust_light.light_energy = 0.0


func _attach_split_steering_wheel(
	mi: MeshInstance3D,
	_holder: Node3D,
	center_chassis: Vector3,
	radius_xy: float,
	z_min: float,
	z_max: float,
	cache_key: String,
	mat_override: Material,
	tilt_x: float
) -> void:
	if not mi.mesh or mi.mesh.get_surface_count() == 0:
		return

	var sw_pivot: Node3D = _native_steering_pivot
	if sw_pivot == null or not is_instance_valid(sw_pivot):
		sw_pivot = Node3D.new()
		sw_pivot.name = "NativeSteeringPivot"
		sw_pivot.position = center_chassis
		sw_pivot.rotation = Vector3(tilt_x, 0.0, 0.0)
		chassis_root.add_child(sw_pivot)
		_native_steering_pivot = sw_pivot
		_native_steering_base_rot = sw_pivot.rotation

	var body_mesh: ArrayMesh
	var wheel_mesh: ArrayMesh

	if _split_interior_cache.has(cache_key):
		var cached: Dictionary = _split_interior_cache[cache_key]
		if not bool(cached.get("has_wheel", false)):
			return
		body_mesh = cached["body"]
		wheel_mesh = cached["wheel"]
	else:
		# Compute mi's exact transform relative to chassis_root
		var rel_xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur and cur != chassis_root:
			if cur is Node3D:
				rel_xf = (cur as Node3D).transform * rel_xf
			cur = cur.get_parent()

		var to_pivot := sw_pivot.transform.affine_inverse() * rel_xf
		var norm_basis := to_pivot.basis.orthonormalized()

		var arr := mi.mesh.surface_get_arrays(0)
		if arr.is_empty():
			return
		var src_verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var src_norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] else PackedVector3Array()
		var src_uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
		var src_idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] else PackedInt32Array()
		if src_idx.is_empty():
			return

		var body_idx := PackedInt32Array()
		var wheel_idx := PackedInt32Array()
		for t in range(0, src_idx.size(), 3):
			var i0 := src_idx[t]
			var i1 := src_idx[t + 1]
			var i2 := src_idx[t + 2]
			var lp := (to_pivot * src_verts[i0] + to_pivot * src_verts[i1] + to_pivot * src_verts[i2]) / 3.0
			var dxy := Vector2(lp.x, lp.y).length()
			if dxy < radius_xy and lp.z >= z_min and lp.z <= z_max:
				wheel_idx.append(i0)
				wheel_idx.append(i1)
				wheel_idx.append(i2)
			else:
				body_idx.append(i0)
				body_idx.append(i1)
				body_idx.append(i2)

		if wheel_idx.is_empty():
			_split_interior_cache[cache_key] = {"has_wheel": false}
			return

		var orig_mat := mi.mesh.surface_get_material(0)

		# Build dash/cabin mesh cleanly without steering wheel triangles
		body_mesh = ArrayMesh.new()
		if not body_idx.is_empty():
			var b_arr := []
			b_arr.resize(Mesh.ARRAY_MAX)
			b_arr[Mesh.ARRAY_VERTEX] = src_verts
			if not src_norms.is_empty():
				b_arr[Mesh.ARRAY_NORMAL] = src_norms
			if not src_uvs.is_empty():
				b_arr[Mesh.ARRAY_TEX_UV] = src_uvs
			b_arr[Mesh.ARRAY_INDEX] = body_idx
			body_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b_arr)
			body_mesh.surface_set_material(0, orig_mat)

		# Build compact steering wheel mesh centered directly at sw_pivot origin!
		var remap := {}
		var w_verts := PackedVector3Array()
		var w_norms := PackedVector3Array()
		var w_uvs := PackedVector2Array()
		var w_idx := PackedInt32Array()
		var has_n := not src_norms.is_empty()
		var has_u := not src_uvs.is_empty()
		for old_i in wheel_idx:
			if not remap.has(old_i):
				remap[old_i] = w_verts.size()
				w_verts.append(to_pivot * src_verts[old_i])
				if has_n:
					w_norms.append((norm_basis * src_norms[old_i]).normalized())
				if has_u:
					w_uvs.append(src_uvs[old_i])
			w_idx.append(int(remap[old_i]))

		var w_arr := []
		w_arr.resize(Mesh.ARRAY_MAX)
		w_arr[Mesh.ARRAY_VERTEX] = w_verts
		if has_n:
			w_arr[Mesh.ARRAY_NORMAL] = w_norms
		if has_u:
			w_arr[Mesh.ARRAY_TEX_UV] = w_uvs
		w_arr[Mesh.ARRAY_INDEX] = w_idx

		wheel_mesh = ArrayMesh.new()
		if not w_verts.is_empty():
			wheel_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w_arr)
			wheel_mesh.surface_set_material(0, orig_mat)

		_split_interior_cache[cache_key] = {"has_wheel": true, "body": body_mesh, "wheel": wheel_mesh}

	if body_mesh.get_surface_count() > 0:
		mi.mesh = body_mesh
		mi.set_surface_override_material(0, mat_override)
	else:
		mi.visible = false

	var wheel_mi := MeshInstance3D.new()
	wheel_mi.name = "NativeSteeringWheelMesh_" + cache_key
	wheel_mi.mesh = wheel_mesh
	if wheel_mesh.get_surface_count() > 0:
		wheel_mi.set_surface_override_material(0, mat_override)
	wheel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sw_pivot.add_child(wheel_mi)


func _add_box(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi
