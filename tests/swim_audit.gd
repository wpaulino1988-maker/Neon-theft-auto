extends Node3D
## Swimming (SWIM1): the player's body in the water, measured on the real PlayerController and the
## recorded strokes in assets/motion/body_motions.json. The sea, its floor, a beach and a dock are
## built in code. The player's bones come from peter/scene.gltf, which is in Git (locomotion_audit).
## Prints `PASS swim_audit: N checks` and exits 0, or `FAIL` lines and exits 1.

const DT := 1.0 / 60.0
const DEEP := Vector3(0.0, -1.25, 0.0)

var _checks := 0
var _fails := 0
var _player: PlayerController
var _rig: CameraRig
var _cmd := PawnInput.new()
var _sk: Skeleton3D
var _bones := {}


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		print("FAIL swim_audit: ", what)


func _ready() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	Engine.max_physics_steps_per_frame = 32
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(400.0, 30.0, 400.0)
	sea.render_surface = false
	add_child(sea)
	_box(Vector3(0.0, -12.5, 0.0), Vector3(400.0, 1.0, 400.0)) # the sea floor
	_box(Vector3(60.0, -2.0, 0.0), Vector3(40.0, 1.0, 40.0), -0.12) # a beach that rises toward +Z
	_box(Vector3(-60.0, -0.1, 6.0), Vector3(20.0, 2.0, 8.0)) # a dock, its top 0.9 m above the water
	_box(Vector3(120.0, -1.3, 0.0), Vector3(20.0, 1.0, 20.0)) # a sandbank 0.8 m under the water
	_box(Vector3(160.0, -1.6, 0.0), Vector3(20.0, 1.0, 40.0)) # and one 1.1 m under it
	var bones := _player_bones()
	_check(bones != null, "the player's skeleton can be built from peter/scene.gltf")
	if bones != null:
		Human._scene_cache["peter"] = bones
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.set_physics_process(false)
	_rig = CameraRig.new() # not in the tree: only its yaw is used (forward = +Z)
	_rig.yaw = PI
	GameSession.camera_rig = _rig
	GameSession.started = true
	GameSession.paused = false
	_sk = _player.get_human_rig().get_meta("skel") as Skeleton3D
	for b: String in ["pelvis", "neck_01", "head", "hand_l", "hand_r", "foot_l", "foot_r", "calf_l"]:
		_bones[b] = BodyMotion._bone(_sk, b)
		_check(int(_bones[b]) >= 0, "the player has no bone for %s" % b)

	await _audit_treading()
	await _audit_strokes()
	await _audit_dive()
	await _audit_turn()
	await _audit_wading()
	await _audit_walk_out()
	await _audit_climb()
	await _audit_seat()

	GameSession.started = false
	GameSession.camera_rig = null
	GameSession.player = null
	GameSession.set_active_pawn(null)
	_rig.free()
	print("%s swim_audit: %s" % ["PASS", "%d checks" % _checks] if _fails == 0 else "FAIL swim_audit: %d of %d checks failed" % [_fails, _checks])
	get_tree().quit(0 if _fails == 0 else 1)


func _box(center: Vector3, size: Vector3, tilt_x := 0.0) -> void:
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


func _place(pos: Vector3, yaw := 0.0) -> void:
	_cmd.reset()
	_player.velocity = Vector3.ZERO
	_player.global_position = pos
	_player._facing_yaw = yaw
	_player.get_visual_root().rotation.y = yaw
	await _tick(60)


func _tick(n := 1) -> void:
	for _i in n:
		await get_tree().physics_frame
		_player.apply_pawn_input(_cmd, DT)


func _push(amount: float, yaw := 0.0, sprint := false) -> void:
	_cmd.move_vec = Vector2(-sin(yaw), -cos(yaw)) * amount
	_cmd.sprint = sprint


func _at(bone: String) -> Vector3:
	return _sk.global_transform * _sk.get_bone_global_pose(int(_bones[bone])).origin


## How far the back is from lying flat, degrees: 0 flat, 90 upright.
func _upright() -> float:
	return rad_to_deg(asin(clampf((_at("neck_01") - _at("pelvis")).normalized().y, -1.0, 1.0)))


