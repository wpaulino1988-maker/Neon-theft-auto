extends Node3D
## Headless checks for NPC plan Task 4 (drivers react by temperament) on a built 4-way light:
## a hothead honks at the player after 1 s, an average driver after 2.5 s, a patient one
## after 5 s; a driver swerves at least 1 m from the player's car coming head-on and stays
## on the road; drivers near gunfire speed off through a red light, but still stop for
## people on the crosswalk. Failures print "Assertion failed: ...".

const TrafficAgentScript := preload("res://modules/traffic/traffic_agent_3d.gd")
const IntersectionScript := preload("res://modules/traffic/intersection_controller.gd")
const EXPECTED_CHECKS := 5

var _failures := 0
var _checks := 0
var _graph: RoadGraph
var _node: RoadGraph.RoadNode
var _ctrl: IntersectionController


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
	GameSession.started = true
	GameSession.paused = false
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.TERRAIN
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	cs.shape = box
	ground.add_child(cs)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0)
	_graph = RoadGraph.new()
	var ns := PackedVector3Array()
	var ew := PackedVector3Array()
	for i in 31:
		ns.append(Vector3(0.0, 0.0, -150.0 + 10.0 * i))
		ew.append(Vector3(-150.0 + 10.0 * i, 0.0, 0.0))
	var descs: Array[Dictionary] = [
		{"road_id": &"mood_ns", "points": ns, "road_width": 12.0, "speed_limit_mps": 14.0},
		{"road_id": &"mood_ew", "points": ew, "road_width": 12.0, "speed_limit_mps": 14.0},
	]
	_graph.build_from_road_descriptors(descs)
	for n: Variant in _graph.nodes.values():
		if (n as RoadGraph.RoadNode).control_type == RoadGraph.ControlType.TRAFFIC_LIGHT:
			_node = n as RoadGraph.RoadNode
	_ctrl = IntersectionScript.new()
	add_child(_ctrl)
	_ctrl.setup_from_road_graph(_graph, false)
	WorldRegistry.road_graph = _graph
	WorldRegistry.intersection_controller = _ctrl
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0.0, 60.0, -60.0)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	Engine.time_scale = 4.0

	await _honks()
	await _swerve()
	await _flee()

	Engine.time_scale = 1.0
	WorldRegistry.road_graph = null
	WorldRegistry.intersection_controller = null
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS traffic_temperament_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_temperament_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _car_on(edge_id: StringName, dist: float, toward_node := true) -> TrafficAgent3D:
	var edge: RoadGraph.RoadEdge = _graph.edges[edge_id]
	var dir := 1 if (edge.end_node_id == _node.node_id) == toward_node else -1
	var lane := TrafficDirector.get_edge_lane(edge, dir)
	var best := 0
	for i in lane.size():
		var dd := Vector2(lane[i].x - _node.position.x, lane[i].z - _node.position.z).length()
		var bd := Vector2(lane[best].x - _node.position.x, lane[best].z - _node.position.z).length()
		if absf(dd - dist) < absf(bd - dist):
			best = i
	var car := TrafficAgentScript.new() as TrafficAgent3D
	add_child(car)
	car.reset_for_graph_edge(_graph, edge_id, dir, mini(best + 1, lane.size() - 1), lane[best] + Vector3.UP * 0.3, 14.0)
	car.global_position = lane[best] + Vector3.UP * 0.3
	var nxt := lane[mini(best + 1, lane.size() - 1)]
	car.rotation.y = atan2(nxt.x - lane[best].x, nxt.z - lane[best].z)
	return car


func _hold_phase(group: int, green: bool) -> void:
	var d: Dictionary = _ctrl._controllers[_node.node_id]
	var other := (group + 1) % _node.phase_groups.size()
	d["cycle_time"] = float(group if green else other) * IntersectionController.PHASE_LEN_SEC + 2.0
	_ctrl._evaluate_node(d, 0.0, false)


