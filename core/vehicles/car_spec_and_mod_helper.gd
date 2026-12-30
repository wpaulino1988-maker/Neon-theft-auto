class_name CarSpecAndModHelper
extends RefCounted
## Real-world catalog physics specs, calibration tables, top-speed governor math,
## and Speed Shop mod-state serialization/application extracted from CarVehicle.

## Real-world figures per catalog car (Will, 2026-12-20: "vehicle speed must match real life").
## [top speed km/h, 0-target seconds, target km/h, curb mass kg, peak torque Nm, front weight share]
## Top speed sets max_speed_mps and the final drive (top gear reaches it near the red line);
## mass and torque come from the real car, then TORQUE_CAL scales torque so the game car
## hits the real 0-target time on the runway (tests/demo/handling.gd measures it).
# Both pickups share the 2.5L Canyon 4x4 road-test targets (99 mph, 0–60 in 9.2 s).
const UTILITY_LIMIT_KMH := 99.0 * 1.609344
const PICKUP_SPEC := [UTILITY_LIMIT_KMH, 9.2, 96.56064, 1950.0, 260.0, 0.55]
const REAL_SPECS := {
	"audi_r8_v10": [324.0, 3.5, 100.0, 1595.0, 560.0, 0.42],
	"bmw_e34": [235.0, 7.6, 100.0, 1500.0, 305.0, 0.52],
	"bmw_e36_m3": [250.0, 5.5, 100.0, 1460.0, 350.0, 0.51],
	"bmw_m3_e30": [235.0, 6.7, 100.0, 1200.0, 240.0, 0.50],
	"gmc_motorhome": [145.0, 18.0, 100.0, 5400.0, 515.0, 0.45],
	"lamborghini_countach": [355.0, 2.8, 100.0, 1595.0, 720.0, 0.43],
	"mclaren_f1_1993": [386.0, 3.2, 100.0, 1140.0, 651.0, 0.42],
	"mercedes_maybach_2022": [250.0, 4.8, 100.0, 2300.0, 700.0, 0.52],
	"oldsmobile_cutlass_71": [185.0, 9.0, 100.0, 1600.0, 461.0, 0.55],
	"police_crown_vic": [208.0, 8.5, 100.0, 1880.0, 389.0, 0.55],
	"porsche_911_930": [250.0, 5.5, 100.0, 1140.0, 343.0, 0.38],
	"porsche_911_carrera_4s": [306.0, 3.6, 100.0, 1565.0, 530.0, 0.38],
	"tesla_model_3": [225.0, 5.6, 100.0, 1730.0, 450.0, 0.48],
	"town_bus": [100.0, 11.0, 50.0, 11500.0, 1600.0, 0.35],
	"toyota_ae86": [195.0, 8.5, 100.0, 940.0, 149.0, 0.53],
	"toyota_celica": [245.0, 5.9, 100.0, 1380.0, 304.0, 0.60],
	"toyota_hilux": PICKUP_SPEC,
	"passenger_pickup": PICKUP_SPEC,
}

## Air drag scale for cars whose real top speed is past what their real power reaches
## against GEVP's shared drag and rolling resistance (that rolling resistance grows with
## speed squared and is several times a real tyre's above 300 km/h). The McLaren F1 stalled
## at 301 of 386 km/h at full power (2026-12-20). Only drag changes, so 0-100 stays the same.
const DRAG_CAL := {
	"mclaren_f1_1993": 0.47,
}

