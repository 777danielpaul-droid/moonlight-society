class_name RaceDefinitions
extends RefCounted
## Definitions for all 5 street racing event types plotted directly along the
## organic curved boulevards, cobblestone plazas, Stone Viaduct & Hillside Pass
## of the newly rebuilt European Midnight Society town.

static func get_all_races() -> Array[Dictionary]:
	return [
		{
			"id": "downtown_circuit",
			"name": "Altstadt-Marktplatz Rundkurs",
			"type": "circuit",
			"type_label": "RUNDSTRECKENRENNEN",
			"description": "2 Runden ueber die Lindenallee, den beleuchteten Marktplatz, Kastanienallee und Muehlengasse.",
			"laps": 2,
			"ai_count": 3,
			"reward_cash": 8500,
			"reward_xp": 450,
			"heat_gain": 1,
			"start_pos": Vector3(6.0, 0.72, 118.0),
			"start_yaw": 0.18,
			"checkpoints": [
				Vector3(3.0, 0.0, 82.0),
				Vector3(-5.0, 0.0, 44.0),
				Vector3(22.0, 0.0, 6.0),
				Vector3(70.0, 0.0, -24.0),
				Vector3(144.0, 0.0, -28.0),
				Vector3(176.0, 0.0, 34.0),
				Vector3(164.0, 0.0, 92.0),
				Vector3(134.0, 0.0, 132.0),
				Vector3(76.0, 0.0, 158.0),
				Vector3(20.0, 0.0, 148.0),
			],
		},
		{
			"id": "midnight_sprint",
			"name": "Stadttor-Viadukt Sprint",
			"type": "sprint",
			"type_label": "SPRINT-RENNEN",
			"description": "Schneller Nacht-Sprint ueber den Weinberg-Ring, durch das hallende Stein-Viadukt und vorbei am Rathaus.",
			"laps": 1,
			"ai_count": 3,
			"reward_cash": 10500,
			"reward_xp": 550,
			"heat_gain": 2,
			"start_pos": Vector3(-76.0, 0.72, 166.0),
			"start_yaw": 1.15,
			"checkpoints": [
				Vector3(-148.0, 0.0, 132.0),
				Vector3(-174.0, 0.0, 86.0),
				Vector3(-172.0, 0.0, 34.0),
				Vector3(-194.0, 0.0, -34.0),
				Vector3(-176.0, 0.0, -110.0),
				Vector3(-116.0, 0.0, -158.0),
				Vector3(-48.0, 0.0, -154.0),
				Vector3(-66.0, 0.0, -90.0), # Straight through echoing Stone Viaduct Archway!
				Vector3(-54.0, 0.0, -46.0),
				Vector3(-22.0, 0.0, -10.0),
			],
		},
		{
			"id": "industrial_drag",
			"name": "Nordring-Allee Duell",
			"type": "drag",
			"type_label": "DRAG-RENNEN",
			"description": "Vollgas-Beschleunigungsduell mit Nitro ueber den geschwungenen Nordring-Boulevard.",
			"laps": 1,
			"ai_count": 1,
			"reward_cash": 6500,
			"reward_xp": 350,
			"heat_gain": 1,
			"start_pos": Vector3(-12.0, 0.72, -166.0),
			"start_yaw": -1.42,
			"checkpoints": [
				Vector3(54.0, 0.0, -178.0),
				Vector3(110.0, 0.0, -164.0),
				Vector3(156.0, 0.0, -134.0),
				Vector3(184.0, 0.0, -92.0),
			],
		},
		{
			"id": "drift_king",
			"name": "Alte Muehle Hof Drift-Trial",
			"type": "drift",
			"type_label": "DRIFT-WETTBEWERB",
			"description": "Erziele mindestens 15.000 Driftpunkte in 75 Sekunden auf dem glaenzenden Pflasterhof der Alten Muehle!",
			"laps": 1,
			"ai_count": 0,
			"time_limit": 75.0,
			"target_score": 15000,
			"reward_cash": 9000,
			"reward_xp": 500,
			"heat_gain": 1,
			"start_pos": Vector3(148.0, 0.72, 118.0),
			"start_yaw": 0.78,
			"checkpoints": [
				Vector3(134.0, 0.0, 132.0),
			],
		},
		{
			"id": "touge_time_trial",
			"name": "Panoramastrasse Bergpass",
			"type": "time_trial",
			"type_label": "ZEITRENNEN",
			"description": "Erobere den malerischen Bergpass ueber der beleuchteten Altstadt unter 44 Sekunden!",
			"laps": 1,
			"ai_count": 0,
			"time_limit": 44.0,
			"reward_cash": 11500,
			"reward_xp": 620,
			"heat_gain": 1,
			"start_pos": Vector3(138.0, 0.72, -152.0),
			"start_yaw": -1.25,
			"checkpoints": [
				Vector3(178.0, 1.8, -166.0),
				Vector3(212.0, 4.0, -178.0),
				Vector3(276.0, 9.8, -134.0),
				Vector3(294.0, 13.7, -54.0),
				Vector3(268.0, 9.2, 28.0),
				Vector3(222.0, 3.6, 82.0),
				Vector3(168.0, 0.2, 98.0),
				Vector3(134.0, 0.2, 132.0),
			],
		},
	]


static func get_race_by_id(race_id: String) -> Dictionary:
	for r in get_all_races():
		if r["id"] == race_id:
			return r
	return {}
