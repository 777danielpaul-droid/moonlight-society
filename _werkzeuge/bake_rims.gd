extends SceneTree
## Bereitet die Felgen-GLBs aus assets/models/cars_realistic/newcars/wheels/ fuer das Spiel auf:
## nur die Felge (ohne Reifen/Bremse), Achse = +X, Schauseite = +X, Aussenradius = 1.0,
## Mitte im Ursprung, auf ~BUDGET Dreiecke reduziert, ein Material-Slot (Spiel setzt Felgenfarbe).
## Ergebnis: res://assets/models/rims/<id>.res
##   godot --headless --path . -s _werkzeuge/bake_rims.gd

const DIR := "res://assets/models/cars_realistic/newcars/wheels/"
const OUT := "res://assets/models/rims/"
const BUDGET := 24000

# axle: "x" oder "z" (Achse im GLB), face: +1/-1 (Richtung der Schauseite entlang dieser Achse),
# keep: Mesh-Indizes (Reihenfolge wie in inspect_rims.gd), leer = alle
const RIMS := {
	"bmw_cscsl": {"file": "bmw_cscsl_rim.glb", "axle": "x", "face": 1, "keep": []},
	"two_tone": {"file": "two_tone_wheel__rim.glb", "axle": "x", "face": 1, "keep": []},
	"work_emotion": {"file": "wheels_-_work_emotion_inspired_rim.glb", "axle": "z", "face": 1, "keep": []},
	"vossen_vfs2": {"file": "vossen_vfs2.glb", "axle": "z", "face": 1, "keep": []},
	"lambo_forged": {"file": "free_lamborghini_wheel_-_sdc.glb", "axle": "z", "face": -1, "keep": [3, 5]},
}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var only := OS.get_environment("ONLY")
	for id in RIMS.keys():
		if only != "" and only != id:
			continue
		_bake(id, RIMS[id])
	quit()


func _axle_basis(axle: String, face: int) -> Basis:
	if axle == "x":
		return Basis(Vector3.UP, 0.0 if face > 0 else PI)
	# z -> +x: Drehung um Y mit +90 Grad bildet z auf x ab
	return Basis(Vector3.UP, PI * 0.5 if face > 0 else -PI * 0.5)


func _bake(id: String, cfg: Dictionary) -> void:
	var ps := load(DIR + str(cfg["file"])) as PackedScene
	if ps == null:
		print("FEHLER laden: ", id)
		return
	var model := ps.instantiate() as Node3D
	root.add_child(model)
	var keep: Array = cfg["keep"]
	var rot := _axle_basis(str(cfg["axle"]), int(cfg["face"]))
	var parts: Array = []
	var box := AABB()
	var first := true
	var i := 0
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if keep.is_empty() or keep.has(i):
			var xf := Transform3D(rot, Vector3.ZERO) * _rel(mi, model)
			parts.append([mi, xf])
			var bb: AABB = xf * mi.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
		i += 1
	var radius := maxf(box.size.y, box.size.z) * 0.5
	var k := 1.0 / radius
	var center := box.get_center()
	var norm := Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -Vector3(center.x, center.y, center.z))
	# Y/Z-Mitte auf 0, X-Mitte auf 0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		var mi2: MeshInstance3D = p[0]
		var xf2: Transform3D = norm * (p[1] as Transform3D)
		for s in range(mi2.mesh.get_surface_count()):
			st.append_from(mi2.mesh, s, xf2)
	var arrays := st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms = arrays[Mesh.ARRAY_NORMAL]
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx == null or (idx as PackedInt32Array).is_empty():
		var seq := PackedInt32Array()
		seq.resize(verts.size())
		for j in range(verts.size()):
			seq[j] = j
		idx = seq
	var full_tris: int = (idx as PackedInt32Array).size() / 3
	var chosen: PackedInt32Array = idx
	var chosen_tris := full_tris
	if full_tris > BUDGET:
		var im := ImporterMesh.new()
		var a2: Array = []
		a2.resize(Mesh.ARRAY_MAX)
		a2[Mesh.ARRAY_VERTEX] = verts
		if norms != null:
			a2[Mesh.ARRAY_NORMAL] = norms
		a2[Mesh.ARRAY_INDEX] = idx
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a2)
		im.generate_lods(25.0, 60.0, [])
		var lods := im.get_surface_lod_count(0)
		var best := -1
		var sizes: Array[int] = []
		for l in range(lods):
			var sz := im.get_surface_lod_indices(0, l).size() / 3
			sizes.append(sz)
			if sz <= BUDGET and (best < 0 or sz > sizes[best]):
				best = l
		print(id, " LODs: ", sizes)
		if best < 0 and lods > 0:
			best = lods - 1
		if best >= 0:
			chosen = im.get_surface_lod_indices(0, best)
			chosen_tris = chosen.size() / 3
	# Vertices kompaktieren
	var remap := PackedInt32Array()
	remap.resize(verts.size())
	remap.fill(-1)
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var ni := PackedInt32Array()
	ni.resize(chosen.size())
	for j in range(chosen.size()):
		var o := chosen[j]
		var m := remap[o]
		if m < 0:
			m = nv.size()
			remap[o] = m
			nv.append(verts[o])
			if norms != null:
				nn.append((norms as PackedVector3Array)[o])
		ni[j] = m
	var out_arr: Array = []
	out_arr.resize(Mesh.ARRAY_MAX)
	out_arr[Mesh.ARRAY_VERTEX] = nv
	if norms != null:
		out_arr[Mesh.ARRAY_NORMAL] = nn
	out_arr[Mesh.ARRAY_INDEX] = ni
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arr)
	mesh.resource_name = id
	var path := OUT + id + ".res"
	var err := ResourceSaver.save(mesh, path)
	var bb2 := mesh.get_aabb()
	print("OK %s: %d -> %d Dreiecke, %d Vertices, AABB pos=%s size=%s (err=%d)" % [id, full_tris, chosen_tris, nv.size(), str(bb2.position.snapped(Vector3.ONE * 0.001)), str(bb2.size.snapped(Vector3.ONE * 0.001)), err])
	model.queue_free()


func _rel(node: Node3D, anc: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != anc:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
