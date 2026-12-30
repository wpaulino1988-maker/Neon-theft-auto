class_name RoadGraph
extends RefCounted

## Pure-data road network graph (Gate 2C + Gate 3D).
## - Splits host splines at interior T-junctions and crossings (2.5 m vertical
##   tolerance so arched river bridges and overpasses never false-split rivers
##   or lower roadways).
## - Builds directional lanes, left/right sidewalks, angle-clustered signal
##   phase_groups (supports 3-way, 4-way, and diagonal junctions), angle-aware
##   stop_line_offsets, and crosswalk segments.
## - Indexes edges and nodes into a 64 m uniform 2D spatial hash for O(1)
##   pedestrian, traffic, and forgiving arcade PoliceModule queries.

const SEGMENTS_PER_CHUNK := 8
const CELL_SIZE_M: float = 64.0
const VERTICAL_TOLERANCE_M: float = 2.5
const JUNCTION_SNAP_TOLERANCE_M: float = 4.5
const SIDEWALK_MARGIN_M: float = 1.8
const DEFAULT_SPEED_LIMIT_KPH: float = 60.0
const OPPOSITE_ANGLE_TOLERANCE_RAD: float = 0.610865 # ~35 degrees


enum ControlType { NONE, STOP_ALL, YIELD, TRAFFIC_LIGHT }


class RoadEdge extends RefCounted:
	var edge_id: StringName = &""
	var source_road_id: StringName = &""
	var start_node_id: StringName = &""
	var end_node_id: StringName = &""
	var length_m: float = 0.0
	var centerline: PackedVector3Array = PackedVector3Array()
	var chunk_bounds: Array[Rect2] = []
	var fwd_lanes: Array[PackedVector3Array] = []
	var rev_lanes: Array[PackedVector3Array] = []
	var left_sidewalk: PackedVector3Array = PackedVector3Array()
	var right_sidewalk: PackedVector3Array = PackedVector3Array()
	var lane_width: float = 3.5
	var total_width: float = 12.0
	var one_way: bool = false
	var speed_limit_kph: float = 60.0
	var aabb_min: Vector3 = Vector3.ZERO
	var aabb_max: Vector3 = Vector3.ZERO

	func get_speed_limit_mps() -> float:
		return speed_limit_kph / 3.6


class RoadNode extends RefCounted:
	var node_id: StringName = &""
	var position: Vector3 = Vector3.ZERO
	var radius: float = 7.0
	var connected_edge_ids: PackedStringArray = PackedStringArray()
	var incoming_dirs: Dictionary = {}      # StringName (edge_id) -> Vector3 (unit dir toward node)
	var stop_line_offsets: Dictionary = {}  # StringName (edge_id) -> float (setback_m)
	var stop_line_segments: Dictionary = {} # StringName (edge_id) -> Array[Vector3] ([left, right])
	var control_type: ControlType = ControlType.NONE
	var phase_groups: Array[PackedStringArray] = []
	var crosswalk_segments: Array[Dictionary] = [] # {a: Vector3, b: Vector3, edge_id: StringName}
	var max_grade_pct: float = 0.0
	var is_diagonal: bool = false


var edges: Dictionary = {}      # StringName -> RoadEdge
var nodes: Dictionary = {}      # StringName -> RoadNode
var _edge_grid: Dictionary = {} # Vector2i -> Array[StringName]
var _node_grid: Dictionary = {} # Vector2i -> Array[StringName]
var _next_node_idx: int = 0
var _next_edge_idx: int = 0


func clear() -> void:
	edges.clear()
	nodes.clear()
	_edge_grid.clear()
	_node_grid.clear()
	_next_node_idx = 0
	_next_edge_idx = 0


