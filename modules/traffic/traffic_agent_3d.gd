class_name TrafficAgent3D
extends TrafficCar
## Lightweight pooled spline/waypoint traffic follower extending TrafficCar.
## Features staggered 10 Hz 18m obstacle raycast, smooth braking + emissive
## brake lights, 3s player-impact hazard pause, and capped SpotLight3D LOD.

const RAY_RANGE_M := 18.0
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
const RECYCLE_HIDDEN_DIST_SQ := 70.0 * 70.0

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
var _braking_lights_on: bool = false
var _night_lights_on: bool = false
var _spotlight_on: bool = false

var _graph: RoadGraph = null
var _edge_id: StringName = &""
var _dir: int = 1
var _in_junction: bool = false
var _next_edge_id: StringName = &""
var _next_dir: int = 1
var _next_resume_wp: int = 0
var _stop_wait_t: float = 0.0
var _blocked_t: float = 0.0
var _honked: bool = false
var _flash_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

var _headlight_mat: StandardMaterial3D = null
var _taillight_mat: StandardMaterial3D = null
var _spot_light: SpotLight3D = null
var _body_half_len: float = 2.15
var _body_half_wid: float = 0.92
var _body_light_y: float = 0.68
var _want_glb_visual: bool = false

var _has_lane_contact := false

func _ready() -> void:
	floor_snap_length = 0.45
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK

	var entry := VehicleVisuals.load_vehicle_entry(model_id) if model_id != "" else {}
	var use_glb := not entry.is_empty() and int(entry.get("tri_count", 999999)) <= MAX_TRAFFIC_TRIS

	_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	if use_glb:
		var sz: Array = entry.get("godot_size_m", [2.0, 1.3, 4.3])
		box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		_col.position = Vector3(0.0, float(sz[1]) * 0.5, 0.0)
		_body_half_len = box.size.z * 0.5
		_body_half_wid = clampf(box.size.x * 0.36, 0.55, 0.95)
		_body_light_y = clampf(box.size.y * 0.48, 0.55, 1.05)
	else:
		box.size = Vector3(2.0, 1.3, 4.3)
		_col.position = Vector3(0.0, 0.85, 0.0)
		_body_half_len = 2.15
		_body_half_wid = 0.72
		_body_light_y = 0.68
	is_heavy_vehicle = box.size.z > 7.0 or box.size.x > 2.5
	_hull_half_w = box.size.x * 0.5
	_col.shape = _traffic_hull(box.size) if use_glb else box
	add_child(_col)

	_want_glb_visual = use_glb
	_used_glb = use_glb
	if not _pooled:
		ensure_visual_attached()

	_ray = RayCast3D.new()
	_ray.position = Vector3(0.0, _body_light_y + 0.15, _body_half_len + 0.15)
	_ray.target_position = Vector3(0.0, 0.0, RAY_RANGE_M)
	_ray.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC
	_ray.collide_with_areas = false
	_ray.enabled = false
	add_child(_ray)

	_attach_npc_hit_sensor(box.size)

	if not _pooled:
		WorldRegistry.register_vehicle(self)

	_build_light_rig()

# Keep the full body for impacts, but lift the overhangs off the pavement.
# The lower contact patch spans the axles instead of the bumpers.
func _traffic_hull(size: Vector3) -> ConvexPolygonShape3D:
	var half := size * 0.5
	var points := PackedVector3Array()
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var x: float = half.x * side
			var z: float = half.z * end
			points.append(Vector3(x, half.y, z))
			points.append(Vector3(x, -half.y + minf(0.55, size.y * 0.25), z))
			points.append(Vector3(x * 0.85, -half.y, z * (0.5 if is_heavy_vehicle else 0.62)))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	return hull


func ensure_visual_attached() -> void:
	if _visual != null and is_instance_valid(_visual):
		return
	if _want_glb_visual:
		_visual = VehicleVisuals.attach_static_visuals(self, model_id)
		_used_glb = _visual != null
	if _visual == null:
		_visual = CarMesh.build(paint_hex, style)
		add_child(_visual)
		_used_glb = false

func detach_visual() -> void:
	if _visual != null and is_instance_valid(_visual):
		_visual.queue_free()
		_visual = null

