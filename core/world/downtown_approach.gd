class_name DowntownApproach
extends RefCounted
## Plan after the road carve. Attach once alongside the matching steel walk.
## All layout inputs after entry are WORLD points, including the junction rings.
const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const HALF := DowntownWalk.HALF
const NORTH := Vector3.FORWARD
const EAST := Vector3.RIGHT
const WEST := Vector3.LEFT
const UP := Vector3.UP
const STRIDE := 1.60
const BANDS := [0.0, 0.07, 0.50, 0.93, 1.0]

var _kit := DowntownWalk.new()
var _terrain: IslandTerrain3D
var _origin: Vector3
var segments: Array[PackedVector3Array] = []
var bounds_xz: Rect2
var _owner_id: int
var _graph_id: int
var _lower := PackedVector3Array()
var _attached := false


## No scene nodes or registry entries until the whole plan is accepted.
static func plan(chunk: DistrictChunk3D, lower: PackedVector3Array) -> DowntownApproach:
	if not is_instance_valid(chunk) or not chunk.is_inside_tree() or chunk.district_id != "downtown" or lower.size() != 8:
		return null
	var graph := WorldRegistry.road_graph as RoadGraph
	var pads := chunk.get_node_or_null("../../_ArterialRoads/RoadJunctions") as RoadJunctionBuilder
	var kit := DowntownApproach.new()
	kit._terrain = WorldRegistry.terrain_node as IslandTerrain3D
	if graph == null or pads == null or not is_instance_valid(kit._terrain) or not kit._terrain._road_carving_active:
		return null
	kit._origin = chunk.global_position
	kit._owner_id = chunk.get_instance_id()
	kit._graph_id = graph.get_instance_id()
	kit._lower = lower.duplicate()
	if not chunk.global_basis.is_equal_approx(Basis.IDENTITY):
		return null
	for id: Variant in graph.edges:
		var street := graph.edges[id] as RoadGraph.RoadEdge
		if not _named(street, "downtown_st_n90"):
			continue
		var a := graph.nodes.get(street.start_node_id) as RoadGraph.RoadNode
		var b := graph.nodes.get(street.end_node_id) as RoadGraph.RoadNode
		if a == null or b == null:
			continue
		var tee := a if a.position.x < b.position.x else b
		var ave := b if tee == a else a
		var stop := _arm(graph, tee, "central_west_stops_link", NORTH)
		var north := _arm(graph, ave, "downtown_ave_w90", NORTH)
		if stop.is_empty() or north.is_empty():
			continue
		var e1 := _arm(graph, tee, "downtown_st_n90", EAST)
		var e0 := _arm(graph, ave, "downtown_st_n90", WEST)
		if e1.is_empty() or e0.is_empty() or e1.edge_id != street.edge_id or e0.edge_id != street.edge_id:
			return null
		var t_ring: Array = pads.pad_rings.get(tee.node_id, [])
		var a_ring: Array = pads.pad_rings.get(ave.node_id, [])
		var road := PackedVector3Array([
			_lip(t_ring, stop, EAST), _lip(t_ring, e1, NORTH),
			_lip(a_ring, e0, NORTH), _lip(a_ring, north, WEST),
		])
		if not kit._frontage(street, road, _kerb(stop, EAST), _kerb(e0, NORTH)):
			return null
		var south := _arm(graph, tee, "central_west_stops_link", Vector3.BACK)
		if south.is_empty() or not kit._park(_lip(t_ring, stop, WEST), _lip(t_ring, south, WEST),
				_kerb(stop, WEST), chunk.to_global(lower[1]), chunk.to_global(lower[2])):
			return null
		if kit.segments.size() != 4 or kit._kit._ground.faces.is_empty():
			return null
		kit.bounds_xz = kit.bounds_xz.grow(0.85)
		return kit
	return null


static func _named(edge: RoadGraph.RoadEdge, road: String) -> bool:
	if edge == null:
		return false
	var id := String(edge.source_road_id)
	return id == road or id.begins_with(road + "_")


