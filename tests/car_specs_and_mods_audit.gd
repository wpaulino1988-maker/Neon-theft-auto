extends Node3D
## Headless checks for CarSpecAndModHelper, VehicleHandlingConfig, and CarVehicle
## mod-state / calibration contracts:
## (a) All 18 REAL_SPECS entries have matching TORQUE_CAL and valid positive specs;
## (b) Mid/rear-engine brake bias + drag calibration (McLaren F1) vs front-heavy cars;
## (c) Top-speed governor fade window [0.985, 1.02] and nitrous cap scaling;
## (d) VehicleHandlingConfig wet grip, wet brake, and progressive steering curves;
## (e) Live CarVehicle get_mod_state / apply_mod_state round-trip, stage clamping,
##     HP scaling, underglow toggling, and paint tinting (skipping transparent/dark).
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 50

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = true

	_audit_real_spec_tables()
	_audit_catalog_and_tuning_math()
	_audit_governor_and_handling_config()
	await _audit_live_car_mod_state()
	await _audit_drift_parts()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS car_specs_and_mods_audit: %d checks" % _checks)
	else:
		print("FAIL car_specs_and_mods_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _audit_real_spec_tables() -> void:
	var specs: Dictionary = CarSpecAndModHelper.REAL_SPECS
	var cals: Dictionary = CarSpecAndModHelper.TORQUE_CAL
	_check(specs.size() == 18 and specs == CarVehicle.REAL_SPECS, "REAL_SPECS should contain all 18 catalog cars and alias onto CarVehicle (got %d)" % specs.size())
	var all_valid: bool = true
	for id: String in specs.keys():
		var row: Array = specs[id] as Array
		if row.size() != 6 or not cals.has(id):
			all_valid = false
			break
		if float(row[0]) <= 0.0 or float(row[1]) <= 0.0 or float(row[2]) <= 0.0 or float(row[3]) <= 0.0 or float(row[4]) <= 0.0:
			all_valid = false
			break
		if float(row[5]) <= 0.2 or float(row[5]) >= 0.8 or float(cals[id]) <= 0.0:
			all_valid = false
			break
	_check(all_valid, "Every REAL_SPECS car must have 6 valid positive values and a matching TORQUE_CAL")
	var f1_target: Dictionary = CarVehicle.real_accel_target("mclaren_f1_1993")
	_check(is_equal_approx(float(f1_target.get("top_kmh", 0.0)), 386.0) and is_equal_approx(float(f1_target.get("seconds", 0.0)), 3.2),
			"CarVehicle.real_accel_target returns real McLaren F1 figures")
	var bus_target: Dictionary = CarVehicle.real_accel_target("town_bus")
	_check(is_equal_approx(float(bus_target.get("kmh", 0.0)), 50.0) and CarVehicle.real_accel_target("nonexistent_id").is_empty(),
			"town_bus targets 50 km/h and unknown IDs return empty Dictionary")


func _audit_catalog_and_tuning_math() -> void:
	var bus_cat: Dictionary = CarSpecAndModHelper.compute_catalog_physics("bus", "sedan", "town_bus", 9.5)
	_check(is_equal_approx(float(bus_cat["vehicle_mass"]), 3800.0) and is_equal_approx(float(bus_cat["max_steer"]), 0.34),
			"Bus catalog physics assigns heavy mass and 0.34 steer limit")
	for id: String in ["passenger_compact", "passenger_hatchback"]:
		var city := CarSpecAndModHelper.compute_catalog_physics("car", "sedan", id, 4.0)
		var pip := id == "passenger_compact"
		_check(is_equal_approx(float(city["max_speed_mps"]) * 3.6, 100.0 if pip else 108.0)
				and is_equal_approx(float(city["max_torque"]), 230.0 if pip else 210.0)
				and float(city["front_torque_split"]) == 1.0, id + " city tune and front drive")
	for id: String in ["passenger_sedan", "passenger_wagon"]:
		var parcel := CarSpecAndModHelper.compute_catalog_physics("car", "sedan", id, 4.8)
		_check(is_equal_approx(float(parcel["max_speed_mps"]) * 3.6, 105.0)
				and float(parcel["max_torque"]) == 230.0
				and float(parcel["front_torque_split"]) == 1.0, id + " slower front-drive tune")
	_check(CarSpecAndModHelper.class_of("passenger_sport") == CarSpecAndModHelper.class_of("mclaren_elva")
			and not CarSpecAndModHelper.drift_eligible("passenger_sport"), "Rook uses supercar handling only")
	_check(CarVehicle.REAL_SPECS["passenger_pickup"] == CarVehicle.REAL_SPECS["toyota_hilux"]
			and CarSpecAndModHelper.class_of("passenger_pickup", "truck") == CarSpecAndModHelper.class_of("toyota_hilux"),
			"Both pickups share the same performance targets and handling")
	var motorhome := CarSpecAndModHelper.compute_catalog_physics("truck", "heavy", "gmc_motorhome", 7.8)
	_check(float(motorhome["front_torque_split"]) == 0.0, "Motorhome front wheels steer without drive")
	var exotic_cat: Dictionary = CarSpecAndModHelper.compute_catalog_physics("car", "sports", "mclaren_f1_1993", 4.3)
	_check(is_equal_approx(float(exotic_cat["max_speed_mps"]), 62.0) and is_equal_approx(float(exotic_cat["max_torque"]), 760.0),
			"Exotic catalog physics assigns exotic baseline speed and torque")

	var f1_tune: Dictionary = CarSpecAndModHelper.compute_real_spec_tuning("mclaren_f1_1993", 0.34, 0.84, 7600.0, 3.65)
	_check(is_equal_approx(float(f1_tune["coefficient_of_drag"]), 0.3 * 0.47) and is_equal_approx(float(f1_tune["max_torque"]), 651.0 * 0.830),
			"McLaren F1 applies DRAG_CAL 0.47 and TORQUE_CAL 0.830")
	_check(f1_tune["override_brake_bias"] == true and is_equal_approx(float(f1_tune["front_brake_bias"]), 0.62) and float(f1_tune["handbrake_bias_comp"]) > 1.0,
			"Mid-engine McLaren F1 shifts brake bias forward and compensates handbrake")
	_check(float(f1_tune["final_drive"]) < 3.65 and is_equal_approx(float(f1_tune["clutch_out_rpm"]), 2800.0),
			"386 km/h McLaren F1 gets taller final drive and 2800 rpm clutch take-up")

	var vic_tune: Dictionary = CarSpecAndModHelper.compute_real_spec_tuning("police_crown_vic", 0.34, 0.84, 7600.0, 3.65)
	_check(vic_tune["override_brake_bias"] == false and is_equal_approx(float(vic_tune["coefficient_of_drag"]), 0.3) and is_equal_approx(float(vic_tune["final_drive"]), 3.65),
			"Front-heavy Crown Vic keeps default brake split, 0.3 drag, and 3.65 final drive")


func _audit_governor_and_handling_config() -> void:
	var below: float = CarSpecAndModHelper.compute_governor_throttle(1.0, 40.0, 50.0, 1.0)
	var mid: float = CarSpecAndModHelper.compute_governor_throttle(1.0, 50.0, 50.0, 1.0)
	var capped: float = CarSpecAndModHelper.compute_governor_throttle(1.0, 51.5, 50.0, 1.0)
	var boosted: float = CarSpecAndModHelper.compute_governor_throttle(1.0, 55.0, 50.0, 1.45)
	_check(is_equal_approx(below, 1.0) and mid > 0.0 and mid < 1.0 and is_equal_approx(capped, 0.0) and is_equal_approx(boosted, 1.0),
			"Governor holds full throttle below 98.5%, fades to 0 by 102%, and respects nitrous boost_mult")

	var cfg := VehicleHandlingConfig.new()
	_check(is_equal_approx(cfg.get_wet_grip_scale(0.0), 1.0) and is_equal_approx(cfg.get_wet_grip_scale(1.0), 0.68),
			"VehicleHandlingConfig wet grip scales from 1.0 dry to 0.68 soaked")
	_check(is_equal_approx(cfg.get_wet_brake_scale(0.5), 1.0) and is_equal_approx(cfg.get_wet_brake_scale(1.0), 0.87),
			"VehicleHandlingConfig wet brake stays 1.0 up to 0.6 wetness and scales to 0.87 at 1.0")
	_check(cfg.get_steer_limit(0.0) > cfg.get_steer_limit(22.5) and cfg.get_steer_limit(22.5) > cfg.get_steer_limit(45.0),
			"VehicleHandlingConfig progressive steering tightens smoothly with speed")


func _audit_live_car_mod_state() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.STATIC
	floor_body.collision_mask = 0
	var floor_cs := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(40.0, 1.0, 40.0)
	floor_cs.shape = floor_box
	floor_body.add_child(floor_cs)
	add_child(floor_body)
	floor_body.global_position = Vector3(0.0, -0.5, 0.0)

	var car := CarVehicle.new()
	car.model_id = ""
	car.style = "sports"
	car.position = Vector3(0.0, 0.3, 0.0)
	add_child(car)
	await get_tree().physics_frame

	var base_power: float = car._base_power
	var base_speed: float = car._base_max_speed
	var base_torque: float = car._base_torque
	var expected_stats: Dictionary = CarSpecAndModHelper.compute_perf_stats(
		base_power, base_speed, base_torque, car.max_clutch_torque_ratio, 3.2, 1.0, 1.0,
		{"engine": 3, "ecu": 2, "handling": 2, "brakes": 2, "armor": 2}
	)

	var original := {}
	for part: MeshInstance3D in car._visual.find_children("*", "MeshInstance3D", true, false):
		original[part] = part.material_override
	car.apply_mod_state({
		"paint_hex": 0x22c55e,
		"apply_paint": true,
		"wheel_pack_id": "wheel_02",
		"underglow_color": [0.18, 0.96, 0.48, 1.0],
		"perf_stage": {"engine": 9, "ecu": 2, "handling": 2, "brakes": 2, "armor": 2},
	})
	_check(int(car.perf_stage["engine"]) == 3 and car.custom_painted and car.paint_hex == 0x22c55e and car.wheel_pack_id == "wheel_02",
			"apply_mod_state clamps perf_stage to [0, 3] and persists paint + wheel_pack_id")
	_check(is_equal_approx(car.engine_power, float(expected_stats["engine_power"]))
			and is_equal_approx(car.max_speed_mps, float(expected_stats["max_speed_mps"]))
			and is_equal_approx(car.max_torque, float(expected_stats["max_torque"])),
			"Engine + ECU stages scale engine_power, max_speed_mps, and max_torque accurately")
	_check(is_equal_approx(car._base_grip, 3.9) and is_equal_approx(car._brake_mult, 1.5),
			"Handling + Brakes stage 2 raise grip to 3.9 and brake_mult to 1.5")
	_check(is_equal_approx(car.max_hp, 1500.0) and is_equal_approx(car.hp, 1500.0),
			"Armor stage 2 raises max_hp to 1500 and heals current hp by +500")
	_check(car._underglow_light != null and car._underglow_light.visible and car._underglow_light.light_color.is_equal_approx(Color(0.18, 0.96, 0.48)),
			"Underglow alpha > 0.05 creates and lights UnderglowLight with matching RGB")

	var changed := 0
	var correct := true
	for part: MeshInstance3D in original:
		var actual := part.get_active_material(0) as StandardMaterial3D
		if part.has_meta(&"paint_panel"):
			changed += 1
			correct = correct and actual != null and actual.albedo_color.is_equal_approx(Build.hex(0x22c55e))
		else:
			correct = correct and actual == original[part]
	_check(changed == 4 and correct, "only fallback body, trunk, hood and roof show the new paint")
	var saved: Dictionary = car.get_mod_state()
	car.apply_mod_state({"underglow_color": [0.0, 0.0, 0.0, 0.0], "perf_stage": {"engine": -2}})
	_check(int(car.perf_stage["engine"]) == 0 and car._underglow_light != null and not car._underglow_light.visible and int(saved["paint_hex"]) == 0x22c55e,
			"Negative perf_stage clamps to 0, zero alpha hides underglow, and get_mod_state preserves snapshot")

	# Shops named after drift and tuning brands (Will, 2026-12-21); shop ids stay the same.
	var want := {"speed_shop_kurogane": "Drift HR", "speed_shop_apex": "Hiccups Power", "speed_shop_volt": "Apex-ish",
		"speed_shop_veloce": "Cussco", "speed_shop_outlaws": "Nein Suspension"}
	for sid: String in want:
		_check(str(CrewCatalog.get_crew_def(sid).get("crew_name", "")) == str(want[sid]), "%s is named %s" % [sid, want[sid]])

	car.queue_free()
	floor_body.queue_free()
	await get_tree().process_frame


## Part 2b drift package (Will, 2026-12-21): five parts for sports cars and the classic
## rear-drive drift cars, each removable, saved with the car.
func _audit_drift_parts() -> void:
	for id: String in ["mclaren_f1_1993", "toyota_ae86", "bmw_m3_e30", "bmw_e36_m3"]:
		_check(CarSpecAndModHelper.drift_eligible(id), "%s can take drift parts" % id)
	var no_drift := ["toyota_hilux", "town_bus", "bmw_e34"]
	var none_ok := true
	for id: String in no_drift:
		if CarSpecAndModHelper.drift_eligible(id):
			none_ok = false
	_check(none_ok, "pickups, buses and plain sedans can't take drift parts")
	var prices := {"drift_tyres": 900, "angle_kit": 1400, "hydro_handbrake": 700, "welded_diff": 500, "drift_coilovers": 1800}
	var price_ok := CarSpecAndModHelper.DRIFT_PARTS.size() == 5
	for pid: String in prices:
		if not CarSpecAndModHelper.DRIFT_PARTS.has(pid) or int((CarSpecAndModHelper.DRIFT_PARTS[pid] as Dictionary)["price"]) != int(prices[pid]):
			price_ok = false
	_check(price_ok, "five drift parts at the agreed prices")

	var car := CarVehicle.new()
	car.model_id = "toyota_ae86"
	car.position = Vector3(6.0, 0.3, 0.0)
	add_child(car)
	await get_tree().physics_frame
	var stock_steer: float = car.max_steer
	var stock_stab: float = car.stability_yaw_strength
	var stock_split: float = car.front_torque_split
	car.calculate_brake_force()
	var stock_hb: float = car.max_handbrake_force
	var all_on := {"drift_tyres": true, "angle_kit": true, "hydro_handbrake": true, "welded_diff": true, "drift_coilovers": true}
	car.apply_mod_state({"drift_parts": all_on})
	car.calculate_brake_force()
	_check(is_equal_approx(car._drift.get("lat_mult", 1.0), 0.80), "drift tyres take 20%% off sideways grip (%.2f)" % float(car._drift.get("lat_mult", 1.0)))
	_check(car.max_steer > stock_steer * 1.2, "angle kit adds steering lock (%.2f -> %.2f)" % [stock_steer, car.max_steer])
	_check(car.max_handbrake_force > stock_hb * 1.4, "hydraulic handbrake locks the rear harder")
	_check(is_zero_approx(car.front_torque_split) and stock_split > 0.0, "welded diff sends all power to the rear")
	_check(is_equal_approx(car._drift.get("lean_mult", 1.0), 0.5), "coilovers halve the body lean")
	_check(car.stability_yaw_strength < stock_stab * 0.5, "the anti-spin help is turned down")
	_check((car.get_mod_state().get("drift_parts", {}) as Dictionary).get("welded_diff", false) == true, "fitted parts are saved with the car")
	car.apply_mod_state({"drift_parts": {}})
	car.calculate_brake_force()
	_check(is_equal_approx(car.max_steer, stock_steer) and is_equal_approx(car.stability_yaw_strength, stock_stab)
		and is_equal_approx(car.front_torque_split, stock_split) and is_equal_approx(car.max_handbrake_force, stock_hb),
		"removing every part puts the stock setup back")

	var sedan := CarVehicle.new()
	sedan.model_id = "bmw_e34"
	sedan.position = Vector3(-6.0, 0.3, 0.0)
	add_child(sedan)
	await get_tree().physics_frame
	var sedan_steer: float = sedan.max_steer
	sedan.apply_mod_state({"drift_parts": all_on})
	_check(is_equal_approx(sedan.max_steer, sedan_steer) and (sedan.get_mod_state().get("drift_parts", {}) as Dictionary).is_empty(),
		"a car that can't take drift parts ignores them")
	_check(SpeedShopMenu.drift_offer("speed_shop_kurogane", "toyota_ae86") and not SpeedShopMenu.drift_offer("speed_shop_apex", "toyota_ae86")
		and not SpeedShopMenu.drift_offer("speed_shop_kurogane", "toyota_hilux"), "Drift HQ sells the drift parts, only for cars that can take them")
	_check(SpeedShopMenu.drift_icon_path("no_such_part") == "", "a missing part photo leaves the row without a picture")
	car.queue_free()
	sedan.queue_free()
	await get_tree().process_frame
