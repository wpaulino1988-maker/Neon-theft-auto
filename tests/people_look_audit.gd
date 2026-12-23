extends Node3D
## Headless checks for the PC session's real-window notes on the walkers (2026-12-22):
## standing walkers settle into a standing pose instead of freezing mid-step, beachwear stays
## at the beach, phones go in the hand (or stay hidden), calm walkers behind the camera are
## recycled to the front, walkers spawn closer to a player on foot, and a witness who starts
## filming in a Downtown road walks onto the pavement before standing to film.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 9

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	_static_part()
	await _world_part()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS people_look_audit: %d checks" % _checks if _failures == 0 else "FAIL people_look_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _static_part() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Models by district.
	var city_ubc := 0
	var city_swaps_ubc := true
	var beach_ubc := 0
	for i in 400:
		if _beachwear(PedestrianManager.pick_model("downtown", rng)):
			city_ubc += 1
		var want := PedestrianManager.model_for_district("ubc", "midtown", rng)
		city_swaps_ubc = city_swaps_ubc and want != "" and not _beachwear(want)
		var kind := PedestrianManager.pick_model("marina_beach", rng)
		var keep := PedestrianManager.model_for_district(kind, "marina_beach", rng)
		if _beachwear(keep if keep != "" else kind):
			beach_ubc += 1
	_check(city_ubc == 0 and city_swaps_ubc, "beachwear is never picked in the city, and a beachgoer spawning downtown changes clothes")
	_check(beach_ubc > 200, "most walkers at the beach wear beachwear (%d of 400)" % beach_ubc)

	# A standing far walker settles into a pose once; a walking one does not.
	var p := PedestrianAgent.new()
	p._visual = Node3D.new()
	p.add_child(p._visual)
	PedMotion.animate_far(p, false, 0.2)
	var settled := p._rest_settled
	PedMotion.animate_far(p, true, 0.2)
	_check(settled and not p._rest_settled, "a far walker that stops settles into a standing pose; walking again clears it")

	# Phone flags without a hand bone: out in logic, never a floating box.
	p._set_phone_visible(true, true)
	var floating := p.hold.phone != null and p.hold.phone.visible and HumanArm.of(p._visual, 0) == null
	_check(p.phone_visible() and p.phone_at_ear() and not floating, "a call shows no floating phone when the model has no hand to hold it")
	p._set_phone_visible(false)
	_check(not p.phone_visible() and not p.phone_at_ear(), "putting the phone away clears it")
	p.free()


func _beachwear(kind: String) -> bool:
	return kind == "ubc" or bool((PeopleCast.WHO.get(kind, {}) as Dictionary).get("swim", false))


func _world_part() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 20:
		await get_tree().physics_frame
	GameSession.time_hours = 12.0
	GameSession.day_speed_hours_per_min = 0.0
	var mgr: PedestrianManager = main.ped_mgr
	mgr.set_process(false)
	for q in mgr._peds.duplicate():
		mgr._release_ped(q)
	var player := GameSession.player as Node3D

	# Recycling behind the camera.
	var w := mgr._pool.acquire() as PedestrianAgent
	w.reset_for_spawn(player.global_position + Vector3(0.0, 0.0, 60.0))
	var look := Vector3(0.0, 0.0, -1.0)
	var behind := PedestrianManager._behind_and_calm(w, player.global_position, look, 3600.0)
	var ahead := PedestrianManager._behind_and_calm(w, player.global_position, -look, 3600.0)
	var near := PedestrianManager._behind_and_calm(w, player.global_position, look, 400.0)
	w.memory.role = &"film"
	var busy := PedestrianManager._behind_and_calm(w, player.global_position, look, 3600.0)
	w.memory.clear()
	mgr._release_ped(w)
	_check(behind and not ahead and not near and not busy, "only calm walkers far behind the camera are recycled to the front")

	# Spawns stay close to a player on foot.
	SettingsManager.pedestrian_density = 1.0
	var max_d := 0.0
	for _round in 6:
		mgr._sync_population()
	for q in mgr._peds:
		max_d = maxf(max_d, Vector2(q.global_position.x - player.global_position.x, q.global_position.z - player.global_position.z).length())
	var cap := PedestrianManager.ON_FOOT_MAX_SPAWN_LOW_M if SettingsManager.get_effective_quality() == "low" else PedestrianManager.ON_FOOT_MAX_SPAWN_M
	_check(not mgr._peds.is_empty() and max_d <= cap + 1.0, "walkers spawn within %.0f m of a player on foot (%d spawned, furthest %.1f m)" % [cap, mgr._peds.size(), max_d])
	for q in mgr._peds.duplicate():
		mgr._release_ped(q)

	# A witness filming from a Downtown road walks to the pavement first.
	var graph := WorldRegistry.road_graph as RoadGraph
	var road_pt := Vector3.INF
	for e: Variant in graph.edges.values():
		var edge := e as RoadGraph.RoadEdge
		var pts := TrafficDirector.get_edge_lane(edge, 1)
		if pts.size() > 4 and PedestrianManager.district_id_at(pts[2]) == "downtown":
			road_pt = pts[2]
			break
	var off_road := false
	var still_after := false
	if road_pt.is_finite():
		player.global_position = WorldRegistry.find_safe_ground_point(Vector2(road_pt.x + 22.0, road_pt.z + 22.0))
		var fp := mgr._pool.acquire() as PedestrianAgent
		fp.rng.seed = 61
		fp.reset_for_spawn(road_pt + Vector3.UP * 0.2)
		mgr._peds.append(fp)
		await get_tree().physics_frame
		await get_tree().physics_frame
		PedReactions.start(fp, &"film", player, player.global_position, &"crime")
		fp.memory.role_left = 30.0
		var t := 0.0
		while t < 12.0 and not off_road:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			off_road = not WorldRegistry.is_point_on_road(fp.global_position, 0.0)
		var at := fp.global_position
		for _i in 60:
			await get_tree().physics_frame
		still_after = not WorldRegistry.is_point_on_road(fp.global_position, 0.0) and fp.memory.role == &"film"
		_check(off_road, "a witness filming from a Downtown road reaches the pavement within 12 s (%.1f s)" % t)
		_check(still_after, "and stays off the road while filming (moved %.1f m)" % at.distance_to(fp.global_position))
		mgr._release_ped(fp)
	else:
		_check(false, "found a Downtown road")
		_check(false, "found a Downtown road")
