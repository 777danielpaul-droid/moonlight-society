class_name NPCDatabase
extends RefCounted
## Living City Citizen Roster & Daily-Life Schedule Definitions.
## 14 persistent, named citizens across all roles (Mechanic, Car Dealer, Parts Trader,
## Street Racers / Rivals, Car Enthusiasts, Businesspeople, Tourists, Police, Delivery,
## Locals & Regulars) with 24h weekday/weekend & weather-aware schedules spanning both
## Altstadt and the expanded modern Suedstadt!

const WEEKDAY_NAMES: Array[String] = [
	"Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"
]
const WEEKDAY_SHORT: Array[String] = ["MO", "DI", "MI", "DO", "FR", "SA", "SO"]

# Named outdoor & indoor town anchors across Altstadt & Suedstadt
const PLACES: Dictionary = {
	"marktplatz":        {"label": "Marktplatz-Brunnen",       "pos": Vector3(-16.0, 0.04, 18.0),    "indoors": false},
	"lindenallee":       {"label": "Lindenallee",              "pos": Vector3(16.0, 0.04, 92.0),     "indoors": false},
	"meisterwerkstatt":  {"label": "Meisterwerkstatt Suedtor", "pos": Vector3(23.0, 0.04, 108.0),    "indoors": false},
	"seoul_lotus":       {"label": "Seoul Lotus Restaurant",   "pos": Vector3(-17.2, 0.18, 76.2),    "indoors": true},
	"cafe_lindenhof":    {"label": "Cafe Lindenhof",           "pos": Vector3(23.5, 0.18, 48.0),     "indoors": true},
	"tuning_lounge":     {"label": "Midnight Tuning Lounge",   "pos": Vector3(-124.0, 0.18, 92.0),   "indoors": true},
	"weinmarkt":         {"label": "Weinmarkt",                "pos": Vector3(-142.0, 0.04, 46.0),   "indoors": false},
	"alte_muehle":       {"label": "Alte Muehle Car-Meet-Hof", "pos": Vector3(128.0, 0.04, 126.0),   "indoors": false},
	"kirchplatz":        {"label": "Kirchplatz",               "pos": Vector3(-24.0, 0.04, -148.0),  "indoors": false},
	"skyline_plaza":     {"label": "Suedstadt Skyline-Platz",  "pos": Vector3(-24.0, 0.04, 1605.0),  "indoors": false},
	"skyline_bar":       {"label": "Skyline Bar & Lounge",     "pos": Vector3(44.0, 0.18, 1580.0),   "indoors": true},
	"skyline_galerie":   {"label": "Skyline Auto-Galerie",     "pos": Vector3(-144.0, 0.18, 1580.0), "indoors": true},
	"skyline_service":   {"label": "Skyline Motorsport",       "pos": Vector3(-148.0, 0.04, 1648.0), "indoors": false},
	"suedhafen":         {"label": "Suedhafen Promenade",      "pos": Vector3(18.0, 0.04, 1924.0),   "indoors": false},
	"nordtor_sued":      {"label": "Suedstadt Nordtor",        "pos": Vector3(-16.0, 0.04, 1252.0),  "indoors": false},
}


