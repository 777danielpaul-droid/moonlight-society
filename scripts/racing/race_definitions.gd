class_name RaceDefinitions
extends RefCounted
## Definitions for all 5 street racing event types in Moonlight Society:
## Circuit, Sprint, Drag, Drift Competition, and Mountain Time Trial.

static func get_all_races() -> Array[Dictionary]:
	return [
		{
			"id": "downtown_circuit",
			"name": "Neon Downtown Loop",
			"type": "circuit",
			"type_label": "RUNDSTRECKENRENNEN",
			"description": "2 Runden durch das nasse Neon-Herz der Innenstadt gegen 3 Streetracer.",
			"laps": 2,
			"ai_count": 3,
			"reward_cash": 8500,
			"reward_xp": 450,
			"heat_gain": 1,
			"start_pos": Vector3(0.0, 0.7, 150.0),
			"start_yaw": 0.0, # facing -Z
			"checkpoints": [
				Vector3(0.0, 0.0, 0.0),
				Vector3(0.0, 0.0, -180.0),
				Vector3(180.0, 0.0, -180.0),
				Vector3(180.0, 0.0, 0.0),
				Vector3(180.0, 0.0, 180.0),
				Vector3(0.0, 0.0, 180.0),
			],
		},
		{
			"id": "midnight_sprint",
			"name": "Midnight Tunnel Sprint",
			"type": "sprint",
			"type_label": "SPRINT-RENNEN",
			"description": "Vollgas durch den beleuchteten Neon-Tunnel und ueber den Stadt-Highway.",
			"laps": 1,
			"ai_count": 3,
			"reward_cash": 10500,
			"reward_xp": 550,
			"heat_gain": 2,
			"start_pos": Vector3(-320.0, 0.7, 360.0),
			"start_yaw": -PI * 0.5, # facing +X
			"checkpoints": [
				Vector3(-160.0, 0.0, 360.0),
				Vector3(0.0, 0.0, 360.0),
				Vector3(170.0, 0.0, 360.0),
				Vector3(360.0, 0.0, 360.0),
				Vector3(360.0, 0.0, 140.0),
				Vector3(360.0, 0.0, -120.0),
				Vector3(360.0, 0.0, -350.0),
				Vector3(120.0, 0.0, -360.0),
				Vector3(-120.0, 0.0, -360.0),
			],
		},
		{
			"id": "industrial_drag",
			"name": "Industrial Quarter-Mile",
			"type": "drag",
			"type_label": "DRAG-RENNEN",
			"description": "Reines Beschleunigungsduell mit Nitro auf der West-Highway-Geraden.",
			"laps": 1,
			"ai_count": 1,
			"reward_cash": 6500,
			"reward_xp": 350,
			"heat_gain": 1,
			"start_pos": Vector3(-360.0, 0.7, 310.0),
			"start_yaw": 0.0, # facing -Z
			"checkpoints": [
				Vector3(-360.0, 0.0, 140.0),
				Vector3(-360.0, 0.0, -50.0),
				Vector3(-360.0, 0.0, -240.0),
				Vector3(-360.0, 0.0, -340.0),
			],
		},
		{
			"id": "drift_king",
			"name": "Neon Plaza Drift Trial",
			"type": "drift",
			"type_label": "DRIFT-WETTBEWERB",
			"description": "Erziele mindestens 15.000 Driftpunkte in 75 Sekunden auf dem Drift-Areal!",
			"laps": 1,
			"ai_count": 0,
			"time_limit": 75.0,
			"target_score": 15000,
			"reward_cash": 9000,
			"reward_xp": 500,
			"heat_gain": 1,
			"start_pos": Vector3(-270.0, 0.7, -210.0),
			"start_yaw": 0.0,
			"checkpoints": [
				Vector3(-270.0, 0.0, -265.0),
			],
		},
		{
			"id": "touge_time_trial",
			"name": "Mountain Switchback Attack",
			"type": "time_trial",
			"type_label": "ZEITRENNEN",
			"description": "Bezwinger der Bergstrasse: Schlage die Zielzeit von 48 Sekunden!",
			"laps": 1,
			"ai_count": 0,
			"time_limit": 48.0,
			"reward_cash": 11500,
			"reward_xp": 620,
			"heat_gain": 1,
			"start_pos": Vector3(205.0, 0.7, -360.0),
			"start_yaw": -PI * 0.5,
			"checkpoints": [
				Vector3(240.0, 0.2, -360.0),
				Vector3(310.0, 3.4, -410.0),
				Vector3(390.0, 8.2, -455.0),
				Vector3(475.0, 14.2, -470.0),
				Vector3(525.0, 18.2, -425.0),
				Vector3(510.0, 15.2, -345.0),
				Vector3(450.0, 10.2, -295.0),
				Vector3(405.0, 5.2, -255.0),
				Vector3(360.0, 0.2, -225.0),
				Vector3(360.0, 0.2, -80.0),
			],
		},
	]


static func get_race_by_id(race_id: String) -> Dictionary:
	for r in get_all_races():
		if r["id"] == race_id:
			return r
	return {}
