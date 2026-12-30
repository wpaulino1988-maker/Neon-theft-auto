class_name VegetationPlacement
extends RefCounted
## Shared terrain, road and structure clearances for biome placement.

## The two flagged demo crossings, including rails and the first 12 m of approach.
static func intersects_demo_bridge_corridor(bounds: AABB) -> bool:
	for z: float in [0.0, 360.0]:
		var center_x := -290.0 + sin(z * 0.0042) * 32.0
		if bounds.position.x <= center_x + 147.0 and bounds.end.x >= center_x - 147.0 \
				and bounds.position.z <= z + 7.5 and bounds.end.z >= z - 7.5:
			return true
	return false


static func tree_prop_blocks_demo_bridge(asset: String, world_tf: Transform3D) -> bool:
	if not intersects_demo_bridge_corridor(AABB(world_tf.origin - Vector3(24, 0, 24), Vector3(48, 0, 48))):
		return false
	for part: Dictionary in WorldPropAssets.get_submeshes(asset):
		var mesh := part.get("mesh") as Mesh
		if mesh != null and intersects_demo_bridge_corridor(world_tf * (part["local_tf"] as Transform3D) * mesh.get_aabb()):
			return true
		var far_mesh := part.get("far_mesh") as Mesh
		if far_mesh != null and intersects_demo_bridge_corridor(world_tf * (part.get("far_local_tf", part["local_tf"]) as Transform3D) * far_mesh.get_aabb()):
			return true
	return false


static func scattered_tree_blocks_demo_bridge(spec: Dictionary, world_tf: Transform3D) -> bool:
	if not intersects_demo_bridge_corridor(AABB(world_tf.origin - Vector3(24, 0, 24), Vector3(48, 0, 48))):
		return false
	for band: String in ["near", "mid", "far"]:
		var path := str(spec.get(band, ""))
		if path.is_empty():
			continue
		var mesh := VegetationCatalog.load_mesh(path)
		if mesh != null and intersects_demo_bridge_corridor(world_tf * mesh.get_aabb()):
			return true
	return false


const HIGHLANDS_CENTER := Vector2(-520.0, -540.0)
const HIGHLANDS_RADIUS := 240.0
const HIGHLANDS_LOOKOUT_R := 42.0
const HIGHLANDS_HOUSE_XZ := Vector2(-448.0, -444.0)
const HIGHLANDS_HOUSE_R := 10.5
const HIGHLANDS_BARN_XZ := Vector2(-635.0, -585.0)
const HIGHLANDS_BARN_R := 13.5
const HIGHLANDS_SHED_XZ := Vector2(-645.0, -600.0)
const HIGHLANDS_SHED_R := 7.0
const HIGHLANDS_BRIDGE_XZ := Vector2(-620.0, -570.0)
const HIGHLANDS_BRIDGE_R := 9.5
const HIGHLANDS_GULLY_RAMP_XZ := Vector2(-604.0, -577.0)
const HIGHLANDS_GULLY_RAMP_R := 10.5
const HIGHLANDS_CABIN_XZ := Vector2(-432.0, -622.0)
const HIGHLANDS_CABIN_R := 10.0


static func _road_context(scatter: VegetationScatter, search_rect: Rect2) -> Dictionary:
	var tree_ref: SceneTree = scatter.get_tree()
	var wr: Node = tree_ref.root.get_node_or_null("WorldRegistry") if (tree_ref != null and tree_ref.root != null) else null
	var graph: RoadGraph = wr.get("road_graph") as RoadGraph if wr != null else null
	var near_edges: Array[RoadGraph.RoadEdge] = []
	var near_nodes: Array[RoadGraph.RoadNode] = []
	if graph != null:
		for edge_var: Variant in graph.edges.values():
			var edge := edge_var as RoadGraph.RoadEdge
			if edge == null:
				continue
			var er := Rect2(edge.aabb_min.x, edge.aabb_min.z, edge.aabb_max.x - edge.aabb_min.x, edge.aabb_max.z - edge.aabb_min.z).grow(edge.total_width * 0.5 + 1.0)
			if er.intersects(search_rect):
				near_edges.append(edge)
		for node_var: Variant in graph.nodes.values():
			var node := node_var as RoadGraph.RoadNode
			if node == null:
				continue
			if search_rect.has_point(Vector2(node.position.x, node.position.z)):
				near_nodes.append(node)
	return {
		"wr": wr,
		"graph": graph,
		"edges": near_edges,
		"nodes": near_nodes,
	}


