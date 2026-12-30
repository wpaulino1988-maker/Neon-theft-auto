extends RefCounted
## Plans reachable routine goals and checks walking routes for the active crowd.


## A routine goal for this walker now (RoutinePlanner), resolved to a reachable spot near
## home, or null when the goal is a plain stroll or no spot fits.
static func make_activity(mgr: PedestrianManager, ped: PedestrianAgent) -> PedActivity:
	var district := PedestrianManager.district_id_at(ped._home)
	var hour := GameSession.time_hours
	var goal := RoutinePlanner.next_goal(ped.role, hour, district, ped.rng.randi())
	var kind: StringName = goal["kind"]
	if kind == &"walk" or kind == &"go_home":
		return null
	var fair := not mgr._raining and mgr._storm < 0.15
	if kind == &"fish" and (not fair or hour < 5.0 or hour >= 20.5):
		return null
	if kind == &"garden" and (not fair or hour < 6.0 or hour >= 19.0):
		return null
	if kind == &"busk" and not fair:
		return null
	var poi: StringName = goal["poi"]
	if poi == &"none":
		var face := Vector3(sin(ped.rotation.y), 0.0, cos(ped.rotation.y))
		return PedActivity.make(kind, ped.global_position, face, float(goal["dwell_s"]))
	var try_pois: Array[StringName] = [poi]
	if kind == &"photo":
		try_pois = [&"tourist_spot", &"fountain", &"quay"]
	elif kind == &"fish":
		try_pois = [&"angler", &"quay"]
	var spot: Array = []
	var used_poi: StringName = poi
	for p_kind in try_pois:
		spot = resolve_spot(mgr, p_kind, ped.global_position, ped._home, ped.rng)
		if not spot.is_empty():
			used_poi = p_kind
			break
	# Highlands visitors can photograph a safe local viewpoint where no
	# registered tourist landmark exists. Keep the same path checks as POIs.
	if spot.is_empty() and kind == &"photo" and district == "highlands" and fair and hour >= 5.0 and hour < 20.0:
		spot = _highlands_photo_spot(mgr, ped.global_position, ped._home, ped.rng)
	if spot.is_empty():
		mgr.activity_unavailable.emit(&"no_spot")
		return null
	var pos := spot[0] as Vector3
	var face_dir := spot[1] as Vector3
	if kind == &"window_shop" and not ShopHours.open_at(ShopHours.kind_near(pos, 40.0), hour):
		return null
	var slot := 0
	if kind == &"use_atm" or kind == &"use_vending":
		var claim := PedPoi.claim_slot(used_poi, pos, face_dir, ped.get_instance_id(), 2)
		if not bool(claim.get("ok", false)):
			mgr.activity_unavailable.emit(&"queue_full")
			return null
		var qpos := claim["pos"] as Vector3
		var qfloor := WorldRegistry.walk_floor(Vector3(qpos.x, pos.y, qpos.z))
		if not qfloor.is_finite() or WorldRegistry.is_point_on_road(qfloor, 0.2):
			PedPoi.release_slot(ped.get_instance_id())
			mgr.activity_unavailable.emit(&"unsafe_slot")
			return null
		pos = qfloor
		slot = int(claim["slot"])
	return PedActivity.make(kind, pos, face_dir, float(goal["dwell_s"]), slot)


## A nearby dry viewpoint for visitors where there is no registered landmark.
static func _highlands_photo_spot(mgr: PedestrianManager, from: Vector3, home: Vector3, rng: RandomNumberGenerator) -> Array:
	for _attempt in 8:
		var angle := rng.randf_range(0.0, TAU)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var probe := from + direction * rng.randf_range(5.0, 16.0)
		var floor_pt := WorldRegistry.walk_floor(Vector3(probe.x, WorldRegistry.get_terrain_height(probe.x, probe.z) + 0.3, probe.z))
		if not floor_pt.is_finite() or floor_pt.distance_to(home) > PedestrianManager.GOAL_SEARCH_M:
			continue
		if WorldRegistry.is_point_on_road(floor_pt, 0.6) or not _safe_inland_leg(mgr, from, floor_pt):
			continue
		return [floor_pt, direction]
	return []


## Check the whole short leg against public ground and static obstacles.
static func _safe_inland_leg(mgr: PedestrianManager, from: Vector3, dest: Vector3) -> bool:
	var district := PedestrianManager.district_id_at(from)
	if district not in ["highlands", "airfield"] or PedestrianManager._crosses_road(from, dest):
		return false
	if not PedestrianAgent.has_patrol_clearance(mgr.get_world_3d(), from, dest):
		return false
	var steps := maxi(1, ceili(from.distance_to(dest) / 1.5))
	for i in range(1, steps + 1):
		var sample := from.lerp(dest, float(i) / steps)
		if PedestrianManager.district_id_at(sample) != district or not WorldRegistry.walk_floor(sample + Vector3.UP * 0.3).is_finite():
			return false
	return true


