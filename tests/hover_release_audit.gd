extends Node3D
## AIR-003. Drive the real vehicle input path at the physics rate.
const DT := 1.0 / 60.0
var failures := 0
var checks := 0
var pilot := Node3D.new()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("AIR003 " + msg)

func _spawn(key: String) -> PlaneVehicle:
	var plane := VehicleSpawner.spawn(self, key, Vector3(0,200,0), 0.0) as PlaneVehicle
	plane.enter_seat(pilot)
	GameSession.set_active_pawn(plane)
	return plane

func _retire(plane: PlaneVehicle) -> void:
	plane.exit_seat(pilot)
	GameSession.set_active_pawn(null)
	plane.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

func _idle(speed: float) -> void:
	var hover := _spawn("merc_hovercar")
	hover._speed = speed
	hover.velocity = Vector3.BACK * speed
	var cmd := PawnInput.new()
	var drift := 0.0
	var highest := 0.0
	for tick in 180:
		hover.apply_pawn_input(cmd,DT)
		drift = maxf(drift,absf(hover.position.y - 200.0))
		highest = maxf(highest,hover.velocity.length())
		await get_tree().physics_frame
	print("AIR003 idle speed=",speed," max drift=",drift," peak=",highest)
	check(drift < 0.05 and not hover.is_on_floor(), "airborne neutral holds altitude at %s" % speed)
	check(highest <= speed + 0.001, "neutral does not add speed at %s" % speed)
	await _retire(hover)

func _release(keyboard: bool, braking: bool) -> float:
	var hover := _spawn("merc_hovercar")
	var cmd := PawnInput.new()
	cmd.sprint = keyboard
	cmd.trigger_r = 0.0 if keyboard else 1.0
	for tick in 90:
		hover.apply_pawn_input(cmd,DT)
		await get_tree().physics_frame
	var before := hover.velocity.length()
	var height := hover.position.y
	check(8.0 < before and before < 12.1, "gentle pickup past takeoff speed in 1.5 seconds")
	cmd.reset()
	if braking:
		cmd.trigger_l = 1.0
	var previous := before
	var max_gain := -INF
	var first := 0.0
	var drift := 0.0
	for tick in 45:
		hover.apply_pawn_input(cmd,DT)
		var now := hover.velocity.length()
		if tick == 0:
			first = now
		max_gain = maxf(max_gain,now - previous)
		drift = maxf(drift,absf(hover.position.y-height))
		previous = now
		await get_tree().physics_frame
	print("AIR003 keyboard=",keyboard," brake=",braking," speed=",before," first=",first," final=",previous," max gain=",max_gain," drift=",drift)
	check(first <= before + 0.001, "no first-tick acceleration on release")
	check(max_gain <= 0.001 and previous < before, "released power reduces speed monotonically")
	check(drift < 0.05, "level coast holds altitude")
	await _retire(hover)
	return previous

func _plane(keyboard: bool) -> void:
	var plane := _spawn("supermarine_spitfire")
	var cmd := PawnInput.new()
	cmd.sprint = keyboard
	cmd.trigger_r = 0.0 if keyboard else 1.0
	for tick in 30:
		plane.apply_pawn_input(cmd,DT)
		await get_tree().physics_frame
	var lever := plane.throttle
	cmd.reset()
	for tick in 30:
		plane.apply_pawn_input(cmd,DT)
		await get_tree().physics_frame
	check(lever > 0.1 and is_equal_approx(plane.throttle, lever), "fixed-wing lever retained keyboard=%s" % keyboard)
	await _retire(plane)

func _climb_release() -> void:
	var hover := _spawn("merc_hovercar")
	var cmd := PawnInput.new()
	cmd.trigger_r = 1.0
	cmd.move_vec.y = 1.0
	for tick in 90:
		hover.apply_pawn_input(cmd, DT)
		await get_tree().physics_frame
	var altitude := hover.position.y
	check(altitude > 201.0, "powered climb works")
	cmd.reset()
	for tick in 180:
		hover.apply_pawn_input(cmd, DT)
		await get_tree().physics_frame
	check(absf(hover.position.y - altitude) < 0.05 and hover.velocity.is_zero_approx(), "release in a climb settles into stationary hover")
	cmd.trigger_r = 1.0
	cmd.trigger_l = 1.0
	cmd.sprint = true
	hover.apply_pawn_input(cmd, DT)
	check(hover.velocity.is_zero_approx() and hover.throttle == 0.0, "braking overrides held power")
	await _retire(hover)

func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	add_child(pilot)
	await get_tree().physics_frame
	await _idle(0.0)
	await _idle(4.0)
	await _release(true,false)
	var coast := await _release(false,false)
	var brake := await _release(false,true)
	check(brake < coast - 0.1,"L2 stops faster than neutral")
	await _plane(true)
	await _plane(false)
	await _climb_release()
	check(checks == 22,"all conditions exercised")
	if failures == 0:
		print("PASS hover_release_audit: %d checks" % checks)
	else:
		print("FAIL hover_release_audit: %d of %d" % [failures,checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)
