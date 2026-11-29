class_name CarVehicle
extends VehicleBody3D
## Jolt 3D VehicleBody3D car controller with 4 VehicleWheel3Ds, suspension,
## handbrake drift, boost, vehicle-to-vehicle collisions, and CarMesh visuals.

@export var display_name := "Sports Coupe"
@export var style := "sports"        # sedan | coupe | sports | suv | hyper | f1 | tank
@export var paint_hex := 0xd4352c
@export var engine_power := 420.0
@export var max_steer := 0.44
@export var max_speed_mps := 42.0

var driver: Node3D = null
var _wheels: Array[VehicleWheel3D] = []
var _visual: Node3D = null

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	mass = 1350.0 if style != "suv" else 1850.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.25, 0.0)
	_build_chassis_and_wheels()
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").register_vehicle(self)

func _exit_tree() -> void:
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").unregister_vehicle(self)

func _build_chassis_and_wheels() -> void:
	if _visual != null:
		return
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 1.15, 4.35)
	col.shape = box
	col.position = Vector3(0.0, 0.92, 0.0)
	add_child(col)

	_visual = CarMesh.build(style, paint_hex)
	add_child(_visual)

	# 4 Jolt VehicleWheel3D nodes (+Z is forward)
	var wheel_specs := [
		["FL", Vector3(-0.96, 0.44, 1.42), true, true],
		["FR", Vector3(0.96, 0.44, 1.42), true, true],
		["RL", Vector3(-0.96, 0.44, -1.42), false, true],
		["RR", Vector3(0.96, 0.44, -1.42), false, true],
	]
	for ws in wheel_specs:
		var w := VehicleWheel3D.new()
		w.name = ws[0]
		w.position = ws[1]
		w.use_as_steering = ws[2]
		w.use_as_traction = ws[3]
		w.wheel_radius = 0.42
		w.wheel_rest_length = 0.24
		w.suspension_travel = 0.28
		w.suspension_stiffness = 46.0
		w.damping_compression = 4.2
		w.damping_relaxation = 5.0
		w.wheel_friction_slip = 3.2
		add_child(w)
		_wheels.append(w)

func enter_seat(actor: Node3D) -> void:
	driver = actor

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	engine_force = 0.0
	brake = 18.0
	steering = 0.0
	return global_position + global_transform.basis.x * 2.5 + Vector3(0.0, 0.8, 0.0)

func get_telemetry() -> Dictionary:
	return {
		"type": "car",
		"name": display_name,
		"speed_mps": linear_velocity.length(),
		"altitude_m": global_position.y,
		"cam_dist": 7.6,
		"cam_offset": Vector3(0.0, 2.0, 0.0),
		"fpv_offset": Vector3(0.0, 1.32, 0.25),
	}

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return
	if driver == null:
		engine_force = 0.0
		brake = 10.0
		return

	var throttle := Input.get_axis("move_back", "move_forward")
	var steer_in := Input.get_axis("move_right", "move_left")
	if has_node("/root/Gamepad"):
		var gp = get_node("/root/Gamepad")
		var rt: float = gp.trigger_r()
		var lt: float = gp.trigger_l()
		if rt > 0.05 or lt > 0.05:
			throttle = rt - lt
		var lx: float = gp.left_stick().x
		if absf(lx) > 0.05:
			steer_in = -lx

	var speed := linear_velocity.length()
	var speed_factor := clampf(1.0 - speed / (max_speed_mps * 1.45), 0.22, 1.0)
	steering = move_toward(steering, steer_in * max_steer * speed_factor, 3.8 * delta)

	var boost := 1.45 if Input.is_action_pressed("sprint") else 1.0
	if absf(throttle) > 0.04:
		var fwd_speed := linear_velocity.dot(global_transform.basis.z)
		if (throttle > 0.0 and fwd_speed < -1.5) or (throttle < 0.0 and fwd_speed > 1.5):
			engine_force = 0.0
			brake = 28.0
		else:
			brake = 0.0
			engine_force = (throttle * engine_power * boost) if speed < max_speed_mps * boost else 0.0
	else:
		engine_force = 0.0
		brake = 2.5

	# Handbrake drift
	var handbrake := Input.is_action_pressed("jump")
	for i in _wheels.size():
		if i >= 2:
			_wheels[i].wheel_friction_slip = 1.15 if handbrake else 3.2
	if handbrake:
		brake = 22.0
