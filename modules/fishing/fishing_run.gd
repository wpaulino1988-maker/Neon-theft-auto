class_name FishingRun
extends RefCounted
## One line in the water, from winding up to the catch in your hands: Will's pick, 2026-12-23, "tug
## of war with controller rumble". Only the rules: no scene, no pad, so a test can play it.
## pull is the right trigger (0 to 1), lean the left stick (-1 left, 1 right).

const IDLE := &"idle"
const WIND := &"wind" # holding the trigger to swing back
const FLY := &"fly"
const WAIT := &"wait"
const BITE := &"bite" # the one hard thump
const FIGHT := &"fight"
const LANDED := &"landed"
const LOST := &"lost"

const WIND_S := 1.1 # to the furthest throw; holding on swings back down again
const CAST_NEAR := 7.0
const CAST_FAR := 24.0
const BITE_SOONEST := 5.0
const BITE_LATEST := 18.0
const STRIKE_S := 0.9 # how long the thump can be answered
const NIBBLE_S := 0.45 # pulling this soon after a tap scares it off
const SNAP_S := 1.2 # how long the line sings before it goes
const SPOOL_EXTRA := 16.0 # metres of line behind the cast
const TURTLE_S := 2.6 # how long you hold on to something nobody can hold

var rng := RandomNumberGenerator.new()
var state: StringName = IDLE
var state_t := 0.0
var why := "" # early, missed, snapped, spooled, turtle
var power := 0.0
var cast_m := 0.0
var line_m := 0.0 # line still out during the fight
var strain := 0.0
var running := false # the fish is taking line
var run_side := 0.0 # where it runs: -1 left, 1 right
var phase_t := 0.0
var nibbles_done := 0
var strength := 0.4 # 0 a minnow, 1 the biggest fish there is
var bait_pull := 0.0 # 0 to 1: better bait, shorter wait
var turtle := false # nothing you do helps
var line_hold := 0.0 # 0 to 1: a better rod, a line that takes more
## One-tick events for sound and rumble: tap, bite, run, snap, plop, landed.
var events: Array[StringName] = []

static var test_strength := -1.0 # tests set the fish

var _bite_at := 0.0
var _taps: Array[float] = []
var _phase_len := 0.0
var _over_t := 0.0
var _held := false


func start() -> void:
	state = WIND
	state_t = 0.0
	power = 0.0
	why = ""
	turtle = false


func over() -> bool:
	return state == LANDED or state == LOST or state == IDLE


func step(dt: float, pull: float, lean: float) -> void:
	events.clear()
	if over():
		return
	state_t += dt
	var pressed := pull > 0.35 and not _held
	_held = pull > 0.2 if _held else pull > 0.35
	match state:
		WIND:
			if _held:
				power = pingpong(state_t / WIND_S, 1.0)
			elif state_t > 0.05 and power > 0.0:
				cast_m = lerpf(CAST_NEAR, CAST_FAR, power)
				_go(FLY)
			else:
				state_t = 0.0 # not pulled yet
		FLY:
			if state_t >= 0.45 + cast_m * 0.03:
				_settle()
		WAIT:
			_wait(pressed)
		BITE:
			if pressed:
				_hook()
			elif state_t > STRIKE_S:
				_lose("missed")
		FIGHT:
			_fight(dt, clampf(pull, 0.0, 1.0), clampf(lean, -1.0, 1.0))


func _go(s: StringName) -> void:
	state = s
	state_t = 0.0


func _lose(reason: String) -> void:
	why = reason
	_go(LOST)


func _settle() -> void:
	events.append(&"plop")
	_bite_at = rng.randf_range(BITE_SOONEST, BITE_LATEST) * lerpf(1.0, 0.6, bait_pull)
	_bite_at = maxf(_bite_at, BITE_SOONEST * 0.8)
	_taps.clear()
	nibbles_done = 0
	# None to three teasing taps, never on top of each other or of the bite.
	var at := rng.randf_range(1.4, 3.2)
	for i in rng.randi_range(0, 3):
		if at > _bite_at - 1.0:
			break
		_taps.append(at)
		at += rng.randf_range(1.2, 4.0)
	_go(WAIT)


func _wait(pressed: bool) -> void:
	if not _taps.is_empty() and state_t >= _taps[0]:
		_taps.pop_front()
		nibbles_done += 1
		events.append(&"tap")
	if pressed:
		_lose("early")
	elif state_t >= _bite_at:
		events.append(&"bite")
		_go(BITE)


func _hook() -> void:
	if test_strength >= 0.0:
		strength = test_strength
	line_m = cast_m
	strain = 0.25
	_over_t = 0.0
	running = false
	phase_t = 0.0
	_phase_len = rng.randf_range(1.2, 2.2)
	_go(FIGHT)


func _fight(dt: float, pull: float, lean: float) -> void:
	phase_t += dt
	if turtle:
		if not running:
			running = true
			run_side = 1.0
			events.append(&"run")
		line_m += 5.0 * dt
		strain = minf(1.0, strain + 0.5 * dt)
		if state_t >= TURTLE_S:
			_lose("turtle")
		return
	if phase_t >= _phase_len:
		running = not running
		phase_t = 0.0
		if running:
			run_side = -1.0 if rng.randf() < 0.5 else 1.0
			_phase_len = rng.randf_range(0.7, 1.2) + strength * 1.2
			events.append(&"run")
		else:
			_phase_len = rng.randf_range(1.8, 3.6) - strength * 0.5
	var tough := lerpf(1.0, 0.7, line_hold)
	if running:
		# Lean against it: it takes less line and the line sings less. Pulling now is what snaps it.
		var against := clampf(-lean * run_side, 0.0, 1.0)
		var with_it := clampf(lean * run_side, 0.0, 1.0)
		line_m += (0.7 + strength * 1.6) * (1.0 - 0.55 * against) * dt
		strain += ((0.04 + strength * 1.3) * pull + 0.30 * strength * (1.0 - against) + 0.25 * with_it) * tough * dt
		strain -= (0.30 + 0.35 * against) * (1.0 - pull) * dt
	else:
		line_m -= (2.1 - strength * 0.3) * pull * dt
		# Steady reeling settles at a steady strain; letting go eases it.
		strain = move_toward(strain, (0.30 + 0.45 * strength) * pull * tough, (0.30 if pull > 0.3 else 0.60) * dt)
	strain = clampf(strain, 0.0, 1.15)
	_over_t = _over_t + dt if strain >= 1.0 else maxf(0.0, _over_t - dt * 2.0)
	if _over_t >= SNAP_S:
		events.append(&"snap")
		_lose("snapped")
	elif line_m > cast_m + SPOOL_EXTRA:
		_lose("spooled")
	elif line_m <= 0.6:
		events.append(&"landed")
		_go(LANDED)


## What the pad should do right now, [weak, strong]: strain hums, a run drags. Taps and thumps are events.
func hum() -> Vector2:
	if state != FIGHT:
		return Vector2.ZERO
	return Vector2(clampf(strain * 0.7, 0.0, 0.8) if strain > 0.25 else 0.0, (0.15 + 0.35 * strength) if running else 0.0)
