class_name EuroTownArchitecture
extends RefCounted
## Classical European Small-Town Architecture & Landmark Builder for Midnight Society.
## Generates rich, non-repetitive Stylized-Realism historic houses (stone plinths,
## warm mineral plasters, recessed mullioned windows, wooden shutters, flower boxes,
## projecting Erker bay windows, wrought-iron balconies, striped cafe awnings,
## pitched terracotta/slate gable, hip & mansard roofs, dormers & chimneys)
## batched through MeshBatcher for ultra-high FPS on Apple Silicon M4.

const SHOP_NAMES: Array[String] = [
	"BÄCKEREI MÜLLER",
	"CAFÉ LUNA",
	"TRATTORIA BELLA",
	"PATISSERIE NOIR",
	"BUCHHANDLUNG",
	"BLUMENHAUS FLORA",
	"WEINHANDLUNG",
	"KONDITOREI GOLD",
	"BISTRO SOLEIL",
	"OSTERIA MONTE",
	"ATELIER LUMIÈRE",
	"APOTHEKE AM MARKT",
	"KÄSE & FEINKOST",
	"ESPRESSOBAR ROSA",
	"ANTIQUARIAT",
	"UHRMACHER MEISTER",
]


static func add_european_townhouse(
	batcher: MeshBatcher,
	collider_parent: Node3D,
	sign_parent: Node3D,
	pos: Vector3,
	yaw: float,
	width: float,
	depth: float,
	upper_floors: int,
	seed_id: int,
	is_shop: bool,
	shop_idx: int = 0
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + seed_id * 131

	var base_xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var plaster_mat := MaterialLibrary.get_euro_plaster_material(rng.randi())
	var stone_tint: Color = [
		Color(0.60, 0.58, 0.54),
		Color(0.54, 0.54, 0.56),
		Color(0.65, 0.61, 0.54),
	][rng.randi() % 3]
	var stone_mat := MaterialLibrary.get_euro_stone_material(stone_tint)
	var trim_mat := MaterialLibrary.get_euro_stone_material(Color(0.78, 0.75, 0.69))
	var roof_style := rng.randi() % 3 # 0=terracotta, 1=sienna, 2=charcoal slate
	var roof_mat := MaterialLibrary.get_euro_roof_material(roof_style)
	var shutter_mat := MaterialLibrary.get_euro_wood_material(rng.randi() % 4)
	var timber_mat := MaterialLibrary.get_euro_wood_material(3)
	var frame_mat := MaterialLibrary.get_euro_wood_material(4)
	var iron_mat := MaterialLibrary.get_wrought_iron_material()
	var lantern_mat := MaterialLibrary.get_warm_lantern_material(3.4)

	var gf_h := 3.55 if is_shop else 3.15
	var floor_h := 3.05
	var upper_h := float(upper_floors) * floor_h
	var total_wall_h := gf_h + upper_h

	# 1. Ground Floor Rusticated Stone Base + Belt Cornice Molding
	batcher.add_box(stone_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h * 0.5, 0.0)), Vector3(width, gf_h, depth), 0.28, true)
	batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h, 0.0)), Vector3(width + 0.34, 0.24, depth + 0.34), 0.35)

	# 2. Upper Mineral Plaster Stories + Eave Crown Cornice + Corner Quoins
	batcher.add_box(plaster_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h + upper_h * 0.5, 0.0)), Vector3(width - 0.08, upper_h, depth - 0.08), 0.22, true)
	batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_wall_h, 0.0)), Vector3(width + 0.38, 0.26, depth + 0.38), 0.35)

	# Subtle corner stone quoins on prestige buildings for real European craft
	if (seed_id % 2) == 0:
		var qx := width * 0.5 - 0.06
		var qz := depth * 0.5 - 0.06
		for sx in [-qx, qx]:
			for sz in [-qz, qz]:
				for qi in range(int(upper_h / 0.95)):
					var qy := gf_h + 0.45 + float(qi) * 0.95
					var qw := 0.42 if (qi % 2 == 0) else 0.28
					batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(sx, qy, sz)), Vector3(qw, 0.42, qw), 0.4)

	# 3. Ground Floor Front Facade (+Z faces the street!)
	var front_z := depth * 0.5
	var bays := clampi(int(round(width / 3.15)), 2, 5)
	var bay_step := (width - 1.6) / float(maxi(1, bays))

	if is_shop:
		var shop_mat := MaterialLibrary.get_euro_shopfront_material(shop_idx)
		var awning_mat := MaterialLibrary.get_euro_awning_material(seed_id)
		var shop_w := width - 1.5
		# Recessed warm glowing artisan display shopfront + timber framing
		batcher.add_box(timber_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.58, front_z + 0.06)), Vector3(shop_w + 0.32, 2.72, 0.18), 0.4)
		batcher.add_quad_uv(
			shop_mat,
			base_xf * Vector3(-shop_w * 0.5, 0.42, front_z + 0.16),
			base_xf * Vector3(shop_w * 0.5, 0.42, front_z + 0.16),
			base_xf * Vector3(shop_w * 0.5, 2.75, front_z + 0.16),
			base_xf * Vector3(-shop_w * 0.5, 2.75, front_z + 0.16),
			Vector2(0.0, 1.0), Vector2(maxf(1.0, shop_w / 3.8), 1.0),
			Vector2(maxf(1.0, shop_w / 3.8), 0.0), Vector2(0.0, 0.0)
		)
		# Striped European canvas cafe/bakery awning projecting over sidewalk
		batcher.add_sloped_awning(awning_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.08, front_z + 0.05)), shop_w + 0.18, 1.55, 0.52)
		# Classic dark oak fascia signboard + warm sconces flanking entrance
		batcher.add_box(timber_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.30, front_z + 0.14)), Vector3(minf(shop_w, 6.2), 0.50, 0.14), 0.4)
		for lx in [-shop_w * 0.48, shop_w * 0.48]:
			batcher.add_box(iron_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(lx, 2.70, front_z + 0.24)), Vector3(0.10, 0.12, 0.28), 0.5)
			batcher.add_box(lantern_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(lx, 2.55, front_z + 0.34)), Vector3(0.18, 0.24, 0.18), 0.5)

		if sign_parent:
			var lbl := Label3D.new()
			lbl.text = SHOP_NAMES[posmod(shop_idx, SHOP_NAMES.size())]
			lbl.font_size = 56
			lbl.pixel_size = 0.0072
			lbl.modulate = Color(1.0, 0.90, 0.68)
			lbl.outline_size = 6
			lbl.outline_modulate = Color(0.08, 0.06, 0.05)
			lbl.position = base_xf * Vector3(0.0, 3.31, front_z + 0.23)
			lbl.rotation.y = yaw
			lbl.visibility_range_end = 105.0
			sign_parent.add_child(lbl)
	else:
		# Classic residential arched doorway + stone doorstep + warm porch lantern + side windows
		batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.14, front_z + 0.26)), Vector3(1.85, 0.28, 0.56), 0.4)
		batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.38, front_z + 0.07)), Vector3(1.56, 2.48, 0.20), 0.4)
		batcher.add_box(shutter_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.32, front_z + 0.12)), Vector3(1.22, 2.24, 0.14), 0.4)
		batcher.add_box(lantern_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.88, 2.25, front_z + 0.22)), Vector3(0.16, 0.24, 0.16), 0.5)

		for bi in range(bays):
			var bx := -((float(bays) - 1.0) * 0.5) * bay_step + float(bi) * bay_step
			if absf(bx) < 1.35:
				continue
			_add_articulated_window(batcher, base_xf, Vector3(bx, 1.65, front_z), rng.randi() % 4, frame_mat, trim_mat, shutter_mat, rng.randf() < 0.55, seed_id + bi)

	# 4. Upper Floor Articulated Windows, Shutters, Flower Boxes, Balconies & Erker Bay Windows!
	var has_erker := (width >= 9.0) and (rng.randf() < 0.34)
	var has_balcony := (not has_erker) and (rng.randf() < 0.48)
	var has_fachwerk := (roof_style < 2) and (rng.randf() < 0.26)

	for fl in range(upper_floors):
		var wy := gf_h + float(fl) * floor_h + 1.58
		if has_fachwerk:
			# Subtle horizontal & vertical decorative oak timber framing along facade
			batcher.add_box(timber_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, gf_h + float(fl) * floor_h + 0.12, front_z + 0.02)), Vector3(width - 0.12, 0.16, 0.10), 0.4)
			for bi in range(bays + 1):
				var px := -width * 0.46 + (width * 0.92) * (float(bi) / float(bays))
				batcher.add_box(timber_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(px, wy, front_z + 0.02)), Vector3(0.16, floor_h, 0.10), 0.4)

		for bi in range(bays):
			var bx := -((float(bays) - 1.0) * 0.5) * bay_step + float(bi) * bay_step
			var is_center := absf(bx) < (bay_step * 0.45)

			if has_erker and fl == 0 and is_center:
				# Projecting European Oriel Bay Window ("Erker") with corbels & pitched mini-roof!
				var ew := minf(2.45, bay_step * 0.92)
				var ed := 0.92
				var eh := floor_h * 0.88
				batcher.add_box(plaster_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(bx, wy, front_z + ed * 0.5)), Vector3(ew, eh, ed), 0.25)
				batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(bx, wy - eh * 0.5 - 0.16, front_z + ed * 0.42)), Vector3(ew + 0.16, 0.30, ed + 0.12), 0.35)
				batcher.add_hip_roof(roof_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(bx, wy + eh * 0.5 + 0.04, front_z + ed * 0.45)), ew + 0.2, ed + 0.2, 0.85, 0.22)
				var win_v := 0 if rng.randf() < 0.72 else 3
				_add_articulated_window(batcher, base_xf, Vector3(bx, wy + 0.08, front_z + ed), win_v, frame_mat, trim_mat, shutter_mat, true, seed_id + fl * 7 + bi, false)
				continue

			# Lived-in realistic night lighting ratio (~64% warm lit windows, ~36% dark moonlit glass!)
			var win_var := (rng.randi() % 3) if rng.randf() < 0.64 else 3
			var add_flowers := (fl == 0) and (rng.randf() < 0.58)
			_add_articulated_window(batcher, base_xf, Vector3(bx, wy, front_z), win_var, frame_mat, trim_mat, shutter_mat, add_flowers, seed_id + fl * 11 + bi, true)

			# Wrought-iron French Balcony on 1st upper floor center bay!
			if has_balcony and fl == 0 and is_center:
				var bw := minf(2.6, bay_step * 0.95)
				var by := wy - 0.92
				batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(bx, by, front_z + 0.48)), Vector3(bw, 0.16, 0.96), 0.35)
				# Top rail + vertical wrought-iron pickets
				batcher.add_box(iron_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(bx, by + 0.88, front_z + 0.92)), Vector3(bw, 0.06, 0.06), 0.5)
				batcher.add_box(iron_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(bx - bw * 0.5 + 0.04, by + 0.88, front_z + 0.48)), Vector3(0.06, 0.06, 0.92), 0.5)
				batcher.add_box(iron_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(bx + bw * 0.5 - 0.04, by + 0.88, front_z + 0.48)), Vector3(0.06, 0.06, 0.92), 0.5)
				for pi in range(7):
					var px := bx - bw * 0.46 + (bw * 0.92) * (float(pi) / 6.0)
					batcher.add_box(iron_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(px, by + 0.46, front_z + 0.92)), Vector3(0.045, 0.84, 0.045), 0.5)

	# Side & Rear shuttered windows so corner views & alleys look rich and lived-in from every angle!
	for side_v in [-1.0, 1.0]:
		var side_dir: float = float(side_v)
		var sx: float = side_dir * (width * 0.5)
		var side_rot: float = PI * 0.5 if side_dir > 0.0 else -PI * 0.5
		var side_xf := base_xf * Transform3D(Basis(Vector3.UP, side_rot), Vector3(sx, 0.0, 0.0))
		var side_bays := 2 if depth >= 8.2 else 1
		for fl in range(upper_floors):
			var sy := gf_h + float(fl) * floor_h + 1.58
			for sbi in range(side_bays):
				var sb_x := 0.0 if side_bays == 1 else (-depth * 0.24 if sbi == 0 else depth * 0.24)
				var sv := (rng.randi() % 3) if rng.randf() < 0.58 else 3
				_add_articulated_window(batcher, side_xf, Vector3(sb_x, sy, 0.0), sv, frame_mat, trim_mat, shutter_mat, fl == 0 and sbi == 0, seed_id + fl * 5 + sbi, true)

	# 5. Classical Pitched Roof (Gable / Hipped / Mansard) + Dormers + Chimneys!
	var roof_xf := base_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_wall_h + 0.08, 0.0))
	var roof_type := seed_id % 3
	var ridge_h := clampf(depth * 0.34, 2.8, 4.6)

	if roof_type == 0:
		# Steep Gable Roof (Satteldach) with optional Dormers (Dachgauben)
		batcher.add_gable_roof(roof_mat, plaster_mat, roof_xf, width, depth, ridge_h, 0.56)
		if width >= 8.5:
			var d_count := 2 if width >= 11.5 else 1
			for di in range(d_count):
				var dx := 0.0 if d_count == 1 else (-width * 0.24 if di == 0 else width * 0.24)
				_add_roof_dormer(batcher, roof_xf, Vector3(dx, 1.15, depth * 0.28), plaster_mat, roof_mat, frame_mat, (rng.randi() % 3) if rng.randf() < 0.6 else 3)
	elif roof_type == 1:
		# 4-Sided Hipped Roof (Walmdach) + central Dormer
		batcher.add_hip_roof(roof_mat, roof_xf, width, depth, ridge_h * 0.92, 0.54)
		_add_roof_dormer(batcher, roof_xf, Vector3(0.0, 1.10, depth * 0.29), plaster_mat, roof_mat, frame_mat, (rng.randi() % 3) if rng.randf() < 0.6 else 3)
	else:
		# Classic Parisian/Alpine Mansard Roof (Slate) + 2 Dormers!
		var mans_mat := MaterialLibrary.get_euro_roof_material(2)
		var mans_h := 2.75
		batcher.add_mansard_roof(mans_mat, roof_xf, width, depth, mans_h, 1.15, 0.32)
		var d_cnt := 2 if width >= 9.0 else 1
		for di in range(d_cnt):
			var dx := 0.0 if d_cnt == 1 else (-width * 0.25 if di == 0 else width * 0.25)
			_add_roof_dormer(batcher, roof_xf, Vector3(dx, 1.18, depth * 0.42), trim_mat, mans_mat, frame_mat, (rng.randi() % 3) if rng.randf() < 0.65 else 3)

	# Brick/Stone Chimney + Chimney Cap
	var chim_x := rng.randf_range(-width * 0.32, width * 0.32)
	var chim_z := rng.randf_range(-depth * 0.22, depth * 0.14)
	var chim_h := ridge_h + 0.95
	batcher.add_box(stone_mat, roof_xf * Transform3D(Basis.IDENTITY, Vector3(chim_x, chim_h * 0.5, chim_z)), Vector3(0.74, chim_h, 0.74), 0.45)
	batcher.add_box(trim_mat, roof_xf * Transform3D(Basis.IDENTITY, Vector3(chim_x, chim_h + 0.08, chim_z)), Vector3(0.92, 0.16, 0.92), 0.45)

	# 6. Clean Single Physics Box Collider for Building Footprint
	if collider_parent:
		var sb := StaticBody3D.new()
		sb.position = pos + Vector3(0.0, total_wall_h * 0.5, 0.0)
		sb.rotation.y = yaw
		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(width, total_wall_h, depth)
		col.shape = bshape
		sb.add_child(col)
		collider_parent.add_child(sb)


