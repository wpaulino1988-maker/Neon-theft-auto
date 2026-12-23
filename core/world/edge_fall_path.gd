class_name EdgeFallPath
extends RefCounted
## Where the boat is at each moment of a fall off the edge of the world. Worked out in full at the
## lip from its real speed and heading, then played back.
## Slow: teeters, tips, slides off. Medium: rides over the lip and falls. Flat out: a true arc,
## the first 60 m in slow motion, which is the leap on the bill.

const STEP := 1.0 / 120.0
const FALL_MPS := 35.0 # falls no faster than this, or the set goes by in a blur
const SPREAD_S := 1.5 # outward speed dies away over about this once past SCORE_DROP_M
const LENGTH := {EdgeMath.Ending.SLOW: 8.0, EdgeMath.Ending.MEDIUM: 10.0, EdgeMath.Ending.FLAT_OUT: 14.0}
const TEETER_S := 3.0
const TIP_S := 1.0
const ROCKS: Array[float] = [6.0, 10.0, 16.0] # degrees nose down, a second each
const LEAP_S := 6.0
const MEDIUM_MIN_OUT := 16.0 # m/s; slower than this drops through the curve of the lip
## The waterfall's face, measured from the model: metres out from the lip, height of the water.
const FACE: Array[Vector2] = [Vector2(0, 0), Vector2(4, -0.4), Vector2(10, -1.8), Vector2(16, -4), Vector2(21, -8),
	Vector2(25, -14), Vector2(27, -25), Vector2(30, -40), Vector2(34, -60), Vector2(39, -80), Vector2(43, -120),
	Vector2(56, -160), Vector2(65, -232), Vector2(66, -10000)]

var ending: EdgeMath.Ending
var _start: Transform3D
var _out: Vector3
var _tip_axis: Vector3
var _points := PackedVector3Array() # from the start, one per STEP of falling time
var _lead := 0.0 # how far inside the lip it starts
var _drop_s := 0.0 # falling time to SCORE_DROP_M


func _init(which: EdgeMath.Ending, start: Transform3D, vel: Vector3, out_dir: Vector3, lead := 0.0) -> void:
	ending = which
	_start = start
	_out = out_dir
	_lead = lead
	_tip_axis = Vector3.UP.cross(out_dir)
	var v_out := vel.dot(out_dir)
	var side := Vector3(vel.x, 0.0, vel.z) - out_dir * v_out
	var up := vel.y
	if which == EdgeMath.Ending.SLOW:
		v_out = 2.0
		side = Vector3.ZERO
		up = 0.0
	elif which == EdgeMath.Ending.MEDIUM:
		up = minf(up, 2.0)
	_drop_s = EdgeMath.drop_time(up)
	_run(v_out, side, up)


## Height of the water `off` metres out from the lip.
static func face_y(off: float) -> float:
	if off <= 0.0:
		return 0.0
	for i in range(1, FACE.size()):
		if off <= FACE[i].x:
			return remap(off, FACE[i - 1].x, FACE[i].x, FACE[i - 1].y, FACE[i].y)
	return -10000.0


func duration() -> float:
	return LENGTH[ending]


func at(t: float) -> Transform3D:
	var tt := clampf(t, 0.0, duration())
	var f := _fall_time(tt) / STEP
	var i := clampi(int(f), 0, _points.size() - 1)
	var p := _points[i].lerp(_points[mini(i + 1, _points.size() - 1)], clampf(f - float(i), 0.0, 1.0))
	var turn := Basis(_tip_axis, deg_to_rad(_nose_down(tt))) * Basis(_out, deg_to_rad(_roll(tt)))
	return Transform3D(turn * _start.basis, _start.origin + p)


func depth(t: float) -> float:
	return _start.origin.y - at(t).origin.y


## 0 under the ordinary sky, 1 among the stars. A slow boat never gets that far.
func space(t: float) -> float:
	return 0.0 if ending == EdgeMath.Ending.SLOW else smoothstep(20.0, 95.0, depth(t))


func _run(v_out: float, side: Vector3, up: float) -> void:
	var off := 0.0
	var y := 0.0
	var vy := up
	var across := Vector3.ZERO
	var t := 0.0
	_points.append(Vector3.ZERO)
	while t < _fall_time(duration()) + STEP:
		t += STEP
		match ending:
			EdgeMath.Ending.SLOW:
				v_out = move_toward(v_out, 13.0, 9.0 * STEP)
			EdgeMath.Ending.MEDIUM:
				if v_out < MEDIUM_MIN_OUT and t < 3.0:
					v_out = move_toward(v_out, MEDIUM_MIN_OUT, 8.0 * STEP)
		if t > _drop_s and ending != EdgeMath.Ending.SLOW:
			v_out *= exp(-STEP / SPREAD_S)
			side *= exp(-STEP / SPREAD_S)
			vy = lerpf(vy, -FALL_MPS, 1.0 - exp(-STEP))
			y += vy * STEP
		else:
			y += vy * STEP - 0.5 * EdgeMath.G * STEP * STEP
			vy -= EdgeMath.G * STEP
		off += v_out * STEP
		across += side * STEP
		var water := face_y(off - _lead)
		if y < water: # still on the curve of the lip: ride it
			vy = maxf(vy, (water - _points[_points.size() - 1].y) / STEP)
			y = water
		_points.append(_out * off + across + Vector3.UP * y)


## How long the boat has been falling, `t` seconds in: slow motion and the teeter come from here.
func _fall_time(t: float) -> float:
	match ending:
		EdgeMath.Ending.SLOW:
			return maxf(0.0, t - TEETER_S)
		EdgeMath.Ending.FLAT_OUT:
			if t <= LEAP_S:
				return t * _drop_s / LEAP_S
			var s := t - LEAP_S
			var rate := _drop_s / LEAP_S # back up to full speed over a second
			return _drop_s + (rate * s + (1.0 - rate) * s * s * 0.5 if s < 1.0 else (rate + 1.0) * 0.5 + s - 1.0)
	return t


func _nose_down(t: float) -> float:
	match ending:
		EdgeMath.Ending.SLOW:
			if t < TEETER_S:
				return ROCKS[mini(int(t), ROCKS.size() - 1)] * sin(PI * fmod(t, 1.0))
			return 70.0 * smoothstep(0.0, TIP_S * 1.6, t - TEETER_S)
		EdgeMath.Ending.MEDIUM:
			return 38.0 * smoothstep(0.2, 2.6, t) + 22.0 * maxf(0.0, t - 3.0)
	return -7.0 * sin(PI * clampf(t / LEAP_S, 0.0, 1.0)) + 40.0 * smoothstep(LEAP_S - 1.0, LEAP_S + 2.0, t) + 14.0 * maxf(0.0, t - LEAP_S - 1.0)


func _roll(t: float) -> float:
	if ending == EdgeMath.Ending.SLOW:
		return 0.0
	return 12.0 * maxf(0.0, t - (3.0 if ending == EdgeMath.Ending.MEDIUM else LEAP_S + 1.0))
