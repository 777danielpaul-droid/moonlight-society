class_name NPCMind
extends RefCounted
## Innenleben eines Buergers der Society-Simulation (Phase 1):
## Persoenlichkeit, Beduerfnisse, Geld, Ziele, aktuelle Absicht und Entscheidungs-Historie.
## Reine Daten + (De-)Serialisierung. Die Entscheidungslogik liegt in UtilityBrain.

const TRAIT_IDS: Array[String] = [
	"sociability", "diligence", "ambition", "risk", "agreeableness", "curiosity", "temper", "honesty",
]

const TRAIT_LABELS: Dictionary = {
	"sociability": "Geselligkeit",
	"diligence": "Fleiss",
	"ambition": "Ehrgeiz",
	"risk": "Risikobereitschaft",
	"agreeableness": "Vertraeglichkeit",
	"curiosity": "Neugier",
	"temper": "Temperament",
	"honesty": "Ehrlichkeit",
}

## Das Charakter-Stichwort aus der NPCDatabase wird in eine Persoenlichkeit uebersetzt
## (nicht genannte Eigenschaften starten bei 0.5, dazu kommt ein fester Zufallsversatz je NPC).
const TRAIT_PROFILES: Dictionary = {
	"hilfsbereit": {"agreeableness": 0.85, "sociability": 0.65, "honesty": 0.7, "diligence": 0.65},
	"geschaeftstuechtig": {"ambition": 0.85, "diligence": 0.7, "honesty": 0.35, "risk": 0.55, "sociability": 0.6},
	"geheimnisvoll": {"sociability": 0.25, "risk": 0.7, "honesty": 0.3, "curiosity": 0.6, "agreeableness": 0.4},
	"ehrgeizig": {"ambition": 0.9, "risk": 0.8, "temper": 0.6, "diligence": 0.6, "agreeableness": 0.35},
	"begeistert": {"sociability": 0.85, "curiosity": 0.8, "agreeableness": 0.7, "diligence": 0.45},
	"provokant": {"agreeableness": 0.15, "temper": 0.85, "risk": 0.85, "sociability": 0.6, "honesty": 0.4},
	"gestresst": {"diligence": 0.85, "temper": 0.65, "ambition": 0.6, "sociability": 0.35},
	"neugierig": {"curiosity": 0.95, "sociability": 0.65, "risk": 0.5, "diligence": 0.35},
	"freundlich": {"agreeableness": 0.85, "sociability": 0.75, "honesty": 0.75, "temper": 0.2},
	"pflichtbewusst": {"diligence": 0.95, "honesty": 0.9, "risk": 0.2, "agreeableness": 0.55, "ambition": 0.55},
	"entspannt": {"diligence": 0.3, "temper": 0.15, "ambition": 0.3, "agreeableness": 0.7},
	"gespraechig": {"sociability": 0.95, "agreeableness": 0.6, "curiosity": 0.6, "diligence": 0.4},
	"visionaer": {"ambition": 0.8, "curiosity": 0.9, "diligence": 0.6, "risk": 0.55},
	"warmherzig": {"agreeableness": 0.95, "sociability": 0.7, "honesty": 0.85, "temper": 0.1, "ambition": 0.2, "risk": 0.15},
	"chillig": {"diligence": 0.2, "temper": 0.15, "ambition": 0.25, "curiosity": 0.55, "agreeableness": 0.65},
}

