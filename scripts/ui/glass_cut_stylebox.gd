class_name GlassCutStyleBox
extends StyleBox
## "Glass-on-Silicon" panel style ported from the aitoys-tech design system.
##
## Mirrors the CSS chip primitive: an extruded violet/blue slab underneath, a
## 1px iridescent rim, smoked Black Pearl glass with UV + cobalt radial fog,
## a diagonal specular sheen, a top hairline and microchip pins. All corners
## are 45-degree chamfers (no rounded rectangles).

const UV := Color(0.518, 0.239, 1.0)          # #843dff / hsl(262 100% 62%)
const UV_HOT := Color(0.353, 0.0, 0.902)      # #5a00f5 / hsl(262 100% 48%)
const COBALT := Color(0.122, 0.412, 1.0)      # #1f69ff / hsl(220 100% 56%)
const BLUE_HOT := Color(0.0, 0.337, 0.922)    # #0056eb / hsl(218 100% 46%)
const GLASS_ALPHA := 0.26   # cap for all panel fills — the 3D world shows through
const SLAB_ALPHA := 0.12    # extruded die: only a faint shadow, not a second panel
const SLAB_VIOLET := Color(0.208, 0.051, 0.478, SLAB_ALPHA)  # #350d7a
const SLAB_BLUE := Color(0.043, 0.110, 0.361, SLAB_ALPHA)    # #0b1c5c
const SLAB_DARK := Color(0.008, 0.012, 0.039, SLAB_ALPHA)    # #02030a
const HAIRLINE := Color(0.921, 0.965, 1.0)    # #ebf6ff
const PIN := Color(0.776, 0.729, 1.0, 0.28)   # #c6baff @ 28%

@export var glass_color: Color = Color(0.031, 0.008, 0.078, 0.92)
@export var rim_color: Color = UV
@export var rim_color_2: Color = COBALT
@export var hairline_color: Color = HAIRLINE
@export var cut_size: float = 12.0
@export var rim_width: float = 1.0
@export var glow_strength: float = 1.0
@export var slab_depth: float = 5.0
@export var show_pins: bool = true


func _init(p_rim: Color = UV, p_bg: Color = Color(0.031, 0.008, 0.078, 0.92), p_cut: float = 12.0, p_rim_w: float = 1.0) -> void:
	rim_color = p_rim
	# Keep each panel's original tint but pull it into the smoked-purple glass.
	glass_color = p_bg.lerp(Color(0.031, 0.008, 0.078, p_bg.a), 0.55)
	glass_color.a = minf(p_bg.a, GLASS_ALPHA)
	cut_size = clampf(p_cut, 0.0, 40.0)
	rim_width = clampf(p_rim_w, 0.0, 6.0)
	content_margin_left = 14
	content_margin_right = 14
	content_margin_top = 10
	content_margin_bottom = 10


static func chamfer_points(r: Rect2, c: float) -> PackedVector2Array:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := x0 + r.size.x
	var y1 := y0 + r.size.y
	return PackedVector2Array([
		Vector2(x0 + c, y0),
		Vector2(x1 - c, y0),
		Vector2(x1, y0 + c),
		Vector2(x1, y1 - c),
		Vector2(x1 - c, y1),
		Vector2(x0 + c, y1),
		Vector2(x0, y1 - c),
		Vector2(x0, y0 + c),
	])


