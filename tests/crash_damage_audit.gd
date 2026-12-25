extends Node3D
## Crashes cost cars and bikes health (Will, 2026-12-22): 3.5% of full health for every m/s of
## horizontal speed lost above 6 m/s, once per hit, only with someone in the seat. Braking, kerbs,
## landings, water, teleports, resets, locks and getting in or out cost nothing.
## Fixtures are built in code (no art).

const EXPECTED_CHECKS := 80
const KMH := 3.6
const STEP := 1.0 / 60.0
const PER_MPS := 0.035
const FREE_MPS := 6.0

var _failures := 0
var _checks := 0
var _r := {}
var _cmd := PawnInput.new()
var _lane := 0.0 # every case gets its own strip of ground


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
	b.add_to_group(&"Road")
	return b


func _dummy() -> Node3D:
	var d := Node3D.new()
	add_child(d)
	return d


func _next_lane() -> float:
	_lane += 25.0
	return _lane - 750.0


## A settled vehicle with a driver. Cars drive towards -Z, bikes towards +Z.
func _make(bike: bool, pos: Vector3, seated := true) -> RigidBody3D:
	var v: RigidBody3D
	if bike:
		v = BikeVehicle.new()
	else:
		v = CarVehicle.new()
		v.set("style", "sedan")
	v.set("model_id", "")
	v.position = pos + Vector3.UP * 0.6
	add_child(v)
	if seated:
		v.call("enter_seat", _dummy())
	_cmd.reset()
	await _run(v, 60)
	_check(_lost(v) == 0.0, "a %s set down on the ground is unhurt" % ("bike" if bike else "car"))
	return v


