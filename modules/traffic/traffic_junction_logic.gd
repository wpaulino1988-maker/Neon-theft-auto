class_name TrafficJunctionLogic
extends RefCounted
## Junction approach for TrafficAgent3D: signal and stop-line handling, the turn choice
## and the Bezier turn into the next edge. Static so the agent file stays small.

const APPROACH_WINDOW_M := 20.0
const ENTER_AT_M := 1.4
## Car centre this far before the stop line when it gives way to people on the crosswalk
## (the crosswalk is 1.2 m past the line; the car's nose then sits about 3 m short of it).
const YIELD_STOP_M := 4.0
## Inside the junction, the nose holds this far short of a claimed exit crosswalk.
const EXIT_HOLD_M := 1.5
const EXIT_LOOK_M := 12.0
## Before driving in, a car looks whether somebody inside the junction is on its way through its own turn.
const CROSS_LOOK_M := 12.0
const CROSS_CHECK_S := 0.1
const CROSS_ROOM_M := 0.3
## Waited this long: from now on only for a car that stands in the way itself, not for where it is going.
const CROSS_GIVE_UP_S := 12.0
## On green this long behind people on the road it wants to turn into: it goes another way.
const TURN_GIVE_UP_S := 8.0


## People on a crosswalk, or stepping onto it. One held up by the crowd on the far pavement is over.
static func _people_on(node: RoadGraph.RoadNode, idx: int) -> bool:
	if idx < 0 or not PedCrossing.is_claimed(node.node_id, idx):
		return false
	var cw: Dictionary = node.crosswalk_segments[idx]
	var far := (cw["a"] as Vector3).distance_to(cw["b"] as Vector3) - RoadGraph.SIDEWALK_MARGIN_M
	for id: int in PedCrossing._claims[PedCrossing.key(node.node_id, idx)]:
		var ped := instance_from_id(id) as PedestrianAgent
		if ped == null or ped._cross_leg == 0 or not ped._cross.has("a"):
			return true
		var from: Vector3 = ped._cross["a"]
		var way := ((ped._cross["b"] as Vector3) - from).slide(Vector3.UP).normalized()
		if (ped.global_position - from).dot(way) < far:
			return true
	return false


static func _crosswalk_claimed_on_path(node: RoadGraph.RoadNode, in_edge: StringName, out_edge: StringName) -> bool:
	var i_in := PedCrossing.crosswalk_index_for_edge(node, in_edge)
	if _people_on(node, i_in):
		return true
	if out_edge == &"":
		return false
	var i_out := PedCrossing.crosswalk_index_for_edge(node, out_edge)
	return _people_on(node, i_out)


## Speed cap for a car inside a junction whose exit crosswalk has people on it, or -1.
static func exit_crosswalk_hold(a: TrafficAgent3D) -> float:
	if PedCrossing._claims.is_empty() or a._turning_back or a._graph == null:
		return -1.0
	var node := a._graph.nodes.get(a._junction_node_id, null) as RoadGraph.RoadNode
	if node == null:
		return -1.0
	var idx := PedCrossing.crosswalk_index_for_edge(node, a._next_edge_id)
	if not _people_on(node, idx):
		return -1.0
	var cw: Dictionary = node.crosswalk_segments[idx]
	var fwd := Vector3(sin(a.rotation.y), 0.0, cos(a.rotation.y))
	var nose := a.global_position + fwd * a._body_half_len
	var p := Geometry3D.get_closest_point_to_segment(Vector3(nose.x, (cw["a"] as Vector3).y, nose.z), cw["a"] as Vector3, cw["b"] as Vector3)
	var to_cw := Vector3(p.x - nose.x, 0.0, p.z - nose.z)
	if to_cw.dot(fwd) < -0.5:
		return -1.0 # already past it
	var gap := to_cw.length()
	if gap > EXIT_LOOK_M:
		return -1.0
	return clampf((gap - EXIT_HOLD_M) * 1.2, 0.0, a.speed_limit)


