class_name PedSteps
extends RefCounted
## How calm people walk close by: setting off, walking, coming to rest and turning round without a foot
## sliding over the ground (plan Task 3.4). All of it is captured motion (tools/motion/, step_*). The walk is
## played by the metres covered; the other moves bring along the way their hips go, and while one plays the
## walker moves by exactly that. Each hands over to the next at the moment the legs stand alike. A fright, a
## dodge, a hurry or distance gives the body back to the ordinary gait at once.

const WITHIN_M := 26.0          # only where you can see a foot slide
const OUT_AT_M := 30.0
const GO_ALONG := 0.61          # up to 35 degrees off the walker just sets off and bends his way
const TURNS := {60: 1.05, 120: 2.09, 180: 3.14}
const TURN_BACK := 2.0          # walking, and the goal is this far behind (radians): stop, then turn round
const TURN_RATE := 4.5          # walking round a bend
const CALM_MPS := 2.4
const CLIP_MPS := 1.4           # how fast the moves were walked when they were captured
const STOP_WITHIN_M := 1.25     # never rolls on farther than this
const PAUSE_S := 0.1            # a new goal is picked within a tick: no stop for that
const BLEND_S := 0.2
const LIKE_S := 0.1             # from one move into the next, legs alike
const HELD_UP_S := 0.2          # somebody or something is in the way: the walk takes over

static var enabled := true      # off: as before, to compare
static var _stride := {}        # walk clip of the ordinary gait -> how far the left foot is in front, -1 to 1

var clip: StringName = &""      # what plays: step_stand, step_go, step_turn, step_walk or step_stop
var _lead := "_l"              # which way round he stands: the foot he stopped with
var dir := Vector3.ZERO         # what the walker does this tick
var speed := 0.0
var played := 0                 # tests read this
var _at := 0.0                  # seconds into a move; share of the stride in the walk
var _rate := 1.0
var _from_yaw := 0.0
var _more_turn := 0.0           # on top of the clip's own turn
var _walking := false
var _still_t := 0.0
var _held_t := 0.0
var _was := Vector3.INF
var _way: Array = []


## Before the walker moves. True: he moves by `dir` and `speed`, already turned; false: he moves as he was told.
func run(a: PedestrianAgent, want: Vector3, want_speed: float, far: float, dt: float) -> bool:
	# The scene owns the standing clip after arrival.
	if a._activity != null and a._activity.kind == &"city_night" and a._activity.arrived():
		return false
	if clip != &"" and BodyMotion.playing(a._visual) != clip:
		clip = &"" # somebody else took the body over
	var goes := want.length_squared() > 0.01 and want_speed > 0.3
	if not enabled or far > (WITHIN_M if clip == &"" else OUT_AT_M) or not _calm(a, want_speed):
		drop(a)
		_walking = goes
		return false
	if clip != &"" and not _is_walk() and not _is_stand():
		return _go_on(a, goes, want_speed, dt)
	var off := angle_difference(a.rotation.y, atan2(want.x, want.z)) if goes else 0.0
	if not _walking:
		if not goes:
			if a.hold_pose.is_empty() and a.hold._seat_key == null and a.hold._sit <= 0.0:
				_stand(a, 0.35)
			elif clip != &"":
				_rest(a)
			return false
		_walking = true
		_still_t = 0.0
		if a.hold._sit <= 0.0 and _set_off(a, off, want_speed):
			return _go_on(a, true, want_speed, dt)
	if goes and absf(off) < TURN_BACK:
		_still_t = 0.0
		if clip == &"":
			_walk_from(a, _spread_now(a), BLEND_S)
		if clip == &"":
			return false
		a.rotation.y = lerp_angle(a.rotation.y, atan2(want.x, want.z), minf(1.0, TURN_RATE * dt))
		dir = Vector3(sin(a.rotation.y), 0.0, cos(a.rotation.y))
		speed = want_speed
		return true
	_still_t += dt
	if not goes and _still_t < PAUSE_S and a._cross_phase != PedCrossing.Phase.WAIT:
		dir = Vector3(sin(a.rotation.y), 0.0, cos(a.rotation.y))
		speed = minf(Vector2(a.velocity.x, a.velocity.z).length(), CALM_MPS)
		return true
	_walking = false
	if a.hold._seat_key == null and _pull_up(a):
		return _go_on(a, false, want_speed, dt)
	_stand(a, 0.3)
	return false


func _is_walk() -> bool:
	return clip == &"step_walk_m" or clip == &"step_walk_f"


func _is_stand() -> bool:
	return String(clip).begins_with("step_stand")


## Standing about, weight on both feet, in the stance the last step left.
func _stand(a: PedestrianAgent, blend: float) -> void:
	if _is_stand():
		return
	var still := StringName("step_stand_%s%s" % ["f" if a._female else "m", _lead])
	if BodyMotion.play(a._visual, still, blend, 0.0, fposmod(a._phase / TAU, 1.0)):
		clip = still
		_at = fposmod(a._phase / TAU, 1.0)
	else:
		_rest(a)


