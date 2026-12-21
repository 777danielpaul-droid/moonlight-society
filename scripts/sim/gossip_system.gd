class_name GossipSystem
extends RefCounted
## Geruechte-, Ruf- und Konsequenzsystem der Society-Simulation (Phase 3).
##
## Baut auf dem Beziehungsgraphen (RelationshipGraph) auf: Ob ein NPC ein Geruecht glaubt, haengt davon ab,
## wie gut er den Erzaehler kennt und ihm vertraut. Es gibt KEINE globale Rufzahl, die bei einem Vorfall springt:
## Jeder NPC hat sein eigenes soziales Gedaechtnis ueber den Spieler (Liste von Erinnerungen mit Quelle, Zeit,
## Kette und Glaubwuerdigkeit). Der "Ruf" ist nur eine abgeleitete Sicht darauf (reputation()).
##
## Ablauf:
##   1. report_incident(): Opfer und Augenzeugen kennen den Vorfall aus erster Hand. Sonst niemand.
##   2. step(): Wer am selben Ort ins Gespraech kommt, erzaehlt weiter (Zufall, Auswahl, Abklingzeit, Reichweite).
##   3. Der Zuhoerer bewertet das Geruecht (assess_credibility) und merkt es sich samt Quelle und Kette - oder tut
##      es als Unsinn ab. Wiederholung durch andere Erzaehler macht es glaubwuerdiger.
##   4. stance_for(): aus Erinnerungen + direkter Beziehung (NPCMemory) entsteht die Haltung des NPC
##      (ignorieren, meiden, unfreundlich, verweigern, feindselig - oder wohlgesonnen).

signal rumor_told(teller: String, listener: String, entry: Dictionary, accepted: bool, line: String, reply: String)
signal incident_reported(incident: Dictionary)

const SAVE_VERSION := 1
const SUBJECT_PLAYER := "player"

## points: Wirkung auf die Meinung (Skala -100..100) bei Schwere 1.0, aus erster Hand.
## tell: Mitteilungsbeduerfnis (0..1), beeinflusst, wie schnell sich etwas herumspricht.
const KINDS: Dictionary = {
	"vehicle_hit": {"label": "angefahren", "points": -30.0, "tell": 1.0},
	"assault": {"label": "angegriffen", "points": -38.0, "tell": 1.0},
	"threat": {"label": "bedroht", "points": -22.0, "tell": 0.9},
	"property_damage": {"label": "Eigentum beschaedigt", "points": -14.0, "tell": 0.7},
	"theft": {"label": "bestohlen", "points": -28.0, "tell": 1.0},
	"mistreat": {"label": "schlecht behandelt", "points": -18.0, "tell": 0.8},
	"help": {"label": "geholfen", "points": 22.0, "tell": 0.8},
	"protect": {"label": "beschuetzt", "points": 30.0, "tell": 0.9},
	"favor": {"label": "Gefallen getan", "points": 18.0, "tell": 0.7},
	"mediate": {"label": "Streit geschlichtet", "points": 14.0, "tell": 0.6},
	"insult": {"label": "beschimpft", "points": -9.0, "tell": 0.7},
	"compliment": {"label": "freundlich gegruesst", "points": 8.0, "tell": 0.5},
}

const MAX_HOPS := 4             # Ein Geruecht mit 4 Stationen wird nicht weitererzaehlt (Reichweite).
const RUMOR_TTL := 5 * 1440     # Nach 5 Tagen redet niemand mehr aktiv darueber (Minuten).
const INCIDENT_KEEP := 14 * 1440
const SHARE_COOLDOWN := 720     # Derselbe Erzaehler wiederholt sich fuer denselben Zuhoerer fruehestens nach 12 h.
const TELL_MIN_CRED := 0.30     # Was man selbst kaum glaubt, erzaehlt man nicht weiter ...
const TELL_MIN_CRED_GOSSIP := 0.20  # ... ausser man ist sehr geschwaetzig.
const BELIEF_MIN := 0.25        # Unterhalb dieser Glaubwuerdigkeit hat ein Geruecht keinen Einfluss.
const BELIEF_FULL := 0.80       # Ab hier wirkt es voll.
const DISCARD_CRED := 0.05      # Darunter wird das Geruecht gar nicht erst gemerkt (sofort abgetan).
const STRANGER_FAM := 0.12
const STRANGER_TRUST := 0.22
const STRANGER_SKEPTIC := 0.6
const MAX_MEMORIES := 24
const MAX_INCIDENTS := 80
const MAX_LOG := 60
const SAVED_LOG := 40
const TALK_BASE := 0.35
const TALK_COOLDOWN_MIN := 30
const TALK_COOLDOWN_MAX := 90
const HEARSAY_IMPACT := 0.8      # Wirkung von Hoerensagen relativ zu selbst Erlebtem
const HOP_PENALTY := 0.15        # Je Station sinkt die Lust, es weiterzuerzaehlen
const FOREIGN_DISTRICT := 0.5    # Ereignisse aus einem anderen Stadtviertel interessieren weniger
const UNRELATED_LISTENER := 0.55 # Wen das Opfer nichts angeht, dem wird es seltener erzaehlt
const MAX_TELLS_FIRST_HAND := 4  # Gespraechsmuedigkeit: Selbsterlebtes erzaehlt man hoechstens 4 Leuten ...
const MAX_TELLS_HEARSAY := 2     # ... Gehoertes nur noch 2 Leuten

const STAGE_INFO: Dictionary = {
	"admiring": {"label": "Bewundernd", "rank": -2},
	"fond": {"label": "Wohlgesonnen", "rank": -1},
	"neutral": {"label": "Neutral", "rank": 0},
	"unfriendly": {"label": "Reserviert", "rank": 1},
	"avoiding": {"label": "Misstrauisch", "rank": 2},
	"rejecting": {"label": "Ablehnend", "rank": 3},
	"hostile": {"label": "Feindselig", "rank": 4},
}

const DISTRICT_LABELS: Dictionary = {"altstadt": "Altstadt", "suedstadt": "Suedstadt"}

