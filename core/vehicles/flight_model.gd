class_name FlightModel
extends RefCounted
## Plane flight (Milestone 1 Task 1.7): momentum, lift from speed, stall, per-aircraft profiles.
## Pad-friendly assists on top: wings level when the stick is let go, a stalled nose drops by
## itself and recovers, banking turns the plane.
##
## Frame: the plane faces +Z with +Y up. Nose up turns about -X; a positive bank tilts the top
## toward +X and turns the plane toward +X (as before, so the controls feel the same).
##
## How it moves, per unit mass:
## - speed along the path changes with thrust, drag (grows with speed squared) and gravity
##   along the path, so a climb costs speed and a dive gains it;
## - the path bends toward where the nose points, as fast as the wings can manage at this speed
##   ("lift"); below takeoff speed the wings carry less and gravity pulls the path down;
## - past the wing's stall angle, or well below takeoff speed, the wings stall: the path barely
##   follows the nose, the nose drops by itself, and the stall clears once there is speed again.

const G := 9.81
const ALIGN_RATE := 2.8 # 1/s at takeoff speed: how fast the path follows the nose
const ALIGN_SPEED_CAP := 4.0 # wings bend the path faster with speed, up to this many times
const INDUCED_DRAG := 0.14 # speed bleed factor proportional to sin(aoa)^2 in high-G turns
const STALL_WEATHERVANE := 1.4 # rad/s, a stalled nose swings toward where the plane is going
const STALL_SPEED_FRAC := 0.72 # of takeoff speed
const STALL_ALIGN_MULT := 0.15
const STALL_NOSE_DROP := 0.9 # rad/s
const STALL_PULL_MULT := 0.3 # how much nose-up the pilot still has while stalled
const UNSTALL_SPEED_FRAC := 0.9
const LEVEL_WINGS_RATE := 2.2 # 1/s on the bank angle
const INVERTED_LEVEL_CUTOFF_RAD := deg_to_rad(120.0)
const ROLL_RESPONSE := 6.0 # 1/s, how fast the roll rate follows the stick
const PITCH_RESPONSE := 7.0 # 1/s, smooth pitch feel without instant angular snapping
const YAW_RESPONSE := 6.0 # 1/s, smooth rudder yaw response
const BANK_TURN := 1.35 # rad/s of coordinated turn at full bank sine
const RUDDER_TURN := 0.65
const GROUND_STEER := 0.85
const GROUND_BRAKE_DECEL := 6.5 # m/s^2 wheel braking when L2/brake is held on the runway
const GROUND_ROTATE_FRAC := 0.85 # of takeoff speed before the nose can come up on the runway
const MAX_GROUND_PITCH := 0.22 # rad, about 12.5 deg
const STICK_DZ := 0.05

const PROFILES := {
	"airliner": {"takeoff_mps": 30.0, "max_mps": 92.0, "thrust": 3.6, "roll_rate": 0.95, "pitch_rate": 0.60,
		"stall_aoa_deg": 14.0, "aerobatic": false, "max_bank_deg": 60.0, "max_pitch_deg": 30.0},
	"prop_plane": {"takeoff_mps": 22.0, "max_mps": 72.0, "thrust": 3.2, "roll_rate": 1.55, "pitch_rate": 0.95,
		"stall_aoa_deg": 16.0, "aerobatic": false, "max_bank_deg": 75.0, "max_pitch_deg": 45.0},
	"f22_raptor": {"takeoff_mps": 28.0, "max_mps": 120.0, "thrust": 9.0, "roll_rate": 3.2, "pitch_rate": 1.6,
		"stall_aoa_deg": 24.0, "aerobatic": true, "max_bank_deg": 180.0, "max_pitch_deg": 90.0},
	"supermarine_spitfire": {"takeoff_mps": 22.0, "max_mps": 95.0, "thrust": 6.0, "roll_rate": 2.6, "pitch_rate": 1.4,
		"stall_aoa_deg": 18.0, "aerobatic": true, "max_bank_deg": 180.0, "max_pitch_deg": 90.0},
}


## The flight profile for an aircraft: takeoff_mps, max_mps, thrust (m/s^2 at full throttle),
## roll_rate and pitch_rate (rad/s), stall_aoa_deg, aerobatic, max_bank_deg, max_pitch_deg.
## Takeoff speeds are game values: every aircraft must leave the ground within 300 m (the
## airfield runway is 380 m).
static func profile(model_id: String) -> Dictionary:
	if PROFILES.has(model_id):
		return PROFILES[model_id]
	return PROFILES["airliner"] # the 787, the Global 6000 and anything unlisted


static func drag_k(prof: Dictionary) -> float:
	var top := float(prof["max_mps"])
	return float(prof["thrust"]) / (top * top)


