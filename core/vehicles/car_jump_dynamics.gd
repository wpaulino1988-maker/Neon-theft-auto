class_name CarJumpDynamics
extends RefCounted
## Jumps, landings and reverse entries for cars (Milestone 1 Task 1.4b). Kept out of
## car_vehicle.gd so that file stays under 1,000 lines.
##
## - Kerb or ramp: a wheel on a sloped surface may lift the car as fast as driving up that
##   slope would (speed x slope). A kerb's top is flat, so a kerb still only gets the small
##   per-tick allowance in CarImpactResponse and stays a thump.
## - In the air the car keeps the spin and angle it left with. A small hidden help levels pitch
##   and roll (never yaw) so most landings are wheels-first.
## - Landings shake the camera by how hard they were; the pad rumble comes from VehicleHaptics.
## - With the drift package, the rear lands loose for a moment so a sideways landing keeps sliding,
##   and full lock can swing the car past 90 deg (reverse entry) and throttle with countersteer
##   pulls it back.

const RAMP_MIN_NORMAL_Y := 0.8 # surfaces up to about 37 deg count as something to drive up
const RAMP_VY_SCALE := 1.15
const RAMP_VY_MARGIN := 0.3
const AIR_HELP_DELAY_S := 0.12
const AIR_LEVEL_K := 1.5 # per unit mass, times sin(tilt)
const AIR_DAMP_K := 0.6 # per unit mass, on pitch and roll spin only
const LAND_MIN_AIR_S := 0.25
const LAND_SHAKE_FROM := 4.0 # m/s downward at touchdown
const LAND_SHAKE_FULL := 12.0
const LAND_SHAKE_MAX := 0.5
const TIRE_LOAD_CAP := 2.5 # tyre grip stops growing past 2.5x the static wheel load
const LOOSE_REAR_S := 1.0 # at most; ends sooner once the slide is under LOOSE_REAR_END_DEG
const LOOSE_REAR_END_DEG := 8.0
const LOOSE_REAR_MULT := 0.45
const SWING_RATE := 2.6 # rad/s yaw the swing aims for at full lock
const SWING_K := 2.0
const SWING_MAX := 4.0 # torque cap, per unit mass
const SWING_STOP_DEG := 130.0
const RECOVER_FROM_DEG := 60.0 # below this a held drift is the driver's, not ours
const RECOVER_TO_DEG := 45.0
const RECOVER_RATE_K := 4.0
const RECOVER_RATE_MAX := 3.0
const RECOVER_K := 2.0
const RECOVER_MAX := 5.0


## Largest upward speed the ground may give through the wheels: what driving up the steepest
## touching surface at this speed gives. 0 on flat ground.
static func ramp_vy_allowance(normals: Array[Vector3], vel: Vector3) -> float:
	var best := 0.0
	for n: Vector3 in normals:
		if n.y < RAMP_MIN_NORMAL_Y:
			continue
		var along := -(vel.x * n.x + vel.z * n.z) / n.y
		best = maxf(best, along)
	return best * RAMP_VY_SCALE + RAMP_VY_MARGIN if best > 0.0 else 0.0


## Torque that gently levels pitch and roll in the air. Never touches yaw.
static func air_assist_torque(b: Basis, angvel: Vector3, mass: float, air_s: float) -> Vector3:
	if air_s < AIR_HELP_DELAY_S:
		return Vector3.ZERO
	var level := b.y.cross(Vector3.UP) * AIR_LEVEL_K
	var spin := angvel - Vector3.UP * angvel.dot(Vector3.UP)
	var t := (level - spin * AIR_DAMP_K) * mass
	return t - Vector3.UP * t.dot(Vector3.UP)


## Camera shake for a touchdown at this downward speed (m/s, positive down).
static func landing_shake(down_speed: float) -> float:
	if down_speed <= LAND_SHAKE_FROM:
		return 0.0
	return LAND_SHAKE_MAX * clampf((down_speed - LAND_SHAKE_FROM) / (LAND_SHAKE_FULL - LAND_SHAKE_FROM), 0.0, 1.0)


## Signed slide angle (radians): + when the nose is turned counter-clockwise (seen from above)
## from the direction of travel. 0 below 2 m/s.
static func slide_angle(b: Basis, vel: Vector3) -> float:
	var flat := Vector3(vel.x, 0.0, vel.z)
	if flat.length() < 2.0:
		return 0.0
	var fwd := (-b.z).slide(Vector3.UP).normalized()
	return flat.normalized().signed_angle_to(fwd, Vector3.UP)


## Yaw torque (about +Y, per unit mass) for the drift package's reverse entry.
## steer: + turns counter-clockwise. yaw_rate: angular_velocity.y.
static func reverse_entry_torque(slide: float, yaw_rate: float, steer: float, throttle: float, handbrake: bool, speed: float) -> float:
	if speed < 6.0:
		return 0.0
	var slide_deg := rad_to_deg(slide)
	# Swing: full lock in the direction the car is already rotating, with the handbrake or
	# once the slide is past 45 deg, keeps the rotation going past 90 deg.
	if absf(steer) > 0.7 and (handbrake or absf(slide_deg) > 45.0) and absf(slide_deg) < SWING_STOP_DEG \
			and (signf(slide) == signf(steer) or absf(slide_deg) < 5.0) and throttle < 0.5:
		var target := steer * SWING_RATE
		if signf(target) == signf(target - yaw_rate):
			return clampf((target - yaw_rate) * SWING_K, -SWING_MAX, SWING_MAX)
		return 0.0
	# Recovery: past 60 deg, throttle with countersteer pulls the nose back to about 45 deg,
	# where an ordinary drift takes over. A held drift under 60 deg is left alone.
	if throttle > 0.5 and absf(slide_deg) > RECOVER_FROM_DEG and absf(steer) > 0.3 and signf(steer) == -signf(slide):
		var want := -signf(slide) * minf((absf(slide) - deg_to_rad(RECOVER_TO_DEG)) * RECOVER_RATE_K, RECOVER_RATE_MAX)
		return clampf((want - yaw_rate) * RECOVER_K, -RECOVER_MAX, RECOVER_MAX)
	return 0.0
