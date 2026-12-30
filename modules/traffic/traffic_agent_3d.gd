class_name TrafficAgent3D
extends TrafficBody
## Lightweight pooled spline/waypoint traffic follower extending TrafficCar.
## Features staggered 10 Hz 18m obstacle raycast, smooth braking + emissive
## brake lights, 3s player-impact hazard pause, and capped SpotLight3D LOD.

const RAY_INTERVAL_SEC := 0.1
const BRAKE_DECEL_THRESHOLD := 1.5
const HAZARD_PAUSE_SEC := 3.0
const MIN_CRUISE_MPS := 11.0
const MAX_CRUISE_MPS := 18.0
const JUNCTION_TURN_MPS := 7.5
const CURVE_SLOW_MPS := 6.0
const HONK_AFTER_SEC := 2.5
## Sprint 07 blocked-route recovery: stopped this long by something that will not move (a wreck,
## a stalled or abandoned car, a police roadblock), a car on a two-way road turns back along the
## other lane once that lane is clear. The player and pedestrians are waited for (and honked at).
const TURN_BACK_AFTER_SEC := 10.0
const TURN_BACK_RETRY_SEC := 2.0
const TURN_BACK_CLEAR_AHEAD_M := 24.0
var _turning_back := false
var _turn_back_retry_t := 0.0
var _turn_back_from: int = 0 # instance id of the obstacle being turned away from
const RECYCLE_NEAR_M := 70.0
const RECYCLE_FAR_M := 180.0

var ray_phase_offset: float = 0.0
var junctions_crossed: int = 0
var waiting_at_red_light: bool = false
## Place in a red-light queue: 1 at the light, then one more than the car ahead. 0 = not queued.
## Capped, so a closed ring of blocked cars cannot keep each other "waiting" for ever.
var red_queue_rank: int = 0
const RED_QUEUE_MAX := 12

static func queued_behind(rank_ahead: int) -> int:
	return rank_ahead + 1 if rank_ahead > 0 and rank_ahead < RED_QUEUE_MAX else 0


var _ray_accum: float = 0.0
var _hazard_pause_t: float = 0.0

var _graph: RoadGraph = null
var _edge_id: StringName = &""
var _dir: int = 1
var _in_junction: bool = false
var _next_edge_id: StringName = &""
var _next_dir: int = 1
var _next_resume_wp: int = 0
## Task 4: driver temperament, swerving from a head-on car, fleeing gunfire.
var temperament: StringName = &"average"
var _swerve_t := 0.0
var _swerve_side := 0
var swerve_offset := 0.0 # metres off the lane line (tests read this)
var flee_t := 0.0
## Node of the junction being crossed (for exit crosswalk checks).
var _junction_node_id: StringName = &""
## Turn chosen on approach to the next junction ({} = choose on entry).
var _planned_turn: Dictionary = {}
var _stop_wait_t: float = 0.0
## Waiting for a car that crosses this one's way through the junction (TrafficJunctionLogic).
var _cross_wait_t := 0.0
var _cross_check_t := 0.0
var _people_wait_t := 0.0 # on green, held only by people on the road it turns into
var _blocked_t: float = 0.0
var _honked: bool = false
var _rng := RandomNumberGenerator.new()

var _has_lane_contact := false

## Far from the player a car follows its lane over the road without the collision sums, which are
## two thirds of what a driving car costs. It still looks ahead, stops, turns and swerves as always.
const GLIDE_FROM_M := 48.0
const GLIDE_UNTIL_M := 40.0
var gliding := false # tests read this
var _glide_climb := 0.0 # metres a second, up or down to where the road is at the next look
var _glide_up := Vector3.UP # the road's tilt there
var _down: PhysicsRayQueryParameters3D = null

