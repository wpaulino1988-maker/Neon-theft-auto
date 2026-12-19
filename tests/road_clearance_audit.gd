extends Node
## Headless audit: no building, wall or solid prop may stand on a road.
## Loads the island, then checks every StaticBody3D collision shape that is not
## part of a road, junction, driveway, terrain or water against the road graph.
## Prints every offender with its node path and position, then fails if any.
## Run: .\tools\check.cmd -Scene res://tests/road_clearance_audit.tscn

const INSIDE_MARGIN_M := 0.5   # must reach this far inside the carriageway edge
const MAX_HEIGHT_GAP_M := 5.0  # ignore things well above/below the road (bridges)
const MAX_SAMPLES_PER_SHAPE := 400

var _graph: RoadGraph = null
var _offenders: Dictionary = {}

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
	var paths := _offenders.keys()
	paths.sort()
	for p in paths:
		print("ROAD OVERLAP: %s at %s" % [p, str(_offenders[p])])
	print("%s road_clearance_audit: %d solid bodies checked, %d on a road" % [
		"PASS" if paths.is_empty() else "FAIL", bodies, paths.size()])
	assert(paths.is_empty(), "%d buildings or props stand on a road (see ROAD OVERLAP lines)" % paths.size())
	get_tree().quit(0)


func _skip(body: StaticBody3D) -> bool:
	if body.has_meta(&"surface_type") and int(body.get_meta(&"surface_type")) == SurfaceRegistry.SurfaceType.ASPHALT:
		return true
	if (body.collision_layer & (PhysicsLayers.TERRAIN | PhysicsLayers.WATER)) != 0 and (body.collision_layer & PhysicsLayers.STATIC) == 0:
		return true
	var a: Node = body
	while a != null:
		if a is RoadSpline3D or a is RoadJunctionBuilder:
			return true
		var nm := String(a.name)
		if nm.begins_with("Road") or nm.begins_with("_RoadsideDriveways") or nm.begins_with("IslandTerrain"):
			return true
		a = a.get_parent()
	return false


func _check_shape(body: StaticBody3D, cs: CollisionShape3D) -> void:
	var xf := cs.global_transform
	var pts := PackedVector3Array()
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
	for p in pts:
		var hit: Dictionary = _graph.find_nearest_edge(p, 30.0)
		if hit.is_empty():
			continue
		var edge := hit["edge"] as RoadGraph.RoadEdge
		var road_pt: Vector3 = hit["point"]
		if float(hit["dist_xz"]) <= edge.total_width * 0.5 - INSIDE_MARGIN_M and absf(p.y - road_pt.y) <= MAX_HEIGHT_GAP_M:
			_offenders[str(body.get_path())] = Vector3(roundf(p.x), roundf(p.y), roundf(p.z))
			return
