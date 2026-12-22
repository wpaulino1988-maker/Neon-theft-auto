class_name HullForces
extends RefCounted
## Boat hull forces (Milestone 1 Task 1.6): four float points, water drag that is strong
## sideways and light forwards, a rudder that only works with water flowing past it, bow lift
## while getting up to speed, and a bank into turns.

## The 10 m speedboat drives like the real thing (Will, 2026-12-22: "Make this boat performance
## equal to real life or close to it"). boats.com tests: Cigarette 42X, 100 mph flat out;
## Sunsation 32 Dominator (nearest in size), 3.3 s to plane, 40 to 60 mph in 3.8 s.
const SPEEDBOAT_ACCEL := 5.2 # m/s^2 at rest: about 46 mph at 5 s, 75 mph at 10 s
const SPEEDBOAT_TOP := 44.7 # m/s, 100 mph
const SPEEDBOAT_REVERSE_TOP := 5.0 # m/s; a real one only creeps backwards
const RUDDER_FULL_TO := 20.0 # m/s; past this the rudder eases so a turn stays under about 1 g

const BUOY_K := 16.0 # per-unit-mass spring, shared out over the four float points
const BUOY_DAMP := 2.5
const FLOAT_POINT_HEIGHT := 0.45 # share of hull height where the float forces push
const DRAG_FWD_LINEAR := 0.15 # small low-speed drag so a coasting hull comes to rest
const DRAG_SIDE := 7.0 # sideways water resistance: a hull doesn't slide like ice
const RUDDER_K := 5.2
const RUDDER_FLOW_FULL := 8.0 # m/s of water past the rudder for full effect
const BOW_TRIM_DEG := 7.0 # bow-up trim at the peak of the planing hump
const TRIM_W := 10.0 # rad/s; stiff enough to win over the float points while it acts
const TRIM_ZETA := 0.7
const BANK_SPEEDBOAT_DEG := 8.0
const BANK_JETSKI_DEG := 24.0
const BANK_W := 7.0 # rad/s, how briskly the lean follows
const BANK_ZETA := 0.8


## Float points (local) at the four corners of the hull, a little inside the edges, pushed at
## about the middle of the hull's height. Pushing at the keel made the hull an upturned pendulum
## (its weight sits higher) and a banking jetski rolled over; depth is still read at the keel.
static func float_points(size_m: Vector3) -> PackedVector3Array:
	var hx := size_m.x * 0.38
	var hz := size_m.z * 0.38
	var hy := size_m.y * FLOAT_POINT_HEIGHT
	return PackedVector3Array([Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz)])


## Per-hull drive: push at rest (m/s^2) and top speed (m/s). Top speeds are the old ones
## (old thrust / old drag 1.4); the push is a real hull's, about 2-3 s to 12 m/s, where the old
## linear drag got there in under a second, too fast for the bow to rise.
static func drive_profile(model_id: String, craft_kind: String) -> Dictionary:
	if model_id == "boat_fishing_ship":
		return {"accel": 2.5, "top": 10.0}
	if craft_kind == "speedboat" and model_id == "":
		return {"accel": SPEEDBOAT_ACCEL, "top": SPEEDBOAT_TOP, "linear_to": 6.0, "reverse_top": SPEEDBOAT_REVERSE_TOP}
	if craft_kind == "jetski":
		return {"accel": 7.5, "top": 24.3}
	return {"accel": 6.5, "top": 20.0}


## Along-hull drag factor so drag equals the push at top speed.
static func fwd_drag_k(profile: Dictionary) -> float:
	var top := float(profile["top"])
	return maxf(0.0, (float(profile["accel"]) - DRAG_FWD_LINEAR * minf(top, float(profile.get("linear_to", INF)))) / (top * top))


## Water drag (local frame, per unit mass) for a local velocity: x sideways, z along the hull
## (grows with the square of speed, as water does). The small low-speed drag stops growing at
## linear_to, or at 100 mph it alone would eat the whole push.
static func drag_local(v_local: Vector3, fwd_k: float, linear_to := INF) -> Vector3:
	var low := clampf(v_local.z, -linear_to, linear_to) * DRAG_FWD_LINEAR
	return Vector3(-v_local.x * DRAG_SIDE, 0.0, -v_local.z * fwd_k * absf(v_local.z) - low)


## Share of the push left in reverse: fades out at the hull's top speed backwards. Full while the
## boat still moves forward, so pulling back always slows it.
static func reverse_share(profile: Dictionary, fwd_speed: float, throttle: float) -> float:
	if throttle >= 0.0 or not profile.has("reverse_top"):
		return 1.0
	return clampf(1.0 + fwd_speed / float(profile["reverse_top"]), 0.0, 1.0)


