extends Node3D
## Headless Task 3.4 checks: units box in a stopped car and always leave a way out, a PIT
## happens only at 3+ stars on straight road, and the search spreads out and widens with time.
## Built from boxes and a hand-made road graph. Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const EXPECTED_CHECKS := 94

var _failures := 0
var _checks := 0
var _police: PoliceModule = null
var _driver: FakeDriver = null


class FakeDriver extends Node3D:
	var is_in_vehicle: bool = true


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	seed(41729)
	# About a minute of driving: run it 4x faster with the same 1/60 s physics step.
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 32
	Engine.time_scale = 4.0
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = false
	_driver = FakeDriver.new()
	add_child(_driver)
	GameSession.player = _driver
	_box(Vector3(0.0, -0.5, 0.0), Vector3(3000.0, 1.0, 3000.0))
	_police = PoliceModuleScript.new() as PoliceModule
	add_child(_police)
	_police.enabled = true
	_police.set_process(false) # stepped by hand, so no unit spawns on its own
	await get_tree().physics_frame

	_audit_box_slots()
	_audit_box_route()
	await _audit_box_orders()
	await _audit_live_loop()
	await _audit_box_walls()
	await _audit_box_drive()
	_audit_straight_road()
	_audit_pit_gate()
	await _audit_pit_drive(3)
	await _audit_pit_drive(3, true)
	await _audit_pit_drive(2)
	await _audit_first_response()
	await _audit_hidden_arrivals()
	await _audit_far_on_a_raised_road()
	_audit_search_spread()
	_audit_search_moves_on()
	_audit_search_speed()

	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS police_tactics_audit: %d checks" % _checks if _failures == 0 else "FAIL police_tactics_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


# --- Fixtures ----------------------------------------------------------------

func _box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.STATIC
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	body.global_position = pos
	return body


func _car(pos: Vector3) -> CarVehicle:
	var car := VehicleSpawner.spawn(self, "sedan", pos, PI) as CarVehicle # faces -Z
	GameSession.active_pawn = car
	return car


func _cruisers(points: Array[Vector3], face: Vector3, moving: bool) -> Array[PoliceCruiserAgent]:
	var out: Array[PoliceCruiserAgent] = []
	for p: Vector3 in points:
		var c := _police._get_cruiser_pool(PoliceModule.CRUISER_MODEL).acquire() as PoliceCruiserAgent
		c.reset_for_pursuit(p, 26.0, _police, face)
		c.set_physics_process(moving)
		_police._cruisers.append(c)
		out.append(c)
	return out


func _wanted(stars: int, pos: Vector3) -> void:
	_police.clear_wanted()
	_police.report_crime(stars, pos)
	_police.has_los = true


func _end_scene(car: Node) -> void:
	_police.clear_wanted()
	GameSession.active_pawn = null
	car.queue_free()
	await get_tree().physics_frame


## A straight north-south road, a crossing road at z = -600 and a quarter-circle bend at x = 1000.
func _graph() -> RoadGraph:
	var ns := PackedVector3Array()
	for i: int in range(-45, 46):
		ns.append(Vector3(0.0, 0.0, float(i) * 20.0))
	var ew := PackedVector3Array()
	for i: int in range(-10, 11):
		ew.append(Vector3(float(i) * 20.0, 0.0, -600.0))
	var bend := PackedVector3Array()
	for i: int in range(0, 31):
		var a := float(i) / 30.0 * PI * 0.5
		bend.append(Vector3(1000.0 + cos(a) * 90.0, 0.0, sin(a) * 90.0))
	var rg := RoadGraph.new()
	var descs: Array[Dictionary] = [
		{"road_id": &"ns", "points": ns, "road_width": 13.0},
		{"road_id": &"ew", "points": ew, "road_width": 13.0},
		{"road_id": &"bend", "points": bend, "road_width": 13.0},
	]
	rg.build_from_road_descriptors(descs)
	return rg


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Box-in ------------------------------------------------------------------

const OPEN := {"front": true, "rear": true, "right": true, "left": true}

## Car at the origin facing -Z, so its right is +X and its rear is +Z.
func _audit_box_slots() -> void:
	var units: Array[Vector3] = [Vector3(0.0, 0.0, 14.0), Vector3(2.0, 0.0, 22.0), Vector3(-1.0, 0.0, 40.0)]
	var plan := PoliceManeuvers.plan_box(Vector3.ZERO, Vector3.FORWARD, units, OPEN)
	var slots: Array[Vector3] = plan["slots"]
	var front := 0
	var rear := 0
	var left := 0
	var right := 0
	for s: Vector3 in slots:
		if absf(s.x) < 0.5:
			front += 1 if s.z < 0.0 else 0
			rear += 1 if s.z > 0.0 else 0
		else:
			left += 1 if s.x < 0.0 else 0
			right += 1 if s.x > 0.0 else 0
		_check(_flat(s, Vector3.ZERO) < PoliceModule.BUST_CRUISER_DIST, "a box slot counts for the bust (%s)" % str(s))
	_check(front == 1 and rear == 1, "three units close the front and the rear (front %d, rear %d)" % [front, rear])
	_check(left + right == 1, "one side is taken, the other always stays open (left %d, right %d)" % [left, right])
	_check(slots[0].z > 0.0 and absf(slots[0].x) < 0.5, "the unit right behind takes the rear (%s)" % str(slots[0]))
	var free: float = plan["free_side"]
	_check(signf(free) == (1.0 if left == 1 else -1.0), "the free side is the one without a cruiser (%.0f)" % free)
	var walled := OPEN.duplicate()
	walled["left"] = false
	plan = PoliceManeuvers.plan_box(Vector3.ZERO, Vector3.FORWARD, units, walled)
	for s: Vector3 in plan["slots"] as Array[Vector3]:
		_check(absf(s.x) < 0.5, "with a wall on the left no cruiser may close the right too (%s)" % str(s))
	_check(float(plan["free_side"]) == 1.0, "with a wall on the left the right is the way out")
	walled = OPEN.duplicate()
	walled["rear"] = false
	plan = PoliceManeuvers.plan_box(Vector3.ZERO, Vector3.FORWARD, [units[0], units[1]] as Array[Vector3], walled)
	for s: Vector3 in plan["slots"] as Array[Vector3]:
		_check(not (s.z > 0.0 and s.z < 9.0 and absf(s.x) < 0.5), "no cruiser is sent into a wall behind the car (%s)" % str(s))


## A unit on the wrong end drives round the car on the free side, not through it.
func _audit_box_route() -> void:
	var front := Vector3(0.0, 0.0, -PoliceManeuvers.BOX_FRONT_M)
	var aim := PoliceManeuvers.box_aim(Vector3(0.0, 0.0, 30.0), front, Vector3.ZERO, Vector3.FORWARD, 1.0)
	_check(aim.x > 3.0, "going from behind to the front passes on the free side (%s)" % str(aim))
	aim = PoliceManeuvers.box_aim(Vector3(4.0, 0.0, -5.0), front, Vector3.ZERO, Vector3.FORWARD, 1.0)
	_check(aim.is_equal_approx(front), "once past the car the unit heads for its slot (%s)" % str(aim))


func _boxed(units: Array[PoliceCruiserAgent]) -> int:
	var n := 0
	for c in units:
		if c.box_slot != Vector3.INF:
			n += 1
	return n


func _audit_box_orders() -> void:
	var car := _car(Vector3(0.0, 0.6, 0.0))
	await get_tree().physics_frame
	var m := _police.maneuvers
	_wanted(4, car.global_position)
	var pts: Array[Vector3] = [Vector3(0.0, 0.1, 20.0), Vector3(3.0, 0.1, 30.0), Vector3(0.0, 0.1, 45.0)]
	var units := _cruisers(pts, car.global_position, false)
	m.update(_police, 0.25, car)
	_check(_boxed(units) == 0, "a car that has only just stopped is not boxed in yet")
	for i in 8:
		m.update(_police, 0.25, car)
	_check(_boxed(units) == 3, "after %.1f s stopped every unit has a slot (%d)" % [PoliceManeuvers.BOX_DELAY_SEC, _boxed(units)])
	var before := units[0].box_slot
	var rays := m.rays_cast
	for i in 40: # 10 s
		m.update(_police, 0.25, car)
	_check(units[0].box_slot.is_equal_approx(before), "slots hold while the car stays put")
	_check(m.rays_cast - rays <= 44, "a boxed car costs at most about 4 rays per second (%d in 10 s)" % (m.rays_cast - rays))
	_police.has_los = false
	m.update(_police, 0.25, car)
	_check(_boxed(units) == 0, "no box around a car nobody can see")
	_police.has_los = true
	for i in 8:
		m.update(_police, 0.25, car)
	_check(_boxed(units) == 3, "seen again, the box forms again (%d)" % _boxed(units))
	car.linear_velocity = Vector3(0.0, 0.0, -PoliceManeuvers.BOX_BREAK_MPS - 0.5)
	m.update(_police, 0.25, car)
	_check(_boxed(units) == 0, "driving off breaks the box at once")
	car.linear_velocity = Vector3.ZERO
	var boat := RigidBody3D.new()
	boat.freeze = true
	add_child(boat)
	for i in 8:
		m.update(_police, 0.25, boat)
	_check(_boxed(units) == 0, "cruisers do not try to park round a boat or an aircraft (%d)" % _boxed(units))
	boat.queue_free()
	_driver.is_in_vehicle = false
	for i in 8:
		m.update(_police, 0.25, car)
	_check(_boxed(units) == 0, "a player on foot is not boxed in")
	_driver.is_in_vehicle = true
	for c: PoliceCruiserAgent in [units[1], units[2]]:
		_police._release_cruiser(c)
	for i in 8:
		m.update(_police, 0.25, car)
	_check(_boxed(units) == 0, "a single unit pulls alongside as before")
	await _end_scene(car)


## The game's own police loop, with its real sight check, gives the orders.
func _audit_live_loop() -> void:
	var car := _car(Vector3(600.0, 0.6, 0.0))
	await get_tree().physics_frame
	_wanted(4, car.global_position)
	var pts: Array[Vector3] = [Vector3(600.0, 0.1, 20.0), Vector3(603.0, 0.1, 30.0)]
	var units := _cruisers(pts, car.global_position, false)
	for i in 8: # 2 s
		_police._process(0.25)
	_check(_police.has_los and _boxed(units) == 2, "the live police loop boxes in a stopped car (%d units)" % _boxed(units))
	await _end_scene(car)


func _audit_box_walls() -> void:
	var car := _car(Vector3(300.0, 0.6, 0.0))
	var wall := _box(Vector3(297.0, 1.5, 0.0), Vector3(1.0, 3.0, 12.0)) # on the car's left
	await get_tree().physics_frame
	await get_tree().physics_frame
	_wanted(4, car.global_position)
	var pts: Array[Vector3] = [Vector3(300.0, 0.1, 20.0), Vector3(300.0, 0.1, 45.0), Vector3(303.0, 0.1, 30.0)]
	var units := _cruisers(pts, car.global_position, false)
	for i in 8:
		_police.maneuvers.update(_police, 0.25, car)
	var side_taken := false
	for c in units:
		if c.box_slot != Vector3.INF and absf(c.box_slot.x - 300.0) > 1.0:
			side_taken = true
	_check(_boxed(units) == 3 and not side_taken, "beside a wall the units leave the open side free")
	# A flanker waiting in line, with another car parked just ahead of it, has nothing to escape from.
	var ahead := _box(Vector3(300.0, 1.0, 7.0), Vector3(2.0, 2.0, 4.0))
	var c := units[1]
	c.reset_for_pursuit(Vector3(300.0, 0.1, PoliceManeuvers.BOX_WAIT_M + 0.3), 26.0, _police, car.global_position)
	c._speed = 0.0
	c.set_tactical_order(PoliceCruiserAgent.TacticalRole.FLANKER, Vector3(300.0, 0.0, -72.0))
	c.box_slot = Vector3(300.0, 0.0, PoliceManeuvers.BOX_WAIT_M)
	c.set_physics_process(true)
	var backing := 0.0
	for i in 120:
		await get_tree().physics_frame
		backing = maxf(backing, c._reverse_timer)
	_check(c._blocked and backing <= 0.0, "a unit waiting in line stands still instead of backing up (blocked %s, reversed %.1f s)" % [c._blocked, backing])
	ahead.queue_free()
	wall.queue_free()
	await _end_scene(car)


