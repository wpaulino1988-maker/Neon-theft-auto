extends "res://tests/wheel_alignment_audit.gd"
## Drive all six art imports on one pad with real stock wheel hubs and pawn input.
const GevpWheel := preload("res://addons/gevp/scripts/wheel.gd")
const Roster = preload("res://modules/traffic/traffic_roster.gd")
const IDS := ["pocket_mustard", "reheat_88", "four_sight", "fender_blender", "rattle_cage", "lime_and_punishment"]


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	SettingsManager.graphics_quality = OS.get_environment("ART_QUALITY") if OS.has_environment("ART_QUALITY") else "medium"
	_check(SettingsManager.get_effective_quality() == SettingsManager.graphics_quality, "graphics preset")
	print("ART quality ", SettingsManager.get_effective_quality(), " fleet ", VehicleVisuals.list_all_vehicles().size())
	var pad := StaticBody3D.new()
	pad.collision_layer = PhysicsLayers.WORLD_SOLID
	pad.add_to_group(&"Road")
	pad.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	shape.position.y = -0.5
	pad.add_child(shape)
	add_child(pad)
	# A 3.5 m lane with rigid boundaries and a square 30 cm step.
	for side in [-1.0, 1.0]:
		_block(Vector3(60.0 + side * 1.85, 0.6, 6), Vector3(0.2, 1.2, 18))
	_block(Vector3(60, 0.15, 6), Vector3(3.45, 0.30, 1.2))
	# Without the six models the drive itself is still judged.
	var no_model := {}
	for id: String in IDS:
		if NeedArt.skip_part("art_fleet_audit", "%d checks of the body and wheel models of %s" % [21 if id == "fender_blender" else 16, id], str(VehicleVisuals.load_vehicle_entry(id)["body_glb"])):
			no_model[id] = true
	var cars: Array[CarVehicle] = []
	var rotor: Node3D
	var initial := Basis.IDENTITY
	for id: String in IDS:
		var entry := VehicleVisuals.load_vehicle_entry(id)
		_check(not entry.is_empty() and Roster.classify_traffic_entry(entry) == "", id + " sandbox")
		var car := VehicleSpawner.spawn(self, id, Vector3(cars.size() * 12, 0.5, 0), 0) as CarVehicle
		if car == null:
			_check(false, id + " spawn")
			continue
		cars.append(car)
		var body := car.get_node_or_null("BodyVisual") as Node3D
		if not no_model.has(id):
			_check(body != null and not body.find_children("*", "MeshInstance3D", true, false).is_empty(), id + " body")
		_check(not car.find_children("*", "CollisionShape3D", false, false).is_empty(), id + " collision")
		var driver := Node3D.new()
		add_child(driver)
		car.enter_seat(driver)
		if id == "fender_blender":
			rotor = car.find_child("AirScrew", true, false) as Node3D
			if rotor:
				initial = rotor.basis
	for tick in SETTLE:
		await get_tree().physics_frame
	for car in cars:
		var id := car.model_id
		var wheels := _collect_wheels(car)
		if not no_model.has(id):
			_check(wheels.size() == 4, id + " stock wheels")
		var donor := str(CarSpecAndModHelper.HANDLING_DONORS[id])
		var ref := VehicleVisuals.load_vehicle_entry(donor)
		var cat := str(ref.get("category", "car"))
		var spec := CarSpecAndModHelper.compute_catalog_physics(cat, cat, donor, car._size_m.z)
		_check(is_equal_approx(car.front_torque_split, float(spec.front_torque_split)), id + " torque split")
		for wn in wheels:
			var wheel := wn.mount as GevpWheel
			var bounds := _bounds(car, wn.mesh)
			_check(bounds.size.y > 0.35 and bounds.get_center().distance_to(car.to_local(wn.hub.global_position)) < HUB_TOL, id + " hub")
			_check(wheel.is_colliding(), id + " road contact")
			var powered := id != "pocket_mustard" or wheel.name in [&"FL", &"FR"]
			_check(car.drive_wheels.has(wheel) == powered, id + " driven axle " + str(wheel.name))
	if cars.size() != IDS.size():
		_abort("missing art vehicle")
		return
	var lime := cars.back() as CarVehicle
	_check(lime._size_m.x <= 2.8, "street width")
	for side in [-1.0, 1.0]:
		for wheel in [lime.front_left_wheel, lime.front_right_wheel]:
			wheel.steer(side, lime.max_steering_angle)
			_check(absf(wheel.rotation_degrees.y) <= 35.0, "Lime inside tyre clearance")
			wheel.steer(0.0, lime.max_steering_angle)
	for speed in [0.0, 35.0, 50.0]:
		lime._lime_rear_steer(speed / 3.6)
		for side in [-1.0, 1.0]:
			for wheel in [lime.rear_left_wheel, lime.rear_right_wheel]:
				wheel.steer(side, lime.max_steering_angle)
				var angle: float = -side * rad_to_deg(wheel.rotation.y - wheel.toe)
				_check(absf(angle - (7.08 if speed == 0 else 3.54 if speed < 50 else 0.0)) < 0.6, "rear steering fade")
				wheel.steer(0.0, lime.max_steering_angle)
	lime._lime_rear_steer(0.0)
	var launch := CarBurnout.new(lime)
	_check(launch.all_wheels and lime.drive_wheels.size() == 4, "four-wheel launch")
	launch.stop()
	_check(is_equal_approx(lime.front_torque_split, 0.45), "4WD restored after launch")
	var highest := 0.0
	var crossed := false
	var onset := -1
	var full := -1
	var lane_offset := 0.0
	var baseline := lime.get_torque_at_rpm(4000)
	var cmd := PawnInput.new()
	for tick in 215:
		cmd.reset()
		cmd.throttle = 1.0
		cmd.steer = 0.55 if tick > 188 else 0.0
		for car in cars:
			car.apply_pawn_input(cmd, 1.0 / 60)
		await get_tree().physics_frame
		if not crossed:
			lane_offset = maxf(lane_offset, absf(lime.global_position.x - 60.0))
			highest = maxf(highest, lime.global_position.y)
			crossed = lime.global_position.z > 9.0 and lime.global_basis.y.y > 0.9
		if tick == 40:
			_check(is_equal_approx(lime.get_torque_at_rpm(4000), baseline), "turbo lag")
		var ratio := lime.get_torque_at_rpm(4000) / baseline
		if onset < 0 and ratio > 1.05:
			onset = tick
		if full < 0 and ratio > 3.55:
			full = tick
	print("LIME boost starts ", onset / 60.0, " s, full ", full / 60.0, " s, base ", baseline, " boosted ", lime.get_torque_at_rpm(4000))
	_check(onset > 45 and full > onset, "boost response")
	_check(lane_offset + lime._size_m.x * 0.5 < 1.75, "street lane edge clearance")
	print("LIME lane exit ", lime.global_position, " height ", highest)
	_check(crossed and highest > 0.06 and highest < 0.80, "Lime climbs and clears 30 cm step upright")
	_check(lime.get_torque_at_rpm(4000) > baseline * 3, "full turbo")
	await get_tree().process_frame
	await get_tree().process_frame
	for car in cars:
		var speed := -car.global_basis.z.dot(car.linear_velocity)
		_check(speed > 1.0 and car.global_basis.y.y > 0.85, car.model_id + " upright drive")
		_check(absf(car.front_left_wheel.rotation.y) > 0.02, car.model_id + " turn")
		print("ART ", car.model_id, " m/s ", speed, " front share ", car.front_torque_split, " powered ", car.drive_wheels.size())
		if car.model_id == "fender_blender":
			for wn in _collect_wheels(car):
				var guard := car.find_child("Guard" + str(wn.mount.get_meta(&"catalog_slot")), true, false) as Node3D
				_check(guard != null and guard.global_position.distance_to(wn.hub.global_position) < 0.025, "guard follows hub")
	if not no_model.has("fender_blender"):
		_check(rotor != null and not rotor.basis.is_equal_approx(initial), "propeller spins")
	cmd.reset()
	for tick in 24:
		lime.apply_pawn_input(cmd, 1.0 / 60)
		await get_tree().physics_frame
	_check(is_equal_approx(lime.get_torque_at_rpm(4000), baseline), "turbo lift")
	for car in cars:
		car.queue_free()
	await get_tree().physics_frame
	if SettingsManager.graphics_quality == "medium":
		for id: String in IDS:
			if not no_model.has(id):
				await _audit_model(id, "car")
	print("PASS art_fleet_audit: %d checks" % _checks if _failures == 0 else "FAIL art_fleet_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures else 0)


func _block(pos: Vector3, size: Vector3) -> void:
	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = PhysicsLayers.WORLD_SOLID
	obstacle.add_to_group(&"Road")
	obstacle.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	obstacle.add_child(shape)
	obstacle.position = pos
	add_child(obstacle)
