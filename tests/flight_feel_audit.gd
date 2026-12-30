extends Node3D
## Part 7 (Milestone 1 Task 1.7) planes, with fixtures built in code (no art):
## climbs cost speed and dives gain it; a slow full pull stalls (nose drops, flag set) and
## recovers by itself once the stick is let go; the prop plane takes off slower than the
## airliner; the F-22 and Spitfire loop and roll; the airliner stops at 60 deg of bank; letting
## go of the stick levels the wings; a gentle landing does no harm; every aircraft leaves the
## ground within 300 m; the chase camera stays upright and behind the plane through a loop.

const AIRCRAFT := ["airliner_787", "global_6000_jet", "prop_plane", "f22_raptor", "supermarine_spitfire"]

var _failures := 0
var _checks := 0
var _r := {}
var _cmd := PawnInput.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ground() -> void:
	var b := StaticBody3D.new()
	b.collision_layer = PhysicsLayers.STATIC
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4000.0, 1.0, 4000.0)
	cs.shape = bs
	b.add_child(cs)
	add_child(b)
	b.global_position = Vector3(0.0, -0.5, 0.0)


func _plane(id: String, pos: Vector3) -> PlaneVehicle:
	var p := VehicleSpawner.spawn(self, id, pos, 0.0) as PlaneVehicle
	var d := Node3D.new()
	add_child(d)
	p.enter_seat(d)
	return p


## Puts the plane in the air at pos, facing +Z, pitched by pitch_deg, flying at speed along the nose.
func _airborne(p: PlaneVehicle, pos: Vector3, speed: float, pitch_deg := 0.0, bank_deg := 0.0) -> void:
	var b := Basis.from_euler(Vector3(-deg_to_rad(pitch_deg), 0.0, -deg_to_rad(bank_deg)))
	p.global_transform = Transform3D(b, pos)
	p.flight.basis = b
	p.flight.velocity = b.z * speed
	p.flight.stalled = false
	p.flight.roll_rate = 0.0
	p.flight.on_ground = false
	p.velocity = p.flight.velocity


func _fly(p: PlaneVehicle, throttle: float, roll: float, pitch: float, ticks: int) -> void:
	for i in ticks:
		await _tick(p, throttle, roll, pitch)


