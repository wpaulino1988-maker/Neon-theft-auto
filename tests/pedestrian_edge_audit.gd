extends Node3D
## Headless checks for NPC plan Task 6 (getting out of the way, weather, edge cases).
## Part 1 (flat test ground): two walkers pass each other with room; a car parked on a
## crosswalk sends waiting walkers elsewhere within 8 s; a walker against a wall picks a new
## target; a storm sends walkers near a shelter under it; recycling clears crosswalks, phones
## and calls. Part 2 (the game world): a walker knocked onto a Downtown road walks back to
## the kerb within 10 s; a walker fleeing on a Harbor quay never ends in the water.
## Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const IntersectionScript := preload("res://modules/traffic/intersection_controller.gd")
const EXPECTED_CHECKS := 7

var _failures := 0
var _checks := 0
var _mgr: PedestrianManager
var _far: Node3D


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	await _flat_part()
	await _world_part()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	Engine.time_scale = 1.0
	print("PASS pedestrian_edge_audit: %d checks" % _checks if _failures == 0 else "FAIL pedestrian_edge_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _ped(pos: Vector3, seed: int) -> PedestrianAgent:
	var p := PedestrianAgent.new()
	add_child(p)
	p.global_position = pos
	p.rng.seed = seed
	p._home = pos
	p._end_activity()
	p._end_crossing()
	p._target = pos
	_mgr._peds.append(p)
	return p


func _clear() -> void:
	for p in _mgr._peds.duplicate():
		if is_instance_valid(p):
			_mgr._peds.erase(p)
			p.queue_free()
	_mgr._peds.clear()


## Runs seconds of game time, feeding the senses scan as the manager would.
func _run(seconds: float, cb := Callable()) -> void:
	var t := 0.0
	var scan := 0.0
	while t < seconds:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		scan += dt
		if scan >= PedestrianManager.SENSES_SCAN_S:
			scan = 0.0
			_mgr.sense_player(_far, false, false, Vector3.ZERO, PedestrianManager.SENSES_SCAN_S)
		if cb.is_valid():
			cb.call()


func _flat_part() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.TERRAIN
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 600.0)
	cs.shape = box
	ground.add_child(cs)
	add_child(ground)
	ground.position = Vector3(0.0, 0.5, 0.0)
	_mgr = PedestrianManager.new()
	add_child(_mgr)
	_mgr.set_process(false)
	_far = Node3D.new()
	add_child(_far)
	_far.global_position = Vector3(250.0, 1.0, 250.0)
	GameSession.active_pawn = _far
	Engine.time_scale = 2.0
	await get_tree().physics_frame

	# Personal space: two walkers heading straight at each other on a narrow line.
	var a := _ped(Vector3(-6.0, 1.05, 0.0), 1)
	var b := _ped(Vector3(6.0, 1.05, 0.15), 2)
	a._target = Vector3(8.0, 1.05, 0.0)
	b._target = Vector3(-8.0, 1.05, 0.15)
	a._retarget_wait = 99.0
	b._retarget_wait = 99.0
	var st := {"closest": INF}
	await _run(9.0, func() -> void:
		var d := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
		st["closest"] = minf(float(st["closest"]), d))
	var closest: float = st["closest"]
	var passed := a.global_position.x > b.global_position.x
	_check(passed and closest > 0.75, "two walkers pass each other with room to spare (passed %s, closest %.2f m)" % [passed, closest])
	_clear()

	# A wall in the way: a new target within 6 s.
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.STATIC
	var ws := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(0.5, 3.0, 8.0)
	ws.shape = wb
	wall.add_child(ws)
	add_child(wall)
	wall.global_position = Vector3(60.0, 2.5, 0.0)
	var stuck := _ped(Vector3(58.5, 1.05, 0.0), 3)
	stuck._target = Vector3(70.0, 1.05, 0.0)
	stuck._retarget_wait = 99.0
	await _run(6.5)
	_check(stuck.reroutes >= 1, "a walker pressed against a wall picks a new target (%d)" % stuck.reroutes)
	_clear()
	wall.queue_free()

	# A car parked on the crosswalk: waiting walkers go elsewhere within 8 s, nobody crosses.
	var graph := RoadGraph.new()
	var ns := PackedVector3Array()
	var ew := PackedVector3Array()
	for i in 31:
		ns.append(Vector3(-150.0, 1.0, -150.0 + 10.0 * i))
		ew.append(Vector3(-300.0 + 10.0 * i, 1.0, 0.0))
	graph.build_from_road_descriptors([
		{"road_id": &"edge_ns", "points": ns, "road_width": 12.0, "speed_limit_mps": 12.0},
		{"road_id": &"edge_ew", "points": ew, "road_width": 12.0, "speed_limit_mps": 12.0},
	] as Array[Dictionary])
	var node: RoadGraph.RoadNode = null
	for n: Variant in graph.nodes.values():
		if (n as RoadGraph.RoadNode).control_type == RoadGraph.ControlType.TRAFFIC_LIGHT:
			node = n
	var ctrl := IntersectionScript.new()
	add_child(ctrl)
	ctrl.setup_from_road_graph(graph, false)
	WorldRegistry.road_graph = graph
	WorldRegistry.intersection_controller = ctrl
	var cw: Dictionary = node.crosswalk_segments[0]
	var ca: Vector3 = cw["a"]
	var cb: Vector3 = cw["b"]
	var across := Vector3(cb.x - ca.x, 0.0, cb.z - ca.z).normalized()
	var car := RigidBody3D.new()
	car.freeze = true
	add_child(car)
	car.global_position = ca.lerp(cb, 0.5) + Vector3.UP * 0.5
	WorldRegistry.active_vehicles.append(car)
	var waiters: Array[PedestrianAgent] = []
	for i in 3:
		var w := _ped(ca - across * (1.0 + i * 0.8) + Vector3(0.0, 0.05, 0.0), 10 + i)
		w._begin_crossing({"node_id": node.node_id, "cw_idx": 0, "kerb_a": w.global_position, "kerb_b": cb + across, "a": ca, "b": cb, "midblock": false})
		w._cross_phase = PedCrossing.Phase.WAIT
		waiters.append(w)
	var bs := {"crossed": false, "gave_up": INF, "t": 0.0}
	await _run(8.0, func() -> void:
		bs["t"] = float(bs["t"]) + get_physics_process_delta_time()
		var all_off := true
		for w in waiters:
			if w._cross_phase == PedCrossing.Phase.CROSS:
				bs["crossed"] = true
			all_off = all_off and w._cross_phase == PedCrossing.Phase.NONE
		if all_off and float(bs["gave_up"]) == INF:
			bs["gave_up"] = bs["t"])
	var crossed: bool = bs["crossed"]
	var gave_up_s: float = bs["gave_up"]
	_check(not crossed and gave_up_s <= 8.0, "walkers waiting at a crosswalk with a car parked on it go elsewhere within 8 s (%.1f s, crossed %s)" % [gave_up_s, crossed])
	WorldRegistry.active_vehicles.erase(car)
	car.queue_free()
	_clear()
	WorldRegistry.road_graph = null
	WorldRegistry.intersection_controller = null
	ctrl.queue_free()

	# Storm: walkers within 30 m of a shelter end up under it.
	var chunk := Node3D.new()
	add_child(chunk)
	chunk.global_position = Vector3(-200.0, 1.0, 200.0)
	chunk.set_meta(PedPoi.META, {&"bus_shelter": [[Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0)]]})
	WorldRegistry.districts.append({"id": "test_storm", "name": "Storm", "center": chunk.global_position, "radius": 60.0, "node": chunk})
	var walkers: Array[PedestrianAgent] = []
	for i in 6:
		var ang := TAU * i / 6.0
		walkers.append(_ped(chunk.global_position + Vector3(cos(ang), 0.05, sin(ang)) * (8.0 + 3.0 * i), 30 + i))
	var sent := _mgr.send_to_shelter()
	await _run(40.0)
	var under := 0
	for w in walkers:
		if Vector2(w.global_position.x - chunk.global_position.x, w.global_position.z - chunk.global_position.z).length() < 1.5:
			under += 1
	_check(sent == 6 and under >= 3, "in a storm, walkers within 30 m of a shelter take cover under it (%d sent, %d under)" % [sent, under])
	WorldRegistry.districts.pop_back()
	chunk.queue_free()
	_clear()

	# Recycling clears crosswalks, phones and calls.
	var police := PoliceModuleScript.new() as PoliceModule
	add_child(police)
	police.enabled = true
	await get_tree().physics_frame
	var r1 := _ped(Vector3(100.0, 1.05, 100.0), 40)
	var r2 := _ped(Vector3(103.0, 1.05, 100.0), 41)
	PedCrossing.claim(r1, &"n1", 0)
	r1._cross = {"node_id": &"n1", "cw_idx": 0, "kerb_a": r1.global_position, "kerb_b": r1.global_position, "a": r1.global_position, "b": r1.global_position}
	r1._cross_claimed = true
	r1._cross_phase = PedCrossing.Phase.WAIT
	r1._set_phone_visible(true)
	var rid := PoliceWitnessSystem.queue_report(police, 1, Vector3(110.0, 1.0, 100.0), 30.0, [r2] as Array[Node3D])
	for r in [r1, r2]:
		_mgr._peds.erase(r)
		r.reset_pooled_state() # what the pool does on release
	var rep := PoliceWitnessSystem._find_report(rid)
	_check(PedCrossing.claim_count() == 0 and not r1.phone_visible() and not r2.phone_visible() and not rep.is_empty() and (rep["callers"] as Array).is_empty(),
		"recycled walkers free their crosswalk, put the phone away and leave the call to go through")
	police.clear_wanted()
	police.queue_free()
	ground.queue_free()
	_mgr.queue_free()
	Engine.time_scale = 1.0
	await get_tree().physics_frame


