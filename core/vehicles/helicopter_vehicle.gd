class_name HelicopterVehicle
extends CharacterBody3D
## Jolt 3D Helicopter controller: vertical takeoff, hover, tilt-to-accelerate,
## spinning main & tail rotors, and universal rooftop/helipad/hill landing.

@export var display_name := "UH-60 Utility Helicopter"
@export var max_horiz_speed := 42.0
@export var max_climb_speed := 16.0

const MODEL_PATH := "res://assets/vehicles/blackhawk/scene.gltf"
static var _heli_scene: PackedScene = null

var driver: Node3D = null
var _rotor_speed := 0.0
var _main_rotor: Node3D = null
var _tail_rotor: Node3D = null
var _visual: Node3D = null
var _yaw := 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
	_yaw = rotation.y
	_build_heli()
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").register_vehicle(self)

func _exit_tree() -> void:
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").unregister_vehicle(self)

func _build_heli() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.2, 2.8, 9.2)
	col.shape = box
	col.position = Vector3(0.0, 1.4, 0.0)
	add_child(col)

	_visual = Node3D.new()
	add_child(_visual)

	if _heli_scene == null and ResourceLoader.exists(MODEL_PATH):
		_heli_scene = load(MODEL_PATH) as PackedScene
	if _heli_scene != null:
		var inst := _heli_scene.instantiate()
		inst.scale = Vector3(0.85, 0.85, 0.85)
		_visual.add_child(inst)
	else:
		# Clean procedural utility helicopter fallback
		var hull := Build.matte(Color(0.24, 0.28, 0.30), 0.55)
		var glass := Build.glass(Color(0.22, 0.45, 0.62, 0.6))
		Build.put_box(_visual, Vector3(2.2, 1.6, 5.2), Vector3(0, 1.4, 0.4), hull)
		Build.put_box(_visual, Vector3(1.9, 0.9, 1.4), Vector3(0, 1.5, 2.8), glass)
		Build.put_box(_visual, Vector3(0.55, 0.65, 5.2), Vector3(0, 1.5, -4.4), hull)

	# Dedicated spinning rotor hubs
	_main_rotor = Node3D.new()
	_main_rotor.position = Vector3(0.0, 3.15, 0.2)
	var blade_mat := Build.matte(Color(0.14, 0.15, 0.17), 0.5)
	Build.put_box(_main_rotor, Vector3(9.6, 0.07, 0.32), Vector3.ZERO, blade_mat)
	Build.put_box(_main_rotor, Vector3(0.32, 0.07, 9.6), Vector3.ZERO, blade_mat)
	_visual.add_child(_main_rotor)

	_tail_rotor = Node3D.new()
	_tail_rotor.position = Vector3(0.42, 2.0, -6.4)
	Build.put_box(_tail_rotor, Vector3(0.06, 1.8, 0.18), Vector3.ZERO, blade_mat)
	_visual.add_child(_tail_rotor)

func enter_seat(actor: Node3D) -> void:
	driver = actor

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	return global_position + global_transform.basis.x * 3.0 + Vector3(0.0, 0.6, 0.0)

func get_telemetry() -> Dictionary:
	return {
		"type": "heli",
		"name": display_name,
		"speed_mps": velocity.length(),
		"altitude_m": global_position.y,
		"cam_dist": 13.5,
		"cam_offset": Vector3(0.0, 3.0, 0.0),
		"fpv_offset": Vector3(0.0, 1.85, 2.2),
	}

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return

	var target_rpm := 18.0 if driver != null else 0.0
	_rotor_speed = lerpf(_rotor_speed, target_rpm, 2.4 * delta)
	if _main_rotor != null:
		_main_rotor.rotate_y(_rotor_speed * delta)
	if _tail_rotor != null:
		_tail_rotor.rotate_x(_rotor_speed * 1.4 * delta)

	if driver == null:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		if not is_on_floor():
			velocity.y -= 14.0 * delta
		else:
			velocity.y = 0.0
		_visual.rotation.x = lerpf(_visual.rotation.x, 0.0, 4.0 * delta)
		_visual.rotation.z = lerpf(_visual.rotation.z, 0.0, 4.0 * delta)
		move_and_slide()
		return

	var pitch_in := Input.get_axis("move_back", "move_forward")
	var yaw_in := Input.get_axis("move_right", "move_left")
	var climb_in := 0.0
	if Input.is_action_pressed("jump") or Input.is_action_pressed("sprint"):
		climb_in += 1.0
	if Input.is_action_pressed("crouch"):
		climb_in -= 1.0
	if has_node("/root/Gamepad"):
		var gp = get_node("/root/Gamepad")
		if gp.trigger_r() > 0.05 or gp.trigger_l() > 0.05:
			climb_in = gp.trigger_r() - gp.trigger_l()
		var ls: Vector2 = gp.left_stick()
		if ls.length() > 0.05:
			yaw_in = -ls.x
			pitch_in = -ls.y

	_yaw += yaw_in * 1.65 * delta
	rotation.y = _yaw

	var fwd := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var target_h := fwd * (pitch_in * max_horiz_speed)
	velocity.x = lerpf(velocity.x, target_h.x, 2.2 * delta)
	velocity.z = lerpf(velocity.z, target_h.z, 2.2 * delta)
	velocity.y = lerpf(velocity.y, climb_in * max_climb_speed, 3.2 * delta)

	_visual.rotation.x = lerpf(_visual.rotation.x, pitch_in * 0.24, 4.0 * delta)
	_visual.rotation.z = lerpf(_visual.rotation.z, yaw_in * 0.22, 4.0 * delta)
	move_and_slide()
