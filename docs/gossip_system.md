# NPC Gossip, Ruf & soziale Konsequenzen

Aus dem, was der Spieler tut, entstehen soziale Folgen: NPCs merken sich Vorfaelle, erzaehlen sie weiter, glauben
sie (oder nicht) und reagieren darauf. Es gibt **keine globale Rufzahl, die bei einem Vorfall springt**.

## Bausteine

| Datei | Aufgabe |
|---|---|
| `scripts/sim/relationship_graph.gd` | NPC<->NPC-Beziehungen (Vertrautheit, Zuneigung, Vertrauen, Rivalitaet). Wird von `SocietySim` besessen und mit Startbeziehungen geseat (`friends` in den Definitionen + `NPCDatabase.get_social_ties()`). Gespraeche vertiefen Bekanntschaften. |
| `scripts/sim/gossip_system.gd` | Kern: Vorfaelle, soziales Gedaechtnis, Glaubwuerdigkeit, Weitergabe, Haltung, abgeleiteter Ruf, Speichern/Laden. Reine Simulation, keine Spielwelt. |
| `scripts/sim/society_sim.gd` | Besitzt `graph` und `gossip`, fuettert `gossip.step()` einmal pro Zeitschritt, speichert alles mit (`"social"`), API: `report_player_incident()`, `social_stance()`, `reputation()`. |
| `scripts/living_city/social_bridge.gd` | Spielwelt -> Vorfaelle (Augenzeugen, Auto trifft NPC, Sachschaden, Einbruch, Hilfe, Drohung) und Haltung -> Verhalten (Wiedererkennen, Sprechblasen, Mithoeren). |
| `scripts/living_city/npc_memory.gd` | Bestehende Spieler<->NPC-Beziehung. Label und Werkstattrabatt beruecksichtigen jetzt die soziale Haltung. |
| `scripts/living_city/npc_knockdown.gd` | Erkennt und inszeniert den Autotreffer, meldet ihn ueber `NPCKnockdown.vehicle_hit_hook` an die SocialBridge. |

## Ablauf eines Vorfalls

1. **Melden** (`report_incident`): Nur Opfer und Augenzeugen (NPCs im Umkreis von 26 m, die gerade sichtbar sind)
   kennen den Vorfall, aus erster Hand. Alle anderen: Meinung exakt unveraendert.
2. **Weitererzaehlen** (`step`): Nur NPCs am selben Ort sprechen miteinander (abhaengig von Tagesplan, Geselligkeit,
   Abklingzeit). Der Erzaehler waehlt, was ihm am wichtigsten ist (Opfer: immer; Negatives eher als Positives),
   hoechstens 4 Mal bei Selbsterlebtem, 2 Mal bei Gehoertem, nie an Beteiligte, nach spaetestens 4 Stationen und 5 Tagen Schluss.
   Freunde des Opfers erfahren es zuerst, Unbeteiligte und andere Stadtviertel seltener.
3. **Glauben** (`assess_credibility`): Vertrauen in den Erzaehler, Fremdheit (Fremde sind skeptisch), Hoerensagen-Abschlag
   je Station, Persoenlichkeit (Vertraeglichkeit), eigene Erfahrung mit dem Spieler. Wiederholung durch *andere* Erzaehler
   erhoeht die Glaubwuerdigkeit (noisy-or), derselbe Erzaehler nur wenig. Unter 0.25 hat ein Geruecht keine Wirkung, unter 0.05
   wird es sofort abgetan.
4. **Merken**: Jede Erinnerung speichert *was* (Art, Schwere), *wer* (Opfer), *wann* (Zeitpunkt, Hoerzeitpunkt), *wo*,
   *wer es gesehen* hat (Vorfall-Protokoll), *wer es erzaehlt hat* (`from`, `chain`), *wie oft/von wem gehoert*,
   *Glaubwuerdigkeit* und daraus die *Wirkung auf die Beziehung* (`memory_effect`). Erinnerungen verblassen
   (Halbwertszeit 4 bis 10 Tage) und werden irgendwann vergessen.
5. **Haltung** (`stance_for`): direkte Beziehung (NPCMemory-Vertrauen) + Gerede -> Punktestand -> Stufe (je nach Temperament/Vertraeglichkeit):

| Stufe | Verhalten |
|---|---|
| wohlgesonnen / bewundernd | Namensschild "Wohlgesonnen", Lächeln beim Wiedererkennen |
| neutral | normal |
| reserviert | knappe Antworten, Plaudern bringt weniger Vertrauen, beschwert sich ab ca. -15 bei anderen |
| misstrauisch | geht auf Abstand, erzaehlt mehr negative Geschichten, keine Freundschaft |
| ablehnend | ignoriert den Spieler, verweigert Gefallen (keine Events, kein Werkstattrabatt, nur "Weggehen") |
| feindselig | konfrontiert, "Verschwinde!" |

