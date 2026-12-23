extends Node
## Looks for places for the store road signs and the billboards in the running world. Prints lines
## for RoadSigns.STORES, and for SITES_BOARDS=1 every clear billboard spot along every road.
##   godot --headless --path . res://tools/signs/find_sites.tscn

func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("find_sites_saves")
	var w := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(w)
	for i in 60:
		await get_tree().physics_frame
	for n in w.find_children("*", "RoadSigns", true, false):
		n.free() # the ones that stand already are in nobody's way
	for i in 3:
		await get_tree().physics_frame
	var space := get_viewport().find_world_3d().direct_space_state
	for n in w.find_children("*", "HeroBuildingBase", true, false):
		var s := n as HeroBuildingBase
		if SignKit.ROAD_SIGNS.has(s.poi_id):
			_store(space, s)
	if OS.has_environment("SITES_BOARDS"):
		_boards(space)
	print("FIND_SITES DONE")
	get_tree().quit()


func _store(space: PhysicsDirectSpaceState3D, s: HeroBuildingBase) -> void:
	var id: String = SignKit.ROAD_SIGNS[s.poi_id]
	var box := SignKit.box_of(id)
	var half := box.size.x * 0.5
	var at := Vector2(s.global_position.x, s.global_position.z)
	var road := _on_road(at)
	var best := ""
	var best_cost := INF
	for step in 41: # up and down the road from the shop, nearest first
		for hand: float in [1.0, -1.0]:
			var base := at + (road[1] as Vector2) * step * 1.5 * hand
			var on := _on_road(base)
			var inward := (base - (on[0] as Vector2)).normalized()
			for off: float in [3.2, 4.2, 5.2, 6.5, 8.0]:
				var p := (on[0] as Vector2) + inward * (float(on[2]) + half + off)
				var dir: Vector2 = _on_road(p)[1]
				var yaw := atan2(dir.x, dir.y)
				var y := WorldRegistry.get_terrain_height(p.x, p.y)
				var cost := step * 1.5 + off + absf(y - float(on[3])) * 6.0 - minf(step * 1.5, 9.0) * 1.6
				if cost < best_cost and SignSpot.problem(space, Vector3(p.x, y, p.y), yaw, half, SignKit.ROAD_LOW, box.end.y).is_empty() and SignSpot.blocks_door(s, p).is_empty() and not _car_at(p):
					best_cost = cost
					best = '["%s", "%s", %.1f, %.1f, %.3f],' % [id, s.poi_id, p.x, p.y, yaw]
	print("\t", best if not best.is_empty() else "# nothing for " + s.poi_id)


## A car stands parked there.
func _car_at(p: Vector2) -> bool:
	for v: Node3D in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and Vector2(v.global_position.x, v.global_position.z).distance_to(p) < 3.4:
			return true
	return false


func _boards(space: PhysicsDirectSpaceState3D) -> void:
	var graph := WorldRegistry.road_graph as RoadGraph
	for e_var: Variant in graph.edges.values():
		var e := e_var as RoadGraph.RoadEdge
		var cl := e.centerline
		var run := 0.0
		var next := 40.0
		for i in cl.size() - 1:
			run += cl[i].distance_to(cl[i + 1])
			if run < next:
				continue
			next = run + 30.0
			var t := Vector2(cl[i + 1].x - cl[i].x, cl[i + 1].z - cl[i].z).normalized()
			for dir: Vector2 in [t, -t]: # the way the reader drives
				var right := Vector2(-dir.y, dir.x)
				for off: float in [9.5, 12.0, 15.0]:
					var p := Vector2(cl[i].x, cl[i].z) + right * (e.total_width * 0.5 + off)
					var toward := (-dir - right * 0.16).normalized()
					var yaw := atan2(toward.x, toward.y)
					var y := WorldRegistry.get_terrain_height(p.x, p.y)
					if y < cl[i].y - 3.5 or y > cl[i].y + 2.5:
						continue
					if SignSpot.problem(space, Vector3(p.x, y, p.y), yaw, 5.3, 5.0, 10.6, true).is_empty():
						print("%s | %.1f, %.1f, %.3f | y %.1f road %.1f off %.1f | %s" % [e.source_road_id, p.x, p.y, yaw, y, cl[i].y, off, WorldRegistry.district_at(Vector3(p.x, y, p.y))])
						break


## [nearest point on a road's middle, the road's direction, half its width, its height]
func _on_road(p: Vector2) -> Array:
	var graph := WorldRegistry.road_graph as RoadGraph
	var best := [p, Vector2(0, 1), 0.0, 0.0]
	var best_d := INF
	for e_var: Variant in graph.edges.values():
		var e := e_var as RoadGraph.RoadEdge
		for i in e.centerline.size() - 1:
			var a := Vector2(e.centerline[i].x, e.centerline[i].z)
			var b := Vector2(e.centerline[i + 1].x, e.centerline[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := p.distance_to(q) - e.total_width * 0.5
			if d < best_d:
				best_d = d
				best = [q, (b - a).normalized(), e.total_width * 0.5, e.centerline[i].y]
	return best
