class_name CameraRig
extends Node3D
## Unified SpringArm3D camera rig for on-foot, all 5 vehicle classes, and Exo-Suit.
## - Wall-safe SpringArm3D collision mask = PhysicsLayers.CAMERA_MASK (TERRAIN | STATIC; excludes PROP).
## - Supports seamless 3rd-person & 1st-person toggle (`V` / Right-Stick click).
## - Free mouse/stick orbit while driving with smooth auto-follow after 1.2s idle.
## - Dynamic speed FOV; shake, weight, recoil and sway come from CameraFeel (numbers there).

@export_group("Dynamic Driving Camera")
@export var max_speed_fov_boost: float = CameraChaseMath.MAX_SPEED_FOV_BOOST
@export var fov_max_speed_mps: float = 55.0
@export var look_ahead_distance: float = 1.8
@export var look_ahead_speed_mps: float = 40.0
@export var yaw_follow_stiffness: float = CameraChaseMath.CHASE_YAW_STIFFNESS
@export var reverse_lookback_delay: float = 0.6
@export var reverse_lookback_offset: float = 1.4

const CameraFeel := preload("res://core/camera/camera_feel.gd")
const CAM_MAX_GLIDE_MPS := 50.0
# How fast the rig closes on its pawn (per second). At 40 m/s the chase camera trails by 1.5 m.
const CHASE_RATE := 26.6
const FOOT_RATE := 38.9
const HURT_SHAKE := Vector2(0.25, 0.7) # shake when the player loses a little, or half, their health
const CAM_MAX_ARM_MPS := 40.0
var _last_base_pos := Vector3.ZERO
var _last_target: Node3D = null
var yaw := 0.0
var pitch := -0.26
var first_person := false
var directed := false # EdgeModule aims the camera during a fall: no look input, no follow
var target_pawn: Node3D = null
var aim_fov_override: float = 0.0
var aim_sens_scale: float = 1.0

var _orbit_idle_timer := 0.0
var _feel := CameraFeel.new()
var _shake_trauma: float:
	get: return _feel.trauma
	set(v): _feel.trauma = v
var _prev_hp := -1.0
var _spring_arm: SpringArm3D
var _camera: Camera3D
var _prev_pawn_pos := Vector3.ZERO
var _curr_pawn_pos := Vector3.ZERO
var _has_interp_sample := false
var _last_fp_player: PlayerController = null
var _look_ahead_offset := Vector3.ZERO
var _yaw_follow_vel := 0.0
var _reverse_timer := 0.0
var _cabin_muffle_active: bool = false

func _ready() -> void:
	_spring_arm = get_node_or_null("SpringArm3D") as SpringArm3D
	if _spring_arm == null:
		_spring_arm = SpringArm3D.new()
		_spring_arm.name = "SpringArm3D"
		add_child(_spring_arm)
	_spring_arm.collision_mask = PhysicsLayers.CAMERA_MASK
	_spring_arm.margin = 0.25
	_spring_arm.spring_length = 4.6

	_camera = _spring_arm.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		_camera.far = 2800.0
		_camera.near = 0.1
		_spring_arm.add_child(_camera)
	_camera.current = true

	if not SettingsManager.changed.is_connected(_apply_graphics_quality):
		if SettingsManager.changed.connect(_apply_graphics_quality) != OK:
			push_warning("CameraRig: failed to connect SettingsManager.changed")
	_apply_graphics_quality()

	GameSession.camera_rig = self
	if GameSession.pawn_changed.connect(_on_pawn_changed) != OK:
		push_warning("CameraRig: failed to connect GameSession.pawn_changed")
	if GameSession.active_pawn != null:
		target_pawn = GameSession.active_pawn
	_ignore_trunks.call_deferred() # once the world is built

## Tree trunks are solid, but the camera passes them: pulling in for each one would make it jump.
func _ignore_trunks() -> void:
	for body in get_tree().get_nodes_in_group(&"tree_trunks"):
		_spring_arm.add_excluded_object((body as StaticBody3D).get_rid())

func _apply_graphics_quality() -> void:
	if _camera == null:
		return
	_camera.far = CameraChaseMath.compute_far_clip(SettingsManager.get_effective_quality())

