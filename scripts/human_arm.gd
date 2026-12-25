class_name HumanArm
extends RefCounted
## One arm of a Human that reaches for a fixed place beside the body (a phone at the ear, an
## umbrella handle). Two-bone reach, solved once per person and pose on that model's own bones,
## then only two rotations are set a frame. Body space: +Z forward, +X the person's left.

## hand: the wrist (m): x outward from the middle of the body, y and z from the shoulder. palm: where
## the palm faces. face: where the screen/front looks, when not simply along the palm. elbow: which way
## the elbow points. x is outward in all three. curl: finger bend (radians a joint).
## Optional grip keys: mode ("palm" default or "shaft"), lean (shaft +Y dir), reach (along fingers),
## lift (along palm normal).
const POSES := {
	&"ear": {"hand": Vector3(0.135, 0.10, 0.12), "palm": Vector3(-1.0, 0.0, -0.15), "elbow": Vector3(0.35, -1.0, 0.45), "curl": 0.45},
	&"film": {"hand": Vector3(0.09, 0.0, 0.38), "palm": Vector3(-0.1, 0.0, -1.0), "face": Vector3(0.0, 0.08, -1.0), "elbow": Vector3(0.35, -1.0, 0.0), "curl": 0.45},
	&"read": {"hand": Vector3(0.10, -0.25, 0.28), "palm": Vector3(-0.15, 0.55, -0.8), "face": Vector3(0.0, 0.7, -0.7), "elbow": Vector3(0.25, -1.0, -0.2), "curl": 0.45},
	&"umbrella": {"hand": Vector3(0.17, -0.26, 0.24), "palm": Vector3(-1.0, 0.0, 0.0), "elbow": Vector3(0.2, -1.0, -0.3), "curl": 1.25, "mode": &"shaft", "lean": Vector3(-0.11, 1.0, -0.20), "reach": 0.085},
	# Fishing (FishingRig / PedHold): the rod in the right hand, the left on the reel, both under a catch.
	&"rod": {"hand": Vector3(0.10, -0.38, 0.27), "palm": Vector3(-1.0, 0.0, 0.1), "elbow": Vector3(0.45, -1.0, -0.4), "curl": 1.25},
	&"reel": {"hand": Vector3(-0.02, -0.32, 0.36), "palm": Vector3(-0.9, -0.2, -0.2), "elbow": Vector3(0.6, -1.0, 0.0), "curl": 1.0},
	&"show": {"hand": Vector3(0.20, -0.24, 0.36), "palm": Vector3(-0.35, 1.0, 0.0), "elbow": Vector3(0.6, -1.0, -0.1), "curl": 0.5},
	# Step 5 activities: tourist camera at eye level, busker guitar across torso.
	&"camera": {"hand": Vector3(0.11, 0.06, 0.34), "palm": Vector3(-0.2, 0.0, -1.0), "face": Vector3(0.0, 0.0, 1.0), "elbow": Vector3(0.45, -1.0, 0.1), "curl": 0.65, "reach": 0.09, "lift": 0.04},
	&"guitar": {"hand": Vector3(0.06, -0.34, 0.26), "palm": Vector3(-0.3, 0.2, -0.9), "elbow": Vector3(0.45, -1.0, -0.15), "curl": 0.9, "mode": &"shaft", "lean": Vector3(-0.78, 0.62, 0.05), "reach": 0.07, "lift": 0.05},
}
const PALM_M := 0.085         # wrist to the middle of the palm
const PHONE_M := 0.115
const UMBRELLA_LEAN := Vector3(-0.11, 1.0, -0.20) # the shaft leans in over the head

var _sk: Skeleton3D
var _side := 0                # 0 right, 1 left
var _upper := -1
var _elbow := -1
var _hand := -1
var _head := -1               # only for the bodies of PeopleCast
var _to_body := Transform3D.IDENTITY # skeleton space to body space, without scale in directions
var _dir := Vector3.ZERO      # forearm to fingers at rest (skeleton space)
var _palm := Vector3.ZERO     # palm normal at rest
var _across := Vector3.ZERO   # little finger to index finger
var _fingers := PackedInt32Array()
var _solved := {}
var relaxed := 0.0            # how far the fingers bend with nothing in the hand


