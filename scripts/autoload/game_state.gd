extends Node
## Global persistent game state for Moonlight Society.
## Manages money, XP/REP, garage tuning, car configs, settings, and input bindings.

signal money_changed(new_money: int)
signal xp_changed(new_xp: int, new_level: int)
signal car_config_changed()
signal settings_changed()

const SAVE_PATH := "user://moonlight_society_save.json"

var money: int = 35000
var xp: int = 0
var rep_level: int = 1
var best_drift_score: int = 0
var races_won: int = 0
var pursuits_escaped: int = 0

var selected_car_id: String = "e_scooter"
var unlocked_cars: Array[String] = ["e_scooter", "ferrari_f8_lbwk", "bmw_m4_redeyes", "lamborghini_aventador", "aston_martin_valhalla", "subaru_wrx_sti", "huracan_falcon", "brabus_g700", "urus_absolut"]

# Story / Career Progression (E-Scooter -> Asian Restaurant Job -> Peugeot 106 -> Deliveries!)
var restaurant_job_accepted: bool = false
var peugeot_unlocked: bool = false
var deliveries_completed: int = 0

# Persistent parked world vehicles: car_id -> {"pos": [x, y, z], "yaw": float}
var parked_vehicles: Dictionary = {}

# Living City Calendar & Persistent NPC Memory / Relationships
var current_day: int = 1
var current_weekday: int = 4 # 0=Mo .. 4=Fr .. 6=So
var npc_memory: Dictionary = {}

# Visual & performance tuning stored per car
var car_configs: Dictionary = {}

# Best race times / scores
var race_records: Dictionary = {}

# Graphics & audio settings
var settings: Dictionary = {
	"master_volume": 0.85,
	"engine_volume": 0.80,
	"sfx_volume": 0.85,
	"bloom_enabled": true,
	"ssr_enabled": true,
	"rain_enabled": true,
	"rain_intensity": 0.75,
	"shadows_enabled": true,
	"graphics_quality": "auto",
	"auto_quality_level": "medium",
	"auto_quality_learned": false,
	"graphics_auto_migrated": false,
	"graphics_auto_v2": false,
	"show_controls_hint": true,
	"camera_fov_boost": 1.0,
	"dynamic_time_cycle": true,
	"dynamic_weather_cycle": true,
	"weather_preset": "partly_cloudy",
	"time_of_day": 16.95,
}

