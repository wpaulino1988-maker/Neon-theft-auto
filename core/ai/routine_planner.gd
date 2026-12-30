class_name RoutinePlanner
extends RefCounted
## Who is on the street and what they are doing there, by district and hour (NPC plan
## Task 2). Pure tables and functions, no scene access, so it is testable alone.
## Shares and dwell times are look-and-feel numbers: Will's call.

const ROLES: Array[StringName] = [&"commuter", &"shopper", &"office_worker", &"jogger", &"tourist", &"night_out", &"dock_worker", &"dog_walker"]
const KINDS: Array[StringName] = [
	&"walk", &"wait_transit", &"sit_or_lean", &"chat", &"phone", &"window_shop", &"go_home",
	&"use_atm", &"use_vending", &"photo", &"fish", &"busk", &"garden",
]

## Hour bands: 0 morning 05-09, 1 day 09-16, 2 evening 16-20, 3 night 20-01, 4 late 01-05.
static func band(hour: float) -> int:
	var h := fposmod(hour, 24.0)
	if h >= 5.0 and h < 9.0:
		return 0
	if h >= 9.0 and h < 16.0:
		return 1
	if h >= 16.0 and h < 20.0:
		return 2
	if h >= 20.0 or h < 1.0:
		return 3
	return 4

## Map districts to civilian role mixes by time of day.
const DISTRICT_KIND := {
	"downtown": "city", "midtown": "city", "civic_oldtown": "city", "arts_neon": "nightlife",
	"harbor_industrial": "harbor", "marina_beach": "beach", "suburbs_east": "suburb",
	"estates_west": "suburb", "highlands": "highlands", "airfield": "airfield",
}

## [district kind][band] -> {role: weight}. Normalised by role_mix.
const ROLE_MIX := {
	"city": [
		{&"commuter": 0.55, &"office_worker": 0.25, &"jogger": 0.1, &"shopper": 0.1},
		{&"shopper": 0.35, &"office_worker": 0.25, &"tourist": 0.2, &"commuter": 0.15, &"jogger": 0.05},
		{&"commuter": 0.5, &"office_worker": 0.2, &"shopper": 0.2, &"jogger": 0.1},
		{&"night_out": 0.35, &"commuter": 0.3, &"shopper": 0.2, &"tourist": 0.15},
		{&"night_out": 0.5, &"commuter": 0.5},
	],
	"nightlife": [
		{&"commuter": 0.5, &"shopper": 0.3, &"jogger": 0.2},
		{&"shopper": 0.4, &"tourist": 0.35, &"commuter": 0.25},
		{&"shopper": 0.35, &"tourist": 0.3, &"commuter": 0.25, &"night_out": 0.1},
		{&"night_out": 0.6, &"tourist": 0.2, &"shopper": 0.2},
		{&"night_out": 0.7, &"commuter": 0.3},
	],
	"harbor": [
		{&"dock_worker": 0.6, &"commuter": 0.4},
		{&"dock_worker": 0.55, &"tourist": 0.25, &"commuter": 0.2},
		{&"dock_worker": 0.4, &"commuter": 0.4, &"tourist": 0.2},
		{&"commuter": 0.6, &"night_out": 0.4},
		{&"commuter": 0.7, &"night_out": 0.3},
	],
	"beach": [
		{&"jogger": 0.45, &"commuter": 0.3, &"tourist": 0.25},
		{&"tourist": 0.5, &"shopper": 0.2, &"jogger": 0.2, &"dog_walker": 0.1},
		{&"tourist": 0.4, &"jogger": 0.3, &"shopper": 0.3},
		{&"night_out": 0.5, &"tourist": 0.5},
		{&"night_out": 0.4, &"commuter": 0.6},
	],
	"suburb": [
		{&"commuter": 0.45, &"jogger": 0.3, &"dog_walker": 0.25},
		{&"shopper": 0.35, &"dog_walker": 0.3, &"jogger": 0.2, &"commuter": 0.15},
		{&"commuter": 0.4, &"dog_walker": 0.3, &"jogger": 0.2, &"shopper": 0.1},
		{&"commuter": 0.7, &"shopper": 0.3},
		{&"commuter": 1.0},
	],
	"highlands": [
		{&"jogger": 0.45, &"tourist": 0.30, &"commuter": 0.25},
		{&"tourist": 0.75, &"jogger": 0.20, &"commuter": 0.05},
		{&"tourist": 0.55, &"jogger": 0.30, &"commuter": 0.15},
		{&"tourist": 0.25, &"commuter": 0.75},
		{&"commuter": 1.0},
	],
	"airfield": [
		{&"commuter": 0.65, &"office_worker": 0.35},
		{&"commuter": 0.45, &"office_worker": 0.35, &"tourist": 0.20},
		{&"commuter": 0.65, &"office_worker": 0.35},
		{&"commuter": 0.75, &"office_worker": 0.25},
		{&"commuter": 1.0},
	],
	"country": [
		{&"jogger": 0.5, &"commuter": 0.5},
		{&"tourist": 0.5, &"jogger": 0.3, &"commuter": 0.2},
		{&"tourist": 0.4, &"jogger": 0.3, &"commuter": 0.3},
		{&"commuter": 1.0},
		{&"commuter": 1.0},
	],
}

