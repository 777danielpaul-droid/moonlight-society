class_name CockpitRig
extends Node3D
## Realistic driver-seat 3D supercar cockpit rig for Moonlight Society.
## Visible only in Cockpit Cam: renders angled A-pillars, roof header, rear-view mirror,
## sculpted Alcantara/carbon dashboard, live OLED digital instrument cluster,
## neon ambient trim, and a real rotating flat-bottom carbon steering wheel with
## Ferrari-style live 7-LED RPM shift lights & aluminum shift paddles!

# Exact local eye anchor relative to CarVisualBuilder.chassis_root (ground = y=0, forward = -Z)
const DRIVER_EYE_LOCAL := Vector3(-0.37, 1.07, 0.14)

var _steering_pivot: Node3D
var _shift_leds: Array[StandardMaterial3D] = []
var _rpm_bar_mats: Array[StandardMaterial3D] = []
var _nitro_bar_mesh: MeshInstance3D
var _ambient_mat: StandardMaterial3D
var _gear_lbl: Label3D
var _speed_lbl: Label3D
var _rpm_lbl: Label3D
var _car_badge_lbl: Label3D
var _hub_accent_mat: StandardMaterial3D
var _smooth_wheel_rot: float = 0.0
var _flash_timer: float = 0.0


func _ready() -> void:
	visible = false
	_build_cockpit()


func set_car_theme(car_id: String, accent_color: Color) -> void:
	if _ambient_mat:
		var glow_col := accent_color if (accent_color.r + accent_color.g + accent_color.b > 0.08) else Color(0.55, 0.18, 1.0)
		_ambient_mat.albedo_color = glow_col
		_ambient_mat.emission = glow_col

	var badge_txt := "F8 TRIBUTO"
	var hub_col := Color(0.98, 0.80, 0.08) # Ferrari giallo crest
	match car_id:
		"bmw_m4_redeyes":
			badge_txt = "M4 REDEYES"
			hub_col = Color(0.12, 0.56, 1.0)
		"lamborghini_aventador":
			badge_txt = "AVENTADOR SVJ"
			hub_col = Color(0.95, 0.72, 0.14)
		"subaru_wrx_sti":
			badge_txt = "WRX STI"
			hub_col = Color(0.10, 0.30, 0.95)
		"huracan_falcon":
			badge_txt = "HURACAN GT3"
			hub_col = Color(0.30, 0.85, 1.0)
		"brabus_g700":
			badge_txt = "BRABUS G700"
			hub_col = Color(0.85, 0.85, 0.88)
		"urus_absolut":
			badge_txt = "URUS ABSOLUT"
			hub_col = Color(0.95, 0.72, 0.14)

	if _car_badge_lbl:
		_car_badge_lbl.text = badge_txt
	if _hub_accent_mat:
		_hub_accent_mat.albedo_color = hub_col
		_hub_accent_mat.emission = hub_col