static func _add_articulated_window(
	batcher: MeshBatcher,
	base_xf: Transform3D,
	local_pos: Vector3,
	win_variant: int,
	frame_mat: Material,
	trim_mat: Material,
	shutter_mat: Material,
	add_flowers: bool,
	seed_id: int,
	add_shutters: bool = true
) -> void:
	var w := 1.14
	var h := 1.62
	var win_mat := MaterialLibrary.get_euro_window_material(win_variant)
	var wx := local_pos.x
	var wy := local_pos.y
	var wz := local_pos.z

	# Projecting carved stone sill & molded lintel header
	batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx, wy - h * 0.5 - 0.08, wz + 0.09)), Vector3(w + 0.28, 0.14, 0.26), 0.5)
	batcher.add_box(trim_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx, wy + h * 0.5 + 0.10, wz + 0.08)), Vector3(w + 0.30, 0.18, 0.22), 0.5)
	# Painted wooden outer casing
	batcher.add_box(frame_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx, wy, wz + 0.02)), Vector3(w + 0.12, h + 0.10, 0.10), 0.5)
	# Multi-pane warm lit / moonlit window glass quad
	batcher.add_quad_uv(
		win_mat,
		base_xf * Vector3(wx - w * 0.5, wy - h * 0.5, wz + 0.085),
		base_xf * Vector3(wx + w * 0.5, wy - h * 0.5, wz + 0.085),
		base_xf * Vector3(wx + w * 0.5, wy + h * 0.5, wz + 0.085),
		base_xf * Vector3(wx - w * 0.5, wy + h * 0.5, wz + 0.085),
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
	)
	# Hinged wooden shutters flanking the window!
	if add_shutters:
		var sw := 0.44
		batcher.add_box(shutter_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx - w * 0.5 - sw * 0.5 - 0.04, wy, wz + 0.06)), Vector3(sw, h + 0.02, 0.07), 0.5)
		batcher.add_box(shutter_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx + w * 0.5 + sw * 0.5 + 0.04, wy, wz + 0.06)), Vector3(sw, h + 0.02, 0.07), 0.5)

	# Charming European geranium flower box resting on the window sill!
	if add_flowers:
		var pot_mat := MaterialLibrary.get_euro_wood_material(3)
		var leaf_mat := MaterialLibrary.get_foliage_material(0)
		var flw_mat := MaterialLibrary.get_flower_material(seed_id)
		batcher.add_box(pot_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx, wy - h * 0.5 + 0.06, wz + 0.22)), Vector3(w * 0.92, 0.18, 0.24), 0.5)
		batcher.add_box(leaf_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx, wy - h * 0.5 + 0.21, wz + 0.24)), Vector3(w * 0.96, 0.16, 0.28), 0.5)
		for fi in [-0.30, 0.0, 0.30]:
			batcher.add_box(flw_mat, base_xf * Transform3D(Basis.IDENTITY, Vector3(wx + fi, wy - h * 0.5 + 0.31, wz + 0.26)), Vector3(0.18, 0.14, 0.18), 0.5)