## Was ein NPC sagt, wenn er davon erzaehlt (aus Sicht des Erzaehlers). Schluessel:
##   victim = betroffener NPC erzaehlt selbst, witness = Augenzeuge, heard = Hoerensagen (Quelle war das Opfer),
##   heard_w = Hoerensagen (Quelle war ein Augenzeuge).
const LINES: Dictionary = {
	"vehicle_hit": {
		"victim": "Pass auf {acc} auf! Der hat mich {when} einfach umgefahren!",
		"witness": "Ich hab {when} gesehen, wie {nom} {victim} umgefahren hat. Voellig ruecksichtslos!",
		"heard": "Hast du schon gehoert? {victim} wurde {when} von {dat} umgefahren.",
		"heard_w": "{origin} hat gesehen, wie {nom} {victim} {when} umgefahren hat.",
	},
	"assault": {
		"victim": "{nom} hat mich {when} angegriffen. Halt dich von dem fern!",
		"witness": "{when} hat {nom} {victim} angegriffen. Ich hab alles gesehen.",
		"heard": "{victim} wurde {when} von {dat} angegriffen. Schlimm, oder?",
		"heard_w": "{origin} hat gesehen, wie {nom} {victim} {when} angegriffen hat.",
	},
	"threat": {
		"victim": "{nom} hat mich {when} bedroht. Ehrlich, der ist gefaehrlich.",
		"witness": "Ich hab {when} mitbekommen, wie {nom} {victim} bedroht hat.",
		"heard": "Man erzaehlt, {nom} habe {victim} {when} bedroht.",
		"heard_w": "{origin} hat erlebt, wie {nom} {victim} {when} bedroht hat.",
	},
	"property_damage": {
		"victim": "{nom} hat {when} meine Sachen demoliert!",
		"witness": "{when} hat {nom} einfach Eigentum zerstoert. Ich hab's gesehen.",
		"heard": "Hast du gehoert? {nom} soll {when} Sachen zerstoert haben.",
		"heard_w": "{origin} hat gesehen, wie {nom} {when} Eigentum zerstoert hat.",
	},
	"theft": {
		"victim": "Ich wurde {when} bestohlen! Es war {nom}. Haltet eure Taschen fest!",
		"witness": "{when} hat {nom} jemanden bestohlen. Ich hab's genau gesehen.",
		"heard": "Pass auf, {nom} soll {when} {victim} bestohlen haben.",
		"heard_w": "{origin} hat gesehen, wie {nom} {when} etwas mitgehen liess.",
	},
	"mistreat": {
		"victim": "{nom} hat mich {when} richtig mies behandelt.",
		"witness": "Wie {nom} {victim} {when} behandelt hat, war unter aller Wuerde.",
		"heard": "{victim} wurde {when} von {dat} mies behandelt.",
		"heard_w": "{origin} hat gesehen, wie {nom} {victim} {when} mies behandelt hat.",
	},
	"help": {
		"victim": "{nom} hat mir {when} richtig geholfen. Netter Kerl!",
		"witness": "{when} hat {nom} {victim} geholfen. Hat mir imponiert.",
		"heard": "{victim} wurde {when} von {dat} geholfen. Soll ein Netter sein.",
		"heard_w": "{origin} hat gesehen, wie {nom} {victim} {when} geholfen hat.",
	},
	"protect": {
		"victim": "{nom} hat mich {when} beschuetzt, als es brenzlig wurde.",
		"witness": "Ich hab {when} gesehen, wie {nom} {victim} beschuetzt hat. Respekt.",
		"heard": "{victim} wurde {when} von {dat} beschuetzt, hoert man.",
		"heard_w": "{origin} hat erlebt, wie {nom} {victim} {when} beschuetzt hat.",
	},
	"favor": {
		"victim": "{nom} hat mir {when} einen Gefallen getan. Auf den ist Verlass.",
		"witness": "{when} hat {nom} {victim} einen Gefallen getan. Nicht selbstverstaendlich.",
		"heard": "{victim} bekam {when} einen Gefallen von {dat}. Soll zuverlaessig sein.",
		"heard_w": "{origin} hat gesehen, wie {nom} {victim} {when} einen Gefallen getan hat.",
	},
	"mediate": {
		"victim": "{nom} hat {when} einen Streit zwischen uns geschlichtet.",
		"witness": "{nom} hat {when} einen Streit geschlichtet. Das hat Nerven gekostet.",
		"heard": "Hast du gehoert? {nom} soll {when} einen Streit geschlichtet haben.",
		"heard_w": "{origin} hat erlebt, wie {nom} {when} einen Streit geschlichtet hat.",
	},
	"insult": {
		"victim": "{nom} hat mich {when} angepoebelt. So ein Ruepel.",
		"witness": "{when} hat {nom} {victim} angepoebelt. Das war voellig daneben.",
		"heard": "{victim} wurde {when} von {dat} beschimpft.",
		"heard_w": "{origin} hat gesehen, wie {nom} {victim} {when} beschimpft hat.",
	},
	"compliment": {
		"victim": "{nom} war {when} richtig nett zu mir. Gibt's also doch noch.",
		"witness": "{when} war {nom} richtig freundlich zu {victim}.",
		"heard": "{victim} wurde {when} von {dat} freundlich gegruesst. Soll ein Netter sein.",
		"heard_w": "{origin} hat gesehen, wie {nom} {victim} {when} freundlich gegruesst hat.",
	},
}

## Begruendung gegenueber dem Spieler (zweite Person) - fuer Dialoge, damit Ablehnung nachvollziehbar bleibt.
const REASONS: Dictionary = {
	"vehicle_hit": {
		"victim": "Du hast mich {when} umgefahren!",
		"witness": "Ich hab gesehen, wie du {victim} {when} umgefahren hast.",
		"heard": "Man erzaehlt sich, du hast {victim} {when} umgefahren.",
	},
	"assault": {
		"victim": "Du hast mich {when} angegriffen!",
		"witness": "Ich hab gesehen, wie du {victim} {when} angegriffen hast.",
		"heard": "Man erzaehlt sich, du hast {victim} {when} angegriffen.",
	},
	"threat": {
		"victim": "Du hast mir {when} gedroht!",
		"witness": "Ich hab mitbekommen, wie du {victim} {when} bedroht hast.",
		"heard": "Man erzaehlt sich, du hast {victim} {when} bedroht.",
	},
	"property_damage": {
		"victim": "Du hast {when} meine Sachen kaputtgemacht!",
		"witness": "Ich hab gesehen, wie du {when} Eigentum zerstoert hast.",
		"heard": "Man erzaehlt sich, du zerstoerst fremdes Eigentum.",
	},
	"theft": {
		"victim": "Du hast mich {when} bestohlen!",
		"witness": "Ich hab gesehen, wie du {when} jemanden bestohlen hast.",
		"heard": "Man erzaehlt sich, du bestiehlst Leute.",
	},
	"mistreat": {
		"victim": "Wie du mich {when} behandelt hast, war das Letzte.",
		"witness": "Ich hab gesehen, wie du {victim} {when} behandelt hast.",
		"heard": "Man erzaehlt sich, du behandelst Leute schlecht.",
	},
	"help": {
		"victim": "Du hast mir {when} geholfen - das vergess ich nicht.",
		"witness": "Ich hab gesehen, wie du {victim} {when} geholfen hast.",
		"heard": "Man erzaehlt sich, du hast {victim} {when} geholfen.",
	},
	"protect": {
		"victim": "Du hast mich {when} beschuetzt.",
		"witness": "Ich hab gesehen, wie du {victim} {when} beschuetzt hast.",
		"heard": "Man erzaehlt sich, du hast {victim} {when} beschuetzt.",
	},
	"favor": {
		"victim": "Du hast mir {when} einen Gefallen getan.",
		"witness": "Ich hab gesehen, wie du {victim} {when} einen Gefallen getan hast.",
		"heard": "Man erzaehlt sich, du tust Leuten Gefallen.",
	},
	"mediate": {
		"victim": "Du hast {when} einen Streit zwischen uns geschlichtet.",
		"witness": "Ich hab gesehen, wie du {when} einen Streit geschlichtet hast.",
		"heard": "Man erzaehlt sich, du hast {when} einen Streit geschlichtet.",
	},
	"insult": {
		"victim": "Du hast mich {when} beschimpft!",
		"witness": "Ich hab gesehen, wie du {victim} {when} angepoebelt hast.",
		"heard": "Man erzaehlt sich, du poebelst Leute an.",
	},
	"compliment": {
		"victim": "Du warst {when} nett zu mir.",
		"witness": "Ich hab gesehen, wie du {victim} {when} freundlich gegruesst hast.",
		"heard": "Man erzaehlt sich, du bist freundlich zu den Leuten.",
	},
}