## Measured torque scale per model so the game car matches its real 0-target time
## (from tools: demo_audit -Stage Handling with HANDLING_CALIBRATE=1). 1.0 = not yet measured.
const TORQUE_CAL := {
	"audi_r8_v10": 1.048, # 0-100 3.50 s (real 3.5)
	"bmw_e34": 0.928, # 0-100 7.72 s (real 7.6)
	"bmw_e36_m3": 1.036, # 0-100 5.48 s (real 5.5)
	"bmw_m3_e30": 1.122, # 0-100 6.78 s (real 6.7)
	"gmc_motorhome": 0.750, # 0-100 17.83 s (real 18.0)
	"lamborghini_countach": 1.036, # 0-100 2.82 s (real 2.8)
	"mclaren_f1_1993": 0.830, # 0-100 3.15 s (real 3.2)
	"mercedes_maybach_2022": 0.813, # 0-100 4.87 s (real 4.8)
	"oldsmobile_cutlass_71": 0.553, # 0-100 9.27 s (real 9.0)
	"police_crown_vic": 0.767, # 0-100 8.37 s (real 8.5)
	"porsche_911_930": 0.891, # 0-100 5.62 s (real 5.5)
	"porsche_911_carrera_4s": 1.065, # 0-100 3.58 s (real 3.6)
	"tesla_model_3": 0.902, # 0-100 5.50 s (real 5.6)
	"town_bus": 0.392, # 0-50 10.87 s (real 11.0)
	"toyota_ae86": 1.331, # 0-100 8.67 s (real 8.5)
	"toyota_celica": 1.127, # 0-100 5.77 s (real 5.9)
	"toyota_hilux": 1.09,
	"passenger_pickup": 1.095,
}

const EXOTIC_IDS := [
	"audi_r8_v10", "lamborghini_countach",
	"mclaren_f1_1993", "porsche_911_carrera_4s", "porsche_911_930"
]

## Provisional class defaults for newly imported ART-002 cars. These are not real-world specs.
const PROVISIONAL_EXOTIC_IDS := ["ferrari_f40", "mclaren_elva", "ghs_sports_car"]
## Share stock handling without inheriting badges, parts or visuals.
const HANDLING_DONORS := {
	"pocket_mustard": "passenger_hatchback",
	"four_sight": "bmw_e36_m3",
	"reheat_88": "bmw_m3_e30",
	"fender_blender": "toyota_ae86",
	"rattle_cage": "passenger_pickup",
	"lime_and_punishment": "toyota_hilux",
}

const FRONT_DRIVE_IDS := ["pocket_mustard", "passenger_compact", "passenger_hatchback", "passenger_sedan", "passenger_wagon"]

## Stock street tune (governor km/h, torque factor). Keep reference specs
## and gearing intact. Upgrades still apply once on top of the stock tune.
const STREET_TUNE := {
	"lamborghini_countach": Vector2(275, 0.78),
	"mclaren_f1_1993": Vector2(295, 0.86),
	"audi_r8_v10": Vector2(270, 0.93),
	"porsche_911_carrera_4s": Vector2(265, 0.95),
}

const WET_BRAKE_SCALE := 0.68
const WET_TRACTION_SCALE := 0.70
const GOVERNOR_FADE_START := 0.985
const GOVERNOR_FADE_END := 1.02


## Handling classes (Milestone 1 Task 1.1). Each class scales the tyres' sideways grip so a
## car corners like its kind: sports ~1.0 g, sedan ~0.8, muscle ~0.85, pickup ~0.7, heavy
## ~0.55 (checked in tests/demo/handling.gd). Grip along the tyre (launch and braking)
## is kept as it was, so the real 0-100 times and brake balance stay calibrated.
const CAR_CLASSES := {
	"audi_r8_v10": "sports", "lamborghini_countach": "sports", "mclaren_f1_1993": "sports",
	"porsche_911_930": "sports", "porsche_911_carrera_4s": "sports", "bmw_e36_m3": "sports",
	"bmw_m3_e30": "sports",
	"bmw_e34": "sedan", "mercedes_maybach_2022": "sedan", "police_crown_vic": "sedan",
	"tesla_model_3": "sedan", "toyota_celica": "sedan", "toyota_ae86": "sedan",
	"oldsmobile_cutlass_71": "muscle",
	"toyota_hilux": "pickup",
	"town_bus": "heavy", "gmc_motorhome": "heavy",
}
const CLASS_LATERAL_GRIP := {
	"sports": 0.47, "sedan": 0.36, "muscle": 0.39, "pickup": 0.33, "heavy": 0.36,
}

