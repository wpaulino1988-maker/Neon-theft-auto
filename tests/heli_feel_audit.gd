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
	WorldRegistry.wind_velocity = Vector3.ZERO
	h3.queue_free()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[HELI] ", _r)
	if _failures == 0:
		print("PASS heli_feel_audit: %d checks" % _checks)
	else:
		print("FAIL heli_feel_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
