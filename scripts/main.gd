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
var hud: DrivingHUD
var garage_ui: GarageUI
var menu_manager: MenuManager

var _saved_road_pos: Vector3 = Vector3(0.0, 0.7, 24.0)
var _saved_road_yaw: float = 0.0
var _gas_station_cooldown: float = 0.0
var _low_health_warn_cd: float = 0.0


func _ready() -> void:
	_build_world_and_systems()
	_connect_signals()
	_enter_start_menu()
	CarVisualBuilder.start_background_preload()


func _build_world_and_systems() -> void:
	env_controller = EnvironmentController.new()
	env_controller.name = "EnvironmentController"
	add_child(env_controller)

	city_builder = CityBuilder.new()
	city_builder.name = "CityBuilder"
	add_child(city_builder)
	city_builder.build_city()

	player_car = CarController.new()
	player_car.name = "PlayerCar"
	add_child(player_car)
	player_car.reset_to_pose(city_builder.player_default_spawn, 0.0)

	chase_camera = ChaseCamera.new()
	chase_camera.name = "ChaseCamera"
	chase_camera.target_car = player_car
	add_child(chase_camera)
	chase_camera.snap_to_target()

	player_character = PlayerCharacter.new()
	player_character.name = "PlayerCharacter"
	player_character.camera_ref = chase_camera
	add_child(player_character)

	rain_system = RainSystem.new()
	rain_system.name = "RainSystem"
	rain_system.follow_target = player_car
	add_child(rain_system)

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

	hud = DrivingHUD.new()
	hud.name = "DrivingHUD"
	hud.player_car = player_car
	hud.player_character = player_character
	hud.city_builder = city_builder
	hud.race_manager = race_manager
	hud.police_manager = police_manager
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
	player_car.damage_taken.connect(func(amount: float, new_health: float, _zone: String):
		car_audio.play_crash_impact(clampf(amount / 18.0, 0.35, 1.0))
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
		player_car.reset_to_pose(city_builder.player_default_spawn, 0.0)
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
	player_car.reset_to_pose(city_builder.player_default_spawn, 0.0)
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

	player_car.controls_enabled = not race_manager.in_countdown
	chase_camera.set_orbit_mode(false)
	if get_viewport():
		get_viewport().gui_release_focus()


func _exit_on_foot_cleanup() -> void:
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
	player_character.spawn_beside_car(player_car)
	rain_system.follow_target = player_character
	chase_camera.set_on_foot_mode(true, player_character, player_car.global_rotation.y + 0.55)
	hud.set_inspect_banner(false)
	hud.set_on_foot_mode(true)
	car_audio.play_ui_tone(520.0, 0.09)
	hud.show_toast("ZU FUSS: W/A/S/D Laufen | SHIFT Sprint | Maus ziehen = Umsehen | [F] Einsteigen", 3.8, UITheme.COL_CYAN)


func _try_reenter_car() -> void:
	var dist := player_character.global_position.distance_to(player_car.global_position)
	if dist <= 5.4:
		car_audio.play_ui_tone(680.0, 0.10)
		_enter_driving()
		hud.show_toast("EINGESTIEGEN — Motor laeuft!", 1.8, UITheme.COL_GREEN)
	else:
		hud.show_toast("Zu weit vom Fahrzeug entfernt (%.0fm) — gehe naeher heran!" % dist, 2.0, UITheme.COL_PINK)


func _try_repair_at_workshop() -> bool:
	var ws := city_builder.get_nearest_workshop(player_car.global_position)
	if ws.is_empty() or float(ws["dist"]) > float(ws["radius"]):
		return false
	if mode == AppMode.ON_FOOT:
		var char_dist := player_character.global_position.distance_to(ws["pos"] as Vector3)
		if char_dist > 13.0:
			return false
	if player_car.car_health >= 99.5:
		hud.show_toast("Fahrzeug ist bereits in perfektem Zustand (100%)!", 2.0, UITheme.COL_CYAN)
		return true
	var cost := mini(GameState.money, player_car.get_repair_cost())
	if cost > 0:
		GameState.add_reward(-cost, 0)
	player_car.repair_vehicle()
	car_audio.play_repair_sound()
	var cost_txt := "-$%s" % DrivingHUD._format_int(cost) if cost > 0 else "GRATIS"
	hud.show_toast("WERKSTATT: FAHRZEUG VOLLSTAENDIG REPARIERT (100%%)  %s" % cost_txt, 3.2, UITheme.COL_GREEN)
	return true


func _enter_garage() -> void:
	get_tree().paused = false
	_exit_on_foot_cleanup()
	if mode != AppMode.GARAGE:
		if player_car.global_position.y > -10.0:
			_saved_road_pos = player_car.global_position + Vector3(0.0, 0.5, 0.0)
			_saved_road_yaw = player_car.global_rotation.y
	mode = AppMode.GARAGE
	race_manager.cancel_race()
	police_manager.set_suspended(true)
	menu_manager.hide_all()
	hud.set_hud_visible(false)
	garage_ui.open_garage()

	player_car.controls_enabled = false
	player_car.reset_to_pose(city_builder.garage_showroom_pos + Vector3(0.0, 0.65, 0.0), 0.35)
	chase_camera.set_orbit_mode(true, 5.2, 1.48, 0.32)


func _exit_garage() -> void:
	player_car.reset_to_pose(_saved_road_pos, _saved_road_yaw)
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


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu"):
		if mode == AppMode.DRIVING or mode == AppMode.ON_FOOT:
			_resume_mode = mode
			mode = AppMode.PAUSED
			get_tree().paused = true
			menu_manager.show_pause_menu()
		elif mode == AppMode.PAUSED:
			get_tree().paused = false
			menu_manager.hide_all()
			if _resume_mode == AppMode.ON_FOOT:
				mode = AppMode.ON_FOOT
				hud.set_hud_visible(true)
			else:
				_enter_driving()
		elif mode == AppMode.GARAGE:
			_exit_garage()
		return

	if mode == AppMode.ON_FOOT:
		if event.is_action_pressed("exit_enter_car"):
			_try_reenter_car()
		elif event.is_action_pressed("toggle_headlights"):
			if player_character.global_position.distance_to(player_car.global_position) < 12.0 and player_car.visual_builder:
				var hstatus := player_car.visual_builder.cycle_headlights()
				car_audio.play_ui_tone(780.0, 0.08)
				hud.show_toast("SCHEINWERFER: %s" % hstatus, 1.8, UITheme.COL_CYAN)
		elif event.is_action_pressed("interact"):
			_try_repair_at_workshop()
		elif event.is_action_pressed("open_garage"):
			_enter_garage()
		return

	if mode != AppMode.DRIVING:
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
	elif event.is_action_pressed("toggle_police"):
		police_manager.toggle_test_pursuit()
		hud.show_toast(
			"POLIZEI-VERFOLGUNG GESTARTET!" if police_manager.pursuit_active else "Fahndung aufgehoben.",
			2.4,
			UITheme.COL_PINK if police_manager.pursuit_active else UITheme.COL_CYAN
		)
	elif event.is_action_pressed("interact") and not race_manager.race_active:
		if not _try_repair_at_workshop():
			var nearby := race_manager.get_nearby_world_race()
			if not nearby.is_empty():
				race_manager.start_race(str(nearby["id"]))


func _process(delta: float) -> void:
	if _low_health_warn_cd > 0.0:
		_low_health_warn_cd = maxf(0.0, _low_health_warn_cd - delta)

	if not player_car:
		return

	if mode == AppMode.ON_FOOT:
		var dist_to_car := player_character.global_position.distance_to(player_car.global_position)
		car_audio.on_foot_distance_attenuation = clampf(1.0 - (dist_to_car / 26.0), 0.18, 1.0)
		var ws := city_builder.get_nearest_workshop(player_car.global_position)
		var car_in_ws := (not ws.is_empty()) and float(ws["dist"]) <= float(ws["radius"])
		var char_in_ws := car_in_ws and player_character.global_position.distance_to(ws["pos"] as Vector3) <= 13.0
		if char_in_ws and player_car.car_health < 99.5:
			var cost := mini(GameState.money, player_car.get_repair_cost())
			hud.set_action_prompt("[E] REPARIEREN ($%s)  |  [F] EINSTEIGEN" % DrivingHUD._format_int(cost), UITheme.COL_GREEN)
		elif dist_to_car <= 5.4:
			hud.set_action_prompt("[F] INS FAHRZEUG EINSTEIGEN", UITheme.COL_CYAN)
		else:
			hud.set_action_prompt("")
		return

	if mode != AppMode.DRIVING:
		return

	# Check Repair Workshop Proximity Prompt
	var ws_drive := city_builder.get_nearest_workshop(player_car.global_position)
	if not race_manager.race_active and not ws_drive.is_empty() and float(ws_drive["dist"]) <= float(ws_drive["radius"]):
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
