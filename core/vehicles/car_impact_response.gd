class_name CarImpactResponse
extends RefCounted
## How a car body reacts to kerbs and hits (Milestone 1 Task 1.4). Kept out of car_vehicle.gd
## so that file stays under 1,000 lines.

## Largest upward speed (m/s) the wheels may add in one physics tick while on the ground. A
## 0.15 m kerb struck at 30 km/h used to add 4-5 m/s in a tick and launch the car 0.68 m; a real
## suspension soaks that up. Driving off a ramp still builds upward speed, over a few ticks.
const MAX_VY_GAIN_PER_TICK := 0.45


## Upward speed after limiting a sudden kick from the suspension. Downward changes pass as is.
## ramp_vy: what driving up the touching surface gives (CarJumpDynamics.ramp_vy_allowance), so a
## real ramp launches the car as fast as physics says while a kerb's flat top gives nothing.
static func limit_vertical_kick(prev_vy: float, vy: float, grounded: bool, ramp_vy := 0.0) -> float:
	var cap := maxf(prev_vy + MAX_VY_GAIN_PER_TICK, ramp_vy)
	if not grounded or vy <= cap:
		return vy
	return cap


## Squeezes between kinematic bodies (demo play 2026-12-22): a car stopped against a traffic car
## with a police cruiser pushing behind shot sideways at 44 m/s. Traffic cars and cruisers are
## kinematic (infinite mass), so Jolt pushes the car out of the overlap at any speed. A gain in
## horizontal speed above MAX_HV_GAIN_PER_TICK in one tick, with a kinematic car touching, is
## cut back to that gain. Real hits from rigid bodies and speeds set by code pass as they are.
const MAX_HV_GAIN_PER_TICK := 8.0
const SQUEEZE_MARGIN_M := 0.6

static func limit_squeeze_kick(car: RigidBody3D, prev_hv: Vector3, size_m: Vector3) -> Vector3:
	var lv := car.linear_velocity
	var hv := Vector3(lv.x, 0.0, lv.z)
	var cap := prev_hv.length() + MAX_HV_GAIN_PER_TICK
	if hv.length() <= cap or not kinematic_touching(car, size_m):
		return hv
	return hv.normalized() * cap


## True when a kinematic car (a traffic car or a police cruiser) touches the car's box.
static func kinematic_touching(car: RigidBody3D, size_m: Vector3) -> bool:
	var w3d := car.get_world_3d()
	if w3d == null:
		return false
	var box := BoxShape3D.new()
	box.size = size_m + Vector3.ONE * SQUEEZE_MARGIN_M * 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(car.global_basis, car.global_position + car.global_basis.y * size_m.y * 0.5)
	q.collision_mask = PhysicsLayers.VEHICLE
	q.exclude = [car.get_rid()]
	for hit: Dictionary in w3d.direct_space_state.intersect_shape(q, 8):
		if hit.get("collider") is CharacterBody3D:
			return true
	return false
