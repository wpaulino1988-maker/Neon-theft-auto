extends Node3D
## Headless police pursuit checks: far (LOD 1) cruisers glide over the terrain without
## errors, every squad role slows down next to a stopped player, a stopped player car
## ahead does not send a cruiser into the ram / reverse loop, and chase callouts from all
## units share one minimum gap, and at a junction ahead the blocker takes the far exit and
## the flanker the cross street. Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")

const NeedArt := preload("res://tests/need_art.gd")
const EXPECTED_CHECKS := 47

var _failures := 0
var _checks := 0
var _left_out := 0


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
	var prev_police: Node = GameSession.get_module("police")
	GameSession.started = true
	GameSession.paused = false
	GameSession.player = null # no on-foot player: the pawn is a car

	_audit_far_step()
	_audit_near_speed()
	_audit_pursuit_limits()
	await _audit_stopped_player_car()
	_audit_callout_gap()
	await _audit_steer_away()
	_audit_roadgraph_intercepts()

	_check(_checks + _left_out == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks + _left_out, EXPECTED_CHECKS])
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	GameSession.active_pawn = prev_pawn
	GameSession.player = prev_player
	if prev_police != null:
		GameSession.register_module("police", prev_police)
	else:
		GameSession.modules.erase("police")
	print("PASS police_pursuit_audit: %d checks" % _checks if _failures == 0 else "FAIL police_pursuit_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _make_cruiser(pos: Vector3, face: Vector3) -> PoliceCruiserAgent:
	var c := PoliceCruiserAgent.new()
	add_child(c)
	c.reset_for_pursuit(pos, 26.0, null, face)
	return c


## LOD 1: no collision, the cruiser glides toward the player and sits on the terrain.
func _audit_far_step() -> void:
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(300.0, 0.0, 0.0)
	GameSession.active_pawn = pawn
	var c := _make_cruiser(Vector3(0.0, 30.0, 0.0), pawn.global_position)
	c.set_physics_process(false)
	c.set_ai_lod(1)
	for i in 10:
		c._step_far(0.25)
	var straight := c.global_position
	_check(straight.x > 20.0 and absf(straight.z) < 0.1, "a far cruiser should move straight toward the player")
	var height := WorldRegistry.get_terrain_height(straight.x, straight.z)
	_check(absf(straight.y - height - 0.4) < 0.05, "a straight pursuit should follow the terrain")
	# A pooled cruiser that previously parked must be able to turn on its next call.
	c._box_held = true
	c.reset_for_pursuit(Vector3(0, 30, 0), 26.0, null)
	_check(not c._box_held, "a reused cruiser releases the previous parking hold")
	c.set_ai_lod(1)
	c.rotation.y = -PI * 0.5
	var old_yaw := c.rotation.y
	var old_pos := c.global_position
	c._step_far(0.25)
	_check(absf(angle_difference(old_yaw, c.rotation.y)) <= 0.56, "far cruiser cannot snap through a U-turn")
	var travel := (c.global_position - old_pos).slide(Vector3.UP)
	_check(travel.length() > 0.01 and travel.normalized().dot(c.global_basis.z) > 0.999, "far cruiser follows its nose")
	for i in 20:
		c._step_far(0.25)
	var p := c.global_position
	_check(p.x > 20.0, "a far cruiser should move toward the player (x %.1f)" % p.x)
	var ground: float = WorldRegistry.get_terrain_height(p.x, p.z)
	_check(absf(p.y - (ground + 0.4)) < 0.05, "a far cruiser should sit 0.4 m over the terrain (y %.2f, ground %.2f)" % [p.y, ground])
	c.queue_free()
	pawn.queue_free()


## Within 10 m of a stopped player car every role closes in slowly instead of at catch-up speed.
func _audit_near_speed() -> void:
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(0.0, 0.0, 0.0)
	GameSession.active_pawn = pawn
	var c := _make_cruiser(Vector3(0.0, 0.0, -8.0), pawn.global_position)
	c.set_physics_process(false)
	for role: int in [PoliceCruiserAgent.TacticalRole.CHASER, PoliceCruiserAgent.TacticalRole.FLANKER, PoliceCruiserAgent.TacticalRole.BLOCKER]:
		c.set_tactical_order(role, Vector3(0.0, 0.0, 80.0))
		var spd: float = c._base_desired_speed(pawn, 8.0, false, Vector3.ZERO)
		_check(spd < 6.0, "role %d 8 m from a stopped player car should slow down (wants %.1f m/s)" % [role, spd])
	c.set_tactical_order(PoliceCruiserAgent.TacticalRole.FLANKER, Vector3(0.0, 0.0, 80.0))
	var far_spd: float = c._base_desired_speed(pawn, 40.0, false, Vector3.ZERO)
	_check(far_spd >= 26.0, "a flanker 40 m away should still drive at pursuit speed (wants %.1f m/s)" % far_spd)
	c.queue_free()
	pawn.queue_free()


func _audit_pursuit_limits() -> void:
	var c := _make_cruiser(Vector3.ZERO, Vector3.FORWARD)
	c.set_physics_process(false)
	_check(is_equal_approx(c._limited_pursuit_speed(80.0, false, 12.0), 36.0),
		"a standard cruiser cannot follow an 80 m/s close order")
	_check(is_equal_approx(c._limited_pursuit_speed(20.0, false, 12.0), 20.0),
		"a standard cruiser can still follow a car going 20 m/s")
	c.pursuit_speed = 34.0
	_check(is_equal_approx(c._limited_pursuit_speed(80.0, false, 100.0), 44.0),
		"a high-wanted cruiser has a bounded catch-up speed")
	_check(is_equal_approx(c._limited_pursuit_speed(34.0, true, 60.0), 34.0),
		"a cruiser can still approach a distant player on foot")
	_check(c._limited_pursuit_speed(34.0, true, 24.0) < 26.0,
		"cruisers brake for a player on foot before the old 11 m trigger")
	_check(is_zero_approx(c._limited_pursuit_speed(34.0, true, 7.0)),
		"a cruiser wants to stop with clearance from a player on foot")
	_check((c._ray.collision_mask & PhysicsLayers.PLAYER) != 0,
		"the cruiser can detect a player on foot with its forward ray")
	c.queue_free()


## A stopped player car straight ahead: close in and stop near it, no ram / reverse loop.
func _audit_stopped_player_car() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.STATIC
	var fs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(200.0, 1.0, 200.0)
	fs.shape = fbox
	floor_body.add_child(fs)
	add_child(floor_body)
	floor_body.global_position = Vector3(0.0, -0.5, 0.0)

	var car := RigidBody3D.new()
	car.collision_layer = PhysicsLayers.VEHICLE
	car.collision_mask = 0
	car.freeze = true
	var cs := CollisionShape3D.new()
	var cbox := BoxShape3D.new()
	cbox.size = Vector3(2.0, 1.5, 4.6)
	cs.shape = cbox
	cs.position = Vector3(0.0, 0.85, 0.0)
	car.add_child(cs)
	add_child(car)
	car.global_position = Vector3(0.0, 0.0, 9.0)
	GameSession.active_pawn = car
	await get_tree().physics_frame

	# The front ray sees the player's car 6 m ahead, but it is the target, not an obstacle.
	var probe := _make_cruiser(Vector3(0.0, 0.05, 0.0), car.global_position)
	probe.set_physics_process(false)
	await get_tree().physics_frame
	probe._update_avoidance(1.0, 9.0)
	_check(not probe._blocked, "the player's own car ahead should not count as blocking the cruiser")
	probe.queue_free()
	await get_tree().physics_frame

	var c := _make_cruiser(Vector3(0.0, 0.05, 0.0), car.global_position)
	var max_reverse := 0.0
	for i in 240: # 4 s of physics
		await get_tree().physics_frame
		max_reverse = maxf(max_reverse, c._reverse_timer)
	var d := Vector2(c.global_position.x - car.global_position.x, c.global_position.z - car.global_position.z).length()
	_check(max_reverse <= 0.0, "a stopped player car ahead should not make the cruiser reverse (reverse %.2f s)" % max_reverse)
	_check(d <= 6.5, "the cruiser should close in on the stopped player car (%.1f m)" % d)
	_check(absf(c._speed) < 2.0, "the cruiser should stop next to the stopped player car (%.1f m/s)" % c._speed)
	c.queue_free()
	await get_tree().physics_frame
	var turning := _make_cruiser(Vector3(0, 0.05, -10), Vector3(0, 0, -20))
	var last_yaw := turning.rotation.y
	var peak_turn := 0.0
	for i in 420:
		await get_tree().physics_frame
		peak_turn = maxf(peak_turn, absf(angle_difference(last_yaw, turning.rotation.y)))
		last_yaw = turning.rotation.y
	_check(peak_turn <= 2.11 / Engine.physics_ticks_per_second, "near pursuit limits yaw per tick (peak %.4f)" % peak_turn)
	_check(turning.global_position.distance_to(car.global_position) < 6.5 and absf(turning._speed) < 2.0,
		"a reversing approach must settle beside the stopped car without circling (position %s, speed %.2f)" % [turning.global_position, turning._speed])
	turning.queue_free()
	car.queue_free()
	await get_tree().physics_frame
	await _audit_theft()
	floor_body.queue_free()
	await get_tree().physics_frame


func _audit_theft() -> void:
	var player := PlayerController.new()
	add_child(player)
	player.set_physics_process(false)
	var cruiser := _make_cruiser(Vector3(10, 0.15, 0), Vector3(40, 0, 30))
	var heading := cruiser.global_basis.z
	player.global_position = cruiser.global_position + cruiser.global_basis.x * 2.0
	GameSession.active_pawn = player
	player.enter_vehicle(cruiser)
	var stolen := GameSession.active_pawn as CarVehicle
	_check(stolen != null and stolen.driver == player and stolen.model_id == "police_crown_vic", "theft transfers the Crown Vic to the driver")
	if stolen != null:
		_check((-stolen.global_basis.z).dot(heading) > 0.999, "theft preserves world heading")
		var cmd := PawnInput.new()
		var alignment := 1.0
		var straight_chassis := 1.0
		var body := stolen.get_node_or_null("BodyVisual") as Node3D
		var with_body := not NeedArt.skip_part("police_pursuit_audit", "3 checks of the stolen car's body model",
			str(VehicleVisuals.load_vehicle_entry("police_crown_vic")["body_glb"]))
		if not with_body:
			_left_out = 3
		var start := stolen.global_position
		for tick in 180:
			cmd.reset()
			cmd.throttle = 0.65 if tick >= 30 else 0.0
			stolen.apply_pawn_input(cmd, 1.0 / 60.0)
			await get_tree().physics_frame
			if body != null and stolen.linear_velocity.length() > 3.0:
				straight_chassis = minf(straight_chassis, body.global_basis.z.normalized().dot(-stolen.global_basis.z))
				alignment = minf(alignment, body.global_basis.z.normalized().dot(stolen.linear_velocity.normalized()))
		_check((stolen.global_position - start).dot(heading) > 5.0, "stolen car drives straight ahead")
		if with_body:
			_check(body != null and alignment > 0.95 and straight_chassis > 0.99,
				"stolen body follows travel and chassis on straight (minimum dots %.3f, %.3f)" % [alignment, straight_chassis])
		var bend_heading := -stolen.global_basis.z
		var bend_alignment := 1.0
		var chassis_alignment := 1.0
		for tick in 75:
			cmd.reset()
			cmd.steer = 0.35
			cmd.throttle = 0.25
			stolen.apply_pawn_input(cmd, 1.0 / 60.0)
			await get_tree().physics_frame
			if body != null:
				bend_alignment = minf(bend_alignment, body.global_basis.z.normalized().dot(stolen.linear_velocity.normalized()))
				chassis_alignment = minf(chassis_alignment, body.global_basis.z.normalized().dot(-stolen.global_basis.z))
		_check(bend_heading.dot(-stolen.global_basis.z) < 0.99, "stolen cruiser actually turns on the bend")
		if with_body:
			_check(body != null and bend_alignment > 0.90 and chassis_alignment > 0.99,
				"stolen body follows travel and chassis on bend (minimum dots %.3f, %.3f)" % [bend_alignment, chassis_alignment])

		# Hard turn + braking parity against a freshly spawned control police_crown_vic.
		var stolen_yaw_peak := 0.0
		var stolen_hard_body := 1.0
		for tick in 60:
			cmd.reset()
			cmd.steer = 0.85
			cmd.throttle = 0.35 if tick < 35 else 0.0
			cmd.brake = 1.0 if tick >= 35 else 0.0
			stolen.apply_pawn_input(cmd, 1.0 / 60.0)
			await get_tree().physics_frame
			stolen_yaw_peak = maxf(stolen_yaw_peak, absf(stolen.angular_velocity.y))
			if body != null:
				stolen_hard_body = minf(stolen_hard_body, body.global_basis.z.normalized().dot(-stolen.global_basis.z))
		if with_body:
			_check(body != null and stolen_hard_body > 0.99,
				"stolen body tracks chassis through hard turn and braking (min dot %.3f)" % stolen_hard_body)

		var stolen_end_speed := stolen.linear_velocity.length()
		player.exit_current_vehicle()
		stolen.queue_free()
		await get_tree().physics_frame

		# Spawned control cruiser runs the same straight -> bend -> hard turn + brake profile.
		var control := VehicleSpawner.spawn(self, "police_crown_vic", Vector3(10, 0.15, 0), atan2(heading.x, heading.z) + PI) as CarVehicle
		_check(control != null and control.model_id == "police_crown_vic", "spawned control Crown Vic created")
		if control != null:
			player.global_position = control.global_position + Vector3.RIGHT * 2.0
			player.enter_vehicle(control)
			await get_tree().physics_frame
			var ctrl_yaw_peak := 0.0
			for tick in 180:
				cmd.reset()
				cmd.throttle = 0.65 if tick >= 30 else 0.0
				control.apply_pawn_input(cmd, 1.0 / 60.0)
				await get_tree().physics_frame
			for tick in 75:
				cmd.reset()
				cmd.steer = 0.35
				cmd.throttle = 0.25
				control.apply_pawn_input(cmd, 1.0 / 60.0)
				await get_tree().physics_frame
			for tick in 60:
				cmd.reset()
				cmd.steer = 0.85
				cmd.throttle = 0.35 if tick < 35 else 0.0
				cmd.brake = 1.0 if tick >= 35 else 0.0
				control.apply_pawn_input(cmd, 1.0 / 60.0)
				await get_tree().physics_frame
				ctrl_yaw_peak = maxf(ctrl_yaw_peak, absf(control.angular_velocity.y))
			_check(absf(stolen_yaw_peak - ctrl_yaw_peak) < 0.75,
				"stolen vs spawned peak yaw rate matches within tolerance (stolen %.2f, ctrl %.2f rad/s)" % [stolen_yaw_peak, ctrl_yaw_peak])
			_check(absf(stolen_end_speed - control.linear_velocity.length()) < 4.0,
				"stolen vs spawned post-brake speed matches within tolerance (stolen %.1f, ctrl %.1f m/s)" % [stolen_end_speed, control.linear_velocity.length()])
			player.exit_current_vehicle()
			control.queue_free()
			await get_tree().physics_frame

	# Drifted non-unit cruiser basis must be orthonormalized on convert_agent_to_car.
	var drifted := _make_cruiser(Vector3(30, 0.15, 0), Vector3(60, 0, 10))
	drifted.global_basis = Basis(
		Vector3(0.088083, 0.000539, 0.996052),
		Vector3(-0.014246, 0.999898, 0.000719),
		Vector3(-0.99595, -0.014253, 0.088082)
	)
	player.global_position = drifted.global_position + Vector3.RIGHT * 2.0
	GameSession.active_pawn = player
	player.enter_vehicle(drifted)
	var clean_stolen := GameSession.active_pawn as CarVehicle
	var b := clean_stolen.global_basis if clean_stolen != null else Basis.IDENTITY
	var unit_ok := (clean_stolen != null
		and is_equal_approx(b.x.length(), 1.0)
		and is_equal_approx(b.y.length(), 1.0)
		and is_equal_approx(b.z.length(), 1.0)
		and absf(b.x.dot(b.z)) < 0.001)
	_check(unit_ok, "convert_agent_to_car orthonormalizes drifted cruiser basis (lens %.5f, %.5f, %.5f)" % [b.x.length(), b.y.length(), b.z.length()])
	if clean_stolen != null:
		player.exit_current_vehicle()
		clean_stolen.queue_free()
	await get_tree().physics_frame

	# Pooled cruiser must immediately signal pool return when stolen (no lingering solid hull).
	var pooled := _make_cruiser(Vector3(50, 0.15, 0), Vector3(80, 0, 0))
	pooled._pooled = true
	var returned := [false]
	pooled.pool_return_requested.connect(func(_agent: Node) -> void: returned[0] = true)
	player.global_position = pooled.global_position + Vector3.RIGHT * 2.0
	GameSession.active_pawn = player
	player.enter_vehicle(pooled)
	_check(returned[0] == true, "pooled cruiser emits pool_return_requested immediately on theft")
	var pooled_stolen := GameSession.active_pawn as CarVehicle
	if pooled_stolen != null:
		player.exit_current_vehicle()
		pooled_stolen.queue_free()
	pooled.queue_free()

	GameSession.active_pawn = null
	GameSession.player = null
	player.queue_free()
	await get_tree().physics_frame


## One gap for all units: no callout within CALLOUT_MIN_GAP_SEC of the last; busted always fires.
func _audit_callout_gap() -> void:
	var police: Node = PoliceModuleScript.new()
	add_child(police)
	police.enabled = true
	GameSession.active_pawn = null
	var heard: Array[String] = []
	var on_callout := func(kind: String, _ctx: Dictionary) -> void: heard.append(kind)
	police.pursuit_callout.connect(on_callout)
	var step := func(seconds: float) -> void:
		var t := 0.0
		while t < seconds - 0.0001:
			police._process(0.1)
			t += 0.1
	police._emit_callout("chase_started", {}, 6.0)
	_check(heard.size() == 1, "the first callout should play (heard %s)" % str(heard))
	step.call(5.0)
	police._emit_callout("close_taunt", {}, 6.0)
	_check(heard.size() == 1, "a second callout 5 s later should be dropped (heard %s)" % str(heard))
	step.call(3.0)
	police._emit_callout("flanker_cutoff", {}, 6.0)
	_check(heard.size() == 1, "8 s later is still inside the shared gap, even for a 6 s event (heard %s)" % str(heard))
	step.call(4.1) # 12.1 s: a hair over, so float drift in the 0.1 s steps cannot matter
	police._emit_callout("close_taunt", {}, 6.0)
	_check(heard.size() == 2 and heard[1] == "close_taunt", "after %.0f s the next callout should play (heard %s)" % [police.CALLOUT_MIN_GAP_SEC, str(heard)])
	police._emit_callout("player_busted", {"fine": 150}, 0.0)
	_check(heard.size() == 3 and heard[2] == "player_busted", "player_busted should always play (heard %s)" % str(heard))
	police.pursuit_callout.disconnect(on_callout)
	police.queue_free()


## A wall on the cruiser's left must turn it right (away), and the reverse must swing the
## nose away from the wall too. Forward is local +Z, so turning right means a larger yaw.
func _audit_steer_away() -> void:
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(500.0, 0.0, 500.0)
	GameSession.active_pawn = pawn
	var c := _make_cruiser(Vector3(200.0, 0.05, 0.0), Vector3(200.0, 0.05, 50.0))
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.STATIC
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 4.0, 4.0)
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	# Local -X is the left side; with yaw 0 that is world -X.
	wall.global_position = c.global_transform * Vector3(-3.5, 1.0, 8.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	c._avoid_accum = 999.0
	c._update_avoidance(0.1, 200.0)
	var side := c.global_transform.basis.x
	var turned := Basis(Vector3.UP, c._avoid_steer * 0.92) * c.global_transform.basis.z
	_check(c._avoid_steer != 0.0 and turned.dot(side) > 0.0,
		"a wall on the left should steer the cruiser right, away from it (steer %.2f)" % c._avoid_steer)
	_check(signf(c._pick_reverse_steer()) == signf(c._avoid_steer), "reversing should swing the nose away from the wall too (avoid %.2f, reverse %.2f)" % [c._avoid_steer, c._pick_reverse_steer()])
	c.set_physics_process(false)
	wall.global_position = c.global_transform * Vector3(0, 1, 8)
	await get_tree().physics_frame
	c._strobe_t = 0.5
	c._update_avoidance(1.0, 200.0)
	var initial_side := c._avoid_steer
	c._strobe_t = 1.5
	c._update_avoidance(1.0, 200.0)
	_check(c._blocked and initial_side * c._avoid_steer > 0.0, "a centred wall keeps the same escape side across light flashes")
	wall.queue_free()
	c.queue_free()
	pawn.queue_free()


## A crossroads 60 m ahead: the blocker seals the exit straight on, the flanker takes a cross street.
func _audit_roadgraph_intercepts() -> void:
	var prev_graph: RefCounted = WorldRegistry.road_graph
	var rg := RoadGraph.new()
	var ew := PackedVector3Array()
	var ns := PackedVector3Array()
	for i: int in range(-10, 11):
		ew.append(Vector3(float(i) * 20.0, 0.0, 0.0))
		ns.append(Vector3(0.0, 0.0, float(i) * 20.0))
	var descs: Array[Dictionary] = [
		{"road_id": &"ew", "points": ew, "road_width": 10.0},
		{"road_id": &"ns", "points": ns, "road_width": 10.0},
	]
	rg.build_from_road_descriptors(descs)
	WorldRegistry.road_graph = rg
	var police: Node = PoliceModuleScript.new()
	add_child(police)
	var plan: Dictionary = police._plan_roadgraph_intercepts(Vector3(-60.0, 0.0, 0.0), Vector3.RIGHT)
	var blocker: Vector3 = plan.get("blocker", Vector3.ZERO) as Vector3
	var flanker: Vector3 = plan.get("flanker", Vector3.ZERO) as Vector3
	_check(blocker.x > 20.0 and absf(blocker.z) < 3.0, "the blocker should seal the exit straight past the junction (got %s)" % str(blocker))
	_check(absf(flanker.x) < 3.0 and absf(flanker.z) > 20.0, "the flanker should take the cross street (got %s)" % str(flanker))
	var back: Dictionary = police._plan_roadgraph_intercepts(Vector3(60.0, 0.0, 0.0), Vector3.LEFT)
	var back_block: Vector3 = back.get("blocker", Vector3.ZERO) as Vector3
	_check(back_block.x < -20.0 and absf(back_block.z) < 3.0, "driving the other way the blocker should sit past the junction on the west side (got %s)" % str(back_block))
	police.queue_free()
	WorldRegistry.road_graph = prev_graph
