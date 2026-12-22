extends Node
## Headless audit: no building, wall or solid prop may stand on a road.
## Loads the island, then checks every StaticBody3D collision shape that is not
## part of a road, junction, driveway, terrain or water against the road graph.
## Prints every offender with its node path and position, then fails if any.
## Second check: no invisible solid geometry. Every StaticBody3D collision shape
## (outside roads, junctions, terrain and water) must have visible geometry
## within 1 m of most of its surface. The old district "ghost street" slabs were
## exactly this: drivable colliders with nothing drawn on them.
## Run: .\tools\check.cmd -Scene res://tests/road_clearance_audit.tscn

const INSIDE_MARGIN_M := 0.5   # must reach this far inside the carriageway edge
const MAX_HEIGHT_GAP_M := 5.0  # ignore things well above/below the road (bridges)
const MIN_RISE_M := 0.25        # a trimesh wall that stays below this over the road is buried, not an obstacle
const MAX_SAMPLES_PER_SHAPE := 400
const VIS_CELL_M := 16.0
const VIS_MAX_EXTENT_M := 450.0  # bigger visuals (terrain, ocean) cover nothing useful
const VIS_PAD_M := 1.0
const INVISIBLE_FRACTION := 0.6  # flag a shape when this share of its samples has no visual

var _graph: RoadGraph = null
var _offenders: Dictionary = {}
var _invisible: Dictionary = {}
var _vis_grid: Dictionary = {} # Vector2i -> Array[AABB]
# Headless runs use Godot's dummy renderer, which does not keep MultiMesh
# instance transforms (get_instance_transform returns identity). Buildings, roadside
# stops and district prop batches are all MultiMeshes, so their visuals cannot be
# located here. Colliders that share a batch root with such a MultiMesh are counted
# as "not verifiable" instead of being reported as invisible.
var _unreadable_roots: Dictionary = {} # Node -> true
var _unreadable_batches := 0
var _unverifiable := 0

func _ready() -> void:
	var world_scene := load("res://scenes/world/base_island_world.tscn") as PackedScene
	assert(world_scene != null, "Failed to load base_island_world.tscn")
	var world := world_scene.instantiate()
	add_child(world)
	for _i in 12:
		await get_tree().process_frame
	_graph = WorldRegistry.road_graph as RoadGraph
	assert(_graph != null and not _graph.edges.is_empty(), "Road graph missing")
	var bodies := 0
	for n in world.find_children("*", "StaticBody3D", true, false):
		var body := n as StaticBody3D
		if _skip(body):
			continue
		bodies += 1
		for c in body.get_children():
			var cs := c as CollisionShape3D
			if cs == null or cs.disabled or cs.shape == null:
				continue
			_check_shape(body, cs)
	_index_visuals(world)
	var vis_checked := 0
	for n in world.find_children("*", "StaticBody3D", true, false):
		var body := n as StaticBody3D
		if _skip_invisible_check(body):
			continue
		for c in body.get_children():
			var cs := c as CollisionShape3D
			if cs == null or cs.disabled or cs.shape == null:
				continue
			if _under_unreadable_batch(body):
				_unverifiable += 1
				continue
			vis_checked += 1
			_check_visible(body, cs)
	var paths := _offenders.keys()
	paths.sort()
	for p in paths:
		print("ROAD OVERLAP: %s at %s" % [p, str(_offenders[p])])
	var inv := _invisible.keys()
	inv.sort()
	for p in inv:
		print("INVISIBLE COLLIDER: %s at %s" % [p, str(_invisible[p])])
	var ok := paths.is_empty() and inv.is_empty() and bodies > 0 and vis_checked > 0
	print("%s road_clearance_audit: %d solid bodies checked, %d on a road; %d shapes checked, %d invisible, %d under %d MultiMesh batches not verifiable headless" % [
		"PASS" if ok else "FAIL", bodies, paths.size(), vis_checked, inv.size(), _unverifiable, _unreadable_batches])
	assert(bodies > 0 and vis_checked > 0, "nothing was checked (%d bodies, %d shapes)" % [bodies, vis_checked])
	assert(paths.is_empty(), "%d buildings or props stand on a road (see ROAD OVERLAP lines)" % paths.size())
	assert(inv.is_empty(), "%d solid colliders have nothing visible on them (see INVISIBLE COLLIDER lines)" % inv.size())
	get_tree().quit(0)


