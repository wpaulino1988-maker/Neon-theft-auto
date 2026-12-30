class_name BodyMotion
extends RefCounted
## Moves of the whole body for every person in the game: swimming, lying in the sun, sitting on the
## sand, beach games. The clips are captured motion (tools/motion/), stored as "how far is each part
## turned from the street people's rest pose", so one clip fits every body. Each kind of skeleton gets
## its own Animation once; Godot's AnimationPlayer then plays and blends it.
## Human's walk stays as it is: play() takes the body over, stop() eases it back into the walk.

const FILE := "res://assets/motion/body_motions.json"
const EASE_OUT_S := 0.35
const SAME_SHAPE_RAD := 0.02
const NAMES := { # words to look for in a skeleton's bone names, best first
	"pelvis": ["pelvis", "hips", "_hip_", "hip"], "spine_01": ["spine_01", "spine"], "spine_02": ["spine_02", "spine1", "spine.001"],
	"spine_03": ["spine_03", "spine2", "spine.002"], "neck_01": ["neck"], "head": ["head"],
	"clavicle": ["clavicle", "shoulder"], "upperarm": ["upperarm", "upper_arm", "arm"], "lowerarm": ["lowerarm", "forearm"], "hand": ["hand"],
	"thigh": ["thigh", "upperleg", "upleg"], "calf": ["calf", "lowerleg", "shin", "leg"], "foot": ["foot"],
}
const CHILD := {"clavicle": "upperarm", "upperarm": "lowerarm", "lowerarm": "hand", "hand": "middle_01", "thigh": "calf", "calf": "foot", "foot": "ball"}
const PARENT := {"spine_01": "pelvis", "spine_02": "spine_01", "spine_03": "spine_02", "neck_01": "spine_03", "head": "neck_01", "clavicle": "spine_03",
	"upperarm": "clavicle", "lowerarm": "upperarm", "hand": "lowerarm", "thigh": "pelvis", "calf": "thigh", "foot": "calf"}

static var _data := {}
static var _shapes: Array[Dictionary] = [] # every skeleton shape met so far, with its clips
static var _found := {} # the bones a skeleton's parts were found at, by all its bones' names
static var _lock := Mutex.new()


static func data() -> Dictionary:
	if _data.is_empty():
		var text := FileAccess.get_file_as_string(FILE)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		var d: Dictionary = parsed if parsed is Dictionary else {"clips": {}, "segments": [], "fps": 20.0, "rest": {}}
		for c: Dictionary in (d["clips"] as Dictionary).values(): # as bytes: text takes five times the memory
			for part: String in ["turns", "hips"]:
				c[part] = Marshalls.base64_to_raw(String(c.get(part, "")))
		_data = d
	return _data


static func has_clip(clip: StringName) -> bool:
	return (data()["clips"] as Dictionary).has(String(clip))


static func clip_data(clip: StringName) -> Dictionary:
	return (data()["clips"] as Dictionary).get(String(clip), {})


static func length(clip: StringName) -> float:
	var c: Dictionary = (data()["clips"] as Dictionary).get(String(clip), {})
	return maxf(0.05, (float(c.get("keys", 1)) - 1.0) / float(data()["fps"]))


## How high the hips are in a clip on average, in leg lengths (about 0.93 standing up).
static func clip_hip(clip: StringName) -> float:
	var c: Dictionary = (data()["clips"] as Dictionary).get(String(clip), {})
	if not c.has("hip_mean"):
		var raw: PackedByteArray = c.get("hips", PackedByteArray())
		var sum := 0.0
		for i in raw.size() / 6:
			sum += raw.decode_s16(i * 6 + 2) / 4095.0
		c["hip_mean"] = sum / maxf(1.0, raw.size() / 6.0)
	return c["hip_mean"]


## Height of this body's hips above its feet when it stands, metres.
static func leg_length(node: Node3D) -> float:
	return float(_rig(node).get("hip_h", 0.9))


## How far under the surface the hips are when this clip floats as it should, metres.
const HIPS_UNDER_M := {&"swim_tread": 0.66, &"swim_crawl": 0.11, &"swim_breast": 0.18, &"swim_back": 0.08}


