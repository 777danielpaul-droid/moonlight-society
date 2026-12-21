extends Node
## Integrationstest des Gossip-/Ruf-Systems in der Spielwelt:
## echter WorldDirector, echte LivingNPCActors, echtes Society-Autoload, simuliertes Auto und gefaelschte Dialog-UI.
## Start (Szene, damit Autoloads verfuegbar sind):
##   godot --headless --path . res://scripts/sim/tests/social_integration_test.tscn
## ACHTUNG: Der Test schreibt in die echten Spielstaende (GameState/Society). Nutze run_social_tests.sh, das
## user:// vorher sichert und danach wiederherstellt.

## Faengt Dialoge ab, statt sie anzuzeigen.
class FakeUI extends NPCInteractionUI:
	var last: Dictionary = {}

	func open_dialogue(speaker: String, role: String, relation_label: String, activity: String, accent: Color,
			body_text: String, choices: Array[Dictionary]) -> void:
		last = {"speaker": speaker, "role": role, "rel": relation_label, "body": body_text, "choices": choices}

	func has_action(action: String) -> bool:
		for c in (last.get("choices", []) as Array):
			if str(c["action"]) == action:
				return true
		return false


var _fails: Array[String] = []
var _checks: int = 0
var director: WorldDirector
var society: SocietySim
var gs: GossipSystem
var car: CarController
var pc: PlayerCharacter
var ui: FakeUI
var toasts: Array[String] = []
var actors: Dictionary = {}


func _ready() -> void:
	var code: int = await _run()
	get_tree().quit(code)


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("  PASS  ", msg)
	else:
		print("  FAIL  ", msg)
		_fails.append(msg)


func _def(id: String) -> Dictionary:
	for d in NPCDatabase.get_all_citizens():
		if str(d["id"]) == id:
			return d
	return {}


func _entry(id: String) -> Dictionary:
	for e in director._citizens:
		if str(e["def"]["id"]) == id:
			return e
	return {}


func _spawn(id: String, pos: Vector3) -> LivingNPCActor:
	var act := LivingNPCActor.new()
	act.name = "Citizen_" + id
	director.add_child(act)
	act.setup(_def(id), pos, false, "Test")
	_entry(id)["actor"] = act
	actors[id] = act
	return act


func _toast_has(fragment: String) -> bool:
	for t in toasts:
		if t.contains(fragment):
			return true
	return false


func _trust(id: String) -> int:
	return int(NPCMemory.get_record(id).get("trust", 0))


func _setup() -> void:
	society = get_node("/root/Society") as SocietySim
	society.autosave_enabled = false
	GameState.npc_memory.clear()
	car = CarController.new()
	pc = PlayerCharacter.new()
	add_child(car)
	add_child(pc)
	director = WorldDirector.new()
	director.player_car = car
	director.player_character = pc
	add_child(director)
	director.set_process(false)  # alles manuell treiben, kein Zufall durch Spawn-Logik
	ui = FakeUI.new()
	director.interaction_ui = ui
	director.build_living_city()
	society.reset_all()
	gs = society.gossip
	director.toast_requested.connect(func(m: String, _d: float, _c: Color) -> void: toasts.append(m))
	pc.visible = true  # zu Fuss unterwegs (die Test-Spielfigur ist von Haus aus unsichtbar)
	pc.global_position = Vector3(2.0, 0.0, 6.0)
	_spawn("tarik_mechanic", Vector3(0, 0, 0))
	_spawn("hanna_local", Vector3(7, 0, 3))
	_spawn("heinrich_local", Vector3(-5, 0, 20))
	_spawn("kenji_racer", Vector3(45, 0, 0))
	_spawn("chloe_tourist", Vector3(95, 0, 0))


func _run() -> int:  # asynchron: die Gesten-Tests warten auf verzoegerte Emoji-Antworten
	print("=== Gossip-Integration (Spielwelt) ===")
	_setup()
	_test_wiring()
	_test_vehicle_hit()
	_test_stance_and_behaviour()
	_test_overhearing()
	_test_dialogues()
	_test_help_and_threat()
	_test_property_and_burglary()
	await _test_gestures()
	_test_events_and_recognition()
	_test_pure_helpers()
	print("")
	if _fails.is_empty():
		print("ERGEBNIS: alle %d Pruefungen bestanden" % _checks)
		return 0
	print("ERGEBNIS: %d von %d Pruefungen fehlgeschlagen:" % [_fails.size(), _checks])
	for f in _fails:
		print("  - ", f)
	return 1