## Build the complete RoadGraph from an array of road descriptor dictionaries:
## {
##   "road_id": StringName,
##   "points": PackedVector3Array,
##   "road_width": float,
##   "speed_limit_mps": float,
##   "one_way": bool (optional, default false),
##   "closed_loop": bool (optional, default false)
## }
func build_from_road_descriptors(descriptors: Array[Dictionary]) -> void:
	clear()
	if descriptors.is_empty():
		return

	# Pass 1: Collect raw polylines and find split indices for endpoints, T-junctions, and crossings.
	var split_sets: Array[Dictionary] = [] # per descriptor: { idx: int -> Vector3 (snapped pos) }
	for i: int in range(descriptors.size()):
		var pts: PackedVector3Array = descriptors[i].get("points", PackedVector3Array())
		var s: Dictionary = {}
		if pts.size() >= 2:
			s[0] = pts[0]
			s[pts.size() - 1] = pts[pts.size() - 1]
		split_sets.append(s)

	# Pass 1A: Snap endpoints of road A onto interior vertices of road B (T-junctions).
	for a_i: int in range(descriptors.size()):
		var pts_a: PackedVector3Array = descriptors[a_i].get("points", PackedVector3Array())
		if pts_a.size() < 2:
			continue
		var endpoints: Array[Vector3] = [pts_a[0], pts_a[pts_a.size() - 1]]
		for ep: Vector3 in endpoints:
			for b_i: int in range(descriptors.size()):
				if a_i == b_i:
					continue
				var pts_b: PackedVector3Array = descriptors[b_i].get("points", PackedVector3Array())
				if pts_b.size() < 3:
					continue
				var best_idx: int = -1
				var best_d2: float = JUNCTION_SNAP_TOLERANCE_M * JUNCTION_SNAP_TOLERANCE_M
				for v_i: int in range(1, pts_b.size() - 1):
					var vb: Vector3 = pts_b[v_i]
					if absf(ep.y - vb.y) > VERTICAL_TOLERANCE_M:
						continue
					var dx: float = ep.x - vb.x
					var dz: float = ep.z - vb.z
					var d2: float = dx * dx + dz * dz
					if d2 <= best_d2:
						best_d2 = d2
						best_idx = v_i
				if best_idx >= 0:
					split_sets[b_i][best_idx] = pts_b[best_idx]

	# Pass 1B: Detect interior XZ segment crossings within VERTICAL_TOLERANCE_M (4-way crossings).
	for a_i: int in range(descriptors.size()):
		var pts_a: PackedVector3Array = descriptors[a_i].get("points", PackedVector3Array())
		for b_i: int in range(a_i + 1, descriptors.size()):
			var pts_b: PackedVector3Array = descriptors[b_i].get("points", PackedVector3Array())
			_find_interior_crossings(pts_a, pts_b, split_sets[a_i], split_sets[b_i])

	# Pass 2: Split each road at sorted split indices and create RoadNodes + RoadEdges.
	for i: int in range(descriptors.size()):
		var desc: Dictionary = descriptors[i]
		var pts: PackedVector3Array = desc.get("points", PackedVector3Array())
		if pts.size() < 2:
			continue
		var sorted_indices: Array[int] = []
		for k_var: Variant in split_sets[i].keys():
			sorted_indices.append(int(k_var))
		sorted_indices.sort()

		var road_id: StringName = StringName(desc.get("road_id", &"road_%d" % i))
		var total_w: float = float(desc.get("road_width", 12.0))
		var speed_mps: float = float(desc.get("speed_limit_mps", DEFAULT_SPEED_LIMIT_KPH / 3.6))
		var one_way: bool = bool(desc.get("one_way", false))

		for seg_idx: int in range(sorted_indices.size() - 1):
			var i0: int = sorted_indices[seg_idx]
			var i1: int = sorted_indices[seg_idx + 1]
			if i1 <= i0:
				continue
			var sub_pts: PackedVector3Array = PackedVector3Array()
			for p_i: int in range(i0, i1 + 1):
				sub_pts.append(pts[p_i])
			var seg_len: float = _polyline_length(sub_pts)
			if seg_len < 1.0:
				continue
			# Split positions carry the shared crossing point where two roads cross, so
			# both roads land on one node even when their nearest vertices are apart.
			var start_node: RoadNode = _get_or_create_node(split_sets[i].get(i0, sub_pts[0]) as Vector3)
			var end_node: RoadNode = _get_or_create_node(split_sets[i].get(i1, sub_pts[sub_pts.size() - 1]) as Vector3)
			sub_pts[0] = start_node.position
			sub_pts[sub_pts.size() - 1] = end_node.position

			var edge: RoadEdge = _create_edge(
				road_id, start_node, end_node, sub_pts, total_w, speed_mps * 3.6, one_way
			)
			edges[edge.edge_id] = edge
			_attach_edge_to_node(start_node, edge.edge_id)
			_attach_edge_to_node(end_node, edge.edge_id)
			_index_edge(edge)

	# Pass 3: Classify junction control types, phase_groups, stop lines, and crosswalks.
	for node_var: Variant in nodes.values():
		var node: RoadNode = node_var as RoadNode
		_finalize_node(node)
		_index_node(node)


## Build directly from an array of RoadSpline3D nodes in the scene tree, plus optional extra descriptors.
func build_from_road_splines(splines: Array, extra_descriptors: Array[Dictionary] = []) -> void:
	var descs: Array[Dictionary] = []
	for s_var: Variant in splines:
		if not (s_var is Path3D):
			continue
		var path: Path3D = s_var as Path3D
		if path.curve == null or path.curve.point_count < 2:
			continue
		var total_len: float = path.curve.get_baked_length()
		if total_len < 1.0:
			continue
		var world_pts: PackedVector3Array = PackedVector3Array()
		var cached_pts: Variant = path.get(&"baked_surface_pts")
		if cached_pts is PackedVector3Array and (cached_pts as PackedVector3Array).size() >= 2:
			world_pts = (cached_pts as PackedVector3Array).duplicate()
			# Trim only the overlapping asphalt. Traffic still turns at the authored
			# centerline, at the deck height pinned by the host road.
			if path is RoadSpline3D and (path as RoadSpline3D).trim_start_m > 0.0:
				var anchor := path.to_global(path.curve.get_point_position(0))
				anchor.y = world_pts[0].y
				world_pts.insert(0, anchor)
		else:
			var r_interval: Variant = path.get(&"sample_interval")
			var step_m: float = maxf(6.0, float(r_interval) if r_interval != null else 6.5)
			var steps: int = maxi(2, int(ceil(total_len / step_m)))
			world_pts.resize(steps + 1)
			var y_off_var: Variant = path.get(&"surface_y_offset")
			var y_off: float = float(y_off_var) if y_off_var != null else 0.14
			for i: int in range(steps + 1):
				var d: float = minf(float(i) * (total_len / float(steps)), total_len)
				world_pts[i] = path.to_global(path.curve.sample_baked(d, true)) + Vector3(0.0, y_off, 0.0)
		var r_id: Variant = path.get(&"road_id")
		var r_w: Variant = path.get(&"road_width")
		var r_spd: Variant = path.get(&"speed_limit_mps")
		var r_loop: Variant = path.get(&"closed_loop")
		var is_loop: bool = bool(r_loop) if r_loop != null else false
		if is_loop and world_pts.size() >= 3 and world_pts[world_pts.size() - 1].distance_to(world_pts[0]) > 1.0:
			world_pts.append(world_pts[0])
		descs.append({
			"road_id": StringName(str(r_id)) if r_id != null and str(r_id) != "" else StringName(path.name),
			"points": world_pts,
			"road_width": float(r_w) if r_w != null else 12.0,
			"speed_limit_mps": float(r_spd) if r_spd != null else (DEFAULT_SPEED_LIMIT_KPH / 3.6),
			"closed_loop": is_loop,
			"one_way": false,
		})
	for extra: Dictionary in extra_descriptors:
		descs.append(extra)
	build_from_road_descriptors(descs)


