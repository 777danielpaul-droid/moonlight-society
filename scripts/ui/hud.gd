class_name DrivingHUD
extends CanvasLayer
## Modern Dark Neon Driving HUD for Moonlight Society.
## Displays Speed (km/h), RPM tachometer, Gear, Nitro gauge, live 2D Minimap,
## Wanted/Heat level, Race position/lap/timer, Drift points & combo, and notifications.

enum HudLayout { FULL, MINIMAL, CLEAN }
## [I] forward:  FULL -> MINIMAL (map + speed) -> CLEAN (nothing) -> FULL.
## [O] backward: FULL -> CLEAN -> MINIMAL -> FULL.

var player_car: CarController
var player_character: PlayerCharacter
var city_builder: CityBuilder
var race_manager: RaceManager
var police_manager: PoliceManager
var traffic_manager: TrafficManager
var delivery_manager: DeliveryManager
var env_controller: EnvironmentController
var world_director: WorldDirector
var parked_world_nodes: Dictionary = {}
var on_foot_mode: bool = false

var root_ctrl: Control
var _speed_label: Label
var _gear_label: Label
var _rpm_bar: ProgressBar
var _rpm_text: Label
var _nitro_bar: ProgressBar
var _money_label: Label
var _rep_label: Label
var _drift_panel: PanelContainer
var _drift_points_label: Label
var _drift_combo_label: Label
var _race_panel: PanelContainer
var _race_pos_label: Label
var _race_info_label: Label
var _heat_panel: PanelContainer
var _heat_stars_label: Label
var _heat_status_label: Label
var _heat_bar: ProgressBar
var _countdown_label: Label
var _toast_panel: PanelContainer
var _toast_label: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _controls_panel: PanelContainer
var _controls_label: Label
var _minimap_ctrl: _MinimapCanvas
var _fps_label: Label
var _clock_weather_label: Label
var _handbrake_label: Label
var _health_bar: ProgressBar
var _health_label: Label
var _headlight_label: Label
var _inspect_panel: PanelContainer
var _cluster_panel: PanelContainer

# Layout groups — dynamic child visibility (heat/race/toast/prompt) stays intact.
var hud_layout: int = HudLayout.FULL
var _map_group: Control
var _speed_group: Control
var _hint_group: Control
var _center_group: Control
var _status_group: Control

var _world_race_prompt_text: String = ""
var _action_prompt_text: String = ""
var _action_prompt_accent: Color = UITheme.COL_GREEN

var _toast_timer: float = 0.0
var _countdown_clear_timer: float = 0.0


func _ready() -> void:
	layer = 5
	root_ctrl = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	_map_group = _make_group()
	_center_group = _make_group()
	_speed_group = _make_group()
	_hint_group = _make_group()
	_status_group = _make_group()

	_build_top_left_minimap_and_stats()
	_build_top_center_heat_and_race()
	_build_center_overlays()
	_build_bottom_right_cluster()
	_build_bottom_left_controls()
	_build_top_right_fps()
	_apply_hud_layout()

	GameState.money_changed.connect(func(_m): _refresh_currency())
	GameState.xp_changed.connect(func(_x, _l): _refresh_currency())
	GameState.settings_changed.connect(_apply_settings)
	_refresh_currency()
	_apply_settings()


func set_hud_visible(vis: bool) -> void:
	if root_ctrl:
		root_ctrl.visible = vis


func _make_group() -> Control:
	var g := Control.new()
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(g)
	return g


func cycle_hud_layout(direction: int = 1) -> void:
	hud_layout = posmod(hud_layout + direction, 3)
	_apply_hud_layout()


func _apply_hud_layout() -> void:
	# Dynamic children keep their own logic — we only switch their group.
	var is_full := hud_layout == HudLayout.FULL
	var is_clean := hud_layout == HudLayout.CLEAN
	if _center_group:
		_center_group.visible = is_full      # heat / race / drift / toast / countdown
	if _status_group:
		_status_group.visible = is_full      # clock / weather / FPS (top right)
	if _hint_group:
		_hint_group.visible = is_full        # controls hint / prompts / inspect banner
	if _map_group:
		_map_group.visible = not is_clean    # map + currency / REP
	if _speed_group:
		_speed_group.visible = not is_clean  # km/h + gear + RPM + nitro + health


func show_toast(msg: String, duration: float = 3.2, accent: Color = UITheme.COL_CYAN) -> void:
	if not _toast_panel:
		return
	_toast_label.text = msg
	_toast_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(accent, UITheme.COL_BG_SOLID, 10, 2))
	_toast_panel.visible = true
	_toast_timer = duration


