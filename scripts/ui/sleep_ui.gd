class_name SleepUI
extends CanvasLayer
## Cozy Sleep & Time-Skip UI for the Player's Home ("Dein Zuhause").
## Opens automatically upon entering the house (and via [E] inside near the bed),
## lets the player pick 1..24 hours to sleep with live wake-up time preview,
## and plays a smooth fade-to-black sleep transition while advancing world time!

signal sleep_midpoint_reached(hours: int)
signal sleep_finished(hours: int)
signal sleep_cancelled()

var is_open: bool = false
var is_sleeping: bool = false

var _panel: PanelContainer
var _now_label: Label
var _quick_grid: GridContainer
var _slider: HSlider
var _slider_lbl: Label
var _sleep_btn: Button

var _fade_rect: ColorRect
var _fade_title: Label
var _fade_clock: Label

var _current_hour: float = 18.5
var _selected_hours: int = 8


func _ready() -> void:
	layer = 14
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Cozy Centered Sleep Selection Card
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -330
	_panel.offset_right = 330
	_panel.offset_top = -235
	_panel.offset_bottom = 235
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.96, 0.78, 0.42), Color(0.045, 0.045, 0.075, 0.95), 16, 2))
	root.add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_panel.add_child(vb)

	vb.add_child(UITheme.make_label("DEIN ZUHAUSE  ·  SCHLAFEN", 22, Color(1.0, 0.86, 0.50), HORIZONTAL_ALIGNMENT_CENTER))
	_now_label = UITheme.make_label("Aktuelle Uhrzeit: 18:30 (Goldene Stunde)", 14, Color(0.84, 0.90, 0.98), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_now_label)

	vb.add_child(UITheme.make_label("Wie viele Stunden sollen vergehen?", 14, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER))

	_quick_grid = GridContainer.new()
	_quick_grid.columns = 2
	_quick_grid.add_theme_constant_override("h_separation", 10)
	_quick_grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(_quick_grid)

	# Custom Slider (1..24 hours) for any exact duration
	var sl_box := VBoxContainer.new()
	sl_box.add_theme_constant_override("separation", 5)
	vb.add_child(sl_box)

	_slider_lbl = UITheme.make_label("8 Stunden schlafen  ->  Aufwachen um 02:30", 14, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	sl_box.add_child(_slider_lbl)

	_slider = HSlider.new()
	_slider.min_value = 1
	_slider.max_value = 24
	_slider.step = 1
	_slider.value = 8
	_slider.value_changed.connect(_on_slider_changed)
	sl_box.add_child(_slider)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 12)
	vb.add_child(action_row)

	_sleep_btn = _make_btn("SCHLAFEN (8 STUNDEN)", UITheme.COL_GREEN, 44)
	_sleep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sleep_btn.pressed.connect(func(): _begin_sleep(_selected_hours))
	action_row.add_child(_sleep_btn)

	var cancel_btn := _make_btn("Nur umschauen", UITheme.COL_MUTED, 44)
	cancel_btn.custom_minimum_size = Vector2(165, 44)
	cancel_btn.pressed.connect(func():
		close_menu()
		sleep_cancelled.emit()
	)
	action_row.add_child(cancel_btn)

	# 2. Full-Screen Cinematic Fade-to-Black Sleep Transition Layer
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.015, 0.018, 0.035, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_rect.visible = false
	root.add_child(_fade_rect)

	var fbox := VBoxContainer.new()
	fbox.set_anchors_preset(Control.PRESET_CENTER)
	fbox.offset_left = -280
	fbox.offset_right = 280
	fbox.offset_top = -55
	fbox.offset_bottom = 55
	fbox.add_theme_constant_override("separation", 10)
	_fade_rect.add_child(fbox)

	_fade_title = UITheme.make_label("Du schlaefst ...", 26, Color(1.0, 0.88, 0.56), HORIZONTAL_ALIGNMENT_CENTER)
	_fade_clock = UITheme.make_label("18:30  ->  02:30", 20, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	fbox.add_child(_fade_title)
	fbox.add_child(_fade_clock)


func open_sleep_menu(current_hour: float, current_period: String, current_weather: String) -> void:
	if is_sleeping:
		return
	_current_hour = fposmod(current_hour, 24.0)
	is_open = true
	_panel.visible = true
	_now_label.text = "Aktuelle Uhrzeit: %s (%s · %s)" % [
		_fmt_clock(_current_hour),
		current_period,
		current_weather,
	]

	for ch in _quick_grid.get_children():
		ch.queue_free()

	for hrs in [1, 2, 4, 6, 8, 12]:
		var wake_h := fposmod(_current_hour + float(hrs), 24.0)
		var lbl := "+%d Std  ->  %s (%s)" % [hrs, _fmt_clock(wake_h), _period_name(wake_h)]
		var b := _make_btn(lbl, UITheme.COL_CYAN if hrs < 8 else Color(0.98, 0.78, 0.36), 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h_cap: int = hrs
		b.pressed.connect(func(): _begin_sleep(h_cap))
		_quick_grid.add_child(b)

	_slider.value = _selected_hours
	_refresh_slider_preview()


func close_menu() -> void:
	is_open = false
	if _panel:
		_panel.visible = false


func _on_slider_changed(val: float) -> void:
	_selected_hours = int(round(val))
	_refresh_slider_preview()


func _refresh_slider_preview() -> void:
	var wake_h := fposmod(_current_hour + float(_selected_hours), 24.0)
	var unit := "Stunde" if _selected_hours == 1 else "Stunden"
	_slider_lbl.text = "%d %s schlafen  ->  Aufwachen um %s (%s)" % [
		_selected_hours, unit, _fmt_clock(wake_h), _period_name(wake_h)
	]
	_sleep_btn.text = "SCHLAFEN (%d %s)" % [_selected_hours, unit.to_upper()]


func _begin_sleep(hours: int) -> void:
	if is_sleeping:
		return
	close_menu()
	is_sleeping = true
	var start_h := _current_hour
	var wake_h := fposmod(start_h + float(hours), 24.0)
	var unit := "Stunde" if hours == 1 else "Stunden"

	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	_fade_title.modulate.a = 0.0
	_fade_clock.modulate.a = 0.0
	_fade_title.text = "Du schlaefst %d %s..." % [hours, unit]
	_fade_clock.text = "%s  ->  %s (%s)" % [_fmt_clock(start_h), _fmt_clock(wake_h), _period_name(wake_h)]

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.55)
	tw.tween_property(_fade_title, "modulate:a", 1.0, 0.45)
	tw.tween_property(_fade_clock, "modulate:a", 1.0, 0.45)
	await tw.finished

	# Advance exact world time while screen is peacefully dark!
	sleep_midpoint_reached.emit(hours)

	await get_tree().create_timer(0.65).timeout

	_fade_title.text = "Ausgeruht · %s (%s)" % [_fmt_clock(wake_h), _period_name(wake_h)]
	var tw_out := create_tween()
	tw_out.set_parallel(true)
	tw_out.tween_property(_fade_rect, "color:a", 0.0, 0.68)
	tw_out.tween_property(_fade_title, "modulate:a", 0.0, 0.45)
	tw_out.tween_property(_fade_clock, "modulate:a", 0.0, 0.45)
	await tw_out.finished

	_fade_rect.visible = false
	is_sleeping = false
	sleep_finished.emit(hours)


func _make_btn(label_txt: String, accent: Color, min_h: float) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.custom_minimum_size = Vector2(0.0, min_h)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", UITheme.make_panel_style(accent, Color(0.08, 0.09, 0.14, 0.92), 8, 2))
	btn.add_theme_stylebox_override("hover", UITheme.make_panel_style(Color.WHITE, accent.darkened(0.60), 8, 2))
	btn.add_theme_stylebox_override("pressed", UITheme.make_panel_style(accent, accent.darkened(0.42), 8, 2))
	return btn


static func _fmt_clock(h_val: float) -> String:
	var hh := int(floor(fposmod(h_val, 24.0))) % 24
	var mm := int(floor((h_val - floor(h_val)) * 60.0)) % 60
	return "%02d:%02d" % [hh, mm]


static func _period_name(h_val: float) -> String:
	var h := fposmod(h_val, 24.0)
	if h >= 5.2 and h < 7.6:
		return "Sonnenaufgang"
	elif h >= 7.6 and h < 12.0:
		return "Vormittag"
	elif h >= 12.0 and h < 16.8:
		return "Nachmittag"
	elif h >= 16.8 and h < 19.6:
		return "Goldene Stunde"
	elif h >= 19.6 and h < 21.4:
		return "Blaue Stunde"
	return "Sternennacht"
