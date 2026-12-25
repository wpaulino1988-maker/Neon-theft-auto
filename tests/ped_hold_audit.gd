extends Node3D
## Phone, umbrella and bench seat on every walker body: the held thing sits in the hand, the
## phone at the ear or before the face, the canopy over the head, and two people sit on a bench
## while a third is turned away. Needs the character models: without them it is skipped.

const OLD_KINDS := ["vip_suit", "ubc", "nathan"]

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var kinds: Array = OLD_KINDS if FileAccess.file_exists(str(Human.SCENE_PATHS["vip_suit"])) else []
	if PeopleCast.available():
		kinds = kinds + PeopleCast.walkers("downtown") + PeopleCast.walkers("marina_beach").filter(func(k: String) -> bool: return not PeopleCast.fits(k, "downtown"))
	if kinds.is_empty():
		print("PASS ped_hold_audit: skipped, no character models")
		AuditRun.finish(get_tree(), 0)
		return
	for kind: String in kinds:
		for gender in ([0, 1] if kind == "ubc" else [0]):
			await _person(kind, gender)
	print("%s ped_hold_audit: %d checks, %d failed" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _pose(a: PedestrianAgent, clip: Array, secs := 1.2) -> void:
	for i in int(secs * 60.0):
		Human.animate_clip(a._visual, clip, i * 0.04, 1.0 / 60.0)
		a.hold.apply(a, 1.0 / 60.0)


## Standing, both feet are down and level, whatever leg the model itself rests on (the man in
## the white T-shirt is modelled with his left knee bent, so he stood on one leg).
func _check_stance(a: PedestrianAgent, who: String) -> void:
	_pose(a, Human.Gaits.IDLE_LOOP)
	var fast := Human._get_anim_fast(a._visual)
	var sk := fast["sk"] as Skeleton3D
	var idxs: PackedInt32Array = fast["idxs"]
	var to_body := a.global_transform.affine_inverse() * sk.global_transform
	var foot_r := (to_body * sk.get_bone_global_pose(idxs[8])).origin
	var foot_l := (to_body * sk.get_bone_global_pose(idxs[9])).origin
	var knee_r := (to_body * sk.get_bone_global_pose(idxs[0])).origin
	var knee_l := (to_body * sk.get_bone_global_pose(idxs[1])).origin
	_check(absf(foot_l.y - foot_r.y) < 0.04 and maxf(foot_l.y, foot_r.y) < 0.16, "%s: standing, both feet are on the ground (right %.2f, left %.2f)" % [who, foot_r.y, foot_l.y])
	_check(absf(knee_l.z - knee_r.z) < 0.32, "%s: standing, neither knee is raised (right %.2f, left %.2f)" % [who, knee_r.z, knee_l.z])


func _person(kind: String, gender: int) -> void:
	var a := PedestrianAgent.new()
	a.model_kind_override = kind
	a.gender_override = gender
	add_child(a)
	a.set_physics_process(false)
	await get_tree().process_frame
	var who := "%s %d" % [kind, gender]
	var arm := HumanArm.of(a._visual, 0)
	_check(arm != null and HumanArm.of(a._visual, 1) != null, who + " has two usable arms")
	if arm == null:
		return
	_check_stance(a, who)
	a._set_phone_visible(true, true)
	_pose(a, Human.Gaits.WALK_LOOP)
	var p := a.hold.phone.position
	if PeopleCast.knows(kind): # tall and short people: against this person's own head
		var skel := a._visual.get_meta("skel") as Skeleton3D
		var head := a._visual.global_transform.affine_inverse() * skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head")).origin
		var ear := p - head
		_check(ear.x < -0.05 and ear.x > -0.16 and ear.y > -0.04 and ear.y < 0.12 and ear.z > -0.08 and ear.z < 0.08, "%s: the phone is at the right ear (%s from the head)" % [who, ear])
	else:
		_check(p.x < -0.05 and p.x > -0.18 and p.y > 1.58 and p.y < 1.82 and absf(p.z) < 0.14, "%s: the phone is at the right ear (%s)" % [who, p])
	_check(p.distance_to(arm.hand().origin) < 0.15, "%s: the phone is in the hand" % who)
	a._set_phone_visible(true)
	a._spot_timer = 1.0
	_pose(a, Human.Gaits.IDLE_LOOP)
	p = a.hold.phone.position
	_check(absf(p.x) < 0.15 and p.y > (1.42 if PeopleCast.is_woman(kind) else 1.45) and p.z > 0.25, "%s: filming, the phone is before the face (%s)" % [who, p])
	_check(a.hold.phone.basis.z.dot(Vector3.BACK) < -0.8 and p.distance_to(arm.hand().origin) < 0.15, "%s: filming, the screen faces the walker and is in the hand" % who)
	a._spot_timer = 0.0
	a._set_phone_visible(false)
	a.hold.show_umbrella(a, true)
	if a.hold.umbrella != null:
		_pose(a, Human.Gaits.WALK_LOOP)
		var top := a.hold.umbrella.transform * Vector3(0.0, 0.74, 0.0)
		var need := 1.88
		if PeopleCast.knows(kind): # tall and short people: over this person's own head, by as much as over a man's
			var skel := a._visual.get_meta("skel") as Skeleton3D
			need = (a._visual.global_transform.affine_inverse() * skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head")).origin).y + 0.28
		_check(top.y > need and Vector2(top.x, top.z).length() < 0.25, "%s: the canopy is over the head (%s, wants %.2f)" % [who, top, need])
		_check(a.hold.umbrella.position.distance_to(HumanArm.of(a._visual, 1).hand().origin) < 0.13, "%s: the umbrella is in the left hand" % who)
		a.hold.show_umbrella(a, false)
	if kind == "nathan": # a body swap keeps the phone, in the new hand
		a._set_phone_visible(true, true)
		a.use_model("vip_suit")
		await get_tree().process_frame
		_pose(a, Human.Gaits.WALK_LOOP)
		_check(a.hold.phone != null and a.hold.phone.visible and a.hold.phone.position.distance_to(HumanArm.of(a._visual, 0).hand().origin) < 0.15, "after a body swap the phone is in the new hand")
		a._set_phone_visible(false)
		a._rest_settled = false
		PedMotion.animate_far(a, false, 0.2)
		a.hold.show_umbrella(a, true)
		PedMotion.animate_far(a, false, 0.2)
		_check(a.hold.umbrella == null or a.hold.umbrella.position.distance_to(HumanArm.of(a._visual, 1).hand().origin) < 0.13, "a far standing walker holds the umbrella in the hand")
		a.hold.show_umbrella(a, false)
	# A bench whose middle is 0.85 m behind the spot.
	var spot := a.global_position + Vector3(0.5, 0.0, 0.3)
	_check(a.hold.take_seat(spot, Vector3.BACK, a.get_instance_id()), who + ": a free bench has a seat")
	var other := PedHold.new()
	var third := PedHold.new()
	_check(other.take_seat(spot, Vector3.BACK, a.get_instance_id()) and not third.take_seat(spot, Vector3.BACK, a.get_instance_id()), who + ": a bench seats two, not three")
	other.leave_seat()
	_pose(a, Human.Gaits.SIT_BENCH_LOOP, 2.0)
	var hips := a._visual.global_position - spot
	_check(absf(absf(hips.x) - PedHold.SEAT_SIDE_M) < 0.05 and absf(hips.z + 0.75) < 0.05, "%s: sits on the seat (%s from the spot)" % [who, hips])
	a.hold.leave_seat()
	_pose(a, Human.Gaits.IDLE_LOOP)
	_check(a._visual.position.length() < 0.15, who + ": stands up where the body is")
	a.queue_free()