## Beziehungsgraph (gemeinsam mit der SocietySim) und Buerger (id -> NPCMind), beides von aussen gesetzt.
var graph: RelationshipGraph = RelationshipGraph.new()
var minds: Dictionary = {}
var rng := RandomNumberGenerator.new()
## Optional: Callable(npc_id) -> float (-100..100), direkte Erfahrung des NPC mit dem Spieler (z. B. NPCMemory).
var direct_provider: Callable = Callable()

var incidents: Dictionary = {}    # incident_id -> Vorfall (Wahrheit, nur fuer Nachvollziehbarkeit)
var memories: Dictionary = {}     # npc_id -> Array[Erinnerung] (was dieser NPC ueber den Spieler weiss/glaubt)
var next_talk: Dictionary = {}    # npc_id -> fruehester Zeitpunkt des naechsten Gespraechs
var chatter_log: Array[Dictionary] = []
var last_day: int = -1

var _next_incident: int = 1
var _now: int = 0


func _init() -> void:
	rng.seed = 1337 + 7919


func clear() -> void:
	incidents.clear()
	memories.clear()
	next_talk.clear()
	chatter_log.clear()
	last_day = -1
	_next_incident = 1
	_now = 0
	rng.seed = 1337 + 7919


# ------------------------------------------------------------------
# Hilfsfunktionen
# ------------------------------------------------------------------

func _trait(npc_id: String, key: String) -> float:
	var m: NPCMind = minds.get(npc_id) as NPCMind
	if m == null:
		return 0.5
	return float(m.traits.get(key, 0.5))


func _name(npc_id: String) -> String:
	var m: NPCMind = minds.get(npc_id) as NPCMind
	if m == null:
		return npc_id
	return m.display_name


func _direct(npc_id: String) -> float:
	if direct_provider.is_valid():
		return float(direct_provider.call(npc_id))
	return 0.0


static func noisy_or(a: float, b: float) -> float:
	return 1.0 - (1.0 - clampf(a, 0.0, 1.0)) * (1.0 - clampf(b, 0.0, 1.0))


## 0..1: wie stark ein Geruecht bei dieser Glaubwuerdigkeit wirkt (unter BELIEF_MIN gar nicht).
static func belief_factor(cred: float) -> float:
	return clampf((cred - BELIEF_MIN) / (BELIEF_FULL - BELIEF_MIN), 0.0, 1.0)


static func district_of_place(place_id: String) -> String:
	var info: Dictionary = NPCDatabase.PLACES.get(place_id, {})
	if info.is_empty():
		return "altstadt"
	var pos: Vector3 = info["pos"]
	return "suedstadt" if pos.z > 900.0 else "altstadt"


func district_of_npc(npc_id: String) -> String:
	var m: NPCMind = minds.get(npc_id) as NPCMind
	if m == null:
		return "altstadt"
	return district_of_place(m.home_place)


static func format_stamp(stamp: int) -> String:
	var d := floori(float(stamp) / 1440.0) + 1
	var mins := stamp % 1440
	return "Tag %d %02d:%02d" % [d, floori(float(mins) / 60.0), mins % 60]


static func when_text(incident_stamp: int, now: int) -> String:
	var age := now - incident_stamp
	if age < 90:
		return "vorhin"
	var dd := floori(float(now) / 1440.0) - floori(float(incident_stamp) / 1440.0)
	if dd <= 0:
		return "heute"
	if dd == 1:
		return "gestern"
	if dd < 7:
		return "vor ein paar Tagen"
	return "neulich"


static func who_phrases(vehicle_name: String = "") -> Dictionary:
	var v := vehicle_name.strip_edges()
	if v == "":
		return {"nom": "der Typ", "acc": "den Typen", "dat": "dem Typen"}
	return {
		"nom": "der Typ mit dem %s" % v,
		"acc": "den Typen mit dem %s" % v,
		"dat": "dem Typen mit dem %s" % v,
	}


static func _up_first(s: String) -> String:
	if s.is_empty():
		return s
	return s.substr(0, 1).to_upper() + s.substr(1)


## Wie nah steht a dem NPC b? -1..1 (positiv: Freundschaft/Vertrautheit, negativ: Abneigung/Rivalitaet).
func closeness(a: String, b: String) -> float:
	var e := graph.get_edge(a, b)
	if e.is_empty():
		return 0.0
	var aff: float = float(e["aff"])
	if aff <= -0.3:
		return clampf(aff, -1.0, 0.0)
	return clampf(0.55 * float(e["fam"]) + 0.55 * maxf(aff, 0.0), 0.0, 1.0)


## Wie stark reagiert holder auf einen Vorfall, der victim passiert ist? Freunde staerker, Rivalen schwaecher.
func reaction_weight(holder: String, victim: String) -> float:
	if victim == "":
		return 1.0
	if victim == holder:
		return 1.5
	var c := closeness(holder, victim)
	if c > 0.0:
		return 1.0 + 0.6 * c
	if c < 0.0:
		return 1.0 + 0.8 * c
	return 1.0


## Halbwertszeit der Erinnerung in Tagen: Negatives bleibt laenger haengen, Selbsterlebtes auch.
static func half_life_days(m: Dictionary) -> float:
	var first_hand := str(m["source"]) != "heard"
	if float(m["valence"]) < 0.0:
		return 10.0 if first_hand else 7.0
	return 6.0 if first_hand else 4.0


static func decay_factor(m: Dictionary, now: int) -> float:
	var age_days := maxf(0.0, float(now - int(m["stamp"])) / 1440.0)
	return pow(0.5, age_days / half_life_days(m))


# ------------------------------------------------------------------
# Meinung, Haltung, Ruf (alles abgeleitet, nichts davon wird global gespeichert)
# ------------------------------------------------------------------

