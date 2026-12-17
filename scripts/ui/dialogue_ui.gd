class_name DialogueUI
extends CanvasLayer
## Interactive Story & Job Dialogue UI for Seoul Lotus Restaurant Owner (Soo-Jin).

signal job_accepted()
signal delivery_requested()
signal dialogue_closed()

var is_open: bool = false
var _panel: PanelContainer
var _speaker_lbl: Label
var _body_lbl: Label
var _btn_box: VBoxContainer


func _ready() -> void:
	layer = 12
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -360
	_panel.offset_right = 360
	_panel.offset_top = -275
	_panel.offset_bottom = -32
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(1.0, 0.78, 0.36), Color(0.05, 0.04, 0.07, 0.94), 14, 2))
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(vbox)

	_speaker_lbl = UITheme.make_label("SOO-JIN  ·  SEOUL LOTUS", 18, Color(1.0, 0.84, 0.44))
	vbox.add_child(_speaker_lbl)

	_body_lbl = UITheme.make_label("", 15, Color(0.95, 0.94, 0.92))
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_body_lbl)

	_btn_box = VBoxContainer.new()
	_btn_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_btn_box)


func open_owner_dialogue(job_done: bool, active_delivery_target: String) -> void:
	is_open = true
	_panel.visible = true
	for ch in _btn_box.get_children():
		ch.queue_free()

	if not job_done:
		_body_lbl.text = "Hallo! Willkommen im Seoul Lotus. Du bist mit dem E-Scooter unterwegs, oder? Ich suche dringend einen zuverlaessigen Fahrer fuer unsere spaeten Lieferungen in der Altstadt. Draussen steht mein Peugeot 106 Rallye — wenn du den Job annimmst, bekommst du die Schluessel und darfst den Wagen danach auch privat fahren!"
		var b_acc := _make_choice_btn("Job annehmen & Schluessel fuer Peugeot 106 erhalten", UITheme.COL_GREEN, 42)
		b_acc.pressed.connect(func():
			close_dialogue()
			job_accepted.emit()
		)
		_btn_box.add_child(b_acc)

		var b_later := _make_choice_btn("Spaeter vielleicht", UITheme.COL_MUTED, 36)
		b_later.pressed.connect(func():
			close_dialogue()
			dialogue_closed.emit()
		)
		_btn_box.add_child(b_later)
	elif active_delivery_target != "":
		_body_lbl.text = "Die heisse Bestellung fuer %s wartet schon! Bring das Essen schnell hin, solange es noch warm ist — ich zahle dir ein gutes Trinkgeld." % active_delivery_target
		var b_ok := _make_choice_btn("Bin schon unterwegs!", UITheme.COL_CYAN, 38)
		b_ok.pressed.connect(func():
			close_dialogue()
			dialogue_closed.emit()
		)
		_btn_box.add_child(b_ok)
	else:
		_body_lbl.text = "Schoen dich wiederzusehen! Wir haben gerade frische Ramen- und Bibimbap-Bestellungen reinbekommen. Hast du Lust auf eine Liefertour durch die Stadt?"
		var b_del := _make_choice_btn("Lieferauftrag annehmen ($1.400+ & Trinkgeld)", UITheme.COL_GREEN, 42)
		b_del.pressed.connect(func():
			close_dialogue()
			delivery_requested.emit()
		)
		_btn_box.add_child(b_del)

		var b_bye := _make_choice_btn("Nur kurz Hallo sagen (Schliessen)", UITheme.COL_MUTED, 36)
		b_bye.pressed.connect(func():
			close_dialogue()
			dialogue_closed.emit()
		)
		_btn_box.add_child(b_bye)


func _make_choice_btn(label_txt: String, accent: Color, min_h: float) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.custom_minimum_size = Vector2(0.0, min_h)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", UITheme.make_panel_style(accent, Color(0.08, 0.09, 0.14, 0.92), 8, 2))
	btn.add_theme_stylebox_override("hover", UITheme.make_panel_style(Color.WHITE, accent.darkened(0.62), 8, 2))
	btn.add_theme_stylebox_override("pressed", UITheme.make_panel_style(accent, accent.darkened(0.45), 8, 2))
	return btn


func close_dialogue() -> void:
	is_open = false
	if _panel:
		_panel.visible = false