func reset_for_lane(pts: PackedVector3Array, closed: bool, spd_limit: float, wp_idx: int, spawn_pos: Vector3) -> void:
	var clamped_spd := clampf(spd_limit, MIN_CRUISE_MPS, MAX_CRUISE_MPS)
	# CharacterBody3D keeps its last floor normal across pool release.
	_has_lane_contact = false
	gliding = false
	rotation = Vector3.ZERO
	super.reset_for_lane(pts, closed, clamped_spd, wp_idx, spawn_pos)
	# Start parallel to the lane before the first collision recovery. A level
	# bus spawned on a grade otherwise gets pushed a metre above the road.
	if wp_idx > 0 and wp_idx < pts.size():
		var segment := pts[wp_idx] - pts[wp_idx - 1]
		rotation.x = -atan2(segment.y, Vector2(segment.x, segment.z).length())
	_graph = null
	_edge_id = &""
	_dir = 1
	_in_junction = false
	_next_edge_id = &""
	_next_dir = 1
	_next_resume_wp = 0
	_junction_node_id = &""
	_planned_turn = {}
	temperament = TrafficDriverMood.pick(_rng)
	_swerve_t = 0.0
	_swerve_side = 0
	swerve_offset = 0.0
	flee_t = 0.0
	_stop_wait_t = 0.0
	_cross_wait_t = 0.0
	_cross_check_t = 0.0
	_people_wait_t = 0.0
	_blocked_t = 0.0
	_honked = false
	if _flash_timer > 0.0:
		_flash_timer = 0.0
		_apply_headlight_level(false) # recycled mid-flash: back to the normal level
	waiting_at_red_light = false
	red_queue_rank = 0
	_ray_accum = ray_phase_offset
	_hazard_pause_t = 0.0
	_blocked = false
	_turning_back = false
	_turn_back_retry_t = 0.0
	_turn_back_from = 0
	_set_brake_lights(false)
	set_spotlight_enabled(false)


func reset_for_graph_edge(
	graph: RoadGraph,
	edge_id: StringName,
	dir: int,
	wp_idx: int,
	spawn_pos: Vector3,
	spd_limit: float
) -> void:
	if graph == null:
		return
	var edge: RoadGraph.RoadEdge = graph.edges.get(edge_id, null) as RoadGraph.RoadEdge
	if edge == null:
		return
	var pts: PackedVector3Array = TrafficDirector.get_edge_lane(edge, dir)
	if pts.size() < 2:
		return
	var safe_wp: int = clampi(wp_idx, 0, pts.size() - 1)
	reset_for_lane(pts, false, minf(spd_limit, edge.get_speed_limit_mps()), safe_wp, spawn_pos)
	_graph = graph
	_edge_id = edge_id
	_dir = dir
	_rng.seed = hash(edge_id) ^ hash(spawn_pos) ^ junctions_crossed

## Headlights at the high-beam flash level, or at the normal level for day or night. The
## beam's energy is set even while it is hidden so it never comes back at flash level.
# Zero means the sample cannot support a car. A horizontal normal can be
# parallel to the lane and collapse both the car and its child hit area.
static func _support_up(sample: Vector3) -> Vector3:
	if not sample.is_finite() or sample.length_squared() < 1.0e-8:
		return Vector3.ZERO
	var up := sample.normalized()
	return up if up.y > 0.0001 else Vector3.ZERO


# Traffic faces +Z. Keep the requested yaw on a bad floor sample.
static func _road_basis(heading: Vector3, normal: Vector3) -> Basis:
	var up := _support_up(normal)
	if up == Vector3.ZERO:
		up = Vector3.UP
	var right := up.cross(heading)
	if not right.is_finite() or right.length_squared() < 1.0e-8:
		return Basis.IDENTITY # no usable heading
	right = right.normalized()
	return Basis(right, up, right.cross(up).normalized())


# At grade breaks a bumper contact can alternate between two road triangles.
# Average support along the wheelbase, retaining banking from the floor.
func _road_normal(heading: Vector3) -> Vector3:
	var normal := get_floor_normal()
	if normal.y > 0.9998 and absf(global_basis.z.y) < 0.02 and not _in_junction:
		return normal
	var offset := heading * _body_half_len * 0.6
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = PhysicsLayers.WORLD_SOLID
	var heights := PackedFloat32Array()
	for pos: Vector3 in [global_position - offset, global_position + offset]:
		query.from = pos + Vector3.UP * 1.8
		query.to = pos - Vector3.UP * 2.2
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit["collider"].get_meta(&"surface_type", -1) != SurfaceRegistry.SurfaceType.ASPHALT:
			return normal
		heights.append(hit["position"].y)
	var tangent := (2.0 * offset + Vector3.UP * (heights[1] - heights[0])).normalized()
	var support := _support_up(tangent.cross(normal.cross(heading)))
	return normal if support == Vector3.ZERO else support


## Nobody close enough to be hit by it or to look at its wheels. Unsure means full sums.
func _may_glide() -> bool:
	var pawn := GameSession.active_pawn as Node3D
	if pawn == null or not is_instance_valid(pawn) or not _has_lane_contact or not (gliding or is_on_floor()):
		return false
	var from := GLIDE_UNTIL_M if gliding else GLIDE_FROM_M
	return pawn.global_position.distance_squared_to(global_position) > from * from