## Beitrag einer Erinnerung zur Meinung ueber den Spieler (Punkte, positiv oder negativ).
func memory_effect(npc_id: String, m: Dictionary, now: int) -> float:
	var kind: Dictionary = KINDS.get(str(m["kind"]), {})
	if kind.is_empty():
		return 0.0
	var pts := float(kind["points"]) * (0.35 + 0.65 * float(m["severity"]))
	pts *= reaction_weight(npc_id, str(m["victim"]))
	if str(m["source"]) == "heard":
		pts *= HEARSAY_IMPACT  # Geschichten beeindrucken weniger als eigenes Erleben
	return pts * belief_factor(float(m["credibility"])) * decay_factor(m, now)


## Soziale Meinung eines NPCs ueber den Spieler (-100..100), nur aus Erinnerungen an Vorfaelle.
func opinion(npc_id: String, now: int) -> float:
	var arr: Array = memories.get(npc_id, [])
	var sum := 0.0
	for m in arr:
		sum += memory_effect(npc_id, m, now)
	return clampf(sum, -100.0, 100.0)


func knows_player_incident(npc_id: String) -> bool:
	for m in (memories.get(npc_id, []) as Array):
		if belief_factor(float(m["credibility"])) > 0.0:
			return true
	return false


## Heissblueter eskalieren schneller, vertraegliche NPCs verzeihen eher.
func reaction_score(npc_id: String, score: float) -> float:
	var temper := _trait(npc_id, "temper")
	var agree := _trait(npc_id, "agreeableness")
	if score < 0.0:
		return score * (0.9 + 0.35 * temper) * (1.15 - 0.3 * agree)
	return score * (0.9 + 0.3 * agree)


static func stage_for_score(rs: float) -> String:
	if rs <= -55.0:
		return "hostile"
	if rs <= -35.0:
		return "rejecting"
	if rs <= -22.0:
		return "avoiding"
	if rs <= -10.0:
		return "unfriendly"
	if rs >= 30.0:
		return "admiring"
	if rs >= 12.0:
		return "fond"
	return "neutral"


static func stage_rank(stage: String) -> int:
	return int((STAGE_INFO.get(stage, STAGE_INFO["neutral"]) as Dictionary)["rank"])


static func flags_for_stage(stage: String, rs: float) -> Dictionary:
	var rank := stage_rank(stage)
	return {
		"curt": rank >= 1,                # antwortet knapp und unfreundlich
		"complains": rs <= -15.0,         # beschwert sich bei anderen ueber den Spieler
		"refuses_friendship": rank >= 2,  # laesst sich nicht auf Freundschaft ein
		"avoids_player": rank >= 2,       # haelt bewusst Abstand
		"tells_more": rank >= 2,          # erzaehlt weitere negative Geschichten
		"refuses_favors": rank >= 3,      # macht keine Gefaelligkeiten
		"ignores_player": rank == 3,      # schaut durch den Spieler hindurch
		"hostile": rank >= 4,             # wird feindselig
	}


func _top_memory(npc_id: String, now: int) -> Dictionary:
	var best: Dictionary = {}
	var best_v := 0.0
	for m in (memories.get(npc_id, []) as Array):
		var v := absf(memory_effect(npc_id, m, now))
		if v > best_v + 1e-9:
			best_v = v
			best = m
	return best


## Haltung eines NPCs gegenueber dem Spieler. direct = direkte Beziehung (z. B. NPCMemory-Vertrauen, -100..100).
func stance_for(npc_id: String, now: int, direct: float = 0.0) -> Dictionary:
	var soc := opinion(npc_id, now)
	var score := clampf(direct + soc, -100.0, 100.0)
	var rs := reaction_score(npc_id, score)
	var stage := stage_for_score(rs)
	return {
		"npc": npc_id,
		"score": score,
		"social": soc,
		"direct": direct,
		"reaction_score": rs,
		"stage": stage,
		"label": str((STAGE_INFO[stage] as Dictionary)["label"]),
		"rank": stage_rank(stage),
		"flags": flags_for_stage(stage, rs),
		"top": _top_memory(npc_id, now),
	}


## Abgeleiteter Ruf: Durchschnitt der Meinungen ALLER Buerger (wer nichts weiss, zaehlt mit 0), plus Sicht nur der
## Eingeweihten und je Stadtviertel. Aendert sich also nur so schnell, wie sich Gerede wirklich verbreitet.
func reputation(now: int) -> Dictionary:
	var n := 0
	var total := 0.0
	var informed := 0
	var informed_sum := 0.0
	var districts: Dictionary = {}
	for id in minds:
		var nid := str(id)
		var s := opinion(nid, now)
		var knows := knows_player_incident(nid)
		var d := district_of_npc(nid)
		if not districts.has(d):
			districts[d] = {"label": str(DISTRICT_LABELS.get(d, d)), "n": 0, "informed": 0, "sum": 0.0, "informed_sum": 0.0}
		var dd: Dictionary = districts[d]
		n += 1
		total += s
		dd["n"] = int(dd["n"]) + 1
		dd["sum"] = float(dd["sum"]) + s
		if knows:
			informed += 1
			informed_sum += s
			dd["informed"] = int(dd["informed"]) + 1
			dd["informed_sum"] = float(dd["informed_sum"]) + s
	var overall := total / float(maxi(n, 1))
	var informed_mean := informed_sum / float(maxi(informed, 1)) if informed > 0 else 0.0
	for d in districts:
		var dd2: Dictionary = districts[d]
		dd2["mean"] = float(dd2["sum"]) / float(maxi(int(dd2["n"]), 1))
		dd2["informed_mean"] = float(dd2["informed_sum"]) / float(maxi(int(dd2["informed"]), 1)) if int(dd2["informed"]) > 0 else 0.0
		dd2["label_text"] = reputation_label(float(dd2["informed_mean"]), int(dd2["informed"]))
	return {
		"overall": overall,
		"informed_mean": informed_mean,
		"informed": informed,
		"citizens": n,
		"notoriety": float(informed) / float(maxi(n, 1)),
		"label": reputation_label(informed_mean, informed),
		"districts": districts,
	}


static func reputation_label(informed_mean: float, informed: int) -> String:
	if informed <= 0:
		return "Unbekannt"
	if informed_mean <= -45.0:
		return "Gefuerchtet"
	if informed_mean <= -25.0:
		return "Verrufen"
	if informed_mean <= -10.0:
		return "Zwielichtig"
	if informed_mean >= 40.0:
		return "Gefeiert"
	if informed_mean >= 22.0:
		return "Angesehen"
	if informed_mean >= 8.0:
		return "Gern gesehen"
	return "Unauffaellig"


# ------------------------------------------------------------------
# Vorfaelle und soziales Gedaechtnis
# ------------------------------------------------------------------

