extends Node
## Headless checks for drop-off guard rails (Will's decision 1, 2026-12-20): every road edge
## whose ground sits more than 3 m below the deck gets a solid rail, except where a road, junction
## pad or driveway carries on past the edge (road plan 2026-12-22, Task 3: rails run up to the
## mouth, and junction pads' corner edges get rails too); rails never reach into a traffic lane
## or a turn through a junction, never stand on another road, and a
## car-height ray toward the drop at the city_st_s200 west end (the case found on 2026-12-19)
## hits the rail.
## Prints every run. Failures print "Assertion failed: ...".

const LANE_CLEAR_M := 1.6 # half a bus plus a margin, from a lane's centre line

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var world := AuditRun.acquire_world(self)
	if not AuditRun.is_shared_world(world):
		for i in 4:
			await get_tree().physics_frame
	var wr := get_node("/root/WorldRegistry")
	var graph: RoadGraph = wr.get("road_graph") as RoadGraph
	var roads: Array[RoadSpline3D] = []
	_collect(world, roads)
	var total_runs := 0
	var total_m := 0.0
	var railed_roads := 0
	var missing := 0
	var on_road := 0
	var pinched := 0
	var rail_lines: Array[Array] = [] # [edge points, owning road or null for a pad]
	var lane_hits := 0
	for rs: RoadSpline3D in roads:
		if rs.drop_rail_runs.is_empty():
			continue
		railed_roads += 1
		for run: Dictionary in rs.drop_rail_runs:
			total_runs += 1
			total_m += float(run["length"])
			print("[DROP_RAIL] %s %s %.0f m  %s -> %s" % [rs.road_id, "L" if float(run["side"]) < 0.0 else "R",
				float(run["length"]), str((run["from"] as Vector3).round()), str((run["to"] as Vector3).round())])
		var colliders := 0
		for ch in rs.get_children():
			if String(ch.name).begins_with("DropRailCollider"):
				colliders += 1
		if colliders != rs.drop_rail_runs.size():
			missing += 1
		# Rails start at the asphalt edge: inner face (half_w - 0.04) must clear a car in its lane.
		var lane_edge := rs.road_width * 0.24 + 0.9
		if rs.road_width * 0.5 - 0.04 <= lane_edge:
			lane_hits += 1
		for run: Dictionary in rs.drop_rail_runs:
			rail_lines.append([run["edge"] as PackedVector3Array, rs])
	var pad_runs: Array = (world as Object).get("pad_rail_runs") as Array
	for run: Dictionary in pad_runs:
		rail_lines.append([run["edge"] as PackedVector3Array, null])
		print("[PAD_RAIL] %s %.0f m  %s -> %s" % [str(run["node_id"]), float(run["length"]),
			str((run["from"] as Vector3).round()), str((run["to"] as Vector3).round())])
	_check(pad_runs.size() > 0, "no junction pad got a rail")
	# Known open drops of 2026-12-22 that must now be railed: ring highway stop, Highlands joint,
	# Black Sand junction pad.
	for spot: Vector3 in [Vector3(-596.0, 0.0, -282.0), Vector3(-224.0, 0.0, -483.0), Vector3(-112.0, 0.0, -697.0)]:
		var near := false
		for rl: Array in rail_lines:
			for e: Vector3 in (rl[0] as PackedVector3Array):
				if Vector2(e.x - spot.x, e.z - spot.z).length() < 6.0:
					near = true
		_check(near, "no rail within 6 m of the open drop at %s" % str(spot))
	# No rail stands on another road's asphalt.
	for rl: Array in rail_lines:
		for e: Vector3 in (rl[0] as PackedVector3Array):
			for rs: RoadSpline3D in roads:
				if rs == rl[1]:
					continue
				var pts := rs.baked_surface_pts
				for i in range(pts.size() - 1):
					var ab := pts[i + 1] - pts[i]
					var t := (e - pts[i]).dot(ab) / maxf(ab.length_squared(), 0.0001)
					if (i == 0 and t < 0.0) or (i == pts.size() - 2 and t > 1.0):
						continue # past the road's end
					var q := Geometry3D.get_closest_point_to_segment(e, pts[i], pts[i + 1])
					if Vector2(q.x - e.x, q.z - e.z).length() < rs.road_width * 0.5 - RailOpenings.OVERLAP_INSET_M and absf(q.y - e.y) < 3.0:
						on_road += 1
						if on_road <= 6:
							print("[DROP_RAIL] rail at %s stands %.2f m inside %s" % [str(e.round()), rs.road_width * 0.5 - Vector2(q.x - e.x, q.z - e.z).length(), rs.road_id])
	# No rail pinches a turn: every lane-to-lane turn through a junction keeps LANE_CLEAR_M from
	# every rail within 40 m of that junction.
	for nv: Variant in graph.nodes.values():
		var node := nv as RoadGraph.RoadNode
		var near_rails: Array[Vector3] = []
		for rl: Array in rail_lines:
			for e: Vector3 in (rl[0] as PackedVector3Array):
				if Vector2(e.x - node.position.x, e.z - node.position.z).length() < 40.0 and absf(e.y - node.position.y) < 8.0:
					near_rails.append(e)
		if near_rails.is_empty() or node.connected_edge_ids.size() < 2:
			continue
		var ins: Array[Array] = []
		var outs: Array[Array] = []
		for eid in node.connected_edge_ids:
			var edge := graph.edges.get(StringName(eid), null) as RoadGraph.RoadEdge
			if edge == null:
				continue
			var setback := float(node.stop_line_offsets.get(StringName(eid), node.radius))
			var at_end := edge.end_node_id == node.node_id
			for ln: PackedVector3Array in edge.fwd_lanes:
				(ins if at_end else outs).append(DropRailBuilder.lane_end(ln, node.position, setback, at_end))
			for ln: PackedVector3Array in edge.rev_lanes:
				(outs if at_end else ins).append(DropRailBuilder.lane_end(ln, node.position, setback, not at_end))
		for i_end: Array in ins:
			for o_end: Array in outs:
				if i_end.is_empty() or o_end.is_empty():
					continue
				var path := RoadGraph.build_turn_polyline(i_end[0], i_end[1], o_end[0], o_end[1], 16)
				for e in near_rails:
					for k in range(path.size() - 1):
						var c := Geometry3D.get_closest_point_to_segment(e, path[k], path[k + 1])
						if Vector2(c.x - e.x, c.z - e.z).length() < LANE_CLEAR_M:
							pinched += 1
							if pinched <= 5:
								print("[DROP_RAIL] rail at %s is %.2f m from a turn at %s" % [str(e.round()), Vector2(c.x - e.x, c.z - e.z).length(), str(node.node_id)])
							break
	# Roadside-stop driveways stay open: no rail line within 4 m of a driveway's road end.
	var blocked_drives := 0
	var drives := world.get_node_or_null("_RoadsideDriveways")
	if drives != null:
		for d in drives.get_children():
			var corners: PackedVector3Array = d.get_meta(&"drive_mouth", PackedVector3Array([(d as Node3D).global_position, (d as Node3D).global_position]))
			var mouth := (corners[0] + corners[1]) * 0.5
			for rs: RoadSpline3D in roads:
				for run: Dictionary in rs.drop_rail_runs:
					for e: Vector3 in (run["edge"] as PackedVector3Array):
						if Vector2(e.x - mouth.x, e.z - mouth.z).length() < 4.0 and absf(e.y - mouth.y) < 6.0:
							blocked_drives += 1
							print("[DROP_RAIL] blocks driveway at %s (%s)" % [str(mouth.round()), rs.road_id])
	_check(drives != null and drives.get_child_count() > 0, "no roadside-stop driveways found")
	_check(blocked_drives == 0, "%d rail points block a roadside-stop driveway" % blocked_drives)
	print("[DROP_RAIL] %d runs on %d roads, %.0f m in all" % [total_runs, railed_roads, total_m])
	_check(total_runs > 0, "no drop-off rails were built")
	_check(missing == 0, "%d roads have rail runs without a collider each" % missing)
	_check(lane_hits == 0, "%d roads have rails reaching into a traffic lane" % lane_hits)
	_check(on_road == 0, "%d rail points stand on another road's asphalt" % on_road)
	_check(pinched == 0, "%d rail points pinch a turn through a junction (closer than %.1f m)" % [pinched, LANE_CLEAR_M])

	# Reach the real barrier across the formerly exposed last half metre of
	# each approach. A nearby rail vertex alone cannot establish coverage.
	var space := (world as Node3D).get_world_3d().direct_space_state
	for sample: Array in [
		["Black Sand right", Vector3(-109.30, 1.32, -720.17), Vector3(0.89, 0, -0.46)],
		["Black Sand left", Vector3(-118.83, 1.33, -717.91), Vector3(-0.89, 0, 0.46)],
		["Highlands fillet", Vector3(-224.90, 12.62, -483.32), Vector3(-0.11, 0, -0.99)],
	]:
		var point: Vector3 = sample[1] + Vector3.UP * 0.45
		var normal: Vector3 = sample[2]
		var cross_ray := PhysicsRayQueryParameters3D.create(point - normal * 0.6, point + normal * 1.4, PhysicsLayers.STATIC)
		var barrier := space.intersect_ray(cross_ray)
		_check(not barrier.is_empty() and str((barrier["collider"] as Node).name).contains("RailCollider"), "%s exposed edge at %s" % [sample[0], point])

	# city_st_s200 west end: a ray from the lane toward the drop side hits a rail collider.
	var s200: RoadSpline3D = null
	for rs: RoadSpline3D in roads:
		if rs.road_id == "city_st_s200":
			s200 = rs
	_check(s200 != null and not s200.drop_rail_runs.is_empty(), "city_st_s200 west end has no drop rail")
	if s200 != null and not s200.drop_rail_runs.is_empty():
		var run: Dictionary = s200.drop_rail_runs[0]
		var a := run["from"] as Vector3
		var b := run["to"] as Vector3
		var mid := a.lerp(b, 0.5)
		var along := (b - a)
		along.y = 0.0
		var right := along.normalized().cross(Vector3.UP)
		var out := right * float(run["side"])
		var from := mid + Vector3.UP * 0.6 - out * 1.0
		var q := PhysicsRayQueryParameters3D.create(from, from + out * (s200.road_width * 0.5 + 3.0))
		q.collision_mask = PhysicsLayers.STATIC
		var hit := (world as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
		var hit_rail := not hit.is_empty() and String((hit["collider"] as Node).name).begins_with("DropRailCollider")
		_check(hit_rail, "a car-height ray toward the drop on city_st_s200 did not hit the rail (hit %s)" % [str(hit.get("collider", "nothing"))])

	if _failures == 0:
		print("PASS road_drop_rail_audit: %d checks" % _checks)
	else:
		print("FAIL road_drop_rail_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _collect(n: Node, out: Array[RoadSpline3D]) -> void:
	if n is RoadSpline3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)