func _test_wiring() -> void:
	print("[1] Verdrahtung")
	_check(director.social != null and is_instance_valid(director.social), "WorldDirector besitzt die SocialBridge")
	_check(society.graph.edge_count() >= 40 and gs.memories.is_empty(), "Graph geseat, Gerede-Speicher leer nach Neustart")
	_check(DestructibleProp.hit_hook.is_valid() and BurglaryHouse.event_hook.is_valid(), "Hooks fuer Sachschaden und Einbruch sind gesetzt")
	_check(director.get_spawned_actors().size() == 5, "5 Test-NPCs sichtbar")


func _test_vehicle_hit() -> void:
	print("[2] Auto faehrt NPC an (Meldung von NPCKnockdown)")
	var b := director.social
	_check(NPCKnockdown.vehicle_hit_hook.is_valid(), "NPCKnockdown meldet Treffer an die SocialBridge (Hook gesetzt)")
	var tarik: LivingNPCActor = actors["tarik_mechanic"]
	var other_car := Node3D.new()
	add_child(other_car)
	NPCKnockdown.vehicle_hit_hook.call(tarik, 45.0, other_car, Vector3.FORWARD)
	_check(gs.incidents.is_empty(), "Verkehr/Fremdfahrzeug trifft NPC: kein Vorfall fuer den Spieler")
	NPCKnockdown.vehicle_hit_hook.call(tarik, 45.0, car, Vector3.FORWARD)
	_check(gs.incidents.size() == 1, "Spielerauto trifft Tarik: genau ein Vorfall")
	var inc: Dictionary = gs.incidents.values()[0]
	_check(str(inc["kind"]) == "vehicle_hit" and str(inc["victim"]) == "tarik_mechanic", "Vorfall: Tarik wurde angefahren")
	_check((inc["witnesses"] as Array) == ["hanna_local", "heinrich_local"], "Augenzeugen sind genau die NPCs in der Naehe (%s)" % str(inc["witnesses"]))
	_check(float(inc["severity"]) > 0.6, "Schwere folgt dem Tempo (45 km/h -> %.2f)" % float(inc["severity"]))
	_check(tarik._bubble_text != "", "Tarik ruft etwas")
	_check(str(NPCMemory.get_record("tarik_mechanic")["last_note"]) == "fuhr dich an", "die direkte Beziehung (NPCMemory) merkt sich den Vorfall")
	NPCKnockdown.vehicle_hit_hook.call(tarik, 45.0, car, Vector3.FORWARD)
	_check(gs.incidents.size() == 1, "kein Doppelzaehlen (Abklingzeit)")
	_check(gs.memories_of("kenji_racer").is_empty() and gs.opinion("kenji_racer", 0) == 0.0 and gs.opinion("chloe_tourist", 0) == 0.0,
		"Kenji (45 m) und Chloe (95 m) haben nichts gesehen: keine globale Aenderung")
	_check(int(society.reputation()["informed"]) == 3, "nur 3 von 18 wissen Bescheid (Opfer + 2 Zeugen)")
	_check(_toast_has("angefahren") and _toast_has("2 Augenzeugen"), "Spieler bekommt die Rueckmeldung samt Augenzeugenzahl")
	other_car.free()
	_check(b != null, "SocialBridge lebt")


