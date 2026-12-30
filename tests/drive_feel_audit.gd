extends Node3D
## How each vehicle class drives on flat ground, through the same input the pad gives
## (PawnInput: throttle + forward / - brake and reverse, steer + left). Will, 2026-12-22: "The
## driving and roads". Fails only on what a player would call broken: a slide, a shake, a
## launch or a pull to one side when driving straight, a kerb that snags or throws, reverse
## that won't go, a flip in a full-lock turn. Times and distances are printed for Will's
## decisions, not judged: they are handling numbers.

const KMH := 3.6
const VEHICLES: Array[String] = ["mercedes_maybach_2022", "tesla_model_3", "bmw_e34", "porsche_911_carrera_4s", "toyota_hilux", "town_bus", "motorcycle_street", "scooter"]
# VEH-002. Keep the wheel_alignment.json cohort fixed for before/after comparisons.
const MATCHED: Array[String] = [
	"tesla_model_3", "mercedes_maybach_2022", "bmw_m3_e30", "lamborghini_countach",
	"police_crown_vic", "porsche_911_930", "toyota_ae86", "toyota_celica",
]
const SLIDE_MPS := 1.5
const SHAKE_RAD_S := 1.2
const LAUNCH_VY := 1.0
const PULL_DEG := 6.0

var _failures := 0
var _checks := 0
var _cmd := PawnInput.new()
var _x := 0.0 # each vehicle gets its own lane on the pad


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(size: Vector3, pos: Vector3, yaw := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = PhysicsLayers.STATIC
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	add_child(b)
	b.global_position = pos
	b.rotation.y = yaw
	return b


func _spawn(key: String, pos: Vector3) -> RigidBody3D:
	var v := VehicleSpawner.spawn(self, key, pos, 0.0) as RigidBody3D
	var d := Node3D.new()
	add_child(d)
	v.call("enter_seat", d)
	return v


func _fwd(v: RigidBody3D) -> Vector3:
	var z := v.global_basis.z.slide(Vector3.UP).normalized()
	return -z if v is CarVehicle else z


## One tick with throttle and steer; returns the tick's slide, shake and launch.
func _tick(v: RigidBody3D, throttle: float, steer: float, handbrake := false) -> Vector3:
	_cmd.reset()
	_cmd.throttle = throttle
	_cmd.steer = steer
	_cmd.handbrake = handbrake
	v.call("apply_pawn_input", _cmd, 1.0 / 60.0)
	await get_tree().physics_frame
	var right := v.global_basis.x.slide(Vector3.UP).normalized()
	var side := absf(v.linear_velocity.dot(right))
	var shake := maxf(absf(v.angular_velocity.dot(v.global_basis.z.normalized())), absf(v.angular_velocity.dot(v.global_basis.x.normalized())))
	return Vector3(side, shake, v.linear_velocity.y)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	_box(Vector3(800.0, 1.0, 1600.0), Vector3(0.0, -0.5, 400.0))
	var fleet := VEHICLES.duplicate()
	for key in MATCHED:
		if key not in fleet:
			fleet.append(key)
	for key in fleet:
		await _drive_one(key)
		if key in MATCHED or key == "porsche_911_carrera_4s":
			await _fast_turn(key)
		_x += 40.0
	for key in MATCHED:
		await _rolling_stop(key)
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("PASS drive_feel_audit: %d checks" % _checks if _failures == 0 else "FAIL drive_feel_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


## Separate the brakes from the wheel slip and shift state left by a full-throttle run.
## Start a settled car at exactly 100 km/h with rolling wheels and a matched drivetrain.
func _rolling_stop(key: String) -> void:
	var car := _spawn(key, Vector3(60, 1, 0)) as CarVehicle
	for i in 90:
		await get_tree().physics_frame
	var speed := 100.0 / KMH
	var start := car.global_position
	car.linear_velocity = _fwd(car) * speed
	car.angular_velocity = Vector3.ZERO
	car.sync_physics_origin()
	car.local_velocity = car.linear_velocity * car.global_basis
	car.previous_global_position = start - car.linear_velocity / 60.0
	for wheel in car.wheel_array:
		wheel.spin = speed / wheel.tire_radius
		wheel.previous_global_position = wheel.global_position - car.linear_velocity / 60.0
		wheel.local_velocity = car.linear_velocity * wheel.global_basis
	car.current_gear = 4
	car.motor_rpm = car.get_drivetrain_spin() * car.get_gear_ratio(car.current_gear) * 60.0 / TAU
	_check(absf(car.linear_velocity.length() * KMH - 100.0) < 0.01 and car.wheel_array.size() == 4, "%s rolling start at 100 km/h on four wheels" % key)
	var ticks := 0
	while car.linear_velocity.length() > 0.5 and ticks < 600:
		await _tick(car, -1.0, 0.0)
		ticks += 1
		if _fwd(car).dot(car.linear_velocity) < 0.0:
			break
	var distance := Vector2(car.global_position.x - start.x, car.global_position.z - start.z).length()
	_check(ticks < 600 and car.linear_velocity.length() < 0.8 and distance > 0.0, "rolling %s failed to stop" % key)
	print("[ROLLING_STOP] %s entry_kmh=100.00 brake_m=%.4f ticks=%d" % [key, distance, ticks])
	car.queue_free()
	await get_tree().physics_frame


func _drive_one(key: String) -> void:
	var r := {}
	var x := -300.0 + _x
	var v := _spawn(key, Vector3(x, 1.0, 0.0))
	for i in 90:
		await get_tree().physics_frame
	var is_bike := v is BikeVehicle
	var target := 27.8 # 100 km/h, or what a scooter or the bus can reach in a straight
	if key == "scooter":
		target = 22.0
	elif key == "town_bus":
		target = 50.0 / KMH
	# 1) Full throttle in a straight line, then full brake.
	var h0 := _fwd(v)
	var worst := Vector3.ZERO
	var t := 0
	while v.linear_velocity.length() < target and t < 900:
		var m: Vector3 = await _tick(v, 1.0, 0.0)
		if t > 30:
			worst = Vector3(maxf(worst.x, m.x), maxf(worst.y, m.y), maxf(worst.z, m.z))
		t += 1
	if key in ["tesla_model_3", "porsche_911_carrera_4s"]:
		var ev := v as CarVehicle
		_check(ev.is_electric_car() and ev.energy_fraction < 1.0, "%s should use battery charge" % key)
		_check(ev.front_axle.is_drive_axle and ev.rear_axle.is_drive_axle and ev.drive_wheels.size() == 4,
			"%s should power both axles" % key)
		_check(key in CarBurnout.ALL_WHEEL, "%s should keep AWD during launch" % key)
	r["0_to_%d_kmh_s" % int(target * KMH)] = t / 60.0 if t < 900 else -1.0
	var pull := rad_to_deg(h0.angle_to(_fwd(v)))
	var start := v.global_position
	r["brake_entry_kmh"] = v.linear_velocity.length() * KMH
	r["brake_entry_tick"] = t
	var trace := key == "tesla_model_3" and OS.get_environment("NTA_BRAKE_TRACE") == "1"
	var bt := 0
	while v.linear_velocity.length() > 0.5 and bt < 600:
		if trace:
			var car := v as CarVehicle
			var abs_mask := 0
			var spins: Array[float] = []
			for wheel in car.wheel_array:
				abs_mask = (abs_mask << 1) | int(wheel.abs_enable_time > car.delta_time)
				spins.append(wheel.spin)
			print("[BRAKE] ", JSON.stringify([bt, v.linear_velocity.length(), v.global_position.distance_to(start), car.brake_amount, car.brake_force, abs_mask, spins]))
		var m: Vector3 = await _tick(v, -1.0, 0.0)
		worst = Vector3(maxf(worst.x, m.x), maxf(worst.y, m.y), maxf(worst.z, m.z))
		bt += 1
		if _fwd(v).dot(v.linear_velocity) < 0.0:
			break # stopped and starting to reverse
	r["brake_m"] = Vector2(v.global_position.x - start.x, v.global_position.z - start.z).length()
	r["brake_ticks"] = bt
	_check(bt < 600 and v.linear_velocity.length() < 0.8, "%s failed to stop" % key)
	var brake_pull := rad_to_deg(h0.angle_to(_fwd(v)))
	r["pull_deg"] = maxf(pull, brake_pull)
	r["worst_slide_mps"] = worst.x
	r["worst_shake"] = worst.y
	r["worst_vy"] = worst.z
	_check(t < 900, "%s never reached %d km/h on full throttle" % [key, int(target * KMH)])
	_check(worst.x < SLIDE_MPS, "%s slides %.1f m/s sideways driving and braking straight" % [key, worst.x])
	_check(worst.y < SHAKE_RAD_S, "%s shakes %.1f rad/s driving and braking straight" % [key, worst.y])
	_check(worst.z < LAUNCH_VY, "%s lifts %.1f m/s off flat ground" % [key, worst.z])
	_check(r["pull_deg"] < PULL_DEG, "%s pulls %.1f degrees off a straight line with the wheel straight" % [key, r["pull_deg"]])
	# 2) Reverse: from a stop, full reverse for 3 s. Bikes roll on freely, and a trigger pulled against
	# the way they roll only brakes until it is let go (BikeVehicle._brake_until_released), so stand still first.
	for i in 60:
		await _tick(v, 0.0, 0.0, is_bike)
	var hr := _fwd(v)
	var rmax := 0.0
	for i in 180:
		await _tick(v, -1.0, 0.0)
		rmax = maxf(rmax, -_fwd(v).dot(v.linear_velocity))
	r["reverse_mps_3s"] = rmax
	r["reverse_pull_deg"] = rad_to_deg(hr.angle_to(_fwd(v)))
	_check(rmax > 2.0, "%s reverses only %.1f m/s after 3 s of full reverse" % [key, rmax])
	if is_bike: # a bike is walked or paddled backwards, it doesn't reverse at full engine power
		_check(rmax <= BikeVehicle.REVERSE_MAX_MPS + 0.5, "%s reverses at %.0f km/h" % [key, rmax * KMH])
	else: # Will, 2026-12-22: "Yes, slow it down" (cars backed up at up to 83 km/h)
		_check(rmax <= CarVehicle.REVERSE_MAX_MPS + 0.5, "%s reverses at %.0f km/h, over the 30 km/h cap" % [key, rmax * KMH])
	_check(r["reverse_pull_deg"] < 10.0, "%s veers %.0f degrees reversing with the wheel straight" % [key, r["reverse_pull_deg"]])
	for i in 120:
		await _tick(v, 0.0, 0.0, is_bike)
	# 3) A kerb 0.15 m high, crossed at 30 degrees and 40 km/h.
	var p := v.global_position + _fwd(v) * 35.0
	var yaw := atan2(_fwd(v).x, _fwd(v).z)
	var kerb := _box(Vector3(14.0, 0.15, 3.0), Vector3(p.x, 0.075, p.z), yaw + deg_to_rad(30.0))
	var kt := 0
	while v.linear_velocity.length() < 40.0 / KMH and kt < 600:
		await _tick(v, 1.0, 0.0)
		kt += 1
	var spd_before := v.linear_velocity.length()
	var lost := 0.0
	var kvy := 0.0
	var hist: Array[float] = []
	for i in 300: # 5 s at 40 km/h is 55 m, well past the kerb 35 m ahead
		# Hold 40 km/h onto the kerb; a fixed 0.35 throttle let the sports car reach it at 56 km/h.
		var hold := clampf((40.0 / KMH - v.linear_velocity.length()) * 0.5, 0.0, 1.0)
		var m: Vector3 = await _tick(v, hold, 0.0)
		hist.append(v.linear_velocity.length())
		if hist.size() > 15:
			hist.pop_front()
		lost = maxf(lost, hist[0] - hist[-1])
		if m.z > kvy:
			kvy = m.z
			r["kerb_kmh"] = v.linear_velocity.length() * KMH
	r["kerb_speed_lost_mps"] = lost
	r["kerb_vy"] = kvy
	_check(spd_before > 9.0 and lost < 4.0, "%s snags on a 30 degree kerb at 40 km/h (lost %.1f m/s)" % [key, lost])
	_check(kvy < 2.0 and v.global_basis.y.y > 0.8, "%s is thrown by a 30 degree kerb (up %.1f m/s, upright %.2f)" % [key, kvy, v.global_basis.y.y])
	kerb.queue_free()
	# 4) Full lock at 50 km/h for 1.5 s: no flip; time to reach most of the turn rate is printed.
	var st := 0
	while v.linear_velocity.length() < 50.0 / KMH and st < 600:
		await _tick(v, 1.0, 0.0)
		st += 1
	var rates: Array[float] = []
	var low_up := 1.0
	var roll := 0.0
	var travel := 0.0
	var car := v as CarVehicle
	for i in 90:
		await _tick(v, 0.3, 1.0)
		if car != null and car.front_left_wheel.is_colliding() and car.front_right_wheel.is_colliding():
			roll = maxf(roll, absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))))
			travel = maxf(travel, absf(car.front_left_wheel.spring_current_length - car.front_right_wheel.spring_current_length))
		rates.append(absf(v.angular_velocity.y))
		low_up = minf(low_up, v.global_basis.y.y)
	if car != null:
		print("[ROLL] %s chassis=%.2f travel_mm=%.1f" % [key, roll, travel * 1000.0])
		_check(roll >= 0.1, "%s chassis rolled only %.2f degrees with both front wheels grounded" % [key, roll])
		_check(travel >= 0.002, "%s front suspension travel differed by only %.1f mm with both wheels grounded" % [key, travel * 1000.0])
	var peak := 0.0
	for q in rates:
		peak = maxf(peak, q)
	var lag := 0
	while lag < rates.size() and rates[lag] < peak * 0.63:
		lag += 1
	r["turn_rate_deg_s"] = rad_to_deg(peak)
	r["turn_lag_s"] = lag / 60.0
	r["turn_lowest_up"] = low_up
	_check(low_up > (0.5 if is_bike else 0.8), "%s rolls over in a full-lock turn at 50 km/h (up %.2f)" % [key, low_up])
	print("[FEEL] %s %s" % [key, JSON.stringify(r)])
	v.queue_free()
	await get_tree().physics_frame

