extends Node3D
## Headless checks for NPC plan Task 6 (getting out of the way, weather, edge cases).
## Part 1 (flat test ground): two walkers pass each other with room; a car parked on a
## crosswalk sends waiting walkers elsewhere within 8 s; a walker against a wall picks a new
## target; a storm sends walkers near a shelter under it; recycling clears crosswalks, phones
## and calls. Part 2 (the game world): a walker knocked onto a Downtown road walks back to
## the kerb within 10 s; a player beside a walker does not push them off the sidewalk;
## a walker fleeing on a Harbor quay never ends in the water.
## Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const IntersectionScript := preload("res://modules/traffic/intersection_controller.gd")
const EXPECTED_CHECKS := 20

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

	await _pass_near_player()
	await _round_a_car()
	await _dive_after_making_room()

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
	await _check_red_then_walk(ctrl, node)
	await _check_interrupted_crossing(node)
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


func _check_red_then_walk(ctrl: IntersectionController, node: RoadGraph.RoadNode) -> void:
	var cw: Dictionary = node.crosswalk_segments[0]
	var a: Vector3 = cw["a"]
	var b: Vector3 = cw["b"]
	var across := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var start := a - across * 0.4 + Vector3.UP * 0.05
	var finish := b + across * 0.4 + Vector3.UP * 0.05
	var walker := _ped(start, 14)
	walker._begin_crossing({"node_id": node.node_id, "cw_idx": 0, "kerb_a": start, "kerb_b": finish, "a": a, "b": b, "midblock": false})
	var approach_group := 0
	for i in node.phase_groups.size():
		if node.phase_groups[i].has(String(cw["edge_id"])):
			approach_group = i
			break
	var control: Dictionary = ctrl._controllers[node.node_id]
	control["cycle_time"] = float(approach_group) * IntersectionController.PHASE_LEN_SEC + 2.0
	ctrl._evaluate_node(control, 0.0, false)
	await _run(0.4)
	var red := not ctrl.is_crosswalk_walkable(node.node_id, 0)
	var waiting := walker._cross_phase == PedCrossing.Phase.WAIT

	# A stationary player beside the waiting walker triggers the usual personal-space response.
	# Stand along the kerb so the unchecked sidestep would run toward the carriageway.
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = start - Vector3.UP.cross(across) * 0.9
	_mgr.sense_player(pawn, true, false, Vector3.ZERO, PedestrianManager.CLOSE_STAND_S + 0.1)
	var red_watch := {"drift_m": 0.0, "held": true}
	await _run(0.9, func() -> void:
		var offset := walker.global_position - start
		red_watch["drift_m"] = maxf(float(red_watch["drift_m"]), Vector2(offset.x, offset.z).length())
		red_watch["held"] = bool(red_watch["held"]) and walker._cross_phase == PedCrossing.Phase.WAIT and not PedCrossing.is_claimed(node.node_id, 0))
	_check(red and waiting and bool(red_watch["held"]) and float(red_watch["drift_m"]) < 0.15,
		"a walker waiting on red holds the kerb when a player stands close (red %s, waiting %s, drift %.2f m)" % [red, waiting, red_watch["drift_m"]])
	pawn.queue_free()

	var walk_group := (approach_group + 1) % node.phase_groups.size()
	control["cycle_time"] = float(walk_group) * IntersectionController.PHASE_LEN_SEC + 2.0
	ctrl._evaluate_node(control, 0.0, false)
	var walk := ctrl.is_crosswalk_walkable(node.node_id, 0)
	var claimed := false
	var entered := false
	var elapsed := 0.0
	while elapsed < 12.0 and walker.crossings_done == 0:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if walker._cross_phase == PedCrossing.Phase.CROSS:
			claimed = claimed or PedCrossing.is_claimed(node.node_id, 0)
			entered = entered or WorldRegistry.is_point_on_road(walker.global_position, 0.0)
	var remaining := finish - walker.global_position
	var gap_m := Vector2(remaining.x, remaining.z).length()
	var off_road := not WorldRegistry.is_point_on_road(walker.global_position, 0.0)
	var released := not PedCrossing.is_claimed(node.node_id, 0)
	_check(walk and claimed and entered and walker.crossings_done == 1 and gap_m < 1.0 and off_road and released,
		"the walk signal lets the same walker claim, traverse and clear the crosswalk (walk %s, claimed %s, entered %s, completed %d, far kerb gap %.2f m, off road %s, released %s)"
		% [walk, claimed, entered, walker.crossings_done, gap_m, off_road, released])
	_clear()


