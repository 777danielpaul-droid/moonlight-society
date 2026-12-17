class_name GarageUI
extends CanvasLayer
## Interactive 3D Garage & Tuning Interface for Moonlight Society.
## Allows real-time vehicle switching, paint/rim/underglow/spoiler/bodykit/suspension
## visual customization, and Engine/Turbo/Brakes/Tires performance upgrades.

signal exit_garage_requested()

var _root: Control
var _scroll: ScrollContainer
var _money_lbl: Label
var _car_title_lbl: Label
var _car_sub_lbl: Label
var _status_lbl: Label
var _content_box: VBoxContainer
var _tab_buttons: Dictionary = {}
var _current_tab: String = "visual"
var _refresh_queued: bool = false
var _pending_car_id: String = ""


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)

	_build_layout()
	GameState.money_changed.connect(_on_money_changed)
	GameState.car_config_changed.connect(_on_car_config_changed)


func _process(_delta: float) -> void:
	if _pending_car_id.is_empty():
		return
	if CarVisualBuilder.is_car_ready(_pending_car_id):
		var target_id: String = _pending_car_id
		_pending_car_id = ""
		if _status_lbl:
			_status_lbl.text = "LIVE 3D TUNING — Aenderungen sofort sichtbar!"
		GameState.select_car(target_id)
		_queue_refresh()


func open_garage() -> void:
	CarVisualBuilder.start_background_preload()
	_pending_car_id = ""
	_root.visible = true
	_switch_tab("visual")


func close_garage() -> void:
	_pending_car_id = ""
	_root.visible = false


func _on_money_changed(_m: int) -> void:
	if _root and _root.visible:
		_queue_refresh()


func _on_car_config_changed() -> void:
	if _root and _root.visible:
		_queue_refresh()


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	call_deferred("_do_refresh")


func _do_refresh() -> void:
	_refresh_queued = false
	if not _root or not _root.visible:
		return
	_refresh_header_and_tab()


