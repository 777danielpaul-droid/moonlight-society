class_name WorldDirector
extends Node3D
## Dynamic Living City Orchestrator ("Need for Speed Heat x GTA Open World").
## - Simulates 24/7 Daily Life Schedules for all 14 recurring citizens (even off-screen!)
## - Distance-based 3D spawn/despawn (115m / 140m) for locked 55-60 FPS on Apple M4
## - Selects time-, weather-, location- & relationship-aware spontaneous city events
##   (Breakdowns, Spontaneous Races / Rival Rematches, Car Meets & Drift Shows,
##    Rare Parts Deals, NPC Disputes, Police Checks & Lost-Item Favors) with anti-repetition!
## - Generates natural context-aware dialogues reflecting time, weather, player car & memory!

signal toast_requested(msg: String, duration: float, color: Color)
signal sound_requested(freq: float, dur: float)
signal police_heat_requested(amount: int)

const SPAWN_DIST := 115.0
const DESPAWN_DIST := 142.0

var city_builder: CityBuilder
var env_controller: EnvironmentController
var player_car: CarController
var player_character: PlayerCharacter
var interaction_ui: NPCInteractionUI

var _citizens: Array[Dictionary] = [] # [{def, schedule, actor: LivingNPCActor, leaving: LivingNPCActor}]
## Anreise/Abreise: NPCs kommen angelaufen/angefahren und gehen/fahren weg, statt zu spawnen/despawnen.
var transit: NPCTransit
var _leaving: Array[LivingNPCActor] = []   # Actors, die gerade abreisen (nicht mehr in _citizens[].actor)
var _schedule_timer: float = 0.0
var _event_spawn_timer: float = 14.0
var _recent_events: Array[String] = []

## Society-Simulation (Autoload "Society"): bestimmt, was die NPCs gerade vorhaben.
## Fehlt sie, gilt wie bisher der klassische Tagesplan aus der NPCDatabase.
var society: SocietySim
## Uebersetzt Spielerhandlungen in Vorfaelle/Gerede und Haltung in sichtbares Verhalten (siehe SocialBridge).
var social: SocialBridge
## Gruppenverhalten der normalen NPCs (Maedels/Jungs: zusammen laufen, fahren, rumstehen, treffen).
var group_life: GroupLife

# Currently active world encounter waiting for player interaction
var active_encounter: Dictionary = {} # {type, title, npc_id, pos, accent, props_node, ttl}
var _encounter_props: Node3D

# Currently active accepted mini-mission (spontaneous sprint / favor delivery / drift show)
var active_mission: Dictionary = {} # {type, title, npc_id, target_pos, timer, target_drift, start_drift, reward_cash, reward_xp}
var _mission_beacon: Node3D


func build_living_city() -> void:
	_citizens.clear()
	if transit == null:
		transit = NPCTransit.new()
		transit.name = "NPCTransit"
		transit.city_builder = city_builder
		add_child(transit)
	var defs := NPCDatabase.get_all_citizens()
	society = get_node_or_null("/root/Society") as SocietySim
	if society:
		society.register_citizens(defs)
		if get_node_or_null("SimDebugOverlay") == null:
			var overlay := SimDebugOverlay.new()
			overlay.name = "SimDebugOverlay"
			add_child(overlay)
		if social == null or not is_instance_valid(social):
			social = SocialBridge.new()
			social.name = "SocialBridge"
			add_child(social)
			social.setup(self, society)
			social.toast_requested.connect(func(m: String, d: float, c: Color) -> void: toast_requested.emit(m, d, c))
	for idx in range(defs.size()):
		var def: Dictionary = defs[idx]
		var sched := _compute_schedule(def, idx)
		_citizens.append({
			"idx": idx,
			"def": def,
			"schedule": sched,
			"actor": null,
		})
	if group_life != null and is_instance_valid(group_life):
		group_life.queue_free()
	group_life = GroupLife.new()
	group_life.name = "GroupLife"
	group_life.director = self
	add_child(group_life)
	group_life.setup()


func force_refresh_schedules() -> void:
	var focus := _get_focus_pos()
	for entry in _citizens:
		var def: Dictionary = entry["def"]
		var idx: int = int(entry["idx"])
		if _group_controlled(str(def["id"])):
			continue
		var sched := _compute_schedule(def, idx)
		entry["schedule"] = sched
		var act: LivingNPCActor = entry["actor"]
		# Don't yank an NPC away while they are hosting an active nearby encounter!
		var is_event_host := (not active_encounter.is_empty()) and str(active_encounter.get("npc_id", "")) == str(def["id"])
		if act and is_instance_valid(act) and not is_event_host:
			var new_pos := sched["pos"] as Vector3
			# Ortswechsel in Sichtweite: weggehen/wegfahren statt wegzuteleportieren. Die Anreise zum neuen Ort
			# passiert, sobald der Abreisende weg ist (naechster Spawn in _sync_actor_spawns).
			if transit and not act.in_transit() and not bool(sched["indoors"]) \
					and act.global_position.distance_to(new_pos) > 18.0 \
					and act.global_position.distance_to(focus) < DESPAWN_DIST:
				if transit.begin_relocate(act, new_pos):
					pass   # laeuft hin; set_schedule_target unten setzt nur noch den neuen Heimatpunkt
				elif transit.begin_leave(act, focus):
					_start_leaving(entry, act)
					continue
			act.set_schedule_target(new_pos, bool(sched["indoors"]), str(sched["activity"]))
	_sync_actor_spawns(focus)


func _compute_schedule(def: Dictionary, idx: int) -> Dictionary:
	var h := env_controller.time_of_day if env_controller else 18.5
	var w := env_controller.current_weather if env_controller else "partly_cloudy"
	var venues: WalkableVenues = city_builder.walkable_venues if city_builder else null
	# Freundesgruppen (z. B. die Kinder) teilen sich denselben Stellplatz und gehen so gemeinsam.
	var slot := int(def.get("group_slot", idx))
	# Society-Simulation: NPCs entscheiden selbst. NPCs mit group_slot (Freundesgruppen) behalten vorerst den
	# gemeinsamen klassischen Plan, bis Gruppenverhalten in der Simulation selbst abgebildet ist (Phase 3).
	if society and not def.has("group_slot"):
		var intent := society.get_intent(str(def["id"]))
		if not intent.is_empty():
			return NPCDatabase.resolve_for_intent(intent, venues, slot)
	return NPCDatabase.resolve_schedule(def, h, GameState.current_weekday, w, venues, slot)