## Where the road is under both ends of the car at its next look. False where it isn't plain road.
func _read_road_ahead() -> bool:
	var heading := Vector3(global_basis.z.x, 0.0, global_basis.z.z).normalized()
	var mid := global_position + Vector3(velocity.x, 0.0, velocity.z) * RAY_INTERVAL_SEC
	var offset := heading * _body_half_len * 0.6
	var space := get_world_3d().direct_space_state
	if _down == null:
		_down = PhysicsRayQueryParameters3D.new()
		_down.collision_mask = PhysicsLayers.WORLD_SOLID
	var at := PackedVector3Array()
	var up := Vector3.ZERO
	var ends := PackedVector3Array([mid - offset, mid + offset])
	if is_heavy_vehicle:
		ends.append(mid) # a bus on the crest of a hill rests on its middle
	for pos in ends:
		_down.from = pos + Vector3.UP * 1.8
		_down.to = pos - Vector3.UP * 2.2
		var hit := space.intersect_ray(_down)
		if hit.is_empty() or hit["collider"].get_meta(&"surface_type", -1) != SurfaceRegistry.SurfaceType.ASPHALT:
			return false
		at.append(hit["position"])
		up += hit["normal"] as Vector3
	var road_y := (at[0].y + at[1].y) * 0.5
	if at.size() > 2:
		road_y = maxf(road_y, at[2].y)
	var support := _support_up((at[1] - at[0]).cross(up.cross(heading)))
	if support == Vector3.ZERO:
		return false
	_glide_climb = (road_y - global_position.y) / RAY_INTERVAL_SEC
	_glide_up = support
	return true


func _glide(to_target: Vector3, dt: float) -> void:
	var yaw := atan2(global_basis.z.x, global_basis.z.z)
	if to_target.length_squared() > 0.01:
		yaw = lerp_angle(yaw, atan2(to_target.x, to_target.z), minf(1.0, 5.5 * dt))
	var heading := Vector3(sin(yaw), 0.0, cos(yaw))
	var road := _road_basis(heading, global_basis.y.lerp(_glide_up, minf(1.0, 12.0 * dt)))
	velocity = Vector3(road.z.x * _speed, 0.0, road.z.z * _speed)
	_apply_swerve(dt)
	global_transform = Transform3D(road, global_position + Vector3(velocity.x, _glide_climb, velocity.z) * dt)
	_roll_wheels(dt, _speed)


## A car waiting at a light or in a queue has nothing to work out until it drives again, so it skips
## the road and collision sums. Not with the player near: a bump must still be felt.
const STANDS_FREE_M := 12.0
var rests := 0 # tests read this
func _stands_free() -> bool:
	if _speed > 0.0 or velocity != Vector3.ZERO or not _has_lane_contact or not (gliding or is_on_floor()) \
			or _swerve_t > 0.0 or swerve_offset != 0.0 or flee_t > 0.0:
		return false
	var pawn := GameSession.active_pawn as Node3D
	return pawn == null or not is_instance_valid(pawn) or pawn.global_position.distance_squared_to(global_position) > STANDS_FREE_M * STANDS_FREE_M


