class_name CrashDamage
extends RefCounted
## Health a car or bike loses in a crash (Will, 2026-12-22: "crashes take damage"). A hit is
## horizontal speed lost faster than tyres and water could take it. It may last several physics
## steps; it counts once, when it is over, with all the speed it took.

# --- Will's to tune ---------------------------------------------------------------------------
const FREE_LOSS_MPS := 6.0 # losing this much speed in a hit costs nothing (about 22 km/h)
const HEALTH_PER_MPS := 0.035 # share of full health for every m/s lost above that

const TYRE_DECEL := 30.0 # m/s^2 braking and sliding can take off (about 20 measured)
const GROUND_GRIP := 1.0 # a landing may take this share of the falling speed it stops, through friction
const OVER_STEPS := 2 # physics steps without a hard loss that end a hit
const JUMP_M := 0.5 # moved this much further than its speed allows: put there, not driven

var _speed := 0.0
var _speed_3d := 0.0
var _vy := 0.0
var _pos := Vector3.ZERO
var _from := -1.0 # speed when the hit under way began, -1 for none
var _low := 0.0
var _calm := 0


## Call after anything but driving changed the vehicle's speed or place.
func forget(v: RigidBody3D) -> void:
	_from = -1.0
	_note(v)


## Call once per physics step. Returns the share of full health a hit that just ended costs.
## counts: false while nobody drives. water_m: depth over the vehicle's base, -INF when dry.
func step(v: RigidBody3D, counts: bool, water_m: float, delta: float) -> float:
	var now := Vector2(v.linear_velocity.x, v.linear_velocity.z).length()
	var reach := maxf(_speed_3d, v.linear_velocity.length()) * delta + JUMP_M
	if not counts or v.global_position.distance_to(_pos) > reach:
		forget(v)
		return 0.0
	var free := TYRE_DECEL
	if water_m > 0.0: # hitting water slows it hard without harm (VehicleWater's drag)
		free += _speed * _speed * VehicleWater.WADE_DRAG + _speed * VehicleWater.WATER_DRAG
	var landing := maxf(0.0, v.linear_velocity.y - _vy) * GROUND_GRIP
	var hard := _speed - now > free * delta + landing
	if hard and _from < 0.0:
		_from = _speed
		_low = now
	_note(v)
	if _from < 0.0:
		return 0.0
	_low = minf(_low, now)
	_calm = 0 if hard else _calm + 1
	if _calm < OVER_STEPS:
		return 0.0
	var lost := _from - _low
	_from = -1.0
	return maxf(0.0, lost - FREE_LOSS_MPS) * HEALTH_PER_MPS


func _note(v: RigidBody3D) -> void:
	_speed = Vector2(v.linear_velocity.x, v.linear_velocity.z).length()
	_speed_3d = v.linear_velocity.length()
	_vy = v.linear_velocity.y
	_pos = v.global_position
