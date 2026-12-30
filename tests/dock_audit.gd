extends Node3D
## Hold-to-dock for boats (Will, 2026-12-21), with fixtures built in code (no art):
## from 30 m at three angles a boat held on Square docks within 20 s, parallel, about half a
## metre off the dock, never touching it faster than walking pace; letting go or steering hands
## control back at once; no offer from too far, at a taken berth or from behind the dock; the
## jetski docks too; a moored boat stays put until the driver throttles away.

const DOCK_FACE_Z := 0.0
const PHYSICS_LAYERS := preload("res://core/world/physics_layers.gd")

var _failures := 0
var _checks := 0
var _r := {}
var _cmd := PawnInput.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _boat(kind: String, pos: Vector3, yaw: float) -> WatercraftVehicle:
	var b := WatercraftVehicle.new()
	b.craft_kind = kind
	b.model_id = ""
	b.position = pos
	b.rotation.y = yaw
	add_child(b)
	var d := Node3D.new()
	add_child(d)
	b.enter_seat(d)
	return b


func _tick(b: WatercraftVehicle, hold: bool, throttle := 0.0, steer := 0.0) -> void:
	_cmd.reset()
	_cmd.interact_pressed = hold
	_cmd.throttle = throttle
	_cmd.steer = steer
	b.apply_pawn_input(_cmd, 1.0 / 60.0)
	await get_tree().physics_frame


func _half_beam(b: WatercraftVehicle) -> float:
	return b._size_m.x * 0.5


