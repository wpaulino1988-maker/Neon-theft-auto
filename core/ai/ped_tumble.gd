extends RefCounted
## Vehicle impact and tumble physics. The pedestrian owns all per-spawn state.


static func _interrupt_for_hit(a: PedestrianAgent) -> void:
	a._end_spotting()
	a._end_crossing()
	a._end_activity()
	a.stop_call()
	a.hold.drop_all_props(a)
	if a._dog != null: a._dog.visible = false
	a.steps.drop(a, false)


## Called by VehicleNpcHitSensor on bumper/swept vehicle impact.
## Returns impact tier: 0 = ignored, 1 = low bump, 2 = knockdown, 3 = lethal.
static func apply_vehicle_impact(a: PedestrianAgent,
	veh: Node3D,
	veh_vel: Vector3,
	hit_pos: Vector3,
	_vehicle_kind: int = 0,
	force_lethal: bool = false
) -> int:
	if a._state == PedestrianAgent.PedState.LETHAL_TUMBLE or a._impact_cooldown > 0.0:
		return 0
	a._impact_cooldown = PedestrianAgent.IMPACT_COOLDOWN_SEC

	var rel_vel: Vector3 = veh_vel - a.velocity
	var to_npc: Vector3 = a.global_position - hit_pos
	to_npc.y = 0.0
	var horiz_veh: Vector3 = Vector3(veh_vel.x, 0.0, veh_vel.z)
	var impact_dir: Vector3 = to_npc.normalized() if to_npc.length_squared() > 0.001 else (horiz_veh.normalized() if horiz_veh.length_squared() > 0.001 else Vector3.FORWARD)
	var closing_spd: float = maxf(0.0, rel_vel.dot(impact_dir))
	var eff_spd: float = lerpf(rel_vel.length(), closing_spd, 0.7)
	var is_ai_traffic: bool = (_vehicle_kind == VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC)
	var lethal_spd: float = 13.0 if (is_ai_traffic and not force_lethal) else (7.5 if a.is_civilian else 9.0)

	var v_dir: Vector3 = horiz_veh.normalized() if horiz_veh.length_squared() > 0.001 else impact_dir
	var right_v: Vector3 = v_dir.cross(Vector3.UP).normalized()
	var away_sign: float = 1.0 if (a.global_position - veh.global_position).dot(right_v) >= 0.0 else -1.0
	var away_kick: Vector3 = right_v * away_sign * 2.6

	if force_lethal or eff_spd >= lethal_spd:
		a.hp = 0.0
		_enter_lethal_tumble(a, veh, veh_vel * 1.15 + away_kick + Vector3(0.0, 4.5, 0.0))
		return 3

	if eff_spd >= 3.0:
		var dmg: float = clampf(eff_spd * 7.5, 35.0, 60.0)
		if is_ai_traffic:
			a.hp = maxf(5.0, a.hp - dmg)
		else:
			a.hp -= dmg
		if a.hp <= 0.0:
			_enter_lethal_tumble(a, veh, veh_vel * 1.1 + away_kick + Vector3(0.0, 4.2, 0.0))
			return 3
		_interrupt_for_hit(a)
		a._state = PedestrianAgent.PedState.KNOCKDOWN_RECOVER
		a._tumble_vel = veh_vel * 0.95 + away_kick + Vector3(0.0, 3.2, 0.0)
		a._tumble_timer = PedestrianAgent.KNOCKDOWN_RECOVER_SEC
		a._tumble_spin = Vector3(randf_range(4.5, 7.5), 0.0, randf_range(-2.5, 2.5))
		a._flee_from = veh.global_position
		AudioManager.play_sfx("hit", -5.0)
		# Like every other crime, PoliceModule decides who saw it: police in view report at
		# once, a bystander calls it in after a few seconds, and an unseen knockdown is dropped.
		if veh == GameSession.active_pawn:
			GameSession.crime_committed.emit(&"vehicular_assault", a.global_position, 1)
		return 2

	if eff_spd >= 0.8:
		a.hp = maxf(1.0, a.hp - 10.0)
		a.velocity = away_kick * 1.6
		a.alert_flee(veh.global_position)
		return 1

	return 0


static func _enter_lethal_tumble(a: PedestrianAgent, veh: Node3D, launch_vel: Vector3) -> void:
	_interrupt_for_hit(a)
	a._state = PedestrianAgent.PedState.LETHAL_TUMBLE
	a._tumble_vel = launch_vel
	a._tumble_timer = PedestrianAgent.LETHAL_TUMBLE_SEC
	a._tumble_spin = Vector3(randf_range(5.5, 9.0), 0.0, randf_range(-4.0, 4.0))
	# Keep _col enabled on TERRAIN | STATIC so launched corpses bounce off walls/curbs instead of clipping.
	a.collision_layer = 0
	a.collision_mask = PhysicsLayers.CORPSE_TUMBLE_MASK
	if a._col != null:
		a._col.set_deferred("disabled", false)
	AudioManager.play_sfx("hit", -3.0)
	if veh == GameSession.active_pawn:
		GameSession.crime_committed.emit(&"vehicular_manslaughter", a.global_position, 1 if a.is_civilian else 2)


static func _finish_lethal_tumble(a: PedestrianAgent) -> void:
	if a._pooled:
		a.reset_pooled_state()
		a.pool_return_requested.emit(a)
	else:
		a.queue_free()


static func _step_tumble(a: PedestrianAgent, delta: float, is_lethal: bool) -> void:
	a._tumble_timer -= delta
	a._tumble_vel.y -= 18.0 * delta
	a.velocity = a._tumble_vel
	a.move_and_slide()

	if a.is_on_wall():
		var wn: Vector3 = a.get_wall_normal()
		var bounced: Vector3 = a._tumble_vel.bounce(wn)
		a._tumble_vel.x = bounced.x * 0.42
		a._tumble_vel.z = bounced.z * 0.42

	if a.is_on_floor():
		if a._tumble_vel.y < -2.4:
			a._tumble_vel.y = -a._tumble_vel.y * 0.28
		else:
			a._tumble_vel.y = 0.0
		var drag: float = maxf(0.0, 1.0 - 6.5 * delta)
		a._tumble_vel.x *= drag
		a._tumble_vel.z *= drag
		if a._visual != null:
			a._visual.rotation.x = lerp_angle(a._visual.rotation.x, PI * 0.5, minf(1.0, 12.0 * delta))
			a._visual.rotation.z = lerp_angle(a._visual.rotation.z, 0.0, minf(1.0, 10.0 * delta))
			a._visual.position.y = lerpf(a._visual.position.y, 0.25, minf(1.0, 12.0 * delta))
	elif a._visual != null:
		a._visual.rotation.x = move_toward(a._visual.rotation.x, PI * 0.5, 5.5 * delta)
		a._visual.rotation.z = lerp_angle(a._visual.rotation.z, clampf(a._tumble_spin.z * 0.08, -0.35, 0.35), minf(1.0, 6.0 * delta))
		a._visual.position.y = lerpf(a._visual.position.y, 0.25, minf(1.0, 8.0 * delta))

	if a._tumble_timer <= 0.0:
		if is_lethal:
			_finish_lethal_tumble(a)
		else:
			a._state = PedestrianAgent.PedState.FLEE
			a._flee_timer = 8.0
			a._tumble_vel = Vector3.ZERO
			a._forget_kerb()
			if a._back_to_kerb(): # knocked onto the road
				a._state = PedestrianAgent.PedState.PATROL
				a._flee_timer = 0.0
			if a._visual != null:
				a._visual.rotation = Vector3.ZERO
				a._visual.position = Vector3.ZERO
