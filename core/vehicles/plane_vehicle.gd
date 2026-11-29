class_name PlaneVehicle
extends CharacterBody3D
## Jolt 3D Fixed-Wing Aircraft controller: smooth throttle lever, aerodynamic lift,
## banking roll, pitch climb/dive, runway takeoff & landing, and mid-air bailout.

@export var display_name := "Horizon 787 Airliner"
@export var max_speed := 92.0
@export var takeoff_speed := 24.0

const MODEL_PATH := "res://assets/vehicles/plane_787/scene.gltf"
static var _plane_scene: PackedScene = null

var driver: Node3D = null
var throttle := 0.0
var _speed := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
	_yaw = rotation.y
	_build_plane()
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").register_vehicle(self)

func _exit_tree() -> void:
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").unregister_vehicle(self)

func _build_plane() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 3.6, 16.0)
	col.shape = box
	col.position = Vector3(0.0, 2.0, 0.0)
	add_child(col)

	if _plane_scene == null and ResourceLoader.exists(MODEL_PATH):
		_plane_scene = load(MODEL_PATH) as PackedScene
	if _plane_scene != null:
		var inst := _plane_scene.instantiate()
		inst.scale = Vector3(0.45, 0.45, 0.45)
		add_child(inst)
	else:
		var white := Build.matte(Color(0.94, 0.95, 0.97), 0.35)
		var blue := Build.matte(Color(0.14, 0.44, 0.84), 0.4)
		Build.put_cyl(self, 1.3, 15.0, Vector3(0, 2.2, 0), white)
		Build.put_box(self, Vector3(16.0, 0.3, 2.8), Vector3(0, 2.0, 0.5), white)
		Build.put_box(self, Vector3(0.3, 3.2, 2.4), Vector3(0, 3.8, -6.4), blue)

func enter_seat(actor: Node3D) -> void:
	driver = actor

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	throttle = 0.0
	return global_position + global_transform.basis.x * 5.0 + Vector3(0.0, 1.2, 0.0)

func get_telemetry() -> Dictionary:
	return {
		"type": "plane",
		"name": display_name,
		"speed_mps": velocity.length(),
		"altitude_m": global_position.y,
		"throttle": throttle,
		"cam_dist": 22.0,
		"cam_offset": Vector3(0.0, 4.2, 0.0),
		"fpv_offset": Vector3(0.0, 2.6, 5.5),
	}

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return

	if driver == null:
		_speed = move_toward(_speed, 0.0, 14.0 * delta)
		velocity = global_transform.basis.z * _speed + Vector3(0.0, -9.8 if not is_on_floor() else 0.0, 0.0)
		move_and_slide()
		return

	# Throttle up/down via Sprint/Jump or Gamepad triggers
	if Input.is_action_pressed("sprint") or Input.is_action_pressed("jump"):
		throttle = minf(1.0, throttle + 0.55 * delta)
	elif Input.is_action_pressed("crouch"):
		throttle = maxf(0.0, throttle - 0.65 * delta)
	if has_node("/root/Gamepad"):
		var gp = get_node("/root/Gamepad")
		if gp.trigger_r() > 0.05:
			throttle = minf(1.0, throttle + gp.trigger_r() * 0.65 * delta)
		if gp.trigger_l() > 0.05:
			throttle = maxf(0.0, throttle - gp.trigger_l() * 0.75 * delta)

	var pitch_in := Input.get_axis("move_forward", "move_back")
	var roll_in := Input.get_axis("move_right", "move_left")
	if has_node("/root/Gamepad"):
		var ls: Vector2 = get_node("/root/Gamepad").left_stick()
		if ls.length() > 0.05:
			roll_in = -ls.x
			pitch_in = ls.y

	_speed = lerpf(_speed, throttle * max_speed, 0.9 * delta)
	var airborne := not is_on_floor() or _speed >= takeoff_speed

	if airborne:
		_roll = clampf(lerpf(_roll, roll_in * 0.85, 3.0 * delta), -0.95, 0.95)
		_yaw += _roll * 1.1 * delta
		_pitch = clampf(_pitch + pitch_in * 1.15 * delta, -0.58, 0.58)
		if absf(pitch_in) < 0.05:
			_pitch = lerpf(_pitch, 0.0, 0.6 * delta)
	else:
		_roll = lerpf(_roll, 0.0, 6.0 * delta)
		_pitch = maxf(0.0, lerpf(_pitch, 0.0, 5.0 * delta))
		_yaw += roll_in * 0.85 * delta

	rotation = Vector3(-_pitch, _yaw, -_roll)
	var fwd := global_transform.basis.z
	velocity = fwd * _speed
	if _speed < takeoff_speed and not is_on_floor():
		velocity.y -= (takeoff_speed - _speed) * 0.55
	move_and_slide()
