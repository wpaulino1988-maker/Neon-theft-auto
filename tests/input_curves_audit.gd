extends Node
## Part 2 (Milestone 1 Task 1.2) pad response checks: one dead zone per vehicle kind, a curve
## so small stick moves near the centre turn gently, full travel still reaches full lock,
## keyboard values pass through unchanged, and trigger response grows smoothly.

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = Gamepad.device
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _sub_controls() -> void:
	var saved := Gamepad.device
	Gamepad.device = 12
	var player := PlayerController.new()
	var boat := WatercraftVehicle.new()
	player.current_vehicle = boat
	var cmd := player._pawn_input
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	player._populate_pawn_input()
	_check(cmd.throttle == 1.0, "surface boat retains trigger thrust")
	boat.craft_kind = "submarine"
	player._populate_pawn_input()
	_check(cmd.trigger_r == 1.0 and cmd.throttle == 0.0 and cmd.gas == 0.0, "R2 rises without thrust")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	player._populate_pawn_input()
	_check(cmd.trigger_l == 1.0 and cmd.throttle == 0.0 and cmd.brake == 0.0, "L2 dives without reversing")
	_axis(JOY_AXIS_LEFT_X, 0.6)
	_axis(JOY_AXIS_LEFT_Y, -0.8)
	player._populate_pawn_input()
	_check(cmd.steer < 0.0 and cmd.throttle > 0.5 and cmd.trigger_l == 1.0, "steer and go forward while diving")
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	Input.action_press("move_back")
	Input.action_press("jump")
	player._populate_pawn_input()
	_check(cmd.throttle == -1.0 and cmd.jump_pressed, "keyboard reverse and rise")
	Input.action_release("move_back")
	Input.action_release("jump")
	Gamepad.device = saved
	player.free()
	boat.free()


func _ready() -> void:
	_sub_controls()
	var car: Vector3 = InputCurves.profile(&"car")
	_check(InputCurves.stick(0.0, car.x, car.y) == 0.0, "centre gives zero")
	_check(InputCurves.stick(car.x * 0.9, car.x, car.y) == 0.0, "inside the dead zone gives zero")
	_check(is_equal_approx(InputCurves.stick(1.0, car.x, car.y), 1.0), "full stick gives full lock")
	_check(is_equal_approx(InputCurves.stick(-1.0, car.x, car.y), -1.0), "full stick left gives full left lock")
	var quarter := InputCurves.stick(0.25, car.x, car.y)
	_check(quarter > 0.0 and quarter < 0.25 * 0.75, "a quarter of the stick turns gently (%.3f)" % quarter)
	_check(is_equal_approx(InputCurves.stick(-0.6, car.x, car.y), -InputCurves.stick(0.6, car.x, car.y)), "left and right match")
	var prev := -2.0
	var mono := true
	for i in 101:
		var x := -1.0 + 0.02 * float(i)
		var y := InputCurves.stick(x, car.x, car.y)
		if y < prev - 0.000001:
			mono = false
		prev = y
	_check(mono, "steering never goes backwards as the stick moves further")
	var half_trigger := InputCurves.trigger(0.5, car.z)
	_check(half_trigger > 0.0 and half_trigger < 0.5, "half a trigger pull gives less than half power (%.3f)" % half_trigger)
	_check(is_equal_approx(InputCurves.trigger(1.0, car.z), 1.0), "full trigger gives full power")
	_check(InputCurves.trigger(0.0, car.z) == 0.0, "released trigger gives nothing")
	for kind: StringName in [&"car", &"bike", &"boat", &"sub", &"air", &"heli"]:
		var p: Vector3 = InputCurves.profile(kind)
		_check(p.x > 0.0 and p.x < 0.2 and p.y >= 1.0 and p.y <= 2.2, "%s has a dead zone and a curve" % kind)
	_check(InputCurves.vehicle_kind(null) == &"foot", "on foot when not in a vehicle")
	# Plane pitch: pull back (stick down, +y) climbs; the invert setting flips it.
	_check(InputCurves.flight_pitch(0.8, false) == 0.8 and InputCurves.flight_pitch(0.8, true) == -0.8, "invert flight pitch flips the stick")
	# Plane rudder (L1/R1, Q/E): turns the nose in the air and steers on the ground; with the
	# rudder released the plane turns from its bank alone, as before.
	_check(PlaneVehicle.yaw_rate(0.0, 1.0, true, 0.0) > 0.0, "rudder turns the plane in the air")
	_check(PlaneVehicle.yaw_rate(0.0, -1.0, true, 0.0) < 0.0, "left rudder turns it the other way")
	_check(is_equal_approx(PlaneVehicle.yaw_rate(0.5, 0.0, true, 0.0), 0.5 * 1.1), "bank turn unchanged without rudder")
	_check(PlaneVehicle.yaw_rate(0.0, 1.0, false, 0.0) > 0.0, "rudder steers on the runway")
	_check(is_equal_approx(PlaneVehicle.yaw_rate(0.0, 0.0, false, 0.4), 0.4 * 0.85), "stick steering on the runway unchanged")
	if _failures == 0:
		print("PASS input_curves_audit: %d checks" % _checks)
	else:
		print("FAIL input_curves_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
