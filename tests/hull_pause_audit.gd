extends Node3D
## Read velocity after the boat's own callback, before the next Jolt integration.
var hull: WatercraftVehicle
var sampled := false
var motion := Vector3.ZERO
var spin := Vector3.ZERO
var failures := 0
var checks := 0

func _physics_process(_delta: float) -> void:
	if sampled or not is_instance_valid(hull) or GameSession.paused or not GameSession.started:
		return
	sampled = true
	motion = hull.linear_velocity
	spin = hull.angular_velocity

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("WATER004 " + label)

func _ready() -> void:
	process_physics_priority = 100
	GameSession.started = false
	GameSession.paused = false
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(500, 40, 500)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	await get_tree().physics_frame
	hull = VehicleSpawner.spawn(self, "speedboat", Vector3(50, -0.25, 50), 0.0) as WatercraftVehicle
	if hull == null:
		_check(false, "spawn speedboat")
	else:
		# A driver prevents the independent parked-bobbing freeze on release.
		hull.driver = Node3D.new()
		add_child(hull.driver)
		hull.can_sleep = false
		hull.sleeping = false
		hull.freeze = false
		hull.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		var start := hull.global_position
		for i in 30:
			await get_tree().physics_frame
		_check(hull.freeze and hull.global_position.distance_to(start) < 0.04, "pre-start hold")
		GameSession.started = true
		await get_tree().physics_frame
		_check(not hull.freeze, "pre-start release")
		hull.linear_velocity = Vector3(0.5, 0.0, 5.0)
		hull.angular_velocity = Vector3(0.0, 0.35, 0.0)
		for i in 4:
			await get_tree().physics_frame
		var lin := hull.linear_velocity
		var ang := hull.angular_velocity
		_check(lin.z > 2.0 and ang.y > 0.05, "moving and turning at pause")
		GameSession.paused = true
		for i in 3:
			await get_tree().physics_frame
		var held := hull.global_transform
		for i in 30:
			await get_tree().physics_frame
		_check(hull.freeze and hull.global_transform.is_equal_approx(held), "awake boat held still")
		_check(hull.linear_velocity.is_zero_approx() and hull.angular_velocity.is_zero_approx(), "motion suspended")
		sampled = false
		GameSession.paused = false
		await get_tree().physics_frame
		print("WATER004 velocity ",lin," -> ",motion," angular ",ang," -> ",spin)
		_check(sampled and motion.is_equal_approx(lin), "linear momentum restored")
		_check(sampled and spin.is_equal_approx(ang), "angular momentum restored")
		_check(not hull.freeze and hull.freeze_mode == RigidBody3D.FREEZE_MODE_STATIC, "original dynamic mode")
		for i in 8:
			await get_tree().physics_frame
		_check(hull.global_position.z - held.origin.z > 0.1, "real forward travel after release")
		hull.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		hull.freeze = true
		GameSession.paused = true
		for i in 8:
			await get_tree().physics_frame
		GameSession.paused = false
		await get_tree().physics_frame
		_check(hull.freeze and hull.freeze_mode == RigidBody3D.FREEZE_MODE_KINEMATIC, "external freeze preserved")
		hull.queue_free()
		await get_tree().physics_frame
	print(("PASS hull_pause_audit" if failures == 0 else "FAIL hull_pause_audit") + ": %d checks, %d failures" % [checks, failures])
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)