func build_from_world_roads(splines: Array, extra_descriptors: Array[Dictionary] = []) -> void:
	build_from_road_splines(splines, extra_descriptors)


# ------------------------------------------------------------------------------
# Spatial Queries (O(1) via 64m Height-Aware Spatial Hash)
# ------------------------------------------------------------------------------

func is_point_on_road(world_pos: Vector3, margin_m: float = 1.5) -> bool:
	var best: Dictionary = find_nearest_edge(world_pos, 24.0 + margin_m)
	if best.is_empty():
		return false
	var edge: RoadEdge = best["edge"] as RoadEdge
	var dist_xz: float = float(best["dist_xz"])
	return dist_xz <= (edge.total_width * 0.5 + margin_m)


func is_segment_crossing_road(a: Vector3, b: Vector3, margin_m: float = 1.5, samples: int = 4) -> bool:
	var steps: int = maxi(2, samples)
	for i: int in range(1, steps):
		var t: float = float(i) / float(steps)
		if is_point_on_road(a.lerp(b, t), margin_m):
			return true
	return false


func find_nearest_edge(world_pos: Vector3, max_search_m: float = 32.0) -> Dictionary:
	var candidates: Dictionary = _gather_candidate_edges(world_pos, max_search_m)
	var best_edge: RoadEdge = null
	var best_dist_xz: float = max_search_m
	var best_point: Vector3 = Vector3.ZERO
	var best_dir: Vector3 = Vector3.FORWARD
	var best_seg_idx: int = -1

	for eid_var: Variant in candidates.keys():
		var edge: RoadEdge = edges.get(eid_var, null) as RoadEdge
		if edge == null:
			continue
		var pts: PackedVector3Array = edge.centerline
		var chunks := ceili(float(pts.size() - 1) / SEGMENTS_PER_CHUNK)
		for chunk in range(chunks):
			# Missing bounds (e.g. a manually constructed edge) use the full scan.
			if edge.chunk_bounds.size() == chunks:
				var bounds := edge.chunk_bounds[chunk]
				var bound_end := bounds.end
				var bound_dx := maxf(0.0, maxf(bounds.position.x - world_pos.x, world_pos.x - bound_end.x))
				var bound_dz := maxf(0.0, maxf(bounds.position.y - world_pos.z, world_pos.z - bound_end.y))
				var limit := best_dist_xz + 0.01 # conservative float rounding margin
				if bound_dx * bound_dx + bound_dz * bound_dz > limit * limit:
					continue
			var first := chunk * SEGMENTS_PER_CHUNK
			for i: int in range(first, mini(first + SEGMENTS_PER_CHUNK, pts.size() - 1)):
				var p0: Vector3 = pts[i]
				var p1: Vector3 = pts[i + 1]
				# _closest_point_on_segment_xz inlined: this runs for every nearby segment of every
				# pedestrian road check, and the helper allocates a Dictionary per call.
				var abx: float = p1.x - p0.x
				var abz: float = p1.z - p0.z
				var len_sq: float = abx * abx + abz * abz
				var t: float = 0.0
				if len_sq > 0.00001:
					t = clampf(((world_pos.x - p0.x) * abx + (world_pos.z - p0.z) * abz) / len_sq, 0.0, 1.0)
				var cp: Vector3 = p0.lerp(p1, t)
				if absf(world_pos.y - cp.y) > VERTICAL_TOLERANCE_M:
					continue
				var dx: float = world_pos.x - cp.x
				var dz: float = world_pos.z - cp.z
				var d_xz: float = sqrt(dx * dx + dz * dz)
				if d_xz < best_dist_xz:
					best_dist_xz = d_xz
					best_edge = edge
					best_point = cp
					var seg_v: Vector3 = p1 - p0
					seg_v.y = 0.0
					best_dir = seg_v.normalized() if seg_v.length_squared() > 0.0001 else Vector3.FORWARD
					best_seg_idx = i

	if best_edge == null:
		return {}
	return {
		"edge": best_edge,
		"edge_id": best_edge.edge_id,
		"point": best_point,
		"dist_xz": best_dist_xz,
		"dir": best_dir,
		"seg_idx": best_seg_idx,
	}


## Read-only query for PoliceModule (Gate 3D).
func query_road_state(world_pos: Vector3, velocity: Vector3) -> Dictionary:
	var nearest: Dictionary = find_nearest_edge(world_pos, 24.0)
	if nearest.is_empty():
		return {
			"on_road": false,
			"edge_id": &"",
			"speed_limit_kph": 0.0,
			"speed_limit_mps": 0.0,
			"excess_kph": 0.0,
			"lane_direction": Vector3.ZERO,
			"is_wrong_way": false,
		}
	var edge: RoadEdge = nearest["edge"] as RoadEdge
	var dist_xz: float = float(nearest["dist_xz"])
	var on_road: bool = dist_xz <= (edge.total_width * 0.5 + 1.0)
	var center_pt: Vector3 = nearest["point"] as Vector3
	var fwd_dir: Vector3 = nearest["dir"] as Vector3
	var right_vec: Vector3 = fwd_dir.cross(Vector3.UP).normalized()
	var lateral: float = (world_pos - center_pt).dot(right_vec)

	# Right-hand traffic: lateral >= 0 travels along fwd_dir; lateral < 0 travels along -fwd_dir.
	var lane_dir: Vector3 = fwd_dir if (edge.one_way or lateral >= 0.0) else -fwd_dir
	var horiz_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var spd_mps: float = horiz_vel.length()
	var spd_kph: float = spd_mps * 3.6
	var wrong_way: bool = false
	if on_road and spd_mps > 2.0:
		wrong_way = (horiz_vel / spd_mps).dot(lane_dir) < -0.5

	return {
		"on_road": on_road,
		"edge_id": edge.edge_id,
		"speed_limit_kph": edge.speed_limit_kph,
		"speed_limit_mps": edge.get_speed_limit_mps(),
		"excess_kph": maxf(0.0, spd_kph - edge.speed_limit_kph),
		"lane_direction": lane_dir,
		"is_wrong_way": wrong_way,
	}


