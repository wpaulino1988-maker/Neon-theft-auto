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
## Task 1.13: each kind of vehicle feels different in the hands.
const BIKE_SCALE := 0.65 # a bike's hum is lighter than a car's
const AIR_STRONG := 0.07 # planes and helicopters: a steady low rumble on the heavy motor
const PROP_BUZZ := 0.06 # propeller planes add a buzz on the light motor
const PROP_PLANES := ["prop_plane", "supermarine_spitfire"]
const ROTOR_THROB_HZ := 4.0
const WAVE_MIN_DV := 1.2 # a boat's nose coming down on a wave this hard (m/s, upward) taps the pad
const WAVE_PULSE := Vector3(0.18, 0.3, 0.09)
const TOUCHDOWN_PULSE := Vector3(0.3, 0.55, 0.18)
const KERB_MIN_DVY := 0.85 # crisp light tap for kerbs and suspension bumps
const KERB_COOLDOWN_S := 0.14
const KERB_PULSE := Vector3(0.22, 0.14, 0.055)
const LAND_MIN_VY := -2.0
const BLAST_REACH_M := 48.0
const SLIP_START_MPS := 3.0
const SLIP_FULL_MPS := 12.0

var _prev_vel := Vector3.ZERO
var _prev_pos := Vector3.ZERO
var _prev_pawn_id := 0
var _player: PlayerController = null
var _prev_hp := -1.0
var _prev_on_ground := true
var _kerb_cd := 0.0
var _t := 0.0
## Tests read these.
var last_engine := Vector2.ZERO
var impacts := 0
var wave_hits := 0
var touchdowns := 0


func _ready() -> void:
	if GameSession.weapon_fired.connect(_on_weapon_fired) != OK:
		push_warning("VehicleHaptics: failed to connect weapon_fired")
	if GameSession.crime_committed.connect(_on_crime_committed) != OK:
		push_warning("VehicleHaptics: failed to connect crime_committed")


func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	tick(GameSession.active_pawn, delta)


## One step (the audit drives this directly with its own pawn).
func tick(pawn: Node3D, delta: float) -> void:
	_t += delta
	if _kerb_cd > 0.0:
		_kerb_cd = maxf(0.0, _kerb_cd - delta)
	last_engine = Vector2.ZERO
	if pawn == null or not is_instance_valid(pawn):
		_prev_pawn_id = 0
		return
	_watch_player_hp()
	if pawn.get("wrecked") == true:
		_prev_pawn_id = 0
		return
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
		_prev_on_ground = _on_ground(pawn)
		_kerb_cd = 0.0
		return
	var kind := kind_of(pawn)
	var mix := engine_mix(kind, String(pawn.get("model_id")) if pawn.get("model_id") != null else "", vel.length(), _t)
	if (kind == &"car" or kind == &"bike") and pawn is RigidBody3D and vel.length() > 5.0:
		var local_v := pawn.global_transform.basis.inverse() * vel
		var hb: bool = pawn.get("_handbrake") == true
		var slip := clampf((absf(local_v.x) - SLIP_START_MPS) / (SLIP_FULL_MPS - SLIP_START_MPS), 0.0, 1.0)
		var scrub := maxf(slip, 0.45 if hb else 0.0)
		if scrub > 0.01:
			mix = Vector2(clampf(mix.x + scrub * 0.22, 0.0, 1.0), clampf(mix.y + scrub * 0.14, 0.0, 1.0))
	Gamepad.set_engine(mix.x, mix.y)
	last_engine = mix
	var landed := _on_ground(pawn)
	var touched := pawn is PlaneVehicle and landed and not _prev_on_ground
	if touched:
		Gamepad.pulse(TOUCHDOWN_PULSE.x, TOUCHDOWN_PULSE.y, TOUCHDOWN_PULSE.z) # wheels on the runway
		touchdowns += 1
	_prev_on_ground = landed
	var teleported := pos.distance_to(_prev_pos) >= TELEPORT_M
	var dvy := vel.y - _prev_vel.y
	var dv := (_prev_vel - vel).length()
	if not teleported and pawn is WatercraftVehicle and dvy >= WAVE_MIN_DV and dv < IMPACT_MIN_DV:
		Gamepad.pulse(WAVE_PULSE.x, WAVE_PULSE.y, WAVE_PULSE.z) # the hull slapping a wave
		wave_hits += 1
	if not teleported and not touched:
		if dv >= IMPACT_MIN_DV:
			var k := clampf((dv - IMPACT_MIN_DV) / (IMPACT_FULL_DV - IMPACT_MIN_DV), 0.0, 1.0)
			var is_landing := (kind == &"car" or kind == &"bike") and _prev_vel.y < LAND_MIN_VY and dvy >= 2.0
			var weak := (0.28 + 0.38 * k) if is_landing else (0.3 + 0.4 * k)
			var strong := clampf((0.45 + 0.55 * k) if is_landing else (0.35 + 0.65 * k), 0.0, 1.0)
			Gamepad.pulse(weak, strong, 0.12 + 0.25 * k)
			impacts += 1
		elif (kind == &"car" or kind == &"bike") and absf(dvy) >= KERB_MIN_DVY and _kerb_cd <= 0.0:
			var kt := clampf((absf(dvy) - KERB_MIN_DVY) / 2.2, 0.0, 1.0)
			Gamepad.pulse(lerpf(KERB_PULSE.x, 0.34, kt), lerpf(KERB_PULSE.y, 0.28, kt), KERB_PULSE.z)
			_kerb_cd = KERB_COOLDOWN_S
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