func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	if lane_points.size() < 2:
		return

	var dt := maxf(delta, 0.001)
	var prev_speed := _speed
	# A queued car looks ahead only at 10 Hz, so it keeps its place between looks.
	if red_queue_rank <= 1 or not _blocked:
		red_queue_rank = 0
	waiting_at_red_light = red_queue_rank > 0

	# Brief 3s hazard yield pause after impact with player
	if _hazard_pause_t > 0.0:
		_hazard_pause_t = maxf(0.0, _hazard_pause_t - dt)
		_speed = move_toward(_speed, 0.0, 22.0 * dt)
		velocity = Vector3.ZERO
		_set_brake_lights(true)
		return

	# Advance waypoint along assigned lane or Bezier turn polyline
	if _wp_idx >= lane_points.size():
		if not _advance_end_of_polyline():
			return

	var target := lane_points[_wp_idx]
	var to_target := target - global_position
	to_target.y = 0.0
	var reach_r: float = 2.8 if _in_junction else 4.5
	if to_target.length_squared() < reach_r * reach_r:
		_wp_idx += 1
		if _wp_idx >= lane_points.size():
			if not _advance_end_of_polyline():
				return
		target = lane_points[_wp_idx]
		to_target = target - global_position
		to_target.y = 0.0

	var desired_spd := speed_limit
	var signal_brake := false
	# Slow down for junction turns and bends instead of taking them at cruise speed
	# and swinging wide (the heading lags the waypoint at speed).
	if _in_junction:
		desired_spd = minf(desired_spd, JUNCTION_TURN_MPS)
		var hold := TrafficJunctionLogic.exit_crosswalk_hold(self)
		if hold >= 0.0:
			desired_spd = minf(desired_spd, hold)
			signal_brake = true
			waiting_at_red_light = true
			red_queue_rank = 1
	elif _wp_idx + 1 < lane_points.size():
		var nxt := lane_points[_wp_idx + 1] - target
		nxt.y = 0.0
		if nxt.length_squared() > 0.25 and to_target.length_squared() > 0.25:
			var bend := to_target.normalized().angle_to(nxt.normalized())
			if bend > 0.25:
				desired_spd = minf(desired_spd, lerpf(speed_limit, CURVE_SLOW_MPS, clampf((bend - 0.25) / 0.65, 0.0, 1.0)))

	# Signal / stop-line approach and the turn into the junction (TrafficJunctionLogic).
	if _graph != null and not _in_junction:
		var ap := TrafficJunctionLogic.evaluate_approach(self, dt, desired_spd)
		if not ap.is_empty():
			desired_spd = float(ap["desired_spd"])
			signal_brake = bool(ap["signal_brake"])
			if ap.has("entered"):
				if bool(ap["entered"]):
					target = lane_points[_wp_idx]
					to_target = target - global_position
					to_target.y = 0.0
				else:
					_recycle_or_free()
					return

	# Staggered 10 Hz single forward raycast (18m ahead)
	_ray_accum += dt
	if _ray_accum >= RAY_INTERVAL_SEC:
		_ray_accum -= RAY_INTERVAL_SEC
		gliding = _may_glide() and _read_road_ahead()
		if _ray != null:
			_ray.force_raycast_update()
			_blocked = _ray.is_colliding()
			# Turning back away from a wreck: the wreck itself no longer holds the car up.
			if _blocked and _turning_back and _ray.get_collider() != null and _ray.get_collider().get_instance_id() == _turn_back_from:
				_blocked = false
			# In the middle of a turn the ray sweeps over cars that wait in other lanes. Both used to wait for
			# each other for good, a bus and the car at the line beside it.
			if _blocked and _in_junction and not _turning_back and _waits_in_another_lane(_ray.get_collider()):
				_blocked = false
			if _blocked:
				var hit_obj := _ray.get_collider()
				if red_queue_rank != 1: # not itself at the light
					var ahead := (hit_obj as TrafficAgent3D).red_queue_rank if hit_obj is TrafficAgent3D else 0
					red_queue_rank = queued_behind(ahead)
					waiting_at_red_light = red_queue_rank > 0
		else:
			_blocked = false
		if not _blocked and _bike_in_way(_body_half_len + 0.15, RAY_RANGE_M):
			_blocked = not (_turning_back and bike_ahead.get_instance_id() == _turn_back_from)
			if red_queue_rank != 1: # held up by the bike, not by the light
				red_queue_rank = 0
				waiting_at_red_light = false

	if _blocked and not waiting_at_red_light and _speed < 0.5:
		_blocked_t += dt
		var blocker: Object = _ray.get_collider() if _ray != null else null
		if blocker == null and is_instance_valid(bike_ahead):
			blocker = bike_ahead # held up by a bike the ray doesn't touch
		var by_player: bool = blocker != null and (blocker == GameSession.active_pawn or blocker == GameSession.player)
		if by_player and not _honked and _blocked_t > TrafficDriverMood.honk_after(temperament):
			_honked = true
			_flash_timer = 0.72
			AudioManager.play_vehicle_call(self, "horn", _rng.randf_range(0.9, 1.1))
		# Give up and recycle only when nobody can see it vanish.
		if _blocked_t > 6.5 and int(_blocked_t * 2.0) != int((_blocked_t - dt) * 2.0) and _is_out_of_sight():
			_recycle_or_free()
			return
		if _blocked_t > TURN_BACK_AFTER_SEC and not by_player and not _in_junction:
			_turn_back_retry_t -= dt
			if _turn_back_retry_t <= 0.0:
				_turn_back_retry_t = TURN_BACK_RETRY_SEC
				if _is_lasting_obstacle(blocker) and _try_turn_back():
					_turn_back_from = blocker.get_instance_id()
					return
	else:
		_blocked_t = 0.0
		_honked = false

	desired_spd = _flyover_speed(desired_spd, dt)
	if _blocked:
		desired_spd = 0.0
	var braking_hard := _blocked or signal_brake
	var rate := 16.0 if braking_hard else 6.5
	_speed = move_toward(_speed, desired_spd, rate * dt)
	var decel := (prev_speed - _speed) / dt
	_set_brake_lights(decel > BRAKE_DECEL_THRESHOLD or (braking_hard and _speed < 0.8))
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - dt)
		var flash_on: bool = (_flash_timer > 0.54) or (_flash_timer > 0.20 and _flash_timer < 0.36)
		_apply_headlight_level(flash_on)

	if _stands_free():
		rests += 1
		return
	if gliding:
		_glide(to_target, dt)
		return

	if to_target.length_squared() > 0.01:
		var desired_yaw := atan2(to_target.x, to_target.z)
		rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, 5.5 * dt))

	# Keep long chassis from balancing on the uphill bumper.
	if _has_lane_contact and is_on_floor():
		var heading := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
		global_basis = _road_basis(heading, _road_normal(heading))
	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	_apply_swerve(dt)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * dt
	move_and_slide()
	_has_lane_contact = true
	_roll_wheels(dt, _speed)

	# Graceful yield/freeze on collision impact with player or active player vehicle
	var active_pawn: Node = GameSession.active_pawn
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col == null:
			continue
		var hit_obj := col.get_collider()
		if hit_obj == active_pawn or hit_obj == GameSession.player:
			_hazard_pause_t = HAZARD_PAUSE_SEC
			_speed = 0.0
			velocity = Vector3.ZERO
			_set_brake_lights(true)
			break


