extends Node3D
## Headless Sprint 08 police checks: who reports a crime and how fast (police at once,
## alarms after a short delay, civilian witnesses after a few seconds, unseen crimes not
## at all), the search pattern around the last known position once the player is out of
## sight, and stars cooling off one at a time while hidden. Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")

const EXPECTED_CHECKS := 45

var _failures := 0
var _checks := 0
var _police: Node = null
var _mgr: PedestrianManager = null


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_audit_star_cooling()
	var prev_police: Node = GameSession.get_module("police")
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	_mgr = PedestrianManager.new()
	_mgr.name = "PedestrianManager"
	add_child(_mgr)
	_police = PoliceModuleScript.new()
	add_child(_police)
	_police.enabled = true
	await get_tree().physics_frame

	await _audit_witnesses()
	_audit_search()
	await _audit_stand_down()
	await _audit_review_cases()
	await _audit_knockdown_witness()
	await _audit_arrest_close_in()
	await _audit_process_cool_off()

	_police.clear_wanted()
	# A script error aborts an audit part silently, so make sure every check ran.
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	if prev_police != null:
		GameSession.register_module("police", prev_police)
	else:
		GameSession.modules.erase("police")
	print("PASS police_reactions_audit: %d checks" % _checks if _failures == 0 else "FAIL police_reactions_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## Hidden from police, stars drop one at a time down to one; the evade timer clears the last.
func _audit_star_cooling() -> void:
	var r := WantedRules.new()
	r.report_crime(4)
	_check(not r.step_cooldown(11.0, false) and r.stars == 4, "4 stars should hold for 11 s out of sight (got %d)" % r.stars)
	_check(not r.step_cooldown(1.5, false) and r.stars == 3, "12.5 s out of sight should drop to 3 stars (got %d)" % r.stars)
	r.step_cooldown(0.5, true)
	_check(not r.step_cooldown(11.0, false) and r.stars == 3, "being seen should restart the cool-off clock (got %d)" % r.stars)
	r = WantedRules.new()
	r.report_crime(5)
	_check(not r.step_cooldown(50.0, false) and r.stars == 1, "50 s hidden at 5 stars should leave 1 star, not clear (got %d)" % r.stars)
	_check(r.step_cooldown(9.0, false) and r.stars == 0, "the evade timer should clear the last star")


func _step(seconds: float) -> void:
	var t := 0.0
	while t < seconds - 0.0001:
		_police._process(0.1)
		t += 0.1


func _ped(pos: Vector3, civilian: bool) -> PedestrianAgent:
	var p := PedestrianAgent.new()
	add_child(p)
	p.global_position = pos
	p.is_civilian = civilian
	_mgr._peds.append(p)
	return p


func _clear_peds() -> void:
	for p in _mgr._peds:
		if is_instance_valid(p):
			p.queue_free()
	_mgr._peds.clear()


func _audit_witnesses() -> void:
	var spot := Vector3(0.0, 0.0, 0.0)
	# Nobody around: the crime goes unreported.
	GameSession.crime_committed.emit(&"carjack", spot, 1)
	_step(8.0)
	_check(_police.wanted_stars == 0, "an unseen crime should not raise stars (got %d)" % _police.wanted_stars)

	# A store alarm calls it in after a short delay, with nobody watching.
	GameSession.crime_committed.emit(&"store_robbery", spot, 2)
	_check(_police.wanted_stars == 0, "an alarm should not report instantly")
	_step(3.0)
	_check(_police.wanted_stars >= 1, "a store alarm should report within 3 s (got %d)" % _police.wanted_stars)
	_police.clear_wanted()

	# A civilian 20 m away phones it in after a few seconds.
	var civ := _ped(Vector3(20.0, 0.0, 0.0), true)
	GameSession.crime_committed.emit(&"carjack", spot, 1)
	_step(2.9)
	_check(_police.wanted_stars == 0, "a civilian witness should take a few seconds to call (got %d)" % _police.wanted_stars)
	_step(3.3)
	_check(_police.wanted_stars == 1, "a civilian witness should have called within 6 s (got %d)" % _police.wanted_stars)
	_police.clear_wanted()

	# clear_wanted drops calls still on their way (busted, evaded, respawn).
	GameSession.crime_committed.emit(&"carjack", spot, 1)
	_police.clear_wanted()
	_step(7.0)
	_check(_police.wanted_stars == 0, "clear_wanted should drop pending witness calls (got %d)" % _police.wanted_stars)

	# A wall between the civilian and the crime: nobody saw it.
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD_SOLID
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 8.0, 20.0)
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = Vector3(10.0, 2.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	GameSession.crime_committed.emit(&"carjack", spot, 1)
	_step(7.0)
	_check(_police.wanted_stars == 0, "a civilian behind a wall should not report (got %d)" % _police.wanted_stars)
	wall.queue_free()
	_clear_peds()

	# A civilian 50 m away is too far; a police officer is not a civilian caller.
	_ped(Vector3(50.0, 0.0, 0.0), true)
	var off_duty := _ped(Vector3(-10.0, 0.0, 0.0), false)
	GameSession.crime_committed.emit(&"carjack", spot, 1)
	_step(7.0)
	_check(_police.wanted_stars == 0, "only nearby civilians should call it in (got %d)" % _police.wanted_stars)
	_clear_peds()
	await get_tree().process_frame

	# A police officer within 40 m with a clear view reports at once.
	var cop := PedestrianAgent.new()
	add_child(cop)
	cop.global_position = Vector3(25.0, 0.0, 0.0)
	cop.is_civilian = false
	_police._officers.append(cop)
	GameSession.crime_committed.emit(&"carjack", spot, 1)
	_check(_police.wanted_stars == 1, "a crime in view of police should report at once (got %d)" % _police.wanted_stars)
	_police._officers.clear()
	cop.queue_free()

	# Already wanted: every new crime counts at once.
	GameSession.crime_committed.emit(&"carjack", Vector3(300.0, 0.0, 300.0), 1)
	_check(_police.wanted_stars == 2, "while wanted, a new crime should escalate at once (got %d)" % _police.wanted_stars)
	_police.clear_wanted()
	off_duty = null


## Out of sight: head for the last known position first, then search wider around it.
func _audit_search() -> void:
	var p := Vector3(100.0, 0.0, -50.0)
	_police.report_crime(2, p)
	_police.has_los = false
	_police._lost_t = 2.0
	_check(_police.get_search_target() == p, "just out of sight, units should head to the last known position")
	_police._lost_t = 10.0
	var a: Vector3 = _police.get_search_target()
	var radius := minf(_police.SEARCH_RADIUS_MIN + 10.0 * _police.SEARCH_RADIUS_GROWTH, _police.SEARCH_RADIUS_MAX)
	_check(a != p and a.distance_to(p) <= radius + 0.01, "after 10 s hidden the search point should spread round the last known position (%.1f m, max %.1f)" % [a.distance_to(p), radius])
	_check(_police.get_search_target() == a, "the search point should hold until it is time to pick again")
	_police._search_age = _police.SEARCH_REPICK_SEC
	var b: Vector3 = _police.get_search_target()
	_check(b != a, "the search point should move on after the repick time")
	_police._lost_t = 1000.0
	_police._search_age = _police.SEARCH_REPICK_SEC
	var c: Vector3 = _police.get_search_target()
	_check(c.distance_to(p) <= _police.SEARCH_RADIUS_MAX + 0.01, "the search should never spread past %.0f m (%.1f)" % [_police.SEARCH_RADIUS_MAX, c.distance_to(p)])
	_police.has_los = true
	_check(_police.get_search_target() == p, "with the player in sight, units go straight for them")
	_police.clear_wanted()
	_check(_police._lost_t == 0.0 and _police._search_pos == Vector3.ZERO, "clear_wanted should reset the search")


## As stars cool off, units beyond the new budget that are well out of the player's
## way go home (farthest first); units close to the player stay so none vanish in view.
func _audit_stand_down() -> void:
	var pawn_pos := Vector3(0.0, 0.0, 0.0)
	_police.report_crime(4, pawn_pos)
	for d: float in [10.0, 20.0, 90.0, 100.0, 110.0, 120.0, 130.0, 140.0]:
		var cop := PedestrianAgent.new()
		add_child(cop)
		cop.global_position = Vector3(d, 0.0, 0.0)
		cop.is_civilian = false
		_police._officers.append(cop)
	_police._rules.step_cooldown(24.5, false)
	_check(_police._rules.stars == 2, "test setup: 24.5 s hidden should cool 4 stars to 2 (got %d)" % _police._rules.stars)
	_police._stand_down_extra_units(pawn_pos)
	_check(_police._officers.size() == _police._rules.target_officer_count(), "officers beyond the 2-star budget should stand down (%d left, budget %d)" % [_police._officers.size(), _police._rules.target_officer_count()])
	var nearest := INF
	for o in _police._officers:
		nearest = minf(nearest, o.global_position.distance_to(pawn_pos))
	_check(nearest <= 10.01, "the officers nearest the player should be the ones that stay")
	# Near the player nobody vanishes, even over budget.
	for o in _police._officers:
		o.global_position = Vector3(15.0, 0.0, 0.0)
	_police._rules.step_cooldown(12.5, false)
	_police._stand_down_extra_units(pawn_pos)
	_check(_police._officers.size() == 4, "officers within sight range of the player should not be sent home (%d left)" % _police._officers.size())
	_police.clear_wanted()
	await get_tree().process_frame


func _audit_review_cases() -> void:
	var spot := Vector3(0.0, 0.0, 0.0)
	# The victim lying at the crime spot is not a witness to their own crime.
	var victim := _ped(spot + Vector3(0.3, 0.0, 0.0), true)
	victim._state = PedestrianAgent.PedState.LETHAL_TUMBLE
	GameSession.crime_committed.emit(&"vehicular_manslaughter", spot, 1)
	_step(7.0)
	_check(_police.wanted_stars == 0, "a victim alone at the scene should not report their own crime (got %d)" % _police.wanted_stars)
	victim._state = PedestrianAgent.PedState.PATROL
	GameSession.crime_committed.emit(&"gunshot", spot + Vector3(0.0, 1.0, 0.0), 1)
	_step(7.0)
	_check(_police.wanted_stars == 0, "a wounded civilian hit at their own position is not a separate witness (got %d)" % _police.wanted_stars)
	_clear_peds()

	# Several hits from one burst, one witness: one call, not one per hit.
	_ped(Vector3(20.0, 0.0, 0.0), true)
	for i in 3:
		GameSession.crime_committed.emit(&"carjack", spot + Vector3(0.5 * i, 0.0, 0.0), 1)
	_step(6.5)
	_check(_police.wanted_stars == 1, "three crimes at one spot seen by one witness should make one call (got %d)" % _police.wanted_stars)
	_police.clear_wanted()
	_clear_peds()

	# Gunfire and explosions are heard: a civilian 50 m away behind a wall still calls.
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD_SOLID
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 8.0, 20.0)
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = Vector3(25.0, 2.0, 0.0)
	_ped(Vector3(50.0, 0.0, 0.0), true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	GameSession.crime_committed.emit(&"explosion", spot, 2)
	_step(6.5)
	_check(_police.wanted_stars >= 1, "an explosion should be heard and called in from 50 m (got %d)" % _police.wanted_stars)
	_police.clear_wanted()
	_clear_peds()
	_ped(Vector3(90.0, 0.0, 0.0), true)
	GameSession.crime_committed.emit(&"gunshot", spot, 1)
	_step(7.0)
	_check(_police.wanted_stars == 0, "gunfire with nobody within earshot should go unreported (got %d)" % _police.wanted_stars)
	wall.queue_free()
	_clear_peds()

	# Sight range (demo play 2026-12-22): a cruiser arriving in the open can see the player.
	_check(PoliceModule.CRUISER_SPAWN_MAX_M < PoliceModule.CRUISER_SIGHT_M and PoliceModule.sight_range_for(PoliceCruiserAgent.new()) == PoliceModule.CRUISER_SIGHT_M,
			"a cruiser should see further than the farthest it arrives (%.0f m vs %.0f m)" % [PoliceModule.CRUISER_SIGHT_M, PoliceModule.CRUISER_SPAWN_MAX_M])
	var near_cop := PedestrianAgent.new()
	add_child(near_cop)
	near_cop.global_position = Vector3(0.0, 0.0, -50.0)
	_check(_police._unit_sees(near_cop, Vector3.ZERO), "an officer 50 m away with a clear view should see the player")
	near_cop.global_position = Vector3(0.0, 0.0, -90.0)
	_check(not _police._unit_sees(near_cop, Vector3.ZERO), "an officer on foot 90 m away should not see the player")
	near_cop.queue_free()
	_police.has_los = false

	# Car wash: the drop restarts the cool-off clock and sends extra units home.
	_police.report_crime(3, spot)
	_police.has_los = false
	_police._rules.has_los = false
	for d: float in [100.0, 110.0, 120.0, 130.0, 140.0, 150.0]:
		var cop := PedestrianAgent.new()
		add_child(cop)
		cop.global_position = Vector3(d, 0.0, 0.0)
		cop.is_civilian = false
		_police._officers.append(cop)
	_police._rules.step_cooldown(11.0, false)
	var res: int = _police.reduce_wanted_if_hidden(1)
	_check(res == 1 and _police.wanted_stars == 2, "the car wash should drop one star when hidden (res %d, %d stars)" % [res, _police.wanted_stars])
	_check(not _police._rules.step_cooldown(2.0, false) and _police._rules.stars == 2, "the car wash drop should restart the cool-off clock (got %d)" % _police._rules.stars)
	_check(_police._officers.size() == _police._rules.target_officer_count(), "the car wash drop should send extra units home (%d left)" % _police._officers.size())
	_police.clear_wanted()
	await get_tree().process_frame


## The player knocking a civilian down: a bystander phones it in like any other crime
## (before, only a knockdown police saw was ever reported).
func _audit_knockdown_witness() -> void:
	var car := Node3D.new()
	add_child(car)
	car.global_position = Vector3(0.0, 0.0, -2.0)
	var prev_pawn: Node3D = GameSession.active_pawn
	GameSession.active_pawn = car
	var victim := _ped(Vector3.ZERO, true)
	var tier := victim.apply_vehicle_impact(car, Vector3(0.0, 0.0, 5.0), car.global_position, 0, false)
	_step(7.0)
	_check(tier == 2 and _police.wanted_stars == 0, "a knockdown nobody saw goes unreported (tier %d, %d stars)" % [tier, _police.wanted_stars])
	_clear_peds()
	await get_tree().process_frame
	_ped(Vector3(20.0, 0.0, 0.0), true)
	var victim2 := _ped(Vector3(0.0, 0.0, 6.0), true)
	victim2.apply_vehicle_impact(car, Vector3(0.0, 0.0, 5.0), car.global_position, 0, false)
	_check(_police.wanted_stars == 0, "a bystander takes a few seconds to call in a knockdown")
	_step(6.5)
	_check(_police.wanted_stars == 1, "a bystander 20 m away calls in the player's knockdown (got %d)" % _police.wanted_stars)
	_police.clear_wanted()
	_clear_peds()
	GameSession.active_pawn = prev_pawn
	car.queue_free()
	await get_tree().process_frame


## Officers on foot hold about 10 m off a moving player, but busting needs 4 m: a player who
## stops (on foot, standing still, in sight) gets the nearest officer walking in to arrest.
func _audit_arrest_close_in() -> void:
	var pawn := CharacterBody3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(0.0, 0.0, 0.0)
	var prev_pawn: Node3D = GameSession.active_pawn
	GameSession.active_pawn = pawn
	var near := PedestrianAgent.new()
	add_child(near)
	near.is_civilian = false
	near.global_position = Vector3(10.0, 0.0, 0.0)
	var far := PedestrianAgent.new()
	add_child(far)
	far.is_civilian = false
	far.global_position = Vector3(0.0, 0.0, 25.0)
	_police._officers.append(near)
	_police._officers.append(far)
	_police._spawn_timer = -1000.0 # no extra officers spawned during this check
	_police.report_crime(1, pawn.global_position)
	pawn.velocity = Vector3(5.0, 0.0, 0.0)
	_police.set("_los_accum", 1.0)
	_police._process(0.1)
	_check(not near.close_in and not far.close_in, "officers keep their distance from a player on the move")
	pawn.velocity = Vector3.ZERO
	_police.set("_los_accum", 1.0)
	_police._process(0.1)
	_check(near.close_in and not far.close_in, "the nearest officer walks in on a player standing still")
	_check(near.standoff_distance() < PoliceModuleScript.BUST_OFFICER_DIST and far.standoff_distance() >= 9.0,
		"an officer walking in stops inside busting range (%.1f m)" % near.standoff_distance())
	_police._officers.clear()
	_police.clear_wanted()
	near.queue_free()
	far.queue_free()
	GameSession.active_pawn = prev_pawn
	pawn.queue_free()
	await get_tree().process_frame


## The real per-frame path: hidden long enough, the stars shown drop and extra units go home.
func _audit_process_cool_off() -> void:
	var pawn := Node3D.new()
	add_child(pawn)
	var prev_pawn: Node3D = GameSession.active_pawn
	GameSession.active_pawn = pawn
	var seen: Array[int] = []
	var on_change := func(stars: int) -> void: seen.append(stars)
	_police.wanted_changed.connect(on_change)
	_police.report_crime(2, Vector3.ZERO)
	for d: float in [100.0, 110.0, 120.0, 130.0]:
		var cop := PedestrianAgent.new()
		add_child(cop)
		cop.global_position = Vector3(d, 0.0, 0.0)
		cop.is_civilian = false
		cop.set_physics_process(false)
		_police._officers.append(cop)
	for i in 130:
		_police._spawn_timer = -1000.0 # no new units: spawning needs the art files
		_police._process(0.1)
	_check(_police.wanted_stars == 1 and seen.has(1), "13 s hidden in play should show 1 star (got %d, signals %s)" % [_police.wanted_stars, str(seen)])
	_check(_police._officers.size() == 2, "the 1-star budget should leave 2 officers (got %d)" % _police._officers.size())
	_police.wanted_changed.disconnect(on_change)
	_police.clear_wanted()
	GameSession.active_pawn = prev_pawn
	pawn.queue_free()
	await get_tree().process_frame
