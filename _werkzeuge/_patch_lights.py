p = "/Users/danielpaul/Desktop/MoonlightSociety Kopie/scripts/vehicle/car_visual_builder.gd"
s = open(p, encoding="utf-8").read()

# ---------- 1) Variablen / Konstanten ----------
s = s.replace("static var _split_interior_cache: Dictionary = {}\n",
'''static var _split_interior_cache: Dictionary = {}
static var _lamp_cache: Dictionary = {}

## Echte Lampenpositionen je Auto (am Modell abgelesen, Chassis-Koordinaten, Meter):
## hx/hy = Scheinwerfer (Betrag von x, Hoehe), tx/ty = Ruecklicht. Die Tiefe (z) wird am Modell gemessen.
const LAMP_LAYOUT: Dictionary = {
	"ferrari_f8_lbwk": {"hx": 0.76, "hy": 0.68, "tx": 0.66, "ty": 0.76},
	"bmw_m4_redeyes": {"hx": 0.58, "hy": 0.56, "tx": 0.57, "ty": 0.80},
	"lamborghini_aventador": {"hx": 0.68, "hy": 0.61, "tx": 0.62, "ty": 0.74},
	"aston_martin_valhalla": {"hx": 0.78, "hy": 0.50, "tx": 0.62, "ty": 0.69},
	"subaru_wrx_sti": {"hx": 0.59, "hy": 0.65, "tx": 0.55, "ty": 0.86},
	"huracan_falcon": {"hx": 0.75, "hy": 0.61, "tx": 0.76, "ty": 0.80},
	"brabus_g700": {"hx": 0.61, "hy": 0.95, "tx": 0.66, "ty": 0.74},
	"urus_absolut": {"hx": 0.66, "hy": 0.67, "tx": 0.60, "ty": 1.00},
	"peugeot_106_rallye": {"hx": 0.59, "hy": 0.64, "tx": 0.61, "ty": 0.70},
}
''', 1)
s = s.replace("var _brake_glow_light: OmniLight3D\n", "var _brake_glow_light: OmniLight3D\nvar _brake_glow_light_r: OmniLight3D\n", 1)
s = s.replace("	_brake_glow_light = null\n", "	_brake_glow_light = null\n	_brake_glow_light_r = null\n", 1)
s = s.replace("	_headlight_mat.emission_energy_multiplier = 5.5\n", "	_headlight_mat.emission_energy_multiplier = 2.6\n", 1)

# ---------- 2) Geparkt: beide Bremslicht-Glows ----------
old = "	if _brake_glow_light and is_instance_valid(_brake_glow_light):\n		_brake_glow_light.visible = not parked\n"
assert old in s
s = s.replace(old, old + "	if _brake_glow_light_r and is_instance_valid(_brake_glow_light_r):\n		_brake_glow_light_r.visible = not parked\n", 1)

# ---------- 3) Bremslicht-Helligkeit ----------
old = "	if _brake_glow_light and is_instance_valid(_brake_glow_light):\n		_brake_glow_light.light_energy = 5.8 if braking else 1.5\n"
assert old in s
s = s.replace(old, "	for bgl in [_brake_glow_light, _brake_glow_light_r]:\n		if bgl and is_instance_valid(bgl):\n			bgl.light_energy = 3.2 if braking else 0.7\n", 1)