func _waits_in_another_lane(hit: Object) -> bool:
	var car := hit as TrafficAgent3D
	return car != null and not car._in_junction and car._speed < 0.5 and not (car._edge_id == _next_edge_id and car._dir == _next_dir)


## Swerve: a sideways step off the lane line, then back.
func start_swerve(side: int) -> void:
	if side == 0 or _swerve_t > 0.0:
		return
	_swerve_side = side
	_swerve_t = TrafficDriverMood.SWERVE_S


func start_flee() -> void:
	flee_t = TrafficDriverMood.FLEE_S


func _apply_swerve(dt: float) -> void:
	if flee_t > 0.0:
		flee_t = maxf(0.0, flee_t - dt)
	var lat := 0.0
	if _swerve_t > 0.0:
		_swerve_t -= dt
		if absf(swerve_offset) < TrafficDriverMood.SWERVE_MAX_M:
			lat = float(_swerve_side) * TrafficDriverMood.SWERVE_MPS
	elif absf(swerve_offset) > 0.02:
		lat = -signf(swerve_offset) * minf(TrafficDriverMood.SWERVE_RETURN_MPS, absf(swerve_offset) / dt)
	else:
		swerve_offset = 0.0
		return
	var right := Vector3(-cos(rotation.y), 0.0, sin(rotation.y))
	velocity.x += right.x * lat
	velocity.z += right.z * lat
	swerve_offset += lat * dt


func _is_out_of_sight() -> bool:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return true
	if not cam.is_position_in_frustum(global_position):
		return true
	var d2 := cam.global_position.distance_squared_to(global_position)
	if d2 < RECYCLE_NEAR_M * RECYCLE_NEAR_M:
		return false
	return d2 > RECYCLE_FAR_M * RECYCLE_FAR_M or not TrafficDirector.clear_view(cam, global_position)

func _advance_end_of_polyline() -> bool:
	if _graph != null:
		if _in_junction:
			return _finish_junction_turn()
		var edge: RoadGraph.RoadEdge = _graph.edges.get(_edge_id, null) as RoadGraph.RoadEdge
		if edge != null:
			var nid: StringName = edge.end_node_id if _dir >= 0 else edge.start_node_id
			var node: RoadGraph.RoadNode = _graph.nodes.get(nid, null) as RoadGraph.RoadNode
			if node != null and _begin_junction_turn(node):
				return true
		_recycle_or_free()
		return false
	if lane_closed:
		_wp_idx = 0
		return true
	_recycle_or_free()
	return false


## The turn planned on approach to node, cleared once used ({} when none).
func take_planned_turn(node: RoadGraph.RoadNode) -> Dictionary:
	var t := _planned_turn
	_planned_turn = {}
	if not t.has("edge") or StringName(t.get("node_id", &"")) != node.node_id:
		return {}
	return t