static func get_all_citizens() -> Array[Dictionary]:
	return [
		{
			"id": "tarik_mechanic",
			"name": "Tarik Kaya",
			"role": "Mechaniker",
			"role_id": "mechanic",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.79,
			"trait": "hilfsbereit",
			"jacket": Color(0.14, 0.34, 0.56), "pants": Color(0.14, 0.16, 0.20), "skin": Color(0.78, 0.60, 0.46), "hair": Color(0.20, 0.12, 0.07),
			"shelter": "tuning_lounge",
			"schedule": {"morning": "meisterwerkstatt", "midday": "meisterwerkstatt", "afternoon": "tuning_lounge", "evening": "skyline_bar", "night": "tuning_lounge"},
			"weekend_evening": "alte_muehle",
		},
		{
			"id": "marco_dealer",
			"name": "Marco Bellini",
			"role": "Autoverkaeufer",
			"role_id": "car_dealer",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.8,
			"trait": "geschaeftstuechtig",
			"jacket": Color(0.22, 0.18, 0.26), "pants": Color(0.10, 0.10, 0.13), "skin": Color(0.84, 0.67, 0.54), "hair": Color(0.14, 0.11, 0.09),
			"shelter": "skyline_galerie",
			"schedule": {"morning": "cafe_lindenhof", "midday": "skyline_galerie", "afternoon": "skyline_galerie", "evening": "skyline_bar", "night": "skyline_galerie"},
			"weekend_evening": "skyline_plaza",
		},
		{
			"id": "viktor_trader",
			"name": "Viktor Novak",
			"role": "Teile-Haendler",
			"role_id": "parts_trader",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.83,
			"trait": "geheimnisvoll",
			"jacket": Color(0.12, 0.13, 0.16), "pants": Color(0.15, 0.14, 0.18), "skin": Color(0.82, 0.68, 0.58), "hair": Color(0.66, 0.66, 0.68),
			"shelter": "tuning_lounge",
			"schedule": {"morning": "tuning_lounge", "midday": "tuning_lounge", "afternoon": "weinmarkt", "evening": "tuning_lounge", "night": "alte_muehle"},
			"weekend_evening": "skyline_plaza",
		},
		{
			"id": "kenji_racer",
			"name": "Kenji Sato",
			"role": "Strassenrennfahrer",
			"role_id": "street_racer",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.76,
			"trait": "ehrgeizig",
			"jacket": Color(0.82, 0.12, 0.22), "pants": Color(0.11, 0.12, 0.15), "skin": Color(0.86, 0.72, 0.58), "hair": Color(0.08, 0.08, 0.10),
			"shelter": "skyline_bar",
			"schedule": {"morning": "cafe_lindenhof", "midday": "tuning_lounge", "afternoon": "skyline_plaza", "evening": "alte_muehle", "night": "skyline_plaza"},
			"weekend_evening": "skyline_plaza",
		},
		{
			"id": "lena_enthusiast",
			"name": "Lena Hoffmann",
			"role": "Autoliebhaberin",
			"role_id": "car_enthusiast",
			"model_path": "res://assets/models/npc/npc_female1.glb",
			"model_height": 1.7,
			"outfit": "spiritvessel",
			"trait": "begeistert",
			"jacket": Color(0.10, 0.58, 0.54), "pants": Color(0.16, 0.18, 0.24), "skin": Color(0.88, 0.73, 0.62), "hair": Color(0.54, 0.34, 0.18),
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "cafe_lindenhof", "midday": "skyline_galerie", "afternoon": "alte_muehle", "evening": "alte_muehle", "night": "skyline_bar"},
			"weekend_evening": "alte_muehle",
		},
		{
			"id": "rico_drifter",
			"name": "Rico Morales",
			"role": "Drift-Rivale",
			"role_id": "street_racer",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.78,
			"trait": "provokant",
			"jacket": Color(0.46, 0.16, 0.68), "pants": Color(0.12, 0.12, 0.14), "skin": Color(0.74, 0.55, 0.42), "hair": Color(0.90, 0.78, 0.46),
			"shelter": "tuning_lounge",
			"schedule": {"morning": "seoul_lotus", "midday": "skyline_service", "afternoon": "suedhafen", "evening": "skyline_plaza", "night": "alte_muehle"},
			"weekend_evening": "alte_muehle",
		},
		{
			"id": "stefan_business",
			"name": "Stefan Weber",
			"role": "Geschaeftsmann",
			"role_id": "business",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.81,
			"trait": "gestresst",
			"jacket": Color(0.14, 0.18, 0.28), "pants": Color(0.12, 0.14, 0.20), "skin": Color(0.86, 0.72, 0.62), "hair": Color(0.32, 0.28, 0.24),
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "cafe_lindenhof", "midday": "skyline_plaza", "afternoon": "skyline_plaza", "evening": "skyline_bar", "night": "skyline_bar"},
			"weekend_evening": "seoul_lotus",
		},
		{
			"id": "chloe_tourist",
			"name": "Chloe Moreau",
			"role": "Touristin",
			"role_id": "tourist",
			"model_path": "res://assets/models/npc/npc_female1.glb",
			"model_height": 1.73,
			"outfit": "study_in_bloom",
			"trait": "neugierig",
			"jacket": Color(0.86, 0.56, 0.24), "pants": Color(0.22, 0.30, 0.44), "skin": Color(0.90, 0.76, 0.66), "hair": Color(0.88, 0.72, 0.40),
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "marktplatz", "midday": "cafe_lindenhof", "afternoon": "skyline_plaza", "evening": "seoul_lotus", "night": "skyline_bar"},
			"weekend_evening": "marktplatz",
		},
		{
			"id": "hanna_local",
			"name": "Hanna Lindner",
			"role": "Anwohnerin",
			"role_id": "resident",
			"model_path": "res://assets/models/npc/npc_female1.glb",
			"model_height": 1.68,
			"outfit": "dreamkeeper_plush",
			"trait": "freundlich",
			"jacket": Color(0.28, 0.48, 0.34), "pants": Color(0.20, 0.20, 0.24), "skin": Color(0.88, 0.74, 0.64), "hair": Color(0.66, 0.24, 0.12),
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "cafe_lindenhof", "midday": "marktplatz", "afternoon": "lindenallee", "evening": "seoul_lotus", "night": "lindenallee"},
			"weekend_evening": "cafe_lindenhof",
		},
		{
			"id": "brenner_police",
			"name": "Kommissar Brenner",
			"role": "Polizist",
			"role_id": "police",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.84,
			"trait": "pflichtbewusst",
			"jacket": Color(0.08, 0.16, 0.36), "pants": Color(0.07, 0.10, 0.20), "skin": Color(0.84, 0.68, 0.58), "hair": Color(0.24, 0.22, 0.20),
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "marktplatz", "midday": "nordtor_sued", "afternoon": "lindenallee", "evening": "skyline_plaza", "night": "nordtor_sued"},
			"weekend_evening": "skyline_plaza",
		},
		{
			"id": "mika_courier",
			"name": "Mika Park",
			"role": "Lieferfahrer",
			"role_id": "delivery",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.74,
			"trait": "entspannt",
			"jacket": Color(0.88, 0.32, 0.18), "pants": Color(0.16, 0.17, 0.20), "skin": Color(0.85, 0.71, 0.57), "hair": Color(0.58, 0.24, 0.10),
			"shelter": "seoul_lotus",
			"schedule": {"morning": "seoul_lotus", "midday": "lindenallee", "afternoon": "seoul_lotus", "evening": "seoul_lotus", "night": "skyline_bar"},
			"weekend_evening": "seoul_lotus",
		},
		{
			"id": "svenja_regular",
			"name": "Svenja Brandt",
			"role": "Stammkundin",
			"role_id": "regular",
			"model_path": "res://assets/models/npc/npc_female1.glb",
			"model_height": 1.71,
			"outfit": "candlelit_revelry",
			"trait": "gespraechig",
			"jacket": Color(0.68, 0.22, 0.42), "pants": Color(0.16, 0.16, 0.20), "skin": Color(0.89, 0.75, 0.65), "hair": Color(0.22, 0.14, 0.10),
			"shelter": "seoul_lotus",
			"schedule": {"morning": "cafe_lindenhof", "midday": "seoul_lotus", "afternoon": "weinmarkt", "evening": "skyline_bar", "night": "seoul_lotus"},
			"weekend_evening": "skyline_bar",
		},
		{
			"id": "nadia_architect",
			"name": "Nadia Al-Mansoor",
			"role": "Stadtplanerin",
			"role_id": "business",
			"model_path": "res://assets/models/npc/npc_female1.glb",
			"model_height": 1.76,
			"outfit": "butterfly_resplendence",
			"trait": "visionaer",
			"jacket": Color(0.76, 0.74, 0.70), "pants": Color(0.16, 0.18, 0.22), "skin": Color(0.76, 0.58, 0.45), "hair": Color(0.10, 0.08, 0.08),
			"shelter": "skyline_galerie",
			"schedule": {"morning": "skyline_plaza", "midday": "skyline_galerie", "afternoon": "suedhafen", "evening": "skyline_bar", "night": "skyline_bar"},
			"weekend_evening": "skyline_bar",
		},
		{
			"id": "heinrich_local",
			"name": "Opa Heinrich",
			"role": "Oldtimer-Fan",
			"role_id": "regular",
			"model_path": "res://assets/models/npc/npc_male.glb",
			"model_height": 1.73,
			"trait": "warmherzig",
			"jacket": Color(0.42, 0.34, 0.24), "pants": Color(0.22, 0.20, 0.18), "skin": Color(0.86, 0.72, 0.62), "hair": Color(0.82, 0.82, 0.84),
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "marktplatz", "midday": "cafe_lindenhof", "afternoon": "meisterwerkstatt", "evening": "cafe_lindenhof", "night": "cafe_lindenhof"},
			"weekend_evening": "marktplatz",
		},
		{
			"id": "ivy_local",
			"name": "Ivy",
			"role": "Kleine Schwester",
			"role_id": "walker",
			"trait": "chillig",
			"jacket": Color(0.62, 0.38, 0.72), "pants": Color(0.20, 0.18, 0.26),
			"skin": Color(0.92, 0.76, 0.68), "hair": Color(0.16, 0.12, 0.20),
			"model_path": "res://assets/models/npc/ivy_vrm.glb",
			"model_height": 1.57,
			"wander_group": "kids",
			"group_slot": 7,
			"friends": ["special_kleiner_bob", "special_kleine_lilly"],
			"wander_radius": 7.5,
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "lindenallee", "midday": "marktplatz", "afternoon": "lindenallee", "evening": "marktplatz", "night": "lindenallee"},
			"weekend_evening": "marktplatz",
		},
		# --- SPECIAL FEMALE CHARACTERS (eigene 3D-Modelle, fuer spaetere Story-Inhalte reserviert) ---
		# Die .glb-Dateien liegen in res://assets/models/special/
		{
			"id": "special_kiki",
			"name": "Kiki",
			"role": "Special Female Character",
			"role_id": "walker",
			"trait": "chillig",
			"special": true,
			"jacket": Color(0.62, 0.38, 0.72), "pants": Color(0.20, 0.18, 0.26),
			"skin": Color(0.92, 0.76, 0.68), "hair": Color(0.16, 0.12, 0.20),
			"model_path": "res://assets/models/special/kiki.glb",
			"model_height": 1.65,
			"wander_radius": 3.0,
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "marktplatz", "midday": "marktplatz", "afternoon": "marktplatz", "evening": "marktplatz", "night": "marktplatz"},
			"weekend_evening": "marktplatz",
		},
		{
			"id": "special_kleiner_bob",
			"name": "Kleiner Bob",
			"role": "Kind",
			"role_id": "walker",
			"trait": "chillig",
			"special": true,
			"jacket": Color(0.62, 0.38, 0.72), "pants": Color(0.20, 0.18, 0.26),
			"skin": Color(0.92, 0.76, 0.68), "hair": Color(0.16, 0.12, 0.20),
			"model_path": "res://assets/models/special/kleiner_bob.glb",
			"model_height": 1.55,
			"wander_group": "kids",
			"group_slot": 7,
			"friends": ["ivy_local", "special_kleine_lilly"],
			"shelter": "cafe_lindenhof",
			"schedule": {"morning": "lindenallee", "midday": "marktplatz", "afternoon": "marktplatz", "evening": "marktplatz", "night": "lindenallee"},
			"weekend_evening": "marktplatz",
		},
		{
			"id": "special_kleine_lilly",
			"name": "Kleine Lilly",
			"role": "Kind",
			"role_id": "walker",
			"trait": "freundlich",
			"special": true,
			"jacket": Color(0.62, 0.38, 0.72), "pants": Color(0.20, 0.18, 0.26),
			"skin": Color(0.92, 0.76, 0.68), "hair": Color(0.16, 0.12, 0.20),
			"model_path": "res://assets/models/special/kleine_lilly.glb",
			"model_height": 1.50,
			"wander_group": "kids",
			"group_slot": 7,
			"friends": ["special_kleiner_bob", "ivy_local"],
			"schedule": {"morning": "lindenallee", "midday": "marktplatz", "afternoon": "marktplatz", "evening": "marktplatz", "night": "lindenallee"},
			"weekend_evening": "marktplatz",
			"shelter": "cafe_lindenhof",
		},
	]


