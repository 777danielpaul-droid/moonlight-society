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

# Geriggte Figuren (z. B. VRM/VRoid): Skelett wird per Code animiert (Gehen, Armpendeln).
var _rig := VrmRig.new()   # gemeinsame VRM-Pose-Logik (siehe vrm_rig.gd)

# Gespraech mit einem anderen NPC (z. B. Jace): laufen zum Stehplatz, Blick zum Partner, Gestik.
var chat_focus: Node3D = null
var _chat_stand: Vector3 = Vector3.ZERO
var _chat_left: float = 0.0
var _tag: Label3D

static var _model_cache: Dictionary = {}

var _model_base_y: float = 0.0
var _phase: float = 0.0
var _home_spot: Vector3 = Vector3.ZERO
var _wander_target: Vector3 = Vector3.ZERO
var _wander_timer: float = 3.0
var _is_indoors: bool = false

## Von GroupLife gesteuert (Gruppenverhalten): Position, Blickrichtung und Pose kommen von aussen,
## der Actor kuemmert sich nur noch um Darstellung (Skelett-Pose, Atmen, Namensschild).
var ctrl_active: bool = false
var ctrl_pose: StringName = VrmRig.POSE_IDLE

## Anreise / Abreise zu Fuss (gesteuert von NPCTransit): der Actor laeuft einen Pfad ab, statt zu (ver)schwinden.
signal walk_finished(mode: StringName)
var _walk_active: bool = false
var _walk_pts: PackedVector3Array = PackedVector3Array()
var _walk_i: int = 0
var _walk_speed: float = 1.8
var _walk_mode: StringName = &""
var _body_rid: RID
var _knock: NPCKnockdown   # Fahrzeug-Treffer: wegschleudern, hinfallen, aufstehen

## Haltung gegenueber dem Spieler (siehe GossipSystem): vom WorldDirector gesetzt, hier nur Darstellung.
var social_stage: String = "neutral"
var _social_avoids: bool = false
var _social_ignores: bool = false

## Emoji-Blase und Geste (siehe EmoteBubble / SocialBridge).
var _emote: EmoteBubble
var _emote_seq: int = 0
var _gesture_left: float = 0.0
var _gesture_face: Vector3 = Vector3.ZERO

## Sprechblase (Gerede, Reaktionen).
var _bubble: Label3D
var _bubble_text: String = ""
var _bubble_left: float = 0.0
var _bubble_delay: float = 0.0


func setup(def: Dictionary, spawn_pos: Vector3, indoors: bool, activity: String) -> void:
	add_to_group("living_npc_actors")
	npc_def = def
	npc_id = str(def["id"])
	current_activity = activity
	_is_indoors = indoors
	_home_spot = spawn_pos
	_wander_target = spawn_pos
	position = spawn_pos
	if str(def.get("wander_group", "")) != "":
		position += _group_offset()
	_phase = randf() * TAU
	_build_character_mesh()
	_build_collision_body()
	_refresh_tag()


func _build_collision_body() -> void:
	var body := AnimatableBody3D.new()
	body.name = "NPCCollision"
	body.sync_to_physics = false
	# Eigene NPC-Schicht: Autos (Maske 1) stossen nicht daran an, das Wegschleudern uebernimmt NPCKnockdown.
	body.collision_layer = NPCKnockdown.NPC_LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.76
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	body.add_child(col)
	add_child(body)
	_body_rid = body.get_rid()
	_knock = NPCKnockdown.new()
	add_child(_knock)
	_knock.setup(self)


## Laeuft der Actor gerade an/ab (zu Fuss oder im Auto), darf er nicht an den neuen Ort teleportiert werden.
func in_transit() -> bool:
	return _walk_active or ctrl_active or is_knocked()


func is_indoors() -> bool:
	return _is_indoors


