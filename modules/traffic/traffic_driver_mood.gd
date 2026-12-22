class_name TrafficDriverMood
extends RefCounted
## How traffic drivers react, by temperament (NPC plan Task 4): how soon they honk at the
## player, swerving from a car coming head-on, and fleeing gunfire. Looks are Will's call.

const TEMPERAMENTS: Array[StringName] = [&"patient", &"average", &"hothead"]
const TEMPERAMENT_MIX := {&"patient": 0.25, &"average": 0.55, &"hothead": 0.2}
const HONK_AFTER := {&"patient": 5.0, &"average": 2.5, &"hothead": 1.0}

const SWERVE_CLOSING_MPS := 12.0   # head-on closing speed that makes a driver swerve
const SWERVE_RANGE_M := 25.0
const SWERVE_LANE_M := 2.6          # the other car is in or near this car's path
const SWERVE_S := 1.2
const SWERVE_MPS := 2.4             # sideways speed while swerving
const SWERVE_MAX_M := 1.8           # furthest off the lane line
const SWERVE_RETURN_MPS := 0.8
const SWERVE_ROAD_MARGIN_M := 0.3   # the swerved body must stay this far inside the road

const FLEE_RANGE_M := 30.0
const FLEE_S := 10.0


static func pick(rng: RandomNumberGenerator) -> StringName:
	var r := rng.randf()
	var acc := 0.0
	for t: StringName in TEMPERAMENTS:
		acc += float(TEMPERAMENT_MIX[t])
		if r <= acc:
			return t
	return &"average"


static func honk_after(temperament: StringName) -> float:
	return float(HONK_AFTER.get(temperament, 2.5))


## Side to swerve to (+1 right, -1 left, 0 none) for a car seeing `other` coming, from the
## director's shared scan. Right first; only a side that stays on the road.
static func swerve_side(car: Node3D, car_vel: Vector3, other: Node3D, other_vel: Vector3) -> int:
	var rel := car.to_local(other.global_position)
	if rel.z <= 0.0 or rel.z > SWERVE_RANGE_M or absf(rel.x) > SWERVE_LANE_M:
		return 0
	var to_car := (car.global_position - other.global_position)
	to_car.y = 0.0
	var closing := (other_vel - car_vel).dot(to_car.normalized())
	if closing < SWERVE_CLOSING_MPS:
		return 0
	var right := car.global_basis.x * -1.0 # Godot: +Z forward on these cars, so right is -X
	for side: int in [1, -1]:
		var probe := car.global_position + right * float(side) * (SWERVE_MAX_M + 1.0)
		if WorldRegistry.is_point_on_road(probe, -SWERVE_ROAD_MARGIN_M):
			return side
	return 0