## Schaltet die Society-Simulation auf die aktuelle Spielzeit weiter (guenstig, wenn sich nichts geaendert hat).
func _tick_society() -> void:
	if society == null:
		return
	var h := env_controller.time_of_day if env_controller else 18.5
	var w := env_controller.current_weather if env_controller else "partly_cloudy"
	# Frame-Budget: ein Simulationsschritt wird auf ca. 40 Frames verteilt (mind. 8 Buerger pro Frame),
	# damit auch viele Buerger keinen Ruckler verursachen. Ergebnis ist identisch zur Sofort-Berechnung.
	society.mind_budget = maxi(8, ceili(float(society.minds.size()) / 40.0))
	society.advance(GameState.current_day, h, GameState.current_weekday, w)


## Alle gerade sichtbaren NPC-Actors: npc_id -> LivingNPCActor.
func get_spawned_actors() -> Dictionary:
	var out: Dictionary = {}
	for entry in _citizens:
		var act: LivingNPCActor = entry["actor"]
		if act != null and is_instance_valid(act):
			out[str(entry["def"]["id"])] = act
	return out


func get_actor(npc_id: String) -> LivingNPCActor:
	for entry in _citizens:
		if str(entry["def"]["id"]) == npc_id:
			var act: LivingNPCActor = entry["actor"]
			return act if (act != null and is_instance_valid(act)) else null
	return null


func get_focus_position() -> Vector3:
	return _get_focus_pos()


func _get_focus_pos() -> Vector3:
	if player_character and player_character.visible:
		return player_character.global_position
	if player_car:
		return player_car.global_position
	return Vector3.ZERO


func _process(delta: float) -> void:
	if _citizens.is_empty():
		return
	_tick_society()
	var focus := _get_focus_pos()
	if focus.y < -10.0: # inside underground garage
		return

	# 1. Background 24/7 Daily Schedule Tick (every 3.0s)
	_schedule_timer -= delta
	if _schedule_timer <= 0.0:
		_schedule_timer = 3.0
		force_refresh_schedules()

	# 2. Update active nearby 3D NPCs smoothly
	if transit:
		transit.focus = focus
	for entry in _citizens:
		var act: LivingNPCActor = entry["actor"]
		if act and is_instance_valid(act):
			act.update_actor(delta, focus)
	for i in range(_leaving.size() - 1, -1, -1):
		var la := _leaving[i]
		if la == null or not is_instance_valid(la):
			_leaving.remove_at(i)
			continue
		la.update_actor(delta, focus)
		if la.global_position.distance_to(focus) > DESPAWN_DIST + 20.0:
			if transit:
				transit.release(la)
			la.queue_free()
			_leaving.remove_at(i)

	# 3. Dynamic World Director Event Spawning & Expiration
	if active_mission.is_empty():
		if active_encounter.is_empty():
			_event_spawn_timer -= delta
			if _event_spawn_timer <= 0.0:
				_spawn_dynamic_event(focus)
		else:
			active_encounter["ttl"] = float(active_encounter["ttl"]) - delta
			if float(active_encounter["ttl"]) <= 0.0 and focus.distance_to(active_encounter["pos"] as Vector3) > 45.0:
				_clear_encounter()
				_event_spawn_timer = randf_range(20.0, 34.0)
	else:
		_update_active_mission(delta, focus)


func _sync_actor_spawns(focus: Vector3) -> void:
	for entry in _citizens:
		var def: Dictionary = entry["def"]
		var nid: String = str(def["id"])
		var is_host := (not active_encounter.is_empty()) and str(active_encounter.get("npc_id", "")) == nid
		if _group_controlled(nid) and not is_host:
			continue   # Spawn/Despawn macht GroupLife (alle Mitglieder gemeinsam)
		var target_pos: Vector3 = (active_encounter["pos"] as Vector3) if is_host else (entry["schedule"]["pos"] as Vector3)
		var dist := focus.distance_to(target_pos)
		var act: LivingNPCActor = entry["actor"]

		if act == null or not is_instance_valid(act):
			# Reist gerade noch ab (geht/faehrt weg): erst wenn er weg ist, kommt er wieder an.
			var lv: Variant = entry.get("leaving", null)
			if lv != null and is_instance_valid(lv):
				continue
			if (dist <= SPAWN_DIST and not _is_sleeping(entry)) or is_host:
				act = LivingNPCActor.new()
				act.name = "Citizen_" + nid
				add_child(act)
				var sch: Dictionary = entry["schedule"]
				act.setup(def, target_pos, bool(sch["indoors"]) and not is_host, str(sch["activity"]))
				if is_host:
					act.set_event_badge(str(active_encounter["title"]), active_encounter["accent"] as Color)
				elif transit and not bool(sch["indoors"]):
					# Kommt angelaufen / angefahren statt neben dem Spieler aufzupoppen.
					transit.begin_arrival(act, target_pos, focus)
				entry["actor"] = act
		elif not is_host:
			if dist > DESPAWN_DIST:
				# Weit weg und unsichtbar: sofort freigeben (inkl. geparktem Auto).
				if transit:
					transit.release(act)
				act.queue_free()
				entry["actor"] = null
			elif _is_sleeping(entry) and not act.in_transit():
				# Schlafen gehen: weggehen/wegfahren statt wegpoppen.
				if transit and transit.begin_leave(act, focus):
					_start_leaving(entry, act)
				else:
					if transit:
						transit.release(act)
					act.queue_free()
					entry["actor"] = null


## Wird dieser NPC gerade von GroupLife gefuehrt (Gruppenmitglied, nicht gerade Event-Gastgeber)?
func _group_controlled(npc_id: String) -> bool:
	if group_life == null or not is_instance_valid(group_life) or not group_life.owns(npc_id):
		return false
	return active_encounter.is_empty() or str(active_encounter.get("npc_id", "")) != npc_id


## Actor reist ab: er gehoert danach nicht mehr zum Spawn-Zustand des Buergers, wird aber weiter simuliert.
func _start_leaving(entry: Dictionary, act: LivingNPCActor) -> void:
	entry["leaving"] = act
	entry["actor"] = null
	_leaving.append(act)


## Schlafende NPCs sind "zu Hause" und nicht in der Stadt zu sehen.
func _is_sleeping(entry: Dictionary) -> bool:
	var sch: Dictionary = entry["schedule"]
	return bool(sch.get("hidden", false))


# ==============================================================================
# DYNAMIC EVENT SELECTION & SPAWNING (TIME, WEATHER, REGION & MEMORY AWARE!)
# ==============================================================================
func _spawn_dynamic_event(focus: Vector3) -> void:
	var h := env_controller.time_of_day if env_controller else 18.5
	var w := env_controller.current_weather if env_controller else "partly_cloudy"
	var is_night := (h >= 19.5 or h < 5.5)
	var is_afternoon_eve := (h >= 14.5 and h < 23.0)
	var in_suedstadt := focus.z > 900.0

	# Build weighted event pool fitting current time of day, weather & relationships!
	var pool: Array[String] = ["car_breakdown", "rare_dealer", "lost_item_favor", "npc_dispute", "police_check"]
	if is_night or h >= 17.5:
		pool.append("spontaneous_race")
		pool.append("spontaneous_race")
	if is_afternoon_eve and w != "storm":
		pool.append("car_meet")
		pool.append("car_meet")
	if w == "rain" or w == "storm":
		pool.append("car_breakdown")

	# Anti-repetition filter
	var filtered: Array[String] = []
	for t in pool:
		if not _recent_events.has(t):
			filtered.append(t)
	if filtered.is_empty():
		_recent_events.clear()
		filtered = pool

	var etype: String = filtered[randi() % filtered.size()]
	_recent_events.append(etype)
	if _recent_events.size() > 3:
		_recent_events.pop_front()

	# Choose best host NPC & scenic event location in the player's current district!
	var npc_id := "tarik_mechanic"
	var title := "AUTOPANNE"
	var accent := Color(1.0, 0.72, 0.24)
	var pos := Vector3(14.0, 0.04, 134.0) if not in_suedstadt else Vector3(-164.0, 0.04, 1612.0)

	match etype:
		"car_breakdown":
			npc_id = "tarik_mechanic" if randf() < 0.5 else "hanna_local"
			title = "AUTOPANNE · HILFE GESUCHT"
			accent = Color(1.0, 0.68, 0.20)
			pos = Vector3(-148.0, 0.04, 54.0) if not in_suedstadt else Vector3(166.0, 0.04, 1608.0)
		"spontaneous_race":
			var kenji_riv := int(NPCMemory.get_record("kenji_racer").get("rivalry", 0))
			npc_id = "kenji_racer" if randf() < 0.55 else "rico_drifter"
			title = "RIVALEN-REVANCHE!" if (npc_id == "kenji_racer" and kenji_riv >= 20) else "SPONTANES STRASSENRENNEN"
			accent = UITheme.COL_PINK
			pos = Vector3(122.0, 0.04, 128.0) if not in_suedstadt else Vector3(-24.0, 0.04, 1598.0)
		"car_meet":
			npc_id = "lena_enthusiast"
			title = "CAR MEET & DRIFT-SHOW"
			accent = UITheme.COL_VIOLET
			pos = Vector3(130.0, 0.04, 126.0) if not in_suedstadt else Vector3(26.0, 0.04, 1604.0)
		"rare_dealer":
			npc_id = "marco_dealer" if in_suedstadt else "viktor_trader"
			title = "SELTENES TUNING-ANGEBOT"
			accent = UITheme.COL_GREEN
			pos = Vector3(-124.0, 0.18, 92.0) if not in_suedstadt else Vector3(-144.0, 0.18, 1580.0)
		"npc_dispute":
			npc_id = "stefan_business"
			title = "STRASSENSTREIT · SCHLICHTEN"
			accent = Color(1.0, 0.45, 0.30)
			pos = Vector3(-22.0, 0.04, 24.0) if not in_suedstadt else Vector3(-28.0, 0.04, 1638.0)
		"police_check":
			npc_id = "brenner_police"
			title = "POLIZEIKONTROLLE"
			accent = Color(0.28, 0.66, 1.0)
			pos = Vector3(14.0, 0.04, 138.0) if not in_suedstadt else Vector3(-16.0, 0.04, 1252.0)
		"lost_item_favor":
			npc_id = "chloe_tourist" if randf() < 0.6 else "svenja_regular"
			title = "VERLORENER GEGENSTAND"
			accent = UITheme.COL_CYAN
			pos = Vector3(-18.0, 0.04, 18.0) if not in_suedstadt else Vector3(44.0, 0.18, 1580.0)

	# Wer den Spieler ablehnt, bittet ihn um keine Gefallen (Rivalen-Duelle und Polizeikontrollen bleiben moeglich).
	if etype != "spontaneous_race" and etype != "police_check" and NPCMemory.stance_rank(npc_id) >= 3:
		_event_spawn_timer = randf_range(8.0, 14.0)
		return

	_clear_encounter()
	active_encounter = {
		"type": etype,
		"title": title,
		"npc_id": npc_id,
		"pos": pos,
		"accent": accent,
		"ttl": 180.0,
	}
	_spawn_encounter_props(etype, pos, accent)

	# Position host NPC right at the event!
	for entry in _citizens:
		if str(entry["def"]["id"]) == npc_id:
			var act: LivingNPCActor = entry["actor"]
			if act == null or not is_instance_valid(act):
				act = LivingNPCActor.new()
				act.name = "Citizen_" + npc_id
				add_child(act)
				act.setup(entry["def"], pos, false, title)
				entry["actor"] = act
			else:
				act.set_schedule_target(pos, false, title)
			act.set_event_badge(title, accent)
			break

	toast_requested.emit("STADT-EVENT: %s — Siehe lila Marker auf der Minimap!" % title, 4.0, accent)


func _spawn_encounter_props(etype: String, pos: Vector3, accent: Color) -> void:
	_encounter_props = Node3D.new()
	_encounter_props.name = "EncounterProps"
	_encounter_props.position = pos
	add_child(_encounter_props)

	# Subtle tall translucent event locator pillar (vanishes up close so it never clutters the scene!)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 1.4
	cyl.height = 28.0
	cyl.radial_segments = 14
	beam.mesh = cyl
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(accent.r, accent.g, accent.b, 0.16)
	bm.emission_enabled = true
	bm.emission = accent
	bm.emission_energy_multiplier = 2.4
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	beam.material_override = bm
	beam.position = Vector3(0.0, 14.0, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_encounter_props.add_child(beam)

	# Event-specific atmospheric props (broken-down smoking car / Car Meet showcase cars / rival car!)
	if etype == "car_breakdown":
		var vb := CarVisualBuilder.new()
		_encounter_props.add_child(vb)
		vb.position = Vector3(2.8, 0.0, 0.5)
		vb.rotation.y = 0.35
		vb.build_car("peugeot_106_rallye", {"paint": "midnight_blue", "rim_color": "chrome_white", "spoiler": "none", "bodykit": "street_clean", "underglow": "off"}, false)
		vb.set_parked_mode(true)
		# Hazard warning triangles / cone
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04
		cm.bottom_radius = 0.24
		cm.height = 0.55
		cone.mesh = cm
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(1.0, 0.36, 0.05)
		cmat.emission_enabled = true
		cmat.emission = Color(1.0, 0.45, 0.08)
		cmat.emission_energy_multiplier = 2.2
		cone.material_override = cmat
		cone.position = Vector3(1.5, 0.28, -2.4)
		_encounter_props.add_child(cone)
	elif etype == "car_meet":
		for mspec in [["bmw_m4_redeyes", Vector3(4.5, 0.0, -2.0), -0.6, "cyber_pink", "neon_cyan"], ["ferrari_f8_lbwk", Vector3(-4.8, 0.0, -2.2), 0.55, "dark_purple_metallic", "toxic_green"]]:
			var vb := CarVisualBuilder.new()
			_encounter_props.add_child(vb)
			vb.position = mspec[1]
			vb.rotation.y = float(mspec[2])
			vb.build_car(str(mspec[0]), {"paint": str(mspec[3]), "rim_color": str(mspec[4]), "spoiler": "none", "bodykit": "street_clean", "underglow": "violet"}, false)
	elif etype == "spontaneous_race":
		var vb := CarVisualBuilder.new()
		_encounter_props.add_child(vb)
		vb.position = Vector3(3.4, 0.0, 0.0)
		vb.rotation.y = -0.25
		vb.build_car("bmw_m4_redeyes", {"paint": "blood_crimson", "rim_color": "gold", "spoiler": "none", "bodykit": "street_clean", "underglow": "hot_pink"}, false)


func _clear_encounter() -> void:
	if not active_encounter.is_empty():
		var nid := str(active_encounter.get("npc_id", ""))
		for entry in _citizens:
			if str(entry["def"]["id"]) == nid:
				var act: LivingNPCActor = entry["actor"]
				if act and is_instance_valid(act):
					act.set_event_badge("")
					var sch: Dictionary = entry["schedule"]
					act.set_schedule_target(sch["pos"] as Vector3, bool(sch["indoors"]), str(sch["activity"]))
	active_encounter.clear()
	if _encounter_props and is_instance_valid(_encounter_props):
		_encounter_props.queue_free()
		_encounter_props = null


# ==============================================================================
# PROXIMITY QUERY & CONTEXT-AWARE DYNAMIC CONVERSATION GENERATOR
# ==============================================================================
func get_nearest_interactable_npc(from_pos: Vector3, max_dist: float = 4.8) -> Dictionary:
	var best := {}
	var best_d := max_dist
	for entry in _citizens:
		var act: LivingNPCActor = entry["actor"]
		if act == null or not is_instance_valid(act) or act.ctrl_active or act.is_knocked():
			continue
		var d := from_pos.distance_to(act.global_position)
		if d < best_d:
			best_d = d
			best = {"entry": entry, "actor": act, "dist": d}
	return best


func get_active_event_marker() -> Dictionary:
	if not active_mission.is_empty():
		return {"pos": active_mission["target_pos"], "color": UITheme.COL_PINK, "label": str(active_mission["title"])}
	if not active_encounter.is_empty():
		return {"pos": active_encounter["pos"], "color": active_encounter["accent"], "label": str(active_encounter["title"])}
	return {}


func open_npc_conversation(npc_entry: Dictionary) -> void:
	if not interaction_ui:
		return
	var def: Dictionary = npc_entry["def"]
	var nid: String = str(def["id"])
	var act: LivingNPCActor = npc_entry["actor"]
	var rec := NPCMemory.get_record(nid)
	var rel := NPCMemory.get_relationship_label(nid)
	var met: int = int(rec.get("met", 0))
	var trust: int = int(rec.get("trust", 0))
	var riv: int = int(rec.get("rivalry", 0))
	var last_note: String = str(rec.get("last_note", ""))

	var h := env_controller.time_of_day if env_controller else 18.5
	var w := env_controller.current_weather if env_controller else "partly_cloudy"
	var car_name := str(GameState.get_current_car_catalog().get("name", "dein Wagen"))

	var greet := "Guten Morgen" if (h >= 5.0 and h < 11.5) else ("Hallo" if h < 17.5 else ("Schoenen Abend" if h < 22.0 else "Noch so spaet unterwegs?"))
	var weather_quip := ""
	if w == "storm":
		weather_quip = " Was fuer ein Unwetter draussen — Blitze ueberall!"
	elif w == "rain":
		weather_quip = " Bei dem Regen glaenzen die Strassen richtig heftig."
	elif w == "foggy":
		weather_quip = " Ganz schoen neblig heute Abend."
	elif w == "clear" and h >= 9.0 and h < 17.5:
		weather_quip = " Traumwetter fuer eine Ausfahrt!"

	var mem_line := ""
	if met > 0:
		if riv >= 25:
			mem_line = " Du schon wieder! Ich hab unser letztes Duell nicht vergessen (%s)." % (last_note if last_note != "" else "Revanche ist faellig")
		elif trust >= 25:
			mem_line = " Hey, mein Freund! Schoen dich wiederzusehen — %s." % (last_note if last_note != "" else "auf dich ist immer Verlass")
		else:
			mem_line = " Ah, wir kennen uns doch schon!"

	var car_quip := ""
	if GameState.selected_car_id == "e_scooter":
		car_quip = " Mit dem E-Scooter unterwegs? Praktisch in der Altstadt!"
	elif GameState.selected_car_id == "peugeot_106_rallye":
		car_quip = " Der gute alte Peugeot 106 vom Seoul Lotus — echte Legende, auch wenn er etwas schnauft."
	elif GameState.selected_car_id == "ferrari_f8_lbwk" or GameState.selected_car_id == "lamborghini_aventador":
		car_quip = " Krass — dein %s zieht hier alle Blicke auf sich!" % car_name

	var is_host := (not active_encounter.is_empty()) and str(active_encounter.get("npc_id", "")) == nid
	var accent: Color = active_encounter["accent"] if is_host else UITheme.COL_CYAN
	var body := ""
	var choices: Array[Dictionary] = []
	var role_talk := ""

	if is_host:
		var etype := str(active_encounter["type"])
		match etype:
			"car_breakdown":
				body = "%s!%s Mein Wagen ist mitten auf dem Weg liegengeblieben — Batterie platt und Kuehler dampft. Kannst du kurz mit Starthilfe und einem Check aushelfen? Ich zahle dir $1.800 fuer die Hilfe!" % [greet, mem_line]
				choices = [
					{"label": "Sofort helfen & Wagen wieder flottmachen (+$1.800, +Vertrauen)", "action": "help_breakdown", "color": UITheme.COL_GREEN, "payload": {"npc_id": nid}},
					{"label": "Tut mir leid, gerade keine Zeit", "action": "decline", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}},
				]
			"spontaneous_race":
				var wager := 3200 if riv >= 20 else 2400
				body = "%s!%s%s Lust auf ein spontanes Strassenrennen durch die Stadt — nur du gegen die Uhr bis zum Ziel-Beacon? Einsatz $%s! Zeig was in dir steckt!" % [greet, mem_line, car_quip, DrivingHUD._format_int(wager)]
				choices = [
					{"label": "Herausforderung annehmen! (Spontan-Sprint um +$%s)" % DrivingHUD._format_int(wager), "action": "start_spont_race", "color": UITheme.COL_PINK, "payload": {"npc_id": nid, "wager": wager}},
					{"label": "Heute lieber entspannt cruisen (Ablehnen)", "action": "decline", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}},
				]
			"car_meet":
				body = "%s!%s Wir haben gerade ein privates Car Meet gestartet — schau dir die Umbauten an!%s Wenn du Bock hast, zeig uns eine 40-Sekunden-Drift-Show (6.000+ Punkte) fuer $2.800 Preisgeld!" % [greet, mem_line, car_quip]
				choices = [
					{"label": "Drift-Show starten! (40s · 6.000+ Pkt = +$2.800)", "action": "start_drift_show", "color": UITheme.COL_VIOLET, "payload": {"npc_id": nid}},
					{"label": "Einfach bisschen ueber Autos quatschen (+Vertrauen)", "action": "friendly_chat", "color": UITheme.COL_CYAN, "payload": {"npc_id": nid}},
					{"label": "Bis spaeter!", "action": "close", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}},
				]
			"rare_dealer":
				var cost := 2600
				body = "%s!%s Ich habe heute ein seltenes Performance-Upgrade unter der Hand bekommen (Motor/Turbo-Feintuning fuer nur $%s — ueber 40%% unter Werkstattpreis). Interesse?" % [greet, mem_line, DrivingHUD._format_int(cost)]
				choices = [
					{"label": "Seltenes Tuning-Teil kaufen (-$%s -> +1 Performance-Stufe!)" % DrivingHUD._format_int(cost), "action": "buy_rare_part", "color": UITheme.COL_GREEN, "payload": {"npc_id": nid, "cost": cost}},
					{"label": "Nur nach Tipps & Neuigkeiten fragen", "action": "friendly_chat", "color": UITheme.COL_CYAN, "payload": {"npc_id": nid}},
					{"label": "Nein danke, naechstes Mal", "action": "close", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}},
				]
			"npc_dispute":
				body = "%s!%s Da nimmt mir dieser Typ die Vorfahrt und kratzt meine Stossstange an! Du hast das doch gesehen — kannst du kurz vermitteln, bevor das hier eskaliert?" % [greet, mem_line]
				choices = [
					{"label": "Ruhig vermitteln & beide beruhigen (+$1.200, +Vertrauen)", "action": "mediate_dispute", "color": UITheme.COL_GREEN, "payload": {"npc_id": nid}},
					{"label": "Lieber raushalten (Weitergehen)", "action": "close", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}},
				]
			"police_check":
				body = "%s! Allgemeine Verkehrskontrolle.%s Papiere und Zustand des Fahrzeugs bitte — alles in Ordnung bei Ihnen?" % [greet, mem_line]
				choices = [
					{"label": "Kooperativ bleiben & Papiere zeigen (+Vertrauen, +$400)", "action": "police_cooperate", "color": UITheme.COL_CYAN, "payload": {"npc_id": nid}},
					{"label": " aufs Gas treten & abhauen! (+1 Fahndungslevel!)", "action": "police_flee", "color": UITheme.COL_PINK, "payload": {"npc_id": nid}},
				]
			"lost_item_favor":
				body = "%s!%s Oh zum Glueck bist du da — ich habe meine Tasche mit wichtigen Unterlagen vergessen und muss dringend weiter. Koenntest du sie schnell rueberbringen? Ich gebe dir $1.600!" % [greet, mem_line]
				choices = [
					{"label": "Klar, ich bringe sie sofort hin! (+$1.600 & +Vertrauen)", "action": "start_favor_delivery", "color": UITheme.COL_GREEN, "payload": {"npc_id": nid}},
					{"label": "Schaffe ich leider gerade nicht", "action": "decline", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}},
				]
	else:
		# Natural everyday non-quest conversation reflecting role, schedule, weather, car & memory!
		role_talk = _role_everyday_line(str(def["role_id"]), str(npc_entry["schedule"]["place_label"]), trust, riv)
		body = "%s!%s%s%s %s" % [greet, mem_line, weather_quip, car_quip, role_talk]
		choices = [
			{"label": "Kurz unterhalten & Neuigkeiten aus der Stadt hoeren", "action": "friendly_chat", "color": UITheme.COL_CYAN, "payload": {"npc_id": nid}},
		]
		if str(def["role_id"]) == "mechanic":
			var disc := int(round(NPCMemory.get_mechanic_discount() * 100.0))
			choices.append({"label": "Nach Schnell-Check fuers Auto fragen (Rabatt: %d%%)" % disc, "action": "quick_tune_chat", "color": UITheme.COL_GREEN, "payload": {"npc_id": nid}})
		elif str(def["role_id"]) == "street_racer":
			choices.append({"label": "Spontanes Duell anbieten! (+$2.200 Einsatz)", "action": "start_spont_race", "color": UITheme.COL_PINK, "payload": {"npc_id": nid, "wager": 2200}})
		elif str(def["role_id"]) == "car_dealer" or str(def["role_id"]) == "parts_trader":
			choices.append({"label": "Nach Geheimtipp / Tuning-Angebot fragen ($2.600)", "action": "buy_rare_part", "color": UITheme.COL_GREEN, "payload": {"npc_id": nid, "cost": 2600}})
		choices.append({"label": "Freundlich gruessen / winken  [Q]", "action": "gesture_nice", "color": UITheme.COL_GREEN, "payload": {"npc_id": nid}})
		choices.append({"label": "Beschimpfen  [X]", "action": "gesture_insult", "color": UITheme.COL_PINK, "payload": {"npc_id": nid}})
		choices.append({"label": "Einschuechtern: 'Halt dich aus meinem Weg!' (riskant)", "action": "threaten_npc", "color": UITheme.COL_PINK, "payload": {"npc_id": nid}})
		choices.append({"label": "Angreifen  [H]", "action": "attack_npc", "color": UITheme.COL_PINK, "payload": {"npc_id": nid}})
		choices.append({"label": "Bis bald! (Verabschieden)", "action": "close", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}})

	# Haltung des NPCs: durch eigene Erlebnisse UND durch Gerede (Quelle wird im Gespraech genannt).
	var st := NPCMemory.social_stance(nid)
	var srank := 0 if st.is_empty() else int(st["rank"])
	if srank >= 1:
		var reason := ""
		var top: Dictionary = st["top"]
		if society != null and not top.is_empty():
			reason = society.gossip.reason_line(top, maxi(society.last_stamp, 0))
		if srank >= 3:
			body = _refusal_line(srank, reason)
			choices = [{"label": "Weggehen", "action": "close", "color": UITheme.COL_MUTED, "payload": {"npc_id": nid}}]
			if is_host:
				_clear_encounter()
				_event_spawn_timer = randf_range(18.0, 30.0)
		else:
			var curt := _curt_line(srank, reason)
			body = curt if not is_host else (curt + "\n\n" + body)
			if srank >= 2:
				choices = choices.filter(func(c: Dictionary) -> bool: return str(c["action"]) != "friendly_chat")

	interaction_ui.open_dialogue(
		str(def["name"]),
		str(def["role"]),
		rel,
		act.current_activity if act else str(npc_entry["schedule"]["activity"]),
		accent,
		body,
		choices
	)


## Knappe Antwort eines NPCs, der dem Spieler gegenueber reserviert (1) oder misstrauisch (2) ist.
func _curt_line(rank: int, reason: String) -> String:
	var opener := "Hm. Was willst du?" if rank <= 1 else "Ich hab gerade wenig Lust auf dich."
	return "%s %s" % [opener, reason] if reason != "" else opener


## Antwort eines NPCs, der den Spieler ablehnt (3) oder hasst (4). Verweigert jede Gefaelligkeit.
func _refusal_line(rank: int, reason: String) -> String:
	if rank >= 4:
		return "Verschwinde! %s Ich will dich hier nicht sehen." % reason
	return "Mit dir rede ich nicht. %s Such dir jemand anderen fuer Gefallen." % reason


func _role_everyday_line(role_id: String, place_lbl: String, trust: int, riv: int) -> String:
	match role_id:
		"mechanic":
			return "Ich bin gerade bei %s. Wenn dein Wagen mal qualmt, bring ihn vorbei — %s" % [place_lbl, "fuer Freunde mach ich faire Preise!" if trust >= 20 else "wir kriegen jedes Blech wieder gerade."]
		"car_dealer":
			return "Die neue Suedstadt boomt — die Glastuerme ziehen richtig finanzstarke Sammler an. Schau oefter in der Auto-Galerie vorbei!"
		"parts_trader":
			return "Psst... nachts rund um die Alte Muehle und am Skyline-Platz tauchen oft die besten Tuning-Deals auf."
		"street_racer":
			return "Der 220-Meter-Tunnel in der Suedstadt hat den geilsten Sound der ganzen Region! %s" % ("Naechstes Mal zieh ich dich ab." if riv >= 20 else "Man sieht sich auf dem Asphalt.")
		"car_enthusiast":
			return "Abends und am Wochenende treffen wir uns fuer Car Meets am Skyline-Platz oder an der Alten Muehle — jeder coole Umbau ist willkommen!"
		"police":
			return "Halten Sie sich im Kreisverkehr an die Vorfahrt — nachts haben wir den Tunnel und die Ringe besonders im Blick."
		"delivery":
			return "Soo-Jins Ramen laufen wie verrueckt! Mit dem Peugeot 106 kommt man zwar nicht in Rekordzeit an, aber der Charme zaehlt."
		"tourist":
			return "Diese Mischung aus der romantischen Altstadt und der riesigen modernen Glasturm-Suedstadt ueber die Landstrasse ist einfach magisch!"
		"business":
			return "Nach einem langen Tag in den Buerotuermen der Suedstadt gibt es nichts Besseres als einen Drink in der Skyline Bar."
		"walker":
			return "Ich schlendere abends gern durch %s. Kein Ziel, einfach frische Luft und Neonlicht — genau mein Tempo." % place_lbl
		_:
			return "Ich geniesse gerade die Zeit bei %s. Hier passiert jeden Tag etwas Neues in der Stadt!" % place_lbl