func _on_pawn_changed(new_pawn: Node3D) -> void:
	_ignore_trunks()
	if _last_fp_player != null and is_instance_valid(_last_fp_player) and _last_fp_player != new_pawn:
		_last_fp_player.set_first_person_hidden(false)
		_last_fp_player = null
	target_pawn = new_pawn
	_feel.forget()
	_orbit_idle_timer = 2.5
	_look_ahead_offset = Vector3.ZERO
	_yaw_follow_vel = 0.0
	_reverse_timer = 0.0
	if new_pawn != null and is_instance_valid(new_pawn):
		_prev_pawn_pos = new_pawn.global_position
		_curr_pawn_pos = new_pawn.global_position
		_has_interp_sample = true
		if new_pawn.has_method("get_telemetry"):
			var t0: Dictionary = new_pawn.call("get_telemetry") as Dictionary
			var veh_fwd := new_pawn.global_transform.basis.z * float(t0.get("forward_sign", 1.0))
			yaw = atan2(-veh_fwd.x, -veh_fwd.z)
			pitch = CameraChaseMath.DEFAULT_VEHICLE_PITCH
	else:
		_has_interp_sample = false

func _physics_process(delta: float) -> void:
	if target_pawn == null or not is_instance_valid(target_pawn):
		_has_interp_sample = false
		return
	_sample_feel(delta)
	var p := target_pawn.global_position
	if not _has_interp_sample or p.distance_squared_to(_curr_pawn_pos) > 64.0:
		_prev_pawn_pos = p
		_curr_pawn_pos = p
		_has_interp_sample = true
	else:
		_prev_pawn_pos = _curr_pawn_pos
		_curr_pawn_pos = p

func get_yaw() -> float:
	return yaw

func get_camera() -> Camera3D:
	return _camera

func add_shake(amount: float) -> void:
	_feel.add_trauma(amount)

## Shakes at least this hard, without piling onto a shake already under way.
func shake_to(amount: float) -> void:
	_feel.shake_to(amount)

## A shot: the view jumps up_deg up and side_deg sideways, then settles by itself.
func add_recoil(up_deg: float, side_deg: float) -> void:
	_feel.recoil(up_deg, side_deg)

## An explosion: a shake and a shove, weaker with distance.
func add_blast(center: Vector3, radius: float) -> void:
	_feel.blast(center, radius, global_position)

## Feeds the pawn's speed to CameraFeel, which finds crashes, landings and kerbs in it.
func _sample_feel(delta: float) -> void:
	if GameSession.paused or not GameSession.started or directed or target_pawn.get("controls_locked") == true:
		_feel.forget() # stopped or directed by the game, not by a wall
		return
	var vel := Vector3.ZERO
	if target_pawn is RigidBody3D:
		vel = (target_pawn as RigidBody3D).linear_velocity
	elif target_pawn is CharacterBody3D:
		vel = (target_pawn as CharacterBody3D).velocity
	_feel.sample(vel, target_pawn.global_position, not target_pawn.has_method("get_telemetry"), delta)
	var p := GameSession.player as PlayerController
	var hp := p.hp if p != null else -1.0
	if _prev_hp > 0.0 and hp >= 0.0 and hp < _prev_hp - 0.5:
		_feel.shake_to(lerpf(HURT_SHAKE.x, HURT_SHAKE.y, clampf((_prev_hp - hp) / 50.0, 0.0, 1.0)))
	_prev_hp = hp

func _unhandled_input(event: InputEvent) -> void:
	if GameSession.paused or not GameSession.started or directed:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens := SettingsManager.mouse_sensitivity
		var inv := SettingsManager.invert_y
		yaw -= event.relative.x * sens * aim_sens_scale
		pitch = clampf(pitch - event.relative.y * sens * aim_sens_scale * (-1.0 if inv else 1.0), -1.25, 0.85)
		_orbit_idle_timer = 0.0