## Laeuft den Pfad "pts" ab (Weltpunkte). Danach kommt walk_finished(mode); dann uebernimmt wieder das normale Verhalten.
func start_walk(pts: PackedVector3Array, speed: float, mode: StringName) -> void:
	if pts.is_empty():
		return
	_walk_pts = pts
	_walk_i = 0
	_walk_speed = speed
	_walk_mode = mode
	_walk_active = true


func stop_walk() -> void:
	_walk_active = false


## Ein Schritt auf dem Pfad. Gibt true zurueck, solange der Actor sich bewegt.
func _step_walk(dt: float) -> bool:
	if _walk_i >= _walk_pts.size():
		_walk_active = false
		walk_finished.emit(_walk_mode)
		return false
	var tgt := _walk_pts[_walk_i]
	var to := tgt - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 0.4:
		_walk_i += 1
		if _walk_i >= _walk_pts.size():
			_walk_active = false
			walk_finished.emit(_walk_mode)
			return false
		return true
	var dir := to / dist
	var np := global_position + dir * minf(dist, _walk_speed * dt)
	np.y = lerpf(global_position.y, _ground_y_at(np, global_position.y), 0.35)
	global_position = np
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-8.0 * dt))
	return true


func _ground_y_at(p: Vector3, fallback: float) -> float:
	var w := get_world_3d()
	if w == null:
		return fallback
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(p.x, fallback + 1.0, p.z),
		Vector3(p.x, fallback - 2.5, p.z)
	)
	var exclude: Array[RID] = []
	if _body_rid.is_valid():
		exclude.append(_body_rid)
	q.exclude = exclude
	var hit := w.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return fallback
	return float((hit["position"] as Vector3).y)


func set_schedule_target(new_pos: Vector3, indoors: bool, activity: String) -> void:
	_home_spot = new_pos
	_is_indoors = indoors
	current_activity = activity
	if in_transit():
		_wander_target = new_pos
		_refresh_tag()
		return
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
		if bool(npc_def.get("special", false)):
			# Besondere Figuren: eigene, gut sichtbare Kennzeichnung in Magenta/Gold.
			_tag.text = "◆ %s ◆\n%s%s" % [str(npc_def["role"]).to_upper(), str(npc_def["name"]), rel_str]
			_tag.modulate = Color(1.0, 0.62, 0.92)
			_tag.visibility_range_end = 45.0
		else:
			_tag.text = "%s · %s%s" % [str(npc_def["name"]), str(npc_def["role"]), rel_str]
			_tag.modulate = Color(0.92, 0.94, 1.0)
			var rank := GossipSystem.stage_rank(social_stage)
			if rank >= 3:
				_tag.modulate = Color(1.0, 0.45, 0.42)
			elif rank == 2:
				_tag.modulate = Color(1.0, 0.74, 0.52)


