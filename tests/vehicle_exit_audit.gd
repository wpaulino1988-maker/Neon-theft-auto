extends Node3D
## Headless checks for Sprint 06 vehicle exits: getting out lands the player on open ground
## next to the vehicle, never inside a wall and never off the edge of a pier or deck over a
## drop. The vehicle's own exit side is kept when it is safe. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 22
const DECK_EDGE_X := 20.0

var _failures := 0
var _checks := 0
var _player: PlayerController


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = pos
	return body


func _ground_drop(pos: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 30.0, PhysicsLayers.WORLD_SOLID)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return INF if hit.is_empty() else pos.y - (hit["position"] as Vector3).y


func _exit_from(car_pos: Vector3) -> Dictionary:
	var car := VehicleSpawner.spawn(self, "sedan", car_pos, 0.0)
	for _i in 20:
		await get_tree().physics_frame
	_player.enter_vehicle(car)
	await get_tree().physics_frame
	_player.exit_current_vehicle()
	var pos := _player.global_position
	var side := pos.x - car.global_position.x # world x: which side of the car they got out
	var res := {"pos": pos, "side": side, "drop": _ground_drop(pos), "car": car}
	return res


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	# A 40 m square deck with its edge at x = 20, and the sea floor 12 m below.
	_box(Vector3(0.0, -0.5, 0.0), Vector3(2.0 * DECK_EDGE_X, 1.0, 40.0), PhysicsLayers.TERRAIN)
	_box(Vector3(0.0, -12.5, 0.0), Vector3(400.0, 1.0, 400.0), PhysicsLayers.TERRAIN)
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.global_position = Vector3(-10.0, 1.0, 10.0)
	await get_tree().physics_frame

	# Open ground: the vehicle's own exit side is kept.
	var open := await _exit_from(Vector3(0.0, 0.4, 0.0))
	var default_side: float = signf(float(open.side))
	_check(float(open.drop) < 2.0, "on open ground the player lands on the ground (drop %.2f m)" % float(open.drop))
	(open.car as Node).queue_free()

	# Getting out in the middle of a nitrous burst: its glow goes out with the driver.
	var burst := VehicleSpawner.spawn(self, "sedan", Vector3(0.0, 0.4, 0.0), 0.0) as CarVehicle
	await get_tree().physics_frame
	_player.enter_vehicle(burst)
	burst._nitro_unlocked = true
	var cmd := PawnInput.new()
	cmd.throttle = 1.0
	cmd.sprint = true
	burst.apply_pawn_input(cmd, 1.0 / 60.0)
	_check(burst._nitro_exhaust_light != null and burst._nitro_exhaust_light.visible, "the nitrous glow never came on")
	_player.exit_current_vehicle()
	await get_tree().physics_frame
	_check(not burst._nitro_exhaust_light.visible, "an empty parked car keeps its nitrous glow")
	burst.queue_free()

	# Deck edge on the exit side: the player gets out on the other side, not over the drop.
	var edge_x := DECK_EDGE_X - 1.3 if default_side > 0.0 else -DECK_EDGE_X + 1.3
	var edge := await _exit_from(Vector3(edge_x, 0.4, 0.0))
	_check(float(edge.drop) < 2.0, "at a deck edge the player does not step off over the drop (drop %.2f m at %s)" % [float(edge.drop), str(edge.pos)])
	_check(signf(float(edge.side)) == -default_side, "they get out on the deck side instead")
	(edge.car as Node).queue_free()

	# A wall on the exit side: out the other side, clear of the wall.
	var wall := _box(Vector3(6.0 * default_side, 1.5, -8.0), Vector3(0.4, 3.0, 8.0), PhysicsLayers.STATIC)
	var walled := await _exit_from(Vector3(6.0 * default_side - 1.6 * default_side, 0.4, -8.0))
	_check(signf(float(walled.side)) == -default_side and float(walled.drop) < 2.0, "with a wall on the exit side they get out the other side (side %.2f)" % float(walled.side))
	(walled.car as Node).queue_free()
	wall.free()

	# Deck edge on the exit side and a wall on the other: out at the front or back, on the deck.
	var w2 := _box(Vector3(edge_x - 1.6 * default_side, 1.5, 10.0), Vector3(0.4, 3.0, 6.0), PhysicsLayers.STATIC)
	var boxed := await _exit_from(Vector3(edge_x, 0.4, 10.0))
	_check(not _player.is_in_vehicle and float(boxed.drop) < 2.0, "between a wall and the edge they still land on the deck (drop %.2f m at %s)" % [float(boxed.drop), str(boxed.pos)])
	(boxed.car as Node).queue_free()
	w2.free()

	# A narrow alley, walls close on both sides: out at the front or back, on the ground, not the roof.
	var a1 := _box(Vector3(-1.5, 1.5, -15.0), Vector3(0.4, 3.0, 6.0), PhysicsLayers.STATIC)
	var a2 := _box(Vector3(1.5, 1.5, -15.0), Vector3(0.4, 3.0, 6.0), PhysicsLayers.STATIC)
	var alley := await _exit_from(Vector3(0.0, 0.4, -15.0))
	_check(float(alley.drop) < 2.0 and absf(float(alley.side)) < 1.2, "in a narrow alley they get out at the front or back on the ground (drop %.2f m at %s)" % [float(alley.drop), str(alley.pos)])
	(alley.car as Node).queue_free()
	a1.free()
	a2.free()

	await _audit_moving_alley()
	await _audit_wreck_offer()
	await _audit_moving_vehicles()
	await _audit_maybach()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS vehicle_exit_audit: %d checks" % _checks if _failures == 0 else "FAIL vehicle_exit_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


