class_name ParkedLightCar
extends Object
## A parked car is an ordinary car in its light copy (TrafficCarLibrary): it is driven, hit, wrecked,
## saved and towed like any other. The full model goes on when someone gets in. While it is at rest
## its four wheels stop feeling for the ground and turning, which is all a parked car would cost.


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
	for w in car.wheel_array:
		if is_instance_valid(w) and w.wheel_node != null:
			VehicleVisuals.wear_stock_wheel(w, car.model_id)
	if TrafficCarLibrary.takes_paint(car.model_id):
		car._apply_paint_tint(car.paint_hex)


## At rest: the wheels stop looking for the ground and turning.
static func rest(car: CarVehicle) -> void:
	car._resting = true
	_set_wheels(car, false)


static func wake(car: CarVehicle) -> void:
	car._resting = false
	_set_wheels(car, true)


static func _set_wheels(car: CarVehicle, on: bool) -> void:
	for w in car.wheel_array:
		if is_instance_valid(w):
			w.enabled = on
			w.set_process(on)