func _test_stance_and_behaviour() -> void:
	print("[3] Haltung und sichtbares Verhalten")
	director.social.refresh_stances()
	var tarik: LivingNPCActor = actors["tarik_mechanic"]
	var hanna: LivingNPCActor = actors["hanna_local"]
	_check(GossipSystem.stage_rank(tarik.social_stage) >= 2, "Opfer Tarik haelt Abstand (%s)" % tarik.social_stage)
	_check(GossipSystem.stage_rank(hanna.social_stage) >= 1, "Augenzeugin Hanna ist reserviert oder schlimmer (%s)" % hanna.social_stage)
	_check(actors["kenji_racer"].social_stage == "neutral" and actors["chloe_tourist"].social_stage == "neutral", "Unbeteiligte bleiben neutral")
	var lbl := NPCMemory.get_relationship_label("tarik_mechanic")
	_check(lbl == "Misstrauisch" or lbl == "Ablehnend" or lbl == "Feindselig", "Namensschild/Beziehung zeigt die Haltung (%s)" % lbl)
	_check(NPCMemory.get_relationship_label("chloe_tourist") == "Fremder", "Chloe bleibt ein Fremder")
	var before := tarik.global_position.distance_to(pc.global_position)
	for i in range(8):
		tarik.update_actor(0.5, pc.global_position)
	var after := tarik.global_position.distance_to(pc.global_position)
	_check(after > before + 1.0, "Tarik geht dem Spieler aus dem Weg (%.1f m -> %.1f m)" % [before, after])
	var test_actor: LivingNPCActor = actors["chloe_tourist"]
	test_actor.set_social_stage("rejecting")
	_check(test_actor._social_ignores and test_actor._social_avoids, "ablehnend: ignoriert und meidet")
	test_actor.set_social_stage("hostile")
	_check(not test_actor._social_ignores and not test_actor._social_avoids, "feindselig: bleibt stehen und konfrontiert")
	test_actor.set_social_stage("neutral")


func _test_overhearing() -> void:
	print("[4] Der Spieler hoert Gerede mit")
	var inc_id: String = str(gs.incidents.keys()[0])
	var tarik: LivingNPCActor = actors["tarik_mechanic"]
	var kenji: LivingNPCActor = actors["kenji_racer"]
	var r := gs.force_tell("tarik_mechanic", "kenji_racer", inc_id, "meisterwerkstatt", 100)
	_check(not r.is_empty(), "Tarik erzaehlt Kenji davon")
	_check(tarik._bubble_text.begins_with("Pass auf den Typen") and tarik._bubble_text.contains("umgefahren"),
		"Spieler (6 m entfernt) hoert: \"%s\"" % tarik._bubble_text)
	_check(kenji._bubble_text != "" and kenji._bubble_delay > 0.0, "Kenji antwortet verzoegert: \"%s\"" % kenji._bubble_text)
	# Kenji steht ca. 43 m vom Spieler entfernt: was er Chloe erzaehlt, darf nicht als Sprechblase erscheinen.
	kenji._bubble_text = ""
	var r2 := gs.force_tell("kenji_racer", "chloe_tourist", inc_id, "meisterwerkstatt", 110)
	_check(not r2.is_empty() and kenji._bubble_text == "", "Gerede ausserhalb der Hoerweite bleibt unsichtbar (aber wird weitergegeben)")


func _test_dialogues() -> void:
	print("[5] Dialoge spiegeln die Haltung")
	director.open_npc_conversation(_entry("chloe_tourist"))
	_check(ui.has_action("friendly_chat") and ui.has_action("threaten_npc") and not str(ui.last["body"]).contains("Man erzaehlt"), "Neutraler NPC: normales Gespraech")
	director.open_npc_conversation(_entry("tarik_mechanic"))
	var body := str(ui.last["body"])
	print("    Tarik: \"%s\"" % body)
	_check(body.contains("Du hast mich") and body.contains("umgefahren"), "Opfer nennt den Grund aus eigener Erfahrung")
	_check(not ui.has_action("friendly_chat"), "Tarik verweigert Freundschaft (Option fehlt)")
	var heinrich_stage := str(NPCMemory.social_stance("heinrich_local")["stage"])
	director.open_npc_conversation(_entry("heinrich_local"))
	print("    Heinrich (%s): \"%s\"" % [heinrich_stage, str(ui.last["body"])])
	_check(str(ui.last["body"]).contains("Ich hab gesehen, wie du Tarik"), "Augenzeuge nennt, was er gesehen hat")
	# Eskalation: Tarik wird zusaetzlich bestohlen und bedroht -> lehnt ab / feindselig
	gs.report_incident("theft", "tarik_mechanic", "meisterwerkstatt", 5, [], 0.9)
	gs.report_incident("threat", "tarik_mechanic", "meisterwerkstatt", 5, [], 0.9)
	var rank := NPCMemory.stance_rank("tarik_mechanic")
	_check(rank >= 3, "nach weiteren Vorfaellen lehnt Tarik den Spieler ab (Rang %d)" % rank)
	director.open_npc_conversation(_entry("tarik_mechanic"))
	body = str(ui.last["body"])
	print("    Tarik: \"%s\"" % body)
	_check((body.contains("Verschwinde") or body.contains("Mit dir rede ich nicht")) and ui.last["choices"].size() == 1 and ui.has_action("close"),
		"abgelehnt: nur noch Weggehen, keine Gefallen")
	_check(NPCMemory.get_mechanic_discount() == 0.0, "Werkstattrabatt entfaellt")
	var t0 := _trust("tarik_mechanic")
	director.handle_choice("friendly_chat", {"npc_id": "tarik_mechanic"})
	director.handle_choice("close", {"npc_id": "tarik_mechanic"})
	_check(_trust("tarik_mechanic") == t0, "weder Plaudern noch Verabschieden verbessert die Beziehung")
	var c0 := _trust("chloe_tourist")
	director.handle_choice("friendly_chat", {"npc_id": "chloe_tourist"})
	_check(_trust("chloe_tourist") == c0 + 10, "bei neutralen NPCs wirkt Plaudern wie gewohnt (+10)")


