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
