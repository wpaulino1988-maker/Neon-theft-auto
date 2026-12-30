class_name FlightState
extends RefCounted
## A plane's flight state (Milestone 1 Task 1.7), stepped by FlightModel.step.
## The orientation is a Basis, not angles, so loops and rolls have no gimbal flip.

var basis := Basis.IDENTITY
var velocity := Vector3.ZERO
var roll_rate := 0.0
var pitch_rate := 0.0
var yaw_rate := 0.0
var stalled := false
var aoa := 0.0
var on_ground := true


func pitch() -> float:
	return FlightModel.pitch_of(basis)


func roll() -> float:
	return FlightModel.bank_of(basis)


func yaw() -> float:
	return atan2(basis.z.x, basis.z.z)
