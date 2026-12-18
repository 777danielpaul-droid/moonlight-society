class_name WalkableVenues
extends Node3D
## 4 Additional Walkable Open-Doorway Interior Venues across Altstadt & Suedstadt
## where Living City NPCs spend their daily routines (work, coffee, tuning, bar, showroom):
## 1. Cafe Lindenhof (Altstadt / Lindenallee) — cozy bakery & espresso bar
## 2. Midnight Tuning & Parts Lounge (Altstadt / Weinmarkt) — tuner hangout & parts shop
## 3. Skyline Bar & Lounge (Suedstadt / Skyline Plaza) — sleek metropolitan night lounge
## 4. Skyline Auto-Galerie (Suedstadt / West-Platz) — glass car & tuning dealer showroom

var venues: Dictionary = {} # id -> {name, node, center, entrance, spots: Array[Vector3]}
var _venue_nodes: Array[Node3D] = []


func build_all(city: Node3D) -> void:
	venues.clear()
	_venue_nodes.clear()

	# 1. Cafe Lindenhof (East side of Lindenallee near Marktplatz)
	_build_venue(
		"cafe_lindenhof", "CAFE LINDENHOF · BAECKEREI",
		Vector3(24.0, 0.0, 48.0), -PI * 0.54,
		"cafe", city, 13.5
	)
	# 2. Midnight Tuning & Parts Lounge (near Weinmarkt)
	_build_venue(
		"tuning_lounge", "MIDNIGHT TUNING & PARTS",
		Vector3(-124.0, 0.0, 92.0), 2.45,
		"tuning", city, 13.5
	)
	# 3. Skyline Bar & Lounge (heart of Suedstadt overlooking Skyline Plaza)
	_build_venue(
		"skyline_bar", "SKYLINE BAR & LOUNGE",
		Vector3(44.0, 0.0, 1580.0), -0.35,
		"bar", city, 0.0
	)
	# 4. Skyline Auto-Galerie (Suedstadt dealer showroom near West-Platz)
	_build_venue(
		"skyline_galerie", "SKYLINE AUTO-GALERIE",
		Vector3(-144.0, 0.0, 1580.0), 0.25,
		"showroom", city, 0.0
	)