# Car catalog with base stats
const CAR_CATALOG: Dictionary = {
	"e_scooter": {
		"name": "Xiaomi E-Scooter 4 Pro",
		"subtitle": "Elektrischer City-Roller | Dein erstes Fahrzeug",
		"price": 0,
		"base_power": 0.22,
		"base_top_speed": 38.0,
		"base_grip": 1.20,
		"base_drift": 0.40,
		"has_nitro": false,
		"default_paint": "stealth_black",
		"default_rim_color": "crimson",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "off",
		"default_rim_style": "deep_dish_5",
		"default_ride_height": "street",
	},
	"peugeot_106_rallye": {
		"name": "Peugeot 106",
		"subtitle": "1.1L 60 PS Liefer-Kruecke (Seoul Lotus)",
		"price": 0,
		"base_power": 0.28,
		"base_top_speed": 150.0,
		"base_grip": 0.88,
		"base_drift": 0.72,
		"has_nitro": false,
		"default_paint": "arctic_pearl",
		"default_rim_color": "chrome_white",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "off",
		"default_rim_style": "deep_dish_5",
		"default_ride_height": "street",
	},
	"ferrari_f8_lbwk": {
		"name": "Ferrari F8 Tributo LBWK",
		"subtitle": "Liberty Walk Widebody V8 Twin-Turbo",
		"price": 0,
		"base_power": 1.0,
		"base_top_speed": 320.0,
		"base_grip": 1.0,
		"base_drift": 1.0,
		"default_paint": "dark_purple_metallic",
		"default_rim_color": "toxic_green",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "violet",
		"default_rim_style": "deep_dish_5",
		"default_ride_height": "slammed",
	},
	"bmw_m4_redeyes": {
		"name": "BMW M4 Competition RedEyes",
		"subtitle": "G82 Twin-Turbo S58 | RedEyes DRL & Carbon Spec",
		"price": 0,
		"base_power": 1.02,
		"base_top_speed": 335.0,
		"base_grip": 1.06,
		"base_drift": 1.15,
		"default_paint": "stealth_black",
		"default_rim_color": "crimson",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "hot_pink",
		"default_rim_style": "y_spoke",
		"default_ride_height": "slammed",
	},
	"lamborghini_aventador": {
		"name": "Lamborghini Aventador SVJ",
		"subtitle": "V12 Naturally Aspirated Hypercar",
		"price": 0,
		"base_power": 1.06,
		"base_top_speed": 355.0,
		"base_grip": 1.08,
		"base_drift": 0.96,
		"default_paint": "cyber_pink",
		"default_rim_color": "neon_cyan",
		"default_spoiler": "swan_neck",
		"default_bodykit": "track_aggressive",
		"default_underglow": "hot_pink",
		"default_rim_style": "y_spoke",
		"default_ride_height": "slammed",
	},
	"aston_martin_valhalla": {
		"name": "Aston Martin Valhalla",
		"subtitle": "Hybrid-V8 Hypercar | Exklusiv: nur fuer den Spieler",
		"price": 0,
		"base_power": 1.12,
		"base_top_speed": 410.0,
		"base_grip": 1.18,
		"base_drift": 0.70,        # driftet schwerer als die anderen
		"base_agility": 1.20,      # Lenkreaktion, v.a. bei hohem Tempo
		"base_brake": 1.25,
		"taper_exp": 3.4,          # beschleunigt fast bis zur Hoechstgeschwindigkeit voll durch (Autobahn)
		"player_only": true,       # nie als NPC-, Traffic- oder Polizeiauto verwenden
		"default_paint": "arctic_pearl",
		"default_rim_color": "gloss_black",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "cyan",
		"default_rim_style": "y_spoke",
		"default_ride_height": "slammed",
	},
	"subaru_wrx_sti": {
		"name": "Subaru WRX STI Varis",
		"subtitle": "Rallye-Legende | Allrad, Turbo-Boxer",
		"price": 0,
		"base_power": 0.92,
		"base_top_speed": 300.0,
		"base_grip": 1.22,
		"base_drift": 0.95,
		"base_agility": 1.1,
		"base_brake": 1.0,
		"taper_exp": 2.8,
		"default_paint": "midnight_blue",
		"default_rim_color": "gloss_black",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "cyan",
		"default_rim_style": "stock",
		"default_ride_height": "slammed",
	},
	"huracan_falcon": {
		"name": "Lamborghini Huracan GT3",
		"subtitle": "Rennwagen | V10 Mittelmotor",
		"price": 0,
		"base_power": 1.1,
		"base_top_speed": 330.0,
		"base_grip": 1.25,
		"base_drift": 0.8,
		"base_agility": 1.15,
		"base_brake": 1.2,
		"taper_exp": 3.2,
		"default_paint": "electric_cyan",
		"default_rim_color": "gloss_black",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "cyan",
		"default_rim_style": "stock",
		"default_ride_height": "slammed",
	},
	"brabus_g700": {
		"name": "Brabus G700 Obsidian",
		"subtitle": "Luxus-Offroader | Biturbo V8",
		"price": 0,
		"base_power": 1.0,
		"base_top_speed": 260.0,
		"base_grip": 0.95,
		"base_drift": 0.9,
		"base_agility": 0.85,
		"base_brake": 0.9,
		"taper_exp": 2.6,
		"default_paint": "stealth_black",
		"default_rim_color": "gloss_black",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "violet",
		"default_rim_style": "stock",
		"default_ride_height": "street",
	},
	"urus_absolut": {
		"name": "Lamborghini Urus Absolut",
		"subtitle": "Super-SUV | Biturbo V8",
		"price": 0,
		"base_power": 1.05,
		"base_top_speed": 310.0,
		"base_grip": 1.05,
		"base_drift": 0.85,
		"base_agility": 0.95,
		"base_brake": 1.05,
		"taper_exp": 3.0,
		"default_paint": "arctic_pearl",
		"default_rim_color": "gloss_black",
		"default_spoiler": "none",
		"default_bodykit": "street_clean",
		"default_underglow": "hot_pink",
		"default_rim_style": "stock",
		"default_ride_height": "street",
	},
}

