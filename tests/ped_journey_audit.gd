extends Node3D
## Whole journeys (CITY-009), the faults found on the way: two people never get the same place in a
## queue; nobody sets off at a light who can't be over before the cars get green; a witness gets on with
## his day; nobody stands at the edge of his range for good; and the airfield's two guards walk the gate
## line or stand there, and don't pace over the same two metres.

var _failures := 0
var _checks := 0
var _mgr: PedestrianManager


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	_queue_places()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i in 30:
		await get_tree().physics_frame
	GameSession.time_hours = 13.0
	GameSession.day_speed_hours_per_min = 0.0
	GameSession.weather = "clear"
	_mgr = main.ped_mgr
	Engine.time_scale = 2.0
	await _crossings()
	await _after_a_fright()
	await _far_from_home()
	_mgr.set_process(true)
	await _guards()
	Engine.time_scale = 1.0
	print("PASS ped_journey_audit: %d checks" % _checks if _failures == 0 else "FAIL ped_journey_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _queue_places() -> void:
	PedPoi.clear_claims()
	var people: Array[Node] = [Node.new(), Node.new(), Node.new()]
	var ids := people.map(func(n: Node) -> int: return n.get_instance_id())
	var at := Vector3(5.0, 0.0, 5.0)
	PedPoi.claim_slot(&"atm", at, Vector3.BACK, ids[0])
	var second := PedPoi.claim_slot(&"atm", at, Vector3.BACK, ids[1])
	PedPoi.release_slot(ids[0]) # the first has his money and goes
	var third := PedPoi.claim_slot(&"atm", at, Vector3.BACK, ids[2])
	_check(second["ok"] and third["ok"] and (second["pos"] as Vector3).distance_to(third["pos"]) > 1.0 and int(third["slot"]) == 0,
		"the next at a cash machine takes the free place, not the one somebody stands on (slots %s and %s)" % [second["slot"], third["slot"]])
	for n in people:
		n.free()
	PedPoi.clear_claims()


func _empty_street() -> void:
	_mgr.set_process(false)
	for p in _mgr._peds.duplicate():
		_mgr._release_ped(p)


func _walker(at: Vector3, seed: int) -> PedestrianAgent:
	var p := _mgr._pool.acquire() as PedestrianAgent
	p.rng.seed = seed
	p.reset_for_spawn(at + Vector3.UP * 0.03)
	p._walk_speed = 1.7
	_mgr._peds.append(p)
	return p


## Crosswalks with lights, one each in Downtown, Arts Neon and Old Town: [node, index, kerb_a, kerb_b, a, b].
func _crosswalks(graph: RoadGraph) -> Array[Array]:
	var out: Array[Array] = []
	for at: Vector3 in [Vector3(0.0, 1.6, 0.0), Vector3(340.0, 1.6, -180.0), Vector3(340.0, 2.1, 200.0)]:
		_some_crosswalks(graph, at, out)
	return out


func _some_crosswalks(graph: RoadGraph, at: Vector3, out: Array[Array]) -> void:
	var had := out.size()
	for c in PedCrossing.crosswalks_near(graph, at, 60.0):
		var node := graph.nodes[c["node_id"]] as RoadGraph.RoadNode
		if node.control_type != RoadGraph.ControlType.TRAFFIC_LIGHT:
			continue
		var a: Vector3 = c["a"]
		var b: Vector3 = c["b"]
		var across := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var ka := PedCrossing._kerb_spot(a, -across, at.y)
		var kb := PedCrossing._kerb_spot(b, across, at.y)
		if ka.is_finite() and kb.is_finite():
			out.append([node, int(c["cw_idx"]), ka, kb, a, b])
			if out.size() >= had + 1:
				return


## Lights of this junction so that crosswalk `idx` has `left` seconds of walk left.
func _set_light(node: RoadGraph.RoadNode, idx: int, left: float) -> void:
	var d: Dictionary = WorldRegistry.intersection_controller._controllers[node.node_id]
	var group := 0
	for g in node.phase_groups.size():
		if node.phase_groups[g].has(String(node.crosswalk_segments[idx]["edge_id"])):
			group = g
	d["cycle_time"] = fposmod(float(group) * IntersectionController.PHASE_LEN_SEC - left, float(d["cycle_len"]))
	WorldRegistry.intersection_controller._evaluate_node(d, 0.0, false)


func _crossings() -> void:
	_empty_street()
	var graph := WorldRegistry.road_graph as RoadGraph
	(GameSession.player as Node3D).global_position = WorldRegistry.find_safe_ground_point(Vector2(24.0, 24.0)) + Vector3.UP * 0.3
	var ends := 0
	var red_s := 0.0
	for cw in _crosswalks(graph):
		var node := cw[0] as RoadGraph.RoadNode
		var kerb: Vector3 = cw[2]
		var plan := {"node_id": node.node_id, "cw_idx": cw[1], "kerb_a": kerb, "kerb_b": cw[3], "a": cw[4], "b": cw[5], "midblock": false}
		# Five seconds of walk left, then the cars' turn.
		var late := _walker(kerb, 720)
		late._begin_crossing(plan.duplicate())
		_set_light(node, cw[1], 5.0)
		for i in 60 * 30:
			await get_tree().physics_frame
			if late.crossings_done > 0:
				ends += 1
				break
			if late._cross_phase == PedCrossing.Phase.CROSS and WorldRegistry.is_point_on_road(late.global_position, 0.0) and PedCrossing.clearance_left(node.node_id, cw[1]) <= 0.0:
				red_s += get_physics_process_delta_time()
		_mgr._release_ped(late)
	_check(ends == 3 and red_s < 0.5, "nobody is still on the crossing when the cars get green (%.1f s over %d crossings)" % [red_s, ends])


## Who saw a robbery keeps his distance for a minute, but gets on with his day: he doesn't freeze.
func _after_a_fright() -> void:
	var here := WorldRegistry.walk_floor(Vector3(-9.3, 1.8, 40.0))
	var p := _walker(here, 740)
	p.role = &"jogger"
	PedReactions.start(p, &"watch", null, here + Vector3(0.0, 0.0, -21.0), &"store_robbery")
	p.memory.role_left = 0.2
	var went := 0.0
	for i in 60 * 6:
		await get_tree().physics_frame
		went += Vector2(p.velocity.x, p.velocity.z).length() * get_physics_process_delta_time()
	_check(here.is_finite() and p.memory.remembers(PedReactions.now_s()) and went > 6.0, "a witness 21 m away walks on (%.1f m in 12 s)" % went)
	_mgr._release_ped(p)


## 64 m from home in Arts Neon most of the street is out of a walker's range (70 m from home).
func _far_from_home() -> void:
	var on := 0
	for at: Vector3 in [Vector3(351.0, 1.6, -145.2), Vector3(319.9, 1.6, -235.8)]:
		(GameSession.player as Node3D).global_position = at + Vector3(0.0, 2.0, 20.0)
		for k in 2:
			var p := _walker(at, 750 + k)
			p.global_position = at
			p.role = &"jogger"
			p._end_activity()
			p._end_crossing()
			p._home = at + (Vector3(-64.0, 0.0, 0.0) if at.x > 340.0 else Vector3(0.0, 0.0, 64.0))
			p._target = at
			var far := 0.0
			for i in 60 * 6:
				await get_tree().physics_frame
				far = maxf(far, p.global_position.distance_to(at))
			on += int(far > 2.5)
			_mgr._release_ped(p)
	_check(on == 4, "somebody far from home still finds a way on within 12 s (%d of 4)" % on)


func _guards() -> void:
	(GameSession.player as Node3D).global_position = WorldRegistry.find_safe_ground_point(Vector2(-490.0, 430.0)) + Vector3.UP * 0.3
	SettingsManager.pedestrian_density = 0.4
	var guards: Array[PedestrianAgent] = []
	for i in 60 * 10:
		await get_tree().physics_frame
		guards = _mgr._peds.filter(func(p: PedestrianAgent) -> bool: return p.role == &"airfield_military")
		if guards.size() == 2:
			break
	var box := {}
	var went := {}
	for i in 60 * 15:
		await get_tree().physics_frame
		for g: PedestrianAgent in guards:
			var at := Vector2(g.global_position.x, g.global_position.z)
			box[g] = (box[g] as Rect2).expand(at) if box.has(g) else Rect2(at, Vector2.ZERO)
			went[g] = float(went.get(g, 0.0)) + Vector2(g.velocity.x, g.velocity.z).length() * get_physics_process_delta_time()
	var worst := 0.0
	for g: PedestrianAgent in box:
		worst = maxf(worst, float(went[g]) / maxf(1.0, (box[g] as Rect2).size.length()))
	_check(guards.size() == 2 and worst < 8.0, "the airfield's two guards don't pace up and down on one spot (%d of them, %.0f times over the same bit in 30 s)" % [guards.size(), worst])
