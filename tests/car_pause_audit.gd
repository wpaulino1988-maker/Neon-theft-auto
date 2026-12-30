extends Node3D
## Pausing a moving car or bike: it stands still and upright, then drives on at the same speed, also
## with another car against it. One moved while the game stood still (map travel, the race grid) stands
## where it was put.

var _checks := 0
var _failures := 0
var _seen := Vector3.ZERO
var _body: RigidBody3D = null


func _physics_process(_delta: float) -> void:
	if is_instance_valid(_body):
		_seen = _body.linear_velocity


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Moving at speed, then paused for a while.
func _drive_and_pause(speed: float) -> void:
	_body.sleeping = false
	_body.linear_velocity = _body.global_basis.z * (-speed if _body is CarVehicle else speed)
	if _body is CarVehicle:
		(_body as CarVehicle).sync_physics_origin()
	GameSession.paused = true
	await _steps(5)


func _ready() -> void:
	process_physics_priority = 100
	var was := [GameSession.started, GameSession.paused, GameSession.active_pawn]
	GameSession.started = true
	GameSession.paused = false
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.STATIC
	var plate := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000.0, 1.0, 2000.0)
	plate.shape = box
	plate.position.y = -0.5
	ground.add_child(plate)
	add_child(ground)
	var car := VehicleSpawner.spawn(self, "no_such_model", Vector3(0.0, 0.6, 0.0), 0.0) as CarVehicle
	var driver := Node3D.new()
	add_child(driver)
	car.enter_seat(driver)
	_body = car
	await _steps(60)

	await _drive_and_pause(30.0)
	GameSession.paused = false
	await _steps(2)
	_check(_seen.length() > 27.0, "a paused car went on at %.1f m/s instead of 30" % _seen.length())

	# A kinematic car (traffic, a cruiser) against its side.
	var other := CharacterBody3D.new()
	other.collision_layer = PhysicsLayers.VEHICLE
	var hull := CollisionShape3D.new()
	var hull_box := BoxShape3D.new()
	hull_box.size = Vector3(2.0, 1.3, 4.3)
	hull.shape = hull_box
	hull.position.y = 0.9
	other.add_child(hull)
	add_child(other)
	await _drive_and_pause(30.0)
	other.global_position = car.global_position + car.global_basis.x * 2.3
	await _steps(3)
	GameSession.paused = false
	await _steps(2)
	_check(_seen.length() > 27.0, "a car paused beside a cruiser went on at %.1f m/s instead of 30" % _seen.length())
	other.queue_free()
	await _steps(2)

	# What the world map and the race menu do while the game stands still, at the moment a key or a
	# button does it: between two frames, not in a physics step.
	await _drive_and_pause(30.0)
	await get_tree().process_frame
	var spot := Vector3(300.0, 0.6, 300.0)
	car.global_position = spot
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sync_physics_origin()
	GameSession.paused = false
	await _steps(30)
	_check(car.global_position.distance_to(spot) < 1.0, "a car moved during a pause stands %.1f m from there" % car.global_position.distance_to(spot))
	car.queue_free()

	var bike := VehicleSpawner.spawn(self, "bike", Vector3(-100.0, 0.6, 0.0), 0.0) as BikeVehicle
	bike.enter_seat(driver)
	_body = bike
	await _steps(60)
	bike.engine_force = bike.engine_power
	await _drive_and_pause(15.0)
	var from := bike.global_position
	await _steps(90)
	_check(bike.global_position.distance_to(from) < 0.1, "a bike rode %.1f m during a pause" % bike.global_position.distance_to(from))
	_check(bike.global_basis.y.y > 0.97, "a bike fell over during a pause (up %.2f)" % bike.global_basis.y.y)
	GameSession.paused = false
	await _steps(2)
	_check(absf(_seen.length() - 15.0) < 1.5, "a paused bike went on at %.1f m/s instead of 15" % _seen.length())
	await _drive_and_pause(15.0)
	await get_tree().process_frame
	spot = Vector3(-100.0, 0.6, 300.0)
	bike.global_position = spot
	bike.linear_velocity = Vector3.ZERO
	bike.angular_velocity = Vector3.ZERO
	bike.sync_physics_origin()
	GameSession.paused = false
	await _steps(30)
	_check(bike.global_position.distance_to(spot) < 1.0, "a bike moved during a pause stands %.1f m from there" % bike.global_position.distance_to(spot))
	bike.queue_free()

	var boat := VehicleSpawner.spawn(self, "speedboat", Vector3(-300.0, 0.6, 0.0), 0.0) as WatercraftVehicle
	boat.driver = driver
	boat.can_sleep = false
	_body = boat
	await _steps(10)
	await _drive_and_pause(20.0)
	await get_tree().process_frame
	spot = Vector3(-300.0, 0.6, 300.0)
	boat.global_position = spot
	boat.linear_velocity = Vector3.ZERO
	boat.angular_velocity = Vector3.ZERO
	if boat.has_method("sync_physics_origin"):
		boat.call("sync_physics_origin")
	GameSession.paused = false
	await _steps(30)
	_check(boat.global_position.distance_to(spot) < 1.0, "a boat moved during a pause stands %.1f m from there" % boat.global_position.distance_to(spot))
	boat.queue_free()
	await _steps(2)

	GameSession.started = was[0]
	GameSession.paused = was[1]
	GameSession.active_pawn = was[2]
	print("PASS car_pause_audit: %d checks" % _checks if _failures == 0 else "FAIL car_pause_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