## Return to a nearby public walking leg after an airfield transit wait.
static func airfield_departure(mgr: PedestrianManager, ped: PedestrianAgent) -> Vector3:
	var from := ped.global_position
	if PedestrianManager.district_id_at(from) != "airfield":
		return Vector3.INF
	var home_distance := from.distance_to(ped._home)
	if home_distance > 3.0 and home_distance <= 18.0 and not WorldRegistry.is_point_on_road(ped._home, 0.6) and _safe_inland_leg(mgr, from, ped._home):
		return ped._home
	for dx: float in [5.0, -5.0, 8.0, -8.0, 12.0, -12.0]:
		var x := from.x + dx
		var z := from.z
		var floor_pt := WorldRegistry.walk_floor(Vector3(x, WorldRegistry.get_terrain_height(x, z) + 0.3, z))
		if not floor_pt.is_finite() or WorldRegistry.is_point_on_road(floor_pt, 0.6):
			continue
		if _safe_inland_leg(mgr, from, floor_pt):
			return floor_pt
	return Vector3.INF


## [pos, face] of a spot of this type near from, on paved ground off the road, reachable
## without crossing a road, within GOAL_SEARCH_M of home. [] when none.
static func resolve_spot(mgr: PedestrianManager, poi: StringName, from: Vector3, home: Vector3, rng: RandomNumberGenerator) -> Array:
	var cands := PedPoi.spots_near(poi, home, PedestrianManager.GOAL_SEARCH_M)
	if cands.is_empty() and poi == &"bus_shelter":
		return _kerb_wait_spot(mgr, from, home, rng) # most stops are a sign at the kerb, not a shelter
	if cands.is_empty():
		return []
	cands.sort_custom(func(x: Array, y: Array) -> bool:
		return (x[0] as Vector3).distance_squared_to(from) < (y[0] as Vector3).distance_squared_to(from))
	var n := mini(PedestrianManager.GOAL_SPOT_PICK, cands.size())
	var start := rng.randi() % n
	for k in n:
		var c: Array = cands[(start + k) % n]
		var p := c[0] as Vector3
		var floor_pt := WorldRegistry.walk_floor(Vector3(p.x, from.y, p.z))
		if not floor_pt.is_finite():
			floor_pt = WorldRegistry.walk_floor(p + Vector3.UP * 0.3)
		if not floor_pt.is_finite() or WorldRegistry.is_point_on_road(floor_pt, 0.3):
			continue
		if PedestrianManager._crosses_road(from, floor_pt):
			continue
		if PedestrianManager.district_id_at(from) in ["highlands", "airfield"]:
			if not _safe_inland_leg(mgr, from, floor_pt):
				continue
		elif not PedestrianAgent.has_patrol_clearance(mgr.get_world_3d(), from, floor_pt):
			continue
		return [floor_pt, c[1]]
	return _kerb_wait_spot(mgr, from, home, rng) if poi == &"bus_shelter" and PedestrianManager.district_id_at(from) == "airfield" else []


## A spot at the road side of a nearby sidewalk, facing the road (waiting for a bus or a ride).
static func _kerb_wait_spot(mgr: PedestrianManager, from: Vector3, home: Vector3, rng: RandomNumberGenerator) -> Array:
	for _try in 3:
		var ang := rng.randf_range(0.0, TAU)
		var probe := from + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(8.0, 30.0)
		var sw := WorldRegistry.nearest_sidewalk(probe, 20.0)
		if sw.is_empty():
			continue
		var p := WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.3)
		if not p.is_finite() or Vector2(p.x - home.x, p.z - home.z).length() > PedestrianManager.GOAL_SEARCH_M:
			continue
		if PedestrianManager._crosses_road(from, p) or WorldRegistry.is_point_on_road(p, 0.3):
			continue
		if PedestrianManager.district_id_at(from) == "airfield":
			if not _safe_inland_leg(mgr, from, p):
				continue
		elif not PedestrianAgent.has_patrol_clearance(mgr.get_world_3d(), from, p):
			continue
		for k in 8:
			var d := Vector3(cos(TAU * k / 8.0), 0.0, sin(TAU * k / 8.0))
			if WorldRegistry.is_point_on_road(p + d * 3.5, 0.0):
				return [p, d]
	# South Haul's public verge has no continuous urban sidewalk. Search
	# beside the road on the public side and validate the entire walking leg.
	if PedestrianManager.district_id_at(from) == "airfield":
		for dx: float in [0.0, -3.0, 3.0, -6.0, 6.0, -9.0, 9.0]:
			for z: float in [436.0, 437.0]:
				var x := clampf(home.x, -510.0, -465.0) + dx
				var p := WorldRegistry.walk_floor(Vector3(x, WorldRegistry.get_terrain_height(x, z) + 0.3, z))
				if not p.is_finite() or p.distance_to(home) > PedestrianManager.GOAL_SEARCH_M or WorldRegistry.is_point_on_road(p, 0.6):
					continue
				if p.distance_squared_to(from) <= 4.0:
					continue
				var occupied := false
				for walker in mgr._peds:
					if not is_instance_valid(walker):
						continue
					if walker.global_position.distance_squared_to(p) < 2.25 or (walker._activity != null and walker._activity.spot.distance_squared_to(p) < 2.25):
						occupied = true
						break
				if occupied:
					continue
				if not _safe_inland_leg(mgr, from, p) or not WorldRegistry.is_point_on_road(p + Vector3(0.0, 0.0, -3.5), 0.0):
					continue
				return [p, Vector3(0.0, 0.0, -1.0)]
	return []