## Watches the body for `n` ticks: where the parts were, against the water with its waves.
func _watch(n: int) -> Dictionary:
	var r := {"head_low": INF, "head_high": -INF, "hips_low": INF, "hips_high": -INF, "up": 0.0, "hand_high": Vector2(-INF, -INF), "hand_low": Vector2(INF, INF),
		"moved_l": 0.0, "moved_r": 0.0, "kick": 0.0, "apart": 0.0, "speed": 0.0, "step": 0.0, "from": _player.global_position}
	var last := {}
	for _i in n:
		await _tick()
		var top := WorldRegistry.get_water_height_at(_player.global_position + Vector3.UP)
		var head := _at("head").y - top
		var hips := _at("pelvis")
		r["head_low"] = minf(r["head_low"], head)
		r["head_high"] = maxf(r["head_high"], head)
		r["hips_low"] = minf(r["hips_low"], hips.y - top)
		r["hips_high"] = maxf(r["hips_high"], hips.y - top)
		r["up"] += _upright() / n
		var l := _at("hand_l")
		var h := _at("hand_r")
		r["hand_high"] = (r["hand_high"] as Vector2).max(Vector2(l.y - top, h.y - top))
		r["hand_low"] = (r["hand_low"] as Vector2).min(Vector2(l.y - top, h.y - top))
		r["apart"] = maxf(r["apart"], absf(l.y - h.y))
		for b: String in ["hand_l", "hand_r", "foot_l", "foot_r"]:
			var p := _at(b) - hips
			if last.has(b):
				var d := p.distance_to(last[b])
				r["step"] = maxf(r["step"], d)
				if b == "hand_l": r["moved_l"] += d
				elif b == "hand_r": r["moved_r"] += d
				else: r["kick"] += d
			last[b] = p
	var gone: Vector3 = _player.global_position - (r["from"] as Vector3)
	r["speed"] = Vector2(gone.x, gone.z).length() / (n * DT)
	return r


func _audit_treading() -> void:
	await _place(DEEP)
	var r := await _watch(250)
	print("MEASURE treading: head %.2f to %.2f m over the water, back %.0f degrees up, hands %.1f and %.1f m, feet %.1f m in 4 s" % [r["head_low"], r["head_high"], r["up"], r["moved_l"], r["moved_r"], r["kick"]])
	_check(BodyMotion.playing(_player.get_human_rig()) == &"swim_tread", "standing still in deep water isn't treading water but '%s'" % BodyMotion.playing(_player.get_human_rig()))
	_check(float(r["head_low"]) > -0.05 and float(r["head_high"]) < 0.55, "the head is %.2f to %.2f m over the water" % [r["head_low"], r["head_high"]])
	_check(float(r["up"]) > 60.0, "the body lies down while treading water (%.0f degrees)" % r["up"])
	_check(float(r["moved_l"]) > 0.4 and float(r["moved_r"]) > 0.4 and float(r["kick"]) > 0.6, "hands or feet hang still while treading water")
	_check(maxf((r["hand_high"] as Vector2).x, (r["hand_high"] as Vector2).y) < 0.25, "hands wave above the water while treading")