# Measure path deflection separately from body yaw so a spin cannot count as a turn.
func _fast_turn(key: String) -> void:
	# Keep the original three starts. New cars have up to 20 seconds to
	# reach 140 km/h, so give them the longer run-up on the same pad.
	var start_z := 0.0 if key in VEHICLES else 600.0
	var car := _spawn(key, Vector3(-300.0 + _x, 1.0, start_z)) as CarVehicle
	for i in 90:
		await get_tree().physics_frame
	for i in 1200:
		if car.linear_velocity.length() * KMH >= 140.0 or car.global_position.z < -320.0:
			break
		await _tick(car, 1.0, 0.0)
	var entry := car.linear_velocity.slide(Vector3.UP)
	var reached_speed := entry.length() * KMH >= 139.0
	_check(reached_speed, "%s entered high-speed turn at %.1f km/h (target 140)" % [key, entry.length() * KMH])
	if not reached_speed:
		car.queue_free()
		await get_tree().physics_frame
		return
	var peak_slide := 0.0
	for i in 60:
		var metrics: Vector3 = await _tick(car, 0.0, 0.65)
		peak_slide = maxf(peak_slide, metrics.x)
	var wheel := car.front_left_wheel
	var path := rad_to_deg(entry.signed_angle_to(car.linear_velocity.slide(Vector3.UP), Vector3.UP))
	_check(path > 1.0, "%s left steering deflected its path only %.2f degrees at 140 km/h" % [key, path])
	_check(peak_slide < 10.0, "%s slid sideways at %.1f m/s in the high-speed turn" % [key, peak_slide])
	print("[TURN] %s entry=%.1f path=%.2f steer=%.2f slip=%.2f load=%.0f peak_slide=%.2f" % [key, entry.length() * KMH, path, wheel.rotation_degrees.y, rad_to_deg(wheel.slip_vector.x), wheel.spring_force, peak_slide])
	car.queue_free()
	await get_tree().physics_frame
