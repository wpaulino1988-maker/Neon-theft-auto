extends RefCounted
## Each director owns its graph cache, nearby query buffer and fallback loop.

var _fallback_lanes: Array[Dictionary] = []
var _cached_graph: RefCounted = null
var _graph_spawns: Array[Dictionary] = []
var _graph_spawns_by_edge: Dictionary = {} # StringName -> Array[Dictionary]
var _near_spawns_buf: Array[Dictionary] = []

func graph_spawns() -> Array[Dictionary]:
	var g: RoadGraph = WorldRegistry.road_graph as RoadGraph
	if g == null or g.edges.is_empty():
		return []
	if _cached_graph == g and not _graph_spawns.is_empty():
		return _graph_spawns
	_cached_graph = g
	_graph_spawns.clear()
	_graph_spawns_by_edge.clear()
	for e_var: Variant in g.edges.values():
		var edge: RoadGraph.RoadEdge = e_var as RoadGraph.RoadEdge
		if edge == null or edge.length_m < 14.0 or edge.source_road_id == &"spur_smuggler_cave":
			continue
		var edge_list: Array[Dictionary] = []
		if not edge.fwd_lanes.is_empty() and edge.fwd_lanes[0].size() >= 2:
			var entry_f: Dictionary = {
				"edge": edge,
				"dir": 1,
				"points": edge.fwd_lanes[0],
				"road_width": edge.total_width,
			}
			_graph_spawns.append(entry_f)
			edge_list.append(entry_f)
		if not edge.one_way and not edge.rev_lanes.is_empty() and edge.rev_lanes[0].size() >= 2:
			var entry_r: Dictionary = {
				"edge": edge,
				"dir": -1,
				"points": edge.rev_lanes[0],
				"road_width": edge.total_width,
			}
			_graph_spawns.append(entry_r)
			edge_list.append(entry_r)
		if not edge_list.is_empty():
			_graph_spawns_by_edge[edge.edge_id] = edge_list
	return _graph_spawns


func graph_spawns_near(focus_pos: Vector3, radius_m: float) -> Array[Dictionary]:
	var all_spawns: Array[Dictionary] = graph_spawns()
	if all_spawns.is_empty():
		return all_spawns
	var g: RoadGraph = _cached_graph as RoadGraph
	if g == null:
		return all_spawns
	var near_ids: Array[StringName] = g.get_nearby_edge_ids(focus_pos, radius_m)
	if near_ids.is_empty():
		return all_spawns
	_near_spawns_buf.clear()
	for eid: StringName in near_ids:
		var bucket: Variant = _graph_spawns_by_edge.get(eid, null)
		if bucket is Array:
			for entry_var: Variant in (bucket as Array):
				_near_spawns_buf.append(entry_var as Dictionary)
	return _near_spawns_buf if not _near_spawns_buf.is_empty() else all_spawns

func lanes(anchor: Vector3) -> Array[Dictionary]:
	if not WorldRegistry.road_lanes.is_empty():
		return WorldRegistry.road_lanes
	if _fallback_lanes.is_empty():
		_build_fallback_grid_lanes(anchor)
	return _fallback_lanes

func _build_fallback_grid_lanes(center: Vector3) -> void:
	var half := 160.0
	var y := center.y + 0.15
	var cx := center.x
	var cz := center.z
	var step := 20.0

	var outer_cw := PackedVector3Array()
	var outer_ccw := PackedVector3Array()
	var d := -half
	while d <= half:
		outer_cw.append(Vector3(cx + d, y, cz - half))
		d += step
	d = -half + step
	while d <= half:
		outer_cw.append(Vector3(cx + half, y, cz + d))
		d += step
	d = half - step
	while d >= -half:
		outer_cw.append(Vector3(cx + d, y, cz + half))
		d -= step
	d = half - step
	while d > -half:
		outer_cw.append(Vector3(cx - half, y, cz + d))
		d -= step

	for i in range(outer_cw.size() - 1, -1, -1):
		var p := outer_cw[i]
		var inset := (Vector3(cx, y, cz) - p).normalized() * 6.5
		outer_ccw.append(p + inset)

	_fallback_lanes.append({"id": "fallback_cw", "points": outer_cw, "closed": true, "speed_limit": 15.0, "width": 6.5})
	_fallback_lanes.append({"id": "fallback_ccw", "points": outer_ccw, "closed": true, "speed_limit": 14.0, "width": 6.5})
