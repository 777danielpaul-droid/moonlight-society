class_name UtilityBrain
extends RefCounted
## Utility-basierte Entscheidungsfindung der Society-Simulation (Phase 1).
##
## Jede moegliche Aktion an jedem passenden Ort bekommt einen Nutzenwert aus mehreren benannten Faktoren
## (Beduerfnisse, Routine, Arbeitszeit, Interessen, Persoenlichkeit, Ziele, Wetter, Tageszeit, Kosten ...).
## Die Faktoren werden mitgeliefert, damit jede Entscheidung nachvollziehbar protokolliert werden kann.

const W_NEEDS := 4.0
const BLOCK_H := 1.0
const ROUTINE_BONUS := 1.2


## 0..1: wie schlaefrig ist ein NPC zu dieser Uhrzeit (Fruehaufsteher ~ 20-8 Uhr, Nachteulen ~ 1-13 Uhr).
static func sleepiness(hour: float, owl: float) -> float:
	var center := 2.0 + 5.0 * owl
	var x := cos(TAU * (hour - center) / 24.0)
	return pow(maxf(0.0, x), 1.6)


## 0..1: Gewicht des Arbeitsfensters (weiche Raender), verschoben nach Nachteulen-Faktor.
static func work_window(owl: float, hour: float) -> float:
	var start := 7.0 + 4.0 * owl
	var length := 8.5
	var r := fposmod(hour - (start - 1.0), 24.0)
	if r < 1.0:
		return r
	if r < 1.0 + length:
		return 1.0
	if r < 2.0 + length:
		return 1.0 - (r - 1.0 - length)
	return 0.0


static func urgency(v: float) -> float:
	var d := clampf((100.0 - v) / 100.0, 0.0, 1.0)
	return d * d


