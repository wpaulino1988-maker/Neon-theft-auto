extends RefCounted
## Start at the untouched spawn. Exercise PlayerController's interaction scan
## and input path without teleporting the player or calling enter_vehicle().
const Report = preload("res://tests/demo/report.gd")


func run(main: MainBootstrapper, report: Report) -> void:
	var tree := main.get_tree()
	var player := main.player
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "enter_exit", "handbrake"]:
		if not report.check(InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty(),
				"boot.input_map", "Missing or unbound action " + action):
			return
	var car: CarVehicle
	var bike: BikeVehicle
	for child: Node in main.vehicles_root.get_children():
		if child is CarVehicle and child.model_id == "mclaren_f1_1993":
			car = child
		elif child is BikeVehicle and child.model_id == "motorcycle_street":
			bike = child
	if not report.check(car != null and bike != null, "boot.starters", "Starter car or bike did not spawn"):
		return
	for body: RigidBody3D in [car, bike]:
		var p := body.global_position
		report.check(WorldRegistry.active_vehicles.has(body) and body.get_node_or_null("BodyVisual") != null,
			"boot.fleet", "Unregistered or missing starter model", {"node": str(body.get_path())})
		var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 1.5, PhysicsLayers.WORLD_SOLID)
		var hit := main.get_world_3d().direct_space_state.intersect_ray(query)
		var deck: Vector3 = hit.get("position", Vector3.INF)
		report.check(not hit.is_empty() and absf(p.y - deck.y) <= 0.18 and body.global_basis.y.y > 0.96,
			"boot.fleet_floor", "Starter fell, floated or tipped", {"vehicle": str(body.name), "at": str(p), "floor": str(deck)})
	var spawn := player.global_position
	# Walk toward the starter McLaren from the plaza spawn.
	var walk_action := "move_left" if car.global_position.x < spawn.x else "move_right"
	Input.action_press(walk_action)
	for tick: int in 120:
		await tree.physics_frame
		if tick >= 21 and Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(car.global_position.x, car.global_position.z)) < 2.6:
			break
	Input.action_release(walk_action)
	for tick: int in 10:
		await tree.physics_frame
	var walked := player.global_position - spawn
	report.metric("walk_m", walked.length())
	report.check(absf(walked.x) > 0.8 and absf(walked.y) < 0.35 and player.is_on_floor()
		and PlayerController.nearest_vehicle(player.global_position) == car,
		"boot.walk", "Walk into reach of the starter car without falling", {"delta": str(walked)})
	await _tap_enter(tree)
	if not report.check(player.is_in_vehicle and player.current_vehicle == car and GameSession.active_pawn == car,
			"boot.enter", "F did not hand control to the starter McLaren", {"at": str(player.global_position)}):
		return
	var start := car.global_position
	Input.action_press("move_forward")
	for tick: int in 75:
		await tree.physics_frame
		report.check(car.global_position.is_finite() and absf(car.global_position.y - start.y) < 0.45,
			"boot.drive_support", "Starter lost the downtown road", {"at": str(car.global_position)})
	Input.action_release("move_forward")
	var driven := car.global_position - start
	report.metric("drive_m", driven.length())
	report.check(driven.dot(Vector3.FORWARD) > 0.5 and main.camera_rig.target_pawn == car,
		"boot.drive", "W must drive north with the camera following", {"delta": str(driven)})
	Input.action_press("handbrake")
	for tick: int in 120:
		await tree.physics_frame
		if car.linear_velocity.length() < 0.4:
			break
	Input.action_release("handbrake")
	report.check(car.linear_velocity.length() < 1.0, "boot.brake", "Could not stop starter car before exit",
		{"speed_mps": car.linear_velocity.length()})
	await _tap_enter(tree)
	for tick: int in 55:
		await tree.physics_frame
	report.check(not player.is_in_vehicle and GameSession.active_pawn == player and main.camera_rig.target_pawn == player
		and player.visible and player.is_on_floor() and player.collision_layer == PhysicsLayers.PLAYER
		and player.global_position.distance_to(car.global_position) < 8.0,
		"boot.exit", "F did not restore the grounded player and camera", {"at": str(player.global_position)})


func _tap_enter(tree: SceneTree) -> void:
	Input.action_press("enter_exit")
	for tick: int in 2:
		await tree.physics_frame
	Input.action_release("enter_exit")
	await tree.physics_frame