func update_actor(dt: float, player_pos: Vector3) -> void:
	_update_bubble(dt)
	if _knock != null and _knock.is_active():
		_knock.tick(dt)
		return
	if ctrl_active:
		_update_controlled(dt)
		return
	_phase += dt
	var dist_p := global_position.distance_to(player_pos)

	# Gentle local pacing / mingling when player isn't right in front talking to them
	var moving := false
	var talking := false
	var chatting := _chat_left > 0.0 and chat_focus != null and is_instance_valid(chat_focus)
	if _walk_active:
		moving = _step_walk(dt)
	elif chatting:
		_chat_left -= dt
		var to_c := _chat_stand - global_position
		to_c.y = 0.0
		if to_c.length() > 0.3:
			global_position += to_c.normalized() * minf(1.35 * dt, to_c.length())
			rotation.y = lerp_angle(rotation.y, atan2(to_c.x, to_c.z), 1.0 - exp(-6.0 * dt))
			moving = true
		else:
			var to_f := chat_focus.global_position - global_position
			to_f.y = 0.0
			if to_f.length_squared() > 0.04:
				rotation.y = lerp_angle(rotation.y, atan2(to_f.x, to_f.z), 1.0 - exp(-7.0 * dt))
			talking = true
	elif _social_avoids and dist_p < 7.5 and active_event_badge == "":
		# Haelt bewusst Abstand zum Spieler (bleibt aber im Umkreis seines Platzes).
		var away := global_position - player_pos
		away.y = 0.0
		if away.length_squared() < 0.01:
			away = Vector3.RIGHT
		away = away.normalized()
		if global_position.distance_to(_home_spot) < 16.0:
			global_position += away * 1.55 * dt
		rotation.y = lerp_angle(rotation.y, atan2(away.x, away.z), 1.0 - exp(-6.0 * dt))
		moving = true
	elif (dist_p > 4.2 or _social_ignores) and active_event_badge == "":
		_wander_timer -= dt
		if _wander_timer <= 0.0:
			_wander_timer = randf_range(3.5, 7.5)
			var rad := 1.1 if _is_indoors else float(npc_def.get("wander_radius", 2.6))
			var a := randf() * TAU
			_wander_target = _home_spot + Vector3(cos(a) * rad, 0.0, sin(a) * rad)
			var grp := str(npc_def.get("wander_group", ""))
			if grp != "":
				# Freundesgruppe: alle Mitglieder waehlen im selben 6-s-Fenster dasselbe Ziel (plus kleiner Versatz).
				var now := Time.get_ticks_msec() / 1000.0
				_wander_timer = 6.0 - fmod(now, 6.0) + 0.05
				var g := RandomNumberGenerator.new()
				g.seed = hash(grp + str(int(now / 6.0)))
				var ga := g.randf() * TAU
				var gr := (1.1 if _is_indoors else 6.0) * (0.45 + 0.55 * g.randf())
				_wander_target = _home_spot + Vector3(cos(ga) * gr, 0.0, sin(ga) * gr) + _group_offset()
		var to_w := _wander_target - global_position
		to_w.y = 0.0
		if to_w.length() > 0.25:
			var step_v := to_w.normalized() * minf(1.35 * dt, to_w.length())
			global_position += step_v
			var wyaw := atan2(to_w.x, to_w.z)
			rotation.y = lerp_angle(rotation.y, wyaw, 1.0 - exp(-6.0 * dt))
			moving = true
	elif dist_p < 9.5 and not _social_ignores:
		# Face player naturally & give a friendly wave if they have an active event/concern!
		var to_p := player_pos - global_position
		to_p.y = 0.0
		if to_p.length_squared() > 0.04:
			var pyaw := atan2(to_p.x, to_p.z)
			rotation.y = lerp_angle(rotation.y, pyaw, 1.0 - exp(-7.0 * dt))

	if _body_root:
		_body_root.position.y = _model_base_y + sin(_phase * 2.4) * 0.014
		# Starre 3D-Modelle (ohne Skelett): Atmen/Schwanken im Stand, Wippen und Vorlehnen beim Gehen.
		if _left_leg == null and not _rig.is_ready():
			var want_roll := sin(_phase * 0.8) * 0.012
			var want_pitch := 0.0
			if moving:
				want_roll = sin(_phase * 6.5) * 0.045
				want_pitch = 0.05
				_body_root.position.y += absf(sin(_phase * 6.5)) * 0.035
			_body_root.rotation.z = lerpf(_body_root.rotation.z, want_roll, 0.2)
			_body_root.rotation.x = lerpf(_body_root.rotation.x, want_pitch, 0.2)
	if _gesture_left > 0.0:
		_gesture_left -= dt
		if not moving:
			talking = true  # gestikuliert (POSE_TALK) und dreht sich dem Ziel zu
			var to_g := _gesture_face - global_position
			to_g.y = 0.0
			if to_g.length() > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(to_g.x, to_g.z), 1.0 - exp(-7.0 * dt))
	_vrm_update_pose(moving, talking, dt)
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


