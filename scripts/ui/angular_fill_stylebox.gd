class_name AngularFillStyleBox
extends StyleBoxFlat
## Chamfered version of StyleBoxFlat for progress bars.
## Inherits `bg_color` so existing code can recolor the fill at runtime.

@export var cut_size: float = 4.0


func _init(p_color: Color = Color.WHITE, p_cut: float = 4.0) -> void:
	bg_color = p_color
	cut_size = p_cut


func _draw(canvas_item: RID, rect: Rect2) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var c := clampf(cut_size, 0.0, minf(rect.size.x, rect.size.y) * 0.45)
	var pts := GlassCutStyleBox.chamfer_points(rect, c)
	var cols := PackedColorArray()
	for _i in pts.size():
		cols.append(bg_color)
	RenderingServer.canvas_item_add_polygon(canvas_item, pts, cols)
	if border_color.a > 0.01:
		for i in 8:
			RenderingServer.canvas_item_add_line(canvas_item, pts[i], pts[(i + 1) % 8], border_color, 1.0, true)