func update_cockpit(
	delta: float,
	steer_angle: float,
	rpm: float,
	speed_kmh: float,
	gear: int,
	forward_speed: float,
	nitro_amount: float,
	nitro_active: bool,
	redline_rpm: float = 9000.0
) -> void:
	if not visible:
		return

	_flash_timer += delta * 18.0

	# 1. Real steering wheel rotation (~115 deg lock-to-lock, smooth rack response)
	var target_wheel_rot := steer_angle * 3.15
	_smooth_wheel_rot = lerpf(_smooth_wheel_rot, target_wheel_rot, 1.0 - exp(-18.0 * delta))
	if _steering_pivot:
		_steering_pivot.rotation.z = _smooth_wheel_rot

	# 2. Live 7-LED shift light bar on top of steering wheel rim (dynamische rote Linie)
	var redline_base := maxf(3000.0, redline_rpm)
	var rpm_ratio := clampf((rpm - redline_base * 0.56) / maxf(1000.0, redline_base * 0.40), 0.0, 1.0)
	var redline_flash := rpm > redline_base * 0.94 and sin(_flash_timer) > 0.0
	for i in range(_shift_leds.size()):
		var threshold := float(i + 1) / float(_shift_leds.size() + 1)
		var lit := (rpm_ratio >= threshold) or redline_flash
		var col := Color(0.08, 0.95, 0.25)
		if i >= 5:
			col = Color(1.0, 0.08, 0.18)
		elif i >= 3:
			col = Color(1.0, 0.78, 0.06)
		if redline_flash:
			col = Color(0.0, 0.95, 1.0) if (i % 2 == 0) else Color(1.0, 0.08, 0.35)
		_shift_leds[i].emission = col
		_shift_leds[i].emission_energy_multiplier = 4.6 if lit else 0.08
		_shift_leds[i].albedo_color = col if lit else Color(0.08, 0.08, 0.10)

	# 3. Live OLED Instrument Cluster RPM bars
	var total_rpm_norm := clampf((rpm - 900.0) / maxf(1000.0, redline_base - 900.0), 0.0, 1.0)
	var lit_bars := int(roundf(total_rpm_norm * float(_rpm_bar_mats.size())))
	for i in range(_rpm_bar_mats.size()):
		var active := i < lit_bars
		var t := float(i) / float(maxi(1, _rpm_bar_mats.size() - 1))
		var bar_col := Color(0.0, 0.92, 1.0).lerp(Color(0.68, 0.18, 1.0), clampf(t * 1.4, 0.0, 1.0))
		if t > 0.78:
			bar_col = Color(1.0, 0.10, 0.34)
		_rpm_bar_mats[i].emission = bar_col
		_rpm_bar_mats[i].emission_energy_multiplier = 3.2 if active else 0.12
		_rpm_bar_mats[i].albedo_color = bar_col if active else Color(0.07, 0.08, 0.12)

	# 4. Digital gear, km/h, RPM readout & nitro bar
	if _gear_lbl:
		var g_txt := "R" if forward_speed < -1.0 else ("N" if speed_kmh < 2.0 else str(gear))
		_gear_lbl.text = g_txt
		_gear_lbl.modulate = Color(1.0, 0.18, 0.52) if rpm > redline_base * 0.86 else Color(0.0, 0.96, 1.0)
	if _speed_lbl:
		_speed_lbl.text = "%03d" % int(roundf(speed_kmh))
	if _rpm_lbl:
		_rpm_lbl.text = "%d RPM" % int(roundf(rpm / 50.0) * 50.0)
	if _nitro_bar_mesh:
		var n_scale := clampf(nitro_amount / 100.0, 0.02, 1.0)
		_nitro_bar_mesh.scale.x = n_scale
		var n_mat := _nitro_bar_mesh.material_override as StandardMaterial3D
		if n_mat:
			n_mat.emission_energy_multiplier = 5.0 if nitro_active else 2.2