func show_countdown(text: String) -> void:
	if not _countdown_label:
		return
	_countdown_label.text = text
	_countdown_label.visible = true
	_countdown_clear_timer = 1.0 if text == "GO!" else 1.2


func set_inspect_banner(active: bool) -> void:
	if _inspect_panel:
		_inspect_panel.visible = active


func set_on_foot_mode(active: bool) -> void:
	on_foot_mode = active
	if _controls_label:
		if active:
			_controls_label.text = "ZU FUSS: W/A/S/D | SHIFT Sprint | Maus Umsehen | C Ego-Sicht | F Einsteigen | T Zeit | U Wetter | I/O HUD"
		else:
			_controls_label.text = "W/S Gas/Bremse | A/D Lenken | SPACE Handbremse | L Licht | F Aussteigen | C Kamera | T Zeit | U Wetter | G Garage | I/O HUD"


func set_action_prompt(text: String, accent: Color = UITheme.COL_GREEN) -> void:
	_action_prompt_text = text
	_action_prompt_accent = accent
	_refresh_prompt_banner()


func show_world_race_prompt(race_data: Dictionary) -> void:
	if race_data.is_empty():
		_world_race_prompt_text = ""
	else:
		_world_race_prompt_text = "[E] %s STARTEN  (%s  |  $%d)" % [
			str(race_data["name"]).to_upper(),
			str(race_data["type_label"]),
			int(race_data["reward_cash"]),
		]
	_refresh_prompt_banner()


func _refresh_prompt_banner() -> void:
	if not _prompt_panel:
		return
	if _action_prompt_text != "":
		_prompt_label.text = _action_prompt_text
		_prompt_label.add_theme_color_override("font_color", _action_prompt_accent)
		_prompt_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(_action_prompt_accent, UITheme.COL_BG_SOLID, 10, 2))
		_prompt_panel.visible = true
	elif _world_race_prompt_text != "":
		_prompt_label.text = _world_race_prompt_text
		_prompt_label.add_theme_color_override("font_color", UITheme.COL_GREEN)
		_prompt_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_GREEN, UITheme.COL_BG_SOLID, 10, 2))
		_prompt_panel.visible = true
	else:
		_prompt_panel.visible = false


func _build_top_left_minimap_and_stats() -> void:
	var vbox := VBoxContainer.new()
	vbox.position = Vector2(22, 20)
	vbox.add_theme_constant_override("separation", 8)
	_map_group.add_child(vbox)

	var map_panel := PanelContainer.new()
	map_panel.custom_minimum_size = Vector2(204, 204)
	map_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_UV, Color(0.025, 0.03, 0.07, 0.88), 12, 2))
	vbox.add_child(map_panel)

	_minimap_ctrl = _MinimapCanvas.new()
	_minimap_ctrl.custom_minimum_size = Vector2(180, 180)
	map_panel.add_child(_minimap_ctrl)

	var stats_panel := PanelContainer.new()
	stats_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_COBALT, UITheme.COL_BG_DARK, 9, 1))
	vbox.add_child(stats_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	stats_panel.add_child(hbox)
	_money_label = UITheme.make_label("$35,000", 17, UITheme.COL_GREEN)
	_rep_label = UITheme.make_label("REP LV.1", 15, UITheme.COL_CYAN)
	hbox.add_child(_money_label)
	hbox.add_child(_rep_label)


func _build_top_center_heat_and_race() -> void:
	var top_box := VBoxContainer.new()
	top_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_box.offset_left = -220
	top_box.offset_right = 220
	top_box.offset_top = 18
	top_box.add_theme_constant_override("separation", 8)
	_center_group.add_child(top_box)

	# Police Wanted / Heat Banner
	_heat_panel = PanelContainer.new()
	_heat_panel.visible = false
	_heat_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PINK, UITheme.COL_BG_SOLID, 10, 2))
	top_box.add_child(_heat_panel)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	_heat_panel.add_child(hv)
	_heat_stars_label = UITheme.make_label("HEAT ★ ★", 18, UITheme.COL_PINK, HORIZONTAL_ALIGNMENT_CENTER)
	_heat_status_label = UITheme.make_label("VERFOLGUNG", 13, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_heat_bar = UITheme.make_progress_bar(UITheme.COL_CYAN, 8.0)
	hv.add_child(_heat_stars_label)
	hv.add_child(_heat_status_label)
	hv.add_child(_heat_bar)

	# Race Status Banner
	_race_panel = PanelContainer.new()
	_race_panel.visible = false
	_race_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_CYAN, UITheme.COL_BG_SOLID, 10, 2))
	top_box.add_child(_race_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 3)
	_race_panel.add_child(rv)
	_race_pos_label = UITheme.make_label("POS 1 / 4  |  RUNDE 1 / 2", 18, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	_race_info_label = UITheme.make_label("CP 0/6  |  00:00.0", 14, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	rv.add_child(_race_pos_label)
	rv.add_child(_race_info_label)

	# Live Drift Score Box
	_drift_panel = PanelContainer.new()
	_drift_panel.visible = false
	_drift_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PINK, Color(0.11, 0.02, 0.16, 0.88), 10, 2))
	top_box.add_child(_drift_panel)

	var dv := HBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.add_theme_constant_override("separation", 14)
	_drift_panel.add_child(dv)
	_drift_points_label = UITheme.make_label("+0 DRIFT", 22, UITheme.COL_PINK)
	_drift_combo_label = UITheme.make_label("x1.0", 20, UITheme.COL_CYAN)
	dv.add_child(_drift_points_label)
	dv.add_child(_drift_combo_label)


