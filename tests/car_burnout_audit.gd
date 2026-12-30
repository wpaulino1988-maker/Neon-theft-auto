extends Node3D
## Burnouts (Will, 2026-12-23): gas and brake together from a standstill. The driven wheels spin and
## smoke, the car stays where it is, and with the brake let go it pulls away on spinning tyres that
## then bite. Anything else drives as before. Prints how every car pulls away with and without one,
## for Will. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 67
const KMH := 3.6
## One of each: rear-wheel drive with the engine in front, in the middle and at the back, and all wheels.
const CARS: Array[String] = ["bmw_e36_m3", "mclaren_f1_1993", "porsche_911_930", "audi_r8_v10"]

var _failures := 0
var _checks := 0
var _cmd := PawnInput.new()
var _vfx: VehicleWheelVFX
var _lane := 0.0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	var road := StaticBody3D.new()
	road.collision_layer = PhysicsLayers.WORLD_SOLID
	road.add_to_group(&"Road")
	road.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(1200.0, 1.0, 3000.0)
	shape.position.y = -0.5
	road.add_child(shape)
	add_child(road)
	_vfx = VehicleWheelVFX.new()
	add_child(_vfx)
	for id in CARS:
		await _check_burnout(id)
	for id: String in ["passenger_compact", "passenger_hatchback", "passenger_sedan", "passenger_wagon"]:
		await _check_front_drive(id)
	await _check_gas_let_go()
	await _check_only_from_a_stop()
	await _check_nothing_stays_changed()
	await _check_no_other_car()
	_check_pedals()
	_check_low()
	if OS.get_environment("BURNOUT_TABLE") != "":
		await _table()
	_check(_checks == EXPECTED_CHECKS - 1, "expected %d checks, ran %d" % [EXPECTED_CHECKS - 1, _checks])
	print("PASS car_burnout_audit: %d checks" % _checks if _failures == 0 else "FAIL car_burnout_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _car(id: String) -> CarVehicle:
	_lane += 14.0
	var car := VehicleSpawner.spawn(self, id, Vector3(_lane - 200.0, 0.6, 0.0), 0.0) as CarVehicle
	var seat := Node3D.new()
	car.add_child(seat)
	car.enter_seat(seat)
	GameSession.active_pawn = car
	for i in 90:
		await _step(car, 0.0, 0.0)
	return car


func _drop(car: CarVehicle) -> void:
	car.queue_free() # it stays the active pawn: the smoke has to cope with a car that is gone


## One step with both pedals as the pad gives them.
func _step(car: CarVehicle, gas: float, brake: float, steer := 0.0, handbrake := false) -> void:
	_cmd.reset()
	_cmd.gas = gas
	_cmd.brake = brake
	_cmd.throttle = gas - brake
	_cmd.steer = steer
	_cmd.handbrake = handbrake
	car.apply_pawn_input(_cmd, 1.0 / 60.0)
	await get_tree().physics_frame


## How fast a wheel's tread moves, m/s.
func _tread(car: CarVehicle, front: bool) -> float:
	var axle := car.front_axle if front else car.rear_axle
	return axle.get_average_spin() * axle.wheels[0].tire_radius


func _ahead(car: CarVehicle) -> float:
	return car.linear_velocity.dot(-car.global_basis.z)

## Front-drive passenger cars drive and smoke at the front, and hold on the rear brakes.
func _check_front_drive(id: String) -> void:
	var car := await _car(id)
	_check(is_equal_approx(car.front_torque_split, 1.0) and car.front_axle.is_drive_axle
		and not car.rear_axle.is_drive_axle and car.drive_wheels.size() == 2
		and car.front_left_wheel.is_driven and car.front_right_wheel.is_driven
		and not car.rear_left_wheel.is_driven and not car.rear_right_wheel.is_driven,
		"%s: only the front axle is driven" % id)
	var front_torque := 0.0
	var rear_torque := 0.0
	for i in 45:
		await _step(car, 1.0, 0.0)
		front_torque = maxf(front_torque, car.front_left_wheel.applied_torque)
		rear_torque = maxf(rear_torque, car.rear_left_wheel.applied_torque)
	_check(front_torque > 50.0 and rear_torque < 1.0,
		"%s: launch torque reaches front wheels only (%.1f / %.1f)" % [id, front_torque, rear_torque])
	_drop(car)
	await get_tree().physics_frame
	car = await _car(id)
	var stock := _setup(car)
	for i in 30:
		await _step(car, 1.0, 1.0)
	_check(car.burnout == null and _smoking(true) == 0.0 and _smoking(false) == 0.0,
		"%s: gas and service brake do not start a burnout" % id)
	_drop(car)
	await get_tree().physics_frame
	car = await _car(id)
	for i in 120:
		await _step(car, 1.0, 0.0, 0.0, true)
	await get_tree().process_frame
	_check(_tread(car, true) > 8.0 and _smoking(true) > 0.8,
		"%s: front tyres spin and smoke" % id)
	_check(absf(_tread(car, false)) < 1.0 and _smoking(false) == 0.0
		and is_zero_approx(car.front_axle.brake_bias) and car.rear_axle.brake_bias > 0.99,
		"%s: rear brakes hold without rear smoke" % id)
	await _step(car, 1.0, 0.0)
	_check(car.burnout != null and car.burnout._launch_t >= 0.0,
		"%s: releasing handbrake begins the launch" % id)
	await _step(car, 0.0, 0.0)
	_check(_setup(car) == stock, "%s: burnout restores stock drivetrain" % id)
	car.apply_mod_state({"drift_parts": {"welded_diff": true}})
	_check(not car.drift_parts.has("welded_diff") and is_equal_approx(car.front_torque_split, 1.0)
		and car.front_axle.is_drive_axle and not car.rear_axle.is_drive_axle,
		"%s: unsupported welded diff leaves stock FWD intact" % id)
	car.apply_mod_state({"drift_parts": {}})
	_check(is_equal_approx(car.front_torque_split, 1.0) and car.drive_wheels.size() == 2
		and car.front_left_wheel.is_driven and not car.rear_left_wheel.is_driven,
		"%s: removing parts preserves front drive" % id)
	_drop(car)
	await get_tree().physics_frame


func _smoking(front: bool) -> float:
	var most := 0.0
	for i in 4:
		if (i < 2) == front and _vfx.burnout_smoke[i].emitting:
			most = maxf(most, _vfx.burnout_smoke[i].amount_ratio)
	return most


func _check_burnout(id: String) -> void:
	var car := await _car(id)
	var all_wheels := id in CarBurnout.ALL_WHEEL
	var from := car.global_transform
	var fastest := 0.0
	var slowest := INF
	var crept := 0.0
	var early := 0.0
	for i in 180:
		await _step(car, 1.0, 1.0)
		crept = maxf(crept, car.linear_velocity.length())
		if i == 20:
			await get_tree().process_frame
			early = _smoking(false)
		if i >= 60:
			fastest = maxf(fastest, _tread(car, false))
			slowest = minf(slowest, _tread(car, false))
	await get_tree().process_frame
	_check(slowest > 10.0 and fastest < 20.0, "%s: its rear tyres spin at 10 to 20 m/s (%.1f to %.1f)" % [id, slowest, fastest])
	if all_wheels:
		_check(_tread(car, true) > 8.0 and _smoking(true) > 0.5, "%s: all four spin and smoke (front %.1f m/s)" % [id, _tread(car, true)])
	else:
		_check(absf(_tread(car, true)) < 1.0 and _smoking(true) == 0.0, "%s: its front wheels hold it (%.1f m/s)" % [id, _tread(car, true)])
	var moved := car.global_position.distance_to(from.origin)
	var turned := rad_to_deg(car.global_basis.z.angle_to(from.basis.z))
	_check(moved < 3.0 and crept < 2.0 and turned < 8.0, "%s: it stays there or creeps (%.1f m in three seconds, %.1f m/s, %.0f degrees)" % [id, moved, crept, turned])
	_check(_smoking(false) > 0.8 and early < 0.5, "%s: smoke builds up (%.2f, then %.2f)" % [id, early, _smoking(false)])

	# The brake is let go.
	var spun := 0
	var t50 := -1.0
	for i in 420:
		await _step(car, 1.0, 0.0)
		if _tread(car, false) > _ahead(car) * 1.08 + 3.0:
			spun += 1
		if t50 < 0.0 and _ahead(car) > 50.0 / KMH:
			t50 = (i + 1) / 60.0
	var slip := _tread(car, false) - _ahead(car)
	_check(spun > 45 and spun < 150 and t50 > 0.0 and slip < 3.0 + 0.08 * _ahead(car), "%s: it pulls away on spinning tyres, then they bite (%d steps of wheelspin, 50 km/h after %.1f s, %.1f m/s of slip at the end)" % [id, spun, t50, slip])
	_drop(car)
	await get_tree().physics_frame


func _check_gas_let_go() -> void:
	var car := await _car(CARS[0])
	for i in 90:
		await _step(car, 1.0, 1.0)
	for i in 60:
		await _step(car, 0.0, 1.0)
	await get_tree().process_frame
	_check(_tread(car, false) < 1.0 and car.linear_velocity.length() < 0.5 and _smoking(false) == 0.0, "off the gas the wheels stop and so does the smoke (%.1f m/s)" % _tread(car, false))
	for i in 60:
		await _step(car, 0.0, 0.0)
	for i in 90:
		await _step(car, 0.0, 1.0)
	_check(_ahead(car) < -2.0, "the brake pressed again backs up, as always (%.1f m/s)" % _ahead(car))
	_drop(car)


func _check_only_from_a_stop() -> void:
	var car := await _car(CARS[0])
	while _ahead(car) < 15.0:
		await _step(car, 1.0, 0.0)
	var most := 0.0
	for i in 60:
		await _step(car, 1.0, 1.0)
		most = maxf(most, _tread(car, false) - _ahead(car))
	_check(most < 3.0 and _smoking(false) == 0.0, "both pedals while driving: no burnout (%.1f m/s of slip)" % most)
	_drop(car)


## A burnout, then every way out of it: the car is as it was.
func _check_nothing_stays_changed() -> void:
	for way: String in ["driven off", "got out", "wrecked"]:
		var car := await _car(CARS[0])
		var before := _setup(car)
		for i in 60:
			await _step(car, 1.0, 1.0)
		if way == "got out":
			car.exit_seat(car.driver)
		elif way == "wrecked":
			car.take_damage(car.hp + 1.0)
		for i in 240:
			if way == "driven off":
				await _step(car, 1.0, 0.0)
			else:
				await get_tree().physics_frame
		_check(_setup(car) == before, "%s: tyres, drive and traction control are as before" % way)
		_drop(car)


func _setup(car: CarVehicle) -> Array:
	var out: Array = [car.traction_control_max_slip, car.front_torque_split, car.front_axle.brake_bias, car.rear_axle.brake_bias, car.drive_wheels.size()]
	for w in car.wheel_array:
		out.append(snappedf(w.current_longitudinal_grip_ratio, 0.001))
	return out


## Too heavy: both pedals hold a bus where it is, as today.
func _check_no_other_car() -> void:
	var car := await _car("town_bus")
	for i in 90:
		await _step(car, 1.0, 1.0)
	_check(_tread(car, false) < 1.0 and car.linear_velocity.length() < 0.5, "a bus does no burnout")
	_drop(car)


## Gas and brake reach the car one by one: today they cancel each other out.
func _check_pedals() -> void:
	var player := PlayerController.new()
	Input.action_press("move_forward")
	Input.action_press("move_back")
	player._populate_pawn_input()
	var input := player._pawn_input
	_check(input.gas > 0.9 and input.brake > 0.9 and absf(input.throttle) < 0.01, "both keys down: gas %.1f, brake %.1f, together %.1f" % [input.gas, input.brake, input.throttle])
	Input.action_release("move_back")
	player._populate_pawn_input()
	_check(input.gas > 0.9 and input.brake == 0.0 and input.throttle > 0.9, "only the gas: as today")
	Input.action_release("move_forward")
	player.free()


func _check_low() -> void:
	var was: String = SettingsManager.graphics_quality
	var most := 0
	SettingsManager.graphics_quality = "low"
	SettingsManager.changed.emit()
	for p in _vfx.burnout_smoke:
		most += p.amount
	SettingsManager.graphics_quality = was
	SettingsManager.changed.emit()
	_check(most <= 120, "Low draws at most 60 puffs of smoke for two wheels and 120 for four (%d)" % most)


## How every car pulls away: a normal start, and out of a two-second burnout. Not judged: for Will.
func _table() -> void:
	print("BURNOUT car | class | drive | spin m/s | crept m | normal start: 50 km/h s, 100 km/h s, wheelspin s | after a burnout: 50, 100, wheelspin")
	for id: String in CarSpecAndModHelper.CAR_CLASSES:
		if CarSpecAndModHelper.CAR_CLASSES[id] == "heavy":
			continue
		var car := await _car(id)
		if car == null:
			continue
		var normal := await _pull_away(car)
		_drop(car)
		car = await _car(id)
		var at := car.global_position
		for i in 120:
			await _step(car, 1.0, 1.0)
		var spin := _tread(car, false)
		var crept := car.global_position.distance_to(at)
		var burnt := await _pull_away(car)
		_drop(car)
		print("BURNOUT %s | %s | %s | %.0f | %.1f | %.1f, %.1f, %.1f | %.1f, %.1f, %.1f" % [id, CarSpecAndModHelper.CAR_CLASSES[id],
			"all" if id in CarBurnout.ALL_WHEEL else "rear", spin, crept, normal[0], normal[1], normal[2], burnt[0], burnt[1], burnt[2]])


func _pull_away(car: CarVehicle) -> Array[float]:
	var out: Array[float] = [-1.0, -1.0, 0.0]
	for i in 1200:
		await _step(car, 1.0, 0.0)
		var v := _ahead(car)
		if _tread(car, false) > v * 1.08 + 3.0:
			out[2] += 1.0 / 60.0
		if out[0] < 0.0 and v > 50.0 / KMH:
			out[0] = (i + 1) / 60.0
		if v > 100.0 / KMH:
			out[1] = (i + 1) / 60.0
			break
	return out