## Outside the approach window the empty result leaves requested speed unchanged.
## Otherwise returns {desired_spd, signal_brake}, plus "entered" when the car reached the stop
## line and tried to start its turn this tick (false = no way on: recycle the car).
static func evaluate_approach(a: TrafficAgent3D, dt: float, desired_in: float) -> Dictionary:
	const NO_APPROACH := {}
	var edge: RoadGraph.RoadEdge = a._graph.edges.get(a._edge_id, null) as RoadGraph.RoadEdge
	if edge == null:
		return NO_APPROACH
	var target_node_id: StringName = edge.end_node_id if a._dir >= 0 else edge.start_node_id
	var target_node: RoadGraph.RoadNode = a._graph.nodes.get(target_node_id, null) as RoadGraph.RoadNode
	if target_node == null:
		return NO_APPROACH
	var in_dir: Vector3 = target_node.incoming_dirs.get(a._edge_id, Vector3.FORWARD) as Vector3
	var to_center := Vector3(target_node.position.x - a.global_position.x, 0.0, target_node.position.z - a.global_position.z)
	var stop_offset: float = float(target_node.stop_line_offsets.get(a._edge_id, target_node.radius))
	if to_center.length_squared() > (stop_offset + 24.0) * (stop_offset + 24.0):
		return NO_APPROACH
	var dist_to_stop := to_center.dot(in_dir) - stop_offset
	if dist_to_stop <= -1.5 or dist_to_stop >= APPROACH_WINDOW_M:
		return NO_APPROACH
	var out := {"desired_spd": desired_in, "signal_brake": false}
	var desired_spd := desired_in
	var can_enter := true
	# Choose the turn on approach, so the car knows which exit crosswalk it will cross.
	if StringName(a._planned_turn.get("node_id", &"")) != target_node.node_id:
		var pt := pick_turn(a, target_node)
		pt["node_id"] = target_node.node_id
		a._planned_turn = pt
	if not PedCrossing._claims.is_empty() and _crosswalk_claimed_on_path(target_node, a._edge_id, a._planned_turn.get("edge_id", &"") as StringName):
		can_enter = false
		a.waiting_at_red_light = true
		a.red_queue_rank = 1
		out["signal_brake"] = true
		desired_spd = 0.0 if dist_to_stop <= YIELD_STOP_M else minf(desired_spd, clampf((dist_to_stop - YIELD_STOP_M) * 0.9, 0.0, a.speed_limit))
		if a._speed < 0.5 and _only_the_way_out(a, target_node):
			a._people_wait_t += dt
			if a._people_wait_t > TURN_GIVE_UP_S:
				a._people_wait_t = 0.0
				var other := pick_turn(a, target_node, true)
				if not other.is_empty():
					other["node_id"] = target_node.node_id
					a._planned_turn = other
	if not can_enter:
		pass # people on the crosswalk: waits even when fleeing
	elif a.flee_t > 0.0:
		pass # fleeing gunfire: through the light or stop unless a car is in front (the ray stops it)
	elif target_node.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT:
		var ctrl: Node = WorldRegistry.intersection_controller
		if ctrl != null and ctrl.has_method(&"get_signal_state"):
			var sig: Dictionary = ctrl.call(&"get_signal_state", target_node_id, a._edge_id) as Dictionary
			var sig_st: int = int(sig.get("state", 0))
			# RED=2, ALL_RED=3, YELLOW=1
			if sig_st == 2 or sig_st == 3 or (sig_st == 1 and dist_to_stop > 4.0):
				can_enter = false
				a.waiting_at_red_light = true
				a.red_queue_rank = 1
				out["signal_brake"] = true
				desired_spd = 0.0 if dist_to_stop <= 4.0 else minf(desired_spd, clampf(dist_to_stop * 0.75, 0.0, a.speed_limit))
	elif target_node.control_type == RoadGraph.ControlType.STOP_ALL:
		if a._stop_wait_t < 1.0 and dist_to_stop < 8.0:
			can_enter = false
			out["signal_brake"] = true
			if dist_to_stop <= 3.2:
				desired_spd = 0.0
				if a._speed < 0.8:
					a._stop_wait_t += dt
			else:
				desired_spd = minf(desired_spd, clampf(dist_to_stop * 0.85, 1.5, a.speed_limit))
	elif target_node.control_type == RoadGraph.ControlType.YIELD:
		if dist_to_stop > 0.0 and dist_to_stop < 10.0:
			desired_spd = minf(desired_spd, 6.5)
	if dist_to_stop <= ENTER_AT_M:
		a._cross_check_t = 0.0 # a last look before it drives in: another may have started this instant
	if can_enter and dist_to_stop <= CROSS_LOOK_M and _must_let_through(a, target_node, dt):
		can_enter = false
		a.waiting_at_red_light = true
		a.red_queue_rank = 1
		out["signal_brake"] = true
		desired_spd = 0.0 if dist_to_stop <= YIELD_STOP_M else minf(desired_spd, clampf((dist_to_stop - YIELD_STOP_M) * 0.9, 0.0, a.speed_limit))
	out["desired_spd"] = desired_spd
	if can_enter and dist_to_stop <= ENTER_AT_M:
		out["entered"] = begin_turn(a, target_node)
	return out