static func get_time_slot(hour: float) -> String:
	var h := fposmod(hour, 24.0)
	if h >= 6.0 and h < 11.0:
		return "morning"
	elif h >= 11.0 and h < 14.5:
		return "midday"
	elif h >= 14.5 and h < 18.5:
		return "afternoon"
	elif h >= 18.5 and h < 22.5:
		return "evening"
	return "night"


static func resolve_schedule(npc_def: Dictionary, hour: float, weekday_idx: int, weather_id: String, venues_ref: WalkableVenues, slot_offset: int) -> Dictionary:
	var slot := get_time_slot(hour)
	var is_weekend := (weekday_idx >= 5)
	var sched: Dictionary = npc_def["schedule"]
	var place_id: String = str(sched.get(slot, "marktplatz"))
	if is_weekend and (slot == "evening" or slot == "afternoon") and npc_def.has("weekend_evening"):
		place_id = str(npc_def["weekend_evening"])

	var pinfo: Dictionary = PLACES.get(place_id, PLACES["marktplatz"])
	var is_indoors: bool = bool(pinfo["indoors"])
	var raining := (weather_id == "rain" or weather_id == "storm")
	var activity := _activity_for(str(npc_def["role_id"]), slot, is_indoors, raining)

	# Rain/storm shelter reaction: non-police/non-racer outdoor citizens move indoors into nearby cafes/bars/lounges!
	if raining and not is_indoors and str(npc_def["role_id"]) != "police":
		var sh_id: String = str(npc_def.get("shelter", "cafe_lindenhof"))
		if PLACES.has(sh_id):
			place_id = sh_id
			pinfo = PLACES[place_id]
			is_indoors = bool(pinfo["indoors"])
			activity = "wartet im Trockenen ab (Regen)"

	var base_pos: Vector3 = _spot_for(place_id, pinfo, is_indoors, venues_ref, slot_offset)

	return {
		"place_id": place_id,
		"place_label": str(pinfo["label"]),
		"pos": base_pos,
		"indoors": is_indoors,
		"activity": activity,
	}


