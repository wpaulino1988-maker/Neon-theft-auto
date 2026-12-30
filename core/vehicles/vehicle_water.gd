class_name VehicleWater
extends RefCounted
## Land vehicles and aircraft in water (Milestone 1 Task 1.10, cases Will approved 2026-12-21):
## - shallow water slows a car; past its wading depth the engine cuts out;
## - a car (or helicopter) in deep water floats nose-down for a couple of seconds, then sinks,
##   and the player jumps out as it goes under and swims; drowned only if every way out is blocked;
## - a bike in water throws the rider off; it sinks.

const BAIL_AFTER_S := 0.8 # seconds flooded before the player is out
const FLOOD_CONFIRM_S := 0.3 # deeper than the wading depth this long before the engine cuts out
const FLOAT_S := 2.5 # seconds a flooded car stays up before it sinks
const FLOAT_LIFT := 1.4 # share of the weight the trapped air carries at first (it bobs back up after the plunge)
const WATER_DRAG := 1.4 # 1/s on speed in deep water
const WATER_DRAG_VERTICAL := 3.0 # 1/s more on sinking or rising: a car-shaped box ploughs water
const WATER_SPIN_DAMP := 5.0 # per unit mass
const FLOAT_REAR_SHIFT := 0.06 # share of the length behind the middle where the trapped air lifts
const WADE_DRAG := 0.09 # per metre, on speed squared, at full wading depth
const BIKE_WADE_M := 0.6
const SINK_MPS := 1.5 # a flooded helicopter or ditched plane settles at this speed


## How deep (m) the vehicle's base sits under the water here; -INF out of any water.
static func depth(v: Node3D) -> float:
	var wl: float = WorldRegistry.get_water_level_at(v.global_position + Vector3.UP * 0.2)
	if not is_finite(wl):
		return -INF
	return wl - v.global_position.y


## Water a car of this handling class can drive through before the engine cuts out.
static func wade_for_class(car_class: String) -> float:
	match car_class:
		"pickup":
			return 0.7
		"heavy":
			return 0.8
	return 0.45


## Drag (per unit mass) in shallow water; share 0..1 of the wading depth.
static func wade_drag(vel: Vector3, share: float) -> Vector3:
	var h := Vector3(vel.x, 0.0, vel.z)
	return -h * h.length() * WADE_DRAG * clampf(share, 0.0, 1.0)


## Drag (per unit mass) on a flooded vehicle.
static func water_drag(vel: Vector3) -> Vector3:
	return -vel * WATER_DRAG - Vector3(0.0, vel.y * WATER_DRAG_VERTICAL, 0.0)


## Share of the weight held up by trapped air, t seconds after flooding, at this depth.
static func float_lift(t: float, d: float) -> float:
	if d < 0.3:
		return 0.0
	return FLOAT_LIFT * clampf((d - 0.3) / 0.45, 0.0, 1.0) * clampf(1.0 - t / FLOAT_S, 0.0, 1.0)