func handle_choice(action_id: String, payload: Dictionary) -> void:
	var nid: String = str(payload.get("npc_id", ""))
	match action_id:
		"help_breakdown":
			NPCMemory.record_interaction(nid, 24, 0, "car_breakdown", "half bei einer Autopanne", "helped")
			if social: social.player_helped(nid, "help", 0.8)
			GameState.add_reward(1800, 180)
			sound_requested.emit(980.0, 0.22)
			toast_requested.emit("AUTOPANNE BEHOBEN! +$1.800 | +180 XP | Beziehung verbessert!", 4.2, UITheme.COL_GREEN)
			_clear_encounter()
			_event_spawn_timer = randf_range(24.0, 38.0)
		"mediate_dispute":
			NPCMemory.record_interaction(nid, 18, 0, "npc_dispute", "schlichtete einen Strassenstreit", "helped")
			if social: social.player_helped(nid, "mediate", 0.7)
			GameState.add_reward(1200, 130)
			sound_requested.emit(880.0, 0.18)
			toast_requested.emit("STREIT GESCHLICHTET! +$1.200 | +130 XP | Respekt in der Stadt!", 4.0, UITheme.COL_GREEN)
			_clear_encounter()
			_event_spawn_timer = randf_range(24.0, 38.0)
		"police_cooperate":
			NPCMemory.record_interaction(nid, 14, 0, "police_check", "blieb freundlich bei der Kontrolle")
			GameState.add_reward(400, 60)
			sound_requested.emit(760.0, 0.14)
			toast_requested.emit("KONTROLLE BESTANDEN! Gute Weiterfahrt (+$400 | +60 XP)", 3.2, UITheme.COL_CYAN)
			_clear_encounter()
			_event_spawn_timer = randf_range(24.0, 38.0)
		"police_flee":
			NPCMemory.record_interaction(nid, -22, 20, "police_check", "floh vor der Kontrolle")
			police_heat_requested.emit(1)
			toast_requested.emit("FLUCHT VOR DER POLIZEI! Fahndungslevel erhoeht!", 3.5, UITheme.COL_PINK)
			_clear_encounter()
			_event_spawn_timer = randf_range(35.0, 50.0)
		"buy_rare_part":
			var cost := int(payload.get("cost", 2600))
			if GameState.money < cost:
				toast_requested.emit("Nicht genug Geld ($%s benoetigt)!" % DrivingHUD._format_int(cost), 2.8, UITheme.COL_PINK)
				return
			var cfg := GameState.get_current_car_config()
			var upgraded := ""
			for stat_k in ["engine_level", "turbo_level", "brakes_level", "tires_level"]:
				if int(cfg.get(stat_k, 1)) < 4:
					cfg[stat_k] = int(cfg.get(stat_k, 1)) + 1
					upgraded = stat_k.replace("_level", "").to_upper()
					break
			if upgraded == "":
				toast_requested.emit("Dein aktuelles Fahrzeug ist bereits voll ausgebaut!", 3.0, UITheme.COL_CYAN)
				return
			GameState.add_reward(-cost, 220)
			GameState.car_configs[GameState.selected_car_id] = cfg
			GameState.save_game()
			GameState.car_config_changed.emit()
			NPCMemory.record_interaction(nid, 16, 0, "rare_dealer", "kaufte seltenes Tuning-Teil", "deals")
			sound_requested.emit(1040.0, 0.24)
			toast_requested.emit("SELTENES TEIL INSTALLIERT: %s +1! (-$%s | +220 XP)" % [upgraded, DrivingHUD._format_int(cost)], 4.2, UITheme.COL_GREEN)
			if not active_encounter.is_empty() and str(active_encounter.get("npc_id", "")) == nid:
				_clear_encounter()
				_event_spawn_timer = randf_range(26.0, 42.0)
		"quick_tune_chat":
			NPCMemory.record_interaction(nid, 8, 0, "chat", "fachsimpelte ueber Motoren")
			if player_car and player_car.car_health < 100.0:
				player_car.repair_vehicle()
				toast_requested.emit("Tarik hat kurz druebergeschaut — Fahrzeug wieder bei 100%!", 3.4, UITheme.COL_GREEN)
			else:
				toast_requested.emit("Tarik: 'Dein Wagen schnurrt wie ein Kaetzchen — alles top!'", 3.0, UITheme.COL_CYAN)
		"start_spont_race":
			var wager := int(payload.get("wager", 2400))
			_start_spontaneous_mission("sprint", nid, "SPONTAN-SPRINT", wager, 320)
		"start_drift_show":
			_start_spontaneous_mission("drift", nid, "CAR MEET DRIFT-SHOW", 2800, 280)
		"start_favor_delivery":
			_start_spontaneous_mission("favor", nid, "GEGENSTAND UEBERBRINGEN", 1600, 170)
		"friendly_chat":
			var chat_rank := NPCMemory.stance_rank(nid)
			if chat_rank >= 2:
				toast_requested.emit("Er will sich nicht mit dir anfreunden.", 2.4, UITheme.COL_MUTED)
				return
			NPCMemory.record_interaction(nid, 10 if chat_rank <= 0 else 4, 0, "chat", "hatte ein nettes Gespraech")
			sound_requested.emit(720.0, 0.10)
			toast_requested.emit("Gutes Gespraech! Beziehung gestaerkt (+Vertrauen)." if chat_rank <= 0 else "Er taut nur langsam auf (+wenig Vertrauen).", 2.6, UITheme.COL_CYAN)
		"threaten_npc":
			if social: social.player_threatened(nid)
		"gesture_nice":
			if social: social.player_gesture("nice", nid)
		"gesture_insult":
			if social: social.player_gesture("insult", nid)
		"attack_npc":
			if social: social.player_attack(nid)
		"decline":
			NPCMemory.record_interaction(nid, -4, 0, "declined", "hatte gerade keine Zeit")
			_clear_encounter()
			_event_spawn_timer = randf_range(18.0, 30.0)
		_:
			if nid != "" and NPCMemory.stance_rank(nid) < 3:
				NPCMemory.record_interaction(nid, 2, 0, "greet", "")


