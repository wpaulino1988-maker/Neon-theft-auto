extends RefCounted
## Observe the real pooled agents. Never inject a scripted pedestrian or a fake lane.

const Report = preload("res://tests/demo/report.gd")
const Fleet = preload("res://tests/demo/vehicles.gd")

# Far-apart stops force the managers to retire and reuse agents between visits.
const STOPS := [
	"downtown", "highlands", "marina_beach", "estates_west", "suburbs_east",
	"airfield", "arts_neon", "harbor_industrial", "midtown", "civic_oldtown", "open_coast",
]
const PLAZA_STYLES := ["downtown", "midtown", "neon", "civic"]
const STEP := 6 # 10 Hz at 60 physics ticks/s

var _report: Report
var _graph: RoadGraph
var _world: World3D
var _camera: Camera3D
var _torso := PhysicsShapeQueryParameters3D.new()
var _districts: Array[DistrictChunk3D] = []
var _site: String
var _tick: int
var _issues: Dictionary
var _ped_tracks: Dictionary
var _car_tracks: Dictionary
var _walking: int
var _driving: int
var _paths: int
var _near_wheels: int
var _ped_samples: Array[int] = [0, 0]


func run(main: MainBootstrapper, report: Report) -> void:
	_report = report
	_graph = WorldRegistry.road_graph as RoadGraph
	_camera = main.get_viewport().get_camera_3d()
	var director := main.get_node_or_null("TrafficDirector") as TrafficDirector
	if not report.check(_graph != null and not _graph.edges.is_empty() and director != null
			and director._pool != null and main.ped_mgr != null and main.ped_mgr._pool != null
			and _camera != null and GameSession.active_pawn == main.player,
			"population.setup", "Expected the road graph, active pools, camera and on-foot player"):
		return
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.22
	capsule.height = 1.25
	_torso.shape = capsule
	_torso.collision_mask = PhysicsLayers.STATIC
	_world = main.get_world_3d()
	var centers := {"open_coast": Vector2(0, -700)}
	for entry: Dictionary in WorldRegistry.districts:
		var district := entry.get("node") as DistrictChunk3D
		if district == null:
			continue
		_districts.append(district)
		var p := district.global_position
		centers[district.district_id] = Vector2(p.x + 9.0, p.z + 9.0)

	for stop: String in STOPS:
		if not report.check(centers.has(stop), "population.district", "Missing district " + stop):
			continue
		_site = stop
		_issues = {}
		_ped_tracks = {}
		_car_tracks = {}
		_walking = 0
		_driving = 0
		_paths = 0
		_ped_samples = [0, 0]
		var wheels_before := _near_wheels
		var focus := WorldRegistry.find_safe_ground_point(centers[stop] as Vector2)
		main.player.velocity = Vector3.ZERO
		main.player.global_position = focus
		main.player.reset_physics_interpolation()
		# Allow a manager recycle interval, then observe five seconds of regular gameplay.
		for frame: int in range(1, 337):
			await main.get_tree().physics_frame
			if frame <= 36 or frame % STEP != 0:
				continue
			_tick = frame
			for ped: PedestrianAgent in main.ped_mgr._peds:
				if not is_instance_valid(ped) or not main.ped_mgr._pool.is_active(ped):
					continue
				if ped.is_civilian and ped._state == PedestrianAgent.PedState.PATROL and ped._dodge_timer <= 0.0:
					_observe_ped(ped)
			for node: Node in director._active:
				if is_instance_valid(node) and node is TrafficAgent3D and director._pool.is_active(node):
					_observe_car(node as TrafficAgent3D)

		var data := {
			"site": stop, "focus": str(focus), "pedestrians": _ped_tracks.size(),
			"traffic": _car_tracks.size(), "patrol_paths": _paths,
			"walking_samples": _walking, "driving_samples": _driving,
			"ped_samples_by_lod": _ped_samples, "near_wheel_samples": _near_wheels - wheels_before,
			"violations": _issues,
		}
		report.metric("population." + stop, data)
		report.check(GameSession.active_pawn == main.player and main.player.global_position.distance_to(focus) < 15.0,
				"population.focus", "Player left the sampling area", data)
		report.check(_driving >= 5, "traffic.coverage", "Too few moving traffic samples", data)
		# Empty fields are desirable. Require normal walking traffic in the paved city centers.
		if stop not in ["airfield", "highlands", "open_coast"]:
			report.check(_paths >= 1 and _walking >= 5, "pedestrian.coverage", "Too few walking civilians or patrol paths", data)
	report.metric("population.junctions_crossed", director.get_total_junctions_crossed())
	report.check(_near_wheels >= 4, "traffic.wheel_coverage", "No complete near-camera traffic wheel sample")


