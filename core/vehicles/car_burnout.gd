class_name CarBurnout
extends RefCounted
## A burnout (Will's yes, 2026-12-23): gas and brake together from a standstill. The driven wheels spin
## while the brakes hold the others, the tyres heat up and smoke, and with the brake let go the car
## pulls away on tyres that spin for a moment before they bite. All-wheel drive spins all four and
## creeps. A car holds one of these only while it burns and for LAUNCH_S after; then everything it
## changed is back as it was. Any other start is untouched.

# --- Feel (Will's to set) ---------------------------------------------------------------------------
const SPIN_MPS := 15.0 # how fast the tread moves with the gas all the way down
const SPIN_GRIP := 0.28 # forward grip a spinning tyre keeps
const LAUNCH_S := 1.7 # from letting go of the brake until the tyres have their full grip again
const HOT_AFTER_S := 1.6 # until the smoke is at its thickest

## The Puddles burn out at the front. Other cars use the rear or all four wheels.
const ALL_WHEEL: Array[String] = ["audi_r8_v10", "lamborghini_countach", "porsche_911_carrera_4s", "tesla_model_3", "toyota_celica", "lime_and_punishment"]
const STANDSTILL_MPS := 2.0
const PEDAL := 0.5 # both pedals at least this far down
const HOLD_BRAKE := 0.7 # more would put the automatic box in reverse
const ALL_WHEEL_CREEP_MPS := 0.5

static var enabled := true # the undo

var smoke := 0.0 # 0 to 1, what VehicleWheelVFX draws
var all_wheels := false
var front_wheels := false

var _car: CarVehicle
var _spinning: Array = [] # the wheels that spin
var _was := {}
var _launch_t := -1.0 # seconds since the brake was let go, below 0 while it holds
var _done := false # off the gas, the brake still down
var _seen_frame := 0


static func wanted(car: CarVehicle, cmd: PawnInput, fwd_speed: float) -> bool:
	var pedal := cmd.handbrake if _front_drive(car) else cmd.brake > PEDAL
	return enabled and cmd.gas > PEDAL and pedal and absf(fwd_speed) < STANDSTILL_MPS and car.is_ready \
		and car.get_wheel_contact_count() == 4 and CarSpecAndModHelper.class_of(car.model_id, car._catalog_cat, car.style) != "heavy"


static func _front_drive(car: CarVehicle) -> bool:
	return car.model_id in CarSpecAndModHelper.FRONT_DRIVE_IDS and is_equal_approx(car.front_torque_split, 1.0)

func _init(car: CarVehicle) -> void:
	_car = car
	front_wheels = _front_drive(car)
	all_wheels = car.model_id in ALL_WHEEL and not bool(car._drift.get("rwd", false))
	_was = {
		"tcs": car.traction_control_max_slip, "split": car.front_torque_split, "drive_wheels": car.drive_wheels.duplicate(),
		"front_bias": car.front_axle.brake_bias, "rear_bias": car.rear_axle.brake_bias,
	}
	_spinning = (car.front_axle.wheels if front_wheels else car.rear_axle.wheels).duplicate()
	car.traction_control_max_slip = 0.0
	if front_wheels:
		car.front_torque_split = 1.0
	elif all_wheels:
		_spinning.append_array(car.front_axle.wheels)
		car.front_torque_split = 0.5
	else:
		car.front_torque_split = 0.0
		car.drive_wheels.assign(car.rear_axle.wheels) # the engine turns with these two only
	car.current_gear = 1


## One step with this input. False when it is over and the car is itself again.
func step(cmd: PawnInput, fwd_speed: float, delta: float) -> bool:
	_seen_frame = Engine.get_physics_frames()
	if _done:
		# The gas went first. A held brake means reverse from a standstill, but not straight out of a burnout.
		_car.throttle_input = 0.0
		_car.brake_input = 0.0 if front_wheels else HOLD_BRAKE
		return (cmd.handbrake if front_wheels else cmd.brake > 0.2) and cmd.gas < 0.2
	if cmd.gas < 0.2:
		stop()
		_done = _launch_t < 0.0
		return _done
	var released := not cmd.handbrake if front_wheels else cmd.brake < PEDAL
	if _launch_t < 0.0 and (released or absf(fwd_speed) > STANDSTILL_MPS * 1.5):
		_launch_t = 0.0
		_car.front_axle.brake_bias = _was["front_bias"]
		_car.rear_axle.brake_bias = _was["rear_bias"]
	var grip := SPIN_GRIP
	if _launch_t >= 0.0:
		_launch_t += delta
		if _launch_t >= LAUNCH_S or cmd.throttle <= 0.0:
			stop()
			return false
		grip = lerpf(SPIN_GRIP, 1.0, pow(_launch_t / LAUNCH_S, 2.0))
	else:
		_hold(cmd, fwd_speed)
	for w: Wheel in _spinning:
		w.current_longitudinal_grip_ratio = float(w.longitudinal_grip_ratio.get(w.surface_type, 0.9)) * grip
	var spin := spin_mps()
	var slip := spin - maxf(fwd_speed, 0.0)
	smoke = move_toward(smoke, smoothstep(3.0, 9.0, slip), delta / HOT_AFTER_S)
	return true


## Brakes on the wheels that hold it, gas to keep the others at their speed, and first gear stays in.
func _hold(cmd: PawnInput, fwd_speed: float) -> void:
	var target := SPIN_MPS * cmd.gas
	_car.throttle_input = cmd.gas * clampf((target - spin_mps()) / 3.0, 0.0, 1.0)
	_car.last_shift_delta_time = _car.delta_time
	if front_wheels:
		_car.brake_input = 0.0
		_car.front_axle.brake_bias = 0.0
		_car.rear_axle.brake_bias = 1.0
	elif all_wheels:
		_car.brake_input = 0.0
		var over := fwd_speed - ALL_WHEEL_CREEP_MPS
		if over > 0.0:
			_car.apply_central_force(_car.global_basis.z * _car.mass * minf(over * 30.0, 12.0))
	else:
		_car.brake_input = HOLD_BRAKE
		_car.front_axle.brake_bias = 1.0
		_car.rear_axle.brake_bias = 0.0


## How fast the tread of the spinning wheels moves, m/s.
func spin_mps() -> float:
	var sum := 0.0
	for w: Wheel in _spinning:
		sum += w.spin * w.tire_radius
	return sum / _spinning.size()


## The driver got out, the car was wrecked or stopped listening: nobody asked for a step lately.
func left_alone() -> bool:
	return Engine.get_physics_frames() - _seen_frame > 2


func stop() -> void:
	smoke = 0.0
	_car.traction_control_max_slip = _was["tcs"]
	_car.front_torque_split = _was["split"]
	_car.front_axle.brake_bias = _was["front_bias"]
	_car.rear_axle.brake_bias = _was["rear_bias"]
	_car.drive_wheels.assign(_was["drive_wheels"])
	for w: Wheel in _spinning:
		w.current_longitudinal_grip_ratio = float(w.longitudinal_grip_ratio.get(w.surface_type, 0.9))