func _build_venue(
	vid: String,
	title: String,
	pos: Vector3,
	yaw: float,
	style: String,
	city: Node3D,
	reserve_r: float
) -> void:
	var n := Node3D.new()
	n.name = "Venue_" + vid
	n.position = pos
	n.rotation.y = yaw
	add_child(n)
	_venue_nodes.append(n)

	if reserve_r > 0.0 and city.has_method("_reserve_circle"):
		city.call("_reserve_circle", Vector2(pos.x, pos.z), reserve_r, "Venue_" + vid)

	var b := MeshBatcher.new()
	var is_modern := (style == "bar" or style == "showroom")
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.36, 0.38, 0.43) if is_modern else Color(0.58, 0.55, 0.50))
	var wall_mat := MaterialLibrary.get_euro_stone_material(Color(0.22, 0.24, 0.32) if style == "bar" else Color(0.30, 0.36, 0.44)) if is_modern else MaterialLibrary.get_euro_plaster_material(1 if style == "cafe" else 4)
	var wood := MaterialLibrary.get_euro_wood_material(3)
	var accent_wood := MaterialLibrary.get_euro_wood_material(0 if style == "cafe" else 2)
	var steel := MaterialLibrary.get_dark_steel_material()
	var roof := MaterialLibrary.get_euro_roof_material(2 if is_modern else 0)
	var warm_lamp := MaterialLibrary.get_warm_lantern_material(3.8)
	var neon_acc := MaterialLibrary.get_neon_material(Color(0.26, 0.88, 1.0) if style == "showroom" else (Color(0.88, 0.28, 0.96) if style == "bar" else Color(1.0, 0.68, 0.22)), 1.65 if style == "bar" else 2.6)
	var shop_glass := MaterialLibrary.get_euro_shopfront_material(0 if style == "cafe" else (2 if style == "showroom" else 1))

	var w := 11.4
	var d := 9.8
	var h := 4.3

	# Floor slab & inviting front stone porch step
	b.add_box(stone if is_modern else wood, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.0)), Vector3(w, 0.16, d), 0.32)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.04, d * 0.5 + 1.4)), Vector3(w + 1.4, 0.08, 2.8), 0.35)

	# Outer Walls with Wide Open 3.4m Walk-In Front Doorway (+Z)
	b.add_box(wall_mat, Transform3D(Basis.IDENTITY, Vector3(0.0, h * 0.5, -d * 0.5)), Vector3(w, h, 0.42), 0.25)
	b.add_box(wall_mat, Transform3D(Basis.IDENTITY, Vector3(-w * 0.5, h * 0.5, 0.0)), Vector3(0.42, h, d + 0.2), 0.25)
	b.add_box(wall_mat, Transform3D(Basis.IDENTITY, Vector3(w * 0.5, h * 0.5, 0.0)), Vector3(0.42, h, d + 0.2), 0.25)
	b.add_box(wall_mat, Transform3D(Basis.IDENTITY, Vector3(-3.7, h * 0.5, d * 0.5)), Vector3(4.0, h, 0.42), 0.25)
	b.add_box(wall_mat, Transform3D(Basis.IDENTITY, Vector3(3.7, h * 0.5, d * 0.5)), Vector3(4.0, h, 0.42), 0.25)
	b.add_box(steel if is_modern else wood, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.65, d * 0.5)), Vector3(3.6, 1.3, 0.46), 0.30)

	# Glowing Front Display Windows + Canopy
	for sx in [-3.7, 3.7]:
		b.add_quad_uv(
			shop_glass,
			Vector3(sx - 1.35, 0.85, d * 0.5 + 0.24), Vector3(sx + 1.35, 0.85, d * 0.5 + 0.24),
			Vector3(sx + 1.35, 2.95, d * 0.5 + 0.24), Vector3(sx - 1.35, 2.95, d * 0.5 + 0.24),
			Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
		)
	b.add_box(steel if is_modern else accent_wood, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.45, d * 0.5 + 0.9)), Vector3(w + 0.4, 0.22, 1.7), 0.32)
	b.add_box(neon_acc, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.36, d * 0.5 + 1.76)), Vector3(w - 0.8, 0.10, 0.08), 0.30)

	# Roof (Sleek Flat Parapet for Modern Suedstadt, Pitched Tile Roof for Classic Altstadt!)
	b.add_box(steel if is_modern else wood, Transform3D(Basis.IDENTITY, Vector3(0.0, h, 0.0)), Vector3(w + 0.5, 0.32, d + 0.5), 0.28)
	if is_modern:
		b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, h + 0.55, 0.0)), Vector3(w + 0.8, 0.85, d + 0.8), 0.28)
		b.add_box(neon_acc, Transform3D(Basis.IDENTITY, Vector3(0.0, h + 0.98, d * 0.5 + 0.4)), Vector3(w, 0.14, 0.12), 0.30)
	else:
		b.add_hip_roof(roof, Transform3D(Basis.IDENTITY, Vector3(0.0, h + 0.16, 0.0)), w + 1.0, d + 1.0, 3.1, 0.72)

	# Style-Specific Cozy Walkable Interior Furniture!
	# Back Service / Bar / Parts Counter
	b.add_box(steel if is_modern else wood, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.58, -2.8)), Vector3(5.6, 1.12, 0.95), 0.38)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.16, -2.8)), Vector3(5.8, 0.10, 1.12), 0.38)
	if style == "cafe":
		for tx in [-3.4, 3.4]:
			b.add_cylinder(wood, Transform3D(Basis.IDENTITY, Vector3(tx, 0.76, 1.0)), 0.72, 0.72, 0.08, 12, true)
			b.add_cylinder(steel, Transform3D(Basis.IDENTITY, Vector3(tx, 0.38, 1.0)), 0.10, 0.16, 0.74, 8, false)
			b.add_cylinder(warm_lamp, Transform3D(Basis.IDENTITY, Vector3(tx, 0.90, 1.0)), 0.06, 0.06, 0.18, 6, true)
	elif style == "tuning":
		# Display tire racks & illuminated parts shelf
		for sx in [-4.5, 4.5]:
			b.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(sx, 1.15, -0.4)), Vector3(0.65, 2.2, 3.4), 0.35)
			b.add_box(neon_acc, Transform3D(Basis.IDENTITY, Vector3(sx - signf(sx) * 0.34, 2.0, -0.4)), Vector3(0.06, 0.12, 3.1), 0.35)
		b.add_box(accent_wood, Transform3D(Basis.IDENTITY, Vector3(3.2, 0.45, 1.9)), Vector3(2.2, 0.50, 0.95), 0.38)
	elif style == "bar":
		# Backlit lounge bottle wall + cozy booths!
		b.add_box(neon_acc, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.35, -4.52)), Vector3(5.4, 1.25, 0.10), 0.35)
		for sx in [-3.7, 3.7]:
			b.add_box(accent_wood, Transform3D(Basis.IDENTITY, Vector3(sx, 0.46, 0.6)), Vector3(1.15, 0.50, 2.6), 0.38)
			b.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(sx - signf(sx) * 1.1, 0.56, 0.6)), Vector3(0.78, 0.08, 1.5), 0.38)
	else: # showroom
		# Sleek illuminated centerpiece turntable plinth for rare tuning display!
		b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.20, 0.4)), 2.6, 2.75, 0.24, 20, true)
		b.add_cylinder(neon_acc, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.33, 0.4)), 2.58, 2.58, 0.05, 20, true)

	for lx in [-2.6, 0.0, 2.6]:
		b.add_cylinder(warm_lamp, Transform3D(Basis.IDENTITY, Vector3(lx, 3.55, 0.3)), 0.20, 0.16, 0.32, 8, true)

	b.commit_to_node(n, "VenueMesh_" + vid, true, 300.0)

	# Illuminated Exterior Signboard
	var sign_l := Label3D.new()
	sign_l.text = title
	sign_l.font_size = 66
	sign_l.pixel_size = 0.0080
	sign_l.modulate = Color(0.74, 0.96, 1.0) if style == "showroom" else (Color(1.0, 0.62, 0.94) if style == "bar" else Color(1.0, 0.88, 0.56))
	sign_l.outline_size = 10
	sign_l.outline_modulate = Color(0.06, 0.06, 0.10)
	sign_l.position = Vector3(0.0, 3.92, d * 0.5 + 1.80)
	sign_l.visibility_range_end = 190.0
	n.add_child(sign_l)

	# Warm Interior & Entrance Lighting (distance-faded for 60 FPS!)
	var il := OmniLight3D.new()
	il.position = Vector3(0.0, 3.25, 0.1)
	il.light_color = Color(0.84, 0.92, 1.0) if style == "showroom" else (Color(0.98, 0.70, 0.92) if style == "bar" else Color(1.0, 0.80, 0.50))
	il.light_energy = 3.2 if style == "bar" else 4.6
	il.omni_range = 14.0
	il.distance_fade_enabled = true
	il.distance_fade_begin = 72.0
	il.distance_fade_length = 25.0
	n.add_child(il)

	# Solid Outer Wall + Counter Colliders (leaving 3.4m front doorway 100% OPEN!)
	for cs in [
		[Vector3(0.0, h * 0.5, -d * 0.5), Vector3(w, h, 0.5)],
		[Vector3(-w * 0.5, h * 0.5, 0.0), Vector3(0.5, h, d + 0.2)],
		[Vector3(w * 0.5, h * 0.5, 0.0), Vector3(0.5, h, d + 0.2)],
		[Vector3(-3.7, h * 0.5, d * 0.5), Vector3(4.0, h, 0.5)],
		[Vector3(3.7, h * 0.5, d * 0.5), Vector3(4.0, h, 0.5)],
		[Vector3(0.0, 0.58, -2.8), Vector3(5.6, 1.12, 1.0)],
	]:
		var sb := StaticBody3D.new()
		sb.position = cs[0]
		var col := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = cs[1]
		col.shape = bx
		sb.add_child(col)
		n.add_child(sb)

	# Register well-spaced walkable interior hangout spots for Living City NPCs!
	var spots: Array[Vector3] = [
		n.to_global(Vector3(-3.2, 0.18, -1.4)),
		n.to_global(Vector3(3.2, 0.18, -1.3)),
		n.to_global(Vector3(-2.6, 0.18, 1.8)),
		n.to_global(Vector3(2.6, 0.18, 1.9)),
		n.to_global(Vector3(0.0, 0.18, -0.9)),
		n.to_global(Vector3(0.0, 0.18, 2.3)),
	]
	venues[vid] = {
		"id": vid,
		"name": title,
		"node": n,
		"center": pos,
		"entrance": n.to_global(Vector3(0.0, 0.12, d * 0.5 + 2.4)),
		"spots": spots,
	}


func is_player_inside_any(world_pos: Vector3) -> bool:
	for n in _venue_nodes:
		if not is_instance_valid(n):
			continue
		var lp := n.to_local(world_pos)
		if absf(lp.x) < 5.3 and absf(lp.z) < 4.5 and lp.y > -0.5 and lp.y < 4.2:
			return true
	return false
