extends Node3D
## Live Drive 164-166. Isolate the level apron, runway departure and the
## final turn back from the sand. Recorded positions, inferred controls.
const NeedArt := preload("res://tests/need_art.gd")
const SPITFIRE := "res://assets/vehicles/aircraft/supermarine_spitfire/body.glb"
var failures := 0
var checks := 0
const DT := 1.0 / 60.0

func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("AIR002 " + msg)

func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var apron := StaticBody3D.new()
	apron.collision_layer = PhysicsLayers.STATIC
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200,1,200)
	col.shape = box
	apron.add_child(col)
	apron.position.y = 199.5
	add_child(apron)
	await _taxi("apron", Vector3(0,200.05,0), 0.0, 0.0, 190)
	var world := AuditRun.acquire_world(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(world.is_inside_tree(), "live runway loaded")
	await _taxi("departure", Vector3(-675.178,2.13,508), -0.075, 0.0, 225)
	await _taxi("return", Vector3(-646.1276,2.05,531.9056), atan2(1.0,-0.43), 22.0, 52)
	await _taxi("runway reverse", Vector3(-646.0,2.05,484.0), 0.0, 10.0, 60)
	await _taxi("taxi north", Vector3(-646.0,2.05,434.0), 0.0, 10.0, 60)
	await _taxi("taxi south", Vector3(-646.0,2.05,462.0), PI, 10.0, 60)
	await _eastbound_spitfire()
	await _spitfire_runway_landing()
	if failures == 0:
		print("PASS spitfire_taxi_audit: %d checks" % checks)
	else:
		print("FAIL spitfire_taxi_audit: %d of %d" % [failures,checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)

func _taxi(label: String, start: Vector3, heading: float, initial: float, ticks: int) -> void:
	var plane := VehicleSpawner.spawn(self,"supermarine_spitfire",start,heading) as PlaneVehicle
	_check(plane != null and plane.model_id == "supermarine_spitfire", label + " real Spitfire")
	if plane == null:
		return
	for tick in 8:
		await get_tree().physics_frame
	_check(plane.is_on_floor() and absf(plane.position.y - start.y) < 0.1, label + " on gear")
	var pilot := Node3D.new()
	add_child(pilot)
	plane.velocity = plane.global_basis.z * initial
	plane.enter_seat(pilot)
	GameSession.set_active_pawn(plane)
	var cmd := PawnInput.new()
	var original := plane.hp
	var contact := 0
	var best := 0.0
	var before := plane.global_position
	for tick in ticks:
		cmd.trigger_r = 1.0
		cmd.steer = 1.0 if label == "return" or (label == "departure" and plane.position.z > 517.4) else 0.0
		var incoming := plane.flight.velocity
		plane.apply_pawn_input(cmd, DT)
		if plane.is_on_floor():
			contact += 1
		best = maxf(best,plane.flight.velocity.length())
		if plane.hp < original or plane.wrecked:
			print("AIR002 FIRST DAMAGE ", label, " tick=",tick," before=",before," after=",plane.position," incoming=",incoming," hp=",plane.hp)
			for idx in plane.get_slide_collision_count():
				var hit := plane.get_slide_collision(idx)
				var body := hit.get_collider() as Node
				print("AIR002 collider=", body.get_path() if body else "<none>", " normal=",hit.get_normal()," into=",-incoming.dot(hit.get_normal())," contact=", hit.get_position())
			break
		before = plane.global_position
		await get_tree().physics_frame
	print("AIR002 ",label," start=",start," end=",plane.position," speed=",best," contact=",contact," hp=",plane.hp)
	_check(plane.hp == original and not plane.wrecked, label + " undamaged")
	_check(best >= 9.5 and contact >= ticks * 0.8, label + " moving on gear")
	if label == "return":
		_check(plane.position.z < 524.9 and absf(plane.position.y - 2.08) < 0.025, "crossed raised runway edge")
	elif label == "runway reverse":
		_check(plane.position.z > 491 and absf(plane.position.y - 2.08) < 0.025, "crossed opposite runway lip")
	elif label.begins_with("taxi "):
		_check(absf(plane.position.z - 448.0) < 7.0 and absf(plane.position.y - 2.04) < 0.02, label + " crossed taxiway lip")
	else:
		_check(plane.position.z - start.z > 12, label + " forward progress")
	if plane.driver == pilot:
		plane.exit_seat(pilot)
	GameSession.set_active_pawn(null)
	plane.queue_free()
	pilot.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame


func _spitfire_runway_landing() -> void:
	var start := Vector3(-700.0, 10.0, 508.0)
	var plane := VehicleSpawner.spawn(self, "supermarine_spitfire", start, PI * 0.5) as PlaneVehicle
	_check(plane != null, "runway approach Spitfire loaded")
	if plane == null:
		return
	var pilot := Node3D.new()
	add_child(pilot)
	var prev_player := GameSession.player
	var prev_wind := WorldRegistry.wind_velocity
	var prev_device := Gamepad.device
	var prev_haptics := Gamepad.haptics_enabled
	var prev_pad_process := Gamepad.is_processing()
	GameSession.player = pilot
	WorldRegistry.wind_velocity = Vector3.ZERO
	Gamepad.set_process(false)
	Gamepad.device = 0
	Gamepad.haptics_enabled = true
	Gamepad._pulses.clear()
	plane.global_basis = Basis.from_euler(Vector3(deg_to_rad(4.5), PI * 0.5, 0.0))
	plane.velocity = plane.global_basis.z * 30.0
	plane.enter_seat(pilot)
	GameSession.set_active_pawn(plane)
	var blades := plane._propeller
	var with_blades := not NeedArt.skip_part("spitfire_taxi_audit", "2 checks of the propeller", SPITFIRE)
	if with_blades:
		_check(blades != null and blades.mesh.get_faces().size() == 208 * 3, "four original propeller blades mounted")
	var initial_rotation := blades.rotation.x if blades != null else 0.0
	var cmd := PawnInput.new()
	var touchdown := Vector3.INF
	var gear_frames := 0
	plane.throttle = 0.25
	for tick in 600:
		cmd.trigger_l = 1.0 if touchdown.is_finite() else 0.0
		plane.apply_pawn_input(cmd, DT)
		if plane.is_on_floor():
			if not touchdown.is_finite():
				touchdown = plane.position
			gear_frames += 1
		if plane.wrecked or (gear_frames > 60 and plane.flight.velocity.length() < 1.0):
			break
		await get_tree().physics_frame
	print("AIR001 landing touchdown=", touchdown, " stop=", plane.position, " gear=", gear_frames, " speed=", plane.flight.velocity.length(), " pulses=", Gamepad._pulses.size())
	if with_blades:
		_check(blades != null and not is_equal_approx(initial_rotation, blades.rotation.x), "propeller rotates while piloted")
	_check(touchdown.is_finite() and touchdown.x > -750.0 and touchdown.x < -370.0 and absf(touchdown.z - 508.0) < 2.0,
		"Spitfire touches down on the real runway centerline")
	_check(plane.hp == plane.max_hp and not plane.wrecked and gear_frames > 60 and plane.flight.velocity.length() < 1.0,
		"Spitfire rolls out and brakes to a stop undamaged")
	_check(Gamepad._pulses.size() == 1, "the runway touchdown queues one pulse and the rollout queues none")
	Gamepad._pulses.clear()
	Gamepad.device = prev_device
	Gamepad.haptics_enabled = prev_haptics
	Gamepad.set_process(prev_pad_process)
	WorldRegistry.wind_velocity = prev_wind
	GameSession.player = prev_player
	GameSession.set_active_pawn(null)
	if plane.driver == pilot:
		plane.exit_seat(pilot)
	plane.queue_free()
	pilot.queue_free()


## The GLB spinner lies at local -X and wing tips at Z +/-4.56.
func _eastbound_spitfire() -> void:
	var plane := VehicleSpawner.spawn(self, "supermarine_spitfire", Vector3(-675.178, 2.13, 508.0), PI * 0.5) as PlaneVehicle
	_check(plane != null, "eastbound Spitfire spawned")
	if plane == null:
		return
	if NeedArt.skip_part("spitfire_taxi_audit", "6 checks of its nose and wings on the eastbound taxi", SPITFIRE):
		plane.queue_free()
		return
	for i in 8:
		await get_tree().physics_frame
	var mesh: MeshInstance3D = null
	for node in plane.get_node("PlaneVisual").find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.get_aabb().size.z > 9.0:
			mesh = part
			break
	_check(mesh != null, "real 9.12 m Spitfire wing mesh loaded")
	if mesh == null:
		plane.queue_free()
		return
	var nose := (mesh.to_global(Vector3(-3.82,1.10,0.0)) - mesh.to_global(Vector3(3.82,1.10,0.0))).normalized()
	var start := plane.global_position
	_check(nose.dot(Vector3.RIGHT) > 0.999 and nose.dot(plane.global_basis.z) > 0.999, "spinner faces east along runway and forward physics axis")
	var collider := plane.get_node_or_null("CollisionShape3D") as CollisionShape3D
	for child in plane.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			collider = child
			break
	_check(collider != null and collider.shape is BoxShape3D and (collider.shape as BoxShape3D).size.is_equal_approx(plane._size_m) and plane._size_m.x > 9.0 and plane._size_m.z < 7.8, "wing span and fuselage axes agree with collision box")
	var pilot := Node3D.new()
	add_child(pilot)
	plane.enter_seat(pilot)
	GameSession.set_active_pawn(plane)
	var cmd := PawnInput.new()
	cmd.trigger_r = 1.0
	for tick in 190:
		plane.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		if plane.wrecked:
			break
	var travel := plane.global_position - start
	print("AIR002 east nose=",nose," travel=",travel," hp=",plane.hp)
	_check(travel.x > 12.0 and absf(travel.z) < 0.1 and plane.is_on_floor(), "straight eastbound taxi on centerline")
	_check(travel.normalized().dot(nose) > 0.999, "aircraft moves spinner first")
	_check(plane.hp == plane.max_hp and not plane.wrecked, "eastbound taxi undamaged")
	if plane.driver == pilot:
		plane.exit_seat(pilot)
	GameSession.set_active_pawn(null)
	plane.queue_free()
	pilot.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
