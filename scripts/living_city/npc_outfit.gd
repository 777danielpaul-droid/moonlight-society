class_name NPCOutfit
extends RefCounted
## Zieht statische Mannequin-Outfits (Manekina-GLBs, ohne Rig) auf eine VRM/VRoid-Figur an.
##
## Ablauf:
##  1) bake():   EINMALIG offline (Werkzeug _werkzeuge/bake_outfits.gd). Jeder Kleider-Vertex wird
##               anhand der naechsten VRM-Knochen mit Gewichten versehen und von der A-Pose des Mannequins
##               in die T-Pose des VRM-Rigs umgerechnet. Ergebnis: ein geskinntes ArrayMesh (.res).
##  2) attach(): zur Laufzeit. Blendet die Standardkleidung des VRM aus und haengt das gebackene Outfit
##               ans Skelett, sodass es Gehen/Armpendeln der VRM-Animation mitmacht.

const BAKED_DIR := "res://assets/models/npc/clothes/baked/"

## Knochen, an die gebunden wird. Die Reihenfolge ist der Bone-Index im gebackenen Mesh (nicht aendern,
## ohne die Outfits neu zu backen!).
const BONES: Array[String] = [
	"J_Bip_C_Hips", "J_Bip_C_Spine", "J_Bip_C_Chest", "J_Bip_C_UpperChest", "J_Bip_C_Neck", "J_Bip_C_Head",
	"J_Bip_L_Shoulder", "J_Bip_L_UpperArm", "J_Bip_L_LowerArm", "J_Bip_L_Hand",
	"J_Bip_R_Shoulder", "J_Bip_R_UpperArm", "J_Bip_R_LowerArm", "J_Bip_R_Hand",
	"J_Bip_L_UpperLeg", "J_Bip_L_LowerLeg", "J_Bip_L_Foot", "J_Bip_L_ToeBase",
	"J_Bip_R_UpperLeg", "J_Bip_R_LowerLeg", "J_Bip_R_Foot", "J_Bip_R_ToeBase",
]

## Segmentende je Knochen (Kind-Knochen). Leer = Endknochen, Segment wird verlaengert.
const CHILD := {
	"J_Bip_C_Hips": "J_Bip_C_Spine", "J_Bip_C_Spine": "J_Bip_C_Chest", "J_Bip_C_Chest": "J_Bip_C_UpperChest",
	"J_Bip_C_UpperChest": "J_Bip_C_Neck", "J_Bip_C_Neck": "J_Bip_C_Head", "J_Bip_C_Head": "",
	"J_Bip_L_Shoulder": "J_Bip_L_UpperArm", "J_Bip_L_UpperArm": "J_Bip_L_LowerArm",
	"J_Bip_L_LowerArm": "J_Bip_L_Hand", "J_Bip_L_Hand": "",
	"J_Bip_R_Shoulder": "J_Bip_R_UpperArm", "J_Bip_R_UpperArm": "J_Bip_R_LowerArm",
	"J_Bip_R_LowerArm": "J_Bip_R_Hand", "J_Bip_R_Hand": "",
	"J_Bip_L_UpperLeg": "J_Bip_L_LowerLeg", "J_Bip_L_LowerLeg": "J_Bip_L_Foot",
	"J_Bip_L_Foot": "J_Bip_L_ToeBase", "J_Bip_L_ToeBase": "",
	"J_Bip_R_UpperLeg": "J_Bip_R_LowerLeg", "J_Bip_R_LowerLeg": "J_Bip_R_Foot",
	"J_Bip_R_Foot": "J_Bip_R_ToeBase", "J_Bip_R_ToeBase": "",
}
## Fuer Endknochen: Elternknochen (Richtung) und Verlaengerung in Metern.
const TERMINAL := {
	"J_Bip_C_Head": ["J_Bip_C_Neck", 0.20],
	"J_Bip_L_Hand": ["J_Bip_L_LowerArm", 0.09], "J_Bip_R_Hand": ["J_Bip_R_LowerArm", 0.09],
	"J_Bip_L_ToeBase": ["J_Bip_L_Foot", 0.05], "J_Bip_R_ToeBase": ["J_Bip_R_Foot", 0.05],
}
## Teile des Outfits, die NICHT uebernommen werden (VRM behaelt seine eigenen Haare/Kopfzeug).
const SKIP_PREFIXES: Array[String] = ["Hair", "Headwear", "Earwear"]