## Physical suspension tuning per class. x raises the center of gravity in meters;
## y reduces both anti-roll ratios together to preserve the front/rear balance.
const CLASS_SUSPENSION := {
	"sports": Vector2(0.01, 0.005),
	"sedan": Vector2(0.06, 0.025),
	"muscle": Vector2(0.08, 0.030),
	"pickup": Vector2(0.11, 0.035),
	"heavy": Vector2(0.12, 0.035),
}


## Multiplier on brake force per class, so street cars stop like their kind: sports ~1.1 g,
## sedan ~0.95, muscle ~0.9, pickup ~0.85, heavy ~0.6 (tests/demo/handling.gd).
const CLASS_BRAKE := {
	"sports": 1.0, "sedan": 0.86, "muscle": 0.81, "pickup": 0.75, "heavy": 0.61,
}


## Drift package (Part 2b, Will 2026-12-21; part ideas from drifthq.com). Sports cars plus
## the classic rear-drive drift cars. Each part is removable at the shop.
const DRIFT_PARTS := {
	"drift_tyres": {"name": "Drift Tyres", "price": 900, "desc": "Less grip, but a slide holds instead of spinning"},
	"angle_kit": {"name": "Steering Angle Kit", "price": 1400, "desc": "More lock and quicker countersteer"},
	"hydro_handbrake": {"name": "Hydraulic Handbrake", "price": 700, "desc": "Instant rear lock to start a slide"},
	"welded_diff": {"name": "Welded Diff", "price": 500, "desc": "Rear wheels locked together, all power to the rear"},
	"drift_coilovers": {"name": "Drift Coilovers", "price": 1800, "desc": "Stiffer and lower, half the body lean"},
}
const DRIFT_EXTRA_IDS := ["toyota_ae86", "bmw_m3_e30", "bmw_e36_m3"]


static func drift_eligible(id: String) -> bool:
	return id in DRIFT_EXTRA_IDS or (CAR_CLASSES.has(id) and str(CAR_CLASSES[id]) == "sports")


## What the fitted drift parts change. parts: part id -> true.
static func compute_drift(parts: Dictionary) -> Dictionary:
	var n := 0
	for pid: String in parts:
		if parts[pid] == true and DRIFT_PARTS.has(pid):
			n += 1
	return {
		"lat_mult": 0.80 if parts.get("drift_tyres", false) == true else 1.0,
		# Drift tyres take more grip off the rear than the front so the tail steps out and
		# the front can still steer it (average about the 0.80 above).
		"rear_mult": 0.85 if parts.get("drift_tyres", false) == true else 1.0,
		"front_mult": 1.15 if parts.get("drift_tyres", false) == true else 1.0,
		"slide_assist": 0.35 if parts.get("drift_tyres", false) == true else -1.0,
		"steer_mult": 1.35 if parts.get("angle_kit", false) == true else 1.0,
		"countersteer_mult": 1.3 if parts.get("angle_kit", false) == true else 1.0,
		"handbrake_mult": 1.6 if parts.get("hydro_handbrake", false) == true else 1.0,
		"rwd": parts.get("welded_diff", false) == true,
		"lean_mult": 0.5 if parts.get("drift_coilovers", false) == true else 1.0,
		"stability_mult": maxf(0.1, 1.0 - 0.25 * float(n)),
	}