func _build_light_rig() -> void:
	if not _used_glb:
		_headlight_mat = StandardMaterial3D.new()
		_headlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_headlight_mat.albedo_color = Color(0.75, 0.78, 0.82)
		_headlight_mat.emission_enabled = true
		_headlight_mat.emission = Color(1.0, 0.96, 0.86)
		_headlight_mat.emission_energy_multiplier = 0.0

		_taillight_mat = StandardMaterial3D.new()
		_taillight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_taillight_mat.albedo_color = Color(0.45, 0.05, 0.05)
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color(1.0, 0.08, 0.06)
		_taillight_mat.emission_energy_multiplier = 0.0

		var lamp_mesh := BoxMesh.new()
		lamp_mesh.size = Vector3(0.36, 0.16, 0.06)

		for side: float in [-1.0, 1.0]:
			var hl := MeshInstance3D.new()
			hl.name = "ProcHeadlight"
			hl.mesh = lamp_mesh
			hl.material_override = _headlight_mat
			hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hl.position = Vector3(side * _body_half_wid, _body_light_y, _body_half_len + 0.02)
			add_child(hl)

			var tl := MeshInstance3D.new()
			tl.name = "ProcTaillight"
			tl.mesh = lamp_mesh
			tl.material_override = _taillight_mat
			tl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tl.position = Vector3(side * _body_half_wid, _body_light_y, -(_body_half_len + 0.02))
			add_child(tl)

	_spot_light = SpotLight3D.new()
	_spot_light.name = "HeadlightSpot"
	_spot_light.position = Vector3(0.0, _body_light_y + 0.06, _body_half_len + 0.12)
	_spot_light.rotation = Vector3(-0.08, PI, 0.0) # +Z forward in vehicle space -> SpotLight points -Z locally
	_spot_light.light_color = Color(1.0, 0.95, 0.86)
	_spot_light.light_energy = 2.6
	_spot_light.light_volumetric_fog_energy = 1.8
	_spot_light.spot_range = 32.0
	_spot_light.spot_angle = 38.0
	_spot_light.spot_attenuation = 1.4
	_spot_light.shadow_enabled = false
	_spot_light.visible = false
	add_child(_spot_light)

func reset_for_lane(pts: PackedVector3Array, closed: bool, spd_limit: float, wp_idx: int, spawn_pos: Vector3) -> void:
	var clamped_spd := clampf(spd_limit, MIN_CRUISE_MPS, MAX_CRUISE_MPS)
	# CharacterBody3D keeps its last floor normal across pool release.
	_has_lane_contact = false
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
	_stop_wait_t = 0.0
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
func _apply_headlight_level(flash_on: bool) -> void:
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 7.5 if flash_on else (3.2 if _night_lights_on else 0.0)
	if _spot_light != null:
		_spot_light.light_energy = 5.2 if (flash_on and _spotlight_on) else 2.6

func set_night_lights(on: bool) -> void:
	if _night_lights_on == on:
		return
	_night_lights_on = on
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 3.2 if on else 0.0
	_sync_taillight_emission()

func set_spotlight_enabled(enabled: bool) -> void:
	var want := enabled and _night_lights_on
	if _spotlight_on == want:
		return
	_spotlight_on = want
	if _spot_light != null:
		_spot_light.visible = want

func _set_brake_lights(on: bool) -> void:
	if _braking_lights_on == on:
		return
	_braking_lights_on = on
	_sync_taillight_emission()