## Real driving from several directions: the cruisers stop in their places without ramming the
## car, and a player who puts the car in gear still gets out.
func _audit_box_drive() -> void:
	var starts: Array[Array] = [
		[Vector3(0.0, 0.1, 25.0), Vector3(3.0, 0.1, 45.0), Vector3(0.0, 0.1, 65.0)], # all from behind
		[Vector3(0.0, 0.1, 25.0), Vector3(3.0, 0.1, -60.0), Vector3(60.0, 0.1, 5.0)], # from three sides
	]
	for start: Array in starts:
		var car := _car(Vector3(0.0, 0.6, 0.0))
		for i in 60:
			await get_tree().physics_frame
		_wanted(4, car.global_position)
		var pts: Array[Vector3] = []
		pts.assign(start)
		var units := _cruisers(pts, car.global_position, true)
		var shoved := 0.0
		for i in 600: # 10 s
			_tick(i, car)
			await get_tree().physics_frame
			shoved = maxf(shoved, _flat(car.global_position, Vector3.ZERO))
		var ends: Array[int] = [0, 0]
		for c in units:
			_check(_flat(c.global_position, c.box_slot) < 3.0 and absf(c._speed) < 0.5,
				"the cruiser stops in its place (%.1f m off, %.1f m/s)" % [_flat(c.global_position, c.box_slot), c._speed])
			var rel := c.global_position - car.global_position
			if absf(rel.x) < 3.0 and absf(rel.z) > 4.5:
				ends[0 if rel.z < 0.0 else 1] += 1
		_check(ends[0] == 1 and ends[1] == 1, "front and rear are both closed (front %d, rear %d)" % ends)
		_check(shoved < 1.5, "forming the box does not ram the car (moved %.1f m)" % shoved)
		await _drive_out(car)
		await _end_scene(car)


func _tick(i: int, car: Node3D) -> void:
	if i % 15 == 0: # the 4 Hz sight tick
		_police.has_los = true
		_police._pick_lead_cruiser(car.global_position)
		_police.maneuvers.update(_police, 0.25, car)


## One frame of the real player controls (steer: + is left).
func _drive(car: CarVehicle, throttle: float, steer: float) -> void:
	var cmd := PawnInput.new()
	cmd.throttle = throttle
	cmd.steer = steer
	car.apply_pawn_input(cmd, 1.0 / 60.0)


## Rocks the car back and forth with the wheel turned to the free side, as a player would.
func _drive_out(car: CarVehicle) -> void:
	var free := 1.0
	for c in _police.get_active_cruisers():
		free = c.box_free_side
	var from := car.global_position
	car.driver = _driver
	car.sleeping = false
	var t := 0.0
	var gone := 0.0
	var busted := false
	_police._bust_timer = 0.0
	while t < 12.0 and gone < 25.0:
		var forward := fmod(t, 3.0) < 2.0
		_drive(car, 1.0 if forward else -1.0, (-free if forward else free) if gone < 6.0 else 0.0)
		_tick(int(t * 60.0), car)
		busted = busted or _police._step_bust_check(1.0 / 60.0, car)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		gone = _flat(car.global_position, from)
	car.driver = null
	_check(not busted, "driving off at once beats the bust timer")
	_check(gone >= 25.0, "a player can drive out of the box (%.0f m in %.1f s)" % [gone, t])


# --- PIT ---------------------------------------------------------------------

func _audit_straight_road() -> void:
	var rg := _graph()
	var north := Vector3(0.0, 0.0, -20.0)
	_check(PoliceManeuvers.is_straight_road(rg, Vector3(2.0, 0.0, 0.0), north), "a long straight is straight")
	_check(PoliceManeuvers.is_straight_road(rg, Vector3(-2.0, 0.0, 0.0), -north), "and the other way")
	_check(not PoliceManeuvers.is_straight_road(rg, Vector3(2.0, 0.0, -570.0), north), "not with a junction 30 m ahead")
	_check(not PoliceManeuvers.is_straight_road(rg, Vector3(2.0, 0.0, 0.0), Vector3(20.0, 0.0, -5.0)), "not while crossing the road")
	_check(not PoliceManeuvers.is_straight_road(rg, Vector3(30.0, 0.0, 0.0), north), "not off the road")
	var a := PI * 0.1
	var on_bend := Vector3(1000.0 + cos(a) * 90.0, 0.0, sin(a) * 90.0)
	_check(not PoliceManeuvers.is_straight_road(rg, on_bend, Vector3(-sin(a), 0.0, cos(a)) * 20.0), "not in a bend")
	_check(not PoliceManeuvers.is_straight_road(null, Vector3.ZERO, north), "not without a road graph")