const PAINT_OPTIONS: Dictionary = {
	"dark_purple_metallic": {"label": "Dunkellila Metallic", "color": Color(0.38, 0.09, 0.62), "metallic": 0.55, "roughness": 0.18},
	"midnight_blue": {"label": "Midnight Blau", "color": Color(0.08, 0.22, 0.68), "metallic": 0.58, "roughness": 0.18},
	"cyber_pink": {"label": "Neon Magenta", "color": Color(0.82, 0.10, 0.52), "metallic": 0.52, "roughness": 0.18},
	"blood_crimson": {"label": "Rosso Corsa", "color": Color(0.76, 0.06, 0.09), "metallic": 0.52, "roughness": 0.16},
	"stealth_black": {"label": "Stealth Graphit", "color": Color(0.14, 0.15, 0.19), "metallic": 0.35, "roughness": 0.38},
	"toxic_emerald": {"label": "Giftgruen Metallic", "color": Color(0.10, 0.62, 0.24), "metallic": 0.55, "roughness": 0.18},
	"arctic_pearl": {"label": "Pearl Weiss", "color": Color(0.90, 0.92, 0.96), "metallic": 0.45, "roughness": 0.14},
	"electric_cyan": {"label": "Cyan Chrom", "color": Color(0.06, 0.64, 0.78), "metallic": 0.62, "roughness": 0.14},
}

const RIM_COLOR_OPTIONS: Dictionary = {
	"toxic_green": {"label": "Giftgruen", "color": Color(0.24, 1.0, 0.10), "emission": Color(0.18, 0.85, 0.06)},
	"neon_cyan": {"label": "Neon Tuerkis", "color": Color(0.05, 0.95, 1.0), "emission": Color(0.02, 0.58, 0.72)},
	"gold": {"label": "Motorsport Gold", "color": Color(0.95, 0.78, 0.22), "emission": Color(0.24, 0.18, 0.02)},
	"gloss_black": {"label": "Glanz Graphit", "color": Color(0.14, 0.14, 0.17), "emission": Color(0.02, 0.02, 0.03)},
	"crimson": {"label": "Racing Rot", "color": Color(0.95, 0.12, 0.16), "emission": Color(0.45, 0.04, 0.04)},
	"chrome_white": {"label": "Silber Chrom", "color": Color(0.92, 0.94, 0.98), "emission": Color(0.15, 0.16, 0.20)},
}

const UNDERGLOW_OPTIONS: Dictionary = {
	"violet": {"label": "Violett Neon", "color": Color(0.68, 0.18, 1.0), "energy": 4.2},
	"cyan": {"label": "Tuerkis Neon", "color": Color(0.0, 0.94, 1.0), "energy": 4.2},
	"hot_pink": {"label": "Hot Pink", "color": Color(1.0, 0.16, 0.62), "energy": 4.2},
	"toxic_green": {"label": "Giftgruen", "color": Color(0.24, 1.0, 0.12), "energy": 4.2},
	"ice_blue": {"label": "Eisblau", "color": Color(0.18, 0.52, 1.0), "energy": 4.2},
	"off": {"label": "Aus", "color": Color(0.0, 0.0, 0.0), "energy": 0.0},
}

const SPOILER_OPTIONS: Dictionary = {
	"lbwk_gt_wing": "LBWK GT Heckfluegel",
	"swan_neck": "Carbon Swan-Neck XL",
	"ducktail": "Street Ducktail",
	"none": "Kein Spoiler",
}

