class_name RoadblockPlanner
extends RefCounted
## Pure road-graph maths for police roadblocks (no scene tree): where on the road ahead of
## the player a roadblock goes, and where its two cruisers park.

## Roads wider than this would leave a lane free beside the cars, so they get no block.
const MAX_ROAD_WIDTH_M := 16.0
## Stay this far from a junction so the block sits on a plain stretch of road.
const JUNCTION_CLEAR_M := 18.0
## A car-width gap is left between the two cruisers, so a careful driver can thread it.
const GAP_M := 3.4
const CAR_HALF_LEN_M := 2.6
const MAX_HOPS := 6

## The point `ahead_m` along the road the player is on, following the straightest road at
## each junction. Returns {pos, dir (travel direction), width, edge_id} or {} when the road
## ends, turns hard, or there is no road under the player.
static func plan(rg: RoadGraph, from: Vector3, fwd: Vector3, ahead_m: float) -> Dictionary:
	if rg == null or fwd.length_squared() < 0.01:
		return {}
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var hit: Dictionary = rg.find_nearest_edge(from, 30.0)
	if hit.is_empty():
		return {}
	var edge: RoadGraph.RoadEdge = hit.get("edge", null) as RoadGraph.RoadEdge
	if edge == null or edge.centerline.size() < 2:
		return {}
	var forward_along: bool = flat_fwd.dot(hit.get("dir", flat_fwd) as Vector3) >= 0.0
	var s_player: float = _arc_at(edge.centerline, int(hit.get("seg_idx", 0)), hit.get("point", from) as Vector3)
	var length: float = _length(edge.centerline)
	# Distance still to cover from the start of the current stretch, measured from its entry node.
	var s_entry: float = s_player if forward_along else length - s_player
	var need: float = ahead_m
	for _hop in MAX_HOPS:
		var pts: PackedVector3Array = edge.centerline if forward_along else _reversed(edge.centerline)
		var len_e: float = _length(pts)
		var target_s: float = s_entry + need
		if len_e >= 2.0 * JUNCTION_CLEAR_M and target_s <= len_e - JUNCTION_CLEAR_M:
			target_s = maxf(target_s, JUNCTION_CLEAR_M)
			var pos: Vector3 = _point_at(pts, target_s)
			var dir: Vector3 = _point_at(pts, minf(len_e, target_s + 2.0)) - _point_at(pts, maxf(0.0, target_s - 2.0))
			dir.y = 0.0
			if edge.total_width > MAX_ROAD_WIDTH_M:
				return {}
			return {"pos": pos, "dir": dir.normalized(), "width": edge.total_width, "edge_id": edge.edge_id}
		need -= len_e - s_entry
		var node_id: StringName = edge.end_node_id if forward_along else edge.start_node_id
		var node: RoadGraph.RoadNode = rg.nodes.get(node_id, null) as RoadGraph.RoadNode
		if node == null:
			return {}
		var in_dir: Vector3 = pts[pts.size() - 1] - pts[pts.size() - 2]
		in_dir.y = 0.0
		in_dir = in_dir.normalized()
		var best: RoadGraph.RoadEdge = null
		var best_dot: float = 0.55
		var best_forward: bool = true
		for eid_str: String in node.connected_edge_ids:
			var oe: RoadGraph.RoadEdge = rg.edges.get(StringName(eid_str), null) as RoadGraph.RoadEdge
			if oe == null or oe == edge or oe.centerline.size() < 2:
				continue
			var from_start: bool = oe.start_node_id == node_id
			var opts: PackedVector3Array = oe.centerline if from_start else _reversed(oe.centerline)
			var out_dir: Vector3 = opts[1] - opts[0]
			out_dir.y = 0.0
			var d: float = out_dir.normalized().dot(in_dir)
			if d > best_dot:
				best_dot = d
				best = oe
				best_forward = from_start
		if best == null:
			return {}
		edge = best
		forward_along = best_forward
		s_entry = 0.0
	return {}

## Two cruisers parked broadside across the road, one each side of a car-width gap.
static func car_slots(pos: Vector3, dir: Vector3, _width: float) -> Array[Transform3D]:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var off: float = GAP_M * 0.5 + CAR_HALF_LEN_M
	var out: Array[Transform3D] = []
	for s: float in [-1.0, 1.0]:
		var p: Vector3 = pos + side * off * s
		# Broadside: the car's nose points across the road, toward the gap.
		var nose: Vector3 = -side * s
		out.append(Transform3D(Basis(Vector3.UP, atan2(nose.x, nose.z)), p))
	return out

static func _length(pts: PackedVector3Array) -> float:
	var t: float = 0.0
	for i: int in range(pts.size() - 1):
		t += pts[i].distance_to(pts[i + 1])
	return t

static func _arc_at(pts: PackedVector3Array, seg_idx: int, p: Vector3) -> float:
	var t: float = 0.0
	for i: int in range(mini(seg_idx, pts.size() - 1)):
		t += pts[i].distance_to(pts[i + 1])
	if seg_idx >= 0 and seg_idx < pts.size() - 1:
		t += Vector2(p.x - pts[seg_idx].x, p.z - pts[seg_idx].z).length()
	return t

static func _point_at(pts: PackedVector3Array, s: float) -> Vector3:
	var acc: float = 0.0
	for i: int in range(pts.size() - 1):
		var seg: float = pts[i].distance_to(pts[i + 1])
		if acc + seg >= s and seg > 0.001:
			return pts[i].lerp(pts[i + 1], (s - acc) / seg)
		acc += seg
	return pts[pts.size() - 1]

static func _reversed(pts: PackedVector3Array) -> PackedVector3Array:
	var r := pts.duplicate()
	r.reverse()
	return r
