class_name UITheme
extends RefCounted
## Shared Dark Neon UI styling utilities for Moonlight Society.

const COL_BG_DARK := Color(0.035, 0.04, 0.08, 0.86)
const COL_BG_SOLID := Color(0.05, 0.055, 0.11, 0.94)
const COL_CYAN := Color(0.0, 0.94, 1.0)
const COL_PINK := Color(1.0, 0.16, 0.62)
const COL_VIOLET := Color(0.64, 0.22, 1.0)
const COL_GREEN := Color(0.22, 1.0, 0.18)
const COL_TEXT := Color(0.94, 0.96, 1.0)
const COL_MUTED := Color(0.62, 0.68, 0.82)


static func make_panel_style(border_color: Color = COL_CYAN, bg: Color = COL_BG_DARK, radius: int = 10, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_color
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(border_color.r, border_color.g, border_color.b, 0.18)
	sb.shadow_size = 8
	return sb


static func style_button(btn: Button, accent: Color = COL_CYAN, font_size: int = 16) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", accent)

	var normal := make_panel_style(Color(accent.r, accent.g, accent.b, 0.55), Color(0.06, 0.07, 0.14, 0.88), 8, 1)
	var hover := make_panel_style(accent, Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.28, 0.95), 8, 2)
	var pressed := make_panel_style(COL_PINK, Color(0.16, 0.05, 0.22, 0.98), 8, 2)
	var disabled := make_panel_style(Color(0.25, 0.28, 0.35, 0.35), Color(0.05, 0.05, 0.08, 0.55), 8, 1)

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
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.09, 0.15, 0.9)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb
