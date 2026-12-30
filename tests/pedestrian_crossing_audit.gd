extends Node3D
## Headless checks for NPC plan Task 1 (crossings and lights). Part 1 runs traffic on a
## built 4-way light: a car on green stops short of a claimed crosswalk and moves on when it
## frees, and a turning car holds short of a claimed exit crosswalk, also once inside the
## junction. Part 2 runs walkers at a Downtown light in the full game: people cross only at
## crosswalks, start only on their walk signal, finish a crossing when the light turns, far
## walkers never start one, and crossings do happen. Failures print "Assertion failed: ...".

const TrafficAgentScript := preload("res://modules/traffic/traffic_agent_3d.gd")
const IntersectionScript := preload("res://modules/traffic/intersection_controller.gd")
const EXPECTED_CHECKS := 19
const TIME_SCALE := 4.0
const WATCH_S := 120.0
const SAMPLE_S := 0.25
const KERB_RETURN_S := 12.0
const WALKERS := 10

var _failures := 0
var _checks := 0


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
	await _traffic_part()
	await _walker_part()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	Engine.time_scale = 1.0
	print("PASS pedestrian_crossing_audit: %d checks" % _checks if _failures == 0 else "FAIL pedestrian_crossing_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Part 1: traffic yields ------------------------------------------------------------

func _traffic_part() -> void:
	GameSession.started = true
	GameSession.paused = false
	GameSession.active_pawn = null
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.TERRAIN
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	cs.shape = box
	ground.add_child(cs)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0)
	var graph := RoadGraph.new()
	var ns := PackedVector3Array()
	var ew := PackedVector3Array()
	for i in 31:
		ns.append(Vector3(0.0, 0.0, -150.0 + 10.0 * i))
		ew.append(Vector3(-150.0 + 10.0 * i, 0.0, 0.0))
	var descs: Array[Dictionary] = [
		{"road_id": &"xing_ns", "points": ns, "road_width": 12.0, "speed_limit_mps": 12.0},
		{"road_id": &"xing_ew", "points": ew, "road_width": 12.0, "speed_limit_mps": 12.0},
	]
	graph.build_from_road_descriptors(descs)
	var node: RoadGraph.RoadNode = null
	for n: Variant in graph.nodes.values():
		var rn := n as RoadGraph.RoadNode
		if rn.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT:
			node = rn
	_check(node != null and node.crosswalk_segments.size() == 4, "the test cross has a 4-way light with four crosswalks")
	if node == null:
		_checks += 3
		return
	var ctrl := IntersectionScript.new()
	add_child(ctrl)
	ctrl.setup_from_road_graph(graph, false)
	var prev_graph := WorldRegistry.road_graph
	var prev_ctrl := WorldRegistry.intersection_controller
	WorldRegistry.road_graph = graph
	WorldRegistry.intersection_controller = ctrl
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0.0, 40.0, -40.0)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	Engine.time_scale = TIME_SCALE

	# A car on the green approach, 45 m out, with its own crosswalk claimed by a walker.
	var green_edge := StringName(node.phase_groups[0][0])
	var walker := Node.new()
	add_child(walker)
	var car := _car_toward(graph, node, green_edge, 45.0)
	var cw_in := PedCrossing.crosswalk_index_for_edge(node, green_edge)
	PedCrossing.claim(walker, node.node_id, cw_in)
	var min_gap := INF
	for _s in 12:
		_hold_green(ctrl, node, 0)
		await _run(1.0)
		min_gap = minf(min_gap, _nose_gap(car, node.crosswalk_segments[cw_in]))
	var stopped := car.velocity.length() < 0.3
	_check(stopped and min_gap >= 1.0, "a car on green stops with its nose at least 1 m short of a claimed crosswalk (gap %.2f m, speed %.2f)" % [min_gap, car.velocity.length()])
	PedCrossing.release(walker, node.node_id, cw_in)
	var moved := false
	for _s in 8:
		_hold_green(ctrl, node, 0)
		await _run(0.25)
		moved = moved or car.velocity.length() > 1.0
	_check(moved, "the car moves on within 2 s of the crosswalk freeing")
	car.queue_free()

	# A turning car: the exit crosswalk is claimed before it reaches the line, then again once
	# it is inside the junction. It must stop short both times.
	var car2 := _car_toward(graph, node, green_edge, 45.0)
	var turn := _turn_plan(car2, graph, node, green_edge)
	car2._planned_turn = turn
	var cw_out := PedCrossing.crosswalk_index_for_edge(node, turn["edge_id"] as StringName)
	PedCrossing.claim(walker, node.node_id, cw_out)
	var held_out := true
	for _s in 10:
		_hold_green(ctrl, node, 0)
		await _run(1.0)
		held_out = held_out and not car2._in_junction
	PedCrossing.release(walker, node.node_id, cw_out)
	var entered := false
	for _s in 40:
		_hold_green(ctrl, node, 0)
		await _run(0.25)
		if car2._in_junction:
			entered = true
			break
	PedCrossing.claim(walker, node.node_id, cw_out)
	var crossed := false
	for _s in 24:
		_hold_green(ctrl, node, 0)
		await _run(0.25)
		var g := _nose_gap(car2, node.crosswalk_segments[cw_out])
		crossed = crossed or (car2._in_junction and g < 0.2) or (not car2._in_junction and car2._edge_id == turn["edge_id"])
	_check(held_out and entered and not crossed, "a turning car waits for a claimed exit crosswalk, before and inside the junction (waited %s, entered %s, crossed %s)" % [held_out, entered, crossed])
	PedCrossing.release(walker, node.node_id, cw_out)
	car2.queue_free()
	walker.queue_free()
	cam.queue_free()
	ctrl.queue_free()
	ground.queue_free()
	WorldRegistry.road_graph = prev_graph
	WorldRegistry.intersection_controller = prev_ctrl
	Engine.time_scale = 1.0
	await get_tree().physics_frame