static func _activity_for(role_id: String, slot: String, indoors: bool, raining: bool) -> String:
	if raining and indoors:
		return "trinkt etwas Warmes im Trockenen"
	match role_id:
		"mechanic":
			return "schraubt an Motoren" if (slot == "morning" or slot == "midday") else ("fachsimpelt ueber Tuning" if indoors else "macht Feierabend")
		"car_dealer":
			return "trinkt Morgen-Espresso" if slot == "morning" else ("praesentiert Fahrzeuge" if indoors else "knuepft Kontakte")
		"parts_trader":
			return "sortiert seltene Tuningteile" if indoors else "haelt Ausschau nach Kaeufern"
		"street_racer":
			return "wartet auf spontane Rennen" if (slot == "evening" or slot == "night") else "checkt sein Setup"
		"car_enthusiast":
			return "organisiert ein Car Meet" if (slot == "afternoon" or slot == "evening") else "bewundert Autos"
		"police":
			return "ueberwacht den Verkehr"
		"delivery":
			return "wartet auf naechste Tour" if indoors else "macht kurze Lieferpause"
		"business":
			return "auf dem Weg ins Buero" if slot == "morning" else ("entspannt nach Feierabend" if (slot == "evening" or slot == "night") else "im Geschaeftstermin")
		"tourist":
			return "fotografiert die Skyline & Altstadt"
		"walker":
			return "schlendert gemuetlich durch die Stadt" if not indoors else "ruht sich kurz im Cafe aus"
		_:
			return "geniesst die Atmosphaere"