func _issue(code: String, detail: String, actor: Node3D, data: Dictionary = {}) -> void:
	var count := int(_issues.get(code, 0)) + 1
	_issues[code] = count
	if count > 1:
		return # Keep one reproducible example per symptom per stop.
	data.merge({"site": _site, "tick": _tick, "actor": str(actor.name), "position": str(actor.global_position)})
	if actor is TrafficAgent3D:
		var car := actor as TrafficAgent3D
		data.merge({"model": car.model_id, "edge": str(car._edge_id), "turning": car._in_junction})
	_report.check(false, code, detail, data)


func _floor_at(pos: Vector3) -> Dictionary:
	return _world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			pos + Vector3.UP * 0.85, pos + Vector3.DOWN * 1.2, PhysicsLayers.WORLD_SOLID))


func _asphalt(hit: Dictionary) -> bool:
	var body := hit.get("collider") as CollisionObject3D
	return body != null and int(body.get_meta(&"surface_type", -1)) == SurfaceRegistry.SurfaceType.ASPHALT


func _walk_zone(floor_pos: Vector3, asphalt: bool) -> bool:
	# Independent footprint of DistrictChunk3D's built sidewalks, zebra stripes and
	# concrete infill. Generic road-graph offsets also exist alongside unpaved fields.
	for district: DistrictChunk3D in _districts:
		if district.architectural_style in ["airfield", "highlands"]:
			continue
		var local := district.to_local(floor_pos).abs()
		var near_axis := minf(local.x, local.z)
		var far_axis := maxf(local.x, local.z)
		var half_span := district.district_radius * 0.74
		if local.y > 0.55:
			continue
		# Built footpaths away from the centre lines (the Harbor's street and quay walks).
		if not asphalt and district.free_footpaths and far_axis <= district.district_radius:
			for path in district.footpaths:
				var c := Geometry3D.get_closest_point_to_segment(Vector3(floor_pos.x, path[0].y, floor_pos.z), path[0], path[1])
				if Vector2(c.x - floor_pos.x, c.z - floor_pos.z).length() <= 1.35:
					return true
		if far_axis > half_span:
			continue
		var curb := 7.5 if district.district_id == "downtown" else 7.0
		if near_axis <= curb and absf(far_axis - (curb + 1.8)) <= 1.35:
			return true
		if asphalt:
			continue
		if near_axis >= curb - 0.15 and near_axis <= curb + 3.6:
			return true
		if district.architectural_style in PLAZA_STYLES and near_axis > curb + 3.6 and far_axis <= half_span * 0.88:
			return true
	return asphalt and not _graph.find_nearest_crosswalk(floor_pos, 1.5).is_empty()


func _ped_hazard(pos: Vector3, live: bool) -> String:
	if not pos.is_finite():
		return "nonfinite"
	var hit := _floor_at(pos)
	if hit.is_empty():
		return "no_floor"
	var point := hit["position"] as Vector3
	# The old plaza rectangle included bare grass and terrain under visible paving.
	if _site == "downtown" and not (hit["collider"] as Node).has_meta(&"sidewalk"):
		return "off_sidewalk"
	if live and (pos.y - point.y < -0.16 or pos.y - point.y > 0.35):
		return "ground_clearance"
	if WorldRegistry.get_water_level_at(point) > point.y + 0.03:
		return "water"
	# Inset from the 0.34 m collision radius so brushing a wall is allowed.
	_torso.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.95)
	if not _world.direct_space_state.intersect_shape(_torso, 1).is_empty():
		return "obstacle"
	var asphalt := _asphalt(hit)
	if not _walk_zone(point, asphalt):
		return "carriageway" if asphalt else "field"
	return ""


