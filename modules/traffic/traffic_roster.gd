extends RefCounted
## Deterministic model selection and street paint for the traffic pool.

const EMERGENCY_IDS: Array[String] = [
	"police_crown_vic", "civil_police_sedan", "civil_ambulance", "civil_fire_truck",
]
# Models with >=100MB uncompressed 4K/8K RGBA textures that eat the 900MB static RAM margin if prewarmed
const TEXTURE_HEAVY_IDS: Array[String] = [
	"bmw_m3_e30", "gmc_motorhome", "oldsmobile_cutlass_71", "lamborghini_countach",
	"porsche_911_930", "toyota_ae86", "mercedes_maybach_2022",
	"toyota_hilux", "porsche_911_carrera_4s", "tesla_model_3", "audi_r8_v10", "toyota_celica",
]
const EXOTIC_IDS: Array[String] = [
	"mclaren_f1_1993", "lamborghini_countach", "porsche_911_930",
	"ferrari_f40", "ghs_sports_car", "mclaren_elva",
]
const MODEL_POOL: Array[String] = [
	"bmw_e34", "bmw_e36_m3",
	"town_bus",
	"mclaren_f1_1993", "porsche_911_930",
]
const STYLES: Array[String] = ["sedan", "coupe", "sports"]
## Paint and how many cars in a hundred wear it, close to a real American street.
const PAINTS := {
	0xe4e5e6: 25, 0x0d0e11: 20, 0x4a4e54: 18, 0xa6aaaf: 12, # white, black, grey, silver
	0x1d3c78: 9, 0x9c1a1c: 8, 0xb3a386: 3, 0x23482f: 3, 0xc2551b: 2, # blue, red, beige, green, orange
}

static func classify_traffic_entry(entry: Dictionary) -> String:
	var mid := str(entry.get("id", ""))
	if entry.get("sandbox_only", false) or mid == "" or str(entry.get("vehicle_class", "")) != "car":
		return ""
	if mid in EMERGENCY_IDS:
		return ""
	# A heavy car may drive once it has its light copy (TrafficCarLibrary).
	var needs_proxy := mid in TEXTURE_HEAVY_IDS or mid.begins_with("passenger_") or mid in CarSpecAndModHelper.PROVISIONAL_EXOTIC_IDS
	if needs_proxy and not TrafficCarLibrary.may_drive(mid):
		return ""
	if int(entry.get("tri_count", 999999)) > TrafficCar.MAX_TRAFFIC_TRIS:
		return ""
	var cat := str(entry.get("category", "car"))
	if mid.begins_with("civil_") or cat in ["bus", "truck"] or mid in ["town_bus", "gmc_motorhome"]:
		return "civil_service"
	if mid in EXOTIC_IDS or cat in ["hyper", "exotic"]:
		return "exotic"
	return "passenger"

## The paint of the i-th car. Any hundred in a row hold every colour's share, and two in a row differ.
static func street_colour(i: int) -> int:
	var left := posmod(i * 37, 100)
	for hex: int in PAINTS:
		left -= int(PAINTS[hex])
		if left < 0:
			return hex
	return 0xe4e5e6

static func _style_for_category(tcat: String, idx: int) -> String:
	if tcat == "exotic":
		return "sports"
	if tcat == "civil_service":
		return "sedan"
	return STYLES[idx % 2]

static func build_weighted_roster(target_size: int) -> Array[Dictionary]:
	var passengers: Array[Dictionary] = []
	var civils: Array[Dictionary] = []
	var exotics: Array[Dictionary] = []
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		var tcat := classify_traffic_entry(entry)
		match tcat:
			"passenger":
				passengers.append(entry)
			"civil_service":
				civils.append(entry)
			"exotic":
				exotics.append(entry)
	var by_id := func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", ""))
	passengers.sort_custom(by_id)
	civils.sort_custom(by_id)
	exotics.sort_custom(by_id)

	var roster: Array[Dictionary] = []
	if passengers.is_empty() and civils.is_empty() and exotics.is_empty():
		for i in maxi(1, target_size):
			var mid: String = MODEL_POOL[i % MODEL_POOL.size()]
			roster.append({
				"id": mid,
				"display_name": "Traffic " + mid,
				"traffic_category": "passenger",
				"style": STYLES[i % STYLES.size()],
			})
		return roster

	var n_exotic := clampi(maxi(exotics.size(), int(round(float(target_size) * 0.13))), 0, target_size) if not exotics.is_empty() else 0
	var rem := maxi(0, target_size - n_exotic)
	var n_civil := clampi(maxi(civils.size(), int(round(float(target_size) * 0.13))), 0, rem) if not civils.is_empty() else 0
	var n_passenger := maxi(0, target_size - n_exotic - n_civil)
	if passengers.is_empty() and n_passenger > 0:
		n_civil += n_passenger
		n_passenger = 0

	for i in n_passenger:
		var e: Dictionary = passengers[i % passengers.size()]
		roster.append({
			"id": str(e.get("id", "")),
			"display_name": str(e.get("display_name", "Traffic Sedan")),
			"traffic_category": "passenger",
			"style": _style_for_category("passenger", i),
		})
	for i in n_civil:
		var e: Dictionary = civils[i % civils.size()]
		roster.append({
			"id": str(e.get("id", "")),
			"display_name": str(e.get("display_name", "Service Vehicle")),
			"traffic_category": "civil_service",
			"style": "sedan",
		})
	for i in n_exotic:
		var e: Dictionary = exotics[i % exotics.size()]
		roster.append({
			"id": str(e.get("id", "")),
			"display_name": str(e.get("display_name", "Sports Car")),
			"traffic_category": "exotic",
			"style": "sports",
		})
	# Group identical model_ids during prewarm so VehicleVisuals scene cache hits 100%
	roster.sort_custom(by_id)
	return roster
