class_name StatuePlacer
extends RefCounted
## Places the city_3d statue GLBs on roundabout traffic islands.
## Every statue gets a stone plinth, a deep-violet wash light and an emissive
## island ring (visible far beyond the point light's distance fade).

const VIOLET := Color(0.68, 0.14, 1.0)  # established deep-violet world accent

# Only the dragon is used for the roundabouts for now — individual statues
# will be assigned later. Hollow Knight stays exclusive to the Marktplatz.
const MODELS := ["dragon_with_pearl"]
const PATHS := {
	"dragon_with_pearl": "res://assets/models/city_3d/dragon_with_pearl.glb",
	"hollow_knight_statue_test": "res://assets/models/city_3d/hollow_knight_statue_test.glb",
}
const HEIGHTS := {
	"dragon_with_pearl": 9.0,
	"hollow_knight_statue_test": 7.5,
}

static var _scenes: Dictionary = {}
static var _index: int = 0
static var _placed: int = 0
static var _rings: int = 0


## Even distribution across all roundabouts, independent of the building order.
static func next_model() -> String:
	var id: String = str(MODELS[_index % MODELS.size()])
	_index += 1
	return id


static func place(parent: Node3D, model_id: String, local_pos: Vector3, yaw: float = 0.0, with_pedestal: bool = true) -> Node3D:
	_placed += 1
	var root := Node3D.new()
	root.name = "Statue_%s_%d" % [model_id, _placed]
	root.position = local_pos
	root.rotation.y = yaw
	parent.add_child(root)

	var target_h := float(HEIGHTS.get(model_id, 6.0))
	var base_y := 0.0
	# The dragon's visual base sits above its AABB bottom — sink it.
	var sink := 0.70 if model_id == "dragon_with_pearl" else 0.0

	# Ordinary statues stand on a stone plinth; the fountain statue brings its own basin.
	if with_pedestal:
		var pedestal := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.55
		cyl.bottom_radius = 1.85
		cyl.height = 1.2
		cyl.radial_segments = 12
		pedestal.mesh = cyl
		pedestal.position = Vector3(0.0, 0.6, 0.0)
		pedestal.material_override = MaterialLibrary.get_euro_stone_material(Color(0.40, 0.33, 0.52))
		pedestal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(pedestal)
		base_y = 1.2

	# GLB, normalized to target height with its feet at base_y.
	var collider_r := 1.6
	var ps := _scene_for(model_id)
	if ps:
		var inst := ps.instantiate() as Node3D
		if inst:
			root.add_child(inst)
			var box := _local_mesh_aabb(inst)
			if box.size.y > 0.001:
				var s := target_h / box.size.y
				inst.scale = Vector3.ONE * s
				inst.position = Vector3(0.0, base_y - box.position.y * s - sink, 0.0)
				collider_r = maxf(1.4, maxf(box.size.x, box.size.z) * s * 0.5)

	# Solid base so cars/NPCs do not drive through it.
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = collider_r
	shape.height = target_h + base_y
	col.shape = shape
	col.position = Vector3(0.0, (target_h + base_y) * 0.5, 0.0)
	body.add_child(col)
	root.add_child(body)

	# Deep-violet wash light on the statue.
	var light := OmniLight3D.new()
	light.name = "StatueVioletLight"
	light.position = Vector3(0.0, base_y + target_h * 0.72, 0.0)
	light.light_color = VIOLET
	light.light_energy = 5.8
	light.omni_range = 38.0
	light.omni_attenuation = 1.25
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 115.0
	light.distance_fade_length = 45.0
	root.add_child(light)

	return root


## Emissive ring around the island rim — the actual "visible from far away" cue.
static func add_island_ring(parent: Node3D, center: Vector3, radius: float) -> void:
	if radius < 2.0:
		return
	_rings += 1
	var ring := MeshInstance3D.new()
	ring.name = "IslandVioletRing_%d" % _rings
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.45
	torus.outer_radius = radius - 0.15
	torus.ring_segments = 6
	torus.rings = 48
	ring.mesh = torus
	ring.position = center + Vector3(0.0, 0.10, 0.0)
	ring.material_override = MaterialLibrary.get_neon_material(VIOLET, 3.2)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visibility_range_end = 700.0
	parent.add_child(ring)


## The Hollow Knight model IS the fountain: a stone pool with water, the
## statue rising from its centre (no separate pedestal, no old fountain bowls).
static func build_fountain_statue(parent: Node3D, center: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "MarktplatzHollowKnightFountain"
	root.position = center
	parent.add_child(root)

	var stone := MaterialLibrary.get_euro_stone_material(Color(0.72, 0.70, 0.66))
	var water := MaterialLibrary.get_fountain_water_material()
	var b := MeshBatcher.new()
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, 0.0)), 12.6, 12.4, 0.36, 24, true)
	b.add_cylinder(stone, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, 0.0)), 9.2, 8.9, 0.24, 24, true)
	b.add_cylinder(water, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.31, 0.0)), 8.6, 8.6, 0.20, 24, true)
	b.commit_to_node(root, "HollowKnightPool", true, 320.0)

	var statue := place(root, "hollow_knight_statue_test", Vector3(0.0, 0.36, 0.0), 0.0, false)
	statue.name = "HollowKnightFountainStatue"
	add_island_ring(parent, center, 12.1)
	return root


static func _scene_for(model_id: String) -> PackedScene:
	if _scenes.has(model_id):
		return _scenes[model_id] as PackedScene
	var path := str(PATHS.get(model_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	_scenes[model_id] = ps
	return ps


## Local-space AABB (same robust pattern as asian_restaurant.gd).
static func _local_mesh_aabb(root: Node3D) -> AABB:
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
