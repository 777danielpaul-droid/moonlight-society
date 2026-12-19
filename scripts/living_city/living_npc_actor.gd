class_name LivingNPCActor
extends Node3D
## Expressive lightweight 3D citizen actor for the Living City system.
## Spawned dynamically only when within activation distance (~115m) of the player,
## idles with natural breathing/waving gestures, walks smoothly around their current
## hangout area, faces the player when approached, and displays a crisp name/event badge!

var npc_id: String = ""
var npc_def: Dictionary = {}
var current_activity: String = ""
var active_event_badge: String = ""
var active_event_color: Color = Color(1.0, 0.85, 0.45)

var _body_root: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _head_pivot: Node3D
var _tag: Label3D

static var _model_cache: Dictionary = {}

var _model_base_y: float = 0.0
var _phase: float = 0.0
var _home_spot: Vector3 = Vector3.ZERO
var _wander_target: Vector3 = Vector3.ZERO
var _wander_timer: float = 3.0
var _is_indoors: bool = false


func setup(def: Dictionary, spawn_pos: Vector3, indoors: bool, activity: String) -> void:
	npc_def = def
	npc_id = str(def["id"])
	current_activity = activity
	_is_indoors = indoors
	_home_spot = spawn_pos
	_wander_target = spawn_pos
	position = spawn_pos
	_phase = randf() * TAU
	_build_character_mesh()
	_refresh_tag()


func set_schedule_target(new_pos: Vector3, indoors: bool, activity: String) -> void:
	_home_spot = new_pos
	_is_indoors = indoors
	current_activity = activity
	if global_position.distance_to(new_pos) > 18.0:
		global_position = new_pos
		_wander_target = new_pos
	else:
		_wander_target = new_pos
	_refresh_tag()


func set_event_badge(badge: String, col: Color = Color(1.0, 0.84, 0.36)) -> void:
	active_event_badge = badge
	active_event_color = col
	_refresh_tag()


func _refresh_tag() -> void:
	if not _tag:
		return
	var rel := NPCMemory.get_relationship_label(npc_id)
	var rel_str := (" · " + rel) if rel != "Fremder" else ""
	if active_event_badge != "":
		_tag.text = "★ %s\n%s (%s)%s  [E]" % [active_event_badge, str(npc_def["name"]), str(npc_def["role"]), rel_str]
		_tag.modulate = active_event_color
	else:
		_tag.text = "%s · %s%s" % [str(npc_def["name"]), str(npc_def["role"]), rel_str]
		_tag.modulate = Color(0.92, 0.94, 1.0)


func update_actor(dt: float, player_pos: Vector3) -> void:
	_phase += dt
	var dist_p := global_position.distance_to(player_pos)

	# Gentle local pacing / mingling when player isn't right in front talking to them
	var moving := false
	if dist_p > 4.2 and active_event_badge == "":
		_wander_timer -= dt
		if _wander_timer <= 0.0:
			_wander_timer = randf_range(3.5, 7.5)
			var rad := 1.1 if _is_indoors else float(npc_def.get("wander_radius", 2.6))
			var a := randf() * TAU
			_wander_target = _home_spot + Vector3(cos(a) * rad, 0.0, sin(a) * rad)
		var to_w := _wander_target - global_position
		to_w.y = 0.0
		if to_w.length() > 0.25:
			var step_v := to_w.normalized() * minf(1.35 * dt, to_w.length())
			global_position += step_v
			var wyaw := atan2(to_w.x, to_w.z)
			rotation.y = lerp_angle(rotation.y, wyaw, 1.0 - exp(-6.0 * dt))
			moving = true
	elif dist_p < 9.5:
		# Face player naturally & give a friendly wave if they have an active event/concern!
		var to_p := player_pos - global_position
		to_p.y = 0.0
		if to_p.length_squared() > 0.04:
			var pyaw := atan2(to_p.x, to_p.z)
			rotation.y = lerp_angle(rotation.y, pyaw, 1.0 - exp(-7.0 * dt))

	if _body_root:
		_body_root.position.y = _model_base_y + sin(_phase * 2.4) * 0.014
	if moving:
		var sw := sin(_phase * 6.5) * 0.42
		if _left_leg: _left_leg.rotation.x = sw
		if _right_leg: _right_leg.rotation.x = -sw
		if _left_arm: _left_arm.rotation.x = -sw * 0.7
		if _right_arm: _right_arm.rotation.x = sw * 0.7
	else:
		if _left_leg: _left_leg.rotation.x = lerpf(_left_leg.rotation.x, 0.0, 0.15)
		if _right_leg: _right_leg.rotation.x = lerpf(_right_leg.rotation.x, 0.0, 0.15)
		if _left_arm: _left_arm.rotation.x = lerpf(_left_arm.rotation.x, 0.0, 0.15)
		if _right_arm:
			if active_event_badge != "" and dist_p < 14.0:
				# Expressive friendly beckoning wave!
				_right_arm.rotation.x = -2.35
				_right_arm.rotation.z = -0.25 + sin(_phase * 7.5) * 0.28
			else:
				_right_arm.rotation.x = lerpf(_right_arm.rotation.x, 0.0, 0.15)
				_right_arm.rotation.z = lerpf(_right_arm.rotation.z, 0.0, 0.15)