## Nose pitch (rad, + up) of an orientation.
static func pitch_of(b: Basis) -> float:
	return asin(clampf(b.z.y, -1.0, 1.0))


## Bank (rad, + top toward +X) of an orientation; works upside down too (up to +-PI).
static func bank_of(b: Basis) -> float:
	var fwd := b.z
	var flat_right := Vector3.UP.cross(fwd) # +X side when level and facing +Z
	if flat_right.length_squared() < 0.0001:
		return 0.0 # pointing straight up or down: bank has no meaning
	flat_right = flat_right.normalized()
	var level_up := fwd.cross(flat_right).normalized()
	return atan2(b.y.dot(flat_right), b.y.dot(level_up))


## Angle (rad) between where the nose points and where the plane is going.
static func aoa_of(b: Basis, vel: Vector3) -> float:
	if vel.length_squared() < 1.0:
		return 0.0
	return b.z.angle_to(vel.normalized())


## One step of flight. stick: x = roll (+ toward +X), y = pitch (+ nose up), rudder: + toward +X.
## on_ground: the wheels are on the runway this step. braking: wheel brake held on the runway.
static func step(s: FlightState, stick: Vector2, rudder: float, throttle: float, prof: Dictionary, on_ground: bool, dt: float, braking: bool = false) -> void:
	var b := s.basis
	var v := s.velocity
	var speed := v.length()
	var takeoff := float(prof["takeoff_mps"])
	var lift_frac := clampf((speed / takeoff) * (speed / takeoff), 0.0, 1.0)
	var roll_in := stick.x if absf(stick.x) > STICK_DZ else 0.0
	var pitch_in := stick.y if absf(stick.y) > STICK_DZ else 0.0
	s.on_ground = on_ground

	if on_ground:
		_ground_step(s, roll_in, pitch_in, rudder, throttle, prof, dt, braking)
		return

	# Stall: past the stall angle, or well below takeoff speed.
	var aoa := aoa_of(b, v)
	var stall_aoa := deg_to_rad(float(prof["stall_aoa_deg"]))
	if not s.stalled and (aoa > stall_aoa or speed < takeoff * STALL_SPEED_FRAC):
		s.stalled = true
	elif s.stalled and speed > takeoff * UNSTALL_SPEED_FRAC and aoa < stall_aoa * 0.6:
		s.stalled = false
	s.aoa = aoa

	# Attitude: roll from the stick (or level the wings when it is let go), smooth pitch & rudder.
	var bank := bank_of(b)
	var authority := clampf(speed / takeoff, 0.25, 1.0)
	var aerobatic := bool(prof["aerobatic"])
	var roll_cmd := roll_in * float(prof["roll_rate"]) * authority
	if roll_in == 0.0 and pitch_in == 0.0 and (not aerobatic or absf(bank) < INVERTED_LEVEL_CUTOFF_RAD):
		# Stick let go: level the wings (not while pulling through a loop or flying inverted).
		roll_cmd = clampf(-bank * LEVEL_WINGS_RATE, -float(prof["roll_rate"]), float(prof["roll_rate"]))
	var max_bank := deg_to_rad(float(prof["max_bank_deg"]))
	if not aerobatic and signf(roll_cmd) == signf(bank):
		# Ease off as the bank stop nears, so the roll's own swing can't carry past it.
		roll_cmd = signf(roll_cmd) * minf(absf(roll_cmd), maxf(0.0, max_bank - absf(bank)) * 3.0)
	s.roll_rate = lerpf(s.roll_rate, roll_cmd, 1.0 - exp(-ROLL_RESPONSE * dt))
	var pitch_cmd := pitch_in * float(prof["pitch_rate"]) * authority
	if s.stalled:
		pitch_cmd = minf(pitch_cmd * STALL_PULL_MULT, pitch_cmd) - STALL_NOSE_DROP * clampf(pitch_of(b) + 0.35, 0.0, 1.0)
	var pitch_now := pitch_of(b)
	var max_pitch := deg_to_rad(float(prof["max_pitch_deg"]))
	if not aerobatic and absf(pitch_now) >= max_pitch and signf(pitch_cmd) == signf(pitch_now):
		pitch_cmd = 0.0
	s.pitch_rate = lerpf(s.pitch_rate, pitch_cmd, 1.0 - exp(-PITCH_RESPONSE * dt))
	if not aerobatic and absf(pitch_now) >= max_pitch and signf(s.pitch_rate) == signf(pitch_now):
		s.pitch_rate = 0.0
	var yaw_cmd := rudder * RUDDER_TURN * authority
	s.yaw_rate = lerpf(s.yaw_rate, yaw_cmd, 1.0 - exp(-YAW_RESPONSE * dt))
	# Body-axis turns: nose up about -X, bank about -Z (top toward +X).
	b = b.rotated(b.x.normalized(), -s.pitch_rate * dt)
	b = b.rotated(b.z.normalized(), -s.roll_rate * dt)
	if not aerobatic:
		var over := absf(bank_of(b)) - max_bank
		if over > 0.0:
			b = b.rotated(b.z.normalized(), signf(bank_of(b)) * over) # hard stop at the bank limit
			s.roll_rate = 0.0
	# Bank turns the plane (and the rudder yaws it), about world up while the nose is not near vertical.
	var turn := (sin(bank) * BANK_TURN * lift_frac * (STALL_ALIGN_MULT if s.stalled else 1.0)) * clampf(cos(pitch_now) * 1.4, 0.0, 1.0)
	b = b.rotated(Vector3.UP, turn * dt)
	b = b.rotated(b.y.normalized(), s.yaw_rate * dt)
	if s.stalled and speed > 1.0:
		# A stalled plane noses over toward where it is going, which is what clears the stall.
		var to_vel := b.z.cross(v / speed)
		if to_vel.length_squared() > 0.000001:
			var ang := minf(b.z.angle_to(v / speed), STALL_WEATHERVANE * dt)
			b = b.rotated(to_vel.normalized(), ang)
	b = b.orthonormalized()

	# Speed along the path: thrust, parasitic + induced drag, and gravity along the path.
	var dir := v / speed if speed > 0.5 else b.z
	var sin_aoa := sin(minf(aoa, PI * 0.5))
	var induced := INDUCED_DRAG * sin_aoa * sin_aoa * speed * lift_frac
	var accel := float(prof["thrust"]) * throttle - drag_k(prof) * speed * speed - induced - G * dir.y
	speed = maxf(0.0, speed + accel * dt)
	# Lift: rotate velocity direction toward the nose (energy-preserving arc instead of chord lerp).
	var align := ALIGN_RATE * lift_frac * clampf(speed / takeoff, 1.0, ALIGN_SPEED_CAP) * (STALL_ALIGN_MULT if s.stalled else 1.0)
	var align_t := 1.0 - exp(-align * dt)
	var new_dir := dir.slerp(b.z, align_t) if dir.dot(b.z) > -0.99 else dir.lerp(b.z, align_t).normalized()
	v = new_dir * speed
	v += Vector3.DOWN * G * (1.0 - lift_frac * (STALL_ALIGN_MULT if s.stalled else 1.0)) * dt
	s.basis = b
	s.velocity = v


