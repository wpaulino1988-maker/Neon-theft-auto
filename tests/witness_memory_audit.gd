extends Node3D
## Headless checks for NPC plan Task 3 (reactions with memory): a witness keeps away from
## the player for a minute then goes back to their day; temperaments give the table's shares;
## ten witnesses make one report with at most two people on the phone, shown with the phone
## at the ear; a staff witness can call; a gun aimed close puts someone's hands up; a caller
## recycled out of range still gets the call through, while one knocked down stops it
## (Will's pick 4); cops hold their ground; shop staff duck at shots; about 1 in 10 shove
## back after a bump (Will's pick 3). Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const EXPECTED_CHECKS := 13

var _failures := 0
var _checks := 0
var _mgr: PedestrianManager
var _police: PoliceModule
var _player: CharacterBody3D


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _ready() -> void:
	var prev_police: Node = GameSession.get_module("police")
	GameSession.started = true
	GameSession.paused = false
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.TERRAIN
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200.0, 1.0, 1200.0)
	cs.shape = box
	ground.add_child(cs)
	add_child(ground)
	ground.position = Vector3(0.0, 0.5, 0.0) # top at y = 1.0, above the 0.7 m dry-land clamp
	_mgr = PedestrianManager.new()
	_mgr.name = "PedestrianManager"
	add_child(_mgr)
	_mgr.set_process(false) # no spawning; the senses scan is driven by hand
	_police = PoliceModuleScript.new()
	add_child(_police)
	_police.enabled = true
	_player = CharacterBody3D.new()
	add_child(_player)
	_player.global_position = Vector3(0.0, 1.0, 0.0)
	GameSession.active_pawn = _player
	await get_tree().physics_frame

	_pure_checks()
	await _keep_away()
	await _callers()
	_aim_and_bump()
	_staff_duck()

	_police.clear_wanted()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	Engine.time_scale = 1.0
	if prev_police != null:
		GameSession.register_module("police", prev_police)
	print("PASS witness_memory_audit: %d checks" % _checks if _failures == 0 else "FAIL witness_memory_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _ped(pos: Vector3, temperament: StringName, seed: int) -> PedestrianAgent:
	var p := PedestrianAgent.new()
	add_child(p)
	p.global_position = pos + Vector3.UP * 0.05
	p.is_civilian = true
	p.temperament = temperament
	p.rng.seed = seed
	p._target = p.global_position
	p._home = p.global_position
	_mgr._peds.append(p)
	return p


func _clear_peds() -> void:
	for p in _mgr._peds:
		if is_instance_valid(p):
			p.queue_free()
	_mgr._peds.clear()


func _pure_checks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var worst := 0.0
	for t: StringName in PedReactions.TEMPERAMENTS:
		var counts := {}
		for i in 1000:
			var r := PedReactions.choose(&"crime", t, 12.0, rng)
			counts[r] = int(counts.get(r, 0)) + 1
		var table: Dictionary = PedReactions.REACTION_TABLE[&"crime"][t]
		var total := 0.0
		for k: StringName in table:
			total += float(table[k])
		for k: StringName in table:
			worst = maxf(worst, absf(float(counts.get(k, 0)) / 1000.0 - float(table[k]) / total))
	_check(worst <= 0.04, "temperaments react in the table's shares (worst off by %.3f)" % worst)
	var confront := 0
	for i in 2000:
		var t := PedReactions.pick_temperament(rng)
		if PedReactions.choose(&"bump", t, 1.0, rng) == &"confront":
			confront += 1
	var share := confront / 2000.0
	_check(share > 0.07 and share < 0.13, "about 1 in 10 people shove back after a bump (%.3f)" % share)


func _keep_away() -> void:
	Engine.time_scale = 4.0
	var w := _ped(Vector3(10.0, 1.0, 0.0), &"timid", 3)
	_mgr.witness_event(&"carjack", _player.global_position, _player)
	var closest := INF
	var t := 0.0
	var dt := 0.0
	while t < 60.0:
		await get_tree().physics_frame
		dt = get_physics_process_delta_time()
		t += dt
		var to := w.global_position - _player.global_position
		to.y = 0.0
		if t > 9.0: # after the first run, the player walks at them
			_player.global_position += to.normalized() * 1.4 * dt
		closest = minf(closest, to.length()) if t > 2.0 else closest
	_check(closest > 15.0, "a witness keeps more than 15 m from the player for 60 s (closest %.1f m)" % closest)
	await _run(15.0)
	_check(not w.memory.remembers(PedReactions.now_s()) and w.memory.role == &"" and w._state == PedestrianAgent.PedState.PATROL,
		"the witness goes back to their day by 75 s (role %s)" % w.memory.role)
	Engine.time_scale = 1.0
	_clear_peds()
	_player.global_position = Vector3(0.0, 1.0, 0.0)


func _callers() -> void:
	await get_tree().physics_frame
	_police.clear_wanted()
	var crime := Vector3(100.0, 1.0, 100.0)
	var peds: Array[PedestrianAgent] = []
	for i in 10:
		var ang := TAU * i / 10.0
		peds.append(_ped(crime + Vector3(cos(ang), 0.0, sin(ang)) * (8.0 + i), &"average", 20 + i))
	_player.global_position = crime
	GameSession.crime_committed.emit(&"carjack", crime, 1)
	await get_tree().physics_frame
	var on_phone := 0
	var callers_show := true
	for p in peds:
		if p.memory.role == &"call":
			on_phone += 1
			callers_show = callers_show and p.phone_at_ear()
	_check(_police._pending_reports.size() == 1 and on_phone >= 1 and on_phone <= PedReactions.MAX_CALLERS,
		"ten witnesses make one report and at most two calls (%d reports, %d on the phone)" % [_police._pending_reports.size(), on_phone])
	_check(on_phone > 0 and callers_show, "each caller is seen with the phone at the ear")
	# A staff witness can be a caller too.
	var staff := StaffNPC.new()
	add_child(staff)
	staff.global_position = crime + Vector3(5.0, 0.0, 0.0)
	var sid := PoliceWitnessSystem.queue_report(_police, 1, crime + Vector3(40.0, 0.0, 0.0), 5.0, [staff] as Array[Node3D])
	var staff_report := PoliceWitnessSystem._find_report(sid)
	_check(not staff_report.is_empty() and (staff_report["callers"] as Array).has(staff.get_instance_id()), "a shop clerk who saw it can be the caller")
	_police._pending_reports.erase(staff_report)
	staff.queue_free()
	# A caller recycled out of range (holding a crosswalk too) is cleared, and the call still goes through.
	var caller: PedestrianAgent = null
	for p in peds:
		if p.memory.role == &"call":
			caller = p
	if caller != null:
		PedCrossing.claim(caller, &"test_node", 0)
		caller._cross = {"node_id": &"test_node", "cw_idx": 0}
		caller._cross_claimed = true
		caller._cross_phase = PedCrossing.Phase.CROSS
		caller.reset_pooled_state()
	var cleared := caller != null and caller.memory.role == &"" and not caller.phone_visible() and not PedCrossing.is_claimed(&"test_node", 0)
	for p in peds:
		if p != caller:
			p.memory.clear()
			p._set_phone_visible(false)
	await _run(7.0)
	_check(cleared and _police.wanted_stars >= 1, "a recycled caller is cleared and the call still goes through (cleared %s, stars %d)" % [cleared, _police.wanted_stars])
	# Knocking down the only caller before the call ends stops that report.
	_police.clear_wanted()
	_clear_peds()
	await get_tree().physics_frame
	var lone := _ped(crime + Vector3(12.0, 0.0, 0.0), &"average", 77)
	GameSession.crime_committed.emit(&"carjack", crime, 1)
	await get_tree().physics_frame
	var was_calling := lone.memory.role == &"call"
	var stopped_before := _police.reports_stopped
	lone.take_damage(5.0)
	await _run(7.0)
	_check(was_calling and _police.reports_stopped == stopped_before + 1 and _police.wanted_stars == 0,
		"knocking down the caller stops that report (calling %s, stopped %d, stars %d)" % [was_calling, _police.reports_stopped - stopped_before, _police.wanted_stars])
	# Cops hold their ground.
	_clear_peds()
	var cop := _ped(crime + Vector3(6.0, 0.0, 0.0), &"timid", 5)
	cop.is_civilian = false
	_mgr.witness_event(&"carjack", crime, _player)
	_check(cop.memory.role == &"" and cop._flee_timer <= 0.0 and not cop.phone_visible(), "police officers never flee, film or call")
	_clear_peds()
	_police.clear_wanted()


func _aim_and_bump() -> void:
	_player.global_position = Vector3(-200.0, 1.0, -200.0)
	var target := _ped(_player.global_position + Vector3(0.0, 0.0, 4.0), &"average", 8)
	_mgr.sense_player(_player, true, true, Vector3(0.0, 0.0, 1.0), 0.25)
	var hands := target.hold_pose == Human.Gaits.HANDS_UP_LOOP or target.hold_pose == Human.Gaits.COWER_LOOP
	_check(hands, "a gun aimed at someone 4 m away puts their hands up or makes them cower (role %s)" % target.memory.role)
	_clear_peds()
	var bold := _ped(_player.global_position + Vector3(0.8, 0.0, 0.0), &"bold", 9)
	_player.velocity = Vector3(3.0, 0.0, 0.0)
	_mgr.sense_player(_player, true, false, Vector3.ZERO, 0.25)
	_player.velocity = Vector3.ZERO
	var confronted := bold.memory.role == &"confront"
	for i in 30:
		PedReactions.step(bold, 0.1)
	_check(confronted and bold.shoves >= 1, "a bold walker bumped into shouts and shoves back, no weapon (role then %s, shoves %d)" % [bold.memory.role, bold.shoves])
	_clear_peds()


func _staff_duck() -> void:
	var sm := StaffManager.new()
	add_child(sm)
	var npc := StaffNPC.new()
	add_child(npc)
	npc.global_position = Vector3(300.0, 1.0, 300.0)
	var before := npc.global_position
	sm.posts = [{"role": StaffManager.ROLE_CLERK, "npc": npc, "pos": before, "anchor": before, "yaw": 0.0, "place": "test", "shop_id": ""}]
	GameSession.weapon_fired.emit(null, &"pistol", before + Vector3(10.0, 0.0, 0.0))
	_check(npc.motion == StaffMotions.COWER and npc.global_position.is_equal_approx(before), "a clerk 10 m from a shot cowers and stays at the post")
	sm.posts = []
	sm.queue_free()
	npc.queue_free()
