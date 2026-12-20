class_name CameraRig
extends Node3D
## Unified SpringArm3D camera rig for on-foot, all 5 vehicle classes, and Exo-Suit.
## - Wall-safe SpringArm3D collision mask = PhysicsLayers.CAMERA_MASK (TERRAIN | STATIC; excludes PROP).
## - Supports seamless 3rd-person & 1st-person toggle (`V` / Right-Stick click).
## - Free mouse/stick orbit while driving with smooth auto-follow after 2.2s idle.
## - Dynamic speed FOV and trauma-based screen shake.

@export_group("Dynamic Driving Camera")
@export var max_speed_fov_boost: float = 14.0
@export var fov_max_speed_mps: float = 55.0
@export var look_ahead_distance: float = 1.8
@export var look_ahead_speed_mps: float = 40.0
@export var yaw_follow_stiffness: float = 6.0
@export var reverse_lookback_delay: float = 0.6
@export var reverse_lookback_offset: float = 1.4

var yaw := 0.0
var pitch := -0.26
var first_person := false
var target_pawn: Node3D = null
var aim_fov_override: float = 0.0
var aim_sens_scale: float = 1.0

var _orbit_idle_timer := 0.0
var _shake_trauma := 0.0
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

func _apply_graphics_quality() -> void:
	if _camera == null:
		return
	match SettingsManager.get_effective_quality():
		"low":
			_camera.far = 800.0
		"high":
			_camera.far = 2400.0
		_:
			_camera.far = 1400.0

func _on_pawn_changed(new_pawn: Node3D) -> void:
	if _last_fp_player != null and is_instance_valid(_last_fp_player) and _last_fp_player != new_pawn:
		_last_fp_player.set_first_person_hidden(false)
		_last_fp_player = null
	target_pawn = new_pawn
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
			pitch = -0.22
	else:
		_has_interp_sample = false

func _physics_process(_delta: float) -> void:
	if target_pawn == null or not is_instance_valid(target_pawn):
		_has_interp_sample = false
		return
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
	_shake_trauma = minf(1.0, _shake_trauma + amount)

func _unhandled_input(event: InputEvent) -> void:
	if GameSession.paused or not GameSession.started:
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
	if Input.is_action_just_pressed("camera_toggle"):
		first_person = not first_person

	# Right-stick look
	var rstick: Vector2 = Gamepad.right_stick()
	if rstick.length() > 0.05:
		var psens := SettingsManager.pad_sensitivity
		var inv := SettingsManager.invert_y
		yaw -= rstick.x * psens * aim_sens_scale * dt
		pitch = clampf(pitch - rstick.y * psens * aim_sens_scale * dt * (-1.0 if inv else 1.0), -1.25, 0.85)
		_orbit_idle_timer = 0.0

	_orbit_idle_timer += dt

	# Determine pawn type & camera anchor
	var is_vehicle := target_pawn.has_method("get_telemetry")
	var speed_mps := 0.0
	var horiz_speed_mps := 0.0
	var desired_arm := 4.4
	var anchor_offset := Vector3(0.0, 1.65, 0.0)
	var desired_look_ahead := Vector3.ZERO

	# Closed cabins muffle the outside in first person; bikes and open boats don't.
	var open_seat_veh: bool = is_vehicle and ((target_pawn.has_method("has_open_seat") and bool(target_pawn.call("has_open_seat")))
		or (target_pawn is WatercraftVehicle and str(target_pawn.get("craft_kind")) != "submarine"))
	_set_cabin_muffle(first_person and is_vehicle and not open_seat_veh)

	if is_vehicle:
		var seat_driver: PlayerController = null
		if target_pawn.has_method("has_open_seat") and bool(target_pawn.call("has_open_seat")):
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

			if _reverse_timer > reverse_lookback_delay:
				var flat_back := Vector3(-veh_fwd.x, 0.0, -veh_fwd.z).normalized()
				desired_look_ahead = flat_back * reverse_lookback_offset
				desired_arm += 0.8
			elif horiz_speed_mps > 2.0 and fwd_speed > 0.5:
				var speed_t := clampf(horiz_speed_mps / maxf(look_ahead_speed_mps, 1.0), 0.0, 1.0)
				desired_look_ahead = horiz_vel.normalized() * (speed_t * look_ahead_distance)
			desired_arm += clampf(horiz_speed_mps / maxf(fov_max_speed_mps, 1.0), 0.0, 1.0) * 1.15

			# Smooth velocity-aligned yaw-follow spring after 1.2s of no manual orbit
			if _orbit_idle_timer > 1.2 and fwd_speed > 2.0:
				var follow_dir := veh_fwd
				if horiz_speed_mps > 4.0:
					var vel_blend := clampf((horiz_speed_mps - 4.0) / 28.0, 0.0, 1.0) * 0.55
					follow_dir = veh_fwd.lerp(horiz_vel.normalized(), vel_blend).normalized()
				var follow_yaw := atan2(-follow_dir.x, -follow_dir.z)
				var yaw_err := wrapf(follow_yaw - yaw, -PI, PI)
				var damping := 2.0 * sqrt(maxf(yaw_follow_stiffness, 0.5)) * 1.15
				_yaw_follow_vel += (yaw_err * yaw_follow_stiffness - _yaw_follow_vel * damping) * dt
				yaw = wrapf(yaw + _yaw_follow_vel * dt, -PI, PI)
				pitch = lerpf(pitch, -0.22, 1.0 - exp(-3.2 * dt))
			else:
				_yaw_follow_vel = lerpf(_yaw_follow_vel, 0.0, 1.0 - exp(-10.0 * dt))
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
	if global_position.distance_squared_to(target_pos) > 100.0:
		global_position = target_pos
	else:
		var follow_rate := 22.0 if (is_vehicle and not first_person) else 30.0
		global_position = global_position.lerp(target_pos, 1.0 - exp(-follow_rate * dt))
	rotation = Vector3(pitch, yaw, 0.0)
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, desired_arm, 1.0 - exp(-10.0 * dt))

	# Dynamic speed FOV / ADS Scope Zoom (base_fov -> base_fov + max_speed_fov_boost)
	var base_fov := SettingsManager.base_fov
	var fov_speed := horiz_speed_mps if is_vehicle else speed_mps
	var fov_t := clampf(fov_speed / maxf(fov_max_speed_mps, 1.0), 0.0, 1.0)
	var speed_fov := lerpf(fov_t, fov_t * fov_t, 0.35) * max_speed_fov_boost
	var target_fov := aim_fov_override if aim_fov_override > 1.0 else (base_fov + speed_fov)
	var fov_rate := 16.0 if aim_fov_override > 1.0 else 5.5
	_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-fov_rate * dt))

	# Trauma screen shake
	if _shake_trauma > 0.001:
		var mag := _shake_trauma * _shake_trauma * 0.24
		_camera.h_offset = randf_range(-mag, mag)
		_camera.v_offset = randf_range(-mag, mag)
		_shake_trauma = maxf(0.0, _shake_trauma - 2.4 * dt)
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0

func _set_cabin_muffle(on: bool) -> void:
	if on != _cabin_muffle_active:
		_cabin_muffle_active = on
		AudioManager.set_cabin_muffle(on)

func _exit_tree() -> void:
	_set_cabin_muffle(false)
