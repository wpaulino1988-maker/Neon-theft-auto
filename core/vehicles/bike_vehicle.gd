class_name BikeVehicle
extends VehicleBody3D
## Jolt 3D VehicleBody3D motorcycle with upright gyro stabilization, cornering lean,
## and agile acceleration.

@export var display_name := "Apex Street Bike"
@export var paint_hex := 0x16a34a
@export var engine_power := 260.0
@export var max_speed_mps := 46.0

var driver: Node3D = null
var _visual: Node3D = null

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	mass = 260.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.35, 0.0)
	_build_bike()
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").register_vehicle(self)

func _exit_tree() -> void:
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").unregister_vehicle(self)

func _build_bike() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 1.05, 2.2)
	col.shape = box
	col.position = Vector3(0.0, 0.65, 0.0)
	add_child(col)

	_visual = CarMesh.build("bike", paint_hex)
	add_child(_visual)

	for spec in [["Front", Vector3(0.0, 0.45, 0.98), true, false], ["Rear", Vector3(0.0, 0.45, -0.95), false, true]]:
		var w := VehicleWheel3D.new()
		w.name = spec[0]
		w.position = spec[1]
		w.use_as_steering = spec[2]
		w.use_as_traction = spec[3]
		w.wheel_radius = 0.44
		w.wheel_rest_length = 0.18
		w.suspension_travel = 0.22
		w.suspension_stiffness = 38.0
		w.damping_compression = 3.6
		w.damping_relaxation = 4.2
		w.wheel_friction_slip = 3.4
		add_child(w)

func enter_seat(actor: Node3D) -> void:
	driver = actor

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	engine_force = 0.0
	brake = 12.0
	return global_position + global_transform.basis.x * 1.8 + Vector3(0.0, 0.6, 0.0)

func get_telemetry() -> Dictionary:
	return {
		"type": "bike",
		"name": display_name,
		"speed_mps": linear_velocity.length(),
		"altitude_m": global_position.y,
		"cam_dist": 5.4,
		"cam_offset": Vector3(0.0, 1.55, 0.0),
		"fpv_offset": Vector3(0.0, 1.38, 0.2),
	}

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return

	# Active upright gyro stabilization torque so the 2-wheeler stays balanced
	var up := global_transform.basis.y
	var target_lean := -steering * clampf(linear_velocity.length() / 16.0, 0.0, 0.8) * 0.65
	var desired_up := (Vector3.UP + global_transform.basis.x * target_lean).normalized()
	var tilt_axis := up.cross(desired_up)
	apply_torque(tilt_axis * 480.0 - angular_velocity * Vector3(22.0, 0.0, 48.0))

	if driver == null:
		engine_force = 0.0
		brake = 8.0
		return

	var throttle := Input.get_axis("move_back", "move_forward")
	var steer_in := Input.get_axis("move_right", "move_left")
	if has_node("/root/Gamepad"):
		var gp = get_node("/root/Gamepad")
		var rt: float = gp.trigger_r()
		var lt: float = gp.trigger_l()
		if rt > 0.05 or lt > 0.05:
			throttle = rt - lt
		if absf(gp.left_stick().x) > 0.05:
			steer_in = -gp.left_stick().x

	steering = move_toward(steering, steer_in * 0.42, 4.5 * delta)
	var boost := 1.35 if Input.is_action_pressed("sprint") else 1.0
	if absf(throttle) > 0.04:
		brake = 0.0
		engine_force = throttle * engine_power * boost if linear_velocity.length() < max_speed_mps * boost else 0.0
	else:
		engine_force = 0.0
		brake = 2.0
