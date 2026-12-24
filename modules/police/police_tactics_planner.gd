class_name PoliceTacticsPlanner
extends RefCounted
## Lead cruiser selection, tactical role assignment (CHASER / FLANKER / BLOCKER),
## and RoadGraph intersection intercept planning extracted from PoliceModule.


## Only the cruiser nearest the player runs real OmniLights and the siren; the rest
## flash their emissive light bars only. Keeps light count and audio voices low.
static func pick_lead_cruiser(mod: PoliceModule, focus_pos: Vector3) -> void:
	var lead: PoliceCruiserAgent = null
	var best_d2 := INF
	for c in mod._cruisers:
		if is_instance_valid(c) and c._ai_lod == 0:
			var d2 := c.global_position.distance_squared_to(focus_pos)
			if d2 < best_d2:
				best_d2 = d2
				lead = c
	var fwd: Vector3 = mod._travel_forward()
	var intercepts: Dictionary = plan_roadgraph_intercepts(focus_pos, fwd) if mod._cruisers.size() > 1 else {}
	var non_lead_idx: int = 0
	for c in mod._cruisers:
		if not is_instance_valid(c):
			continue
		var is_l: bool = (c == lead)
		c.set_lead(is_l)
		if is_l:
			c.set_tactical_order(PoliceCruiserAgent.TacticalRole.CHASER, focus_pos)
			if mod.has_los and c.global_position.distance_squared_to(focus_pos) < 20.0 * 20.0:
				mod._emit_callout("close_taunt", {"speaker_node": c}, 12.0)
		else:
			non_lead_idx += 1
			if non_lead_idx == 1:
				var intercept_pt: Vector3 = intercepts["flanker"] as Vector3 if intercepts.has("flanker") else mod._snap_to_road(focus_pos + fwd * 72.0)
				c.set_tactical_order(PoliceCruiserAgent.TacticalRole.FLANKER, intercept_pt)
				if mod.has_los:
					mod._emit_callout("flanker_cutoff", {"speaker_node": c}, 14.0)
			else:
				var block_pt: Vector3 = intercepts["blocker"] as Vector3 if intercepts.has("blocker") else mod._snap_to_road(focus_pos + fwd * 105.0)
				c.set_tactical_order(PoliceCruiserAgent.TacticalRole.BLOCKER, block_pt)
				if mod.has_los and mod.wanted_stars >= 3:
					mod._emit_callout("roadblock_set", {"speaker_node": c}, 15.0)


## Queries RoadGraph for the next actual intersection ahead of the player:
## routes BLOCKER to seal the forward exit edge and FLANKER onto the best perpendicular cross-street.
static func plan_roadgraph_intercepts(focus_pos: Vector3, fwd: Vector3) -> Dictionary:
	# Empty result: the caller falls back to points straight ahead on the road.
	var rg: RoadGraph = WorldRegistry.road_graph as RoadGraph
	if rg == null or fwd.length_squared() < 0.01:
		return {}
	var hit: Dictionary = rg.find_nearest_edge(focus_pos, 40.0)
	if hit.is_empty():
		return {}
	var edge: RoadGraph.RoadEdge = hit.get("edge", null) as RoadGraph.RoadEdge
	var edge_dir: Vector3 = hit.get("dir", fwd) as Vector3
	if edge == null:
		return {}
	var ahead_node_id: StringName = edge.end_node_id if fwd.dot(edge_dir) >= 0.0 else edge.start_node_id
	var node: RoadGraph.RoadNode = rg.nodes.get(ahead_node_id, null) as RoadGraph.RoadNode
	# A dead end or a bend (2 edges) is not a junction to cut off.
	if node == null or node.connected_edge_ids.size() <= 2:
		return {}

	var best_block_pt: Vector3 = node.position
	var best_block_dot: float = -2.0
	var best_flank_pt: Vector3 = Vector3.ZERO
	var has_flank: bool = false
	var best_flank_perp: float = 2.0

	for eid_str: String in node.connected_edge_ids:
		var eid: StringName = StringName(eid_str)
		if eid == edge.edge_id:
			continue
		var oe: RoadGraph.RoadEdge = rg.edges.get(eid, null) as RoadGraph.RoadEdge
		if oe == null or oe.centerline.size() < 2:
			continue
		var pt: Vector3 = point_along_edge_from_node(oe, ahead_node_id, 34.0)
		var out_v: Vector3 = pt - node.position
		out_v.y = 0.0
		if out_v.length_squared() < 0.1:
			continue
		var out_dir: Vector3 = out_v.normalized()
		var d: float = out_dir.dot(fwd)
		if d > 0.45 and d > best_block_dot:
			best_block_dot = d
			best_block_pt = pt
		var perp_err: float = absf(d)
		if perp_err < best_flank_perp and perp_err < 0.6:
			best_flank_perp = perp_err
			best_flank_pt = pt
			has_flank = true

	var plan: Dictionary = {"blocker": best_block_pt if best_block_dot > 0.45 else node.position}
	if has_flank:
		plan["flanker"] = best_flank_pt
	return plan


static func point_along_edge_from_node(edge: RoadGraph.RoadEdge, node_id: StringName, dist_m: float) -> Vector3:
	var pts: PackedVector3Array = edge.centerline
	var n: int = pts.size()
	if n == 0:
		return Vector3.ZERO
	if n == 1:
		return pts[0]
	var from_start: bool = (edge.start_node_id == node_id)
	var accum: float = 0.0
	if from_start:
		for i: int in range(n - 1):
			var seg: float = pts[i].distance_to(pts[i + 1])
			if accum + seg >= dist_m and seg > 0.001:
				return pts[i].lerp(pts[i + 1], (dist_m - accum) / seg)
			accum += seg
		return pts[n - 1]
	else:
		for i: int in range(n - 1, 0, -1):
			var seg: float = pts[i].distance_to(pts[i - 1])
			if accum + seg >= dist_m and seg > 0.001:
				return pts[i].lerp(pts[i - 1], (dist_m - accum) / seg)
			accum += seg
		return pts[0]