func _test_help_and_threat() -> void:
	print("[6] Hilfe und Drohung")
	var n := gs.incidents.size()
	director.handle_choice("help_breakdown", {"npc_id": "hanna_local"})
	_check(gs.incidents.size() == n + 1, "Hilfe bei der Autopanne erzeugt einen Vorfall")
	var last: Dictionary = gs.incidents.values()[gs.incidents.size() - 1]
	_check(str(last["kind"]) == "help" and str(last["victim"]) == "hanna_local", "Art und Beguenstigte stimmen")
	_check(float(gs.find_memory("hanna_local", str(last["id"]))["valence"]) > 0.0, "Hanna merkt sich etwas Positives")
	director.handle_choice("threaten_npc", {"npc_id": "chloe_tourist"})
	var thr: Dictionary = gs.incidents.values()[gs.incidents.size() - 1]
	_check(str(thr["kind"]) == "threat" and str(thr["victim"]) == "chloe_tourist", "Einschuechtern erzeugt einen Droh-Vorfall")
	_check(gs.opinion("chloe_tourist", 0) < -10.0 and actors["chloe_tourist"]._bubble_text != "", "Chloe ist verschreckt und reagiert")


func _test_property_and_burglary() -> void:
	print("[7] Sachschaden und Diebstahl")
	var b := director.social
	var n := gs.incidents.size()
	b._on_prop_hit(Vector3(2, 0, 2), 12.0, car)
	_check(gs.incidents.size() == n + 1 and str(gs.incidents.values()[gs.incidents.size() - 1]["kind"]) == "property_damage", "Sachschaden mit Augenzeugen wird zum Vorfall")
	b._prop_cd = 0.0
	b._on_prop_hit(Vector3(2, 0, 2), 12.0, Node.new())
	b._on_prop_hit(Vector3(2, 0, 2), 2.0, car)
	b._on_prop_hit(Vector3(900, 0, 900), 12.0, car)
	_check(gs.incidents.size() == n + 1, "fremde Verursacher, Schleichfahrt und unbeobachteter Schaden zaehlen nicht")
	BurglaryHouse.event_hook.call("loot", Vector3(3, 0, 3))
	var th: Dictionary = gs.incidents.values()[gs.incidents.size() - 1]
	_check(str(th["kind"]) == "theft" and str(th["victim"]) == "" and (th["witnesses"] as Array).size() >= 2, "Diebstahl vor Zeugen wird gemeldet")
	var m := gs.incidents.size()
	BurglaryHouse.event_hook.call("loot", Vector3(900, 0, 900))
	_check(gs.incidents.size() == m, "Diebstahl ohne Zeugen bleibt unbemerkt")


func _emote_text(act: LivingNPCActor) -> String:
	return act._emote.text if act._emote != null and act._emote.is_showing() else ""


func _count_incidents(kind: String, victim: String) -> int:
	var n := 0
	for inc in gs.incidents.values():
		if str(inc["kind"]) == kind and str(inc["victim"]) == victim:
			n += 1
	return n