func _skip_invisible_check(body: StaticBody3D) -> bool:
	if not body.can_process():
		return true # disabled bodies are out of the physics world (hidden near details)
	# Unlike _skip, asphalt-tagged bodies ARE checked: the ghost slabs were asphalt.
	if (body.collision_layer & (PhysicsLayers.TERRAIN | PhysicsLayers.WATER)) != 0 and (body.collision_layer & PhysicsLayers.STATIC) == 0:
		return true
	var a: Node = body
	while a != null:
		if a is RoadSpline3D or a is RoadJunctionBuilder or a is IslandTerrain3D:
			return true
		a = a.get_parent()
	return false


func _index_visuals(root: Node) -> void:
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var skip := false
		var a: Node = gi
		while a != null:
			if a is IslandTerrain3D:
				skip = true
				break
			a = a.get_parent()
		if skip:
			continue
		if gi is MultiMeshInstance3D:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null:
				continue
			var maabb := mm.mesh.get_aabb()
			var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			var xforms := _multimesh_transforms(mm, count)
			if xforms.is_empty():
				_unreadable_batches += 1
				_unreadable_roots[_batch_root_of(gi)] = true
				continue
			for t in xforms:
				_add_visual(gi.global_transform * t * maabb)
		else:
			_add_visual(gi.global_transform * gi.get_aabb())


