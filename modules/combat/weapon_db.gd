class_name WeaponDB
extends Object
## Data-driven 9-weapon catalog for the optional Combat module.

const WEAPONS := [
	{"id": "fists", "name": "Unarmed", "damage": 18.0, "rpm": 140.0, "range": 2.4, "pellets": 1, "spread": 0.0, "auto": false, "sfx": "punch", "zoom_fov": 0.0},
	{"id": "pistol", "name": "9mm Sidearm", "damage": 24.0, "rpm": 300.0, "range": 95.0, "pellets": 1, "spread": 0.014, "auto": false, "sfx": "pistol", "zoom_fov": 0.0},
	{"id": "smg", "name": "Compact SMG", "damage": 16.0, "rpm": 720.0, "range": 75.0, "pellets": 1, "spread": 0.032, "auto": true, "sfx": "smg", "zoom_fov": 0.0},
	{"id": "shotgun", "name": "Tactical Shotgun", "damage": 14.0, "rpm": 78.0, "range": 42.0, "pellets": 7, "spread": 0.068, "auto": false, "sfx": "shotgun", "zoom_fov": 0.0},
	{"id": "rifle", "name": "Carbine Rifle", "damage": 28.0, "rpm": 560.0, "range": 140.0, "pellets": 1, "spread": 0.018, "auto": true, "sfx": "rifle", "zoom_fov": 0.0},
	{"id": "sniper", "name": "Marksman Sniper", "damage": 95.0, "rpm": 48.0, "range": 380.0, "pellets": 1, "spread": 0.002, "auto": false, "sfx": "sniper", "zoom_fov": 22.0},
	{"id": "rpg", "name": "Rocket Launcher", "damage": 140.0, "rpm": 32.0, "range": 220.0, "pellets": 1, "spread": 0.01, "auto": false, "sfx": "explosion", "zoom_fov": 0.0, "blast_radius": 9.0},
	{"id": "grenade", "name": "Frag Grenade", "damage": 110.0, "rpm": 55.0, "range": 45.0, "pellets": 1, "spread": 0.02, "auto": false, "sfx": "explosion", "zoom_fov": 0.0, "blast_radius": 7.5},
	{"id": "minigun", "name": "Rotary Minigun", "damage": 20.0, "rpm": 1100.0, "range": 130.0, "pellets": 1, "spread": 0.042, "auto": true, "sfx": "smg", "zoom_fov": 0.0},
]