func _tick(p: PlaneVehicle, throttle: float, roll: float, pitch: float) -> void:
	_cmd.reset()
	_cmd.steer = roll
	_cmd.move_vec = Vector2(0.0, pitch)
	p.throttle = throttle
	p.apply_pawn_input(_cmd, 1.0 / 60.0)
	await get_tree().physics_frame


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = false
	_ground()

	# --- Climb costs speed, dive gains it (F-22, 70 m/s, constant part throttle) ---
	var p := _plane("f22_raptor", Vector3(0.0, 800.0, 0.0))
	_airborne(p, Vector3(0.0, 800.0, 0.0), 70.0, 30.0)
	await _fly(p, 0.5, 0.0, 0.0, 180)
	var climb_v := p.flight.velocity.length()
	_airborne(p, Vector3(0.0, 800.0, 0.0), 70.0, -30.0)
	await _fly(p, 0.5, 0.0, 0.0, 180)
	var dive_v := p.flight.velocity.length()
	_r["climb_speed_after_3s"] = climb_v
	_r["dive_speed_after_3s"] = dive_v
	_check(climb_v < 66.0, "a 30 deg climb at part throttle loses speed (70 -> %.1f m/s)" % climb_v)
	_check(dive_v > 74.0, "a 30 deg dive gains speed (70 -> %.1f m/s)" % dive_v)
	p.queue_free()

	# --- Stall: prop plane, slow, full nose-up; then let go ---
	var sp := _plane("prop_plane", Vector3(200.0, 600.0, 0.0))
	_airborne(sp, Vector3(200.0, 600.0, 0.0), 17.0, 5.0)
	var stalled := false
	var peak_pitch := -99.0
	var pitch_held := 99.0 # lowest nose in the 1.5 s after the stall starts, stick still held back
	var stall_t := -1
	for i in 150:
		await _tick(sp, 0.3, 0.0, 1.0)
		if not stalled and (sp.flight.stalled or bool(sp.get_telemetry().get("stalled", false))):
			stalled = true
			stall_t = i
		if not stalled:
			peak_pitch = maxf(peak_pitch, rad_to_deg(sp.flight.pitch()))
		elif i - stall_t <= 90:
			pitch_held = minf(pitch_held, rad_to_deg(sp.flight.pitch()))
	var recovered_t := -1.0
	for i in 60 * 6:
		await _tick(sp, 0.6, 0.0, 0.0)
		if not sp.flight.stalled and recovered_t < 0.0:
			recovered_t = float(i) / 60.0
	_r["stall"] = {"stalled": stalled, "peak_pitch": peak_pitch, "lowest_after_stall": pitch_held, "recovered_s": recovered_t}
	_check(stalled, "a slow full pull stalls the prop plane (warning flag set)")
	_check(pitch_held < peak_pitch - 5.0, "a stalled nose drops by itself while the stick is held back (peak %.0f, now %.0f deg)" % [peak_pitch, pitch_held])
	_check(recovered_t >= 0.0 and recovered_t <= 4.0, "letting go recovers from the stall within 4 s (%.1f s)" % recovered_t)
	sp.queue_free()

	# --- Takeoff rolls (full throttle from rest, nose up once rolling fast) ---
	var rolls := {}
	var x := -1200.0
	for id: String in AIRCRAFT:
		var tp := _plane(id, Vector3(x, 3.0, -1500.0))
		for i in 90:
			await _tick(tp, 0.0, 0.0, 0.0)
		var start := tp.global_position
		var lift_d := -1.0
		for i in 60 * 30:
			var spd := tp.flight.velocity.length()
			var prof := FlightModel.profile(id)
			await _tick(tp, 1.0, 0.0, 1.0 if spd > float(prof["takeoff_mps"]) * 0.85 else 0.0)
			if tp.global_position.y > start.y + 3.0:
				lift_d = Vector2(tp.global_position.x - start.x, tp.global_position.z - start.z).length()
				break
		rolls[id] = lift_d
		_check(lift_d > 0.0 and lift_d < 300.0, "%s leaves the ground within 300 m (took %.0f m)" % [id, lift_d])
		tp.queue_free()
		x += 300.0
	_r["takeoff_roll_m"] = rolls
	_check(float(FlightModel.profile("prop_plane")["takeoff_mps"]) < float(FlightModel.profile("airliner_787")["takeoff_mps"]),
		"the prop plane takes off slower than the airliner")

	# --- Loops and rolls (F-22, Spitfire), bank limit (airliner) ---
	for id: String in ["f22_raptor", "supermarine_spitfire"]:
		var lp := _plane(id, Vector3(600.0, 900.0, 0.0))
		_airborne(lp, Vector3(600.0, 900.0, 0.0), float(FlightModel.profile(id)["max_mps"]) * 0.85)
		var pitched := 0.0
		var prev_fwd := lp.flight.basis.z
		for i in 60 * 12:
			await _tick(lp, 1.0, 0.0, 1.0)
			var f := lp.flight.basis.z
			pitched += prev_fwd.signed_angle_to(f, -lp.flight.basis.x)
			prev_fwd = f
			if pitched >= TAU:
				break
		_airborne(lp, Vector3(600.0, 900.0, 0.0), float(FlightModel.profile(id)["max_mps"]) * 0.85)
		var rolled := 0.0
		var prev_up := lp.flight.basis.y
		for i in 60 * 6:
			await _tick(lp, 1.0, 1.0, 0.0)
			var u := lp.flight.basis.y
			rolled += prev_up.signed_angle_to(u, -lp.flight.basis.z)
			prev_up = u
			if rolled >= TAU:
				break
		_r[id + "_loop_deg"] = rad_to_deg(pitched)
		_r[id + "_roll_deg"] = rad_to_deg(rolled)
		_check(pitched >= TAU * 0.99, "%s completes a loop (%.0f deg)" % [id, rad_to_deg(pitched)])
		_check(rolled >= TAU * 0.99, "%s completes a roll (%.0f deg)" % [id, rad_to_deg(rolled)])
		lp.queue_free()
	var ap := _plane("airliner_787", Vector3(900.0, 900.0, 0.0))
	_airborne(ap, Vector3(900.0, 900.0, 0.0), 70.0)
	var max_bank := 0.0
	for i in 60 * 4:
		await _tick(ap, 0.8, 1.0, 0.0)
		max_bank = maxf(max_bank, absf(rad_to_deg(ap.flight.roll())))
	_r["airliner_max_bank"] = max_bank
	_check(max_bank <= 61.0, "the airliner can't bank past 60 deg (%.0f)" % max_bank)

	# --- Letting go levels the wings (prop plane from 50 deg) ---
	var wp := _plane("prop_plane", Vector3(1200.0, 700.0, 0.0))
	_airborne(wp, Vector3(1200.0, 700.0, 0.0), 45.0, 0.0, 50.0)
	var level_t := -1.0
	for i in 60 * 4:
		await _tick(wp, 0.6, 0.0, 0.0)
		if absf(rad_to_deg(wp.flight.roll())) < 5.0:
			level_t = float(i) / 60.0
			break
	_r["wings_level_s"] = level_t
	_check(level_t >= 0.0 and level_t <= 3.0, "letting go levels the wings within 3 s (%.1f s)" % level_t)
	wp.queue_free()

	# --- Gentle landing: 3 m/s sink keeps the plane whole ---
	var gp := _plane("prop_plane", Vector3(-600.0, 6.0, 600.0))
	_airborne(gp, Vector3(-600.0, 6.0, 600.0), 26.0, -6.0) # nose 6 deg down: about 2.7 m/s sink

	var hp0 := gp.hp
	var landed := false
	for i in 60 * 5:
		await _tick(gp, 0.2, 0.0, 0.0)
		landed = landed or gp.is_on_floor()
	_r["landing"] = {"landed": landed, "hp_lost": hp0 - gp.hp, "wrecked": gp.wrecked, "up_y": gp.global_basis.y.y}
	_check(landed and gp.hp >= hp0 and not gp.wrecked and gp.global_basis.y.y > 0.95, "a 3 m/s sink landing keeps the plane whole and level")
	gp.queue_free()

	# --- Chase camera through a loop: upright, behind the plane, no flip jumps ---
	var cp := _plane("f22_raptor", Vector3(-1500.0, 900.0, 900.0))
	_airborne(cp, Vector3(-1500.0, 900.0, 900.0), 100.0)
	var rig := CameraRig.new()
	add_child(rig)
	GameSession.camera_rig = rig
	GameSession.active_pawn = cp
	await get_tree().process_frame
	rig._on_pawn_changed(cp)
	rig._orbit_idle_timer = 99.0
	for i in 60:
		await _tick(cp, 0.8, 0.0, 0.0)
	var frames := 0
	var behind := 0
	var upright := true
	var max_jump := 0.0
	var prev_yaw := rig.yaw
	var looped := 0.0
	var pf := cp.flight.basis.z
	for i in 60 * 10:
		await _tick(cp, 1.0, 0.0, 1.0)
		await get_tree().process_frame
		var cam := rig.get_camera()
		frames += 1
		upright = upright and cam.global_basis.y.y > 0.3
		var to_plane := cp.global_position - cam.global_position
		if to_plane.normalized().dot(cp.flight.basis.z) > 0.0:
			behind += 1
		max_jump = maxf(max_jump, absf(wrapf(rig.yaw - prev_yaw, -PI, PI)))
		prev_yaw = rig.yaw
		looped += pf.signed_angle_to(cp.flight.basis.z, -cp.flight.basis.x)
		pf = cp.flight.basis.z
		if looped >= TAU:
			break
	var behind_frac := float(behind) / maxf(1.0, float(frames))
	_r["camera"] = {"frames": frames, "behind_frac": behind_frac, "upright": upright, "max_yaw_jump_rad": max_jump, "loop_deg": rad_to_deg(looped)}
	_check(upright, "the chase camera stays upright through a loop")
	_check(behind_frac >= 0.8, "the chase camera stays behind the plane through a loop (%.0f%% of frames)" % (behind_frac * 100.0))
	_check(max_jump < 0.35, "the chase camera never jumps more than 20 deg in a frame (%.2f rad)" % max_jump)

	# Task 1.15: a cross wind carries a level plane sideways; still air doesn't.
	var drift := {}
	for w in [0.0, 10.0]:
		WorldRegistry.wind_velocity = Vector3(w, 0.0, 0.0)
		var wind_plane := _plane("prop_plane", Vector3(4000.0 + w * 50.0, 400.0, 0.0))
		_airborne(wind_plane, wind_plane.global_position, 50.0)
		var x0 := wind_plane.global_position.x
		await _fly(wind_plane, 0.7, 0.0, 0.0, 180)
		drift[w] = wind_plane.global_position.x - x0
		wind_plane.queue_free()
	WorldRegistry.wind_velocity = Vector3.ZERO
	_r["wind_drift_m"] = drift
	_check(absf(drift[0.0]) < 2.0, "in still air a level plane holds its line (%.1f m sideways in 3 s)" % drift[0.0])
	_check(drift[10.0] > 20.0, "a 10 m/s cross wind carries the plane sideways (%.1f m in 3 s)" % drift[10.0])

	# Task 1.11: only a low, moving, airborne plane scares people.
	var fp := _plane("prop_plane", Vector3(5000.0, 20.0, 0.0))
	_airborne(fp, fp.global_position, 40.0)
	var low := PedestrianManager.low_flyover(fp)
	fp.global_position.y = 200.0
	var high := PedestrianManager.low_flyover(fp)
	fp.flight.on_ground = true
	fp.global_position.y = 2.0
	var taxi := PedestrianManager.low_flyover(fp)
	fp.queue_free()
	_check(low and not high and not taxi, "a plane passing under 30 m scares people; high up or on the runway it doesn't (low %s, high %s, taxi %s)" % [low, high, taxi])

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[FLIGHT] ", _r)
	if _failures == 0:
		print("PASS flight_feel_audit: %d checks" % _checks)
	else:
		print("FAIL flight_feel_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
