class_name CameraRig
extends Node3D
## Unified SpringArm3D camera rig for on-foot, all 5 vehicle classes, and Exo-Suit.
## - Wall-safe SpringArm3D collision mask = PhysicsLayers.CAMERA_MASK (TERRAIN | STATIC; excludes PROP).
## - Supports seamless 3rd-person & 1st-person toggle (`V` / Right-Stick click).
## - Free mouse/stick orbit while driving with smooth auto-follow after 2.2s idle.
## - Dynamic speed FOV and trauma-based screen shake.

var yaw := 0.0
var pitch := -0.26
var first_person := false
var target_pawn: Node3D = null

var _orbit_idle_timer := 0.0
var _shake_trauma := 0.0
var _spring_arm: SpringArm3D
var _camera: Camera3D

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

	if has_node("/root/GameSession"):
		var gs = get_node("/root/GameSession")
		gs.camera_rig = self
		gs.pawn_changed.connect(_on_pawn_changed)
		if gs.active_pawn != null:
			target_pawn = gs.active_pawn

func _on_pawn_changed(new_pawn: Node3D) -> void:
	target_pawn = new_pawn
	_orbit_idle_timer = 2.5

func get_yaw() -> float:
	return yaw

func get_camera() -> Camera3D:
	return _camera

func add_shake(amount: float) -> void:
	_shake_trauma = minf(1.0, _shake_trauma + amount)

func _unhandled_input(event: InputEvent) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens := 0.0024
		var inv := false
		if has_node("/root/SettingsManager"):
			var sm = get_node("/root/SettingsManager")
			sens = sm.mouse_sensitivity
			inv = sm.invert_y
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens * (-1.0 if inv else 1.0), -1.25, 0.85)
		_orbit_idle_timer = 0.0

func _process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return
	if target_pawn == null or not is_instance_valid(target_pawn):
		return

	var dt := minf(delta, 0.05)

	# Toggle 1st / 3rd person view
	if Input.is_action_just_pressed("camera_toggle"):
		first_person = not first_person

	# Right-stick look
	if has_node("/root/Gamepad"):
		var rstick: Vector2 = get_node("/root/Gamepad").right_stick()
		if rstick.length() > 0.05:
			var psens := 2.8
			var inv := false
			if has_node("/root/SettingsManager"):
				var sm = get_node("/root/SettingsManager")
				psens = sm.pad_sensitivity
				inv = sm.invert_y
			yaw -= rstick.x * psens * dt
			pitch = clampf(pitch - rstick.y * psens * dt * (-1.0 if inv else 1.0), -1.25, 0.85)
			_orbit_idle_timer = 0.0

	_orbit_idle_timer += dt

	# Determine pawn type & camera anchor
	var is_vehicle := target_pawn.has_method("get_telemetry")
	var speed_mps := 0.0
	var desired_arm := 4.4
	var anchor_offset := Vector3(0.0, 1.65, 0.0)

	if is_vehicle:
		var telem: Dictionary = target_pawn.get_telemetry()
		speed_mps = float(telem.get("speed_mps", 0.0))
		desired_arm = float(telem.get("cam_dist", 7.8))
		anchor_offset = telem.get("cam_offset", Vector3(0.0, 2.0, 0.0))
		# Smooth auto-follow behind moving vehicle after 2.2s of no manual orbit
		if _orbit_idle_timer > 2.2 and speed_mps > 2.0 and not first_person:
			var veh_fwd := target_pawn.global_transform.basis.z
			var follow_yaw := atan2(-veh_fwd.x, -veh_fwd.z)
			yaw = lerp_angle(yaw, follow_yaw, minf(1.0, 3.2 * dt))
			pitch = lerpf(pitch, -0.22, minf(1.0, 2.5 * dt))
		if first_person:
			anchor_offset = telem.get("fpv_offset", Vector3(0.0, 1.35, 0.25))
			desired_arm = 0.0
	else:
		if first_person:
			anchor_offset = Vector3(0.0, 1.62, 0.0)
			desired_arm = 0.0
		else:
			anchor_offset = Vector3(0.0, 1.55, 0.0)
			desired_arm = 4.2

	# Position & orient rig
	var target_pos := target_pawn.global_position + anchor_offset
	global_position = global_position.lerp(target_pos, minf(1.0, 18.0 * dt))
	rotation = Vector3(pitch, yaw, 0.0)
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, desired_arm, minf(1.0, 10.0 * dt))

	# Dynamic speed FOV
	var base_fov := 72.0
	if has_node("/root/SettingsManager"):
		base_fov = get_node("/root/SettingsManager").base_fov
	var speed_fov := clampf(speed_mps * 0.32, 0.0, 18.0)
	_camera.fov = lerpf(_camera.fov, base_fov + speed_fov, minf(1.0, 6.0 * dt))

	# Trauma screen shake
	if _shake_trauma > 0.001:
		var mag := _shake_trauma * _shake_trauma * 0.24
		_camera.h_offset = randf_range(-mag, mag)
		_camera.v_offset = randf_range(-mag, mag)
		_shake_trauma = maxf(0.0, _shake_trauma - 2.4 * dt)
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