func _test_gestures() -> void:
	print("[8] Gesten, Beschimpfen, Angreifen, Emoji-Reaktionen")
	var b := director.social
	b.set_process(false)  # keine zufaelligen Eigen-Gesten waehrend der Wartezeiten
	var marco: LivingNPCActor = _spawn("marco_dealer", Vector3(2.0, 0.0, 8.5))  # 2.5 m vor dem Spieler
	# --- nette Geste
	b._gesture_cd = 0.0
	b.player_gesture("nice")
	var mine := b._player_emote_foot
	_check(mine != null and mine.is_showing() and SocialBridge.NICE_EMOTES.has(mine.text), "Spieler winkt: Emoji-Blase ueber dem Spieler (%s)" % (mine.text if mine else "-"))
	await get_tree().create_timer(0.7).timeout
	_check(SocialBridge.REPLY_THANKS.has(_emote_text(marco)), "neutraler NPC antwortet freundlich (%s)" % _emote_text(marco))
	_check(_count_incidents("compliment", "marco_dealer") == 1, "nette Geste wird als Vorfall 'freundlich gegruesst' festgehalten")
	b._gesture_cd = 0.0
	b.player_gesture("nice")
	_check(_count_incidents("compliment", "marco_dealer") == 1, "dieselbe Geste am selben Tag zaehlt nicht doppelt")
	await get_tree().create_timer(0.7).timeout
	# --- Beschimpfen
	b._gesture_cd = 0.0
	b.player_gesture("insult")
	_check(SocialBridge.INSULT_EMOTES.has(b._player_emote_foot.text), "Spieler schimpft: Beschimpfungs-Emoji ueber dem Spieler (%s)" % b._player_emote_foot.text)
	await get_tree().create_timer(0.7).timeout
	var reply := _emote_text(marco)
	var all_replies: Array = SocialBridge.REPLY_ANGRY + SocialBridge.REPLY_HURT + SocialBridge.REPLY_COOL
	_check(all_replies.has(reply), "NPC antwortet je nach Temperament mit Emoji (%s)" % reply)
	_check(_count_incidents("insult", "marco_dealer") == 1 and str(NPCMemory.get_record("marco_dealer")["last_note"]) == "beschimpfte dich", "Beschimpfung wird zum Vorfall und der NPC merkt es sich")
	b._gesture_cd = 0.0
	b.player_gesture("insult")
	_check(_count_incidents("insult", "marco_dealer") == 1, "Dauerschimpfen erzeugt nicht jedes Mal einen neuen Vorfall (Abklingzeit)")
	_check(gs.opinion("marco_dealer", 0) < 0.0, "Marco denkt jetzt schlechter ueber den Spieler (%.1f)" % gs.opinion("marco_dealer", 0))
	await get_tree().create_timer(0.7).timeout
	# --- Angreifen
	var before := _count_incidents("assault", "marco_dealer")
	b._gesture_cd = 0.0
	b.player_attack()
	_check(_count_incidents("assault", "marco_dealer") == before + 1, "Schlag erzeugt den Vorfall 'angegriffen'")
	_check(marco._knock.is_active(), "Marco wird umgeworfen (NPCKnockdown uebernimmt den Sturz)")
	_check(not marco.is_body_enabled() or marco._knock.is_active(), "...und ist waehrend des Sturzes nicht ansprechbar")
	var inc: Dictionary = gs.incidents.values()[gs.incidents.size() - 1]
	_check(str(inc["kind"]) == "assault" and (inc["witnesses"] as Array).size() >= 2, "Augenzeugen des Schlags: %s" % str(inc["witnesses"]))
	await get_tree().create_timer(0.6).timeout
	var fear: Array = SocialBridge.REPLY_SCARED + SocialBridge.REPLY_FIGHT
	_check(fear.has(_emote_text(marco)), "Marco reagiert mit Schreck- oder Kampf-Emoji (%s)" % _emote_text(marco))
	b._gesture_cd = 0.0
	toasts.clear()
	b.player_attack()
	_check(_count_incidents("assault", "marco_dealer") == before + 1 and _toast_has("Niemand in Reichweite"), "wer schon am Boden liegt, wird nicht erneut geschlagen")
	var far := _spawn("stefan_business", Vector3(2.0, 0.0, 40.0))
	b._gesture_cd = 0.0
	toasts.clear()
	pc.visible = false
	b.player_attack()
	_check(_toast_has("aussteigen"), "im Auto kann man nicht zuschlagen")
	pc.visible = true
	b._gesture_cd = 0.0
	b.player_attack()
	_check(_count_incidents("assault", "stefan_business") == 0, "ein NPC ausser Reichweite (34 m) wird nicht getroffen")
	# --- Gesten ohne NPC in Reichweite: nur die Blase
	var n_inc := gs.incidents.size()
	pc.global_position = Vector3(500, 0, 500)
	b._gesture_cd = 0.0
	b.player_gesture("insult")
	_check(gs.incidents.size() == n_inc and b._player_emote_foot.is_showing(), "ohne NPC in der Naehe nur die Blase, kein Vorfall")
	pc.global_position = Vector3(2.0, 0.0, 6.0)
	# --- Eigene Gesten der NPCs je nach Haltung
	var tarik: LivingNPCActor = actors["tarik_mechanic"]
	var focus := director.get_focus_position()
	var st_t := NPCMemory.social_stance("tarik_mechanic")
	var shown := ""
	for i in range(60):
		b._emote_cd["tarik_mechanic"] = 0.0
		b._emote_global_cd = 0.0
		b._npc_emote("tarik_mechanic", tarik, st_t, focus)
		shown = _emote_text(tarik)
		if shown != "":
			break
	_check(SocialBridge.STANCE_EMOTES["hostile"].has(shown) or SocialBridge.STANCE_EMOTES["rejecting"].has(shown), "feindseliger Tarik beschimpft den Spieler mit Emojis (%s)" % shown)
	var viktor := _spawn("viktor_trader", Vector3(-2.0, 0.0, 8.0))
	NPCMemory.record_interaction("viktor_trader", 40, 0, "chat", "nett")
	shown = ""
	for i in range(60):
		b._emote_cd["viktor_trader"] = 0.0
		b._emote_global_cd = 0.0
		b._npc_emote("viktor_trader", viktor, NPCMemory.social_stance("viktor_trader"), focus)
		shown = _emote_text(viktor)
		if shown != "":
			break
	var friendly: Array = SocialBridge.FRIEND_EMOTES + SocialBridge.STANCE_EMOTES["fond"] + SocialBridge.STANCE_EMOTES["admiring"]
	_check(friendly.has(shown), "ein Freund des Spielers winkt oder lacht von sich aus (%s)" % shown)
	var stefan: LivingNPCActor = far
	stefan.global_position = Vector3(2.0, 0.0, 12.0)
	var quiet := true
	for i in range(60):
		b._emote_cd["stefan_business"] = 0.0
		b._emote_global_cd = 0.0
		b._npc_emote("stefan_business", stefan, NPCMemory.social_stance("stefan_business"), focus)
		if _emote_text(stefan) != "":
			quiet = false
	_check(quiet, "neutrale Fremde bleiben still")
	var far_tarik := tarik.global_position
	tarik.global_position = Vector3(2.0, 0.0, 60.0)
	tarik._emote.hide_now()
	b._emote_cd["tarik_mechanic"] = 0.0
	b._emote_global_cd = 0.0
	for i in range(30):
		b._emote_cd["tarik_mechanic"] = 0.0
		b._npc_emote("tarik_mechanic", tarik, st_t, focus)
	_check(_emote_text(tarik) == "", "zu weit weg: keine Gesten")
	tarik.global_position = far_tarik
	# --- Dialog bietet die neuen Aktionen an
	director.open_npc_conversation(_entry("viktor_trader"))
	_check(ui.has_action("gesture_nice") and ui.has_action("gesture_insult") and ui.has_action("attack_npc"), "Dialog bietet Winken, Beschimpfen und Angreifen an")
	var n2 := _count_incidents("insult", "viktor_trader")
	b._gesture_cd = 0.0
	director.handle_choice("gesture_insult", {"npc_id": "viktor_trader"})
	_check(_count_incidents("insult", "viktor_trader") == n2 + 1, "Dialogoption 'Beschimpfen' wirkt wie die Taste")
	# --- Neueste Reaktion gewinnt
	var viktor2: LivingNPCActor = viktor
	viktor2.emote("😊", 2.0, Color.WHITE, 0.3)
	viktor2.emote("🤬💢", 2.0, Color.WHITE, 0.0)
	await get_tree().create_timer(0.6).timeout
	_check(_emote_text(viktor2) == "🤬💢", "eine verzoegerte Blase ueberschreibt keine neuere Reaktion")
	# --- Emoji-Blase selbst
	var bubble := EmoteBubble.new()
	add_child(bubble)
	bubble.pop("🤬💢", 1.0)
	_check(bubble.is_showing() and EmoteBubble.glyph_count("🤬💢") == 2 and EmoteBubble.glyph_count("❤️") == 1, "Blase zeigt Emojis; Variationsselektor zaehlt nicht als eigenes Zeichen")
	bubble._process(0.8)
	_check(bubble.is_showing(), "...bleibt sichtbar bis kurz vor Ablauf")
	bubble._process(0.5)
	_check(not bubble.is_showing() and not bubble.visible, "...und verschwindet danach")
	bubble.free()


