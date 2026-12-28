extends Node3D
## VEH-003. Verifies collision ejection behavior with a real seated PlayerController:
## - Ordinary wall impacts (30, 60, 90 km/h) retain the driver (no unintended ejection).
## - Severe wreck (hp <= 0 from high-speed impact) ejects driver and marks vehicle wrecked.
## - Deliberate exit (enter_exit input) cleanly exits a surviving car.
## Logs impact speed, HP, driver state, wreck flag, and enter_exit input for every case.

const KMH := 3.6
const STEP := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _lane := 0.0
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
	b.add_to_group(&"Road")
	return b


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = false
	_box(Vector3(600.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0))

	await _case_impact(30.0, false)
	await _case_impact(60.0, false)
	await _case_impact(90.0, false)
	await _case_impact(145.0, true)
	await _case_deliberate_exit()

	print("PASS collision_ejection_audit: %d checks" % _checks if _failures == 0 else "FAIL collision_ejection_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _setup_seated(x: float) -> Array:
	var player := PlayerController.new()
	player.position = Vector3(x, 0.5, 0.0)
	add_child(player)
	var car := CarVehicle.new()
	car.model_id = ""
	car.style = "sedan"
	car.position = Vector3(x, 0.6, 0.0)
	add_child(car)
	for i in 45:
		await get_tree().physics_frame
	player.enter_vehicle(car)
	for i in 5:
		await get_tree().physics_frame
	return [player, car]


func _case_impact(kmh: float, expect_eject: bool) -> void:
	_lane += 30.0
	var x := _lane - 150.0
	var wall := _box(Vector3(18.0, 4.0, 1.0), Vector3(x, 2.0, -4.5))
	var pair := await _setup_seated(x)
	var player: PlayerController = pair[0]
	var car: CarVehicle = pair[1]
	_cmd.reset()
	car.sleeping = false
	car.linear_velocity = Vector3(0.0, 0.0, -kmh / KMH)
	var hp_before := player.hp
	for i in 75:
		await get_tree().physics_frame
		car.apply_pawn_input(_cmd, STEP)
	var exit_pressed := Input.is_action_pressed("enter_exit") if InputMap.has_action("enter_exit") else false
	print("VEH003 impact %.0f km/h -> car_hp=%.1f wrecked=%s in_veh=%s driver_kept=%s player_hp=%.1f->%.1f enter_exit=%s" % [
		kmh, car.hp, str(car.wrecked), str(player.is_in_vehicle), str(car.driver == player), hp_before, player.hp, str(exit_pressed)])
	if expect_eject:
		_check(car.wrecked, "%.0f km/h impact should wreck car" % kmh)
		_check(not player.is_in_vehicle, "%.0f km/h wreck should eject player" % kmh)
		_check(car.driver == null, "%.0f km/h wreck should clear car.driver" % kmh)
		_check(player.hp < hp_before, "%.0f km/h wreck should damage player" % kmh)
	else:
		_check(not car.wrecked, "%.0f km/h ordinary impact must not wreck car (hp=%.1f)" % [kmh, car.hp])
		_check(player.is_in_vehicle, "%.0f km/h ordinary impact must retain player in car" % kmh)
		_check(car.driver == player, "%.0f km/h ordinary impact must keep car.driver == player" % kmh)
		_check(is_equal_approx(player.hp, hp_before), "%.0f km/h ordinary impact must not eject/damage player" % kmh)
	player.queue_free()
	car.queue_free()
	wall.queue_free()
	await get_tree().physics_frame


func _case_deliberate_exit() -> void:
	_lane += 30.0
	var x := _lane - 150.0
	var pair := await _setup_seated(x)
	var player: PlayerController = pair[0]
	var car: CarVehicle = pair[1]
	Input.action_press("enter_exit")
	for i in 3:
		await get_tree().physics_frame
	Input.action_release("enter_exit")
	await get_tree().physics_frame
	print("VEH003 deliberate_exit -> car_hp=%.1f wrecked=%s in_veh=%s driver_cleared=%s" % [
		car.hp, str(car.wrecked), str(player.is_in_vehicle), str(car.driver == null)])
	_check(not car.wrecked, "deliberate exit must not wreck car")
	_check(not player.is_in_vehicle, "deliberate exit must leave player on foot")
	_check(car.driver == null, "deliberate exit must clear car.driver")
	player.queue_free()
	car.queue_free()
	await get_tree().physics_frame
