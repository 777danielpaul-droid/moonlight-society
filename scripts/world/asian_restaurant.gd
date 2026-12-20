class_name AsianRestaurant
extends Node3D
## Walkable Asian Restaurant ("Seoul Lotus · Asian Kitchen") integrated seamlessly
## into the European small town along Lindenallee.
## Features:
## - Cozy walkable interior (wooden floor, dark timber beams, paper lanterns, dining tables, counter)
## - Restaurant Owner NPC ("Soo-Jin", geriggtes VRM seoul_lady.glb) standing inside ready to talk ([E])
## - Parked Restaurant Delivery Car (real peugeot_106_rallye.glb) right outside the entrance!

var owner_npc: Node3D
const OWNER_HEIGHT := 1.62   # Koerpergroesse Soo-Jin in Metern
var _owner_rig := VrmRig.new()   # gemeinsame VRM-Pose-Logik (scripts/living_city/vrm_rig.gd)
var _owner_phase: float = 0.0
var parked_peugeot: Node3D
var restaurant_pos: Vector3 = Vector3(-19.5, 0.0, 74.0)
var restaurant_yaw: float = PI * 0.5 # Faces East (+X) directly onto Lindenallee!


func build_restaurant(pos: Vector3, yaw: float) -> void:
	restaurant_pos = pos
	restaurant_yaw = yaw
	position = pos
	rotation.y = yaw

	var b := MeshBatcher.new()
	var stone := MaterialLibrary.get_euro_stone_material(Color(0.50, 0.48, 0.46))
	var plaster := MaterialLibrary.get_euro_plaster_material(0)
	var wood_dark := MaterialLibrary.get_euro_wood_material(3)
	var wood_red := MaterialLibrary.get_euro_wood_material(2)
	var slate := MaterialLibrary.get_euro_roof_material(2)
	var warm_lantern := MaterialLibrary.get_warm_lantern_material(3.8)
	var red_lantern := MaterialLibrary.get_neon_material(Color(0.95, 0.22, 0.14), 2.8)
	var gold_trim := MaterialLibrary.get_warm_lantern_material(2.4)

	# 1. Walkable Polished Warm Wood Floor & Outer Stone Step Apron (12m wide x 10.5m deep)
	b.add_box(wood_dark, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.0)), Vector3(11.6, 0.16, 10.2), 0.35)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.04, 6.2)), Vector3(13.0, 0.08, 3.2), 0.35)

	# 2. Outer Walls with Wide Open 3.6m Walk-In Entrance on +Z Front!
	var wall_h := 4.4
	# Rear wall (-Z) & Side walls (-X, +X)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h * 0.5, -5.0)), Vector3(11.6, wall_h, 0.45), 0.24)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(-5.7, wall_h * 0.5, 0.0)), Vector3(0.45, wall_h, 10.4), 0.24)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(5.7, wall_h * 0.5, 0.0)), Vector3(0.45, wall_h, 10.4), 0.24)
	# Front wall segments flanking the 3.6m open doorway (x = -5.7..-1.8 and +1.8..+5.7) + header beam
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(-3.75, wall_h * 0.5, 5.0)), Vector3(3.9, wall_h, 0.45), 0.24)
	b.add_box(plaster, Transform3D(Basis.IDENTITY, Vector3(3.75, wall_h * 0.5, 5.0)), Vector3(3.9, wall_h, 0.45), 0.24)
	b.add_box(wood_red, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.75, 5.0)), Vector3(3.8, 1.3, 0.48), 0.35)
	# Warm glowing front display windows flanking entrance
	var shop_mat := MaterialLibrary.get_euro_shopfront_material(1)
	for sx in [-3.75, 3.75]:
		b.add_quad_uv(
			shop_mat,
			Vector3(sx - 1.35, 0.85, 5.26), Vector3(sx + 1.35, 0.85, 5.26),
			Vector3(sx + 1.35, 2.95, 5.26), Vector3(sx - 1.35, 2.95, 5.26),
			Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)
		)

	# 3. Ceiling, Pitched Asian-European Roof, Front Canopy & Hanging Red Paper Lanterns!
	b.add_box(wood_dark, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h, 0.0)), Vector3(11.8, 0.28, 10.4), 0.30)
	b.add_hip_roof(slate, Transform3D(Basis.IDENTITY, Vector3(0.0, wall_h + 0.14, 0.0)), 12.2, 10.8, 3.4, 0.85)
	b.add_box(wood_red, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.45, 5.95)), Vector3(11.8, 0.24, 1.75), 0.35)
	for lx in [-4.4, -2.0, 2.0, 4.4]:
		b.add_cylinder(red_lantern, Transform3D(Basis.IDENTITY, Vector3(lx, 2.85, 6.45)), 0.24, 0.24, 0.48, 10, true)
		b.add_cylinder(gold_trim, Transform3D(Basis.IDENTITY, Vector3(lx, 3.12, 6.45)), 0.14, 0.14, 0.08, 8, true)

	# 4. Cozy Walkable Interior: Service Counter, Menu Board, Hanging Lanterns & Dining Tables!
	b.add_box(wood_dark, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.56, -2.4)), Vector3(5.6, 1.12, 1.05), 0.40)
	b.add_box(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.15, -2.4)), Vector3(5.8, 0.10, 1.22), 0.40)
	b.add_box(wood_red, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.55, -4.72)), Vector3(4.8, 1.35, 0.12), 0.40)
	for lx in [-2.6, 0.0, 2.6]:
		b.add_cylinder(warm_lantern, Transform3D(Basis.IDENTITY, Vector3(lx, 3.45, 0.5)), 0.22, 0.22, 0.42, 10, true)
	# 2 Cozy wooden dining tables on left & right of dining room
	for tx in [-3.6, 3.6]:
		b.add_box(wood_dark, Transform3D(Basis.IDENTITY, Vector3(tx, 0.78, 1.1)), Vector3(1.65, 0.08, 1.15), 0.45)
		b.add_box(wood_dark, Transform3D(Basis.IDENTITY, Vector3(tx, 0.39, 1.1)), Vector3(0.18, 0.78, 0.18), 0.45)
		b.add_cylinder(warm_lantern, Transform3D(Basis.IDENTITY, Vector3(tx, 0.90, 1.1)), 0.06, 0.06, 0.16, 6, true)

	b.commit_to_node(self, "SeoulLotusMesh", true, 300.0)

	# Illuminated Exterior Signboard + Interior Menu Sign
	var sign_ext := Label3D.new()
	sign_ext.text = "SEOUL LOTUS  ·  ASIAN KITCHEN"
	sign_ext.font_size = 76
	sign_ext.pixel_size = 0.0085
	sign_ext.modulate = Color(1.0, 0.86, 0.52)
	sign_ext.outline_size = 10
	sign_ext.outline_modulate = Color(0.28, 0.04, 0.04)
	sign_ext.position = Vector3(0.0, 4.02, 6.86)
	sign_ext.visibility_range_end = 180.0
	add_child(sign_ext)

	var menu_lbl := Label3D.new()
	menu_lbl.text = "RAMEN · BIBIMBAP · DUMPLINGS · BULGOGI"
	menu_lbl.font_size = 44
	menu_lbl.pixel_size = 0.0062
	menu_lbl.modulate = Color(1.0, 0.92, 0.74)
	menu_lbl.position = Vector3(0.0, 2.55, -4.62)
	menu_lbl.visibility_range_end = 45.0
	add_child(menu_lbl)

	# Warm cozy interior & entrance lighting
	var int_light := OmniLight3D.new()
	int_light.position = Vector3(0.0, 3.3, 0.2)
	int_light.light_color = Color(1.0, 0.78, 0.48)
	int_light.light_energy = 5.8
	int_light.omni_range = 14.0
	int_light.distance_fade_enabled = true
	int_light.distance_fade_begin = 75.0
	int_light.distance_fade_length = 25.0
	add_child(int_light)

	var ext_light := OmniLight3D.new()
	ext_light.position = Vector3(0.0, 3.4, 7.6)
	ext_light.light_color = Color(1.0, 0.62, 0.36)
	ext_light.light_energy = 4.5
	ext_light.omni_range = 16.0
	ext_light.distance_fade_enabled = true
	ext_light.distance_fade_begin = 85.0
	ext_light.distance_fade_length = 25.0
	add_child(ext_light)

	# Solid wall colliders (leaving the 3.6m front doorway completely OPEN to walk inside!)
	for cspec in [
		[Vector3(0.0, 2.2, -5.0), Vector3(11.6, 4.4, 0.5)],
		[Vector3(-5.7, 2.2, 0.0), Vector3(0.5, 4.4, 10.4)],
		[Vector3(5.7, 2.2, 0.0), Vector3(0.5, 4.4, 10.4)],
		[Vector3(-3.75, 2.2, 5.0), Vector3(3.9, 4.4, 0.5)],
		[Vector3(3.75, 2.2, 5.0), Vector3(3.9, 4.4, 0.5)],
		[Vector3(0.0, 0.56, -2.4), Vector3(5.6, 1.12, 1.1)],
	]:
		var sb := StaticBody3D.new()
		sb.position = cspec[0]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = cspec[1]
		col.shape = bs
		sb.add_child(col)
		add_child(sb)

	# 5. Spawn Restaurant Owner NPC ("Soo-Jin", geriggtes VRM seoul_lady.glb) standing warmly behind/beside counter!
	_spawn_owner_npc()

	# 6. Spawn Parked Restaurant Delivery Car (Peugeot 106 Rallye) right outside on the front apron!
	_spawn_parked_peugeot()