func _calm(a: PedestrianAgent, want_speed: float) -> bool:
	return want_speed <= CALM_MPS and a._state == PedestrianAgent.PedState.PATROL and a._flee_timer <= 0.0 and a._dodge_timer <= 0.0 \
			and a._reaction_left <= 0.0 and a._visual != null


func _set_off(a: PedestrianAgent, off: float, want_speed: float) -> bool:
	var side := "_l" if off >= 0.0 else "_r"
	var move := "step_go"
	var own := 0.0
	if absf(off) > GO_ALONG:
		var best := 60
		for deg: int in TURNS:
			if absf(absf(off) - float(TURNS[deg])) < absf(absf(off) - float(TURNS[best])):
				best = deg
		move = "step_turn%d" % best
		own = float(TURNS[best]) * signf(off)
	else:
		side = _lead
	return _begin(a, StringName(move + side), 0.0, off - own, want_speed)


## Comes to rest from wherever the stride is: the foot in the air lands, the other one closes.
func _pull_up(a: PedestrianAgent) -> bool:
	var now := Vector2(a.velocity.x, a.velocity.z).length()
	if now < 0.5:
		return false
	var stand := _spread_now(a)
	var falling := stand.y < 0.0 # the right foot swings forward
	var move := &"step_stop_l" if falling else &"step_stop_r"
	var c := BodyMotion.clip_data(move)
	if c.is_empty():
		return false
	var spread: Array = c["spread"]
	var way: Array = c["way"]
	var key := 0
	var gap := INF
	for i in spread.size() / 2: # the swing is the first half of the move
		if (float(spread[i + 1]) < float(spread[i])) == falling and absf(float(spread[i]) - stand.x) < gap:
			gap = absf(float(spread[i]) - stand.x)
			key = i
	# Never onto the road, nor far past the place he meant to stop at: then he lands a step later in the move.
	var leg := _leg(a)
	var ahead := Vector3(sin(a.rotation.y), 0.0, cos(a.rotation.y))
	var room := STOP_WITHIN_M
	while room > 0.25 and WorldRegistry.is_point_on_road(a.global_position + ahead * room, 0.1):
		room -= 0.2
	while key < way.size() - 2 and (float(way[-1][1]) - float(way[key][1])) * leg > room:
		key += 1
	_lead = "_l" if falling else "_r"
	return _begin(a, move, float(key) / (spread.size() - 1), 0.0, now)


func _begin(a: PedestrianAgent, move: StringName, from: float, more_turn: float, want_speed: float) -> bool:
	_rate = clampf(want_speed / CLIP_MPS, 0.85, 1.4)
	if not BodyMotion.play(a._visual, move, LIKE_S if _is_walk() or _is_stand() else BLEND_S, 0.0, from):
		return false
	clip = move
	played += 1
	_way = BodyMotion.clip_data(move)["way"]
	_at = from * BodyMotion.length(move)
	_from_yaw = a.rotation.y - _spot(_at).z
	_more_turn = more_turn
	_held_t = 0.0
	_was = Vector3.INF
	return true


func _go_on(a: PedestrianAgent, goes: bool, want_speed: float, dt: float) -> bool:
	var stops := String(clip).begins_with("step_stop")
	var length := BodyMotion.length(clip)
	# Held up: he moved much less than his feet did.
	if _was.is_finite() and speed > 0.4:
		var moved := Vector2(a.global_position.x - _was.x, a.global_position.z - _was.z).length()
		_held_t = _held_t + dt if moved < speed * dt * 0.4 else 0.0
	if _held_t > HELD_UP_S or stops == goes and (not stops or _at < length * 0.5): # or he changed his mind
		_finish(a, goes)
		return false
	_was = a.global_position
	var before := _spot(_at)
	_at = minf(length, _at + dt * _rate)
	var now := _spot(_at)
	var more := _more_turn * smoothstep(0.15, 0.85, _at / length)
	a.rotation.y = _from_yaw + now.z + more
	var move := Basis(Vector3.UP, _from_yaw + more) * Vector3(now.x - before.x, 0.0, now.y - before.y) * _leg(a)
	speed = move.length() / maxf(dt, 0.001)
	dir = move.normalized() if speed > 0.001 else Vector3.ZERO
	if _at >= length:
		_finish(a, not stops)
	return true


## From a move into the walk, or into standing.
func _finish(a: PedestrianAgent, walks: bool) -> void:
	_walking = walks
	if walks:
		var spread: Array = BodyMotion.clip_data(clip)["spread"]
		var key := clampi(int(_at * float(BodyMotion.data()["fps"])), 1, spread.size() - 1)
		_walk_from(a, Vector2(spread[key], float(spread[key]) - float(spread[key - 1])), LIKE_S)
	elif a.hold_pose.is_empty():
		_stand(a, BLEND_S)
	else:
		_rest(a)


