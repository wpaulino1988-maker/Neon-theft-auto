class_name CarImpactResponse
extends RefCounted
## How a car body reacts to kerbs and hits (Milestone 1 Task 1.4). Kept out of car_vehicle.gd
## so that file stays under 1,000 lines.

## Largest upward speed (m/s) the wheels may add in one physics tick while on the ground. A
## 0.15 m kerb struck at 30 km/h used to add 4-5 m/s in a tick and launch the car 0.68 m; a real
## suspension soaks that up. Driving off a ramp still builds upward speed, over a few ticks.
const MAX_VY_GAIN_PER_TICK := 0.45


## Upward speed after limiting a sudden kick from the suspension. Downward changes pass as is.
static func limit_vertical_kick(prev_vy: float, vy: float, grounded: bool) -> float:
	if not grounded or vy <= prev_vy + MAX_VY_GAIN_PER_TICK:
		return vy
	return prev_vy + MAX_VY_GAIN_PER_TICK
