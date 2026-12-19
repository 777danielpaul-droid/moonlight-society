extends Node3D
## Rendert Testbilder der normalen NPCs nach _werkzeuge/_shot_*.png
## Aufruf: godot --path . --resolution 1600x700 res://_werkzeuge/npc_test.tscn
## Optionen per Umgebungsvariable: NPC_IDS="a,b,c"  CAM_Z=6.2  CAM_Y=1.15  CAM_X=0  FOV=38  YAW=0 (Grad, Figuren drehen)

const DEFAULT_IDS := "tarik_mechanic,lena_enthusiast,chloe_tourist,hanna_local,svenja_regular,nadia_architect,brenner_police"
var _frame := 0
var _actors: Array = []
var _cam: Camera3D


func _envf(key: String, def: float) -> float:
	var v := OS.get_environment(key)
	return float(v) if v != "" else def


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.5, 0.58)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.9, 0.95)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
	add_child(sun)
	_cam = Camera3D.new()
	_cam.position = Vector3(_envf("CAM_X", 0.0), _envf("CAM_Y", 1.15), _envf("CAM_Z", 6.2))
	_cam.fov = _envf("FOV", 38.0)
	add_child(_cam)
	var defs := {}
	for d in NPCDatabase.get_all_citizens():
		defs[str(d["id"])] = d
	var ids_s := OS.get_environment("NPC_IDS")
	if ids_s == "":
		ids_s = DEFAULT_IDS
	var ids := ids_s.split(",")
	var x := -0.6 * (ids.size() - 1)
	for id in ids:
		var a := LivingNPCActor.new()
		add_child(a)
		a.setup(defs[id], Vector3(x, 0.0, 0.0), false, "test")
		a.rotation_degrees.y = _envf("YAW", 0.0)
		_actors.append(a)
		if OS.get_environment("DEBUG_COLORS") != "":
			var cols := [Color.RED, Color.GREEN, Color.BLUE, Color.YELLOW, Color.MAGENTA, Color.CYAN, Color.ORANGE, Color.WHITE, Color.PURPLE]
			for mi in a.find_children("*", "MeshInstance3D", true, false):
				if str(mi.name) != "Body":
					continue
				for i in (mi as MeshInstance3D).mesh.get_surface_count():
					var nm := (mi as MeshInstance3D).mesh.surface_get_material(i).resource_name
					if nm.contains("Tops_") or nm.contains("Bottoms_") or nm.contains("Shoes_"):
						var m := StandardMaterial3D.new()
						m.albedo_color = cols[i % cols.size()]
						m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						(mi as MeshInstance3D).set_surface_override_material(i, m)
						print("surf ", i, " ", nm, " -> ", cols[i % cols.size()].to_html(false))
		x += 1.2


func _pose(ph: float) -> void:
	for a in _actors:
		var act := a as LivingNPCActor
		act._rig.update(VrmRig.POSE_WALK, ph / 6.5, 1.0)


func _process(_dt: float) -> void:
	_frame += 1
	if _frame == 6:
		_shot("stand")
	if _frame == 8:
		_pose(1.0)
	if _frame == 9 and OS.get_environment("DEBUG") != "":
		var act := _actors[0] as LivingNPCActor
		for sk in act._skels:
			for nm in ["J_Bip_L_UpperLeg", "J_Bip_L_LowerLeg", "J_Bip_L_Foot", "J_Bip_L_ToeBase", "J_Bip_R_Foot"]:
				var bi: int = sk.find_bone(nm)
				var r: Transform3D = sk.get_bone_global_rest(bi)
				var p: Transform3D = sk.get_bone_global_pose(bi)
				print("%s rest o=%s sc=%s | pose o=%s sc=%s rotdeg=%.1f" % [nm, r.origin.snapped(Vector3.ONE * 0.001), r.basis.get_scale().snapped(Vector3.ONE * 0.01), p.origin.snapped(Vector3.ONE * 0.001), p.basis.get_scale().snapped(Vector3.ONE * 0.01), rad_to_deg((p.basis.orthonormalized() * r.basis.orthonormalized().inverse()).get_rotation_quaternion().get_angle())])
	if _frame == 12:
		_shot("walkA")
	if _frame == 14:
		_pose(-1.0)
	if _frame == 18:
		_shot("walkB")
		get_tree().quit()


func _shot(tag: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://_werkzeuge/_shot_%s.png" % tag))
	print("shot ", tag)