## Meldet einen Vorfall, den der Spieler verursacht hat. NUR Opfer und Augenzeugen erfahren davon sofort -
## alle anderen fruehestens durch Gespraeche (step). Gibt die Vorfall-ID zurueck ("" bei unbekannter Art).
func report_incident(kind: String, victim: String, place: String, stamp: int, witnesses: Array = [],
		severity: float = 0.6, who: Dictionary = {}) -> String:
	if not KINDS.has(kind):
		push_warning("GossipSystem: unbekannte Vorfallart '%s'" % kind)
		return ""
	_now = maxi(_now, stamp)
	var id := "inc_%d" % _next_incident
	_next_incident += 1
	var seen: Array[String] = []
	for w in witnesses:
		var ws := str(w)
		if ws != "" and ws != victim and not seen.has(ws):
			seen.append(ws)
	var phr: Dictionary = who if not who.is_empty() else who_phrases("")
	var inc: Dictionary = {
		"id": id,
		"kind": kind,
		"subject": SUBJECT_PLAYER,
		"victim": victim,
		"place": place,
		"district": district_of_place(place),
		"stamp": stamp,
		"severity": clampf(severity, 0.05, 1.0),
		"valence": signf(float((KINDS[kind] as Dictionary)["points"])),
		"witnesses": seen,
		"heard_by": {},
		"who_nom": str(phr.get("nom", "der Typ")),
		"who_acc": str(phr.get("acc", "den Typen")),
		"who_dat": str(phr.get("dat", "dem Typen")),
	}
	incidents[id] = inc
	var heard: Dictionary = inc["heard_by"]
	if victim != "":
		add_memory(victim, _make_memory(inc, "victim", "", [victim], 0, float(inc["severity"]), 1.0, stamp, []))
		heard[victim] = stamp
	for w in seen:
		add_memory(w, _make_memory(inc, "witness", "", [w], 0, float(inc["severity"]), 0.95, stamp, []))
		heard[w] = stamp
	_trim_incidents()
	incident_reported.emit(inc)
	return id


func _make_memory(inc: Dictionary, source: String, from_id: String, chain: Array, hops: int,
		severity: float, cred: float, heard_at: int, tellers: Array) -> Dictionary:
	return {
		"incident": str(inc["id"]),
		"kind": str(inc["kind"]),
		"victim": str(inc["victim"]),
		"place": str(inc["place"]),
		"stamp": int(inc["stamp"]),
		"heard_at": heard_at,
		"source": source,            # victim | witness | heard
		"from": from_id,             # wer es mir erzaehlt hat ("" bei eigener Erfahrung)
		"chain": chain.duplicate(),  # Weg des Gerede: Ursprung ... Erzaehler ... ich
		"hops": hops,
		"severity": clampf(severity, 0.05, 1.0),
		"valence": float(inc["valence"]),
		"credibility": clampf(cred, 0.0, 1.0),
		"times_heard": 1,
		"tellers": tellers.duplicate(),
		"shared": {},                # Zuhoerer -> Zeitpunkt (Abklingzeit gegen Wiederholungen)
		"who_nom": str(inc["who_nom"]),
		"who_acc": str(inc["who_acc"]),
		"who_dat": str(inc["who_dat"]),
	}


func add_memory(npc_id: String, entry: Dictionary) -> void:
	if not memories.has(npc_id):
		memories[npc_id] = []
	var arr: Array = memories[npc_id]
	arr.append(entry)
	if arr.size() > MAX_MEMORIES:
		_drop_weakest(npc_id)


func _drop_weakest(npc_id: String) -> void:
	var arr: Array = memories[npc_id]
	var worst := -1
	var worst_v := INF
	for i in range(arr.size()):
		var v := absf(memory_effect(npc_id, arr[i], _now))
		if v < worst_v:
			worst_v = v
			worst = i
	if worst >= 0:
		arr.remove_at(worst)


func find_memory(npc_id: String, incident_id: String) -> Dictionary:
	for m in (memories.get(npc_id, []) as Array):
		if str(m["incident"]) == incident_id:
			return m
	return {}


func memories_of(npc_id: String) -> Array:
	return memories.get(npc_id, [])


func _trim_incidents() -> void:
	while incidents.size() > MAX_INCIDENTS:
		var oldest := ""
		var oldest_stamp := 1 << 60
		for id in incidents:
			var st: int = int((incidents[id] as Dictionary)["stamp"])
			if st < oldest_stamp:
				oldest_stamp = st
				oldest = str(id)
		incidents.erase(oldest)


# ------------------------------------------------------------------
# Glaubwuerdigkeit
# ------------------------------------------------------------------

## Wie sehr glaubt listener das, was teller aus Erinnerung m erzaehlt? Liefert die Zerlegung mit, damit
## nachvollziehbar bleibt, WARUM ein Geruecht geglaubt oder abgetan wurde.
func assess_credibility(listener: String, teller: String, m: Dictionary, direct_trust: float = 0.0) -> Dictionary:
	var e := graph.get_edge(listener, teller)
	var fam := 0.0
	var trust := STRANGER_TRUST
	var aff := 0.0
	if not e.is_empty():
		fam = float(e["fam"])
		trust = float(e["trust"])
		aff = float(e["aff"])
	var stranger := fam < STRANGER_FAM
	var known := clampf(fam * 2.5, 0.0, 1.0)
	var trust_eff := lerpf(STRANGER_TRUST, trust, known)
	var source_factor := 0.30 + 0.45 * trust_eff + 0.15 * maxf(aff, 0.0) + 0.10 * _trait(teller, "honesty")
	if stranger:
		source_factor *= STRANGER_SKEPTIC
	var first_hand := str(m["source"]) != "heard"
	var evidence := 1.0 if first_hand else clampf(float(m["credibility"]) * 0.85, 0.0, 1.0)
	var listener_factor := 0.75 + 0.5 * _trait(listener, "agreeableness")
	# Eigene Erfahrung: Wer den Spieler gut kennt, glaubt Schlechtes ueber ihn schwerer (und umgekehrt).
	var p := clampf((direct_trust + opinion(listener, _now)) / 100.0, -1.0, 1.0)
	var prior := 1.0
	if float(m["valence"]) < 0.0:
		prior = 1.0 - 0.45 * maxf(p, 0.0) + 0.25 * maxf(-p, 0.0)
	else:
		prior = 1.0 - 0.45 * maxf(-p, 0.0) + 0.20 * maxf(p, 0.0)
	var cred := clampf(evidence * source_factor * listener_factor * prior, 0.0, 1.0)
	return {
		"cred": cred,
		"stranger": stranger,
		"source_factor": source_factor,
		"evidence": evidence,
		"listener_factor": listener_factor,
		"prior_factor": prior,
	}


# ------------------------------------------------------------------
# Zeitliche Entwicklung: Gespraeche, Weitergabe
# ------------------------------------------------------------------

