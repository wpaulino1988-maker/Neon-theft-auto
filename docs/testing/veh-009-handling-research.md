# VEH-009 · Godot / GEVP Handling Research & Source Comparison

**Date:** 27 December 2026
**Branch / Base:** `codex/lead-checkpoint-20261227` (`40d8cbd`)
**Scope:** Report only. No gameplay or handling files modified (`POLISH-002` remains held).

## Sources Reviewed

- `addons/gevp/scripts/vehicle.gd`
- `addons/gevp/scripts/wheel.gd`
- `core/vehicles/car_vehicle.gd`
- `core/vehicles/car_spec_and_mod_helper.gd`
- External Godot 4 / GEVP raycast vehicle physics guidance (slip curves, understeer, suspension/ARB balance, tick rate)

## 1. Why cars plow / feel "like ice" at ~140 km/h (`~39 m/s`)

- **Lateral grip is scaled 56–71% below GEVP defaults:** `CLASS_LATERAL_GRIP` (`core/vehicles/car_spec_and_mod_helper.gd:85-87`) scales lateral friction to `0.44` (sports), `0.35` (muscle), `0.33` (heavy), `0.32` (sedan), and `0.29` (pickup) while leaving longitudinal grip unchanged. Against base `Road = 3.2`, effective lateral `cof` drops to `~1.41` (sports) and `~1.02` (sedan), and lower in wet weather (`WET_TRACTION_SCALE = 0.70`).
- **Steering authority is actively throttled at speed and slip:**
  - `steering_speed_decay = 0.12` (`core/vehicles/car_vehicle.gd:165`) divides steering speed by `maxf(speed * 0.12, 1.0)` (`addons/gevp/scripts/vehicle.gd:658-659`). At 140 km/h (`~39 m/s`), steering rate drops to **~21%** of low-speed speed.
  - `steering_slip_assist = 0.15` (`addons/gevp/scripts/vehicle.gd:33, 667-686`) **blocks further turn-in and unwinds the wheel toward `0`** whenever `absf(steering_slip) > 0.15`.
  - `countersteer_assist = 0.72` (`core/vehicles/car_vehicle.gd:166`, `addons/gevp/scripts/vehicle.gd:691`) pulls steering toward `local_velocity.x` whenever the car slips sideways.
  - `steering_exponent = 1.5` (`addons/gevp/scripts/vehicle.gd:37, 688`) softens stick response near center.

## 2. Why cars feel alike

- `REAL_SPECS` (`core/vehicles/car_spec_and_mod_helper.gd:11-29`) differentiates mass, top speed, torque calibration, and front weight distribution; `CAR_CLASSES` changes only lateral grip and brake force across 5 coarse buckets.
- Every car shares the same defaults in `_configure_gevp_defaults()` (`core/vehicles/car_vehicle.gd:147-187`):
  - **Drivetrain:** `front_torque_split = 0.38` (38% AWD bias for every car unless `welded_diff` is fitted).
  - **Suspension:** `0.18 m` travel front & rear, `0.68 / 0.70` damping ratio, `0.34 / 0.36` ARB ratio, `center_of_gravity_height_offset = -0.26 - 0.15` (`-0.41 m`).
  - **Steering & Stability:** `36°` max steer, `6.2` steering speed, `13.5` countersteer speed, `enable_stability = true`, `stability_yaw_strength = 5.0` × `stability_yaw_ground_multiplier = 2.0`.

## 3. Why burnouts rotate poorly

- `process_stability()` (`addons/gevp/scripts/vehicle.gd:950-975`) applies opposing yaw torque on the ground whenever `signf(angular_velocity.y) == signf(plane_xz.x)`.
- `traction_control_max_slip = 10.0` (`core/vehicles/car_vehicle.gd:182`) caps rear wheelspin slip while `front_torque_split = 0.38` pulls the nose straight forward.

## 4. Body roll, suspension, and wheel geometry

- **Cosmetic-only body roll:** `_update_body_lean()` (`core/vehicles/car_vehicle.gd:778-790`) tilts only `_visual.transform.basis` using smoothed lateral G, so visual roll is decoupled from actual physics weight transfer.
- **Raycast wheel geometry:** `WHEEL_RAY_ORIGIN_LIFT = 0.15` (`core/vehicles/car_vehicle.gd:12`) raises ray origins and extends ray targets by `0.15 + spring_length + tire_radius` (`addons/gevp/scripts/wheel.gd:95`). Ackermann (`0.15`) and `0.01 rad` toe-in are applied on both axles (`wheel.gd:104`).
- **Godot / GEVP comparison:** Standard raycast-vehicle guidance recommends balanced slip limits so front tires do not lose turn-in suddenly, lower/optional `stability_yaw_strength` and `steering_slip_assist` for driftable cars, distinct drivetrain splits (RWD/FWD/AWD) and front/rear ARB bias for car identity, and higher physics tick rates (e.g., 120 Hz) if raycast suspension jitters over bumps or at high speed.

## Recommended checks when `POLISH-002` is released

1. Measure actual wheel slip, steering angle, and contact load at ~140 km/h on matched runs before changing values.
2. Assign matching `front_torque_split` (RWD/FWD/AWD), per-class ARB/spring bias, and lower `steering_slip_assist` / `stability_yaw_strength`.
3. Re-evaluate `CLASS_LATERAL_GRIP` so dry asphalt retains progressive grip rather than losing >50% lateral friction.