## owl = Nachteulen-Faktor (0 = Fruehaufsteher, 1 = Nachtmensch), passive = Einkommen ohne Job pro Stunde.
const ROLE_PROFILES: Dictionary = {
	"mechanic": {"works": true, "income": 24.0, "passive": 0.0, "cash": 900.0, "owl": 0.35, "interests": ["cars", "craft"]},
	"car_dealer": {"works": true, "income": 34.0, "passive": 0.0, "cash": 2500.0, "owl": 0.55, "interests": ["cars", "nightlife", "business"]},
	"parts_trader": {"works": true, "income": 30.0, "passive": 0.0, "cash": 1800.0, "owl": 0.8, "interests": ["cars", "nightlife"]},
	"street_racer": {"works": true, "income": 18.0, "passive": 0.0, "cash": 700.0, "owl": 0.9, "interests": ["cars", "nightlife", "thrill"]},
	"car_enthusiast": {"works": true, "income": 18.0, "passive": 0.0, "cash": 600.0, "owl": 0.7, "interests": ["cars", "culture", "social"]},
	"business": {"works": true, "income": 40.0, "passive": 0.0, "cash": 3000.0, "owl": 0.35, "interests": ["business", "nightlife", "culture"]},
	"police": {"works": true, "income": 26.0, "passive": 0.0, "cash": 1200.0, "owl": 0.8, "interests": ["social", "food"]},
	"delivery": {"works": true, "income": 20.0, "passive": 0.0, "cash": 500.0, "owl": 0.55, "interests": ["food", "cars"]},
	"tourist": {"works": false, "income": 0.0, "passive": 6.0, "cash": 1400.0, "owl": 0.5, "interests": ["culture", "walks", "food"]},
	"resident": {"works": false, "income": 0.0, "passive": 7.0, "cash": 800.0, "owl": 0.3, "interests": ["walks", "food", "social"]},
	"regular": {"works": false, "income": 0.0, "passive": 7.0, "cash": 500.0, "owl": 0.4, "interests": ["food", "social", "cars"]},
	"walker": {"works": false, "income": 0.0, "passive": 6.0, "cash": 400.0, "owl": 0.5, "interests": ["walks", "culture"]},
}

## rate = Fortschritt pro Spielstunde, in der die Aktivitaet zum Ziel passt (1.0 = erreicht).
const GOAL_POOL: Dictionary = {
	"build_reputation_shop": {"label": "Werkstatt-Ruf ausbauen", "tags": ["work", "craft"], "weight": 0.9, "rate": 0.012},
	"own_project_car": {"label": "Eigenes Tuning-Projekt voranbringen", "tags": ["cars", "craft"], "weight": 0.8, "rate": 0.010},
	"win_scene": {"label": "In der Szene einen Namen machen", "tags": ["thrill", "cars", "nightlife"], "weight": 1.0, "rate": 0.010},
	"save_for_build": {"label": "Geld fuer den naechsten Umbau sparen", "tags": ["work"], "weight": 0.8, "rate": 0.010},
	"grow_meets": {"label": "Die Car-Meet-Szene vergroessern", "tags": ["social", "cars"], "weight": 0.9, "rate": 0.012},
	"career": {"label": "Karriere vorantreiben", "tags": ["work", "business"], "weight": 1.0, "rate": 0.010},
	"discover_city": {"label": "Die Stadt entdecken", "tags": ["culture", "walks"], "weight": 1.0, "rate": 0.014},
	"know_neighbors": {"label": "Die Nachbarschaft kennenlernen", "tags": ["social", "walks"], "weight": 0.8, "rate": 0.012},
	"keep_order": {"label": "Fuer Ordnung sorgen", "tags": ["work", "order"], "weight": 0.9, "rate": 0.010},
	"more_tours": {"label": "Mehr Touren schaffen", "tags": ["work", "food"], "weight": 0.8, "rate": 0.010},
	"favorite_spots": {"label": "Die Stammplaetze pflegen", "tags": ["food", "social"], "weight": 0.7, "rate": 0.012},
	"find_places": {"label": "Neue Lieblingsorte finden", "tags": ["walks", "culture"], "weight": 0.8, "rate": 0.012},
	"expand_business": {"label": "Das Geschaeft ausbauen", "tags": ["work", "business", "cars"], "weight": 1.0, "rate": 0.010},
	"network": {"label": "Kontakte knuepfen", "tags": ["social", "business", "nightlife"], "weight": 0.8, "rate": 0.012},
	"classic_cars": {"label": "Mit anderen ueber Autos fachsimpeln", "tags": ["cars", "culture"], "weight": 0.8, "rate": 0.012},
}

