extends RefCounted
## Compare rendered decks, including the race circuit, with what the wheels hit.
## Terrain below a missing road is NOT valid support. Graph queries alone cannot
## find holes in the physical geometry or an undrawn closing segment of a loop.
const Report = preload("res://tests/demo/report.gd")
const REQUIRED := [
	"coastal_ring_highway", "central_ns_boulevard", "central_ew_boulevard_west",
	"central_ew_boulevard_east", "river_bridge_0", "river_bridge_1", "river_bridge_2",
	"highlands_scenic_road", "horizon_motorsport_circuit", "south_haul_west",
	"west_canyon_rd", "central_west_stops_link", "northgate_ring_link", "city_ave_340", "city_st_s360",
]
const MAX_DECK_ERROR_M := 0.14
const MAX_LANE_ERROR_M := 0.25

var _space: PhysicsDirectSpaceState3D
var _report: Report
var _ray := PhysicsRayQueryParameters3D.new()
var _by_road: Dictionary = {}
var _samples: int = 0


func run(main: MainBootstrapper, report: Report) -> void:
	await main.get_tree().physics_frame
	_space = main.get_world_3d().direct_space_state
	_report = report
	_ray.collision_mask = PhysicsLayers.WORLD_SOLID
	var roads: Dictionary = {}
	# The circuit lives under RacingModule, outside BaseIslandWorld.
	for node: Node in main.find_children("*", "Path3D", true, false):
		if node is RoadSpline3D:
			var road := node as RoadSpline3D
			roads[road.road_id] = true
			_ribbon(road)
			var peak_grade := 0.0
			for i in range(1, road.baked_surface_pts.size()):
				var delta := road.baked_surface_pts[i] - road.baked_surface_pts[i - 1]
				peak_grade = maxf(peak_grade, absf(delta.y) / maxf(0.001, Vector2(delta.x, delta.z).length()))
			# Use the final deck after junction matching. Allow only float rounding.
			report.check(peak_grade <= 0.24001, "road.grade", road.road_id + " exceeds 24% grade",
				{"road": road.road_id, "peak_grade": peak_grade})
			if _by_road.has(road.road_id):
				_by_road[road.road_id]["peak_grade"] = peak_grade
	for road_id: String in REQUIRED:
		report.check(roads.has(road_id), "road.required", road_id + " is missing")
	report.metric("splines", roads.size())
	report.metric("ribbon_probes", _samples)
	var junctions := main.world.find_child("RoadJunctionPads", true, false) as MeshInstance3D
	if report.check(junctions != null and junctions.mesh != null and junctions.is_visible_in_tree(),
			"road.junctions", "No visible intersection pads"):
		_junctions(junctions)
	var graph := WorldRegistry.road_graph as RoadGraph
	var before := _samples
	for value: Variant in graph.edges.values():
		var edge := value as RoadGraph.RoadEdge
		var lanes: Array[PackedVector3Array] = edge.fwd_lanes.duplicate()
		lanes.append_array(edge.rev_lanes)
		report.check(not lanes.is_empty(), "road.lanes", str(edge.edge_id) + " has no drivable lanes")
		for lane: PackedVector3Array in lanes:
			_lane(str(edge.source_road_id), lane)
	report.check(_samples > before, "road.coverage", "No graph lanes sampled")
	report.metric("lane_probes", _samples - before)
	report.metric("roads", _by_road)
	report.metric("total_probes", _samples)


