extends Node3D
## Two cars whose ways cross inside a junction don't drive through each other: at a four-way light one
## turns left while another comes straight on, and at an all-way stop two set off together. Seen from
## afar, where cars have no collision sums, and close by, where they do. Nobody waits for ever for it.
## Failures print "Assertion failed: ...".

const TrafficAgentScript := preload("res://modules/traffic/traffic_agent_3d.gd")
const IntersectionScript := preload("res://modules/traffic/intersection_controller.gd")
const EXPECTED_CHECKS := 6
const HEAD_STARTS_M: Array[float] = [0.0, 3.0, 6.0, 9.0, 12.0, 15.0] # the second car comes this much later
const TOUCH_M := 0.1

var _failures := 0
var _checks := 0
var _graph: RoadGraph
var _node: RoadGraph.RoadNode
var _ctrl: IntersectionController
var _pawn: Node3D


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.TERRAIN
	ground.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	cs.shape = box
	ground.add_child(cs)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0)
	_pawn = Node3D.new()
	add_child(_pawn)
	GameSession.active_pawn = _pawn
	Engine.time_scale = 4.0

	_cross(4)
	await _meet("a left turn and a car coming straight on, far off", 300.0, _way(0), Vector3.LEFT, _way(1), Vector3.FORWARD)
	await _meet("the same close by", 30.0, _way(0), Vector3.LEFT, _way(1), Vector3.FORWARD)
	await _people_on_the_exit()
	_cross(3)
	await _meet("two at an all-way stop", 300.0, _edge_from(Vector3.RIGHT), Vector3.LEFT, _edge_from(Vector3.BACK), Vector3.LEFT)

	Engine.time_scale = 1.0
	GameSession.active_pawn = null
	WorldRegistry.road_graph = null
	WorldRegistry.intersection_controller = null
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran" % [_checks, EXPECTED_CHECKS])
	print("PASS traffic_junction_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_junction_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## A junction with this many roads at 0, 0, 0; without the northern one when there are three.
func _cross(roads: int) -> void:
	_graph = RoadGraph.new()
	var ns := PackedVector3Array()
	var ew := PackedVector3Array()
	for i in 31:
		ew.append(Vector3(-150.0 + 10.0 * i, 0.0, 0.0))
		if roads == 4 or i >= 15:
			ns.append(Vector3(0.0, 0.0, -150.0 + 10.0 * i))
	var descs: Array[Dictionary] = [
		{"road_id": &"meet_ns", "points": ns, "road_width": 12.0, "speed_limit_mps": 14.0},
		{"road_id": &"meet_ew", "points": ew, "road_width": 12.0, "speed_limit_mps": 14.0},
	]
	_graph.build_from_road_descriptors(descs)
	_node = null
	for n: Variant in _graph.nodes.values():
		if (n as RoadGraph.RoadNode).connected_edge_ids.size() >= 3:
			_node = n as RoadGraph.RoadNode
	if _ctrl != null:
		_ctrl.queue_free()
	_ctrl = IntersectionScript.new()
	add_child(_ctrl)
	_ctrl.setup_from_road_graph(_graph, false)
	WorldRegistry.road_graph = _graph
	WorldRegistry.intersection_controller = _ctrl


## The road that leaves the junction this way.
func _edge_from(side: Vector3) -> StringName:
	for id: String in _node.connected_edge_ids:
		if (_node.incoming_dirs[StringName(id)] as Vector3).dot(side) < -0.9:
			return StringName(id)
	return &""


func _way(i: int) -> StringName:
	return _edge_from([Vector3.BACK, Vector3.FORWARD][i])


## A car this far out on `edge` that will leave towards `out_side`.
func _car(edge_id: StringName, out_side: Vector3, out_m: float) -> TrafficAgent3D:
	var edge: RoadGraph.RoadEdge = _graph.edges[edge_id]
	var dir := 1 if edge.end_node_id == _node.node_id else -1
	var lane := TrafficDirector.get_edge_lane(edge, dir)
	var best := 0
	for i in lane.size():
		if absf(lane[i].length() - out_m) < absf(lane[best].length() - out_m):
			best = i
	var car := TrafficAgentScript.new() as TrafficAgent3D
	add_child(car)
	car.reset_for_graph_edge(_graph, edge_id, dir, mini(best + 1, lane.size() - 1), lane[best] + Vector3.UP * 0.05, 14.0)
	var out_id := _edge_from(out_side)
	var out_edge: RoadGraph.RoadEdge = _graph.edges[out_id]
	var out_dir := 1 if out_edge.start_node_id == _node.node_id else -1
	car._planned_turn = {"edge": out_edge, "edge_id": out_id, "dir": out_dir, "pts": TrafficDirector.get_edge_lane(out_edge, out_dir), "node_id": _node.node_id}
	return car


func _meet(what: String, player_at_m: float, edge_a: StringName, out_a: Vector3, edge_b: StringName, out_b: Vector3) -> void:
	_pawn.global_position = Vector3(player_at_m, 0.0, player_at_m) * 0.7
	var deepest := -INF
	var slowest := 0.0
	var through := 0
	for later: float in HEAD_STARTS_M:
		var a := _car(edge_a, out_a, 30.0)
		var b := _car(edge_b, out_b, 30.0 + later)
		var t := 0.0
		while t < 25.0 and (a.junctions_crossed == 0 or b.junctions_crossed == 0):
			if _node.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT:
				var d: Dictionary = _ctrl._controllers[_node.node_id]
				d["cycle_time"] = (0.0 if _node.phase_groups[0].has(String(edge_a)) else IntersectionController.PHASE_LEN_SEC) + 2.0
				_ctrl._evaluate_node(d, 0.0, false)
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			deepest = maxf(deepest, _depth(a, b))
		through += a.junctions_crossed + b.junctions_crossed
		slowest = maxf(slowest, t)
		a.free()
		b.free()
		await get_tree().physics_frame
	print("[JUNCTION] %s: %.2f m into each other, %d of %d through, the last pair after %.1f s" % [what, maxf(0.0, deepest), through, HEAD_STARTS_M.size() * 2, slowest])
	if player_at_m > 100.0:
		_check(deepest <= TOUCH_M, "%s: the cars were %.2f m into each other" % [what, deepest])
	_check(through == HEAD_STARTS_M.size() * 2, "%s: everybody gets through within 25 s (%d)" % [what, through])


## People stream over the road a car wants to turn into for as long as it has green (Downtown Plaza in the
## demo). It used to stand there for good with everybody behind it; now it drives on another way.
func _people_on_the_exit() -> void:
	var edge := _way(0)
	var car := _car(edge, Vector3.LEFT, 30.0)
	var walker := Node.new()
	add_child(walker)
	var cw := PedCrossing.crosswalk_index_for_edge(_node, _edge_from(Vector3.LEFT))
	PedCrossing.claim(walker, _node.node_id, cw)
	var t := 0.0
	while t < 40.0 and car.junctions_crossed == 0:
		var d: Dictionary = _ctrl._controllers[_node.node_id]
		d["cycle_time"] = (0.0 if _node.phase_groups[0].has(String(edge)) else IntersectionController.PHASE_LEN_SEC) + 2.0
		_ctrl._evaluate_node(d, 0.0, false)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	print("[JUNCTION] a turn with people on it all the time: through %d after %.1f s" % [car.junctions_crossed, t])
	_check(car.junctions_crossed == 1 and car._edge_id != _edge_from(Vector3.LEFT), "a car whose turn never gets free of people goes another way (%d, %s)" % [car.junctions_crossed, car._edge_id])
	PedCrossing.release(walker, _node.node_id, cw)
	walker.queue_free()
	car.free()
	await get_tree().physics_frame


## How far the two hulls stand in each other seen from above, below 0 when they are apart.
func _depth(a: TrafficAgent3D, b: TrafficAgent3D) -> float:
	var out := INF
	var gap := Vector2(b.global_position.x - a.global_position.x, b.global_position.z - a.global_position.z)
	for yaw: float in [a.rotation.y, a.rotation.y + PI * 0.5, b.rotation.y, b.rotation.y + PI * 0.5]:
		var axis := Vector2(sin(yaw), cos(yaw))
		var reach := 0.0
		for c: TrafficAgent3D in [a, b]:
			var ahead := Vector2(sin(c.rotation.y), cos(c.rotation.y))
			reach += absf(ahead.dot(axis)) * c._body_half_len + absf(ahead.orthogonal().dot(axis)) * c._hull_half_w
		out = minf(out, reach - absf(gap.dot(axis)))
	return out
