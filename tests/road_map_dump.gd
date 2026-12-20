extends Node
## Dumps the generated road network (splines, graph nodes, districts, terrain height grid)
## to build/road_map.json for offline plotting. Headless, no art needed.

func _ready() -> void:
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	var out := {"splines": [], "nodes": [], "districts": [], "terrain": {}}
	var roads := world.get_node("_ArterialRoads")
	for ch in roads.get_children():
		if ch is RoadSpline3D:
			var rs := ch as RoadSpline3D
			var pts := []
			var step := maxi(1, rs.baked_surface_pts.size() / 200)
			for i in range(0, rs.baked_surface_pts.size(), step):
				var p: Vector3 = rs.baked_surface_pts[i]
				pts.append([snappedf(p.x, 0.1), snappedf(p.y, 0.01), snappedf(p.z, 0.1)])
			var last: Vector3 = rs.baked_surface_pts[rs.baked_surface_pts.size() - 1]
			pts.append([last.x, last.y, last.z])
			out["splines"].append({"id": rs.road_id, "w": rs.road_width, "pts": pts, "street": rs.has_meta(&"district_street")})
	var graph: RoadGraph = get_node("/root/WorldRegistry").road_graph
	for n_var in graph.nodes.values():
		var n := n_var as RoadGraph.RoadNode
		out["nodes"].append({"id": String(n.node_id), "p": [n.position.x, n.position.y, n.position.z], "deg": n.connected_edge_ids.size()})
	for d in world.get_node("Districts").get_children():
		if d is DistrictChunk3D:
			var dc := d as DistrictChunk3D
			var segs := []
			for s in dc.get("_road_segments"):
				segs.append(str(s))
			out["districts"].append({"id": dc.district_id, "style": dc.architectural_style, "p": [dc.global_position.x, dc.global_position.z], "r": dc.district_radius, "segs": segs})
	var terrain := world.get_node("IslandTerrain3D")
	var grid := []
	for zi in range(-50, 51):
		var row := []
		for xi in range(-50, 51):
			row.append(snappedf(terrain.sample_height(xi * 20.0, zi * 20.0), 0.1))
		grid.append(row)
	out["terrain"] = {"step": 20.0, "min": -1000.0, "h": grid}
	var f := FileAccess.open("res://build/road_map.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("[ROAD_MAP] splines=%d nodes=%d" % [out["splines"].size(), out["nodes"].size()])
	get_tree().quit()