## The arm of this body, or null when the model has no usable arm bones (cloud copy without art).
static func of(body: Node3D, side: int) -> HumanArm:
	var key := &"_arm_r" if side == 0 else &"_arm_l"
	if body.has_meta(key):
		var known: Variant = body.get_meta(key)
		return known as HumanArm if known is HumanArm else null
	var arm := HumanArm.new()
	if not arm._setup(body, side):
		arm = null
	body.set_meta(key, arm if arm != null else false)
	return arm


func _setup(body: Node3D, side: int) -> bool:
	if not body.has_meta("skel"):
		return false
	_sk = body.get_meta("skel") as Skeleton3D
	_side = side
	var fast := Human._get_anim_fast(body)
	if int(fast["mode"]) != 1:
		return false
	var idxs: PackedInt32Array = fast["idxs"]
	_elbow = idxs[2 + side]
	_upper = idxs[6 + side]
	if _elbow < 0 or _upper < 0 or _sk.get_bone_parent(_elbow) != _upper:
		return false
	for c in _sk.get_bone_children(_elbow):
		if "hand" in _sk.get_bone_name(c).to_lower():
			_hand = c
	if _hand < 0:
		return false
	var cur: Node = _sk
	while cur != null and cur != body:
		if cur is Node3D:
			_to_body = (cur as Node3D).transform * _to_body
		cur = cur.get_parent()
	var index := Vector3.ZERO
	var little := Vector3.ZERO
	for c in _sk.get_bone_children(_hand):
		var bone := _sk.get_bone_name(c).to_lower()
		var at := _sk.get_bone_global_rest(c).origin
		if "index" in bone:
			index = at
		elif "pinky" in bone:
			little = at
		if "index" in bone or "middle" in bone or "ring" in bone or "pinky" in bone:
			_add_finger(c)
	if index == Vector3.ZERO or little == Vector3.ZERO:
		return false
	var wrist := _sk.get_bone_global_rest(_hand).origin
	_dir = ((index + little) * 0.5 - wrist).normalized()
	_across = (index - little).normalized()
	_palm = _across.cross(_dir).normalized() * (1.0 if side == 0 else -1.0)
	if PeopleCast.knows(str(body.get_meta("model_kind", ""))): # modelled with flat, stretched hands
		relaxed = PeopleCast.RELAXED_FINGERS
		_head = _sk.find_bone("head") if _sk.find_bone("head") >= 0 else _sk.find_bone("Head")
		curl(relaxed)
	return true


func _add_finger(bone: int) -> void:
	_fingers.append(bone)
	for c in _sk.get_bone_children(bone):
		_add_finger(c)


## Upper arm and elbow rotation the skeleton shows now.
func shown() -> Array:
	return [_sk.get_bone_pose_rotation(_upper), _sk.get_bone_pose_rotation(_elbow)]


func show(rot: Array) -> void:
	_sk.set_bone_pose_rotation(_upper, rot[0])
	_sk.set_bone_pose_rotation(_elbow, rot[1])


## The wrist in body space, as posed now (axes of unit length).
func hand() -> Transform3D:
	var t := _to_body * _sk.get_bone_global_pose(_hand)
	return Transform3D(t.basis.orthonormalized(), t.origin)


## Bends the fingers round what is held (0 = open). Nothing else moves them.
func curl(angle: float) -> void:
	var axis := _across if _dir.rotated(_across, 0.5).dot(_palm) > 0.0 else -_across
	for b in _fingers:
		var parent := _sk.get_bone_global_rest(_sk.get_bone_parent(b)).basis.get_rotation_quaternion()
		_sk.set_bone_pose_rotation(b, parent.inverse() * Quaternion(axis, angle) * parent * _sk.get_bone_rest(b).basis.get_rotation_quaternion())


## The two rotations for a pose, and where the held thing sits in the hand.
func solved(pose: StringName) -> Array:
	return (_solve(pose) as Array)[0]


func grip(pose: StringName) -> Transform3D:
	return (_solve(pose) as Array)[1]