## Darstellung, solange GroupLife den NPC steuert (kein eigenes Wandern).
func _update_controlled(dt: float) -> void:
	_phase += dt
	var seated := ctrl_pose == VrmRig.POSE_DRIVE or ctrl_pose == VrmRig.POSE_SIT
	if _body_root:
		_body_root.position.y = _model_base_y + (0.0 if seated else sin(_phase * 2.4) * 0.014)
	if _rig.is_ready():
		_rig.update(ctrl_pose, _phase, dt)
	elif _left_leg != null:
		# Kisten-Figur (ohne Skelett): Gliedmassen nur beim Gehen schwingen lassen.
		var walking := ctrl_pose == VrmRig.POSE_WALK
		var sw := sin(_phase * 6.5) * 0.42 if walking else 0.0
		_left_leg.rotation.x = sw
		_right_leg.rotation.x = -sw
		_left_arm.rotation.x = -sw * 0.7
		_right_arm.rotation.x = sw * 0.7


## Kollisionskapsel an/aus (im Auto sitzende NPCs sollen nichts anstossen).
func set_body_enabled(on: bool) -> void:
	var body := get_node_or_null("NPCCollision") as CollisionObject3D
	if body == null:
		return
	body.collision_layer = NPCKnockdown.NPC_LAYER if on else 0
	body.collision_mask = 0


## Wurde vom Auto getroffen und fliegt / liegt / steht gerade auf (NPCKnockdown).
func is_knocked() -> bool:
	return _knock != null and _knock.is_active()


func get_body_root() -> Node3D:
	return _body_root


func get_model_base_y() -> float:
	return _model_base_y


## Pose des VRM-Skeletts setzen (fuer NPCKnockdown); ohne Skelett passiert nichts.
func update_rig_pose(pose: StringName, t: float, dt: float) -> void:
	if _rig.is_ready():
		_rig.update(pose, t, dt)


func is_body_enabled() -> bool:
	var body := get_node_or_null("NPCCollision") as CollisionObject3D
	return body != null and body.collision_layer != 0


## Haltung aus dem Geruechte-System uebernehmen (aendert Verhalten und Namensschild).
func set_social_stage(stage: String) -> void:
	if stage == social_stage:
		return
	social_stage = stage
	var rank := GossipSystem.stage_rank(stage)
	_social_avoids = rank == 2 or rank == 3   # meidet / ignoriert: geht auf Abstand
	_social_ignores = rank == 3               # schaut nicht mehr zum Spieler
	_refresh_tag()


## Kleine Emoji-Blase ueber dem Kopf ("beschimpft" oder winkt). delay = Verzoegerung in Sekunden.
## Die neueste Reaktion gewinnt: eine noch ausstehende, verzoegerte Blase verfaellt, sobald eine neuere kommt.
func emote(emoji: String, secs: float = 2.8, tint: Color = Color(1, 1, 1, 0.96), delay: float = 0.0) -> void:
	_emote_seq += 1
	if delay > 0.0:
		var mine := _emote_seq
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if is_instance_valid(self) and is_inside_tree() and mine == _emote_seq:
				_emote_now(emoji, secs, tint))
		return
	_emote_now(emoji, secs, tint)


func _emote_now(emoji: String, secs: float, tint: Color) -> void:
	if _emote == null:
		_emote = EmoteBubble.new()
		_emote.position = Vector3(0.0, 2.32, 0.0)
		add_child(_emote)
	_emote.pop(emoji, secs, tint)


## Dreht sich zu "face_pos" und gestikuliert "secs" Sekunden (Winken, Schimpfen, Reden).
func gesture(secs: float, face_pos: Vector3) -> void:
	_gesture_left = maxf(_gesture_left, secs)
	_gesture_face = face_pos


## Sprechblase ueber dem Kopf (z. B. Gerede, das der Spieler mithoert). delay = Verzoegerung in Sekunden.
func say(text: String, secs: float = 5.0, delay: float = 0.0) -> void:
	_bubble_text = text
	_bubble_left = secs
	_bubble_delay = delay
	if delay <= 0.0:
		_show_bubble()