const BODYKIT_OPTIONS: Dictionary = {
	"lbwk_widebody": "Liberty Walk Widebody",
	"track_aggressive": "Track GT3 Aero",
	"street_clean": "Street Spec",
}

const RIM_STYLE_OPTIONS: Dictionary = {
	"stock": "Serie (Original)",
	"bmw_cscsl": "BMW CSL Netz-Felge",
	"two_tone": "Two-Tone Turbinen",
	"work_emotion": "Work Emotion 10-Speichen",
	"vossen_vfs2": "Vossen VFS-2 Forged",
	"lambo_forged": "Lambo Forged Netz",
}

# Pfad der aufbereiteten Felgen-Meshes (erzeugt mit _werkzeuge/bake_rims.gd).
# Unbekannte/alte Werte (z.B. "deep_dish_5") fallen auf "stock" zurueck.
const RIM_MESH_DIR := "res://assets/models/rims/"

const RIDE_HEIGHT_OPTIONS: Dictionary = {
	"slammed": {"label": "Tiefgelegt (Slammed)", "offset": -0.07, "stiffness": 1.15},
	"street": {"label": "Sport (Street)", "offset": 0.0, "stiffness": 1.0},
	"rally": {"label": "Erhoeht (Komfort)", "offset": 0.06, "stiffness": 0.88},
}

const UPGRADE_COSTS: Array[int] = [0, 4500, 9500, 18000]


func _ready() -> void:
	_setup_input_actions()
	_init_default_car_configs()
	load_game()


func _setup_input_actions() -> void:
	var bindings := {
		"accelerate": [KEY_W, KEY_UP],
		"brake": [KEY_S, KEY_DOWN],
		"steer_left": [KEY_A, KEY_LEFT],
		"steer_right": [KEY_D, KEY_RIGHT],
		"handbrake": [KEY_SPACE],
		"nitro": [KEY_SHIFT],
		"camera_switch": [KEY_C],
		"pause_menu": [KEY_ESCAPE],
		"reset_car": [KEY_R],
		"interact": [KEY_E, KEY_ENTER],
		"open_garage": [KEY_G],
		"toggle_police": [KEY_P],
		"inspect_mode": [KEY_V],
		"toggle_headlights": [KEY_L],
		"exit_enter_car": [KEY_F],
		"cycle_time": [KEY_T],
		"cycle_weather": [KEY_U],
		"toggle_hud": [KEY_I],
		"hud_prev": [KEY_O],
		"emote_nice": [KEY_Q],      # freundlich winken (Emoji-Blase, NPC in der Naehe reagiert)
		"emote_insult": [KEY_X],    # beschimpfen (Emoji-Blase, NPC in der Naehe reagiert)
		"attack_npc": [KEY_H],      # zu Fuss: den naechsten NPC schlagen
	}
	for action_name in bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in bindings[action_name]:
			var ev := InputEventKey.new()
			ev.keycode = keycode
			if not InputMap.action_has_event(action_name, ev):
				InputMap.action_add_event(action_name, ev)


func _init_default_car_configs() -> void:
	for car_id in CAR_CATALOG.keys():
		var cat: Dictionary = CAR_CATALOG[car_id]
		car_configs[car_id] = {
			"paint": cat["default_paint"],
			"rim_style": cat["default_rim_style"],
			"rim_color": cat["default_rim_color"],
			"underglow": cat["default_underglow"],
			"spoiler": cat["default_spoiler"],
			"bodykit": cat["default_bodykit"],
			"ride_height": cat["default_ride_height"],
			"engine_level": 1,
			"turbo_level": 1,
			"brakes_level": 1,
			"tires_level": 1,
		}


func get_car_config(car_id: String) -> Dictionary:
	if not car_configs.has(car_id):
		_init_default_car_configs()
	if car_configs.has(car_id):
		return car_configs[car_id]
	return car_configs["ferrari_f8_lbwk"]


func get_current_car_config() -> Dictionary:
	return get_car_config(selected_car_id)