func _build_cockpit() -> void:
	var alcantara := StandardMaterial3D.new()
	alcantara.albedo_color = Color(0.055, 0.058, 0.068)
	alcantara.roughness = 0.92
	alcantara.metallic = 0.02

	var dark_leather := StandardMaterial3D.new()
	dark_leather.albedo_color = Color(0.075, 0.078, 0.092)
	dark_leather.roughness = 0.68
	dark_leather.metallic = 0.05

	var carbon := MaterialLibrary.get_carbon_fiber_material()

	var metal_trim := StandardMaterial3D.new()
	metal_trim.albedo_color = Color(0.42, 0.45, 0.50)
	metal_trim.metallic = 0.88
	metal_trim.roughness = 0.24

	var red_stripe := StandardMaterial3D.new()
	red_stripe.albedo_color = Color(0.96, 0.10, 0.16)
	red_stripe.emission_enabled = true
	red_stripe.emission = Color(0.95, 0.08, 0.14)
	red_stripe.emission_energy_multiplier = 1.4
	red_stripe.roughness = 0.35

	_ambient_mat = StandardMaterial3D.new()
	_ambient_mat.albedo_color = Color(0.68, 0.18, 1.0)
	_ambient_mat.emission_enabled = true
	_ambient_mat.emission = Color(0.68, 0.18, 1.0)
	_ambient_mat.emission_energy_multiplier = 2.8

	_hub_accent_mat = StandardMaterial3D.new()
	_hub_accent_mat.albedo_color = Color(0.98, 0.80, 0.08)
	_hub_accent_mat.emission_enabled = true
	_hub_accent_mat.emission = Color(0.98, 0.80, 0.08)
	_hub_accent_mat.emission_energy_multiplier = 1.1

	# ==========================================================================
	# 1. SCULPTED DASHBOARD, BINNACLE, CENTER CONSOLE & AMBIENT NEON STRIP
	# ==========================================================================
	# Main upper dash deck
	_add_part(self, Vector3(1.54, 0.10, 0.52), Vector3(0.0, 0.77, -0.56), alcantara, Vector3(0.06, 0.0, 0.0))
	# Lower knee bolster / dash front fascia
	_add_part(self, Vector3(1.52, 0.24, 0.18), Vector3(0.0, 0.65, -0.44), dark_leather)
	# Carbon horizontal fascia inlay across passenger & driver sides
	_add_part(self, Vector3(1.46, 0.065, 0.04), Vector3(0.0, 0.74, -0.34), carbon)
	# Subtle neon ambient piping strip along dash edge
	_add_part(self, Vector3(1.42, 0.008, 0.012), Vector3(0.0, 0.775, -0.325), _ambient_mat)

	# Driver instrument binnacle (curved hood shading the OLED gauges)
	_add_part(self, Vector3(0.44, 0.032, 0.24), Vector3(-0.37, 0.945, -0.45), alcantara, Vector3(-0.08, 0.0, 0.0))
	_add_part(self, Vector3(0.032, 0.15, 0.22), Vector3(-0.58, 0.865, -0.45), alcantara, Vector3(0.0, 0.0, -0.14))
	_add_part(self, Vector3(0.032, 0.15, 0.22), Vector3(-0.16, 0.865, -0.45), alcantara, Vector3(0.0, 0.0, 0.14))

	# Center tunnel console + carbon bridge + glowing start button & center screen
	_add_part(self, Vector3(0.28, 0.24, 0.88), Vector3(0.04, 0.58, -0.08), dark_leather)
	_add_part(self, Vector3(0.22, 0.02, 0.72), Vector3(0.04, 0.705, -0.06), carbon)
	_add_part(self, Vector3(0.24, 0.14, 0.02), Vector3(0.04, 0.76, -0.42), carbon, Vector3(-0.22, -0.18, 0.0))
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.02, 0.06, 0.12)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.04, 0.24, 0.38)
	screen_mat.emission_energy_multiplier = 1.4
	_add_part(self, Vector3(0.20, 0.105, 0.012), Vector3(0.04, 0.765, -0.408), screen_mat, Vector3(-0.22, -0.18, 0.0))
	# Red glowing push-to-start button on center bridge
	_add_part(self, Vector3(0.026, 0.008, 0.026), Vector3(0.0, 0.718, -0.24), red_stripe)

	# Sculpted AC air vents with metallic bezels
	for vx in [-0.66, -0.06, 0.16, 0.62]:
		_add_part(self, Vector3(0.09, 0.055, 0.025), Vector3(vx, 0.75, -0.355), metal_trim)
		_add_part(self, Vector3(0.072, 0.038, 0.028), Vector3(vx, 0.75, -0.352), alcantara)

	# ==========================================================================
	# 2. A-PILLARS (A-SAEULEN), ROOF HEADER, SIDE DOOR SILLS & MIRROR
	# ==========================================================================
	# Left & Right angled A-pillars framing the windshield
	for sx in [-1.0, 1.0]:
		var p_bot := Vector3(sx * 0.77, 0.78, -0.74)
		var p_top := Vector3(sx * 0.60, 1.32, -0.04)
		_add_strut_between(self, p_bot, p_top, 0.062, 0.052, alcantara)
		# Inner slim gloss-black windshield gasket along A-pillar
		_add_strut_between(self, p_bot + Vector3(-sx * 0.025, 0.0, -0.01), p_top + Vector3(-sx * 0.025, 0.0, -0.01), 0.018, 0.022, dark_leather)
		# Door upper trim & window sill on left/right sides
		_add_part(self, Vector3(0.10, 0.34, 1.08), Vector3(sx * 0.78, 0.66, -0.06), dark_leather)
		_add_part(self, Vector3(0.03, 0.008, 0.85), Vector3(sx * 0.735, 0.78, -0.08), _ambient_mat)
		# Exterior side-mirror housing visible right beside the A-pillar!
		_add_part(self, Vector3(0.18, 0.09, 0.12), Vector3(sx * 0.90, 0.86, -0.52), carbon, Vector3(0.0, sx * -0.18, 0.0))

	# Roof header bar & sun visor ridge across top of windshield
	_add_part(self, Vector3(1.28, 0.065, 0.24), Vector3(0.0, 1.32, 0.02), alcantara, Vector3(0.14, 0.0, 0.0))
	# Overhead roof headliner behind driver so looking up feels enclosed
	_add_part(self, Vector3(1.24, 0.04, 0.72), Vector3(0.0, 1.35, 0.36), alcantara)

	# Rear-view mirror hanging from top center windshield
	_add_part(self, Vector3(0.022, 0.09, 0.022), Vector3(0.0, 1.26, -0.28), dark_leather, Vector3(0.28, 0.0, 0.0))
	_add_part(self, Vector3(0.22, 0.058, 0.024), Vector3(0.0, 1.215, -0.295), dark_leather)
	var mirror_glass := StandardMaterial3D.new()
	mirror_glass.albedo_color = Color(0.10, 0.13, 0.18)
	mirror_glass.metallic = 0.92
	mirror_glass.roughness = 0.05
	_add_part(self, Vector3(0.20, 0.046, 0.006), Vector3(0.0, 1.215, -0.281), mirror_glass)

	# Subtle top windshield sunstrip tint (ultra-clean forward visibility!)
	var sunstrip_mat := StandardMaterial3D.new()
	sunstrip_mat.albedo_color = Color(0.02, 0.04, 0.08, 0.32)
	sunstrip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sunstrip_mat.roughness = 0.06
	sunstrip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_part(self, Vector3(1.26, 0.09, 0.006), Vector3(0.0, 1.265, -0.14), sunstrip_mat, Vector3(-0.92, 0.0, 0.0))

	# ==========================================================================
	# 3. LIVE DIGITAL OLED INSTRUMENT CLUSTER (BEHIND STEERING WHEEL)
	# ==========================================================================
	var cluster_root := Node3D.new()
	cluster_root.name = "DigitalCluster"
	cluster_root.position = Vector3(-0.37, 0.858, -0.48)
	cluster_root.rotation = Vector3(-0.12, 0.0, 0.0)
	add_child(cluster_root)

	var oled_bg := StandardMaterial3D.new()
	oled_bg.albedo_color = Color(0.015, 0.02, 0.04)
	oled_bg.emission_enabled = true
	oled_bg.emission = Color(0.02, 0.04, 0.09)
	oled_bg.emission_energy_multiplier = 0.8
	_add_part(cluster_root, Vector3(0.36, 0.125, 0.012), Vector3(0.0, 0.0, 0.0), oled_bg)

	# 16 glowing RPM segments across top of OLED cluster
	_rpm_bar_mats.clear()
	for i in range(16):
		var seg_mat := StandardMaterial3D.new()
		seg_mat.albedo_color = Color(0.0, 0.9, 1.0)
		seg_mat.emission_enabled = true
		seg_mat.emission = Color(0.0, 0.9, 1.0)
		seg_mat.emission_energy_multiplier = 0.2
		_rpm_bar_mats.append(seg_mat)
		var u := (float(i) / 15.0) - 0.5
		var seg_h := 0.014 + (float(i) / 15.0) * 0.010
		_add_part(cluster_root, Vector3(0.015, seg_h, 0.004), Vector3(u * 0.30, 0.038, 0.008), seg_mat)

	# Huge glowing Gear indicator in center
	_gear_lbl = Label3D.new()
	_gear_lbl.text = "1"
	_gear_lbl.font_size = 46
	_gear_lbl.pixel_size = 0.00095
	_gear_lbl.modulate = Color(0.0, 0.96, 1.0)
	_gear_lbl.position = Vector3(0.0, -0.002, 0.010)
	_gear_lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_gear_lbl.no_depth_test = false
	cluster_root.add_child(_gear_lbl)

	# Digital km/h readout on left
	_speed_lbl = Label3D.new()
	_speed_lbl.text = "000"
	_speed_lbl.font_size = 34
	_speed_lbl.pixel_size = 0.00085
	_speed_lbl.modulate = Color(0.95, 0.98, 1.0)
	_speed_lbl.position = Vector3(-0.105, -0.002, 0.010)
	cluster_root.add_child(_speed_lbl)

	var kmh_sub := Label3D.new()
	kmh_sub.text = "KM/H"
	kmh_sub.font_size = 14
	kmh_sub.pixel_size = 0.00075
	kmh_sub.modulate = Color(0.55, 0.72, 0.88)
	kmh_sub.position = Vector3(-0.105, -0.025, 0.010)
	cluster_root.add_child(kmh_sub)

	# Live RPM numeric readout on right
	_rpm_lbl = Label3D.new()
	_rpm_lbl.text = "1100 RPM"
	_rpm_lbl.font_size = 18
	_rpm_lbl.pixel_size = 0.00075
	_rpm_lbl.modulate = Color(0.95, 0.45, 0.82)
	_rpm_lbl.position = Vector3(0.102, 0.004, 0.010)
	cluster_root.add_child(_rpm_lbl)

	# Car badge name
	_car_badge_lbl = Label3D.new()
	_car_badge_lbl.text = "F8 TRIBUTO"
	_car_badge_lbl.font_size = 14
	_car_badge_lbl.pixel_size = 0.0007
	_car_badge_lbl.modulate = Color(0.68, 0.82, 0.95)
	_car_badge_lbl.position = Vector3(0.102, -0.018, 0.010)
	cluster_root.add_child(_car_badge_lbl)

	# Live Nitro boost bar along bottom of OLED display
	var nitro_mat := StandardMaterial3D.new()
	nitro_mat.albedo_color = Color(0.18, 0.82, 1.0)
	nitro_mat.emission_enabled = true
	nitro_mat.emission = Color(0.18, 0.85, 1.0)
	nitro_mat.emission_energy_multiplier = 2.4
	_nitro_bar_mesh = _add_part(cluster_root, Vector3(0.28, 0.008, 0.004), Vector3(0.0, -0.044, 0.009), nitro_mat)

	# ==========================================================================
	# 4. ANIMATED FLAT-BOTTOM CARBON RACING STEERING WHEEL + 7-LED SHIFT BAR
	# ==========================================================================
	var col_mount := Node3D.new()
	col_mount.name = "SteeringColumn"
	col_mount.position = Vector3(-0.37, 0.828, -0.23)
	col_mount.rotation = Vector3(-0.22, 0.0, 0.0) # Realistic angled supercar steering column
	add_child(col_mount)

	# Steering column shroud behind wheel
	_add_part(col_mount, Vector3(0.095, 0.085, 0.20), Vector3(0.0, -0.01, -0.11), dark_leather)

	# Fixed brushed aluminum F1-style shift paddles behind wheel
	for sx in [-1.0, 1.0]:
		_add_part(col_mount, Vector3(0.042, 0.115, 0.008), Vector3(sx * 0.118, 0.015, -0.036), metal_trim, Vector3(0.0, sx * 0.12, 0.0))

	# Rotating Steering Wheel Pivot!
	_steering_pivot = Node3D.new()
	_steering_pivot.name = "SteeringWheelPivot"
	col_mount.add_child(_steering_pivot)

	# Sculpted 24-segment flat-bottom carbon + Alcantara rim!
	var seg_count := 24
	var radius := 0.168
	for i in range(seg_count):
		var a0 := (float(i) / float(seg_count)) * TAU
		var a1 := (float(i + 1) / float(seg_count)) * TAU
		var p0 := Vector3(sin(a0) * radius, maxf(cos(a0) * radius, -0.145), 0.0)
		var p1 := Vector3(sin(a1) * radius, maxf(cos(a1) * radius, -0.145), 0.0)
		var a_mid := (a0 + a1) * 0.5
		# Carbon fiber on top & flat bottom, grippy matte Alcantara on left/right hand grips!
		var is_top_center := (i == 0 or i == seg_count - 1)
		var is_grip := absf(sin(a_mid)) > 0.62
		var rim_mat: Material = carbon
		if is_top_center:
			rim_mat = carbon
		elif is_grip:
			rim_mat = alcantara
		_add_strut_between(_steering_pivot, p0, p1, 0.028 if is_grip else 0.025, 0.028 if is_grip else 0.025, rim_mat)

	# Crisp red 12-o'clock racing center marker stripe at top of rim!
	_add_part(_steering_pivot, Vector3(0.014, 0.030, 0.030), Vector3(0.0, radius, 0.0), red_stripe)

	# 7-LED Ferrari-style RPM shift-light strip embedded right in top rim!
	_shift_leds.clear()
	for i in range(7):
		var led_mat := StandardMaterial3D.new()
		led_mat.albedo_color = Color(0.08, 0.08, 0.10)
		led_mat.emission_enabled = true
		led_mat.emission = Color(0.1, 1.0, 0.25)
		led_mat.emission_energy_multiplier = 0.08
		_shift_leds.append(led_mat)
		var u := (float(i) / 6.0) - 0.5
		var lx := u * 0.092
		var ly := sqrt(maxf(0.001, radius * radius - lx * lx)) - 0.002
		_add_part(_steering_pivot, Vector3(0.009, 0.007, 0.008), Vector3(lx, ly, 0.015), led_mat)

	# Center carbon airbag hub + 3 sculpted metallic spokes + car emblem!
	_add_part(_steering_pivot, Vector3(0.095, 0.088, 0.038), Vector3(0.0, -0.004, -0.006), carbon)
	_add_part(_steering_pivot, Vector3(0.026, 0.032, 0.006), Vector3(0.0, -0.004, 0.015), _hub_accent_mat)
	# Left, Right & Bottom spokes
	_add_part(_steering_pivot, Vector3(0.135, 0.032, 0.020), Vector3(-0.095, -0.004, -0.004), metal_trim, Vector3(0.0, 0.0, 0.08))
	_add_part(_steering_pivot, Vector3(0.135, 0.032, 0.020), Vector3(0.095, -0.004, -0.004), metal_trim, Vector3(0.0, 0.0, -0.08))
	_add_part(_steering_pivot, Vector3(0.036, 0.105, 0.020), Vector3(0.0, -0.092, -0.004), carbon)
	# Ferrari-style red Manettino drive-mode dial & thumb buttons on spokes
	_add_part(_steering_pivot, Vector3(0.014, 0.014, 0.012), Vector3(0.068, -0.022, 0.010), red_stripe)
	_add_part(_steering_pivot, Vector3(0.016, 0.016, 0.010), Vector3(-0.068, -0.022, 0.010), _ambient_mat)


func _add_part(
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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_strut_between(
	parent: Node3D,
	a: Vector3,
	b: Vector3,
	width: float,
	depth: float,
	mat: Material
) -> MeshInstance3D:
	var diff := b - a
	var length := diff.length()
	if length < 0.001:
		return null
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, depth, length)
	mi.mesh = box
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var up := Vector3.UP if absf(diff.normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	mi.look_at_from_position(mi.position, b, up)
	return mi
