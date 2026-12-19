class_name PhysicalBoundaries
extends RefCounted
## Ersetzt die unsichtbaren Weltgrenzen durch sichtbare, physische Hindernisse:
## Stahl-Leitplanken, Betonschutzwaende und dichte Baumreihen mit Stamm-Kollision.
## Die Linien liegen exakt auf den alten Grenzkoordinaten - das Fahrverhalten
## bleibt also erhalten, aber alles, was den Wagen stoppt, ist jetzt sichtbar.

const RAIL_STEP := 12.0

# Nur die aeussere Nordgrenze der Altstadt (die alten Innen-Zaune/Leitplanken
# zwischen Altstadt, Landstrasse und Suedstadt wurden entfernt, da das neue
# Autobahnnetz die gesamte Spielwelt umschliesst).
const LINES: Array[Dictionary] = [
	{"a": Vector2(-360, -310), "b": Vector2(360, -310), "kind": "concrete"},
]


static func build(city: Node3D) -> void:
	var root := Node3D.new()
	root.name = "SichtbareWeltgrenzen"
	city.add_child(root)

	var body := StaticBody3D.new()
	body.name = "GrenzenKollision"
	root.add_child(body)
	var deco := MeshBatcher.new()

	var steel := MaterialLibrary.get_dark_steel_material()
	var concrete := MaterialLibrary.get_concrete_material(Color(0.62, 0.64, 0.68))
	var stripe := MaterialLibrary.get_reflective_stripe_material(Color(1.0, 0.84, 0.28))
	var bark := MaterialLibrary.get_bark_material()
	var foliage := MaterialLibrary.get_foliage_material(0)

	for line in LINES:
		var a: Vector2 = line["a"]
		var b: Vector2 = line["b"]
		var kind := str(line["kind"])
		var dir := b - a
		var len := dir.length()
		if len < 1.0:
			continue
		dir = dir.normalized()
		var yaw := atan2(dir.x, dir.y)
		var steps := int(ceil(len / RAIL_STEP))
		var prev := Vector3.ZERO
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var xz := a.lerp(b, t)
			if HighwayNetwork.near_network(xz, 6.0):
				prev = Vector3.ZERO
				continue
			var p := Vector3(xz.x, 0.0, xz.y)
			if kind == "trees":
				_tree(deco, body, p, bark, foliage)
			else:
				_barrier(deco, body, p, prev, yaw, kind, steel, concrete, stripe, prev != Vector3.ZERO)
			prev = p

	deco.commit_to_node(root, "GrenzDeko", false, 620.0)


static func _barrier(deco: MeshBatcher, body: StaticBody3D, p: Vector3, prev: Vector3, yaw: float, kind: String, steel: Material, concrete: Material, stripe: Material, has_prev: bool) -> void:
	if kind == "concrete":
		deco.add_box(concrete, Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0.0, 0.85, 0.0)), Vector3(0.75, 1.7, RAIL_STEP + 0.4))
		deco.add_box(stripe, Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0.0, 1.45, 0.0)), Vector3(0.78, 0.12, 2.4))
	else:
		deco.add_box(steel, Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0.0, 0.78, 0.0)), Vector3(0.12, 0.26, RAIL_STEP + 0.4))
		deco.add_box(stripe, Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0.0, 0.95, 0.0)), Vector3(0.16, 0.12, 0.24))
		deco.add_box(steel, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.40, 0.0)), Vector3(0.14, 0.8, 0.14))
	_add_collider(body, (p + prev) * 0.5 if has_prev else p, yaw, Vector3(0.85, 2.0, RAIL_STEP + 0.5))


static func _tree(deco: MeshBatcher, body: StaticBody3D, p: Vector3, bark: Material, foliage: Material) -> void:
	var h := 3.4
	deco.add_cylinder(bark, Transform3D(Basis.IDENTITY, p + Vector3(0.0, h * 0.5, 0.0)), 0.34, 0.26, h, 7, false)
	deco.add_cylinder(foliage, Transform3D(Basis.IDENTITY, p + Vector3(0.0, h + 2.0, 0.0)), 2.6, 0.2, 5.0, 8, false)
	var col := CollisionShape3D.new()
	var cap := CylinderShape3D.new()
	cap.radius = 0.42
	cap.height = 2.6
	col.shape = cap
	col.transform = Transform3D(Basis.IDENTITY, p + Vector3(0.0, 1.3, 0.0))
	body.add_child(col)


static func _add_collider(body: StaticBody3D, p: Vector3, yaw: float, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0.0, size.y * 0.5 - 0.2, 0.0))
	body.add_child(col)
