extends Node
## Headless checks for drop-off guard rails (Will's decision 1, 2026-12-20): every road edge
## whose ground sits more than 3 m below the deck gets a solid rail, except at junction pads and
## roadside-stop driveways, which stay open; rails never reach into a traffic lane, and a
## car-height ray toward the drop at the city_st_s200 west end (the case found on 2026-12-19)
## hits the rail.
## Prints every run. Failures print "Assertion failed: ...".

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var world_scene := load("res://scenes/world/base_island_world.tscn") as PackedScene
	var world := world_scene.instantiate()
	add_child(world)
	for i in 4:
		await get_tree().physics_frame
	var wr := get_node("/root/WorldRegistry")
	var graph: RoadGraph = wr.get("road_graph") as RoadGraph
	var roads: Array[RoadSpline3D] = []
	_collect(world, roads)
	var total_runs := 0
	var total_m := 0.0
	var railed_roads := 0
	var missing := 0
	var in_junction := 0
	var lane_hits := 0
	for rs: RoadSpline3D in roads:
		if rs.drop_rail_runs.is_empty():
			continue
		railed_roads += 1
		for run: Dictionary in rs.drop_rail_runs:
			total_runs += 1
			total_m += float(run["length"])
			print("[DROP_RAIL] %s %s %.0f m  %s -> %s" % [rs.road_id, "L" if float(run["side"]) < 0.0 else "R",
				float(run["length"]), str((run["from"] as Vector3).round()), str((run["to"] as Vector3).round())])
		var colliders := 0
		for ch in rs.get_children():
			if String(ch.name).begins_with("DropRailCollider"):
				colliders += 1
		if colliders != rs.drop_rail_runs.size():
			missing += 1
		# Rails start at the asphalt edge: inner face (half_w - 0.04) must clear a car in its lane.
		var lane_edge := rs.road_width * 0.24 + 0.9
		if rs.road_width * 0.5 - 0.04 <= lane_edge:
			lane_hits += 1
		for run: Dictionary in rs.drop_rail_runs:
			for key: String in ["from", "to"]:
				var p := run[key] as Vector3
				for nv: Variant in graph.nodes.values():
					var node := nv as RoadGraph.RoadNode
					if absf(node.position.y - p.y) < 8.0 and Vector2(node.position.x - p.x, node.position.z - p.z).length() < node.radius:
						in_junction += 1
	# Roadside-stop driveways stay open: no rail line within 4 m of a driveway's road end.
	var blocked_drives := 0
	var drives := world.get_node_or_null("_RoadsideDriveways")
	if drives != null:
		for d in drives.get_children():
			var corners: PackedVector3Array = d.get_meta(&"drive_mouth", PackedVector3Array([(d as Node3D).global_position, (d as Node3D).global_position]))
			var mouth := (corners[0] + corners[1]) * 0.5
			for rs: RoadSpline3D in roads:
				for run: Dictionary in rs.drop_rail_runs:
					for e: Vector3 in (run["edge"] as PackedVector3Array):
						if Vector2(e.x - mouth.x, e.z - mouth.z).length() < 4.0 and absf(e.y - mouth.y) < 6.0:
							blocked_drives += 1
							print("[DROP_RAIL] blocks driveway at %s (%s)" % [str(mouth.round()), rs.road_id])
	_check(drives != null and drives.get_child_count() > 0, "no roadside-stop driveways found")
	_check(blocked_drives == 0, "%d rail points block a roadside-stop driveway" % blocked_drives)
	print("[DROP_RAIL] %d runs on %d roads, %.0f m in all" % [total_runs, railed_roads, total_m])
	_check(total_runs > 0, "no drop-off rails were built")
	_check(missing == 0, "%d roads have rail runs without a collider each" % missing)
	_check(lane_hits == 0, "%d roads have rails reaching into a traffic lane" % lane_hits)
	_check(in_junction == 0, "%d rail ends sit inside a junction" % in_junction)

	# city_st_s200 west end: a ray from the lane toward the drop side hits a rail collider.
	var s200: RoadSpline3D = null
	for rs: RoadSpline3D in roads:
		if rs.road_id == "city_st_s200":
			s200 = rs
	_check(s200 != null and not s200.drop_rail_runs.is_empty(), "city_st_s200 west end has no drop rail")
	if s200 != null and not s200.drop_rail_runs.is_empty():
		var run: Dictionary = s200.drop_rail_runs[0]
		var a := run["from"] as Vector3
		var b := run["to"] as Vector3
		var mid := a.lerp(b, 0.5)
		var along := (b - a)
		along.y = 0.0
		var right := along.normalized().cross(Vector3.UP)
		var out := right * float(run["side"])
		var from := mid + Vector3.UP * 0.6 - out * 1.0
		var q := PhysicsRayQueryParameters3D.create(from, from + out * (s200.road_width * 0.5 + 3.0))
		q.collision_mask = PhysicsLayers.STATIC
		var hit := (world as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
		var hit_rail := not hit.is_empty() and String((hit["collider"] as Node).name).begins_with("DropRailCollider")
		_check(hit_rail, "a car-height ray toward the drop on city_st_s200 did not hit the rail (hit %s)" % [str(hit.get("collider", "nothing"))])

	if _failures == 0:
		print("PASS road_drop_rail_audit: %d checks" % _checks)
	else:
		print("FAIL road_drop_rail_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _collect(n: Node, out: Array[RoadSpline3D]) -> void:
	if n is RoadSpline3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)
