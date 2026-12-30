class_name DropRailBuilder
extends RefCounted
## Guard rails where a road edge drops more than 3 m (Will's decision 1, 2026-12-20), moved
## out of BaseIslandWorld. Rails stop only where a road, junction pad or driveway carries on past
## the edge (RailOpenings; road plan 2026-12-22, Task 3), and the outer corner edges of junction
## pads get rails too. Before, every edge inside a circle round each junction or driveway stayed
## open, 6.5 m drops included.

static func build(world: BaseIslandWorld, roads_root: Node3D) -> void:
	var graph := WorldRegistry.road_graph
	if graph == null or roads_root == null:
		return
	var areas := {"roads": [], "pads": [], "drives": [], "turns": _turn_paths(graph, 2)}
	for ch in roads_root.get_children():
		var rs := ch as RoadSpline3D
		if rs != null and rs.baked_surface_pts.size() >= 2:
			var pts := PackedVector3Array()
			for q in rs.baked_surface_pts:
				pts.append(rs.to_global(q) if rs.is_inside_tree() else q)
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for q in pts:
				lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.z))
				hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.z))
			(areas["roads"] as Array).append({"node": rs, "pts": pts, "hw": rs.road_width * 0.5, "lo": lo, "hi": hi})
	var jb := roads_root.get_node_or_null("RoadJunctions") as RoadJunctionBuilder
	if jb != null:
		for ring: Array in jb.pad_rings.values():
			var outline := PackedVector3Array()
			for v: Dictionary in ring:
				outline.append(v["pos"] as Vector3)
			(areas["pads"] as Array).append(outline)
		for tri: PackedVector3Array in jb.fillet_outlines:
			(areas["pads"] as Array).append(tri)
	var drives := world.get_node_or_null("_RoadsideDriveways")
	if drives != null:
		for d in drives.get_children():
			if d.has_meta(&"drive_mouth") and d.has_meta(&"drive_lot"):
				var m: PackedVector3Array = d.get_meta(&"drive_mouth")
				var l: PackedVector3Array = d.get_meta(&"drive_lot")
				(areas["drives"] as Array).append(PackedVector3Array([m[0], m[1], l[1], l[0]]))
	RailOpenings.index_roads(areas)
	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	var probes := RailProbeCache.new(terrain, roads_root)
	for ch in roads_root.get_children():
		if ch is RoadSpline3D:
			(ch as RoadSpline3D).build_drop_rails(areas, terrain, probes)
	probes.finish()
	_build_pad_rails(world, roads_root, jb, areas)
	_bridge_joint_gaps(world, roads_root, areas)

## Rails along a junction pad's corner edges (between two roads' mouths) where the ground
## outside drops more than RoadSpline3D.MAX_SHOULDER_DROP, stopping at each mouth.
const PAD_RAIL_STEP_M := 1.5
const PAD_DROP_PROBE_M := 1.6 # same reach as a road edge's drop probe

