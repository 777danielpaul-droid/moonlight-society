# Environment Enhancement & Procedural World Pipeline: Analyse und Umsetzungsplan

Stand: 2026-12-19. Nur Analyse, es wurden fuer diesen Plan keine Spieldateien veraendert.

## 1. Ist-Zustand (Analyse)

**Engine/Renderer:** Godot 4.8.stable, Forward+ (Metal, Apple M4). Occlusion Culling bereits aktiv, TAA, SSAO/SSIL/SSR, Volumetric Fog, Richtungsschatten 4096, aniso 4.

**Welt:** komplett prozedural. `city_builder.gd` (Altstadt um den Ursprung), `country_road.gd` (Suedstadt + Landstrasse, Z 200..2260), `highway_network.gd` (Autobahn / Neon Skyway), `mesh_batcher.gd` (gruppiert Geometrie pro Material, ein MeshInstance pro Material).

**Assets:** 58 GLB (hauptsaechlich Autos, NPCs, Player, Spezial), 682 MB Modelle, nur 19 MB Texturen. Gebaeude sind fast alle prozedural (MeshBatcher); nur wenige GLB in `assets/models/city_3d/` (block_*, tower_*, apartment_modern, Laternen, Baeume).

**Materialien:** `material_library.gd` (statischer Cache, ~30 Factory-Funktionen, Wetness/Nacht-Update zentral) + 10 eigene Shader (building_photoreal, road_photoreal, cobblestone_photoreal, terrain_photoreal, foliage_realistic, bark_realistic, skyscraper_glass_photoreal, marble_luxury ...). Echte PBR-Dateien nur 8 Sets von ambientCG (1K): Facade001/003/005/018A, CorrugatedSteel005, Asphalt012/025C, Concrete034. Keine AO-Maps, kein Ziegel/Holz/Boden/Fels/Gras aus Dateien, vieles ist rein prozedural.

**Boden/Landschaft heute:**
- `_build_valley_ground`: flache 1400x1400 PlaneMesh + BoxShape bei y=0 (Altstadt).
- `_build_surrounding_alpine_hills`: 11 Berge als generierte Meshes mit Meadow-Material, mathematisch von Strassen/Plaetzen/Gebaeuden freigehalten (`clear_zones`).
- Suedstadt hat eigenen Boden/Deck (`country_road.gd::_ground`, X -650..650).
- Alles im Spielbereich liegt auf y=0 (Strassen, Gebaeude, Club, Spieler-Kapsel ohne Step-up).
- Vegetation: `realistic_tree_builder.gd`, Strassenlaternen/Baeume in `_populate_street_lanterns_and_trees`; MultiMesh/visibility_range schon in country_road, city_builder, traffic, highway im Einsatz.

## 2. Verbesserungspotenzial

| Bereich | Befund | Hebel |
|---|---|---|
| Fehlende Material-Klassen | Ziegel, Holz, Putz, Dachziegel, Fels, Waldboden, Kies, Schotter ohne echte PBR-Maps | CC0-Sets ergaenzen |
| AO | nirgends vorhanden | AO nur dort packen, wo es sichtbar hilft (Fassaden, Fels) |
| Hintergrund-Berge | alle mit demselben Gras-Material | Hoehen-/Hangabhaengiges Blending (Gras/Fels/Kies) |
| Vegetation | wenig Gras/Buesche/Felsen | MultiMesh-Streuung ausserhalb der Sperrzonen |
| Neue GLB-Importe | werden unveraendert uebernommen | Auto-Klassifizierung (siehe 4) |
| Texturspeicher | 19 MB, grosser Spielraum | Budget unten |

## 3. Kompatibilitaet

- **Terrain3D v1.1.0-stable (2026-10-30):** GDExtension, "Godot 4.5-4.8+", macOS ok, Forward+ ok. Download ~43 MB (GitHub Release). MIT-Lizenz, kostenlos.
- **Poly Haven (CC0)** und **ambientCG (CC0)**: APIs vom Rechner aus erreichbar. Poly Haven hat 877 Texturen; passende gefunden: brick_*, cobblestone_01..05, grey_plaster*, clay_roof_tiles*, wood_planks*, forest_ground_04..06, forest_floor, grass_path_2/3, gravel*, cliff_side, rock-Sets, corrugated_iron*, asphalt_01..06, concrete*. Echte Datei-URLs nur ueber `https://api.polyhaven.com/files/<id>` (geratene CDN-Pfade liefern 404). Jedes Set mit Quelle und Lizenz in `CREDITS.md` eintragen (CC0 verlangt es nicht, wir tun es trotzdem).
- **Hauptrisiko Terrain3D:** Spielbereich ist flach auf y=0 mit eigenen Collidern. Terrain3D bringt eigene Kollision und Regionen-Raster. Deshalb **nicht ersetzen**, sondern ergaenzen (siehe Phase C).