## True while a car already inside the junction still has to cross the way this one wants to take.
static func _must_let_through(a: TrafficAgent3D, node: RoadGraph.RoadNode, dt: float) -> bool:
	a._cross_check_t -= dt
	if a._cross_wait_t > 0.0:
		a._cross_wait_t += dt
	if a._cross_check_t > 0.0:
		return a._cross_wait_t > 0.0
	a._cross_check_t = CROSS_CHECK_S
	if not a._planned_turn.has("pts"):
		return false
	var way := PackedVector3Array()
	for v: Node3D in WorldRegistry.active_vehicles:
		var b := v as TrafficAgent3D if is_instance_valid(v) else null
		if b == null or b == a or not b._in_junction or b._turning_back or b._junction_node_id != node.node_id:
			continue
		# The car it follows in is the ray's business, until it stands across the way out.
		if b._edge_id == a._edge_id and b._speed > 0.5:
			continue
		if way.is_empty():
			way = turn_way(a, node, a._planned_turn)["points"]
		if _ways_meet(way, b, a._hull_half_w + b._hull_half_w + CROSS_ROOM_M, a._cross_wait_t < CROSS_GIVE_UP_S):
			a._cross_wait_t = maxf(a._cross_wait_t, dt)
			return true
	a._cross_wait_t = 0.0
	return false


## Does the other car, or what is left of its turn (`all_of_it`), come this close to `way`?
static func _ways_meet(way: PackedVector3Array, b: TrafficAgent3D, room: float, all_of_it: bool) -> bool:
	var ahead := Vector3(sin(b.rotation.y), 0.0, cos(b.rotation.y)) * b._body_half_len
	var from := b.global_position - ahead
	var rest := PackedVector3Array([b.global_position + ahead])
	if all_of_it:
		rest.append_array(b.lane_points.slice(b._wp_idx + 1))
	for to in rest:
		for i in range(1, way.size()):
			var near := Geometry3D.get_closest_points_between_segments(from, to, way[i - 1], way[i])
			if Vector2(near[0].x - near[1].x, near[0].z - near[1].z).length() < room:
				return true
		from = to
	return false


## It may drive and nobody crosses in front of it: only people on the road it wants to turn into hold it.
static func _only_the_way_out(a: TrafficAgent3D, node: RoadGraph.RoadNode) -> bool:
	if _people_on(node, PedCrossing.crosswalk_index_for_edge(node, a._edge_id)):
		return false
	var ctrl: Node = WorldRegistry.intersection_controller
	return ctrl == null or not ctrl.has_method(&"get_signal_state") or int((ctrl.call(&"get_signal_state", node.node_id, a._edge_id) as Dictionary).get("state", 0)) == 0


## Weighted pick of the next edge out of node (straight on favoured, narrow roads avoided
## by heavy vehicles, U-turn only at a dead end). {} when there is no way on.
## With `free_only`, only roads nobody is crossing now.
static func pick_turn(a: TrafficAgent3D, node: RoadGraph.RoadNode, free_only := false) -> Dictionary:
	var in_dir: Vector3 = (node.incoming_dirs.get(a._edge_id, a.global_transform.basis.z) as Vector3).normalized()
	var choices: Array[Dictionary] = []
	var total_weight := 0.0
	for eid_str: String in node.connected_edge_ids:
		var cand_id: StringName = StringName(eid_str)
		if cand_id == a._edge_id:
			continue
		var cand_edge: RoadGraph.RoadEdge = a._graph.edges.get(cand_id, null) as RoadGraph.RoadEdge
		if cand_edge == null:
			continue
		var cand_dir: int = 1 if cand_edge.start_node_id == node.node_id else -1
		if cand_edge.one_way and cand_dir < 0:
			continue
		if free_only and _people_on(node, PedCrossing.crosswalk_index_for_edge(node, cand_id)):
			continue
		var cand_pts: PackedVector3Array = TrafficDirector.get_edge_lane(cand_edge, cand_dir)
		if cand_pts.size() < 2:
			continue
		var out_dir: Vector3 = -((node.incoming_dirs.get(cand_id, -in_dir)) as Vector3).normalized()
		var align: float = in_dir.dot(out_dir)
		var w: float = 3.0 if align > 0.7 else 1.0
		if a.is_heavy_vehicle and cand_edge.total_width < TrafficDirector.MIN_HEAVY_ROAD_WIDTH:
			w *= 0.15
		choices.append({"edge": cand_edge, "edge_id": cand_id, "dir": cand_dir, "pts": cand_pts, "weight": w})
		total_weight += w

	# Dead-end U-turn fallback if bidirectional
	if choices.is_empty():
		if free_only:
			return {}
		var cur_edge: RoadGraph.RoadEdge = a._graph.edges.get(a._edge_id, null) as RoadGraph.RoadEdge
		if cur_edge == null or cur_edge.one_way:
			return {}
		var uturn_dir: int = -a._dir
		var uturn_pts: PackedVector3Array = TrafficDirector.get_edge_lane(cur_edge, uturn_dir)
		if uturn_pts.size() < 2:
			return {}
		return {"edge": cur_edge, "edge_id": a._edge_id, "dir": uturn_dir, "pts": uturn_pts, "weight": 1.0}

	var pick_r: float = a._rng.randf() * total_weight
	var picked: Dictionary = choices[choices.size() - 1]
	var acc := 0.0
	for c: Dictionary in choices:
		acc += float(c["weight"])
		if pick_r <= acc:
			picked = c
			break
	return picked


