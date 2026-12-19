class_name PbrLib
extends RefCounted
## Zentrale PBR-Materialbibliothek (Poly Haven CC0, 1K) fuer den Material-Auto-Upgrade.
## Texturen: res://assets/textures/pbr_lib/<klasse>/{albedo,normal,orm}.jpg
##   orm = Poly-Haven "arm" (R = AO, G = Rauheit, B = Metall). Alle Klassen sind Dielektrika.
## Materialien nutzen Welt-Triplanar: Kachelgroesse in Metern, unabhaengig von UVs und Skalierung.

const ROOT := "res://assets/textures/pbr_lib/"

## tile_m: Kantenlaenge einer Textur-Kachel in Metern
## normal: Normal-Staerke, ao: wie stark die AO-Map ins Licht eingeht
## avg: mittlere sRGB-Farbe der Albedo-Textur (offline gemessen), fuer helligkeitstreues Einfaerben
## tint_mix: 0 = reine Textur-Farbe, 1 = mittlere Farbe entspricht der Quellfarbe des Materials
## hue_w: wie weit auch der Farbton (nicht nur die Helligkeit) zur Quellfarbe wandert; bei Texturen
##        mit sehr schwachen Farbkanaelen (Ziegel, Dachziegel) klein halten, sonst kippt der Farbton
const CLASSES := {
	"brick": {"tile_m": 2.6, "normal": 1.0, "tint_mix": 0.0, "hue_w": 0.0, "ao": 0.8, "avg": Color8(100, 74, 60)},
	"plaster": {"tile_m": 3.0, "normal": 0.8, "tint_mix": 0.95, "hue_w": 1.0, "ao": 0.6, "avg": Color8(174, 173, 170)},
	"roof_tile": {"tile_m": 2.2, "normal": 1.1, "tint_mix": 0.8, "hue_w": 0.25, "ao": 0.9, "avg": Color8(89, 51, 28)},
	"roof_slate": {"tile_m": 2.4, "normal": 1.0, "tint_mix": 0.9, "hue_w": 0.8, "ao": 0.9, "avg": Color8(144, 134, 117)},
	"concrete": {"tile_m": 3.2, "normal": 0.9, "tint_mix": 0.6, "hue_w": 0.8, "ao": 0.7, "avg": Color8(139, 130, 110)},
	"wood": {"tile_m": 1.8, "normal": 0.9, "tint_mix": 0.8, "hue_w": 0.85, "ao": 0.7, "avg": Color8(107, 100, 90)},
}

static var _cache: Dictionary = {}


static func has_class(cls: String) -> bool:
	return CLASSES.has(cls)


static func get_material(cls: String, tint: Color = Color.WHITE) -> StandardMaterial3D:
	if not CLASSES.has(cls):
		return null
	var cfg: Dictionary = CLASSES[cls]
	var mix: float = cfg["tint_mix"]
	var hue_w: float = cfg["hue_w"]
	# Helligkeitstreu: die Textur-Durchschnittsfarbe wird auf die (gemischte) Zielfarbe gebracht,
	# die Textur-Details bleiben als Kontrast darum herum erhalten. Rechnung im linearen Raum.
	var avg: Color = cfg["avg"]
	var avg_lin := avg.srgb_to_linear()
	var tgt_lin := avg.lerp(tint, mix).srgb_to_linear()
	var k := clampf(_lum(tgt_lin) / maxf(_lum(avg_lin), 0.01), 0.35, 2.4)
	var final_tint := Color(
		clampf(lerpf(k, tgt_lin.r / maxf(avg_lin.r, 0.03), hue_w), 0.0, 2.4),
		clampf(lerpf(k, tgt_lin.g / maxf(avg_lin.g, 0.03), hue_w), 0.0, 2.4),
		clampf(lerpf(k, tgt_lin.b / maxf(avg_lin.b, 0.03), hue_w), 0.0, 2.4)).linear_to_srgb()
	var key := "%s_%.3f_%.3f_%.3f" % [cls, final_tint.r, final_tint.g, final_tint.b]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var dir := ROOT + cls + "/"
	var mat := StandardMaterial3D.new()
	mat.resource_name = "pbr_" + cls
	mat.albedo_color = final_tint
	mat.albedo_texture = load(dir + "albedo.jpg") as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load(dir + "normal.jpg") as Texture2D
	mat.normal_scale = cfg["normal"]
	var orm := load(dir + "orm.jpg") as Texture2D
	mat.roughness = 1.0
	mat.roughness_texture = orm
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.ao_enabled = true
	mat.ao_texture = orm
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.ao_light_affect = cfg["ao"]
	mat.metallic = 0.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / float(cfg["tile_m"])
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


static func clear_cache() -> void:
	_cache.clear()
