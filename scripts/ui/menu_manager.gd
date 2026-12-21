class_name MenuManager
extends CanvasLayer
## Manages Start Screen, Pause Menu, Race Selection, Settings, and Race Result Overlays.

signal play_free_roam_requested()
signal open_garage_requested()
signal start_race_requested(race_id: String)
signal cancel_race_requested()
signal resume_requested()
signal reset_car_requested()
signal toggle_police_requested()
signal main_menu_requested()
signal time_cycle_requested()
signal weather_cycle_requested()

var _root: Control
var _start_panel: Control
var _pause_panel: Control
var _races_panel: Control
var _settings_panel: Control
var _result_panel: Control

var _result_title: Label
var _result_summary: Label
var _result_rewards: Label
var _return_to_start: bool = true
var _race_list_box: VBoxContainer


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_start_screen()
	_build_pause_menu()
	_build_races_screen()
	_build_settings_screen()
	_build_result_screen()

	show_start_screen()


func hide_all() -> void:
	_root.visible = false
	_start_panel.visible = false
	_pause_panel.visible = false
	_races_panel.visible = false
	_settings_panel.visible = false
	_result_panel.visible = false


func is_any_menu_open() -> bool:
	return _start_panel.visible or _pause_panel.visible or _races_panel.visible or _settings_panel.visible or _result_panel.visible


func show_start_screen() -> void:
	hide_all()
	_root.visible = true
	_return_to_start = true
	_start_panel.visible = true


func show_pause_menu() -> void:
	hide_all()
	_root.visible = true
	_return_to_start = false
	_pause_panel.visible = true


func show_races_menu(from_start: bool) -> void:
	hide_all()
	_root.visible = true
	_return_to_start = from_start
	_rebuild_race_cards()
	_races_panel.visible = true


func show_settings_menu(from_start: bool) -> void:
	hide_all()
	_root.visible = true
	_return_to_start = from_start
	_settings_panel.visible = true


func show_race_result(result: Dictionary) -> void:
	hide_all()
	_root.visible = true
	var won := bool(result.get("won", false))
	_result_title.text = "SIEG! — %s" % str(result.get("race_name", "")).to_upper() if won else "RENNEN BEENDET — %s" % str(result.get("race_name", "")).to_upper()
	_result_title.add_theme_color_override("font_color", UITheme.COL_GREEN if won else UITheme.COL_PINK)
	_result_summary.text = str(result.get("summary", ""))
	_result_rewards.text = "+$%s   |   +%d XP" % [DrivingHUD._format_int(int(result.get("cash", 0))), int(result.get("xp", 0))]
	_result_panel.visible = true