func _solve(pose: StringName) -> Array:
	if _solved.has(pose):
		return _solved[pose]
	var cfg: Dictionary = POSES[pose]
	var to_sk := _to_body.affine_inverse()
	var clavicle := _sk.get_bone_global_pose(_sk.get_bone_parent(_upper))
	var shoulder := clavicle * _sk.get_bone_pose_position(_upper)
	var rest_u := _sk.get_bone_global_rest(_upper)
	var rest_e := _sk.get_bone_global_rest(_elbow)
	var rest_h := _sk.get_bone_global_rest(_hand)
	var len_u := rest_u.origin.distance_to(rest_e.origin)
	var len_f := rest_e.origin.distance_to(rest_h.origin)
	var at := _to_body * shoulder
	var from := Vector3(0.0, at.y, at.z) + _out(cfg["hand"])
	if pose == &"ear" and _head >= 0: # the ear is measured from the head: how far the shoulders lie behind it differs
		var head := _to_body * _sk.get_bone_global_pose(_head).origin
		from = Vector3(0.0, head.y, head.z) + _out(PeopleCast.EAR_HAND)
	var goal := to_sk * from
	var reach := goal - shoulder
	var dist := clampf(reach.length(), absf(len_u - len_f) * 1.05, (len_u + len_f) * 0.995)
	var line := reach.normalized()
	var pole := (to_sk.basis * _out(cfg["elbow"])).normalized()
	pole = (pole - line * pole.dot(line)).normalized()
	var along := (dist * dist + len_u * len_u - len_f * len_f) / (2.0 * dist)
	var elbow := line * along + pole * sqrt(maxf(len_u * len_u - along * along, 0.0))
	var u := elbow.normalized()
	var f := (line * dist - elbow).normalized()
	var palm := (to_sk.basis * _out(cfg["palm"])).normalized()
	# At rest the elbow hinges round the axis the palm faces along.
	var hinge_rest := _palm * (-1.0 if _side == 0 else 1.0)
	var q_u := _frame(u, u.cross(f)) * _frame((rest_e.origin - rest_u.origin).normalized(), hinge_rest).inverse()
	var q_f := _frame(f, palm) * _frame((rest_h.origin - rest_e.origin).normalized(), _palm).inverse()
	var rot_u := q_u * rest_u.basis.get_rotation_quaternion()
	var rot_f := q_f * rest_e.basis.get_rotation_quaternion()
	var rots := [(clavicle.basis.get_rotation_quaternion().inverse() * rot_u).normalized(), (rot_u.inverse() * rot_f).normalized()]
	# The held thing, in body space, then in the hand's own axes.
	var hand_rot := Basis(rot_f * rest_e.basis.get_rotation_quaternion().inverse() * rest_h.basis.get_rotation_quaternion())
	var wrist := _to_body * (shoulder + line * dist)
	var b := _to_body.basis.orthonormalized()
	var fingers := (b * (q_f * _dir)).normalized()
	var face := (b * (q_f * _palm)).normalized()
	var item: Transform3D
	var mode: StringName = cfg.get("mode", &"palm")
	var lift_m: float = float(cfg.get("lift", 0.03))
	if mode == &"shaft":
		var lean: Vector3 = cfg.get("lean", UMBRELLA_LEAN)
		var reach_m: float = float(cfg.get("reach", PALM_M))
		var up := _out(lean).normalized()
		var ref_z := Vector3.BACK if absf(up.dot(Vector3.BACK)) < 0.95 else Vector3.RIGHT
		var x := up.cross(ref_z).normalized()
		item = Transform3D(Basis(x, up, x.cross(up)), wrist + fingers * reach_m + face * lift_m)
	else:
		var reach_m: float = float(cfg.get("reach", PHONE_M))
		var look := _out(cfg["face"]).normalized() if cfg.has("face") else face
		var up := (fingers - look * fingers.dot(look)).normalized()
		if up.length_squared() < 0.0001:
			up = Vector3.UP
		item = Transform3D(Basis(up.cross(look), up, look), wrist + fingers * reach_m + face * lift_m)
	var out := [rots, Transform3D(b * hand_rot, wrist).affine_inverse() * item]
	_solved[pose] = out
	return out


## Poses are written with x outward; the right arm is on -X.
func _out(v: Vector3) -> Vector3:
	return Vector3(-v.x if _side == 0 else v.x, v.y, v.z)


## Turn that brings the axes to `dir` and, as near as it can, `normal`.
static func _frame(dir: Vector3, normal: Vector3) -> Quaternion:
	var n := (normal - dir * normal.dot(dir)).normalized()
	return Basis(dir, n, dir.cross(n)).get_rotation_quaternion()