func _hold_green(ctrl: IntersectionController, node: RoadGraph.RoadNode, group: int) -> void:
	var d: Dictionary = ctrl._controllers[node.node_id]
	d["cycle_time"] = float(group) * IntersectionController.PHASE_LEN_SEC + 2.0
	ctrl._evaluate_node(d, 0.0, false)


func _car_toward(graph: RoadGraph, node: RoadGraph.RoadNode, edge_id: StringName, dist: float) -> TrafficAgent3D:
	var edge: RoadGraph.RoadEdge = graph.edges[edge_id]
	var dir := 1 if edge.end_node_id == node.node_id else -1
	var lane := TrafficDirector.get_edge_lane(edge, dir)
	var best := 0
	for i in lane.size():
		var dd := Vector2(lane[i].x - node.position.x, lane[i].z - node.position.z).length()
		var bd := Vector2(lane[best].x - node.position.x, lane[best].z - node.position.z).length()
		if absf(dd - dist) < absf(bd - dist):
			best = i
	var car := TrafficAgentScript.new() as TrafficAgent3D
	add_child(car)
	car.reset_for_graph_edge(graph, edge_id, dir, mini(best + 1, lane.size() - 1), lane[best] + Vector3.UP * 0.3, 12.0)
	car.global_position = lane[best] + Vector3.UP * 0.3
	var nxt := lane[mini(best + 1, lane.size() - 1)]
	car.rotation.y = atan2(nxt.x - lane[best].x, nxt.z - lane[best].z)
	return car


## A left or right turn out of node (not straight on, not back).
func _turn_plan(car: TrafficAgent3D, graph: RoadGraph, node: RoadGraph.RoadNode, in_edge: StringName) -> Dictionary:
	var in_dir: Vector3 = (node.incoming_dirs[in_edge] as Vector3).normalized()
	for eid: String in node.connected_edge_ids:
		var id := StringName(eid)
		if id == in_edge:
			continue
		var out_dir: Vector3 = -(node.incoming_dirs[id] as Vector3).normalized()
		if absf(in_dir.dot(out_dir)) > 0.5:
			continue
		var e: RoadGraph.RoadEdge = graph.edges[id]
		var d := 1 if e.start_node_id == node.node_id else -1
		return {"edge": e, "edge_id": id, "dir": d, "pts": TrafficDirector.get_edge_lane(e, d), "weight": 1.0, "node_id": node.node_id}
	return car._planned_turn


func _nose_gap(car: TrafficAgent3D, cw: Dictionary) -> float:
	var fwd := Vector3(sin(car.rotation.y), 0.0, cos(car.rotation.y))
	var nose := car.global_position + fwd * car._body_half_len
	var a: Vector3 = cw["a"]
	var b: Vector3 = cw["b"]
	var p := Geometry3D.get_closest_point_to_segment(Vector3(nose.x, a.y, nose.z), a, b)
	var to := Vector3(p.x - nose.x, 0.0, p.z - nose.z)
	return to.length() if to.dot(fwd) >= 0.0 else -to.length()


# --- Part 2: walkers in the game ---------------------------------------------------------

