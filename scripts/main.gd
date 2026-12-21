extends Node3D
## Main Root Orchestrator for Moonlight Society.
## Instantiates and connects the Forward+ neon environment, open-world city,
## Ferrari F8 Tributo Liberty Walk player vehicle, chase camera, rain, skidmarks,
## procedural audio, racing/AI manager, police pursuit manager, HUD, Garage, and Menus.

enum AppMode {
	START_MENU,
	DRIVING,
	ON_FOOT,
	PAUSED,
	GARAGE,
}

var mode: int = AppMode.START_MENU
var _resume_mode: int = AppMode.DRIVING
var _mounting_vehicle: bool = false

var env_controller: EnvironmentController
var city_builder: CityBuilder
var player_car: CarController
var player_character: PlayerCharacter
var chase_camera: ChaseCamera
var rain_system: RainSystem
var skidmark_manager: SkidmarkManager
var car_audio: CarAudio
var race_manager: RaceManager
var police_manager: PoliceManager
var traffic_manager: TrafficManager
var jade_driver: JadeDriver
var svj_girl_npc: Node3D # Special-NPC "Teal-Haired Girl" (faehrt den SVJ), siehe living_city/svj_girl_npc.gd
var jace_npc: Node3D # Special-NPC "Jace" (Rivale, faehrt den BMW M4 RedEyes), siehe living_city/jace_npc.gd
var delivery_manager: DeliveryManager
var dialogue_ui: DialogueUI
var sleep_ui: SleepUI
var npc_interaction_ui: NPCInteractionUI
var world_director: WorldDirector
var burglary_house: BurglaryHouse
var hud: DrivingHUD
var garage_ui: GarageUI
var menu_manager: MenuManager

var _saved_road_pos: Vector3 = Vector3(10.8, 0.72, 102.0)
var _saved_road_yaw: float = 0.24
var _gas_station_cooldown: float = 0.0
var _low_health_warn_cd: float = 0.0
var _parked_world_nodes: Dictionary = {} # car_id -> Node3D
var _parked_world_root: Node3D
var _garage_start_car_id: String = ""
var _was_inside_home: bool = false


func _ready() -> void:
	_build_world_and_systems()
	_connect_signals()
	_enter_start_menu()
	CarVisualBuilder.start_background_preload()


func _build_world_and_systems() -> void:
	env_controller = EnvironmentController.new()
	env_controller.name = "EnvironmentController"
	add_child(env_controller)

	# Licht-Budget: blendet weit entfernte Punkt-/Spotlichter automatisch aus (spart GPU-Zeit, siehe light_budget.gd).
	var light_budget := LightBudget.new()
	light_budget.name = "LightBudget"
	add_child(light_budget)

	# Grafik-Tuner: Aufloesung, TAA, SSAO-Qualitaet und Licht-Reichweite je Preset; in der Stufe AUTO regelt er nach.
	var graphics_tuner := GraphicsTuner.new()
	graphics_tuner.name = "GraphicsTuner"
	add_child(graphics_tuner)

	city_builder = CityBuilder.new()
	city_builder.name = "CityBuilder"
	add_child(city_builder)
	city_builder.build_city()

	# PROTOTYP: begehbares Haus mit echtem Glas, Bruechen und Beute.
	burglary_house = BurglaryHouse.new()
	burglary_house.name = "BurglaryHousePrototype"
	add_child(burglary_house)
	burglary_house.build(Vector3(48.0, 0.0, 96.0), -0.18)

	player_car = CarController.new()
	player_car.name = "PlayerCar"
	add_child(player_car)
	player_car.reset_to_pose(city_builder.player_default_spawn, 0.26)

	chase_camera = ChaseCamera.new()
	chase_camera.name = "ChaseCamera"
	chase_camera.target_car = player_car
	add_child(chase_camera)
	chase_camera.snap_to_target()
	TerrainRing.attach_camera(city_builder, chase_camera)

	player_character = PlayerCharacter.new()
	player_character.name = "PlayerCharacter"
	player_character.camera_ref = chase_camera
	add_child(player_character)

	# Jade (Fahrerin des Lamborghini Aventador SVJ): sitzt im Auto, sobald der SVJ gewaehlt ist.
	jade_driver = JadeDriver.new()
	jade_driver.name = "Jade"
	jade_driver.camera_ref = chase_camera
	jade_driver.car_ref = player_car
	add_child(jade_driver)
	jade_driver.spawn_beside_car(player_car)
	jade_driver.visible = false
	call_deferred("_sync_vehicle_characters")


	# Fahrer-/Rider-Modelle immer passend zum gewaehlten Fahrzeug halten.
	GameState.car_config_changed.connect(func() -> void: call_deferred("_sync_vehicle_characters"))

	rain_system = RainSystem.new()
	rain_system.name = "RainSystem"
	rain_system.follow_target = player_car
	add_child(rain_system)

	env_controller.city_builder = city_builder
	env_controller.rain_system = rain_system
	env_controller.set_time_of_day(env_controller.time_of_day, true)

	skidmark_manager = SkidmarkManager.new()
	skidmark_manager.name = "SkidmarkManager"
	skidmark_manager.target_car = player_car
	add_child(skidmark_manager)

	car_audio = CarAudio.new()
	car_audio.name = "CarAudio"
	car_audio.target_car = player_car
	car_audio.city_builder = city_builder
	add_child(car_audio)

	race_manager = RaceManager.new()
	race_manager.name = "RaceManager"
	race_manager.player_car = player_car
	race_manager.car_audio = car_audio
	add_child(race_manager)

	police_manager = PoliceManager.new()
	police_manager.name = "PoliceManager"
	police_manager.player_car = player_car
	police_manager.car_audio = car_audio
	add_child(police_manager)

	traffic_manager = TrafficManager.new()
	traffic_manager.name = "TrafficManager"
	traffic_manager.city_builder = city_builder
	traffic_manager.player_car = player_car
	traffic_manager.player_character = player_character
	traffic_manager.car_audio = car_audio
	add_child(traffic_manager)
	traffic_manager.build_traffic()

	# Special-NPC "Teal-Haired Girl": faehrt den SVJ durch die Stadt, haelt an Tankstellen /
	# Parkbuchten, steigt aus, haengt rum, isst Pommes und faehrt weiter.
	svj_girl_npc = load("res://scripts/living_city/svj_girl_npc.gd").new()
	svj_girl_npc.name = "SvjGirlNPC"
	svj_girl_npc.city_builder = city_builder
	svj_girl_npc.traffic_manager = traffic_manager
	svj_girl_npc.player_car = player_car
	add_child(svj_girl_npc)

	# Special-NPC "Jace" (unser Konkurrent): faehrt den BMW M4 RedEyes, steht an Treffpunkten und redet mit NPCs.
	jace_npc = load("res://scripts/living_city/jace_npc.gd").new()
	jace_npc.name = "JaceNPC"
	jace_npc.city_builder = city_builder
	jace_npc.traffic_manager = traffic_manager
	jace_npc.player_car = player_car
	add_child(jace_npc)

	delivery_manager = DeliveryManager.new()
	delivery_manager.name = "DeliveryManager"
	delivery_manager.player_car = player_car
	add_child(delivery_manager)

	_parked_world_root = Node3D.new()
	_parked_world_root.name = "ParkedWorldVehicles"
	add_child(_parked_world_root)
	_restore_saved_parked_vehicles()

	dialogue_ui = DialogueUI.new()
	dialogue_ui.name = "DialogueUI"
	add_child(dialogue_ui)

	sleep_ui = SleepUI.new()
	sleep_ui.name = "SleepUI"
	add_child(sleep_ui)

	npc_interaction_ui = NPCInteractionUI.new()
	npc_interaction_ui.name = "NPCInteractionUI"
	add_child(npc_interaction_ui)

	world_director = WorldDirector.new()
	world_director.name = "WorldDirector"
	world_director.city_builder = city_builder
	world_director.env_controller = env_controller
	world_director.player_car = player_car
	world_director.player_character = player_character
	world_director.interaction_ui = npc_interaction_ui
	add_child(world_director)
	world_director.build_living_city()

	hud = DrivingHUD.new()
	hud.name = "DrivingHUD"
	hud.player_car = player_car
	hud.player_character = player_character
	hud.city_builder = city_builder
	hud.race_manager = race_manager
	hud.police_manager = police_manager
	hud.traffic_manager = traffic_manager
	hud.delivery_manager = delivery_manager
	hud.env_controller = env_controller
	hud.world_director = world_director
	hud.parked_world_nodes = _parked_world_nodes
	add_child(hud)

	garage_ui = GarageUI.new()
	garage_ui.name = "GarageUI"
	add_child(garage_ui)

	menu_manager = MenuManager.new()
	menu_manager.name = "MenuManager"
	add_child(menu_manager)