static func _arm(graph: RoadGraph, node: RoadGraph.RoadNode, road: String, out: Vector3) -> Dictionary:
	if node.control_type not in [RoadGraph.ControlType.STOP_ALL, RoadGraph.ControlType.TRAFFIC_LIGHT]:
		return {}
	for cw: Dictionary in node.crosswalk_segments:
		var edge := graph.edges.get(cw.edge_id) as RoadGraph.RoadEdge
		var inward: Vector3 = node.incoming_dirs.get(cw.edge_id, Vector3.ZERO)
		if _named(edge, road) and inward.dot(out) < -0.995:
			return cw
	return {}


static func _kerb(cw: Dictionary, side: Vector3) -> Vector3:
	var a: Vector3 = cw.a
	var b: Vector3 = cw.b
	return a if a.dot(side) > b.dot(side) else b


static func _lip(ring: Array, cw: Dictionary, side: Vector3) -> Vector3:
	var best := Vector3.INF
	for v: Dictionary in ring:
		var pt: Vector3 = v.pos
		if v.eid == cw.edge_id and (not best.is_finite() or pt.dot(side) > best.dot(side)):
			best = pt
	return best


## The inner edge follows the N90 ribbon between both asphalt diagonals.
## Use the west-arm north kerb of W90, never the avenue centreline.
func _frontage(street: RoadGraph.RoadEdge, road: PackedVector3Array, start: Vector3, end: Vector3) -> bool:
	for i in road.size():
		if not road[i].is_finite() or (i > 0 and road[i].x <= road[i-1].x):
			return false
	if street.centerline.size() < 2:
		return false
	# The baked west junction is 74 mm north of the grid at this crossing.
	# Bound every sample against the authored axis, including both ends.
	for pt in street.centerline:
		if not pt.is_finite() or absf(pt.z - BaseIslandWorld.WEST_N90_JOIN.y) > 0.10:
			return false
	bounds_xz = Rect2(Vector2(start.x, start.z), Vector2.ZERO)
	var prev := PackedVector3Array()
	for part in 3:
		var a := road[part]
		var b := road[part+1]
		var n := ceili(a.distance_to(b) / STRIDE)
		for j in range(0 if part == 0 else 1, n+1):
			var lip := a.lerp(b, float(j)/n)
			if part == 1:
				lip.y = RoadJunctionBuilder._nearest_centerline_y(street.centerline, lip)
			var outer := minf(road[1].z-2.0*HALF, lip.z-HALF)
			outer = minf(outer, start.z-HALF + maxf(0.0, lip.x-start.x-HALF)*0.65)
			var top := lip + NORTH * (lip.z-outer)
			var run := minf(lip.x-road[0].x, road[3].x-lip.x)
			top.y += 0.065 * clampf(run / 1.5, 0.0, 1.0)
			var row := _row(top, lip)
			if not _lay(prev, row, false):
				return false
			prev = row
	# A theoretical graph kerb may lie IN the diagonal pad. Keep the turn
	# in the clear frontage past the real eastern corner of that pad.
	var turn := Vector3(road[1].x+HALF, road[1].y+0.03, road[1].z-HALF)
	start.y = road[0].y+0.03
	end.y = road[2].y+0.03
	_link(start, turn)
	_link(turn, end)
	return true


