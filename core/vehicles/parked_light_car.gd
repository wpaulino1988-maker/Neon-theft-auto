class_name ParkedLightCar
extends Object
## A parked car is an ordinary car in its light copy (TrafficCarLibrary): it is driven, hit, wrecked,
## saved and towed like any other. The full model goes on when someone gets in. While it is at rest
## its wheels stop feeling for the ground and turning, which is all a parked car would cost.


## The full model, in the same paint, on the same wheels. Does nothing for a car that wears it.
static func wear_full_model(car: CarVehicle) -> void:
	if not car.wears_light:
		return
	car.wears_light = false
	if car._visual != null:
		car.remove_child(car._visual)
		car._visual.queue_free()
	car._visual = VehicleVisuals.attach_gevp_body(car, car.model_id)
	car._lean_base_set = false
	for w in _mounts(car):
		if is_instance_valid(w) and w.wheel_node != null:
			VehicleVisuals.wear_stock_wheel(w, car.model_id)
	if TrafficCarLibrary.takes_paint(car.model_id):
		car._apply_paint_tint(car.paint_hex)


const META_PAUSE_STATE := &"pause_hold_state"

## At rest: the wheels stop looking for the ground and turning.
static func rest(car: CarVehicle) -> void:
	car._resting = true
	_set_wheels(car, false)


## Only rest a sleeping car once its suspension is actually settled on the ground.
## A car that Jolt put to sleep while compressed or mid-air wakes so springs lift it back.
static func try_rest(car: CarVehicle) -> bool:
	if car._can_auto_sleep():
		rest(car)
		return true
	car.sleeping = false
	return false


static func wake(car: CarVehicle) -> void:
	car._resting = false
	_set_wheels(car, true)


## Freeze an awake car or bike while GameSession.paused or not started so Jolt
## cannot drop a car through unstepped raycast springs onto its belly, or let a
## bike ride on by itself.
static func hold_paused(car: RigidBody3D) -> void:
	if car.sleeping or car.has_meta(META_PAUSE_STATE):
		return
	var was_frozen := car.freeze
	car.set_meta(META_PAUSE_STATE, {
		"freeze": was_frozen,
		"freeze_mode": car.freeze_mode,
		"lin": car.linear_velocity,
		"ang": car.angular_velocity,
	})
	if not was_frozen:
		car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		car.freeze = true
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO


## True when it goes on from a hold: its speed is back from 0, which is no kick and no crash.
static func release_paused(car: RigidBody3D) -> bool:
	if not car.has_meta(META_PAUSE_STATE):
		return false
	var st: Dictionary = car.get_meta(META_PAUSE_STATE) as Dictionary
	car.remove_meta(META_PAUSE_STATE)
	if bool(st.get("freeze", false)):
		return false
	car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC if int(st.get("freeze_mode", 0)) == RigidBody3D.FREEZE_MODE_KINEMATIC else RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = false
	if st.has("at"):
		car.global_transform = st["at"] as Transform3D
	car.linear_velocity = st.get("lin", Vector3.ZERO) as Vector3
	car.angular_velocity = st.get("ang", Vector3.ZERO) as Vector3
	car.sleeping = false
	return true


## Put somewhere else during a pause (map travel, the race grid): it goes on with the speed it was
## given there, not with the one it was paused at. The place is kept too: the physics server only moves a
## held car with its next step, and by then the hold is over and puts it back where it was.
static func take_new_speed(car: RigidBody3D) -> void:
	if not car.has_meta(META_PAUSE_STATE):
		return
	var st: Dictionary = car.get_meta(META_PAUSE_STATE) as Dictionary
	st["lin"] = car.linear_velocity
	st["ang"] = car.angular_velocity
	st["at"] = car.global_transform


static func _set_wheels(car: CarVehicle, on: bool) -> void:
	for w in _mounts(car):
		if is_instance_valid(w):
			w.enabled = on
			w.set_process(on)

static func _mounts(car: CarVehicle) -> Array:
	if car.model_id != "gmc_motorhome":
		return car.wheel_array
	var mounts := car.wheel_array.duplicate()
	for w in car.wheel_array:
		if w is VehicleVisuals.TandemWheel:
			mounts.append(w.leading)
	return mounts