func _honks() -> void:
	var edge := StringName(_node.phase_groups[0][0])
	var times := {}
	for temp: StringName in TrafficDriverMood.TEMPERAMENTS:
		var car := _car_on(edge, 60.0, false) # driving away from the junction
		car.temperament = temp
		var fwd := Vector3(sin(car.rotation.y), 0.0, cos(car.rotation.y))
		var blocker := CharacterBody3D.new()
		blocker.collision_layer = PhysicsLayers.PLAYER
		var bs := CollisionShape3D.new()
		var bb := BoxShape3D.new()
		bb.size = Vector3(1.0, 2.0, 1.0)
		bs.shape = bb
		blocker.add_child(bs)
		add_child(blocker)
		blocker.global_position = car.global_position + fwd * 12.0 + Vector3.UP * 0.7
		GameSession.player = blocker
		var stopped_at := -1.0
		var honked_at := -1.0
		var t := 0.0
		while t < 14.0 and honked_at < 0.0:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			if stopped_at < 0.0 and car._blocked and car._speed < 0.5:
				stopped_at = t
			if car._honked:
				honked_at = t
		times[temp] = honked_at - stopped_at if stopped_at >= 0.0 and honked_at >= 0.0 else INF
		car.queue_free()
		blocker.queue_free()
		GameSession.player = null
		await get_tree().physics_frame
	var ok := absf(float(times[&"hothead"]) - 1.0) < 0.5 and absf(float(times[&"average"]) - 2.5) < 0.5 and absf(float(times[&"patient"]) - 5.0) < 0.5
	_check(ok, "hothead honks after about 1 s, average 2.5 s, patient 5 s (%.1f, %.1f, %.1f)" % [times[&"hothead"], times[&"average"], times[&"patient"]])


func _swerve() -> void:
	var edge := StringName(_node.phase_groups[0][0])
	var car := _car_on(edge, 90.0, false)
	var director := TrafficDirector.new()
	await _run(1.0)
	var fwd := Vector3(sin(car.rotation.y), 0.0, cos(car.rotation.y))
	var pawn := RigidBody3D.new()
	pawn.freeze = true
	add_child(pawn)
	pawn.global_position = car.global_position + fwd * 20.0
	pawn.linear_velocity = -fwd * 12.0
	director.swerve_check(pawn, [car])
	var max_off := 0.0
	var off_road := false
	var t := 0.0
	while t < 0.8:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		max_off = maxf(max_off, absf(car.swerve_offset))
		off_road = off_road or not WorldRegistry.is_point_on_road(car.global_position, 0.0)
	_check(director.swerves == 1 and max_off >= 1.0 and not off_road, "a driver swerves at least 1 m from a car coming head-on within 0.8 s and stays on the road (%.2f m, off road %s)" % [max_off, off_road])
	pawn.queue_free()
	car.queue_free()
	director.free()
	await get_tree().physics_frame


func _flee() -> void:
	var edge := StringName(_node.phase_groups[0][0])
	var director := TrafficDirector.new()
	var car := _car_on(edge, 60.0)
	director._active.append(car)
	_hold_phase(0, false) # red for this car
	var n := director.driver_event(&"gunfire", car.global_position + Vector3(10.0, 0.0, 0.0))
	var top := 0.0
	var entered := false
	var t := 0.0
	while t < 9.0:
		_hold_phase(0, false)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		top = maxf(top, car._speed)
		entered = entered or car._in_junction or car.junctions_crossed > 0
	_check(n == 1, "gunfire within 30 m sets the driver fleeing (%d)" % n)
	_check(entered and top >= car.speed_limit - 1.0, "a fleeing driver speeds up to its lane limit and goes through a red light with nobody in front (top %.1f of %.1f, through %s)" % [top, car.speed_limit, entered])
	car.queue_free()
	await get_tree().physics_frame
	# People on the crosswalk still win.
	var car2 := _car_on(edge, 60.0)
	director._active = [car2]
	director.driver_event(&"gunfire", car2.global_position)
	var walker := Node.new()
	add_child(walker)
	var cw := PedCrossing.crosswalk_index_for_edge(_node, edge)
	PedCrossing.claim(walker, _node.node_id, cw)
	var crossed := false
	t = 0.0
	while t < 8.0:
		_hold_phase(0, true)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		crossed = crossed or car2._in_junction
	_check(not crossed and car2._speed < 0.5, "a fleeing driver still stops for people on the crosswalk (entered %s)" % crossed)
	PedCrossing.release(walker, _node.node_id, cw)
	car2.queue_free()
	walker.queue_free()
	director.free()