func _spawn_owner_npc() -> void:
	owner_npc = Node3D.new()
	owner_npc.name = "SooJinOwnerNPC"
	# Standing right in front of the service counter welcoming visitors!
	owner_npc.position = Vector3(0.0, 0.16, -1.25)
	add_child(owner_npc)

	# Geriggtes VRM-Modell (Skelett J_Bip_*): Pose kommt aus der gemeinsamen VrmRig-Logik.
	var ps := load("res://assets/models/special/seoul_lady.glb") as PackedScene
	if ps:
		var inst := ps.instantiate() as Node3D
		owner_npc.add_child(inst)
		_owner_rig.setup(inst)
		# Hoehe normalisieren (wie bei den NPCs): Modell auf OWNER_HEIGHT skalieren, Fuesse auf den Boden.
		var box := _local_mesh_aabb(inst)
		if box.size.y > 0.01:
			var s := OWNER_HEIGHT / box.size.y
			inst.scale = Vector3.ONE * s
			inst.position = Vector3(0.0, -box.position.y * s, 0.0)

	var tag := Label3D.new()
	tag.text = "SOO-JIN (BESITZERIN)"
	tag.font_size = 38
	tag.pixel_size = 0.0052
	tag.modulate = Color(1.0, 0.88, 0.55)
	tag.outline_size = 6
	tag.outline_modulate = Color(0.08, 0.05, 0.04)
	tag.position = Vector3(0.0, 1.98, 0.0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.visibility_range_end = 24.0
	owner_npc.add_child(tag)


func _spawn_parked_peugeot() -> void:
	parked_peugeot = Node3D.new()
	parked_peugeot.name = "ParkedPeugeot106"
	# Parked neatly right outside the restaurant entrance facing forward onto Lindenallee!
	parked_peugeot.position = Vector3(5.2, 0.04, 7.6)
	parked_peugeot.rotation.y = -0.25
	add_child(parked_peugeot)

	# Build with the EXACT SAME CarVisualBuilder rig so parked & drivable Peugeot 106 look 100% identical!
	var vb := CarVisualBuilder.new()
	parked_peugeot.add_child(vb)
	vb.build_car("peugeot_106_rallye", {
		"paint": "arctic_pearl",
		"rim_color": "chrome_white",
		"spoiler": "none",
		"bodykit": "street_clean",
		"underglow": "off",
	}, false)
	vb.set_parked_mode(true)

	var tag := Label3D.new()
	tag.text = "LIEFERWAGEN · PEUGEOT 106"
	tag.font_size = 42
	tag.pixel_size = 0.0056
	tag.modulate = Color(0.35, 0.96, 1.0)
	tag.outline_size = 6
	tag.outline_modulate = Color(0.04, 0.06, 0.10)
	tag.position = Vector3(0.0, 1.72, 0.0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.visibility_range_end = 36.0
	parked_peugeot.add_child(tag)


func _process(delta: float) -> void:
	# Soo-Jin steht locker da: Idle-Pose (Atmung, leichtes Gewichtverlagern) per VrmRig.
	if _owner_rig.is_ready():
		_owner_phase += delta
		_owner_rig.update(VrmRig.POSE_IDLE, _owner_phase, delta)


## AABB aller Meshes relativ zum Modell-Root (funktioniert auch, wenn der Baum noch nicht aktiv ist).
func _local_mesh_aabb(root: Node3D) -> AABB:
	var total := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := mi.transform
		var p := mi.get_parent()
		while p != null and p != root:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b: AABB = xf * mi.mesh.get_aabb()
		if first:
			total = b
			first = false
		else:
			total = total.merge(b)
	return total


func get_owner_world_pos() -> Vector3:
	return owner_npc.global_position if owner_npc else global_position


func get_parked_peugeot_world_pos() -> Vector3:
	return parked_peugeot.global_position if parked_peugeot else (global_position + Vector3(0.0, 0.0, 7.5))


func set_parked_peugeot_visible(vis: bool) -> void:
	if parked_peugeot:
		parked_peugeot.visible = vis