func _start_spontaneous_mission(mtype: String, npc_id: String, title: String, cash: int, xp: int) -> void:
	var focus := _get_focus_pos()
	var in_suedstadt := focus.z > 900.0
	var tgt := Vector3(0.0, 0.1, 1620.0)
	var t_lim := 52.0
	if mtype == "sprint":
		tgt = Vector3(0.0, 0.1, 1935.0) if in_suedstadt else Vector3(-32.0, 0.1, -158.0)
		t_lim = 54.0
	elif mtype == "favor":
		tgt = Vector3(44.0, 0.1, 1590.0) if in_suedstadt else Vector3(0.0, 0.1, 22.0)
		t_lim = 65.0
	elif mtype == "drift":
		tgt = focus
		t_lim = 40.0

	_clear_encounter()
	active_mission = {
		"type": mtype,
		"title": title,
		"npc_id": npc_id,
		"target_pos": tgt,
		"timer": t_lim,
		"target_drift": 6000.0,
		"start_drift": player_car.total_session_drift if player_car else 0,
		"reward_cash": cash,
		"reward_xp": xp,
	}
	if mtype != "drift":
		_spawn_mission_beacon(tgt)
	sound_requested.emit(920.0, 0.18)
	if mtype == "drift":
		toast_requested.emit("DRIFT-SHOW GESTARTET! Sammle 6.000 Driftpunkte in 40s fuer +$%s!" % DrivingHUD._format_int(cash), 4.2, UITheme.COL_VIOLET)
	else:
		toast_requested.emit("%s GESTARTET! Erreiche den pinken Marker in %.0fs!" % [title, t_lim], 4.2, UITheme.COL_PINK)


