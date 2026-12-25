extends Node3D
## Part 4 (Milestone 1 Task 1.4) crashes and kerbs, with fixtures built in code (no art):
## a 30 km/h kerb strike doesn't launch the car, a 60 km/h wall hit stops it hard without a
## pinball spin, drops from the guard-rail heights land wheels-down, and a bike rides over a kerb.

const KMH := 3.6
var _failures := 0
var _checks := 0
var _results := {}


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(size: Vector3, pos: Vector3) -> StaticBody3D:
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
	return b


func _car(pos: Vector3) -> CarVehicle:
	var car := CarVehicle.new()
	car.model_id = ""
	car.style = "sedan"
	car.position = pos
	add_child(car)
	car.driver = _dummy_driver() # a seated driver, so the car isn't parked with its brakes on
	return car


func _dummy_driver() -> Node3D:
	var d := Node3D.new()
	add_child(d)
	return d


func _settle(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	_box(Vector3(400.0, 1.0, 400.0), Vector3(0.0, -0.5, 0.0)) # ground

	# --- Kerb: 0.15 m high, hit straight on at 30 km/h ---
	_box(Vector3(12.0, 0.15, 2.0), Vector3(0.0, 0.075, 20.0))
	var car := _car(Vector3(0.0, 0.6, 0.0))
	await _settle(90)
	var rest_y := car.global_position.y
	car.linear_velocity = Vector3(0.0, 0.0, 30.0 / KMH) # +Z is the car's forward
	var max_rise := 0.0
	for i in 240:
		await get_tree().physics_frame
		max_rise = maxf(max_rise, car.global_position.y - rest_y)
	_results["kerb_rise_m"] = max_rise
	_check(max_rise < 0.3, "a 30 km/h kerb lifts the car %.2f m (must stay under 0.3)" % max_rise)
	car.queue_free()

	# --- Wall: 60 km/h straight into a wall ---
	_box(Vector3(20.0, 4.0, 1.0), Vector3(60.0, 2.0, 30.0))
	var wcar := _car(Vector3(60.0, 0.6, 0.0))
	await _settle(90)
	var heading0 := wcar.global_basis.z
	wcar.linear_velocity = Vector3(0.0, 0.0, 60.0 / KMH)
	var pre_speed := 60.0 / KMH
	var yaw_total := 0.0
	var prev_h := heading0
	var min_after := 999.0
	var hit := false
	for i in 300:
		await get_tree().physics_frame
		var h := wcar.global_basis.z
		yaw_total += prev_h.signed_angle_to(h, Vector3.UP)
		prev_h = h
		if wcar.global_position.z > 26.0:
			hit = true
		if hit:
			min_after = minf(min_after, wcar.linear_velocity.length())
	var lost := 1.0 - minf(min_after, pre_speed) / pre_speed
	_results["wall_speed_lost"] = lost
	_results["wall_yaw_deg"] = rad_to_deg(yaw_total)
	_check(hit and lost >= 0.7, "a 60 km/h wall hit cuts %.0f%% of the speed (needs 70%%+)" % (lost * 100.0))
	_check(absf(rad_to_deg(yaw_total)) < 180.0, "a wall hit turns the car %.0f deg (must stay under 180)" % rad_to_deg(yaw_total))
	wcar.queue_free()

	# --- Drops at the guard-rail heights, rolling off a ledge at 40 km/h ---
	for hgt: float in [1.5, 3.0, 5.0]:
		var x := 120.0 + hgt * 20.0
		_box(Vector3(8.0, hgt, 30.0), Vector3(x, hgt * 0.5, 0.0))
		var dcar := _car(Vector3(x, hgt + 0.6, -12.0))
		await _settle(90)
		dcar.linear_velocity = Vector3(0.0, 0.0, 40.0 / KMH)
		await _settle(300)
		var up_y := dcar.global_basis.y.y
		_results["drop_%.1f_up_y" % hgt] = up_y
		_check(up_y > 0.7, "rolling off a %.1f m drop lands wheels-down (up %.2f)" % [hgt, up_y])
		dcar.queue_free()

	# --- Bike over the kerb at 30 km/h ---
	_box(Vector3(12.0, 0.15, 2.0), Vector3(-60.0, 0.075, 20.0))
	var bike := BikeVehicle.new()
	bike.model_id = ""
	bike.position = Vector3(-60.0, 0.6, 0.0)
	add_child(bike)
	bike.driver = _dummy_driver()
	await _settle(90)
	bike.linear_velocity = Vector3(0.0, 0.0, 30.0 / KMH)
	var bike_min_up := 1.0
	for i in 200:
		await get_tree().physics_frame
		bike_min_up = minf(bike_min_up, bike.global_basis.y.y)
	_results["bike_kerb_min_up"] = bike_min_up
	_check(bike_min_up > 0.64, "a bike over a 30 km/h kerb stays upright (up %.2f)" % bike_min_up)
	bike.queue_free()

	# --- Squeezed by a kinematic car (demo play 2026-12-22: 44 m/s sideways) ---
	var scar := _car(Vector3(120.0, 0.6, 0.0))
	await _settle(60)
	var kin := CharacterBody3D.new()
	kin.collision_layer = PhysicsLayers.VEHICLE
	var kcs := CollisionShape3D.new()
	var kbs := BoxShape3D.new()
	kbs.size = Vector3(2.0, 1.4, 4.5)
	kcs.shape = kbs
	kin.add_child(kcs)
	add_child(kin)
	kin.global_position = Vector3(122.4, 0.8, 0.0)
	await _settle(2)
	scar.linear_velocity = Vector3(-44.0, 0.0, 0.0) # the kick a solver gives out of a squeeze
	await get_tree().physics_frame
	var squeeze_v := Vector2(scar.linear_velocity.x, scar.linear_velocity.z).length()
	_results["squeeze_mps"] = squeeze_v
	_check(squeeze_v <= CarImpactResponse.MAX_HV_GAIN_PER_TICK + 1.0, "a car squeezed by a kinematic car leaves at %.1f m/s (cap %.0f)" % [squeeze_v, CarImpactResponse.MAX_HV_GAIN_PER_TICK])
	kin.queue_free()
	scar.queue_free()
	var fcar := _car(Vector3(160.0, 0.6, 0.0))
	await _settle(60)
	fcar.linear_velocity = Vector3(0.0, 0.0, 30.0)
	await get_tree().physics_frame
	_check(fcar.linear_velocity.length() > 25.0, "a speed set by code with no kinematic car near is kept (%.1f m/s)" % fcar.linear_velocity.length())
	fcar.queue_free()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[CRASH] ", _results)
	if _failures == 0:
		print("PASS crash_audit: %d checks" % _checks)
	else:
		print("FAIL crash_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