func _connect_signals() -> void:
	# Car signals
	player_car.drift_banked.connect(func(pts: int):
		race_manager.on_player_drift_banked(pts)
		hud.show_toast("DRIFT GESICHERT: +%s PKT  (+$%d)" % [DrivingHUD._format_int(pts), int(pts / 8.0)], 2.2, UITheme.COL_PINK)
	)
	player_car.gear_shifted.connect(func(g: int):
		car_audio.on_gear_shifted(g)
	)
	player_car.nitro_refilled.connect(func():
		car_audio.play_ui_tone(840.0, 0.18)
	)
	player_car.engine_blown_event.connect(_on_engine_blown)
	player_car.damage_taken.connect(func(amount: float, new_health: float, _zone: String):
		car_audio.play_crash_impact(
			clampf(amount / 18.0, 0.35, 1.0),
			player_car.contact_duration
		)
		chase_camera.add_impact_shake(clampf(amount / 16.0, 0.25, 1.0))
		if new_health < 35.0 and _low_health_warn_cd <= 0.0:
			hud.show_toast("FAHRZEUG STARK BESCHAEDIGT (%.0f%%) — WERKSTATT AUFSUCHEN!" % new_health, 3.6, UITheme.COL_PINK)
			_low_health_warn_cd = 6.0
	)

	# Race signals
	race_manager.race_countdown_tick.connect(func(txt: String):
		hud.show_countdown(txt)
	)
	race_manager.race_finished.connect(func(res: Dictionary):
		if int(res.get("heat_gain", 0)) > 0:
			police_manager.add_heat(int(res["heat_gain"]))
		get_tree().paused = true
		mode = AppMode.PAUSED
		menu_manager.show_race_result(res)
	)
	race_manager.nearby_world_race_changed.connect(func(rdata: Dictionary):
		hud.show_world_race_prompt(rdata)
	)

	# Police signals
	police_manager.pursuit_escaped.connect(func(cash: int, xp: int):
		hud.show_toast("ENTKOMMEN! +$%s  |  +%d XP" % [DrivingHUD._format_int(cash), xp], 3.8, UITheme.COL_GREEN)
		car_audio.play_ui_tone(1040.0, 0.25)
	)
	police_manager.player_busted.connect(func(fine: int):
		hud.show_toast("VERHAFTET! Geldstrafe: -$%s" % DrivingHUD._format_int(fine), 4.0, UITheme.COL_PINK)
		player_car.reset_to_pose(city_builder.player_default_spawn, 0.26)
	)

	# Delivery & Restaurant Dialogue signals
	dialogue_ui.job_accepted.connect(func():
		GameState.accept_restaurant_job()
		car_audio.play_ui_tone(980.0, 0.22)
		hud.show_toast("SCHLUESSEL ERHALTEN! Peugeot 106 steht draussen bereit [F]!", 4.5, UITheme.COL_GREEN)
		delivery_manager.start_next_delivery()
		if mode == AppMode.ON_FOOT:
			player_character.controls_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	dialogue_ui.delivery_requested.connect(func():
		delivery_manager.start_next_delivery()
		car_audio.play_ui_tone(880.0, 0.16)
		if mode == AppMode.ON_FOOT:
			player_character.controls_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	dialogue_ui.dialogue_closed.connect(func():
		if mode == AppMode.ON_FOOT:
			player_character.controls_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)

	# Home Sleep & Time-Skip signals
	sleep_ui.sleep_midpoint_reached.connect(_on_home_sleep_midpoint)
	sleep_ui.sleep_finished.connect(func(hours: int):
		car_audio.play_ui_tone(880.0, 0.22)
		if mode == AppMode.ON_FOOT:
			player_character.controls_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var unit := "Stunde" if hours == 1 else "Stunden"
		hud.show_toast("Ausgeruht! %d %s vergangen — Es ist jetzt %s (%s · %s)" % [
			hours, unit,
			env_controller.get_formatted_clock(),
			env_controller.get_period_label(),
			env_controller.get_weather_label(),
		], 4.5, Color(1.0, 0.86, 0.48))
	)
	sleep_ui.sleep_cancelled.connect(func():
		if mode == AppMode.ON_FOOT:
			player_character.controls_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)

	# Living City World Director & Dynamic NPC Dialogue signals
	world_director.toast_requested.connect(func(msg: String, dur: float, col: Color):
		hud.show_toast(msg, dur, col)
	)
	world_director.sound_requested.connect(func(freq: float, dur: float):
		car_audio.play_ui_tone(freq, dur)
	)
	world_director.police_heat_requested.connect(func(amt: int):
		police_manager.add_heat(amt)
	)
	npc_interaction_ui.choice_selected.connect(func(act_id: String, payload: Dictionary):
		world_director.handle_choice(act_id, payload)
		if mode == AppMode.ON_FOOT:
			player_character.controls_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mode == AppMode.DRIVING:
			player_car.controls_enabled = true
	)
	npc_interaction_ui.closed.connect(func():
		if mode == AppMode.ON_FOOT:
			player_character.controls_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mode == AppMode.DRIVING:
			player_car.controls_enabled = true
	)
	delivery_manager.delivery_started.connect(func(tname: String, tlim: float):
		hud.show_toast("LIEFERAUFTRAG: %s (%.0fs) — Folge dem goldenen Marker!" % [tname, tlim], 4.2, Color(1.0, 0.82, 0.28))
	)
	delivery_manager.delivery_completed.connect(func(tname: String, cash: int, gained_xp: int):
		car_audio.play_ui_tone(1040.0, 0.24)
		hud.show_toast("GELIEFERT (%s)! +$%s  |  +%d XP" % [tname, DrivingHUD._format_int(cash), gained_xp], 4.2, UITheme.COL_GREEN)
	)
	delivery_manager.delivery_failed.connect(func(tname: String):
		hud.show_toast("Lieferung (%s) abgelaufen — sprich mit Soo-Jin fuer eine neue Tour!" % tname, 3.6, UITheme.COL_PINK)
	)

	# Atmosphere / Storm Thunder signal
	env_controller.thunder_triggered.connect(func(inten: float):
		car_audio.play_thunder(inten)
	)
	menu_manager.time_cycle_requested.connect(func():
		var tlbl := env_controller.cycle_time_preset()
		car_audio.play_ui_tone(720.0, 0.08)
		hud.show_toast("TAGESZEIT: %s" % tlbl, 2.2, Color(1.0, 0.78, 0.36))
	)
	menu_manager.weather_cycle_requested.connect(func():
		var wlbl := env_controller.cycle_weather()
		car_audio.play_ui_tone(640.0, 0.08)
		hud.show_toast("WETTER: %s" % wlbl, 2.2, UITheme.COL_CYAN)
	)

	# Garage & Menu signals
	garage_ui.exit_garage_requested.connect(_exit_garage)
	menu_manager.play_free_roam_requested.connect(_enter_driving)
	menu_manager.open_garage_requested.connect(_enter_garage)
	menu_manager.resume_requested.connect(_enter_driving)
	menu_manager.start_race_requested.connect(func(rid: String):
		_enter_driving()
		race_manager.start_race(rid)
	)
	menu_manager.cancel_race_requested.connect(func():
		race_manager.cancel_race()
		_enter_driving()
		hud.show_toast("Rennen abgebrochen.", 2.0, UITheme.COL_PINK)
	)
	menu_manager.reset_car_requested.connect(func():
		_enter_driving()
		_reset_player_car()
	)
	menu_manager.toggle_police_requested.connect(func():
		_enter_driving()
		police_manager.toggle_test_pursuit()
		hud.show_toast(
			"POLIZEI-VERFOLGUNG AKTIV!" if police_manager.pursuit_active else "Fahndung aufgehoben.",
			2.5,
			UITheme.COL_PINK if police_manager.pursuit_active else UITheme.COL_CYAN
		)
	)
	menu_manager.main_menu_requested.connect(_enter_start_menu)


func _enter_start_menu() -> void:
	get_tree().paused = false
	mode = AppMode.START_MENU
	_exit_on_foot_cleanup()
	race_manager.cancel_race()
	police_manager.clear_pursuit()
	garage_ui.close_garage()
	hud.set_hud_visible(false)
	menu_manager.show_start_screen()

	player_car.controls_enabled = false
	player_car.reset_to_pose(city_builder.player_default_spawn, 0.26)
	_sync_vehicle_characters()
	chase_camera.set_orbit_mode(true, 5.8, 1.55, 0.24)


func _enter_driving() -> void:
	get_tree().paused = false
	_exit_on_foot_cleanup()
	mode = AppMode.DRIVING
	garage_ui.close_garage()
	menu_manager.hide_all()
	hud.set_hud_visible(true)
	hud.set_on_foot_mode(false)
	police_manager.set_suspended(false)
	if traffic_manager:
		traffic_manager.set_suspended(false)
	if svj_girl_npc:
		svj_girl_npc.call("set_suspended", false)
	if jace_npc:
		jace_npc.call("set_suspended", false)

	if player_car.engine_blown:
		# Nie mit geplatztem Motor (0 RPM / nur Standgas) losfahren lassen.
		player_car.repair_engine()
	player_car.controls_enabled = not race_manager.in_countdown
	chase_camera.set_orbit_mode(false)
	_sync_parked_vehicles_visibility()
	if get_viewport():
		get_viewport().gui_release_focus()
	_sync_vehicle_characters()


## Beim Einsteigen auf den E-Scooter / in den SVJ sieht man, wie die Figur zum
## Fahrzeug geht und einsteigt. Bei allen anderen Fahrzeugen: direkt einsteigen.
func _enter_driving_animated() -> void:
	if _mounting_vehicle:
		return
	if GameState.selected_car_id == "e_scooter" and player_character:
		_mounting_vehicle = true
		player_car.controls_enabled = false
		await player_character.play_mount_scooter(player_car)
		_mounting_vehicle = false
	elif GameState.selected_car_id == "lamborghini_aventador" and jade_driver and jade_driver.visible and not jade_driver.is_driving():
		_mounting_vehicle = true
		player_car.controls_enabled = false
		await jade_driver.play_mount(player_car)
		_mounting_vehicle = false
	_enter_driving()


## Haelt die sichtbaren Fahrer passend zum gewaehlten Fahrzeug:
## Wise auf dem E-Scooter, Jade auf dem Fahrersitz des Aventador SVJ.
func _sync_vehicle_characters() -> void:
	if not player_car:
		return
	if player_character and mode != AppMode.ON_FOOT and not _mounting_vehicle:
		var on_scooter: bool = GameState.selected_car_id == "e_scooter"
		if on_scooter and not player_character.is_riding():
			player_character.attach_as_rider_instant(player_car)
		elif not on_scooter and player_character.is_riding():
			player_character.end_riding()

	if jade_driver:
		var svj_active: bool = GameState.selected_car_id == "lamborghini_aventador"
		jade_driver.visible = svj_active
		if svj_active:
			if mode == AppMode.ON_FOOT:
				# Aussteigen: Jade steht neben dem Auto (kein Herumlaufen).
				if jade_driver.is_driving() or jade_driver.is_mounting():
					jade_driver.dismount_to_car_side(player_car)
			elif not _mounting_vehicle and not jade_driver.is_driving() and not jade_driver.is_mounting():
				jade_driver.enter_car_instant(player_car)
		elif jade_driver.is_driving() or jade_driver.is_mounting():
			jade_driver.dismount_to_car_side(player_car)


func _restore_saved_parked_vehicles() -> void:
	for cid in GameState.parked_vehicles.keys():
		if cid == GameState.selected_car_id:
			continue
		var entry: Variant = GameState.parked_vehicles[cid]
		if typeof(entry) == TYPE_DICTIONARY and entry.has("pos"):
			var p: Array = entry["pos"]
			if p.size() >= 3:
				var wp := Vector3(float(p[0]), float(p[1]), float(p[2]))
				var yaw := float(entry.get("yaw", 0.0))
				_spawn_parked_world_node(str(cid), wp, yaw)
	_sync_parked_vehicles_visibility()


func _sync_parked_vehicles_visibility() -> void:
	# Ensure active car never also has a duplicate parked dummy, and hide starter restaurant Peugeot once claimed/parked!
	if _parked_world_nodes.has(GameState.selected_car_id):
		_remove_parked_vehicle(GameState.selected_car_id)
	if city_builder and city_builder.asian_restaurant:
		var peugeot_in_use := (GameState.selected_car_id == "peugeot_106_rallye") or _parked_world_nodes.has("peugeot_106_rallye")
		city_builder.asian_restaurant.set_parked_peugeot_visible(not peugeot_in_use)


func _sample_ground_y(world_pos: Vector3, fallback_y: float) -> float:
	if not is_inside_tree() or not get_world_3d():
		return fallback_y
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(world_pos.x, world_pos.y + 1.6, world_pos.z),
		Vector3(world_pos.x, world_pos.y - 3.5, world_pos.z)
	)
	var excl: Array[RID] = []
	if player_car:
		excl.append(player_car.get_rid())
	if player_character:
		excl.append(player_character.get_rid())
	q.exclude = excl
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return float((hit["position"] as Vector3).y)
	return fallback_y


func _park_vehicle_in_world(car_id: String, car_world_pos: Vector3, yaw: float) -> void:
	if car_id == "" or not GameState.CAR_CATALOG.has(car_id):
		return
	var ground_y := _sample_ground_y(car_world_pos, maxf(0.0, car_world_pos.y - 0.35))
	var parked_pos := Vector3(car_world_pos.x, ground_y, car_world_pos.z)
	_spawn_parked_world_node(car_id, parked_pos, yaw)
	GameState.parked_vehicles[car_id] = {
		"pos": [parked_pos.x, parked_pos.y, parked_pos.z],
		"yaw": yaw,
	}
	GameState.save_game()


func _spawn_parked_world_node(car_id: String, ground_pos: Vector3, yaw: float) -> void:
	if _parked_world_nodes.has(car_id):
		var old_n: Node3D = _parked_world_nodes[car_id]
		if is_instance_valid(old_n):
			old_n.queue_free()
		_parked_world_nodes.erase(car_id)

	var holder := Node3D.new()
	holder.name = "Parked_" + car_id
	holder.position = ground_pos
	holder.rotation.y = yaw
	_parked_world_root.add_child(holder)

	var vb := CarVisualBuilder.new()
	holder.add_child(vb)
	vb.build_car(car_id, GameState.get_car_config(car_id), false)
	vb.set_parked_mode(true)

	# Light static collider so the player can walk around the parked scooter/car naturally
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	if car_id == "e_scooter":
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.34
		cyl.height = 1.25
		col.shape = cyl
		col.position = Vector3(0.0, 0.62, 0.0)
	elif car_id == "peugeot_106_rallye":
		var bx := BoxShape3D.new()
		bx.size = Vector3(1.56, 1.24, 3.66)
		col.shape = bx
		col.position = Vector3(0.0, 0.64, 0.0)
	else:
		var bx := BoxShape3D.new()
		bx.size = Vector3(1.98, 1.18, 4.40)
		col.shape = bx
		col.position = Vector3(0.0, 0.60, 0.0)
	sb.add_child(col)
	holder.add_child(sb)

	var cat: Dictionary = GameState.CAR_CATALOG.get(car_id, {})
	var label_name: String = str(cat.get("name", car_id)).to_upper()
	var tag := Label3D.new()
	tag.text = "%s  [F]" % label_name
	tag.font_size = 36
	tag.pixel_size = 0.0046
	tag.modulate = Color(0.45, 0.98, 0.85) if car_id == "e_scooter" else Color(0.38, 0.92, 1.0)
	tag.outline_size = 6
	tag.outline_modulate = Color(0.04, 0.06, 0.10)
	tag.position = Vector3(0.0, 1.58 if car_id == "e_scooter" else 1.72, 0.0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.visibility_range_end = 22.0
	holder.add_child(tag)

	_parked_world_nodes[car_id] = holder


func _remove_parked_vehicle(car_id: String) -> void:
	if _parked_world_nodes.has(car_id):
		var old_n: Node3D = _parked_world_nodes[car_id]
		if is_instance_valid(old_n):
			old_n.queue_free()
		_parked_world_nodes.erase(car_id)
	if GameState.parked_vehicles.has(car_id):
		GameState.parked_vehicles.erase(car_id)
		GameState.save_game()


func _find_nearest_parked_world_vehicle(from_pos: Vector3, max_dist: float = 4.6) -> Dictionary:
	var best := {}
	var best_d := max_dist
	for cid in _parked_world_nodes.keys():
		var n: Node3D = _parked_world_nodes[cid]
		if not is_instance_valid(n):
			continue
		var d := from_pos.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = {"car_id": str(cid), "node": n, "dist": d}
	return best


func _exit_on_foot_cleanup() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_was_inside_home = false
	if sleep_ui and sleep_ui.is_open:
		sleep_ui.close_menu()
	if rain_system:
		rain_system.is_indoors = false
	if player_character:
		player_character.set_active(false)
	if chase_camera and chase_camera.on_foot_mode:
		chase_camera.set_on_foot_mode(false)
	if rain_system and player_car:
		rain_system.follow_target = player_car
	if car_audio:
		car_audio.on_foot_distance_attenuation = 1.0


func _enter_on_foot() -> void:
	if race_manager.race_active:
		hud.show_toast("Waehrend eines Rennens kann man nicht aussteigen!", 2.2, UITheme.COL_PINK)
		return
	if player_car.speed_kmh > 32.0:
		hud.show_toast("Erst abbremsen (< 32 km/h) zum Aussteigen!", 2.0, UITheme.COL_PINK)
		return
	mode = AppMode.ON_FOOT
	player_car.controls_enabled = false
	player_car.linear_velocity *= 0.12
	player_car.angular_velocity = Vector3.ZERO
	if jade_driver and (jade_driver.is_driving() or jade_driver.is_mounting()):
		jade_driver.dismount_to_car_side(player_car)
	player_character.spawn_beside_car(player_car)
	rain_system.follow_target = player_character
	chase_camera.set_on_foot_mode(true, player_character, player_car.global_rotation.y)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.set_inspect_banner(false)
	hud.set_on_foot_mode(true)
	car_audio.play_ui_tone(520.0, 0.09)
	hud.show_toast("ZU FUSS: Maus = Umsehen | [C] First-Person | W/A/S/D Laufen | [F] Einsteigen", 3.8, UITheme.COL_CYAN)


func _try_reenter_car() -> void:
	if _mounting_vehicle:
		return
	if player_car.engine_blown:
		hud.show_toast("MOTORSCHADEN! Wagen steht in der Werkstatt — Reparatur $100.000.", 3.5, UITheme.COL_PINK)
		return
	var char_pos := player_character.global_position
	var dist_active := char_pos.distance_to(player_car.global_position)

	# 1. Check nearby restaurant starter Peugeot 106 (if still parked outside Seoul Lotus)
	var dist_rest_peugeot := 999.0
	var p_pos := Vector3.ZERO
	if city_builder.asian_restaurant and city_builder.asian_restaurant.parked_peugeot and city_builder.asian_restaurant.parked_peugeot.visible:
		p_pos = city_builder.asian_restaurant.get_parked_peugeot_world_pos()
		dist_rest_peugeot = char_pos.distance_to(p_pos)

	# 2. Check any persistent parked world vehicles (e.g. your parked E-Scooter or Peugeot!)
	var near_parked := _find_nearest_parked_world_vehicle(char_pos, 4.8)
	var dist_parked: float = float(near_parked.get("dist", 999.0))

	# Choose the genuinely closest interactable vehicle!
	if dist_rest_peugeot <= 4.6 and dist_rest_peugeot <= dist_active and dist_rest_peugeot <= dist_parked:
		if GameState.peugeot_unlocked:
			# Park our previous vehicle (e.g. E-Scooter!) RIGHT where we left it!
			var prev_id := GameState.selected_car_id
			var prev_pos := player_car.global_position
			var prev_yaw := player_car.global_rotation.y
			var peugeot_yaw := city_builder.asian_restaurant.parked_peugeot.global_rotation.y
			city_builder.asian_restaurant.set_parked_peugeot_visible(false)
			if prev_id != "peugeot_106_rallye":
				_park_vehicle_in_world(prev_id, prev_pos, prev_yaw)
			GameState.selected_car_id = "peugeot_106_rallye"
			GameState.car_config_changed.emit()
			GameState.save_game()
			player_car.reset_to_pose(Vector3(p_pos.x, p_pos.y + 0.35, p_pos.z), peugeot_yaw)
			car_audio.play_ui_tone(760.0, 0.14)
			_enter_driving_animated()
			hud.show_toast("PEUGEOT 106 GESTARTET — Dein E-Scooter bleibt geparkt stehen!", 3.0, UITheme.COL_GREEN)
			return
		else:
			hud.show_toast("Dieser Peugeot 106 gehoert dem Seoul Lotus — sprich zuerst drinnen mit Soo-Jin [E]!", 3.2, UITheme.COL_PINK)
			return

	if not near_parked.is_empty() and dist_parked < dist_active:
		var target_id: String = str(near_parked["car_id"])
		var target_node: Node3D = near_parked["node"]
		var target_pos := target_node.global_position
		var target_yaw := target_node.global_rotation.y

		# Leave the currently active vehicle parked at its exact position!
		var prev_id := GameState.selected_car_id
		var prev_pos := player_car.global_position
		var prev_yaw := player_car.global_rotation.y
		_remove_parked_vehicle(target_id)
		if prev_id != target_id:
			_park_vehicle_in_world(prev_id, prev_pos, prev_yaw)

		GameState.selected_car_id = target_id
		GameState.car_config_changed.emit()
		GameState.save_game()
		player_car.reset_to_pose(Vector3(target_pos.x, target_pos.y + 0.35, target_pos.z), target_yaw)
		car_audio.play_ui_tone(720.0, 0.12)
		_enter_driving_animated()
		var tname := str(GameState.CAR_CATALOG.get(target_id, {}).get("name", target_id)).to_upper()
		hud.show_toast("UMGESTIEGEN AUF %s — Altes Fahrzeug bleibt stehen!" % tname, 2.8, UITheme.COL_GREEN)
		return

	if dist_active <= 5.4:
		car_audio.play_ui_tone(680.0, 0.10)
		_enter_driving_animated()
		hud.show_toast("EINGESTIEGEN — Bereit zur Fahrt!", 1.8, UITheme.COL_GREEN)
	else:
		hud.show_toast("Zu weit vom Fahrzeug entfernt (%.0fm) — gehe naeher heran!" % dist_active, 2.0, UITheme.COL_PINK)


func _on_engine_blown() -> void:
	race_manager.cancel_race()
	police_manager.set_suspended(true)
	# Der Wagen bleibt in der naechsten Werkstatt stehen.
	var ws := city_builder.get_nearest_workshop(player_car.global_position)
	var ws_pos := Vector3(23.0, 0.0, 108.0)
	if not ws.is_empty():
		ws_pos = ws["pos"] as Vector3
	player_car.reset_to_pose(ws_pos + Vector3(3.5, 0.72, 3.5), 0.35)
	player_car.controls_enabled = false

	# Spieler geht zu Fuss nach Hause.
	mode = AppMode.ON_FOOT
	player_character.set_active(true)
	var home_pos := Vector3(-9.5, 0.72, 108.0)
	var home_yaw := 0.0
	if city_builder.player_home:
		home_pos = city_builder.player_home.get_wake_world_pos()
		home_yaw = city_builder.player_home.get_door_outward_yaw()
	player_character.global_position = home_pos
	player_character.velocity = Vector3.ZERO
	rain_system.follow_target = player_character
	chase_camera.set_on_foot_mode(true, player_character, home_yaw)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.set_inspect_banner(false)
	hud.set_on_foot_mode(true)
	car_audio.play_crash_impact(1.0)
	hud.show_toast("MOTOR UEBERDREHT (>10.000 U/min)! ZU FUSS NACH HAUSE — DER WAGEN STEHT IN DER WERKSTATT (REPARATUR $100.000).", 7.0, UITheme.COL_PINK)


func _try_repair_at_workshop() -> bool:
	var ws := city_builder.get_nearest_workshop(player_car.global_position)
	if ws.is_empty() or float(ws["dist"]) > float(ws["radius"]):
		return false
	if mode == AppMode.ON_FOOT:
		var char_dist := player_character.global_position.distance_to(ws["pos"] as Vector3)
		if char_dist > 13.0:
			return false
	if player_car.engine_blown:
		if GameState.money < 100000:
			hud.show_toast("MOTOR-REPARATUR KOSTET $100.000 — du hast nicht genuegend Geld!", 3.5, UITheme.COL_PINK)
			return true
		GameState.add_reward(-100000, 0)
		player_car.repair_engine()
		var rws := city_builder.get_nearest_workshop(player_car.global_position)
		if not rws.is_empty():
			player_car.reset_to_pose((rws["pos"] as Vector3) + Vector3(3.5, 0.72, 3.5), 0.35)
		car_audio.play_repair_sound()
		hud.show_toast("MOTOR ERSETZT (-$100.000) — DEIN WAGEN IST WIEDER FAHRBEREIT!", 4.5, UITheme.COL_GREEN)
		return true
	if player_car.car_health >= 99.5:
		hud.show_toast("Fahrzeug ist bereits in perfektem Zustand (100%)!", 2.0, UITheme.COL_CYAN)
		return true
	var base_cost := player_car.get_repair_cost()
	var disc := NPCMemory.get_mechanic_discount()
	var discounted := int(round(float(base_cost) * (1.0 - disc)))
	var cost := mini(GameState.money, discounted)
	if cost > 0:
		GameState.add_reward(-cost, 0)
	player_car.repair_vehicle()
	car_audio.play_repair_sound()
	var disc_txt := (" (Tarik -%d%%)" % int(round(disc * 100.0))) if disc > 0.0 else ""
	var cost_txt := "-$%s%s" % [DrivingHUD._format_int(cost), disc_txt] if cost > 0 else "GRATIS"
	hud.show_toast("WERKSTATT: FAHRZEUG VOLLSTAENDIG REPARIERT (100%%)  %s" % cost_txt, 3.2, UITheme.COL_GREEN)
	return true


func _enter_garage() -> void:
	get_tree().paused = false
	_exit_on_foot_cleanup()
	if mode != AppMode.GARAGE:
		_garage_start_car_id = GameState.selected_car_id
		if player_car.global_position.y > -10.0:
			_saved_road_pos = player_car.global_position + Vector3(0.0, 0.5, 0.0)
			_saved_road_yaw = player_car.global_rotation.y
	mode = AppMode.GARAGE
	race_manager.cancel_race()
	police_manager.set_suspended(true)
	if traffic_manager:
		traffic_manager.set_suspended(true)
	if svj_girl_npc:
		svj_girl_npc.call("set_suspended", true)
	if jace_npc:
		jace_npc.call("set_suspended", true)
	menu_manager.hide_all()
	hud.set_hud_visible(false)
	garage_ui.open_garage()

	player_car.controls_enabled = false
	player_car.reset_to_pose(city_builder.garage_showroom_pos + Vector3(0.0, 0.65, 0.0), 0.35)
	chase_camera.set_orbit_mode(true, 5.2, 1.48, 0.32)


func _exit_garage() -> void:
	# If the player picked a different car in Garage, keep their E-Scooter parked right where they left it!
	if _garage_start_car_id == "e_scooter" and GameState.selected_car_id != "e_scooter":
		if not _parked_world_nodes.has("e_scooter"):
			_park_vehicle_in_world("e_scooter", _saved_road_pos - Vector3(0.0, 0.5, 0.0), _saved_road_yaw)
			player_car.reset_to_pose(_saved_road_pos + Vector3(2.8, 0.0, 0.0), _saved_road_yaw)
		else:
			player_car.reset_to_pose(_saved_road_pos, _saved_road_yaw)
	else:
		player_car.reset_to_pose(_saved_road_pos, _saved_road_yaw)
	_sync_parked_vehicles_visibility()
	chase_camera.snap_to_target()
	_enter_driving()
	hud.show_toast("Tuning uebernommen! Viel Spass auf den Strassen.", 2.4, UITheme.COL_GREEN)


func _reset_player_car() -> void:
	var target_pos := player_car.global_position
	target_pos.y = maxf(0.85, target_pos.y + 1.0)
	if target_pos.y < -5.0:
		target_pos = city_builder.player_default_spawn
	player_car.reset_to_pose(target_pos, player_car.global_rotation.y)
	hud.show_toast("Fahrzeug aufgerichtet!", 1.8, UITheme.COL_CYAN)


func _on_home_sleep_midpoint(hours: int) -> void:
	if not env_controller:
		return
	var raw_h := env_controller.time_of_day + float(hours)
	var days_passed := int(floor(raw_h / 24.0))
	if days_passed > 0:
		GameState.advance_day(days_passed)
	var new_hour := fposmod(raw_h, 24.0)
	env_controller.set_time_of_day(new_hour, true)
	# When sleeping >= 3 hours with auto weather active, naturally refresh weather for the new part of day!
	if hours >= 3 and env_controller.dynamic_weather_enabled:
		var w_pool: Array[String] = ["clear", "partly_cloudy", "partly_cloudy", "foggy", "rain"]
		env_controller.set_weather(w_pool[randi() % w_pool.size()], true)
	if world_director:
		world_director.force_refresh_schedules()
	GameState.save_game()

	# Place player refreshed beside the bed inside their house facing the open front door!
	if city_builder and city_builder.player_home and player_character:
		player_character.global_position = city_builder.player_home.get_wake_world_pos()
		player_character.velocity = Vector3.ZERO
		_was_inside_home = true
		if chase_camera:
			chase_camera.set_on_foot_mode(true, player_character, city_builder.player_home.get_door_outward_yaw())


func _open_home_sleep_menu() -> void:
	if not sleep_ui or sleep_ui.is_open or sleep_ui.is_sleeping:
		return
	if player_character:
		player_character.controls_enabled = false
		player_character.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sleep_ui.open_sleep_menu(
		env_controller.time_of_day,
		env_controller.get_period_label(),
		env_controller.get_weather_label()
	)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu"):
		if sleep_ui and sleep_ui.is_sleeping:
			return
		if sleep_ui and sleep_ui.is_open:
			sleep_ui.close_menu()
			if mode == AppMode.ON_FOOT:
				player_character.controls_enabled = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if dialogue_ui and dialogue_ui.is_open:
			dialogue_ui.close_dialogue()
			if mode == AppMode.ON_FOOT:
				player_character.controls_enabled = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if npc_interaction_ui and npc_interaction_ui.is_open:
			npc_interaction_ui.close_dialogue()
			npc_interaction_ui.closed.emit()
			return
		if mode == AppMode.DRIVING or mode == AppMode.ON_FOOT:
			_resume_mode = mode
			mode = AppMode.PAUSED
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().paused = true
			menu_manager.show_pause_menu()
		elif mode == AppMode.PAUSED:
			get_tree().paused = false
			menu_manager.hide_all()
			if _resume_mode == AppMode.ON_FOOT:
				mode = AppMode.ON_FOOT
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				hud.set_hud_visible(true)
			else:
				_enter_driving()
		elif mode == AppMode.GARAGE:
			_exit_garage()
		return

	if mode == AppMode.ON_FOOT:
		if (dialogue_ui and dialogue_ui.is_open) or (sleep_ui and (sleep_ui.is_open or sleep_ui.is_sleeping)) or (npc_interaction_ui and npc_interaction_ui.is_open):
			return
		if event.is_action_pressed("emote_nice") and world_director and world_director.social:
			world_director.social.player_gesture("nice")
		elif event.is_action_pressed("emote_insult") and world_director and world_director.social:
			world_director.social.player_gesture("insult")
		elif event.is_action_pressed("attack_npc") and world_director and world_director.social:
			world_director.social.player_attack()
		elif event.is_action_pressed("exit_enter_car"):
			_try_reenter_car()
		elif event.is_action_pressed("camera_switch"):
			var fp := chase_camera.toggle_on_foot_first_person()
			hud.show_toast("Kamera: %s" % ("First-Person (Ego-Sicht)" if fp else "Third-Person"), 1.8, UITheme.COL_CYAN)
		elif event.is_action_pressed("toggle_headlights"):
			if player_character.global_position.distance_to(player_car.global_position) < 12.0 and player_car.visual_builder:
				var hstatus := player_car.visual_builder.cycle_headlights()
				car_audio.play_ui_tone(780.0, 0.08)
				hud.show_toast("SCHEINWERFER: %s" % hstatus, 1.8, UITheme.COL_CYAN)
		elif event.is_action_pressed("interact"):
			var near_citizen := world_director.get_nearest_interactable_npc(player_character.global_position, 4.6) if world_director else {}
			if city_builder.player_home and city_builder.player_home.is_player_inside(player_character.global_position):
				_open_home_sleep_menu()
			elif burglary_house and not burglary_house.get_action(player_character.global_position).is_empty():
				var bact: Dictionary = burglary_house.get_action(player_character.global_position)
				var bres: Dictionary = burglary_house.do_action(bact)
				if bool(bres.get("smash", false)) and car_audio:
					car_audio.play_crash_impact(0.55)
				hud.show_toast(str(bres.get("text", "")), 2.6, bres.get("color", UITheme.COL_GREEN))
			elif city_builder.asian_restaurant and player_character.global_position.distance_to(city_builder.asian_restaurant.get_owner_world_pos()) <= 4.0:
				player_character.controls_enabled = false
				player_character.velocity = Vector3.ZERO
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				dialogue_ui.open_owner_dialogue(GameState.restaurant_job_accepted, delivery_manager.target_name if delivery_manager.delivery_active else "")
			elif not near_citizen.is_empty():
				player_character.controls_enabled = false
				player_character.velocity = Vector3.ZERO
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				world_director.open_npc_conversation(near_citizen["entry"])
			else:
				_try_repair_at_workshop()
		elif event.is_action_pressed("open_garage"):
			_enter_garage()
		elif event.is_action_pressed("cycle_time"):
			var tlbl := env_controller.cycle_time_preset()
			car_audio.play_ui_tone(740.0, 0.08)
			hud.show_toast("TAGESZEIT: %s  ([T] weiter)" % tlbl, 2.2, Color(1.0, 0.78, 0.36))
		elif event.is_action_pressed("cycle_weather"):
			var wlbl := env_controller.cycle_weather()
			car_audio.play_ui_tone(640.0, 0.08)
			hud.show_toast("WETTER: %s  ([U] weiter)" % wlbl, 2.2, UITheme.COL_CYAN)
		elif event.is_action_pressed("toggle_hud"):
			hud.cycle_hud_layout(1)
		elif event.is_action_pressed("hud_prev"):
			hud.cycle_hud_layout(-1)
		return

	if mode != AppMode.DRIVING:
		return
	if npc_interaction_ui and npc_interaction_ui.is_open:
		return

	if event.is_action_pressed("toggle_hud") or event.is_action_pressed("hud_prev"):
		if not ((dialogue_ui and dialogue_ui.is_open) or (sleep_ui and (sleep_ui.is_open or sleep_ui.is_sleeping)) or menu_manager.is_any_menu_open()):
			hud.cycle_hud_layout(1 if event.is_action_pressed("toggle_hud") else -1)
		return

	if event.is_action_pressed("exit_enter_car"):
		_enter_on_foot()
	elif event.is_action_pressed("toggle_headlights"):
		if player_car.visual_builder:
			var hstatus := player_car.visual_builder.cycle_headlights()
			car_audio.play_ui_tone(780.0, 0.08)
			hud.show_toast("SCHEINWERFER: %s" % hstatus, 1.8, UITheme.COL_CYAN)
	elif event.is_action_pressed("camera_switch"):
		var cname := chase_camera.cycle_mode()
		hud.set_inspect_banner(false)
		hud.show_toast("Kamera: %s" % cname, 1.8, UITheme.COL_CYAN)
	elif event.is_action_pressed("inspect_mode"):
		var active := chase_camera.toggle_inspect_mode()
		hud.set_inspect_banner(active)
		hud.show_toast(
			"INSPECT-MODUS: Maus ziehen = 360° Drehen | Mausrad = Zoom | [V] Beenden" if active else "Zurueck zur Verfolgerkamera",
			3.2 if active else 1.6,
			UITheme.COL_GREEN if active else UITheme.COL_CYAN
		)
	elif event.is_action_pressed("reset_car"):
		_reset_player_car()
	elif event.is_action_pressed("open_garage"):
		_enter_garage()
	elif event.is_action_pressed("cycle_time"):
		var tlbl := env_controller.cycle_time_preset()
		car_audio.play_ui_tone(740.0, 0.08)
		hud.show_toast("TAGESZEIT: %s  ([T] weiter)" % tlbl, 2.2, Color(1.0, 0.78, 0.36))
	elif event.is_action_pressed("cycle_weather"):
		var wlbl := env_controller.cycle_weather()
		car_audio.play_ui_tone(640.0, 0.08)
		hud.show_toast("WETTER: %s  ([U] weiter)" % wlbl, 2.2, UITheme.COL_CYAN)
	elif event.is_action_pressed("toggle_police"):
		police_manager.toggle_test_pursuit()
		hud.show_toast(
			"POLIZEI-VERFOLGUNG GESTARTET!" if police_manager.pursuit_active else "Fahndung aufgehoben.",
			2.4,
			UITheme.COL_PINK if police_manager.pursuit_active else UITheme.COL_CYAN
		)
	elif event.is_action_pressed("emote_nice") and world_director and world_director.social:
		world_director.social.player_gesture("nice")
	elif event.is_action_pressed("emote_insult") and world_director and world_director.social:
		world_director.social.player_gesture("insult")
	elif event.is_action_pressed("interact") and not race_manager.race_active:
		var near_car_npc := world_director.get_nearest_interactable_npc(player_car.global_position, 8.2) if (world_director and player_car.speed_kmh < 22.0) else {}
		if not near_car_npc.is_empty():
			player_car.controls_enabled = false
			player_car.linear_velocity *= 0.1
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			world_director.open_npc_conversation(near_car_npc["entry"])
		elif not _try_repair_at_workshop():
			var nearby := race_manager.get_nearby_world_race()
			if not nearby.is_empty():
				race_manager.start_race(str(nearby["id"]))


func _process(delta: float) -> void:
	if _low_health_warn_cd > 0.0:
		_low_health_warn_cd = maxf(0.0, _low_health_warn_cd - delta)

	if not player_car:
		return

	if mode == AppMode.ON_FOOT:
		if (dialogue_ui and dialogue_ui.is_open) or (sleep_ui and (sleep_ui.is_open or sleep_ui.is_sleeping)) or (npc_interaction_ui and npc_interaction_ui.is_open):
			hud.set_action_prompt("")
			return

		# Detect entering Player's Home -> automatically open Sleep / Hours selection!
		var inside_home := city_builder.player_home != null and city_builder.player_home.is_player_inside(player_character.global_position)
		if rain_system:
			var inside_rest := city_builder.asian_restaurant != null and player_character.global_position.distance_to(city_builder.asian_restaurant.global_position) < 5.5
			var inside_venue := city_builder.walkable_venues != null and city_builder.walkable_venues.is_player_inside_any(player_character.global_position)
			var inside_burglary: bool = burglary_house != null and burglary_house.is_inside(player_character.global_position)
			var inside_club := city_builder.nightclub != null and city_builder.nightclub.is_player_inside(player_character.global_position)
			rain_system.is_indoors = inside_home or inside_rest or inside_venue or inside_burglary or inside_club
		if inside_home and not _was_inside_home:
			_was_inside_home = true
			_open_home_sleep_menu()
			hud.set_action_prompt("")
			return
		elif not inside_home:
			_was_inside_home = false

		if burglary_house:
			var bact: Dictionary = burglary_house.get_action(player_character.global_position)
			if not bact.is_empty():
				hud.set_action_prompt(str(bact["text"]), bact.get("color", UITheme.COL_GREEN))
				return

		var dist_to_car := player_character.global_position.distance_to(player_car.global_position)
		car_audio.on_foot_distance_attenuation = clampf(1.0 - (dist_to_car / 26.0), 0.18, 1.0)
		var near_owner := city_builder.asian_restaurant != null and player_character.global_position.distance_to(city_builder.asian_restaurant.get_owner_world_pos()) <= 4.0
		var near_citizen := world_director.get_nearest_interactable_npc(player_character.global_position, 4.6) if world_director else {}
		var near_peugeot := city_builder.asian_restaurant != null and city_builder.asian_restaurant.parked_peugeot != null and city_builder.asian_restaurant.parked_peugeot.visible and player_character.global_position.distance_to(city_builder.asian_restaurant.get_parked_peugeot_world_pos()) <= 4.6
		var near_parked := _find_nearest_parked_world_vehicle(player_character.global_position, 4.8)
		var ws := city_builder.get_nearest_workshop(player_car.global_position)
		var car_in_ws := (not ws.is_empty()) and float(ws["dist"]) <= float(ws["radius"])
		var char_in_ws := car_in_ws and player_character.global_position.distance_to(ws["pos"] as Vector3) <= 13.0
		if player_car.engine_blown and char_in_ws:
			hud.set_action_prompt("[E] MOTOR REPARIEREN ($100.000)", UITheme.COL_PINK)
			return
		if inside_home:
			hud.set_action_prompt("[E] SCHLAFEN & ZEIT VORSPULEN (DEIN ZUHAUSE)", Color(1.0, 0.86, 0.48))
		elif near_owner:
			hud.set_action_prompt("[E] MIT SOO-JIN SPRECHEN (SEOUL LOTUS)", Color(1.0, 0.84, 0.40))
		elif not near_citizen.is_empty():
			var cdef: Dictionary = near_citizen["entry"]["def"]
			var cact: LivingNPCActor = near_citizen["actor"]
			var ev_txt := (" · " + cact.active_event_badge) if cact.active_event_badge != "" else (" (" + str(cdef["role"]) + ")")
			hud.set_action_prompt("[E] MIT %s SPRECHEN%s" % [str(cdef["name"]).to_upper(), ev_txt.to_upper()], cact.active_event_color if cact.active_event_badge != "" else UITheme.COL_CYAN)
		elif near_peugeot:
			if GameState.peugeot_unlocked:
				hud.set_action_prompt("[F] IN PEUGEOT 106 EINSTEIGEN", UITheme.COL_GREEN)
			else:
				hud.set_action_prompt("PEUGEOT 106 (SEOUL LOTUS) — SPRICH DRINNEN MIT SOO-JIN", Color(1.0, 0.78, 0.36))
		elif not near_parked.is_empty() and float(near_parked["dist"]) < dist_to_car:
			var p_cid: String = str(near_parked["car_id"])
			var p_name: String = str(GameState.CAR_CATALOG.get(p_cid, {}).get("name", p_cid)).to_upper()
			hud.set_action_prompt("[F] AUF %s UMSTEIGEN" % p_name, Color(0.45, 0.98, 0.85))
		elif char_in_ws and player_car.car_health < 99.5:
			var cost := mini(GameState.money, player_car.get_repair_cost())
			hud.set_action_prompt("[E] REPARIEREN ($%s)  |  [F] EINSTEIGEN" % DrivingHUD._format_int(cost), UITheme.COL_GREEN)
		elif dist_to_car <= 5.4:
			var cur_name: String = str(GameState.CAR_CATALOG.get(GameState.selected_car_id, {}).get("name", "FAHRZEUG")).to_upper()
			hud.set_action_prompt("[F] IN %s EINSTEIGEN" % cur_name, UITheme.COL_CYAN)
		else:
			hud.set_action_prompt("")
		return

	if mode != AppMode.DRIVING:
		return
	if npc_interaction_ui and npc_interaction_ui.is_open:
		return

	# Check Roadside Living City NPC / Event Prompt OR Repair Workshop Proximity Prompt
	var near_car_npc := world_director.get_nearest_interactable_npc(player_car.global_position, 8.2) if (world_director and not race_manager.race_active and player_car.speed_kmh < 22.0) else {}
	var ws_drive := city_builder.get_nearest_workshop(player_car.global_position)
	if not near_car_npc.is_empty():
		var cdef: Dictionary = near_car_npc["entry"]["def"]
		var cact: LivingNPCActor = near_car_npc["actor"]
		var ev_txt := (" · " + cact.active_event_badge) if cact.active_event_badge != "" else (" (" + str(cdef["role"]) + ")")
		hud.set_action_prompt("[E] %s ANSPRECHEN%s" % [str(cdef["name"]).to_upper(), ev_txt.to_upper()], cact.active_event_color if cact.active_event_badge != "" else UITheme.COL_CYAN)
	elif not race_manager.race_active and not ws_drive.is_empty() and float(ws_drive["dist"]) <= float(ws_drive["radius"]):
		if player_car.car_health < 99.5:
			var cost := mini(GameState.money, player_car.get_repair_cost())
			hud.set_action_prompt("[E] %s — REPARIEREN ($%s)" % [str(ws_drive["name"]), DrivingHUD._format_int(cost)], UITheme.COL_GREEN)
		else:
			hud.set_action_prompt("%s — FAHRZEUG IN TOP-ZUSTAND (100%%)" % str(ws_drive["name"]), UITheme.COL_CYAN)
	else:
		hud.set_action_prompt("")

	# Check Gas Station Nitro Refill
	if _gas_station_cooldown > 0.0:
		_gas_station_cooldown -= delta
	else:
		for gs in city_builder.gas_stations:
			if Vector2(player_car.global_position.x - gs.x, player_car.global_position.z - gs.z).length() < 11.0:
				if player_car.nitro_amount < 98.0:
					player_car.refill_nitro()
					hud.show_toast("TANKSTELLE: NITRO 100% AUFGEFUELLT!", 2.4, UITheme.COL_GREEN)
					_gas_station_cooldown = 8.0
				break