static func decide(mind: NPCMind, ctx: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var best: Dictionary = {}
	var runner: Dictionary = {}
	for cand in _candidates(mind):
		var s: Dictionary = _score(mind, cand, ctx, rng)
		if s.is_empty():
			continue
		if best.is_empty() or float(s["score"]) > float(best["score"]):
			runner = best
			best = s
		elif runner.is_empty() or float(s["score"]) > float(runner["score"]):
			runner = s
	best["why"] = _explain(best)
	if runner.is_empty():
		best["alt"] = "-"
	else:
		best["alt"] = "%s@%s %.1f" % [str(runner["action"]), str(runner["place"]), float(runner["score"])]
	return best


static func _candidates(mind: NPCMind) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if mind.work_place != "":
		out.append({"action": "work", "place": mind.work_place})
	if mind.home_place != "":
		out.append({"action": "sleep", "place": mind.home_place})
	for pid in SimActions.PLACE_INFO:
		var tags: Array = SimActions.place_tags(str(pid))
		if tags.has("food"):
			out.append({"action": "eat", "place": str(pid)})
		if tags.has("social"):
			out.append({"action": "socialize", "place": str(pid)})
		if SimActions.overlap_count(tags, mind.interests) > 0:
			out.append({"action": "hobby", "place": str(pid)})
	var cur_place := str(mind.intent.get("place_id", mind.home_place))
	if cur_place == "":
		cur_place = "marktplatz"
	out.append({"action": "relax", "place": cur_place})
	return out


## Gibt ein leeres Dictionary zurueck, wenn die Option gerade nicht verfuegbar ist.
static func _score(mind: NPCMind, cand: Dictionary, ctx: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var action: String = str(cand["action"])
	var place: String = str(cand["place"])
	var hour: float = float(ctx["hour"])
	var weekday: int = int(ctx["weekday"])
	var weather: String = str(ctx["weather"])
	var raining: bool = bool(ctx["raining"])
	var tags: Array = SimActions.place_tags(place)
	var needs: Dictionary = mind.needs
	var factors: Array = []
	var total := 0.0

	# --- Verfuegbarkeit ---
	var spend := 0.0
	if action == "eat" or action == "socialize":
		spend = SimActions.place_spend(place) * (1.0 + mind.cash / 3000.0)
		if spend > mind.cash:
			return {}
	if action == "work" and mind.worked_h >= 8.0:
		return {}  # Schichtende
	if action == "eat" and float(needs["hunger"]) >= 65.0:
		return {}
	if action == "sleep" and float(needs["energy"]) >= 92.0:
		return {}

	# --- 1. Beduerfnisse ---
	for need in SimActions.NEED_IDS:
		var v: float = float(needs[need])
		var rel: float = SimActions.rate_for(action, need) - float(SimActions.BASE_DELTA[need])
		if rel > 0.0:
			rel = minf(rel * BLOCK_H, 100.0 - v)
		else:
			rel = rel * BLOCK_H
		var gain: float = rel / float(SimActions.MAX_RATE[need])
		var val: float = W_NEEDS * urgency(v) * gain
		if absf(val) > 0.001:
			factors.append(["%s %d" % [SimActions.NEED_LABELS[need], int(v)], val])
			total += val
	if action == "work":
		var mv: float = mind.money_value()
		var vm: float = W_NEEDS * urgency(mv) * ((mind.income / 10.0) / 3.8)
		factors.append(["Geld %d" % int(mv), vm])
		total += vm

	# --- 2. Routine (bisheriger Tagesplan als Vorliebe, nicht als Zwang) ---
	if action != "sleep" and action != "relax" and place == str(ctx["scheduled_place"]):
		factors.append(["Routine", ROUTINE_BONUS])
		total += ROUTINE_BONUS

	# --- 3. Arbeitszeit ---
	if action == "work":
		var w: float = work_window(mind.chronotype, hour)
		if weekday >= 5 and mind.role_id != "police":
			w *= 0.35
		var wv: float = 4.0 * w - 1.6
		factors.append(["Arbeitszeit", wv])
		total += wv

	# --- 4. Interessen ---
	if action == "hobby" or action == "socialize" or action == "eat":
		var ov: int = SimActions.overlap_count(tags, mind.interests)
		if ov > 0:
			var iv: float = 0.45 * ov
			factors.append(["Interesse", iv])
			total += iv

	# --- 4b. Saettigung und Langeweile ---
	if action == "socialize" and float(needs["social"]) >= 85.0:
		factors.append(["Gesaettigt", -1.0])
		total -= 1.0
	if action == "hobby" and float(needs["fun"]) >= 90.0:
		factors.append(["Gesaettigt", -1.0])
		total -= 1.0
	if action != "work" and action != "sleep" and place == str(mind.intent.get("place_id", "")):
		var hrs: float = float(int(ctx["stamp"]) - mind.place_since) / 60.0
		if hrs > 1.5:
			var bv: float = -minf(3.0, 0.6 * (hrs - 1.5))
			factors.append(["Langeweile", bv])
			total += bv

	if action != "sleep" and place != str(mind.intent.get("place_id", "")) and not mind.recent_places.has(place):
		var nv2: float = 0.5 + 0.7 * float(mind.traits["curiosity"])
		factors.append(["Abwechslung", nv2])
		total += nv2

	# --- 5. Persoenlichkeit ---
	var pv := 0.0
	match action:
		"socialize":
			pv = (float(mind.traits["sociability"]) - 0.5) * 2.0
		"hobby":
			pv = (float(mind.traits["curiosity"]) - 0.5) * 0.8
		"work":
			pv = (float(mind.traits["diligence"]) - 0.5) * 1.6 + (float(mind.traits["ambition"]) - 0.5) * 0.6
		"relax":
			pv = (0.5 - float(mind.traits["diligence"])) * 0.6
	if absf(pv) > 0.001:
		factors.append(["Persoenlichkeit", pv])
		total += pv
	if action == "relax":
		factors.append(["Leerlauf", -0.5])
		total -= 0.5

	# --- 6. Ziele ---
	for g in mind.goals:
		if NPCMind.goal_matches(g, action, tags):
			var gv: float = float(g["weight"]) * 0.8 * (0.6 + 0.8 * float(mind.traits["ambition"]))
			factors.append(["Ziel: %s" % str(g["label"]), gv])
			total += gv

	# --- 7. Wetter ---
	if action != "sleep" and not SimActions.is_indoors(place):
		var wp := 0.0
		if raining:
			wp = -0.6 if (action == "work" and mind.role_id == "police") else -2.2
		elif weather == "foggy":
			wp = -0.3
		if wp != 0.0:
			factors.append(["Wetter", wp])
			total += wp

	# --- 8. Tageszeit ---
	var sleepy: float = sleepiness(hour, mind.chronotype)
	if action == "sleep":
		factors.append(["Tageszeit", 3.0 * sleepy])
		total += 3.0 * sleepy
	else:
		var tv: float = -(0.8 if action == "relax" else 2.0) * sleepy
		if absf(tv) > 0.001:
			factors.append(["Tageszeit", tv])
			total += tv

	# --- 9. Traegheit (nicht ohne Grund hin- und herspringen) ---
	if str(mind.intent.get("action", "")) == action and str(mind.intent.get("place_id", "")) == place:
		var iv2 := 1.0 if action == "sleep" else (0.2 if action == "relax" else 0.5)
		factors.append(["Traegheit", iv2])
		total += iv2

	# --- 10. Kosten ---
	if spend > 0.0:
		var cv: float = -12.0 * spend / (mind.cash + 300.0)
		factors.append(["Kosten", cv])
		total += cv

	# --- 11. Spontaneitaet ---
	var nv: float = rng.randf_range(-1.0, 1.0) * (0.25 + 0.35 * float(mind.traits["curiosity"]))
	factors.append(["Spontaneitaet", nv])
	total += nv

	return {"action": action, "place": place, "score": total, "factors": factors, "spend": spend}


static func _explain(s: Dictionary) -> String:
	var facs: Array = (s["factors"] as Array).duplicate()
	facs.sort_custom(func(a, b): return absf(float(a[1])) > absf(float(b[1])))
	var parts := PackedStringArray()
	for f in facs:
		if str(f[0]) == "Spontaneitaet" and parts.size() > 0:
			continue
		if absf(float(f[1])) < 0.3:
			continue
		parts.append("%s %+.1f" % [str(f[0]), float(f[1])])
		if parts.size() >= 4:
			break
	if parts.is_empty():
		return "kein klarer Grund (Spontaneitaet)"
	return " | ".join(parts)
