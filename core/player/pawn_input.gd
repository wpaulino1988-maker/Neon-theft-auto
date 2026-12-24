class_name PawnInput
extends RefCounted
## Unified per-tick input command snapshot populated by PlayerController
## and dispatched to the active pawn (PlayerController or vehicle).

var move_vec: Vector2 = Vector2.ZERO
var throttle: float = 0.0
var gas: float = 0.0 # the two pedals on their own: throttle is gas minus brake, 0 with both down
var brake: float = 0.0
var steer: float = 0.0
var yaw: float = 0.0 # rudder for aircraft: L1/R1 or Q/E (-1 left, 1 right)
var trigger_r: float = 0.0
var trigger_l: float = 0.0

var sprint: bool = false
var handbrake: bool = false
var flip_held: bool = false
var horn_just_pressed: bool = false

var jump_pressed: bool = false
var jump_just_pressed: bool = false
var crouch_pressed: bool = false
var crouch_just_pressed: bool = false

var interact_just_pressed: bool = false
var interact_pressed: bool = false # held (boat auto-dock)
var aim_pressed: bool = false
var primary_fire_pressed: bool = false
var primary_fire_just_pressed: bool = false


func reset() -> void:
	move_vec = Vector2.ZERO
	throttle = 0.0
	gas = 0.0
	brake = 0.0
	flip_held = false
	steer = 0.0
	yaw = 0.0
	trigger_r = 0.0
	trigger_l = 0.0
	sprint = false
	handbrake = false
	horn_just_pressed = false
	interact_pressed = false
	jump_pressed = false
	jump_just_pressed = false
	crouch_pressed = false
	crouch_just_pressed = false
	interact_just_pressed = false
	aim_pressed = false
	primary_fire_pressed = false
	primary_fire_just_pressed = false