func _run(v: Node3D, n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		v.call("apply_pawn_input", _cmd, STEP)


func _lost(v: Node3D) -> float:
	return 1.0 - float(v.get("hp")) / float(v.get("max_hp"))


func _flat(v: RigidBody3D) -> float:
	return Vector2(v.linear_velocity.x, v.linear_velocity.z).length()


## Drives a vehicle into a wall. Returns [health share lost, times health fell, speed before,
## lowest speed in the hit].
func _wall(bike: bool, kmh: float, seated := true, turn_deg := 0.0) -> Array:
	var x := _next_lane()
	var fwd := 1.0 if bike else -1.0
	var v: RigidBody3D = await _make(bike, Vector3(x, 0.0, 0.0), seated)
	var wall := _box(Vector3(24.0, 4.0, 1.0), Vector3(x, 2.0, fwd * (2.0 if bike else 3.0) + (fwd * 3.0 if turn_deg != 0.0 else 0.0)))
	wall.rotation.y = deg_to_rad(turn_deg)
	await _run(v, 2)
	v.sleeping = false
	v.linear_velocity = Vector3(0.0, 0.0, fwd * kmh / KMH)
	var falls := 0
	var hp: float = v.get("hp")
	var before := kmh / KMH
	var low := before
	var prev := before
	for i in 90:
		await _run(v, 1)
		var s := _flat(v)
		if low == kmh / KMH and prev - s > 1.0:
			before = prev
			low = s
		if low < before:
			low = minf(low, s)
		prev = s
		if float(v.get("hp")) < hp:
			falls += 1
			hp = v.get("hp")
	var out := [_lost(v), falls, before, low]
	_r["%s %d km/h%s%s" % ["bike" if bike else "car", roundi(kmh), "" if seated else " empty", "" if turn_deg == 0.0 else " at %d deg" % roundi(90.0 - turn_deg)]] = "%.0f%% in %d (%.1f to %.1f m/s)" % [out[0] * 100.0, falls, before, low]
	v.queue_free()
	return out


func _near(got: float, want: float, tol: float) -> bool:
	return absf(got - want) <= tol


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	_box(Vector3(2000.0, 1.0, 2000.0), Vector3(0.0, -0.5, 0.0))

	await _audit_walls()
	await _audit_long_contact()
	await _audit_driving(false)
	await _audit_driving(true)
	await _audit_moves(false)
	await _audit_moves(true)
	await _audit_pause(false)
	await _audit_pause(true)
	await _audit_race_grid()
	await _audit_water()
	await _audit_bike_down()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran" % [_checks + 1, EXPECTED_CHECKS])
	for k: String in _r:
		print("[CRASH DAMAGE] %s: %s" % [k, _r[k]])
	if _failures == 0:
		print("PASS crash_damage_audit: %d checks" % _checks)
	else:
		print("FAIL crash_damage_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_walls() -> void:
	var c60: Array = await _wall(false, 60.0)
	_check(_near(c60[0], 0.37, 0.06), "a car hitting a wall at 60 km/h loses about 37%% (%.0f%%)" % (c60[0] * 100.0))
	_check(c60[1] == 1, "a wall hit counts once (%d)" % c60[1])
	var c100: Array = await _wall(false, 100.0)
	_check(_near(c100[0], 0.76, 0.08), "a car hitting a wall at 100 km/h loses about 76%% (%.0f%%)" % (c100[0] * 100.0))
	_check(c100[1] == 1, "a 100 km/h hit counts once (%d)" % c100[1])
	var c140: Array = await _wall(false, 140.0)
	_check(c140[0] >= 1.0, "a car hitting a wall at 140 km/h is wrecked (%.0f%%)" % (c140[0] * 100.0))
	var b60: Array = await _wall(true, 60.0)
	_check(_near(b60[0], 0.37, 0.08), "a bike hitting a wall at 60 km/h loses about 37%% (%.0f%%)" % (b60[0] * 100.0))
	_check(b60[1] == 1, "a bike's wall hit counts once (%d)" % b60[1])
	var c15: Array = await _wall(false, 15.0)
	_check(c15[0] == 0.0, "a 15 km/h bump costs a car nothing (%.0f%%)" % (c15[0] * 100.0))
	var b15: Array = await _wall(true, 15.0)
	_check(b15[0] == 0.0, "a 15 km/h bump costs a bike nothing (%.0f%%)" % (b15[0] * 100.0))
	var empty: Array = await _wall(false, 80.0, false)
	_check(empty[0] == 0.0, "an empty car takes no crash damage (%.0f%%)" % (empty[0] * 100.0))
	var c80: Array = await _wall(false, 80.0) # more figures for the report
	var c125: Array = await _wall(false, 125.0)
	var b100: Array = await _wall(true, 100.0)
	_check(c80[0] > c60[0] and c80[0] < c100[0] and c125[0] > c100[0] and b100[0] > b60[0], "a faster hit costs more")
	var glance: Array = await _wall(false, 100.0, true, 75.0)
	_check(glance[0] < c100[0] * 0.6, "a glancing hit costs far less than a square one (%.0f%%)" % (glance[0] * 100.0))


## A hit that takes 5 steps to stop the car (3 m/s each) is one hit of 15 m/s.
func _audit_long_contact() -> void:
	for bike: bool in [false, true]:
		var v: RigidBody3D = await _make(bike, Vector3(_next_lane(), 0.0, 0.0))
		var fwd := 1.0 if bike else -1.0
		v.linear_velocity = Vector3(0.0, 0.0, fwd * 20.0)
		await _run(v, 3)
		var falls := 0
		var hp: float = v.get("hp")
		for i in 40:
			if i < 5:
				v.linear_velocity.z -= fwd * 3.0
			await _run(v, 1)
			if float(v.get("hp")) < hp:
				falls += 1
				hp = v.get("hp")
		var what := "bike" if bike else "car"
		_r["%s 15 m/s lost over 5 steps" % what] = "%.0f%% in %d" % [_lost(v) * 100.0, falls]
		_check(falls == 1, "a %s's hit spread over 5 steps counts once (%d)" % [what, falls])
		_check(_near(_lost(v), (15.0 - FREE_MPS) * PER_MPS, 0.04), "and with its whole speed loss (%.0f%%)" % (_lost(v) * 100.0))
		v.queue_free()


## Braking, handbrake, kerb, a ramp jump and a drop: none of them is a crash.
func _audit_driving(bike: bool) -> void:
	var what := "bike" if bike else "car"
	var fwd := 1.0 if bike else -1.0
	var v: RigidBody3D = await _make(bike, Vector3(_next_lane(), 0.0, 0.0))
	v.linear_velocity = Vector3(0.0, 0.0, fwd * 40.0)
	_cmd.throttle = -1.0
	await _run(v, 150)
	_check(_lost(v) == 0.0, "full braking from 144 km/h costs a %s nothing (%.0f%%)" % [what, _lost(v) * 100.0])
	v.linear_velocity = Vector3(0.0, 0.0, fwd * 30.0)
	_cmd.reset()
	_cmd.handbrake = true
	_cmd.steer = 1.0
	await _run(v, 150)
	_check(_lost(v) == 0.0, "a handbrake turn at 108 km/h costs a %s nothing (%.0f%%)" % [what, _lost(v) * 100.0])
	v.queue_free()

	var x := _next_lane()
	_box(Vector3(12.0, 0.15, 2.0), Vector3(x, 0.075, fwd * 12.0))
	var k: RigidBody3D = await _make(bike, Vector3(x, 0.0, 0.0))
	k.linear_velocity = Vector3(0.0, 0.0, fwd * 50.0 / KMH)
	await _run(k, 150)
	_check(_lost(k) == 0.0, "a kerb at 50 km/h costs a %s nothing (%.0f%%)" % [what, _lost(k) * 100.0])
	k.queue_free()

	# Off a ledge, landing on the brakes: the ground's grip in the landing is no crash.
	for drop: Vector2 in [Vector2(3.0, 70.0), Vector2(5.0, 108.0)]: # metres, km/h
		x = _next_lane()
		_box(Vector3(8.0, drop.x, 30.0), Vector3(x, drop.x * 0.5, 0.0))
		var d: RigidBody3D = await _make(bike, Vector3(x, drop.x, -fwd * 8.0))
		d.linear_velocity = Vector3(0.0, 0.0, fwd * drop.y / KMH)
		for i in 150:
			if d.global_position.y < drop.x - 0.2:
				break
			await _run(d, 1)
		_cmd.throttle = -1.0
		_cmd.handbrake = true
		await _run(d, 200)
		_check(d.global_position.y < drop.x - 0.5 and _lost(d) == 0.0, "dropping %.0f m at %.0f km/h and landing on the brakes costs a %s nothing (%.0f%%)" % [drop.x, drop.y, what, _lost(d) * 100.0])
		d.queue_free()

	# A 15 degree ramp at 80 km/h.
	x = _next_lane()
	_box(Vector3(8.0, 0.5, 8.0), Vector3(x, 0.79, fwd * 14.0), -fwd * deg_to_rad(15.0))
	var j: RigidBody3D = await _make(bike, Vector3(x, 0.0, 0.0))
	j.linear_velocity = Vector3(0.0, 0.0, fwd * 80.0 / KMH)
	var top := 0.0
	for i in 240:
		await _run(j, 1)
		top = maxf(top, j.global_position.y)
	_r["%s ramp jump height m" % what] = "%.1f, lost %.0f%%" % [top, _lost(j) * 100.0]
	_check(top > 1.5 and _lost(j) == 0.0, "a ramp jump costs a %s nothing (%.1f m up, %.0f%%)" % [what, top, _lost(j) * 100.0])
	j.queue_free()


## Speed that vanishes without a crash: resets, teleports, race locks, getting out and in.
func _audit_moves(bike: bool) -> void:
	var what := "bike" if bike else "car"
	var fast := Vector3(0.0, 0.0, 30.0 if bike else -30.0)
	var x := _next_lane()
	var v: RigidBody3D = await _make(bike, Vector3(x, 0.0, 0.0))
	v.linear_velocity = fast
	await _run(v, 5)
	# Put on the race grid (RacingModule): moved and stopped, then the controls lock.
	v.global_position = Vector3(x, 0.6, 0.0)
	v.linear_velocity = Vector3.ZERO
	await _run(v, 30)
	_check(_lost(v) == 0.0, "being put somewhere else at rest costs a %s nothing (%.0f%%)" % [what, _lost(v) * 100.0])
	v.linear_velocity = fast
	await _run(v, 5)
	v.set("controls_locked", true)
	v.linear_velocity = Vector3.ZERO
	await _run(v, 30)
	v.set("controls_locked", false)
	await _run(v, 30)
	_check(_lost(v) == 0.0, "the race start lock costs a %s nothing (%.0f%%)" % [what, _lost(v) * 100.0])
	v.linear_velocity = fast
	await _run(v, 5)
	VehicleFlip.right_up(v)
	await _run(v, 30)
	_check(_lost(v) == 0.0, "a reset on the spot costs a %s nothing (%.0f%%)" % [what, _lost(v) * 100.0])
	v.linear_velocity = fast
	await _run(v, 5)
	v.call("exit_seat", null)
	v.linear_velocity = Vector3.ZERO
	v.call("enter_seat", _dummy())
	await _run(v, 30)
	_check(_lost(v) == 0.0, "getting out and in again costs a %s nothing (%.0f%%)" % [what, _lost(v) * 100.0])
	v.queue_free()


## Counts camera shakes: the same line of code plays the crash sound.
class ShakeCounter extends Node3D:
	var shakes := 0
	func add_shake(_amount: float) -> void:
		shakes += 1


## GameSession.paused does not freeze bodies: a map opened at speed lets the vehicle slide to a stop.
func _audit_pause(bike: bool) -> void:
	var what := "bike" if bike else "car"
	var prev_rig: Node3D = GameSession.camera_rig
	var rig := ShakeCounter.new()
	add_child(rig)
	var v: RigidBody3D = await _make(bike, Vector3(_next_lane(), 0.0, 0.0))
	v.linear_velocity = Vector3(0.0, 0.0, 16.0 if bike else -16.0)
	v.angular_velocity = Vector3(0.0, 3.0, 0.0) # turning, so a false hit would land on a corner
	await _run(v, 1)
	GameSession.camera_rig = rig
	GameSession.paused = true
	await _run(v, 120)
	var left := _flat(v)
	GameSession.paused = false
	await _run(v, 30)
	GameSession.camera_rig = prev_rig
	_r["%s speed after a 2 s pause at 16 m/s" % what] = "%.1f m/s" % left
	_check(_lost(v) == 0.0, "a pause at speed costs a %s nothing (%.0f%%)" % [what, _lost(v) * 100.0])
	_check(v.get("_damage") == null and rig.shakes == 0, "and bends no wheel, shakes nothing and makes no crash sound (bent %s, %d shakes)" % [v.get("_damage") != null, rig.shakes])
	v.queue_free()
	rig.queue_free()


## The real grid placement, onto a spot so near that only the reset tells it from a crash.
func _audit_race_grid() -> void:
	var prev_pawn: Node3D = GameSession.active_pawn
	var v: RigidBody3D = await _make(false, Vector3(_next_lane(), 0.0, 0.0))
	v.linear_velocity = Vector3(0.0, 0.0, -30.0)
	await _run(v, 5)
	var race := RacingModule.new()
	race._checkpoints.assign([v.global_position])
	GameSession.active_pawn = v
	race._place_player_on_grid(Vector3.ZERO)
	GameSession.active_pawn = prev_pawn
	await _run(v, 30)
	_check(_lost(v) == 0.0 and v.get("_damage") == null, "the race grid costs a car nothing (%.0f%%)" % (_lost(v) * 100.0))
	race.free()
	v.queue_free()


## Into shallow and into deep water at 100 km/h.
func _audit_water() -> void:
	for depth: float in [0.4, 1.4]:
		for bike: bool in [false, true]:
			var x := _next_lane()
			var fwd := 1.0 if bike else -1.0
			var sea := WaterVolume3D.new()
			sea.volume_size = Vector3(20.0, 20.0, 60.0)
			sea.surface_y = depth
			sea.render_surface = false
			sea.position = Vector3(x, 0.0, fwd * 45.0)
			add_child(sea)
			var v: RigidBody3D = await _make(bike, Vector3(x, 0.0, 0.0))
			v.linear_velocity = Vector3(0.0, 0.0, fwd * 100.0 / KMH)
			var wet := false
			for i in 150:
				await _run(v, 1)
				wet = wet or float(v.get("water_depth_m")) > 0.1
			_check(wet and _lost(v) == 0.0, "%.1f m of water at 100 km/h costs a %s nothing (wet %s, %.0f%%)" % [depth, "bike" if bike else "car", wet, _lost(v) * 100.0])
			v.queue_free()
			sea.queue_free()


## A bike tipped over at 20 km/h slides to a stop unhurt.
func _audit_bike_down() -> void:
	var v: RigidBody3D = await _make(true, Vector3(_next_lane(), 0.0, 0.0))
	v.global_basis = Basis(Vector3.BACK, deg_to_rad(80.0))
	v.linear_velocity = Vector3(0.0, 0.0, 20.0 / KMH)
	await _run(v, 180)
	_check(_lost(v) == 0.0, "laying a bike down at 20 km/h costs nothing (%.0f%%)" % (_lost(v) * 100.0))
	v.queue_free()