func _build_center_overlays() -> void:
	_countdown_label = UITheme.make_label("3", 86, UITheme.COL_TAG, HORIZONTAL_ALIGNMENT_CENTER)
	_countdown_label.add_theme_constant_override("outline_size", 10)
	_countdown_label.add_theme_color_override("font_outline_color", Color(0.518, 0.239, 1.0, 0.35))
	_countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_label.offset_left = -160
	_countdown_label.offset_right = 160
	_countdown_label.offset_top = -70
	_countdown_label.offset_bottom = 50
	_countdown_label.visible = false
	_center_group.add_child(_countdown_label)

	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -260
	_toast_panel.offset_right = 260
	_toast_panel.offset_top = 155
	_toast_panel.visible = false
	_center_group.add_child(_toast_panel)
	_toast_label = UITheme.make_label("", 16, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_toast_panel.add_child(_toast_label)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -280
	_prompt_panel.offset_right = 280
	_prompt_panel.offset_top = -120
	_prompt_panel.offset_bottom = -72
	_prompt_panel.visible = false
	_prompt_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_GREEN, UITheme.COL_BG_SOLID, 10, 2))
	_hint_group.add_child(_prompt_panel)
	_prompt_label = UITheme.make_label("", 15, UITheme.COL_GREEN, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt_panel.add_child(_prompt_label)


func _build_bottom_right_cluster() -> void:
	var cluster := PanelContainer.new()
	cluster.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cluster.offset_left = -322
	cluster.offset_right = -24
	cluster.offset_top = -242
	cluster.offset_bottom = -22
	cluster.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_UV, UITheme.COL_BG_DARK, 16, 2))
	_cluster_panel = cluster
	_speed_group.add_child(cluster)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	cluster.add_child(vbox)

	# Speed + Gear row
	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_END
	top_row.add_theme_constant_override("separation", 14)
	vbox.add_child(top_row)

	var gear_panel := PanelContainer.new()
	gear_panel.custom_minimum_size = Vector2(56, 56)
	gear_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PINK, Color(0.10, 0.03, 0.16, 0.92), 9, 2))
	top_row.add_child(gear_panel)
	_gear_label = UITheme.make_label("1", 30, UITheme.COL_PINK, HORIZONTAL_ALIGNMENT_CENTER)
	_gear_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gear_panel.add_child(_gear_label)

	var speed_box := VBoxContainer.new()
	speed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(speed_box)
	_speed_label = UITheme.make_label("0", 48, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	var unit_lbl := UITheme.make_label("KM/H", 13, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	speed_box.add_child(_speed_label)
	speed_box.add_child(unit_lbl)

	# RPM Tachometer bar
	var rpm_row := HBoxContainer.new()
	vbox.add_child(rpm_row)
	rpm_row.add_child(UITheme.make_label("RPM", 12, UITheme.COL_MUTED))
	_rpm_text = UITheme.make_label("1100", 12, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_rpm_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rpm_row.add_child(_rpm_text)

	_rpm_bar = UITheme.make_progress_bar(UITheme.COL_VIOLET, 10.0)
	_rpm_bar.min_value = 900.0
	_rpm_bar.max_value = 11000.0
	vbox.add_child(_rpm_bar)

	# Nitro Boost gauge + Handbrake indicator
	var n_row := HBoxContainer.new()
	vbox.add_child(n_row)
	var nl := UITheme.make_label("NITRO [SHIFT]", 12, UITheme.COL_CYAN)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_row.add_child(nl)
	_handbrake_label = UITheme.make_label("HANDBREMSE [SPACE]", 11, Color(0.45, 0.48, 0.60), HORIZONTAL_ALIGNMENT_RIGHT)
	n_row.add_child(_handbrake_label)
	_nitro_bar = UITheme.make_progress_bar(UITheme.COL_CYAN, 12.0)
	_nitro_bar.min_value = 0.0
	_nitro_bar.max_value = 100.0
	vbox.add_child(_nitro_bar)

	# Vehicle Condition (Damage Model) + Headlight status row
	var dmg_row := HBoxContainer.new()
	vbox.add_child(dmg_row)
	_health_label = UITheme.make_label("ZUSTAND 100%", 11, UITheme.COL_GREEN)
	_health_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dmg_row.add_child(_health_label)
	_headlight_label = UITheme.make_label("LICHT [L]: ABBLEND", 11, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	dmg_row.add_child(_headlight_label)
	_health_bar = UITheme.make_progress_bar(UITheme.COL_GREEN, 9.0)
	_health_bar.min_value = 0.0
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	vbox.add_child(_health_bar)


func _build_bottom_left_controls() -> void:
	_controls_panel = PanelContainer.new()
	_controls_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_controls_panel.offset_left = 22
	_controls_panel.offset_right = 760
	_controls_panel.offset_top = -54
	_controls_panel.offset_bottom = -20
	_controls_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.36, 0.61, 1.0, 0.45), Color(0.03, 0.02, 0.07, 0.72), 9, 1))
	_hint_group.add_child(_controls_panel)
	_controls_label = UITheme.make_label(
		"W/S Gas/Bremse | A/D Lenken | SPACE Handbremse | L Licht | F Aussteigen | C Kamera | T Zeit | U Wetter | G Garage | I/O HUD",
		12,
		UITheme.COL_MUTED
	)
	_controls_panel.add_child(_controls_label)

	_inspect_panel = PanelContainer.new()
	_inspect_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_inspect_panel.offset_left = -290
	_inspect_panel.offset_right = 290
	_inspect_panel.offset_top = -108
	_inspect_panel.offset_bottom = -68
	_inspect_panel.visible = false
	_inspect_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_GREEN, UITheme.COL_BG_SOLID, 10, 2))
	_hint_group.add_child(_inspect_panel)
	_inspect_panel.add_child(UITheme.make_label("INSPECT-MODUS: Maus ziehen = 360° Drehen  |  Mausrad = Zoom  |  [V] Beenden", 13, UITheme.COL_GREEN, HORIZONTAL_ALIGNMENT_CENTER))