static func _find_skeleton(root: Node) -> Skeleton3D:
	for n in root.find_children("*", "Skeleton3D", true, false):
		var sk := n as Skeleton3D
		if sk != null and sk.find_bone("J_Bip_C_Hips") >= 0:
			return sk
	return null


## Transform eines Knotens relativ zur Wurzel "root" (funktioniert auch ausserhalb des SceneTree).
static func _xf(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	var stop: Node = root.get_parent()
	while cur != null and cur != stop:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


static func _dist_seg(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.00000001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## A-Pose des VRM: Arme von der T-Pose um die Schulter nach unten schwenken (arm_deg = Winkel zur Senkrechten).
static func _apose(rest: Dictionary, arm_deg: float) -> Dictionary:
	var ap := rest.duplicate()
	for side in ["L", "R"]:
		var up := "J_Bip_%s_UpperArm" % side
		var lo := "J_Bip_%s_LowerArm" % side
		var hand := "J_Bip_%s_Hand" % side
		var pivot: Vector3 = (rest[up] as Transform3D).origin
		var dir: Vector3 = ((rest[lo] as Transform3D).origin - pivot).normalized()
		var sgn := 1.0 if dir.x >= 0.0 else -1.0
		var target := Vector3(sgn * sin(deg_to_rad(arm_deg)), -cos(deg_to_rad(arm_deg)), 0.0)
		var q := Quaternion(dir, target)
		for nm in [up, lo, hand]:
			var r: Transform3D = rest[nm]
			ap[nm] = Transform3D(Basis(q) * r.basis, pivot + q * (r.origin - pivot))
	return ap


## Liefert [[bone_index, weight], ...] (max. 3 Eintraege) fuer einen Punkt in A-Pose-Koordinaten.
static func _vertex_weights(p: Vector3, seg_a: Array[Vector3], seg_b: Array[Vector3], bone_side: Array[int], hips_y: float, skirt: bool, part_side: int) -> Array:
	# Seite des Vertex: explizit vom Teil (ShoeL/LegAccR ...) oder nach Vorzeichen von x (L-Knochen liegen bei +x).
	# Knochen der Gegenseite sind tabu, sonst werden weite Stiefel/Roecke zwischen beiden Beinen verschmiert.
	var vs := part_side
	if vs == 0:
		vs = 1 if p.x > 0.01 else (-1 if p.x < -0.01 else 0)
	var d1 := 1000000.0
	var d2 := 1000000.0
	var i1 := 0
	var i2 := 0
	for i in seg_a.size():
		if vs != 0 and bone_side[i] != 0 and bone_side[i] != vs:
			continue
		var d := _dist_seg(p, seg_a[i], seg_b[i])
		if d < d1:
			d2 = d1
			i2 = i1
			d1 = d
			i1 = i
		elif d < d2:
			d2 = d
			i2 = i
	var w1 := 1.0 / pow(d1 + 0.02, 4.0)
	var w2 := 1.0 / pow(d2 + 0.02, 4.0)
	var s := w1 + w2
	w1 /= s
	w2 /= s
	if skirt:
		# Roecke/Kleider: unterhalb der Taille starr an der Huefte (Beine laufen darunter durch).
		var y_hi := hips_y + 0.05
		var t := clampf((y_hi - p.y) / 0.10, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		if t > 0.0:
			return [[0, t], [i1, w1 * (1.0 - t)], [i2, w2 * (1.0 - t)]]
	return [[i1, w1], [i2, w2]]


## Seite eines Outfit-Teils anhand des Namens: +1 = links, -1 = rechts, 0 = beide/unbekannt.
static func _part_side(node_name: String) -> int:
	for pre in ["ShoeL", "LegAccL", "ArmAccL"]:
		if node_name.begins_with(pre):
			return 1
	for pre in ["ShoeR", "LegAccR", "ArmAccR"]:
		if node_name.begins_with(pre):
			return -1
	return 0


static func _skipped(node_name: String) -> bool:
	for pre in SKIP_PREFIXES:
		if node_name.begins_with(pre):
			return true
	return false


## Offline-Backen: Outfit-GLB auf das VRM-Skelett skinnen und als ArrayMesh speichern.
static func bake(vrm_root: Node3D, outfit_path: String, out_path: String, fit_scale: float, arm_deg: float) -> bool:
	var sk := _find_skeleton(vrm_root)
	if sk == null:
		push_error("NPCOutfit: kein VRM-Skelett gefunden")
		return false
	var rest := {}
	for nm in BONES:
		var bi := sk.find_bone(nm)
		if bi < 0:
			push_error("NPCOutfit: Knochen fehlt: " + nm)
			return false
		rest[nm] = sk.get_bone_global_rest(bi)
	var apose := _apose(rest, arm_deg)
	var retarget: Array[Transform3D] = []
	var seg_a: Array[Vector3] = []
	var seg_b: Array[Vector3] = []
	var bone_side: Array[int] = []
	for nm in BONES:
		bone_side.append(1 if nm.contains("_L_") else (-1 if nm.contains("_R_") else 0))
		retarget.append((rest[nm] as Transform3D) * (apose[nm] as Transform3D).affine_inverse())
		var a: Vector3 = (apose[nm] as Transform3D).origin
		var cn: String = CHILD[nm]
		var b: Vector3
		if cn != "":
			b = (apose[cn] as Transform3D).origin
		else:
			var tinfo: Array = TERMINAL[nm]
			var par: Vector3 = (apose[str(tinfo[0])] as Transform3D).origin
			b = a + (a - par).normalized() * float(tinfo[1])
		seg_a.append(a)
		seg_b.append(b)
	var hips_y: float = (apose["J_Bip_C_Hips"] as Transform3D).origin.y

	var src := load(outfit_path) as PackedScene
	if src == null:
		push_error("NPCOutfit: Outfit nicht ladbar: " + outfit_path)
		return false
	var root := src.instantiate() as Node3D
	var holder := Node3D.new()
	holder.add_child(root)

	var out := ArrayMesh.new()
	var parts := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or _skipped(str(mi.name)):
			continue
		var xf := _xf(mi, root)
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = PackedVector3Array()
			if arr[Mesh.ARRAY_NORMAL] != null:
				norms = arr[Mesh.ARRAY_NORMAL]
			var tans: PackedFloat32Array = PackedFloat32Array()
			if arr[Mesh.ARRAY_TANGENT] != null:
				tans = arr[Mesh.ARRAY_TANGENT]
			var mat := mi.mesh.surface_get_material(s)
			var mname := (mat.resource_name if mat else "").to_lower()
			var skirt := mname.contains("skirt") or mname.contains("dress")
			var part_side := _part_side(str(mi.name))

			var nv := verts.size()
			var new_v := PackedVector3Array()
			new_v.resize(nv)
			var new_n := PackedVector3Array()
			if norms.size() == nv:
				new_n.resize(nv)
			var new_t := PackedFloat32Array()
			if tans.size() == nv * 4:
				new_t.resize(nv * 4)
			var bones := PackedInt32Array()
			bones.resize(nv * 4)
			var weights := PackedFloat32Array()
			weights.resize(nv * 4)
			for i in nv:
				var p: Vector3 = (xf * verts[i]) * fit_scale
				var ws := _vertex_weights(p, seg_a, seg_b, bone_side, hips_y, skirt, part_side)
				var pos := Vector3.ZERO
				var nrm := Vector3.ZERO
				var tng := Vector3.ZERO
				var nsrc := Vector3.ZERO
				var tsrc := Vector3.ZERO
				if new_n.size() == nv:
					nsrc = (xf.basis * norms[i]).normalized()
				if new_t.size() == nv * 4:
					tsrc = xf.basis * Vector3(tans[i * 4], tans[i * 4 + 1], tans[i * 4 + 2])
				var slot := 0
				for e in ws:
					var bi: int = e[0]
					var w: float = e[1]
					var m: Transform3D = retarget[bi]
					pos += (m * p) * w
					nrm += (m.basis * nsrc) * w
					tng += (m.basis * tsrc) * w
					bones[i * 4 + slot] = bi
					weights[i * 4 + slot] = w
					slot += 1
				new_v[i] = pos
				if new_n.size() == nv:
					new_n[i] = nrm.normalized()
				if new_t.size() == nv * 4:
					var tn := tng.normalized()
					new_t[i * 4] = tn.x
					new_t[i * 4 + 1] = tn.y
					new_t[i * 4 + 2] = tn.z
					new_t[i * 4 + 3] = tans[i * 4 + 3]

			var oa := []
			oa.resize(Mesh.ARRAY_MAX)
			oa[Mesh.ARRAY_VERTEX] = new_v
			if new_n.size() == nv:
				oa[Mesh.ARRAY_NORMAL] = new_n
			if new_t.size() == nv * 4:
				oa[Mesh.ARRAY_TANGENT] = new_t
			if arr[Mesh.ARRAY_TEX_UV] != null:
				oa[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV]
			if arr[Mesh.ARRAY_TEX_UV2] != null:
				oa[Mesh.ARRAY_TEX_UV2] = arr[Mesh.ARRAY_TEX_UV2]
			if arr[Mesh.ARRAY_COLOR] != null:
				oa[Mesh.ARRAY_COLOR] = arr[Mesh.ARRAY_COLOR]
			if arr[Mesh.ARRAY_INDEX] != null:
				oa[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
			oa[Mesh.ARRAY_BONES] = bones
			oa[Mesh.ARRAY_WEIGHTS] = weights
			out.add_surface_from_arrays(mi.mesh.surface_get_primitive_type(s), oa)
			if mat != null:
				out.surface_set_material(out.get_surface_count() - 1, mat.duplicate())
			out.surface_set_name(out.get_surface_count() - 1, str(mi.name).substr(0, 20))
			parts += 1
			print("   Teil: ", mi.name, "  verts=", nv, "  skirt=", skirt)
	holder.free()
	if parts == 0:
		push_error("NPCOutfit: keine Teile gebacken: " + outfit_path)
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BAKED_DIR))
	var err := ResourceSaver.save(out, out_path)
	if err != OK:
		push_error("NPCOutfit: Speichern fehlgeschlagen (%d): %s" % [err, out_path])
		return false
	print("NPCOutfit: gebacken -> ", out_path, " (", parts, " Teile)")
	return true


## Blendet Oberteil/Hose/Schuhe des VRM aus (Haut, Haare, Gesicht und Schwanz bleiben).
static func hide_default_clothes(vrm_root: Node) -> void:
	var hide := StandardMaterial3D.new()
	hide.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	hide.alpha_scissor_threshold = 0.5
	hide.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	for n in vrm_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			var nm := m.resource_name if m else ""
			if nm.contains("Tops_") or nm.contains("Bottoms_") or nm.contains("Shoes_"):
				mi.set_surface_override_material(i, hide)


## Laufzeit: gebackenes Outfit "outfit_id" an das VRM-Skelett haengen. Gibt false zurueck, wenn es fehlt.
static func attach(vrm_root: Node, outfit_id: String) -> bool:
	var path := BAKED_DIR + outfit_id + ".res"
	if not ResourceLoader.exists(path):
		return false
	var mesh := load(path) as ArrayMesh
	var sk := _find_skeleton(vrm_root)
	if mesh == null or sk == null:
		return false
	var skin := Skin.new()
	for nm in BONES:
		var bi := sk.find_bone(nm)
		if bi < 0:
			return false
		skin.add_named_bind(nm, sk.get_bone_global_rest(bi).affine_inverse())
	hide_default_clothes(vrm_root)
	var mi := MeshInstance3D.new()
	mi.name = "Outfit_" + outfit_id
	mi.mesh = mesh
	mi.skin = skin
	mi.skeleton = NodePath("..")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	sk.add_child(mi)
	return true