## 4. Zielarchitektur

**A) Material-Bibliothek (zentral, non-destruktiv)**
- `assets/textures/pbr_lib/<klasse>/` mit je albedo, normal, ORM (AO/Rough/Metal gepackt) in 1K; Ground/Fels optional 2K nur in Terrain3D.
- `scripts/world/material_classifier.gd` (statisch): ordnet Material/Mesh anhand von Namen (brick, wood, glass, asphalt, concrete, metal, roof, plaster ...), vorhandenen Texturen und Parametern einer Klasse zu. Liefert Resultat aus `MaterialLibrary` (gleicher Cache, keine Duplikate).
- `scripts/world/material_upgrader.gd`: wendet das auf importierte Szenen per `surface_override`/`material_override` zur Laufzeit an. Originaldateien bleiben unangetastet. Regel: Material mit brauchbarer Albedo-Textur bleibt; nur fehlende oder flache (nur Farbe) werden ersetzt; Triplanar nur, wenn UVs fehlen oder stark gestreckt sind.
- Reihenfolge: Prototyp an 4-5 Gebaeuden (block_4story, tower_1, apartment_modern, ein Altstadthaus, ein Dach), dann Screenshot-Vergleich vorher/nachher, erst danach breit.

**B) Performance-Budget**
- Maximal 1K pro Material, BC7/VRAM-Kompression (Godot-Import-Standard fuer 3D). Ca. 14 Klassen x 2 Maps (Albedo+Normal) + ORM = ca. 55-60 MB VRAM, deutlich unter Budget.
- Wiederverwendung: ein Material pro Klasse (Draw-Calls bleiben durch MeshBatcher niedrig).
- MultiMesh fuer Gras/Buesche/Fels, `visibility_range_end` + Fade, Schatten aus fuer Kleinvegetation, LOD ueber `visibility_range` (bestehendes Muster).
- Occlusion Culling bleibt an; Occluder nur fuer grosse Gebaeude, wo noch keiner existiert.

**C) Landschaft (Terrain3D)**
1. Prototyp in eigener Testszene (`_werkzeuge/terrain_proto.tscn`), nicht im Spiel.
2. Terrain3D als Ring ausserhalb des Spielbereichs (hinter den Bergen, bzw. als Ersatz der generierten Berge erst nach Freigabe), Hoehe im Spielbereich = 0, weich einblendend; Sperrzonen aus `_werkzeuge/roads_now.json` (Strassen, Plaetze, Gebaeude, Highway-Stuetzen) als Maske.
3. Texturen: Gras, Waldboden, Fels, Kies (CC0) mit Hang-/Hoehenblending, Triplanar auf Klippen.
4. Vegetation: Baeume (vorhandene `tree_1`/`pine_1`/RealisticTreeBuilder), Gras/Buesche per Terrain3D-Instancer (MultiMesh) mit Sichtweitenlimit.
5. Erst wenn Prototyp visuell und technisch (FPS, Frametime, VRAM) ok ist, Integration in Welt; bestehende Berge bleiben bis dahin als Fallback.

## 5. Schritte

1. **Prototyp Materialien** (CC0-Sets laden, packen, 4-5 Gebaeude, Vorher/Nachher-Screenshots).
2. **Material-Auto-System** (Classifier + Upgrader, Konfig als Resource, Tests an allen city_3d-GLB).
3. **Terrain3D-Prototyp** (Addon installieren, Testszene, Maske, Texturen, Vegetation).
4. **Integration + Messung** (Frametime/Draw-Calls/VRAM vorher/nachher, Spielbereich, Fahr- und Laufkollision pruefen).
5. **Dokumentation + CREDITS**.

## 6. Regeln