## How much the rudder works: 0 with no water flowing past it, 1 at RUDDER_FLOW_FULL.
## Throttle washes water over the rudder even from rest, a little.
static func rudder_flow(fwd_speed: float, throttle: float) -> float:
	var flow := clampf((absf(fwd_speed) + absf(throttle) * 1.5) / RUDDER_FLOW_FULL, 0.0, 1.0)
	return flow * minf(1.0, RUDDER_FULL_TO / maxf(absf(fwd_speed), 0.1))


## Bow lift share 0..1: rises getting up to speed, gone once the hull planes (about 14 m/s).
static func planing_hump(speed: float, throttle: float) -> float:
	if throttle <= 0.05:
		return 0.0
	return clampf(speed / 5.0, 0.0, 1.0) * clampf((14.0 - speed) / 7.0, 0.0, 1.0) * clampf(throttle, 0.0, 1.0)


## Target bank (radians, + leaning to the boat's left) for a rudder input and speed.
static func bank_target(steer: float, speed: float, jetski: bool) -> float:
	var max_deg := BANK_JETSKI_DEG if jetski else BANK_SPEEDBOAT_DEG
	return deg_to_rad(max_deg) * clampf(steer, -1.0, 1.0) * clampf(speed / 12.0, 0.0, 1.0)


## Torque that leans the hull to the bank angle, sized by the hull's own roll inertia so a
## light jetski and a heavy boat settle alike (about half a second, little overshoot).
static func bank_torque(b: Basis, angvel: Vector3, bank: float, mass: float, size_m: Vector3) -> Vector3:
	var inertia := mass * (size_m.x * size_m.x + size_m.y * size_m.y) / 12.0
	var want_up := (Vector3.UP + b.x * tan(bank)).normalized()
	var roll_err := b.y.cross(want_up).dot(b.z) # side lean only: the bow stays free to rise
	var roll_rate := angvel.dot(b.z)
	return b.z * (roll_err * BANK_W * BANK_W - roll_rate * 2.0 * BANK_ZETA * BANK_W) * inertia


## Pitch torque that raises the bow toward the planing trim (hump 0..1), sized by the hull's
## own pitch inertia. Acts only while getting up to speed; the float points level it after.
static func trim_torque(b: Basis, angvel: Vector3, hump: float, mass: float, size_m: Vector3) -> Vector3:
	if hump <= 0.0:
		return Vector3.ZERO
	var inertia := mass * (size_m.z * size_m.z + size_m.y * size_m.y) / 12.0
	var pitch := asin(clampf(b.z.y, -1.0, 1.0)) # + bow up (hull faces +Z)
	var want := deg_to_rad(BOW_TRIM_DEG) * hump
	var pitch_rate := angvel.dot(-b.x) # rotation about -X raises the bow
	return -b.x * ((want - pitch) * TRIM_W * TRIM_W - pitch_rate * 2.0 * TRIM_ZETA * TRIM_W) * inertia * hump


## The sea ends a few hundred metres past where a boat has any business, and at 100 mph it gets
## there in under a minute. A current that grows over the last EDGE_M holds boats off the end.
const EDGE_M := 240.0
const EDGE_PULL := 0.09 # 1/s^2 per metre into the band
const EDGE_DRAG := 0.5 # 1/s on speed still heading out


## Push back (m/s^2) for a boat at `rel` from the middle of a sea `half` wide, moving at `vel`.
static func edge_current(rel: Vector3, half: Vector3, vel: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for i in [0, 2]:
		var over := absf(rel[i]) - (half[i] - EDGE_M)
		if over > 0.0:
			var side := signf(rel[i])
			out[i] = -side * (over * EDGE_PULL + maxf(0.0, vel[i] * side) * EDGE_DRAG)
	return out


## Task 1.10 aground and hits.
const AGROUND_DRAG := 3.0 # 1/s at all four points on the bottom
const AGROUND_PROBE_M := 0.06 # the keel resting on the bottom, not just close to it
const HIT_MIN_DV := 5.0 # m/s lost faster than the water could take it that counts as a hit
const HIT_FREE_DECEL := 15.0 # m/s^2 the water and a grounding can take off without harm
const HIT_DAMAGE_PER_MPS := 30.0


## Share of the push the propeller still gives: none with the stern (where it is) on the bottom;
## forward is weak with the bow grounded, reverse still pulls it off.
static func aground_thrust(throttle: float, bow: int, stern: int) -> float:
	if stern >= 2:
		return 0.0
	if throttle > 0.0:
		return 1.0 - 0.85 * clampf(float(bow) / 2.0, 0.0, 1.0)
	return 1.0
