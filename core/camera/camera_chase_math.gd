class_name CameraChaseMath
extends RefCounted
## Pure chase-camera math, speed FOV curves, reverse look-back, damped yaw-follow
## spring, far-clip presets, and cabin-muffle rules extracted from CameraRig.

const FAR_LOW := 800.0
const FAR_MEDIUM := 1400.0
const FAR_HIGH := 2400.0
const ORBIT_AUTO_FOLLOW_DELAY := 1.2
const DEFAULT_VEHICLE_PITCH := -0.22
## Chase camera weight (Milestone 1 Task 1.5), used as CameraRig's defaults.
const CHASE_YAW_STIFFNESS := 64.0 # settles a 90 deg swing in about half a second (was 6.0: 59% left at 0.6 s)
const MAX_SPEED_FOV_BOOST := 8.0 # was 14.0, which stretched the screen edges at speed


static func compute_far_clip(quality: String) -> float:
	match quality:
		"low":
			return FAR_LOW
		"high", "ultra_high":
			return FAR_HIGH
		_:
			return FAR_MEDIUM


static func should_muffle_cabin(first_person: bool, is_vehicle: bool,
		has_open_seat: bool, is_open_watercraft: bool) -> bool:
	if not first_person or not is_vehicle:
		return false
	return not (has_open_seat or is_open_watercraft)


static func compute_chase_offset_and_arm(veh_fwd: Vector3, horiz_vel: Vector3,
		horiz_speed_mps: float, fwd_speed: float, reverse_timer: float,
		reverse_lookback_delay: float, reverse_lookback_offset: float,
		look_ahead_distance: float, look_ahead_speed_mps: float,
		fov_max_speed_mps: float) -> Dictionary:
	if reverse_timer > reverse_lookback_delay:
		var flat_back := Vector3(-veh_fwd.x, 0.0, -veh_fwd.z)
		var back_dir := flat_back.normalized() if flat_back.length_squared() > 0.0001 else Vector3.BACK
		return {
			"look_ahead": back_dir * reverse_lookback_offset,
			"arm_bonus": 0.8,
		}
	if horiz_speed_mps > 2.0 and fwd_speed > 0.5:
		var speed_t := clampf(horiz_speed_mps / maxf(look_ahead_speed_mps, 1.0), 0.0, 1.0)
		var vel_dir := horiz_vel.normalized() if horiz_vel.length_squared() > 0.0001 else Vector3.ZERO
		return {
			"look_ahead": vel_dir * (speed_t * look_ahead_distance),
			"arm_bonus": clampf(horiz_speed_mps / maxf(fov_max_speed_mps, 1.0), 0.0, 1.0) * 1.15,
		}
	return {
		"look_ahead": Vector3.ZERO,
		"arm_bonus": 0.0,
	}


static func step_yaw_follow(yaw: float, yaw_vel: float, pitch: float,
		veh_fwd: Vector3, horiz_vel: Vector3, horiz_speed_mps: float, fwd_speed: float,
		orbit_idle_timer: float, stiffness: float, dt: float, yaw_offset := 0.0) -> Dictionary:
	if orbit_idle_timer > ORBIT_AUTO_FOLLOW_DELAY and fwd_speed > 2.0:
		var follow_dir := veh_fwd
		if horiz_speed_mps > 4.0 and horiz_vel.length_squared() > 0.0001:
			var vel_blend := clampf((horiz_speed_mps - 4.0) / 28.0, 0.0, 1.0) * 0.55
			follow_dir = veh_fwd.lerp(horiz_vel.normalized(), vel_blend).normalized()
		var follow_yaw := atan2(-follow_dir.x, -follow_dir.z) + yaw_offset
		var yaw_err := wrapf(follow_yaw - yaw, -PI, PI)
		var damping := 2.0 * sqrt(maxf(stiffness, 0.5)) * 1.15
		var next_vel := yaw_vel + (yaw_err * stiffness - yaw_vel * damping) * dt
		var next_yaw := wrapf(yaw + next_vel * dt, -PI, PI)
		var next_pitch := lerpf(pitch, DEFAULT_VEHICLE_PITCH, 1.0 - exp(-3.2 * dt))
		return {"yaw": next_yaw, "yaw_vel": next_vel, "pitch": next_pitch}
	return {
		"yaw": yaw,
		"yaw_vel": lerpf(yaw_vel, 0.0, 1.0 - exp(-10.0 * dt)),
		"pitch": pitch,
	}


static func compute_target_fov(base_fov: float, speed_mps: float,
		fov_max_speed_mps: float, max_speed_fov_boost: float,
		aim_fov_override: float) -> Dictionary:
	if aim_fov_override > 1.0:
		return {"fov": aim_fov_override, "rate": 16.0}
	var fov_t := clampf(speed_mps / maxf(fov_max_speed_mps, 1.0), 0.0, 1.0)
	var speed_fov := lerpf(fov_t, fov_t * fov_t, 0.35) * max_speed_fov_boost
	return {"fov": base_fov + speed_fov, "rate": 5.5}