func _build_top_right_fps() -> void:
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hb.offset_left = -450
	hb.offset_right = -20
	hb.offset_top = 18
	hb.offset_bottom = 52
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 8)
	_status_group.add_child(hb)

	var env_p := PanelContainer.new()
	env_p.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.44, 0.94, 1.0, 0.6), Color(0.03, 0.02, 0.07, 0.76), 9, 1))
	hb.add_child(env_p)
	_clock_weather_label = UITheme.make_label("18:33 · GOLDENE STUNDE · BEWOELKT  [T/U]", 12, Color(1.0, 0.86, 0.56), HORIZONTAL_ALIGNMENT_CENTER)
	env_p.add_child(_clock_weather_label)

	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(88, 0)
	p.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_CYAN, Color(0.03, 0.035, 0.07, 0.72), 8, 1))
	hb.add_child(p)
	_fps_label = UITheme.make_label("60 FPS", 13, UITheme.COL_GREEN, HORIZONTAL_ALIGNMENT_CENTER)
	p.add_child(_fps_label)


func _refresh_currency() -> void:
	if _money_label:
		_money_label.text = "$%s" % _format_int(GameState.money)
	if _rep_label:
		_rep_label.text = "REP LV.%d (%d XP)" % [GameState.rep_level, GameState.xp]


func _apply_settings() -> void:
	if _controls_panel:
		_controls_panel.visible = bool(GameState.settings.get("show_controls_hint", true))