## Public O(1) lookup for pedestrians checking traffic-light crosswalks near curbs.
func find_nearest_crosswalk(world_pos: Vector3, max_dist_m: float = 18.0) -> Dictionary:
	var candidates: Dictionary = _gather_candidate_nodes(world_pos, max_dist_m + 12.0)
	var best_node_id: StringName = &""
	var best_cw_idx: int = -1
	var best_d2: float = max_dist_m * max_dist_m
	for nid_var: Variant in candidates.keys():
		var node: RoadNode = nodes.get(nid_var, null) as RoadNode
		if node == null or node.control_type != ControlType.TRAFFIC_LIGHT:
			continue
		if absf(world_pos.y - node.position.y) > VERTICAL_TOLERANCE_M:
			continue
		for idx: int in range(node.crosswalk_segments.size()):
			var cw: Dictionary = node.crosswalk_segments[idx]
			var a: Vector3 = cw.get("a", Vector3.ZERO) as Vector3
			var b: Vector3 = cw.get("b", Vector3.ZERO) as Vector3
			var proj: Dictionary = _closest_point_on_segment_xz(world_pos, a, b)
			var d: float = float(proj.get("dist_xz", 999.0))
			if d * d < best_d2:
				best_d2 = d * d
				best_node_id = node.node_id
				best_cw_idx = idx
	if best_cw_idx < 0:
		return {}
	return {"node_id": best_node_id, "crosswalk_idx": best_cw_idx, "dist": sqrt(best_d2)}


## Public spatial query returning unique edge_ids within radius_m of world_pos (Gate 3C).
func get_nearby_edge_ids(world_pos: Vector3, radius_m: float) -> Array[StringName]:
	var cand: Dictionary = _gather_candidate_edges(world_pos, radius_m)
	var out: Array[StringName] = []
	for eid_var: Variant in cand.keys():
		out.append(StringName(eid_var))
	return out


## Read-only stop-line crossing test for PoliceModule (Gate 3D).
## signal_controller is expected to expose get_signal_state(node_id, edge_id).
func did_cross_red_stop_line(
	prev_pos: Vector3,
	curr_pos: Vector3,
	vel_dir: Vector3,
	steer_input: float,
	signal_controller: Object = null
) -> Dictionary:
	var no_hit: Dictionary = {
		"crossed": false,
		"node_id": &"",
		"edge_id": &"",
		"within_yellow_grace": false,
		"is_right_on_red": false,
		"time_in_state": 0.0,
	}
	var move_xz: Vector2 = Vector2(curr_pos.x - prev_pos.x, curr_pos.z - prev_pos.z)
	if move_xz.length_squared() < 0.0004:
		return no_hit

	var node_ids: Dictionary = _gather_candidate_nodes(curr_pos, 32.0)
	var vdir_xz: Vector3 = Vector3(vel_dir.x, 0.0, vel_dir.z)
	if vdir_xz.length_squared() < 0.0001:
		vdir_xz = Vector3(move_xz.x, 0.0, move_xz.y).normalized()
	else:
		vdir_xz = vdir_xz.normalized()

	for nid_var: Variant in node_ids.keys():
		var node: RoadNode = nodes.get(nid_var, null) as RoadNode
		if node == null or node.control_type != ControlType.TRAFFIC_LIGHT:
			continue
		if absf(curr_pos.y - node.position.y) > VERTICAL_TOLERANCE_M:
			continue
		for eid_var: Variant in node.stop_line_segments.keys():
			var eid: StringName = StringName(eid_var)
			var seg: Array = node.stop_line_segments[eid]
			if seg.size() < 2:
				continue
			var s0: Vector3 = seg[0] as Vector3
			var s1: Vector3 = seg[1] as Vector3
			if not _segments_intersect_2d(
				Vector2(prev_pos.x, prev_pos.z),
				Vector2(curr_pos.x, curr_pos.z),
				Vector2(s0.x, s0.z),
				Vector2(s1.x, s1.z)
			):
				continue
			var inward: Vector3 = node.incoming_dirs.get(eid, Vector3.ZERO) as Vector3
			if inward.length_squared() > 0.001 and vdir_xz.dot(inward) < 0.35:
				continue # Leaving the intersection, not entering it.

			var is_red: bool = false
			var time_in_state: float = 0.0
			if signal_controller != null and signal_controller.has_method(&"get_signal_state"):
				var sig: Dictionary = signal_controller.call(&"get_signal_state", node.node_id, eid)
				var sig_state: int = int(sig.get("state", 0))
				# 2 = RED, 3 = ALL_RED in IntersectionController.SignalState
				is_red = (sig_state == 2 or sig_state == 3)
				time_in_state = float(sig.get("time_in_state", 0.0))
			if not is_red:
				return no_hit

			var right_turn_intent: bool = steer_input < -0.22
			return {
				"crossed": true,
				"node_id": node.node_id,
				"edge_id": eid,
				"within_yellow_grace": time_in_state <= 0.4,
				"is_right_on_red": right_turn_intent,
				"time_in_state": time_in_state,
			}
	return no_hit