## Applies the car's drift_parts on top of its stock setup (captured the first time).
static func apply_drift(car: CarVehicle) -> void:
	if car._drift_stock.is_empty():
		car._drift_stock = {"max_steer": car.max_steer, "countersteer_assist": car.countersteer_assist,
			"countersteer_speed": car.countersteer_speed, "stability": car.stability_yaw_strength,
			"split": car.front_torque_split, "rear_lock": car.rear_locking_differential_engage_torque}
	var st := car._drift_stock
	var d := compute_drift(car.drift_parts)
	car._drift = d
	car.max_steer = float(st["max_steer"]) * float(d["steer_mult"])
	car.countersteer_assist = float(st["countersteer_assist"]) * float(d["countersteer_mult"])
	car.countersteer_speed = float(st["countersteer_speed"]) * float(d["countersteer_mult"])
	car.stability_yaw_strength = float(st["stability"]) * float(d["stability_mult"])
	car.front_torque_split = 0.0 if d["rwd"] == true else float(st["split"])
	car.rear_locking_differential_engage_torque = 0.0 if d["rwd"] == true else float(st["rear_lock"])
	if car.rear_axle != null:
		car.rear_axle.differential_lock_torque = car.rear_locking_differential_engage_torque
	if car.handling_config != null:
		car.handling_config.set("steer_angle_low_speed", car.max_steer)
		car.handling_config.set("steer_angle_high_speed", car.max_steer * 0.24)
	car._class_grip = -1.0 # re-read class grip with the tyre multiplier on the next wetness poll
	car._wetness_accum = 999.0
	if car.is_ready:
		car.calculate_brake_force()


## Handling class of a car. Cars outside the table fall back by catalog category and style.
static func class_of(id: String, cat: String = "car", car_style: String = "") -> String:
	id = str(HANDLING_DONORS.get(id, id))
	if id in PROVISIONAL_EXOTIC_IDS or id == "passenger_sport":
		return "sports"
	if CAR_CLASSES.has(id):
		return str(CAR_CLASSES[id])
	if cat == "bus":
		return "heavy"
	if cat == "truck" or car_style == "suv":
		return "pickup"
	if id in EXOTIC_IDS or car_style in ["hyper", "f1"]:
		return "sports"
	return "sedan"


## Extra body lean shown on the car body, degrees per g of sideways force, per class. The
## physics chassis already leans about 1 deg/g; this brings the total to roughly sports 2,
## sedan 4, muscle 5, pickup and heavy 6 deg/g. Visual only: grip and stability are untouched.
const CLASS_BODY_LEAN_DEG_PER_G := {
	"sports": 1.2, "sedan": 3.2, "muscle": 4.0, "pickup": 5.0, "heavy": 4.5,
}
const BODY_LEAN_MAX_DEG := 7.0


## Body lean in radians for a sideways acceleration (in g, signed) and a handling class.
static func body_lean_rad(lat_g: float, cls: String) -> float:
	var deg := lat_g * float(CLASS_BODY_LEAN_DEG_PER_G.get(cls, 0.0))
	return deg_to_rad(clampf(deg, -BODY_LEAN_MAX_DEG, BODY_LEAN_MAX_DEG))


## Multiplier on brake force for a handling class (1.0 for an unknown class).
static func class_brake(cls: String) -> float:
	return float(CLASS_BRAKE.get(cls, 1.0))


## Multiplier on the tyres' sideways grip for a handling class (1.0 for an unknown class).
static func class_lateral_grip(cls: String) -> float:
	return float(CLASS_LATERAL_GRIP.get(cls, 1.0))


## The real 0-target figure for this car, or {} if it has none: {top_kmh, seconds, kmh}.
static func real_accel_target(id: String) -> Dictionary:
	if not REAL_SPECS.has(id):
		return {}
	var spec: Array = REAL_SPECS[id]
	return {"top_kmh": float(spec[0]), "seconds": float(spec[1]), "kmh": float(spec[2])}


