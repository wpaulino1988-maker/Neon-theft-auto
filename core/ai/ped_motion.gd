class_name PedMotion
extends RefCounted
## One movement step for a PedestrianAgent, shared by both AI LOD tiers so a new
## behaviour state is written once (the agent decides direction and speed, this moves it).
## Near (LOD 0): parked-car avoidance, CharacterBody3D physics, gait animation.
## Far (LOD 1): ticked at 5-10 Hz, moved by position with a floor probe, no collider.

const AVOID_INTERVAL_S := 0.1
const TURN_RATE := 8.0
const BEND_MAX := 1.2 # radians off his way that a push may bend the recorded walk
const GRAVITY := 18.0
const FAR_FLOOR_MIN_Y := 0.7
const HOLD_POSE_RATE := 2.4 # radians a second through a standing loop (lean, talk)
const GLIDE_STEP_M := 0.45 # highest kerb a walker steps up on a crossing
const REST_SNAP_S := 1.0 # blend time handed to the pose step: 1 s snaps straight to the pose

static var _ground_q: PhysicsRayQueryParameters3D = null
static var _low_q_frame := -1
static var _is_low_q := false


static func _query_ground(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	if _ground_q == null:
		_ground_q = PhysicsRayQueryParameters3D.new()
		_ground_q.collision_mask = PhysicsLayers.WORLD_SOLID
	_ground_q.from = from
	_ground_q.to = to
	return space.intersect_ray(_ground_q)


static func step_near(a: PedestrianAgent, dir_in: Vector3, spd_in: float, delta: float) -> void:
	var dir := dir_in
	var spd := spd_in
	var far := a.global_position.distance_to(GameSession.active_pawn.global_position) if is_instance_valid(GameSession.active_pawn) else 0.0
	if dir.length_squared() > 0.01:
		# Before the recorded steps: near the player people walked straight into each other.
		dir = dir.normalized()
		a._avoid_accum += delta
		if a._avoid_accum >= AVOID_INTERVAL_S:
			a._avoid_accum = 0.0
			a._cached_avoid_vec = a._compute_parked_vehicle_avoidance(dir) + a.separation_push
			a._avoid_steer_ok = true
			if a.is_civilian and a._cached_avoid_vec.length_squared() > 0.001:
				# Calm civilians keep to the pavement: a dodge may not step off it,
				# but one already off the pavement may still walk round the car,
				# as long as the dodge doesn't put them on the road.
				var probe := a.global_position + _steered(a, dir) * 0.65
				# The recorded walk bends round gradually: it needs more room to the kerb.
				var room := 0.6 if a.steps.clip != &"" else 0.0
				a._avoid_steer_ok = a.on_crossing() or (WorldRegistry.is_paved_walk_spot(probe) and not WorldRegistry.is_point_on_road(probe, room)) or (
						not WorldRegistry.is_paved_walk_spot(a.global_position) and not WorldRegistry.is_point_on_road(probe, 0.0))
		if a._cached_avoid_vec.length_squared() > 0.001:
			var steered := _steered(a, dir)
			if not a.is_civilian or a._flee_timer > 0.0 or a._dodge_timer > 0.0 or a._avoid_steer_ok:
				dir = steered
	if a.steps.run(a, dir, spd, far, delta):
		dir = a.steps.dir
		spd = a.steps.speed
	elif dir.length_squared() > 0.01:
		a.rotation.y = lerp_angle(a.rotation.y, atan2(dir.x, dir.z), minf(1.0, TURN_RATE * delta))

	# Fleeing and avoidance bypass walk_floor. Stop those steps at the perimeter
	# as well, without blocking police or changing knockdown physics.
	if a.is_civilian and spd > 0.0 and WorldRegistry.crosses_restricted_airfield(a.global_position, a.global_position + dir * spd * delta):
		spd = 0.0
		a._target = a.global_position
	if a._walk_trip != null and spd > 0.0 and dir.length_squared() > 0.01:
		dir = a._walk_trip.limit_steering(a, dir, spd * delta)
	if a.on_crossing() and a._walk_trip == null:
		_glide(a, dir, spd, delta)
	else:
		a.velocity.x = dir.x * spd
		a.velocity.z = dir.z * spd
		a.velocity.y = 0.0 if a.is_on_floor() else a.velocity.y - GRAVITY * delta
		a.move_and_slide()
	_animate(a, delta)
	if a._dog != null and a._dog.visible:
		a._dog.follow(a, a.velocity.length_squared() > 0.09, delta)


## dir with the push of people and parked cars in it. The recorded steps answer a goal behind the
## walker with a stop and a turn (PedSteps.TURN_BACK), so there a push only bends the way.
static func _steered(a: PedestrianAgent, dir: Vector3) -> Vector3:
	var to := (dir + a._cached_avoid_vec).normalized()
	if a.steps.clip != &"":
		var off := angle_difference(atan2(dir.x, dir.z), atan2(to.x, to.z))
		if absf(off) > BEND_MAX:
			return dir.rotated(Vector3.UP, BEND_MAX * signf(off))
	return to


## On a crossing the walker follows the ground by ray, so kerbs up and down do not stop it
## (a CharacterBody3D cannot step up a kerb). Cars give way to people on the crosswalk.
static func _glide(a: PedestrianAgent, dir: Vector3, spd: float, delta: float) -> void:
	var next := a.global_position + Vector3(dir.x, 0.0, dir.z) * spd * delta
	var ground := _query_ground(a.get_world_3d().direct_space_state, next + Vector3.UP * GLIDE_STEP_M, next - Vector3.UP * 1.2)
	if ground.is_empty():
		a.velocity = Vector3.ZERO
		return
	var y := (ground.position as Vector3).y
	if y - a.global_position.y > GLIDE_STEP_M:
		a.velocity = Vector3.ZERO
		return # a wall, not a kerb
	a.velocity = Vector3(dir.x, 0.0, dir.z) * spd
	a.global_position = Vector3(next.x, y + 0.02, next.z)


static func _animate(a: PedestrianAgent, delta: float) -> void:
	if a._visual == null:
		return
	# A scene participant advances its own recorded clip during the activity.
	if a._activity != null and a._activity.kind == &"city_night" and BodyMotion.playing(a._visual) != &"":
		a.hold.apply(a, delta)
		a._anim_elapsed = 0.0
		return
	# Drive cadence from actual horizontal travel so blocked walkers idle. A glide on a
	# crossing moves by position, so its travel is its velocity for the step.
	var travel := a.velocity * delta if a.on_crossing() else a.get_position_delta()
	var distance := sqrt(travel.x * travel.x + travel.z * travel.z)
	var actual := distance / maxf(delta, 0.001)
	var stride := 3.1 if actual > 4.6 else (2.65 if actual > 2.4 else 1.78)
	a._phase = fposmod(a._phase + TAU * (distance / stride if actual > 0.15 else delta * 0.4), TAU)
	a._anim_elapsed += delta
	var d2 := (a.global_position.distance_squared_to(GameSession.active_pawn.global_position) if is_instance_valid(GameSession.active_pawn) else 0.0)
	var pf := Engine.get_physics_frames()
	if pf != _low_q_frame:
		_low_q_frame = pf
		_is_low_q = SettingsManager.get_effective_quality() == "low"
	var is_low := _is_low_q
	var max_anim_sq := (45.0 * 45.0) if is_low else (75.0 * 75.0)
	var full_anim_sq := (28.0 * 28.0) if is_low else (45.0 * 45.0)
	if a.steps.show(a, distance, delta):
		a.hold.apply(a, delta)
		a._anim_elapsed = 0.0
		a._rest_settled = false
	elif d2 <= max_anim_sq:
		a._anim_tick = (a._anim_tick + 1) % 2
		if d2 <= full_anim_sq or a._anim_tick == 0:
			if a._reaction_left > 0.0:
				Human.animate_once(a._visual, a._reaction, 1.0 - a._reaction_left / PedestrianAgent.REACTION_SECONDS, a._anim_elapsed)
			elif not a.hold_pose.is_empty() and actual < 0.3:
				Human.animate_clip(a._visual, a.hold_pose, fposmod(a._anim_elapsed_total * HOLD_POSE_RATE, TAU), a._anim_elapsed)
			else:
				Human.animate_pedestrian(a._visual, a._phase, actual, a._formal_walk, a._anim_elapsed)
			BodyMotion.ease_back(a._visual, a._anim_elapsed)
			a.hold.apply(a, a._anim_elapsed)
			a._anim_elapsed = 0.0
			a._rest_settled = false
	else:
		_settle_or_stride(a, actual > 0.15)


## Far tier pose, at its own tick: a walker that stops settles into a standing pose once
## (never frozen mid-step), and one that walks keeps a coarse stride in view.
static func animate_far(a: PedestrianAgent, moving: bool, dt: float) -> void:
	if a._visual == null:
		return
	if moving:
		a._phase = fposmod(a._phase + TAU * a._m_spd * dt / 1.78, TAU)
	_settle_or_stride(a, moving, dt)


static func _settle_or_stride(a: PedestrianAgent, moving: bool, dt := 0.0) -> void:
	if a._activity != null and a._activity.kind == &"city_night" and BodyMotion.playing(a._visual) != &"":
		return
	if not moving:
		if not a._rest_settled:
			a._rest_settled = true
			var pose: Array = a.hold_pose if not a.hold_pose.is_empty() else Human.Gaits.IDLE_LOOP
			Human.animate_clip(a._visual, pose, 0.0, REST_SNAP_S)
			a.hold.apply(a, REST_SNAP_S)
		return
	a._rest_settled = false
	if dt > 0.0:
		Human.animate_clip(a._visual, Human.Gaits.WALK_LOOP, a._phase, REST_SNAP_S)
		a.hold.apply(a, REST_SNAP_S)


## Far tier: move by position along dir, following the walk floor. Returns false when the
## walker could not move (no floor ahead).
static func step_far(a: PedestrianAgent, dir_in: Vector3, spd: float, dt: float) -> bool:
	if dir_in.length_squared() <= 0.01:
		return true
	var dir := dir_in.normalized()
	a.rotation.y = lerp_angle(a.rotation.y, atan2(dir.x, dir.z), minf(1.0, TURN_RATE * dt))
	if a._walk_trip != null:
		return a._walk_trip.step_far(a, spd * dt, dt)
	var nx: float = a.global_position.x + dir.x * spd * dt
	var nz: float = a.global_position.z + dir.z * spd * dt
	var ny: float = a.global_position.y
	if WorldRegistry.in_lido(Vector3(nx, ny, nz)):
		a._target = a.global_position
		return false
	if a.is_civilian and WorldRegistry.crosses_restricted_airfield(a.global_position, Vector3(nx, ny, nz)):
		a._target = a.global_position
		return false
	if a.is_civilian and a._state == PedestrianAgent.PedState.PATROL and a._flee_timer <= 0.0 and not a.on_crossing():
		var floor_point := WorldRegistry.walk_floor(Vector3(nx, a.global_position.y, nz))
		if not floor_point.is_finite():
			a._target = a.global_position
			return false
		ny = floor_point.y + 0.03
	else:
		# Fleeing pedestrians, people on a crossing and officers also need a solid floor.
		# Terrain height alone is below sidewalks and bridge decks.
		var origin := Vector3(nx, ny, nz)
		var ground := _query_ground(a.get_world_3d().direct_space_state, origin + Vector3.UP * 0.55, origin - Vector3.UP * 1.25)
		if ground.is_empty() or (ground.position as Vector3).y < FAR_FLOOR_MIN_Y:
			return false
		ny = (ground.position as Vector3).y + 0.03
	a.global_position = Vector3(nx, ny, nz)
	if a._dog != null and a._dog.visible:
		a._dog.follow(a, true, dt)
	return true