static func _add_roof_dormer(batcher: MeshBatcher, roof_xf: Transform3D, local_pos: Vector3, wall_mat: Material, roof_mat: Material, frame_mat: Material, win_var: int) -> void:
	var dw := 1.45
	var dh := 1.45
	var dd := 1.55
	var dxf := roof_xf * Transform3D(Basis.IDENTITY, local_pos)
	batcher.add_box(wall_mat, dxf, Vector3(dw, dh, dd), 0.35)
	batcher.add_gable_roof(roof_mat, wall_mat, dxf * Transform3D(Basis.IDENTITY, Vector3(0.0, dh * 0.5, 0.0)), dw + 0.12, dd + 0.25, 0.72, 0.22)
	var win_mat := MaterialLibrary.get_euro_window_material(win_var)
	batcher.add_box(frame_mat, dxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, dd * 0.5 + 0.02)), Vector3(0.96, 1.06, 0.08), 0.5)
	batcher.add_quad_uv(
		win_mat,
		dxf * Vector3(-0.42, -0.48, dd * 0.5 + 0.07),
		dxf * Vector3(0.42, -0.48, dd * 0.5 + 0.07),
		dxf * Vector3(0.42, 0.48, dd * 0.5 + 0.07),
		dxf * Vector3(-0.42, 0.48, dd * 0.5 + 0.07),
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
	)