static func compute_catalog_physics(cat: String, car_style: String, id: String, size_z: float) -> Dictionary:
	id = str(HANDLING_DONORS.get(id, id))
	if cat == "bus" or (cat == "truck" and size_z > 6.0):
		return {
			"vehicle_mass": 3800.0,
			"max_torque": 960.0,
			"motor_moment": 0.55,
			"front_torque_split": 0.0 if id == "gmc_motorhome" else 0.30,
			"engine_power": 9200.0,
			"max_speed_mps": 34.0,
			"max_steer": 0.34,
		}
	if cat == "truck" or car_style == "suv":
		return {
			"vehicle_mass": 1950.0,
			"max_torque": 620.0,
			"motor_moment": 0.50,
			"front_torque_split": 0.45,
			"engine_power": 5200.0,
			"max_speed_mps": 43.0,
			"max_steer": -1.0,
		}
	if id in EXOTIC_IDS or id in PROVISIONAL_EXOTIC_IDS:
		return {
			"vehicle_mass": 1320.0,
			# Imports without model-specific gearing launched to 100 km/h in 2.4 s.
			"max_torque": 490.0 if id in PROVISIONAL_EXOTIC_IDS else 760.0,
			"motor_moment": 0.45,
			"front_torque_split": 0.42,
			"engine_power": 6400.0,
			"max_speed_mps": 62.0,
			"max_steer": -1.0,
		}
	var torque := 520.0
	var limit_mps := 46.0
	match id:
		"passenger_compact", "passenger_sedan", "passenger_wagon":
			torque = 230.0
			limit_mps = (100.0 if id == "passenger_compact" else 105.0) / 3.6
		"passenger_hatchback":
			torque = 210.0
			limit_mps = 108.0 / 3.6
		"passenger_suv":
			# Preserve the Bluff chassis. Match the Wrangler Unlimited 0–60 time.
			torque = 195.0
			limit_mps = UTILITY_LIMIT_KMH / 3.6
	return {
		"vehicle_mass": 1420.0,
		"max_torque": torque,
		"motor_moment": 0.45,
		"front_torque_split": 1.0 if id in FRONT_DRIVE_IDS else 0.38,
		"engine_power": 4100.0,
		"max_speed_mps": limit_mps,
		"max_steer": -1.0,
	}


static func compute_real_spec_tuning(id: String, rear_tire_radius: float, top_gear_ratio: float,
		max_rpm: float, current_final_drive: float) -> Dictionary:
	id = str(HANDLING_DONORS.get(id, id))
	if not REAL_SPECS.has(id):
		return {}
	var spec: Array = REAL_SPECS[id]
	var top_mps: float = float(spec[0]) / 3.6
	var front_weight: float = float(spec[5])
	var out: Dictionary = {
		"max_speed_mps": top_mps,
		"vehicle_mass": float(spec[3]),
		"max_torque": float(spec[4]) * float(TORQUE_CAL.get(id, 1.0)),
		"front_weight_distribution": front_weight,
		"coefficient_of_drag": 0.3 * float(DRAG_CAL.get(id, 1.0)),
		"clutch_out_rpm": 2800.0,
		"override_brake_bias": false,
		"front_brake_bias": 0.0,
		"handbrake_bias_comp": 1.0,
	}
	if front_weight < 0.45:
		var gevp_front: float = 0.6 * front_weight / (0.6 * front_weight + 0.4 * (1.0 - front_weight))
		var bias: float = front_weight + 0.2
		out["override_brake_bias"] = true
		out["front_brake_bias"] = bias
		out["handbrake_bias_comp"] = (1.0 - gevp_front) / (1.0 - bias)
	var radius: float = maxf(0.22, rear_tire_radius)
	var ratio: float = top_gear_ratio if top_gear_ratio > 0.0 else 0.84
	var needed: float = (max_rpm * 0.94 / 60.0) * TAU * radius / (ratio * top_mps * 1.04)
	out["final_drive"] = minf(current_final_drive, needed)
	return out


static func compute_perf_stats(base_power: float, base_max_speed: float, base_torque: float,
		max_clutch_torque_ratio: float, base_lat_grip: float, cfg_accel: float, cfg_speed: float,
		stages: Dictionary) -> Dictionary:
	var eng_s: int = clampi(int(stages.get("engine", 0)), 0, 3)
	var ecu_s: int = clampi(int(stages.get("ecu", 0)), 0, 3)
	var hnd_s: int = clampi(int(stages.get("handling", 0)), 0, 3)
	var brk_s: int = clampi(int(stages.get("brakes", 0)), 0, 3)
	var arm_s: int = clampi(int(stages.get("armor", 0)), 0, 3)
	var torque: float = base_torque * (1.0 + 0.12 * float(eng_s) + 0.04 * float(ecu_s)) * cfg_accel
	return {
		"engine_power": base_power * (1.0 + 0.10 * float(eng_s) + 0.04 * float(ecu_s)) * cfg_accel,
		"max_speed_mps": base_max_speed * (1.0 + 0.05 * float(eng_s) + 0.03 * float(ecu_s)) * cfg_speed,
		"max_torque": torque,
		"max_clutch_torque": torque * max_clutch_torque_ratio,
		"boost_mult": 1.45 * (1.0 + 0.15 * float(ecu_s)),
		"base_grip": base_lat_grip + 0.35 * float(hnd_s),
		"brake_mult": 1.0 + 0.25 * float(brk_s),
		"max_hp": 1000.0 + 250.0 * float(arm_s),
	}