func _process(delta: float) -> void:
	if not root_ctrl.visible:
		return

	# Slow, subtle breathing of the smoked glass on the main cluster.
	if _cluster_panel and _cluster_panel.visible:
		var sb := _cluster_panel.get_theme_stylebox("panel") as GlassCutStyleBox
		if sb:
			var pulse := 0.82 + 0.18 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0016))
			if absf(sb.glow_strength - pulse) > 0.005:
				sb.glow_strength = pulse
				_cluster_panel.queue_redraw()

	if _fps_label:
		var fps := Engine.get_frames_per_second()
		_fps_label.text = "%d FPS" % fps
		_fps_label.add_theme_color_override("font_color", UITheme.COL_GREEN if fps >= 50 else (UITheme.COL_CYAN if fps >= 30 else UITheme.COL_PINK))

	if _clock_weather_label and env_controller:
		var wd_short := NPCDatabase.WEEKDAY_SHORT[posmod(GameState.current_weekday, 7)]
		_clock_weather_label.text = "%s %s · %s · %s  [T/U]" % [
			wd_short,
			env_controller.get_formatted_clock(),
			env_controller.get_period_label().to_upper(),
			env_controller.get_weather_label().to_upper(),
		]
		var nf := env_controller.night_factor
		var c_col := Color(0.68, 0.90, 1.0) if nf < 0.15 else (Color(1.0, 0.78, 0.42) if nf < 0.75 else Color(0.76, 0.78, 1.0))
		_clock_weather_label.add_theme_color_override("font_color", c_col)

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false

	if _countdown_clear_timer > 0.0:
		_countdown_clear_timer -= delta
		if _countdown_clear_timer <= 0.0:
			_countdown_label.visible = false

	if player_car:
		_speed_label.text = str(int(round(player_car.speed_kmh)))
		_gear_label.text = "R" if player_car.current_gear < 0 else str(player_car.current_gear)
		var car_redline := maxf(3000.0, player_car.redline_rpm)
		_rpm_bar.max_value = maxf(11000.0, car_redline * 1.08)
		_rpm_bar.value = player_car.rpm
		_rpm_text.text = "%d RPM" % int(player_car.rpm)
		_nitro_bar.value = player_car.nitro_amount
		if _handbrake_label:
			if player_car.handbrake_active:
				_handbrake_label.text = "● HANDBREMSE AKTIV"
				_handbrake_label.add_theme_color_override("font_color", UITheme.COL_PINK)
			elif player_car.is_drifting:
				_handbrake_label.text = "● DRIFT %.0f°" % player_car.drift_angle_deg
				_handbrake_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
			else:
				_handbrake_label.text = "HANDBREMSE [SPACE]"
				_handbrake_label.add_theme_color_override("font_color", Color(0.45, 0.48, 0.60))

		# Dynamic redline color on RPM bar (skaliert mit der roten Linie des Motors)
		var rpm_fg := _rpm_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if rpm_fg:
			var rpm_frac := player_car.rpm / car_redline
			rpm_fg.bg_color = Color(1.0, 0.12, 0.08) if rpm_frac > 1.10 else (UITheme.COL_PINK if rpm_frac > 0.98 else (UITheme.COL_VIOLET if rpm_frac > 0.56 else UITheme.COL_CYAN))

		# Live Vehicle Health / Damage & Headlight Indicator
		if _health_bar and _health_label:
			var hp := player_car.car_health
			_health_bar.value = hp
			var hp_col := UITheme.COL_GREEN if hp >= 70.0 else (Color(1.0, 0.78, 0.16) if hp >= 38.0 else UITheme.COL_PINK)
			_health_label.text = "ZUSTAND %d%%" % int(round(hp))
			_health_label.add_theme_color_override("font_color", hp_col)
			var h_fg := _health_bar.get_theme_stylebox("fill") as StyleBoxFlat
			if h_fg:
				h_fg.bg_color = hp_col
		if _headlight_label and player_car.visual_builder:
			var hm := player_car.visual_builder.headlight_mode
			if hm == 2:
				_headlight_label.text = "● LICHT [L]: FERNLICHT"
				_headlight_label.add_theme_color_override("font_color", Color(0.65, 0.92, 1.0))
			elif hm == 1:
				_headlight_label.text = "● LICHT [L]: ABBLEND"
				_headlight_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
			else:
				_headlight_label.text = "○ LICHT [L]: AUS"
				_headlight_label.add_theme_color_override("font_color", UITheme.COL_MUTED)

		# Live Drift Score Popup
		if player_car.active_drift_points > 25.0:
			_drift_panel.visible = true
			_drift_points_label.text = "+%s DRIFT" % _format_int(int(player_car.active_drift_points))
			_drift_combo_label.text = "x%.1f" % player_car.drift_multiplier_combo
		else:
			_drift_panel.visible = false

	# Update Race or Active Delivery Status Panel
	if delivery_manager and delivery_manager.delivery_active and not (race_manager and race_manager.race_active):
		_race_panel.visible = true
		_race_pos_label.text = "LIEFERUNG: %s" % delivery_manager.target_name.to_upper()
		_race_info_label.text = "ZEIT: %.1fs  |  BELOHNUNG: $%d+" % [maxf(0.0, delivery_manager.time_remaining), delivery_manager.base_cash]
	elif race_manager and race_manager.race_active:
		_race_panel.visible = true
		var rdata := race_manager.current_race
		var rtype := str(rdata.get("type", ""))
		if rtype == "drift":
			var live_drift := race_manager.race_drift_accum + (int(player_car.active_drift_points) if player_car else 0)
			var rem := maxf(0.0, float(rdata.get("time_limit", 75.0)) - race_manager.race_elapsed)
			_race_pos_label.text = "DRIFT: %s / %s" % [_format_int(live_drift), _format_int(int(rdata.get("target_score", 15000)))]
			_race_info_label.text = "ZEIT VERBLEIBEND: %.1fs" % rem
		elif rtype == "time_trial":
			var rem := maxf(0.0, float(rdata.get("time_limit", 48.0)) - race_manager.race_elapsed)
			var cps: Array = rdata.get("checkpoints", [])
			_race_pos_label.text = "ZEITRENNEN  |  CP %d / %d" % [race_manager.current_checkpoint, cps.size()]
			_race_info_label.text = "RESTZEIT: %.2fs" % rem
		else:
			var cps: Array = rdata.get("checkpoints", [])
			_race_pos_label.text = "POS %d / %d  |  RUNDE %d / %d" % [
				race_manager.player_position,
				race_manager.total_racers,
				race_manager.current_lap,
				int(rdata.get("laps", 1)),
			]
			_race_info_label.text = "CHECKPOINT %d / %d  |  %.1fs" % [
				race_manager.current_checkpoint,
				cps.size(),
				race_manager.race_elapsed,
			]
	else:
		_race_panel.visible = false

	# Update Police Heat Banner
	if police_manager and police_manager.heat_level > 0:
		_heat_panel.visible = true
		var stars := ""
		for i in range(5):
			stars += "★ " if i < police_manager.heat_level else "☆ "
		_heat_stars_label.text = "HEAT %s" % stars.strip_edges()
		_heat_status_label.text = police_manager.status_text
		var strobe := (int(Time.get_ticks_msec() / 220) % 2) == 0
		var border_col := Color(1.0, 0.12, 0.22) if strobe else Color(0.12, 0.52, 1.0)
		_heat_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(border_col, UITheme.COL_BG_SOLID, 10, 2))
		if police_manager.busted_progress > 0.02:
			_heat_bar.visible = true
			_heat_bar.value = police_manager.busted_progress * 100.0
		elif police_manager.escaping:
			_heat_bar.visible = true
			_heat_bar.value = police_manager.escape_progress * 100.0
		else:
			_heat_bar.visible = false
	else:
		_heat_panel.visible = false

	# Redraw dynamic minimap
	if _minimap_ctrl:
		_minimap_ctrl.player_car = player_car
		_minimap_ctrl.player_character = player_character
		_minimap_ctrl.on_foot_mode = on_foot_mode
		_minimap_ctrl.city_builder = city_builder
		_minimap_ctrl.race_manager = race_manager
		_minimap_ctrl.police_manager = police_manager
		_minimap_ctrl.traffic_manager = traffic_manager
		_minimap_ctrl.delivery_manager = delivery_manager
		_minimap_ctrl.world_director = world_director
		_minimap_ctrl.parked_world_nodes = parked_world_nodes
		_minimap_ctrl.queue_redraw()