func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started or target_pawn == null or not is_instance_valid(target_pawn):
		# Menus and shop screens play their clicks on SFX: never leave them muffled.
		_set_cabin_muffle(false)
		return

	var dt := minf(delta, 0.05)

	# Toggle 1st / 3rd person view
	if directed:
		_orbit_idle_timer = 0.0
	elif Input.is_action_just_pressed("camera_toggle"):
		first_person = not first_person

	# Right-stick look
	var rstick: Vector2 = Gamepad.right_stick()
	if rstick.length() > 0.05 and not directed:
		var psens := SettingsManager.pad_sensitivity
		var inv := SettingsManager.invert_y
		yaw -= rstick.x * psens * aim_sens_scale * dt
		pitch = clampf(pitch - rstick.y * psens * aim_sens_scale * dt * (-1.0 if inv else 1.0), -1.25, 0.85)
		_orbit_idle_timer = 0.0

	if not directed:
		_orbit_idle_timer += dt

	# Determine pawn type & camera anchor
	var is_vehicle := target_pawn.has_method("get_telemetry")
	var speed_mps := 0.0
	var horiz_speed_mps := 0.0
	var desired_arm := 4.4
	var anchor_offset := Vector3(0.0, 1.65, 0.0)
	var desired_look_ahead := Vector3.ZERO

	# Closed cabins muffle the outside in first person; bikes and open boats don't.
	var has_open_seat: bool = is_vehicle and target_pawn.has_method("has_open_seat") and (target_pawn.call("has_open_seat") == true)
	var is_open_watercraft: bool = is_vehicle and (target_pawn is WatercraftVehicle) and str(target_pawn.get("craft_kind")) != "submarine"
	_set_cabin_muffle(CameraChaseMath.should_muffle_cabin(first_person, is_vehicle, has_open_seat, is_open_watercraft))

	if is_vehicle:
		var seat_driver: PlayerController = null
		if has_open_seat:
			var drv: Variant = target_pawn.get("driver")
			if drv is PlayerController:
				seat_driver = drv as PlayerController
		if _last_fp_player != null and is_instance_valid(_last_fp_player) and _last_fp_player != seat_driver:
			_last_fp_player.set_first_person_hidden(false)
			_last_fp_player = null
		if seat_driver != null:
			seat_driver.set_first_person_hidden(first_person)
			_last_fp_player = seat_driver
		var telem: Dictionary = target_pawn.call("get_telemetry") as Dictionary
		speed_mps = float(telem.get("speed_mps", 0.0))
		desired_arm = float(telem.get("cam_dist", 7.8))
		anchor_offset = telem.get("cam_offset", Vector3(0.0, 2.0, 0.0))
		var veh_fwd := target_pawn.global_transform.basis.z * float(telem.get("forward_sign", 1.0))
		var vel: Vector3 = Vector3.ZERO
		if target_pawn is RigidBody3D:
			vel = (target_pawn as RigidBody3D).linear_velocity
		elif target_pawn is CharacterBody3D:
			vel = (target_pawn as CharacterBody3D).velocity
		var horiz_vel := Vector3(vel.x, 0.0, vel.z)
		horiz_speed_mps = horiz_vel.length() if vel.length_squared() > 0.001 else speed_mps
		var fwd_speed := vel.dot(veh_fwd)

		if not first_person:
			# Reverse-gear look-back timer & offset (> 0.6s)
			if fwd_speed < -1.5:
				_reverse_timer += dt
			else:
				_reverse_timer = 0.0

			var chase: Dictionary = CameraChaseMath.compute_chase_offset_and_arm(
				veh_fwd, horiz_vel, horiz_speed_mps, fwd_speed, _reverse_timer,
				reverse_lookback_delay, reverse_lookback_offset,
				look_ahead_distance, look_ahead_speed_mps, fov_max_speed_mps
			)
			desired_look_ahead = chase["look_ahead"] as Vector3
			desired_arm += float(chase["arm_bonus"])

			# Smooth velocity-aligned yaw-follow spring after 1.2s of no manual orbit
			var follow: Dictionary = CameraChaseMath.step_yaw_follow(
				yaw, _yaw_follow_vel, pitch, veh_fwd, horiz_vel, horiz_speed_mps,
				fwd_speed, _orbit_idle_timer, yaw_follow_stiffness, dt
			)
			yaw = float(follow["yaw"])
			_yaw_follow_vel = float(follow["yaw_vel"])
			pitch = float(follow["pitch"])
		else:
			_reverse_timer = 0.0
			_yaw_follow_vel = 0.0
			anchor_offset = telem.get("fpv_offset", Vector3(0.0, 1.35, 0.25))
			desired_arm = 0.0
	else:
		_reverse_timer = 0.0
		_yaw_follow_vel = 0.0
		if target_pawn is PlayerController:
			_last_fp_player = target_pawn as PlayerController
			_last_fp_player.set_first_person_hidden(first_person)
		if first_person:
			var crouch_drop := -0.45 if (target_pawn is PlayerController and (target_pawn as PlayerController).is_crouching) else 0.0
			anchor_offset = Vector3(0.0, 1.62 + crouch_drop, 0.0)
			desired_arm = 0.0
		elif aim_fov_override > 1.0:
			var cam_right := Vector3(cos(yaw), 0.0, -sin(yaw))
			anchor_offset = Vector3(0.0, 1.58, 0.0) + cam_right * 0.46
			desired_arm = 3.1
		else:
			anchor_offset = Vector3(0.0, 1.55, 0.0)
			desired_arm = 4.2

	_look_ahead_offset = _look_ahead_offset.lerp(desired_look_ahead, 1.0 - exp(-5.5 * dt))

	# Sub-frame physics interpolation of pawn origin to eliminate render/physics beat jitter
	var base_pos := target_pawn.global_position
	if _has_interp_sample and base_pos.distance_squared_to(_curr_pawn_pos) <= 64.0:
		var frac := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		base_pos = _prev_pawn_pos.lerp(_curr_pawn_pos, frac)
	else:
		_prev_pawn_pos = base_pos
		_curr_pawn_pos = base_pos
		_has_interp_sample = true

	# Position & orient rig (rotate FPV offset into world space)
	var target_pos := base_pos + ((target_pawn.global_transform.basis * anchor_offset) if (is_vehicle and first_person) else (anchor_offset + _look_ahead_offset))
	var prev_rig := global_position
	var pawn_step := (base_pos - _last_base_pos) if target_pawn == _last_target else Vector3.ZERO
	_last_base_pos = base_pos
	_last_target = target_pawn
	if global_position.distance_squared_to(target_pos) > 100.0:
		global_position = target_pos
	else:
		# Closes on a target that moved steadily through this frame, so an uneven frame time no
		# longer changes how far behind a fast car the camera sits.
		var follow_rate := CHASE_RATE if (is_vehicle and not first_person) else FOOT_RATE
		var trail := pawn_step / maxf(follow_rate * delta, 0.0001)
		global_position = target_pos - trail + (global_position - target_pos + pawn_step + trail) * exp(-follow_rate * delta)
		# Getting in or out moves the anchor by metres at once: glide there instead of jumping
		# (Task 1.9: the camera never moves more than about 2 m in a frame beyond the pawn's own move).
		var extra := global_position - prev_rig - pawn_step
		var cap := CAM_MAX_GLIDE_MPS * dt
		if extra.length() > cap:
			global_position = prev_rig + pawn_step + extra.limit_length(cap)
	rotation = Vector3(pitch, yaw, 0.0)
	var arm_next := lerpf(_spring_arm.spring_length, desired_arm, 1.0 - exp(-10.0 * dt))
	_spring_arm.spring_length = move_toward(_spring_arm.spring_length, arm_next, CAM_MAX_ARM_MPS * dt)

	# Dynamic speed FOV / ADS Scope Zoom (base_fov -> base_fov + max_speed_fov_boost)
	var fov_speed := horiz_speed_mps if is_vehicle else speed_mps
	var fov_spec: Dictionary = CameraChaseMath.compute_target_fov(
		SettingsManager.base_fov, fov_speed, fov_max_speed_mps, max_speed_fov_boost, aim_fov_override
	)
	_camera.fov = lerpf(_camera.fov, float(fov_spec["fov"]), 1.0 - exp(-float(fov_spec["rate"]) * dt))

	# Weight, shake, recoil and sway. The offset moves the arm's foot, so walls still stop it.
	var walking := target_pawn as CharacterBody3D
	_feel.frame(delta, yaw, not is_vehicle, walking != null and walking.is_on_floor(), first_person,
		aim_fov_override > 1.0, not directed, horiz_speed_mps if is_vehicle else _flat_speed(walking),
		clampf(_camera.fov / maxf(SettingsManager.base_fov, 1.0), 0.1, 1.0))
	_spring_arm.position = _feel.offset
	_camera.rotation = _feel.turn
	_camera.h_offset = _feel.shift.x
	_camera.v_offset = _feel.shift.y

static func _flat_speed(body: CharacterBody3D) -> float:
	return Vector2(body.velocity.x, body.velocity.z).length() if body != null else 0.0

func _set_cabin_muffle(on: bool) -> void:
	if on != _cabin_muffle_active:
		_cabin_muffle_active = on
		AudioManager.set_cabin_muffle(on)

func _exit_tree() -> void:
	_set_cabin_muffle(false)