func _test_events_and_recognition() -> void:
	print("[9] Gefallen-Events und Wiedererkennen")
	for id in society.minds.keys():
		gs.report_incident("assault", str(id), "marktplatz", 5, [], 0.9)
		gs.report_incident("assault", str(id), "marktplatz", 5, [], 0.9)
	var allowed := true
	for i in range(30):
		director._clear_encounter()
		director._spawn_dynamic_event(pc.global_position)
		if not director.active_encounter.is_empty():
			var t := str(director.active_encounter["type"])
			if t != "spontaneous_race" and t != "police_check":
				allowed = false
	director._clear_encounter()
	_check(allowed, "wer den Spieler hasst, bittet ihn um keine Gefallen (30 Versuche)")
	toasts.clear()
	var b := director.social
	pc.global_position = Vector3(1.5, 0.0, 1.5)
	actors["tarik_mechanic"].global_position = Vector3(0, 0, 0)
	var seen: Dictionary = {}
	b._noticed.clear()  # Tarik wurde in Abschnitt [3] heute schon wiedererkannt
	for i in range(8):
		b._notice_cd = 0.0  # Abklingzeit zwischen NPCs ausschalten, damit alle nahen NPCs drankommen
		b.refresh_stances()
	for t in toasts:
		for id in actors:
			if t.contains(str(_def(str(id))["name"])):
				seen[id] = int(seen.get(id, 0)) + 1
	var max_per_npc := 0
	for id in seen:
		max_per_npc = maxi(max_per_npc, int(seen[id]))
	_check(seen.size() >= 2 and max_per_npc == 1, "nahe NPCs erkennen den Spieler wieder, jeder nur einmal je Tag (%s)" % str(seen))
	var text_ok := false
	for t in toasts:
		if t.contains("wendet sich ab") or t.contains("feindselig"):
			text_ok = true
	_check(text_ok, "Meldung: erkennt dich wieder und wendet sich ab / starrt feindselig")
	var next_day: int = GameState.current_day + 1
	GameState.current_day = next_day
	toasts.clear()
	b._notice_cd = 0.0
	b.refresh_stances()
	_check(toasts.size() >= 1, "am naechsten Tag erkennen sie ihn erneut")
	GameState.current_day = next_day - 1


