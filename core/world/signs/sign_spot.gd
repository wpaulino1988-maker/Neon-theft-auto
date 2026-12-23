class_name SignSpot
extends RefCounted
## Is this a good place for a sign on a post? The site finder asks it before a sign gets a place,
## and the audit asks it again in the finished world, so a road or a house that moves later shows
## up as a failed check and not as a post in the middle of a lane.

const LANE_CLEAR_M := 3.0 ## from the asphalt's edge to the nearest part of post or face
const POST_CLEAR_M := 0.9 ## free space round the post
const JUNCTION_CLEAR_M := 16.0
const LIGHTS_CLEAR_M := 38.0 ## billboards keep away from traffic lights
const FACE_MAX_DEG := 40.0 ## most a face may turn away from the traffic that comes at it


## Metres from `p` to the edge of the nearest road, and that road's direction there:
## [distance, direction, height of the road, id].
static func nearest_road(p: Vector2) -> Array:
	var graph := WorldRegistry.road_graph as RoadGraph
	var best := [INF, Vector2(0, 1), 0.0, &""]
	if graph == null:
		return best
	for e_var: Variant in graph.edges.values():
		var e := e_var as RoadGraph.RoadEdge
		if p.x < e.aabb_min.x - 60.0 or p.x > e.aabb_max.x + 60.0 or p.y < e.aabb_min.z - 60.0 or p.y > e.aabb_max.z + 60.0:
			continue
		var cl := e.centerline
		for i in cl.size() - 1:
			var a := Vector2(cl[i].x, cl[i].z)
			var b := Vector2(cl[i + 1].x, cl[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := p.distance_to(q) - e.total_width * 0.5
			if d < float(best[0]):
				var t := a.distance_to(q) / maxf(0.01, a.distance_to(b))
				best = [d, (b - a).normalized(), lerpf(cl[i].y, cl[i + 1].y, t), e.source_road_id]
	return best


static func nearest_junction(p: Vector2, lights_only := false) -> float:
	var graph := WorldRegistry.road_graph as RoadGraph
	var best := INF
	for n_var: Variant in graph.nodes.values():
		var n := n_var as RoadGraph.RoadNode
		if n.connected_edge_ids.size() < 3 or (lights_only and n.control_type != RoadGraph.ControlType.TRAFFIC_LIGHT):
			continue
		best = minf(best, p.distance_to(Vector2(n.position.x, n.position.z)))
	return best


## What is wrong with a sign here, or "" when nothing is. `pos` is the foot of the post, `yaw` the
## way its front looks, `half_w` half the width of the whole sign, `low` and `high` the bottom and top of its face.
static func problem(space: PhysicsDirectSpaceState3D, pos: Vector3, yaw: float, half_w: float, low: float, high: float, billboard := false, ignore: Array[RID] = []) -> String:
	var p := Vector2(pos.x, pos.z)
	var side := Vector2(cos(yaw), -sin(yaw))
	for at: float in [-half_w, -half_w * 0.5, 0.0, half_w * 0.5, half_w]:
		var d: float = nearest_road(p + side * at)[0]
		if d < LANE_CLEAR_M:
			return "%.1f m from a road" % d
	if low < 3.0 and not WorldRegistry.nearest_sidewalk(pos, half_w + 1.0).is_empty():
		return "low face over a pavement"
	var j := nearest_junction(p)
	if j < JUNCTION_CLEAR_M + half_w:
		return "%.0f m from a junction" % j
	if billboard:
		j = nearest_junction(p, true)
		if j < LIGHTS_CLEAR_M:
			return "%.0f m from a traffic light" % j
	if pos.y < 0.65: # the dry sand of South Beach is at 0.70
		return "wet foot"
	# The post, and the face in the air: nothing solid there.
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.PROP
	q.exclude = ignore
	var cyl := CylinderShape3D.new()
	cyl.radius = POST_CLEAR_M
	cyl.height = maxf(1.0, high - 1.4)
	q.shape = cyl
	q.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * (1.4 + cyl.height * 0.5))
	for hit in space.intersect_shape(q, 4):
		return "post in " + str((hit["collider"] as Node).name)
	var box := BoxShape3D.new()
	box.size = Vector3(half_w * 2.0 + 0.6, high - low + 0.6, 1.6)
	q.shape = box
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3.UP * (low + high) * 0.5)
	for hit in space.intersect_shape(q, 4):
		return "face in " + str((hit["collider"] as Node).name)
	return ""


## Degrees between the front and the traffic that comes toward it on the right-hand lane.
static func turned_away(pos: Vector3, yaw: float, both_sides := true) -> float:
	var road := nearest_road(Vector2(pos.x, pos.z))
	var along: Vector2 = road[1]
	var front := Vector2(sin(yaw), cos(yaw))
	var c := front.dot(along)
	return rad_to_deg(acos(clampf(absf(c) if both_sides else c, -1.0, 1.0)))


## A sign may not stand in the way in: the strip from a shop's front out to the road, nor on its
## driveway. "" when it doesn't.
static func blocks_door(shop: Node3D, p: Vector2) -> String:
	var local := shop.global_transform.affine_inverse() * Vector3(p.x, shop.global_position.y, p.y)
	if absf(local.x) < 4.4 + POST_CLEAR_M and local.z > 0.0:
		return "in front of the door of " + shop.name
	for d in _driveways(shop):
		var m: PackedVector3Array = d.get_meta(&"drive_mouth")
		var l: PackedVector3Array = d.get_meta(&"drive_lot")
		var quad := PackedVector2Array([Vector2(m[0].x, m[0].z), Vector2(m[1].x, m[1].z), Vector2(l[1].x, l[1].z), Vector2(l[0].x, l[0].z)])
		if Geometry2D.is_point_in_polygon(p, quad):
			return "on a driveway"
		for i in 4:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, quad[i], quad[(i + 1) % 4])) < 1.2:
				return "beside a driveway's edge"
	return ""


static func _driveways(from: Node) -> Array[Node]:
	var out: Array[Node] = []
	var roots := from.get_tree().root.find_children("_RoadsideDriveways", "Node3D", true, false)
	for r in roots:
		for d in r.get_children():
			if d.has_meta(&"drive_mouth"):
				out.append(d)
	return out
