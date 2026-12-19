class_name SimActions
extends RefCounted
## Aktionskatalog, Ortseigenschaften und Beduerfnis-Konstanten der Society-Simulation (Phase 1).
## Reine Daten + kleine Helfer, keine Spiellogik.

const NEED_IDS: Array[String] = ["energy", "hunger", "social", "fun"]

const NEED_LABELS: Dictionary = {
	"energy": "Energie",
	"hunger": "Hunger",
	"social": "Geselligkeit",
	"fun": "Spass",
	"money": "Geld",
}

## Veraenderung pro Spielstunde, wenn eine Aktion nichts anderes vorgibt
## (Skala 0..100, 100 = voellig zufrieden).
const BASE_DELTA: Dictionary = {"energy": -4.2, "hunger": -5.5, "social": -2.5, "fun": -2.5}

## Groesste realistisch erreichbare Rate je Beduerfnis: normiert den Nutzen verschiedener Aktionen.
const MAX_RATE: Dictionary = {"energy": 13.0, "hunger": 80.0, "social": 30.0, "fun": 28.0}

const LIVING_COST_PER_HOUR := 2.5
## Vermoegensabhaengiger Lebensstil: wer mehr hat, gibt mehr aus (verhindert endloses Anhaeufen).
const WEALTH_COST_FACTOR := 0.001
## Ausgaben beim Essen/Ausgehen laufen pro Stunde (Faktor auf den typischen Betrag eines Besuchs).
const SPEND_RATE := 1.0

const ACTIONS: Dictionary = {
	"work": {"label": "Arbeiten", "delta": {"energy": -5.5, "hunger": -6.0, "social": -1.5, "fun": -3.5}},
	"sleep": {"label": "Schlafen", "delta": {"energy": 13.0, "hunger": -3.0, "social": -1.5, "fun": -1.0}},
	"eat": {"label": "Essen", "delta": {"hunger": 80.0, "energy": -2.0, "social": 3.0, "fun": 2.0}},
	"socialize": {"label": "Leute treffen", "delta": {"energy": -4.5, "social": 30.0, "fun": 10.0}},
	"hobby": {"label": "Hobby", "delta": {"energy": -4.5, "social": -1.0, "fun": 28.0}},
	"relax": {"label": "Entspannen", "delta": {"energy": -2.5, "fun": -1.5}},
}

## Orte der Stadt (IDs entsprechen NPCDatabase.PLACES) mit Tags und typischen Ausgaben pro Besuch.
const PLACE_INFO: Dictionary = {
	"marktplatz": {"tags": ["walks", "social", "culture"], "spend": 0.0},
	"lindenallee": {"tags": ["walks", "social"], "spend": 0.0},
	"meisterwerkstatt": {"tags": ["cars", "craft"], "spend": 0.0},
	"seoul_lotus": {"tags": ["food", "social"], "spend": 14.0},
	"cafe_lindenhof": {"tags": ["food", "social", "culture"], "spend": 8.0},
	"tuning_lounge": {"tags": ["cars", "nightlife", "social"], "spend": 6.0},
	"weinmarkt": {"tags": ["food", "social", "culture"], "spend": 9.0},
	"alte_muehle": {"tags": ["cars", "nightlife", "social", "thrill"], "spend": 0.0},
	"kirchplatz": {"tags": ["culture", "walks"], "spend": 0.0},
	"skyline_plaza": {"tags": ["social", "walks", "business", "nightlife"], "spend": 0.0},
	"skyline_bar": {"tags": ["nightlife", "social", "food"], "spend": 16.0},
	"skyline_galerie": {"tags": ["cars", "culture", "business"], "spend": 0.0},
	"skyline_service": {"tags": ["cars", "craft"], "spend": 0.0},
	"suedhafen": {"tags": ["walks", "culture", "social"], "spend": 0.0},
	"nordtor_sued": {"tags": ["order"], "spend": 0.0},
}

const WORK_TEXTS: Dictionary = {
	"mechanic": "schraubt an Motoren",
	"car_dealer": "praesentiert Fahrzeuge",
	"parts_trader": "sortiert seltene Tuningteile",
	"street_racer": "jobbt in der Werkstatt und checkt sein Setup",
	"car_enthusiast": "betreut Besucher in der Galerie",
	"business": "ist im Geschaeftstermin",
	"police": "ueberwacht den Verkehr",
	"delivery": "faehrt Lieferungen aus",
}


static func place_tags(place_id: String) -> Array:
	var info: Dictionary = PLACE_INFO.get(place_id, {})
	return info.get("tags", [])


static func place_spend(place_id: String) -> float:
	var info: Dictionary = PLACE_INFO.get(place_id, {})
	return float(info.get("spend", 0.0))


static func place_label(place_id: String) -> String:
	var info: Dictionary = NPCDatabase.PLACES.get(place_id, {})
	return str(info.get("label", place_id))


static func is_indoors(place_id: String) -> bool:
	var info: Dictionary = NPCDatabase.PLACES.get(place_id, {})
	return bool(info.get("indoors", false))


## Netto-Rate (Punkte pro Spielstunde) einer Aktion fuer ein Beduerfnis.
static func rate_for(action: String, need: String) -> float:
	var def: Dictionary = ACTIONS.get(action, {})
	var delta: Dictionary = def.get("delta", {})
	return float(delta.get(need, BASE_DELTA.get(need, 0.0)))


static func overlap_count(a: Array, b: Array) -> int:
	var n := 0
	for x in a:
		if b.has(x):
			n += 1
	return n


static func activity_text(action: String, role_id: String, place_id: String, hour: float) -> String:
	var plabel := place_label(place_id)
	var tags: Array = place_tags(place_id)
	match action:
		"work":
			return str(WORK_TEXTS.get(role_id, "geht seiner Arbeit nach"))
		"sleep":
			return "schlaeft"
		"eat":
			return "isst etwas bei %s" % plabel
		"socialize":
			if tags.has("nightlife") and (hour >= 19.0 or hour < 4.0):
				return "geniesst die Nacht bei %s" % plabel
			return "trifft Leute bei %s" % plabel
		"hobby":
			if tags.has("thrill") and role_id == "street_racer":
				return "wartet auf spontane Rennen"
			if tags.has("cars"):
				return "fachsimpelt ueber Autos"
			if tags.has("walks"):
				return "schlendert gemuetlich durch die Stadt"
			if tags.has("culture"):
				return "geniesst Kultur und Atmosphaere"
			if tags.has("craft"):
				return "tueftelt an einem Projekt"
			return "geht seinem Hobby nach"
		_:
			return "entspannt in Ruhe"