func _audit_strokes() -> void:
	var beats := {}
	for gait: Array in [["crawl", 1.0, false, 4.8, &"swim_crawl"], ["fast crawl", 1.0, true, 7.2, &"swim_crawl"], ["breaststroke", 0.6, false, 2.88, &"swim_breast"]]:
		var what := String(gait[0])
		await _place(DEEP)
		_push(float(gait[1]), 0.7, bool(gait[2]))
		await _tick(90)
		var r := await _watch(180)
		beats[what] = float(r["moved_l"]) + float(r["moved_r"])
		print("MEASURE %s: %.2f m/s, back %.0f degrees up, hips %.2f to %.2f, head %.2f to %.2f, hands %.2f to %.2f over the water, longest jump in a tick %.2f m" % [what, r["speed"], r["up"], r["hips_low"], r["hips_high"], r["head_low"], r["head_high"], minf((r["hand_low"] as Vector2).x, (r["hand_low"] as Vector2).y), maxf((r["hand_high"] as Vector2).x, (r["hand_high"] as Vector2).y), r["step"]])
		_check(BodyMotion.playing(_player.get_human_rig()) == gait[4], "%s plays '%s'" % [what, BodyMotion.playing(_player.get_human_rig())])
		_check(absf(float(r["speed"]) - float(gait[3])) < 0.1, "%s goes %.2f m/s, not %.2f: how fast he swims must not change" % [what, r["speed"], gait[3]])
		_check(absf(float(r["up"])) < 40.0, "in the %s the body stands up in the water (%.0f degrees)" % [what, r["up"]])
		_check(float(r["hips_high"]) < 0.08 and float(r["hips_low"]) > -0.45, "in the %s the hips are %.2f to %.2f m from the surface" % [what, r["hips_low"], r["hips_high"]])
		_check(float(r["head_high"]) > 0.0 and float(r["head_high"]) < 0.5, "in the %s the face never comes out of the water (%.2f m)" % [what, r["head_high"]])
		_check(float(r["step"]) < 0.30, "in the %s a hand or foot jumps %.2f m in one tick" % [what, r["step"]])
		var ahead := Vector3(sin(0.7), 0.0, cos(0.7))
		_check((_at("neck_01") - _at("pelvis")).dot(ahead) > 0.2 and (_at("foot_l") - _at("pelvis")).dot(ahead) < 0.0, "in the %s the head doesn't lead the way he swims" % what)
		if gait[4] == &"swim_crawl":
			_check((r["hand_high"] as Vector2).x > 0.05 and (r["hand_high"] as Vector2).y > 0.05, "in the %s an arm never comes over the water" % what)
			_check((r["hand_low"] as Vector2).x < -0.22 and (r["hand_low"] as Vector2).y < -0.22, "in the %s an arm never pulls through the water" % what)
			_check(float(r["apart"]) > 0.4, "in the %s both arms do the same: no crawl" % what)
		else:
			_check(maxf((r["hand_high"] as Vector2).x, (r["hand_high"] as Vector2).y) < 0.30, "in the breaststroke the arms leave the water")
			_check(float(r["apart"]) < 0.3, "in the breaststroke the arms don't work together (%.2f m)" % r["apart"])
	_check(beats["fast crawl"] > beats["crawl"] * 1.15, "sprinting doesn't make the arms go faster")


func _audit_dive() -> void:
	await _place(DEEP)
	_push(1.0)
	_cmd.crouch_pressed = true
	await _tick(90)
	var low := _upright()
	print("MEASURE dive: feet %.1f m down, back %.0f degrees" % [_player.global_position.y, low])
	_check(_player.global_position.y < -3.0, "holding crouch no longer dives (%.1f m)" % _player.global_position.y)
	_check(low < 0.0, "in a dive the head doesn't point down (%.0f degrees)" % low)
	_check(BodyMotion.playing(_player.get_human_rig()) == &"swim_breast", "under water he plays '%s'" % BodyMotion.playing(_player.get_human_rig()))
	_cmd.reset()
	await _tick(150)
	_check(BodyMotion.playing(_player.get_human_rig()) == &"swim_tread" and _upright() > 55.0, "back at the surface he doesn't tread water")


func _audit_turn() -> void:
	await _place(DEEP)
	_push(1.0)
	await _tick(60)
	var lean := 0.0
	for i in 60:
		_push(1.0, i * 0.03)
		await _tick()
		lean = maxf(lean, absf(_player.get_human_rig().rotation.z))
	_check(lean > 0.08 and lean < 0.5, "a turn leans the body %.2f" % lean)


func _audit_wading() -> void:
	await _place(Vector3(120.0, -0.79, 0.0))
	var flips := 0
	var was := false
	_push(0.4)
	for i in 120:
		await _tick()
		var on := BodyMotion.playing(_player.get_human_rig()) != &""
		flips += 1 if on != was else 0
		was = on
	print("MEASURE wading in 0.8 m: back %.0f degrees up, %d changes of pose" % [_upright(), flips])
	_check(not was and _upright() > 70.0, "in water up to the thighs he swims instead of wading (%.0f degrees)" % _upright())
	await _place(Vector3(160.0, -1.09, -15.0))
	_push(1.0)
	await _tick(90)
	var r := await _watch(60)
	print("MEASURE crawl over a 1.1 m shoal: hips %.2f to %.2f" % [r["hips_low"], r["hips_high"]])
	_check(BodyMotion.playing(_player.get_human_rig()) == &"swim_crawl" and float(r["hips_high"]) < 0.02, "over a shoal he swims %.2f m above the water" % r["hips_high"])
	_check(flips <= 1, "in shallow water he flips between swimming and walking %d times in 2 s" % flips)