## Build an arc-length resampled cubic Bezier turn curve (8-12 points) between an
## incoming lane exit and an outgoing lane entry (Gate 3C).
static func build_turn_polyline(
	start_pos: Vector3,
	start_dir: Vector3,
	end_pos: Vector3,
	end_dir: Vector3,
	sample_count: int = 10
) -> PackedVector3Array:
	var dist: float = start_pos.distance_to(end_pos)
	var handle_len: float = clampf(dist * 0.42, 1.5, 18.0)
	var p0: Vector3 = start_pos
	var p1: Vector3 = start_pos + start_dir.normalized() * handle_len
	var p2: Vector3 = end_pos - end_dir.normalized() * handle_len
	var p3: Vector3 = end_pos

	var dense_steps: int = 32
	var dense_pts: PackedVector3Array = PackedVector3Array()
	var cum_lens: PackedFloat32Array = PackedFloat32Array()
	dense_pts.resize(dense_steps + 1)
	cum_lens.resize(dense_steps + 1)
	var total_len: float = 0.0
	for i: int in range(dense_steps + 1):
		var t: float = float(i) / float(dense_steps)
		var pt: Vector3 = _eval_cubic_bezier(p0, p1, p2, p3, t)
		dense_pts[i] = pt
		if i > 0:
			total_len += dense_pts[i - 1].distance_to(pt)
		cum_lens[i] = total_len

	var out_count: int = clampi(sample_count, 6, 16)
	var resampled: PackedVector3Array = PackedVector3Array()
	resampled.resize(out_count)
	resampled[0] = p0
	resampled[out_count - 1] = p3
	if total_len < 0.001:
		for i: int in range(1, out_count - 1):
			resampled[i] = p0.lerp(p3, float(i) / float(out_count - 1))
		return resampled

	var cursor: int = 0
	for i: int in range(1, out_count - 1):
		var target_len: float = (float(i) / float(out_count - 1)) * total_len
		while cursor < dense_steps - 1 and cum_lens[cursor + 1] < target_len:
			cursor += 1
		var seg_span: float = maxf(0.0001, cum_lens[cursor + 1] - cum_lens[cursor])
		var local_t: float = clampf((target_len - cum_lens[cursor]) / seg_span, 0.0, 1.0)
		resampled[i] = dense_pts[cursor].lerp(dense_pts[cursor + 1], local_t)
	return resampled


## Graph connectivity report for tests/road_graph_audit.gd (Gate 2A).
func compute_connectivity_stats() -> Dictionary:
	var visited: Dictionary = {}
	var components: Array[int] = []
	var dead_ends: Array[StringName] = []
	var diagonal_nodes: Array[StringName] = []
	var sloped_nodes: Array[StringName] = []

	for nid_var: Variant in nodes.keys():
		var nid: StringName = StringName(nid_var)
		var node: RoadNode = nodes[nid] as RoadNode
		if node.connected_edge_ids.size() <= 1:
			dead_ends.append(nid)
		if node.is_diagonal:
			diagonal_nodes.append(nid)
		if node.max_grade_pct > 4.0:
			sloped_nodes.append(nid)
		if visited.has(nid):
			continue
		var queue: Array[StringName] = [nid]
		visited[nid] = true
		var count: int = 0
		while not queue.is_empty():
			var cur_id: StringName = StringName(queue.pop_front())
			count += 1
			var cur_node: RoadNode = nodes[cur_id] as RoadNode
			for eid_str: String in cur_node.connected_edge_ids:
				var e: RoadEdge = edges.get(StringName(eid_str), null) as RoadEdge
				if e == null:
					continue
				var nxt: StringName = e.end_node_id if e.start_node_id == cur_id else e.start_node_id
				if not visited.has(nxt):
					visited[nxt] = true
					queue.append(nxt)
		components.append(count)

	return {
		"node_count": nodes.size(),
		"edge_count": edges.size(),
		"component_count": components.size(),
		"component_sizes": components,
		"dead_end_ids": dead_ends,
		"diagonal_node_ids": diagonal_nodes,
		"sloped_node_ids": sloped_nodes,
	}


# ------------------------------------------------------------------------------
# Internal Graph Construction Helpers
# ------------------------------------------------------------------------------

## Node ids in the largest connected part of the network (empty when there are no nodes).
func main_component_node_ids() -> Dictionary:
	var visited: Dictionary = {}
	var best: Dictionary = {}
	for nid_var: Variant in nodes.keys():
		var start: StringName = StringName(nid_var)
		if visited.has(start):
			continue
		var comp: Dictionary = {start: true}
		visited[start] = true
		var queue: Array[StringName] = [start]
		while not queue.is_empty():
			var cur: StringName = StringName(queue.pop_back())
			var cur_node: RoadNode = nodes[cur] as RoadNode
			for eid_str: String in cur_node.connected_edge_ids:
				var e: RoadEdge = edges.get(StringName(eid_str), null) as RoadEdge
				if e == null:
					continue
				var nxt: StringName = e.end_node_id if e.start_node_id == cur else e.start_node_id
				if not visited.has(nxt):
					visited[nxt] = true
					comp[nxt] = true
					queue.append(nxt)
		if comp.size() > best.size():
			best = comp
	return best