static func _is_clear_of_highlands_structures(x: float, z: float, pad: float, discs: Array = Step10HiddenLocations.CLEARINGS) -> bool:
	var p := Vector2(x, z)
	var r0 := HIGHLANDS_LOOKOUT_R + pad
	if p.distance_squared_to(HIGHLANDS_CENTER) < r0 * r0:
		return false
	var r1 := HIGHLANDS_HOUSE_R + pad
	if p.distance_squared_to(HIGHLANDS_HOUSE_XZ) < r1 * r1:
		return false
	var r2 := HIGHLANDS_BARN_R + pad
	if p.distance_squared_to(HIGHLANDS_BARN_XZ) < r2 * r2:
		return false
	var r2b := HIGHLANDS_SHED_R + pad
	if p.distance_squared_to(HIGHLANDS_SHED_XZ) < r2b * r2b:
		return false
	var r2c := HIGHLANDS_BRIDGE_R + pad
	if p.distance_squared_to(HIGHLANDS_BRIDGE_XZ) < r2c * r2c:
		return false
	var r2d := HIGHLANDS_GULLY_RAMP_R + pad
	if p.distance_squared_to(HIGHLANDS_GULLY_RAMP_XZ) < r2d * r2d:
		return false
	var r3 := HIGHLANDS_CABIN_R + pad
	if p.distance_squared_to(HIGHLANDS_CABIN_XZ) < r3 * r3:
		return false
	if not is_clear_of_step10(x, z, pad, discs):
		return false
	return true


static func is_clear_of_step10(x: float, z: float, pad: float = 0.0, discs: Array = Step10HiddenLocations.CLEARINGS) -> bool:
	var p := Vector2(x, z)
	for cl: Dictionary in discs:
		var c := cl["pos"] as Vector2
		var r := float(cl["r"]) + pad
		if p.distance_squared_to(c) < r * r:
			return false
	return true


static func _is_clear_of_pois(wr: Node, x: float, z: float, margin: float, discs: Array) -> bool:
	if not is_clear_of_step10(x, z, 0.0, discs):
		return false
	if wr == null:
		return true
	var pois_var: Variant = wr.get("pois")
	if not (pois_var is Array):
		return true
	var m_sq := margin * margin
	for pv: Variant in pois_var as Array:
		if not (pv is Dictionary):
			continue
		var pos_var: Variant = (pv as Dictionary).get("pos", null)
		if pos_var is Vector3:
			var pos := pos_var as Vector3
			var dx := x - pos.x
			var dz := z - pos.z
			if dx * dx + dz * dz < m_sq:
				return false
	return true


static func _seat_tree_y(terrain: IslandTerrain3D, x: float, z: float, probe_r: float, min_floor: float, max_drop: float) -> float:
	var center_y := terrain.sample_mesh_height(x, z)
	var min_y := center_y
	var max_y := center_y
	for off: Vector2 in [
		Vector2(probe_r, 0.0),
		Vector2(-probe_r, 0.0),
		Vector2(0.0, probe_r),
		Vector2(0.0, -probe_r),
	]:
		var py := terrain.sample_mesh_height(x + off.x, z + off.y)
		if py < min_y:
			min_y = py
		if py > max_y:
			max_y = py
	if min_y < min_floor or (max_y - min_y) > max_drop:
		return NAN
	return min_y


static func _dist_to_footpaths_xz(chunk: DistrictChunk3D, wx: float, wz: float) -> float:
	var p := Vector2(wx, wz)
	var best := INF
	for fp: PackedVector3Array in chunk.footpaths:
		for i in range(fp.size() - 1):
			var a := Vector2(fp[i].x, fp[i].z)
			var b := Vector2(fp[i + 1].x, fp[i + 1].z)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < best:
				best = d
	return best