# ==============================================================================
# ICONIC LANDMARKS: HISTORISCHES RATHAUS, MARKTBRUNNEN, KAPELLE & VIADUKT
# ==============================================================================
static func build_historic_town_hall(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var th := Node3D.new()
	th.name = "HistorischesRathaus"
	th.position = pos
	th.rotation.y = yaw
	parent.add_child(th)

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.76, 0.73, 0.66))
	var plinth := MaterialLibrary.get_euro_stone_material(Color(0.56, 0.54, 0.51))
	var cream := MaterialLibrary.get_euro_plaster_material(0)
	var slate := MaterialLibrary.get_euro_roof_material(2)
	var copper := MaterialLibrary.get_copper_patina_material()
	var gold := MaterialLibrary.get_warm_lantern_material(3.2)
	var iron := MaterialLibrary.get_wrought_iron_material()
	var frame := MaterialLibrary.get_euro_wood_material(4)
	var shutter := MaterialLibrary.get_euro_wood_material(1)

	# Monumental stone steps & arched ground arcade (26m wide x 15m deep)
	b.add_box(plinth, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 8.2)), Vector3(12.0, 0.7, 2.2), 0.35)
	b.add_box(plinth, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.2, 0.0)), Vector3(26.0, 4.4, 15.0), 0.25, true)
	# 6 projecting stone arcade pilasters across the front portico
	for i in range(6):
		var px := -10.5 + float(i) * 4.2
		b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(px, 2.3, 7.85)), Vector3(0.95, 4.6, 1.15), 0.35)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.55, 0.35)), Vector3(26.8, 0.45, 16.0), 0.30)

	# Grand 2-story classical upper facade + grand civic balcony
	b.add_box(cream, Transform3D(Basis.IDENTITY, Vector3(0.0, 8.4, 0.0)), Vector3(25.2, 7.4, 14.4), 0.20, true)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 12.15, 0.0)), Vector3(26.4, 0.52, 15.4), 0.30)
	# Civic balcony & wrought-iron balustrade
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.78, 8.3)), Vector3(7.6, 0.24, 1.6), 0.35)
	b.add_box(iron, Transform3D(Basis.IDENTITY, Vector3(0.0, 5.72, 9.02)), Vector3(7.5, 0.08, 0.08), 0.5)
	for pi in range(15):
		var bx := -3.6 + float(pi) * 0.514
		b.add_box(iron, Transform3D(Basis.IDENTITY, Vector3(bx, 5.26, 9.02)), Vector3(0.06, 0.90, 0.06), 0.5)

	# Warm illuminated arched civic hall windows across 2 grand floors
	for fl in range(2):
		var wy := 6.6 + float(fl) * 3.45
		for wi in range(7):
			var wx := -10.2 + float(wi) * 3.4
			_add_articulated_window(b, Transform3D.IDENTITY, Vector3(wx, wy, 7.22), 0 if (wi + fl) % 2 == 0 else 1, frame, stone, shutter, false, 900 + wi, true)

	# Steep slate mansard roof + flanking pavilion caps
	b.add_mansard_roof(slate, Transform3D(Basis.IDENTITY, Vector3(0.0, 12.4, 0.0)), 25.4, 14.6, 4.2, 2.2, 0.55)
	for dx in [-8.2, -3.8, 3.8, 8.2]:
		_add_roof_dormer(b, Transform3D(Basis.IDENTITY, Vector3(0.0, 12.4, 0.0)), Vector3(dx, 1.55, 6.2), stone, slate, frame, 0)

	# 28m Illuminated Historic Clock Tower ("Rathausturm") rising from center!
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 18.2, 1.2)), Vector3(5.6, 13.0, 5.6), 0.25)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 24.8, 1.2)), Vector3(6.3, 0.48, 6.3), 0.35)
	# Belfry open lantern gallery + Copper-patina octagonal spire & glowing golden finial!
	b.add_box(plinth, Transform3D(Basis.IDENTITY, Vector3(0.0, 26.4, 1.2)), Vector3(4.4, 2.8, 4.4), 0.30)
	b.add_box(gold, Transform3D(Basis.IDENTITY, Vector3(0.0, 26.4, 1.2)), Vector3(3.4, 1.8, 3.4), 0.35)
	b.add_cylinder(copper, Transform3D(Basis.IDENTITY, Vector3(0.0, 31.8, 1.2)), 2.85, 0.12, 8.6, 8, false)
	b.add_cylinder(gold, Transform3D(Basis.IDENTITY, Vector3(0.0, 36.4, 1.2)), 0.24, 0.06, 1.4, 8, true)

	# 4 Illuminated Antique Clock Faces (Front, Back, Left, Right) visible down the whole avenue!
	var clock_face_mat := MaterialLibrary.get_warm_lantern_material(2.6)
	var clock_rim := iron
	var faces: Array[Array] = [
		[Vector3(0.0, 22.0, 4.06), Vector3.ZERO],
		[Vector3(0.0, 22.0, -1.66), Vector3(0.0, PI, 0.0)],
		[Vector3(-2.86, 22.0, 1.2), Vector3(0.0, -PI * 0.5, 0.0)],
		[Vector3(2.86, 22.0, 1.2), Vector3(0.0, PI * 0.5, 0.0)],
	]
	for cf in faces:
		var cxf := Transform3D(Basis.from_euler(cf[1] as Vector3), cf[0] as Vector3)
		b.add_cylinder(clock_rim, cxf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), 1.42, 1.42, 0.14, 16, true)
		b.add_cylinder(clock_face_mat, cxf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, 0.06)), 1.24, 1.24, 0.08, 16, true)
		# Crisp clock hands (11:45 — Midnight Society!)
		b.add_box(iron, cxf * Transform3D(Basis(Vector3.BACK, 0.25), Vector3(-0.12, 0.38, 0.12)), Vector3(0.11, 0.84, 0.05), 0.5)
		b.add_box(iron, cxf * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-0.46, 0.0, 0.12)), Vector3(0.09, 0.98, 0.05), 0.5)

	b.commit_to_node(th, "TownHallMesh", true, 420.0)

	# Crisp heritage "RATHAUS" gold engraving over portico
	var lbl := Label3D.new()
	lbl.text = "RATHAUS  ·  ANNO 1894"
	lbl.font_size = 76
	lbl.pixel_size = 0.0085
	lbl.modulate = Color(1.0, 0.88, 0.62)
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.10, 0.08, 0.06)
	lbl.position = Vector3(0.0, 4.92, 7.65)
	lbl.visibility_range_end = 180.0
	th.add_child(lbl)

	# Warm architectural facade wash light illuminating the Town Hall & clock tower!
	var wash := OmniLight3D.new()
	wash.position = Vector3(0.0, 7.5, 11.5)
	wash.light_color = Color(1.0, 0.78, 0.46)
	wash.light_energy = 7.5
	wash.omni_range = 32.0
	wash.omni_attenuation = 1.35
	wash.distance_fade_enabled = true
	wash.distance_fade_begin = 110.0
	wash.distance_fade_length = 40.0
	th.add_child(wash)

	var sb := StaticBody3D.new()
	sb.position = Vector3(0.0, 6.2, 0.0)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(26.2, 12.4, 15.6)
	col.shape = bs
	sb.add_child(col)
	th.add_child(sb)


