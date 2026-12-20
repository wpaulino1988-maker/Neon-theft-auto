class_name CarAudioProfiles
extends RefCounted
## Engine sound profile lookup and turbo tuning rules per catalog car
## (Will's per-vehicle audio v3), extracted from CarVehicle.

const ELECTRIC_IDS := ["tesla_model_3"]
const FACTORY_TURBO_IDS := ["porsche_911_930", "toyota_celica"]
const DIESEL_IDS := ["town_bus", "gmc_motorhome", "toyota_hilux"]
const V8_IDS := ["oldsmobile_cutlass_71", "police_crown_vic"]
const EXOTIC_AUDIO_IDS := ["audi_r8_v10", "lamborghini_countach", "mclaren_f1_1993"]
const STOCK_AUDIO_IDS := ["bmw_e34", "toyota_ae86", "mercedes_maybach_2022"]
const SPORTS_AUDIO_IDS := ["bmw_e36_m3", "bmw_m3_e30", "porsche_911_930", "porsche_911_carrera_4s", "toyota_celica"]


## A car in one of the lists keeps its sound whatever style traffic gives it (passenger
## traffic is styled "sedan" or "coupe" at random); the style only picks for other cars.
static func base_audio_profile_for(id: String, car_style: String) -> String:
	if id in ELECTRIC_IDS:
		return "car_ev"
	if id in DIESEL_IDS:
		return "car_truck_diesel"
	if id in STOCK_AUDIO_IDS:
		return "car_stock"
	if id in V8_IDS:
		return "car_v8_muscle"
	if id in EXOTIC_AUDIO_IDS:
		return "car_exotic"
	if id in SPORTS_AUDIO_IDS:
		return "car_sports"
	if car_style in ["suv", "truck", "bus"]:
		return "car_truck_diesel"
	if car_style in ["hyper", "f1"]:
		return "car_exotic"
	if car_style in ["sports", "coupe"]:
		return "car_sports"
	return "car_stock"


## A speed-shop engine or ECU stage adds a turbo; an electric car never gets one.
static func turbo_tuned_for(id: String, stages: Dictionary) -> bool:
	if id in ELECTRIC_IDS:
		return false
	return int(stages.get("engine", 0)) >= 1 or int(stages.get("ecu", 0)) >= 1


## Stock and sports cars switch to the turbo-back loop when shop-tuned; V8s, exotics and
## diesels keep their own note and only layer the turbo on top.
static func active_audio_profile(base: String, shop_turbo: bool) -> String:
	if shop_turbo and (base == "car_stock" or base == "car_sports"):
		return "car_turbo"
	return base