func _build_start_screen() -> void:
	_start_panel = Control.new()
	_start_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_start_panel)

	# Sleek left-aligned title & navigation so the purple Ferrari F8 shines in full 3D right beside it!
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.offset_left = 48
	box.offset_right = 440
	box.offset_top = -285
	box.offset_bottom = 285
	box.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PINK, Color(0.03, 0.03, 0.075, 0.84), 16, 2))
	_start_panel.add_child(box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	box.add_child(vb)

	var brand := UITheme.make_label("MOONLIGHT", 42, UITheme.COL_CYAN)
	var brand2 := UITheme.make_label("SOCIETY", 42, UITheme.COL_PINK)
	var sub := UITheme.make_label("OPEN-WORLD NEON STREETRACING  |  FERRARI F8 LBWK", 12, UITheme.COL_MUTED)
	vb.add_child(brand)
	vb.add_child(brand2)
	vb.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	vb.add_child(spacer)

	var b_drive := Button.new()
	b_drive.text = "FREIE FAHRT STARTEN"
	UITheme.style_button(b_drive, UITheme.COL_GREEN, 18)
	b_drive.pressed.connect(func():
		hide_all()
		play_free_roam_requested.emit()
	)
	vb.add_child(b_drive)

	var b_races := Button.new()
	b_races.text = "RENNEN & EVENTS"
	UITheme.style_button(b_races, UITheme.COL_CYAN, 17)
	b_races.pressed.connect(func(): show_races_menu(true))
	vb.add_child(b_races)

	var b_garage := Button.new()
	b_garage.text = "GARAGE & TUNING"
	UITheme.style_button(b_garage, UITheme.COL_VIOLET, 17)
	b_garage.pressed.connect(func():
		hide_all()
		open_garage_requested.emit()
	)
	vb.add_child(b_garage)

	var b_settings := Button.new()
	b_settings.text = "EINSTELLUNGEN"
	UITheme.style_button(b_settings, UITheme.COL_CYAN, 16)
	b_settings.pressed.connect(func(): show_settings_menu(true))
	vb.add_child(b_settings)

	vb.add_child(_make_restart_button(15))

	var b_quit := Button.new()
	b_quit.text = "SPIEL BEENDEN"
	UITheme.style_button(b_quit, UITheme.COL_PINK, 15)
	b_quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(b_quit)


## Button "Spiel neu starten": erst der zweite Klick loescht den Spielstand.
func _make_restart_button(font_size: int) -> Button:
	var b := Button.new()
	b.text = "SPIEL NEU STARTEN"
	UITheme.style_button(b, UITheme.COL_PINK, font_size)
	b.pressed.connect(func():
		if b.text == "SPIEL NEU STARTEN":
			b.text = "SICHER? NOCHMAL KLICKEN"
			return
		GameState.reset_progress()
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	b.visibility_changed.connect(func(): b.text = "SPIEL NEU STARTEN")
	b.mouse_exited.connect(func(): b.text = "SPIEL NEU STARTEN")
	return b


func _build_pause_menu() -> void:
	_pause_panel = ColorRect.new()
	_pause_panel.color = Color(0.01, 0.01, 0.03, 0.62)
	_pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.visible = false
	_root.add_child(_pause_panel)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -210
	card.offset_right = 210
	card.offset_top = -270
	card.offset_bottom = 270
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_CYAN, UITheme.COL_BG_SOLID, 16, 2))
	_pause_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	vb.add_child(UITheme.make_label("PAUSE — MOONLIGHT SOCIETY", 22, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER))

	_add_pause_btn(vb, "WEITERSPIELEN", UITheme.COL_GREEN, _on_pause_resume)
	_add_pause_btn(vb, "RENNEN AUSWAEHLEN", UITheme.COL_CYAN, func(): show_races_menu(false))
	_add_pause_btn(vb, "GARAGE & TUNING", UITheme.COL_VIOLET, _on_pause_garage)
	_add_pause_btn(vb, "POLIZEI-VERFOLGUNG STARTEN / AUS", UITheme.COL_PINK, _on_pause_police)
	_add_pause_btn(vb, "FAHRZEUG AUF STRASSE SETZEN", UITheme.COL_CYAN, _on_pause_reset)
	_add_pause_btn(vb, "AKTIVES RENNEN ABBRECHEN", UITheme.COL_PINK, _on_pause_cancel_race)
	_add_pause_btn(vb, "EINSTELLUNGEN", UITheme.COL_CYAN, func(): show_settings_menu(false))
	_add_pause_btn(vb, "HAUPTMENUE", UITheme.COL_VIOLET, func(): main_menu_requested.emit())
	vb.add_child(_make_restart_button(15))


func _add_pause_btn(parent: VBoxContainer, label_txt: String, accent: Color, cb: Callable) -> void:
	var b := Button.new()
	b.text = label_txt
	UITheme.style_button(b, accent, 15)
	b.pressed.connect(cb)
	parent.add_child(b)


func _on_pause_resume() -> void:
	hide_all()
	resume_requested.emit()


func _on_pause_garage() -> void:
	hide_all()
	open_garage_requested.emit()


func _on_pause_police() -> void:
	hide_all()
	toggle_police_requested.emit()


func _on_pause_reset() -> void:
	hide_all()
	reset_car_requested.emit()


func _on_pause_cancel_race() -> void:
	hide_all()
	cancel_race_requested.emit()