static func build_marktplatz_fountain(parent: Node3D, pos: Vector3) -> void:
	var ftn := Node3D.new()
	ftn.name = "MarktplatzBrunnen"
	ftn.position = pos
	parent.add_child(ftn)

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.72, 0.70, 0.66))
	var water := MaterialLibrary.get_fountain_water_material()
	var hedge := MaterialLibrary.get_foliage_material(0)
	var gold := MaterialLibrary.get_warm_lantern_material(3.5)

	# Raised circular cobblestone/granite monument terrace + outer flower ring
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, 0.0)), 12.6, 12.4, 0.36, 24, true)
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.72, 0.0)), 6.2, 6.0, 0.85, 16, true)
	b.add_cylinder(water, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.02, 0.0)), 5.45, 5.45, 0.25, 16, true)
	# Tiered carved fountain pedestal & 2 cascading bowls
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.35, 0.0)), 1.35, 0.85, 2.6, 12, true)
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.85, 0.0)), 2.2, 2.9, 0.55, 14, true)
	b.add_cylinder(water, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.08, 0.0)), 2.55, 2.55, 0.16, 14, true)
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.15, 0.0)), 0.72, 0.45, 2.0, 10, true)
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.55, 0.0)), 1.15, 1.55, 0.40, 12, true)
	b.add_cylinder(gold, Transform3D(Basis.IDENTITY, Vector3(0.0, 5.45, 0.0)), 0.26, 0.18, 0.75, 10, true)

	# 4 Symmetric manicured floral hedges & classic stone plinth lanterns around fountain island!
	for i in range(4):
		var a := float(i) * PI * 0.5 + PI * 0.25
		var hp := Vector3(cos(a) * 9.2, 0.68, sin(a) * 9.2)
		var hxf := Transform3D(Basis(Vector3.UP, -a), hp)
		b.add_box(stone, hxf * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.18, 0.0)), Vector3(2.4, 0.36, 4.2), 0.4)
		b.add_solid_box(hedge, hxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.28, 0.0)), Vector3(1.9, 0.68, 3.6), 0.4)
		b.add_box(MaterialLibrary.get_flower_material(i), hxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.64, 0.0)), Vector3(1.2, 0.22, 2.8), 0.5)

	b.commit_to_node(ftn, "FountainMesh", true, 320.0)
	b.commit_collision(ftn, "FountainHeckenKollision")

	# Warm-aqua fountain glow illuminating the cobble plaza & reflecting in damp granite!
	var fl := OmniLight3D.new()
	fl.position = Vector3(0.0, 4.2, 0.0)
	fl.light_color = Color(0.76, 0.90, 1.0)
	fl.light_energy = 3.2
	fl.omni_range = 24.0
	fl.omni_attenuation = 1.45
	ftn.add_child(fl)

	var sb := StaticBody3D.new()
	sb.position = Vector3(0.0, 1.2, 0.0)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 12.2
	cs.height = 2.4
	col.shape = cs
	sb.add_child(col)
	ftn.add_child(sb)