## Runs a dock from where the boat is. Returns time, gap, angle and the fastest speed near the dock.
func _dock(b: WatercraftVehicle) -> Dictionary:
	for i in 30:
		await _tick(b, false)
	var t := -1.0
	var fastest_near := 0.0
	for i in 60 * 25:
		await _tick(b, true)
		if b.moored: # moored is frozen in place; a frozen body's velocity reading means nothing
			t = float(i) / 60.0
			break
		var gap := (b.global_position.z - DOCK_FACE_Z) - _half_beam(b)
		if gap < 1.0:
			fastest_near = maxf(fastest_near, Vector3(b.linear_velocity.x, 0.0, b.linear_velocity.z).length())
	var fwd := Vector3(b.global_basis.z.x, 0.0, b.global_basis.z.z).normalized()
	var ang := rad_to_deg(acos(clampf(absf(fwd.dot(Vector3.RIGHT)), 0.0, 1.0)))
	return {"time_s": t, "gap_m": (b.global_position.z - DOCK_FACE_Z) - _half_beam(b), "angle_deg": ang, "fastest_near_dock": fastest_near}


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(2000.0, 40.0, 2000.0)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	# A dock: deck top 0.5 m above the sea, water-side face at z = 0, 40 m long.
	var deck := StaticBody3D.new()
	deck.collision_layer = PHYSICS_LAYERS.STATIC
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40.0, 3.0, 4.0)
	cs.shape = bs
	deck.add_child(cs)
	add_child(deck)
	deck.global_position = Vector3(0.0, 0.5 - 1.5, DOCK_FACE_Z - 2.0)
	var berth := BoatBerth.place(self, Vector3(0.0, 0.0, DOCK_FACE_Z), Vector3(0.0, 0.0, 1.0), 12.0)
	await get_tree().physics_frame

	# --- From 30 m at three angles ---
	var starts := [
		["straight out", Vector3(0.0, 0.0, 30.0), PI],
		["out and back", Vector3(-22.0, 0.0, 20.0), PI * 0.5],
		["at an angle", Vector3(20.0, 0.0, 22.0), -PI * 0.75],
	]
	for st: Array in starts:
		var b := _boat("speedboat", st[1], float(st[2]))
		var res := await _dock(b)
		_r["speedboat " + str(st[0])] = res
		_check(float(res["time_s"]) > 0.0 and float(res["time_s"]) <= 20.0, "speedboat from 30 m (%s) docks within 20 s (%.1f s)" % [st[0], float(res["time_s"])])
		_check(float(res["gap_m"]) >= 0.2 and float(res["gap_m"]) <= 0.8, "speedboat (%s) stops 0.2-0.8 m off the dock (%.2f m)" % [st[0], float(res["gap_m"])])
		_check(float(res["angle_deg"]) <= 10.0, "speedboat (%s) lies parallel to the dock (%.1f deg off)" % [st[0], float(res["angle_deg"])])
		_check(float(res["fastest_near_dock"]) <= 1.0, "speedboat (%s) never nears the dock faster than walking pace (%.2f m/s)" % [st[0], float(res["fastest_near_dock"])])
		# Moored: stays put with the stick idle, throttle takes it away.
		var at := b.global_position
		for i in 120:
			await _tick(b, false)
		var drift := Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length()
		await _tick(b, false, 1.0)
		var freed := not b.moored
		_check(drift < 0.05 and freed, "a moored boat stays put (moved %.2f m) and throttle takes it away (%s)" % [drift, freed])
		b.queue_free()
		await get_tree().physics_frame

	# --- Letting go, or steering, hands control back at once ---
	var c := _boat("speedboat", Vector3(0.0, 0.0, 30.0), PI)
	for i in 30:
		await _tick(c, false)
	for i in 120:
		await _tick(c, true)
	var was_docking := not c._dock_plan.is_empty()
	await _tick(c, false)
	var let_go := c._dock_plan.is_empty()
	for i in 60:
		await _tick(c, true)
	await _tick(c, true, 0.0, 1.0)
	var steered_off := c._dock_plan.is_empty()
	_check(was_docking and let_go, "letting go of the button stops the docking at once")
	_check(steered_off, "touching the stick stops the docking at once")
	c.queue_free()
	await get_tree().physics_frame

	# --- An offer where docking works, or the three "no offer" checks below prove nothing ---
	var near := _boat("speedboat", Vector3(0.0, 0.0, 25.0), PI)
	for i in 30:
		await _tick(near, false)
	_check(near.dock_offered(), "docking is offered 25 m in front of a free berth")
	near.queue_free()
	await get_tree().physics_frame

	# --- No offer from too far, from behind the dock, or at a taken berth ---
	var far := _boat("speedboat", Vector3(0.0, 0.0, 60.0), PI)
	for i in 30:
		await _tick(far, false)
	_check(not far.dock_offered(), "no docking offer from 60 m away")
	far.queue_free()
	var behind := _boat("speedboat", Vector3(0.0, 0.0, -20.0), 0.0)
	for i in 30:
		await _tick(behind, false)
	_check(not behind.dock_offered(), "no docking offer from behind the dock")
	behind.queue_free()
	var parked := _boat("speedboat", Vector3(0.0, 0.0, 1.7), PI * 0.5)
	parked.exit_seat(null)
	var wants := _boat("speedboat", Vector3(0.0, 0.0, 25.0), PI)
	for i in 30:
		await _tick(wants, false)
	_check(not wants.dock_offered(), "no docking offer at a berth another boat already has")
	wants.queue_free()
	parked.queue_free()
	await get_tree().physics_frame

	# --- The jetski docks too ---
	var j := _boat("jetski", Vector3(10.0, 0.0, 25.0), PI)
	var jr := await _dock(j)
	_r["jetski"] = jr
	_check(float(jr["time_s"]) > 0.0 and float(jr["gap_m"]) >= 0.2 and float(jr["gap_m"]) <= 0.8 and float(jr["angle_deg"]) <= 10.0,
		"the jetski docks (%.1f s, %.2f m off, %.1f deg)" % [float(jr["time_s"]), float(jr["gap_m"]), float(jr["angle_deg"])])
	j.queue_free()
	berth.queue_free()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[DOCK] ", _r)
	if _failures == 0:
		print("PASS dock_audit: %d checks" % _checks)
	else:
		print("FAIL dock_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
