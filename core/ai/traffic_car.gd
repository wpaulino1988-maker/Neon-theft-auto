class_name TrafficCar
extends CharacterBody3D
## Ambient lane-following city & highway traffic car.
## Follows registered WorldRegistry.road_lanes with forward Jolt obstacle yielding.
## Pressing Enter/Exit near a TrafficCar seamlessly swaps it into a live drivable CarVehicle!

var display_name := "City Traffic Car"
var style := "sedan"
var paint_hex := 0x64748b
var lane_points: PackedVector3Array = PackedVector3Array()
var lane_closed := false
var speed_limit := 18.0
var _wp_idx := 0
var _speed := 0.0
var _visual: Node3D = null
var _ray: RayCast3D = null

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.3, 4.3)
	col.shape = box
	col.position = Vector3(0.0, 0.85, 0.0)
	add_child(col)

	_visual = CarMesh.build(style, paint_hex)
	add_child(_visual)

	_ray = RayCast3D.new()
	_ray.position = Vector3(0.0, 0.9, 2.25)
	_ray.target_position = Vector3(0.0, 0.0, 11.0)
	_ray.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC
	add_child(_ray)

	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").register_vehicle(self)

func _exit_tree() -> void:
	if has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").unregister_vehicle(self)

func enter_seat(actor: Node3D) -> void:
	# Convert this ambient traffic car into a real Jolt CarVehicle and seat the player!
	var parent := get_parent()
	var tf := global_transform
	var car := CarVehicle.new()
	car.display_name = display_name
	car.style = style
	car.paint_hex = paint_hex
	parent.add_child(car)
	car.global_transform = tf
	if actor.has_method("enter_vehicle"):
		actor.is_in_vehicle = false
		actor.current_vehicle = null
		actor.enter_vehicle(car)
	queue_free()

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return
	if lane_points.size() < 2:
		return

	var target := lane_points[_wp_idx]
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() < 4.5:
		_wp_idx += 1
		if _wp_idx >= lane_points.size():
			if lane_closed:
				_wp_idx = 0
			else:
				_wp_idx = 0
				global_position = lane_points[0] + Vector3(0.0, 0.4, 0.0)
				return
		target = lane_points[_wp_idx]
		to_target = target - global_position
		to_target.y = 0.0

	var blocked := _ray != null and _ray.is_colliding()
	var desired_spd := 0.0 if blocked else speed_limit
	_speed = move_toward(_speed, desired_spd, (18.0 if blocked else 8.0) * delta)

	if to_target.length_squared() > 0.01:
		var desired_yaw := atan2(to_target.x, to_target.z)
		rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, 5.5 * delta))

	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
