class_name WatercraftVehicle
extends RigidBody3D
## Buoyant Jolt 3D RigidBody3D watercraft (Speedboat, Jetski, or Mini-Submarine).
## Works across the entire 2.4km Ocean & River WaterVolume3D and allows the player
## to beach or exit ANYWHERE into swimmable water or onto shore.

@export var display_name := "WaveRunner Speedboat"
@export_enum("speedboat", "jetski", "submarine") var craft_kind := "speedboat"
@export var paint_color := Color(0.95, 0.96, 0.98)
@export var accent_color := Color(0.12, 0.62, 0.92)

var driver: Node3D = null
var _sub_depth := 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	mass = 950.0 if craft_kind == "speedboat" else (320.0 if craft_kind == "jetski" else 1600.0)
	linear_damp = 1.4
	angular_damp = 3.2
	_build_hull()
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").register_vehicle(self)

func _exit_tree() -> void:
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").unregister_vehicle(self)

func _build_hull() -> void:
	var hull_mat := Build.matte(paint_color, 0.32)
	var acc_mat := Build.matte(accent_color, 0.35)
	var glass_mat := Build.glass(Color(0.25, 0.55, 0.72, 0.55))

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if craft_kind == "jetski":
		box.size = Vector3(1.15, 0.85, 2.8)
		Build.put_box(self, Vector3(1.05, 0.45, 2.6), Vector3(0, 0.22, 0), hull_mat)
		Build.put_box(self, Vector3(0.85, 0.35, 1.4), Vector3(0, 0.55, 0.1), acc_mat)
	elif craft_kind == "submarine":
		box.size = Vector3(2.2, 1.9, 6.2)
		Build.put_box(self, Vector3(2.0, 1.5, 5.8), Vector3(0, 0.5, 0), Build.matte(Color(0.95, 0.76, 0.12), 0.42))
		Build.put_cyl(self, 0.65, 1.2, Vector3(0, 1.55, 0.3), Build.matte(Color(0.22, 0.25, 0.30), 0.5))
		Build.put_box(self, Vector3(1.3, 0.7, 0.9), Vector3(0, 0.7, 2.7), glass_mat)
	else:
		box.size = Vector3(2.4, 1.25, 6.2)
		Build.put_box(self, Vector3(2.3, 0.72, 5.8), Vector3(0, 0.35, 0), hull_mat)
		Build.put_box(self, Vector3(2.36, 0.22, 5.9), Vector3(0, 0.68, 0), acc_mat)
		Build.put_box(self, Vector3(1.9, 0.52, 0.18), Vector3(0, 1.02, 0.9), glass_mat)
	col.shape = box
	col.position = Vector3(0, 0.5, 0)
	add_child(col)

func enter_seat(actor: Node3D) -> void:
	driver = actor

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	return global_position + global_transform.basis.x * 2.2 + Vector3(0.0, 1.1, 0.0)

func get_telemetry() -> Dictionary:
	return {
		"type": "boat",
		"name": display_name,
		"speed_mps": linear_velocity.length(),
		"altitude_m": global_position.y,
		"cam_dist": 8.6 if craft_kind != "jetski" else 5.8,
		"cam_offset": Vector3(0.0, 2.2, 0.0),
		"fpv_offset": Vector3(0.0, 1.35, 0.3),
	}

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return

	var water_info := {"in_water": false, "surface_y": 0.0}
	if has_node("/root/WorldRegistry"):
		water_info = get_node("/root/WorldRegistry").get_water_surface_at(global_position)

	var in_water: bool = bool(water_info.get("in_water", false))
	var surf_y: float = float(water_info.get("surface_y", 0.0))

	if in_water:
		var target_y := surf_y - (0.25 if craft_kind != "submarine" else _sub_depth)
		var depth := target_y - global_position.y
		apply_central_force(Vector3(0.0, depth * mass * 16.0 - linear_velocity.y * mass * 2.5, 0.0))
		# Self-righting buoyancy torque
		var up := global_transform.basis.y
		apply_torque(up.cross(Vector3.UP) * mass * 1.6)

	if driver == null or not in_water:
		return

	var throttle := Input.get_axis("move_back", "move_forward")
	var steer := Input.get_axis("move_right", "move_left")
	if has_node("/root/Gamepad"):
		var gp = get_node("/root/Gamepad")
		if gp.trigger_r() > 0.05 or gp.trigger_l() > 0.05:
			throttle = gp.trigger_r() - gp.trigger_l()
		if absf(gp.left_stick().x) > 0.05:
			steer = -gp.left_stick().x

	if craft_kind == "submarine":
		if Input.is_action_pressed("crouch"):
			_sub_depth = clampf(_sub_depth + 4.0 * delta, 0.2, 16.0)
		elif Input.is_action_pressed("jump"):
			_sub_depth = clampf(_sub_depth - 4.0 * delta, 0.2, 16.0)

	var thrust := (34.0 if craft_kind == "jetski" else 28.0) * mass
	apply_central_force(global_transform.basis.z * throttle * thrust)
	apply_torque(Vector3(0.0, steer * mass * 5.2, 0.0))
