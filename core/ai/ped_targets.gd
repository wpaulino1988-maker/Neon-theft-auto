extends RefCounted
## Choose a patrol, crossing, activity or sidewalk destination. The agent owns the plan.

const SHORT_BEAT_M := 7.0
const STAND_GUARD_SHARE := 0.75


static func pick_next_target(a: PedestrianAgent) -> void:
	a._end_crossing()
	a._end_activity()
	if a._walk_trip != null:
		return
	var local_goal: Vector3 = PedestrianManager.current.local_target(a) if PedestrianManager.current != null else Vector3.INF
	if local_goal.is_finite():
		a._target = local_goal
		return
	if a.role == &"airfield_military":
		# Patrol the public gate line rather than crossing South Haul.
		# Try a shorter leg at either end or when a parked car blocks the route.
		var toward := 1.0 if a.global_position.x <= a._home.x else -1.0
		for offset: float in [10.0, 5.0, -10.0, -5.0, 0.0]:
			var post := a._home + Vector3.RIGHT * (toward * offset)
			if post.x < -538.0 or post.x > -422.0 or a.global_position.distance_to(post) < 2.5:
				continue
			var goal := WorldRegistry.walk_floor(post)
			if goal.is_finite() and not WorldRegistry.crosses_restricted_airfield(a.global_position, goal) and a._clear_patrol_path(goal):
				a._target = goal
				# By the gate the line is only a few metres long: he mostly stands there and
				# watches the road, or he would pace up and down on the spot.
				if a.global_position.distance_to(goal) < SHORT_BEAT_M and a.rng.randf() < STAND_GUARD_SHARE:
					a._target = a.global_position
					a._activity = PedActivity.make(&"stand_guard", a.global_position, Vector3.FORWARD, a.rng.randf_range(12.0, 25.0))
				return
		a._target = a.global_position
		return
	if PedestrianManager.behaviour_on and DowntownWalk.try_enter(a):
		return
	if PedestrianManager.behaviour_on and DowntownTrip.try_quay_turn(a):
		return
	# Sometimes cross the street, at a light or all-way-stop crosswalk (near walkers only).
	var may_cross := a.is_civilian and a._ai_lod == 0 and WorldRegistry.road_graph != null and PedestrianManager.behaviour_on
	if may_cross and a.rng.randf() < PedCrossing.CROSS_CHANCE:
		var pl := PedCrossing.plan(a.global_position, WorldRegistry.road_graph as RoadGraph, a.rng)
		if not pl.is_empty():
			if a._clear_patrol_path(pl["kerb_a"] as Vector3):
				a._begin_crossing(pl)
				return
	# A routine goal: wait at a stop, lean by a bench, chat, look in a shop window...
	if a.is_civilian and PedestrianManager.current != null and PedestrianManager.behaviour_on and a.rng.randf() < PedestrianAgent.GOAL_CHANCE:
		var act := PedestrianManager.current.make_activity(a)
		if act != null:
			a._activity = act
			a._target = act.spot
			return
	# Near a road, walk along its sidewalk; elsewhere (parks, plazas) wander.
	for _sw_try: int in range(3):
		var along: float = a.rng.randf_range(12.0, 38.0) * (1.0 if a.rng.randf() < 0.5 else -1.0)
		var sw: Dictionary = WorldRegistry.sidewalk_walk_target(a.global_position, along, 40.0)
		if sw.is_empty():
			break
		var sp: Vector3 = sw["point"]
		# A sidewalk line well above or below us is a bridge deck or an underpass:
		# following it at our own height walked pedestrians off bridge ends into the
		# river. Stay on dry, built-up ground near home.
		if absf(sp.y - a.global_position.y) > 1.5 or not a._is_walkable_target(sp):
			continue
		sp.y = a.global_position.y
		if WorldRegistry.is_point_on_road(sp, 0.6):
			continue
		if WorldRegistry.is_segment_crossing_road(a.global_position, sp, 0.6, 4):
			# Across the street: only on a quiet street outside the city, now and then.
			if may_cross:
				var mb := PedCrossing.plan_midblock(a.global_position, sp, PedestrianManager.district_id_at(a.global_position), a.rng)
				if not mb.is_empty():
					a._begin_crossing(mb)
					return
			continue
		if not a._clear_patrol_path(sp):
			continue
		a._target = sp
		return
	for _attempt: int in range(10):
		var ang: float = a.rng.randf_range(0.0, TAU)
		var dist: float = a.rng.randf_range(12.0, 38.0)
		var cand: Vector3 = a._home + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		cand.y = a.global_position.y
		if not a._is_walkable_target(cand):
			continue
		if WorldRegistry.is_point_on_road(cand, 1.5):
			continue
		if WorldRegistry.is_segment_crossing_road(a.global_position, cand, 1.5, 4):
			continue
		if not a._clear_patrol_path(cand): # physics queries, so last
			continue
		a._target = cand
		return
	a._target = a.global_position