func _build_races_screen() -> void:
	_races_panel = ColorRect.new()
	_races_panel.color = Color(0.01, 0.01, 0.04, 0.72)
	_races_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_races_panel.visible = false
	_root.add_child(_races_panel)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -360
	card.offset_right = 360
	card.offset_top = -310
	card.offset_bottom = 310
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_CYAN, UITheme.COL_BG_SOLID, 16, 2))
	_races_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	vb.add_child(UITheme.make_label("STREETRACING EVENTS", 26, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UITheme.make_label("Waehle ein Rennen — oder fahre in der Stadt direkt in einen leuchtenden Event-Beacon!", 13, UITheme.COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_race_list_box = VBoxContainer.new()
	_race_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_race_list_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_race_list_box)

	var back := Button.new()
	back.text = "ZURUECK"
	UITheme.style_button(back, UITheme.COL_PINK, 16)
	back.pressed.connect(func():
		if _return_to_start:
			show_start_screen()
		else:
			show_pause_menu()
	)
	vb.add_child(back)


func _rebuild_race_cards() -> void:
	for c in _race_list_box.get_children():
		c.queue_free()

	for r in RaceDefinitions.get_all_races():
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_VIOLET, UITheme.COL_BG_DARK, 10, 1))
		_race_list_box.add_child(p)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		p.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		row.add_child(info)

		info.add_child(UITheme.make_label("[%s]  %s" % [str(r["type_label"]), str(r["name"])], 16, UITheme.COL_CYAN))
		info.add_child(UITheme.make_label(str(r["description"]), 13, UITheme.COL_TEXT))
		var best_str := ""
		if GameState.race_records.has(r["id"]):
			best_str = "  |  Bestzeit: %.2fs" % float(GameState.race_records[r["id"]])
		info.add_child(UITheme.make_label("Belohnung: $%s  +  %d XP  |  Heat +%d%s" % [
			DrivingHUD._format_int(int(r["reward_cash"])),
			int(r["reward_xp"]),
			int(r["heat_gain"]),
			best_str,
		], 12, UITheme.COL_GREEN))

		var start_b := Button.new()
		start_b.text = "STARTEN"
		start_b.custom_minimum_size = Vector2(120, 48)
		UITheme.style_button(start_b, UITheme.COL_GREEN, 15)
		var rid: String = str(r["id"])
		start_b.pressed.connect(func():
			hide_all()
			start_race_requested.emit(rid)
		)
		row.add_child(start_b)


func _build_settings_screen() -> void:
	_settings_panel = ColorRect.new()
	_settings_panel.color = Color(0.01, 0.01, 0.04, 0.72)
	_settings_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_panel.visible = false
	_root.add_child(_settings_panel)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -295
	card.offset_right = 295
	card.offset_top = -345
	card.offset_bottom = 345
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_VIOLET, UITheme.COL_BG_SOLID, 16, 2))
	_settings_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	card.add_child(vb)

	vb.add_child(UITheme.make_label("EINSTELLUNGEN", 24, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER))

	_add_slider_setting(vb, "Master Lautstaerke", "master_volume", 0.0, 1.0)
	_add_slider_setting(vb, "Motorensound", "engine_volume", 0.0, 1.0)
	_add_slider_setting(vb, "Effekte & Sirenen", "sfx_volume", 0.0, 1.0)
	_add_slider_setting(vb, "Regen-Intensitaet", "rain_intensity", 0.1, 1.0)
	_add_slider_setting(vb, "Kamera Speed-FOV", "camera_fov_boost", 0.4, 1.4)

	_add_toggle_setting(vb, "Neon Bloom / Glow", "bloom_enabled")
	_add_toggle_setting(vb, "Nasse Strassen-Reflexionen (SSR)", "ssr_enabled")
	_add_toggle_setting(vb, "Dynamische Schatten", "shadows_enabled")
	_add_toggle_setting(vb, "Regen-Partikel", "rain_enabled")
	_add_toggle_setting(vb, "Dynamischer Tag/Nacht-Zyklus", "dynamic_time_cycle")
	_add_toggle_setting(vb, "Automatischer Wetterwechsel", "dynamic_weather_cycle")
	_add_toggle_setting(vb, "Steuerungshinweise im HUD", "show_controls_hint")

	# Quick Time-of-Day & Weather Switchers right in Settings!
	var tw_row := HBoxContainer.new()
	tw_row.add_theme_constant_override("separation", 10)
	vb.add_child(tw_row)
	var t_btn := Button.new()
	t_btn.text = "TAGESZEIT WECHSELN [T]"
	t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.style_button(t_btn, Color(1.0, 0.72, 0.32), 13)
	t_btn.pressed.connect(func(): time_cycle_requested.emit())
	tw_row.add_child(t_btn)

	var w_btn := Button.new()
	w_btn.text = "WETTER WECHSELN [U]"
	w_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.style_button(w_btn, UITheme.COL_CYAN, 13)
	w_btn.pressed.connect(func(): weather_cycle_requested.emit())
	tw_row.add_child(w_btn)

	# Grafik-Preset: AUTO (passt sich an Hardware und gemessene Leistung an) / HOCH / MITTEL / NIEDRIG
	var q_row := HBoxContainer.new()
	vb.add_child(q_row)
	var q_lbl := UITheme.make_label("Grafik-Preset", 14, Color.WHITE)
	q_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_row.add_child(q_lbl)
	var q_btn := Button.new()
	q_btn.custom_minimum_size = Vector2(160, 32)
	var q_map := {"auto": "AUTO", "low": "NIEDRIG", "medium": "MITTEL", "high": "HOCH"}
	var q_text := func(q: String) -> String:
		if q == "auto":
			return "AUTO (%s)" % str(q_map.get(GameState.effective_graphics_quality(), "HOCH"))
		return str(q_map.get(q, "HOCH"))
	q_btn.text = q_text.call(str(GameState.settings.get("graphics_quality", "auto")))
	UITheme.style_button(q_btn, UITheme.COL_CYAN, 13)
	q_btn.pressed.connect(func():
		var order: Array[String] = ["auto", "high", "medium", "low"]
		var idx := order.find(str(GameState.settings.get("graphics_quality", "auto")))
		var nxt := order[(idx + 1) % order.size()]
		GameState.update_setting("graphics_quality", nxt)
		q_btn.text = q_text.call(nxt)
	)
	q_row.add_child(q_btn)

	var back := Button.new()
	back.text = "ZURUECK"
	UITheme.style_button(back, UITheme.COL_GREEN, 16)
	back.pressed.connect(func():
		if _return_to_start:
			show_start_screen()
		else:
			show_pause_menu()
	)
	vb.add_child(back)