func _walker_part() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 20:
		await get_tree().physics_frame
	GameSession.time_hours = 12.0
	GameSession.day_speed_hours_per_min = 0.0
	var graph := WorldRegistry.road_graph as RoadGraph
	var mgr: PedestrianManager = main.ped_mgr
	var dt_center := Vector3.ZERO
	for d: Dictionary in WorldRegistry.districts:
		if str(d.get("id", "")) == "downtown":
			dt_center = d.get("center", Vector3.ZERO)
	var node: RoadGraph.RoadNode = null
	var best := INF
	for n: Variant in graph.nodes.values():
		var rn := n as RoadGraph.RoadNode
		if rn.control_type != RoadGraph.ControlType.TRAFFIC_LIGHT:
			continue
		var d := Vector2(rn.position.x - dt_center.x, rn.position.z - dt_center.z).length()
		if d < best:
			best = d
			node = rn
	_check(node != null, "Downtown has a light junction")
	if node == null:
		_checks += 9
		return
	# The manager would thin and respawn the test walkers; they are placed by hand here.
	mgr.set_process(false)
	for p in mgr._peds.duplicate():
		mgr._release_ped(p)
	var player := GameSession.player as Node3D
	player.global_position = WorldRegistry.find_safe_ground_point(Vector2(node.position.x + 14.0, node.position.z + 14.0))

	# Far walkers never start a crossing.
	var far := _spawn_near(mgr, node, 0, 4242)
	var lod1_ok := far != null
	if far != null:
		far.set_ai_lod(1)
		for _i in 40:
			far._pick_next_target()
			lod1_ok = lod1_ok and far._cross_phase == PedCrossing.Phase.NONE
		var fp := far.global_position
		far._begin_crossing({"node_id": node.node_id, "cw_idx": 0, "kerb_a": fp, "kerb_b": fp + Vector3.RIGHT * 9.0, "a": fp, "b": fp + Vector3.RIGHT * 8.0, "midblock": false})
		far._cross_phase = PedCrossing.Phase.WAIT
		far._decide_motion(0.1, false)
		lod1_ok = lod1_ok and far._cross_phase == PedCrossing.Phase.NONE and PedCrossing.claim_count() == 0
		far.set_ai_lod(0)
	_check(lod1_ok, "a far walker never plans or starts a crossing and drops a waiting plan (spawned %s, claims %d)" % [far != null, PedCrossing.claim_count()])

	# Someone halfway across when the light turns reaches the far kerb in time.
	var mid := _spawn_near(mgr, node, 1, 99)
	var reached_s := INF
	if mid != null:
		var cw: Dictionary = node.crosswalk_segments[0]
		var a: Vector3 = cw["a"]
		var b: Vector3 = cw["b"]
		var across := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var centre := a.lerp(b, 0.5)
		mid.global_position = WorldRegistry.walk_floor(centre + Vector3.UP * 2.0) if WorldRegistry.walk_floor(centre + Vector3.UP * 2.0).is_finite() else centre
		mid._begin_crossing({"node_id": node.node_id, "cw_idx": 0, "kerb_a": a - across * 0.6, "kerb_b": b + across * 0.6, "a": a, "b": b, "midblock": false})
		mid._cross_phase = PedCrossing.Phase.CROSS
		mid._cross_leg = 1
		PedCrossing.claim(mid, node.node_id, 0)
		mid._cross_claimed = true
		var d: Dictionary = WorldRegistry.intersection_controller._controllers[node.node_id]
		var t := 0.0
		while t < 10.0:
			# Make it the crossed edge's green now: walkers must clear it.
			var grp := 0
			for g in node.phase_groups.size():
				if node.phase_groups[g].has(String(cw["edge_id"])):
					grp = g
			d["cycle_time"] = float(grp) * IntersectionController.PHASE_LEN_SEC + 0.5
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			if mid.crossings_done > 0:
				reached_s = t
				break
		mgr._release_ped(mid)
	_check(reached_s <= PedCrossing.CROSS_CLEAR_S, "a walker caught mid-crossing by a light change reaches the far kerb within %.0f s (%.1f s)" % [PedCrossing.CROSS_CLEAR_S, reached_s])

	await _check_after_a_scare(mgr, node)
	await _check_scared_twice(mgr, node)

	# Ten walkers around the junction for two simulated minutes.
	var walkers: Array[PedestrianAgent] = []
	for i in WALKERS:
		var p := _spawn_near(mgr, node, i, 1000 + i)
		if p != null:
			walkers.append(p)
	Engine.time_scale = TIME_SCALE
	var bad_asphalt := 0
	var bad_downtown := 0
	var bad_start := 0
	var samples := 0
	var returning := {} # walker -> seconds on the way back to the kerb
	var been_off := {} # walkers on that way who had already left the road
	var back_on := 0
	var longest_return := 0.0
	var crossings := 0
	var prev_phase := {}
	var done_before := {}
	for w in walkers:
		done_before[w.get_instance_id()] = 0
	var t2 := 0.0
	var sample_t := 0.0
	while t2 < WATCH_S:
		await get_tree().physics_frame
		var step := get_physics_process_delta_time()
		t2 += step
		sample_t += step
		for w in walkers:
			if not is_instance_valid(w) or not mgr._peds.has(w):
				continue
			var id := w.get_instance_id()
			var ph: int = w._cross_phase
			if prev_phase.get(id, PedCrossing.Phase.NONE) == PedCrossing.Phase.WAIT and ph == PedCrossing.Phase.CROSS:
				var n := graph.nodes.get(w._cross["node_id"], null) as RoadGraph.RoadNode
				if n != null and n.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT:
					if not WorldRegistry.intersection_controller.is_crosswalk_walkable(n.node_id, int(w._cross["cw_idx"])):
						bad_start += 1
			prev_phase[id] = ph
		if sample_t < SAMPLE_S:
			continue
		sample_t = 0.0
		for w in walkers:
			if not is_instance_valid(w) or not mgr._peds.has(w):
				continue
			if w._flee_timer > 0.0 or w._dodge_timer > 0.0 or w._state != PedestrianAgent.PedState.PATROL:
				been_off.erase(w.get_instance_id())
				continue
			if w._kerb_return: # a car scared him onto the road, and he is on his way to the nearest kerb
				returning[w.get_instance_id()] = float(returning.get(w.get_instance_id(), 0.0)) + SAMPLE_S
				longest_return = maxf(longest_return, returning[w.get_instance_id()])
				# The nearest kerb is never across the street: once off the road, he stays off it.
				if not WorldRegistry.is_point_on_road(w.global_position, 0.0):
					been_off[w.get_instance_id()] = true
				elif been_off.has(w.get_instance_id()):
					back_on += 1
				continue
			returning.erase(w.get_instance_id())
			been_off.erase(w.get_instance_id())
			samples += 1
			if not WorldRegistry.is_point_on_road(w.global_position, 0.0):
				continue
			var d_cw := PedCrossing.distance_to_crosswalk(graph, w.global_position)
			var dist_id := PedestrianManager.district_id_at(w.global_position)
			if d_cw > 2.0:
				if dist_id in PedCrossing.NO_MIDBLOCK_DISTRICTS:
					bad_downtown += 1
				elif not bool(w._cross.get("midblock", false)):
					bad_asphalt += 1
	for w in walkers:
		if is_instance_valid(w):
			crossings += w.crossings_done

	Engine.time_scale = 1.0
	print("crossing audit: %d walkers, %d samples, %d crossings, asphalt off-crosswalk %d, downtown mid-block %d, early starts %d" % [walkers.size(), samples, crossings, bad_asphalt, bad_downtown, bad_start])
	_check(walkers.size() >= 8 and samples > 1000, "walkers were placed and watched (%d walkers, %d samples)" % [walkers.size(), samples])
	_check(bad_asphalt == 0, "walkers stand on asphalt only on a crosswalk or a planned mid-block crossing (%d samples)" % bad_asphalt)
	_check(bad_downtown == 0, "nobody crosses mid-block Downtown or in Midtown (%d samples)" % bad_downtown)
	_check(longest_return <= KERB_RETURN_S, "whoever a car scared onto the road is off it again within %.0f s (%.1f s)" % [KERB_RETURN_S, longest_return])
	_check(back_on == 0, "nobody on his way back to the kerb walks onto the road again (%d samples)" % back_on)
	_check(bad_start == 0, "nobody starts a crossing without the walk signal (%d starts)" % bad_start)
	_check(crossings >= 3, "people do cross: at least 3 crossings in %d s (%d)" % [int(WATCH_S), crossings])
	_check(PedCrossing.claim_count() <= walkers.size(), "claims are not leaked (%d)" % PedCrossing.claim_count())
	for w in walkers:
		if is_instance_valid(w) and mgr._peds.has(w):
			mgr._release_ped(w)
	if is_instance_valid(far) and mgr._peds.has(far):
		mgr._release_ped(far)
	_check(PedCrossing.claim_count() == 0, "recycled walkers free their crosswalks (%d left)" % PedCrossing.claim_count())