func _sync_taillight_emission() -> void:
	if _taillight_mat == null:
		return
	if _braking_lights_on:
		_taillight_mat.emission_energy_multiplier = 4.6
	elif _night_lights_on:
		_taillight_mat.emission_energy_multiplier = 1.1
	else:
		_taillight_mat.emission_energy_multiplier = 0.0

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
	return tangent.cross(normal.cross(heading)).normalized()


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
	elif _wp_idx + 1 < lane_points.size():
		var nxt := lane_points[_wp_idx + 1] - target
		nxt.y = 0.0
		if nxt.length_squared() > 0.25 and to_target.length_squared() > 0.25:
			var bend := to_target.normalized().angle_to(nxt.normalized())
			if bend > 0.25:
				desired_spd = minf(desired_spd, lerpf(speed_limit, CURVE_SLOW_MPS, clampf((bend - 0.25) / 0.65, 0.0, 1.0)))

	# Signal / Stop-Line approach evaluation on RoadGraph edges
	if _graph != null and not _in_junction:
		var edge: RoadGraph.RoadEdge = _graph.edges.get(_edge_id, null) as RoadGraph.RoadEdge
		if edge != null:
			var target_node_id: StringName = edge.end_node_id if _dir >= 0 else edge.start_node_id
			var target_node: RoadGraph.RoadNode = _graph.nodes.get(target_node_id, null) as RoadGraph.RoadNode
			if target_node != null:
				var in_dir: Vector3 = target_node.incoming_dirs.get(_edge_id, Vector3.FORWARD) as Vector3
				var to_center := Vector3(target_node.position.x - global_position.x, 0.0, target_node.position.z - global_position.z)
				var stop_offset: float = float(target_node.stop_line_offsets.get(_edge_id, target_node.radius))
				if to_center.length_squared() <= (stop_offset + 24.0) * (stop_offset + 24.0):
					var dist_to_stop := to_center.dot(in_dir) - stop_offset
					if dist_to_stop > -1.5 and dist_to_stop < 20.0:
						var can_enter := true
						if target_node.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT:
							var ctrl: Node = WorldRegistry.intersection_controller
							if ctrl != null and ctrl.has_method(&"get_signal_state"):
								var sig: Dictionary = ctrl.call(&"get_signal_state", target_node_id, _edge_id) as Dictionary
								var sig_st: int = int(sig.get("state", 0))
								# RED=2, ALL_RED=3, YELLOW=1
								if sig_st == 2 or sig_st == 3 or (sig_st == 1 and dist_to_stop > 4.0):
									can_enter = false
									waiting_at_red_light = true
									red_queue_rank = 1
									signal_brake = true
									desired_spd = 0.0 if dist_to_stop <= 4.0 else minf(desired_spd, clampf(dist_to_stop * 0.75, 0.0, speed_limit))
						elif target_node.control_type == RoadGraph.ControlType.STOP_ALL:
							if _stop_wait_t < 1.0 and dist_to_stop < 8.0:
								can_enter = false
								signal_brake = true
								if dist_to_stop <= 3.2:
									desired_spd = 0.0
									if _speed < 0.8:
										_stop_wait_t += dt
								else:
									desired_spd = minf(desired_spd, clampf(dist_to_stop * 0.85, 1.5, speed_limit))
						elif target_node.control_type == RoadGraph.ControlType.YIELD:
							if dist_to_stop > 0.0 and dist_to_stop < 10.0:
								desired_spd = minf(desired_spd, 6.5)

						if can_enter and dist_to_stop <= 1.4:
							if _begin_junction_turn(target_node):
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
		if _ray != null:
			_ray.force_raycast_update()
			_blocked = _ray.is_colliding()
			# Turning back away from a wreck: the wreck itself no longer holds the car up.
			if _blocked and _turning_back and _ray.get_collider() != null and _ray.get_collider().get_instance_id() == _turn_back_from:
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
		if by_player and not _honked and _blocked_t > HONK_AFTER_SEC:
			_honked = true
			_flash_timer = 0.72
			AudioManager.play_vehicle_call(self, "horn", _rng.randf_range(0.9, 1.1))
		# Give up and recycle only when nobody can see it vanish.
		if _blocked_t > 6.5 and _is_out_of_sight():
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

	if to_target.length_squared() > 0.01:
		var desired_yaw := atan2(to_target.x, to_target.z)
		rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, 5.5 * dt))

	# Keep long chassis from balancing on the uphill bumper.
	if _has_lane_contact and is_on_floor():
		var heading := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
		var normal := _road_normal(heading)
		var right := normal.cross(heading).normalized()
		global_basis = Basis(right, normal, right.cross(normal))
	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * dt
	move_and_slide()
	_has_lane_contact = true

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


func _is_out_of_sight() -> bool:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return true
	return cam.global_position.distance_squared_to(global_position) > RECYCLE_HIDDEN_DIST_SQ or not cam.is_position_in_frustum(global_position)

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