func _audit_pit_gate() -> void:
	_check(PoliceManeuvers.pit_allowed(3, 20.0, true, true), "a car at 20 m/s on straight road at 3 stars may be spun")
	_check(not PoliceManeuvers.pit_allowed(2, 20.0, true, true), "never below 3 stars")
	_check(not PoliceManeuvers.pit_allowed(5, 20.0, false, true), "never off straight road")
	_check(not PoliceManeuvers.pit_allowed(5, 20.0, true, false), "never on a bike, boat or plane")
	_check(not PoliceManeuvers.pit_allowed(5, 5.0, true, true), "not at walking pace")
	_check(not PoliceManeuvers.pit_allowed(5, 50.0, true, true), "not at a speed where it would be a death sentence")


## A cruiser 14 m behind a car holding 20 m/s on the straight. At 3 stars it hooks the rear
## once and backs off; at 2 stars it only follows. `countersteer`: the driver reacts after 0.3 s.
func _audit_pit_drive(stars: int, countersteer := false) -> void:
	WorldRegistry.road_graph = _graph()
	var car := _car(Vector3(0.0, 0.6, 500.0))
	for i in 60:
		await get_tree().physics_frame
	_wanted(stars, car.global_position)
	_police.maneuvers.reset()
	var pts: Array[Vector3] = [Vector3(0.5, 0.1, 516.0)]
	var c := _cruisers(pts, car.global_position, true)[0]
	c._speed = 20.0
	car.driver = _driver
	var count0 := _police.maneuvers.pits_done
	var first_hit := -1
	var max_yaw := 0.0
	var nearest := INF
	var widest := 0.0
	for i in 480: # 8 s
		if first_hit < 0:
			car.linear_velocity = Vector3(0.0, car.linear_velocity.y, -20.0)
			car.angular_velocity = Vector3.ZERO
			car.rotation = Vector3.ZERO
			if i > 60:
				nearest = minf(nearest, _flat(c.global_position, car.global_position))
		else:
			max_yaw = maxf(max_yaw, absf(rad_to_deg(car.rotation.y)))
		var steer := 0.0
		if countersteer and first_hit >= 0 and i > first_hit + 18:
			steer = clampf(-car.rotation.y * 2.0 - car.angular_velocity.y * 0.5 + car.global_position.x * 0.03, -1.0, 1.0)
			widest = maxf(widest, absf(car.global_position.x))
		_drive(car, 0.4, steer)
		_tick(i, car)
		await get_tree().physics_frame
		if first_hit < 0 and _police.maneuvers.pits_done > count0:
			first_hit = i
	var hits := _police.maneuvers.pits_done - count0
	if countersteer:
		_check(hits == 1 and widest < 6.5, "a driver who countersteers stays on the road (%.1f m off the middle)" % widest)
		_check(absf(rad_to_deg(car.rotation.y)) < 15.0 and car.linear_velocity.length() > 9.0, "and drives on (%.0f degrees, %.1f m/s)" % [rad_to_deg(car.rotation.y), car.linear_velocity.length()])
	elif stars >= 3:
		_check(hits == 1, "at 3 stars the chaser performs one PIT, then waits (%d in 8 s)" % hits)
		_check(max_yaw > 8.0, "the PIT really turns the car (%.0f degrees)" % max_yaw)
		_check(car.global_transform.basis.y.y > 0.8, "the PIT does not flip the car")
		_check(car.linear_velocity.length() > 6.0, "a driver who stays on the gas keeps going after it (%.1f m/s)" % car.linear_velocity.length())
	else:
		_check(hits == 0, "at 2 stars there is no PIT (%d)" % hits)
		_check(nearest > 6.0, "at 2 stars the chaser stays behind the car (nearest %.1f m)" % nearest)
		_check(_flat(c.global_position, car.global_position) < 20.0, "but it keeps up (%.1f m)" % _flat(c.global_position, car.global_position))
	await _end_scene(car)
	WorldRegistry.road_graph = null


# --- Search ------------------------------------------------------------------

const LOST_AT := Vector3(100.0, 0.0, -50.0)

func _search_points(units: Array[PoliceCruiserAgent], lost_t: float) -> Array[Vector3]:
	_police._lost_t = lost_t
	var out: Array[Vector3] = []
	for c in units:
		out.append(_police.get_search_target(true, c))
	return out


