extends Node3D
## Milestone 2 Tasks 2.1 and 2.2: the player's walking and feet, measured on the real
## PlayerController with Kit’s imported gameplay rig on simulated terrain.
## Prints `PASS locomotion_audit: N checks` and exits 0, or `FAIL` lines and exits 1.

const NeedArt := preload("res://tests/need_art.gd")
const DT := 1.0 / 60.0
const WALK := 1.4
const JOG := 3.2
const SPRINT := 6.0

var _checks := 0
var _fails := 0
var _player: PlayerController
var _rig: CameraRig
var _cmd := PawnInput.new()
var _feet: Array[Dictionary] = [] # right, left: the bone and sole points, filled by _find_feet
var _track: Array[Dictionary] = [] # one entry per tick while _tracking
var _tracking := false


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		print("FAIL locomotion_audit: ", what)


func _ready() -> void:
	# Four times real time with the same 1/60 s step, so the audit takes well under a minute.
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	Engine.max_physics_steps_per_frame = 32
	_box(Vector3(0.0, -0.5, 0.0), Vector3(400.0, 1.0, 400.0))
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_check(_player.get_human_rig().get_meta("model_kind") == "kit47", "main player is Kit at 47")
	_player.set_physics_process(false)
	_rig = CameraRig.new() # not in the tree: only its yaw is used (forward = +Z)
	_rig.yaw = PI
	GameSession.camera_rig = _rig
	GameSession.started = true
	GameSession.paused = false

	await _audit_speeds()
	await _audit_start_and_stop()
	await _audit_turn_around(JOG, false)
	await _audit_turn_around(SPRINT, true)
	await _audit_quarter_turn()
	await _audit_tired_sprint()
	await _audit_kerbs()
	await _audit_jump_and_vault()
	if _find_feet():
		await _audit_feet()
		await _audit_feet_released()
	# Preserve the existing gait phase for the planted-foot measurements.
	await _audit_sprint_parity()

	GameSession.started = false
	GameSession.camera_rig = null
	GameSession.player = null
	GameSession.set_active_pawn(null)
	_rig.free()
	if _fails == 0:
		print("PASS locomotion_audit: %d checks" % _checks)
	else:
		print("FAIL locomotion_audit: %d of %d checks failed" % [_fails, _checks])
	await AuditRun.finish_after_audio(get_tree(), 0 if _fails == 0 else 1)