func _check_interrupted_crossing(node: RoadGraph.RoadNode) -> void:
	var cw: Dictionary = node.crosswalk_segments[0]
	var a: Vector3 = cw["a"]
	var b: Vector3 = cw["b"]
	var across := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var along := across.cross(Vector3.UP)
	if along.dot(a.lerp(b, 0.5) - node.position) < 0.0:
		along = -along
	var start := a - across * 0.4 + Vector3.UP * 0.05
	var finish := b + across * 0.4 + Vector3.UP * 0.05
	var walker := _ped(start, 15)
	walker._begin_crossing({"node_id": node.node_id, "cw_idx": 0, "kerb_a": start, "kerb_b": finish, "a": a, "b": b, "midblock": false})
	walker._cross_phase = PedCrossing.Phase.WAIT

	# Simulate where the scare leaves the walker, well away from the crosswalk on the same sidewalk.
	var landing := start + along * 22.0
	walker.global_position = landing
	walker.alert_flee(landing - along * 4.0)
	walker._flee_timer = 0.05
	var unsafe_old_route := WorldRegistry.is_segment_crossing_road(landing, finish, 0.0, 8)
	var watch := {"on_road": Vector3.INF}
	await _run(8.0, func() -> void:
		if WorldRegistry.is_point_on_road(walker.global_position, 0.0):
			watch["on_road"] = walker.global_position)
	_check(unsafe_old_route and not (watch["on_road"] as Vector3).is_finite(),
		"a frightened walker who has left the crossing waits for a new route (old route crossed road %s, asphalt sample %s)"
		% [unsafe_old_route, watch["on_road"]])
	_clear()


## The same head-on walk where the player sees it: there the recorded steps (PedSteps) move people.
func _pass_near_player() -> void:
	_far.global_position = Vector3(0.0, 1.0, 12.0)
	var a := _ped(Vector3(-6.0, 1.05, 0.0), 1)
	var b := _ped(Vector3(6.0, 1.05, 0.15), 2)
	a._target = Vector3(8.0, 1.05, 0.0)
	b._target = Vector3(-8.0, 1.05, 0.15)
	a._retarget_wait = 99.0
	b._retarget_wait = 99.0
	var st := {"closest": INF, "played": 0}
	await _run(9.0, func() -> void:
		var d := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
		st["closest"] = minf(float(st["closest"]), d)
		st["played"] = maxi(int(st["played"]), a.steps.played + b.steps.played))
	var passed := a.global_position.x > b.global_position.x
	_check(passed and float(st["closest"]) > 0.75 and int(st["played"]) > 0,
		"two walkers near the player pass each other with room to spare (passed %s, closest %.2f m, recorded moves %d)" % [passed, st["closest"], st["played"]])
	_clear()
	_far.global_position = Vector3(250.0, 1.0, 250.0)


## A parked car in the way, seen by the player: round it, not through it (walkers don't collide with cars).
func _round_a_car() -> void:
	_far.global_position = Vector3(0.0, 1.0, 32.0)
	var p := _ped(Vector3(-8.0, 1.05, 20.0), 1)
	p._target = Vector3(10.0, 1.05, 20.0)
	p._retarget_wait = 99.0
	var car := Node3D.new() # what steers him is the list of vehicles, not a body
	add_child(car)
	car.global_position = Vector3(0.0, 1.0, 20.5)
	WorldRegistry.active_vehicles.append(car)
	var st := {"inside": false}
	await _run(13.0, func() -> void:
		var at := car.to_local(p.global_position)
		st["inside"] = bool(st["inside"]) or absf(at.x) < 0.95 and absf(at.z) < 2.2)
	_check(p.global_position.x > 5.0 and not bool(st["inside"]), "a walker near the player goes round a parked car (through it %s, got to x %.1f)" % [st["inside"], p.global_position.x])
	WorldRegistry.active_vehicles.erase(car)
	car.free()
	_clear()
	_far.global_position = Vector3(250.0, 1.0, 250.0)