func _rest(a: PedestrianAgent) -> void:
	if clip == &"":
		return
	clip = &""
	BodyMotion.stop(a._visual)
	Human.settle_gait(a._visual, a.hold_pose if not a.hold_pose.is_empty() else Human.Gaits.IDLE_LOOP, 0.0, 0.0)


## stand.x: the left foot in front, in leg lengths; stand.y: above 0 it's on its way forward.
func _walk_from(a: PedestrianAgent, stand: Vector2, blend: float) -> void:
	var walk := &"step_walk_f" if a._female else &"step_walk_m"
	var c := BodyMotion.clip_data(walk)
	if c.is_empty():
		drop(a)
		return
	var spread: Array = c["spread"]
	var n := spread.size() - 1
	var best := 0
	var gap := INF
	for i in n:
		if (float(spread[i + 1]) > float(spread[i])) == (stand.y > 0.0) and absf(float(spread[i]) - stand.x) < gap:
			gap = absf(float(spread[i]) - stand.x)
			best = i
	if BodyMotion.play(a._visual, walk, blend, 0.0, float(best) / n):
		clip = walk
		_at = float(best) / n
	else:
		clip = &""


func _spread_now(a: PedestrianAgent) -> Vector2:
	if _is_walk():
		var spread: Array = BodyMotion.clip_data(clip)["spread"]
		var i := int(_at * (spread.size() - 1)) % (spread.size() - 1)
		return Vector2(spread[i], float(spread[i + 1]) - float(spread[i]))
	var row := stride(Human.Gaits.WALK_FORMAL_LOOP if a._formal_walk else Human.Gaits.WALK_LOOP)
	var j := int(a._phase / TAU * row.size()) % row.size()
	return Vector2(row[j], row[(j + 1) % row.size()] - row[j]) * 0.72


## Gives the body back at once (a fright, a hit, too far away).
func drop(a: PedestrianAgent, ease := true) -> void:
	if clip == &"":
		return
	if _is_walk():
		var now := _spread_now(a)
		a._phase = phase_like(Human.Gaits.WALK_FORMAL_LOOP if a._formal_walk else Human.Gaits.WALK_LOOP, now.x, now.y > 0.0)
	clip = &""
	if a._visual != null:
		BodyMotion.stop(a._visual, ease)


## The body this tick, after he moved `went` metres. False: the ordinary gait has it.
func show(a: PedestrianAgent, went: float, dt: float) -> bool:
	if clip == &"" or BodyMotion.playing(a._visual) != clip:
		return false
	if _is_walk():
		_at = fposmod(_at + went / (float(BodyMotion.clip_data(clip)["stride"]) * _leg(a)), 1.0)
		BodyMotion.show_at(a._visual, _at, dt)
	elif _is_stand():
		_at = fposmod(_at + dt / BodyMotion.length(clip), 1.0)
		BodyMotion.show_at(a._visual, _at, dt)
	else:
		BodyMotion.show_at(a._visual, _at / BodyMotion.length(clip), dt)
	return true


func _spot(at: float) -> Vector3:
	var f := clampf(at * float(BodyMotion.data()["fps"]), 0.0, _way.size() - 1.0)
	var i := int(f)
	var p: Array = _way[i]
	var q: Array = _way[mini(i + 1, _way.size() - 1)]
	return Vector3(p[0], p[1], p[2]).lerp(Vector3(q[0], q[1], q[2]), f - i)


static func _leg(a: PedestrianAgent) -> float:
	return BodyMotion.leg_length(a._visual) * a._visual.global_basis.get_scale().y


## How far the left foot is in front of the right through a stride of the ordinary gait, -1 to 1.
static func stride(walk: Array) -> PackedFloat32Array:
	var key := walk.hash()
	if not _stride.has(key):
		var row := PackedFloat32Array()
		var top := 0.01
		for p: Array in walk: # knees 0 and 1, hips 4 and 5, right side first; a leg forward is negative
			var x := (sin(p[4]) + sin(float(p[4]) + float(p[0]))) - (sin(p[5]) + sin(float(p[5]) + float(p[1])))
			row.append(x)
			top = maxf(top, absf(x))
		for i in row.size():
			row[i] /= top
		_stride[key] = row
	return _stride[key]


## The moment of that stride with the feet this far apart (in leg lengths), the left one coming or going.
static func phase_like(walk: Array, spread: float, left_comes: bool) -> float:
	var row := stride(walk)
	var want := clampf(spread / 0.72, -0.98, 0.98)
	var best := 0
	var gap := INF
	for i in row.size():
		if (row[(i + 1) % row.size()] > row[i]) == left_comes and absf(row[i] - want) < gap:
			gap = absf(row[i] - want)
			best = i
	return TAU * best / row.size()
