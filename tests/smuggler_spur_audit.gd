extends Node3D

const ID := &"spur_smuggler_cave"

func _ready() -> void:
	var world := AuditRun.acquire_world(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var road := world.find_child("Road_spur_smuggler_cave", true, false) as RoadSpline3D
	var terrain := world.get_node("IslandTerrain3D") as IslandTerrain3D
	var pts := road.baked_surface_pts
	var end := pts[-1]
	var side := (end - pts[-3]).cross(Vector3.UP).normalized()
	var failures := 0
	for i in range(1,mini(pts.size(),8)):
		print("SPUR ",pts[-i]," ground ",terrain.sample_height(pts[-i].x,pts[-i].z))
	for sign_x in [-1, 1]:
		var p: Vector3 = end + side * (sign_x * 8.0) - (end-pts[-3]).normalized() * 5.0
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*3,p-Vector3.UP*6,PhysicsLayers.WORLD_SOLID))
		print("SPUR bay ",p," ground ",terrain.sample_height(p.x,p.z)," hit ",hit.get("position"))
		if hit.is_empty() or not hit.collider.is_in_group("cave_turnaround") or absf(hit.position.y-p.y)>0.25:
			failures += 1
		for fraction: float in [0.15, 0.5, 0.85]:
			var deck := pts[-2].lerp(end, fraction)
			for lateral: float in [4.65, 4.85, 9.5]:
				var check := deck + side * lateral * float(sign_x)
				var sample := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(check+Vector3.UP,check-Vector3.UP,PhysicsLayers.WORLD_SOLID))
				if sample.is_empty() or absf(sample.position.y-check.y) > 0.015 or (lateral > 4.75 and not sample.collider.is_in_group("cave_turnaround")):
					print("SPUR seam mismatch ",check," ",sample.get("position"))
					failures += 1
		var origin := p - side * (8.0 * float(sign_x)) + Vector3.UP * 0.65
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + side * (12.0 * float(sign_x)), PhysicsLayers.WORLD_SOLID)
		var rail := get_world_3d().direct_space_state.intersect_ray(ray)
		if rail.is_empty() or not str(rail.collider.name).contains("SpurEnd") or origin.distance_to(rail.position) < 10.0:
			failures += 1
	var forward := (end - pts[-2]).normalized()
	var eye := end + Vector3.UP * 0.65
	var cap := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye - forward * 3.0, eye + forward, PhysicsLayers.WORLD_SOLID))
	if cap.is_empty() or not str(cap.collider.name).contains("SpurEnd"):
		failures += 1
	var graph := WorldRegistry.road_graph as RoadGraph
	var count := 0
	for e: RoadGraph.RoadEdge in graph.edges.values():
		if e.source_road_id == ID:
			count += 1
			for direction in [1,-1]:
				if not TrafficDirector.get_edge_lane(e,direction).is_empty(): failures += 1
	var director := TrafficDirector.new()
	var spawns := director._get_graph_spawns()
	for entry in spawns:
		if entry.edge.source_road_id == ID: failures += 1
	director.free()
	for lane in WorldRegistry.road_lanes:
		if str(lane.id).begins_with(ID): failures += 1
	print("SPUR edges ",count," spawns ",spawns.size()," failures ",failures)
	if failures or not count or spawns.is_empty():
		get_tree().quit(1)
	else:
		print("PASS smuggler_spur_audit")
		get_tree().quit()
