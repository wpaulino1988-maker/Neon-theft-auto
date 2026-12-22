class_name VehicleNpcHitSensor
extends Node3D
## Reusable vehicle-side NPC impact detector (Gate 1B).
## - Sleeps below IDLE_SLEEP_SPEED_MPS (except spinning helicopter rotors).
## - Uses Area3D chassis overlap between 0.8 and 10.0 m/s.
## - Uses velocity-swept cast_motion + intersect_shape at >= 10.0 m/s so fast
##   vehicles (35-60 m/s) never tunnel through pedestrians at 60 Hz.
## - Explicit forward_sign (-1.0 for GEVP CarVehicle, +1.0 for all other vehicles).

enum VehicleKind { CAR, BIKE, HELICOPTER, PLANE, AI_TRAFFIC }

const IDLE_SLEEP_SPEED_MPS: float = 0.8
const SWEEP_SPEED_THRESHOLD_MPS: float = 10.0
const PER_TARGET_COOLDOWN_SEC: float = 0.45
const MAX_SWEEP_HITS: int = 8

var _owner_body: Node3D = null
var _kind: VehicleKind = VehicleKind.CAR
var _forward_sign: float = -1.0
var _sensor_size: Vector3 = Vector3(2.2, 1.25, 4.6)
var _sensor_offset: Vector3 = Vector3(0.0, 0.72, -0.15)
var _sensor_enabled: bool = true
var _rotor_hazard_active: bool = false

var _hit_area: Area3D = null
var _hit_shape: BoxShape3D = null
var _hit_cooldowns: Dictionary = {} # int (instance_id) -> float (remaining sec)


func configure(
	owner_body: Node3D,
	kind: VehicleKind,
	forward_sign: float,
	hull_size: Vector3 = Vector3(2.05, 1.25, 4.35),
	local_offset: Vector3 = Vector3.ZERO
) -> void:
	_owner_body = owner_body
	_kind = kind
	_forward_sign = -1.0 if forward_sign < 0.0 else 1.0
	_sensor_size = Vector3(
		maxf(0.95, hull_size.x + 0.24),
		clampf(hull_size.y + 0.15, 1.05, 2.2),
		maxf(1.4, hull_size.z + 0.32)
	)
	if local_offset == Vector3.ZERO:
		_sensor_offset = Vector3(0.0, _sensor_size.y * 0.5 + 0.12, _forward_sign * 0.15)
	else:
		_sensor_offset = local_offset
	_ensure_hit_area()


func set_sensor_enabled(enabled: bool) -> void:
	_sensor_enabled = enabled
	set_physics_process(enabled)
	if not enabled and _hit_area != null:
		_hit_area.monitoring = false


func set_rotor_hazard_active(active: bool) -> void:
	_rotor_hazard_active = active


func _ensure_hit_area() -> void:
	if _hit_area != null:
		_hit_shape.size = _sensor_size
		_hit_area.position = _sensor_offset
		return
	_hit_area = Area3D.new()
	_hit_area.name = &"NpcHitArea"
	_hit_area.collision_layer = 0
	_hit_area.collision_mask = PhysicsLayers.NPC | PhysicsLayers.PLAYER
	_hit_area.monitorable = false
	_hit_area.monitoring = false
	_hit_area.position = _sensor_offset

	var col := CollisionShape3D.new()
	col.name = &"NpcHitShape"
	_hit_shape = BoxShape3D.new()
	_hit_shape.size = _sensor_size
	col.shape = _hit_shape
	_hit_area.add_child(col)
	add_child(_hit_area)
	if _hit_area.body_entered.connect(_on_hit_area_body_entered) != OK:
		push_warning("VehicleNpcHitSensor: failed to connect body_entered")


func _physics_process(delta: float) -> void:
	if not _sensor_enabled or GameSession.paused or not GameSession.started:
		return
	if _owner_body == null or not is_instance_valid(_owner_body) or _hit_area == null:
		return
	_tick_cooldowns(delta)

	var vel: Vector3 = _get_owner_velocity()
	var horiz_speed: float = Vector2(vel.x, vel.z).length()
	var active_heli: bool = (_kind == VehicleKind.HELICOPTER and _rotor_hazard_active)

	if horiz_speed < IDLE_SLEEP_SPEED_MPS and not active_heli:
		if _hit_area.monitoring:
			_hit_area.monitoring = false
		return

	if horiz_speed >= SWEEP_SPEED_THRESHOLD_MPS:
		if _hit_area.monitoring:
			_hit_area.monitoring = false
		_run_high_speed_sweep(vel, delta)
	else:
		if not _hit_area.monitoring:
			_hit_area.monitoring = true
		for body: Node3D in _hit_area.get_overlapping_bodies():
			_handle_hit_candidate(body, vel)


func _on_hit_area_body_entered(body: Node3D) -> void:
	if not _sensor_enabled or GameSession.paused or not GameSession.started:
		return
	if _owner_body == null or not is_instance_valid(_owner_body):
		return
	_handle_hit_candidate(body, _get_owner_velocity())


