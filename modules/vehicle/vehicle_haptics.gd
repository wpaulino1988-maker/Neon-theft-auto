class_name VehicleHaptics
extends Node
## Controller vibration for the "Pad Haptics" setting (it switched nothing on before:
## Gamepad had a mixer that no gameplay code fed). Feeds Gamepad.set_engine / Gamepad.pulse:
## - driving: a light engine hum that grows with speed;
## - a hit or a hard landing while driving: a short jolt scaled by the speed lost;
## - on foot: a kick when the player fires and a thump when the player is hurt.
## Gamepad itself drops everything while the setting is off or no pad is connected.

const ENGINE_WEAK_IDLE := 0.05
const ENGINE_WEAK_TOP := 0.16
const ENGINE_TOP_SPEED_MPS := 55.0
const IMPACT_MIN_DV := 3.0 # m/s lost in one physics step that counts as a hit
const IMPACT_FULL_DV := 14.0
const TELEPORT_M := 12.0 # a jump this far in one step is a reset or recovery, not a crash
const SHOT_PULSE := Vector3(0.35, 0.15, 0.08) # weak, strong, seconds
const HURT_PULSE := Vector3(0.2, 0.55, 0.22)

var _prev_vel := Vector3.ZERO
var _prev_pos := Vector3.ZERO
var _prev_pawn_id := 0
var _player: PlayerController = null
var _prev_hp := -1.0
## Tests read these.
var last_engine := Vector2.ZERO
var impacts := 0


func _ready() -> void:
	if GameSession.weapon_fired.connect(_on_weapon_fired) != OK:
		push_warning("VehicleHaptics: failed to connect weapon_fired")


func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	tick(GameSession.active_pawn, delta)


## One step (the audit drives this directly with its own pawn).
func tick(pawn: Node3D, _delta: float) -> void:
	last_engine = Vector2.ZERO
	if pawn == null or not is_instance_valid(pawn):
		_prev_pawn_id = 0
		return
	_watch_player_hp()
	var vel := Vector3.ZERO
	if pawn is RigidBody3D:
		vel = (pawn as RigidBody3D).linear_velocity
	elif pawn is CharacterBody3D and pawn != GameSession.player:
		vel = (pawn as CharacterBody3D).velocity # planes and helicopters
	else:
		_prev_pawn_id = 0
		return
	var pos := pawn.global_position
	if pawn.get_instance_id() != _prev_pawn_id:
		# Just got in: nothing to compare with yet.
		_prev_pawn_id = pawn.get_instance_id()
		_prev_vel = vel
		_prev_pos = pos
		return
	var speed := vel.length()
	var weak := lerpf(ENGINE_WEAK_IDLE, ENGINE_WEAK_TOP, clampf(speed / ENGINE_TOP_SPEED_MPS, 0.0, 1.0))
	var strong := 0.0
	if pawn.get("wrecked") == true:
		weak = 0.0
	Gamepad.set_engine(weak, strong)
	last_engine = Vector2(weak, strong)
	var dv := (_prev_vel - vel).length()
	if dv >= IMPACT_MIN_DV and pos.distance_to(_prev_pos) < TELEPORT_M:
		var k := clampf((dv - IMPACT_MIN_DV) / (IMPACT_FULL_DV - IMPACT_MIN_DV), 0.0, 1.0)
		Gamepad.pulse(0.3 + 0.4 * k, 0.35 + 0.65 * k, 0.12 + 0.25 * k)
		impacts += 1
	_prev_vel = vel
	_prev_pos = pos


func _watch_player_hp() -> void:
	var p := GameSession.player as PlayerController
	if p != _player:
		_player = p
		_prev_hp = p.hp if p != null else -1.0
		return
	if p == null:
		return
	if _prev_hp >= 0.0 and p.hp < _prev_hp - 0.5:
		Gamepad.pulse(HURT_PULSE.x, HURT_PULSE.y, HURT_PULSE.z)
	_prev_hp = p.hp


func _on_weapon_fired(shooter: Node3D, _weapon_id: StringName, _origin: Vector3) -> void:
	if shooter != null and (shooter == GameSession.player or shooter == GameSession.active_pawn):
		Gamepad.pulse(SHOT_PULSE.x, SHOT_PULSE.y, SHOT_PULSE.z)
