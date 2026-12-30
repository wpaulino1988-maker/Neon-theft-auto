class_name Human
## Rigged human spawner & fast procedural/clip gait driver (+Z forward, origin at feet).

const STORY_RIG := {
	"height_scale": 1.0, "face_offset": 0.0, "clothed": true,
	"bones": {"thigh_l": "thigh_l", "thigh_r": "thigh_r", "upperarm_l": "upperarm_l",
		"upperarm_r": "upperarm_r", "hand_r": "hand_r", "hand_l": "hand_l", "head": "head", "hips": "hips"},
	"joints": ["calf_l", "calf_r", "lowerarm_l", "lowerarm_r"],
}
const STORY_DIRS := {"kit47": "Kit47", "dad_main": "DadMain"}
const SCENE_PATHS := {
	"ubc_male": "res://assets/characters/ubc/male.gltf",
	"ubc_female": "res://assets/characters/ubc/female.gltf",
	"hair_male": "res://assets/characters/ubc/hair_male.gltf",
	"hair_female": "res://assets/characters/ubc/hair_female.gltf",
	"vip_suit": "res://assets/characters/vip_suit/scene.gltf",
	"guard_suit": "res://assets/characters/guard_suit/scene.gltf",
	"nathan": "res://assets/characters/nathan/scene.gltf",
}
const MODELS := {
	"ubc": {"height_scale": 1.05, "face_offset": 0.0, "clothed": false, "bones": {"thigh_l": "thigh_l", "thigh_r": "thigh_r", "upperarm_l": "upperarm_l", "upperarm_r": "upperarm_r", "hand_r": "hand_r"}, "joints": ["calf_l", "calf_r", "lowerarm_l", "lowerarm_r"]},
	"vip_suit": {"height_scale": 0.576, "face_offset": 0.0, "clothed": true, "bones": {"thigh_l": "leftupleg", "thigh_r": "rightupleg", "upperarm_l": "leftarm", "upperarm_r": "rightarm", "hand_r": "righthand"}, "joints": ["leftleg", "rightleg", "leftforearm", "rightforearm"]},
	"guard_suit": {"height_scale": 0.1095, "face_offset": 0.0, "clothed": true, "bones": {"thigh_l": "thigh.l", "thigh_r": "thigh.r", "upperarm_l": "upper_arm.l", "upperarm_r": "upper_arm.r", "hand_r": "hand.r"}, "joints": ["shin.l", "shin.r", "forearm.l", "forearm.r"]},
	"nathan": {"height_scale": 0.0102, "face_offset": 0.0, "clothed": true, "bones": {"thigh_l": "upperleg_l", "thigh_r": "upperleg_r", "upperarm_l": "upperarm_l", "upperarm_r": "upperarm_r", "hand_r": "hand_r"}, "joints": ["lowerleg_l", "lowerleg_r", "lowerarm_l", "lowerarm_r"]},
}
const CIVILIAN_KINDS: Array[String] = ["vip_suit", "ubc", "nathan"]
const GUARD_KIND := "guard_suit"
const DEFAULT_KIND := "vip_suit"
const ARM_DOWN := 1.45
const _X := Vector3(1, 0, 0)
const _Z := Vector3(0, 0, 1)
const _FAST_KEYS: Array[String] = ["knee_r", "knee_l", "elbow_r", "elbow_l", "thigh_r", "thigh_l", "upperarm_r", "upperarm_l"]
const _FAST_FALLBACKS: Array[String] = ["", "", "", "", "thigh_r", "thigh_l", "upperarm_r", "upperarm_l"]

static var _scene_cache: Dictionary = {}
static var _tint_mat_cache: Dictionary = {}
static var _ARM_DOWN_CACHE: Dictionary = {}

static func _get_lazy_scene(kind: String) -> PackedScene:
	if PeopleCast.knows(kind):
		return PeopleCast.scene(kind)
	if not SCENE_PATHS.has(kind):
		return null
	if not _scene_cache.has(kind):
		var path: String = SCENE_PATHS[kind]
		_scene_cache[kind] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return _scene_cache[kind]

static func build(skin: int, shirt: int, pants := 0x2a2a3a, hair := 0x2a1a08, hat := -1, female := false) -> Node3D:
	return build_model(DEFAULT_KIND, skin, shirt, pants, hair, hat, female)

