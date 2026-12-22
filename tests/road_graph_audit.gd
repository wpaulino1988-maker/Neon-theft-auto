extends Node
## Headless Gate 2 audit verifying RoadGraph topology, 1 connected component,
## dead-ends, and road proximity to all 10 Districts, 16 Roadside Stops,
## Hero POIs, and 10 Coastal Landmarks. Fails when any of those lists was empty.

func _nearest_road_dist(graph: RoadGraph, pos: Vector3, max_dy: float = 4.0) -> float:
	var min_d := 1e9
	for e_var: Variant in graph.edges.values():
		var edge := e_var as RoadGraph.RoadEdge
		var pts := edge.centerline
		for i: int in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var ab_xz := Vector2(b.x - a.x, b.z - a.z)
			var len_sq := ab_xz.length_squared()
			var t := 0.0
			if len_sq > 0.0001:
				t = clampf(Vector2(pos.x - a.x, pos.z - a.z).dot(ab_xz) / len_sq, 0.0, 1.0)
			var cp := a.lerp(b, t)
			if max_dy > 0.0 and absf(pos.y - cp.y) > max_dy:
				continue
			var d := Vector2(cp.x - pos.x, cp.z - pos.z).length()
			if d < min_d:
				min_d = d
	return min_d

func _ready() -> void:
	var world_scene := load("res://scenes/world/base_island_world.tscn") as PackedScene
	assert(world_scene != null, "Failed to load base_island_world.tscn")
	var world := world_scene.instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	var wr := get_node("/root/WorldRegistry")
	var graph: RoadGraph = wr.get("road_graph") as RoadGraph
	assert(graph != null, "WorldRegistry.road_graph is null")

	var report_lines := PackedStringArray()
	var stats: Dictionary = graph.compute_connectivity_stats()
	var comp_count: int = int(stats.get("component_count", 0))
	var dead_ends: Array = stats.get("dead_end_ids", []) as Array
	report_lines.append("[RG_STATS] nodes=%d edges=%d components=%d sizes=%s dead_ends=%d diag=%d sloped=%d" % [
		int(stats.get("node_count", 0)),
		int(stats.get("edge_count", 0)),
		comp_count,
		str(stats.get("component_sizes", [])),
		dead_ends.size(),
		(stats.get("diagonal_node_ids", []) as Array).size(),
		(stats.get("sloped_node_ids", []) as Array).size(),
	])

	for de_id_var: Variant in dead_ends:
		var de_id := StringName(de_id_var)
		var dn := graph.nodes.get(de_id, null) as RoadGraph.RoadNode
		if dn != null:
			var edge_names: PackedStringArray = PackedStringArray()
			for eid_s: String in dn.connected_edge_ids:
				var e := graph.edges.get(StringName(eid_s), null) as RoadGraph.RoadEdge
				if e != null:
					edge_names.append(String(e.source_road_id))
			report_lines.append("[DEAD_END] %s pos=%s roads=%s" % [String(de_id), str(dn.position), ",".join(edge_names)])

	var districts_ok := 0
	var bad_districts: PackedStringArray = PackedStringArray()
	for d: Dictionary in wr.districts:
		var dpos := d.get("center", Vector3.ZERO) as Vector3
		var dist := _nearest_road_dist(graph, dpos)
		if dist <= 60.0:
			districts_ok += 1
		else:
			bad_districts.append("%s(%.1fm)" % [str(d.get("id", "?")), dist])
	report_lines.append("[DISTRICTS] ok=%d/%d far=%s" % [districts_ok, wr.districts.size(), ",".join(bad_districts)])

	var stops_ok := 0
	var bad_stops: PackedStringArray = PackedStringArray()
	for spec: Array in BaseIslandWorld.ROADSIDE_STOPS:
		var sx := float(spec[3])
		var sz := float(spec[4])
		var sy := float(wr.call("get_terrain_height", sx, sz))
		var dist := _nearest_road_dist(graph, Vector3(sx, sy, sz))
		if dist <= 60.0:
			stops_ok += 1
		else:
			bad_stops.append("%s(%.1fm)" % [str(spec[0]), dist])
	report_lines.append("[STOPS] ok=%d/%d far=%s" % [stops_ok, BaseIslandWorld.ROADSIDE_STOPS.size(), ",".join(bad_stops)])

	var pois_far: PackedStringArray = PackedStringArray()
	var hero_pois_far: PackedStringArray = PackedStringArray()
	var hero_pois_checked := 0
	for p: Dictionary in wr.pois:
		var ppos := p.get("pos", Vector3.ZERO) as Vector3
		var pcat := str(p.get("category", ""))
		var dist := _nearest_road_dist(graph, ppos, -1.0 if pcat == "landmark" else 4.0)
		if pcat != "landmark":
			hero_pois_checked += 1
		if dist > 60.0:
			pois_far.append("%s[%s](%.1fm)" % [str(p.get("id", "?")), pcat, dist])
			if pcat != "landmark" and dist > 75.0:
				hero_pois_far.append("%s(%.1fm)" % [str(p.get("id", "?")), dist])
	report_lines.append("[POIS>60m] hero_checked=%d count=%d list=%s" % [hero_pois_checked, pois_far.size(), ",".join(pois_far)])

	var coast_node := world.find_child("_CoastalLandmarks", true, false)
	var coast_far: PackedStringArray = PackedStringArray()
	var coast_max := 0.0
	var coast_checked := 0
	if coast_node != null:
		for lm in coast_node.get_children():
			if lm is Node3D:
				coast_checked += 1
				var lpos := (lm as Node3D).global_position
				var dist := _nearest_road_dist(graph, lpos, -1.0)
				coast_max = maxf(coast_max, dist)
				if dist > 60.0:
					coast_far.append("%s(%.1fm)" % [lm.name, dist])
	report_lines.append("[COAST_LMS] checked=%d max_dist=%.1fm >60m=%s" % [coast_checked, coast_max, ",".join(coast_far)])
	for ln in report_lines:
		print(ln)
	var dump_path := OS.get_environment("RG_DUMP_FILE")
	if dump_path != "":
		var fa := FileAccess.open(dump_path, FileAccess.WRITE)
		if fa != null:
			fa.store_string("\n".join(report_lines) + "\n")
			fa.close()

	# An empty list would pass every distance check below without looking at anything.
	var checked := {
		"districts": wr.districts.size(), "roadside stops": BaseIslandWorld.ROADSIDE_STOPS.size(),
		"hero POIs": hero_pois_checked, "coastal landmarks": coast_checked,
	}
	for what: String in checked:
		if int(checked[what]) == 0:
			print("FAIL road_graph_audit: nothing was checked (0 %s)" % what)
			get_tree().quit(1)
			return

	var on_road := bool(wr.call("is_point_on_road", Vector3(0.0, 1.5, 0.0)))
	var above_road := bool(wr.call("is_point_on_road", Vector3(0.0, 20.0, 0.0)))
	assert(on_road, "Downtown center (0, 1.5, 0) should be on road")
	assert(not above_road, "Point 18.5m above Downtown road should NOT be on road")

	assert(comp_count == 1, "RoadGraph is disconnected: component_count=%d sizes=%s" % [comp_count, str(stats.get("component_sizes", []))])
	# Every coastal spur needs a real ring turn, even if another road
	# also happens to connect it to the main component.
	var ring_turns := {}
	for node_var: Variant in graph.nodes.values():
		var junction := node_var as RoadGraph.RoadNode
		var roads := PackedStringArray()
		for edge_id: String in junction.connected_edge_ids:
			roads.append(str((graph.edges[StringName(edge_id)] as RoadGraph.RoadEdge).source_road_id))
		if "coastal_ring_highway" in roads:
			for road in roads:
				if road.begins_with("spur_"):
					ring_turns[road] = true
	assert(ring_turns.size() == 9, "Expected nine coastal spur turns, found %s" % str(ring_turns.keys()))

	var overpass := RoadGraph.new()
	overpass.build_from_road_descriptors([
		{"road_id": &"lower", "points": PackedVector3Array([Vector3.LEFT * 20, Vector3.ZERO, Vector3.RIGHT * 20])},
		{"road_id": &"upper", "points": PackedVector3Array([Vector3(0, 6, -20), Vector3(0, 6, 0), Vector3(0, 6, 20)])},
	])
	assert(overpass.compute_connectivity_stats().component_count == 2, "False turn onto overpass")
	assert(int(stats.get("node_count", 0)) >= 20 and int(stats.get("edge_count", 0)) >= 25, "RoadGraph too small")
	assert(districts_ok == wr.districts.size(), "Unreachable districts (>60m): %s" % ",".join(bad_districts))
	assert(stops_ok == BaseIslandWorld.ROADSIDE_STOPS.size(), "Unreachable roadside stops (>60m): %s" % ",".join(bad_stops))
	assert(hero_pois_far.is_empty(), "Unreachable hero POIs (>75m): %s" % ",".join(hero_pois_far))
	assert(coast_max <= 95.0, "Coastal landmark too far from road network (max=%.1fm): %s" % [coast_max, ",".join(coast_far)])

	# ------------------------------------------------------------------
	# Gate 3 Assertions: Junctions, Signals, Police Query API, 600-frame Soak
	# ------------------------------------------------------------------
	var junc_root := world.find_child("RoadJunctions", true, false)
	assert(junc_root != null, "Gate 3: RoadJunctions builder node missing under BaseIslandWorld")
	var pad_mi := junc_root.get_node_or_null("RoadJunctionPads") as MeshInstance3D
	var line_mi := junc_root.get_node_or_null("RoadJunctionStopLines") as MeshInstance3D
	var junc_body := junc_root.get_node_or_null("RoadJunctionAsphaltBody") as StaticBody3D
	assert(pad_mi != null and pad_mi.mesh != null, "Gate 3: RoadJunctionPads mesh missing")
	assert(line_mi != null and line_mi.mesh != null, "Gate 3: RoadJunctionStopLines mesh missing")
	assert(junc_body != null and int(junc_body.get_meta(&"surface_type", -1)) == SurfaceRegistry.SurfaceType.ASPHALT, "Gate 3: RoadJunctionAsphaltBody missing or wrong SurfaceType")

	# IntersectionController ALL_RED clearance & no simultaneous conflicting GREEN
	var ctrl_script := load("res://modules/traffic/intersection_controller.gd") as GDScript
	var ctrl: Node3D = ctrl_script.new() as Node3D
	ctrl.name = "IntersectionController"
	add_child(ctrl)
	ctrl.call("setup_from_road_graph", graph, false)
	wr.set("intersection_controller", ctrl)

	var test_tl_node: RoadGraph.RoadNode = null
	for n_var: Variant in graph.nodes.values():
		var rn := n_var as RoadGraph.RoadNode
		if rn.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT and rn.phase_groups.size() >= 2:
			test_tl_node = rn
			break
	assert(test_tl_node != null, "Gate 3: No multi-phase TRAFFIC_LIGHT RoadNode found")

	var e_g0 := StringName(test_tl_node.phase_groups[0][0])
	var e_g1 := StringName(test_tl_node.phase_groups[1][0])
	var saw_all_red := false
	for _step in 60:
		ctrl.call("_process", 0.5)
		var s0: int = int((ctrl.call("get_signal_state", test_tl_node.node_id, e_g0) as Dictionary).get("state", -1))
		var s1: int = int((ctrl.call("get_signal_state", test_tl_node.node_id, e_g1) as Dictionary).get("state", -1))
		assert(not (s0 == 0 and s1 == 0), "Gate 3: Conflicting phase groups simultaneously GREEN at %s" % String(test_tl_node.node_id))
		if s0 == 3 and s1 == 3:
			saw_all_red = true
	assert(saw_all_red, "Gate 3: IntersectionController failed to hit mandatory ALL_RED clearance phase")

	# PoliceModule read-only query API assertions (do NOT hook live enforcement yet)
	var sample_edge: RoadGraph.RoadEdge = graph.edges.get(e_g0, null) as RoadGraph.RoadEdge
	assert(sample_edge != null and not sample_edge.fwd_lanes.is_empty(), "Gate 3: Missing fwd lane on test edge")
	var lane_pts: PackedVector3Array = sample_edge.fwd_lanes[0]
	var mid_idx: int = maxi(0, lane_pts.size() / 2 - 1)
	var p_lane: Vector3 = lane_pts[mid_idx]
	var fwd_v: Vector3 = (lane_pts[mini(mid_idx + 1, lane_pts.size() - 1)] - p_lane)
	fwd_v.y = 0.0
	fwd_v = fwd_v.normalized() * 12.0
	var q_ok: Dictionary = graph.query_road_state(p_lane, fwd_v)
	assert(bool(q_ok.get("on_road", false)), "Gate 3: query_road_state reported off-road on active lane")
	assert(float(q_ok.get("speed_limit_kph", 0.0)) > 0.0, "Gate 3: speed_limit_kph <= 0")
	assert(not bool(q_ok.get("is_wrong_way", true)), "Gate 3: query_road_state flagged legal direction as wrong-way")

	var q_bad: Dictionary = graph.query_road_state(p_lane, -fwd_v * 3.0)
	assert(bool(q_bad.get("is_wrong_way", false)), "Gate 3: query_road_state missed wrong-way driving")
	assert(float(q_bad.get("excess_kph", 0.0)) > 0.0, "Gate 3: query_road_state missed speeding excess_kph")

	# Drive IntersectionController until e_g0 is RED, then check stop-line crossing
	var guard_iters := 0
	while int((ctrl.call("get_signal_state", test_tl_node.node_id, e_g0) as Dictionary).get("state", -1)) != 2 and guard_iters < 120:
		ctrl.call("_process", 0.5)
		guard_iters += 1
	assert(int((ctrl.call("get_signal_state", test_tl_node.node_id, e_g0) as Dictionary).get("state", -1)) == 2, "Gate 3: Could not reach RED state for stop-line test")
	var sl_seg: Array = test_tl_node.stop_line_segments.get(e_g0, [])
	assert(sl_seg.size() >= 2, "Gate 3: Missing stop_line_segment on %s" % String(e_g0))
	var sl_mid: Vector3 = (sl_seg[0] as Vector3).lerp(sl_seg[1] as Vector3, 0.5)
	var in_d: Vector3 = test_tl_node.incoming_dirs.get(e_g0, Vector3.FORWARD) as Vector3
	var cross_hit: Dictionary = graph.did_cross_red_stop_line(sl_mid - in_d * 2.0, sl_mid + in_d * 2.0, in_d, 0.0, ctrl)
	assert(bool(cross_hit.get("crossed", false)), "Gate 3: did_cross_red_stop_line missed RED stop-line crossing")

	# Wait until e_g0 becomes GREEN, ensure did_cross_red_stop_line returns crossed=false
	guard_iters = 0
	while int((ctrl.call("get_signal_state", test_tl_node.node_id, e_g0) as Dictionary).get("state", -1)) != 0 and guard_iters < 120:
		ctrl.call("_process", 0.5)
		guard_iters += 1
	var green_hit: Dictionary = graph.did_cross_red_stop_line(sl_mid - in_d * 2.0, sl_mid + in_d * 2.0, in_d, 0.0, ctrl)
	assert(not bool(green_hit.get("crossed", true)), "Gate 3: did_cross_red_stop_line fired on GREEN light")

	# 600-frame traffic soak test around Downtown junctions
	var anchor := Node3D.new()
	anchor.position = Vector3(0.0, 1.65, 0.0)
	add_child(anchor)
	var gs := get_node("/root/GameSession")
	var sm := get_node("/root/SettingsManager")
	var prev_pawn: Variant = gs.get("active_pawn")
	var prev_started: bool = bool(gs.get("started"))
	var prev_paused: bool = bool(gs.get("paused"))
	var prev_td: float = float(sm.get("traffic_density"))
	gs.set("active_pawn", anchor)
	gs.set("started", true)
	gs.set("paused", false)
	sm.set("traffic_density", 1.0)

	var td_script := load("res://modules/traffic/traffic_director.gd") as GDScript
	var td: Node3D = td_script.new() as Node3D
	td.name = "Gate3SoakTrafficDirector"
	td.set("min_spawn_dist", 15.0)
	td.set("max_active_dist", 260.0)
	td.set("frustum_safe_dist", 0.0)
	td.set("recycle_interval", 0.05)
	add_child(td)
	for _warm in 12:
		td.call("_step_ring_recycle")

	var stuck_timers: Dictionary = {}
	var max_non_red_stuck := 0.0
	for _frame in 600:
		await get_tree().physics_frame
		for a_var: Variant in td.get("_active") as Array:
			var agent := a_var as TrafficAgent3D
			if agent == null or not is_instance_valid(agent):
				continue
			var aid := agent.get_instance_id()
			var spd: float = Vector2(agent.velocity.x, agent.velocity.z).length()
			if spd < 0.5 and not agent.waiting_at_red_light:
				var st: float = float(stuck_timers.get(aid, 0.0)) + (1.0 / 60.0)
				stuck_timers[aid] = st
				if st > 8.0 and max_non_red_stuck <= 8.0:
					printerr("Traffic timeout at ", agent.global_position, " on ", agent.name)
				max_non_red_stuck = maxf(max_non_red_stuck, st)
			else:
				stuck_timers[aid] = 0.0

	var total_junc_crossings: int = int(td.call("get_total_junctions_crossed"))
	gs.set("active_pawn", prev_pawn)
	gs.set("started", prev_started)
	gs.set("paused", prev_paused)
	sm.set("traffic_density", prev_td)
	wr.set("intersection_controller", null)
	td.free()
	anchor.free()
	ctrl.free()

	if total_junc_crossings < 3:
		printerr("FAIL road_graph_audit: Gate 3 soak: expected >=3 Bezier junction crossings in 600 frames, got %d" % total_junc_crossings)
		get_tree().quit(1)
		return
	if max_non_red_stuck > 8.0:
		printerr("FAIL road_graph_audit: Gate 3 soak: traffic agent stuck %.2fs outside red light (>8.0s)" % max_non_red_stuck)
		get_tree().quit(1)
		return
	print("[GATE3] all_red=%s police_api=OK soak_crossings=%d max_non_red_stuck=%.2fs" % [
		str(saw_all_red), total_junc_crossings, max_non_red_stuck
	])

	print("PASS road_graph_audit: nodes=%d edges=%d components=%d dead_ends=%d districts_ok=%d/%d stops_ok=%d/%d hero_pois=%d coast=%d coast_max=%.1fm" % [
		int(stats.get("node_count", 0)),
		int(stats.get("edge_count", 0)),
		comp_count,
		dead_ends.size(),
		districts_ok, wr.districts.size(),
		stops_ok, BaseIslandWorld.ROADSIDE_STOPS.size(),
		hero_pois_checked, coast_checked,
		coast_max,
	])
	get_tree().quit(0)