func _audit_search_spread() -> void:
	WorldRegistry.road_graph = null
	var pawn := Node3D.new()
	add_child(pawn)
	GameSession.active_pawn = pawn
	_wanted(4, LOST_AT)
	var far: Array[Vector3] = [Vector3(500.0, 0.0, 0.0), Vector3(500.0, 0.0, 20.0), Vector3(500.0, 0.0, 40.0)]
	var units := _cruisers(far, LOST_AT, false)
	_police.has_los = false
	for p: Vector3 in _search_points(units, 2.0):
		_check(p == LOST_AT, "at first every unit goes to the last known position (%s)" % str(p))
	var early := _search_points(units, 8.0)
	var late := _search_points(units, 60.0)
	var early_max := 0.0
	var late_min := INF
	var late_max := 0.0
	var apart := INF
	for i: int in 3:
		early_max = maxf(early_max, _flat(early[i], LOST_AT))
		late_min = minf(late_min, _flat(late[i], LOST_AT))
		late_max = maxf(late_max, _flat(late[i], LOST_AT))
		apart = minf(apart, _flat(late[i], late[(i + 1) % 3]))
	_check(early_max <= 24.01, "8 s after losing the player the search is tight (%.1f m)" % early_max)
	_check(late_min > early_max, "a minute later every unit searches farther out (%.1f m against %.1f)" % [late_min, early_max])
	_check(late_max <= PoliceModule.SEARCH_RADIUS_MAX + 0.01, "and never past %.0f m, so leaving the area works (%.1f)" % [PoliceModule.SEARCH_RADIUS_MAX, late_max])
	_check(apart > 25.0, "units cover different directions instead of one spot (%.1f m apart)" % apart)
	# On roads: the point is on a road and still inside the search area.
	WorldRegistry.road_graph = _graph()
	_police.last_known_pos = Vector3(8.0, 0.0, 0.0)
	_police.clear_search()
	for p: Vector3 in _search_points(units, 60.0):
		_check(absf(p.x) < 0.5 and _flat(p, _police.last_known_pos) <= PoliceModule.SEARCH_RADIUS_MAX + 0.01, "cruisers search along the road (%s)" % str(p))
	WorldRegistry.road_graph = null
	_police.clear_wanted()


func _audit_search_moves_on() -> void:
	_wanted(3, LOST_AT)
	var c := _cruisers([Vector3(500.0, 0.0, 0.0)] as Array[Vector3], LOST_AT, false)[0]
	_police.has_los = false
	_police._lost_t = 20.0
	var a := _police.get_search_target(true, c)
	_police._lost_t = 22.0
	_check(_police.get_search_target(true, c) == a, "a unit keeps its search point while driving there")
	c.global_position = a
	_check(_police.get_search_target(true, c) != a, "once there it checks somewhere else")
	_police.has_los = true
	_check(_police.get_search_target(true, c) == LOST_AT, "in sight, units go straight for the player")
	_police.clear_wanted()


## Out of sight, a cruiser must not slow down or stop because the hidden player is near.
func _audit_search_speed() -> void:
	var near := PoliceManeuvers.search_speed(26.0, 40.0, 20.0)
	_check(near > 8.0 and near < 20.0, "searching units cruise, they do not race (%.1f m/s)" % near)
	_check(PoliceManeuvers.search_speed(26.0, 200.0, 2.0) == 26.0, "but they race to the last known position (%.1f)" % PoliceManeuvers.search_speed(26.0, 200.0, 2.0))
	_check(PoliceManeuvers.search_speed(26.0, 0.0, 20.0) >= 4.0, "and never park on the spot")


# --- First response and arrivals ----------------------------------------------

func _run_police(seconds: float) -> void:
	for i in int(seconds / 0.25):
		_police._process(0.25)