## Rolling down a narrow alley, walls close on both sides: out behind the car, never in front of it.
func _audit_moving_alley() -> void:
	for way: float in [-1.0, 1.0]:
		var walls: Array[StaticBody3D] = []
		for x: float in [-1.5, 1.5]:
			walls.append(_box(Vector3(x, 1.5, 0.0), Vector3(0.4, 3.0, 36.0), PhysicsLayers.STATIC))
		var car := VehicleSpawner.spawn(self, "sedan", Vector3(0.0, 0.4, 0.0), 0.0) as CarVehicle
		for _i in 30:
			await get_tree().physics_frame
		_player.heal_full()
		_player.enter_vehicle(car)
		car.sleeping = false
		car.linear_velocity = Vector3(0.0, 0.0, way * 7.0)
		await get_tree().physics_frame
		_player.exit_current_vehicle(true)
		var behind := (_player.global_position.z - car.global_position.z) * way < 0.0
		var hit := false
		for _i in 90:
			await get_tree().physics_frame
			hit = hit or _player.is_knocked_down or _player.armor < _player.max_armor
		_check(behind and not hit, "rolling %s in an alley the driver gets out behind the car (behind %s, run over by it %s)" % ["forward" if way < 0.0 else "backward", behind, hit])
		car.free()
		for w in walls:
			w.free()


## A wreck cannot be entered, so it is not offered either, and it does not hide the good car next to it.
func _audit_wreck_offer() -> void:
	var wreck := VehicleSpawner.spawn(self, "sedan", Vector3(0.0, 0.4, 0.0), 0.0) as CarVehicle
	var good := VehicleSpawner.spawn(self, "sedan", Vector3(5.4, 0.4, 0.0), 0.0) as CarVehicle
	for _i in 10:
		await get_tree().physics_frame
	var from := Vector3(2.4, 0.4, 0.0) # nearer the wreck
	wreck.take_damage(wreck.hp)
	_check(wreck.wrecked and PlayerController.nearest_vehicle(from) == good, "beside a wreck the good car next to it is offered")
	good.free()
	_check(PlayerController.nearest_vehicle(from) == null, "a wreck alone is not offered")
	wreck.free()


## Getting out while it rolls: your own vehicle does not run you over. The player acts before the
## vehicles in each tick, as in the game, so the hit sensor looks right after the exit.
func _audit_moving_vehicles() -> void:
	for id: String in ["motorcycle_sport", "sedan"]:
		for mps: float in [12.0, 24.0]:
			var ride := VehicleSpawner.spawn(self, id, Vector3(-8.0, 0.5, 0.0), 0.0) as RigidBody3D
			for _i in 30:
				await get_tree().physics_frame
			_player.heal_full()
			_player.enter_vehicle(ride)
			ride.sleeping = false
			ride.linear_velocity = Vector3(0.0, 0.0, -mps if ride is CarVehicle else mps)
			await get_tree().physics_frame
			Input.action_press("enter_exit")
			await get_tree().physics_frame
			await get_tree().physics_frame
			Input.action_release("enter_exit")
			var out := not _player.is_in_vehicle
			var hit := false
			for _i in 90:
				await get_tree().physics_frame
				hit = hit or _player.is_knocked_down or _player.armor < _player.max_armor
			_check(out and not hit, "out of a %s at %.0f m/s: not run over by it (hp %.0f, armor %.0f)" % [id, mps, _player.hp, _player.armor])
			ride.free()


func _audit_maybach() -> void:
	var car := VehicleSpawner.spawn(self, "mercedes_maybach_2022", Vector3(0, 0.6, 8), 0.0) as CarVehicle
	_check(car != null, "the catalog Maybach spawned")
	if car == null:
		return
	_box(Vector3(0, 2, 2), Vector3(8, 4, 1), PhysicsLayers.STATIC)
	for i in 60:
		await get_tree().physics_frame
	_player.enter_vehicle(car)
	car.sleeping = false
	car.linear_velocity = Vector3(0, 0, -100.0 / 3.6)
	for i in 60:
		await get_tree().physics_frame
	_check(car.hp < car.max_hp and not car.wrecked and car.driver == _player, "the Maybach takes nonfatal wall damage and retains its driver")
	var triangle := InputEventJoypadButton.new()
	triangle.button_index = JOY_BUTTON_Y
	triangle.pressed = true
	Input.parse_input_event(triangle)
	Input.flush_buffered_events()
	await get_tree().physics_frame
	await get_tree().physics_frame
	triangle.pressed = false
	Input.parse_input_event(triangle)
	Input.flush_buffered_events()
	_check(not _player.is_in_vehicle and GameSession.active_pawn == _player, "a PS4 Triangle event returns control after impact")
	_player.enter_vehicle(car)
	car.take_damage(car.hp)
	_check(car.wrecked and not _player.is_in_vehicle and GameSession.active_pawn == _player, "a wreck ejects the driver")
	_player.enter_vehicle(car)
	_check(not _player.is_in_vehicle and GameSession.active_pawn == _player, "a wreck cannot claim the player or active pawn")
	if _player.is_in_vehicle:
		_player.exit_current_vehicle()
	car.repair_full()
	_player.enter_vehicle(car)
	car.queue_free()
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(not _player.is_in_vehicle and GameSession.active_pawn == _player and _player.visible, "losing the occupied car restores the on-foot player")