func _build_layout() -> void:
	# Left floating glass panel so 65% of screen showcases the live orbiting 3D supercar!
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 24
	panel.offset_right = 468
	panel.offset_top = 24
	panel.offset_bottom = -24
	panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_VIOLET, UITheme.COL_BG_SOLID, 14, 2))
	_root.add_child(panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 12)
	panel.add_child(main_v)

	# Header
	var hdr := HBoxContainer.new()
	main_v.add_child(hdr)
	var title := UITheme.make_label("MOONLIGHT GARAGE", 22, UITheme.COL_CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	_money_lbl = UITheme.make_label("$35.000", 19, UITheme.COL_GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	hdr.add_child(_money_lbl)

	_car_title_lbl = UITheme.make_label("Ferrari F8 Tributo LBWK", 17, Color.WHITE)
	_car_sub_lbl = UITheme.make_label("Liberty Walk Widebody V8 Twin-Turbo", 13, UITheme.COL_MUTED)
	main_v.add_child(_car_title_lbl)
	main_v.add_child(_car_sub_lbl)

	# Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	main_v.add_child(tab_row)
	for tab_spec in [["cars", "FAHRZEUGE"], ["visual", "OPTIK"], ["perf", "LEISTUNG"]]:
		var btn := Button.new()
		btn.text = str(tab_spec[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.style_button(btn, UITheme.COL_CYAN, 14)
		var key: String = str(tab_spec[0])
		btn.pressed.connect(_switch_tab.bind(key))
		tab_row.add_child(btn)
		_tab_buttons[key] = btn

	# Scrollable tuning list
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(_scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content_box)

	# Exit Button
	var exit_btn := Button.new()
	exit_btn.text = "ZURUECK AUF DIE STRASSE"
	UITheme.style_button(exit_btn, UITheme.COL_GREEN, 16)
	exit_btn.pressed.connect(_on_exit_pressed)
	main_v.add_child(exit_btn)

	# Bottom-right showroom hint
	var hint := PanelContainer.new()
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_left = -380
	hint.offset_right = -24
	hint.offset_top = -62
	hint.offset_bottom = -24
	hint.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_CYAN, UITheme.COL_BG_DARK, 8, 1))
	_root.add_child(hint)
	_status_lbl = UITheme.make_label("LIVE 3D TUNING — Aenderungen sofort sichtbar!", 13, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	hint.add_child(_status_lbl)


func _on_exit_pressed() -> void:
	exit_garage_requested.emit()


func _switch_tab(tab_key: String) -> void:
	_current_tab = tab_key
	for k in _tab_buttons.keys():
		UITheme.style_button(_tab_buttons[k], UITheme.COL_PINK if k == tab_key else UITheme.COL_CYAN, 14)
	if _scroll:
		_scroll.scroll_vertical = 0
	_refresh_header_and_tab()


func _refresh_header_and_tab() -> void:
	if not _content_box:
		return
	var prev_scroll: int = _scroll.scroll_vertical if _scroll else 0
	var cat := GameState.get_current_car_catalog()
	_money_lbl.text = "$%s" % DrivingHUD._format_int(GameState.money)
	_car_title_lbl.text = str(cat.get("name", ""))
	_car_sub_lbl.text = str(cat.get("subtitle", ""))

	for child in _content_box.get_children():
		_content_box.remove_child(child)
		child.queue_free()

	match _current_tab:
		"cars":
			_populate_cars_tab()
		"visual":
			_populate_visual_tab()
		"perf":
			_populate_performance_tab()

	if _scroll:
		_scroll.scroll_vertical = prev_scroll


func _on_select_car_pressed(car_id: String) -> void:
	if car_id == GameState.selected_car_id:
		return
	CarVisualBuilder.start_background_preload()
	if CarVisualBuilder.is_car_ready(car_id):
		_pending_car_id = ""
		GameState.select_car(car_id)
		_queue_refresh()
	else:
		_pending_car_id = car_id
		if _status_lbl:
			_status_lbl.text = "Lade 3D-Fahrzeugmodell..."
		_queue_refresh()


func _populate_cars_tab() -> void:
	for car_id_v in GameState.CAR_CATALOG.keys():
		var car_id: String = str(car_id_v)
		var c: Dictionary = GameState.CAR_CATALOG[car_id]
		var selected: bool = (car_id == GameState.selected_car_id)
		var loading_this: bool = (car_id == _pending_car_id)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_GREEN if selected else UITheme.COL_VIOLET, UITheme.COL_BG_DARK, 10, 2 if selected else 1))
		_content_box.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		card.add_child(vb)
		vb.add_child(UITheme.make_label(str(c["name"]), 16, UITheme.COL_GREEN if selected else Color.WHITE))
		vb.add_child(UITheme.make_label(str(c["subtitle"]), 12, UITheme.COL_MUTED))
		vb.add_child(UITheme.make_label("Top Speed: %d km/h" % int(c["base_top_speed"]), 12, UITheme.COL_CYAN))

		var btn := Button.new()
		if selected:
			btn.text = "AUSGEWAEHLT"
			btn.disabled = true
		elif loading_this:
			btn.text = "LADE FAHRZEUG..."
			btn.disabled = true
		else:
			btn.text = "FAHRZEUG WAEHLEN"
			btn.disabled = false
		UITheme.style_button(btn, UITheme.COL_GREEN if selected else UITheme.COL_CYAN, 14)
		btn.pressed.connect(_on_select_car_pressed.bind(car_id))
		vb.add_child(btn)


func _populate_visual_tab() -> void:
	var cfg := GameState.get_current_car_config()

	_add_option_cycle_row("LACKIERUNG", "paint", GameState.PAINT_OPTIONS, cfg)
	_add_simple_cycle_row("FELGEN-DESIGN", "rim_style", GameState.RIM_STYLE_OPTIONS, cfg)
	_add_option_cycle_row("FELGENFARBE", "rim_color", GameState.RIM_COLOR_OPTIONS, cfg)
	_add_option_cycle_row("NEON-UNTERBODEN", "underglow", GameState.UNDERGLOW_OPTIONS, cfg)
	_add_simple_cycle_row("HECKFLUEGEL / SPOILER", "spoiler", GameState.SPOILER_OPTIONS, cfg)
	_add_simple_cycle_row("BODYKIT / KAROSSERIE", "bodykit", GameState.BODYKIT_OPTIONS, cfg)
	_add_option_cycle_row("FAHRWERK / TIEFERLEGUNG", "ride_height", GameState.RIDE_HEIGHT_OPTIONS, cfg)


func _on_cycle_option(key: String, keys: Array, current_idx: int, dir: int) -> void:
	if keys.is_empty():
		return
	var next_idx: int = (current_idx + dir + keys.size()) % keys.size()
	GameState.set_car_option(key, keys[next_idx])


func _add_option_cycle_row(title: String, key: String, options_dict: Dictionary, cfg: Dictionary) -> void:
	var keys: Array = options_dict.keys()
	var current: String = str(cfg.get(key, keys[0]))
	var idx: int = keys.find(current)
	if idx < 0:
		idx = 0
	var info: Dictionary = options_dict[keys[idx]]
	var label_txt: String = str(info.get("label", keys[idx]))
	_build_cycle_widget(title, label_txt, key, keys, idx)


func _add_simple_cycle_row(title: String, key: String, options_dict: Dictionary, cfg: Dictionary) -> void:
	var keys: Array = options_dict.keys()
	var current: String = str(cfg.get(key, keys[0]))
	var idx: int = keys.find(current)
	if idx < 0:
		idx = 0
	var label_txt: String = str(options_dict[keys[idx]])
	_build_cycle_widget(title, label_txt, key, keys, idx)


func _build_cycle_widget(title: String, current_label: String, key: String, keys: Array, idx: int) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.35, 0.45, 0.72, 0.55), UITheme.COL_BG_DARK, 8, 1))
	_content_box.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)
	vb.add_child(UITheme.make_label(title, 12, UITheme.COL_CYAN))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)

	var prev_b := Button.new()
	prev_b.text = "<"
	prev_b.custom_minimum_size = Vector2(42, 34)
	UITheme.style_button(prev_b, UITheme.COL_VIOLET, 16)
	prev_b.pressed.connect(_on_cycle_option.bind(key, keys, idx, -1))
	row.add_child(prev_b)

	var val_lbl := UITheme.make_label(current_label, 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(val_lbl)

	var next_b := Button.new()
	next_b.text = ">"
	next_b.custom_minimum_size = Vector2(42, 34)
	UITheme.style_button(next_b, UITheme.COL_VIOLET, 16)
	next_b.pressed.connect(_on_cycle_option.bind(key, keys, idx, 1))
	row.add_child(next_b)


func _on_upgrade_pressed(stat_key: String) -> void:
	GameState.upgrade_performance(stat_key)


func _populate_performance_tab() -> void:
	var cfg := GameState.get_current_car_config()
	var specs: Array[Array] = [
		["MOTORLEISTUNG", "engine_level", "Erhoeht Beschleunigung & Hoechstgeschwindigkeit"],
		["TWIN-TURBO", "turbo_level", "Staerkerer Nitro-Schub & hoeheres Drehmoment"],
		["BREMSANLAGE", "brakes_level", "Kuerzerer Bremsweg & praeziseres Anbremsen"],
		["SPORTREIFEN", "tires_level", "Hoeherer Kurven-Grip & stabileres Driften"],
	]
	for sp in specs:
		var title: String = str(sp[0])
		var key: String = str(sp[1])
		var desc: String = str(sp[2])
		var lvl: int = int(cfg.get(key, 1))
		var cost: int = GameState.get_upgrade_cost(key)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_CYAN, UITheme.COL_BG_DARK, 9, 1))
		_content_box.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var top := HBoxContainer.new()
		vb.add_child(top)
		var tl := UITheme.make_label(title, 15, Color.WHITE)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tl)
		top.add_child(UITheme.make_label("STUFE %d / 4" % lvl, 14, UITheme.COL_PINK))

		vb.add_child(UITheme.make_label(desc, 12, UITheme.COL_MUTED))

		var bar := UITheme.make_progress_bar(UITheme.COL_GREEN, 10.0)
		bar.min_value = 0.0
		bar.max_value = 4.0
		bar.value = float(lvl)
		vb.add_child(bar)

		var btn := Button.new()
		if cost < 0:
			btn.text = "MAXIMAL AUSGEBAUT"
			btn.disabled = true
			UITheme.style_button(btn, UITheme.COL_GREEN, 14)
		else:
			btn.text = "UPGRADE KAUFEN  ($%s)" % DrivingHUD._format_int(cost)
			btn.disabled = GameState.money < cost
			UITheme.style_button(btn, UITheme.COL_GREEN if GameState.money >= cost else UITheme.COL_PINK, 14)
			btn.pressed.connect(_on_upgrade_pressed.bind(key))
		vb.add_child(btn)