## Making room is a slow step. A car coming in the middle of it still gets the fast dive.
func _dive_after_making_room() -> void:
	var p := _ped(Vector3(0.0, 1.05, 40.0), 5)
	await get_tree().physics_frame
	p._dodge_dir = Vector3.RIGHT
	p._dodge_timer = PedUpkeep.STEP_ASIDE_S
	p._dodge_speed = PedUpkeep.STEP_ASIDE_MPS
	var car := RigidBody3D.new()
	car.gravity_scale = 0.0
	add_child(car)
	car.global_position = p.global_position - Vector3(0.0, 0.0, 6.0)
	car.linear_velocity = Vector3(0.0, 0.0, 14.0)
	WorldRegistry.active_vehicles.append(car)
	p._check_oncoming_vehicles()
	_check(p._dodge_timer > 0.8 and p._dodge_speed > 6.0, "a car during a slow side step: he dives at full speed (%.1f m/s)" % p._dodge_speed)
	WorldRegistry.active_vehicles.erase(car)
	car.free()
	_clear()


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

	await _check_downtown_sidestep(graph)
	await _off_the_road_edge(graph)
	await _off_the_grass(graph)
	_shelter_this_side(graph)
	await _leave_the_wall(graph)
	await _local_goes_on(graph)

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


## A real Downtown sidewalk with a clear sidestep inland and asphalt within the same step the other way.
func _find_sidestep_kerb(graph: RoadGraph) -> Array[Vector3]:
	for value: Variant in graph.edges.values():
		var edge := value as RoadGraph.RoadEdge
		for i in range(1, edge.centerline.size() - 1):
			var centre := edge.centerline[i]
			if PedestrianManager.district_id_at(centre) != "downtown":
				continue
			var along := edge.centerline[i + 1] - edge.centerline[i - 1]
			var right := Vector3(along.z, 0.0, -along.x).normalized()
			for roadward: Vector3 in [right, -right]:
				for gap: float in [0.6, 1.0, 1.4, 1.8]:
					var guess := centre - roadward * (edge.total_width * 0.5 + gap)
					var start := WorldRegistry.walk_floor(guess + Vector3.UP * 0.3)
					if not start.is_finite() or WorldRegistry.is_point_on_road(start, 0.2):
						continue
					var along_kerb := Vector3.UP.cross(roadward)
					var into_road := (roadward + along_kerb * 0.3).normalized()
					var inside := start + into_road * 2.8
					var clear := start + (-roadward + along_kerb * 0.3).normalized() * 1.35
					if not WorldRegistry.is_point_on_road(inside, -0.2) or not WorldRegistry.is_paved_walk_spot(clear):
						continue
					if PedCrossing.distance_to_crosswalk(graph, inside) <= 3.0:
						continue
					if not PedestrianAgent.has_patrol_clearance(get_world_3d(), start, inside):
						continue
					if PedestrianAgent.has_patrol_clearance(get_world_3d(), start, clear):
						return [start, along_kerb]
	return []


func _check_downtown_sidestep(graph: RoadGraph) -> void:
	var site := _find_sidestep_kerb(graph)
	if site.is_empty():
		_check(false, "a clear Downtown kerb site for the sidestep")
		return
	var start := site[0] + Vector3.UP * 0.05
	var walker := _ped(start, 51)
	walker._retarget_wait = 99.0
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = start - site[1] * 0.9
	await get_tree().physics_frame
	_mgr.sense_player(pawn, true, false, Vector3.ZERO, PedestrianManager.CLOSE_STAND_S + 0.1)
	var watch := {"road_sample": Vector3.INF, "left_pavement": false}
	await _run(1.0, func() -> void:
		var at := walker.global_position
		if WorldRegistry.is_point_on_road(at, 0.0):
			watch["road_sample"] = at
		watch["left_pavement"] = bool(watch["left_pavement"]) or not WorldRegistry.is_paved_walk_spot(at))
	var moved := walker.global_position - start
	var movement_m := Vector2(moved.x, moved.z).length()
	_check(movement_m > 0.35 and not bool(watch["left_pavement"]) and not (watch["road_sample"] as Vector3).is_finite(),
		"a Downtown walker makes room and stays on the sidewalk (moved %.2f m, start %s, road sample %s)" % [movement_m, start, watch["road_sample"]])
	pawn.queue_free()
	_clear()


## Half a metre into the road with no goal left, every way counts as crossing it: he goes back to the kerb.
func _off_the_road_edge(graph: RoadGraph) -> void:
	var site := _find_sidestep_kerb(graph)
	var at := site[0] if not site.is_empty() else Vector3.INF
	for _i in 60:
		if at.is_finite() and not WorldRegistry.is_point_on_road(at, -0.5):
			at += site[1].cross(Vector3.UP) * 0.1
	var stranded := at.is_finite() and WorldRegistry.is_point_on_road(at, -0.5)
	var left := 0
	for i in 3 if stranded else 0:
		var walker := _ped(at + Vector3.UP * 0.05, 54 + i)
		await _run(8.0)
		if not WorldRegistry.is_point_on_road(walker.global_position, 0.0):
			left += 1
		_clear()
	_check(left == 3, "a walker who ended up in the road without a goal gets off it within 8 s (%d of 3)" % left)