static func compute_governor_throttle(throttle_in: float, fwd_speed: float,
		max_speed_mps: float, boost_mult: float = 1.0) -> float:
	if throttle_in <= 0.0:
		return throttle_in
	var cap: float = max_speed_mps * boost_mult
	if cap <= 1.0:
		return throttle_in
	var over: float = (fwd_speed - cap * GOVERNOR_FADE_START) / (cap * (GOVERNOR_FADE_END - GOVERNOR_FADE_START))
	if over > 0.0:
		return throttle_in * clampf(1.0 - over, 0.0, 1.0)
	return throttle_in


static func apply_catalog_physics(car: CarVehicle, entry: Dictionary) -> void:
	var cat: String = str(entry.get("category", "car"))
	var custom_power: bool = not is_equal_approx(car.engine_power, CarVehicle.DEFAULT_ENGINE_POWER)
	var custom_speed: bool = not is_equal_approx(car.max_speed_mps, CarVehicle.DEFAULT_MAX_SPEED_MPS)
	var spec: Dictionary = compute_catalog_physics(cat, car.style, car.model_id, car._size_m.z)
	car.vehicle_mass = float(spec["vehicle_mass"])
	car.max_torque = float(spec["max_torque"])
	car.motor_moment = float(spec["motor_moment"])
	car.front_torque_split = float(spec["front_torque_split"])
	if not custom_power:
		car.engine_power = float(spec["engine_power"])
	if not custom_speed:
		car.max_speed_mps = float(spec["max_speed_mps"])
	var steer_val: float = float(spec["max_steer"])
	if steer_val > 0.0:
		car.max_steer = steer_val


static func apply_real_specs(car: CarVehicle) -> void:
	var top_ratio: float = float(car.gear_ratios[car.gear_ratios.size() - 1]) if not car.gear_ratios.is_empty() else 0.84
	var tuning: Dictionary = compute_real_spec_tuning(
		car.model_id, car.rear_tire_radius, top_ratio, car.max_rpm, car.final_drive
	)
	if tuning.is_empty():
		return
	car.max_speed_mps = float(tuning["max_speed_mps"])
	car.vehicle_mass = float(tuning["vehicle_mass"])
	car.max_torque = float(tuning["max_torque"])
	if car.model_id == "lime_and_punishment":
		# Size the clutch and upgrades for full boost. The motor meters the lag.
		car.max_torque *= CarVehicle.LIME_TURBO_GAIN
	car.front_weight_distribution = float(tuning["front_weight_distribution"])
	car.coefficient_of_drag = float(tuning["coefficient_of_drag"])
	if tuning["override_brake_bias"] == true:
		car.front_brake_bias = float(tuning["front_brake_bias"])
		car._handbrake_bias_comp = float(tuning["handbrake_bias_comp"])
	car.clutch_out_rpm = float(tuning["clutch_out_rpm"])
	car.final_drive = float(tuning["final_drive"])
	if STREET_TUNE.has(car.model_id):
		var tune: Vector2 = STREET_TUNE[car.model_id]
		car.max_speed_mps = tune.x / 3.6
		car.max_torque *= tune.y
		# Reduce the loss of steering rate at speed without increasing parking lock.
		car.steering_speed_decay = 0.075