static func build_story(kind: String, tier := "play") -> Node3D:
	if not STORY_DIRS.has(kind) or tier not in ["play", "dialogue", "far"]:
		return null
	var path := "res://assets/characters/story/%s/%s.glb" % [STORY_DIRS[kind], tier]
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	return _assemble(kind, STORY_RIG, scene, -1, -1, -1, -1, false)

static func build_model(kind: String, skin := -1, shirt := -1, _pants := 0x2a2a3a, hair := 0x2a1a08, hat := -1, female := false) -> Node3D:
	if STORY_DIRS.has(kind):
		return build_story(kind)
	var cfg: Dictionary = PeopleCast.RIG if PeopleCast.knows(kind) else MODELS.get(kind, MODELS[DEFAULT_KIND])
	var scene_key := ("ubc_female" if female else "ubc_male") if kind == "ubc" else kind
	var lazy_scene: PackedScene = _get_lazy_scene(scene_key)
	if lazy_scene == null:
		lazy_scene = _get_lazy_scene("ubc_female" if female else "ubc_male")
	return _assemble(kind, cfg, lazy_scene, skin, shirt, hair, hat, female)

static func _assemble(kind: String, cfg: Dictionary, lazy_scene: PackedScene, skin: int, shirt: int, hair: int, hat: int, female: bool) -> Node3D:
	var g := Node3D.new()
	var model: Node3D = lazy_scene.instantiate()
	var hs: float = float(cfg["height_scale"])
	model.scale = Vector3(hs, hs, hs)
	model.rotation.y = float(cfg["face_offset"])
	g.add_child(model)

	var sk: Skeleton3D = _find(model, "Skeleton3D") as Skeleton3D
	if STORY_DIRS.has(kind):
		var player := _find(model, "AnimationPlayer") as AnimationPlayer
		if sk == null or player == null:
			g.free()
			return null
		for bone in STORY_RIG.bones.values() + STORY_RIG.joints:
			if sk.find_bone(bone) < 0:
				g.free()
				return null
		for clip in ["Idle_Look", "Walk", "Sit", "Ride_Scooter"]:
			if not player.has_animation(clip):
				g.free()
				return null
		g.set_meta("story_player", player)
	if not bool(cfg["clothed"]):
		_tint(model, Build.hex(skin).lerp(Build.hex(shirt), 0.5).lerp(Color.WHITE, 0.35), 0.32, 0.32, 0.32)
		var hair_scene: PackedScene = _get_lazy_scene("hair_female" if female else "hair_male")
		if hair_scene != null:
			var hair_node: Node3D = hair_scene.instantiate()
			model.add_child(hair_node)
			var head_col := Build.hex(hat) if hat >= 0 else Build.hex(hair).lerp(Color.WHITE, 0.25)
			_tint(hair_node, head_col, 0.05, 0.05, 0.05)

	var bonemap := {}
	if sk != null:
		var bones_cfg: Dictionary = cfg["bones"] as Dictionary
		for logical: String in bones_cfg:
			var idx := _find_bone_like(sk, str(bones_cfg[logical]))
			bonemap[logical] = sk.get_bone_name(idx) if idx >= 0 else ""
		var joints: Array = cfg["joints"] as Array
		var ljoints := ["knee_l", "knee_r", "elbow_l", "elbow_r"]
		for j in 4:
			var jidx := _find_bone_like(sk, str(joints[j]))
			bonemap[ljoints[j]] = sk.get_bone_name(jidx) if jidx >= 0 else ""
		if not _ARM_DOWN_CACHE.has(kind):
			var measured := _measure_arm_down(sk, bonemap, _skel_to_model_basis(sk, g))
			if PeopleCast.knows(kind):
				measured -= PeopleCast.arms_out(kind)
			_ARM_DOWN_CACHE[kind] = measured
		g.set_meta("skel", sk)
		g.set_meta("bonemap", bonemap)
		g.set_meta("arm_down", float(_ARM_DOWN_CACHE[kind]))
		if kind == "nathan":
			var ap := _find(model, "AnimationPlayer") as AnimationPlayer
			var clips: PackedStringArray = ap.get_animation_list() if ap != null else PackedStringArray()
			if ap != null and not clips.is_empty():
				ap.play(clips[0])
				ap.pause()
				ap.seek(0.0, true)
				g.set_meta("anim_player", ap)
				g.set_meta("anim_length", ap.get_animation(clips[0]).length)
		else:
			var ap_stop := _find(model, "AnimationPlayer") as AnimationPlayer
			if ap_stop != null:
				ap_stop.autoplay = ""
				ap_stop.stop()
		animate(g, 0.0, false, 0.7, 0.49, true)
		if not g.has_meta("story_player"):
			g.tree_entered.connect(func() -> void:
				Human.animate(g, 0.0, false, 0.7, 0.49, true)
				Human.animate.call_deferred(g, 0.0, false, 0.7, 0.49, true)
			, Object.CONNECT_ONE_SHOT)

	# Bone-attached right hand weapon marker (axis-aligned forward)
	var armR := Node3D.new()
	var hand_bone: String = str(bonemap.get("hand_r", ""))
	var hand_idx := sk.find_bone(hand_bone) if (sk != null and hand_bone != "") else -1
	if sk != null and hand_idx >= 0:
		var hand_basis := sk.get_bone_global_pose(hand_idx).basis.orthonormalized()
		var ba := BoneAttachment3D.new()
		ba.bone_name = hand_bone
		sk.add_child(ba)
		ba.add_child(armR)
		armR.transform = Transform3D(hand_basis.inverse(), Vector3(0.0, 0.0, 0.08))
	else:
		armR.position = Vector3(-0.25, 1.2, 0.15)
		g.add_child(armR)

	g.set_meta("limbs", {
		"armL": _marker(g, Vector3(0.25, 1.2, 0.15)),
		"armR": armR,
		"legL": _marker(g, Vector3(0.12, 0.95, 0.0)),
		"legR": _marker(g, Vector3(-0.12, 0.95, 0.0)),
		"headG": _marker(g, Vector3(0.0, 1.6, 0.0)),
	})
	g.set_meta("model_kind", kind)
	if PeopleCast.knows(kind):
		PeopleCast.set_detail(g)
		HumanArm.of(g, 0)
		HumanArm.of(g, 1)
	return g