## Behind the pavement (on the way to a bench) no way counts as walkable: he goes back to the pavement.
func _off_the_grass(graph: RoadGraph) -> void:
	var site := _find_sidestep_kerb(graph)
	var at := site[0] if not site.is_empty() else Vector3.INF
	var inland := -site[1].cross(Vector3.UP) if not site.is_empty() else Vector3.ZERO
	for _i in 40:
		if at.is_finite() and WorldRegistry.is_paved_walk_spot(at):
			at += inland * 0.25
	at += inland * 2.0
	var free := at.is_finite() and not WorldRegistry.is_paved_walk_spot(at) and PedestrianAgent.has_patrol_clearance(get_world_3d(), at, at)
	var back := 0
	for i in 3 if free else 0:
		var walker := _ped(at + Vector3.UP * 0.05, 57 + i)
		await _run(8.0)
		if WorldRegistry.is_paved_walk_spot(walker.global_position):
			back += 1
		_clear()
	_check(back == 3, "a walker who ended up behind the pavement without a goal is back on it within 8 s (%d of 3)" % back)


## In a storm nobody runs through the traffic to a shelter across the street.
func _shelter_this_side(graph: RoadGraph) -> void:
	var site := _find_sidestep_kerb(graph)
	if site.is_empty():
		_check(false, "a clear Downtown kerb site for the shelter")
		return
	var over := site[0] + site[1].cross(Vector3.UP) * 18.0
	PedPoi.register_world_spot(&"bus_shelter", over, site[1])
	var walker := _ped(site[0], 60)
	var act := PedUpkeep.shelter_activity(walker)
	_check(PedestrianManager._crosses_road(site[0], over) and (act == null or not PedestrianManager._crosses_road(site[0], act.spot)), "a shelter across the street sends nobody over the road")
	_clear()


## A walker whose shoulder touches a wall can still choose a way along it, never through it.
func _leave_the_wall(graph: RoadGraph) -> void:
	var site := _find_sidestep_kerb(graph)
	if site.is_empty():
		_check(false, "a clear Downtown kerb site for the wall")
		return
	var start := site[0] + Vector3.UP * 0.05
	var inland := -site[1].cross(Vector3.UP)
	var walker := _ped(start, 52)
	walker._retarget_wait = 99.0
	var clear_before := walker._clear_patrol_path(start + site[1] * 5.0) or walker._clear_patrol_path(start - site[1] * 5.0)
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.STATIC
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 3.0, 14.0)
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	wall.global_transform = Transform3D(Basis.looking_at(site[1]), start + inland * (0.34 + 0.25) + Vector3.UP) # face at the body's own radius
	await get_tree().physics_frame
	await get_tree().physics_frame
	var along := walker._clear_patrol_path(start + site[1] * 5.0) or walker._clear_patrol_path(start - site[1] * 5.0)
	_check(clear_before and along, "a walker touching a wall can set off along it (without the wall %s, with it %s)" % [clear_before, along])
	_check(not walker._clear_patrol_path(start + inland * 4.0), "but not through it")
	wall.free()
	_clear()


## A recurring local walks his short leg, then gets on with an ordinary day: no pacing on the spot.
func _local_goes_on(graph: RoadGraph) -> void:
	const Locals := preload("res://core/ai/city_local_schedules.gd")
	var site := _find_sidestep_kerb(graph)
	if site.is_empty():
		_check(false, "a clear Downtown kerb site for the local")
		return
	var home := site[0] + Vector3.UP * 0.03
	var goal := home + site[1] * 6.0
	if not _mgr._local_leg(home, goal):
		goal = home - site[1] * 6.0
	var walker := _ped(home, 53)
	var claim := Locals.claim(&"walker", "edge_audit", walker, home, goal, GameSession.time_hours, &"commuter")
	walker._pick_next_target()
	var st := {"turns": 0, "way": Vector3.ZERO}
	await _run(20.0, func() -> void:
		var v := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
		if v.length() > 0.8:
			if v.normalized().dot(st["way"]) < -0.7:
				st["turns"] = int(st["turns"]) + 1
			st["way"] = v.normalized())
	_check(not claim.is_empty() and _mgr._local_leg(home, goal) and int(st["turns"]) <= 5, "a recurring local does not pace up and down (%d about-turns in 20 s)" % st["turns"])
	Locals.release(walker, walker.global_position, GameSession.time_hours)
	_clear()