## Stop on the outer east side of the first straight bypass. Its top already
## spans the remaining half-width. Never lay a second slab over the mitre.
func _park(a: Vector3, b: Vector3, curb: Vector3, corner: Vector3, next: Vector3) -> bool:
	if not a.is_finite() or not b.is_finite() or b.z-a.z < 2.0*HALF or absf(next.x-corner.x) > 0.01:
		return false
	var z := clampf(curb.z, a.z+HALF, b.z-HALF)
	var join := Vector3(corner.x, corner.y, maxf(z, Waterfront.TERRACE.position.y+20.0))
	if join.z > next.z-4.0 or join.z < corner.z+4.0 or absf(z-curb.z) >= HALF:
		return false
	var seam := join + EAST*HALF
	var left := a.lerp(b, inverse_lerp(a.z, b.z, z-HALF))
	var right := a.lerp(b, inverse_lerp(a.z, b.z, z+HALF))
	if minf(left.x, right.x)-seam.x < 15.0:
		return false
	var n := ceili(seam.distance_to(curb)/STRIDE)
	var prev := PackedVector3Array()
	var last := join
	for j in range(n+1):
		var t := float(j)/n
		var lo := (seam+NORTH*HALF).lerp(left, t)
		var hi := (seam-NORTH*HALF).lerp(right, t)
		var ground := _terrain.sample_mesh_height(lo.x, lo.z)
		ground = maxf(ground, _terrain.sample_mesh_height(hi.x, hi.z))
		var floor_y := maxf(join.y, ground+0.065)
		var ramp := clampf((t-0.68)/0.32, 0.0, 1.0)
		lo.y = lerpf(floor_y, left.y, ramp)
		hi.y = lerpf(floor_y, right.y, ramp)
		if j == 0 and absf(floor_y-join.y) > 0.001:
			return false
		var row := _row(lo, hi)
		if not _lay(prev, row, true):
			return false
		prev = row
		if j == n:
			curb.y = a.lerp(b, inverse_lerp(a.z, b.z, curb.z)).y
			_link(last, curb)
		elif j == floori(n * 0.68):
			_link(last, row[2])
			last = row[2]
	return true


func _row(lo: Vector3, hi: Vector3) -> PackedVector3Array:
	var row := PackedVector3Array()
	for t: float in BANDS:
		row.append(lo.lerp(hi, t))
	return row


func _lay(prev: PackedVector3Array, row: PackedVector3Array, park: bool) -> bool:
	for i in row.size():
		var p := row[i]
		var ground := _terrain.sample_mesh_height(p.x, p.z)
		if not p.is_finite() or not is_finite(ground) or p.y <= WorldRegistry.get_water_level_at(p) or p.y < ground+0.008 or absf(p.y-_origin.y) > 0.48:
			return false
		bounds_xz = bounds_xz.expand(Vector2(p.x, p.z))
		if prev.is_empty():
			continue
		var length := Vector2(p.x-prev[i].x, p.z-prev[i].z).length()
		if absf(p.y-prev[i].y) > 0.12*length:
			return false
		if i == 0:
			continue
		var colour := DowntownWalk.TOBACCO if i == 1 or i == row.size()-1 else DowntownWalk.STONE
		_kit._quad(prev[i-1]-_origin, row[i-1]-_origin, p-_origin, prev[i]-_origin, UP, colour, 0, _kit._ground)
	if not prev.is_empty():
		_skirt(prev[0], row[0], NORTH)
		if park:
			_skirt(prev[-1], row[-1], -NORTH)
	return true


func _skirt(a: Vector3, b: Vector3, normal: Vector3) -> void:
	var down := UP*0.8
	_kit._quad(a-_origin, b-_origin, b-_origin-down, a-_origin-down, normal, DowntownWalk.SHADOW)


func _link(a: Vector3, b: Vector3) -> void:
	bounds_xz = bounds_xz.expand(Vector2(a.x, a.z)).expand(Vector2(b.x, b.z))
	segments.append(PackedVector3Array([a,b]))


## Recheck the context after a deferred rebuild. Never join the two kerbs in footpaths.
func matches(chunk: DistrictChunk3D, lower: PackedVector3Array) -> bool:
	return not _attached and chunk.get_instance_id() == _owner_id and _lower == lower \
			and chunk.global_position == _origin and chunk.global_basis.is_equal_approx(Basis.IDENTITY) \
			and is_instance_valid(_terrain) and _terrain == WorldRegistry.terrain_node and _terrain._road_carving_active \
			and is_instance_valid(WorldRegistry.road_graph) and WorldRegistry.road_graph.get_instance_id() == _graph_id


func attach(chunk: DistrictChunk3D) -> void:
	_attached = true
	var root := Node3D.new()
	root.name = &"N90Approach"
	root.set_meta(&"bounds_xz", bounds_xz)
	root.set_meta(&"segments", segments)
	_kit._ground.attach(root, &"Paving", true)
	var cell: DowntownWalk.Cell = _kit._cells[0]
	cell.attach(root, 0, chunk._low_quality, DowntownWalk._finish())
	chunk._gen_root.add_child(root)
	chunk.n90_bounds = bounds_xz
	chunk.footpaths.append_array(segments)
