extends Node3D
## Milestone 1 Task 1.14, visible damage, with fixtures built in code (no art): light smoke below
## 60% health, heavy smoke and a sputtering engine below 30%, a corner hit that bends that wheel so
## the car pulls to that side (and a square hit or a teleport that doesn't), loose body parts,
## smoke only on the player's vehicle and the 4 nearest damaged ones, and repair resetting it all.

const EXPECTED_CHECKS := 63
const STEP := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _r := {}
var _cmd := PawnInput.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(size: Vector3, pos: Vector3) -> StaticBody3D:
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
	return b


func _dummy() -> Node3D:
	var d := Node3D.new()
	add_child(d)
	return d


func _car(pos: Vector3, seated := true) -> CarVehicle:
	var car := CarVehicle.new()
	car.model_id = ""
	car.style = "sedan"
	car.position = pos
	add_child(car)
	if seated:
		car.enter_seat(_dummy())
	return car


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Drives with the current command for n physics steps (the player's own order: input, then physics).
func _drive(v: Node3D, n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		v.call("apply_pawn_input", _cmd, STEP)


func _hurt_to(v: Node3D, share: float) -> void:
	v.call("take_damage", float(v.get("hp")) - float(v.get("max_hp")) * share)


func _emitter(v: Node3D) -> GPUParticles3D:
	var rig := DamageSmokeRig.current()
	return rig.emitter_on(v) if rig != null else null


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_player: Node3D = GameSession.player
	var prev_quality: String = SettingsManager.graphics_quality
	GameSession.started = true
	GameSession.paused = false
	_box(Vector3(800.0, 1.0, 800.0), Vector3(0.0, -0.5, 0.0)) # ground, top at 0

	_audit_rules()
	await _audit_car_smoke_and_sputter()
	await _audit_corner_hits()
	await _audit_false_hits()
	await _audit_pull()
	await _audit_loose_parts()
	await _audit_other_vehicles()
	await _audit_smoke_budget()

	GameSession.set_active_pawn(prev_pawn)
	GameSession.player = prev_player
	SettingsManager.graphics_quality = prev_quality
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("[DAMAGE] ", _r)
	if _failures == 0:
		print("PASS damage_visuals_audit: %d checks" % _checks)
	else:
		print("FAIL damage_visuals_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_rules() -> void:
	_check(VehicleDamageVisuals.stage_for(0.61) == VehicleDamageVisuals.Stage.NONE, "no smoke at 61% health")
	_check(VehicleDamageVisuals.stage_for(0.59) == VehicleDamageVisuals.Stage.LIGHT, "light smoke at 59% health")
	_check(VehicleDamageVisuals.stage_for(0.31) == VehicleDamageVisuals.Stage.LIGHT, "still light smoke at 31% health")
	_check(VehicleDamageVisuals.stage_for(0.29) == VehicleDamageVisuals.Stage.HEAVY, "heavy smoke at 29% health")

	# Where a hit landed, worked back from the speed and turn it caused. A 1400 kg, 2 x 4 m car.
	var m := 1400.0
	var inertia := 2800.0
	var size := Vector3(2.0, 1.2, 4.0)
	var spots := {
		"front left": Vector2(-0.8, -2.0), "front right": Vector2(0.8, -2.0),
		"rear left": Vector2(-0.8, 2.0), "rear right": Vector2(0.8, 2.0),
	}
	for spot_name: String in spots:
		var at: Vector2 = spots[spot_name]
		var push := -signf(at.y) * 15.0 * m # a hit on the front pushes back (+Z), on the rear forward
		var turn := -at.x * push / inertia # torque about up = rz * Jx - rx * Jz, with Jx = 0
		var got := VehicleDamageVisuals.hit_spot(Vector3(0.0, 0.0, push / m), turn, m, inertia, size)
		_check(got.distance_to(Vector2(at.x, at.y / 2.0)) < 0.01, "a hit on the %s corner is placed there (%s)" % [spot_name, str(got)])
	# A scrape into a wall on the left with the nose first: pushed right at the front corner.
	var side_push := 12.0 * m
	var side := VehicleDamageVisuals.hit_spot(Vector3(12.0, 0.0, 0.0), -1.8 * side_push / inertia, m, inertia, size)
	_check(side.x < -0.99 and side.y < -0.85, "a side hit by the front left wheel is placed there (%s)" % str(side))
	_check(VehicleDamageVisuals.corner_of(Vector2(-0.8, -1.0)) == Vector2i(-1, -1), "far out to the left at the front is the front left corner")
	_check(VehicleDamageVisuals.corner_of(Vector2(0.1, -1.0)) == Vector2i.ZERO, "a hit near the middle of the bumper is no corner")
	_check(VehicleDamageVisuals.corner_of(Vector2(-1.0, 0.1)) == Vector2i.ZERO, "a hit on the middle of a door is no corner")

	_check(VehicleDamageVisuals.part_kind("Front_Bumper_0") == &"bumper" and VehicleDamageVisuals.part_kind("HoodPaint") == &"bonnet"
		and VehicleDamageVisuals.part_kind("door_FL.001") == &"door", "bumpers, bonnets and doors are known by name")
	_check(VehicleDamageVisuals.part_kind("door_handle_L") == &"" and VehicleDamageVisuals.part_kind("Body_Opaque") == &""
		and VehicleDamageVisuals.part_kind("Outdoor") == &"", "door handles, whole bodies and look-alike names are left alone")


func _audit_car_smoke_and_sputter() -> void:
	var car := _car(Vector3(0.0, 0.6, 0.0))
	GameSession.player = _dummy()
	GameSession.set_active_pawn(car)
	await _frames(30)
	_check(car._damage == null, "an undamaged car carries no damage state")
	_hurt_to(car, 0.7)
	_check(car._damage == null, "a car at 70% health still carries none")
	_hurt_to(car, 0.5)
	await _frames(20)
	var light := _emitter(car)
	_check(light != null and light.emitting, "a car at 50% health smokes")
	var light_ratio := light.amount_ratio if light != null else 1.0
	_check(light != null and light.global_position.distance_to(car.to_global(VehicleDamageVisuals.engine_point(car))) < 0.5, "the smoke rises from the engine")
	_check(VehicleDamageVisuals.engine_point(car).z < -0.5, "the engine is at the front (-Z) of a front-engined car")
	_cmd.reset()
	_cmd.throttle = 1.0
	var weakest := 1.0
	for i in 300:
		car.apply_pawn_input(_cmd, STEP)
		weakest = minf(weakest, car.throttle_input)
	_check(weakest > 0.99, "light damage doesn't touch the engine (weakest throttle %.2f)" % weakest)

	_hurt_to(car, 0.2)
	await _frames(20)
	var heavy := _emitter(car)
	_check(heavy != null and heavy.emitting and heavy.amount_ratio > light_ratio, "a car at 20% health smokes harder")
	await _audit_trail(car, heavy)
	weakest = 1.0
	var total := 0.0
	var cuts := 0
	var was_cut := false
	for i in 600:
		car.apply_pawn_input(_cmd, STEP)
		weakest = minf(weakest, car.throttle_input)
		total += car.throttle_input
		var cut := car.throttle_input < 0.9
		if cut and not was_cut:
			cuts += 1
		was_cut = cut
	_r["sputter"] = {"weakest": weakest, "mean": total / 600.0, "cuts_in_10s": cuts}
	_check(weakest < 0.5, "a badly damaged engine cuts out for moments (weakest throttle %.2f)" % weakest)
	_check(cuts >= 5 and cuts <= 16, "it sputters again and again, not all the time (%d cuts in 10 s)" % cuts)
	_check(total / 600.0 > 0.75, "and keeps most of its power (mean throttle %.2f)" % (total / 600.0))

	# The pit and fuel stops repair through repair_full, as the garage does.
	var stop := Interactable3D.new()
	stop.action_id = "gas_pump"
	add_child(stop)
	stop.trigger(_dummy())
	await _frames(20)
	_check(is_equal_approx(car.hp, car.max_hp) and car._damage == null, "a repair clears the damage state")
	_check(_emitter(car) == null, "a repair stops the smoke")
	_check(DamageSmokeRig.current() != null and not DamageSmokeRig.current().is_processing(), "with nothing damaged the smoke rig does no work")
	weakest = 1.0
	for i in 300:
		car.apply_pawn_input(_cmd, STEP)
		weakest = minf(weakest, car.throttle_input)
	_check(weakest > 0.99, "a repair cures the engine (weakest throttle %.2f)" % weakest)
	stop.queue_free()
	car.queue_free()
	await _frames(2)


## The puffs a moving car leaves must overlap, or the trail breaks into single round puffs.
func _audit_trail(car: CarVehicle, e: GPUParticles3D) -> void:
	var parked := e.amount * DamageSmokeRig.PARKED_SHARE / DamageSmokeRig.PUFF_LIFE_S
	const MPS := 14.0
	for i in 180:
		await get_tree().physics_frame
		car.linear_velocity = Vector3(0.0, car.linear_velocity.y, -MPS * minf(1.0, i / 60.0)) # no jolt: it would count as a crash
	var a_second := e.amount * e.amount_ratio / e.lifetime
	var gap := MPS / a_second
	var pm := e.process_material as ParticleProcessMaterial
	var newborn := pm.scale_min * (pm.scale_curve as CurveTexture).curve.sample(0.0)
	_r["trail"] = {"puffs_a_second": a_second, "parked": parked, "gap_m": gap, "smallest_puff_m": newborn}
	_check(a_second > parked * 2.0, "a moving car leaves more puffs a second (%.0f, parked %.0f)" % [a_second, parked])
	_check(gap < newborn * 0.5, "even the smallest new puffs overlap at 50 km/h (%.2f m apart, %.2f m wide)" % [gap, newborn])
	for i in 180:
		await get_tree().physics_frame
		car.linear_velocity = Vector3(0.0, car.linear_velocity.y, -MPS * maxf(0.0, 1.0 - i / 60.0))
	_check(absf(e.amount * e.amount_ratio / e.lifetime - parked) < parked * 0.1, "and goes back to parked smoke when it stops")


## Runs a car nose first into a wall whose right-hand edge is at edge_x from the car's middle.
func _ram(at: Vector3, edge_x: float) -> CarVehicle:
	var wall := _box(Vector3(12.0, 4.0, 1.0), at + Vector3(edge_x - 6.0, 2.0, -14.0))
	var car := _car(at + Vector3(0.0, 0.6, 0.0))
	await _frames(60)
	_cmd.reset()
	car.apply_pawn_input(_cmd, STEP)
	car.linear_velocity = Vector3(0.0, 0.0, -20.0)
	await _drive(car, 90)
	wall.queue_free()
	return car


func _audit_corner_hits() -> void:
	var car: CarVehicle = await _ram(Vector3(-100.0, 0.0, 0.0), -0.6)
	var fl := car.front_left_wheel
	var fr := car.front_right_wheel
	_r["corner_hit"] = {"camber_deg": rad_to_deg(fl.wheel_node.rotation.z), "toe_fl": fl.toe, "toe_fr": fr.toe}
	_check(car._damage != null and absf(fl.wheel_node.rotation.z) > deg_to_rad(2.0), "a hard front left hit bends the front left wheel")
	_check(is_zero_approx(fr.wheel_node.rotation.z) and is_zero_approx(car.rear_left_wheel.wheel_node.rotation.z)
		and is_zero_approx(car.rear_right_wheel.wheel_node.rotation.z), "and no other wheel")
	_check(fl.wheel_node.rotation.y != 0.0, "the bent wheel wobbles as it turns")
	_check(fl.toe > -car.front_toe + 0.001 and is_equal_approx(fr.toe, car.front_toe), "it steers to the damaged side")
	# The crash itself costs health (CrashDamage), so what smokes is decided by that alone.
	car.hp = car.max_hp
	await _frames(20)
	_check(car._damage != null and _emitter(car) == null, "a bent wheel alone makes no smoke")
	car.repair_full()
	_check(car._damage == null and is_zero_approx(fl.wheel_node.rotation.z) and is_zero_approx(fl.wheel_node.rotation.y)
		and is_equal_approx(fl.toe, -car.front_toe), "a repair straightens the wheel")
	car.queue_free()

	var square: CarVehicle = await _ram(Vector3(-140.0, 0.0, 0.0), 6.0)
	_check(square.linear_velocity.length() < 8.0, "the square hit really hit the wall (%.1f m/s left)" % square.linear_velocity.length())
	var bent := 0
	for w: Wheel in [square.front_left_wheel, square.front_right_wheel, square.rear_left_wheel, square.rear_right_wheel]:
		bent += 0 if is_zero_approx(w.wheel_node.rotation.z) else 1
	_check(bent == 0, "a square hit on a wall bends no wheel (%d bent)" % bent)
	square.queue_free()
	await _frames(2)


## A car left at speed and entered again later, or reset by the flip key, was not hit.
func _audit_false_hits() -> void:
	var car := _car(Vector3(-180.0, 0.6, 0.0))
	await _frames(30)
	_cmd.reset()
	car.linear_velocity = Vector3(0.0, 0.0, -25.0)
	car.angular_velocity = Vector3(0.0, 6.0, 0.0)
	car.apply_pawn_input(_cmd, STEP)
	car.exit_seat(null)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.enter_seat(_dummy())
	car.apply_pawn_input(_cmd, STEP)
	_check(car._damage == null, "getting back into a car left at speed is no hit")
	car.linear_velocity = Vector3(0.0, 0.0, -25.0)
	car.angular_velocity = Vector3(0.0, 6.0, 0.0)
	car.apply_pawn_input(_cmd, STEP)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sync_physics_origin()
	car.apply_pawn_input(_cmd, STEP)
	_check(car._damage == null, "a recovery or reset at speed is no hit")
	car.queue_free()
	await _frames(2)


## Sideways drift (m, + right) after 3 s hands-off at 20 m/s with this corner's wheel bent.
func _drift_with(corner: Vector2i, x: float) -> float:
	var car := _car(Vector3(x, 0.6, 150.0))
	await _frames(60)
	if corner != Vector2i.ZERO:
		car._damage = VehicleDamageVisuals.new(car)
		car._damage.bend_wheel(corner, 1.0)
	_cmd.reset()
	_cmd.throttle = 0.25
	car.linear_velocity = Vector3(0.0, 0.0, -20.0)
	await _drive(car, 180)
	var dx := car.global_position.x - x
	car.repair_full()
	car.queue_free()
	return dx


func _audit_pull() -> void:
	var straight: float = await _drift_with(Vector2i.ZERO, 60.0)
	var left: float = await _drift_with(Vector2i(-1, -1), 100.0)
	var right: float = await _drift_with(Vector2i(1, -1), 140.0)
	var rear_left: float = await _drift_with(Vector2i(-1, 1), 180.0)
	_r["pull_m_in_3s"] = {"none": straight, "front_left": left, "front_right": right, "rear_left": rear_left}
	_check(absf(straight) < 0.5, "a healthy car runs straight hands-off (%.2f m)" % straight)
	_check(left < straight - 0.8, "a bent front left wheel pulls left (%.2f m)" % left)
	_check(right > straight + 0.8, "a bent front right wheel pulls right (%.2f m)" % right)
	# A bent rear wheel mostly makes the car crab, so it pulls far less than a front one (0.8 m measured).
	_check(rear_left < straight - 0.4, "a bent rear left wheel pulls left (%.2f m)" % rear_left)


func _part(car: CarVehicle, part_name: String, size: Vector3, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	car._visual.add_child(mi)
	mi.global_transform = car.global_transform * Transform3D(Basis.IDENTITY, at)
	return mi


func _audit_loose_parts() -> void:
	var car := _car(Vector3(-220.0, 0.6, 0.0))
	await _frames(30)
	var front := _part(car, "Front_Bumper", Vector3(1.8, 0.3, 0.3), Vector3(0.0, 0.45, -2.1))
	var rear := _part(car, "Rear_Bumper", Vector3(1.8, 0.3, 0.3), Vector3(0.0, 0.45, 2.1))
	var handle := _part(car, "door_handle_L", Vector3(0.6, 0.05, 0.6), Vector3(-1.0, 0.8, -1.8))
	var f0 := front.transform
	var r0 := rear.transform
	var h0 := handle.transform
	car._damage = VehicleDamageVisuals.new(car)
	car._damage.loosen_part(Vector2(-0.8, -1.0))
	_check(not front.transform.is_equal_approx(f0), "a hard hit on the front left hangs the front bumper loose")
	var low_left := car.to_local(front.to_global(Vector3(-0.9, 0.0, 0.0))).y
	var low_right := car.to_local(front.to_global(Vector3(0.9, 0.0, 0.0))).y
	_check(low_left < low_right - 0.05, "it hangs down on the side that was hit (%.2f m left, %.2f m right)" % [low_left, low_right])
	_check(rear.transform.is_equal_approx(r0) and handle.transform.is_equal_approx(h0), "the far bumper and the door handle stay put")
	car.repair_full()
	_check(front.transform.is_equal_approx(f0), "a repair puts the bumper back")
	car.queue_free()
	await _frames(2)


func _audit_other_vehicles() -> void:
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(100.0, 20.0, 100.0)
	sea.surface_y = 1.0
	sea.render_surface = false
	add_child(sea)
	sea.global_position = Vector3(300.0, 0.0, 300.0)

	var bike := BikeVehicle.new()
	bike.model_id = ""
	bike.position = Vector3(-260.0, 0.6, 0.0)
	add_child(bike)
	bike.enter_seat(_dummy())
	var boat := VehicleSpawner.spawn(self, "speedboat", Vector3(300.0, 0.8, 300.0), 0.0) as WatercraftVehicle
	boat.enter_seat(_dummy())
	var plane := VehicleSpawner.spawn(self, "prop_plane", Vector3(-300.0, 0.3, -150.0), 0.0) as PlaneVehicle
	plane.enter_seat(_dummy())
	var twin := VehicleSpawner.spawn(self, "prop_plane", Vector3(-360.0, 0.3, -150.0), 0.0) as PlaneVehicle
	twin.enter_seat(_dummy())
	await _frames(30)
	var made: Array[Node3D] = [bike, boat, plane]
	for v: Node3D in made:
		var kind := str((v.call("get_telemetry") as Dictionary)["type"])
		_hurt_to(v, 0.5)
		GameSession.set_active_pawn(v)
		await _frames(20)
		_check(_emitter(v) != null and _emitter(v).emitting, "a %s at 50%% health smokes" % kind)
		_hurt_to(v, 0.2)

	_cmd.reset()
	_cmd.throttle = 1.0
	var bike_low := INF
	var bike_high := 0.0
	var boat_low := INF
	for i in 300:
		bike.apply_pawn_input(_cmd, STEP)
		bike_low = minf(bike_low, bike.engine_force)
		bike_high = maxf(bike_high, bike.engine_force)
		boat.apply_pawn_input(_cmd, STEP)
		boat_low = minf(boat_low, boat._last_throttle)
	_check(bike_high > 0.0 and bike_low < bike_high * 0.5, "a badly damaged bike sputters (%.0f of %.0f N)" % [bike_low, bike_high])
	_check(boat_low < 0.5, "a badly damaged boat sputters (weakest throttle %.2f)" % boat_low)

	# Two planes side by side, one badly damaged: the sputter costs it speed on the take-off run.
	_cmd.reset()
	_cmd.trigger_r = 1.0
	for i in 240:
		await get_tree().physics_frame
		plane.apply_pawn_input(_cmd, STEP)
		twin.apply_pawn_input(_cmd, STEP)
	var hurt_mps := plane.flight.velocity.length()
	var fine_mps := twin.flight.velocity.length()
	_r["plane_run"] = {"damaged_mps": hurt_mps, "healthy_mps": fine_mps}
	_check(fine_mps > 3.0 and hurt_mps < fine_mps * 0.985, "a badly damaged plane pulls less (%.1f against %.1f m/s)" % [hurt_mps, fine_mps])

	for v: Node3D in made:
		v.call("repair_full")
	await _frames(20)
	_check(bike._damage == null and boat._damage == null and plane._damage == null, "a repair clears the bike, boat and plane")
	_check(_emitter(bike) == null and _emitter(boat) == null and _emitter(plane) == null, "and stops their smoke")
	twin.queue_free()
	for v: Node3D in made:
		v.queue_free()
	sea.queue_free()
	await _frames(2)


func _smoking(cars: Array[CarVehicle]) -> Array[int]:
	var out: Array[int] = []
	for i in cars.size():
		var e := _emitter(cars[i])
		if e != null and e.emitting:
			out.append(i)
	return out


## At most five smoke at once: the player's own vehicle and the four nearest damaged ones.
func _audit_smoke_budget() -> void:
	var cars: Array[CarVehicle] = []
	for i in 7:
		var car := _car(Vector3(-40.0 + 12.0 * i, 0.6, 60.0), false)
		_hurt_to(car, 0.5)
		cars.append(car)
	GameSession.set_active_pawn(cars[6])
	await _frames(30)
	_check(_smoking(cars) == [2, 3, 4, 5, 6], "the player's car and the 4 nearest damaged cars smoke (got %s)" % str(_smoking(cars)))
	var me := _dummy()
	me.global_position = Vector3(-52.0, 0.0, 60.0)
	GameSession.player = me
	GameSession.set_active_pawn(me)
	await _frames(30)
	_check(_smoking(cars) == [0, 1, 2, 3], "on foot only the 4 nearest smoke (got %s)" % str(_smoking(cars)))
	me.global_position = Vector3(-350.0, 0.0, -350.0)
	await _frames(30)
	_check(_smoking(cars).is_empty(), "none smoke out of range (got %s)" % str(_smoking(cars)))
	_check(cars[0].find_children("*", "GPUParticles3D", true, false).is_empty(), "no vehicle carries an emitter of its own")

	SettingsManager.graphics_quality = "low"
	SettingsManager.changed.emit()
	var low := DamageSmokeRig.current().puffs()
	SettingsManager.graphics_quality = "medium"
	SettingsManager.changed.emit()
	var medium := DamageSmokeRig.current().puffs()
	SettingsManager.graphics_quality = "high"
	SettingsManager.changed.emit()
	var high := DamageSmokeRig.current().puffs()
	_check(low > 0 and low < medium and medium < high, "Low, Medium and High draw more smoke in turn (%d, %d, %d)" % [low, medium, high])

	# Freed while smoking: the pool lets go of it.
	me.global_position = Vector3(-52.0, 0.0, 60.0)
	await _frames(30)
	for car in cars:
		car.queue_free()
	await _frames(30)
	_check(not DamageSmokeRig.current().is_processing(), "the rig rests once the damaged cars are gone")