func get_current_car_catalog() -> Dictionary:
	return CAR_CATALOG.get(selected_car_id, CAR_CATALOG["ferrari_f8_lbwk"])


func set_car_option(key: String, value: Variant) -> void:
	var cfg := get_current_car_config()
	cfg[key] = value
	car_configs[selected_car_id] = cfg
	save_game()
	car_config_changed.emit()


func select_car(car_id: String) -> void:
	if CAR_CATALOG.has(car_id):
		selected_car_id = car_id
		save_game()
		car_config_changed.emit()


func upgrade_performance(stat_key: String) -> bool:
	var cfg := get_current_car_config()
	var current_lvl: int = int(cfg.get(stat_key, 1))
	if current_lvl >= 4:
		return false
	var cost: int = UPGRADE_COSTS[current_lvl]
	if money < cost:
		return false
	money -= cost
	cfg[stat_key] = current_lvl + 1
	car_configs[selected_car_id] = cfg
	money_changed.emit(money)
	save_game()
	car_config_changed.emit()
	return true


func get_upgrade_cost(stat_key: String) -> int:
	var cfg := get_current_car_config()
	var current_lvl: int = int(cfg.get(stat_key, 1))
	if current_lvl >= 4:
		return -1
	return UPGRADE_COSTS[current_lvl]


func add_reward(cash: int, gained_xp: int) -> void:
	if cash != 0:
		money = maxi(0, money + cash)
		money_changed.emit(money)
	if gained_xp > 0:
		xp += gained_xp
		rep_level = 1 + int(xp / 1000)
		xp_changed.emit(xp, rep_level)
	save_game()


func accept_restaurant_job() -> void:
	restaurant_job_accepted = true
	peugeot_unlocked = true
	if not unlocked_cars.has("peugeot_106_rallye"):
		unlocked_cars.append("peugeot_106_rallye")
	save_game()


func update_setting(key: String, value: Variant) -> void:
	settings[key] = value
	save_game()
	settings_changed.emit()


## Aufgeloeste Grafikstufe ("low", "medium" oder "high"). Bei der Einstellung "auto" ist das die Stufe,
## die der GraphicsTuner anhand von Hardware und gemessener Leistung gewaehlt hat.
func effective_graphics_quality() -> String:
	var q := str(settings.get("graphics_quality", "high"))
	if q == "auto":
		q = str(settings.get("auto_quality_level", "medium"))
	return q if q in ["low", "medium", "high"] else "high"


## Setzt Story und Fortschritt komplett zurueck. Einstellungen bleiben erhalten.
func reset_progress() -> void:
	money = 35000
	xp = 0
	rep_level = 1
	best_drift_score = 0
	races_won = 0
	pursuits_escaped = 0
	selected_car_id = "e_scooter"
	unlocked_cars.assign(["e_scooter", "ferrari_f8_lbwk", "bmw_m4_redeyes", "lamborghini_aventador", "aston_martin_valhalla", "subaru_wrx_sti", "huracan_falcon", "brabus_g700", "urus_absolut"])
	restaurant_job_accepted = false
	peugeot_unlocked = false
	deliveries_completed = 0
	parked_vehicles = {}
	current_day = 1
	current_weekday = 4
	npc_memory = {}
	var society_node := get_node_or_null("/root/Society")
	if society_node and society_node.has_method("reset_all"):
		society_node.call("reset_all")
	race_records = {}
	car_configs = {}
	_init_default_car_configs()
	save_game()


func advance_day(days: int = 1) -> void:
	if days <= 0:
		return
	current_day += days
	current_weekday = (current_weekday + days) % 7
	save_game()


