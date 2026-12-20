class_name VehicleHandlingConfig
extends Resource
## Data-driven vehicle handling profile and runtime upgrade multipliers.

@export_group("Power & Speed")
@export var max_speed_mps: float = 46.0
@export var engine_accel_force: float = 4400.0
@export var brake_force: float = 14.0

@export_group("Steering")
@export var steer_angle_low_speed: float = 0.44
@export var steer_angle_high_speed: float = 0.12
@export var steer_speed_curve_mps: float = 45.0

@export_group("Grip & Drift")
@export var base_lateral_grip: float = 3.2
@export_range(0.0, 0.6, 0.01) var wet_grip_penalty: float = 0.32
@export_range(0.1, 1.0, 0.01) var handbrake_rear_grip_mult: float = 0.45
@export_range(0.0, 1.0, 0.01) var drift_countersteer_assist: float = 0.25

@export_group("Runtime Modifiers")
@export var speed_mult: float = 1.0
@export var accel_mult: float = 1.0
@export var wet_penalty_mult: float = 1.0
@export var nitro_unlocked: bool = false

func get_effective_max_speed() -> float:
	return max_speed_mps * speed_mult

func get_effective_accel_force() -> float:
	return engine_accel_force * accel_mult

func get_steer_limit(speed_mps: float) -> float:
	var t := clampf(speed_mps / maxf(steer_speed_curve_mps, 1.0), 0.0, 1.0)
	var eased := t * t * (3.0 - 2.0 * t)
	return lerpf(steer_angle_low_speed, steer_angle_high_speed, eased)

func get_wet_grip_scale(wetness: float) -> float:
	var w := clampf(wetness, 0.0, 1.0)
	return clampf(1.0 - (w * wet_grip_penalty * wet_penalty_mult), 0.25, 1.0)

func get_wet_brake_scale(wetness: float) -> float:
	var w := clampf(wetness, 0.0, 1.0)
	if w <= 0.6:
		return 1.0
	var wet_t := (w - 0.6) / 0.4
	return lerpf(1.0, 0.87, wet_t)
