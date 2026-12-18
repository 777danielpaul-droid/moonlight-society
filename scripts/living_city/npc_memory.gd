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


static func get_relationship_label(npc_id: String) -> String:
	var rec := get_record(npc_id)
	var met: int = int(rec.get("met", 0))
	var trust: int = int(rec.get("trust", 0))
	var riv: int = int(rec.get("rivalry", 0))
	if riv >= 55:
		return "Erzrivale"
	if riv >= 25:
		return "Rivale"
	if trust >= 55:
		return "Enger Freund"
	if trust >= 25:
		return "Freund"
	if trust <= -25:
		return "Misstrauisch"
	if met >= 2 or trust >= 10:
		return "Bekannter"
	return "Fremder"


static func get_mechanic_discount() -> float:
	# Helping Tarik or building trust with mechanics grants up to 35% off workshop repairs!
	var rec := get_record("tarik_mechanic")
	var trust: int = int(rec.get("trust", 0))
	return clampf(float(maxi(0, trust)) * 0.005, 0.0, 0.35)