func _get_or_create_node(pos: Vector3) -> RoadNode:
	for node_var: Variant in nodes.values():
		var n: RoadNode = node_var as RoadNode
		if absf(n.position.y - pos.y) > VERTICAL_TOLERANCE_M:
			continue
		var dx: float = n.position.x - pos.x
		var dz: float = n.position.z - pos.z
		if (dx * dx + dz * dz) <= JUNCTION_SNAP_TOLERANCE_M * JUNCTION_SNAP_TOLERANCE_M:
			return n
	var node: RoadNode = RoadNode.new()
	node.node_id = StringName("node_%04d" % _next_node_idx)
	_next_node_idx += 1
	node.position = pos
	nodes[node.node_id] = node
	return node


func _attach_edge_to_node(node: RoadNode, edge_id: StringName) -> void:
	var s: String = String(edge_id)
	if not node.connected_edge_ids.has(s):
		node.connected_edge_ids.append(s)


func _create_edge(
	source_road_id: StringName,
	start_node: RoadNode,
	end_node: RoadNode,
	pts: PackedVector3Array,
	total_width: float,
	speed_limit_kph: float,
	one_way: bool
) -> RoadEdge:
	var edge: RoadEdge = RoadEdge.new()
	edge.edge_id = StringName("%s_e%04d" % [String(source_road_id), _next_edge_idx])
	_next_edge_idx += 1
	edge.source_road_id = source_road_id
	edge.start_node_id = start_node.node_id
	edge.end_node_id = end_node.node_id
	edge.centerline = pts
	edge.length_m = _polyline_length(pts)
	edge.total_width = maxf(6.0, total_width)
	edge.one_way = one_way
	edge.speed_limit_kph = speed_limit_kph if speed_limit_kph > 5.0 else DEFAULT_SPEED_LIMIT_KPH

	var lanes_per_dir: int = 2 if edge.total_width >= 14.0 else 1
	var total_lanes: int = lanes_per_dir if one_way else (lanes_per_dir * 2)
	edge.lane_width = edge.total_width / float(total_lanes)

	if one_way:
		for l_i: int in range(lanes_per_dir):
			var off: float = -edge.total_width * 0.5 + edge.lane_width * (float(l_i) + 0.5)
			edge.fwd_lanes.append(_offset_polyline(pts, off, false))
	else:
		for l_i: int in range(lanes_per_dir):
			var off: float = edge.lane_width * (float(l_i) + 0.5)
			edge.fwd_lanes.append(_offset_polyline(pts, off, false))
			edge.rev_lanes.append(_offset_polyline(pts, -off, true))

	var sw_off: float = edge.total_width * 0.5 + SIDEWALK_MARGIN_M
	edge.right_sidewalk = _offset_polyline(pts, sw_off, false)
	edge.left_sidewalk = _offset_polyline(pts, -sw_off, false)

	var mn: Vector3 = pts[0]
	var mx: Vector3 = pts[0]
	for p: Vector3 in pts:
		mn = mn.min(p)
		mx = mx.max(p)
	var pad: float = edge.total_width * 0.5 + SIDEWALK_MARGIN_M + 2.0
	edge.aabb_min = mn - Vector3(pad, VERTICAL_TOLERANCE_M, pad)
	edge.aabb_max = mx + Vector3(pad, VERTICAL_TOLERANCE_M, pad)
	return edge


