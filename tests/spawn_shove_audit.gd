extends Node3D
## A police car first made in the middle of a chase must not be built at the world's middle and moved to
## its road from there: that threw a car standing at the middle of Downtown at 480 m/s. The same goes for
## anything a NodePool builds: here a hull the size of a big car.

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var was_started := GameSession.started
	GameSession.started = true
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.STATIC
	var plate := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	plate.shape = box
	plate.position.y = -0.5
	ground.add_child(plate)
	add_child(ground)
	var car := VehicleSpawner.spawn(self, "no_such_model", Vector3(1.0, 0.4, 1.0), 0.0) as CarVehicle
	car.can_sleep = false # as the car you drive
	for i in 60:
		await get_tree().physics_frame
	var police := PoliceModule.new()
	add_child(police)
	var before := car.global_position
	var top := 0.0
	# Straight away, so the two made while the game loads aren't there yet and a new one is.
	var cruiser := police._get_cruiser_pool(PoliceModule.CRUISER_MODEL).acquire() as PoliceCruiserAgent
	cruiser.reset_for_pursuit(Vector3(70.0, 0.4, 60.0), 26.0, police)
	cruiser.set_parked(true)
	for i in 6:
		await get_tree().physics_frame
		top = maxf(top, car.linear_velocity.length())
	_check(top < 1.0 and car.global_position.distance_to(before) < 0.3, "a new police car threw the car at the middle at %.0f m/s" % top)
	_check(cruiser.global_position.distance_to(Vector3(70.0, 0.4, 60.0)) < 0.5, "the police car isn't where it was called to: %s" % cruiser.global_position)
	await _any_pool(car)
	police.queue_free()
	car.queue_free()
	ground.queue_free()
	GameSession.started = was_started
	print("PASS spawn_shove_audit: %d checks" % _checks if _failures == 0 else "FAIL spawn_shove_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _any_pool(car: CarVehicle) -> void:
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(1.0, 0.4, 1.0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	for i in 40:
		await get_tree().physics_frame
	var before := car.global_position
	var pool := NodePool.new(self, func() -> Node:
		var body := CharacterBody3D.new()
		body.collision_layer = PhysicsLayers.VEHICLE
		body.collision_mask = PhysicsLayers.VEHICLE_MASK
		var hull := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.0, 1.45, 5.2)
		hull.shape = box
		hull.position.y = 0.825
		body.add_child(hull)
		return body)
	var made := pool.acquire() as Node3D
	made.global_position = Vector3(70.0, 0.4, 60.0)
	var top := 0.0
	for i in 6:
		await get_tree().physics_frame
		top = maxf(top, car.linear_velocity.length())
	_check(top < 1.0 and car.global_position.distance_to(before) < 0.3, "a body new from a pool threw the car at the middle at %.0f m/s" % top)
