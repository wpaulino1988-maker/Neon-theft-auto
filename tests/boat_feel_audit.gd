extends Node3D
## Part 6 (Milestone 1 Task 1.6) boats on a flat test sea built in code: a stopped boat barely
## turns, a moving one turns without sliding sideways like on ice, the bow lifts while getting
## up to speed then levels, a jetski banks into turns, a dropped boat rights itself, and parked
## boats near the player settle and cost nothing.

var _failures := 0
var _checks := 0
var _r := {}


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _boat(kind: String, pos: Vector3) -> WatercraftVehicle:
	var b := WatercraftVehicle.new()
	b.craft_kind = kind
	b.model_id = ""
	b.position = pos
	add_child(b)
	var d := Node3D.new()
	add_child(d)
	b.driver = d
	b.can_sleep = false
	return b


func _drive(b: WatercraftVehicle, throttle: float, steer: float, ticks: int) -> void:
	var cmd := PawnInput.new()
	for i in ticks:
		cmd.throttle = throttle
		cmd.steer = steer
		b.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame


func _pitch_deg(b: Node3D) -> float:
	var f := b.global_basis.z
	return rad_to_deg(asin(clampf(f.y, -1.0, 1.0))) # + bow up (the hull faces +Z)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(9000.0, 40.0, 9000.0) # room for 40 s at 100 mph
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	await get_tree().physics_frame

	# Stopped speedboat, full rudder: should barely turn (no water flowing past the rudder).
	var b := _boat("speedboat", Vector3(0.0, 0.0, 0.0))
	await _drive(b, 0.0, 0.0, 120)
	await _drive(b, 0.0, 1.0, 60)
	var yaw_rate := absf(b.angular_velocity.y)
	_r["stopped_yaw_rate"] = yaw_rate
	_check(yaw_rate < 0.15, "a stopped boat barely turns on full rudder (%.2f rad/s)" % yaw_rate)
	# Will, 2026-12-22: "Yes, add it at 10 m" (the new speedboat; was 6.2 m).
	var sz: Vector3 = b.get("_size_m")
	_check(absf(sz.z - 10.0) < 0.6 and absf(sz.x - 2.4) < 0.4, "the speedboat is 10 m long and 2.4 m wide (%s)" % str(sz.snapped(Vector3.ONE * 0.1)))

	# Up to speed: the bow lifts while accelerating, then levels.
	var peak_pitch := 0.0
	var t_to_12 := -1.0
	var cmd := PawnInput.new()
	var at := {}
	for i in 2400: # 40 s: a real one needs about that long for its last few mph
		cmd.throttle = 1.0
		cmd.steer = 0.0
		b.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		if i == 299 or i == 599:
			at[(i + 1) / 60] = b.linear_velocity.length() * 2.237
		if t_to_12 < 0.0:
			peak_pitch = maxf(peak_pitch, _pitch_deg(b))
			if b.linear_velocity.length() >= 12.0:
				t_to_12 = float(i) / 60.0
	var cruise_pitch := absf(_pitch_deg(b))
	var cruise_speed := b.linear_velocity.length()
	_r["bow_peak_deg"] = peak_pitch
	_r["t_to_12_s"] = t_to_12
	_check(t_to_12 > 1.5 and t_to_12 < 4.0, "a speedboat takes 1.5-4 s to reach 12 m/s (%.1f s)" % t_to_12)
	_r["cruise_pitch_deg"] = cruise_pitch
	_r["cruise_speed"] = cruise_speed
	# Will, 2026-12-22: "Make this boat performance equal to real life or close to it". Real race
	# boats of this kind: about 48 mph at 5 s and 75 mph at 10 s (32 ft), 100 mph flat out (42 ft).
	_r["mph_5s_10s"] = at
	_check(absf(float(at[5]) - 48.0) < 5.0, "about 48 mph after 5 s (%.0f)" % at[5])
	_check(absf(float(at[10]) - 75.0) < 6.0, "about 75 mph after 10 s (%.0f)" % at[10])
	_check(cruise_speed * 2.237 > 95.0 and cruise_speed * 2.237 < 103.0, "about 100 mph flat out (%.0f)" % (cruise_speed * 2.237))
	_check(peak_pitch > 3.0 and peak_pitch < 15.0, "bow lifts 3-15 deg getting up to speed (%.1f)" % peak_pitch)
	_check(cruise_pitch < 4.0, "the hull levels once up to speed (%.1f deg)" % cruise_pitch)

	# Turning at speed: turns, and slides sideways at most a quarter of its forward speed.
	var worst_side := 0.0
	var turned := 0.0
	var h0 := b.global_basis.z
	for i in 120:
		cmd.throttle = 1.0
		cmd.steer = 1.0
		b.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		var fwd := b.global_basis.z
		var v := b.linear_velocity
		var fwd_spd := absf(v.dot(fwd))
		if fwd_spd > 3.0 and i > 30:
			worst_side = maxf(worst_side, absf(v.dot(b.global_basis.x)) / fwd_spd)
	turned = rad_to_deg(absf(h0.signed_angle_to(b.global_basis.z, Vector3.UP)))
	_r["turn_deg"] = turned
	_r["side_slip_ratio"] = worst_side
	_check(turned > 15.0, "full rudder at speed turns the boat (%.0f deg in 2 s)" % turned)
	# A hull this size can't pull much over 1 g sideways, however fast it goes.
	var side_g := b.linear_velocity.length() * absf(b.angular_velocity.y) / 9.81
	_r["turn_g"] = side_g
	_check(side_g > 0.4 and side_g < 1.3, "flat-out turn pulls 0.4-1.3 g (%.2f)" % side_g)
	_check(b.global_basis.y.y > 0.85, "it stays upright in a flat-out turn (up %.2f)" % b.global_basis.y.y)
	_check(worst_side < 0.25, "the boat grips the water in a turn (sideways %.0f%% of forward)" % (worst_side * 100.0))
	await _drive(b, -1.0, 0.0, 1500)
	var back := -b.linear_velocity.dot(b.global_basis.z)
	_r["reverse_mps"] = back
	_check(back > 2.0 and back < 7.0, "reverse is slow, as on a real boat (%.1f m/s)" % back)
	b.queue_free()

	# Flat out at the end of a round sea: nothing holds it back, and past the lip there is no water
	# (what happens next is edge_of_world_audit's).
	sea.edge_radius = 4300.0
	var far := _boat("speedboat", Vector3(0.0, -0.25, 3980.0))
	far.linear_velocity = Vector3(0.0, 0.0, 44.0)
	for i in 900:
		cmd.throttle = 1.0
		cmd.steer = 0.0
		far.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	_check(far.global_position.z > 4300.0 and far.global_position.y < -10.0, "a boat goes over the edge of the sea and falls (at %s)" % str(far.global_position.round()))
	far.queue_free()
	sea.edge_radius = 0.0

	# Jetski banks into its turns.
	var j := _boat("jetski", Vector3(200.0, 0.0, 0.0))
	await _drive(j, 1.0, 0.0, 180)
	var bank := 0.0
	for i in 90:
		cmd.throttle = 1.0
		cmd.steer = 1.0
		j.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		if i > 45:
			bank = maxf(bank, rad_to_deg(acos(clampf(j.global_basis.y.dot(Vector3.UP), -1.0, 1.0))))
	_r["jetski_bank_deg"] = bank
	_check(bank > 10.0 and bank < 35.0, "a jetski banks 10-35 deg in a turn (%.0f)" % bank)
	j.queue_free()

	# Dropped from 2 m: rights itself within 3 s.
	var dropped := _boat("speedboat", Vector3(-200.0, 2.0, 0.0))
	dropped.rotation = Vector3(0.0, 0.0, deg_to_rad(40.0))
	await _drive(dropped, 0.0, 0.0, 180)
	_r["drop_up_y"] = dropped.global_basis.y.y
	_check(dropped.global_basis.y.y > 0.95, "a dropped boat rights itself within 3 s (up %.2f)" % dropped.global_basis.y.y)
	dropped.queue_free()

	# Parked boat near the player: no driver, settles and sleeps.
	var parked := WatercraftVehicle.new()
	parked.craft_kind = "speedboat"
	parked.position = Vector3(0.0, 0.0, 300.0)
	add_child(parked)
	for i in 240:
		await get_tree().physics_frame
	_r["parked_sleeping"] = parked.sleeping
	_check(parked.sleeping or parked.freeze, "a parked boat settles and stops costing physics time")
	parked.queue_free()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[BOAT] ", _r)
	if _failures == 0:
		print("PASS boat_feel_audit: %d checks" % _checks)
	else:
		print("FAIL boat_feel_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
