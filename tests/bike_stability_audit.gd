extends Node3D
## Parallel lanes keep the two steering directions independent at 60 Hz.
const Fleet = preload("res://tests/demo/vehicles.gd")
const NeedArt := preload("res://tests/need_art.gd")
const MODELS := ["motorcycle_sport", "spy_hypersport", "jawa_custom_bike", "motorcycle_street", "scooter"]
var _failures := 0
var _checks := 0

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(size: Vector3, pos: Vector3, yaw := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = PhysicsLayers.STATIC
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	add_child(b)
	b.global_position = pos
	b.rotation.y = yaw
	return b


func _fresh_row(tires: Array, span: float) -> Dictionary:
	return {"tires": tires, "miss": 0, "low": INF, "span": span, "rotation": 0.0, "yaw": 0.0, "up": 1.0, "demand": 0.0, "peak": 0.0}


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	_box(Vector3(1200, 1, 600), Vector3(0, -0.5, 120))
	var bikes: Array[BikeVehicle] = []
	var authored_hubs := {}
	for id: String in MODELS:
		for side in [-1, 1]:
			var bike := VehicleSpawner.spawn(self, id, Vector3(bikes.size() * 100 - 450, 0.6, 0)) as BikeVehicle
			var rider := Node3D.new()
			add_child(rider)
			bike.enter_seat(rider)
			bikes.append(bike)
			if bike.has_meta(&"embedded_bike_wheels"):
				for wheel in bike._wheels:
					var art := Fleet.tire_visual(wheel)
					if art != null:
						authored_hubs[wheel] = bike.to_local(art.global_position)
	for frame in 90:
		await get_tree().physics_frame
	var data: Array[Dictionary] = []
	for bike in bikes:
		var wheels := bike._wheels
		if wheels.size() != 2:
			push_error("Missing motorcycle wheels")
			get_tree().quit(1)
			return
		var span := absf(wheels[0].position.z - wheels[1].position.z)
		_check(wheels.size() == 2 and wheels[0].is_in_contact() and wheels[1].is_in_contact(), bike.model_id + " both wheels grounded")
		_check(is_zero_approx(wheels[0].position.x) and is_zero_approx(wheels[1].position.x), bike.model_id + " centred physics")
		var entry := VehicleVisuals.load_vehicle_entry(bike.model_id)
		var sockets: Dictionary = entry.wheel_sockets
		var tires := []
		if NeedArt.skip_part("bike_stability_audit", "4 checks of tyre fit and forks on " + bike.model_id, str(entry.body_glb)):
			# The rest is about driving: the physics wheel stands in for its tyre.
			for wheel in wheels:
				tires.append({"wheel": wheel, "center": Vector3.ZERO, "radius": wheel.wheel_radius, "miss": 0})
			data.append(_fresh_row(tires, span))
			continue
		if bike._visual == null:
			print("FAIL bike_stability_audit: %s has no model, though its file is here" % bike.model_id)
			AuditRun.finish(get_tree(), 1)
			return
		for wheel in wheels:
			var box := Fleet._bounds(Fleet.tire_visual(wheel), wheel)
			var radius := (box.size.y + box.size.z) * 0.25
			_check(box.has_volume() and box.get_center().length() < 0.06 and absf(radius - wheel.wheel_radius) < 0.06, bike.model_id + " tyre fit")
			tires.append({"wheel": wheel, "center": box.get_center(), "radius": radius, "miss": 0})
			var p: Array = sockets[str(wheel.name)].godot_pos
			var mount := bike._visual.transform * Vector3(p[0], p[1], p[2])
			if bike.has_meta(&"embedded_bike_wheels"):
				mount = authored_hubs.get(wheel, Vector3.INF)
			_check(absf(mount.x) < 0.01 and absf(mount.z - wheel.position.z) < 0.01, bike.model_id + " forks over wheels")
		data.append(_fresh_row(tires, span))
	var cmd := PawnInput.new()
	for tick in 690:
		for i in bikes.size():
			var bike := bikes[i]
			var speed := bike.linear_velocity.length()
			cmd.throttle = clampf((50.0 / 3.6 - speed) * 0.6, 0.0, 1.0)
			cmd.steer = (-1.0 if i % 2 == 0 else 1.0) if tick >= 480 and tick < 570 else 0.0
			bike.apply_pawn_input(cmd, 1.0 / 60.0)
			var row := data[i]
			for tire: Dictionary in row.tires:
				var wheel := tire.wheel as VehicleWheel3D
				var gap := wheel.to_global(tire.center).y - float(tire.radius)
				row.low = minf(row.low, gap)
				# Full-lock banking changes the vertical projection of the tyre.
				var lost := not wheel.is_in_contact() or (tick < 480 and absf(gap) > 0.08)
				tire.miss = int(tire.miss) + 1 if lost else 0
				row.miss = maxi(row.miss, tire.miss)
			if tick == 480:
				_check(absf(speed - 50.0 / 3.6) < 1.0, bike.model_id + " reached test speed")
			if tick >= 480:
				row.up = minf(row.up, bike.global_basis.y.y)
				row.rotation += absf(rad_to_deg(bike.angular_velocity.y)) / 60.0
				row.yaw += rad_to_deg(bike.angular_velocity.y) / 60.0
				row.peak = maxf(row.peak, absf(bike.angular_velocity.y))
				row.demand = maxf(row.demand, absf(tan(bike.steering)) * speed * speed / float(row.span))
		await get_tree().physics_frame
	for i in bikes.size():
		var row := data[i]
		var id := bikes[i].model_id
		row.erase("tires")
		print("[BIKE] ", id, " ", row)
		_check(row.miss < 5 and row.low >= -0.15, id + " rolling wheel contact")
		_check(row.demand <= BikeVehicle.MAX_CORNER_ACCEL + 0.05, id + " steering within grip budget")
		_check(row.up > 0.5 and absf(row.yaw) > 10.0 and row.rotation < 160.0 and row.peak < 3.0, id + " controlled turn")
		_check(absf(bikes[i].angular_velocity.y) < 0.3, id + " settled after release")
		if i % 2 == 1:
			_check(row.yaw * data[i - 1].yaw < 0, id + " turns both ways")
	# Tip each stopped bike. A tap must leave it down, a continuous hold rights it.
	for i in bikes.size():
		var bike := bikes[i]
		bike.linear_velocity = Vector3.ZERO
		bike.angular_velocity = Vector3.ZERO
		bike.global_transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(i * 100 - 450, 0.9, 0))
		bike.sync_physics_origin()
	cmd.reset()
	for tick in 220:
		cmd.flip_held = (tick >= 40 and tick < 58) or (tick >= 70 and tick < 160)
		for bike in bikes:
			if tick == 69:
				_check(bike._fallen and is_zero_approx(bike.extra_lean), bike.model_id + " stays down after tap")
			bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	for bike in bikes:
		_check(not bike._fallen and bike.global_basis.y.y > 0.95 and bike.global_position.y > -0.18, bike.model_id + " recovers on hold")
	print("PASS bike_stability_audit: %d checks" % _checks if _failures == 0 else "FAIL bike_stability_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