## [role][band] -> {kind: weight}.
const GOAL_WEIGHTS := {
	&"airfield_military": [{&"walk": 1.0}, {&"walk": 1.0}, {&"walk": 1.0}, {&"walk": 1.0}, {&"walk": 1.0}],
	&"commuter": [
		{&"wait_transit": 0.78, &"walk": 0.14, &"phone": 0.04, &"use_vending": 0.04},
		{&"walk": 0.34, &"window_shop": 0.12, &"phone": 0.18, &"sit_or_lean": 0.14, &"chat": 0.05, &"wait_transit": 0.05, &"use_atm": 0.06, &"use_vending": 0.06},
		{&"wait_transit": 0.78, &"walk": 0.14, &"phone": 0.04, &"use_atm": 0.04},
		{&"walk": 0.40, &"wait_transit": 0.28, &"phone": 0.20, &"use_atm": 0.06, &"use_vending": 0.06},
		{&"go_home": 0.6, &"walk": 0.4},
	],
	&"shopper": [
		{&"walk": 0.45, &"window_shop": 0.45, &"use_atm": 0.05, &"use_vending": 0.05},
		{&"window_shop": 0.40, &"walk": 0.20, &"chat": 0.10, &"sit_or_lean": 0.10, &"phone": 0.05, &"use_atm": 0.06, &"use_vending": 0.05, &"busk": 0.04},
		{&"window_shop": 0.38, &"walk": 0.25, &"chat": 0.12, &"phone": 0.08, &"use_atm": 0.06, &"use_vending": 0.06, &"busk": 0.05},
		{&"walk": 0.45, &"window_shop": 0.25, &"use_vending": 0.10, &"go_home": 0.20},
		{&"go_home": 1.0},
	],
	&"office_worker": [
		{&"walk": 0.55, &"phone": 0.35, &"use_vending": 0.10},
		{&"walk": 0.35, &"phone": 0.25, &"chat": 0.16, &"sit_or_lean": 0.10, &"use_atm": 0.08, &"use_vending": 0.06},
		{&"walk": 0.44, &"wait_transit": 0.28, &"phone": 0.16, &"use_atm": 0.06, &"use_vending": 0.06},
		{&"go_home": 0.7, &"walk": 0.3},
		{&"go_home": 1.0},
	],
	&"jogger": [{&"walk": 1.0}, {&"walk": 1.0}, {&"walk": 1.0}, {&"walk": 1.0}, {&"go_home": 1.0}],
	&"tourist": [
		{&"walk": 0.50, &"photo": 0.25, &"phone": 0.15, &"fish": 0.10},
		{&"walk": 0.25, &"photo": 0.28, &"phone": 0.12, &"window_shop": 0.12, &"sit_or_lean": 0.08, &"chat": 0.05, &"use_vending": 0.05, &"fish": 0.05},
		{&"walk": 0.28, &"photo": 0.25, &"phone": 0.15, &"window_shop": 0.12, &"sit_or_lean": 0.10, &"use_atm": 0.05, &"fish": 0.05},
		{&"walk": 0.45, &"chat": 0.25, &"photo": 0.10, &"go_home": 0.20},
		{&"go_home": 1.0},
	],
	&"night_out": [
		{&"go_home": 1.0},
		{&"walk": 0.55, &"chat": 0.35, &"busk": 0.10},
		{&"walk": 0.42, &"chat": 0.38, &"use_atm": 0.06, &"use_vending": 0.06, &"busk": 0.08},
		{&"chat": 0.38, &"walk": 0.25, &"sit_or_lean": 0.12, &"phone": 0.08, &"use_atm": 0.06, &"use_vending": 0.06, &"busk": 0.05},
		{&"chat": 0.4, &"walk": 0.3, &"go_home": 0.3},
	],
	&"dock_worker": [
		{&"walk": 0.42, &"sit_or_lean": 0.22, &"chat": 0.16, &"fish": 0.14, &"use_vending": 0.06},
		{&"walk": 0.42, &"sit_or_lean": 0.20, &"chat": 0.18, &"fish": 0.14, &"use_vending": 0.06},
		{&"walk": 0.35, &"chat": 0.25, &"fish": 0.10, &"go_home": 0.30},
		{&"go_home": 1.0},
		{&"go_home": 1.0},
	],
	&"dog_walker": [
		{&"walk": 0.85, &"garden": 0.15},
		{&"walk": 0.70, &"chat": 0.15, &"garden": 0.15},
		{&"walk": 0.75, &"chat": 0.15, &"garden": 0.10},
		{&"walk": 1.0},
		{&"go_home": 1.0},
	],
}