static func build_hillside_chapel(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var ch := Node3D.new()
	ch.name = "AlteBergkapelle"
	ch.position = pos
	ch.rotation.y = yaw
	parent.add_child(ch)

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.68, 0.66, 0.62))
	var slate := MaterialLibrary.get_euro_roof_material(2)
	var copper := MaterialLibrary.get_copper_patina_material()
	var rose := MaterialLibrary.get_warm_lantern_material(3.4)
	var wood := MaterialLibrary.get_euro_wood_material(3)

	# Stone nave + steep slate gable roof + buttresses
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.4, 0.0)), Vector3(11.6, 8.8, 19.5), 0.22, true)
	b.add_gable_roof(slate, stone, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 8.8, 0.0)), 19.5, 11.6, 5.2, 0.6)
	for sz in [-6.5, -2.0, 2.5, 7.0]:
		for sx in [-6.0, 6.0]:
			b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(sx, 3.6, sz)), Vector3(0.9, 7.2, 0.9), 0.35)
	# Heavy arched wooden chapel doors + glowing rose window
	b.add_box(wood, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.8, 9.82)), Vector3(2.8, 3.6, 0.25), 0.4)
	b.add_cylinder(rose, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 6.6, 9.82)), 1.55, 1.55, 0.16, 16, true)

	# Bell tower + copper spire
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 10.5, -7.2)), Vector3(5.2, 21.0, 5.2), 0.25)
	b.add_cylinder(copper, Transform3D(Basis.IDENTITY, Vector3(0.0, 26.2, -7.2)), 2.8, 0.10, 10.5, 8, false)
	b.commit_to_node(ch, "ChapelMesh", true, 460.0)

	var cl := OmniLight3D.new()
	cl.position = Vector3(0.0, 7.0, 12.2)
	cl.light_color = Color(1.0, 0.80, 0.50)
	cl.light_energy = 5.5
	cl.omni_range = 24.0
	cl.distance_fade_enabled = true
	cl.distance_fade_begin = 110.0
	cl.distance_fade_length = 40.0
	ch.add_child(cl)

	var sb := StaticBody3D.new()
	sb.position = Vector3(0.0, 4.5, 0.0)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(12.2, 9.0, 20.0)
	col.shape = bs
	sb.add_child(col)
	ch.add_child(sb)