static func get_mod_state(car: CarVehicle) -> Dictionary:
	return {
		"model_id": car.model_id,
		"paint_hex": car.paint_hex,
		"custom_painted": car.custom_painted,
		"wheel_pack_id": car.wheel_pack_id,
		"wheel_pack_glb": car.wheel_pack_glb,
		"underglow_color": [car.underglow_color.r, car.underglow_color.g, car.underglow_color.b, car.underglow_color.a],
		"perf_stage": car.perf_stage.duplicate(),
		"drift_parts": car.drift_parts.duplicate(),
	}


static func apply_mod_state(car: CarVehicle, state: Dictionary) -> void:
	if state.has("drift_parts") and state["drift_parts"] is Dictionary:
		var fitted := {}
		if drift_eligible(car.model_id):
			for pid: String in (state["drift_parts"] as Dictionary):
				if DRIFT_PARTS.has(pid) and (state["drift_parts"] as Dictionary)[pid] == true:
					fitted[pid] = true
		car.drift_parts = fitted
		apply_drift(car)
	if state.has("paint_hex"):
		var new_hex: int = int(state["paint_hex"])
		var force_paint: bool = (state.get("apply_paint", false) == true) or (state.get("custom_painted", false) == true)
		if new_hex != car.paint_hex or force_paint:
			car.paint_hex = new_hex
			car.custom_painted = true
			paint_car(car, car.paint_hex)
	if state.has("wheel_pack_id"):
		car.wheel_pack_id = str(state["wheel_pack_id"])
	if state.has("wheel_pack_glb"):
		var new_glb: String = str(state["wheel_pack_glb"])
		if new_glb != car.wheel_pack_glb and car.model_id != "" and car.get_node_or_null("BodyVisual") != null:
			ParkedLightCar.wear_full_model(car) # a light copy has no other wheels
			car.wheel_pack_glb = new_glb
			VehicleVisuals.apply_wheel_pack(car, car.model_id, car.wheel_pack_glb)
		else:
			car.wheel_pack_glb = new_glb
	if state.has("underglow_color") and state["underglow_color"] is Array:
		var uc: Array = state["underglow_color"]
		if uc.size() >= 4:
			car.underglow_color = Color(float(uc[0]), float(uc[1]), float(uc[2]), float(uc[3]))
	if state.has("perf_stage") and state["perf_stage"] is Dictionary:
		var ps: Dictionary = state["perf_stage"] as Dictionary
		for k: String in car.perf_stage.keys():
			if ps.has(k):
				car.perf_stage[k] = clampi(int(ps[k]), 0, 3)

	var base_lat_grip: float = float(car.handling_config.get("base_lateral_grip")) if car.handling_config != null else 3.2
	var cfg_accel: float = float(car.handling_config.get("accel_mult")) if car.handling_config != null else 1.0
	var cfg_speed: float = float(car.handling_config.get("speed_mult")) if car.handling_config != null else 1.0
	car._nitro_unlocked = (car.handling_config.get("nitro_unlocked") == true) if car.handling_config != null else false

	var stats: Dictionary = compute_perf_stats(
		car._base_power, car._base_max_speed, car._base_torque,
		car.max_clutch_torque_ratio, base_lat_grip, cfg_accel, cfg_speed, car.perf_stage
	)
	car.engine_power = float(stats["engine_power"])
	car.max_speed_mps = float(stats["max_speed_mps"])
	car.max_torque = float(stats["max_torque"])
	car.max_clutch_torque = float(stats["max_clutch_torque"])
	car._boost_mult = float(stats["boost_mult"])
	car._base_grip = float(stats["base_grip"])
	car._brake_mult = float(stats["brake_mult"])
	car.brake_force_multiplier = car._brake_mult
	if car.is_ready:
		car.calculate_brake_force()
	var old_max: float = car.max_hp
	car.max_hp = float(stats["max_hp"])
	if car.max_hp > old_max:
		car.hp += (car.max_hp - old_max)
	sync_underglow(car)


