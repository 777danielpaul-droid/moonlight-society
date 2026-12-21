class_name NPCMemory
extends RefCounted
## Persistent NPC Memory & Relationship System backed by GameState.npc_memory.
## Remembers every encounter, favor, shared race, trade, friendship & rivalry!


static func get_record(npc_id: String) -> Dictionary:
	if not GameState.npc_memory.has(npc_id):
		GameState.npc_memory[npc_id] = {
			"met": 0,
			"trust": 0,
			"rivalry": 0,
			"helped": 0,
			"races": 0,
			"player_wins": 0,
			"deals": 0,
			"last_event": "",
			"last_note": "",
			"last_day": -1,
		}
	return GameState.npc_memory[npc_id]


static func record_interaction(
	npc_id: String,
	trust_delta: int = 0,
	rivalry_delta: int = 0,
	event_tag: String = "",
	note: String = "",
	stat_key: String = ""
) -> Dictionary:
	var rec := get_record(npc_id)
	rec["met"] = int(rec.get("met", 0)) + 1
	rec["trust"] = clampi(int(rec.get("trust", 0)) + trust_delta, -100, 100)
	rec["rivalry"] = clampi(int(rec.get("rivalry", 0)) + rivalry_delta, 0, 100)
	if event_tag != "":
		rec["last_event"] = event_tag
	if note != "":
		rec["last_note"] = note
	if stat_key != "" and rec.has(stat_key):
		rec[stat_key] = int(rec[stat_key]) + 1
	rec["last_day"] = GameState.current_day
	GameState.npc_memory[npc_id] = rec
	GameState.save_game()
	return rec


## Society-Autoload (Geruechte-/Ruf-System). Null, wenn die Simulation nicht laeuft (z. B. in Werkzeug-Skripten).
static func _society() -> SocietySim:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null("Society") as SocietySim
	return null


## Haltung des NPCs gegenueber dem Spieler: direkte Beziehung (trust) + was er ueber den Spieler gehoert und gesehen
## hat. Leeres Dictionary, wenn die Society nicht laeuft. Siehe GossipSystem.stance_for().
static func social_stance(npc_id: String) -> Dictionary:
	var soc := _society()
	if soc == null:
		return {}
	return soc.social_stance(npc_id, float(get_record(npc_id).get("trust", 0)))


## Rang der Haltung: <= 0 freundlich/neutral, 1 unfreundlich, 2 meidet, 3 lehnt ab, 4 feindselig.
static func stance_rank(npc_id: String) -> int:
	var st := social_stance(npc_id)
	return 0 if st.is_empty() else int(st["rank"])


## Bezeichnung aus direkter Beziehung und sozialer Haltung (rein, ohne Spielzustand - gut testbar).
static func label_from(met: int, trust: int, riv: int, stage: String) -> String:
	if riv >= 55:
		return "Erzrivale"
	if riv >= 25:
		return "Rivale"
	match stage:
		"hostile":
			return "Feindselig"
		"rejecting":
			return "Ablehnend"
		"avoiding":
			return "Misstrauisch"
		"unfriendly":
			return "Reserviert"
	var base := "Fremder"
	if trust >= 55:
		base = "Enger Freund"
	elif trust >= 25:
		base = "Freund"
	elif trust <= -25:
		base = "Misstrauisch"
	elif met >= 2 or trust >= 10:
		base = "Bekannter"
	if (stage == "fond" or stage == "admiring") and (base == "Fremder" or base == "Bekannter"):
		return "Wohlgesonnen"
	return base


static func get_relationship_label(npc_id: String) -> String:
	var rec := get_record(npc_id)
	var st := social_stance(npc_id)
	return label_from(int(rec.get("met", 0)), int(rec.get("trust", 0)), int(rec.get("rivalry", 0)),
		"neutral" if st.is_empty() else str(st["stage"]))


## Rabatt in der Werkstatt: wer bei Tarik einen guten Ruf hat, zahlt weniger; wer ihn verprellt hat, zahlt vollen Preis.
static func get_mechanic_discount() -> float:
	var rec := get_record("tarik_mechanic")
	var trust: int = int(rec.get("trust", 0))
	var st := social_stance("tarik_mechanic")
	if not st.is_empty():
		if int(st["rank"]) >= 3:
			return 0.0
		trust = int(round(float(st["score"])))
	return clampf(float(maxi(0, trust)) * 0.005, 0.0, 0.35)