func _ribbon(road: RoadSpline3D) -> void:
	var id := road.road_id
	var mesh := road.get_node_or_null("RoadMesh") as MeshInstance3D
	var body := road.get_node_or_null("RoadCollider") as StaticBody3D
	_report.check(body != null and (body.collision_layer & PhysicsLayers.STATIC) != 0
		and body.get_child_count() > 0, "road.body", id + " has no static deck")
	if not _report.check(mesh != null and mesh.is_visible_in_tree() and mesh.mesh != null
			and mesh.mesh.get_surface_count() > 0, "road.visual", id + " has no visible mesh"):
		return
	# is_visible_in_tree() alone misses distance culling at a far end of a long road.
	_report.check(mesh.visibility_range_end == 0.0
		or mesh.visibility_range_end >= mesh.get_aabb().size.length() * 0.5 + 50.0,
		"road.draw_range", id + " can disappear under a nearby camera")
	# RoadSpline3D emits skirt, left edge, right edge, skirt. Probe each row
	# and just inside both ends of each physical segment, including outer lanes.
	var arrays := mesh.mesh.surface_get_arrays(0)
	if not _report.check(arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array,
			"road.mesh_data", id + " returned no road vertices"):
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var rows := road.baked_surface_pts.size()
	if not _report.check(rows >= 2 and verts.size() == rows * 4, "road.layout", id + " ribbon layout changed",
			{"vertices": verts.size(), "rows": rows}):
		return
	var prev_left := Vector3.ZERO
	var prev_right := Vector3.ZERO
	for i: int in rows:
		var left := mesh.to_global(verts[i * 4 + 1])
		var right := mesh.to_global(verts[i * 4 + 2])
		var center := left.lerp(right, 0.5)
		_report.check(center.distance_to(road.baked_surface_pts[i]) < 0.05
			and absf(left.distance_to(right) - road.road_width) < 0.1,
			"road.width", id + " ribbon does not match authored road", {"row": i, "at": str(center)})
		if i > 0:
			var len_m := center.distance_to(prev_left.lerp(prev_right, 0.5))
			var inset := minf(0.1 / maxf(0.1, len_m), 0.25)
			for u: float in [0.12, 0.26, 0.5, 0.74, 0.88]:
				# Interpolate on the actual mesh triangles, including sloped curves.
				for t: float in [0.0, inset, 0.5, 1.0 - inset, 1.0]:
					var pos: Vector3
					if t + u <= 1.0:
						pos = prev_left + (prev_right - prev_left) * u + (left - prev_left) * t
					else:
						pos = right + (left - right) * (1.0 - u) + (prev_right - right) * (1.0 - t)
					_probe(id, pos, "mesh", MAX_DECK_ERROR_M)
		prev_left = left
		prev_right = right
	if road.closed_loop:
		var gap := road.baked_surface_pts[0].distance_to(road.baked_surface_pts[-1])
		_report.check(gap < 0.25, "road.loop", id + " ends do not meet", {"gap_m": gap,
			"start": str(road.baked_surface_pts[0]), "end": str(road.baked_surface_pts[-1])})


func _junctions(mesh: MeshInstance3D) -> void:
	var faces := mesh.mesh.get_faces()
	_report.check(faces.size() >= 3, "road.junction_faces", "Empty junction mesh")
	var before := _samples
	for i: int in range(0, faces.size() - 2, 3):
		var center := mesh.to_global((faces[i] + faces[i + 1] + faces[i + 2]) / 3.0)
		_probe("junctions", center, "pad", MAX_DECK_ERROR_M)
	_report.metric("junction_probes", _samples - before)


func _lane(id: String, pts: PackedVector3Array) -> void:
	if not _report.check(pts.size() >= 2, "road.lane_length", id + " has a degenerate lane"):
		return
	for i: int in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var steps := maxi(1, ceili(a.distance_to(b) / 1.5))
		for step: int in steps:
			_probe(id, a.lerp(b, float(step) / float(steps)), "lane", MAX_LANE_ERROR_M)
	_probe(id, pts[-1], "lane", MAX_LANE_ERROR_M)


func _probe(id: String, p: Vector3, source: String, tolerance: float) -> void:
	_samples += 1
	if not _by_road.has(id):
		_by_road[id] = {"probes": 0, "failed": 0}
	var stats: Dictionary = _by_road[id]
	stats.probes += 1
	# Start close to the intended deck so a high overpass cannot mask a hole.
	_ray.from = p + Vector3.UP * 1.1
	_ray.to = p + Vector3.DOWN * 1.5
	var hit := _space.intersect_ray(_ray)
	var body := hit.get("collider") as StaticBody3D
	var at: Vector3 = hit.get("position", Vector3.ZERO)
	var normal: Vector3 = hit.get("normal", Vector3.ZERO)
	var reason := ""
	if hit.is_empty():
		reason = "hole"
	elif body == null or int(body.get_meta(&"surface_type", -1)) != SurfaceRegistry.SurfaceType.ASPHALT:
		reason = "obstruction" if at.y > p.y + 0.04 else "missing_asphalt"
	elif absf(at.y - p.y) > tolerance:
		reason = "height"
	elif normal.y < 0.80:
		reason = "incline"
	if reason.is_empty():
		_report.check(true, "road.support", "")
		return
	stats.failed += 1
	if not stats.has("failure_groups"):
		stats["failure_groups"] = {}
	var sample := {"road": id, "source": source, "expected": str(p), "tolerance_m": tolerance}
	if not hit.is_empty():
		sample["delta_y_m"] = at.y - p.y
		sample["collider"] = str(body.get_path()) if body != null else str(hit.get("collider"))
		sample["normal"] = str(normal)
	var key := "%s | %s | %s" % [reason, source, sample.get("collider", "none")]
	var group: Dictionary = stats.failure_groups.get(key, {"count": 0, "first": str(p)})
	group.count += 1
	group["last"] = str(p)
	if sample.has("delta_y_m"):
		var dy := float(sample.delta_y_m)
		group["min_dy"] = minf(group.get("min_dy", dy), dy)
		group["max_dy"] = maxf(group.get("max_dy", dy), dy)
	stats.failure_groups[key] = group
	if stats.failed == 1:
		stats["first_failure"] = sample
	_report.check(false, "road." + reason, id + " " + source + " at " + str(p), sample)