func _box(center: Vector3, size: Vector3, tilt_x := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.STATIC
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = center
	body.rotation.x = tilt_x
	add_child(body)
	return body


## Puts the player at `pos` facing `yaw`, standing still with full stamina and no input.
func _place(pos: Vector3, yaw := 0.0) -> void:
	_cmd.reset()
	_player.velocity = Vector3.ZERO
	_player.global_position = pos
	_player._facing_yaw = yaw
	_player.get_visual_root().rotation.y = yaw
	_player.heal_full()
	await _tick(20)
	_player.global_position = Vector3(pos.x, _player.global_position.y, pos.z)


func _tick(n := 1) -> void:
	for _i in n:
		await get_tree().physics_frame
		_player.apply_pawn_input(_cmd, DT)


## Stick (or keys) pushed `amount` toward the heading `yaw` (0 = +Z).
func _push(amount: float, yaw := 0.0, sprint := false) -> void:
	_cmd.move_vec = Vector2(-sin(yaw), -cos(yaw)) * amount
	_cmd.sprint = sprint


func _flat_speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


func _facing() -> Vector3:
	return _player.get_visual_root().global_basis.z


## CTRL-001. Synthetic radial inputs and the default bindings, on the same flat
## floor. Hardware travel and button dropout still need a physical controller.
func _audit_sprint_parity() -> void:
	var shift := InputEventKey.new()
	shift.physical_keycode = KEY_SHIFT
	shift.pressed = true
	var l3 := InputEventJoypadButton.new()
	l3.button_index = JOY_BUTTON_LEFT_STICK
	l3.pressed = true
	var keyboard := shift.is_action_pressed(&"sprint")
	var pad := l3.is_action_pressed(&"sprint")
	_check(keyboard and pad, "both Shift and L3 activate the sprint action")
	var reference := 0.0
	for sample: Array in [["Shift", Vector2.UP], ["L3", Vector2.UP], ["L3 diagonal", Vector2(0.6, -0.8)], ["L3 near rim", Vector2(0.0, -0.96)]]:
		var label: String = sample[0]
		var raw: Vector2 = sample[1]
		await _place(Vector3(0.0, 0.1, -60.0))
		var start := _player.global_position
		_cmd.move_vec = raw if label == "Shift" else Gamepad._dz_radial(raw)
		_cmd.sprint = keyboard if label == "Shift" else pad
		var lo := INF
		var hi := 0.0
		for tick in 240:
			await _tick()
			if tick >= 60:
				var speed := _flat_speed()
				lo = minf(lo, speed)
				hi = maxf(hi, speed)
		var travel := (_player.global_position - start).slide(Vector3.UP).length()
		print("CTRL-001 %s radius=%.4f processed=%.4f pace=%.3f..%.3f distance=%.3f stamina=%.2f" % [
			label, raw.length(), _cmd.move_vec.length(), lo, hi, travel, _player.stamina])
		if label == "Shift":
			reference = travel
		_check(absf(_player.stamina - 36.0) < 0.05, label + " drains 64 stamina over four seconds")
		_check(is_equal_approx(LocomotionModel.pace(_cmd.move_vec.length(), false), JOG), label + " is in the full jog band")
		_check(absf(lo - SPRINT) < 0.02 and absf(hi - SPRINT) < 0.02, label + " holds 6 m/s after acceleration")
		_check(absf(travel - reference) < 0.05, label + " travels the same distance as Shift")
	_check(is_equal_approx(LocomotionModel.pace(0.5, true), 0.5 * SPRINT), "half travel keeps analogue sprint")
	_check(is_equal_approx(LocomotionModel.pace(0.9, true), 0.9 * SPRINT), "sprint response holds through 90 percent")


func _audit_speeds() -> void:
	var got := {}
	for gear: Array in [["walk", 0.5, false, WALK], ["jog", 1.0, false, JOG], ["sprint", 1.0, true, SPRINT]]:
		await _place(Vector3(0.0, 0.1, -60.0))
		_push(float(gear[1]), 0.0, bool(gear[2]))
		await _tick(90)
		var from := _player.global_position
		await _tick(60)
		var mps := Vector2(_player.global_position.x - from.x, _player.global_position.z - from.z).length()
		got[gear[0]] = mps
		_check(absf(mps - float(gear[3])) < 0.05, "%s is %.2f m/s, not %.1f" % [gear[0], mps, float(gear[3])])
	print("MEASURE speeds walk=%.2f jog=%.2f sprint=%.2f m/s" % [got["walk"], got["jog"], got["sprint"]])
	# The stick stays analogue: more push is never slower, and a light push is a slow walk.
	var last := 0.0
	var rising := true
	var row := PackedStringArray()
	for i in range(1, 11):
		await _place(Vector3(0.0, 0.1, -60.0))
		_push(i * 0.1)
		await _tick(45)
		var v := _flat_speed()
		row.append("%.2f" % v)
		rising = rising and v >= last - 0.01
		last = v
		if i == 1:
			_check(v > 0.1 and v < WALK * 0.6, "a light push (0.1) gives %.2f m/s, not a slow walk" % v)
	_check(rising, "stick speeds don't rise with the push: %s" % ", ".join(row))
	print("MEASURE stick 0.1..1.0 -> ", ", ".join(row), " m/s")


func _audit_start_and_stop() -> void:
	for yaw: float in [0.0, PI * 0.5, PI]: # ahead, to the side, behind the way the player faces
		await _place(Vector3(0.0, 0.1, 0.0))
		_push(1.0, yaw)
		var t := 0.0
		while _flat_speed() < JOG * 0.98 and t < 2.0:
			await _tick()
			t += DT
		print("MEASURE standstill to jog (heading %.0f deg) %.3f s" % [rad_to_deg(yaw), t])
		_check(t >= 0.25 and t <= 0.35, "standstill to jog takes %.3f s (heading %.0f deg)" % [t, rad_to_deg(yaw)])
	await _place(Vector3(0.0, 0.1, -40.0))
	_push(1.0, 0.0, true)
	await _tick(120)
	var from := _player.global_position
	_push(0.0)
	var stop := 0.0
	while _flat_speed() > 0.05 and stop < 2.0:
		await _tick()
		stop += DT
	var slid := _player.global_position.distance_to(from)
	print("MEASURE stop from sprint %.3f s, %.2f m" % [stop, slid])
	_check(stop < 0.5, "stopping from a sprint takes %.3f s" % stop)
	_check(stop > 0.2, "a sprint stops dead in %.3f s: no weight" % stop)
	await _tick(30)
	_check(_flat_speed() < 0.01, "still creeping after stopping (%.3f m/s)" % _flat_speed())


## Full speed one way, then straight back: brake on the planted foot, stop, turn on it, leave.
func _audit_turn_around(speed: float, sprint: bool) -> void:
	await _place(Vector3(0.0, 0.1, -20.0))
	_push(1.0, 0.0, sprint)
	await _tick(120)
	var from := _player.global_position
	var prev := _player.velocity
	_push(1.0, PI, sprint)
	var planted := false
	var worst_backward := 0.0
	var worst_jerk := 0.0
	var drift := 0.0
	var overshoot := 0.0
	var turned_at := -1.0
	var back_at := -1.0
	var t := 0.0
	while t < 2.0 and (turned_at < 0.0 or back_at < 0.0):
		await _tick()
		t += DT
		var v := _player.velocity
		v.y = 0.0
		planted = planted or v.length() < 0.35
		worst_backward = maxf(worst_backward, -v.dot(_facing()))
		worst_jerk = maxf(worst_jerk, (v - Vector3(prev.x, 0.0, prev.z)).length() / DT)
		prev = v
		drift = maxf(drift, absf(_player.global_position.x - from.x))
		overshoot = maxf(overshoot, _player.global_position.z - from.z)
		if turned_at < 0.0 and _facing().z < -0.97:
			turned_at = t
		if back_at < 0.0 and v.z < -speed * 0.95:
			back_at = t
	print("MEASURE 180 at %.1f m/s: turned %.2f s, back at speed %.2f s, overshoot %.2f m, sliding backward %.2f m/s, peak %.0f m/s2" % [
		speed, turned_at, back_at, overshoot, worst_backward, worst_jerk])
	var tag := "180 at %.1f m/s: " % speed
	_check(planted, tag + "never plants (speed never drops below 0.35 m/s)")
	_check(worst_backward <= 1.2, tag + "slides backward at %.2f m/s while turned away" % worst_backward)
	_check(worst_jerk <= 25.0, tag + "changes speed at %.0f m/s2, which no legs can do" % worst_jerk)
	_check(drift < 0.05, tag + "drifts %.2f m sideways" % drift)
	_check(overshoot < (1.5 if sprint else 0.6), tag + "slides on %.2f m before coming back" % overshoot)
	_check(turned_at > 0.0 and turned_at < (0.8 if sprint else 0.55), tag + "body turned after %.2f s" % turned_at)
	_check(back_at > 0.0 and back_at < (1.2 if sprint else 0.7), tag + "back at speed after %.2f s" % back_at)


## A 90 degree turn at a jog rounds the corner without stopping.
func _audit_quarter_turn() -> void:
	await _place(Vector3(0.0, 0.1, -20.0))
	_push(1.0)
	await _tick(60)
	_push(1.0, PI * 0.5)
	var slowest := INF
	var t := 0.0
	while _player.velocity.x < JOG * 0.95 and t < 2.0:
		await _tick()
		t += DT
		slowest = minf(slowest, _flat_speed())
	print("MEASURE 90 at jog: %.2f s, slowest %.2f m/s" % [t, slowest])
	_check(t < 0.5, "a 90 degree turn at a jog takes %.2f s" % t)
	_check(slowest > JOG * 0.5, "a 90 degree turn at a jog drops to %.2f m/s" % slowest)


## Out of breath: a held sprint key settles to a jog instead of stuttering between the two.
func _audit_tired_sprint() -> void:
	await _place(Vector3(0.0, 0.1, -60.0))
	_player.stamina = 6.0
	_push(1.0, 0.0, true)
	await _tick(60)
	var lo := INF
	var hi := 0.0
	for _i in 30:
		await _tick()
		lo = minf(lo, _flat_speed())
		hi = maxf(hi, _flat_speed())
	print("MEASURE out of breath: %.2f to %.2f m/s" % [lo, hi])
	_check(hi - lo < 0.1 and absf(hi - JOG) < 0.1, "out of breath the pace swings %.2f to %.2f m/s" % [lo, hi])


## Every gear steps up a 0.15 m kerb and climbs a 20% slope without catching.
func _audit_kerbs() -> void:
	var kerb := _box(Vector3(60.0, 0.075, 0.0), Vector3(6.0, 0.15, 12.0))
	for gear: Array in [["walk", 0.5, false, WALK], ["jog", 1.0, false, JOG], ["sprint", 1.0, true, SPRINT]]:
		for yaw: float in [0.0, 0.7]: # square on, and at a slant
			await _place(Vector3(59.0, 0.1, -10.0))
			_push(float(gear[1]), yaw * 0.0, bool(gear[2]))
			while _player.global_position.z < -7.0:
				await _tick()
			_push(float(gear[1]), yaw, bool(gear[2]))
			var t := 0.0
			while _player.global_position.z < -5.0 and t < 4.0:
				await _tick()
				t += DT
			var want := 2.0 / (float(gear[3]) * cos(yaw))
			_check(_player.global_position.y > 0.12 and t < want + 0.35, "%s (heading %.0f deg) onto a 0.15 m kerb: %.2f s for %.2f s of ground, height %.2f" % [
				gear[0], rad_to_deg(yaw), t, want, _player.global_position.y])
	# Off the far side again without a hop, and never over anything that is not a low step.
	_push(0.5)
	await _tick(90)
	await _place(Vector3(59.0, 0.2, 4.0))
	_push(1.0)
	await _tick(60)
	_check(_player.global_position.y < 0.02 and _player.is_on_floor(), "stepping off a 0.15 m kerb ends at height %.2f" % _player.global_position.y)
	kerb.queue_free()
	for shape: Array in [["a 0.4 m wall", Vector3(60.0, 0.2, 3.0), Vector3(6.0, 0.4, 6.0), 0.0], ["a 60 degree bank", Vector3(60.0, 0.0, 6.0), Vector3(6.0, 1.0, 10.0), -PI / 3.0]]:
		var block := _box(shape[1] as Vector3, shape[2] as Vector3, float(shape[3]))
		await _place(Vector3(60.0, 0.1, -8.0))
		_push(1.0, 0.0, true)
		await _tick(180)
		_check(_player.global_position.y < 0.12, "sprinting at %s climbed it to %.2f m" % [shape[0], _player.global_position.y])
		block.queue_free()
		await _tick(2)
	var angle := atan(0.2)
	var ramp := _box(Vector3(90.0, 0.0, 0.0), Vector3(8.0, 1.0, 40.0), -angle)
	for gear: Array in [["walk", 0.5, false, WALK], ["sprint", 1.0, true, SPRINT]]:
		await _place(Vector3(90.0, 1.2, 3.0))
		_push(float(gear[1]), 0.0, bool(gear[2]))
		await _tick(60)
		var from := _player.global_position
		var left_ground := 0
		for _i in 40:
			await _tick()
			left_ground += 0 if _player.is_on_floor() else 1
		var moved := (_player.global_position - from).length() / (40.0 * DT)
		_check(left_ground == 0 and moved > float(gear[3]) * 0.9, "%s up a 20%% slope: %.2f m/s, %d ticks off the ground" % [gear[0], moved, left_ground])
	ramp.queue_free()


func _audit_jump_and_vault() -> void:
	await _place(Vector3(0.0, 0.1, 0.0))
	_push(1.0, 0.0, true)
	await _tick(60)
	_cmd.jump_just_pressed = true
	await _tick()
	_cmd.jump_just_pressed = false
	var top := 0.0
	var from := _player.global_position.z
	var t := 0.0
	while (t < 0.1 or not _player.is_on_floor()) and t < 2.0:
		await _tick()
		t += DT
		top = maxf(top, _player.global_position.y)
	print("MEASURE running jump: %.2f m high, %.2f m long" % [top, _player.global_position.z - from])
	_check(top > 0.9, "a jump rises %.2f m" % top)
	_check(_flat_speed() > SPRINT * 0.9, "landing a running jump leaves %.2f m/s" % _flat_speed())
	# A 2.2 m wall: run at it, jump, jump again to climb.
	var wall := _box(Vector3(-60.0, 1.1, 4.0), Vector3(6.0, 2.2, 4.0))
	await _place(Vector3(-60.0, 0.1, -2.0))
	_push(1.0)
	await _tick(75)
	_cmd.jump_just_pressed = true
	await _tick()
	_cmd.jump_just_pressed = false
	await _tick(6)
	_cmd.jump_just_pressed = true
	await _tick()
	_cmd.jump_just_pressed = false
	var climbing := _player.is_mantling
	await _tick(60)
	_check(climbing and _player.global_position.y > 2.1, "vaulting a 2.2 m wall: climbing %s, height %.2f" % [climbing, _player.global_position.y])
	wall.queue_free()


# --- Task 2.2: feet on the ground --------------------------------------------------------------

## Smoothness limits. A 15 cm kerb taken in a single tick would be 9 m/s; these are about 2 cm
## of hip and 11 cm of swinging foot per tick, only reached for a few ticks at a kerb.
const HIP_SNAP_MPS := 1.35
const FOOT_SNAP_MPS := 6.5
## The jog clip itself bobs the hips 15-20 cm a step and kicks its heels up high.
const FACE_OVERLAP := 0.02 # m, sideways
const RUN_FOOT_TOLERANCE := 0.05
const RUN_HIP_SNAP_MPS := 2.9
const RUN_FOOT_SNAP_MPS := 10.5
const FOOT_TOLERANCE := 0.03
const HEEL_BACK := 0.07 # sole points, metres from the ankle and the ball of the foot
const TOE_AHEAD := 0.088 # forward edge of Kit's rigid sole at 0.208 m


func _find_feet() -> bool:
	var rig := _player.get_human_rig()
	var sk := (rig.get_meta("skel") if rig != null and rig.has_meta("skel") else null) as Skeleton3D
	if sk == null:
		_check(false, "the player has no skeleton")
		return false
	# Sole points from the rest pose, where the soles are flat on the model's ground (y = 0).
	var to_rig := rig.global_transform.affine_inverse() * sk.global_transform
	for side: String in ["r", "l"]:
		var foot := sk.find_bone("foot_" + side)
		if foot < 0:
			_check(false, "missing Kit foot " + side)
			return false
		# Kit has rigid boots. Measure the forefoot on the same bone as the heel.
		var ball := foot
		var ft := to_rig * sk.get_bone_global_rest(foot)
		var bt := ft
		bt.origin.z += 0.12
		_feet.append({"sk": sk, "foot": foot, "ball": ball, "thigh": sk.get_bone_parent(sk.get_bone_parent(foot)),
			"heel_at": ft.affine_inverse() * Vector3(ft.origin.x, 0.0, ft.origin.z - HEEL_BACK),
			"ball_at": ft.affine_inverse() * Vector3(bt.origin.x, 0.0, bt.origin.z),
			"toe_at": ft.affine_inverse() * Vector3(bt.origin.x, 0.0, bt.origin.z + TOE_AHEAD)})
	if sk.skeleton_updated.connect(_on_skeleton) != OK:
		return false
	return true


## The final pose, after every skeleton modifier: what the player sees.
func _on_skeleton() -> void:
	if not _tracking:
		return
	var row := {"tick": Engine.get_physics_frames(), "body": _player.global_position}
	var i := 0
	for f in _feet:
		var sk := f["sk"] as Skeleton3D
		var ft := sk.global_transform * sk.get_bone_global_pose(int(f["foot"]))
		var bt := sk.global_transform * sk.get_bone_global_pose(int(f["ball"]))
		var knee := (sk.global_transform * sk.get_bone_global_pose(sk.get_bone_parent(int(f["foot"])))).origin
		var hip := (sk.global_transform * sk.get_bone_global_pose(int(f["thigh"]))).origin
		var tag := "r" if i == 0 else "l"
		row[tag] = [ft * (f["heel_at"] as Vector3), ft * (f["ball_at"] as Vector3), bt * (f["toe_at"] as Vector3)]
		row["knee_" + tag] = (knee - (hip + ft.origin) * 0.5).dot(_facing())
		row["leg_" + tag] = hip.distance_to(knee) + knee.distance_to(ft.origin)
		row["hip_" + tag] = hip
		i += 1
	if not _track.is_empty() and int(_track[-1]["tick"]) == int(row["tick"]):
		_track[-1] = row
	else:
		_track.append(row)


func _record(ticks: int) -> void:
	_track.clear()
	_tracking = true
	await _tick(ticks)
	await get_tree().physics_frame
	_tracking = false


## `ground` gives the true height at a point, so the test never trusts the game's own rays.
## A foot is planted while its lowest sole point hardly moves in the world; then that point must be within
## 3 cm of the ground. A foot in the air may lift, but no part of it may sink more than 3 cm.
func _judge(what: String, ground: Callable, moving := true, running := false, judge_planted := true) -> void:
	var planted_worst := 0.0
	var sunk_worst := 0.0
	var no_support := 0
	var both := 0
	var planted_ticks := 0
	var skate := 0.0
	var lift := 0.0
	var hip_rate := 0.0
	var foot_rate := 0.0
	var knee_back := 0.0
	var leg_change := 0.0
	var worst_note := ""
	for t in range(1, _track.size()):
		var supported := false
		var near := 0
		for tag: String in ["r", "l"]:
			var now: Array = _track[t][tag]
			var was: Array = _track[t - 1][tag]
			var low := INF
			var low_k := 0
			# A rigid boot can balance on the lip between markers. Sample
			# the full sole at 1 cm intervals against the fixture independently.
			var heel: Vector3 = now[0]
			var toe: Vector3 = now[2]
			if absf(float(ground.call(heel)) - float(ground.call(toe))) > 0.1:
				for sample in range(1, 28):
					var point := heel.lerp(toe, sample / 28.0)
					var gap := point.y - float(ground.call(point))
					if gap < low:
						low = gap
						low_k = 0 if sample < 10 else (1 if sample < 24 else 2)
					if gap < sunk_worst:
						for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
							gap = maxf(gap, point.y - float(ground.call(point + d * FACE_OVERLAP)))
						sunk_worst = minf(sunk_worst, gap)
			for k in 3:
				var p := now[k] as Vector3
				var c := p.y - float(ground.call(p))
				# The toe tip overhanging a kerb counts as over the lower ground.
				if c < sunk_worst:
					# A toe tip a few mm into a kerb's face is not a kerb's height deep.
					for by: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
						c = maxf(c, p.y - float(ground.call(p + by * FACE_OVERLAP)))
					sunk_worst = minf(sunk_worst, c)
					c = p.y - float(ground.call(p))
				if c < low:
					low = c
					low_k = k
			var travel := (now[low_k] as Vector3) - (was[low_k] as Vector3)
			var rate := travel.length() / DT # rising straight up at toe-off is not planted either
			foot_rate = maxf(foot_rate, absf(travel.y) / DT)
			lift = maxf(lift, low)
			if absf(low) <= FOOT_TOLERANCE:
				supported = true
				near += 1
			# A swinging rigid boot can pivot about a nearly stationary tip
			# in midair. Confirm the forefoot is settled too for toe-only support.
			var forefoot_rate := (now[1] as Vector3).distance_to(was[1]) / DT
			if rate < 0.45 and (low_k != 2 or forefoot_rate < 0.45):
				planted_ticks += 1
				skate += rate
				if absf(low) > absf(planted_worst):
					planted_worst = low
					worst_note = "%s foot, tick %d, point %d at %s" % [tag, t, low_k, now[low_k]]
			knee_back = minf(knee_back, float(_track[t]["knee_" + tag]))
			leg_change = maxf(leg_change, absf(float(_track[t]["leg_" + tag]) - float(_track[0]["leg_" + tag])))
			hip_rate = maxf(hip_rate, absf((_track[t]["hip_" + tag] as Vector3).y - (_track[t - 1]["hip_" + tag] as Vector3).y) / DT)
		no_support += 0 if supported else 1
		both += 1 if near == 2 else 0
	var n := maxi(1, _track.size() - 1)
	if OS.get_environment("LOCO_TRACE") == what:
		for t in _track.size():
			print("T %d body %s" % [t, _track[t]["body"]], " hip %.3f r %s l %s" % [(_track[t]["hip_r"] as Vector3).y, _track[t]["r"], _track[t]["l"]])
	print("MEASURE feet %s: planted foot off by at most %.1f cm, deepest point %.1f cm, ticks with no foot down %d of %d, both down %d, lift %.0f cm, skate %.2f m/s, foot %.1f m/s, hip %.2f m/s" % [
		what, planted_worst * 100.0, sunk_worst * 100.0, no_support, n, both, lift * 100.0, skate / maxf(1.0, planted_ticks), foot_rate, hip_rate])
	_check(planted_ticks > n * (0.30 if running else 0.6), "%s: feet planted only %d ticks of %d" % [what, planted_ticks, n])
	if judge_planted:
		_check(absf(planted_worst) <= (RUN_FOOT_TOLERANCE if running else FOOT_TOLERANCE), "%s: a planted foot is %.1f cm off the ground (%s)" % [what, planted_worst * 100.0, worst_note])
	_check(sunk_worst >= -FOOT_TOLERANCE, "%s: a foot sinks %.1f cm into the ground" % [what, -sunk_worst * 100.0])
	# Running has moments in the air, two fifths of the time at most.
	_check(no_support <= n * (0.40 if running else 0.0), "%s: %d of %d ticks with no foot on the ground" % [what, no_support, n])
	_check(knee_back > -0.02, "%s: a knee bends backward %.1f cm" % [what, -knee_back * 100.0])
	_check(leg_change < 0.005, "%s: a leg stretches %.1f cm" % [what, leg_change * 100.0])
	_check(hip_rate < (RUN_HIP_SNAP_MPS if running else HIP_SNAP_MPS), "%s: the hips jump at %.2f m/s" % [what, hip_rate])
	if moving:
		_check(lift > 0.05 and lift < (0.70 if running else 0.43), "%s: the swinging foot lifts %.0f cm" % [what, lift * 100.0])
		_check(skate / maxf(1.0, planted_ticks) < 0.2, "%s: planted feet skate at %.2f m/s" % [what, skate / maxf(1.0, planted_ticks)])
		_check(foot_rate < (RUN_FOOT_SNAP_MPS if running else FOOT_SNAP_MPS), "%s: a foot snaps up or down at %.1f m/s" % [what, foot_rate])
	else:
		_check(both == n, "%s: both feet down only %d of %d ticks" % [what, both, n])


func _audit_feet() -> void:
	var flat := func(_p: Vector3) -> float: return 0.0
	await _place(Vector3(0.0, 0.1, -20.0))
	await _record(30)
	_judge("standing", flat, false)
	_push(0.5)
	await _tick(90)
	await _record(180)
	_judge("walking on the flat", flat)

	for sprint: bool in [false, true]:
		await _place(Vector3(0.0, 0.1, -20.0))
		_push(1.0, 0.0, sprint)
		await _tick(90)
		await _record(120)
		_judge("%s on the flat" % ("sprinting" if sprint else "jogging"), flat, true, true)
	# Along a kerb with one foot up and one down, both ways, then standing there.
	var kerb := _box(Vector3(122.04, 0.075, 0.0), Vector3(4.0, 0.15, 60.0))
	var kerb_y := func(p: Vector3) -> float: return 0.15 if p.x > 120.04 and p.x < 124.04 and absf(p.z) < 30.0 else 0.0
	for yaw: float in [0.0, PI]:
		await _place(Vector3(120.0, 0.3, -10.0 * cos(yaw)), yaw)
		_push(0.5, yaw)
		await _tick(90)
		await _record(180)
		_judge("walking along a kerb, heading %.0f" % rad_to_deg(yaw), kerb_y)
	_push(0.0)
	await _tick(60)
	await _record(30)
	_judge("standing astride a kerb", kerb_y, false)
	# At a slant his boot rolls off the edge of the kerb corner first. Where in the stride that happens
	# depends on Kit's real Walk clip, a made-up one can cut the last cm of the corner for one tick.
	var real_walk := not NeedArt.skip_part("locomotion_audit", "13 checks of the planted foot walking over a kerb at a slant", "res://assets/characters/story/Kit47/play.glb")
	# Up onto it and down off it, square and slanted, from different places in the stride.
	for yaw: float in [PI * 0.5, PI * 0.5 + 0.6]:
		for lead: float in [2.5, 2.6, 2.7, 2.75, 2.85, 2.95, 3.0, 3.1, 3.15, 3.25, 3.35, 3.4, 3.5]:
			await _place(Vector3(120.0 - lead, 0.1, 0.0), PI * 0.5)
			_push(0.5, yaw)
			await _tick(30)
			await _record(420)
			_judge("over a kerb, heading %.0f from %.2f m" % [rad_to_deg(yaw), lead], kerb_y, true, false, real_walk or yaw < 2.0)
		for sprint: bool in [false, true]:
			for lead: float in [2.5, 3.1, 3.7]:
				await _place(Vector3(120.0 - lead, 0.1, 0.0), PI * 0.5)
				_push(1.0, yaw, sprint)
				await _tick(30)
				await _record(150)
				_judge("%s over a kerb, heading %.0f from %.2f m" % ["sprinting" if sprint else "jogging", rad_to_deg(yaw), lead], kerb_y, true, true)
	kerb.queue_free()

	var tilt := atan(0.2)
	var ramp := _box(Vector3(160.0, 0.0, 0.0), Vector3(30.0, 1.0, 60.0), -tilt)
	var ramp_y := func(p: Vector3) -> float: return maxf(0.0, p.z * 0.2 + 0.5 / cos(tilt))
	for way: Array in [["up", 0.0], ["down", PI], ["across", PI * 0.5]]:
		var yaw := float(way[1])
		var start := Vector3(160.0 - 4.0 * sin(yaw), 0.0, 12.0 - 6.0 * cos(yaw))
		start.y = float(ramp_y.call(start)) + 0.2
		await _place(start, yaw)
		_push(0.5, yaw)
		await _tick(90)
		await _record(180)
		_judge("%s a 20%% slope" % way[0], ramp_y)
	_push(0.0)
	await _tick(60)
	await _record(30)
	_judge("standing on a 20% slope", ramp_y, false)
	ramp.queue_free()


## Nothing of the walk stays behind in a seat, and Low leaves the feet alone past 15 m.
func _audit_feet_released() -> void:
	var ik := _player.find_child("FootIK", true, false)
	_check(ik is SkeletonModifier3D, "the player's feet use a SkeletonModifier3D")
	if ik == null:
		return
	var was := SettingsManager.graphics_quality
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	await _place(Vector3(0.0, 0.1, 0.0))
	for row: Array in [["low", 14.0, true], ["low", 16.0, false], ["medium", 40.0, true]]:
		SettingsManager.graphics_quality = str(row[0])
		cam.global_position = _player.global_position + Vector3(0.0, 0.0, float(row[1]))
		await _tick(3)
		_check((ik as SkeletonModifier3D).active == bool(row[2]), "%s at %.0f m: foot IK should be %s" % [row[0], row[1], "on" if row[2] else "off"])
	SettingsManager.graphics_quality = was
	cam.queue_free()
	_push(1.0)
	await _tick(37)
	var bike := VehicleSpawner.spawn(self, "motorcycle_street", _player.global_position + Vector3(3.0, 0.3, 0.0)) as BikeVehicle
	_player.enter_vehicle(bike)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rig := _player.get_human_rig()
	_check(rig.position.length() < 0.001 and absf(rig.rotation.y) < 0.001, "seated, the body keeps the walk's sway %s" % rig.position)
	_check(not (ik as SkeletonModifier3D).active, "seated, the foot IK still runs")
	for f in _feet:
		var sk := f["sk"] as Skeleton3D
		var foot := int(f["foot"])
		# The bike puts his boots flat on its pegs, as they stand at rest (BikeVehicle.fit_rider).
		var boot := (bike.global_transform * bike._lean_transform()).affine_inverse().basis * sk.global_basis * sk.get_bone_global_pose(foot).basis
		var off := boot.get_rotation_quaternion().angle_to(sk.get_bone_global_rest(foot).basis.get_rotation_quaternion())
		_check(off < 0.01, "seated, a boot is %.3f rad off flat on its peg" % off)
	_player.exit_current_vehicle()
	bike.queue_free()
	await _tick(5)
	_check((ik as SkeletonModifier3D).active, "back on foot, the foot IK stays off")
