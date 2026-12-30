class_name PlayerSwimHelper
extends RefCounted
## Swimming, driven directly from PlayerController._physics_process: how the player moves through the
## water, and how the body looks doing it. The body plays recorded strokes (BodyMotion): treading
## water, breaststroke when slow or under water, front crawl, and a fast crawl with sprint held.
## In water shallower than the chest it wades with the ordinary walk.

const CLIPS: Array[StringName] = [&"swim_tread", &"swim_crawl", &"swim_breast", &"climb_out"]
const FLOAT_M := 1.25 # the feet hang this far under the surface
const WADE_M := 1.0 # shallower than this the feet are on the ground
const WADE_MARGIN_M := 0.08
const SLOW_MPS := 3.4 # the stick pushed less than about two thirds: breaststroke
const TREAD_MPS := 0.7
const BLEND_S := 0.45
const CLIMB_S := 1.15
const DIVE_PITCH := 1.0 # radians, head down
const CRAWL_PITCH := -0.17 # chest a little up: the face stays out of the water
const TURN_LEAN := 0.32

var wading := false
var _offset := 0.0 # of the body from the feet, metres
var _pitch := 0.0
var _lean := 0.0
var _last_yaw := 0.0
var _climbing := false


func step(player: PlayerController, dt: float, surface_y: float, cmd: PawnInput, move_dir: Vector3, mantle_helper: PlayerMantleHelper) -> void:
	var speed: float = PlayerController.SWIM_SPRINT_SPEED if cmd.sprint else PlayerController.SWIM_SPEED
	player.velocity.x = lerpf(player.velocity.x, move_dir.x * speed, minf(1.0, 5.5 * dt))
	player.velocity.z = lerpf(player.velocity.z, move_dir.z * speed, minf(1.0, 5.5 * dt))

	# Buoyancy toward surface_y - 1.25 (head above water); Space to climb out onto shore/docks
	var target_y: float = surface_y - FLOAT_M
	var y_err: float = target_y - player.global_position.y
	player.velocity.y = clampf(y_err * 6.0, -3.5, 4.5)
	if cmd.jump_pressed:
		if mantle_helper != null and mantle_helper.try_start_mantle(player, player._facing_yaw, CLIMB_S if BodyMotion.has_clip(&"climb_out") else 0.0):
			player.is_mantling = mantle_helper.is_mantling
			_climbing = BodyMotion.play(player._human_rig, &"climb_out", 0.2, 0.0, 0.0)
			return
		player.velocity.y = 4.2
	elif cmd.crouch_pressed:
		player.velocity.y = -3.4

	if move_dir.length_squared() > 0.01:
		player._facing_yaw = lerp_angle(player._facing_yaw, atan2(move_dir.x, move_dir.z), minf(1.0, 8.0 * dt))
		if player._visual_root != null:
			player._visual_root.rotation.y = player._facing_yaw

	player.move_and_slide()
	_show(player, dt, surface_y, cmd)


func _show(player: PlayerController, dt: float, surface_y: float, cmd: PawnInput) -> void:
	var rig := player._human_rig
	if rig == null or not rig.visible:
		return
	var deep := surface_y - player.global_position.y
	wading = player.is_on_floor() and deep < WADE_M + (WADE_MARGIN_M if wading else -WADE_MARGIN_M)
	if wading:
		stand(player, dt)
		player._animate_walk(dt)
		BodyMotion.ease_back(rig, dt)
		return
	player._release_gait()
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	var under := deep > FLOAT_M + 0.45
	var clip := &"swim_tread"
	var rate := 1.4
	if flat > TREAD_MPS or under and cmd.crouch_pressed:
		if under or flat < SLOW_MPS:
			clip = &"swim_breast"
			rate = clampf(0.75 + flat * 0.14, 0.8, 1.35)
		else:
			clip = &"swim_crawl"
			rate = clampf(0.55 + flat * 0.165, 0.9, 1.75)
	if not BodyMotion.play(rig, clip, BLEND_S, rate):
		player._walk_phase += (flat + 1.2) * dt * 1.1
		Human.animate(rig, player._walk_phase, true)
		return
	BodyMotion.advance(rig, dt)
	# Along the way it goes: head down in a dive, up again after it, and leaning into a turn.
	var pitch := clampf(-player.velocity.y / maxf(flat, 1.5), -0.5, DIVE_PITCH) if under or cmd.crouch_pressed else (CRAWL_PITCH if clip == &"swim_crawl" else 0.0)
	# Kit has a single spine and no neck joint. Raise the shoulders around
	# the hips during surface breaststroke without changing dive controls.
	if clip == &"swim_breast" and not under and not cmd.crouch_pressed:
		pitch = -0.28
	var turn := wrapf(player._facing_yaw - _last_yaw, -PI, PI) / maxf(dt, 0.001)
	_last_yaw = player._facing_yaw
	var lean := clampf(turn * 0.16, -TURN_LEAN, TURN_LEAN) if clip != &"swim_tread" else 0.0
	_pitch = lerpf(_pitch, pitch, minf(1.0, 5.0 * dt))
	_lean = lerpf(_lean, lean, minf(1.0, 4.0 * dt))
	# The waves carry the body: only what is seen, the feet keep to the flat level.
	var wave := WorldRegistry.get_water_height_at(player.global_position + Vector3.UP) - surface_y
	# Over a shoal the ground holds the feet higher than they would hang.
	var lift := minf(deep, FLOAT_M) + BodyMotion.float_height(rig, clip) + (wave if is_finite(wave) else 0.0)
	if clip == &"swim_tread":
		lift += 0.08
	_offset = lerpf(_offset, lift, minf(1.0, 6.0 * dt))
	_place(rig)


## Turns around the hips, not around the feet.
func _place(rig: Node3D) -> void:
	var hips := Vector3.UP * BodyMotion.leg_length(rig)
	rig.rotation = Vector3(_pitch, 0.0, -_lean)
	rig.position = Vector3.UP * _offset + hips - Basis.from_euler(rig.rotation) * hips


## The climb onto a dock, a boat or a wall while the mantle moves the player.
func climb(player: PlayerController, dt: float, at: float) -> void:
	var rig := player._human_rig
	if not _climbing or rig == null:
		return
	BodyMotion.show_at(rig, at, dt)
	_offset = move_toward(_offset, 0.0, 1.6 * dt)
	_pitch = 0.0
	_lean = 0.0
	_place(rig)


## Out of the water, into a seat, fallen off the edge: the walk (or whoever poses next) has the body.
func stand(player: PlayerController, dt := 0.0) -> void:
	_climbing = false
	_offset = 0.0
	_pitch = 0.0
	_lean = 0.0
	if player._human_rig != null and BodyMotion.playing(player._human_rig) != &"":
		BodyMotion.stop(player._human_rig, dt > 0.0)
