class_name DowntownTrip
extends RefCounted
## One instance per current walker, shared geometry per district generation.
## Direction is +1 from A to B and -1 from B to A. Both lanes use A-first indices.
const LANE := 0.75
const FOOT := Vector3.UP * 0.03
const FLAT := Vector3(1.0, 0.0, 1.0)


class Lane extends RefCounted:
	var points := PackedVector3Array()
	var lengths := PackedFloat32Array([0.0])

	func _init(path: PackedVector3Array, side: float) -> void:
		points = path.duplicate()
		for i in range(1, path.size()-1):
			var u := (path[i]-path[i-1]).cross(Vector3.UP).normalized()
			var v := (path[i+1]-path[i]).cross(Vector3.UP).normalized()
			points[i] += (u+v) * (side / (1.0 + u.dot(v)))
		for i in range(1, points.size()):
			lengths.append(lengths[-1] + points[i-1].distance_to(points[i]))

	func at(distance: float, i: int) -> Vector3:
		# The caller is already on i. Consume overflow only at a shared vertex.
		while i > 0 and distance < lengths[i]:
			i -= 1
		while i+2 < points.size() and distance > lengths[i+1]:
			i += 1
		var t := inverse_lerp(lengths[i], lengths[i+1], distance)
		return points[i].lerp(points[i+1], clampf(t, 0.0, 1.0))


class Site extends RefCounted:
	var generation: int
	var root: Node3D
	var pavement: StaticBody3D
	var deck: StaticBody3D
	var bounds: AABB
	var profiles: Array[PackedVector3Array] = []
	var lanes: Array[Lane] = []
	var quay_floor: StaticBody3D
	var corners := PackedVector3Array()
	var next_upper: Array[bool] = [true, true]

	func _init(chunk: DistrictChunk3D, walk: Node3D) -> void:
		generation = walk.get_instance_id()
		root = walk
		pavement = walk.get_node_or_null(^"Promenade") as StaticBody3D
		deck = walk.get_node_or_null(^"UpperWalk") as StaticBody3D
		for key: StringName in [&"ground", &"upper"]:
			var local: PackedVector3Array = walk.get_meta(key)
			var path := chunk.global_transform * local
			profiles.append(path)
			lanes.append(Lane.new(path, LANE))
			lanes.append(Lane.new(path, -LANE))
			if key == &"ground":
				bounds = AABB(path[0], Vector3.ZERO)
				for point in path:
					bounds = bounds.expand(point)
				bounds = bounds.grow(2.6)
			else:
				for point in path:
					bounds = bounds.expand(point + Vector3.UP)

		# Only the quay belonging to this published generation can supply turns.
		var parent := walk.get_parent()
		var quay := parent.get_node_or_null(^"SugarQuay") if parent != null else null
		if quay != null:
			var lines: Array = quay.get_meta(&"segments", [])
			quay_floor = quay.get_node_or_null(^"QuayFloor") as StaticBody3D
			if lines.size() == 3 and lines[0].size() == 2:
				for i in 2:
					var arm: PackedVector3Array = lines[i+1]
					var end := profiles[0][0 if i == 0 else -1]
					if arm.size() != 2 or not arm[0].is_equal_approx(lines[0][i]) or not arm[1].is_equal_approx(end):
						corners.clear()
						break
					corners.append(arm[0])

	func has_quay() -> bool:
		return corners.size() == 2 and live() and _present(quay_floor) and _present(quay_floor.get_parent()) \
				and quay_floor.get_parent().get_parent() == root.get_parent()


	func live() -> bool:
		# A detached or queued deck must invalidate far travel before the next step.
		return _present(root) and _present(root.get_parent()) and _present(pavement) and _present(deck) \
				and pavement.get_parent() == root and deck.get_parent() == root

	static func _present(value: Variant) -> bool:
		if not is_instance_valid(value):
			return false
		var node := value as Node
		return node.is_inside_tree() and not node.is_queued_for_deletion()

	func spawn(attempt: int, focus: Vector3, minimum: float, maximum: float) -> Vector3:
		if attempt < 0 or attempt >= 2 or not live():
			return Vector3.INF
		var end := lanes[0].points[0 if attempt == 0 else -1]
		var d := focus.distance_to(end)
		return end if d >= minimum and d <= maximum else Vector3.INF


static var _live: Site


