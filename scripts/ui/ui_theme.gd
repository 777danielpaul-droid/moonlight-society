class_name UITheme
extends RefCounted
## Shared UI styling for Moonlight Society.
## Design language ported from aitoys-tech: "Glass-on-Silicon" — smoked purple
## glass, 45-degree chamfers, 1px iridescent violet/blue rim, circuit traces.

# Palette (aitoys-tech tokens, dark theme)
const COL_VOID := Color(0.0, 0.0, 0.0)
const COL_SMOKE := Color(0.031, 0.008, 0.078, 0.92)      # #080214
const COL_DEEP := Color(0.008, 0.016, 0.055, 0.95)       # #02040e
const COL_UV := Color(0.518, 0.239, 1.0)                 # #843dff
const COL_COBALT := Color(0.122, 0.412, 1.0)             # #1f69ff
const COL_BLUE := Color(0.239, 0.494, 1.0)               # #0056eb
const COL_MINT := Color(0.439, 1.0, 0.859)               # #70ffdb
const COL_TAG := Color(0.875, 0.937, 1.0)                # #dfefff

# Legacy names kept so every UI script keeps working unchanged.
const COL_BG_DARK := COL_SMOKE
const COL_BG_SOLID := COL_DEEP
const COL_CYAN := Color(0.361, 0.745, 1.0)               # #5cbeff
const COL_PINK := Color(1.0, 0.361, 0.659)               # #ff5ca8
const COL_VIOLET := COL_UV
const COL_GREEN := COL_MINT
const COL_TEXT := Color(0.875, 0.957, 1.0)               # #dff4ff
const COL_MUTED := Color(0.478, 0.6, 0.72)

const CUT_LG := 16.0
const CUT_MD := 12.0
const CUT_SM := 9.0


## One factory for every panel in the project: rounded rectangles are gone.
static func make_panel_style(border_color: Color = COL_UV, bg: Color = COL_SMOKE, radius: int = 10, border_w: int = 2) -> GlassCutStyleBox:
	return GlassCutStyleBox.new(border_color, bg, float(clampi(radius, 6, 18)), float(border_w))


static func style_button(btn: Button, accent: Color = COL_CYAN, font_size: int = 16) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", accent)

	# Idle stays dark; the dichroic rim only lights up on hover/focus.
	var normal := make_panel_style(Color(accent.r, accent.g, accent.b, 0.5), Color(0.031, 0.012, 0.078, 0.9), 9, 1)
	var hover := make_panel_style(accent, Color(accent.r * 0.12, accent.g * 0.14, accent.b * 0.25, 0.95), 9, 2)
	var pressed := make_panel_style(COL_PINK, Color(0.16, 0.03, 0.22, 0.96), 9, 2)
	var disabled := make_panel_style(Color(0.25, 0.28, 0.35, 0.35), Color(0.03, 0.03, 0.06, 0.6), 9, 1)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.custom_minimum_size = Vector2(0, 40)


static func make_label(text: String, size: int = 16, color: Color = COL_TEXT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func make_progress_bar(fill_color: Color, height: float = 14.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height)
	var bg := AngularFillStyleBox.new(Color(0.02, 0.028, 0.075, 0.24), 4.0)
	bg.border_color = Color(0.35, 0.35, 0.65, 0.24)
	var fg := AngularFillStyleBox.new(fill_color, 4.0)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


## Angular circuit frame used as the minimap backdrop: chamfered smoked glass,
## 1px UV/blue frame, 45-degree trace corners and a faint measurement grid.
static func draw_circuit_frame(ci: CanvasItem, rect: Rect2, cut: float = 14.0) -> void:
	var pts := GlassCutStyleBox.chamfer_points(rect, cut)
	var cols := PackedColorArray()
	for p in pts:
		var t := clampf((p.x - rect.position.x) / rect.size.x * 0.5 + (p.y - rect.position.y) / rect.size.y * 0.5, 0.0, 1.0)
		cols.append(Color(0.031, 0.008, 0.078, 0.36).lerp(Color(0.004, 0.012, 0.039, 0.40), t))
	ci.draw_polygon(pts, cols)

	# Faint grid.
	var grid_col := Color(0.36, 0.42, 0.78, 0.08)
	for i in range(1, 6):
		var x := rect.position.x + rect.size.x * float(i) / 6.0
		var y := rect.position.y + rect.size.y * float(i) / 6.0
		ci.draw_line(Vector2(x, rect.position.y + cut * 0.5), Vector2(x, rect.end.y - cut * 0.5), grid_col, 1.0)
		ci.draw_line(Vector2(rect.position.x + cut * 0.5, y), Vector2(rect.end.x - cut * 0.5, y), grid_col, 1.0)

	# Iridescent frame.
	for i in 8:
		var c := COL_UV.lerp(COL_COBALT, float(i) / 7.0)
		c.a = 0.70
		ci.draw_line(pts[i], pts[(i + 1) % 8], c, 1.0, true)

	# 45-degree circuit-trace corners.
	var trace := Color(0.357, 0.608, 1.0, 0.45)
	ci.draw_line(pts[0] + Vector2(4, 6), pts[0] + Vector2(16, 6), trace, 1.0)
	ci.draw_line(pts[0] + Vector2(16, 6), pts[0] + Vector2(22, 0), trace, 1.0)
	ci.draw_line(pts[4] - Vector2(4, 6), pts[4] - Vector2(16, 6), trace, 1.0)
	ci.draw_line(pts[4] - Vector2(16, 6), pts[4] - Vector2(22, 0), trace, 1.0)

	# Specular hairline.
	ci.draw_line(
		Vector2(rect.position.x + cut, rect.position.y + 1.5),
		Vector2(rect.end.x - cut, rect.position.y + 1.5),
		Color(0.921, 0.965, 1.0, 0.45), 1.0
	)