## Ein Simulationsschritt. presence: Array von {id, place, action} - wer ist gerade wo und wach.
## Es reden nur NPCs miteinander, die am selben Ort sind. Gespraeche pflegen auch die Bekanntschaften im Graphen.
func step(stamp: int, presence: Array) -> void:
	_now = maxi(_now, stamp)
	_check_day(stamp)
	if presence.size() < 2:
		return
	var by_place: Dictionary = {}
	for p in presence:
		var pid := str(p["place"])
		if not by_place.has(pid):
			by_place[pid] = []
		(by_place[pid] as Array).append(p)
	var places: Array = by_place.keys()
	places.sort()
	var busy: Dictionary = {}
	for pl in places:
		var group: Array = by_place[pl]
		if group.size() < 2:
			continue
		group.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return str(x["id"]) < str(y["id"]))
		for a in group:
			var aid := str(a["id"])
			if busy.has(aid) or int(next_talk.get(aid, 0)) > stamp:
				continue
			var p_talk := minf(0.9, TALK_BASE * _talk_factor(str(a["action"])) * (0.45 + 0.9 * _trait(aid, "sociability")))
			if rng.randf() >= p_talk:
				continue
			var partner := _pick_partner(aid, group, busy)
			if partner == "":
				continue
			busy[aid] = true
			busy[partner] = true
			next_talk[aid] = stamp + rng.randi_range(TALK_COOLDOWN_MIN, TALK_COOLDOWN_MAX)
			next_talk[partner] = stamp + rng.randi_range(TALK_COOLDOWN_MIN / 2, TALK_COOLDOWN_MAX / 2)
			_converse(aid, partner, str(pl), stamp)


func _check_day(stamp: int) -> void:
	var day := floori(float(stamp) / 1440.0)
	if day == last_day:
		return
	if last_day >= 0 and day > last_day:
		graph.decay_daily(stamp)
		_maintain(stamp)
	last_day = day


static func _talk_factor(action: String) -> float:
	match action:
		"socialize":
			return 1.0
		"eat":
			return 0.8
		"relax":
			return 0.7
		"hobby":
			return 0.55
		"work":
			return 0.25
	return 0.3


func _pick_partner(aid: String, group: Array, busy: Dictionary) -> String:
	var cands: Array[String] = []
	var weights: Array[float] = []
	var total := 0.0
	for b in group:
		var bid := str(b["id"])
		if bid == aid or busy.has(bid):
			continue
		var e := graph.get_edge(aid, bid)
		var w := 0.12
		if not e.is_empty():
			w += float(e["fam"]) + 0.5 * maxf(float(e["aff"]), 0.0)
		cands.append(bid)
		weights.append(w)
		total += w
	if cands.is_empty():
		return ""
	var r := rng.randf() * total
	for i in range(cands.size()):
		r -= weights[i]
		if r <= 0.0:
			return cands[i]
	return cands[cands.size() - 1]


func _converse(a: String, b: String, place: String, stamp: int) -> void:
	_bond(a, b, stamp)
	if memories.is_empty():
		return
	_share(a, b, place, stamp)
	if rng.randf() < 0.7:
		_share(b, a, place, stamp)


## Gespraeche vertiefen Bekanntschaften (der Graph lebt damit auch ohne Gerede).
func _bond(a: String, b: String, stamp: int) -> void:
	var compat := (_trait(a, "agreeableness") + _trait(b, "agreeableness")) * 0.5 - 0.45
	for pair in [[a, b], [b, a]]:
		var e := graph.ensure_edge(str(pair[0]), str(pair[1]), stamp)
		e["met"] = int(e["met"]) + 1
		e["last"] = stamp
		e["fam"] = minf(1.0, float(e["fam"]) + 0.02 * (1.0 - float(e["fam"])))
		e["aff"] = clampf(float(e["aff"]) + 0.01 * compat, -1.0, 1.0)
		e["trust"] = minf(1.0, float(e["trust"]) + 0.004)


func _share(teller: String, listener: String, place: String, stamp: int) -> void:
	var mems: Array = memories.get(teller, [])
	if mems.is_empty():
		return
	var st := stance_for(teller, stamp, _direct(teller))
	var flags: Dictionary = st["flags"]
	var complainer: bool = bool(flags["complains"])
	var cands: Array[Dictionary] = []
	for m in mems:
		if complainer and float(m["valence"]) > 0.0:
			continue
		if _can_tell(teller, listener, m, stamp):
			cands.append({"m": m, "interest": _interest(teller, m, stamp)})
	if cands.is_empty():
		return
	cands.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var ix: float = float(x["interest"])
		var iy: float = float(y["interest"])
		if absf(ix - iy) > 1e-9:
			return ix > iy
		return str((x["m"] as Dictionary)["incident"]) < str((y["m"] as Dictionary)["incident"]))
	var limit := 2 if bool(flags["tells_more"]) else 1
	var told := 0
	for c in cands:
		if told >= limit:
			break
		var m2: Dictionary = c["m"]
		if rng.randf() >= _tell_probability(teller, listener, m2, complainer):
			continue
		_tell(teller, listener, m2, place, stamp)
		told += 1


func _can_tell(teller: String, listener: String, m: Dictionary, now: int) -> bool:
	if teller == listener:
		return false
	if int(m["hops"]) >= MAX_HOPS:
		return false
	if now - int(m["stamp"]) > RUMOR_TTL:
		return false
	var first_hand := str(m["source"]) != "heard"
	var min_cred := TELL_MIN_CRED_GOSSIP if _trait(teller, "sociability") > 0.8 else TELL_MIN_CRED
	if not first_hand and float(m["credibility"]) < min_cred:
		return false
	if str(m["victim"]) == listener or (m["chain"] as Array).has(listener):
		return false
	var inc: Dictionary = incidents.get(str(m["incident"]), {})
	if not inc.is_empty() and (inc["witnesses"] as Array).has(listener):
		return false
	var shared: Dictionary = m["shared"]
	var limit := MAX_TELLS_FIRST_HAND if first_hand else MAX_TELLS_HEARSAY
	if shared.size() >= limit and not shared.has(listener):
		return false
	var last: int = int(shared.get(listener, -1000000))
	return now - last >= SHARE_COOLDOWN


func _interest(teller: String, m: Dictionary, now: int) -> float:
	var kind: Dictionary = KINDS.get(str(m["kind"]), {})
	var v := absf(float(kind.get("points", 10.0))) * (0.4 + float(m["severity"])) * decay_factor(m, now)
	v *= 1.25 if float(m["valence"]) < 0.0 else 0.85
	if str(m["source"]) == "victim":
		v *= 2.0
	var victim := str(m["victim"])
	if victim != "" and victim != teller:
		v *= 1.0 + 0.6 * maxf(closeness(teller, victim), 0.0)
	return v