static func _marker(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

static func _tint(node: Node3D, tone: Color, rmin: float, gmin: float, bmin: float) -> void:
	var c := Color(clampf(tone.r, rmin, 1.0), clampf(tone.g, gmin, 1.0), clampf(tone.b, bmin, 1.0))
	for mi: Node in _all(node, "MeshInstance3D"):
		var inst := mi as MeshInstance3D
		var surfaces: int = inst.mesh.get_surface_count() if inst.mesh != null else 0
		for s in surfaces:
			var base := inst.get_active_material(s)
			if base is StandardMaterial3D:
				var key := "%d:%d" % [base.get_rid().get_id(), c.to_rgba32()]
				var m: StandardMaterial3D = _tint_mat_cache.get(key, null) as StandardMaterial3D
				if m == null:
					m = (base as StandardMaterial3D).duplicate() as StandardMaterial3D
					m.albedo_color = c
					_tint_mat_cache[key] = m
				inst.set_surface_override_material(s, m)

static func _get_anim_fast(node: Node3D) -> Dictionary:
	if node.has_meta("_anim_fast"):
		return node.get_meta("_anim_fast") as Dictionary
	var fast: Dictionary
	if node.has_meta("anim_player"):
		fast = {"mode": 0, "ap": node.get_meta("anim_player"), "anim_len": float(node.get_meta("anim_length", 1.0)), "was_moving": true}
	elif node.has_meta("skel"):
		var sk: Skeleton3D = node.get_meta("skel") as Skeleton3D
		var bm: Dictionary = node.get_meta("bonemap", {}) as Dictionary
		var arm_down: float = float(node.get_meta("arm_down", ARM_DOWN))
		var idxs := PackedInt32Array()
		idxs.resize(8)
		var pb_invs: Array[Quaternion] = []
		var pb_rests: Array[Quaternion] = []
		pb_invs.resize(8)
		pb_rests.resize(8)
		for i in 8:
			var bname := str(bm.get(_FAST_KEYS[i], _FAST_FALLBACKS[i]))
			var idx := sk.find_bone(bname) if (sk != null and bname != "") else -1
			idxs[i] = idx
			if idx >= 0:
				var p := sk.get_bone_parent(idx)
				var pb: Quaternion = sk.get_bone_global_rest(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
				var rest: Quaternion = sk.get_bone_rest(idx).basis.get_rotation_quaternion()
				pb_invs[i] = pb.inverse()
				pb_rests[i] = pb * rest
			else:
				pb_invs[i] = Quaternion.IDENTITY
				pb_rests[i] = Quaternion.IDENTITY
		var model_b := _skel_to_model_basis(sk, node)
		var inv_b := model_b.inverse()
		var sk_x := (inv_b * _X).normalized()
		var sk_z := (inv_b * _Z).normalized()
		fast = {
			"mode": 1, "sk": sk, "idxs": idxs, "pb_invs": pb_invs, "pb_rests": pb_rests,
			"sk_x": sk_x, "q_arm_r_down": Quaternion(sk_z, arm_down), "q_arm_l_down": Quaternion(sk_z, -arm_down), "was_moving": true,
		}
	elif node.has_meta("limbs"):
		var lim: Dictionary = node.get_meta("limbs") as Dictionary
		fast = {
			"mode": 2, "leg_l": lim.get("legL", null) as Node3D, "leg_r": lim.get("legR", null) as Node3D,
			"arm_l": lim.get("armL", null) as Node3D, "arm_r": lim.get("armR", null) as Node3D, "was_moving": true,
		}
	else:
		fast = {"mode": -1, "was_moving": false}
	node.set_meta("_anim_fast", fast)
	return fast

const Gaits := preload("res://scripts/pedestrian_clips.gd")

# Retarget the sampled motion in model space, using each skeleton's rest axes.
# Only pedestrians opt in. The player and vehicle seat poses stay independent.
static func prepare_pedestrian(node: Node3D) -> void:
	if not node.has_meta("skel"):
		return
	var sk := node.get_meta("skel") as Skeleton3D
	if node.has_meta("anim_player"):
		var player := node.get_meta("anim_player") as AnimationPlayer
		player.stop()
		sk.reset_bone_poses()
		node.remove_meta("anim_player")
		node.remove_meta("_anim_fast")
	var fast := _get_anim_fast(node)
	var idxs: PackedInt32Array = fast["idxs"]
	var inv: Array[Quaternion] = fast["pb_invs"]
	var rest: Array[Quaternion] = fast["pb_rests"]
	for i in 2:
		var foot := -1
		if idxs[i] >= 0:
			for child in sk.get_bone_children(idxs[i]):
				if sk.get_bone_name(child).to_lower().contains("foot"):
					foot = child
					break
		idxs.append(foot)
		var parent := sk.get_bone_global_rest(idxs[i]).basis.get_rotation_quaternion() if foot >= 0 else Quaternion.IDENTITY
		inv.append(parent.inverse())
		rest.append(parent * sk.get_bone_rest(foot).basis.get_rotation_quaternion() if foot >= 0 else Quaternion.IDENTITY)
	fast["idxs"] = idxs
	_level_left_leg(sk, idxs, inv, rest, fast["sk_x"])
	reset_gait(node)


## A model that rests on one leg (nathan: left knee bent, foot 10 cm up) keeps that leg raised
## in every clip, because clips turn each bone from its rest. The left leg's rest becomes the
## right leg's mirror image; a body already standing on both legs is left alone.
static func _level_left_leg(sk: Skeleton3D, idxs: PackedInt32Array, inv: Array[Quaternion], rest: Array[Quaternion], side: Vector3) -> void:
	var legs: Array[PackedInt32Array] = [] # right, then left: thigh, knee, foot, toes
	for i in 2:
		if idxs[4 + i] < 0 or idxs[i] < 0 or idxs[8 + i] < 0:
			return
		var toes := sk.get_bone_children(idxs[8 + i])
		legs.append(PackedInt32Array([idxs[4 + i], idxs[i], idxs[8 + i], toes[0] if not toes.is_empty() else -1]))
	var turns: Array[Quaternion] = []
	var bent := false
	for j in 3:
		if legs[0][j + 1] < 0 or legs[1][j + 1] < 0:
			turns.append(Quaternion.IDENTITY)
			continue
		var want := (sk.get_bone_global_rest(legs[0][j + 1]).origin - sk.get_bone_global_rest(legs[0][j]).origin).normalized()
		want -= 2.0 * want.dot(side) * side
		var has := (sk.get_bone_global_rest(legs[1][j + 1]).origin - sk.get_bone_global_rest(legs[1][j]).origin).normalized()
		turns.append(Quaternion(has, want))
		bent = bent or (j < 2 and has.angle_to(want) > 0.25)
	if not bent:
		return
	var slots: Array[int] = [5, 1, 9] # left thigh, knee, foot
	for j in 3:
		rest[slots[j]] = turns[j] * rest[slots[j]]
		if j > 0:
			inv[slots[j]] = rest[slots[j - 1]].inverse()


static func reset_gait(node: Node3D) -> void:
	var fast := _get_anim_fast(node)
	fast["pose"] = PackedFloat32Array(Gaits.IDLE_LOOP[0])
	fast["last_speed"] = 0.0
	fast["transition"] = 0.0


## The walk goes on from this moment of a clip, with nothing left of the pose it had before.
static func settle_gait(node: Node3D, clip: Array, phase: float, speed: float) -> void:
	var fast := _get_anim_fast(node)
	if not fast.has("pose"):
		return
	fast["last_speed"] = speed
	fast["transition"] = 0.0
	_play_clip(node, fast, clip, phase, 1.0)


# Stop on the last sample rather than wrapping a one-shot back to its first pose.
static func animate_once(node: Node3D, clip: Array, progress: float, elapsed: float) -> void:
	var phase := TAU * clampf(progress, 0.0, 1.0) * (clip.size() - 1) / clip.size()
	animate_clip(node, clip, phase, elapsed)


static func animate_pedestrian(node: Node3D, phase: float, speed: float, formal: bool, elapsed: float) -> void:
	var fast := _get_anim_fast(node)
	if not fast.has("pose"):
		animate(node, phase, speed > 0.1)
		return
	var clip: Array = Gaits.WALK_FORMAL_LOOP if formal else Gaits.WALK_LOOP
	if speed < 0.15:
		clip = Gaits.IDLE_LOOP
	elif speed > 4.6:
		clip = Gaits.SPRINT_LOOP
	elif speed > 2.4:
		clip = Gaits.JOG_FWD_LOOP
	var previous: float = fast["last_speed"]
	fast["last_speed"] = speed
	if (previous < 0.15) != (speed < 0.15):
		fast["transition"] = 0.24
		fast["transition_speed"] = maxf(speed, previous)
	var remaining: float = fast["transition"]
	if remaining > 0.0:
		fast["transition"] = maxf(0.0, remaining - elapsed)
		if float(fast["transition_speed"]) > 4.6:
			var entry: Array = Gaits.SPRINT_START if speed >= 0.15 else Gaits.SPRINT_STOP
			animate_once(node, entry, 1.0 - remaining / 0.24, elapsed)
			return
		# Walk and jog keep their distance-driven foot phase and ease into or out of idle.
		elapsed *= lerpf(0.25, 1.0, 1.0 - remaining / 0.24)
	_play_clip(node, fast, clip, phase, elapsed)


## Plays any clip in the pedestrian_clips.gd layout (StaffNPC motions use this).
static func animate_clip(node: Node3D, clip: Array, phase: float, elapsed: float) -> void:
	var fast := _get_anim_fast(node)
	if not fast.has("pose"):
		animate(node, phase, false)
		return
	_play_clip(node, fast, clip, phase, elapsed)


static func _play_clip(node: Node3D, fast: Dictionary, clip: Array, phase: float, elapsed: float) -> void:
	var cursor := fposmod(phase, TAU) * clip.size() / TAU
	var a: Array = clip[int(cursor)]
	var b: Array = clip[(int(cursor) + 1) % clip.size()]
	var pose: PackedFloat32Array = fast["pose"]
	var blend := 1.0 - exp(-22.0 * elapsed)
	for i in pose.size():
		pose[i] = lerpf(pose[i], lerpf(a[i], b[i], cursor - int(cursor)), blend)
	var sk: Skeleton3D = fast["sk"]
	var idxs: PackedInt32Array = fast["idxs"]
	var inv: Array[Quaternion] = fast["pb_invs"]
	var rest: Array[Quaternion] = fast["pb_rests"]
	var axis: Vector3 = fast["sk_x"]
	for i in 10:
		if idxs[i] < 0:
			continue
		var q := Quaternion(axis, pose[i])
		if i == 6 or i == 7:
			q = q * (fast["q_arm_r_down" if i == 6 else "q_arm_l_down"] as Quaternion)
		elif i == 2 or i == 3:
			# Elbows inherit the shoulder's T-pose correction. Bend around the lowered axis.
			var down: Quaternion = fast["q_arm_r_down" if i == 2 else "q_arm_l_down"]
			q = down.inverse() * q * down
		sk.set_bone_pose_rotation(idxs[i], inv[i] * q * rest[i])
	node.position = Vector3(pose[11], pose[10], 0.0)
	node.rotation.y = pose[12] * 0.8


static func _story_pose(node: Node3D, clip: StringName, phase: float) -> void:
	var player := node.get_meta("story_player") as AnimationPlayer
	if player.assigned_animation != clip:
		player.play(clip)
		player.pause()
	player.seek(fposmod(phase, TAU) / TAU * player.current_animation_length, true)

static func animate(node: Node3D, phase: float, moving: bool, leg_amp := 0.7, arm_amp := 0.49, force := false) -> void:
	var fast: Dictionary = _get_anim_fast(node)
	var mode: int = int(fast["mode"])
	if mode < 0 or (not force and not moving and not bool(fast["was_moving"])):
		return
	fast["was_moving"] = moving
	if node.has_meta("story_player"):
		_story_pose(node, &"Walk" if moving else &"Idle_Look", phase if moving else 0.0)
		return
	if mode == 0:
		var ap: AnimationPlayer = fast["ap"] as AnimationPlayer
		if is_instance_valid(ap):
			ap.seek((fposmod(phase, TAU) / TAU * float(fast["anim_len"])) if moving else 0.0, true)
		return
	if mode == 1:
		var sk: Skeleton3D = fast["sk"] as Skeleton3D
		if not is_instance_valid(sk):
			return
		var idxs: PackedInt32Array = fast["idxs"] as PackedInt32Array
		var pb_invs: Array[Quaternion] = fast["pb_invs"] as Array[Quaternion]
		var pb_rests: Array[Quaternion] = fast["pb_rests"] as Array[Quaternion]
		var sk_x: Vector3 = fast["sk_x"] as Vector3
		var s: float = sin(phase) if moving else 0.0
		var leg: float = s * leg_amp
		var arm: float = s * arm_amp
		var q_elb := Quaternion(sk_x, -0.12 - absf(arm) * 0.45)
		if idxs[0] >= 0: sk.set_bone_pose_rotation(idxs[0], pb_invs[0] * Quaternion(sk_x, maxf(0.0, leg) * 1.25) * pb_rests[0])
		if idxs[1] >= 0: sk.set_bone_pose_rotation(idxs[1], pb_invs[1] * Quaternion(sk_x, maxf(0.0, -leg) * 1.25) * pb_rests[1])
		if idxs[2] >= 0: sk.set_bone_pose_rotation(idxs[2], pb_invs[2] * q_elb * pb_rests[2])
		if idxs[3] >= 0: sk.set_bone_pose_rotation(idxs[3], pb_invs[3] * q_elb * pb_rests[3])
		if idxs[4] >= 0: sk.set_bone_pose_rotation(idxs[4], pb_invs[4] * Quaternion(sk_x, -leg) * pb_rests[4])
		if idxs[5] >= 0: sk.set_bone_pose_rotation(idxs[5], pb_invs[5] * Quaternion(sk_x, leg) * pb_rests[5])
		if idxs[6] >= 0: sk.set_bone_pose_rotation(idxs[6], pb_invs[6] * (Quaternion(sk_x, arm) * (fast["q_arm_r_down"] as Quaternion)) * pb_rests[6])
		if idxs[7] >= 0: sk.set_bone_pose_rotation(idxs[7], pb_invs[7] * (Quaternion(sk_x, -arm) * (fast["q_arm_l_down"] as Quaternion)) * pb_rests[7])
		return
	var sw: float = sin(phase) if moving else 0.0
	var leg_l: Node3D = fast["leg_l"] as Node3D
	var leg_r: Node3D = fast["leg_r"] as Node3D
	var arm_l: Node3D = fast["arm_l"] as Node3D
	var arm_r: Node3D = fast["arm_r"] as Node3D
	if is_instance_valid(leg_l): leg_l.rotation.x = sw * leg_amp
	if is_instance_valid(leg_r): leg_r.rotation.x = -sw * leg_amp
	if is_instance_valid(arm_l): arm_l.rotation.x = -sw * arm_amp
	if is_instance_valid(arm_r): arm_r.rotation.x = sw * arm_amp

static func sit(node: Node3D, straddle := false) -> void:
	var fast: Dictionary = _get_anim_fast(node)
	fast["was_moving"] = true
	if node.has_meta("story_player"):
		_story_pose(node, &"Ride_Scooter" if straddle else &"Sit", 0.0)
		return
	if int(fast["mode"]) != 1:
		return
	var sk: Skeleton3D = fast["sk"] as Skeleton3D
	if not is_instance_valid(sk):
		return
	var idxs: PackedInt32Array = fast["idxs"] as PackedInt32Array
	var pb_invs: Array[Quaternion] = fast["pb_invs"] as Array[Quaternion]
	var pb_rests: Array[Quaternion] = fast["pb_rests"] as Array[Quaternion]
	var sk_x: Vector3 = fast["sk_x"] as Vector3
	var sk_z: Vector3 = (fast["q_arm_r_down"] as Quaternion).get_axis()
	var q_knee := Quaternion(sk_x, 1.35 if straddle else 1.25)
	var q_elb := Quaternion(sk_x, -0.22 if straddle else -0.35)
	var q_thigh_r := Quaternion(sk_x, -1.05) * Quaternion(sk_z, -0.18) if straddle else Quaternion(sk_x, -1.15)
	var q_thigh_l := Quaternion(sk_x, -1.05) * Quaternion(sk_z, 0.18) if straddle else Quaternion(sk_x, -1.15)
	var arm_fwd := -0.58 if straddle else -0.90
	if idxs[0] >= 0: sk.set_bone_pose_rotation(idxs[0], pb_invs[0] * q_knee * pb_rests[0])
	if idxs[1] >= 0: sk.set_bone_pose_rotation(idxs[1], pb_invs[1] * q_knee * pb_rests[1])
	if idxs[2] >= 0: sk.set_bone_pose_rotation(idxs[2], pb_invs[2] * q_elb * pb_rests[2])
	if idxs[3] >= 0: sk.set_bone_pose_rotation(idxs[3], pb_invs[3] * q_elb * pb_rests[3])
	if idxs[4] >= 0: sk.set_bone_pose_rotation(idxs[4], pb_invs[4] * q_thigh_r * pb_rests[4])
	if idxs[5] >= 0: sk.set_bone_pose_rotation(idxs[5], pb_invs[5] * q_thigh_l * pb_rests[5])
	if idxs[6] >= 0: sk.set_bone_pose_rotation(idxs[6], pb_invs[6] * (Quaternion(sk_x, arm_fwd) * (fast["q_arm_r_down"] as Quaternion)) * pb_rests[6])
	if idxs[7] >= 0: sk.set_bone_pose_rotation(idxs[7], pb_invs[7] * (Quaternion(sk_x, arm_fwd) * (fast["q_arm_l_down"] as Quaternion)) * pb_rests[7])

static func _skel_to_model_basis(sk: Skeleton3D, root: Node3D) -> Basis:
	var acc := Basis.IDENTITY
	var cur: Node = sk
	while cur != null and cur != root:
		if cur is Node3D:
			acc = (cur as Node3D).transform.basis * acc
		cur = cur.get_parent()
	return acc.orthonormalized()

static func _measure_arm_down(sk: Skeleton3D, bonemap: Dictionary, model_b: Basis = Basis.IDENTITY) -> float:
	var ua_name: String = str(bonemap.get("upperarm_r", ""))
	var hand_name: String = str(bonemap.get("hand_r", ""))
	var ua_idx := sk.find_bone(ua_name) if ua_name != "" else -1
	var hand_idx := sk.find_bone(hand_name) if hand_name != "" else -1
	if ua_idx < 0 or hand_idx < 0:
		return ARM_DOWN
	var v: Vector3 = model_b * (sk.get_bone_global_rest(hand_idx).origin - sk.get_bone_global_rest(ua_idx).origin)
	if Vector2(v.x, v.y).length() < 0.001:
		return ARM_DOWN
	return wrapf(-PI * 0.5 - atan2(v.y, v.x), -PI, PI)

static func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null

static func _all(n: Node, cls: String, acc: Array = []) -> Array:
	if n.get_class() == cls:
		acc.append(n)
	for c in n.get_children():
		_all(c, cls, acc)
	return acc

static func _find_bone_like(sk: Skeleton3D, needle: String) -> int:
	var n := needle.to_lower()
	var fallback := -1
	for i in sk.get_bone_count():
		var bname := sk.get_bone_name(i).to_lower()
		if bname.contains(n):
			if not bname.begins_with("ik_") and not bname.begins_with("fx_") and not bname.contains("_end") and not bname.contains("socket"):
				return i
			if fallback < 0:
				fallback = i
	return fallback