## Someone who ran from a car can end up across the street from where he was going. He may not walk
## straight back through the traffic to that old goal (seen Downtown with fuller streets, 2026-12-23).
func _check_after_a_scare(mgr: PedestrianManager, node: RoadGraph.RoadNode) -> void:
	var cw: Dictionary = node.crosswalk_segments[0]
	var a: Vector3 = cw["a"]
	var b: Vector3 = cw["b"]
	var across := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var along := across.cross(Vector3.UP)
	if along.dot(a.lerp(b, 0.5) - node.position) < 0.0:
		along = -along
	var goal := a - across * 2.5 + along * 22.0
	for case: Array in [["on the far pavement", b + across * 2.5 + along * 22.0, 0.0], ["on the asphalt", a.lerp(b, 0.75) + along * 22.0, 6.0]]:
		var p := _spawn_near(mgr, node, 3, 77)
		if p == null:
			_check(false, "a walker for the scare %s" % case[0])
			continue
		var at := WorldRegistry.walk_floor((case[1] as Vector3) + Vector3.UP * 2.0)
		p.global_position = at if at.is_finite() else case[1] as Vector3
		p._target = goal
		p.alert_flee(p.global_position - along * 4.0)
		p._flee_timer = 0.05
		var t := 0.0
		var on_road_s := 0.0
		var late := 0.0
		while t < 12.0:
			await get_tree().physics_frame
			var step := get_physics_process_delta_time()
			t += step
			if WorldRegistry.is_point_on_road(p.global_position, 0.0) and PedCrossing.distance_to_crosswalk(WorldRegistry.road_graph as RoadGraph, p.global_position) > 2.0:
				on_road_s += step
				late = t
		_check(late <= float(case[2]), "after a scare that ends %s he is off the street within %.0f s and stays off (last on it after %.1f s, %.1f s in all)" % [case[0], case[2], late, on_road_s])
		mgr._release_ped(p)


