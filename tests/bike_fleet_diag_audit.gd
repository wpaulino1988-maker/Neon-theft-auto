extends Node3D
## Staged diagnostic audit for VEH-013 across all 5 bikes:
## motorcycle_sport, spy_hypersport, jawa_custom_bike, motorcycle_street, scooter.
## Measures clean-road launch & braking, matched-speed lean, rider seat transform
## vs body bounds, wheel alignment/contact, and rider enter/exit retention.

const NeedArt := preload("res://tests/need_art.gd")
const EXPECTED_CHECKS := 21
const BIKES := ["motorcycle_sport", "spy_hypersport", "jawa_custom_bike", "motorcycle_street", "scooter"]

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_player: Node3D = GameSession.player
	GameSession.started = true
	GameSession.paused = false

	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.STATIC
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1000.0, 1.0, 1000.0)
	col.shape = box
	ground.add_child(col)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0)
	await _wait_physics(2)

	for i in BIKES.size():
		await _audit_bike(BIKES[i], Vector3(float(i) * 14.0, 0.75, 0.0))

	ground.queue_free()
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	GameSession.active_pawn = prev_pawn
	GameSession.player = prev_player

	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran" % [_checks, EXPECTED_CHECKS - 1])
	print("PASS bike_fleet_diag_audit: %d checks" % _checks if _failures == 0 else "FAIL bike_fleet_diag_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _wait_physics(frames: int) -> void:
	for _f in frames:
		await get_tree().physics_frame


func _world_aabb(node: Node) -> AABB:
	var result := AABB()
	var has := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.get_aabb()
			var xf := mi.global_transform
			for cx in [0, 1]:
				for cy in [0, 1]:
					for cz in [0, 1]:
						var pt := xf * Vector3(
							aabb.position.x + aabb.size.x * cx,
							aabb.position.y + aabb.size.y * cy,
							aabb.position.z + aabb.size.z * cz
						)
						if not has:
							result = AABB(pt, Vector3.ZERO)
							has = true
						else:
							result = result.expand(pt)
	for child in node.get_children():
		var ca := _world_aabb(child)
		if ca.size != Vector3.ZERO:
			if not has:
				result = ca
				has = true
			else:
				result = result.merge(ca)
	return result


func _audit_bike(model: String, pos: Vector3) -> void:
	var bike := VehicleSpawner.spawn(self, model, pos, 0.0) as BikeVehicle
	_check(bike != null, "%s spawns as BikeVehicle" % model)
	if bike == null:
		return
	await _wait_physics(30)

	# 1. Body bounds & rider seat transform (already world-space).
	var body_box := _world_aabb(bike._visual) if is_instance_valid(bike._visual) else AABB()
	var seat_world := bike.get_rider_seat_transform()
	var seat_in_z := seat_world.origin.z >= body_box.position.z - 0.35 and seat_world.origin.z <= body_box.end.z + 0.35
	# get_rider_seat_transform() returns PlayerController feet origin; Human.sit() puts pelvis ~0.60m higher.
	var pelvis_y := seat_world.origin.y + 0.60
	var seat_in_y := pelvis_y >= body_box.position.y and pelvis_y <= body_box.end.y + 0.35

	# 2. Enter / retain / clean-road launch & braking.
	var player := PlayerController.new()
	add_child(player)
	player.set_physics_process(false)
	player.global_position = bike.global_position + Vector3.RIGHT * 1.5
	GameSession.active_pawn = player
	player.enter_vehicle(bike)
	var seated := bike.driver == player

	var cmd := PawnInput.new()
	for _t in 60:
		cmd.reset()
		cmd.throttle = 1.0
		cmd.gas = 1.0
		cmd.trigger_r = 1.0
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	var launch_speed := bike.linear_velocity.dot(bike.global_basis.z.normalized())

	# Matched forward turn, then both brakes through the low-speed stop.
	bike.linear_velocity = bike.global_basis.z.normalized() * 18.0
	bike.angular_velocity = Vector3.ZERO
	var peak_lean_deg := 0.0
	var peak_yaw_deg_s := 0.0
	for _t in 45:
		cmd.reset()
		cmd.steer = 0.6
		cmd.throttle = 0.2
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		peak_lean_deg = maxf(peak_lean_deg, absf(rad_to_deg(bike.rotation.z)))
		peak_yaw_deg_s = maxf(peak_yaw_deg_s, absf(rad_to_deg(bike.angular_velocity.y)))

	var pre_brake_spd := bike.linear_velocity.length()
	var braking_start := bike.global_position
	var peak_pitch_deg := 0.0
	var front_brake := 0.0
	var rear_brake := 0.0
	var first_slow_tick := -1
	var stop_distance := -1.0
	var min_held_speed := INF
	var peak_stop_roll_deg := 0.0
	var fallen := false
	var retained := true
	for tick in 120:
		cmd.reset()
		cmd.throttle = -1.0
		cmd.brake = 1.0
		cmd.trigger_l = 1.0
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		for wheel: VehicleWheel3D in bike._wheels:
			if wheel.use_as_steering:
				front_brake = maxf(front_brake, wheel.brake)
			else:
				rear_brake = maxf(rear_brake, wheel.brake)
		await get_tree().physics_frame
		var fwd := bike.linear_velocity.dot(bike.global_basis.z.normalized())
		if first_slow_tick < 0 and fwd <= 0.75:
			first_slow_tick = tick + 1
			stop_distance = braking_start.distance_to(bike.global_position)
		if first_slow_tick >= 0:
			min_held_speed = minf(min_held_speed, fwd)
			peak_stop_roll_deg = maxf(peak_stop_roll_deg, rad_to_deg(acos(clampf(bike.global_basis.y.y, -1.0, 1.0))))
		peak_pitch_deg = maxf(peak_pitch_deg, absf(rad_to_deg(bike.body_pitch)))
		fallen = fallen or bike._fallen
		retained = retained and bike.driver == player and player.is_in_vehicle
	var post_brake_spd := bike.linear_velocity.length()
	var decel := pre_brake_spd - post_brake_spd
	_check(front_brake > rear_brake and rear_brake > 0.0 and retained,
		"%s full L2 activates both axles and retains Kit through the turn-to-stop probe" % model)

	# 4. Safe exit.
	player.exit_current_vehicle()
	var exited := bike.driver == null and not player.is_in_vehicle

	print("[VEH013] model=%s body_min_y=%.4f body_h=%.3f seat_world=%s seat_ok=%s/%s pre_brk=%.2f post_brk=%.2f decel=%.2f pitch_deg=%.2f lean_deg=%.2f yaw_deg_s=%.1f seated=%s exited=%s" % [
		model, body_box.position.y, body_box.size.y, str(seat_world.origin),
		seat_in_z, seat_in_y, pre_brake_spd, post_brake_spd, decel, peak_pitch_deg,
		peak_lean_deg, peak_yaw_deg_s, seated, exited
	])
	print("[VEH014-HANDLING] model=%s launch_signed=%.2f m/s brake_entry=%.2f m/s first_slow_tick=%d distance=%.2fm min_held_signed=%.2f m/s slow_roll=%.2fdeg fallen=%s front_brake=%.2f rear_brake=%.2f" % [
		model, launch_speed, pre_brake_spd, first_slow_tick, stop_distance, min_held_speed, peak_stop_roll_deg,
		fallen, front_brake, rear_brake,
	])
	_check(seated and exited, "%s rider entry and safe exit succeed" % model)
	if NeedArt.skip_part("bike_fleet_diag_audit", "half a check, the seat inside the body of " + model, str(VehicleVisuals.load_vehicle_entry(model)["body_glb"])):
		seat_in_z = true
		seat_in_y = true
	_check(seat_in_z and seat_in_y and decel > 0.5, "%s seat inside bounds and brakes decelerate (decel %.2f)" % [model, decel])

	player.queue_free()
	bike.queue_free()
	await _wait_physics(2)
