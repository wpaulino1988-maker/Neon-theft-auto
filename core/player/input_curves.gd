class_name InputCurves
extends RefCounted
## Pad response for vehicles (Milestone 1 Task 1.2). One dead zone per vehicle kind, applied
## here only (Gamepad's radial dead zone stays for walking), then a curve so small stick
## moves near the centre turn gently while full travel still reaches full lock. Keyboard
## values (exactly -1, 0 or 1) pass through unchanged.

## Per kind: x = stick dead zone, y = stick curve exponent, z = trigger curve exponent.
const PROFILES := {
	&"car": Vector3(0.10, 1.6, 1.3),
	&"bike": Vector3(0.10, 1.5, 1.3),
	&"boat": Vector3(0.12, 1.3, 1.2),
	&"sub": Vector3(0.12, 1.3, 1.2),
	&"air": Vector3(0.08, 1.4, 1.0),
	&"heli": Vector3(0.08, 1.4, 1.0),
	&"foot": Vector3(0.16, 1.0, 1.0),
}
const TRIGGER_DEADZONE := 0.06


static func profile(kind: StringName) -> Vector3:
	return PROFILES.get(kind, PROFILES[&"foot"]) as Vector3


## Stick axis in -1..1 to a curved, dead-zoned value in -1..1 (sign kept, monotonic).
static func stick(raw: float, deadzone: float, exponent: float) -> float:
	var a := absf(raw)
	if a <= deadzone:
		return 0.0
	var t := clampf((a - deadzone) / maxf(1.0 - deadzone, 0.001), 0.0, 1.0)
	return signf(raw) * pow(t, exponent)


## Trigger in 0..1 to a curved value in 0..1: a softer start for easing on the power.
static func trigger(raw: float, exponent: float) -> float:
	if raw <= TRIGGER_DEADZONE:
		return 0.0
	var t := clampf((raw - TRIGGER_DEADZONE) / (1.0 - TRIGGER_DEADZONE), 0.0, 1.0)
	return pow(t, exponent)


## Plane pitch from the stick's up/down value: pulling back (+y) climbs, unless inverted.
static func flight_pitch(stick_y: float, invert: bool) -> float:
	return -stick_y if invert else stick_y


## Which response a vehicle uses.
static func vehicle_kind(vehicle: Node) -> StringName:
	if vehicle == null or not is_instance_valid(vehicle):
		return &"foot"
	if vehicle is CarVehicle:
		return &"car"
	if vehicle is BikeVehicle:
		return &"bike"
	if vehicle is WatercraftVehicle:
		return &"sub" if vehicle.craft_kind == "submarine" else &"boat"
	if vehicle is HelicopterVehicle:
		return &"heli"
	if vehicle is PlaneVehicle:
		return &"air"
	return &"car"