func _audit_walk_out() -> void:
	await _place(Vector3(60.0, 0.3, 12.0)) # the same slope, never swum
	_push(1.0)
	await _tick(40)
	var dry := _player.get_human_rig().position.y
	await _place(Vector3(60.0, -1.25, -18.0))
	_push(1.0)
	var swam := false
	var jump := 0.0
	var last := _at("head")
	for i in 700:
		await _tick()
		swam = swam or BodyMotion.playing(_player.get_human_rig()) == &"swim_crawl"
		jump = maxf(jump, (_at("head") - last).length() - _player.velocity.length() * DT)
		last = _at("head")
		if _player.global_position.y > 0.1 and _player.is_on_floor():
			break
	await _tick(40)
	print("MEASURE out of the sea: feet at %.2f m, back %.0f degrees up, head moved at most %.2f m in a tick" % [_player.global_position.y, _upright(), jump])
	_check(swam, "he didn't swim toward the beach")
	_check(_player.global_position.y > 0.05 and not _player.is_swimming, "he can't walk out onto the beach (%.2f m)" % _player.global_position.y)
	_check(BodyMotion.playing(_player.get_human_rig()) == &"" and _upright() > 75.0, "on the sand he still swims (%.0f degrees)" % _upright())
	_check(jump < 0.16, "getting out, the head jumps %.2f m in one tick" % jump)
	var rig := _player.get_human_rig()
	_check(absf(rig.position.y - dry) < 0.06 and absf(rig.rotation.x) < 0.05, "on the sand the body stays %.2f m off its feet" % (rig.position.y - dry))


func _audit_climb() -> void:
	await _place(Vector3(-60.0, -1.25, 1.3))
	_cmd.jump_pressed = true
	await _tick()
	_cmd.reset()
	var ticks := 0
	var high := -INF
	var arms := -INF
	var pulled := 0.0
	var last := _at("foot_l") - _at("pelvis")
	while _player.is_mantling and ticks < 200:
		await _tick()
		ticks += 1
		pulled += (_at("foot_l") - _at("pelvis") - last).length()
		last = _at("foot_l") - _at("pelvis")
		arms = maxf(arms, maxf(_at("hand_l").y, _at("hand_r").y))
		high = maxf(high, _at("head").y)
	await _tick(40)
	print("MEASURE climb out: %.2f s, hands up to %.2f m, now at %.2f m" % [ticks * DT, arms, _player.global_position.y])
	_check(ticks * DT > 0.7 and ticks * DT < 1.6, "climbing onto the dock takes %.2f s" % (ticks * DT))
	_check(pulled > 0.8, "he is lifted onto the dock like a doll (a leg moves %.2f m)" % pulled)
	_check(arms > 0.6, "his hands never reach the edge of the dock (%.2f m)" % arms)
	_check(absf(_player.global_position.y - 0.9) < 0.15 and not _player.is_swimming, "he doesn't end up on the dock (%.2f m)" % _player.global_position.y)
	_check(BodyMotion.playing(_player.get_human_rig()) == &"" and _upright() > 75.0, "on the dock he isn't standing (%.0f degrees)" % _upright())


func _audit_seat() -> void:
	await _place(DEEP)
	_check(BodyMotion.playing(_player.get_human_rig()) != &"", "he isn't swimming before he gets a seat")
	_player.flight_override = true
	_player._physics_process(DT)
	_check(BodyMotion.playing(_player.get_human_rig()) == &"" and _player.get_human_rig().position == Vector3.ZERO, "someone else poses him, but he still swims")
	_player.flight_override = false


## The player's skeleton without its mesh, as in locomotion_audit.
func _player_bones() -> PackedScene:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/peter/scene.gltf"))
	if not (parsed is Dictionary):
		return null
	var j := parsed as Dictionary
	for key: String in ["meshes", "buffers", "bufferViews", "accessors", "materials", "textures", "images", "samplers", "animations", "extensionsUsed", "extensionsRequired"]:
		j.erase(key)
	for node: Dictionary in j["nodes"]:
		node.erase("mesh")
		node.erase("skin")
	for skin: Dictionary in j["skins"]:
		skin.erase("inverseBindMatrices")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(JSON.stringify(j).to_utf8_buffer(), "", state) != OK:
		return null
	var root := doc.generate_scene(state)
	var packed := PackedScene.new()
	var ok := packed.pack(root) == OK
	root.free()
	return packed if ok else null