func _add_slider_setting(parent: VBoxContainer, label_txt: String, key: String, min_v: float, max_v: float) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := UITheme.make_label(label_txt, 14, UITheme.COL_TEXT)
	l.custom_minimum_size = Vector2(240, 0)
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = 0.05
	sl.value = float(GameState.settings.get(key, 0.8))
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float): GameState.update_setting(key, v))
	row.add_child(sl)


func _add_toggle_setting(parent: VBoxContainer, label_txt: String, key: String) -> void:
	var cb := CheckButton.new()
	cb.text = label_txt
	cb.button_pressed = bool(GameState.settings.get(key, true))
	cb.add_theme_font_size_override("font_size", 14)
	cb.add_theme_color_override("font_color", UITheme.COL_TEXT)
	cb.toggled.connect(func(pressed: bool): GameState.update_setting(key, pressed))
	parent.add_child(cb)


func _build_result_screen() -> void:
	_result_panel = ColorRect.new()
	_result_panel.color = Color(0.01, 0.01, 0.04, 0.68)
	_result_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_panel.visible = false
	_root.add_child(_result_panel)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -260
	card.offset_right = 260
	card.offset_top = -155
	card.offset_bottom = 155
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_GREEN, UITheme.COL_BG_SOLID, 16, 2))
	_result_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_result_title = UITheme.make_label("SIEG!", 26, UITheme.COL_GREEN, HORIZONTAL_ALIGNMENT_CENTER)
	_result_summary = UITheme.make_label("Platz 1 / 4", 16, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_result_rewards = UITheme.make_label("+$8.500 | +450 XP", 22, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_result_title)
	vb.add_child(_result_summary)
	vb.add_child(_result_rewards)

	var b_cont := Button.new()
	b_cont.text = "WEITERFAHREN"
	UITheme.style_button(b_cont, UITheme.COL_GREEN, 16)
	b_cont.pressed.connect(func():
		hide_all()
		resume_requested.emit()
	)
	vb.add_child(b_cont)

	var b_next := Button.new()
	b_next.text = "NAECHSTES RENNEN"
	UITheme.style_button(b_next, UITheme.COL_CYAN, 15)
	b_next.pressed.connect(func(): show_races_menu(false))
	vb.add_child(b_next)