## Height of a swimmer's node above the surface, so that the body floats: head out, back awash.
static func float_height(node: Node3D, clip: StringName) -> float:
	return -float(HIPS_UNDER_M.get(clip, 0.2)) - clip_hip(clip) * leg_length(node)


## A climb's way at 0 to 1 of the clip: x forward and y up, each 0 to 1 of the whole way.
static func climb_way(clip: StringName, at: float) -> Vector2:
	var way: Array = ((data()["clips"] as Dictionary).get(String(clip), {}) as Dictionary).get("path", [])
	if way.size() < 2:
		return Vector2(at, at)
	var f := clampf(at, 0.0, 1.0) * (way.size() - 1)
	var a: Array = way[int(f)]
	var b: Array = way[mini(int(f) + 1, way.size() - 1)]
	return Vector2(float(a[0]), float(a[1])).lerp(Vector2(float(b[0]), float(b[1])), f - int(f))


## Where the hips are at the first or last moment of a clip (x and z in leg lengths) and which way
## the body then faces (radians): Vector3(x, z, turn). For moves that end a step away.
static func clip_start(clip: StringName) -> Vector3:
	return _clip_edge(clip, 0)


static func clip_end(clip: StringName) -> Vector3:
	return _clip_edge(clip, int(((data()["clips"] as Dictionary).get(String(clip), {}) as Dictionary).get("keys", 1)) - 1)


static func _clip_edge(clip: StringName, key: int) -> Vector3:
	var c: Dictionary = (data()["clips"] as Dictionary).get(String(clip), {})
	if c.is_empty():
		return Vector3.ZERO
	var tag := "edge%d" % key
	if not c.has(tag):
		var hips: PackedByteArray = c["hips"]
		var turns: PackedByteArray = c["turns"]
		var o: int = key * (data()["segments"] as Array).size() * 8
		var f := Quaternion(turns.decode_s16(o), turns.decode_s16(o + 2), turns.decode_s16(o + 4), turns.decode_s16(o + 6)).normalized() * Vector3.BACK
		c[tag] = Vector3(hips.decode_s16(key * 6) / 4095.0, hips.decode_s16(key * 6 + 4) / 4095.0, atan2(f.x, f.z))
	return c[tag]


## The node was moved while the body eases from its last pose: `x` takes the old place to the new
## one, so that the body itself stays where it is.
static func carry(node: Node3D, x: Transform3D) -> void:
	var rig: Dictionary = node.get_meta("_body_motion", {})
	if rig.is_empty() or not rig.has("from"):
		return
	var place: Transform3D = rig["place"]
	var from: Array[Quaternion] = rig["from"]
	var p := place.basis.orthonormalized().get_rotation_quaternion()
	from[0] = p * x.basis.orthonormalized().get_rotation_quaternion() * p.inverse() * from[0]
	rig["from_hip"] = place * (x * (place.affine_inverse() * (rig["from_hip"] as Vector3)))


## 0 to 1: how far the body has come from its last pose into the clip that plays.
static func blend(node: Node3D) -> float:
	var rig: Dictionary = node.get_meta("_body_motion", {})
	return 1.0 if rig.is_empty() or float(rig["fade_left"]) <= 0.0 else smoothstep(0.0, 1.0, 1.0 - float(rig["fade_left"]) / maxf(0.001, float(rig["fade"])))


## Drops an unfinished ease: the next pose starts clean.
static func forget(node: Node3D) -> void:
	if node.has_meta("_body_motion"):
		(node.get_meta("_body_motion") as Dictionary)["release"] = 0.0


