extends Node3D
## Actual South Beach wading coordinates from the slow-entry drive.
var failures := 0

func check(ok: bool, detail: String) -> void:
	print("SHORE ", detail, " ", ok)
	if not ok:
		failures += 1
		push_error("Assertion failed: " + detail)

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate() as MainBootstrapper
	add_child(main)
	for i in 90:
		await get_tree().physics_frame
	GameSession.started = true
	GameSession.paused = false
	var player := main.player
	var rig := main.camera_rig
	var camera := rig.get_node("SpringArm3D/Camera3D") as Camera3D
	var point := Vector3(659.77, 0.35, 540.68)
	var car := VehicleSpawner.spawn(main.vehicles_root, "bmw_e34", point, 1.267) as CarVehicle
	player.global_position = point + Vector3.UP * 1.5
	player.enter_vehicle(car)
	check(player.is_in_vehicle and car.driver == player, "driver seated")
	for i in 90:
		await get_tree().physics_frame
	print("SHORE settled ", car.global_position, " water depth ", car.water_depth_m)
	check(car.water_depth_m > 0.02 and car.water_depth_m < 0.45 and not car.engine_drowned, "shallow water")
	var start := car.global_position
	Input.action_press("move_forward", 0.5)
	var throttle := 0.0
	for i in 120:
		if (car.global_position - start).dot(-car.global_basis.z) > 1.0:
			break
		await get_tree().physics_frame
		throttle = maxf(throttle, car.throttle_input)
	Input.action_release("move_forward")
	var advance := (car.global_position - start).dot(-car.global_basis.z)
	check(advance > 0.05 and throttle > 0.1 and not car.engine_drowned, "wading advance %.3f throttle %.2f" % [advance, throttle])
	check(car.water_depth_m > 0.02 and player.is_in_vehicle, "wet before exit")
	player.exit_current_vehicle()
	check(GameSession.active_pawn == player and not player.is_in_vehicle and car.driver == null, "foot control")
	for i in 24:
		await get_tree().physics_frame
	var eye := player.global_position + Vector3.UP * 1.35
	var sight := PhysicsRayQueryParameters3D.create(eye, camera.global_position, PhysicsLayers.VEHICLE)
	var hit := get_world_3d().direct_space_state.intersect_ray(sight)
	check(hit.is_empty() and player.get_visual_root().is_visible_in_tree() and camera.is_position_in_frustum(eye), "unblocked player in camera")
	rig.yaw = PI * 0.5
	var foot := player.global_position
	Input.action_press("move_forward")
	for i in 60:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var progress := foot.x - player.global_position.x
	check(progress > 0.3 and GameSession.active_pawn == player, "walking shoreward %.3f m" % progress)
	if failures == 0:
		print("PASS shore_control_audit: real wading, dismount and movement")
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)