func _draw(canvas_item: RID, rect: Rect2) -> void:
	if rect.size.x <= 4.0 or rect.size.y <= 4.0:
		return

	var c := clampf(cut_size, 0.0, minf(rect.size.x, rect.size.y) * 0.45)
	var outer := chamfer_points(rect, c)
	var inner := chamfer_points(rect.grow(-rim_width), maxf(c - rim_width, 0.0))

	# 1. Extruded "silicon die" slab underneath (violet -> blue -> obsidian).
	if slab_depth > 0.0:
		var sr := Rect2(rect.position + Vector2(4.0, slab_depth), rect.size)
		var slab := chamfer_points(sr, c)
		var slab_cols := PackedColorArray()
		for p in slab:
			var t := clampf(
				(p.x - sr.position.x) / sr.size.x * 0.5 + (p.y - sr.position.y) / sr.size.y * 0.5,
				0.0, 1.0
			)
			var col := SLAB_VIOLET.lerp(SLAB_DARK, t)
			if t > 0.4:
				col = col.lerp(SLAB_BLUE, 0.35)
			slab_cols.append(col)
		RenderingServer.canvas_item_add_polygon(canvas_item,slab, slab_cols)

	# 2. Smoked Black Pearl body with a diagonal darkening gradient.
	var base_cols := PackedColorArray()
	for p in inner:
		var t := clampf(
			(p.x - rect.position.x) / rect.size.x * 0.45 + (p.y - rect.position.y) / rect.size.y * 0.55,
			0.0, 1.0
		)
		base_cols.append(glass_color.lerp(Color(0.0, 0.004, 0.024, glass_color.a), t * 0.85))
	RenderingServer.canvas_item_add_polygon(canvas_item,inner, base_cols)

	# 3. Colored fog: UV glow at top-left, cobalt glow at bottom-right.
	var span := maxf(rect.size.x, rect.size.y) * 1.15
	_draw_glow(canvas_item, inner, rect.position + Vector2(rect.size.x * 0.06, -rect.size.y * 0.08), span,
		Color(UV_HOT.r, UV_HOT.g, UV_HOT.b, 0.16 * glow_strength), Color(UV_HOT.r, UV_HOT.g, UV_HOT.b, 0.0), 20)
	_draw_glow(canvas_item, inner, rect.position + Vector2(rect.size.x * 0.96, rect.size.y * 1.08), span,
		Color(BLUE_HOT.r, BLUE_HOT.g, BLUE_HOT.b, 0.15 * glow_strength), Color(BLUE_HOT.r, BLUE_HOT.g, BLUE_HOT.b, 0.0), 20)

	# 4. 118-degree specular band, clipped to the chamfered glass.
	var band := PackedVector2Array([
		rect.position + Vector2(0.0, rect.size.y * 0.30),
		rect.position + Vector2(rect.size.x * 0.30, 0.0),
		rect.position + Vector2(rect.size.x * 0.48, 0.0),
		rect.position + Vector2(rect.size.x * 0.18, rect.size.y * 0.30),
	])
	var clipped_band := _clip_polygon(band, inner)
	if clipped_band.size() >= 3:
		var band_cols := PackedColorArray()
		for _i in clipped_band.size():
			band_cols.append(Color(0.88, 0.94, 1.0, 0.09 * glow_strength))
		RenderingServer.canvas_item_add_polygon(canvas_item,clipped_band, band_cols)

	# 5. Thin iridescent rim (violet -> blue around the 8 chamfer edges).
	for i in 8:
		var t := float(i) / 7.0
		var col := rim_color.lerp(rim_color_2, t)
		col.a = maxf(rim_color.a, rim_color_2.a)
		RenderingServer.canvas_item_add_line(canvas_item,inner[i], inner[(i + 1) % 8], col, rim_width, true)

	# 6. Top specular hairline (inset by the chamfer so it never spills out).
	var hx0 := rect.position.x + maxf(rect.size.x * 0.08, c * 0.8)
	var hx1 := rect.position.x + rect.size.x - maxf(rect.size.x * 0.08, c * 0.8)
	var hy := rect.position.y + rim_width + 0.5
	RenderingServer.canvas_item_add_line(canvas_item,Vector2(hx0, hy), Vector2(hx1, hy),
		Color(hairline_color.r, hairline_color.g, hairline_color.b, 0.55 * glow_strength), 1.0, false)

	# 7. Bright chamfer accents: violet top-left, blue bottom-right.
	RenderingServer.canvas_item_add_line(canvas_item,outer[0], outer[7],
		Color(rim_color.r, rim_color.g, rim_color.b, 0.9), maxf(rim_width, 1.2), true)
	var br_col := rim_color_2.lerp(COBALT, 0.5)
	RenderingServer.canvas_item_add_line(canvas_item,outer[4], outer[3],
		Color(br_col.r, br_col.g, br_col.b, 0.9), maxf(rim_width, 1.2), true)

	# 8. Microchip pins along the top and bottom edges.
	if show_pins and rect.size.x > 60.0:
		var x := rect.position.x + c + 6.0
		var x_end := rect.position.x + rect.size.x - c - 6.0
		while x < x_end:
			RenderingServer.canvas_item_add_line(canvas_item,Vector2(x, rect.position.y + 1.0), Vector2(x + 3.0, rect.position.y + 1.0), PIN, 1.0)
			RenderingServer.canvas_item_add_line(canvas_item,Vector2(x, rect.position.y + rect.size.y - 1.0), Vector2(x + 3.0, rect.position.y + rect.size.y - 1.0), PIN, 1.0)
			x += 22.0


static func _draw_glow(canvas_item: RID, clip: PackedVector2Array, center: Vector2, radius: float,
		inner: Color, outer: Color, segments: int) -> void:
	if radius <= 0.0:
		return
	var ring := PackedVector2Array()
	for i in segments:
		var a := TAU * float(i) / float(segments)
		ring.append(center + Vector2(cos(a), sin(a)) * radius)
	for i in segments:
		var tri := PackedVector2Array([center, ring[i], ring[(i + 1) % segments]])
		var part := _clip_polygon(tri, clip)
		if part.size() < 3:
			continue
		var cols := PackedColorArray()
		for v in part:
			var t := clampf(center.distance_to(v) / radius, 0.0, 1.0)
			cols.append(inner.lerp(outer, t))
		RenderingServer.canvas_item_add_polygon(canvas_item,part, cols)


## Sutherland-Hodgman: clip a convex subject polygon against a convex polygon.
static func _clip_polygon(subject: PackedVector2Array, clip: PackedVector2Array) -> PackedVector2Array:
	if subject.size() < 3 or clip.size() < 3:
		return PackedVector2Array()
	var area := 0.0
	for i in clip.size():
		var a := clip[i]
		var b := clip[(i + 1) % clip.size()]
		area += a.x * b.y - b.x * a.y
	var sign := 1.0 if area > 0.0 else -1.0
	var output := subject
	for i in clip.size():
		if output.is_empty():
			return PackedVector2Array()
		var a := clip[i]
		var b := clip[(i + 1) % clip.size()]
		var edge := b - a
		var input := output
		output = PackedVector2Array()
		for j in input.size():
			var p := input[j]
			var q := input[(j + 1) % input.size()]
			var dp := sign * edge.cross(p - a)
			var dq := sign * edge.cross(q - a)
			if dp >= 0.0:
				output.append(p)
			if (dp >= 0.0) != (dq >= 0.0):
				var denom := dp - dq
				if absf(denom) > 0.00001:
					output.append(p.lerp(q, dp / denom))
	return output