6. **Ruf** (`reputation`): abgeleitet, nicht gespeichert. Mittelwert aller Buerger (wer nichts weiss, zaehlt mit 0),
   Sicht der Eingeweihten und je Stadtviertel, dazu Etikett (Unbekannt, Zwielichtig, Verrufen, Angesehen ...).

## In der Spielwelt verdrahtet

* Autotreffer (NPCKnockdown -> `vehicle_hit`), Sachschaden (`DestructibleProp.hit_hook`, nur mit Augenzeugen),
  Einbruch/Diebstahl (`BurglaryHouse.event_hook`, nur mit Augenzeugen).
* Hilfe bei Autopanne (`help`), Streit schlichten (`mediate`), Gefallen/Lieferung (`favor`), Dialogoption "Einschuechtern" (`threat`).
* NPCs gehen auf Abstand, schauen weg, sprechen Hoerensagen im Dialog als solches an ("Man erzaehlt sich ...").
* Gerede in 24 m Naehe erscheint als Sprechblase (mit verzoegerter Antwort des Zuhoerers).
* Debug-Overlay (F9, F10): Ruf, Haltung des gewaehlten NPCs, seine Erinnerungen mit Quelle/Kette, letztes Gerede.

* **Gesten und Emoji-Blasen** (`SocialBridge`, `EmoteBubble`): Taste **Q** (nett), **X** (beschimpfen), **H** (zu Fuss schlagen)
  und gleichnamige Dialogoptionen. Der Spieler bekommt eine kleine Emoji-Blase, der naechste NPC in 14 m (Schlag: 2,9 m) reagiert:
  Heissbluetige und Feinde schimpfen zurueck (🤬💢), Sanftmuetige sind getroffen (😢), andere verdrehen die Augen (🙄); wer geschlagen wird,
  fliegt ueber `NPCKnockdown` um und reagiert mit Schreck (😱) oder Kampflust (🤬👊). Daraus werden die Vorfaelle `compliment`
  (hoechstens einmal je Tag und NPC), `insult` (Abklingzeit 20 s) und `assault` (6 s), jeweils mit Augenzeugen.
* NPCs gestikulieren auch von sich aus, wenn der Spieler in 12,5 m Naehe ist: Feinde beschimpfen ihn per Emoji, Freunde winken, neutrale
  Fremde bleiben still. Die Emoji-Listen stehen als Konstanten oben in `social_bridge.gd` (`STANCE_EMOTES`, `REPLY_*`, `NICE_EMOTES` ...).
  Sichtpruefung der Blasen: `EMOTE_OUT=/tmp/x.png godot --path . res://_werkzeuge/emote_check.tscn` (mit Fenster).

Nur als API vorhanden (noch kein Ausloeser im Spiel): `protect`, `mistreat`, z. B. per
`Society.report_player_incident("protect", npc_id, place_id, [zeugen], 0.8)`.

## Neue Vorfallart ergaenzen

Eintrag in `GossipSystem.KINDS` (Punkte, Mitteilungsbeduerfnis), je drei Saetze in `LINES` und `REASONS`
(`victim`, `witness`, `heard`, `heard_w`), dann `report_player_incident()` aufrufen. Der Test `[13]` prueft, dass fuer alle Arten Texte existieren.

## Wichtige Stellschrauben (`gossip_system.gd`)

`TALK_BASE`, `TALK_COOLDOWN_*` (wie oft gesprochen wird), `HOP_PENALTY`, `MAX_HOPS`, `MAX_TELLS_*`, `RUMOR_TTL`
(Reichweite/Tempo), `BELIEF_MIN/FULL`, `STRANGER_*` (Glaubwuerdigkeit), `HEARSAY_IMPACT`, `half_life_days()` (Vergessen),
`stage_for_score()` (Schwellen der Haltung).

## Tests

```sh
sh scripts/sim/tests/run_social_tests.sh
```

* `sim_smoke_test.gd` – bestehende Simulation (22 Pruefungen)
* `gossip_test.gd` – Kern ohne Spielwelt: Graph, Lokalitaet, Glaubwuerdigkeit, Ketten/Reichweite, Wiederholung, Eskalation,
  Verblassen, organische Ausbreitung, Isolation, Speichern/Laden/Determinismus (83 Pruefungen, auch alle 12 Vorfallarten)
* `social_integration_test.tscn` – echter WorldDirector/Actors/Autoloads mit simuliertem Auto und gefaelschter Dialog-UI, inkl. Gesten/Schimpfen/Angreifen (83 Pruefungen)

Der Integrationstest schreibt in `user://` (Spielstand); das Skript sichert ihn vorher und stellt ihn nachher wieder her.
Der Integrationstest muss als Szene laufen (Autoloads), nicht mit `-s`.