## Demo play 2026-12-22: a driver nobody had seen yet left the scene, and every cruiser drove
## back to the scene, away from them.
func _audit_first_response() -> void:
	var car := _car(Vector3(0.0, 0.6, 0.0))
	car.freeze = true
	await get_tree().physics_frame
	_police.clear_wanted()
	_police.report_crime(3, car.global_position)
	car.global_position = Vector3(0.0, 0.6, 150.0)
	_run_police(8.0)
	_check(not _police.has_los, "nobody has seen the driver yet")
	_check(_flat(_police.get_search_target(true), car.global_position) < 1.0, "units answering the call head for the driver, not the empty scene (%s)" % str(_police.get_search_target(true)))
	_run_police(5.0)
	var told := _police.last_known_pos
	car.global_position = Vector3(0.0, 0.6, 400.0)
	_run_police(1.0)
	_check(_police.last_known_pos.is_equal_approx(told), "a driver unseen for long enough gets away")

	# Seen once, then lost: from then on only what police see counts.
	_police.clear_wanted()
	_police.report_crime(3, car.global_position)
	var pts: Array[Vector3] = [car.global_position + Vector3(0.0, -0.5, 20.0)]
	_cruisers(pts, car.global_position, false)
	await get_tree().physics_frame
	_run_police(0.5)
	_check(_police.has_los, "the cruiser sees the car")
	var seen_at := _police.last_known_pos
	car.global_position = Vector3(0.0, 0.6, 0.0)
	_run_police(2.0)
	_check(not _police.has_los and _police.last_known_pos.is_equal_approx(seen_at), "out of sight after a sighting, nobody tells police where the car went")

	_police.clear_wanted()
	_driver.is_in_vehicle = false
	_police.report_crime(3, Vector3.ZERO)
	car.global_position = Vector3(0.0, 0.6, 150.0)
	_run_police(2.0)
	_check(_flat(_police.last_known_pos, Vector3.ZERO) < 1.0, "someone who slips away on foot is not followed by callers")
	_driver.is_in_vehicle = true
	await _end_scene(car)


## Roads lie up to a few metres over the bare ground. A far cruiser glided along the ground below, and came
## near again wedged under the road.
func _audit_far_on_a_raised_road() -> void:
	var deck := _box(Vector3(300.0, 1.5, 0.0), Vector3(20.0, 3.0, 400.0))
	var car := _car(Vector3(300.0, 3.6, -150.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_wanted(3, car.global_position)
	var pts: Array[Vector3] = [Vector3(300.0, 3.1, 150.0)]
	var c := _cruisers(pts, car.global_position, false)[0]
	c.set_ai_lod(1)
	for i in 8:
		c._step_far(0.25)
	_check(c.global_position.y >= 3.0 and c.global_position.z < 149.0, "a far cruiser keeps to the top of a raised road (y %.1f, road 3.0)" % c.global_position.y)
	await _end_scene(car)
	deck.free()


## New cruisers join the search where the player was last seen, not beside a hidden player.
func _audit_hidden_arrivals() -> void:
	var car := _car(Vector3(0.0, 0.6, 150.0))
	await get_tree().physics_frame
	_wanted(3, Vector3.ZERO)
	_police._response_left = 0.0
	_police.last_known_pos = Vector3(0.0, 0.0, 30.0)
	_check(_police._cruiser_arrival_centre(car.global_position).is_equal_approx(car.global_position), "in sight, cruisers arrive round the player")
	_police.has_los = false
	_check(_police._cruiser_arrival_centre(car.global_position).is_equal_approx(_police.last_known_pos), "hidden, cruisers arrive where the player was last seen")
	_police._response_left = 5.0
	_check(_police._cruiser_arrival_centre(car.global_position).is_equal_approx(car.global_position), "answering a call, cruisers arrive round the driver")
	_police._response_left = 0.0
	_police.last_known_pos = Vector3(0.0, 0.0, 900.0)
	_check(_police._cruiser_arrival_centre(car.global_position) == Vector3.INF, "none arrive at a search too far off to be kept loaded")
	# The same on foot: a new officer 44 m in front of somebody hidden gave the hiding place away.
	var hidden := Vector3(0.0, 0.0, 150.0)
	_police.last_known_pos = Vector3(0.0, 0.0, 30.0)
	_check(_police._officer_arrival_centre(hidden).is_equal_approx(_police.last_known_pos), "hidden on foot, officers arrive where the player was last seen")
	_police.last_known_pos = Vector3(0.0, 0.0, -300.0)
	_check(_police._officer_arrival_centre(hidden) == Vector3.INF, "and none at a place too far off to be kept loaded")
	_police.has_los = true
	_check(_police._officer_arrival_centre(hidden).is_equal_approx(hidden), "in sight, officers arrive round the player")
	await _end_scene(car)
