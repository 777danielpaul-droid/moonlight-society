class_name NPCInteractionUI
extends CanvasLayer
## Dynamic Living City Conversation, Trade & Event-Choice UI.
## Displays speaker name, role, current relationship/memory badge, context-aware
## natural dialogue (time, weather, player car, shared history!), and branching choices!

signal choice_selected(action_id: String, payload: Dictionary)
signal closed()

var is_open: bool = false
var _panel: PanelContainer
var _header_lbl: Label
var _meta_lbl: Label
var _body_lbl: Label
var _btn_box: VBoxContainer


func _ready() -> void:
	layer = 13
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -390
	_panel.offset_right = 390
	_panel.offset_top = -315
	_panel.offset_bottom = -28
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_CYAN, Color(0.04, 0.045, 0.08, 0.95), 14, 2))
	root.add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_panel.add_child(vb)

	_header_lbl = UITheme.make_label("NAME · ROLLE", 19, UITheme.COL_CYAN)
	vb.add_child(_header_lbl)

	_meta_lbl = UITheme.make_label("Beziehung: Bekannter  |  Aktivitaet: ...", 12, Color(0.74, 0.80, 0.92))
	vb.add_child(_meta_lbl)

	_body_lbl = UITheme.make_label("", 15, Color(0.96, 0.96, 0.98))
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_body_lbl)

	_btn_box = VBoxContainer.new()
	_btn_box.add_theme_constant_override("separation", 7)
	vb.add_child(_btn_box)


func open_dialogue(
	speaker: String,
	role: String,
	relation_label: String,
	activity: String,
	accent: Color,
	body_text: String,
	choices: Array[Dictionary]
) -> void:
	is_open = true
	_panel.visible = true
	_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(accent, Color(0.04, 0.045, 0.08, 0.95), 14, 2))
	_header_lbl.text = "%s  ·  %s" % [speaker.to_upper(), role.to_upper()]
	_header_lbl.add_theme_color_override("font_color", accent)
	_meta_lbl.text = "Beziehung: %s   |   Gerade: %s" % [relation_label, activity]
	_body_lbl.text = body_text

	for ch in _btn_box.get_children():
		ch.queue_free()

	for c in choices:
		var lbl: String = str(c["label"])
		var act: String = str(c["action"])
		var col: Color = c.get("color", UITheme.COL_CYAN)
		var pay: Dictionary = c.get("payload", {})
		var btn := _make_choice_btn(lbl, col, 40.0)
		btn.pressed.connect(func():
			close_dialogue()
			choice_selected.emit(act, pay)
		)
		_btn_box.add_child(btn)


func close_dialogue() -> void:
	is_open = false
	if _panel:
		_panel.visible = false


func _make_choice_btn(label_txt: String, accent: Color, min_h: float) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.custom_minimum_size = Vector2(0.0, min_h)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", UITheme.make_panel_style(accent, Color(0.08, 0.09, 0.14, 0.92), 8, 2))
	btn.add_theme_stylebox_override("hover", UITheme.make_panel_style(Color.WHITE, accent.darkened(0.60), 8, 2))
	btn.add_theme_stylebox_override("pressed", UITheme.make_panel_style(accent, accent.darkened(0.42), 8, 2))
	return btn
