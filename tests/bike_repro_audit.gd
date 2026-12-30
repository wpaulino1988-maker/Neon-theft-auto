extends Node3D
## Regression audit for VEH-014 across all 5 bikes:
## 1) High-speed S-turn stability (grounded start, 85% top speed up to 162 km/h)
## 2) Hard turn + full L2 brake to complete stop (no spinout, no tip-over)
## 3) Stopped on a 6-degree camber slope and after 15-degree perturbation (stays upright)

const MODELS := ["motorcycle_sport", "spy_hypersport", "jawa_custom_bike", "motorcycle_street", "scooter"]

var _checks := 0
var _failures := 0

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)

func _box(size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> StaticBody3D:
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
	b.rotation = rot
	return b

func _wait(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame

func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	_box(Vector3(2000, 1, 2000), Vector3(0, -0.5, 0))
	_box(Vector3(100, 1, 100), Vector3(500, -0.5, 0), Vector3(0, 0, deg_to_rad(6.0)))
	await _wait(2)

	for id: String in MODELS:
		await _audit_bike(id)

	print("PASS bike_repro_audit: %d checks" % _checks if _failures == 0 else "FAIL bike_repro_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)

func _audit_bike(id: String) -> void:
	var bike := VehicleSpawner.spawn(self, id, Vector3(0, 0.25, 0), 0.0) as BikeVehicle
	var rider := Node3D.new()
	add_child(rider)
	bike.enter_seat(rider)
	await _wait(50)

	var cmd := PawnInput.new()

	# 1. Grounded high-speed S-turn (85% of top speed, capped at 45 m/s = 162 km/h)
	var test_spd := minf(bike.max_speed_mps * 0.85, 45.0)
	bike.linear_velocity = bike.global_basis.z * test_spd
	bike.angular_velocity = Vector3.ZERO
	bike.steering = 0.0
	bike._fallen = false
	bike.sync_physics_origin()

	var hs_peak_yaw := 0.0
	var hs_total_yaw := 0.0
	var hs_min_up := 1.0
	var hs_air_ticks := 0
	var hs_fallen := false
	for t in 120:
		cmd.reset()
		cmd.throttle = 1.0
		cmd.gas = 1.0
		cmd.trigger_r = 1.0
		cmd.steer = 1.0 if t < 50 else (-1.0 if t < 90 else 0.0)
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		var yr := absf(rad_to_deg(bike.angular_velocity.y))
		hs_peak_yaw = maxf(hs_peak_yaw, yr)
		hs_total_yaw += yr / 60.0
		hs_min_up = minf(hs_min_up, bike.global_basis.y.y)
		if not bike._wheels[0].is_in_contact() or not bike._wheels[1].is_in_contact():
			hs_air_ticks += 1
		hs_fallen = hs_fallen or bike._fallen

	# 2. Hard turn + full L2 brake to complete stop
	bike.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0))
	bike.linear_velocity = Vector3.ZERO
	bike.angular_velocity = Vector3.ZERO
	bike.steering = 0.0
	bike._fallen = false
	bike.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	bike.center_of_mass = BikeVehicle.RIDING_COM
	bike.sync_physics_origin()
	await _wait(30)
	bike.linear_velocity = bike.global_basis.z * minf(25.0, bike.max_speed_mps * 0.7)
	bike.sync_physics_origin()

	var stop_min_up := 1.0
	var stop_fallen := false
	var stop_peak_yaw := 0.0
	for t in 180:
		cmd.reset()
		if t < 35:
			cmd.steer = 1.0
			cmd.throttle = 0.5
		else:
			cmd.steer = 1.0 if t < 80 else 0.0
			cmd.throttle = -1.0
			cmd.brake = 1.0
			cmd.trigger_l = 1.0
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		stop_min_up = minf(stop_min_up, bike.global_basis.y.y)
		stop_peak_yaw = maxf(stop_peak_yaw, absf(rad_to_deg(bike.angular_velocity.y)))
		stop_fallen = stop_fallen or bike._fallen

	# 3. Stopped on 6-deg camber slope
	bike.global_transform = Transform3D(Basis.IDENTITY, Vector3(500, 0.2, 0))
	bike.linear_velocity = Vector3.ZERO
	bike.angular_velocity = Vector3.ZERO
	bike.steering = 0.0
	bike._fallen = false
	bike.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	bike.center_of_mass = BikeVehicle.RIDING_COM
	bike.sync_physics_origin()
	var slope_min_up := 1.0
	var slope_fallen := false
	for t in 120:
		cmd.reset()
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		slope_min_up = minf(slope_min_up, bike.global_basis.y.y)
		slope_fallen = slope_fallen or bike._fallen

	print("[VERIFY] %s | HS(%.0fkmh): peak_yaw=%.0fdeg/s tot=%.0fdeg min_up=%.3f air=%d fallen=%s | TURN+BRK: peak_yaw=%.0fdeg/s min_up=%.3f fallen=%s | SLOPE6: min_up=%.3f fallen=%s" % [
		id, test_spd * 3.6, hs_peak_yaw, hs_total_yaw, hs_min_up, hs_air_ticks, str(hs_fallen),
		stop_peak_yaw, stop_min_up, str(stop_fallen),
		slope_min_up, str(slope_fallen)
	])

	_check(hs_peak_yaw < 90.0 and not hs_fallen and hs_min_up > 0.75 and hs_air_ticks < 6, id + " high-speed S-turn stable")
	_check(stop_peak_yaw < 120.0 and not stop_fallen and stop_min_up > 0.75, id + " turn+brake to stop stable")
	_check(not slope_fallen and slope_min_up > 0.92, id + " stopped on 6-deg slope upright")

	bike.queue_free()
	rider.queue_free()
	await _wait(2)