func _build_character_mesh() -> void:
	_body_root = Node3D.new()
	add_child(_body_root)

	# Optionale echte 3D-Figur (z. B. Ivy) statt der simplen Kisten-Person.
	var model_path := str(npc_def.get("model_path", ""))
	if model_path != "":
		var ps: PackedScene = _load_model(model_path)
		if ps:
			var inst: Node = ps.instantiate()
			_body_root.add_child(inst)
			if inst is Node3D:
				var box := _world_aabb(inst as Node3D)
				if box.size.y > 0.01:
					var s := 1.72 / box.size.y
					var bottom := box.position.y - global_position.y
					_body_root.scale = Vector3(s, s, s)
					_model_base_y = -bottom * s
					_body_root.position.y = _model_base_y
			_build_tag()
			return

	var jacket := _mat(npc_def.get("jacket", Color(0.25, 0.35, 0.55)), 0.62)
	var pants := _mat(npc_def.get("pants", Color(0.14, 0.15, 0.19)), 0.78)
	var skin := _mat(npc_def.get("skin", Color(0.86, 0.70, 0.58)), 0.58)
	var hair := _mat(npc_def.get("hair", Color(0.14, 0.11, 0.09)), 0.72)
	var shoe := _mat(Color(0.10, 0.10, 0.12), 0.55)

	# Torso & Collar
	_add_box(_body_root, Vector3(0.42, 0.56, 0.23), Vector3(0.0, 1.12, 0.0), jacket)
	_add_box(_body_root, Vector3(0.40, 0.14, 0.22), Vector3(0.0, 0.80, 0.0), pants)

	# Head + Hair
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 1.46, 0.0)
	_body_root.add_child(_head_pivot)
	_add_box(_head_pivot, Vector3(0.24, 0.26, 0.24), Vector3(0.0, 0.11, 0.0), skin)
	_add_box(_head_pivot, Vector3(0.26, 0.11, 0.26), Vector3(0.0, 0.22, -0.01), hair)
	if str(npc_def.get("role_id", "")) == "police":
		# Crisp police cap brim
		_add_box(_head_pivot, Vector3(0.27, 0.06, 0.30), Vector3(0.0, 0.26, 0.04), jacket)

	# Articulated Arms & Legs
	_left_arm = Node3D.new()
	_left_arm.position = Vector3(-0.28, 1.36, 0.0)
	_body_root.add_child(_left_arm)
	_add_box(_left_arm, Vector3(0.12, 0.52, 0.13), Vector3(0.0, -0.22, 0.0), jacket)
	_add_box(_left_arm, Vector3(0.10, 0.12, 0.10), Vector3(0.0, -0.50, 0.0), skin)

	_right_arm = Node3D.new()
	_right_arm.position = Vector3(0.28, 1.36, 0.0)
	_body_root.add_child(_right_arm)
	_add_box(_right_arm, Vector3(0.12, 0.52, 0.13), Vector3(0.0, -0.22, 0.0), jacket)
	_add_box(_right_arm, Vector3(0.10, 0.12, 0.10), Vector3(0.0, -0.50, 0.0), skin)

	_left_leg = Node3D.new()
	_left_leg.position = Vector3(-0.11, 0.76, 0.0)
	_body_root.add_child(_left_leg)
	_add_box(_left_leg, Vector3(0.15, 0.68, 0.16), Vector3(0.0, -0.34, 0.0), pants)
	_add_box(_left_leg, Vector3(0.16, 0.10, 0.24), Vector3(0.0, -0.71, 0.04), shoe)

	_right_leg = Node3D.new()
	_right_leg.position = Vector3(0.11, 0.76, 0.0)
	_body_root.add_child(_right_leg)
	_add_box(_right_leg, Vector3(0.15, 0.68, 0.16), Vector3(0.0, -0.34, 0.0), pants)
	_add_box(_right_leg, Vector3(0.16, 0.10, 0.24), Vector3(0.0, -0.71, 0.04), shoe)

	_build_tag()


func _build_tag() -> void:
	_tag = Label3D.new()
	_tag.font_size = 34
	_tag.pixel_size = 0.0046
	_tag.outline_size = 6
	_tag.outline_modulate = Color(0.04, 0.05, 0.09)
	_tag.position = Vector3(0.0, 2.12, 0.0)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.visibility_range_end = 28.0
	add_child(_tag)
	_refresh_tag()


func _load_model(path: String) -> PackedScene:
	if _model_cache.has(path):
		return _model_cache[path]
	var ps := load(path) as PackedScene
	if ps:
		_model_cache[path] = ps
	return ps


## Welt-AABB des geladenen Modells (fuer exakte Hoehen-Normalisierung).
func _world_aabb(root: Node3D) -> AABB:
	var total := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		if first:
			total = b
			first = false
		else:
			total = total.merge(b)
	return total


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m