const GOAL_ROLE: Dictionary = {
	"mechanic": ["build_reputation_shop", "own_project_car", "network"],
	"car_dealer": ["expand_business", "network", "career"],
	"parts_trader": ["expand_business", "network", "own_project_car"],
	"street_racer": ["win_scene", "save_for_build", "own_project_car"],
	"car_enthusiast": ["grow_meets", "own_project_car", "network"],
	"business": ["career", "network", "discover_city"],
	"police": ["keep_order", "career", "know_neighbors"],
	"delivery": ["more_tours", "save_for_build", "favorite_spots"],
	"tourist": ["discover_city", "find_places", "favorite_spots"],
	"resident": ["know_neighbors", "find_places", "favorite_spots"],
	"regular": ["favorite_spots", "classic_cars", "know_neighbors"],
	"walker": ["find_places", "discover_city", "know_neighbors"],
}

const MAX_HISTORY := 40
const SAVED_HISTORY := 20

var id: String = ""
var display_name: String = ""
var role_id: String = ""
var traits: Dictionary = {}
var chronotype: float = 0.5
var needs: Dictionary = {}
var cash: float = 0.0
var income: float = 0.0
var passive_income: float = 0.0
var home_place: String = ""
var work_place: String = ""
var interests: Array[String] = []
var goals: Array[Dictionary] = []
var goals_completed: int = 0
var intent: Dictionary = {}
var next_decision_stamp: int = 0
var worked_h: float = 0.0
var worked_day: int = -1
var place_since: int = 0
var recent_places: Array[String] = []
var history: Array[Dictionary] = []


static func new_goal(goal_id: String) -> Dictionary:
	var g: Dictionary = GOAL_POOL.get(goal_id, GOAL_POOL["find_places"])
	return {
		"id": goal_id,
		"label": str(g["label"]),
		"tags": (g["tags"] as Array).duplicate(),
		"weight": float(g["weight"]),
		"rate": float(g["rate"]),
		"progress": 0.0,
	}


static func goal_matches(goal: Dictionary, action: String, place_tags: Array) -> bool:
	if action == "sleep" or action == "relax":
		return false
	var gtags: Array = goal["tags"]
	return gtags.has(action) or SimActions.overlap_count(gtags, place_tags) > 0


func money_value() -> float:
	return clampf(cash / 10.0, 0.0, 100.0)


static func from_def(def: Dictionary) -> NPCMind:
	var m := NPCMind.new()
	m.id = str(def["id"])
	m.display_name = str(def.get("name", m.id))
	m.role_id = str(def.get("role_id", "resident"))

	var r := RandomNumberGenerator.new()
	r.seed = hash(m.id)

	var prof: Dictionary = TRAIT_PROFILES.get(str(def.get("trait", "")), {})
	for t in TRAIT_IDS:
		var base: float = float(prof.get(t, 0.5))
		m.traits[t] = snappedf(clampf(base + r.randf_range(-0.12, 0.12), 0.02, 0.98), 0.001)

	var role: Dictionary = ROLE_PROFILES.get(m.role_id, ROLE_PROFILES["resident"])
	m.chronotype = snappedf(clampf(float(role["owl"]) + r.randf_range(-0.08, 0.08), 0.0, 1.0), 0.001)
	m.income = float(role["income"])
	m.passive_income = float(role["passive"])
	m.cash = snappedf(float(role["cash"]) * r.randf_range(0.8, 1.25), 1.0)
	m.interests.assign(role["interests"])

	var sched: Dictionary = def.get("schedule", {})
	m.home_place = str(def.get("shelter", "cafe_lindenhof"))
	m.work_place = str(sched.get("midday", "")) if bool(role["works"]) else ""

	for need in SimActions.NEED_IDS:
		m.needs[need] = snappedf(r.randf_range(55.0, 95.0), 0.1)

	# Zwei Ziele aus dem Rollen-Pool, deterministisch gemischt.
	var pool: Array = (GOAL_ROLE.get(m.role_id, GOAL_ROLE["resident"]) as Array).duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var tmp: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for k in range(mini(2, pool.size())):
		m.goals.append(new_goal(str(pool[k])))
	return m