func _tell_probability(teller: String, listener: String, m: Dictionary, complainer: bool) -> float:
	var kind: Dictionary = KINDS.get(str(m["kind"]), {})
	var p := 0.30 + 0.45 * _trait(teller, "sociability")
	if str(m["source"]) == "victim":
		p += 0.25
	var victim := str(m["victim"])
	if victim != "" and victim != teller:
		p += 0.15 * maxf(closeness(teller, victim), 0.0)
	p -= HOP_PENALTY * float(m["hops"])
	p *= 0.5 + 0.5 * float(kind.get("tell", 0.8))
	var neg := float(m["valence"]) < 0.0
	p *= 1.2 if neg else 0.9  # Negatives spricht sich schneller herum als Positives
	if complainer and neg:
		p += 0.2
	# Relevanz: Freunde des Opfers erfahren es zuerst, Unbeteiligten wird es seltener erzaehlt.
	if victim != "" and victim != listener:
		p *= UNRELATED_LISTENER + (1.0 - UNRELATED_LISTENER) * clampf(closeness(listener, victim) * 2.0, 0.0, 1.0)
	# Reichweite: Was in einem anderen Stadtviertel passiert ist, wird dort nur selten weitererzaehlt.
	if district_of_place(str(m["place"])) != district_of_npc(listener):
		p *= FOREIGN_DISTRICT
	return clampf(p, 0.03, 0.95)


## Erzaehlt teller dem listener von Erinnerung m (ohne Zufallsentscheidung, die liegt in _share).
func _tell(teller: String, listener: String, m: Dictionary, place: String, stamp: int) -> Dictionary:
	var incident_id := str(m["incident"])
	var inc: Dictionary = incidents.get(incident_id, {})
	var res := assess_credibility(listener, teller, m, _direct(listener))
	var cred: float = float(res["cred"])
	var sev := _passed_severity(teller, float(m["severity"]))
	(m["shared"] as Dictionary)[listener] = stamp
	var existing := find_memory(listener, incident_id)
	var entry: Dictionary = existing
	if existing.is_empty():
		if cred >= DISCARD_CRED:
			var chain: Array = (m["chain"] as Array).duplicate()
			chain.append(listener)
			entry = {}
			var base_inc: Dictionary = inc if not inc.is_empty() else _incident_from_memory(m)
			entry = _make_memory(base_inc, "heard", teller, chain, int(m["hops"]) + 1, sev, cred, stamp, [teller])
			add_memory(listener, entry)
	else:
		existing["times_heard"] = int(existing["times_heard"]) + 1
		if str(existing["source"]) == "heard":
			var tellers: Array = existing["tellers"]
			var weight := 0.25 if tellers.has(teller) else 0.7
			existing["credibility"] = noisy_or(float(existing["credibility"]), weight * cred)
			existing["severity"] = clampf(lerpf(float(existing["severity"]), sev, 0.3), 0.05, 1.0)
			if not tellers.has(teller):
				tellers.append(teller)
	var final_cred := cred if entry.is_empty() else float(entry["credibility"])
	var accepted := belief_factor(final_cred) > 0.0
	if not inc.is_empty():
		var heard: Dictionary = inc["heard_by"]
		if not heard.has(listener):
			heard[listener] = stamp
	var line := compose_line(m, teller, stamp)
	var reply := compose_reply(m, listener, final_cred)
	var rec: Dictionary = {
		"stamp": stamp,
		"time": format_stamp(stamp),
		"teller": teller,
		"listener": listener,
		"incident": incident_id,
		"kind": str(m["kind"]),
		"credibility": snappedf(final_cred, 0.001),
		"accepted": accepted,
		"hops": int(m["hops"]) + 1,
		"place": place,
		"line": line,
	}
	chatter_log.append(rec)
	if chatter_log.size() > MAX_LOG:
		chatter_log.pop_front()
	rumor_told.emit(teller, listener, entry, accepted, line, reply)
	return {"cred": final_cred, "accepted": accepted, "assessment": res, "entry": entry}


## Testhilfe und Skript-Zugriff: erzwingt eine Weitergabe (prueft nur _can_tell, wuerfelt nicht).
func force_tell(teller: String, listener: String, incident_id: String, place: String, stamp: int) -> Dictionary:
	_now = maxi(_now, stamp)
	var m := find_memory(teller, incident_id)
	if m.is_empty() or not _can_tell(teller, listener, m, stamp):
		return {}
	return _tell(teller, listener, m, place, stamp)


func _incident_from_memory(m: Dictionary) -> Dictionary:
	return {
		"id": str(m["incident"]), "kind": str(m["kind"]), "victim": str(m["victim"]), "place": str(m["place"]),
		"stamp": int(m["stamp"]), "valence": float(m["valence"]),
		"who_nom": str(m["who_nom"]), "who_acc": str(m["who_acc"]), "who_dat": str(m["who_dat"]),
	}


## Unehrliche NPCs schmuecken beim Weitererzaehlen aus, ehrliche geben es unveraendert weiter.
func _passed_severity(teller: String, severity: float) -> float:
	var honesty := _trait(teller, "honesty")
	if honesty >= 0.45:
		return severity
	return clampf(severity + (0.45 - honesty) * 0.5 * rng.randf(), 0.05, 1.0)


# ------------------------------------------------------------------
# Texte
# ------------------------------------------------------------------

func _line_key(m: Dictionary, teller: String) -> String:
	var src := str(m["source"])
	if src == "victim":
		return "victim"
	if src == "witness":
		return "witness"
	var chain: Array = m["chain"]
	var origin := str(chain[0]) if chain.size() > 0 else teller
	if origin != "" and origin != str(m["victim"]):
		return "heard_w"
	return "heard"


## Was teller dem Zuhoerer erzaehlt (Beispiel: "Pass auf den Typen mit dem Auto auf! Der hat mich gestern ...").
func compose_line(m: Dictionary, teller: String, now: int) -> String:
	var tpl: Dictionary = LINES.get(str(m["kind"]), {})
	if tpl.is_empty():
		return ""
	var chain: Array = m["chain"]
	var origin := str(chain[0]) if chain.size() > 0 else teller
	var victim := str(m["victim"])
	var d: Dictionary = {
		"nom": str(m.get("who_nom", "der Typ")),
		"acc": str(m.get("who_acc", "den Typen")),
		"dat": str(m.get("who_dat", "dem Typen")),
		"when": when_text(int(m["stamp"]), now),
		"victim": _name(victim) if victim != "" else "jemanden",
		"origin": _name(origin),
	}
	return _up_first(str(tpl[_line_key(m, teller)]).format(d))


## Reaktion des Zuhoerers (spiegelt Glaubwuerdigkeit und Naehe zum Opfer wider).
func compose_reply(m: Dictionary, listener: String, cred: float) -> String:
	if cred < DISCARD_CRED:
		return "Das glaub ich nicht. Klingt uebertrieben."
	var b := belief_factor(cred)
	if b <= 0.0:
		return "Hm. Weiss nicht, ob da was dran ist."
	var c := closeness(listener, str(m["victim"])) if str(m["victim"]) != "" else 0.0
	if float(m["valence"]) < 0.0:
		if c >= 0.45 and b >= 0.6:
			return "Was?! Dem sag ich bei Gelegenheit die Meinung."
		if b >= 0.6:
			return "Das ist ja unmoeglich. Dem gehe ich aus dem Weg."
		return "Echt? Ich bleib erstmal vorsichtig."
	if b >= 0.6:
		return "Na sowas. Klingt nach einem Guten."
	return "Hm, schoen, wenn's stimmt."