func _begin_junction_turn(node: RoadGraph.RoadNode) -> bool:
	if _graph == null or node == null:
		return false
	var in_dir: Vector3 = (node.incoming_dirs.get(_edge_id, global_transform.basis.z) as Vector3).normalized()
	var choices: Array[Dictionary] = []
	var total_weight := 0.0

	for eid_str: String in node.connected_edge_ids:
		var cand_id: StringName = StringName(eid_str)
		if cand_id == _edge_id:
			continue
		var cand_edge: RoadGraph.RoadEdge = _graph.edges.get(cand_id, null) as RoadGraph.RoadEdge
		if cand_edge == null:
			continue
		var cand_dir: int = 1 if cand_edge.start_node_id == node.node_id else -1
		if cand_edge.one_way and cand_dir < 0:
			continue
		var cand_pts: PackedVector3Array = TrafficDirector.get_edge_lane(cand_edge, cand_dir)
		if cand_pts.size() < 2:
			continue
		var out_dir: Vector3 = -((node.incoming_dirs.get(cand_id, -in_dir)) as Vector3).normalized()
		var align: float = in_dir.dot(out_dir)
		var w: float = 3.0 if align > 0.7 else 1.0
		if is_heavy_vehicle and cand_edge.total_width < TrafficDirector.MIN_HEAVY_ROAD_WIDTH:
			w *= 0.15
		choices.append({"edge": cand_edge, "edge_id": cand_id, "dir": cand_dir, "pts": cand_pts, "weight": w})
		total_weight += w

	# Dead-end U-turn fallback if bidirectional
	if choices.is_empty():
		var cur_edge: RoadGraph.RoadEdge = _graph.edges.get(_edge_id, null) as RoadGraph.RoadEdge
		if cur_edge == null or cur_edge.one_way:
			return false
		var uturn_dir: int = -_dir
		var uturn_pts: PackedVector3Array = TrafficDirector.get_edge_lane(cur_edge, uturn_dir)
		if uturn_pts.size() < 2:
			return false
		choices.append({"edge": cur_edge, "edge_id": _edge_id, "dir": uturn_dir, "pts": uturn_pts, "weight": 1.0})
		total_weight = 1.0

	var pick_r: float = _rng.randf() * total_weight
	var picked: Dictionary = choices[choices.size() - 1]
	var acc := 0.0
	for c: Dictionary in choices:
		acc += float(c["weight"])
		if pick_r <= acc:
			picked = c
			break

	var next_edge: RoadGraph.RoadEdge = picked["edge"] as RoadGraph.RoadEdge
	var next_pts: PackedVector3Array = picked["pts"] as PackedVector3Array
	_next_edge_id = picked["edge_id"] as StringName
	_next_dir = int(picked["dir"])

	var out_setback: float = float(node.stop_line_offsets.get(_next_edge_id, node.radius))
	var resume_idx: int = next_pts.size() - 1
	for k: int in range(next_pts.size()):
		var d_xz: float = Vector2(next_pts[k].x - node.position.x, next_pts[k].z - node.position.z).length()
		if d_xz >= out_setback:
			resume_idx = k
			break
	if next_pts.size() >= 3 and resume_idx == next_pts.size() - 1:
		resume_idx = maxi(1, next_pts.size() / 2)

	var end_pos: Vector3 = next_pts[resume_idx]
	var prev_k: int = maxi(0, resume_idx - 1)
	var next_k: int = mini(next_pts.size() - 1, resume_idx + 1)
	var end_tan := Vector3(next_pts[next_k].x - next_pts[prev_k].x, 0.0, next_pts[next_k].z - next_pts[prev_k].z)
	var end_dir: Vector3 = end_tan.normalized() if end_tan.length_squared() > 0.001 else -((node.incoming_dirs.get(_next_edge_id, in_dir)) as Vector3).normalized()

	var turn_pts: PackedVector3Array = RoadGraph.build_turn_polyline(global_position, in_dir, end_pos, end_dir, 8)
	_next_resume_wp = mini(resume_idx + 1, next_pts.size() - 1)
	if turn_pts.size() >= 2:
		lane_points = turn_pts
		lane_closed = false
		_wp_idx = 1
		_in_junction = true
		_stop_wait_t = 0.0
		return true

	# Fallback direct edge switch
	lane_points = next_pts
	lane_closed = false
	_wp_idx = _next_resume_wp
	_edge_id = _next_edge_id
	_dir = _next_dir
	_in_junction = false
	_stop_wait_t = 0.0
	speed_limit = clampf(next_edge.get_speed_limit_mps(), MIN_CRUISE_MPS, MAX_CRUISE_MPS)
	junctions_crossed += 1
	return true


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