## The materials that are a car's paint, by name, so a new colour leaves chrome, lamps and rims
## alone. A car that isn't here is painted the old way: everything solid that isn't dark.
const PAINT_MATERIALS := {
	"audi_r8_v10": ["Car Paint"],
	"bmw_e34": ["body_paint"],
	"bmw_e36_m3": ["CarPaint"],
	"bmw_m3_e30": ["BMW_E30_M3_PAINT"],
	"lamborghini_countach": ["Material.012"],
	"mclaren_f1_1993": ["McLaren_F1_1993_By_Alex_Ka.002"],
	"mercedes_maybach_2022": ["Car_Paint_With_Flakes"],
	"porsche_911_930": ["paint"],
	"porsche_911_carrera_4s": ["paint"],
	"tesla_model_3": ["primary"],
	"toyota_ae86": ["Primary"],
	"toyota_celica": ["Paint", "Car_Paint"],
	"toyota_hilux": ["primary"],
}

## Their paint is a picture of one colour, and a new paint would be mixed with it: blue on the red pickup came out black.
const FLAT_PAINT_PICTURE: Array[String] = ["toyota_hilux"]

## Rims that come in the car's own paint.
const RIM_MATERIALS := {"audi_r8_v10": ["Car Paint.001"]}

## The whole car in a new colour: its body, and its rims where they are painted like it.
static func paint_car(car: CarVehicle, hex_val: int) -> void:
	if car.wears_light:
		TrafficCarLibrary.set_paint(car, car.model_id, hex_val)
		return
	apply_paint_tint(car._visual, hex_val, car.model_id)
	if RIM_MATERIALS.has(car.model_id):
		for w: Wheel in [car.front_left_wheel, car.front_right_wheel, car.rear_left_wheel, car.rear_right_wheel]:
			if w != null:
				_tint(w.wheel_node, hex_val, RIM_MATERIALS[car.model_id])


static func apply_paint_tint(visual: Node3D, hex_val: int, model_id := "") -> void:
	_tint(visual, hex_val, PAINT_MATERIALS.get(model_id, []), model_id in FLAT_PAINT_PICTURE, model_id)


## With no names: everything solid that isn't dark.
static func _tint(visual: Node3D, hex_val: int, names: Array, no_picture := false, model_id := "") -> void:
	if visual == null:
		return
	var col := Build.hex(hex_val)
	if visual.has_meta(&"fallback_paint"):
		# A per-surface tint never wins over a primitive's instance override.
		var finish: StandardMaterial3D
		for panel: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			if panel.has_meta(&"paint_panel") and panel.material_override is StandardMaterial3D:
				if finish == null:
					finish = panel.material_override.duplicate() as StandardMaterial3D
					finish.albedo_color = col
				panel.material_override = finish
		return
	var painted := {} # material before: the same in the new colour, so parts that shared one still do
	for ch: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		for surf_idx: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surf_idx)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				if names.is_empty():
					if mi.name == &"TrimPack" or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
						continue
					if sm.albedo_color.get_luminance() < 0.14:
						continue
				elif not sm.resource_name in names:
					continue
				if not painted.has(sm):
					var dup := sm.duplicate() as StandardMaterial3D
					dup.roughness = CarPaint.bare(sm)
					dup.albedo_color = col
					if no_picture:
						dup.albedo_texture = null
					painted[sm] = dup
					if CarPaint.is_paint(sm.resource_name, model_id):
						CarPaint.coat(dup)
				mi.set_surface_override_material(surf_idx, painted[sm])


static func sync_underglow(car: CarVehicle) -> void:
	if car.underglow_color.a <= 0.05:
		if car._underglow_light != null and is_instance_valid(car._underglow_light):
			car._underglow_light.visible = false
		return
	if car._underglow_light == null or not is_instance_valid(car._underglow_light):
		car._underglow_light = OmniLight3D.new()
		car._underglow_light.name = "UnderglowLight"
		car._underglow_light.position = Vector3(0.0, 0.25, 0.0)
		car._underglow_light.omni_range = 4.8
		car._underglow_light.light_energy = 2.6
		car.add_child(car._underglow_light)
	car._underglow_light.visible = true
	car._underglow_light.light_color = Color(car.underglow_color.r, car.underglow_color.g, car.underglow_color.b)