# ---------- 4) Lichter neu aufbauen ----------
a = s.index("	# Soft optical radial lens-flare sprite shader")
b = s.index("	var is_compact := (_built_car_id == \"peugeot_106_rallye\")\n	var hl_x")
s = s[:a] + s[b:]
a = s.index("	var is_compact := (_built_car_id == \"peugeot_106_rallye\")\n	var hl_x")
b = s.index("func _build_grounded_contact_shadow(")
new_tail = '''	var is_compact := (_built_car_id == "peugeot_106_rallye")
	# Lampenpositionen aus dem echten Modell (nicht mehr geraten): Quelle sitzt IM Scheinwerfer-Gehaeuse, nur der Schein tritt aus
	var lay := _lamp_layout()
	var hl_x: float = lay["hx"]
	var hl_y: float = lay["hy"]
	var hl_z: float = lay["hz"]
	var tl_x: float = lay["tx"]
	var tl_y: float = lay["ty"]
	var tl_z: float = lay["tz"]

	if is_player:
		# Grounded Ambient Contact Shadow Decal underneath the car chassis!
		_build_grounded_contact_shadow(is_compact)

		for sx in [-hl_x, hl_x]:
			var spot := SpotLight3D.new()
			spot.position = Vector3(sx, hl_y, hl_z)
			spot.rotation_degrees = Vector3(-6.8, -2.2 if sx < 0.0 else 2.2, 0.0)
			spot.light_color = Color(0.95, 0.97, 1.0)
			spot.light_energy = 28.0
			spot.spot_range = 108.0
			spot.spot_angle = 48.0
			spot.spot_attenuation = 0.85
			spot.shadow_enabled = false
			chassis_root.add_child(spot)
			headlight_spots.append(spot)

			# Weicher Nebelkegel: schmales Ende genau im Scheinwerfer (Zylinder-Achse zeigt 5 Grad nach unten)
			var cone := CylinderMesh.new()
			cone.top_radius = 0.10
			cone.bottom_radius = 1.45
			cone.height = 11.5
			cone.radial_segments = 20
			cone.cap_top = false
			cone.cap_bottom = false
			var b_mi := MeshInstance3D.new()
			b_mi.mesh = cone
			b_mi.material_override = beam_mat
			b_mi.position = Vector3(sx, hl_y - 0.50, hl_z - 5.73)
			b_mi.rotation_degrees = Vector3(85.0, 0.0, 0.0)
			b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chassis_root.add_child(b_mi)
			_headlight_beams.append(b_mi)

		# Wide near-road projector fill so wet asphalt directly ahead of the nose gleams brilliantly!
		_headlight_fill_spot = SpotLight3D.new()
		_headlight_fill_spot.position = Vector3(0.0, hl_y + 0.04, hl_z)
		_headlight_fill_spot.rotation_degrees = Vector3(-14.5, 0.0, 0.0)
		_headlight_fill_spot.light_color = Color(0.95, 0.97, 1.0)
		_headlight_fill_spot.light_energy = 12.5
		_headlight_fill_spot.spot_range = 30.0
		_headlight_fill_spot.spot_angle = 68.0
		_headlight_fill_spot.spot_attenuation = 0.95
		_headlight_fill_spot.shadow_enabled = false
		chassis_root.add_child(_headlight_fill_spot)

		# Rotes Ruecklicht-/Bremsglimmen: je ein Licht direkt hinter jedem Ruecklicht
		_brake_glow_light = _make_brake_glow(Vector3(-tl_x, tl_y, tl_z + 0.12))
		_brake_glow_light_r = _make_brake_glow(Vector3(tl_x, tl_y, tl_z + 0.12))

		# Restrained overhead fill (gentle night sheen only — zero daylight spotlight blowout!)
		hero_rim_light = OmniLight3D.new()
		hero_rim_light.position = Vector3(0.0, 2.75, 0.35)
		hero_rim_light.light_color = Color(0.88, 0.92, 1.0)
		hero_rim_light.light_energy = 0.45
		hero_rim_light.omni_range = 9.5
		hero_rim_light.omni_attenuation = 1.35
		chassis_root.add_child(hero_rim_light)

		_apply_headlight_mode()
	else:
		# Real forward headlights on AI Racers, Police Cars & Parked Vehicles (sitzt im Scheinwerfer, keine sichtbaren Leuchtflecken)
		var ai_spot := SpotLight3D.new()
		ai_spot.position = Vector3(0.0, hl_y, hl_z)
		ai_spot.rotation_degrees = Vector3(-7.0, 0.0, 0.0)
		ai_spot.light_color = Color(0.92, 0.96, 1.0)
		ai_spot.light_energy = 14.0 if is_compact else 26.0
		ai_spot.spot_range = 42.0 if is_compact else 68.0
		ai_spot.spot_angle = 48.0
		ai_spot.spot_attenuation = 0.75
		ai_spot.shadow_enabled = false
		ai_spot.distance_fade_enabled = true
		ai_spot.distance_fade_begin = 75.0
		ai_spot.distance_fade_length = 25.0
		chassis_root.add_child(ai_spot)
		headlight_spots.append(ai_spot)


func _make_brake_glow(pos: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color(1.0, 0.08, 0.08)
	l.light_energy = 0.7
	l.omni_range = 4.5
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	chassis_root.add_child(l)
	return l


func _rel_to_chassis(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != chassis_root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Misst, wie weit vorn (front=true: kleinstes z) bzw. hinten (groesstes z) die Karosserie im Band um (|x|, y) reicht.
func _probe_depth(front: bool, x0: float, y0: float) -> float:
	var best := INF if front else -INF
	var band := AABB(Vector3(-4.0, y0 - 0.2, -6.0), Vector3(8.0, 0.4, 12.0))
	for n in chassis_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or not (mi.mesh is ArrayMesh) or not mi.visible:
			continue
		var t := _rel_to_chassis(mi)
		if not (t * mi.get_aabb()).intersects(band):
			continue
		for si in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p := t * v
				if absf(p.y - y0) < 0.2 and absf(absf(p.x) - x0) < 0.28:
					if front:
						best = minf(best, p.z)
					else:
						best = maxf(best, p.z)
	return best


func _lamp_layout() -> Dictionary:
	var key := _built_car_id
	if _lamp_cache.has(key):
		return _lamp_cache[key]
	var base: Dictionary = LAMP_LAYOUT.get(key, {"hx": 0.72, "hy": 0.64, "tx": 0.62, "ty": 0.70})
	var hx: float = base["hx"]
	var hy: float = base["hy"]
	var tx: float = base["tx"]
	var ty: float = base["ty"]
	var front := _probe_depth(true, hx, hy)
	var rear := _probe_depth(false, tx, ty)
	var is_compact := (key == "peugeot_106_rallye")
	var lay := {
		"hx": hx, "hy": hy, "tx": tx, "ty": ty,
		"hz": (front + 0.14) if is_finite(front) else (-1.80 if is_compact else -2.10),
		"tz": (rear - 0.14) if is_finite(rear) else (1.80 if is_compact else 2.20),
	}
	_lamp_cache[key] = lay
	return lay


'''
s = s[:a] + new_tail + s[b:]