- Keine Gameplay-Systeme aendern, keine Strassen/Gebaeude verschieben, keine kostenpflichtigen Assets.
- Jede Aenderung in neuen Dateien oder hinter einem Schalter, damit sie sich zurueckdrehen laesst.
- Nur CC0/frei lizenzierte Quellen, jeweils in `CREDITS.md` vermerkt.

## 7. Status Schritt 1 (Material-Prototyp), 2026-12-19

Umgesetzt, **nicht** ins Spiel eingehaengt (`MaterialUpgrader.enabled = false`, kein Aufruf aus Spielcode):
- `scripts/world/pbr_lib.gd` (PbrLib): 6 Klassen (brick, plaster, roof_tile, roof_slate, concrete, wood), Welt-Triplanar in Metern, helligkeitstreues Einfaerben, ORM-Packing (AO/Rough aus einer Map).
- `scripts/world/material_classifier.gd`: Name-basierte Zuordnung (Quaternius-Materialnamen, Mesh-Namen wie "Roof", "shell").
- `scripts/world/material_upgrader.gd`: `upgrade_scene()` fuer GLB (surface_override), `upgrade_procedural()` fuer MeshBatcher-Haeuser (material_override-Tausch ueber MaterialLibrary-Instanzen).
- `_werkzeuge/material_proto.gd` + `_werkzeuge/dump_building_materials.gd`; Vergleichsbilder in `_werkzeuge/preview/material_proto/`.
- Texturen: `assets/textures/pbr_lib/` (6 Sets x 3 Maps, 1K, ca. 14 MB JPG), Quellen in CREDITS.md.

Befunde:
- Die `city_3d`-GLB (block_*, tower_*, apartment_modern) werden vom aktuellen Spielcode **nicht geladen**; die Stadt nutzt die prozeduralen Haeuser aus `euro_town_architecture.gd`. Der Upgrader wirkt dort, wo sie wirklich sichtbar sind.
- Quaternius-Materialien sind reine Palettenfarben (Rauheit 0.42 / Metall 0.40, teils ohne UVs): Triplanar ist Pflicht, die Textur-Wirkung ist bei stilisierten Farben (Tuerkis) weniger stimmig als bei den prozeduralen Haeusern.
- Textur-Durchschnittsfarbe muss zur Zielfarbe passen: dunkle/warme Texturen (z.B. grey_plaster_02) koennen helle Fassaden nicht erreichen; deshalb white_stucco_02. Bei Texturen mit sehr schwachem Blau-/Gruenkanal (Dachziegel) darf der Farbton nur wenig wandern, daher eigene Schiefer-Klasse.
- Normal-Maps brauchen in der `.import`-Datei `compress/normal_map=1` (bei Runtime-Laden greift "Detect" nicht).

Offen fuer Schritt 2: Schalter im Spiel (Einhaengen in city_builder/country_road hinter `MaterialUpgrader.enabled`), Messung Frametime/VRAM, Beton/Holz/Ziegel an prozeduralen Objekten pruefen (Ziegel kommt in der Altstadt bisher nicht vor).

## 8. Status Schritt 2 (Einhaengen + Messung), 2026-12-19

- **Schalter:** `MaterialUpgrader.enabled` (Standard aus). Einschalten: `godot --path . -- --pbr` oder `MS_PBR=1 godot --path .`.
- **Einhaengepunkt:** eine Zeile in `MeshBatcher.commit_to_node` (`MaterialUpgrader.swap_material(mat)`); wirkt damit auf alle per MeshBatcher gebauten Haeuser in Altstadt und Suedstadt. Ohne Schalter identisch zum alten Verhalten.
- **Import-Einstellungen `pbr_lib`:** VRAM-komprimiert + Mipmaps (Pflicht, siehe unten), Normal-Maps mit `compress/normal_map=1`.
- **Messung** (`_werkzeuge/bench_world.gd`, 1600x900, Apple M4, Hauptszene, 600 Frames nach 240 Warmup):