static func _build_pad_rails(world: BaseIslandWorld, roads_root: Node3D, jb: RoadJunctionBuilder, areas: Dictionary) -> void:
	world.pad_rail_runs.clear()
	var old := roads_root.get_node_or_null("_JunctionRails")
	if old != null:
		old.free()
	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if jb == null or terrain == null:
		return
	var root := Node3D.new()
	root.name = "_JunctionRails"
	roads_root.add_child(root)
	var runs: Array[Dictionary] = []
	# Corner edges: each pad's edges between two roads' mouths, and each fillet's outer edge.
	var corners: Array[Array] = []
	for nid: Variant in jb.pad_rings.keys():
		var ring: Array = jb.pad_rings[nid]
		var n := ring.size()
		if n < 3:
			continue
		var centre := Vector3.ZERO
		for v: Dictionary in ring:
			centre += v["pos"] as Vector3
		centre /= float(n)
		for i in n:
			var va: Dictionary = ring[i]
			var vb: Dictionary = ring[(i + 1) % n]
			if va["eid"] != vb["eid"]: # same eid is a road's mouth
				corners.append([nid, va["pos"], vb["pos"], centre])
	for tri: PackedVector3Array in jb.fillet_outlines:
		corners.append([&"fillet", tri[1], tri[2], tri[0]])
	for corner: Array in corners:
		var nid: Variant = corner[0]
		var a: Vector3 = corner[1]
		var b: Vector3 = corner[2]
		var centre: Vector3 = corner[3]
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var length := along.length()
		if length < 0.5:
			continue
		var out := along.cross(Vector3.UP).normalized()
		if out.dot((a + b) * 0.5 - centre) < 0.0:
			out = -out
		# A short exposed patch can lie entirely between two posts. Sample the
		# actual triangles closely, but keep the usual spacing inside each run.
		var steps := maxi(1, ceili(length / 0.1))
		var run: Array[Vector3] = []
		var last := Vector3.ZERO
		for k in steps + 1:
			var p := a.lerp(b, float(k) / float(steps))
			var foot := p + out * PAD_DROP_PROBE_M
			var drop := p.y - terrain.sample_mesh_height(foot.x, foot.z)
			var rail := drop > RoadSpline3D.MAX_SHOULDER_DROP and not RailOpenings.is_open(p, out, areas, null, false)
			if rail:
				last = RailOpenings.push_off_roads(p, out, areas)
				if run.is_empty() or run[-1].distance_to(last) >= PAD_RAIL_STEP_M:
					run.append(last)
			if (not rail or k == steps) and not run.is_empty() and run[-1].distance_to(last) > 0.001:
				run.append(last)
			if (not rail or k == steps) and run.size() >= 2:
				runs.append({"pts": run.duplicate(), "rights": _filled(out, run.size()), "side": 1.0})
				var edge := PackedVector3Array(run)
				world.pad_rail_runs.append({"node_id": nid, "from": run[0], "to": run[-1],
					"length": run[0].distance_to(run[-1]), "edge": edge})
			if not rail:
				run.clear()
	if not runs.is_empty():
		RoadSpline3D.emit_rail_runs(root, runs, 0.0, "PadRail")