static func publish(chunk: DistrictChunk3D, walk: Node3D) -> void:
	if not is_instance_valid(walk) or walk.is_queued_for_deletion():
		return
	# Re-publication of this root must not reset lane alternation or double-connect.
	if _live != null and _live.generation == walk.get_instance_id() and _live.live():
		return
	_live = Site.new(chunk, walk)
	# When the previous generated root leaves, it must not clear a newer site.
	var forget := _forget.bind(_live.generation)
	if not walk.tree_exiting.is_connected(forget):
		walk.tree_exiting.connect(forget, CONNECT_ONE_SHOT)


static func _forget(id: int) -> void:
	if _live != null and _live.generation == id:
		_live = null


static func spawn_point(attempt: int, focus: Vector3, minimum: float, maximum: float) -> Vector3:
	return _live.spawn(attempt, focus, minimum, maximum) if _live != null else Vector3.INF


static func in_site(p: Vector3) -> bool:
	return _live != null and _live.bounds.has_point(p) and _live.live()


static func at_landing(p: Vector3) -> bool:
	if not in_site(p):
		return false
	var line := _live.lanes[0].points
	return p.distance_squared_to(line[0]) <= 1.0 or p.distance_squared_to(line[-1]) <= 1.0


## Ordinary patrol stops 2 m early. At right-angle turns stay inside the
## existing 0.8 m floor corridor before switching to the perpendicular arm.
static func closing_quay_turn(target: Vector3, distance_sq: float) -> bool:
	if _live == null or distance_sq < 0.36 or _live.corners.size() != 2:
		return false
	# Generic patrol keeps the current foot height, up to a few cm above paving.
	var line := _live.profiles[0]
	if absf(target.y - line[0].y) > 0.20:
		return false
	target.y = line[0].y
	for i in 2:
		if target.is_equal_approx(line[0 if i == 0 else -1]) or target.is_equal_approx(_live.corners[i]):
			return _live.has_quay()
	return false


## Called after ordinary schedule priority and trip entry. Take one straight
## leg at a time. The next decision is made on the corner, never across grass.
static func try_quay_turn(a: PedestrianAgent) -> bool:
	var site_now := _live
	if site_now == null or site_now.corners.size() != 2 or not a.is_civilian or a._state != PedestrianAgent.PedState.PATROL:
		return false
	if a._walk_trip != null or a._activity != null or a.on_crossing() or a.role == &"airfield_military":
		return false
	var pos := a.global_position
	if absf(pos.z - site_now.corners[0].z) > 0.7 and absf(pos.z - site_now.corners[1].z) > 0.7:
		return false
	for i in 2:
		var landing := site_now.profiles[0][0 if i == 0 else -1]
		var corner := site_now.corners[i]
		var goal: Vector3
		if pos.distance_squared_to(landing) < 0.49 and a._walk_ready_at > a._anim_elapsed_total:
			goal = corner
		elif pos.distance_squared_to(corner) < 0.49:
			# Let returning walkers take a turn down the promenade too.
			goal = landing if a.rng.randf() < 0.5 else corner.move_toward(site_now.corners[1-i], 18.0)
		else:
			continue
		if not site_now.has_quay() or a._memory_active() or a._beach != null or PedestrianManager.LocalSchedules.id_for(a) != &"":
			return false
		if not a._is_walkable_target(goal) or not a._clear_patrol_path(goal):
			return false
		a._target = goal
		return true
	return false


var site: Site
var generation: int
var upper: bool
var direction: int
var lane: Lane
var segment: int
var progress: float
var turned := false
var fleeing := false


static func try_enter(a: PedestrianAgent) -> bool:
	var current := _live
	if current == null or a._walk_ready_at > a._anim_elapsed_total or not at_landing(a.global_position):
		return false
	if not a.is_civilian or a._walk_trip != null or a._state != PedestrianAgent.PedState.PATROL:
		return false
	if a._activity != null or a.on_crossing() or a._memory_active() or a._beach != null:
		return false
	if a.role == &"airfield_military" or PedestrianManager.LocalSchedules.id_for(a) != &"":
		return false
	var line := current.lanes[0].points
	var first := a.global_position.distance_squared_to(line[0]) <= 1.0
	var floor_pt := WorldRegistry.walk_floor(a.global_position)
	if not floor_pt.is_finite() or absf(floor_pt.y-line[0].y) > 0.05 or absf(floor_pt.y-a.global_position.y) > 0.20:
		return false
	var trip := DowntownTrip.new()
	trip.site = current
	trip.generation = current.generation
	var end := 0 if first else 1
	trip.upper = current.next_upper[end]
	current.next_upper[end] = not trip.upper
	trip.direction = 1 if first else -1
	trip.lane = current.lanes[(2 if trip.upper else 0)+end]
	trip.segment = 0 if first else trip.lane.points.size()-2
	trip.progress = 0.0 if first else trip.lane.lengths[-1]
	a._walk_trip = trip
	a._target = trip.lane.at(trip.progress+trip.direction*1.5, trip.segment)
	return true