static func build_stone_viaduct_archway(parent: Node3D, pos: Vector3, yaw: float) -> AABB:
	# Monumental 44m Historic Stone Viaduct / Town Gate Tunnel (triggers rich Hall Reverb!)
	var tun := Node3D.new()
	tun.name = "StadttorViadukt"
	tun.position = pos
	tun.rotation.y = yaw
	parent.add_child(tun)

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.58, 0.57, 0.55))
	var trim := MaterialLibrary.get_euro_stone_material(Color(0.74, 0.71, 0.66))
	var lantern := MaterialLibrary.get_warm_lantern_material(4.2)
	var iron := MaterialLibrary.get_wrought_iron_material()

	var tun_len := 42.0
	var half_open := 8.4 # generous 16.8m clear road width!
	var wall_w := 2.4
	var wall_h := 7.6

	# Massive rusticated stone side walls + vaulted overhead stone deck + historic parapet balustrades
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(-half_open - wall_w * 0.5, wall_h * 0.5, 0.0)), Vector3(wall_w, wall_h, tun_len), 0.25)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(half_open + wall_w * 0.5, wall_h * 0.5, 0.0)), Vector3(wall_w, wall_h, tun_len), 0.25)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h + 1.15, 0.0)), Vector3(half_open * 2.0 + wall_w * 2.0, 2.3, tun_len), 0.25)
	# Overhead decorative stone crown parapets, stepped masonry corbel arch & portal pilasters!
	for sz in [-tun_len * 0.5 + 0.5, tun_len * 0.5 - 0.5]:
		b.add_box(trim, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h + 2.55, sz)), Vector3(half_open * 2.0 + wall_w * 2.4, 0.55, 1.25), 0.3)
		b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h + 3.15, sz)), Vector3(half_open * 2.0 + wall_w * 2.2, 0.75, 0.75), 0.3)
		# Clean stepped historic stone corbel brackets framing both viaduct portals!
		for sx in [-1.0, 1.0]:
			var s_f: float = float(sx)
			b.add_box(trim, Transform3D(Basis.IDENTITY, Vector3(s_f * (half_open - 1.1), wall_h - 0.38, sz)), Vector3(2.4, 0.62, 1.25), 0.35)
			b.add_box(trim, Transform3D(Basis.IDENTITY, Vector3(s_f * (half_open - 0.55), wall_h - 1.02, sz)), Vector3(1.3, 0.68, 1.25), 0.35)
			b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(s_f * (half_open + wall_w + 0.55), wall_h * 0.5 + 0.4, sz)), Vector3(1.2, wall_h + 2.6, 1.8), 0.30)
	for ri in range(6):
		var rz := -tun_len * 0.42 + (tun_len * 0.84) * (float(ri) / 5.0)
		b.add_box(trim, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h - 0.22, rz)), Vector3(half_open * 2.0, 0.55, 0.95), 0.35)
		for sx in [-half_open + 0.16, half_open - 0.16]:
			b.add_box(iron, Transform3D(Basis.IDENTITY, Vector3(sx, 4.4, rz)), Vector3(0.32, 0.24, 0.16), 0.5)
			b.add_box(lantern, Transform3D(Basis.IDENTITY, Vector3(sx * 0.96, 4.2, rz)), Vector3(0.26, 0.42, 0.26), 0.5)

	b.commit_to_node(tun, "ViaductMesh", true, 360.0)

	# Warm vaulted tunnel lights reflecting brilliantly on the damp asphalt inside!
	for lz in [-12.0, 0.0, 12.0]:
		var tl := OmniLight3D.new()
		tl.position = Vector3(0.0, 6.2, lz)
		tl.light_color = Color(1.0, 0.76, 0.42)
		tl.light_energy = 7.2
		tl.omni_range = 24.0
		tl.omni_attenuation = 1.25
		tl.distance_fade_enabled = true
		tl.distance_fade_begin = 100.0
		tl.distance_fade_length = 35.0
		tun.add_child(tl)

	# Solid side wall + ceiling physics colliders (so cars stay cleanly inside and roof raycast hits!)
	for sx in [-half_open - wall_w * 0.5, half_open + wall_w * 0.5]:
		var sb := StaticBody3D.new()
		sb.position = Vector3(sx, wall_h * 0.5, 0.0)
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(wall_w, wall_h, tun_len)
		col.shape = bs
		sb.add_child(col)
		tun.add_child(sb)
	var roof_sb := StaticBody3D.new()
	roof_sb.position = Vector3(0.0, wall_h + 1.15, 0.0)
	var rcol := CollisionShape3D.new()
	var rbs := BoxShape3D.new()
	rbs.size = Vector3(half_open * 2.0 + wall_w * 2.0, 2.3, tun_len)
	rcol.shape = rbs
	roof_sb.add_child(rcol)
	tun.add_child(roof_sb)

	# Return conservative world-space AABB for Tunnel Hall Reverb!
	return AABB(pos - Vector3(22.0, 1.0, 22.0), Vector3(44.0, 10.0, 44.0))


static func build_european_workshop(parent: Node3D, pos: Vector3, yaw: float, title: String) -> void:
	# Authentic European Stone-and-Timber Coachhouse Repair Workshop ("Meisterwerkstatt")
	var ws := Node3D.new()
	ws.name = "EuroWorkshop"
	ws.position = pos
	ws.rotation.y = yaw
	parent.add_child(ws)

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.62, 0.58, 0.53))
	var plaster := MaterialLibrary.get_euro_plaster_material(5)
	var roof := MaterialLibrary.get_euro_roof_material(0)
	var timber := MaterialLibrary.get_euro_wood_material(3)
	var emerald := MaterialLibrary.get_neon_material(Color(0.16, 0.96, 0.54), 2.8)
	var warm_tube := MaterialLibrary.get_warm_lantern_material(3.2)
	var red_tool := MaterialLibrary.get_reflective_stripe_material(Color(0.76, 0.14, 0.14))

	# Clean concrete apron + wide open drive-in bay (10.5m wide x 11.5m deep, open at +Z!)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0)), Vector3(11.4, 0.10, 12.2), 0.35)
	# Rear service wall & side walls + timber posts
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.6, -5.6)), Vector3(11.0, 5.2, 0.7), 0.25)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(-5.2, 2.6, -0.4)), Vector3(0.7, 5.2, 10.6), 0.25)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(5.2, 2.6, -0.4)), Vector3(0.7, 5.2, 10.6), 0.25)
	# Timber front portal beam & pitched terracotta coachhouse roof!
	b.add_box(timber, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.9, 5.0)), Vector3(11.2, 0.52, 0.55), 0.4)
	b.add_gable_roof(roof, plaster, Transform3D(Basis.IDENTITY, Vector3(0.0, 5.2, -0.2)), 11.2, 11.4, 3.1, 0.65)
	# Subtle emerald drive-in floor guide strips + warm overhead workshop lights + red toolboxes
	for gx in [-2.6, 2.6]:
		b.add_box(emerald, Transform3D(Basis.IDENTITY, Vector3(gx, 0.12, 0.4)), Vector3(0.15, 0.03, 8.6), 0.5)
	for tz in [-2.5, 1.5]:
		b.add_box(warm_tube, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.9, tz)), Vector3(6.2, 0.12, 0.26), 0.5)
	b.add_box(red_tool, Transform3D(Basis.IDENTITY, Vector3(-3.0, 0.72, -4.6)), Vector3(2.2, 1.32, 0.95), 0.5)
	b.add_box(red_tool, Transform3D(Basis.IDENTITY, Vector3(3.0, 0.64, -4.6)), Vector3(1.8, 1.12, 0.95), 0.5)
	b.commit_to_node(ws, "WorkshopMesh", true, 260.0)

	var lbl := Label3D.new()
	lbl.text = title
	lbl.font_size = 64
	lbl.pixel_size = 0.0085
	lbl.modulate = Color(0.28, 1.0, 0.64)
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.04, 0.12, 0.08)
	lbl.position = Vector3(0.0, 5.65, 5.45)
	lbl.visibility_range_end = 150.0
	ws.add_child(lbl)

	var wl := OmniLight3D.new()
	wl.position = Vector3(0.0, 4.3, 0.5)
	wl.light_color = Color(0.95, 1.0, 0.90)
	wl.light_energy = 6.2
	wl.omni_range = 20.0
	wl.distance_fade_enabled = true
	wl.distance_fade_begin = 90.0
	wl.distance_fade_length = 30.0
	ws.add_child(wl)

	# Side & rear wall colliders (front stays wide open for driving in!)
	for cspec in [
		[Vector3(0.0, 2.6, -5.6), Vector3(11.0, 5.2, 0.8)],
		[Vector3(-5.2, 2.6, -0.4), Vector3(0.8, 5.2, 10.6)],
		[Vector3(5.2, 2.6, -0.4), Vector3(0.8, 5.2, 10.6)],
	]:
		var sb := StaticBody3D.new()
		sb.position = cspec[0]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = cspec[1]
		col.shape = bs
		sb.add_child(col)
		ws.add_child(sb)