func _on_weapon_fired(shooter: Node3D, weapon_id: StringName, _origin: Vector3) -> void:
	if shooter != null and (shooter == GameSession.player or shooter == GameSession.active_pawn):
		var pulse := _shot_pulse_for(weapon_id)
		Gamepad.pulse(pulse.x, pulse.y, pulse.z)


func _on_crime_committed(kind: StringName, pos: Vector3, _heat: int) -> void:
	if kind != &"explosion":
		return
	var ref: Node3D = GameSession.active_pawn if (GameSession.active_pawn != null and is_instance_valid(GameSession.active_pawn)) else GameSession.player
	if ref == null or not is_instance_valid(ref):
		return
	var near := 1.0 - clampf(ref.global_position.distance_to(pos) / BLAST_REACH_M, 0.0, 1.0)
	if near <= 0.05:
		return
	var k := near * near
	Gamepad.pulse(lerpf(0.18, 0.72, k), lerpf(0.28, 1.0, k), lerpf(0.14, 0.34, near))


static func _shot_pulse_for(weapon_id: StringName) -> Vector3:
	var wid := String(weapon_id)
	if wid == "fists":
		return Vector3(0.22, 0.12, 0.06)
	if wid == "repulsor":
		return Vector3(0.38, 0.30, 0.11)
	if wid == "frag_grenade":
		return Vector3(0.14, 0.06, 0.05)
	var w := WeaponDB.get_weapon(wid)
	var wcls := str(w.get("class", ""))
	var cat := str(w.get("slot_category", "sidearms"))
	match wcls:
		"firearms_revolvers_magnums", "firearms_western_blackpowder":
			return Vector3(0.42, 0.36, 0.11)
		"firearms_machine_pistols_compact", "firearms_smgs_tactical_pdw", "firearms_wwii_smgs_lmgs":
			return Vector3(0.26, 0.14, 0.06)
		"firearms_shotguns_tactical_pump", "firearms_shotguns_exotic_sporting":
			return Vector3(0.55, 0.62, 0.14)
		"firearms_rifles_assault_iconic", "firearms_bullpups_modern_rifles":
			return Vector3(0.34, 0.24, 0.08)
		"firearms_wwii_rifles_bolts", "firearms_battle_rifles_dmrs":
			return Vector3(0.45, 0.42, 0.11)
		"firearms_snipers_modern_heavy":
			return Vector3(0.58, 0.68, 0.15)
		"firearms_lmgs_heavy_machineguns":
			return Vector3(0.36, 0.28, 0.07)
		"firearms_launchers_heavy_ordnance":
			return Vector3(0.65, 0.85, 0.22)
	match cat:
		"shotguns":
			return Vector3(0.55, 0.62, 0.14)
		"rifles":
			return Vector3(0.34, 0.24, 0.08)
		"smgs":
			return Vector3(0.26, 0.14, 0.06)
		"snipers":
			return Vector3(0.58, 0.68, 0.15)
		"heavy":
			return Vector3(0.36, 0.28, 0.07)
		"ordnance":
			return Vector3(0.65, 0.85, 0.22)
	return SHOT_PULSE


static func kind_of(pawn: Node) -> StringName:
	if pawn is BikeVehicle:
		return &"bike"
	if pawn is WatercraftVehicle:
		return &"boat"
	if pawn is HelicopterVehicle:
		return &"heli"
	if pawn is PlaneVehicle:
		return &"plane"
	return &"car"


## Engine rumble (weak, strong) for a kind of vehicle at a speed. t drives the rotor throb.
static func engine_mix(kind: StringName, model_id: String, speed: float, t: float) -> Vector2:
	var weak := lerpf(ENGINE_WEAK_IDLE, ENGINE_WEAK_TOP, clampf(speed / ENGINE_TOP_SPEED_MPS, 0.0, 1.0))
	var strong := 0.0
	match kind:
		&"bike":
			weak *= BIKE_SCALE
		&"plane":
			strong = AIR_STRONG
			if model_id in PROP_PLANES:
				weak += PROP_BUZZ
		&"heli":
			strong = AIR_STRONG * (0.7 + 0.3 * sin(TAU * ROTOR_THROB_HZ * t))
	return Vector2(weak, strong)


func _on_ground(pawn: Node) -> bool:
	if pawn is PlaneVehicle:
		return (pawn as PlaneVehicle).flight.on_ground
	return true