## Takes the body over. offset: where in the clip to start, 0 to 1 (below 0 keeps the place when the
## clip already plays). False when the body or the clip isn't there; the caller then keeps the walk.
static func play(node: Node3D, clip: StringName, blend := 0.35, speed := 1.0, offset := -1.0) -> bool:
	var rig := _rig(node)
	if rig.is_empty() or not has_clip(clip):
		return false
	var ap: AnimationPlayer = rig["player"]
	rig["release"] = 0.0
	var fresh := not bool(rig["on"])
	if not fresh and rig["clip"] == clip:
		ap.speed_scale = speed
		return true
	if not (rig["lib"] as AnimationLibrary).has_animation(clip):
		_make(rig, clip)
	_capture(rig, node)
	rig["fade"] = blend
	rig["fade_left"] = blend
	if fresh:
		node.position = Vector3.ZERO
		node.rotation = Vector3.ZERO
	rig["on"] = true
	rig["clip"] = clip
	ap.play(clip, 0.0, 1.0)
	ap.speed_scale = speed
	if offset >= 0.0:
		ap.seek(offset * length(clip), false)
	advance(node, 0.0)
	return true


static func playing(node: Node3D) -> StringName:
	if node == null or not node.has_meta("_body_motion"):
		return &""
	var rig: Dictionary = node.get_meta("_body_motion")
	return rig["clip"] if bool(rig["on"]) else &""


## 0 to 1 through the clip that plays.
static func progress(node: Node3D) -> float:
	if playing(node) == &"":
		return 1.0
	var rig: Dictionary = node.get_meta("_body_motion")
	var ap: AnimationPlayer = rig["player"]
	return clampf(ap.current_animation_position / length(rig["clip"]), 0.0, 1.0) if ap.is_playing() else 1.0


## Moves the clip on. The owner calls it, so a person far away can be moved less often.
static func advance(node: Node3D, dt: float) -> void:
	var rig: Dictionary = node.get_meta("_body_motion", {})
	if rig.is_empty() or not bool(rig["on"]):
		return
	(rig["player"] as AnimationPlayer).advance(dt)
	var left: float = rig["fade_left"]
	if left > 0.0:
		left = maxf(0.0, left - dt)
		rig["fade_left"] = left
		_mix_from_capture(rig, 1.0 - left / maxf(0.001, float(rig["fade"])))


## Shows the clip that plays at one moment, 0 to 1, for moves whose pace somebody else sets.
static func show_at(node: Node3D, at: float, dt: float) -> void:
	if playing(node) == &"":
		return
	var rig: Dictionary = node.get_meta("_body_motion")
	(rig["player"] as AnimationPlayer).seek(clampf(at, 0.0, 1.0) * length(rig["clip"]), true)
	advance(node, 0.0)
	if float(rig["fade_left"]) > 0.0:
		rig["fade_left"] = maxf(0.0, float(rig["fade_left"]) - dt)
		_mix_from_capture(rig, 1.0 - float(rig["fade_left"]) / maxf(0.001, float(rig["fade"])))


## Gives the body back to the walk, which must be animated from now on; call ease_back() after it.
## Without ease the next pose starts at once.
static func stop(node: Node3D, ease := true) -> void:
	if playing(node) == &"":
		return
	var rig: Dictionary = node.get_meta("_body_motion")
	_capture(rig, node)
	node.position = Vector3.ZERO
	node.rotation = Vector3.ZERO
	rig["on"] = false
	rig["clip"] = &""
	(rig["player"] as AnimationPlayer).stop(true)
	rig["release"] = EASE_OUT_S if ease else 0.0
	var sk: Skeleton3D = rig["sk"]
	for i: int in rig["extra"]: # the walk never turns these
		sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
	sk.set_bone_pose_position(int(rig["hip"]), sk.get_bone_rest(int(rig["hip"])).origin)


## After the walk has set its pose this frame: from the last pose of the clip into it.
static func ease_back(node: Node3D, dt: float) -> bool:
	var rig: Dictionary = node.get_meta("_body_motion", {})
	if rig.is_empty() or float(rig["release"]) <= 0.0:
		return false
	var left := maxf(0.0, float(rig["release"]) - dt)
	rig["release"] = left
	var sk: Skeleton3D = rig["sk"]
	for i: int in rig["extra"]:
		sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
	sk.set_bone_pose_position(int(rig["hip"]), sk.get_bone_rest(int(rig["hip"])).origin)
	_mix_from_capture(rig, 1.0 - left / EASE_OUT_S)
	var t := smoothstep(0.0, 1.0, 1.0 - left / EASE_OUT_S)
	node.position = (rig["from_at"] as Vector3).lerp(node.position, t)
	node.rotation = (rig["from_turn"] as Vector3).lerp(Vector3(0.0, node.rotation.y, 0.0), t) # the walk sets only y
	return true


