class_name SimDebugOverlay
extends CanvasLayer
## Entwickler-Overlay der Society-Simulation.
## F9 = an/aus, F10 = naechster NPC, Shift+F10 = voriger NPC.
## Zeigt je NPC Aktion, Ort, Beduerfnisse und Geld; fuer den gewaehlten NPC Persoenlichkeit, Ziele
## und die letzten Entscheidungen samt Begruendung.

var _society: SocietySim
var _label: Label
var _selected: int = 0
var _accum: float = 0.0


func _ready() -> void:
	layer = 120
	visible = false
	_society = get_node_or_null("/root/Society") as SocietySim

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(14, 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.07, 0.86)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 12)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Menlo", "Monaco", "Courier New"])
	_label.add_theme_font_override("font", font)
	_label.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	panel.add_child(_label)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_F9:
		visible = not visible
		_accum = 1.0
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_F10 and visible and _society != null and not _society.minds.is_empty():
		_selected += -1 if key.shift_pressed else 1
		_selected = posmod(_selected, _society.minds.size())
		_accum = 1.0
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible or _society == null:
		return
	_accum += delta
	if _accum < 0.25:
		return
	_accum = 0.0
	_label.text = _build_text()


func _bar(v: float) -> String:
	var n := clampi(int(round(v / 10.0)), 0, 10)
	return "[" + "#".repeat(n) + "-".repeat(10 - n) + "]"


func _build_text() -> String:
	var ids: Array = _society.minds.keys()
	if ids.is_empty():
		return "SOCIETY SIM: keine Buerger registriert"
	_selected = posmod(_selected, ids.size())
	var t := PackedStringArray()
	t.append("SOCIETY SIM | %s | Wetter: %s | F9 aus | F10 NPC | * = klass. Gruppenplan" % [_society.time_label(), _society.current_weather])
	t.append("")
	for i in range(ids.size()):
		var m: NPCMind = _society.minds[ids[i]]
		var mark := ">" if i == _selected else " "
		var place := SimActions.place_label(str(m.intent.get("place_id", "-")))
		t.append("%s %-15s %-9s %-22s E%3d H%3d S%3d F%3d $%5d%s" % [
			mark,
			m.display_name.substr(0, 15),
			str(m.intent.get("action", "-")),
			place.substr(0, 22),
			int(m.needs["energy"]), int(m.needs["hunger"]), int(m.needs["social"]), int(m.needs["fun"]),
			int(m.cash),
			" *" if (_society.defs.get(m.id, {}) as Dictionary).has("group_slot") else "",
		])

	var sel: NPCMind = _society.minds[ids[_selected]]
	t.append("")
	t.append("=== %s (%s) | Geld %d | Nachteule %.2f ===" % [sel.display_name, sel.role_id, int(sel.cash), sel.chronotype])
	var tr := PackedStringArray()
	for tid in NPCMind.TRAIT_IDS:
		tr.append("%s %.2f" % [str(NPCMind.TRAIT_LABELS[tid]), float(sel.traits[tid])])
	t.append("Persoenlichkeit: " + ", ".join(tr))
	for need in SimActions.NEED_IDS:
		t.append("%-13s %s %3d" % [str(SimActions.NEED_LABELS[need]), _bar(float(sel.needs[need])), int(sel.needs[need])])
	t.append("Geld          %s %3d" % [_bar(sel.money_value()), int(sel.money_value())])
	for g in sel.goals:
		t.append("Ziel: %s (%d%%)" % [str(g["label"]), int(float(g["progress"]) * 100.0)])
	t.append("Arbeit: %s | Rueckzug: %s | Ziele erreicht: %d" % [
		SimActions.place_label(sel.work_place) if sel.work_place != "" else "-",
		SimActions.place_label(sel.home_place),
		sel.goals_completed,
	])
	t.append("Absicht: %s" % str(sel.intent.get("activity", "-")))
	t.append("Warum: %s" % str(sel.intent.get("why", "-")))
	t.append("")
	t.append("Letzte Entscheidungen:")
	for e in _society.get_recent_decisions(sel.id, 6):
		t.append("  %s  %s@%s  (%s)" % [str(e["time"]), str(e["action"]), str(e["place"]), str(e["why"])])
	return "\n".join(t)