func save_game() -> void:
	var data := {
		"perf_v4": true,
		"story_v1": true,
		"money": money,
		"xp": xp,
		"rep_level": rep_level,
		"best_drift_score": best_drift_score,
		"races_won": races_won,
		"pursuits_escaped": pursuits_escaped,
		"restaurant_job_accepted": restaurant_job_accepted,
		"peugeot_unlocked": peugeot_unlocked,
		"deliveries_completed": deliveries_completed,
		"parked_vehicles": parked_vehicles,
		"current_day": current_day,
		"current_weekday": current_weekday,
		"npc_memory": npc_memory,
		"selected_car_id": selected_car_id,
		"unlocked_cars": unlocked_cars,
		"car_configs": car_configs,
		"blown_cars": CarController._blown_cars,
		"race_records": race_records,
		"settings": settings,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	money = int(data.get("money", money))
	xp = int(data.get("xp", xp))
	rep_level = int(data.get("rep_level", 1 + int(xp / 1000)))
	best_drift_score = int(data.get("best_drift_score", 0))
	races_won = int(data.get("races_won", 0))
	pursuits_escaped = int(data.get("pursuits_escaped", 0))
	restaurant_job_accepted = bool(data.get("restaurant_job_accepted", false))
	peugeot_unlocked = bool(data.get("peugeot_unlocked", false))
	deliveries_completed = int(data.get("deliveries_completed", 0))
	if data.has("parked_vehicles") and typeof(data["parked_vehicles"]) == TYPE_DICTIONARY:
		parked_vehicles = data["parked_vehicles"]
		# Autos, die es nicht mehr gibt (z. B. entferntes GT-R), nicht wiederherstellen.
		for cid in parked_vehicles.keys():
			if not CAR_CATALOG.has(str(cid)):
				parked_vehicles.erase(cid)
	current_day = int(data.get("current_day", 1))
	current_weekday = posmod(int(data.get("current_weekday", 4)), 7)
	if data.has("npc_memory") and typeof(data["npc_memory"]) == TYPE_DICTIONARY:
		npc_memory = data["npc_memory"]
	# Alte gespeicherte Motorschäden verwerfen: Ein geladener Wagen mit
	# engine_blown=true fuhr sonst mit 0 U/min (nur Standgas-Sound) weiter.
	CarController._blown_cars.clear()
	if peugeot_unlocked and not unlocked_cars.has("peugeot_106_rallye"):
		unlocked_cars.append("peugeot_106_rallye")
	for _nid in ["subaru_wrx_sti", "huracan_falcon", "brabus_g700", "urus_absolut"]:
		if not unlocked_cars.has(_nid):
			unlocked_cars.append(_nid)
	if bool(data.get("story_v1", false)) and data.has("selected_car_id") and CAR_CATALOG.has(data["selected_car_id"]):
		selected_car_id = data["selected_car_id"]
	else:
		# Start fresh story progression on the E-Scooter!
		selected_car_id = "e_scooter"
	if data.has("car_configs") and typeof(data["car_configs"]) == TYPE_DICTIONARY:
		for cid in data["car_configs"].keys():
			if car_configs.has(cid) and typeof(data["car_configs"][cid]) == TYPE_DICTIONARY:
				for k in data["car_configs"][cid].keys():
					car_configs[cid][k] = data["car_configs"][cid][k]
	# Migrate any legacy invalid paint/underglow keys ("pearl_white" -> "arctic_pearl", "none" -> "off")
	for cid in car_configs.keys():
		if str(car_configs[cid].get("paint", "")) == "pearl_white":
			car_configs[cid]["paint"] = "arctic_pearl"
		if str(car_configs[cid].get("underglow", "")) == "none":
			car_configs[cid]["underglow"] = "off"
	if data.has("race_records") and typeof(data["race_records"]) == TYPE_DICTIONARY:
		race_records = data["race_records"]
	if data.has("settings") and typeof(data["settings"]) == TYPE_DICTIONARY:
		for k in data["settings"].keys():
			if settings.has(k):
				settings[k] = data["settings"][k]
	# Migrate so pure 2020 Ferrari F8 starts clean without extra bolted parts
	if not bool(data.get("perf_v4", false)):
		settings["ssr_enabled"] = true
		if car_configs.has("ferrari_f8_lbwk"):
			car_configs["ferrari_f8_lbwk"]["spoiler"] = "none"
			car_configs["ferrari_f8_lbwk"]["bodykit"] = "street_clean"
		save_game()