static func _format_int(val: int) -> String:
	var s := str(absi(val))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "." + out
		out = s[i] + out
		count += 1
	return ("-" + out) if val < 0 else out


class _MinimapCanvas extends Control:
	var player_car: CarController
	var player_character: PlayerCharacter
	var on_foot_mode: bool = false
	var city_builder: CityBuilder
	var race_manager: RaceManager
	var police_manager: PoliceManager
	var traffic_manager: TrafficManager
	var delivery_manager: DeliveryManager
	var world_director: WorldDirector
	var parked_world_nodes: Dictionary = {}

	func _draw() -> void:
		var c := size * 0.5
		var scale_m := 0.28 # pixels per meter (~320m radius visible)
		UITheme.draw_circuit_frame(self, Rect2(Vector2.ZERO, size), 14.0)

		if not player_car:
			return
		var focus_node: Node3D = player_character if (on_foot_mode and player_character) else player_car
		var p_pos := Vector2(focus_node.global_position.x, focus_node.global_position.z)

		# Draw road segments centered on player
		if city_builder:
			for seg in city_builder.road_segments:
				var a: Vector2 = (seg["start"] - p_pos) * scale_m + c
				var b: Vector2 = (seg["end"] - p_pos) * scale_m + c
				var col := Color(0.24, 0.34, 0.55, 0.85) if bool(seg["major"]) else Color(0.18, 0.22, 0.36, 0.72)
				draw_line(a, b, col, 4.0 if bool(seg["major"]) else 2.2)

			# Gas stations (cyan squares)
			for gs in city_builder.gas_stations:
				var gp := (Vector2(gs.x, gs.z) - p_pos) * scale_m + c
				if Rect2(Vector2.ZERO, size).has_point(gp):
					draw_rect(Rect2(gp - Vector2(3, 3), Vector2(6, 6)), UITheme.COL_CYAN)

			# Repair Workshops (bright emerald '+' wrench beacons, clamped to edge if damaged!)
			for ws in city_builder.repair_workshops:
				var w3: Vector3 = ws["pos"]
				var wp := (Vector2(w3.x, w3.z) - p_pos) * scale_m + c
				if player_car.car_health < 75.0:
					wp = wp.clamp(Vector2(8, 8), size - Vector2(8, 8))
				if Rect2(Vector2.ZERO, size).has_point(wp):
					draw_circle(wp, 5.5, Color(0.04, 0.22, 0.14, 0.92))
					draw_line(wp - Vector2(3.5, 0), wp + Vector2(3.5, 0), Color(0.15, 1.0, 0.62), 2.2)
					draw_line(wp - Vector2(0, 3.5), wp + Vector2(0, 3.5), Color(0.15, 1.0, 0.62), 2.2)

			# Seoul Lotus Asian Restaurant marker (warm gold/crimson square)
			if city_builder.asian_restaurant:
				var rp3 := city_builder.asian_restaurant.global_position
				var rp2 := (Vector2(rp3.x, rp3.z) - p_pos) * scale_m + c
				rp2 = rp2.clamp(Vector2(8, 8), size - Vector2(8, 8))
				draw_rect(Rect2(rp2 - Vector2(4, 4), Vector2(8, 8)), Color(1.0, 0.78, 0.24))

			# Player Home ("Dein Zuhause") icon — charming coral-amber little house with pitched roof!
			if city_builder.player_home:
				var hp3 := city_builder.player_home.global_position
				var hp2 := (Vector2(hp3.x, hp3.z) - p_pos) * scale_m + c
				hp2 = hp2.clamp(Vector2(9, 9), size - Vector2(9, 9))
				draw_rect(Rect2(hp2 + Vector2(-4.5, -1.0), Vector2(9.0, 6.0)), Color(1.0, 0.92, 0.72))
				var roof_tri := PackedVector2Array([
					hp2 + Vector2(0.0, -6.5),
					hp2 + Vector2(6.0, -1.0),
					hp2 + Vector2(-6.0, -1.0),
				])
				draw_colored_polygon(roof_tri, Color(0.95, 0.36, 0.26))

			# Walkable Living City Venues (Cafes, Tuning Lounge, Skyline Bar, Auto-Galerie) — warm teal squares!
			if city_builder.walkable_venues:
				for vid in city_builder.walkable_venues.venues.keys():
					var vc: Vector3 = city_builder.walkable_venues.venues[vid]["center"]
					var vp2 := (Vector2(vc.x, vc.z) - p_pos) * scale_m + c
					if Rect2(Vector2.ZERO, size).has_point(vp2):
						draw_rect(Rect2(vp2 - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color(0.28, 0.88, 0.92))

		# Active Living City Dynamic Event / Mission Beacon (pulsing violet/pink marker clamped to edge!)
		if world_director:
			var evm := world_director.get_active_event_marker()
			if not evm.is_empty():
				var ep3: Vector3 = evm["pos"]
				var ep2 := (Vector2(ep3.x, ep3.z) - p_pos) * scale_m + c
				ep2 = ep2.clamp(Vector2(8, 8), size - Vector2(8, 8))
				var ecol: Color = evm["color"]
				draw_circle(ep2, 6.4, ecol)
				draw_circle(ep2, 2.8, Color.WHITE)

		# Active Delivery Drop-Off Beacon (bright gold pulsing ring)
		if delivery_manager and delivery_manager.delivery_active:
			var dp3 := delivery_manager.target_pos
			var dp2 := (Vector2(dp3.x, dp3.z) - p_pos) * scale_m + c
			dp2 = dp2.clamp(Vector2(8, 8), size - Vector2(8, 8))
			draw_circle(dp2, 6.2, Color(1.0, 0.80, 0.22))
			draw_circle(dp2, 3.0, Color.WHITE)

		# Persistent parked world vehicles (e.g. your parked E-Scooter or Peugeot!) — bright mint diamond!
		for cid in parked_world_nodes.keys():
			var pn: Node3D = parked_world_nodes[cid]
			if is_instance_valid(pn):
				var pp2 := (Vector2(pn.global_position.x, pn.global_position.z) - p_pos) * scale_m + c
				pp2 = pp2.clamp(Vector2(7, 7), size - Vector2(7, 7))
				var dcol := Color(0.35, 1.0, 0.82) if str(cid) == "e_scooter" else UITheme.COL_CYAN
				var dm := PackedVector2Array([
					pp2 + Vector2(0, -5.0),
					pp2 + Vector2(5.0, 0),
					pp2 + Vector2(0, 5.0),
					pp2 + Vector2(-5.0, 0),
				])
				draw_colored_polygon(dm, dcol)

		# Parked car icon when player is walking on foot
		if on_foot_mode:
			var cp_car := (Vector2(player_car.global_position.x, player_car.global_position.z) - p_pos) * scale_m + c
			cp_car = cp_car.clamp(Vector2(7, 7), size - Vector2(7, 7))
			draw_rect(Rect2(cp_car - Vector2(4, 4), Vector2(8, 8)), UITheme.COL_CYAN)

		# Active Race Checkpoint & AI Opponents
		if race_manager and race_manager.race_active:
			var cp3 := race_manager.get_active_checkpoint_world_pos()
			var cp2 := (Vector2(cp3.x, cp3.z) - p_pos) * scale_m + c
			cp2 = cp2.clamp(Vector2(8, 8), size - Vector2(8, 8))
			draw_circle(cp2, 6.0, UITheme.COL_CYAN)
			draw_circle(cp2, 3.0, Color.WHITE)

			for ai_p in race_manager.get_ai_positions():
				var ap := (Vector2(ai_p.x, ai_p.z) - p_pos) * scale_m + c
				if Rect2(Vector2.ZERO, size).has_point(ap):
					draw_circle(ap, 4.2, UITheme.COL_PINK)

		# Ambient NPC Traffic Cars (subtle warm-cream dots)
		if traffic_manager:
			for tp in traffic_manager.get_traffic_positions():
				var tp2 := (Vector2(tp.x, tp.z) - p_pos) * scale_m + c
				if Rect2(Vector2.ZERO, size).has_point(tp2):
					draw_circle(tp2, 2.5, Color(0.95, 0.88, 0.72, 0.85))

		# Police Units (flashing red/blue dots)
		if police_manager and police_manager.pursuit_active:
			var red_flash := (int(Time.get_ticks_msec() / 180) % 2) == 0
			var pcol := Color(1.0, 0.12, 0.18) if red_flash else Color(0.14, 0.52, 1.0)
			for cop_p in police_manager.get_police_positions():
				var cp := (Vector2(cop_p.x, cop_p.z) - p_pos) * scale_m + c
				cp = cp.clamp(Vector2(6, 6), size - Vector2(6, 6))
				draw_circle(cp, 5.0, pcol)

		# Player directional arrow (always centered)
		var fwd := -player_car.global_transform.basis.z
		var heading := Vector2(fwd.x, fwd.z).normalized()
		var right := Vector2(-heading.y, heading.x)
		var tri := PackedVector2Array([
			c + heading * 9.0,
			c - heading * 6.0 + right * 5.5,
			c - heading * 6.0 - right * 5.5,
		])
		draw_colored_polygon(tri, UITheme.COL_GREEN)