static func _ground_step(s: FlightState, roll_in: float, pitch_in: float, rudder: float, throttle: float, prof: Dictionary, dt: float, braking: bool = false) -> void:
	var b := s.basis
	var takeoff := float(prof["takeoff_mps"])
	var fwd_flat := Vector3(b.z.x, 0.0, b.z.z)
	if fwd_flat.length_squared() < 0.0001:
		fwd_flat = Vector3.FORWARD
	fwd_flat = fwd_flat.normalized()
	var speed := maxf(0.0, s.velocity.dot(fwd_flat))
	var ground_drag := GROUND_BRAKE_DECEL if (braking and throttle < 0.05) else (1.5 if throttle < 0.05 else 0.4)
	var accel := float(prof["thrust"]) * throttle - drag_k(prof) * speed * speed - ground_drag
	speed = maxf(0.0, speed + accel * dt)
	# Nosewheel steering scales with taxi speed so a parked plane does not pivot in place.
	var steer_scale := clampf(speed / 3.0, 0.0, 1.0) if speed > 0.2 else 0.0
	var yaw := atan2(fwd_flat.x, fwd_flat.z) + (roll_in * GROUND_STEER + rudder * GROUND_STEER) * steer_scale * dt
	# The nose comes up on the runway only near takeoff speed; otherwise it settles level.
	var pitch := pitch_of(b)
	if speed >= takeoff * GROUND_ROTATE_FRAC and pitch_in > 0.0:
		pitch = minf(MAX_GROUND_PITCH, pitch + pitch_in * float(prof["pitch_rate"]) * dt)
	else:
		pitch = move_toward(pitch, 0.0, 0.6 * dt)
	s.roll_rate = 0.0
	s.pitch_rate = 0.0
	s.yaw_rate = 0.0
	s.stalled = false
	s.aoa = 0.0
	s.basis = Basis.from_euler(Vector3(-pitch, yaw, 0.0))
	s.velocity = Vector3(sin(yaw), 0.0, cos(yaw)) * speed
	# Lift off once the wings carry the weight with the nose up.
	if speed >= takeoff and pitch > 0.05:
		s.velocity = s.basis.z * speed