func _finalize_node(node: RoadNode) -> void:
	var deg: int = node.connected_edge_ids.size()
	if deg >= 4:
		node.control_type = ControlType.TRAFFIC_LIGHT
	elif deg == 3:
		node.control_type = ControlType.STOP_ALL
	else:
		node.control_type = ControlType.NONE

	var branch_data: Array[Dictionary] = []
	var max_half_w: float = 4.0
	var max_grade: float = 0.0

	for eid_str: String in node.connected_edge_ids:
		var eid: StringName = StringName(eid_str)
		var edge: RoadEdge = edges.get(eid, null) as RoadEdge
		if edge == null or edge.centerline.size() < 2:
			continue
		var at_start: bool = (edge.start_node_id == node.node_id)
		var p_node: Vector3 = edge.centerline[0] if at_start else edge.centerline[edge.centerline.size() - 1]
		var p_adj: Vector3 = edge.centerline[1] if at_start else edge.centerline[edge.centerline.size() - 2]
		var out_vec: Vector3 = p_adj - p_node
		var horiz_len: float = Vector2(out_vec.x, out_vec.z).length()
		if horiz_len > 0.01:
			max_grade = maxf(max_grade, absf(out_vec.y) / horiz_len * 100.0)
		var out_dir: Vector3 = Vector3(out_vec.x, 0.0, out_vec.z).normalized()
		var in_dir: Vector3 = -out_dir
		node.incoming_dirs[eid] = in_dir
		max_half_w = maxf(max_half_w, edge.total_width * 0.5)
		branch_data.append({
			"edge_id": eid,
			"edge": edge,
			"out_dir": out_dir,
			"angle": atan2(out_dir.z, out_dir.x),
			"half_w": edge.total_width * 0.5,
		})

	node.max_grade_pct = max_grade
	node.radius = max_half_w + 2.5

	branch_data.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["angle"]) < float(b["angle"])
	)

	# Angle-aware stop-line setbacks and diagonal detection.
	var n_branches: int = branch_data.size()
	for i: int in range(n_branches):
		var cur: Dictionary = branch_data[i]
		var eid: StringName = cur["edge_id"] as StringName
		var half_w: float = float(cur["half_w"])
		var setback: float = max_half_w + 1.5
		if n_branches >= 2:
			var prev_b: Dictionary = branch_data[(i - 1 + n_branches) % n_branches]
			var next_b: Dictionary = branch_data[(i + 1) % n_branches]
			for adj: Dictionary in [prev_b, next_b]:
				var d_ang: float = absf(wrapf(float(adj["angle"]) - float(cur["angle"]), -PI, PI))
				if d_ang < deg_to_rad(22.0):
					continue
				if n_branches >= 3 and (d_ang < deg_to_rad(80.0) or (d_ang > deg_to_rad(100.0) and d_ang < deg_to_rad(165.0))):
					node.is_diagonal = true
				var sin_a: float = maxf(0.35, absf(sin(d_ang)))
				var cos_a: float = cos(d_ang)
				var adj_hw: float = float(adj["half_w"])
				var req: float = (adj_hw + half_w * maxf(0.0, cos_a)) / sin_a + 1.2
				setback = maxf(setback, clampf(req, half_w + 1.0, max_half_w + 5.5))
		node.stop_line_offsets[eid] = setback
		node.radius = maxf(node.radius, setback)

		# Build stop-line segment & crosswalk segment perpendicular to branch.
		var out_dir: Vector3 = cur["out_dir"] as Vector3
		var right_v: Vector3 = (-out_dir).cross(Vector3.UP).normalized()
		var center_stop: Vector3 = node.position + out_dir * setback
		var edge_obj: RoadEdge = cur["edge"] as RoadEdge
		var sl_left: Vector3 = center_stop if not edge_obj.one_way else (center_stop - right_v * half_w)
		var sl_right: Vector3 = center_stop + right_v * half_w
		node.stop_line_segments[eid] = [sl_left, sl_right]

		if n_branches >= 3:
			var cw_center: Vector3 = node.position + out_dir * maxf(1.5, setback - 1.2)
			var cw_half: float = half_w + SIDEWALK_MARGIN_M
			node.crosswalk_segments.append({
				"a": cw_center - right_v * cw_half,
				"b": cw_center + right_v * cw_half,
				"edge_id": eid,
			})

	# Cluster incoming branches into non-conflicting phase_groups by opposite approach angles.
	var used: Array[bool] = []
	used.resize(n_branches)
	used.fill(false)
	for i: int in range(n_branches):
		if used[i]:
			continue
		used[i] = true
		var group: PackedStringArray = PackedStringArray([String(branch_data[i]["edge_id"])])
		var best_partner: int = -1
		var best_err: float = OPPOSITE_ANGLE_TOLERANCE_RAD
		for j: int in range(i + 1, n_branches):
			if used[j]:
				continue
			var diff: float = absf(wrapf(float(branch_data[j]["angle"]) - float(branch_data[i]["angle"]), -PI, PI))
			var err: float = absf(diff - PI)
			if err < best_err:
				best_err = err
				best_partner = j
		if best_partner >= 0:
			used[best_partner] = true
			group.append(String(branch_data[best_partner]["edge_id"]))
		node.phase_groups.append(group)


func _find_interior_crossings(
	pts_a: PackedVector3Array,
	pts_b: PackedVector3Array,
	splits_a: Dictionary,
	splits_b: Dictionary
) -> void:
	if pts_a.size() < 2 or pts_b.size() < 2:
		return
	var min_a: Vector3 = pts_a[0]
	var max_a: Vector3 = pts_a[0]
	for p: Vector3 in pts_a:
		min_a = min_a.min(p)
		max_a = max_a.max(p)
	var min_b: Vector3 = pts_b[0]
	var max_b: Vector3 = pts_b[0]
	for p: Vector3 in pts_b:
		min_b = min_b.min(p)
		max_b = max_b.max(p)
	if max_a.x < min_b.x or max_b.x < min_a.x or max_a.z < min_b.z or max_b.z < min_a.z:
		return
	if max_a.y + VERTICAL_TOLERANCE_M < min_b.y or max_b.y + VERTICAL_TOLERANCE_M < min_a.y:
		return

	for ia: int in range(pts_a.size() - 1):
		var a0: Vector3 = pts_a[ia]
		var a1: Vector3 = pts_a[ia + 1]
		var lo_x: float = minf(a0.x, a1.x) - 1.0
		var hi_x: float = maxf(a0.x, a1.x) + 1.0
		var lo_z: float = minf(a0.z, a1.z) - 1.0
		var hi_z: float = maxf(a0.z, a1.z) + 1.0
		if hi_x < min_b.x or lo_x > max_b.x or hi_z < min_b.z or lo_z > max_b.z:
			continue
		for ib: int in range(pts_b.size() - 1):
			var b0: Vector3 = pts_b[ib]
			var b1: Vector3 = pts_b[ib + 1]
			if maxf(b0.x, b1.x) < lo_x or minf(b0.x, b1.x) > hi_x or maxf(b0.z, b1.z) < lo_z or minf(b0.z, b1.z) > hi_z:
				continue
			var hit: Dictionary = _segment_intersection_2d_params(
				Vector2(a0.x, a0.z), Vector2(a1.x, a1.z),
				Vector2(b0.x, b0.z), Vector2(b1.x, b1.z)
			)
			if hit.is_empty():
				continue
			var ta: float = float(hit["ta"])
			var tb: float = float(hit["tb"])
			var ya: float = lerpf(a0.y, a1.y, ta)
			var yb: float = lerpf(b0.y, b1.y, tb)
			if absf(ya - yb) > VERTICAL_TOLERANCE_M:
				continue # Bridge/overpass clearance — do NOT split.
			var snap_a: int = ia if ta < 0.5 else ia + 1
			var snap_b: int = ib if tb < 0.5 else ib + 1
			# Both roads meet at the real crossing point. Snapping each road to its own
			# nearest vertex could leave the two nodes more than the merge tolerance
			# apart, which split the network into islands.
			var cross: Vector3 = a0.lerp(a1, ta)
			cross.y = (ya + yb) * 0.5
			if not splits_a.has(snap_a):
				splits_a[snap_a] = cross
			if not splits_b.has(snap_b):
				splits_b[snap_b] = cross


