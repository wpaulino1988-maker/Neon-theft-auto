extends Node3D
## Task 3.4: people set off, come to rest and turn round without a foot sliding over the ground.
## A walker on a flat floor, moved tick by tick; the foot that carries him is watched.

const DT := 1.0 / 60.0
const SLIDE_M := 0.04 # a step at an even walk; a little more while the weight shifts
var _bad := 0
var _checks := 0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_bad += 1
	print("PASS " if ok else "FAIL ", what)


func _ready() -> void:
	GameSession.active_pawn = null
	seed(11)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.STATIC
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	add_child(floor_body)
	floor_body.global_position = Vector3(3000, 50, 3000) # far from every road
	for kind: String in _bodies():
		await _walk(kind)
	for move: String in ["step_go_l", "step_go_r", "step_stop_l", "step_stop_r", "step_turn60_l", "step_turn60_r", "step_turn120_l", "step_turn120_r", "step_turn180_l", "step_turn180_r"]:
		_check(BodyMotion.has_clip(StringName(move)), "the move %s is there" % move)
	print("PASS ped_steps_audit: %d checks" % _checks if _bad == 0 else "FAIL ped_steps_audit: %d of %d" % [_bad, _checks])
	AuditRun.finish(get_tree(), 1 if _bad else 0)


func _bodies() -> Array[String]:
	var out: Array[String] = [""]
	for k in 2:
		out.append(Human.CIVILIAN_KINDS[k * 7 % Human.CIVILIAN_KINDS.size()])
	return out


func _walk(kind: String) -> void:
	var a := PedestrianAgent.new()
	a.is_civilian = true
	add_child(a)
	a.rng.seed = 5
	a.set_physics_process(false)
	if kind != "":
		a.use_model(kind)
	a.global_position = Vector3(3000, 50.02, 3000)
	a._formal_walk = false
	var sk := a._visual.get_meta("skel") as Skeleton3D
	var balls := [Human._find_bone_like(sk, "ball_l"), Human._find_bone_like(sk, "ball_r")]
	if balls[0] < 0:
		balls = [BodyMotion._bone(sk, "foot_l"), BodyMotion._bone(sk, "foot_r")]
	await get_tree().physics_frame
	for i in 60:
		PedMotion.step_near(a, Vector3.ZERO, 0.0, DT)
		await get_tree().physics_frame
	var at := 0.0
	var worst := {}
	var part := ""
	PedSteps.enabled = OS.get_environment("STEPS_OLD") == ""
	var down: Array = [Vector3.INF, Vector3.INF]
	var ground := 1000.0
	var slid := 0.0
	# walk 4 s, stand 2 s, walk back 4 s, stand, walk to the side, stand
	var plan := [[Vector3(0, 0, 1), 3.5], [Vector3.ZERO, 2.0], [Vector3(0.1, 0, -1), 3.5], [Vector3.ZERO, 2.0], [Vector3(1, 0, 0.0), 3.2], [Vector3.ZERO, 2.0], [Vector3(1, 0, 1.6), 3.3], [Vector3.ZERO, 2.0]]
	var before := a.steps.played
	for leg: Array in plan:
		var t := 0.0
		while t < float(leg[1]):
			t += DT
			PedMotion.step_near(a, leg[0], 1.8 if (leg[0] as Vector3).length() > 0.1 else 0.0, DT)
			await get_tree().physics_frame
			var where := "stand" if (leg[0] as Vector3).length() < 0.1 else "walk"
			part = where if t > 1.6 else ("stop" if where == "stand" else "go")
			var p: Array[Vector3] = []
			for b: int in balls:
				p.append(a._visual.global_transform * (BodyMotion._to_node(sk, a._visual) * sk.get_bone_global_pose(b).origin))
			for f in 2: # each foot, from the moment it bears down to the moment it lifts
				ground = minf(ground, p[f].y)
				if p[f].y > ground + 0.012:
					down[f] = Vector3.INF
				elif not (down[f] as Vector3).is_finite():
					down[f] = p[f]
				else:
					slid = Vector2(p[f].x - down[f].x, p[f].z - down[f].z).length()
					if slid > float((worst.get(part, [0.0]) as Array)[0]):
						worst[part] = [snappedf(slid, 0.001), snappedf(at, 0.01), a.steps.clip]
			at += DT
	var name_ := kind if kind != "" else "his own body"
	if PedSteps.enabled and a._visual.has_meta("_body_motion"):
		_check(a.steps.played - before == 8, "%s: a move for every start and stop (%d of 8)" % [name_, a.steps.played - before])
		for w: Array in [["go", 0.065, "setting off and turning"], ["walk", SLIDE_M, "walking"], ["stop", 0.065, "coming to rest"], ["stand", SLIDE_M, "standing"]]:
			var most := float((worst.get(w[0], [0.0]) as Array)[0])
			_check(most <= float(w[1]), "%s: %s, a foot on the ground slides %.1f cm at most" % [name_, w[2], most * 100.0])
	print("BODY ", kind if kind != "" else "own", " leg %.2f moves %d " % [BodyMotion.leg_length(a._visual), a.steps.played - before], worst)
	a.queue_free()
	await get_tree().process_frame
