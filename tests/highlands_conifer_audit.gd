extends Node3D
## Check actual solid trunks against the full width of the marked highway.
## Project onto XZ first so trees rooted below elevated asphalt are counted.
const MARK := Vector3(-622, 16, -257)

func _ready() -> void:
	var world := AuditRun.acquire_world(self)
	await get_tree().process_frame
	await get_tree().process_frame
	var graph := WorldRegistry.road_graph as RoadGraph
	var seen := 0
	var hits := 0
	var trunks := get_tree().get_nodes_in_group("tree_trunks")
	for body in trunks:
		if not world.is_ancestor_of(body): continue
		for shape in body.get_children():
			var p: Vector3 = shape.global_position
			if p.distance_to(MARK) > 240: continue
			seen += 1
			for id in graph._gather_candidate_edges(p, 18.0):
				if not str(id).begins_with("coastal_ring_highway"): continue
				var edge := graph.edges[id] as RoadGraph.RoadEdge
				var pts := edge.centerline
				for i in range(1, pts.size()):
					var a := pts[i-1]
					var b := pts[i]
					var ab := Vector2(b.x-a.x,b.z-a.z)
					var t := clampf(Vector2(p.x-a.x,p.z-a.z).dot(ab)/maxf(ab.length_squared(),0.0001),0,1)
					var q := a.lerp(b,t)
					var d := Vector2(p.x-q.x,p.z-q.z).length()
					if d <= edge.total_width * 0.5 + 0.5 and absf(q.y-p.y) < 16:
						print("TREE ",body.get_path()," ",p," road ",q," ",id," distance ",d)
						hits += 1
						break
	# Look along both lanes at car and bike eye height around the original trunk.
	await get_tree().physics_frame
	var edge_at_mark := graph.find_nearest_edge(MARK).edge as RoadGraph.RoadEdge
	var probes := 0
	for i in range(1, edge_at_mark.centerline.size()):
		var start := edge_at_mark.centerline[i - 1]
		var end := edge_at_mark.centerline[i]
		if start.distance_to(MARK) > 80: continue
		var side := (end - start).cross(Vector3.UP).normalized()
		for height in [1.15, 1.65]:
			for lane in [-6.0, -2.0, 2.0, 6.0]:
				var offset: Vector3 = side * lane + Vector3.UP * height
				for reverse in [true, false]:
					var ray := PhysicsRayQueryParameters3D.create((end if reverse else start) + offset, (start if reverse else end) + offset, PhysicsLayers.STATIC)
					var result := get_world_3d().direct_space_state.intersect_ray(ray)
					if not result.is_empty() and result.collider.is_in_group("tree_trunks"):
						hits += 1
					probes += 1
	if probes == 0: hits += 1
	print("CHECKED ",seen," hits ",hits," probes ",probes)
	if seen < 100 or hits or not str(graph.find_nearest_edge(MARK).get("edge_id", "")).begins_with("coastal_ring_highway"):
		get_tree().quit(1)
	else:
		print("PASS highlands_conifer_audit")
		get_tree().quit()
