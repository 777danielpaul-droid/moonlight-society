class_name PlayerHome
extends Node3D
## Walkable Cozy European Player Home ("DEIN ZUHAUSE") along Lindenallee.
## Features:
## - Classical European stone-and-plaster facade with oak half-timber accents, terracotta roof,
##   shutters, flowerboxes, warm porch lantern & private front parking apron for E-Scooter/cars
## - Fully walkable warm-lit interior: oak floor, cozy double bed & bedside lamp, living nook
##   (sofa, coffee table, rug, bookshelf) and stone hearth fireplace
## - Automatic entry detection + interactive Bed/Sleep trigger so the player can sleep X hours
##   and step back outside into the newly elapsed time of day!

var home_pos: Vector3 = Vector3(-9.5, 0.0, 108.0)
var home_yaw: float = PI * 0.44 # Faces East-Southeast onto Lindenallee right across from spawn!
var _porch_light: OmniLight3D
var _interior_light: OmniLight3D


func build_home(pos: Vector3, yaw: float) -> void:
	home_pos = pos
	home_yaw = yaw
	position = pos
	rotation.y = yaw

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.56, 0.54, 0.50))
	var plaster := MaterialLibrary.get_euro_plaster_material(0) # Warm Limestone Cream
	var plaster_in := MaterialLibrary.get_euro_plaster_material(7) # Warm Alpine Ivory inside
	var oak := MaterialLibrary.get_euro_wood_material(3) # Warm Aged Oak
	var shutter_green := MaterialLibrary.get_euro_wood_material(0) # Forest Green
	var burgundy := MaterialLibrary.get_euro_wood_material(2) # Burgundy Duvet/Accents
	var cream_wood := MaterialLibrary.get_euro_wood_material(4) # Cream trim & sheets
	var roof_clay := MaterialLibrary.get_euro_roof_material(0) # Classic Terracotta Clay
	var iron := MaterialLibrary.get_wrought_iron_material()
	var lantern := MaterialLibrary.get_warm_lantern_material(3.8)
	var ember_mat := MaterialLibrary.get_neon_material(Color(1.0, 0.42, 0.10), 3.4)
	var win_mat := MaterialLibrary.get_euro_window_material(0)
	var flower_mat := MaterialLibrary.get_flower_material(1)
	var hedge_mat := MaterialLibrary.get_foliage_material(0)

	# 1. Ground Floor Slab, Front Stone Porch Step & Private Cobblestone Parking Apron!
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.0)), Vector3(10.8, 0.16, 9.4), 0.38)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.04, 6.5)), Vector3(12.0, 0.08, 4.4), 0.35)
	# Gentle low porch threshold ramp step (y = 0.04..0.12) so PlayerCharacter walks inside seamlessly
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.06, 4.9)), Vector3(3.4, 0.12, 0.85), 0.35)

	# 2. Ground-Floor Walkable Walls (h = 3.8m) with Wide Open 3.0m Front Entrance (+Z)!
	var gf_h := 3.8
	# Back wall (-Z), Left wall (-X), Right wall (+X)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h * 0.5, -4.65)), Vector3(11.0, gf_h, 0.42), 0.25)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(-5.35, gf_h * 0.5, 0.0)), Vector3(0.42, gf_h, 9.6), 0.25)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(5.35, gf_h * 0.5, 0.0)), Vector3(0.42, gf_h, 9.6), 0.25)
	# Front wall flanking open 3.0m doorway (x = -5.35..-1.50 and +1.50..+5.35) + doorway header
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(-3.45, gf_h * 0.5, 4.65)), Vector3(3.9, gf_h, 0.42), 0.25)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(3.45, gf_h * 0.5, 4.65)), Vector3(3.9, gf_h, 0.42), 0.25)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.35, 4.65)), Vector3(3.2, 0.90, 0.44), 0.25)

	# Warm Oak Door Frame + Open Wooden Door Leaf Swung Inward + Stone Plinth Base!
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(-1.52, 1.48, 4.68)), Vector3(0.18, 2.96, 0.50), 0.40)
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(1.52, 1.48, 4.68)), Vector3(0.18, 2.96, 0.50), 0.40)
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.94, 4.68)), Vector3(3.22, 0.20, 0.52), 0.40)
	# Inviting half-open oak front door swung cleanly inside on the right hinge!
	b.add_box(oak, Transform3D(Basis(Vector3.UP, -1.22), Vector3(1.32, 1.45, 4.10)), Vector3(1.18, 2.74, 0.10), 0.40)

	# Dressed stone exterior wainscot base along front flanks & sides
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(-3.45, 0.52, 4.86)), Vector3(3.95, 1.04, 0.14), 0.35)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(3.45, 0.52, 4.86)), Vector3(3.95, 1.04, 0.14), 0.35)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(-5.56, 0.52, 0.0)), Vector3(0.14, 1.04, 9.7), 0.35)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(5.56, 0.52, 0.0)), Vector3(0.14, 1.04, 9.7), 0.35)

	# Front Timber Porch Canopy + Support Columns + Warm Glowing Porch Lantern!
	b.add_box(oak, Transform3D(Basis(Vector3.RIGHT, 0.16), Vector3(0.0, 3.24, 5.55)), Vector3(4.3, 0.16, 1.95), 0.35)
	for px in [-1.90, 1.90]:
		b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(px, 1.62, 6.25)), Vector3(0.20, 3.16, 0.20), 0.40)
		b.add_solid_box(stone, Transform3D(Basis.IDENTITY, Vector3(px, 0.28, 6.25)), Vector3(0.38, 0.56, 0.38), 0.40)
		b.add_collision_box(Transform3D(Basis.IDENTITY, Vector3(px, 1.62, 6.25)), Vector3(0.22, 3.16, 0.22))
	b.add_cylinder(lantern, Transform3D(Basis.IDENTITY, Vector3(-1.85, 2.55, 5.10)), 0.15, 0.12, 0.34, 8, true)
	b.add_cylinder(lantern, Transform3D(Basis.IDENTITY, Vector3(1.85, 2.55, 5.10)), 0.15, 0.12, 0.34, 8, true)

	# Ground-Floor Front Windows with Forest-Green Shutters & Flowerboxes!
	for wx in [-3.55, 3.55]:
		b.add_quad_uv(
			win_mat,
			Vector3(wx - 0.72, 1.15, 4.90), Vector3(wx + 0.72, 1.15, 4.90),
			Vector3(wx + 0.72, 2.65, 4.90), Vector3(wx - 0.72, 2.65, 4.90),
			Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
		)
		b.add_box(shutter_green, Transform3D(Basis.IDENTITY, Vector3(wx - 0.94, 1.90, 4.92)), Vector3(0.38, 1.54, 0.08), 0.40)
		b.add_box(shutter_green, Transform3D(Basis.IDENTITY, Vector3(wx + 0.94, 1.90, 4.92)), Vector3(0.38, 1.54, 0.08), 0.40)
		b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(wx, 1.04, 5.02)), Vector3(1.52, 0.22, 0.28), 0.40)
		b.add_box(flower_mat, Transform3D(Basis.IDENTITY, Vector3(wx, 1.20, 5.02)), Vector3(1.38, 0.20, 0.22), 0.40)

	# Low Charming Front Garden Hedges flanking the stone driveway
	for hx in [-4.7, 4.7]:
		b.add_solid_box(hedge_mat, Transform3D(Basis.IDENTITY, Vector3(hx, 0.45, 7.6)), Vector3(2.2, 0.85, 0.78), 0.35)

	# 3. Upper Story (y = 3.8..7.0) with Timber-Framed Beams, Glowing Windows & Terracotta Roof + Chimney!
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h, 0.0)), Vector3(11.3, 0.26, 9.9), 0.32)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h + 1.65, 0.0)), Vector3(11.0, 3.1, 9.5), 0.25)
	# Classic European half-timber oak trim on upper floor front facade
	for tx in [-5.3, -1.8, 1.8, 5.3]:
		b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(tx, gf_h + 1.65, 4.78)), Vector3(0.22, 3.1, 0.14), 0.35)
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h + 3.15, 4.78)), Vector3(11.2, 0.22, 0.18), 0.35)
	for ux in [-3.4, 0.0, 3.4]:
		b.add_quad_uv(
			win_mat,
			Vector3(ux - 0.65, gf_h + 0.85, 4.80), Vector3(ux + 0.65, gf_h + 0.85, 4.80),
			Vector3(ux + 0.65, gf_h + 2.35, 4.80), Vector3(ux - 0.65, gf_h + 2.35, 4.80),
			Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
		)
		b.add_box(shutter_green, Transform3D(Basis.IDENTITY, Vector3(ux - 0.86, gf_h + 1.60, 4.82)), Vector3(0.34, 1.52, 0.08), 0.40)
		b.add_box(shutter_green, Transform3D(Basis.IDENTITY, Vector3(ux + 0.86, gf_h + 1.60, 4.82)), Vector3(0.34, 1.52, 0.08), 0.40)

	# Pitched Terracotta Hip Roof & Cozy Stone Chimney
	b.add_hip_roof(roof_clay, Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h + 3.22, 0.0)), 11.8, 10.3, 3.4, 0.72)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(-3.2, gf_h + 5.6, -2.4)), Vector3(0.95, 2.4, 0.95), 0.35)

	# 4. COZY WALKABLE INTERIOR FURNITURE!
	# Soft cream woven rug in center of room
	b.add_box(cream_wood, Transform3D(Basis.IDENTITY, Vector3(0.2, 0.17, 0.2)), Vector3(4.2, 0.03, 3.2), 0.40)
	# Warm ceiling pendant lamp hanging cleanly in center
	b.add_cylinder(iron, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.42, 0.0)), 0.03, 0.03, 0.65, 6, false)
	b.add_cylinder(lantern, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.04, 0.0)), 0.26, 0.18, 0.30, 10, true)

	# A) COZY DOUBLE BED (Left half of interior: x = -3.3, z = -2.2)
	# Dark oak bed frame & tall headboard
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.34, -2.1)), Vector3(2.35, 0.34, 2.55), 0.40)
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.92, -3.36)), Vector3(2.42, 1.24, 0.16), 0.40)
	# Crisp cream mattress + warm burgundy duvet + two plush pillows!
	b.add_box(cream_wood, Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.58, -2.1)), Vector3(2.16, 0.26, 2.38), 0.40)
	b.add_box(burgundy, Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.66, -1.78)), Vector3(2.22, 0.22, 1.72), 0.40)
	for px in [-3.72, -2.68]:
		b.add_box(plaster_in, Transform3D(Basis.IDENTITY, Vector3(px, 0.78, -2.95)), Vector3(0.76, 0.18, 0.48), 0.40)
	# Bedside Nightstand & Warm Glowing Reading Lamp
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(-1.52, 0.42, -3.05)), Vector3(0.68, 0.66, 0.58), 0.40)
	b.add_cylinder(lantern, Transform3D(Basis.IDENTITY, Vector3(-1.52, 0.92, -3.05)), 0.16, 0.11, 0.32, 8, true)

	# B) STONE FIREPLACE HEARTH (Back wall center: x = 0.8, z = -4.2)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.8, 1.05, -4.18)), Vector3(2.35, 2.10, 0.68), 0.35)
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(0.8, 1.72, -3.86)), Vector3(2.55, 0.16, 0.46), 0.40)
	b.add_box(ember_mat, Transform3D(Basis.IDENTITY, Vector3(0.8, 0.52, -3.84)), Vector3(1.18, 0.62, 0.12), 0.40)

	# C) LIVING NOOK: Cozy Sofa, Oak Coffee Table & Bookshelf (Right side: x = +3.3)
	b.add_box(shutter_green, Transform3D(Basis.IDENTITY, Vector3(3.45, 0.44, -0.5)), Vector3(1.15, 0.48, 2.65), 0.40)
	b.add_box(shutter_green, Transform3D(Basis.IDENTITY, Vector3(3.96, 0.88, -0.5)), Vector3(0.28, 0.72, 2.65), 0.40)
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(1.95, 0.42, -0.5)), Vector3(0.95, 0.09, 1.55), 0.40)
	for lx in [-0.36, 0.36]:
		for lz in [-0.62, 0.62]:
			b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(1.95 + lx, 0.24, -0.5 + lz)), Vector3(0.08, 0.36, 0.08), 0.40)
	# Bookshelf along rear-right wall
	b.add_box(oak, Transform3D(Basis.IDENTITY, Vector3(3.8, 1.28, -4.15)), Vector3(1.85, 2.35, 0.46), 0.40)
	b.add_box(burgundy, Transform3D(Basis.IDENTITY, Vector3(3.8, 1.65, -4.02)), Vector3(1.55, 0.28, 0.24), 0.40)
	b.add_box(shutter_green, Transform3D(Basis.IDENTITY, Vector3(3.8, 1.15, -4.02)), Vector3(1.55, 0.28, 0.24), 0.40)

	b.commit_to_node(self, "PlayerHomeMesh", true, 320.0)
	b.commit_collision(self, "VorgartenKollision")

	# Crisp Welcoming Sign above Front Porch!
	var ext_sign := Label3D.new()
	ext_sign.text = "DEIN ZUHAUSE"
	ext_sign.font_size = 70
	ext_sign.pixel_size = 0.0076
	ext_sign.modulate = Color(0.98, 0.92, 0.72)
	ext_sign.outline_size = 10
	ext_sign.outline_modulate = Color(0.14, 0.10, 0.08)
	ext_sign.position = Vector3(0.0, 3.68, 5.45)
	ext_sign.visibility_range_end = 180.0
	add_child(ext_sign)

	# Floating Bed Sleep Prompt Tag inside the house!
	var bed_tag := Label3D.new()
	bed_tag.text = "BETT · SCHLAFEN [E]"
	bed_tag.font_size = 38
	bed_tag.pixel_size = 0.0046
	bed_tag.modulate = Color(0.68, 0.94, 1.0)
	bed_tag.outline_size = 6
	bed_tag.outline_modulate = Color(0.04, 0.06, 0.12)
	bed_tag.position = Vector3(-3.0, 1.72, -2.0)
	bed_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bed_tag.visibility_range_end = 14.0
	add_child(bed_tag)

	# Warm Cozy Interior & Porch Lights
	_interior_light = OmniLight3D.new()
	_interior_light.position = Vector3(0.0, 2.95, -0.4)
	_interior_light.light_color = Color(1.0, 0.82, 0.54)
	_interior_light.light_energy = 5.2
	_interior_light.omni_range = 13.5
	_interior_light.distance_fade_enabled = true
	_interior_light.distance_fade_begin = 65.0
	_interior_light.distance_fade_length = 20.0
	add_child(_interior_light)

	_porch_light = OmniLight3D.new()
	_porch_light.position = Vector3(0.0, 2.85, 6.2)
	_porch_light.light_color = Color(1.0, 0.78, 0.44)
	_porch_light.light_energy = 4.4
	_porch_light.omni_range = 16.0
	_porch_light.distance_fade_enabled = true
	_porch_light.distance_fade_begin = 85.0
	_porch_light.distance_fade_length = 25.0
	add_child(_porch_light)

	# Solid wall & furniture colliders (leaving the 3.0m front doorway 100% OPEN to walk inside!)
	for cspec in [
		[Vector3(0.0, 1.9, -4.65), Vector3(11.0, 3.8, 0.5)],
		[Vector3(-5.35, 1.9, 0.0), Vector3(0.5, 3.8, 9.6)],
		[Vector3(5.35, 1.9, 0.0), Vector3(0.5, 3.8, 9.6)],
		[Vector3(-3.45, 1.9, 4.65), Vector3(3.9, 3.8, 0.5)],
		[Vector3(3.45, 1.9, 4.65), Vector3(3.9, 3.8, 0.5)],
		[Vector3(-3.2, 0.52, -2.1), Vector3(2.35, 0.85, 2.55)], # Bed
		[Vector3(3.45, 0.55, -0.5), Vector3(1.15, 0.95, 2.65)], # Sofa
		[Vector3(1.95, 0.35, -0.5), Vector3(0.95, 0.65, 1.55)], # Coffee table
		[Vector3(0.8, 1.05, -4.18), Vector3(2.35, 2.1, 0.70)],  # Fireplace
	]:
		var sb := StaticBody3D.new()
		sb.position = cspec[0]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = cspec[1]
		col.shape = bs
		sb.add_child(col)
		add_child(sb)


func is_player_inside(world_pos: Vector3) -> bool:
	var lp := to_local(world_pos)
	return absf(lp.x) < 4.9 and lp.z > -4.35 and lp.z < 4.25 and lp.y > -0.5 and lp.y < 4.0


func get_bed_world_pos() -> Vector3:
	return to_global(Vector3(-2.6, 0.2, -1.8))


func get_wake_world_pos() -> Vector3:
	# Standing refreshed right beside the bed looking toward the open front door!
	return to_global(Vector3(-0.3, 0.24, -0.8))


func get_door_outward_yaw() -> float:
	# Local +Z points straight out the front doorway onto Lindenallee
	return global_rotation.y + PI


func set_day_night_factor(night_factor: float) -> void:
	if _porch_light and is_instance_valid(_porch_light):
		var e := 4.6 * clampf(night_factor * 1.2 - 0.1, 0.0, 1.0)
		_porch_light.visible = e > 0.08
		if _porch_light.visible:
			_porch_light.light_energy = e