static func _capture(rig: Dictionary, node: Node3D) -> void:
	rig["from_at"] = node.position
	rig["from_turn"] = node.rotation
	var sk: Skeleton3D = rig["sk"]
	var from: Array[Quaternion] = []
	for i: int in rig["bones"]:
		from.append(sk.get_bone_pose_rotation(i) if i >= 0 else Quaternion.IDENTITY)
	rig["from"] = from
	rig["from_hip"] = sk.get_bone_pose_position(int(rig["hip"]))


static func _mix_from_capture(rig: Dictionary, k: float) -> void:
	var sk: Skeleton3D = rig["sk"]
	var t := smoothstep(0.0, 1.0, k)
	var bones: PackedInt32Array = rig["bones"]
	var from: Array[Quaternion] = rig["from"]
	for i in bones.size():
		if bones[i] >= 0:
			sk.set_bone_pose_rotation(bones[i], from[i].slerp(sk.get_bone_pose_rotation(bones[i]), t))
	var hip := int(rig["hip"])
	sk.set_bone_pose_position(hip, (rig["from_hip"] as Vector3).lerp(sk.get_bone_pose_position(hip), t))


## Builds the clips of this body's skeleton ahead of time (a worker thread may call it).
static func prepare(node: Node3D, clips: Array[StringName]) -> void:
	var rig := _rig(node)
	if rig.is_empty():
		return
	for c in clips:
		if has_clip(c) and not (rig["lib"] as AnimationLibrary).has_animation(c):
			_make(rig, c)


const ENDS: Array[String] = ["ball_l", "ball_r", "middle_01_l", "middle_01_r", "index_01_l", "index_01_r", "pinky_01_l", "pinky_01_r"]

## The parts and the ends of hands and feet. Searching by name takes a millisecond and more a body and
## came with everybody's first step; all bodies of a kind have the same bones.
static func _find_bones(sk: Skeleton3D, segs: Array) -> PackedInt32Array:
	var key := sk.get_concatenated_bone_names()
	_lock.lock()
	var out: PackedInt32Array = _found.get(key, PackedInt32Array())
	_lock.unlock()
	if out.is_empty():
		for s: String in segs:
			out.append(_bone(sk, s))
		for s in ENDS:
			out.append(Human._find_bone_like(sk, s))
		_lock.lock()
		_found[key] = out
		_lock.unlock()
	return out