## Begruendung gegenueber dem Spieler, direkt aus der einflussreichsten Erinnerung (Quelle bleibt sichtbar).
func reason_line(m: Dictionary, now: int) -> String:
	if m.is_empty():
		return ""
	var tpl: Dictionary = REASONS.get(str(m["kind"]), {})
	if tpl.is_empty():
		return ""
	var key := "heard"
	if str(m["source"]) == "victim":
		key = "victim"
	elif str(m["source"]) == "witness":
		key = "witness"
	var victim := str(m["victim"])
	var d: Dictionary = {
		"when": when_text(int(m["stamp"]), now),
		"victim": _name(victim) if victim != "" else "jemanden",
	}
	return _up_first(str(tpl[key]).format(d))


# ------------------------------------------------------------------
# Auswertung (Reichweite, Quellen) und Pflege
# ------------------------------------------------------------------

## Wie weit hat sich ein Vorfall herumgesprochen? Alles aus den tatsaechlichen Erinnerungen abgeleitet.
func rumor_reach(incident_id: String) -> Dictionary:
	var holders := 0
	var believers := 0
	var max_hops := 0
	var first := 1 << 60
	var last := -1
	var districts: Dictionary = {}
	for npc in memories:
		var m := find_memory(str(npc), incident_id)
		if m.is_empty():
			continue
		holders += 1
		if belief_factor(float(m["credibility"])) > 0.0:
			believers += 1
		max_hops = maxi(max_hops, int(m["hops"]))
		first = mini(first, int(m["heard_at"]))
		last = maxi(last, int(m["heard_at"]))
		districts[district_of_npc(str(npc))] = true
	var inc: Dictionary = incidents.get(incident_id, {})
	return {
		"holders": holders,
		"believers": believers,
		"heard_by": (inc.get("heard_by", {}) as Dictionary).size() if not inc.is_empty() else holders,
		"max_hops": max_hops,
		"districts": districts.keys(),
		"first": first if holders > 0 else -1,
		"last": last,
	}


## Taegliche Pflege: verblasste Erinnerungen und uralte Vorfaelle werden vergessen.
func _maintain(stamp: int) -> void:
	for npc in memories.keys():
		var kept: Array = []
		for m in (memories[npc] as Array):
			if decay_factor(m, stamp) >= 0.04:
				kept.append(m)
		if kept.is_empty():
			memories.erase(npc)
		else:
			memories[npc] = kept
	for id in incidents.keys():
		if stamp - int((incidents[id] as Dictionary)["stamp"]) > INCIDENT_KEEP:
			incidents.erase(id)


# ------------------------------------------------------------------
# Persistenz
# ------------------------------------------------------------------

func to_dict() -> Dictionary:
	var log_out: Array = []
	for i in range(maxi(0, chatter_log.size() - SAVED_LOG), chatter_log.size()):
		log_out.append(chatter_log[i])
	return {
		"version": SAVE_VERSION,
		"next_incident": _next_incident,
		"last_day": last_day,
		"now": _now,
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
		"incidents": incidents,
		"memories": memories,
		"next_talk": next_talk,
		"log": log_out,
	}


func load_dict(d: Dictionary) -> void:
	clear()
	if int(d.get("version", 0)) != SAVE_VERSION:
		return
	_next_incident = int(d.get("next_incident", 1))
	last_day = int(d.get("last_day", -1))
	_now = int(d.get("now", 0))
	rng.seed = str(d.get("rng_seed", str(rng.seed))).to_int()
	rng.state = str(d.get("rng_state", str(rng.state))).to_int()
	var inc_in: Dictionary = d.get("incidents", {})
	for id in inc_in:
		incidents[str(id)] = _clean_incident(inc_in[id])
	var mem_in: Dictionary = d.get("memories", {})
	for npc in mem_in:
		var arr: Array = []
		for m in (mem_in[npc] as Array):
			arr.append(_clean_memory(m))
		if not arr.is_empty():
			memories[str(npc)] = arr
	var nt: Dictionary = d.get("next_talk", {})
	for k in nt:
		next_talk[str(k)] = int(nt[k])
	for e in (d.get("log", []) as Array):
		var ed: Dictionary = e
		chatter_log.append({
			"stamp": int(ed.get("stamp", 0)), "time": str(ed.get("time", "")),
			"teller": str(ed.get("teller", "")), "listener": str(ed.get("listener", "")),
			"incident": str(ed.get("incident", "")), "kind": str(ed.get("kind", "")),
			"credibility": float(ed.get("credibility", 0.0)), "accepted": bool(ed.get("accepted", false)),
			"hops": int(ed.get("hops", 1)), "place": str(ed.get("place", "")), "line": str(ed.get("line", "")),
		})


static func _str_array(v: Variant) -> Array:
	var out: Array = []
	for x in (v as Array):
		out.append(str(x))
	return out


static func _clean_incident(i: Dictionary) -> Dictionary:
	var heard_in: Dictionary = i.get("heard_by", {})
	var heard: Dictionary = {}
	for k in heard_in:
		heard[str(k)] = int(heard_in[k])
	return {
		"id": str(i.get("id", "")), "kind": str(i.get("kind", "")), "subject": str(i.get("subject", SUBJECT_PLAYER)),
		"victim": str(i.get("victim", "")), "place": str(i.get("place", "")),
		"district": str(i.get("district", "altstadt")), "stamp": int(i.get("stamp", 0)),
		"severity": float(i.get("severity", 0.5)), "valence": float(i.get("valence", -1.0)),
		"witnesses": _str_array(i.get("witnesses", [])), "heard_by": heard,
		"who_nom": str(i.get("who_nom", "der Typ")), "who_acc": str(i.get("who_acc", "den Typen")),
		"who_dat": str(i.get("who_dat", "dem Typen")),
	}


static func _clean_memory(m: Dictionary) -> Dictionary:
	var shared_in: Dictionary = m.get("shared", {})
	var shared: Dictionary = {}
	for k in shared_in:
		shared[str(k)] = int(shared_in[k])
	return {
		"incident": str(m.get("incident", "")), "kind": str(m.get("kind", "")), "victim": str(m.get("victim", "")),
		"place": str(m.get("place", "")), "stamp": int(m.get("stamp", 0)), "heard_at": int(m.get("heard_at", 0)),
		"source": str(m.get("source", "heard")), "from": str(m.get("from", "")),
		"chain": _str_array(m.get("chain", [])), "hops": int(m.get("hops", 0)),
		"severity": float(m.get("severity", 0.5)), "valence": float(m.get("valence", -1.0)),
		"credibility": float(m.get("credibility", 0.5)), "times_heard": int(m.get("times_heard", 1)),
		"tellers": _str_array(m.get("tellers", [])), "shared": shared,
		"who_nom": str(m.get("who_nom", "der Typ")), "who_acc": str(m.get("who_acc", "den Typen")),
		"who_dat": str(m.get("who_dat", "dem Typen")),
	}
