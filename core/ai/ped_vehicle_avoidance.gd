extends RefCounted
## React to approaching traffic and steer around parked vehicles.


static func check_oncoming_vehicles(a: PedestrianAgent) -> void:
	var best_d2: float = PedestrianAgent.ONCOMING_RANGE_M * PedestrianAgent.ONCOMING_RANGE_M
	var chosen_dir: Vector3 = Vector3.ZERO
	var threat_pos: Vector3 = Vector3.ZERO
	var bike_threat := false
	var threat_is_player := false

	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		if absf(v.global_position.y - a.global_position.y) > 2.5:
			continue
		var to_npc: Vector3 = a.global_position - v.global_position
		to_npc.y = 0.0
		var d2: float = to_npc.length_squared()
		if d2 > best_d2 or d2 < 0.04:
			continue
		var v_vel: Vector3 = PedestrianAgent._read_vehicle_velocity(v)
		v_vel.y = 0.0
		var spd: float = v_vel.length()
		if spd <= PedestrianAgent.ONCOMING_SPEED_MPS:
			continue
		var veh_dir: Vector3 = v_vel / spd
		var to_npc_dir: Vector3 = to_npc / sqrt(d2)
		if veh_dir.dot(to_npc_dir) <= 0.65:
			continue
		# Signed perpendicular dive guaranteed AWAY from the car's centerline.
		var right_v: Vector3 = veh_dir.cross(Vector3.UP).normalized()
		# A passing car in its lane isn't a threat to someone on the sidewalk.
		var size: Variant = v.get("_size_m")
		var half_width := (size as Vector3).x * 0.5 if size is Vector3 else 1.1
		if absf(to_npc.dot(right_v)) > half_width + 0.65:
			continue
		var away_sign: float = 1.0 if to_npc.dot(right_v) >= 0.0 else -1.0
		chosen_dir = (right_v * away_sign + veh_dir * 0.15).normalized()
		threat_pos = v.global_position
		bike_threat = v is BikeVehicle
		threat_is_player = v == GameSession.active_pawn
		best_d2 = d2

	if chosen_dir != Vector3.ZERO:
		if a._dodge_timer <= 0.0:
			a._reaction = Human.Gaits.SIDESTEP if bike_threat else Human.Gaits.FLINCH
			a._reaction_left = PedestrianAgent.REACTION_SECONDS
		a._dodge_dir = chosen_dir
		a._dodge_timer = 0.9
		a._dodge_speed = 6.8 # a slow step aside (soft_dodge) may have been under way
		a.alert_flee(threat_pos)
		if threat_is_player:
			a.request_bark(&"near_miss")


static func compute_parked_vehicle_avoidance(a: PedestrianAgent, desired_dir: Vector3) -> Vector3:
	var steer_push: Vector3 = Vector3.ZERO
	var max_r_sq: float = PedestrianAgent.PARKED_AVOID_RANGE_M * PedestrianAgent.PARKED_AVOID_RANGE_M

	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		if absf(v.global_position.y - a.global_position.y) > 2.5:
			continue
		var away: Vector3 = a.global_position - v.global_position
		away.y = 0.0
		var d2: float = away.length_squared()
		if d2 > max_r_sq:
			continue
		var v_vel: Vector3 = PedestrianAgent._read_vehicle_velocity(v)
		v_vel.y = 0.0
		if v_vel.length_squared() >= PedestrianAgent.PARKED_SPEED_MAX_MPS * PedestrianAgent.PARKED_SPEED_MAX_MPS:
			continue
		var avoid_r: float = PedestrianAgent._estimate_vehicle_radius(v) + 1.25
		var dist: float = sqrt(d2)
		if dist >= avoid_r:
			continue
		var radial: Vector3 = (away / dist) if dist > 0.01 else Vector3.RIGHT
		var weight: float = clampf((avoid_r - dist) / avoid_r, 0.0, 1.0)
		var tangent_a: Vector3 = Vector3(-radial.z, 0.0, radial.x)
		var tangent_b: Vector3 = -tangent_a
		var tangent: Vector3 = tangent_a if tangent_a.dot(desired_dir) >= tangent_b.dot(desired_dir) else tangent_b
		steer_push += (radial * 1.45 + tangent * 1.25) * (0.65 + weight * 1.6)

	return steer_push