static func _rig(node: Node3D) -> Dictionary:
	if node.has_meta("_body_motion"):
		return node.get_meta("_body_motion")
	if not node.has_meta("skel"):
		return {}
	var sk := node.get_meta("skel") as Skeleton3D
	if sk == null:
		return {}
	var segs: Array = data()["segments"]
	var bones := _find_bones(sk, segs)
	if bones.is_empty() or bones[0] < 0:
		return {}
	var to_node := _to_node(sk, node)
	var turn := to_node.basis.orthonormalized().get_rotation_quaternion()
	var rest := {}
	for i in segs.size():
		if bones[i] >= 0:
			rest[segs[i]] = to_node * sk.get_bone_global_rest(bones[i]).origin
	for i in ENDS.size():
		var b := bones[segs.size() + i]
		if b >= 0:
			rest[ENDS[i]] = to_node * sk.get_bone_global_rest(b).origin
	bones = bones.slice(0, segs.size()) # a copy: the found ones are shared
	var mid: Vector3 = ((rest.get("thigh_l", rest["pelvis"]) as Vector3) + (rest.get("thigh_r", rest["pelvis"]) as Vector3)) * 0.5
	var fits: Array[Quaternion] = []
	for i in segs.size():
		fits.append(_fit(String(segs[i]), rest))
	var hip := bones[0]
	var hp := sk.get_bone_parent(hip)
	var up := sk.get_bone_global_rest(hp) if hp >= 0 else Transform3D.IDENTITY
	var rig := {
		"sk": sk, "bones": bones, "fits": fits, "turn": turn, "hip": hip, "hip_h": mid.y, "hip_off": ((rest["pelvis"] as Vector3) - mid) / mid.y,
		"place": (to_node * up).affine_inverse(), "on": false, "clip": &"", "fade": 0.0, "fade_left": 0.0, "release": 0.0,
	}
	var walk: PackedInt32Array = Human._get_anim_fast(node).get("idxs", PackedInt32Array())
	var extra := PackedInt32Array()
	for b in bones:
		if b >= 0 and not walk.has(b):
			extra.append(b)
	rig["extra"] = extra
	# One set of clips for every skeleton with the same bones at (nearly) the same angles.
	var names := PackedStringArray()
	var turns: Array[Quaternion] = []
	for b in bones:
		names.append(sk.get_bone_name(b) if b >= 0 else &"")
		turns.append(sk.get_bone_global_rest(b).basis.get_rotation_quaternion() if b >= 0 else Quaternion.IDENTITY)
	var big := (rig["place"] as Transform3D).basis.get_scale().x
	_lock.lock()
	for known: Dictionary in _shapes:
		if known["names"] == names and is_equal_approx(known["big"], big) and _same_turns(known["turns"], turns):
			rig["lib"] = known["lib"]
			break
	if not rig.has("lib"):
		rig["lib"] = AnimationLibrary.new()
		_shapes.append({"names": names, "turns": turns, "big": big, "lib": rig["lib"]})
	_lock.unlock()
	sk.motion_scale = mid.y
	var ap := AnimationPlayer.new()
	ap.name = "BodyMotion"
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.root_node = NodePath("..")
	ap.add_animation_library(&"", rig["lib"])
	sk.add_child(ap)
	rig["player"] = ap
	node.set_meta("_body_motion", rig)
	return rig


static func _same_turns(a: Array[Quaternion], b: Array[Quaternion]) -> bool:
	for i in a.size():
		if a[i].angle_to(b[i]) > SAME_SHAPE_RAD:
			return false
	return true


## How this skeleton's rest pose differs from the street people's: arms that rest straight out, a
## palm that rests facing down.
static func _fit(seg: String, rest: Dictionary) -> Quaternion:
	var side := seg.right(2)
	var base := seg.left(-2)
	if not (side in ["_l", "_r"]) or not CHILD.has(base):
		return Quaternion.IDENTITY
	var want: Dictionary = data()["rest"]
	var child := String(CHILD[base]) + side
	if not (rest.has(seg) and rest.has(child) and want.has(child)):
		return Quaternion.IDENTITY
	var d := ((rest[child] as Vector3) - (rest[seg] as Vector3)).normalized()
	var w := (_v3(want[child]) - _v3(want[seg])).normalized()
	if base in ["lowerarm", "hand"] and rest.has("index_01" + side) and rest.has("pinky_01" + side):
		var a := _frame(d, (rest["index_01" + side] as Vector3) - (rest["pinky_01" + side] as Vector3))
		var b := _frame(w, _v3(want["index_01" + side]) - _v3(want["pinky_01" + side]))
		return (b * a.transposed()).get_rotation_quaternion()
	return Quaternion(d, w)


static func _frame(d: Vector3, side: Vector3) -> Basis:
	var s := (side - d * side.dot(d)).normalized()
	return Basis(d, s, d.cross(s))


static func _v3(a: Variant) -> Vector3:
	var p: Array = a
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


static func _bone(sk: Skeleton3D, seg: String) -> int:
	var side := seg.right(2) if seg.right(2) in ["_l", "_r"] else ""
	var base := seg.left(-2) if side != "" else seg
	var exact := sk.find_bone(seg)
	if exact >= 0:
		return exact
	for word: String in NAMES.get(base, [base]):
		for i in sk.get_bone_count():
			var n := sk.get_bone_name(i).to_lower()
			if not n.contains(word) or n.begins_with("ik_") or n.begins_with("fx_") or n.contains("_end") or n.contains("twist") or n.contains("fix") or n.contains("socket"):
				continue
			if side == "" or _on_side(n, word, side):
				return i
	return -1