## Instance transforms of a MultiMesh, or an empty array when they cannot be read
## (every one comes back as identity, which is what the dummy renderer returns).
func _multimesh_transforms(mm: MultiMesh, count: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var all_identity := true
	for i in count:
		var t := mm.get_instance_transform(i)
		if t != Transform3D.IDENTITY:
			all_identity = false
		out.append(t)
	# A lone identity transform is only trusted when a real renderer is running.
	if not all_identity or count == 0 or (count == 1 and DisplayServer.get_name() != "headless"):
		return out
	# Fall back to the raw buffer: 12 floats per transform (row-major 3x4),
	# then 4 for colour and 4 for custom data when those are on.
	out.clear()
	var buf := mm.buffer
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	if buf.size() < stride * count:
		return out
	all_identity = true
	for i in count:
		var o := i * stride
		var t := Transform3D(
			Vector3(buf[o], buf[o + 4], buf[o + 8]),
			Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
			Vector3(buf[o + 2], buf[o + 6], buf[o + 10]),
			Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
		if t != Transform3D.IDENTITY and t.basis.determinant() != 0.0:
			all_identity = false
		out.append(t)
	if all_identity:
		out.clear()
	return out


## The node that holds a batch together with its colliders: the building architect
## for building chunks, otherwise the batch's own parent (stop and prop batches).
func _batch_root_of(gi: Node) -> Node:
	var a: Node = gi.get_parent()
	while a != null:
		if a is BuildingArchitect:
			return a
		a = a.get_parent()
	return gi.get_parent()


func _under_unreadable_batch(body: Node) -> bool:
	if _unreadable_roots.is_empty():
		return false
	var a: Node = body.get_parent()
	while a != null:
		if _unreadable_roots.has(a):
			return true
		a = a.get_parent()
	return false


func _add_visual(box: AABB) -> void:
	if not box.position.is_finite() or box.size.x > VIS_MAX_EXTENT_M or box.size.z > VIS_MAX_EXTENT_M:
		return
	var g := box.grow(VIS_PAD_M)
	var c0 := Vector2i(floori(g.position.x / VIS_CELL_M), floori(g.position.z / VIS_CELL_M))
	var c1 := Vector2i(floori(g.end.x / VIS_CELL_M), floori(g.end.z / VIS_CELL_M))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var key := Vector2i(cx, cz)
			if not _vis_grid.has(key):
				_vis_grid[key] = [] as Array[AABB]
			(_vis_grid[key] as Array[AABB]).append(g)


func _is_covered(p: Vector3) -> bool:
	var key := Vector2i(floori(p.x / VIS_CELL_M), floori(p.z / VIS_CELL_M))
	var list: Variant = _vis_grid.get(key, null)
	if list == null:
		return false
	for box: AABB in (list as Array[AABB]):
		if box.has_point(p):
			return true
	return false


func _check_visible(body: StaticBody3D, cs: CollisionShape3D) -> void:
	var xf := cs.global_transform
	var shape := cs.shape
	var pts := PackedVector3Array()
	if shape is HeightMapShape3D or shape is WorldBoundaryShape3D:
		return
	if shape is BoxShape3D:
		var h := (shape as BoxShape3D).size * 0.5
		for ix in 4:
			for iz in 4:
				pts.append(xf * Vector3(lerpf(-h.x, h.x, (ix + 0.5) / 4.0), h.y, lerpf(-h.z, h.z, (iz + 0.5) / 4.0)))
	elif shape is ConcavePolygonShape3D:
		var faces := (shape as ConcavePolygonShape3D).get_faces()
		var stride := maxi(1, int(faces.size() / 3 / 60))
		var i := 0
		while i + 2 < faces.size():
			pts.append(xf * ((faces[i] + faces[i + 1] + faces[i + 2]) / 3.0))
			i += 3 * stride
	elif shape is ConvexPolygonShape3D:
		for p in (shape as ConvexPolygonShape3D).points:
			pts.append(xf * p)
	else:
		pts.append(xf.origin)
	if pts.size() < 1:
		return
	var uncovered := 0
	var first := Vector3.ZERO
	for p in pts:
		if not _is_covered(p):
			if uncovered == 0:
				first = p
			uncovered += 1
	if float(uncovered) / float(pts.size()) >= INVISIBLE_FRACTION:
		var key := "%s/%s" % [str(body.get_path()), str(cs.name)]
		_invisible[key] = Vector3(roundf(first.x), roundf(first.y), roundf(first.z))


func _skip(body: StaticBody3D) -> bool:
	if not body.can_process():
		return true # disabled bodies are out of the physics world (hidden near details)
	if body.has_meta(&"surface_type") and int(body.get_meta(&"surface_type")) == SurfaceRegistry.SurfaceType.ASPHALT:
		return true
	if (body.collision_layer & (PhysicsLayers.TERRAIN | PhysicsLayers.WATER)) != 0 and (body.collision_layer & PhysicsLayers.STATIC) == 0:
		return true
	var a: Node = body
	# Stop at this audit node: its own name starts with "Road", which used to skip
	# every body in the world, so the overlap check silently checked nothing.
	while a != null and a != self:
		if a is RoadSpline3D or a is RoadJunctionBuilder:
			return true
		var nm := String(a.name)
		# _SpurEndBarriers: the barrier across a coast road's dead end stands on that end on purpose.
		if nm.begins_with("Road") or nm.begins_with("_RoadsideDriveways") or nm.begins_with("IslandTerrain") or nm == "_SpurEndBarriers":
			return true
		a = a.get_parent()
	return false


func _check_shape(body: StaticBody3D, cs: CollisionShape3D) -> void:
	var xf := cs.global_transform
	var pts := PackedVector3Array()
	var tops := PackedFloat32Array()  # trimesh walls only: the highest corner behind each point
	var shape := cs.shape
	if shape is HeightMapShape3D or shape is WorldBoundaryShape3D:
		return
	if shape is BoxShape3D:
		var h := (shape as BoxShape3D).size * 0.5
		if h.y < 0.25:
			return # flat slabs (plazas, pads) are not obstacles
		for ix in 5:
			for iz in 5:
				pts.append(xf * Vector3(lerpf(-h.x, h.x, ix / 4.0), 0.0, lerpf(-h.z, h.z, iz / 4.0)))
	elif shape is CylinderShape3D or shape is CapsuleShape3D:
		pts.append(xf.origin)
	elif shape is ConcavePolygonShape3D:
		var faces := (shape as ConcavePolygonShape3D).get_faces()
		var stride := maxi(1, int(faces.size() / 3 / MAX_SAMPLES_PER_SHAPE))
		var i := 0
		while i + 2 < faces.size():
			var a := xf * faces[i]
			var b := xf * faces[i + 1]
			var c := xf * faces[i + 2]
			var n := (b - a).cross(c - a)
			if n.length_squared() > 0.0001 and absf(n.normalized().y) < 0.3:
				pts.append((a + b + c) / 3.0) # walls only
				tops.append(maxf(a.y, maxf(b.y, c.y)))
			i += 3 * stride
	elif shape is ConvexPolygonShape3D:
		var cp := (shape as ConvexPolygonShape3D).points
		var lo := INF
		var hi := -INF
		for p in cp:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		if hi - lo < 0.25:
			return
		for p in cp:
			pts.append(xf * p)
	for pi in pts.size():
		var p := pts[pi]
		var hit: Dictionary = _graph.find_nearest_edge(p, 30.0)
		if hit.is_empty():
			continue
		var edge := hit["edge"] as RoadGraph.RoadEdge
		var road_pt: Vector3 = hit["point"]
		if not tops.is_empty() and tops[pi] < road_pt.y + MIN_RISE_M:
			continue
		if float(hit["dist_xz"]) <= edge.total_width * 0.5 - INSIDE_MARGIN_M and absf(p.y - road_pt.y) <= MAX_HEIGHT_GAP_M:
			_offenders[str(body.get_path())] = Vector3(roundf(p.x), roundf(p.y), roundf(p.z))
			return