func _observe_ped(ped: PedestrianAgent) -> void:
	var pos := ped.global_position
	var id := ped.get_instance_id()
	var prev: Dictionary = _ped_tracks.get(id, {})
	var fresh: bool = prev.is_empty() or prev["home"] != ped._home
	# Distant patrols keep walking with their own collider disabled. Probe their
	# feet and plans too, but require visible rigs only at full detail.
	_ped_samples[0 if ped._ai_lod == 0 else 1] += 1
	if ped._ai_lod == 0 and (not is_instance_valid(ped._visual) or not ped._visual.is_visible_in_tree()):
		_issue("pedestrian.visual", "Missing civilian visual", ped)
	var hazard := _ped_hazard(pos, true)
	if not hazard.is_empty():
		_issue("pedestrian." + hazard, "Unsafe live patrol position", ped, {"lod": ped._ai_lod})
	if fresh:
		var spawn_hazard := _ped_hazard(ped._home, false)
		if not spawn_hazard.is_empty():
			_issue("pedestrian.spawn_" + spawn_hazard, "Unsafe spawn", ped, {"home": str(ped._home)})
	elif int(prev["tick"]) == _tick - STEP:
		var travel := (pos - (prev["pos"] as Vector3)) * Vector3(1, 0, 1)
		if travel.length() > 0.05 and travel.length() < 0.75:
			_walking += 1
	if fresh or prev["target"] != ped._target:
		_probe_path(ped)
	_ped_tracks[id] = {"tick": _tick, "pos": pos, "home": ped._home, "target": ped._target}


func _probe_path(ped: PedestrianAgent) -> void:
	# This controller walks straight toward _target. Sample the entire chord,
	# including the destination, even when the visit ends before it gets there.
	var origin := ped.global_position
	var target := ped._target
	var length := origin.distance_to(target)
	if not is_finite(length) or length > 100.0:
		_issue("pedestrian.target", "Invalid local patrol destination", ped, {"target": str(target)})
		return
	_paths += 1
	if length > 0.01:
		var offset := Vector3.UP * 0.95
		var ray := PhysicsRayQueryParameters3D.create(origin + offset, target + offset, PhysicsLayers.STATIC)
		var hit := _world.direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			_issue("pedestrian.path_wall", "Patrol route passes through a solid barrier", ped,
					{"target": str(target), "obstruction": str(hit["position"])})
	var steps := maxi(1, ceili(length))
	for i: int in range(steps, 0, -1):
		var point := origin.lerp(target, float(i) / float(steps))
		var hazard := _ped_hazard(point, false)
		if not hazard.is_empty():
			_issue("pedestrian.path_" + hazard, "Unsafe patrol segment", ped,
					{"target": str(target), "obstruction": str(point)})
			return


func _visual_nose(car: TrafficAgent3D) -> Vector3:
	var visual := car._visual
	if not is_instance_valid(visual) or not visual.is_visible_in_tree():
		return Vector3.ZERO
	if car._used_glb:
		# attach_static_visuals parents the body first, then the stock wheels.
		if visual.get_child_count() == 0:
			return Vector3.ZERO
		var body := visual.get_child(0) as Node3D
		if body == null or not body.is_visible_in_tree():
			return Vector3.ZERO
		return Fleet.visual_forward(body, car.model_id)
	# CarMesh records actual steering hubs on its procedural fallback.
	var hubs: Array = visual.get_meta(&"front_wheels", [])
	if hubs.size() < 2:
		return Vector3.ZERO
	var front := ((hubs[0] as Node3D).global_position + (hubs[1] as Node3D).global_position) * 0.5
	return ((front - visual.global_position) * Vector3(1, 0, 1)).normalized()


func _probe_near_meshes(car: TrafficAgent3D) -> void:
	# Traffic wheels have a 120 m cutoff and 18 m hysteresis. Leave room for
	# long vehicles. Probe the geometry that is supposed to be visible up close.
	if car._ai_lod != 0 or car.global_position.distance_to(_camera.global_position) > 95.0:
		return
	var visual := car._visual
	var wheels: Array[Node3D] = []
	var expected := 4
	if car._used_glb:
		var entry := VehicleVisuals.load_vehicle_entry(car.model_id)
		var sockets: Dictionary = entry.get("wheel_sockets", {})
		expected = maxi(expected, sockets.size())
		var hull := Fleet._bounds(visual.get_child(0) as Node3D, car)
		if not hull.has_volume() or hull.position.y < -0.15:
			_issue("traffic.hull", "Missing traffic hull or hull hangs below wheel contact", car,
					{"bottom_m": hull.position.y})
		for i: int in range(1, visual.get_child_count()):
			wheels.append(visual.get_child(i) as Node3D)
	else:
		# CarMesh exposes four bare hub nodes alongside its body mesh instances.
		for child: Node in visual.get_children():
			if child is Node3D and not child is MeshInstance3D:
				wheels.append(child as Node3D)
	if wheels.size() != expected:
		_issue("traffic.wheel_count", "Incomplete wheel assembly near the player", car,
				{"found": wheels.size(), "expected": expected})
	for wheel: Node3D in wheels:
		var box := Fleet._bounds(wheel, car)
		if not box.has_volume() or box.size.y < 0.25:
			_issue("traffic.wheel_mesh", "Missing, hidden or collapsed traffic wheel", car)
			continue
		_near_wheels += 1
		var contact := box.get_center()
		contact.y = box.position.y
		var foot := car.to_global(contact)
		var hit := _floor_at(foot)
		if hit.is_empty():
			_issue("traffic.wheel_support", "Wheel has no physical support", car, {"wheel": str(foot)})
			continue
		var gap := foot.y - (hit["position"] as Vector3).y
		if gap < -0.16 or gap > 0.35:
			_issue("traffic.wheel_clip", "Traffic tire clips into or floats above the deck", car,
					{"wheel": str(foot), "gap_m": gap})