func _test_pure_helpers() -> void:
	print("[10] Reine Hilfsfunktionen")
	_check(SocialBridge.hit_severity(10.0) < SocialBridge.hit_severity(40.0) and SocialBridge.hit_severity(200.0) == 1.0, "Schwere waechst mit dem Tempo")
	_check(SocialBridge.nearest_place(Vector3(0, 0, 0)) != "" and SocialBridge.nearest_place(Vector3(0, 0, 1700)) != SocialBridge.nearest_place(Vector3(0, 0, 0)), "naechster Ort in Alt- und Suedstadt")
	_check(SocialBridge.witness_ids({"a": Vector3(5, 0, 0), "b": Vector3(30, 0, 0), "c": Vector3(0, 0, 3)}, Vector3.ZERO, 26.0, "c") == ["a"], "Augenzeugen: nur im Umkreis, ohne das Opfer")
	_check(NPCMemory.label_from(0, 0, 60, "neutral") == "Erzrivale" and NPCMemory.label_from(5, 70, 0, "hostile") == "Feindselig"
		and NPCMemory.label_from(0, 0, 0, "fond") == "Wohlgesonnen" and NPCMemory.label_from(5, 40, 0, "neutral") == "Freund",
		"Beziehungslabel: Rivalitaet, Feindschaft, Wohlwollen, Freundschaft")