static func begin_turn(a: TrafficAgent3D, node: RoadGraph.RoadNode) -> bool:
	if a._graph == null or node == null:
		return false
	var picked := a.take_planned_turn(node)
	if picked.is_empty():
		picked = pick_turn(a, node)
	if picked.is_empty():
		return false
	var next_edge: RoadGraph.RoadEdge = picked["edge"] as RoadGraph.RoadEdge
	var next_pts: PackedVector3Array = picked["pts"] as PackedVector3Array
	a._next_edge_id = picked["edge_id"] as StringName
	a._next_dir = int(picked["dir"])
	var way := turn_way(a, node, picked)
	var resume_idx: int = way["resume"]
	var turn_pts: PackedVector3Array = way["points"]
	a._next_resume_wp = mini(resume_idx + 1, next_pts.size() - 1)
	a._junction_node_id = node.node_id
	if turn_pts.size() >= 2:
		a.lane_points = turn_pts
		a.lane_closed = false
		a._wp_idx = 1
		a._in_junction = true
		a._stop_wait_t = 0.0
		return true

	# Fallback direct edge switch
	a.lane_points = next_pts
	a.lane_closed = false
	a._wp_idx = a._next_resume_wp
	a._edge_id = a._next_edge_id
	a._dir = a._next_dir
	a._in_junction = false
	a._stop_wait_t = 0.0
	a.speed_limit = clampf(next_edge.get_speed_limit_mps(), TrafficAgent3D.MIN_CRUISE_MPS, TrafficAgent3D.MAX_CRUISE_MPS)
	a.junctions_crossed += 1
	return true


## The curve from here into the next road: {points, resume}, resume being where that road's lane goes on.
static func turn_way(a: TrafficAgent3D, node: RoadGraph.RoadNode, picked: Dictionary) -> Dictionary:
	var in_dir: Vector3 = (node.incoming_dirs.get(a._edge_id, a.global_transform.basis.z) as Vector3).normalized()
	var next_pts: PackedVector3Array = picked["pts"] as PackedVector3Array
	var next_id := picked["edge_id"] as StringName
	var out_setback: float = float(node.stop_line_offsets.get(next_id, node.radius))
	var resume_idx: int = next_pts.size() - 1
	for k: int in range(next_pts.size()):
		var d_xz: float = Vector2(next_pts[k].x - node.position.x, next_pts[k].z - node.position.z).length()
		if d_xz >= out_setback:
			resume_idx = k
			break
	if next_pts.size() >= 3 and resume_idx == next_pts.size() - 1:
		resume_idx = maxi(1, next_pts.size() / 2)

	var end_pos: Vector3 = next_pts[resume_idx]
	var prev_k: int = maxi(0, resume_idx - 1)
	var next_k: int = mini(next_pts.size() - 1, resume_idx + 1)
	var end_tan := Vector3(next_pts[next_k].x - next_pts[prev_k].x, 0.0, next_pts[next_k].z - next_pts[prev_k].z)
	var end_dir: Vector3 = end_tan.normalized() if end_tan.length_squared() > 0.001 else -((node.incoming_dirs.get(next_id, in_dir)) as Vector3).normalized()

	var turn_pts: PackedVector3Array = RoadGraph.build_turn_polyline(a.global_position, in_dir, end_pos, end_dir, 8)
	return {"points": turn_pts, "resume": resume_idx}
