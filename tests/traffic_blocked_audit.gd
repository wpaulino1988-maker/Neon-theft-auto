extends Node3D
## Headless checks for Sprint 07 blocked-route recovery: a traffic car that meets a lane
## blocked by something that will not move (a wreck, a stalled or abandoned car, a police
## roadblock) waits, then turns back along the other lane when that lane is clear, instead
## of queuing for ever, also past a roadblock across both lanes. It keeps waiting (and
## honking) behind the player, and waits while oncoming traffic is in the other lane. Failures print "Assertion failed: ...".

const TrafficAgentScript := preload("res://modules/traffic/traffic_agent_3d.gd")
const EXPECTED_CHECKS := 14
const TIME_SCALE := 4.0

var _failures := 0
var _checks := 0
var _graph: RoadGraph
var _edge_id: StringName


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = pos
	return body


func _car(z: float) -> TrafficAgent3D:
	var car := TrafficAgentScript.new() as TrafficAgent3D
	add_child(car)
	var edge: RoadGraph.RoadEdge = _graph.edges[_edge_id]
	var lane: PackedVector3Array = TrafficDirector.get_edge_lane(edge, 1)
	var best := 0
	for i in lane.size():
		if absf(lane[i].z - z) < absf(lane[best].z - z):
			best = i
	car.reset_for_graph_edge(_graph, _edge_id, 1, mini(best + 1, lane.size() - 1), lane[best], 12.0)
	car.global_position = lane[best]
	return car


func _lane_x(dir: int) -> float:
	var lane: PackedVector3Array = TrafficDirector.get_edge_lane(_graph.edges[_edge_id], dir)
	return lane[lane.size() / 2].x


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	GameSession.started = true
	GameSession.paused = false
	GameSession.active_pawn = null
	_box(Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 400.0), PhysicsLayers.TERRAIN)
	_graph = RoadGraph.new()
	var pts := PackedVector3Array()
	for i in 31:
		pts.append(Vector3(0.0, 0.0, -150.0 + 10.0 * i))
	var descs: Array[Dictionary] = [{"road_id": &"blocked_test_rd", "points": pts, "road_width": 12.0, "speed_limit_mps": 12.0}]
	_graph.build_from_road_descriptors(descs)
	_edge_id = _graph.edges.keys()[0]
	var fwd_x := _lane_x(1)
	var rev_x := _lane_x(-1)
	# Out of sight a blocked car is recycled after 6.5 s, so watch the road with a camera.
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0.0, 25.0, -50.0)
	cam.look_at(Vector3(0.0, 0.0, 5.0))
	cam.current = true
	Engine.time_scale = TIME_SCALE
	await get_tree().physics_frame

	# A stalled car across the lane ahead (vehicle layer, never moves).
	var wreck := _box(Vector3(fwd_x, 0.75, 20.0), Vector3(2.0, 1.5, 4.5), PhysicsLayers.VEHICLE)
	var car := _car(-30.0)
	var max_z := -1000.0
	var stopped_seen := false
	var t := 0.0
	while t < 8.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		max_z = maxf(max_z, car.global_position.z)
		stopped_seen = stopped_seen or (car._blocked and car._speed < 0.3)
	_check(stopped_seen and car._dir == 1, "the car stops behind the wreck and waits first (dir %d)" % car._dir)
	var z_wait := car.global_position.z
	t = 0.0
	while t < 16.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		max_z = maxf(max_z, car.global_position.z)
	_check(car._dir == -1, "after waiting, the car turns back onto the other lane (dir %d)" % car._dir)
	_check(car.global_position.z < z_wait - 5.0, "and drives away from the wreck (z %.1f, waited at %.1f)" % [car.global_position.z, z_wait])
	_check(max_z < 20.0 - 2.25 - car._body_half_len + 0.5, "it never drove into the wreck (front reached z %.1f)" % (max_z + car._body_half_len))
	_check(absf(car.global_position.x - rev_x) < 1.2, "it ends in the other lane (x %.2f, lane %.2f)" % [car.global_position.x, rev_x])
	car.free()

	# The other lane is not clear: an oncoming traffic car sits in it (held still), so the car waits.
	var oncoming := TrafficAgentScript.new() as TrafficAgent3D
	add_child(oncoming)
	oncoming.set_physics_process(false)
	oncoming.global_position = Vector3(rev_x, 0.0, 8.0)
	oncoming.rotation.y = PI
	var car2 := _car(-30.0)
	await _run(26.0)
	_check(car2._dir == 1, "with an oncoming car in the other lane it keeps waiting (dir %d)" % car2._dir)
	car2.free()
	oncoming.free()

	# A roadblock: parked cars across both lanes. Nothing moving comes the other way, so it turns back.
	var block_b := _box(Vector3(rev_x, 0.75, 20.0), Vector3(2.0, 1.5, 4.5), PhysicsLayers.VEHICLE)
	var car4 := _car(-30.0)
	var max_z4 := -1000.0
	t = 0.0
	while t < 26.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		max_z4 = maxf(max_z4, car4.global_position.z)
	_check(car4._dir == -1, "facing a roadblock across both lanes, the car turns back (dir %d)" % car4._dir)
	_check(max_z4 < 20.0 - 2.25 - car4._body_half_len + 0.5, "and never drives into it (front reached z %.1f)" % (max_z4 + car4._body_half_len))
	car4.free()
	block_b.free()

	# The player standing in the road is not a wreck: the car waits and honks, as before.
	wreck.global_position = Vector3(500.0, 0.0, 500.0)
	var pawn := _box(Vector3(fwd_x, 0.75, 20.0), Vector3(0.8, 1.8, 0.8), PhysicsLayers.PLAYER)
	GameSession.active_pawn = pawn
	var car3 := _car(-30.0)
	await _run(26.0)
	_check(car3._dir == 1, "behind the player the car waits instead of turning back (dir %d)" % car3._dir)
	car3.free()
	GameSession.active_pawn = prev_pawn
	pawn.global_position = Vector3(500.0, 0.0, 500.0)
	await _audit_red_queue()

	Engine.time_scale = 1.0
	GameSession.active_pawn = prev_pawn
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS traffic_blocked_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_blocked_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## Cars far back in a red-light queue are waiting, not stuck (they used to be recycled after
## 6.5 s out of sight), and a ring of blocked cars cannot keep each other "waiting" for ever.
func _audit_red_queue() -> void:
	var lead := _car(30.0)
	lead.set_physics_process(false)
	lead.red_queue_rank = 1
	lead.waiting_at_red_light = true
	var second := _car(15.0)
	var third := _car(-5.0)
	await _run(14.0)
	_check(second._blocked and third._blocked and third._speed < 0.5, "the queue behind a red light did not form")
	_check(second.red_queue_rank == 2 and third.red_queue_rank == 3, "queue places are %d and %d, not 2 and 3" % [second.red_queue_rank, third.red_queue_rank])
	_check(third._blocked_t < 0.5, "the third car at a red light counts as stuck (%.1f s)" % third._blocked_t)
	lead.red_queue_rank = 0
	lead.waiting_at_red_light = false
	await _run(1.5)
	_check(second.red_queue_rank == 0 and third.red_queue_rank == 0, "the queue still counts as waiting after the light changed")
	third.free()
	second.free()
	lead.free()
	var ring: Array[int] = [1, 2, 3, 4, 5]
	for _round in 40:
		for i in ring.size():
			ring[i] = TrafficAgent3D.queued_behind(ring[(i + 1) % ring.size()])
	_check(ring.max() == 0, "a closed ring keeps itself waiting: %s" % str(ring))
