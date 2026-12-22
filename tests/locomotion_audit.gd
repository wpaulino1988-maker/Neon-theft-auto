extends Node3D
## Milestone 2 Tasks 2.1 (and 2.2): the player's walking, measured on the real PlayerController.
## Everything is built in code: floors, kerbs, ledges and the character's skeleton.
## Prints `PASS locomotion_audit: N checks` and exits 0, or `FAIL` lines and exits 1.

const DT := 1.0 / 60.0
const WALK := 1.4
const JOG := 3.2
const SPRINT := 6.0

var _checks := 0
var _fails := 0
var _player: PlayerController
var _rig: CameraRig
var _cmd := PawnInput.new()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		print("FAIL locomotion_audit: ", what)


func _ready() -> void:
	_box(Vector3(0.0, -0.5, 0.0), Vector3(400.0, 1.0, 400.0))
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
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

	GameSession.started = false
	GameSession.camera_rig = null
	GameSession.player = null
	GameSession.set_active_pawn(null)
	_rig.free()
	if _fails == 0:
		print("PASS locomotion_audit: %d checks" % _checks)
	else:
		print("FAIL locomotion_audit: %d of %d checks failed" % [_fails, _checks])
	get_tree().quit(0 if _fails == 0 else 1)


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