func _run_high_speed_sweep(vel: Vector3, delta: float) -> void:
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	var motion: Vector3 = vel * delta

	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _hit_shape
	params.transform = _hit_area.global_transform
	params.motion = motion
	params.margin = 0.06
	params.collision_mask = PhysicsLayers.NPC | PhysicsLayers.PLAYER
	params.collide_with_bodies = true
	params.collide_with_areas = false

	# Check immediate overlap at start of frame first
	var start_params := PhysicsShapeQueryParameters3D.new()
	start_params.shape = _hit_shape
	start_params.transform = _hit_area.global_transform
	start_params.margin = 0.06
	start_params.collision_mask = PhysicsLayers.NPC | PhysicsLayers.PLAYER
	start_params.collide_with_bodies = true
	start_params.collide_with_areas = false
	var start_hits: Array[Dictionary] = space_state.intersect_shape(start_params, MAX_SWEEP_HITS)
	for hit_dict: Dictionary in start_hits:
		var col_obj: Object = hit_dict.get("collider", null)
		if col_obj is Node3D:
			_handle_hit_candidate(col_obj as Node3D, vel)

	if motion.length_squared() < 0.0001:
		return

	var cast_result: PackedFloat32Array = space_state.cast_motion(params)
	if cast_result.size() < 2:
		return
	var unsafe_frac: float = cast_result[1]
	if unsafe_frac >= 1.0:
		return

	var hit_tf := Transform3D(
		_hit_area.global_transform.basis,
		_hit_area.global_transform.origin + motion * clampf(unsafe_frac + 0.02, 0.0, 1.0)
	)
	start_params.transform = hit_tf
	var swept_hits: Array[Dictionary] = space_state.intersect_shape(start_params, MAX_SWEEP_HITS)
	for hit_dict: Dictionary in swept_hits:
		var col_obj: Object = hit_dict.get("collider", null)
		if col_obj is Node3D:
			_handle_hit_candidate(col_obj as Node3D, vel)


func _handle_hit_candidate(body: Node3D, vel: Vector3) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body == _owner_body or body == _owner_body.get("driver"):
		return
	if body is PlayerController and (body as PlayerController).is_in_vehicle:
		return
	if not (_owner_body is WatercraftVehicle) and VehicleWater.depth(_owner_body) > 0.3:
		return # a car or aircraft settling under the water doesn't run anyone over (Task 1.10)
	if not (body is PedestrianAgent or body is PlayerController):
		return
	var iid: int = body.get_instance_id()
	if _hit_cooldowns.has(iid):
		return

	var rotor_kill: bool = (_kind == VehicleKind.HELICOPTER and _rotor_hazard_active)
	if rotor_kill and _owner_body.has_method(&"rotor_strikes"):
		rotor_kill = bool(_owner_body.call(&"rotor_strikes", body)) # only inside a blade's sweep
	var hit_pos: Vector3 = _hit_area.global_position
	var impact_tier: int = int(body.call(&"apply_vehicle_impact", _owner_body, vel, hit_pos, int(_kind), rotor_kill))
	if impact_tier <= 0:
		return
	_hit_cooldowns[iid] = PER_TARGET_COOLDOWN_SEC
	_apply_vehicle_reaction(body, vel, impact_tier)


func _apply_vehicle_reaction(target: Node3D, vel: Vector3, impact_tier: int) -> void:
	var spd: float = vel.length()
	if spd < 0.2:
		return
	var vel_dir: Vector3 = vel / spd

	if _kind == VehicleKind.AI_TRAFFIC:
		if impact_tier >= 1 and _owner_body != null and _owner_body.get("_hazard_pause_t") != null:
			_owner_body.set("_hazard_pause_t", maxf(float(_owner_body.get("_hazard_pause_t")), 2.0))
	elif _kind == VehicleKind.CAR and _owner_body is RigidBody3D:
		var rb: RigidBody3D = _owner_body as RigidBody3D
		if impact_tier >= 2:
			# Subtle 3-4% opposing central impulse; never fights GEVP suspension or stops car.
			var bleed_mps: float = clampf(spd * 0.035, 0.2, 1.2)
			rb.apply_central_impulse(-vel_dir * rb.mass * bleed_mps)
	elif _kind == VehicleKind.BIKE:
		var right_axis: Vector3 = _owner_body.global_transform.basis.x.normalized()
		var side_dot: float = (target.global_position - _owner_body.global_position).dot(right_axis)
		var side_sign: float = 1.0 if side_dot >= 0.0 else -1.0
		var intensity: float = clampf(spd / 14.0, 0.35, 1.0)
		if _owner_body is RigidBody3D:
			var rb_bike: RigidBody3D = _owner_body as RigidBody3D
			var bike_bleed: float = clampf(spd * 0.12, 0.5, 2.2)
			rb_bike.apply_central_impulse(-vel_dir * rb_bike.mass * bike_bleed)
			var roll_axis: Vector3 = (_owner_body.global_transform.basis.z * _forward_sign).normalized()
			rb_bike.apply_torque_impulse(
				(roll_axis * side_sign * 42.0 + Vector3.UP * (-side_sign) * 28.0) * intensity
			)
		if _owner_body is BikeVehicle:
			(_owner_body as BikeVehicle).trigger_impact_wobble(side_sign, intensity)
	elif _kind == VehicleKind.HELICOPTER:
		if _owner_body == GameSession.active_pawn and GameSession.camera_rig != null and GameSession.camera_rig.has_method("add_shake"):
			GameSession.camera_rig.call("add_shake", 0.25)


func _get_owner_velocity() -> Vector3:
	if _owner_body is RigidBody3D:
		return (_owner_body as RigidBody3D).linear_velocity
	if _owner_body is CharacterBody3D:
		return (_owner_body as CharacterBody3D).velocity
	return Vector3.ZERO


func _tick_cooldowns(delta: float) -> void:
	if _hit_cooldowns.is_empty():
		return
	var expired: Array[int] = []
	for iid_var: Variant in _hit_cooldowns.keys():
		var iid: int = int(iid_var)
		var rem: float = float(_hit_cooldowns[iid]) - delta
		if rem <= 0.0:
			expired.append(iid)
		else:
			_hit_cooldowns[iid] = rem
	for iid: int in expired:
		_hit_cooldowns.erase(iid)
