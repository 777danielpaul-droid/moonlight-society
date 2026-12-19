class_name RelationshipGraph
extends RefCounted
## Gerichteter Beziehungsgraph der Society-Simulation (Phase 2).
##
## Jede Kante a -> b beschreibt, wie a den NPC b sieht. Beziehungen sind bewusst asymmetrisch:
## a kann b fuer seinen besten Freund halten, waehrend b in a nur einen Bekannten sieht.
##
## Kantenwerte:
##   fam      0..1    Vertrautheit (wie gut kennt a den NPC b)
##   aff      -1..1   Zuneigung (negativ = Abneigung)
##   trust    0..1    Vertrauen
##   rivalry  0..1    Rivalitaet / Konkurrenz
##   kind     ""|"friend"|"professional"|"rival"   Herkunft einer Startbeziehung
##   met      Anzahl bisheriger Begegnungen, first/last = Zeitstempel (Spielminuten)

const BOND_LABELS: Array[String] = ["Freunde", "beste Freunde", "Rivalen", "Feinde"]

var edges: Dictionary = {}  # from_id -> { to_id -> Kante }


static func new_edge(stamp: int) -> Dictionary:
	return {
		"fam": 0.0, "aff": 0.0, "trust": 0.3, "rivalry": 0.0,
		"kind": "", "met": 0, "first": stamp, "last": -100000,
	}


func has_edge(a: String, b: String) -> bool:
	return edges.has(a) and (edges[a] as Dictionary).has(b)


func get_edge(a: String, b: String) -> Dictionary:
	if has_edge(a, b):
		return edges[a][b]
	return {}


func ensure_edge(a: String, b: String, stamp: int) -> Dictionary:
	if not edges.has(a):
		edges[a] = {}
	var m: Dictionary = edges[a]
	if not m.has(b):
		m[b] = new_edge(stamp)
	return m[b]


func liking(a: String, b: String) -> float:
	var e := get_edge(a, b)
	return 0.0 if e.is_empty() else float(e["aff"])


func familiarity(a: String, b: String) -> float:
	var e := get_edge(a, b)
	return 0.0 if e.is_empty() else float(e["fam"])


func edge_count() -> int:
	var n := 0
	for a in edges:
		n += (edges[a] as Dictionary).size()
	return n


## Alle Bekannten von a, vertrauteste zuerst (bei Gleichstand nach ID, damit die Reihenfolge stabil bleibt).
func known_ids(a: String) -> Array[String]:
	var out: Array[String] = []
	if not edges.has(a):
		return out
	var m: Dictionary = edges[a]
	for b in m:
		out.append(str(b))
	out.sort_custom(func(x: String, y: String) -> bool:
		var fx: float = float(m[x]["fam"])
		var fy: float = float(m[y]["fam"])
		if absf(fx - fy) > 1e-9:
			return fx > fy
		return x < y)
	return out


## Bezeichnung der Beziehung aus Sicht von a.
func label(a: String, b: String) -> String:
	var e := get_edge(a, b)
	if e.is_empty():
		return "Fremde"
	var fam: float = float(e["fam"])
	var aff: float = float(e["aff"])
	var trust: float = float(e["trust"])
	var riv: float = float(e["rivalry"])
	if fam < 0.08 and riv < 0.2:
		return "Fremde"
	if riv >= 0.55 and aff <= -0.45:
		return "Feinde"
	if riv >= 0.35 and aff < 0.15:
		return "Rivalen"
	if aff <= -0.3:
		return "Abneigung"
	if aff >= 0.6 and trust >= 0.55 and fam >= 0.55:
		return "beste Freunde"
	if aff >= 0.3 and fam >= 0.3:
		return "Freunde"
	if str(e["kind"]) == "professional":
		return "Kollegen"
	return "Bekannte"


## Taegliche Alterung: Vertrautheit und Zuneigung verblassen ohne Kontakt, Rivalitaet kuehlt langsam ab.
func decay_daily(stamp: int) -> void:
	for a in edges:
		var m: Dictionary = edges[a]
		for b in m:
			var e: Dictionary = m[b]
			e["rivalry"] = float(e["rivalry"]) * 0.985
			if int(e["met"]) <= 0:
				continue
			var idle_days: float = float(stamp - int(e["last"])) / 1440.0
			if idle_days > 3.0:
				e["fam"] = maxf(0.05, float(e["fam"]) - 0.01)
				e["aff"] = float(e["aff"]) * 0.995


func to_dict() -> Dictionary:
	return edges


func load_dict(d: Dictionary) -> void:
	edges = {}
	for a in d:
		var inner: Dictionary = d[a]
		var out: Dictionary = {}
		for b in inner:
			var e: Dictionary = inner[b]
			out[str(b)] = {
				"fam": float(e.get("fam", 0.0)),
				"aff": float(e.get("aff", 0.0)),
				"trust": float(e.get("trust", 0.3)),
				"rivalry": float(e.get("rivalry", 0.0)),
				"kind": str(e.get("kind", "")),
				"met": int(e.get("met", 0)),
				"first": int(e.get("first", 0)),
				"last": int(e.get("last", -100000)),
			}
		edges[str(a)] = out
