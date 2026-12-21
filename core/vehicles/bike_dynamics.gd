class_name BikeDynamics
extends RefCounted
## Bike lean and brake helpers (Milestone 1 Task 1.3).

const MAX_LEAN_RAD := deg_to_rad(45.0)
## Brake torque per wheel with both brakes (L2): about 1.1 g on a sport bike, front-biased
## like a real bike. The rear brake alone (Square / Space) is weaker and can lock the rear.
const BOTH_FRONT := 40.0
const BOTH_REAR := 20.0
const REAR_ONLY := 30.0
## A locked rear tyre slides: while the rear brake is held its grip drops to this share.
const REAR_LOCK_GRIP := 0.36


## Lean angle (radians, + toward the bike's left) for a sideways acceleration (m/s^2, + to the
## left): the angle a real bike balances at, atan(a / g), capped.
static func lean_target(lat_accel: float, max_lean_rad: float = MAX_LEAN_RAD) -> float:
	return clampf(atan(lat_accel / 9.81), -max_lean_rad, max_lean_rad)


## Per-wheel brake (front, rear) for L2 amount 0..1 and the rear-brake button.
static func brake_split(both: float, rear_button: bool, scale: float) -> Vector2:
	var front := BOTH_FRONT * clampf(both, 0.0, 1.0) * scale
	var rear := BOTH_REAR * clampf(both, 0.0, 1.0) * scale
	if rear_button:
		rear = maxf(rear, REAR_ONLY * scale)
	return Vector2(front, rear)