static func _on_side(n: String, word: String, side: String) -> bool:
	var s := side.right(1)
	var full := "left" if s == "l" else "right"
	if n.begins_with(full) or n.contains(":" + full) or n.contains("_" + full):
		return not (word == "arm" and n.contains("forearm")) and not (word == "leg" and n.contains("upleg"))
	return n.contains(word + "_" + s) or n.contains(word + "." + s) or n.begins_with(s + " ") or n.ends_with("_" + s)


static func _to_node(sk: Skeleton3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = sk
	while cur != null and cur != node:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## One clip as an Animation for this skeleton.
static func _make(rig: Dictionary, clip: StringName) -> void:
	var src: Dictionary = (data()["clips"] as Dictionary)[String(clip)]
	var segs: Array = data()["segments"]
	var fps := float(data()["fps"])
	var keys := int(src["keys"])
	var turns: PackedByteArray = src["turns"]
	var hips: PackedByteArray = src["hips"]
	var sk: Skeleton3D = rig["sk"]
	var bones: PackedInt32Array = rig["bones"]
	var fits: Array[Quaternion] = rig["fits"]
	var turn: Quaternion = rig["turn"]
	var back := turn.inverse()
	var place: Transform3D = rig["place"]
	var hip_h: float = rig["hip_h"]
	var hip_off: Vector3 = rig["hip_off"]
	var anim := Animation.new()
	anim.length = maxf(0.05, (keys - 1) / fps)
	anim.loop_mode = Animation.LOOP_LINEAR if bool(src["loop"]) else Animation.LOOP_NONE
	var over := PackedInt32Array() # nearest moved segment above each one
	var inv: Array[Quaternion] = []
	var rest: Array[Quaternion] = []
	var tracks := PackedInt32Array()
	for i in segs.size():
		var s := String(segs[i])
		var side := s.right(2) if s.right(2) in ["_l", "_r"] else ""
		var p := s.left(-2) if side != "" else s
		var up := -1
		while up < 0 and PARENT.has(p):
			p = PARENT[p]
			var at := segs.find(p + side) if segs.has(p + side) else segs.find(p)
			if at >= 0 and bones[at] >= 0:
				up = at
		over.append(up)
		if bones[i] < 0:
			inv.append(Quaternion.IDENTITY)
			rest.append(Quaternion.IDENTITY)
			tracks.append(-1)
			continue
		var par := sk.get_bone_parent(bones[i])
		var pb := sk.get_bone_global_rest(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
		inv.append(pb.inverse())
		rest.append(pb * sk.get_bone_rest(bones[i]).basis.get_rotation_quaternion())
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath(".:" + sk.get_bone_name(bones[i])))
		tracks.append(t)
	var pt := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pt, NodePath(".:" + sk.get_bone_name(int(rig["hip"]))))
	var now: Array[Quaternion] = []
	now.resize(segs.size())
	var n := segs.size()
	for k in keys:
		var time := k / fps
		for i in n:
			var o := (k * n + i) * 8
			var q := Quaternion(turns.decode_s16(o), turns.decode_s16(o + 2), turns.decode_s16(o + 4), turns.decode_s16(o + 6)).normalized()
			now[i] = back * (q * fits[i]) * turn
			if bones[i] >= 0:
				var above := now[over[i]].inverse() if over[i] >= 0 else Quaternion.IDENTITY
				anim.rotation_track_insert_key(tracks[i], time, (inv[i] * above * now[i] * rest[i]).normalized())
		var h := k * 6
		var at := Vector3(hips.decode_s16(h), hips.decode_s16(h + 2), hips.decode_s16(h + 4)) / 4095.0
		var pelvis := turn * now[0] * back
		anim.position_track_insert_key(pt, time, (place * ((at + pelvis * hip_off) * hip_h)) / hip_h)
	_lock.lock()
	var lib: AnimationLibrary = rig["lib"]
	if not lib.has_animation(clip):
		lib.add_animation(clip, anim)
	_lock.unlock()