func attached() -> bool:
	var current := _live
	if current == null or not current.live():
		return false
	if current.generation != generation:
		# Do this comparison once on rebuild, never in the ordinary movement loop.
		if current.profiles != site.profiles:
			return false
		site = current
		generation = current.generation
		lane = site.lanes[(2 if upper else 0)+(1 if direction < 0 else 0)]
	return true


func _seek(distance: float) -> void:
	progress = clampf(distance, 0.0, lane.lengths[-1])
	while segment > 0 and progress < lane.lengths[segment]:
		segment -= 1
	while segment+2 < lane.points.size() and progress > lane.lengths[segment+1]:
		segment += 1


func advance(meters: float) -> Vector3:
	if not is_finite(meters) or meters < 0.0 or not attached():
		return Vector3.INF
	_seek(progress + direction * meters)
	return lane.at(progress, segment)


func _reverse() -> void:
	var t := inverse_lerp(lane.lengths[segment], lane.lengths[segment+1], progress)
	direction = -direction
	lane = site.lanes[(2 if upper else 0)+(1 if direction < 0 else 0)]
	progress = lerpf(lane.lengths[segment], lane.lengths[segment+1], t)


func blocked() -> void:
	# Prefer the closer end. A second obstruction can put it out of reach.
	var nearest := -1 if progress < lane.lengths[-1]*0.5 else 1
	if turned or nearest != direction:
		_reverse()
	turned = true


func _exit(a: PedestrianAgent) -> void:
	# Only unscheduled travellers arrive here. Start a new ordinary patrol on
	# this landing without extending the global 70 m roaming limit.
	a._home = lane.points[-1 if direction > 0 else 0]
	a._walk_ready_at = a._anim_elapsed_total + 2.0
	DowntownWalk.clear(a)
	a._m_dir = Vector3.ZERO
	a._m_spd = 0.0
	a._stuck_t = 0.0


## Reconcile progress against the actual body after slide, including the last
## near tick before a far update. Never project onto an unrelated segment.
func follow_body(pos: Vector3) -> void:
	var start := lane.points[segment]
	var delta := (lane.points[segment+1]-start) * FLAT
	var t := clampf((pos-start).dot(delta) / delta.length_squared(), 0.0, 1.0)
	var here := lerpf(lane.lengths[segment], lane.lengths[segment+1], t)
	var next := segment+1 if direction > 0 else segment
	if absf(lane.lengths[next]-here) < 0.35 and next > 0 and next < lane.points.size()-1:
		here = lane.lengths[next] + direction*0.01
	_seek(here)


func on_level(pos: Vector3) -> bool:
	var local := pos - lane.at(progress, segment)
	return absf(local.y) < 0.65 and (local*FLAT).length_squared() < 3.0*3.0


func limit_steering(a: PedestrianAgent, dir: Vector3, meters: float) -> Vector3:
	# Allow body separation and sidestepping, but catch a dodge out of the corridor.
	var desired := lane.at(progress + direction*meters, segment)
	var error := (a.global_position+dir*meters-desired)*FLAT
	if error.length_squared() < 0.47*0.47:
		return dir
	return ((desired-a.global_position)*FLAT + error.limit_length(0.47)).normalized()


func steer(a: PedestrianAgent, near: bool) -> bool:
	var end := lane.points[-1 if direction > 0 else 0]
	if a.global_position.distance_squared_to(end) < 0.36:
		_exit(a)
		return near
	if a._flee_timer > 0.0 and not fleeing:
		var ahead := (lane.points[segment+1]-lane.points[segment])*direction
		if ahead.dot(a.global_position-a._flee_from) < 0.0:
			_reverse()
	fleeing = a._flee_timer > 0.0
	a._target = lane.at(progress + direction*1.05, segment)
	a._m_dir = (a._target-a.global_position)*FLAT
	return true


func step_far(a: PedestrianAgent, meters: float, dt: float) -> bool:
	var previous := lane.at(progress, segment)
	var next := DowntownWalk.advance(a, meters)
	if not next.is_finite():
		return false
	# Ease any lateral displacement from live avoidance back to the same lane.
	var error := ((a.global_position-previous)*FLAT).move_toward(Vector3.ZERO, meters)
	a.global_position = next + error + FOOT
	if a._dog != null and a._dog.visible:
		a._dog.follow(a, true, dt)
	if (direction < 0 and progress <= 0.0) or (direction > 0 and progress >= lane.lengths[-1]):
		_exit(a)
	return true
