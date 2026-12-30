extends Node3D
## Fixed shallow-floor fixture isolates the post-exit spring arm from car buoyancy.
var failures := 0

func _check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		push_error("WATER005 " + msg)

func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(90, 20, 90)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.TERRAIN
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	col.shape = box
	ground.add_child(col)
	ground.position.y = -1.25
	add_child(ground)
	var player := (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(player)
	player.set_physics_process(false)
	player.position = Vector3(2.4, -0.7, 0)
	GameSession.player = player
	GameSession.set_active_pawn(player)
	var rig := CameraRig.new()
	add_child(rig)
	var car := VehicleSpawner.spawn(self, "bmw_e34", Vector3(0, -0.15, 0), 0.0) as CarVehicle
	player.enter_vehicle(car)
	car.freeze = true
	car.set_physics_process(false)
	rig.first_person = false
	rig.yaw = PI * 0.5
	rig.pitch = 0.0
	for tick in 12:
		await get_tree().physics_frame
	_check(GameSession.active_pawn == car and rig.target_pawn == car, "car controlled before exit")
	car.water_depth_m = sea.surface_y - car.global_position.y
	player.exit_current_vehicle()
	_check(GameSession.active_pawn == player and rig.target_pawn == player and not player.is_in_vehicle, "player regained control")
	var eye := player.global_position + Vector3.UP * 1.55
	var space := get_world_3d().direct_space_state
	var control := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + Vector3.RIGHT * 4.2, PhysicsLayers.VEHICLE))
	_check(control.get("collider") == car, "unobstructed arm length would place the car between camera and player")
	var blocked := 0
	var invalid := 0
	var cam := rig.get_camera()
	for tick in 60:
		await get_tree().physics_frame
		if tick < 20:
			continue
		var pos := cam.global_position
		var ray := PhysicsRayQueryParameters3D.create(eye, pos, PhysicsLayers.VEHICLE)
		if not space.intersect_ray(ray).is_empty():
			blocked += 1
		if not pos.is_finite() or pos.y < 0.1 or pos.distance_to(eye) < 0.4 or cam.is_position_behind(eye):
			invalid += 1
	print("WATER005 player=",player.global_position," eye=",eye," camera=",cam.global_position," blocked=",blocked," invalid=",invalid)
	_check(blocked == 0, "40 clear post-exit sightlines")
	_check(invalid == 0, "camera above the water, looking at the player")
	player.enter_vehicle(car)
	car.freeze = true
	await get_tree().physics_frame
	_check((rig._spring_arm.collision_mask & PhysicsLayers.VEHICLE) == 0, "vehicle chase excludes the vehicle layer")
	if failures == 0:
		print("PASS shore_exit_audit: 6 checks")
	else:
		print("FAIL shore_exit_audit: %d" % failures)
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)
