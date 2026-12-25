extends Node3D
## Part 4b (Milestone 1 Task 1.4b) jumps and reverse entry, with fixtures built in code (no art):
## - a 15 deg ramp at 60 km/h gives the air physics says it should (not the kerb-softened hop);
## - a fast hill crest leaves the ground and lands wheels-down;
## - a car that leaves a ramp sideways keeps its angle in the air and lands wheels-down;
## - with drift parts the slide carries on after the landing;
## - a reverse entry (handbrake flick at full lock) swings past 100 deg and recovers upright.
## Kerbs are covered by crash_audit (rise under 0.3 m).

const KMH := 3.6
const G := 9.81
const RAMP_DEG := 15.0
const RAMP_HALF_LEN := 4.0
const RAMP_HALF_THICK := 0.25
const ALL_DRIFT := {"drift_tyres": true, "angle_kit": true, "hydro_handbrake": true, "welded_diff": true, "drift_coilovers": true}

var _failures := 0
var _checks := 0
var _results := {}
var _cmd := PawnInput.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(size: Vector3, pos: Vector3, rot_x := 0.0) -> StaticBody3D:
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
	b.rotation.x = rot_x
	b.add_to_group(&"Road") # tarmac, as the town's roads are, so the tyre grip tables apply
	return b


## A ramp rising toward -Z whose low end meets the ground at (x, 0, z_low). Returns the lip
## (top edge) position.
func _ramp(x: float, z_low: float, deg: float) -> Vector3:
	var th := deg_to_rad(deg)
	var cy := RAMP_HALF_LEN * sin(th) - RAMP_HALF_THICK * cos(th)
	var cz := z_low - (RAMP_HALF_LEN * cos(th) - RAMP_HALF_THICK * sin(th))
	_box(Vector3(8.0, RAMP_HALF_THICK * 2.0, RAMP_HALF_LEN * 2.0), Vector3(x, cy, cz), th)
	return Vector3(x, 2.0 * RAMP_HALF_LEN * sin(th), cz - RAMP_HALF_LEN * cos(th) + RAMP_HALF_THICK * sin(th))


func _dummy_driver() -> Node3D:
	var d := Node3D.new()
	add_child(d)
	return d


func _sedan(pos: Vector3) -> CarVehicle:
	var car := CarVehicle.new()
	car.model_id = ""
	car.style = "sedan"
	car.position = pos
	add_child(car)
	car.driver = _dummy_driver()
	return car


func _drift_car(pos: Vector3, parts: Dictionary) -> CarVehicle:
	var car := VehicleSpawner.spawn(self, "bmw_e36_m3", pos, 0.0) as CarVehicle
	car.driver = _dummy_driver()
	await _settle(60)
	car.call("apply_mod_state", {"drift_parts": parts})
	return car


func _settle(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Drive one physics tick with the given input.
func _tick(car: CarVehicle, throttle: float, steer: float, handbrake: bool) -> void:
	_cmd.reset()
	_cmd.throttle = throttle
	_cmd.steer = steer
	_cmd.handbrake = handbrake
	car.apply_pawn_input(_cmd, 1.0 / 60.0)
	await get_tree().physics_frame


## Signed angle (deg) between where the car points and where it is going, on the ground plane.
func _slide_deg(car: CarVehicle) -> float:
	var fwd := (-car.global_basis.z).slide(Vector3.UP).normalized()
	var flat := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	if flat.length() < 2.0:
		return 0.0
	return rad_to_deg(flat.normalized().signed_angle_to(fwd, Vector3.UP))


func _airborne(car: CarVehicle) -> bool:
	return car.get_wheel_contact_count() == 0


## Puts the car at pos on flat ground, turned by yaw_deg from -Z, moving along -Z at kmh.
func _launch(car: CarVehicle, pos: Vector3, yaw_deg: float, kmh: float) -> void:
	car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)
	car.linear_velocity = Vector3(0.0, 0.0, -kmh / KMH)
	car.angular_velocity = Vector3.ZERO