func _spawn_mission_beacon(pos: Vector3) -> void:
	_clear_mission_beacon()
	_mission_beacon = Node3D.new()
	_mission_beacon.position = pos
	add_child(_mission_beacon)
	var bm := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 4.2
	cyl.height = 46.0
	bm.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.22, 0.62, 0.28)
	mat.emission_enabled = true
	mat.emission = UITheme.COL_PINK
	mat.emission_energy_multiplier = 3.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bm.material_override = mat
	bm.position = Vector3(0.0, 23.0, 0.0)
	_mission_beacon.add_child(bm)


func _clear_mission_beacon() -> void:
	if _mission_beacon and is_instance_valid(_mission_beacon):
		_mission_beacon.queue_free()
		_mission_beacon = null


func _update_active_mission(dt: float, focus: Vector3) -> void:
	active_mission["timer"] = float(active_mission["timer"]) - dt
	var mtype := str(active_mission["type"])
	var nid := str(active_mission["npc_id"])
	var cash := int(active_mission["reward_cash"])
	var xp := int(active_mission["reward_xp"])

	if mtype == "drift" and player_car:
		var gained := float(player_car.total_session_drift - int(active_mission["start_drift"])) + player_car.active_drift_points
		if gained >= float(active_mission["target_drift"]):
			GameState.add_reward(cash, xp)
			NPCMemory.record_interaction(nid, 22, 10, "drift_show", "rockte die Car-Meet Drift-Show", "races")
			sound_requested.emit(1080.0, 0.26)
			toast_requested.emit("DRIFT-SHOW GEWONNEN! +$%s | + %d XP!" % [DrivingHUD._format_int(cash), xp], 4.5, UITheme.COL_GREEN)
			active_mission.clear()
			_event_spawn_timer = randf_range(26.0, 42.0)
			return
	else:
		var dist := Vector2(focus.x - (active_mission["target_pos"] as Vector3).x, focus.z - (active_mission["target_pos"] as Vector3).z).length()
		if dist < 13.5:
			GameState.add_reward(cash, xp)
			if mtype == "sprint":
				NPCMemory.record_interaction(nid, 8, 24, "spontaneous_race", "besiegte dich im Spontanrennen", "player_wins")
			else:
				NPCMemory.record_interaction(nid, 24, 0, "lost_item_favor", "brachte den verlorenen Gegenstand zurueck", "helped")
				if social: social.player_helped(nid, "favor", 0.7)
			sound_requested.emit(1080.0, 0.26)
			toast_requested.emit("%s GESCHAFFT! +$%s | +%d XP!" % [str(active_mission["title"]), DrivingHUD._format_int(cash), xp], 4.5, UITheme.COL_GREEN)
			active_mission.clear()
			_clear_mission_beacon()
			_event_spawn_timer = randf_range(26.0, 42.0)
			return

	if float(active_mission["timer"]) <= 0.0:
		toast_requested.emit("%s abgelaufen — naechstes Mal klappt es!" % str(active_mission["title"]), 3.4, UITheme.COL_PINK)
		active_mission.clear()
		_clear_mission_beacon()
		_event_spawn_timer = randf_range(20.0, 32.0)
