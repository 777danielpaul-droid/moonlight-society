class_name NPCGroups
extends RefCounted
## Freundesgruppen der normalen NPCs (Daten + Hilfsfunktionen). Das Verhalten steckt in group_life.gd.
##
## Regeln:
##  - Maedels: eine Gruppe aus 3-5, 1-3 Autos, es fahren immer 2 pro Auto (bei ungerader Zahl faehrt eine allein).
##  - Jungs:   Gruppen zu zweit, manchmal zu dritt, immer 2 Autos. Zu dritt hat einer kein Auto und faehrt mit.
## "riders" = Mitfahrer je Auto, der erste ist der Fahrer (= Besitzer).

const GROUPS: Array[Dictionary] = [
	{
		"id": "maedels", "label": "Die Maedels", "kind": "girls",
		"members": ["lena_enthusiast", "chloe_tourist", "hanna_local", "svenja_regular", "nadia_architect"],
		"cars": [
			{"owner": "lena_enthusiast", "car": "peugeot_106_rallye", "paint": "cyber_pink", "riders": ["lena_enthusiast", "chloe_tourist"]},
			{"owner": "svenja_regular", "car": "peugeot_106_rallye", "paint": "arctic_pearl", "riders": ["svenja_regular", "hanna_local"]},
			{"owner": "nadia_architect", "car": "peugeot_106_rallye", "paint": "electric_cyan", "riders": ["nadia_architect"]},
		],
	},
	{
		"id": "jungs_schrauber", "label": "Die Schrauber", "kind": "boys",
		"members": ["tarik_mechanic", "rico_drifter"],
		"cars": [
			{"owner": "tarik_mechanic", "car": "bmw_m4_redeyes", "paint": "midnight_blue", "riders": ["tarik_mechanic"]},
			{"owner": "rico_drifter", "car": "gtr_r35_midnight", "paint": "dark_purple_metallic", "riders": ["rico_drifter"]},
		],
	},
	{
		"id": "jungs_racer", "label": "Die Racer", "kind": "boys",
		"members": ["kenji_racer", "mika_courier"],
		"cars": [
			{"owner": "kenji_racer", "car": "gtr_r35_midnight", "paint": "blood_crimson", "riders": ["kenji_racer"]},
			{"owner": "mika_courier", "car": "peugeot_106_rallye", "paint": "electric_cyan", "riders": ["mika_courier"]},
		],
	},
	{
		"id": "jungs_dealer", "label": "Die Dealer", "kind": "boys",
		"members": ["marco_dealer", "viktor_trader"],
		"cars": [
			{"owner": "marco_dealer", "car": "bmw_m4_redeyes", "paint": "arctic_pearl", "riders": ["marco_dealer"]},
			{"owner": "viktor_trader", "car": "bmw_m4_redeyes", "paint": "toxic_emerald", "riders": ["viktor_trader"]},
		],
	},
	{
		"id": "jungs_altherren", "label": "Die Stammtisch-Runde", "kind": "boys",
		"members": ["stefan_business", "brenner_police", "heinrich_local"],
		"cars": [
			{"owner": "stefan_business", "car": "gtr_r35_midnight", "paint": "stealth_black", "riders": ["stefan_business", "heinrich_local"]},
			{"owner": "brenner_police", "car": "bmw_m4_redeyes", "paint": "midnight_blue", "riders": ["brenner_police"]},
		],
	},
]


static func group_index_of(npc_id: String) -> int:
	for i in GROUPS.size():
		if (GROUPS[i]["members"] as Array).has(npc_id):
			return i
	return -1


## Prueft die Regeln (fuer Tests): gibt eine Liste von Problemen zurueck (leer = alles in Ordnung).
static func validate() -> Array[String]:
	var problems: Array[String] = []
	var seen := {}
	for g in GROUPS:
		var gid := str(g["id"])
		var members: Array = g["members"]
		var cars: Array = g["cars"]
		var kind := str(g["kind"])
		if kind == "girls":
			if members.size() < 3 or members.size() > 5:
				problems.append("%s: Maedels-Gruppe muss 3-5 gross sein" % gid)
			if cars.size() < 1 or cars.size() > 3:
				problems.append("%s: Maedels brauchen 1-3 Autos" % gid)
			for c in cars:
				if (c["riders"] as Array).size() > 2:
					problems.append("%s: Maedels fahren hoechstens zu zweit" % gid)
		else:
			if members.size() < 2 or members.size() > 3:
				problems.append("%s: Jungs-Gruppe muss 2-3 gross sein" % gid)
			if cars.size() != 2:
				problems.append("%s: Jungs haben immer 2 Autos" % gid)
			if members.size() == 3 and cars.size() == 2:
				var owners := 0
				for m in members:
					for c in cars:
						if str(c["owner"]) == str(m):
							owners += 1
				if owners != 2:
					problems.append("%s: im Trio hat genau einer kein Auto" % gid)
		var rider_ids := {}
		for c in cars:
			var riders: Array = c["riders"]
			if riders.is_empty() or str(riders[0]) != str(c["owner"]):
				problems.append("%s: Fahrer muss der Besitzer sein (%s)" % [gid, str(c["owner"])])
			for r in riders:
				rider_ids[str(r)] = true
		for m in members:
			if not rider_ids.has(str(m)):
				problems.append("%s: %s sitzt in keinem Auto" % [gid, str(m)])
			if seen.has(str(m)):
				problems.append("%s: %s ist in zwei Gruppen" % [gid, str(m)])
			seen[str(m)] = true
	return problems


## Punkte auf einem Kreis (Stehkreis einer Gruppe) um "center".
static func ring_spots(center: Vector3, n: int, radius: float, start_angle: float = 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in n:
		var a := start_angle + TAU * float(i) / float(maxi(n, 1))
		out.append(center + Vector3(cos(a) * radius, 0.0, sin(a) * radius))
	return out


static func ring_radius(n: int, indoors: bool) -> float:
	if indoors:
		return 0.7 + 0.16 * float(n)
	return 0.95 + 0.24 * float(n)