## Scared on the road, and once more before he reached the kerb: the second run ends on the other
## pavement, and the kerb he was going to is across the street now (review, 2026-12-23).
func _check_scared_twice(mgr: PedestrianManager, node: RoadGraph.RoadNode) -> void:
	var cw: Dictionary = node.crosswalk_segments[0]
	var a: Vector3 = cw["a"]
	var b: Vector3 = cw["b"]
	var across := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var along := across.cross(Vector3.UP)
	if along.dot(a.lerp(b, 0.5) - node.position) < 0.0:
		along = -along
	var p := _spawn_near(mgr, node, 3, 77)
	if p == null:
		_check(false, "a walker to scare twice")
		return
	p.global_position = a.lerp(b, 0.25) + along * 22.0
	var first_kerb := p._back_to_kerb()
	var far := b + across * 2.5 + along * 22.0
	var floor_there := WorldRegistry.walk_floor(far + Vector3.UP * 2.0)
	if floor_there.is_finite():
		far = floor_there
	p.global_position = far
	p.alert_flee(far - along * 4.0)
	p._flee_timer = 0.05
	var t := 0.0
	var on_road_s := 0.0
	while t < 12.0:
		await get_tree().physics_frame
		var step := get_physics_process_delta_time()
		t += step
		if WorldRegistry.is_point_on_road(p.global_position, 0.0) and PedCrossing.distance_to_crosswalk(WorldRegistry.road_graph as RoadGraph, p.global_position) > 2.0:
			on_road_s += step
	_check(first_kerb and on_road_s == 0.0, "scared twice, he doesn't walk back across the street to the first kerb (first kerb %s, %.1f s on the road)" % [first_kerb, on_road_s])
	mgr._release_ped(p)


## A walker on a sidewalk spot around node, seeded so runs repeat.
func _spawn_near(mgr: PedestrianManager, node: RoadGraph.RoadNode, i: int, seed: int) -> PedestrianAgent:
	for attempt in 24:
		var ang := TAU * float(i * 5 + attempt) / 13.0
		var r := 14.0 + float((i + attempt) % 4) * 6.0
		var guess := node.position + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var sw := WorldRegistry.nearest_sidewalk(guess, 20.0)
		if sw.is_empty():
			continue
		var pt := WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.5)
		if not pt.is_finite() or WorldRegistry.is_point_on_road(pt, 0.5):
			continue
		var ped := mgr._pool.acquire() as PedestrianAgent
		if ped == null:
			return null
		ped.rng.seed = seed
		ped.reset_for_spawn(pt + Vector3.UP * 0.03)
		mgr._peds.append(ped)
		return ped
	return null