# ---------- 5) Unterbodenbeleuchtung: keine sichtbaren Roehren, nur Schein ----------
a = s.index("	_underglow_bars.clear()\n	var is_compact := (_built_car_id == \"peugeot_106_rallye\")\n	var ug_x")
b = s.index("	underglow_light = OmniLight3D.new()")
new_ug = '''	# KEINE sichtbaren Leuchtroehren: nur ein weicher Lichtschein auf der Strasse rund um das Auto
	_underglow_bars.clear()
	var is_compact := (_built_car_id == "peugeot_106_rallye")
	var half_x := 0.82 if is_compact else 0.95
	var half_z := 1.60 if is_compact else 2.05
	var glow_sh := Shader.new()
	glow_sh.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;
uniform vec4 glow_color : source_color = vec4(0.68, 0.18, 1.0, 1.0);
uniform vec2 half_size = vec2(0.95, 2.05);
uniform vec2 plane_size = vec2(4.2, 6.6);
uniform float reach = 0.55;
uniform float strength = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * plane_size;
	vec2 q = abs(p) - half_size;
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	float outside = exp(-max(d, 0.0) / reach);
	float inside = d < 0.0 ? 0.55 : 1.0;
	float fade = smoothstep(1.0, 0.55, max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0);
	ALBEDO = glow_color.rgb * strength * 1.6;
	ALPHA = clamp(outside * inside * fade, 0.0, 1.0);
}
"""
	var glow_mat := ShaderMaterial.new()
	glow_mat.shader = glow_sh
	glow_mat.set_shader_parameter("glow_color", col)
	glow_mat.set_shader_parameter("half_size", Vector2(half_x, half_z))
	var plane := PlaneMesh.new()
	plane.size = Vector2(half_x * 2.0 + 3.2, half_z * 2.0 + 3.2)
	glow_mat.set_shader_parameter("plane_size", plane.size)
	var glow_mi := MeshInstance3D.new()
	glow_mi.name = "UnderglowGlow"
	glow_mi.mesh = plane
	glow_mi.material_override = glow_mat
	glow_mi.position = Vector3(0.0, 0.035, 0.0)
	glow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chassis_root.add_child(glow_mi)
	_underglow_bars.append(glow_mi)
	_underglow_glow_mat = glow_mat
	glow_mi.visible = energy > 0.01

'''
s = s[:a] + new_ug + s[b:]
s = s.replace("var underglow_mat: StandardMaterial3D\n", "var underglow_mat: StandardMaterial3D\nvar _underglow_glow_mat: ShaderMaterial\n", 1)
s = s.replace("	_underglow_bars.clear()\n", "	_underglow_bars.clear()\n	_underglow_glow_mat = null\n", 1) if "	_underglow_bars.clear()\n	_underglow_glow_mat" not in s else s

# live-Update der Farbe
old = "	for bar in _underglow_bars:\n		if is_instance_valid(bar):\n			bar.visible = show_bars\n	if underglow_light:\n"
assert old in s
s = s.replace(old, "	if _underglow_glow_mat:\n		_underglow_glow_mat.set_shader_parameter(\"glow_color\", col)\n" + old, 1)

open(p, "w", encoding="utf-8").write(s)
print("ok")
