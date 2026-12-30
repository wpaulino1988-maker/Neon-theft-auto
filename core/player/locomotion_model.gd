class_name LocomotionModel
extends RefCounted
## How a person on foot gains, loses and turns speed (Milestone 2 Task 2.1). Pure maths, no
## state and no nodes: PlayerController feeds it a velocity and a wish and gets the next ones.

## Paces, m/s.
const WALK_MPS := 1.4
const JOG_MPS := 3.2
const SPRINT_MPS := 6.0

## Stick travel (after the dead zone): below WALK_FROM a slower walk, WALK_FROM..WALK_TO is
## a steady walk, then up to a jog at JOG_FROM. Keys are always full travel, so they jog.
const WALK_FROM := 0.35
const WALK_TO := 0.60
const JOG_FROM := 0.95

## Push-off, m/s2. 3.2 / 10.7 = 0.30 s from standstill to a jog.
const ACCEL := 10.7
## Slowing down and turning, m/s2. 6.0 / 15 = 0.40 s from a sprint to a stop.
const BRAKE := 15.0
## In the air there is nothing to push against.
const AIR_ACCEL := 6.0
## Faster than a sprint (thrown, off the flight suit): the extra speed scrubs off this quickly.
const OVERSPEED_BRAKE := 40.0

## A wish more than this far from the way the body moves (cos 120 deg) is a turn-around: plant,
## stop in line, then leave the other way.
const PLANT_COS := -0.5
## While planting, the body starts to pivot once it has slowed to this.
const PIVOT_MPS := 1.1
## Body turn rate, rad/s: at rest and at a sprint.
const TURN_RATE_SLOW := 14.0
const TURN_RATE_FAST := 9.0


## Stick travel (0..1) to a pace. Never falls as the stick moves further.
static func pace(amount: float, sprint: bool) -> float:
	var a := clampf(amount, 0.0, 1.0)
	if sprint:
		# Reach the same full-travel band as jogging. Blend into it so
		# small stick fluctuations around the threshold cannot cause a step.
		const BLEND_FROM := 0.90
		var blend := smoothstep(BLEND_FROM, JOG_FROM, a)
		return SPRINT_MPS * lerpf(a, 1.0, blend)
	if a < WALK_FROM:
		return WALK_MPS * a / WALK_FROM
	return lerpf(WALK_MPS, JOG_MPS, clampf((a - WALK_TO) / (JOG_FROM - WALK_TO), 0.0, 1.0))


## Next velocity toward `wish` (m/s, flat). Only x and z change: gravity and jumps own y.
static func step(vel: Vector3, wish: Vector3, grounded: bool, dt: float) -> Vector3:
	var flat := Vector3(vel.x, 0.0, vel.z)
	var goal := Vector3(wish.x, 0.0, wish.z)
	var speed := flat.length()
	if not grounded:
		flat = flat.move_toward(goal, AIR_ACCEL * dt)
	elif is_planting(vel, wish):
		# Brake in a straight line; time left over in this step goes into leaving.
		var stop_sec := speed / BRAKE
		flat = flat.move_toward(Vector3.ZERO, BRAKE * dt) if stop_sec > dt else goal.limit_length(ACCEL * (dt - stop_sec))
	else:
		# Pushing on uses ACCEL; slowing or turning works against a planted foot and gets BRAKE.
		var rate := BRAKE
		if speed < 0.01:
			rate = ACCEL
		elif goal.length() > speed:
			rate = lerpf(BRAKE, ACCEL, clampf(flat.normalized().dot(goal.normalized()), 0.0, 1.0))
		if speed > SPRINT_MPS + 0.5:
			rate = maxf(rate, OVERSPEED_BRAKE)
		flat = flat.move_toward(goal, rate * dt)
	return Vector3(flat.x, vel.y, flat.z)


static func is_planting(vel: Vector3, wish: Vector3) -> bool:
	var a := Vector2(vel.x, vel.z)
	var b := Vector2(wish.x, wish.z)
	return a.length() > 0.01 and b.length() > 0.01 and a.normalized().dot(b.normalized()) < PLANT_COS


## Next body yaw (0 = +Z) for this velocity and wish. Holds its line while a turn-around still
## has speed to lose, so the body never faces one way while it slides the other.
static func face(yaw: float, vel: Vector3, wish: Vector3, dt: float) -> float:
	if Vector2(wish.x, wish.z).length() < 0.05:
		return yaw
	var speed := Vector2(vel.x, vel.z).length()
	if speed > PIVOT_MPS and is_planting(vel, wish):
		return yaw
	var rate := lerpf(TURN_RATE_SLOW, TURN_RATE_FAST, clampf(speed / SPRINT_MPS, 0.0, 1.0))
	return wrapf(rotate_toward(yaw, atan2(wish.x, wish.z), rate * dt), -PI, PI)