func _observe_car(car: TrafficAgent3D) -> void:
	var pos := car.global_position
	if not pos.is_finite():
		_issue("traffic.nonfinite", "Nonfinite traffic transform", car)
		return
	var nose := _visual_nose(car)
	if not nose.is_finite() or nose.length_squared() < 0.5:
		_issue("traffic.visual", "Missing or incomplete traffic body or wheels", car)
		return
	if nose.dot(car.global_basis.z.normalized()) < 0.90:
		_issue("traffic.backwards", "Model faces away from traffic controller forward", car, {"nose": str(nose)})
	_probe_near_meshes(car)
	var id := car.get_instance_id()
	var visual_id := car._visual.get_instance_id()
	var prev: Dictionary = _car_tracks.get(id, {})
	if int(prev.get("tick", -1)) == _tick - STEP and int(prev["visual"]) == visual_id:
		# A released pool slot gets a new visual. Ignore that teleport, never use reported speed.
		var delta_pos := pos - (prev["pos"] as Vector3)
		var travel := delta_pos * Vector3(1, 0, 1)
		if delta_pos.length() > 3.5:
			_issue("traffic.jump", "Traffic moved over 3.5 m in 0.1 s", car, {"delta": str(delta_pos)})
		elif travel.length() > 0.35:
			_driving += 1
			if nose.dot(travel.normalized()) < 0.5:
				_issue("traffic.motion", "Traffic slides sideways or drives tail-first", car,
						{"delta": str(travel), "nose": str(nose)})
	_car_tracks[id] = {"tick": _tick, "pos": pos, "visual": visual_id}

	var hit := _floor_at(pos)
	if hit.is_empty() or not _asphalt(hit):
		_issue("traffic.off_road", "No solid asphalt below active traffic", car)
	else:
		var gap := pos.y - (hit["position"] as Vector3).y
		if gap < -0.14 or gap > 0.40:
			_issue("traffic.clearance", "Traffic sunk into or floating over the road", car, {"gap_m": gap})
	_probe_lane(car, nose)


func _probe_lane(car: TrafficAgent3D, nose: Vector3) -> void:
	var edge := _graph.edges.get(car._edge_id) as RoadGraph.RoadEdge
	if edge == null or car._dir not in [-1, 1] or (edge.one_way and car._dir < 0):
		_issue("traffic.route", "Invalid road edge or travel direction", car)
		return
	var points := car.lane_points if car._in_junction else TrafficDirector.get_edge_lane(edge, car._dir)
	var pos := car.global_position
	var best := INF
	var center := Vector3.ZERO
	var direction := Vector3.ZERO
	for i: int in range(points.size() - 1):
		var tangent := points[i + 1] - points[i]
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			continue
		var t := clampf((pos - points[i]).dot(tangent) / tangent.length_squared(), 0.0, 1.0)
		var sample := points[i].lerp(points[i + 1], t)
		var distance := ((pos - sample) * Vector3(1, 0, 1)).length()
		if distance < best:
			best = distance
			center = sample
			direction = tangent.normalized()
	if not is_finite(best):
		_issue("traffic.lane", "No usable directed lane segments", car)
		return
	# A turn can cut a corner, and the controller switches edges up to 4.5 m early.
	var near_turn := car._in_junction or center.distance_to(points[0]) < 5.0 or center.distance_to(points[-1]) < 5.0
	var tolerance := 5.0 if near_turn else edge.lane_width * 0.5 + 0.45
	if best > tolerance:
		_issue("traffic.lane", "Traffic left its assigned lane", car, {"offset_m": best, "allowed_m": tolerance})
	if absf(pos.y - center.y) > 0.85:
		_issue("traffic.deck", "Traffic left the height of its assigned road", car, {"lane_position": str(center)})
	if not near_turn and nose.dot(direction) < -0.25:
		_issue("traffic.wrong_way", "Model faces against the directed lane", car, {"lane": str(direction), "nose": str(nose)})