func _index_edge(edge: RoadEdge) -> void:
	edge.chunk_bounds.clear()
	var pts := edge.centerline
	for first in range(0, pts.size() - 1, SEGMENTS_PER_CHUNK):
		var bounds := Rect2(Vector2(pts[first].x, pts[first].z), Vector2.ZERO)
		for j in range(first + 1, mini(first + SEGMENTS_PER_CHUNK + 1, pts.size())):
			bounds = bounds.expand(Vector2(pts[j].x, pts[j].z))
		edge.chunk_bounds.append(bounds)
	var cmin: Vector2i = _cell_key(edge.aabb_min)
	var cmax: Vector2i = _cell_key(edge.aabb_max)
	for cx: int in range(cmin.x, cmax.x + 1):
		for cz: int in range(cmin.y, cmax.y + 1):
			var key: Vector2i = Vector2i(cx, cz)
			if not _edge_grid.has(key):
				_edge_grid[key] = []
			(_edge_grid[key] as Array).append(edge.edge_id)


func _index_node(node: RoadNode) -> void:
	var pad: Vector3 = Vector3(node.radius + 4.0, 0.0, node.radius + 4.0)
	var cmin: Vector2i = _cell_key(node.position - pad)
	var cmax: Vector2i = _cell_key(node.position + pad)
	for cx: int in range(cmin.x, cmax.x + 1):
		for cz: int in range(cmin.y, cmax.y + 1):
			var key: Vector2i = Vector2i(cx, cz)
			if not _node_grid.has(key):
				_node_grid[key] = []
			(_node_grid[key] as Array).append(node.node_id)


func _gather_candidate_edges(pos: Vector3, radius_m: float) -> Dictionary:
	var pad: Vector3 = Vector3(radius_m, 0.0, radius_m)
	var cmin: Vector2i = _cell_key(pos - pad)
	var cmax: Vector2i = _cell_key(pos + pad)
	var out: Dictionary = {}
	for cx: int in range(cmin.x, cmax.x + 1):
		for cz: int in range(cmin.y, cmax.y + 1):
			var arr: Variant = _edge_grid.get(Vector2i(cx, cz), null)
			if arr is Array:
				for eid: Variant in (arr as Array):
					out[eid] = true
	return out


func _gather_candidate_nodes(pos: Vector3, radius_m: float) -> Dictionary:
	var pad: Vector3 = Vector3(radius_m, 0.0, radius_m)
	var cmin: Vector2i = _cell_key(pos - pad)
	var cmax: Vector2i = _cell_key(pos + pad)
	var out: Dictionary = {}
	for cx: int in range(cmin.x, cmax.x + 1):
		for cz: int in range(cmin.y, cmax.y + 1):
			var arr: Variant = _node_grid.get(Vector2i(cx, cz), null)
			if arr is Array:
				for nid: Variant in (arr as Array):
					out[nid] = true
	return out


static func _cell_key(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL_SIZE_M), floori(pos.z / CELL_SIZE_M))


static func _polyline_length(pts: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	return total


static func _offset_polyline(pts: PackedVector3Array, right_offset: float, reverse_order: bool) -> PackedVector3Array:
	var n: int = pts.size()
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(n)
	for i: int in range(n):
		var prev_p: Vector3 = pts[maxi(0, i - 1)]
		var next_p: Vector3 = pts[mini(n - 1, i + 1)]
		var tangent: Vector3 = next_p - prev_p
		tangent.y = 0.0
		var right_v: Vector3 = Vector3.RIGHT
		if tangent.length_squared() > 0.0001:
			right_v = tangent.normalized().cross(Vector3.UP).normalized()
		var dest_i: int = (n - 1 - i) if reverse_order else i
		out[dest_i] = pts[i] + right_v * right_offset
	return out


static func _closest_point_on_segment_xz(p: Vector3, a: Vector3, b: Vector3) -> Dictionary:
	var abx: float = b.x - a.x
	var abz: float = b.z - a.z
	var len_sq: float = abx * abx + abz * abz
	var t: float = 0.0
	if len_sq > 0.00001:
		t = clampf(((p.x - a.x) * abx + (p.z - a.z) * abz) / len_sq, 0.0, 1.0)
	var cp: Vector3 = a.lerp(b, t)
	var dx: float = p.x - cp.x
	var dz: float = p.z - cp.z
	return {"point": cp, "dist_xz": sqrt(dx * dx + dz * dz), "t": t}


static func _segment_intersection_2d_params(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> Dictionary:
	var r: Vector2 = a1 - a0
	var s: Vector2 = b1 - b0
	var denom: float = r.x * s.y - r.y * s.x
	if absf(denom) < 0.0001:
		return {}
	var qp: Vector2 = b0 - a0
	var ta: float = (qp.x * s.y - qp.y * s.x) / denom
	var tb: float = (qp.x * r.y - qp.y * r.x) / denom
	if ta >= 0.0 and ta <= 1.0 and tb >= 0.0 and tb <= 1.0:
		return {"ta": ta, "tb": tb}
	return {}


static func _segments_intersect_2d(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> bool:
	return not _segment_intersection_2d_params(a0, a1, b0, b1).is_empty()


static func _eval_cubic_bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var u: float = 1.0 - t
	var tt: float = t * t
	var uu: float = u * u
	return (uu * u) * p0 + (3.0 * uu * t) * p1 + (3.0 * u * tt) * p2 + (tt * t) * p3