func _begin_junction_turn(node: RoadGraph.RoadNode) -> bool:
	return TrafficJunctionLogic.begin_turn(self, node)


## Something blocking the lane that will not clear by itself: not another traffic car (a queue),
## not a person (they walk on) and not the player (honked at instead).
func _is_lasting_obstacle(blocker: Object) -> bool:
	if blocker == null or not is_instance_valid(blocker):
		return false
	if blocker is TrafficAgent3D or blocker is PedestrianAgent:
		return false
	if blocker == GameSession.active_pawn or blocker == GameSession.player:
		return false
	return blocker is PhysicsBody3D

## U-turn onto the other lane of this two-way road, along the same curve a dead-end U-turn uses,
## once nothing is in the way on that lane. True when the turn started.
func _try_turn_back() -> bool:
	if _graph == null:
		return false
	var edge: RoadGraph.RoadEdge = _graph.edges.get(_edge_id, null) as RoadGraph.RoadEdge
	if edge == null or edge.one_way:
		return false
	var back_pts: PackedVector3Array = TrafficDirector.get_edge_lane(edge, -_dir)
	if back_pts.size() < 2:
		return false
	var nearest := 0
	var best_d2 := INF
	for k in back_pts.size():
		var d2 := Vector2(back_pts[k].x - global_position.x, back_pts[k].z - global_position.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			nearest = k
	var end_pos: Vector3 = back_pts[nearest]
	var next_k := mini(nearest + 1, back_pts.size() - 1)
	var prev_k := maxi(nearest - 1, 0)
	var end_tan := Vector3(back_pts[next_k].x - back_pts[prev_k].x, 0.0, back_pts[next_k].z - back_pts[prev_k].z)
	if end_tan.length_squared() < 0.001:
		return false
	var end_dir := end_tan.normalized()
	var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	if not _turn_back_clear(end_pos, end_dir):
		return false
	var turn_pts: PackedVector3Array = RoadGraph.build_turn_polyline(global_position, fwd, end_pos, end_dir, 8)
	if turn_pts.size() < 2:
		return false
	_next_edge_id = _edge_id
	_next_dir = -_dir
	_next_resume_wp = mini(nearest + 1, back_pts.size() - 1)
	lane_points = turn_pts
	lane_closed = false
	_wp_idx = 1
	_in_junction = true
	_turning_back = true
	_blocked = false
	_blocked_t = 0.0
	_stop_wait_t = 0.0
	return true

## The other lane is clear where the car turns onto it and for a stretch the oncoming
## traffic would come from.
func _turn_back_clear(end_pos: Vector3, end_dir: Vector3) -> bool:
	var space := get_world_3d().direct_space_state if get_world_3d() != null else null
	if space == null:
		return false
	var up := Vector3(0.0, _body_light_y, 0.0)
	var mask := PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC
	# Oncoming traffic would come from where the obstacle is. Wrecks and parked roadblock cars
	# on that lane do not move, so look past them for moving traffic only.
	var q := PhysicsRayQueryParameters3D.create(end_pos + up + end_dir * 3.0, end_pos + up - end_dir * TURN_BACK_CLEAR_AHEAD_M, mask)
	var skip: Array[RID] = [get_rid()]
	for _i in 4:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var col: Object = hit.get("collider")
		if not _is_lasting_obstacle(col):
			return false
		skip.append(hit.get("rid") as RID)
	var q2 := PhysicsRayQueryParameters3D.create(global_position + up, end_pos + up, mask)
	q2.exclude = [get_rid()]
	return space.intersect_ray(q2).is_empty()

func _finish_junction_turn() -> bool:
	_in_junction = false
	_stop_wait_t = 0.0
	var was_turning_back := _turning_back
	_turning_back = false
	if _graph == null:
		return false
	var next_edge: RoadGraph.RoadEdge = _graph.edges.get(_next_edge_id, null) as RoadGraph.RoadEdge
	if next_edge == null:
		return false
	var next_pts: PackedVector3Array = TrafficDirector.get_edge_lane(next_edge, _next_dir)
	if next_pts.size() < 2:
		return false
	if not was_turning_back:
		junctions_crossed += 1
	_edge_id = _next_edge_id
	_dir = _next_dir
	lane_points = next_pts
	lane_closed = false
	_wp_idx = clampi(_next_resume_wp, 0, next_pts.size() - 1)
	speed_limit = clampf(next_edge.get_speed_limit_mps(), MIN_CRUISE_MPS, MAX_CRUISE_MPS)
	return true
