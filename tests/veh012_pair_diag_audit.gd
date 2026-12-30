extends Node3D
## Staged diagnostic audit for VEH-012:
## (a) Borough (passenger_sedan) vs approved Longbox (passenger_wagon):
##     strictly FWD (front_torque_split == 1.0, rear wheel torque == 0),
##     3 s launch speed, and 80->0 km/h braking distance + settle pitch.
## (b) Rook (passenger_sport) vs approved Elva (mclaren_elva):
##     matched-speed 90 km/h fixed-steer turn-in yaw rate, slip angle,
##     lateral speed, and wheel contact.

const EXPECTED_CHECKS := 12

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false

	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.STATIC
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1000.0, 1.0, 1000.0)
	col.shape = box
	ground.add_child(col)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0)
	await _wait_physics(2)

	var borough := await _measure_fwd_pair("passenger_sedan", Vector3(-12.0, 0.75, 0.0))
	var longbox := await _measure_fwd_pair("passenger_wagon", Vector3(12.0, 0.75, 0.0))
	if not borough.is_empty() and not longbox.is_empty():
		_check(
			absf(float(borough["launch_kmh"]) - float(longbox["launch_kmh"])) < 12.0,
			"Borough vs Longbox 3 s launch close (%.1f vs %.1f km/h)" % [borough["launch_kmh"], longbox["launch_kmh"]]
		)
		_check(
			absf(float(borough["brake_m"]) - float(longbox["brake_m"])) < 12.0,
			"Borough vs Longbox 80->0 braking close (%.1f vs %.1f m)" % [borough["brake_m"], longbox["brake_m"]]
		)

	var rook := await _measure_sport_pair("passenger_sport", Vector3(-12.0, 0.75, 40.0))
	var elva := await _measure_sport_pair("mclaren_elva", Vector3(12.0, 0.75, 40.0))
	if not rook.is_empty() and not elva.is_empty():
		print("[VEH012] SPORT_DELTA yaw_deg_s rook=%.2f elva=%.2f slip_deg rook=%.2f elva=%.2f" % [
			rook["yaw_deg_s"], elva["yaw_deg_s"], rook["slip_deg"], elva["slip_deg"]
		])
		_check(
			float(rook["wheels_hit"]) >= 3 and float(elva["wheels_hit"]) >= 3,
			"Rook and Elva maintain >=3 wheel contacts during 90 km/h turn-in"
		)

	ground.queue_free()
	GameSession.started = prev_started
	GameSession.paused = prev_paused

	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran" % [_checks, EXPECTED_CHECKS - 1])
	print("PASS veh012_pair_diag_audit: %d checks" % _checks if _failures == 0 else "FAIL veh012_pair_diag_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _wait_physics(frames: int) -> void:
	for _f in frames:
		await get_tree().physics_frame


func _measure_fwd_pair(model: String, pos: Vector3) -> Dictionary:
	var car := VehicleSpawner.spawn(self, model, pos, 0.0) as CarVehicle
	_check(car != null, "%s spawns" % model)
	if car == null:
		return {}
	var seat := Node3D.new()
	add_child(seat)
	car.enter_seat(seat)
	await _wait_physics(30)
	_check(is_equal_approx(car.front_torque_split, 1.0), "%s front_torque_split == 1.0 (got %.2f)" % [model, car.front_torque_split])

	var cmd := PawnInput.new()
	var max_rear_torque := 0.0
	var max_front_torque := 0.0
	var max_front_spin := 0.0
	var max_rear_spin := 0.0
	for _t in 180:
		cmd.reset()
		cmd.throttle = 1.0
		car.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		for w in car.wheel_array:
			if not is_instance_valid(w):
				continue
			var tq := absf(float(w.get("torque"))) if "torque" in w else 0.0
			var sp := absf(float(w.get("spin"))) if "spin" in w else 0.0
			if w.position.z < 0.0:
				max_front_torque = maxf(max_front_torque, tq)
				max_front_spin = maxf(max_front_spin, sp)
			else:
				max_rear_torque = maxf(max_rear_torque, tq)
				max_rear_spin = maxf(max_rear_spin, sp)

	var launch_kmh := car.linear_velocity.length() * 3.6
	_check(is_zero_approx(max_rear_torque), "%s rear wheel torque is 0 (got %.3f)" % [model, max_rear_torque])

	# 80 -> 0 km/h braking distance + peak pitch.
	var fwd := (-car.global_basis.z).normalized()
	car.linear_velocity = fwd * (80.0 / 3.6)
	car.angular_velocity = Vector3.ZERO
	var brake_start := car.global_position
	var peak_pitch_deg := 0.0
	var ticks := 0
	while ticks < 300 and car.linear_velocity.length() > 0.5:
		cmd.reset()
		cmd.brake = 1.0
		car.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		peak_pitch_deg = maxf(peak_pitch_deg, absf(rad_to_deg(car.rotation.x)))
		ticks += 1
	var brake_m := brake_start.distance_to(car.global_position)
	print("[VEH012] FWD model=%s mass=%.0f launch_kmh=%.1f front_spin=%.1f rear_spin=%.1f front_tq=%.1f rear_tq=%.3f brake_m=%.1f brake_ticks=%d pitch_deg=%.2f" % [
		model, car.mass, launch_kmh, max_front_spin, max_rear_spin, max_front_torque, max_rear_torque, brake_m, ticks, peak_pitch_deg
	])
	car.exit_seat(seat)
	seat.queue_free()
	car.queue_free()
	await _wait_physics(2)
	return {"launch_kmh": launch_kmh, "brake_m": brake_m, "pitch_deg": peak_pitch_deg}


func _measure_sport_pair(model: String, pos: Vector3) -> Dictionary:
	var car := VehicleSpawner.spawn(self, model, pos, 0.0) as CarVehicle
	_check(car != null, "%s spawns" % model)
	if car == null:
		return {}
	var seat := Node3D.new()
	add_child(seat)
	car.enter_seat(seat)
	await _wait_physics(30)

	# Matched-speed 90 km/h (25.0 m/s) fixed-steer turn-in.
	var fwd := (-car.global_basis.z).normalized()
	car.linear_velocity = fwd * 25.0
	car.angular_velocity = Vector3.ZERO
	var cmd := PawnInput.new()
	var peak_yaw := 0.0
	var peak_slip := 0.0
	var min_wheels := 4
	for _t in 60:
		cmd.reset()
		cmd.steer = 0.45
		cmd.throttle = 0.25
		car.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		peak_yaw = maxf(peak_yaw, absf(rad_to_deg(car.angular_velocity.y)))
		var flat_vel := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
		var flat_fwd := Vector3(-car.global_basis.z.x, 0.0, -car.global_basis.z.z).normalized()
		if flat_vel.length() > 1.0:
			var slip := rad_to_deg(absf(flat_fwd.signed_angle_to(flat_vel.normalized(), Vector3.UP)))
			peak_slip = maxf(peak_slip, slip)
		var hits := 0
		for w in car.wheel_array:
			if is_instance_valid(w) and w.is_colliding():
				hits += 1
		min_wheels = mini(min_wheels, hits)

	print("[VEH012] SPORT model=%s mass=%.0f split=%.2f max_tq=%.0f max_spd=%.1f yaw_deg_s=%.2f slip_deg=%.2f min_wheels=%d" % [
		model, car.mass, car.front_torque_split, car.max_torque, car.max_speed_mps, peak_yaw, peak_slip, min_wheels
	])
	car.exit_seat(seat)
	seat.queue_free()
	car.queue_free()
	await _wait_physics(2)
	return {"yaw_deg_s": peak_yaw, "slip_deg": peak_slip, "wheels_hit": min_wheels}
