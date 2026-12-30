extends Node3D
## Headless parked tire-contact audit (VEH-011):
## Verifies parked passenger_sedan and audi_r8_v10 keep wheel mesh bottoms on the
## road plane (y = 0) across light settling, modal pause (GameSession.paused = true),
## resume, premature Jolt sleep, wear_full_model() swap, and full control spawn.

const NeedArt := preload("res://tests/need_art.gd")
const EXPECTED_CHECKS := 15
const MODELS := ["passenger_sedan", "audi_r8_v10"]

var _checks := 0
var _failures := 0
var _with_wheels := true # without the models the physics tyre is measured


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false

	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.STATIC
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	col.shape = box
	ground.add_child(col)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0)
	await _wait_physics(2)

	for i in MODELS.size():
		await _audit_model(MODELS[i], Vector3(float(i) * 12.0, 0.75, 0.0))

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	ground.queue_free()

	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran" % [_checks, EXPECTED_CHECKS - 1])
	if _failures == 0:
		print("PASS parked_contact_audit: %d checks" % _checks)
	else:
		print("FAIL parked_contact_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _wait_physics(frames: int) -> void:
	for _f in frames:
		await get_tree().physics_frame


func _world_min_y(node: Node) -> float:
	var min_y := INF
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.get_aabb()
			var xf := mi.global_transform
			for cx in [0, 1]:
				for cy in [0, 1]:
					for cz in [0, 1]:
						var corner := Vector3(
							aabb.position.x + aabb.size.x * cx,
							aabb.position.y + aabb.size.y * cy,
							aabb.position.z + aabb.size.z * cz
						)
						var wy := (xf * corner).y
						if wy < min_y:
							min_y = wy
	for child in node.get_children():
		var cy := _world_min_y(child)
		if cy < min_y:
			min_y = cy
	return min_y


func _avg_wheel_min_y(car: CarVehicle) -> float:
	var total := 0.0
	var count := 0
	for w in car.wheel_array:
		if is_instance_valid(w) and is_instance_valid(w.wheel_node):
			var wy := _world_min_y(w.wheel_node) if _with_wheels else (w.wheel_node as Node3D).global_position.y - w.tire_radius
			if is_finite(wy):
				total += wy
				count += 1
	return total / float(count) if count > 0 else NAN


func _audit_model(model: String, pos: Vector3) -> void:
	var sockets: Dictionary = VehicleVisuals.load_vehicle_entry(model)["wheel_sockets"]
	_with_wheels = not NeedArt.skip_part("parked_contact_audit", "the wheel models of %s, its physics tyres are measured instead" % model, str(sockets["FL"]["stock_glb"]))
	var car := VehicleSpawner.spawn_parked(self, model, pos, 0.0, -1)
	_check(car != null, "%s spawn_parked succeeds" % model)
	if car == null:
		return

	# 1. Light parked settles on y = 0 without burying tires.
	await _wait_physics(90)
	var pre_car_y := car.global_position.y
	var pre_min_y := _avg_wheel_min_y(car)
	print("[VEH011] %s light_settled car_y=%.4f wheel_min=%.4f light=%s rest=%s sleep=%s" % [
		model, pre_car_y, pre_min_y, car.wears_light, car._resting, car.sleeping
	])
	_check(pre_min_y > -0.06 and pre_min_y < 0.12,
		"%s settled light wheels touch road plane (min_y %.4f)" % [model, pre_min_y])

	# 2. Modal pause (GameSession.paused = true) must NOT collapse suspension under gravity.
	GameSession.paused = true
	await _wait_physics(60)
	var paused_car_y := car.global_position.y
	var paused_min_y := _avg_wheel_min_y(car)
	print("[VEH011] %s modal_paused60 car_y=%.4f wheel_min=%.4f d_car=%.4f d_min=%.4f" % [
		model, paused_car_y, paused_min_y, paused_car_y - pre_car_y, paused_min_y - pre_min_y
	])
	_check(absf(paused_car_y - pre_car_y) < 0.02 and absf(paused_min_y - pre_min_y) < 0.02,
		"%s holds height during 60-tick modal pause (d_car %.4f, d_min %.4f)" % [model, paused_car_y - pre_car_y, paused_min_y - pre_min_y])

	# 3. Resume keeps car settled.
	GameSession.paused = false
	await _wait_physics(20)
	var resumed_min_y := _avg_wheel_min_y(car)
	_check(absf(resumed_min_y - pre_min_y) < 0.03,
		"%s stays settled after modal resume (min_y %.4f vs %.4f)" % [model, resumed_min_y, pre_min_y])

	# 4. Premature sleep while compressed/unsettled must wake and recover rather than lock buried.
	ParkedLightCar.wake(car)
	car.global_position.y = pre_car_y - 0.18
	car.sleeping = true
	car.sync_physics_origin()
	await _wait_physics(40)
	var recovered_min_y := _avg_wheel_min_y(car)
	print("[VEH011] %s premature_sleep_recovered car_y=%.4f wheel_min=%.4f rest=%s sleep=%s" % [
		model, car.global_position.y, recovered_min_y, car._resting, car.sleeping
	])
	_check(recovered_min_y > -0.06,
		"%s recovers from premature compressed sleep (min_y %.4f)" % [model, recovered_min_y])

	# 5. Activating full model causes no vertical jump and keeps wheel contact.
	var before_full_y := car.global_position.y
	ParkedLightCar.wake(car)
	ParkedLightCar.wear_full_model(car)
	await _wait_physics(30)
	var full_y := car.global_position.y
	var full_min_y := _avg_wheel_min_y(car)
	print("[VEH011] %s full_settled30 car_y=%.4f wheel_min=%.4f d_car=%.4f light=%s" % [
		model, full_y, full_min_y, full_y - before_full_y, car.wears_light
	])
	_check(not car.wears_light and absf(full_y - before_full_y) < 0.05 and full_min_y > -0.06 and full_min_y < 0.12,
		"%s full model activation keeps height and tire contact (d_car %.4f, min_y %.4f)" % [model, full_y - before_full_y, full_min_y])
	car.queue_free()
	await _wait_physics(2)

	# 6. Full-model control spawn matches road contact.
	var ctrl := VehicleSpawner.spawn(self, model, pos + Vector3(0.0, 0.0, 8.0), 0.0) as CarVehicle
	await _wait_physics(90)
	var ctrl_min_y := _avg_wheel_min_y(ctrl)
	print("[VEH011] %s control_full90 car_y=%.4f wheel_min=%.4f" % [model, ctrl.global_position.y, ctrl_min_y])
	_check(ctrl_min_y > -0.06 and ctrl_min_y < 0.12,
		"%s control full model wheels touch road plane (min_y %.4f)" % [model, ctrl_min_y])
	ctrl.queue_free()
	await _wait_physics(2)