func _world_part() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 20:
		await get_tree().physics_frame
	GameSession.time_hours = 12.0
	GameSession.day_speed_hours_per_min = 0.0
	_mgr = main.ped_mgr
	_mgr.set_process(false)
	for p in _mgr._peds.duplicate():
		_mgr._release_ped(p)
	_far = GameSession.player as Node3D

	# Knocked onto a Downtown road: back on the kerb within 10 s.
	var graph := WorldRegistry.road_graph as RoadGraph
	var road_pt := Vector3.INF
	for e: Variant in graph.edges.values():
		var edge := e as RoadGraph.RoadEdge
		var pts := TrafficDirector.get_edge_lane(edge, 1)
		if pts.size() > 4 and PedestrianManager.district_id_at(pts[2]) == "downtown":
			road_pt = pts[2]
			break
	var back := false
	if road_pt.is_finite():
		_far.global_position = WorldRegistry.find_safe_ground_point(Vector2(road_pt.x + 20.0, road_pt.z + 20.0))
		var kp := _mgr._pool.acquire() as PedestrianAgent
		kp.rng.seed = 50
		kp.reset_for_spawn(road_pt + Vector3.UP * 0.2)
		_mgr._peds.append(kp)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var hitter := Node3D.new()
		add_child(hitter)
		hitter.global_position = kp.global_position - Vector3(0.0, 0.0, 1.5)
		kp.apply_vehicle_impact(hitter, Vector3(0.0, 0.0, 4.0), kp.global_position)
		var t := 0.0
		while t < 12.0 and not back:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			back = t > PedestrianAgent.KNOCKDOWN_RECOVER_SEC and not WorldRegistry.is_point_on_road(kp.global_position, 0.0)
		hitter.queue_free()
		_mgr._release_ped(kp)
	_check(back, "a walker knocked onto a Downtown road is back off the road within 10 s of getting up")

	# Fleeing on a Harbor quay: never into the water.
	var staff := get_tree().get_first_node_in_group(&"staff_manager") as StaffManager
	if staff.posts.is_empty():
		await staff.posts_ready
	var quay := Vector3.INF
	var face := Vector3.ZERO
	for p: Dictionary in staff.posts:
		if p["role"] == StaffManager.ROLE_FISHER:
			quay = p["pos"]
			var yaw := float(p["yaw"])
			face = Vector3(sin(yaw), 0.0, cos(yaw)) # towards the water
			break
	var wet := false
	var lowest := INF
	if quay.is_finite():
		_far.global_position = quay - face * 12.0
		var fp := _mgr._pool.acquire() as PedestrianAgent
		fp.rng.seed = 60
		fp.reset_for_spawn(quay - face * 1.5 + Vector3.UP * 0.05)
		_mgr._peds.append(fp)
		await get_tree().physics_frame
		await get_tree().physics_frame
		fp.alert_flee(quay - face * 6.0) # the danger is inland: running away means towards the sea
		var t2 := 0.0
		while t2 < 8.0:
			await get_tree().physics_frame
			t2 += get_physics_process_delta_time()
			lowest = minf(lowest, fp.global_position.y)
			wet = wet or fp.global_position.y < PedUpkeep.DRY_CLAMP_Y - 0.05 or WorldRegistry.get_water_level_at(fp.global_position) > fp.global_position.y + 0.1
		_mgr._release_ped(fp)
	_check(quay.is_finite() and not wet, "a walker fleeing on a Harbor quay never ends in the water (lowest %.2f m)" % lowest)