| Variante | FPS (3 Laeufe) | p99 | Draw-Calls |
|---|---|---|---|
| Original | 47.9 / 53.7 / 54.5 / 50.8 | 21-24 ms | ca. 1700 |
| PBR, Texturen unkomprimiert, ohne Mipmaps | 40.9 | 28 ms | 1809 |
| PBR, VRAM-komprimiert + Mipmaps | 51.0 / 50.1 / 48.0 | 23-40 ms | ca. 1700-1900 |

  Fazit: ca. -6 % FPS (ca. 1.3 ms) mit richtigem Import. Die unkomprimierte Variante kostete ca. -15 % und ca. +280 MB. VRAM/Texturspeicher schwanken zwischen Laeufen um mehrere 100 MB (Welt ist nicht deterministisch), die PBR-Texturen selbst sind komprimiert nur ca. 13 MB.
- **Beobachtung (ausserhalb dieses Plans):** Die bestehenden Texturen in `assets/textures/pbr/` sind als Lossless ohne Mipmaps importiert (`compress/mode=0`, `mipmaps/generate=false`). Das ist vermutlich ein Teil der ca. 1.3 GB Texturspeicher und kostet Bandbreite; VRAM-Kompression + Mipmaps dort ist ein eigener, lohnender Schritt (nicht veraendert).
- **Offen:** Triplanar kostet 3 Projektionen pro Textur; falls die 6 % zu viel sind: AO-Map oder Rauheit-Map pro Klasse weglassen oder UV-Mapping statt Triplanar fuer die prozeduralen Boxen.

## 7. Ergebnis Terrain-Prototyp (2026-12-19)

Werkzeug: `_werkzeuge/terrain_proto.gd` (Aufruf: `TERRAIN_OUT=<ordner> godot --path . -s _werkzeuge/terrain_proto.gd --resolution 1600x900`). Das Spiel selbst ist unveraendert; Terrain3D liegt nur als Addon (`addons/terrain_3d`, nicht im Editor aktiviert) im Projekt.

- Ausschnitt 512x512 m west der Altstadt (x -512..0, z -256..256), 4 Regionen, 1 m Rasterweite, Aufbau ca. 0,45 s.
- Sperrzonen-Maske aus den echten Daten (`roads_now.json`: 933 Objekte im Ausschnitt). Pruefung: in allen 421 Objekten im Ausschnitt ist die Hoehe exakt 0,0000 m. Hoehe sonst 0..66 m, Anstieg weich zwischen 18 m und 130 m Abstand.
- Texturen: Gras / Waldboden (Waldflecken per Noise) / Fels (nur bei Hang) / Kies (schmaler Rand an der Sperrzone), alle 1K, VRAM-komprimiert mit Mipmaps.
- Baeume: `pine_1.glb` als MultiMesh in 64-m-Zellen (1057 Stueck, 32 Zellen), `visibility_range_end` 450 m, keine Schatten.
- Messung (Mac M4, Metal, 1600x900): 60 FPS (VSync-gedeckelt, 16,7 ms), 139 Draw-Calls, ca. 458k Primitive.
- Kollision: Terrain3D erzeugt Kollision nur um das `collision_target` (Kamera/Spieler/Auto). Strahltests dort stimmen mit der Terrainhoehe auf 0,000 m ueberein; weiter entfernte Punkte haben (wie vorgesehen) noch keine Kollision.

Offene Punkte / Entscheidungen fuer die Integration:
1. Terrain3D im Spiel nur AUSSERHALB der Stadt anzeigen; die flache Stadtflaeche bleibt beim vorhandenen Boden (`_build_valley_ground`, `country_road.gd::_ground`) mit eigener Kollision. Terrain3D-Kollision erst fuer den Aussenring aktivieren, dem Spieler/Auto als `collision_target` zuweisen.
2. Die 11 vorhandenen generierten Berge (`_build_surrounding_alpine_hills`) ueberlappen mit dem neuen Gelaende. Entweder ersetzen (Terrain3D-Ring) oder die Hoehe dort auf deren Positionen abstimmen. Erst nach Freigabe aendern.
3. `pine_1` wirkt im Vergleich zu den realistischen Bodentexturen stilisiert und hellgruen. Optional: Waldbaeume mit `RealisticTreeBuilder`/`tree_1` mischen oder Material tonen.
4. Gras/Buesche (Terrain3D-Instancer) und Fels-Streuung sind noch nicht umgesetzt.
5. Gesamtkarte (X -650..650, Z -700..2260) braucht ca. 50+ Regionen; Region-Groesse 256 und Rasterweite 2 m verwenden, um Speicher/Ladezeit zu begrenzen.

## 9. Optimierung: Alt-Texturen komprimiert, 2026-12-19

