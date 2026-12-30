extends Node3D
## Task 1.8 helicopter (Will, 2026-12-21): tilt to move with momentum. Speed builds and fades
## instead of snapping to the stick; letting go coasts; pulling back stops it sooner; the body
## leans the way it is pushed; it holds height with no input; L1/R1 tilt it sideways.

var _failures := 0
var _checks := 0
var _r := {}
var _cmd := PawnInput.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _tick(h: HelicopterVehicle, pitch: float, strafe := 0.0) -> void:
	_cmd.reset()
	_cmd.move_vec = Vector2(0.0, -pitch) # stick forward is move_vec.y < 0
	_cmd.yaw = strafe
	h.apply_pawn_input(_cmd, 1.0 / 60.0)
	await get_tree().physics_frame


func _fwd_speed(h: HelicopterVehicle) -> float:
	var f := Vector3(sin(h._yaw), 0.0, cos(h._yaw))
	return Vector3(h.velocity.x, 0.0, h.velocity.z).dot(f)


func _heli(pos: Vector3) -> HelicopterVehicle:
	var h := VehicleSpawner.spawn(self, "helicopter", pos, 0.0) as HelicopterVehicle
	var d := Node3D.new()
	add_child(d)
	h.enter_seat(d)
	return h


## Will's PC replay (2026-12-22): stepping out of a running helicopter knocked the player down
## for 95 damage every time. A blade only strikes someone standing inside its sweep: the tail
## rotor at head height, the main rotor only when it is low enough to reach.
func _check_rotor_strikes() -> void:
	var h := VehicleSpawner.spawn(self, "helicopter", Vector3(320.0, 1.5, 0.0), 0.0) as HelicopterVehicle
	for i in 90:
		await get_tree().physics_frame
	var pilot := Node3D.new()
	add_child(pilot)
	h.enter_seat(pilot)
	for i in 120:
		await _tick(h, 0.0)
	var ground := h.global_position.y
	var out := h.exit_seat(pilot)
	pilot.global_position = out
	var someone := Node3D.new()
	add_child(someone)
	someone.global_position = out
	_check(not h.rotor_strikes(someone), "someone at the exit spot %s is outside every blade's sweep" % out)
	var tail := h._tail_rotor.global_position
	someone.global_position = Vector3(tail.x, ground, tail.z)
	_check(h.rotor_strikes(someone), "someone standing at the tail rotor is struck")
	pilot.global_position = Vector3(tail.x, ground, tail.z)
	_check(not h.rotor_strikes(pilot), "the pilot who just stepped out is not struck at once")
	h.queue_free()
	pilot.queue_free()
	someone.queue_free()


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false

	var h := _heli(Vector3(0.0, 200.0, 0.0))
	for i in 30:
		await _tick(h, 0.0)
	var y0 := h.global_position.y
	for i in 30:
		await _tick(h, 1.0)
	var v_half := _fwd_speed(h)
	var lean := h.tilt.x
	for i in 270:
		await _tick(h, 1.0)
	var v_top := _fwd_speed(h)
	_r["speed_0_5s"] = v_half
	_r["speed_5s"] = v_top
	_r["lean_deg"] = rad_to_deg(lean)
	_check(v_half < 0.4 * h.max_horiz_speed, "speed builds, not snaps: %.1f m/s after 0.5 s (top %.0f)" % [v_half, h.max_horiz_speed])
	_check(v_top > 0.75 * h.max_horiz_speed, "full forward stick reaches cruise (%.1f m/s after 5 s)" % v_top)
	_check(rad_to_deg(lean) > 5.0, "the body leans forward as it pulls away (%.0f deg)" % rad_to_deg(lean))
	_check(absf(h.global_position.y - y0) < 1.0, "it holds its height with no climb input (moved %.2f m)" % (h.global_position.y - y0))

	# Let go: it coasts. Same start, pull back: it stops sooner.
	var start_pos := h.global_position
	for i in 60:
		await _tick(h, 0.0)
	var coast_v := _fwd_speed(h)
	_r["coast_after_1s"] = coast_v
	_check(coast_v > 0.5 * v_top, "letting go coasts on (%.1f m/s 1 s later, from %.1f)" % [coast_v, v_top])
	var coast_stop := -1.0
	for i in 60 * 30:
		await _tick(h, 0.0)
		if _fwd_speed(h) < 1.0:
			coast_stop = float(i + 60) / 60.0
			break
	h.queue_free()
	var h2 := _heli(Vector3(300.0, 200.0, 0.0))
	for i in 300:
		await _tick(h2, 1.0)
	var flare_stop := -1.0
	for i in 60 * 30:
		await _tick(h2, -1.0 if _fwd_speed(h2) > 2.0 else 0.0)
		if _fwd_speed(h2) < 1.0:
			flare_stop = float(i) / 60.0
			break
	_r["coast_stop_s"] = coast_stop
	_r["flare_stop_s"] = flare_stop
	_check(coast_stop > 0.0 and flare_stop > 0.0 and flare_stop < coast_stop * 0.6, "pulling back stops it well before coasting does (%.1f s vs %.1f s)" % [flare_stop, coast_stop])

	# Sideways tilt on L1/R1.
	for i in 30:
		await _tick(h2, 0.0)
	var side0 := h2.global_position
	for i in 180:
		await _tick(h2, 0.0, 1.0)
	var right := Vector3(sin(h2._yaw), 0.0, cos(h2._yaw)).cross(Vector3.UP)
	var moved := (h2.global_position - side0).dot(right)
	_r["strafe_m"] = moved
	_check(moved > 5.0, "R1 tilts it sideways and it slides right (%.1f m in 3 s)" % moved)
	h2.queue_free()

	# Task 1.15: a hands-off hover drifts with a cross wind and settles near the wind's speed.
	WorldRegistry.wind_velocity = Vector3(8.0, 0.0, 0.0)
	var h3 := _heli(Vector3(-300.0, 200.0, 0.0))
	var w0 := h3.global_position.x
	for i in 600:
		await _tick(h3, 0.0)
	var wind_drift := h3.global_position.x - w0
	_r["wind_drift_10s_m"] = wind_drift
	_r["wind_speed_after_10s"] = h3.velocity.x
	_check(wind_drift > 15.0 and h3.velocity.x > 4.0 and h3.velocity.x < 8.5, "an 8 m/s wind carries a hands-off hover with it (%.0f m in 10 s, now %.1f m/s)" % [wind_drift, h3.velocity.x])
	h3.queue_free()

	# Demo play 2026-12-22: parked on the ground in the same wind, hands off, it stays put.
	var pad := StaticBody3D.new()
	var pcs := CollisionShape3D.new()
	var pbs := BoxShape3D.new()
	pbs.size = Vector3(60.0, 1.0, 60.0)
	pcs.shape = pbs
	pad.add_child(pcs)
	add_child(pad)
	pad.global_position = Vector3(300.0, -0.5, 0.0)
	var h4 := VehicleSpawner.spawn(self, "helicopter", Vector3(300.0, 1.5, 0.0), 0.0) as HelicopterVehicle
	for i in 90:
		await get_tree().physics_frame # settles onto the pad with nobody aboard
	var d4 := Node3D.new()
	add_child(d4)
	h4.enter_seat(d4)
	for i in 60:
		await _tick(h4, 0.0)
	var g0 := h4.global_position
	for i in 420:
		await _tick(h4, 0.0)
	var ground_slide := Vector2(h4.global_position.x - g0.x, h4.global_position.z - g0.z).length()
	_r["ground_slide_7s_m"] = ground_slide
	_check(ground_slide < 0.5, "a parked helicopter stays put in an 8 m/s wind (slid %.1f m in 7 s)" % ground_slide)
	# Lifting off: climb takes it off the skids, and then the wind carries it.
	for i in 240:
		_cmd.reset()
		_cmd.trigger_r = 1.0
		h4.apply_pawn_input(_cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	_check(h4.global_position.y > g0.y + 5.0, "it still lifts off from the ground (%.1f m up)" % (h4.global_position.y - g0.y))
	WorldRegistry.wind_velocity = Vector3.ZERO
	h4.queue_free()
	await _check_rotor_strikes()
	pad.queue_free()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[HELI] ", _r)
	if _failures == 0:
		print("PASS heli_feel_audit: %d checks" % _checks)
	else:
		print("FAIL heli_feel_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