## Stellplatz an einem Ort (gleiche Logik wie bisher in resolve_schedule, jetzt wiederverwendbar).
static func _spot_for(place_id: String, pinfo: Dictionary, is_indoors: bool, venues_ref: WalkableVenues, slot_offset: int) -> Vector3:
	var base_pos: Vector3 = pinfo["pos"]
	if venues_ref and venues_ref.venues.has(place_id):
		var vspots: Array = venues_ref.venues[place_id]["spots"]
		if not vspots.is_empty():
			base_pos = vspots[slot_offset % vspots.size()]
	elif not is_indoors:
		var ang := float(slot_offset) * 1.45
		base_pos += Vector3(cos(ang) * 2.4, 0.0, sin(ang) * 2.4)
	else:
		# Seoul Lotus interior spread
		var ang_i := float(slot_offset) * 1.8
		base_pos += Vector3(cos(ang_i) * 1.5, 0.0, sin(ang_i) * 1.3)
	return base_pos


## Ort laut klassischem Tagesplan (wird von der Society-Simulation als Routine-Vorliebe genutzt).
static func scheduled_place_id(npc_def: Dictionary, hour: float, weekday_idx: int) -> String:
	var slot := get_time_slot(hour)
	var sched: Dictionary = npc_def["schedule"]
	var place_id: String = str(sched.get(slot, "marktplatz"))
	if weekday_idx >= 5 and (slot == "evening" or slot == "afternoon") and npc_def.has("weekend_evening"):
		place_id = str(npc_def["weekend_evening"])
	return place_id


