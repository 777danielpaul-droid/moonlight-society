# Moonlight Society — Free Realistic 3D Models & PBR Textures Credits

## Realistic High-Poly 3D Vehicles
- **Ferrari Supercar (`assets/models/ferrari/ferrari_godot.glb`)** — Official Three.js Example Models (`mrdoob/three.js`, MIT License), customized with Dark Purple Metallic paint, Glowing Toxic Green rims, tinted glass & Liberty Walk aero kit.
- **Lamborghini Aventador SVJ (`assets/models/cars_realistic/lamborghini_aventador.glb`)** — Open-source Three.js 3D Configurator (`moizahmad418/aventador-3d-configurator`).
- **Nissan GT-R R35 CAD Model (`assets/models/cars_realistic/nissan_gtr.glb`)** — Open-source CAD GT-R (`Enginerd14/Nissan-GTR-CAD-model-and-Character-Control`), used for GT-R R35 & Stealth Police Interceptors.

## Characters

## 3D City Buildings, Cyberpunk Architecture & Street Props
- **Quaternius CC0 3D Packs (`assets/models/city_3d/*.glb`)** — CC0 1.0 Public Domain (`quaternius.com`):
  - Buildings Pack 2 (`tower_1_large..tower_4`), Buildings Pack 3 (`block_6story..block_2story_columns`), Cyberpunk Pack (`cyber_light_1/2`, `cyber_antenna_1/2`, `cyber_ac`, `cyber_fence`), Street Pack (`traffic_light_2`, `streetlight_*`), Nature Pack (`tree_1`, `pine_1`).
- **Modern Apartment Building (`apartment_modern.glb`)** — `anil7x/cityterrain-3d`.
- **Cyberpunk Industrial Refinery Tanks (`cyber_tanks.glb`)** — `ErdongChen-Andrew/threejs-miniCyberpunk`.

## Lift-off Burble
- **Overrun burble loop (`assets/audio/engine/burble_soft_loop.wav`) and DSG shift bark (`dsg_shift_bark.wav`)** — extracted from the user-supplied screen recording `2026-12-19 00-18-49.mov` (start section only; middle and end section removed). Engine drone was filtered out with a high-pass + transient gate. The loop is played on lift-off with speed-dependent level and decay; a shorter cut of it is pitch-shifted up as a DSG bark on full-throttle upshifts.

## Tire & Crash Sound Effects
- **Tire squeal loop (`assets/audio/tires/tire_squeal_loop.wav`)** — "olenchic" (Freesound, CC0), `https://freesound.org/people/olenchic/`. Cut and crossfade-looped for seamless drift/wheelspin playback.
- **Handbrake lockup loop (`assets/audio/tires/handbrake_lock_loop.wav`)** — "Nissan Maxima Handbrake Turn 04-25-2009" (freesound community, CC0). Leveled and crossfade-looped for locked rear wheels.
- **Crash pieces (`assets/audio/crash/crash_piece_1..8.wav`)** — "crashing" (freesound community, CC0). The long recording was cut into eight impact/grinding fragments and is dynamically reassembled by impact severity and contact duration.

## Photorealistic CC0 PBR Textures
- **ambientCG (CC0 1.0 Public Domain)** — `https://ambientcg.com`: `Asphalt012`, `Asphalt025C`, `Concrete034`, `CorrugatedSteel005`, `Facade001/003/005/018A`.

- **Night Dance Club Lowpoly** by 00amza (https://sketchfab.com/00amza), CC-BY-4.0 - https://sketchfab.com/3d-models/night-dance-club-lowpoly-0f955306dd8545429a9d98d00992b35e (Moonlight Society Nightclub, `assets/models/special/night_dance_club_lowpoly.glb`)

- **Poly Haven (CC0 1.0 Public Domain)** — `https://polyhaven.com`, 1K-Sets (Albedo, Normal GL, ARM) in `assets/textures/pbr_lib/<klasse>/{albedo,normal,orm}.jpg`: `brick_wall_001` (Rob Tuytel, Dimitrios Savva) = brick, `white_stucco_02` (Dimitrios Savva) = plaster, `clay_roof_tiles` (Amal Kumar) = roof_tile, `roof_slates_02` (Rob Tuytel) = roof_slate, `concrete_wall_007` (Dario Barresi, Rico Cilliers, Charlotte Baglioni) = concrete, `brown_planks_03` (Rob Tuytel) = wood. Vom Material-Auto-Upgrade (`scripts/world/pbr_lib.gd`) genutzt.

- **Terrain3D** v1.1.0-stable by Cory Petkovsek & Roope Palmroos / TokisanGames (MIT License) — `https://github.com/TokisanGames/Terrain3D`, Addon in `addons/terrain_3d/`.
- **Poly Haven Bodentexturen (CC0 1.0 Public Domain)** — `https://polyhaven.com`, 1K, als Albedo+Hoehe / Normal+Rauheit gepackt in `assets/textures/terrain/`: `leafy_grass` (grass), `forest_ground_04` (Rob Tuytel, Rico Cilliers; forest_floor), `rock_face` (rock), `gravel` (gravel). Genutzt vom Terrain-Prototyp `_werkzeuge/terrain_proto.gd`.
- **Poly Haven `dirt` (CC0 1.0)** — `https://polyhaven.com/a/dirt`, 1K, gepackt als `assets/textures/terrain/dirt_track_*` (Feldwege im Terrain).