static func _dist_to_rect_edge_xz(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	if dx > 0.0 or dy > 0.0:
		return sqrt(dx * dx + dy * dy)
	return -minf(minf(p.x - r.position.x, r.end.x - p.x), minf(p.y - r.position.y, r.end.y - p.y))


static func _inside_any_rect_grown(p: Vector2, rects: Array[Rect2], grow_m: float) -> bool:
	for r: Rect2 in rects:
		if r.grow(grow_m).has_point(p):
			return true
	return false


static func _is_near_chunk_exclusion(chunk: DistrictChunk3D, wx: float, wz: float, scale_factor: float) -> bool:
	var excl_r := chunk.hero_exclusion_radius * scale_factor
	var excl_r_sq := excl_r * excl_r
	var ox := chunk.global_position.x
	var oz := chunk.global_position.z
	for ex: Vector3 in chunk._exclusions:
		var dx := wx - (ox + ex.x)
		var dz := wz - (oz + ex.z)
		if dx * dx + dz * dz < excl_r_sq:
			return true
	return false


static func _slope_ny(terrain: IslandTerrain3D, x: float, z: float) -> float:
	var hl := terrain.sample_mesh_height(x - 1.5, z)
	var hr := terrain.sample_mesh_height(x + 1.5, z)
	var hd := terrain.sample_mesh_height(x, z - 1.5)
	var hu := terrain.sample_mesh_height(x, z + 1.5)
	return Vector3(hl - hr, 3.0, hd - hu).normalized().y


static func _is_clear_of_roads(ctx: Dictionary, x: float, y: float, z: float, margin: float) -> bool:
	var wr: Node = ctx["wr"] as Node
	var graph: RoadGraph = ctx["graph"] as RoadGraph
	var near_edges: Array[RoadGraph.RoadEdge] = ctx["edges"]
	var near_nodes: Array[RoadGraph.RoadNode] = ctx["nodes"]
	if wr != null and bool(wr.call("is_point_on_road", Vector3(x, y, z), margin)):
		return false
	if graph != null:
		# Horizontal XZ clearance ignoring RoadGraph.VERTICAL_TOLERANCE_M so steep cuttings stay clear.
		for edge: RoadGraph.RoadEdge in near_edges:
			var req := edge.total_width * 0.5 + margin
			var req_sq := req * req
			var pts: PackedVector3Array = edge.centerline
			# The graph keeps a box round every few pieces: leave out those that lie too far off.
			var whole := edge.chunk_bounds.size() != ceili(float(pts.size() - 1) / RoadGraph.SEGMENTS_PER_CHUNK)
			for first in range(0, pts.size() - 1, RoadGraph.SEGMENTS_PER_CHUNK):
				if not whole:
					var box := edge.chunk_bounds[first / RoadGraph.SEGMENTS_PER_CHUNK].grow(req + 0.01) # 0.01 for rounding
					if x < box.position.x or x > box.end.x or z < box.position.y or z > box.end.y:
						continue
				for i in range(first, mini(first + RoadGraph.SEGMENTS_PER_CHUNK, pts.size() - 1)):
					var p0 := pts[i]
					var p1 := pts[i + 1]
					var abx := p1.x - p0.x
					var abz := p1.z - p0.z
					var len_sq := abx * abx + abz * abz
					var t := 0.0
					if len_sq > 0.00001:
						t = clampf(((x - p0.x) * abx + (z - p0.z) * abz) / len_sq, 0.0, 1.0)
					var cx := p0.x + abx * t
					var cz := p0.z + abz * t
					var dx := x - cx
					var dz := z - cz
					if dx * dx + dz * dz < req_sq:
						return false
		for node: RoadGraph.RoadNode in near_nodes:
			var nreq := node.radius + margin
			var dx := x - node.position.x
			var dz := z - node.position.z
			if dx * dx + dz * dz < nreq * nreq:
				return false
	elif wr != null:
		var lanes: Array = wr.get("road_lanes") as Array
		for lane_var: Variant in lanes:
			var lane := lane_var as Dictionary
			var pts_var: Variant = lane.get("points", null)
			if not (pts_var is PackedVector3Array):
				continue
			var pts := pts_var as PackedVector3Array
			var req := float(lane.get("width", 7.0)) * 0.5 + margin
			var req_sq := req * req
			for i in range(pts.size() - 1):
				var p0 := pts[i]
				var p1 := pts[i + 1]
				var abx := p1.x - p0.x
				var abz := p1.z - p0.z
				var len_sq := abx * abx + abz * abz
				var t := 0.0
				if len_sq > 0.00001:
					t = clampf(((x - p0.x) * abx + (z - p0.z) * abz) / len_sq, 0.0, 1.0)
				var cx := p0.x + abx * t
				var cz := p0.z + abz * t
				var dx := x - cx
				var dz := z - cz
				if dx * dx + dz * dz < req_sq:
					return false
	return true