static func _filled(v: Vector3, count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.resize(count)
	out.fill(v)
	return out


## Every lane-to-lane turn through every junction, as {centre, paths}, from the stop line of
## each incoming lane to the stop line of each outgoing lane (RoadGraph.build_turn_polyline,
## as traffic drives them).
static func _turn_paths(graph: RoadGraph, min_edges: int) -> Array:
	var out: Array = []
	for nv: Variant in graph.nodes.values():
		var node := nv as RoadGraph.RoadNode
		if node.connected_edge_ids.size() < min_edges:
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
				(ins if at_end else outs).append(lane_end(ln, node.position, setback, at_end))
			for ln: PackedVector3Array in edge.rev_lanes:
				(outs if at_end else ins).append(lane_end(ln, node.position, setback, not at_end))
		var paths: Array[PackedVector3Array] = []
		for i_end: Array in ins:
			for o_end: Array in outs:
				if not i_end.is_empty() and not o_end.is_empty():
					paths.append(RoadGraph.build_turn_polyline(i_end[0], i_end[1], o_end[0], o_end[1], 16))
		out.append({"centre": node.position, "paths": paths})
	return out


## [point, direction] where a lane meets the junction's stop line: for an incoming lane
## (`into` true) the last point at least `setback` from the node, heading in; for an outgoing
## lane the first such point, heading out. [] if the lane never gets that far.
static func lane_end(ln: PackedVector3Array, centre: Vector3, setback: float, into: bool) -> Array:
	var idx := range(ln.size() - 1, -1, -1) if into else range(ln.size())
	for i: int in idx:
		if Vector2(ln[i].x - centre.x, ln[i].z - centre.z).length() >= setback:
			var j := clampi(i - 1 if into else i + 1, 0, ln.size() - 1)
			var dir := (ln[i] - ln[j]) if into else (ln[j] - ln[i])
			dir.y = 0.0
			if dir.length_squared() < 0.0001:
				return []
			return [ln[i], dir.normalized()]
	return []


## Where two rails stop short of each other at a joint (two roads overlap at a bend, so neither
## edge can be railed through the overlap), join their ends with one straight rail, if that rail
## stays off every road's asphalt, clears every turn by RailOpenings.LANE_CLEAR_M and the ground
## under it really drops more than MAX_SHOULDER_DROP.
const JOINT_GAP_MIN_M := 2.0
const JOINT_GAP_MAX_M := 25.0

static func _bridge_joint_gaps(world: BaseIslandWorld, roads_root: Node3D, areas: Dictionary) -> void:
	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if terrain == null:
		return
	var ends: Array[Array] = [] # [point, inward neighbour, owner]
	for ch in roads_root.get_children():
		var rs := ch as RoadSpline3D
		if rs == null:
			continue
		for run: Dictionary in rs.drop_rail_runs:
			var e: PackedVector3Array = run["edge"]
			if e.size() >= 2:
				ends.append([e[0], e[1], rs])
				ends.append([e[e.size() - 1], e[e.size() - 2], rs])
	var runs: Array[Dictionary] = []
	var used: Dictionary = {}
	for i in ends.size():
		if used.has(i):
			continue
		var best := -1
		var best_d := JOINT_GAP_MAX_M
		for j in ends.size():
			if j == i or used.has(j) or ends[j][2] == ends[i][2]:
				continue
			var a: Vector3 = ends[i][0]
			var b: Vector3 = ends[j][0]
			var d := Vector2(b.x - a.x, b.z - a.z).length()
			if d < JOINT_GAP_MIN_M or d >= best_d or absf(a.y - b.y) > 3.0:
				continue
			# Each run must point towards the other end, or these are two unrelated rails.
			var ta: Vector3 = (a - (ends[i][1] as Vector3)).normalized()
			var tb: Vector3 = (b - (ends[j][1] as Vector3)).normalized()
			var ab := (b - a).normalized()
			if ta.dot(ab) < 0.3 or tb.dot(-ab) < 0.3:
				continue
			if _joint_rail_ok(a, b, areas, terrain):
				best = j
				best_d = d
		if best < 0:
			continue
		used[i] = true
		used[best] = true
		var p0: Vector3 = ends[i][0]
		var p1: Vector3 = ends[best][0]
		var steps := maxi(1, ceili(p0.distance_to(p1) / 1.5))
		var pts: Array[Vector3] = []
		for k in steps + 1:
			pts.append(p0.lerp(p1, float(k) / float(steps)))
		var along := (p1 - p0) * Vector3(1, 0, 1)
		var out := along.cross(Vector3.UP).normalized()
		var mid := (p0 + p1) * 0.5
		var probe := mid + out * 2.0
		# Face the drop: the parapet goes on the low side.
		if terrain.sample_height(probe.x, probe.z) > terrain.sample_height(mid.x - out.x * 2.0, mid.z - out.z * 2.0):
			out = -out
		runs.append({"pts": pts, "rights": _filled(out, pts.size()), "side": 1.0})
		world.pad_rail_runs.append({"node_id": &"joint", "from": p0, "to": p1,
			"length": p0.distance_to(p1), "edge": PackedVector3Array(pts)})
	if runs.is_empty():
		return
	var root := roads_root.get_node_or_null("_JunctionRails") as Node3D
	if root == null:
		root = Node3D.new()
		root.name = "_JunctionRails"
		roads_root.add_child(root)
	RoadSpline3D.emit_rail_runs(root, runs, 0.0, "JointRail")


static func _joint_rail_ok(a: Vector3, b: Vector3, areas: Dictionary, terrain: IslandTerrain3D) -> bool:
	var steps := maxi(2, ceili(a.distance_to(b) / 1.0))
	var max_drop := 0.0
	for k in range(1, steps):
		var p := a.lerp(b, float(k) / float(steps))
		if RailOpenings.on_other_road(p, p.y, areas, null, Vector3.ZERO, -0.2):
			return false
		# Junction pads have their own rails (_build_pad_rails); a joint rail is only for two
		# roads meeting without a pad.
		if RailOpenings.in_outline(p, p.y, RailOpenings.near_outlines(p, areas, "pads")) or _inside_any(p, areas.get("drives", []) as Array):
			return false
		if RailOpenings.near_turn(p, areas):
			return false
		max_drop = maxf(max_drop, p.y - terrain.sample_height(p.x, p.z))
	return max_drop > RoadSpline3D.MAX_SHOULDER_DROP


static func _inside_any(p: Vector3, outlines: Array) -> bool:
	for o: PackedVector3Array in outlines:
		if o.size() < 3 or absf(o[0].y - p.y) > RailOpenings.SAME_LEVEL_M:
			continue
		var poly := PackedVector2Array()
		for v in o:
			poly.append(Vector2(v.x, v.z))
		if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), poly):
			return true
	return false
