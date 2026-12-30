extends Node3D
## Verification audit for VEH-007 (PedalBicycle):
## - Wheel identity, grounding, and WorldRegistry registration
## - Mount / PlayerController open-seat attachment + live SkeletonModifier3D IK
## - Forward pedaling motion, crank rotation, handlebar steering, and turn stability
## - Braking to a stop without tipping over + stopped foot-down blend
## - Clean dismount + modifier detachment (no stale overrides)

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _wait(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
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
	await _wait(2)

	var bike := PedalBicycle.new()
	bike.position = Vector3(0.0, 0.25, 0.0)
	add_child(bike)
	await _wait(40)

	_check(bike._wheels.size() == 2, "bicycle has 2 wheels")
	_check(bike._wheels[0].use_as_steering and not bike._wheels[1].use_as_steering, "front wheel steers only")
	_check(not bike._wheels[0].use_as_traction and bike._wheels[1].use_as_traction, "rear wheel drives only")
	_check(bike._wheels[0].is_in_contact() and bike._wheels[1].is_in_contact(), "both wheels grounded at rest")
	_check(bike.global_basis.y.y > 0.98 and not bike._fallen, "bicycle stands upright at rest")
	_check(bike in WorldRegistry.active_vehicles, "bicycle registered in WorldRegistry.active_vehicles")
	_check(VehicleHaptics.engine_mix(VehicleHaptics.kind_of(bike), "", 6.0, 0.0) == Vector2.ZERO, "bicycle has zero continuous rumble")

	# Mount with a real PlayerController (and check live SkeletonModifier3D IK attachment).
	var player := PlayerController.new()
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector3(1.5, 0.0, 0.0)
	GameSession.active_pawn = player
	player.enter_vehicle(bike)
	_check(bike.driver == player and player.is_in_vehicle, "player mounts bicycle")
	var rig := player.get_human_rig()
	var sk := rig.get_meta("skel") as Skeleton3D if (rig != null and rig.has_meta("skel")) else null
	if sk != null and sk.find_bone("thigh_l") >= 0:
		_check(bike._rider_modifier != null and bike._rider_modifier.get_parent() == sk and bike._rider_modifier.active,
			"live SkeletonModifier3D IK attached to rider skeleton")

	var cmd := PawnInput.new()
	# Stopped foot-down blend should be near 1.0 at rest.
	for _t in 15:
		cmd.reset()
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	_check(bike._foot_down_blend > 0.7, "stopped rider blends foot down (%.2f)" % bike._foot_down_blend)

	# Pedal forward for 2.5 s.
	var crank0 := bike.crank_angle
	var crank_moved := false
	for _t in 150:
		cmd.reset()
		cmd.gas = 1.0
		cmd.trigger_r = 1.0
		cmd.throttle = 1.0
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		if absf(bike.crank_angle - crank0) > 0.2:
			crank_moved = true
	var cruise_spd := bike.linear_velocity.dot(bike.global_basis.z)
	_check(cruise_spd > 4.0 and cruise_spd <= PedalBicycle.MAX_PEDAL_MPS + 1.0, "pedaling reaches bicycle cruise speed (%.2f m/s)" % cruise_spd)
	_check(crank_moved, "crank rotates while pedaling")
	_check(bike._foot_down_blend < 0.15, "foot lifts onto pedal while riding (%.2f)" % bike._foot_down_blend)

	# Steer through a turn and check handlebar rotation + stability.
	var yaw0 := bike.global_rotation.y
	var max_bar_angle := 0.0
	var min_up := 1.0
	for _t in 60:
		cmd.reset()
		cmd.gas = 0.8
		cmd.trigger_r = 0.8
		cmd.throttle = 0.8
		cmd.steer = 1.0
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		max_bar_angle = maxf(max_bar_angle, absf(bike.handlebar_pivot.rotation.y))
		min_up = minf(min_up, bike.global_basis.y.y)
	var turned := absf(wrapf(bike.global_rotation.y - yaw0, -PI, PI))
	_check(max_bar_angle > 0.1 and turned > 0.25 and min_up > 0.80 and not bike._fallen,
		"steering turns handlebars (%.2f rad) and bike (%.2f rad) upright (min_up %.3f)" % [max_bar_angle, turned, min_up])

	# Brake to a full stop without tipping over.
	for _t in 120:
		cmd.reset()
		cmd.brake = 1.0
		cmd.trigger_l = 1.0
		cmd.throttle = -1.0
		bike.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	var stop_spd := bike.linear_velocity.length()
	_check(stop_spd < 0.4 and bike.global_basis.y.y > 0.95 and not bike._fallen,
		"brakes stop bicycle upright (spd=%.2f, up_y=%.3f, fallen=%s)" % [stop_spd, bike.global_basis.y.y, str(bike._fallen)])

	# Dismount cleanly.
	player.exit_current_vehicle()
	_check(bike.driver == null and not player.is_in_vehicle and bike._rider_modifier == null,
		"dismount detaches player and SkeletonModifier3D cleanly")

	# A garage has no parts for it: rims, paint and engine stages took the money and changed nothing,
	# and saved as personal ride it came back as a sports car.
	player.global_position = bike.global_position + Vector3.RIGHT * 2.0
	var garage := GarageModule.new()
	_check(garage._find_tunable_vehicle(player) == null, "a garage offers to tune the bicycle")
	garage.free()

	player.queue_free()
	bike.queue_free()
	ground.queue_free()
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	GameSession.active_pawn = prev_pawn

	print("PASS pedal_bicycle_audit: %d checks" % _checks if _failures == 0 else "FAIL pedal_bicycle_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