## Puts the car just past a ramp's lip, already in the air, turned yaw_deg to its path and
## moving up the ramp's line at kmh: a car that left the lip sideways.
func _launch_off_lip(car: CarVehicle, lip: Vector3, rest_y: float, yaw_deg: float, kmh: float) -> void:
	var th := deg_to_rad(RAMP_DEG)
	car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(lip.x, lip.y + rest_y + 0.3, lip.z - 3.0))
	car.linear_velocity = Vector3(0.0, sin(th), -cos(th)) * kmh / KMH
	car.angular_velocity = Vector3.ZERO


## Runs a jump: drives toward -Z with the given input until the car has landed and rolled
## on for after_s. Returns what happened.
func _jump(car: CarVehicle, ground_rest_y: float, lip: Vector3, throttle: float, steer: float, after_s: float) -> Dictionary:
	var out := {"peak_above_lip": -99.0, "air_s": 0.0, "min_up_air": 1.0, "min_up_after": 1.0,
		"slide_takeoff": 0.0, "slide_land": 0.0, "slide_after": 0.0, "speed_lip_kmh": 0.0, "landed": false}
	var was_air := false
	var landed_t := -1
	for i in 60 * 8:
		var st := steer
		await _tick(car, throttle, st, false)
		var air := _airborne(car)
		var rel := car.global_position.y - ground_rest_y - lip.y
		if car.global_position.z < lip.z + 2.0:
			out["peak_above_lip"] = maxf(float(out["peak_above_lip"]), rel)
		if air and not was_air and car.global_position.z < lip.z + 3.0 and landed_t < 0:
			out["slide_takeoff"] = _slide_deg(car)
			out["speed_lip_kmh"] = car.linear_velocity.length() * KMH
		if air and car.global_position.z < lip.z + 3.0 and landed_t < 0:
			out["air_s"] = float(out["air_s"]) + 1.0 / 60.0
			out["min_up_air"] = minf(float(out["min_up_air"]), car.global_basis.y.y)
		if was_air and not air and float(out["air_s"]) > 0.1 and landed_t < 0:
			landed_t = i
			out["landed"] = true
			out["slide_land"] = _slide_deg(car)
		if landed_t >= 0:
			out["min_up_after"] = minf(float(out["min_up_after"]), car.global_basis.y.y)
			if i - landed_t >= int(after_s * 60.0):
				out["slide_after"] = _slide_deg(car)
				break
		was_air = air
	return out


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	_box(Vector3(800.0, 1.0, 800.0), Vector3(0.0, -0.5, 0.0)) # ground

	# Rest height of the test sedan on flat ground.
	var probe := _sedan(Vector3(-300.0, 0.6, 0.0))
	await _settle(90)
	var rest_y := probe.global_position.y
	probe.queue_free()

	# --- Ramp: 15 deg at 60 km/h, straight ---
	var lip := _ramp(0.0, -30.0, RAMP_DEG)
	var car := _sedan(Vector3(0.0, 0.6, 0.0))
	await _settle(60)
	_launch(car, Vector3(0.0, rest_y, 0.0), 0.0, 74.0)
	var r := await _jump(car, rest_y, lip, 0.35, 0.0, 1.0)
	var v_lip := float(r["speed_lip_kmh"]) / KMH
	var expect_h := pow(v_lip * sin(deg_to_rad(RAMP_DEG)), 2.0) / (2.0 * G)
	r["expected_peak"] = expect_h
	_results["ramp"] = r
	var peak := float(r["peak_above_lip"])
	_check(v_lip > 50.0 / KMH, "car reached the ramp lip at %.0f km/h (needs 50+)" % (v_lip * KMH))
	_check(absf(peak - expect_h) <= 0.25 * expect_h, "15 deg ramp at %.0f km/h rose %.2f m above the lip (physics says %.2f, within 25%%)" % [v_lip * KMH, peak, expect_h])
	_check(float(r["min_up_after"]) > 0.7, "ramp jump lands wheels-down (up %.2f)" % float(r["min_up_after"]))
	car.queue_free()

	# --- Ramp: 15 deg at 100 km/h (the kerb limiter used to soften fast ramps) ---
	var flip := _ramp(-40.0, -40.0, RAMP_DEG)
	var fcar := _sedan(Vector3(-40.0, 0.6, 0.0))
	await _settle(60)
	_launch(fcar, Vector3(-40.0, rest_y, -10.0), 0.0, 116.0)
	var f := await _jump(fcar, rest_y, flip, 0.6, 0.0, 1.0)
	var fv := float(f["speed_lip_kmh"]) / KMH
	var fexp := pow(fv * sin(deg_to_rad(RAMP_DEG)), 2.0) / (2.0 * G)
	f["expected_peak"] = fexp
	_results["ramp_fast"] = f
	_check(fv > 80.0 / KMH, "car reached the fast ramp lip at %.0f km/h (needs 80+)" % (fv * KMH))
	_check(absf(float(f["peak_above_lip"]) - fexp) <= 0.25 * fexp, "15 deg ramp at %.0f km/h rose %.2f m above the lip (physics says %.2f, within 25%%)" % [fv * KMH, float(f["peak_above_lip"]), fexp])
	_check(float(f["min_up_after"]) > 0.7, "fast ramp jump lands wheels-down (up %.2f)" % float(f["min_up_after"]))
	fcar.queue_free()

	# --- Crest: 8 deg up then 8 deg down at 100 km/h ---
	var cx := 40.0
	var th := deg_to_rad(8.0)
	var up_len := 14.0
	var top_y := up_len * sin(th)
	_box(Vector3(8.0, 0.5, up_len), Vector3(cx, top_y * 0.5 - 0.25, -30.0 - up_len * 0.5 * cos(th)), th)
	var crest_z := -30.0 - up_len * cos(th)
	_box(Vector3(8.0, 0.5, up_len), Vector3(cx, top_y * 0.5 - 0.25, crest_z - up_len * 0.5 * cos(th)), -th)
	var ccar := _sedan(Vector3(cx, 0.6, 0.0))
	await _settle(60)
	_launch(ccar, Vector3(cx, rest_y, 0.0), 0.0, 104.0)
	var c := await _jump(ccar, rest_y, Vector3(cx, top_y, crest_z), 0.4, 0.0, 1.0)
	_results["crest"] = c
	_check(float(c["air_s"]) > 0.15, "a 100 km/h hill crest leaves the ground for %.2f s (needs 0.15+)" % float(c["air_s"]))
	_check(float(c["min_up_after"]) > 0.7, "hill crest lands wheels-down (up %.2f)" % float(c["min_up_after"]))
	ccar.queue_free()

	# --- Sideways off the ramp: car turned 30 deg to its path ---
	var slip_lip := _ramp(80.0, -30.0, RAMP_DEG)
	var scar := _sedan(Vector3(80.0, 0.6, 0.0))
	await _settle(60)
	_launch_off_lip(scar, slip_lip, rest_y, 30.0, 55.0)
	var s := await _jump(scar, rest_y, slip_lip, 0.0, 0.0, 1.0)
	_results["sideways"] = s
	_check(absf(float(s["slide_takeoff"])) > 12.0, "sideways car left the ramp still angled (%.0f deg)" % float(s["slide_takeoff"]))
	_check(absf(float(s["slide_land"]) - float(s["slide_takeoff"])) < 12.0, "car kept its angle in the air (%.0f -> %.0f deg)" % [float(s["slide_takeoff"]), float(s["slide_land"])])
	_check(float(s["min_up_air"]) > 0.55, "sideways jump stays near level in the air (up %.2f)" % float(s["min_up_air"]))
	_check(float(s["min_up_after"]) > 0.7, "sideways jump lands wheels-down (up %.2f)" % float(s["min_up_after"]))
	scar.queue_free()

	# --- Drift parts: the slide carries on after a sideways landing (stock for comparison) ---
	for which: String in ["drift", "stock"]:
		var x := 120.0 if which == "drift" else 160.0
		var dlip := _ramp(x, -30.0, RAMP_DEG)
		var dcar := await _drift_car(Vector3(x, 0.8, 0.0), ALL_DRIFT if which == "drift" else {})
		var drest := dcar.global_position.y
		# Drive up to speed on the flat first so the engine and gears are where a real run-up leaves them.
		for t in 60 * 8:
			if -dcar.linear_velocity.z * KMH > 55.0:
				break
			await _tick(dcar, 1.0, 0.0, false)
		_launch_off_lip(dcar, dlip, drest, 30.0, 55.0)
		# Full throttle, stick centred: the car's own countersteer help points the front wheels
		# along the slide, as a player holding a drift with the stick near the middle gets.
		var d := await _jump(dcar, drest, dlip, 1.0, 0.0, 0.5)
		_results["landing_" + which] = d
		if which == "drift":
			_check(bool(d["landed"]) and float(d["slide_after"]) * signf(float(d["slide_land"])) > 15.0, "drift car still slides the same way %.0f deg 0.5 s after landing at %.0f (needs 15+)" % [float(d["slide_after"]), float(d["slide_land"])])
			_check(float(d["min_up_after"]) > 0.7, "drift car lands sideways wheels-down (up %.2f)" % float(d["min_up_after"]))
		else:
			var dd: Dictionary = _results["landing_drift"]
			_check(float(dd["slide_after"]) * signf(float(dd["slide_land"])) > float(d["slide_after"]) * signf(float(d["slide_land"])) + 10.0,
				"drift parts keep the landing slide well past stock (%.0f vs %.0f deg)" % [float(dd["slide_after"]), float(d["slide_after"])])
		dcar.queue_free()
		await _settle(2)

	# --- Reverse entry: drift car, 60 km/h, full lock + handbrake, then throttle and countersteer ---
	var rcar := await _drift_car(Vector3(-120.0, 0.8, 0.0), ALL_DRIFT)
	var rrest := rcar.global_position.y
	_launch(rcar, Vector3(-120.0, rrest, 0.0), 0.0, 62.0)
	var peak_slide := 0.0
	var min_up := 1.0
	var swung := false
	var recovered_t := -1.0
	for i in 60 * 6:
		var sl := _slide_deg(rcar)
		peak_slide = maxf(peak_slide, absf(sl))
		if absf(sl) > 100.0:
			swung = true
		var phase_flick := (not swung) and i < 60 * 2
		if phase_flick:
			await _tick(rcar, 0.3, 1.0, i < 40)
		else:
			# Countersteer toward the slide and drive out.
			await _tick(rcar, 1.0, -signf(sl) if absf(sl) > 8.0 else 0.0, false)
			if swung and recovered_t < 0.0 and absf(_slide_deg(rcar)) < 30.0 and rcar.linear_velocity.length() > 3.0:
				recovered_t = float(i) / 60.0
		min_up = minf(min_up, rcar.global_basis.y.y)
	_results["reverse_entry"] = {"peak_slide": peak_slide, "recovered_s": recovered_t, "min_up": min_up, "end_speed_kmh": rcar.linear_velocity.length() * KMH}
	_check(peak_slide > 100.0, "reverse entry swings %.0f deg (needs past 100)" % peak_slide)
	_check(recovered_t > 0.0, "reverse entry recovers to under 30 deg with throttle and countersteer (at %.1f s)" % recovered_t)
	_check(min_up > 0.7, "reverse entry stays on its wheels (up %.2f)" % min_up)
	rcar.queue_free()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[JUMP] ", _results)
	if _failures == 0:
		print("PASS jump_audit: %d checks" % _checks)
	else:
		print("FAIL jump_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
