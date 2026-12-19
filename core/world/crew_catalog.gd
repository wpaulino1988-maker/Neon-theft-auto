class_name CrewCatalog
extends Object
## Neutral catalog of the 5 Underground Speed Shop crews and their showcase specs.

const CREWS: Array[Dictionary] = [
	{
		"shop_id": "speed_shop_apex",
		"crew_name": "Apex Syndicate",
		"district_id": "harbor_industrial",
		"specialty": "engine",
		"specialty_label": "Twin-Turbo & Heavy Power",
		"color": Color(0.98, 0.44, 0.12),
		"paint_hex": 0xf97316,
		"showcase_model": "bmw_e34",
		"showcase_wheel": "res://assets/vehicles/wheels/pack/wheel_06.glb",
	},
	{
		"shop_id": "speed_shop_kurogane",
		"crew_name": "Kurogane Drift",
		"district_id": "arts_neon",
		"specialty": "handling",
		"specialty_label": "Drift Angle, Tires & Underglow",
		"color": Color(0.96, 0.18, 0.78),
		"paint_hex": 0xec4899,
		"showcase_model": "bmw_e36_m3",
		"showcase_wheel": "res://assets/vehicles/wheels/pack/wheel_03.glb",
	},
	{
		"shop_id": "speed_shop_volt",
		"crew_name": "Voltwerks Underground",
		"district_id": "downtown",
		"specialty": "ecu",
		"specialty_label": "Nitrous Boost & Launch ECU",
		"color": Color(0.18, 0.96, 0.48),
		"paint_hex": 0x22c55e,
		"showcase_model": "porsche_911_930",
		"showcase_wheel": "res://assets/vehicles/wheels/pack/wheel_02.glb",
	},
	{
		"shop_id": "speed_shop_veloce",
		"crew_name": "Veloce Corsa",
		"district_id": "estates_west",
		"specialty": "brakes",
		"specialty_label": "Euro Carbon & Ceramic Brakes",
		"color": Color(0.92, 0.14, 0.20),
		"paint_hex": 0xe11d48,
		"showcase_model": "bmw_e36_m3",
		"showcase_wheel": "res://assets/vehicles/wheels/pack/wheel_05.glb",
	},
	{
		"shop_id": "speed_shop_outlaws",
		"crew_name": "Redline Outlaws",
		"district_id": "airfield",
		"specialty": "armor",
		"specialty_label": "Track Chassis & Armor Spec",
		"color": Color(1.0, 0.72, 0.14),
		"paint_hex": 0xf59e0b,
		"showcase_model": "mclaren_f1_1993",
		"showcase_wheel": "res://assets/vehicles/wheels/pack/wheel_07.glb",
	},
]


static func get_crew_def(shop_id: String) -> Dictionary:
	for c: Dictionary in CREWS:
		if str(c["shop_id"]) == shop_id:
			return c
	return CREWS[0]


static func is_valid_crew(shop_id: String) -> bool:
	for c: Dictionary in CREWS:
		if str(c["shop_id"]) == shop_id:
			return true
	return false