## Ersetzt ein erreichtes Ziel durch ein neues. Gibt das Label des alten Ziels zurueck.
func replace_goal(index: int, rng: RandomNumberGenerator) -> String:
	var old_label := str(goals[index]["label"])
	var held: Array[String] = []
	for g in goals:
		held.append(str(g["id"]))
	var options: Array[String] = []
	var role_pool: Array = GOAL_ROLE.get(role_id, GOAL_ROLE["resident"])
	for gid in role_pool:
		if not held.has(str(gid)):
			options.append(str(gid))
	if options.is_empty():
		for gid in GOAL_POOL:
			if not held.has(str(gid)):
				options.append(str(gid))
	goals_completed += 1
	if options.is_empty():
		goals[index]["progress"] = 0.0
	else:
		goals[index] = new_goal(options[rng.randi_range(0, options.size() - 1)])
	return old_label


func to_dict() -> Dictionary:
	var hist: Array = []
	for i in range(maxi(0, history.size() - SAVED_HISTORY), history.size()):
		hist.append(history[i])
	return {
		"id": id,
		"traits": traits,
		"chronotype": chronotype,
		"needs": needs,
		"cash": cash,
		"income": income,
		"passive_income": passive_income,
		"home_place": home_place,
		"work_place": work_place,
		"interests": interests,
		"goals": goals,
		"goals_completed": goals_completed,
		"intent": intent,
		"next_decision_stamp": next_decision_stamp,
		"worked_h": worked_h,
		"worked_day": worked_day,
		"place_since": place_since,
		"recent_places": recent_places,
		"history": hist,
	}


## Baut einen NPC aus der Definition und ueberschreibt ihn mit gespeichertem Zustand.
## Persoenlichkeit und Lebenssituation werden aus dem Speicherstand uebernommen und nie neu gewuerfelt.
static func from_saved(def: Dictionary, data: Dictionary) -> NPCMind:
	var m := from_def(def)
	var tr: Dictionary = data.get("traits", {})
	for t in TRAIT_IDS:
		if tr.has(t):
			m.traits[t] = float(tr[t])
	m.chronotype = float(data.get("chronotype", m.chronotype))
	var nd: Dictionary = data.get("needs", {})
	for need in SimActions.NEED_IDS:
		if nd.has(need):
			m.needs[need] = float(nd[need])
	m.cash = float(data.get("cash", m.cash))
	m.income = float(data.get("income", m.income))
	m.passive_income = float(data.get("passive_income", m.passive_income))
	m.home_place = str(data.get("home_place", m.home_place))
	m.work_place = str(data.get("work_place", m.work_place))
	if data.has("interests"):
		m.interests.assign(data["interests"])
	var gs: Array = data.get("goals", [])
	if not gs.is_empty():
		m.goals.clear()
		for g in gs:
			var gd: Dictionary = g
			m.goals.append({
				"id": str(gd.get("id", "")),
				"label": str(gd.get("label", "")),
				"tags": (gd.get("tags", []) as Array).duplicate(),
				"weight": float(gd.get("weight", 1.0)),
				"rate": float(gd.get("rate", 0.01)),
				"progress": float(gd.get("progress", 0.0)),
			})
	m.goals_completed = int(data.get("goals_completed", 0))
	var it: Dictionary = data.get("intent", {})
	if not it.is_empty():
		m.intent = {
			"action": str(it.get("action", "relax")),
			"place_id": str(it.get("place_id", "")),
			"activity": str(it.get("activity", "")),
			"hidden": bool(it.get("hidden", false)),
			"since": int(it.get("since", 0)),
			"why": str(it.get("why", "")),
			"score": float(it.get("score", 0.0)),
		}
	m.next_decision_stamp = int(data.get("next_decision_stamp", 0))
	m.worked_h = float(data.get("worked_h", 0.0))
	m.worked_day = int(data.get("worked_day", -1))
	m.place_since = int(data.get("place_since", 0))
	if data.has("recent_places"):
		m.recent_places.assign(data["recent_places"])
	for h in (data.get("history", []) as Array):
		var hd: Dictionary = h
		hd["stamp"] = int(hd.get("stamp", 0))
		m.history.append(hd)
	return m