`assets/textures/pbr/*/*.jpg.import` (29 Dateien): `compress/mode=2` (VRAM), `mipmaps/generate=true`, `*NormalGL.jpg` zusaetzlich `compress/normal_map=1`. Terrain-Texturen (`assets/textures/terrain`, Hoehe/Rauheit im Alpha) bewusst nicht angefasst. Zurueckdrehen: `compress/mode=0` und `mipmaps/generate=false` setzen, `godot --headless --path . --import`.

Messung ohne `--pbr` (3 Laeufe): 55.7 / 52.7 / 55.1 FPS (vorher ca. 53 im Schnitt), Texturspeicher 631 MB (zwei Laeufe) statt ca. 1330-1480 MB, VRAM 1133 MB statt ca. 1965-2190 MB. Achtung: In diesen Laeufen war auch die Primitive-Zahl niedriger (2.2 Mio statt 3.7 Mio), die Welt ist nicht deterministisch; FPS-Gewinn ist daher innerhalb der Messstreuung, der Speichergewinn ist eindeutig.

## 10. Performance: Baumschatten-Reichweite + 3D-Skalierung, 2026-12-19

- `terrain_vegetation.gd`: Baum-MultiMeshes werfen nur noch Schatten, wenn die Zelle naeher als `SHADOW_RANGE` (150 m, plus halbe Zellbreite, 15 m Hysterese) an der Kamera ist; Pruefung im bestehenden 0.4-s-Takt. Kosten gering, Bild praktisch unveraendert (Sonnen-Schattenkaskaden reichen ohnehin nur bis 195 m).
- `project.godot`: `scaling_3d/mode=2` (FSR 2; auf macOS MetalFX Temporal, TAA wird dabei intern abgeschaltet), `scaling_3d/scale=0.85`. Messung bei eingefrorener Kamera/Zeit (`_werkzeuge/bench_fsr.gd`): nativ 44-45 FPS, FSR 85 % 52 FPS (+17 %), FSR 67 % 57.6 FPS (+30 %). Standbild-Vergleich in `_werkzeuge/preview/fsr/vgl_crop.jpg` (nativ / FSR2 85 / FSR1 85 / FSR2 67): kaum Unterschied. Bewegungs-Artefakte (Ghosting) im Standbild nicht beurteilbar, im Spiel pruefen.
- Zurueck auf nativ: `scaling_3d/mode=0`, `scaling_3d/scale=1.0` in `project.godot`.
- Messwerkzeuge: `_werkzeuge/bench_world.gd`, `bench_toggles.gd`, `bench_trees.gd`, `bench_fsr.gd`, `dump_scene_stats.gd`, `dump_multimeshes.gd`.

## 8. Stand: Landschafts-Ring im echten Spiel (Bake-Pipeline)

- `_werkzeuge/bake_terrain.gd` backt offline nach `res://terrain_data/`: Terrain3D-Regionen (28), `height.bin`, `trees.bin`
  (~17.8k Baeume), `rocks.bin` (~6.6k Felsen), `tracks.json` (7 Feldwege, 400-650 m, max. 10 % Steigung, Stichwege bis 16 %)
  und `flora_mask.bin` (4-m-Raster, R = Wiesen-Eignung, G = Waldanteil). Aufruf siehe Kopfkommentar im Skript.
- Laufzeit: `TerrainRing` (Terrain3D), `TerrainVegetation` (Baeume/Felsen als MultiMesh je 96-m-Zelle, Kollision nur nahe der Kamera,
  hoechstens ein neuer Kollisionskoerper pro Frame), `TerrainFlora` (Gras, Blumen, Buesche; 32-m-Zellen rund um die Kamera,
  deterministisch aus der Zellkoordinate, Shader `shaders/flora.gdshader` mit Windwiegen, kein Schattenwurf).
- Ausschalten: `--no-terrain` oder `MS_NO_TERRAIN=1` (alte flache Welt mit generierten Bergen bleibt unveraendert).
- Messung auf einem Feldweg (`_werkzeuge/terrain_ingame_check.gd`): ca. 57.7 FPS mit Ring und Flora (38 Zellen, ~33k Instanzen)
  gegenueber 60 FPS ohne Ring (vsync-begrenzt); Kollision stimmt bis auf 3 cm.
