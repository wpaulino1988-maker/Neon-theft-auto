extends Node3D
## Headless police pursuit checks: far (LOD 1) cruisers glide over the terrain without
## errors, every squad role slows down next to a stopped player, a stopped player car
## ahead does not send a cruiser into the ram / reverse loop, and chase callouts from all
## units share one minimum gap, and at a junction ahead the blocker takes the far exit and
## the flanker the cross street. Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")

const EXPECTED_CHECKS := 20

var _failures := 0
var _checks := 0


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
	await _audit_stopped_player_car()
	_audit_callout_gap()
	await _audit_steer_away()
	_audit_roadgraph_intercepts()

	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	GameSession.active_pawn = prev_pawn
	GameSession.player = prev_player
	if prev_police != null:
		GameSession.register_module("police", prev_police)
	else:
		GameSession.modules.erase("police")
	print("PASS police_pursuit_audit: %d checks" % _checks if _failures == 0 else "FAIL police_pursuit_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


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
	car.queue_free()
	floor_body.queue_free()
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
