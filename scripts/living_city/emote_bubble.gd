class_name EmoteBubble
extends Node3D
## Kleine Emoji-Sprechblase ueber einem Kopf (NPC oder Spieler): poppt auf, schwebt leicht und blendet aus.
## Der Hintergrund wird einmal selbst gezeichnet (keine Bilddatei noetig). Die Emojis kommen aus der Schrift
## des Systems. Der Ursprung des Knotens liegt an der Spitze des Blasen-Schwanzes (= knapp ueber dem Kopf).

const TEX_W := 96
const TEX_H := 84
const PIXEL := 0.0072
const POP_TIME := 0.22
const FADE_TIME := 0.45

static var _bg_tex: ImageTexture

var _bg: Sprite3D
var _label: Label3D
var _total: float = 0.0
var _left: float = 0.0
var _base_scale_x: float = 1.0
var _rest_y: float = 0.0
var text: String = ""


func _init() -> void:
	visible = false


## Zeigt "emoji" (ein bis drei Zeichen) fuer "secs" Sekunden. tint faerbt den Hintergrund (z. B. rot bei Beschimpfung).
func pop(emoji: String, secs: float = 2.6, tint: Color = Color(1, 1, 1, 0.96)) -> void:
	_ensure_nodes()
	if _left <= 0.0:
		_rest_y = position.y   # Ruhehoehe merken (wird beim Schweben veraendert)
	text = emoji
	_label.text = emoji
	_bg.modulate = tint
	_base_scale_x = 1.0 + 0.55 * float(clampi(glyph_count(emoji) - 1, 0, 2))
	_total = maxf(secs, POP_TIME + FADE_TIME)
	_left = _total
	visible = true
	_apply(0.0)


func is_showing() -> bool:
	return visible and _left > 0.0


func hide_now() -> void:
	_left = 0.0
	visible = false


func _process(dt: float) -> void:
	if _left <= 0.0:
		return
	_left -= dt
	if _left <= 0.0:
		visible = false
		return
	_apply(_total - _left)


## Anzahl sichtbarer Zeichen (ohne Variationsselektor und Zero-Width-Joiner).
static func glyph_count(s: String) -> int:
	var n := 0
	for i in range(s.length()):
		var c := s.unicode_at(i)
		if c != 0xFE0F and c != 0x200D:
			n += 1
	return n


func _apply(age: float) -> void:
	var pop_k := clampf(age / POP_TIME, 0.0, 1.0)
	# Aufpoppen mit kleinem Ueberschwingen
	var s := lerpf(0.25, 1.0, pop_k) + sin(pop_k * PI) * 0.18
	scale = Vector3(s * _base_scale_x, s, s)
	position.y = _rest_y + minf(age, 1.5) * 0.06
	var alpha := clampf(_left / FADE_TIME, 0.0, 1.0)
	_bg.modulate.a = alpha * 0.96
	_label.modulate.a = alpha


func _ensure_nodes() -> void:
	if _bg != null:
		return
	_bg = Sprite3D.new()
	_bg.texture = _get_bg_texture()
	_bg.pixel_size = PIXEL
	_bg.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bg.shaded = false
	_bg.double_sided = true
	_bg.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bg.render_priority = 0
	# Die Textur ist zentriert; wir heben sie um die halbe Hoehe an, damit die Schwanzspitze im Ursprung liegt.
	_bg.position = Vector3(0.0, float(TEX_H) * 0.5 * PIXEL, 0.0)
	add_child(_bg)
	_label = Label3D.new()
	_label.font_size = 62
	_label.pixel_size = 0.0050
	_label.outline_size = 0
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.shaded = false
	_label.double_sided = true
	_label.render_priority = 1
	# Mitte des Blasenkoerpers: 9 Pixel ueber der Texturmitte (Schwanz belegt den unteren Teil).
	_label.position = Vector3(0.0, (float(TEX_H) * 0.5 + 9.0) * PIXEL, 0.0)
	_label.modulate = Color.WHITE
	add_child(_label)


static func _get_bg_texture() -> ImageTexture:
	if _bg_tex != null:
		return _bg_tex
	var img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var fill := Color(1.0, 1.0, 1.0, 1.0)
	var edge := Color(0.10, 0.12, 0.22, 1.0)
	var body_h := 66.0
	var half := Vector2(float(TEX_W) * 0.5 - 1.0, body_h * 0.5 - 1.0)
	var center := Vector2(float(TEX_W) * 0.5, body_h * 0.5)
	var r := 22.0
	for y in range(TEX_H):
		for x in range(TEX_W):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - center
			var q := Vector2(absf(p.x), absf(p.y)) - (half - Vector2(r, r))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
			var a_outer := clampf(0.5 - d, 0.0, 1.0)
			var a_inner := clampf(0.5 - (d + 3.0), 0.0, 1.0)
			# Schwanz: Dreieck unter der Mitte
			var tail_top := body_h - 4.0
			if float(y) >= tail_top:
				var ty := float(y) - tail_top
				var hw := 11.0 * (1.0 - ty / (float(TEX_H) - tail_top))
				var dx := absf(float(x) + 0.5 - float(TEX_W) * 0.5)
				a_outer = maxf(a_outer, clampf(hw - dx + 0.5, 0.0, 1.0))
				a_inner = maxf(a_inner, clampf(hw - 3.0 - dx + 0.5, 0.0, 1.0) if ty < float(TEX_H) - tail_top - 3.0 else 0.0)
			if a_outer <= 0.0:
				continue
			var col := edge.lerp(fill, a_inner)
			col.a = a_outer
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_bg_tex = ImageTexture.create_from_image(img)
	return _bg_tex