const POI_FOR_KIND := {
	&"wait_transit": &"bus_shelter", &"sit_or_lean": &"bench", &"window_shop": &"shop_front",
	&"use_atm": &"atm", &"use_vending": &"vending", &"photo": &"tourist_spot",
	&"fish": &"angler", &"busk": &"performer", &"garden": &"gardener",
	&"chat": &"none", &"phone": &"none", &"walk": &"none", &"go_home": &"none",
}
## kind -> [min, max] seconds spent there.
const DWELL := {
	&"wait_transit": [20.0, 45.0], &"sit_or_lean": [15.0, 40.0], &"chat": [12.0, 30.0],
	&"phone": [6.0, 15.0], &"window_shop": [6.0, 14.0], &"walk": [0.0, 0.0], &"go_home": [0.0, 0.0],
	&"use_atm": [8.0, 16.0], &"use_vending": [6.0, 12.0], &"photo": [8.0, 18.0],
	&"fish": [25.0, 55.0], &"busk": [25.0, 60.0], &"garden": [20.0, 45.0],
}
## Walk speed by role (m/s, before rain hurry); a role not listed keeps the walker's own.
const ROLE_SPEED := {&"jogger": 3.0, &"tourist": 1.45, &"dog_walker": 1.4}


## role -> share (sums to 1) for a district id and hour.
static func role_mix(district: String, hour: float) -> Dictionary:
	# Only designated patrol routes use this profile. Keep the diner and other
	# public airfield spawns in the civilian shift mix.
	if district == "airfield_military":
		return {&"airfield_military": 1.0}
	var kind: String = DISTRICT_KIND.get(district, "country")
	var table: Dictionary = (ROLE_MIX[kind] as Array)[band(hour)]
	var total := 0.0
	for r: StringName in table:
		total += float(table[r])
	var out := {}
	for r: StringName in ROLES:
		out[r] = float(table.get(r, 0.0)) / total if total > 0.0 else 0.0
	return out


static func pick_role(district: String, hour: float, rng: RandomNumberGenerator) -> StringName:
	return _weighted(role_mix(district, hour), rng, &"commuter")


## Next goal for a walker: {kind, poi, dwell_s}. Deterministic for the same arguments.
static func next_goal(role: StringName, hour: float, district: String, rng_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var bands: Array = GOAL_WEIGHTS.get(role, GOAL_WEIGHTS[&"commuter"])
	var kind := _weighted(bands[band(hour)] as Dictionary, rng, &"walk")
	var dw: Array = DWELL[kind]
	return {"kind": kind, "poi": POI_FOR_KIND[kind], "dwell_s": rng.randf_range(float(dw[0]), float(dw[1]))}


static func _weighted(table: Dictionary, rng: RandomNumberGenerator, fallback: StringName) -> StringName:
	var total := 0.0
	for k: StringName in table:
		total += float(table[k])
	if total <= 0.0:
		return fallback
	var r := rng.randf() * total
	var acc := 0.0
	var last := fallback
	for k: StringName in table:
		acc += float(table[k])
		last = k
		if r <= acc:
			return k
	return last
