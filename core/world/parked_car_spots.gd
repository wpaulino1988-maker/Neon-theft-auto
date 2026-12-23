class_name ParkedCarSpots
extends Object
## Every car that stands parked in the city, written down one by one: Downtown's metered bays and four
## more places along the way to South Beach. main.gd puts them there at the start as ordinary cars in
## their light copy (VehicleSpawner.spawn_parked). tests/parked_spots_audit checks each place.

## One car per metered bay, in the order of DowntownBlockDresser.metered_bays(). "" stays open, so the
## street doesn't look staged. The pickup has no light copy yet and stands in its full model.
const DOWNTOWN: Array[String] = [
	"bmw_e36_m3", "", "toyota_hilux",                                       # the block east of the plaza
	"oldsmobile_cutlass_71", "bmw_e34", "toyota_celica", "bmw_e36_m3",      # by the bank
	"porsche_911_carrera_4s", "toyota_celica", "",                          # north-east
	"toyota_ae86", "porsche_911_carrera_4s", "bmw_e34",                     # by the speed shop
	"bmw_e36_m3", "toyota_celica", "audi_r8_v10", "oldsmobile_cutlass_71",  # by the garage
	"bmw_e34", "", "toyota_ae86",                                           # south-east
]

## Beside a roadside stop, seen from its front door: x to the side, z out to the road, and "in" for
## nose to the shop or "out" for nose to the road.
const STOPS := {
	"stop_store_pawn": [
		["oldsmobile_cutlass_71", -9.5, 4.8, "in"], ["bmw_e34", -10.3, -2.0, "out"],
		["toyota_celica", 10.4, 1.5, "in"], ["toyota_ae86", 10.4, -5.0, "in"],
	],
	"stop_pit_junction": [
		["bmw_e36_m3", -10.2, 5.0, "in"], ["porsche_911_930", -6.6, 5.2, "in"],
		["toyota_celica", -10.2, -1.5, "out"], ["oldsmobile_cutlass_71", 10.0, -1.5, "in"],
	],
	"stop_wash_bayfront": [
		["porsche_911_carrera_4s", -10.0, 2.6, "in"], ["bmw_e36_m3", -10.0, -3.4, "in"], ["audi_r8_v10", 9.9, 1.6, "out"],
	],
}

## Along a kerb, nose the way the traffic goes: model, place, yaw.
const KERBS := {
	&"harbor": [
		["bmw_e34", Vector3(-5.7, 1.2, 300.0), 0.04], ["toyota_ae86", Vector3(-5.2, 1.2, 313.0), 0.04],
		["bmw_e36_m3", Vector3(-4.5, 1.2, 331.0), 0.04],
		["toyota_celica", Vector3(14.6, 1.2, 306.0), PI + 0.04], ["oldsmobile_cutlass_71", Vector3(15.2, 1.2, 320.0), PI + 0.04],
	],
	&"south_beach": [
		["porsche_911_930", Vector3(456.5, 1.2, 514.1), -PI * 0.5], ["bmw_e36_m3", Vector3(463.0, 1.2, 514.1), -PI * 0.5],
		["lamborghini_countach", Vector3(475.5, 1.2, 514.1), -PI * 0.5],
		["oldsmobile_cutlass_71", Vector3(455.0, 1.2, 526.1), PI * 0.5], ["toyota_celica", Vector3(461.5, 1.2, 526.1), PI * 0.5],
		["porsche_911_930", Vector3(474.5, 1.2, 526.1), PI * 0.5], ["bmw_e34", Vector3(481.0, 1.2, 526.1), PI * 0.5],
	],
}

## How many stand there on Low, spread over all the places.
const LOW_COUNT := 12

## Off: the eight cars of before, in Downtown only.
static var enabled := true


## Parks the cars at the start of a game.
static func park_cars(parent: Node, world: Node) -> void:
	if not enabled:
		var chunk := world.get_node_or_null("Districts/DistrictDowntown") as DistrictChunk3D if world != null else null
		for car: Array in DistrictStreetBuilder.pilot_parked_cars(chunk) + DowntownBlockDresser.parked_cars(chunk):
			VehicleSpawner.spawn(parent, str(car[0]), car[1] as Vector3, float(car[2]))
		return
	var spots := for_quality(all(world), VehicleVisuals.is_low_quality())
	for i in spots.size():
		var s := spots[i]
		VehicleSpawner.spawn_parked(parent, s["model"], s["pos"], s["yaw"], TrafficDirector.street_colour(i + 50))


static func for_quality(spots: Array[Dictionary], low: bool) -> Array[Dictionary]:
	if not low or spots.size() <= LOW_COUNT:
		return spots
	var out: Array[Dictionary] = []
	for i in LOW_COUNT:
		out.append(spots[roundi(float(i) * (spots.size() - 1) / (LOW_COUNT - 1))])
	return out


## [{model, pos, yaw, area}], world positions a little over the ground. `yaw` is VehicleSpawner's.
static func all(world: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world == null:
		return out
	var downtown := world.get_node_or_null("Districts/DistrictDowntown") as DistrictChunk3D
	if downtown != null:
		var bays := DowntownBlockDresser.metered_bays(downtown)
		for i in mini(bays.size(), DOWNTOWN.size()):
			if DOWNTOWN[i] != "":
				out.append({"model": DOWNTOWN[i], "pos": bays[i][0], "yaw": bays[i][1], "area": &"downtown"})
	for id: String in STOPS:
		var stop := world.get_node_or_null("_RoadsideStops/Stop_" + id) as Node3D
		if stop == null:
			continue
		for car: Array in STOPS[id]:
			out.append({
				"model": car[0], "pos": stop.global_transform * Vector3(float(car[1]), 0.25, float(car[2])),
				"yaw": stop.global_rotation.y + (0.0 if str(car[3]) == "out" else PI), "area": StringName(id),
			})
	for area: StringName in KERBS:
		for car: Array in KERBS[area]:
			out.append({"model": car[0], "pos": car[1], "yaw": car[2], "area": area})
	return out