func _show_bubble() -> void:
	if _bubble == null:
		_bubble = Label3D.new()
		_bubble.font_size = 30
		_bubble.pixel_size = 0.0042
		_bubble.outline_size = 8
		_bubble.outline_modulate = Color(0.03, 0.04, 0.08)
		_bubble.modulate = Color(1.0, 0.96, 0.82)
		_bubble.position = Vector3(0.0, 2.72, 0.0)
		_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bubble.width = 560.0
		_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bubble.visibility_range_end = 42.0
		add_child(_bubble)
	_bubble.text = _bubble_text
	_bubble.visible = true


func _update_bubble(dt: float) -> void:
	if _bubble_text == "":
		return
	if _bubble_delay > 0.0:
		_bubble_delay -= dt
		if _bubble_delay <= 0.0:
			_show_bubble()
		return
	_bubble_left -= dt
	if _bubble_left <= 0.0:
		_bubble_text = ""
		if _bubble:
			_bubble.visible = false


func set_tag_visible(on: bool) -> void:
	if _tag:
		_tag.visible = on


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
			_vrm_setup_skeletons(inst)
			if inst is Node3D:
				# Manche Modelle schauen nicht nach +Z: per "model_yaw" (Bogenmass) ausrichten.
				(inst as Node3D).rotation.y = float(npc_def.get("model_yaw", 0.0))
				var box := _world_aabb(inst as Node3D)
				if box.size.y > 0.01:
					var s := float(npc_def.get("model_height", 1.72)) / box.size.y
					var bottom := box.position.y - global_position.y
					_body_root.scale = Vector3(s, s, s)
					_model_base_y = -bottom * s
					_body_root.position.y = _model_base_y
			# Optionales Kleid/Outfit (gebackenes Manekina-Outfit) erst NACH der Hoehen-Normalisierung anziehen,
			# damit es die Skalierung nicht beeinflusst.
			var outfit_id := str(npc_def.get("outfit", ""))
			# Haar-/Hautfarbe (und bei Maennern Jacke/Hose) pro NPC, nur fuer die geteilten NPC-VRMs
			if str(npc_def.get("model_path", "")).contains("/npc/npc_"):
				NPCAppearance.apply(inst, npc_def, outfit_id == "")
			if outfit_id != "":
				NPCOutfit.attach(inst, outfit_id)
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
	# Fehlt die Datei (noch nicht kopiert/importiert), wird die einfache Figur als Platzhalter genutzt.
	if not ResourceLoader.exists(path):
		return null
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


## ---------------------------------------------------------------------------
##  GEMEINSAME VRM-LOGIK (Funktionen mit Praefix _vrm_): die eigentliche Arbeit macht VrmRig
##  (scripts/living_city/vrm_rig.gd) - dieselbe Klasse nutzt auch Jace. Hier nur die Anbindung.
## ---------------------------------------------------------------------------
func _vrm_setup_skeletons(root: Node) -> void:
	_rig.setup(root)


func _vrm_update_pose(moving: bool, talking: bool, dt: float) -> void:
	if not _rig.is_ready():
		return
	var pose := VrmRig.POSE_IDLE
	if moving:
		pose = VrmRig.POSE_WALK
	elif talking:
		pose = VrmRig.POSE_TALK
	_rig.update(pose, _phase, dt)


## Startet ein Gespraech: der NPC geht zu "stand_pos", schaut zu "focus" und gestikuliert "duration" Sekunden.
func start_chat(focus: Node3D, stand_pos: Vector3, duration: float) -> void:
	chat_focus = focus
	_chat_stand = stand_pos
	_chat_left = duration


func end_chat() -> void:
	_chat_left = 0.0
	chat_focus = null


## Kleiner persoenlicher Versatz, damit Gruppenmitglieder nebeneinander und nicht ineinander laufen.
func _group_offset() -> Vector3:
	var ang := float(absi(hash(npc_id)) % 628) / 100.0
	return Vector3(cos(ang), 0.0, sin(ang)) * 1.3