## Baut aus einer Absicht der Society-Simulation einen Schedule-Eintrag im gleichen Format wie resolve_schedule.
static func resolve_for_intent(intent: Dictionary, venues_ref: WalkableVenues, slot_offset: int) -> Dictionary:
	var place_id: String = str(intent.get("place_id", "marktplatz"))
	if not PLACES.has(place_id):
		place_id = "marktplatz"
	var pinfo: Dictionary = PLACES[place_id]
	var is_indoors: bool = bool(pinfo["indoors"])
	return {
		"place_id": place_id,
		"place_label": str(pinfo["label"]),
		"pos": _spot_for(place_id, pinfo, is_indoors, venues_ref, slot_offset),
		"indoors": is_indoors,
		"activity": str(intent.get("activity", "geniesst die Atmosphaere")),
		"hidden": bool(intent.get("hidden", false)),
	}


## Startbeziehungen zwischen den Buergern (Beziehungsgraph der Society-Simulation). Die friends-Listen in den
## Definitionen (Kinderguppe) kommen zusaetzlich dazu. "rev" ueberschreibt Werte fuer die Rueckrichtung b -> a.
## Zwei Freundeskreise (Car-Szene, Nachbarschaft) sind ueber wenige Bruecken verbunden, damit sich Gerede
## ausbreiten kann, aber nicht ueberall gleichzeitig ankommt.
static func get_social_ties() -> Array[Dictionary]:
	var f := {"kind": "friend", "fam": 0.7, "aff": 0.6, "trust": 0.7}
	var p := {"kind": "professional", "fam": 0.4, "aff": 0.2, "trust": 0.5}
	var k := {"kind": "", "fam": 0.35, "aff": 0.25, "trust": 0.4}
	var out: Array[Dictionary] = []
	for t in [
		# Car-Szene
		["tarik_mechanic", "kenji_racer", f], ["tarik_mechanic", "lena_enthusiast", f],
		["tarik_mechanic", "viktor_trader", p], ["tarik_mechanic", "heinrich_local", f],
		["lena_enthusiast", "kenji_racer", k], ["lena_enthusiast", "marco_dealer", f],
		["marco_dealer", "viktor_trader", p], ["marco_dealer", "kenji_racer", k],
		# Suedstadt / Business
		["marco_dealer", "nadia_architect", f], ["marco_dealer", "stefan_business", p],
		["stefan_business", "nadia_architect", p], ["brenner_police", "stefan_business", k],
		# Nachbarschaft Altstadt
		["hanna_local", "svenja_regular", f], ["hanna_local", "heinrich_local", f],
		["svenja_regular", "heinrich_local", k], ["svenja_regular", "mika_courier", f],
		["chloe_tourist", "hanna_local", k], ["brenner_police", "heinrich_local", k],
		# Bruecken zwischen den Vierteln
		["svenja_regular", "nadia_architect", k], ["chloe_tourist", "nadia_architect", k],
	]:
		var d: Dictionary = (t[2] as Dictionary).duplicate()
		d["a"] = t[0]
		d["b"] = t[1]
		out.append(d)
	out.append({"a": "kenji_racer", "b": "rico_drifter", "kind": "rival", "fam": 0.6, "aff": -0.25, "trust": 0.25,
		"rivalry": 0.5, "rev": {"rivalry": 0.65, "aff": -0.4}})
	return out