static func build_classic_gas_station(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var gs := Node3D.new()
	gs.name = "EuroGasStation"
	gs.position = pos
	gs.rotation.y = yaw
	parent.add_child(gs)

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.65, 0.64, 0.62))
	var slate := MaterialLibrary.get_euro_roof_material(2)
	var warm := MaterialLibrary.get_warm_lantern_material(3.2)
	var cyan_trim := MaterialLibrary.get_neon_material(Color(0.35, 0.88, 1.0), 2.2)
	var pump_red := MaterialLibrary.get_reflective_stripe_material(Color(0.76, 0.14, 0.14))
	var steel := MaterialLibrary.get_dark_steel_material()

	# Clean stone service forecourt pad
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.03, 0.0)), Vector3(13.2, 0.06, 10.6), 0.32)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.7, 0.0)), Vector3(12.4, 0.55, 9.6), 0.3)
	b.add_hip_roof(slate, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.98, 0.0)), 12.6, 9.8, 1.9, 0.45)
	b.add_box(cyan_trim, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.72, 4.86)), Vector3(12.5, 0.16, 0.12), 0.5)
	b.add_box(cyan_trim, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.72, -4.86)), Vector3(12.5, 0.16, 0.12), 0.5)
	for sx in [-5.2, 5.2]:
		for sz in [-3.8, 3.8]:
			b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(sx, 2.35, sz)), Vector3(0.65, 4.7, 0.65), 0.4)
	for px in [-2.6, 2.6]:
		# Raised fuel island curb + recognizable European red & steel fuel pump dispensers!
		b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(px, 0.16, 0.0)), Vector3(1.1, 0.32, 3.2), 0.4)
		b.add_box(pump_red, Transform3D(Basis.IDENTITY, Vector3(px, 0.96, 0.0)), Vector3(0.68, 1.32, 0.54), 0.4)
		b.add_box(steel, Transform3D(Basis.IDENTITY, Vector3(px, 1.56, 0.0)), Vector3(0.74, 0.48, 0.58), 0.4)
		b.add_box(warm, Transform3D(Basis.IDENTITY, Vector3(px, 1.58, 0.30)), Vector3(0.48, 0.24, 0.04), 0.5)
		b.add_box(warm, Transform3D(Basis.IDENTITY, Vector3(px, 1.58, -0.30)), Vector3(0.48, 0.24, 0.04), 0.5)
		b.add_box(warm, Transform3D(Basis.IDENTITY, Vector3(px, 4.35, 0.0)), Vector3(3.6, 0.10, 0.45), 0.5)
	b.commit_to_node(gs, "GasStationMesh", true, 240.0)

	# Crisp fascia signage on both sides so it reads immediately as a Fuel & Nitro Station!
	for fz in [[4.94, 0.0], [-4.94, PI]]:
		var flbl := Label3D.new()
		flbl.text = "TANKSTELLE · NITRO"
		flbl.font_size = 54
		flbl.pixel_size = 0.0080
		flbl.modulate = Color(0.84, 0.96, 1.0)
		flbl.outline_size = 8
		flbl.outline_modulate = Color(0.05, 0.08, 0.14)
		flbl.position = Vector3(0.0, 4.72, float(fz[0]))
		flbl.rotation.y = float(fz[1])
		flbl.visibility_range_end = 155.0
		gs.add_child(flbl)

	var gl := OmniLight3D.new()
	gl.position = Vector3(0.0, 4.0, 0.0)
	gl.light_color = Color(0.92, 0.96, 1.0)
	gl.light_energy = 6.5
	gl.omni_range = 22.0
	gl.distance_fade_enabled = true
	gl.distance_fade_begin = 95.0
	gl.distance_fade_length = 35.0
	gs.add_child(gl)

	for sx in [-5.2, 5.2]:
		for sz in [-3.8, 3.8]:
			var sb := StaticBody3D.new()
			sb.position = Vector3(sx, 2.35, sz)
			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(0.75, 4.7, 0.75)
			col.shape = bs
			sb.add_child(col)
			gs.add_child(sb)

	# Zapfsaeulen (Inseln sind flach und bleiben befahrbar, nur die Saeule selbst ist fest)
	for ppx in [-2.6, 2.6]:
		var pb := StaticBody3D.new()
		pb.name = "ZapfsaeuleKollision"
		pb.position = Vector3(ppx, 0.95, 0.0)
		var pcol := CollisionShape3D.new()
		var pbs := BoxShape3D.new()
		pbs.size = Vector3(0.78, 1.9, 0.62)
		pcol.shape = pbs
		pb.add_child(pcol)
		gs.add_child(pb)
