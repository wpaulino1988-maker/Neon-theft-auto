extends Node3D
## Headless checks for staff motions (docs/NPC_LIST.md): a voice reply picks a talk, point or
## hands-up-then-cower motion, a job start picks a hand-over, each role has a resting motion,
## and every motion plays its own clip from scripts/pedestrian_clips.gd once the PC adds it
## (NAME_LOOP), falling back to the idle clip until then. Any clip in that file must have
## 32 samples of 13 channels. Failures print "Assertion failed: ...".

const Gaits := preload("res://scripts/pedestrian_clips.gd")
const EXPECTED_CHECKS := 29

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_audit_intent_table()
	_audit_clip_lookup()
	_audit_clip_shapes()
	_audit_npc_timeline()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	var missing: Array[String] = []
	for m: StringName in StaffMotions.MOTIONS:
		if not StaffMotions.has_clip(m):
			missing.append(StaffMotions.clip_constant(m))
	print("staff motions still on the idle clip until the PC adds: %s" % ", ".join(missing))
	print("PASS staff_motion_audit: %d checks" % _checks if _failures == 0 else "FAIL staff_motion_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_intent_table() -> void:
	_check(StaffMotions.for_intent("alarm") == StaffMotions.HANDS_UP, "alarm starts hands up")
	_check(StaffMotions.for_intent("kick_out") == StaffMotions.POINT, "kick_out points at the door")
	_check(StaffMotions.for_intent("escalate") == StaffMotions.POINT, "escalate points at the player")
	var talky := true
	for intent in ["none", "warn", "job_tip", "discount", "bribe_ok", "let_go", "something_new", ""]:
		talky = talky and StaffMotions.for_intent(intent) == StaffMotions.TALK
	_check(talky, "every other reply, known or not, plays the talk gesture")
	_check(StaffMotions.MOTIONS.get(StaffMotions.HANDS_UP, {}).get("then", &"") == StaffMotions.COWER,
		"hands up is followed by cowering")


func _audit_clip_lookup() -> void:
	_check(StaffMotions.clip_constant(StaffMotions.HAND_OVER) == "HAND_OVER_LOOP", "a motion's clip is NAME_LOOP in pedestrian_clips.gd")
	_check(StaffMotions.resolve_clip(StaffMotions.IDLE) == Gaits.IDLE_LOOP, "idle plays IDLE_LOOP")
	var talk_clip: Array = StaffMotions.resolve_clip(StaffMotions.TALK)
	var want: Array = (Gaits as Script).get_script_constant_map().get("TALK_LOOP", Gaits.IDLE_LOOP)
	_check(talk_clip == want, "talk plays TALK_LOOP when it exists and the idle clip until then")
	_check(StaffMotions.has_clip(StaffMotions.HANDS_UP) and StaffMotions.has_clip(StaffMotions.COWER)
			and StaffMotions.has_clip(StaffMotions.LEAN), "alarm and counter poses have dedicated clips")
	var fake_talk := [[1.0]]
	var fake := {"IDLE_LOOP": [[0.0]], "TALK_LOOP": fake_talk}
	_check(StaffMotions.resolve_clip(StaffMotions.TALK, fake) == fake_talk, "an added TALK_LOOP is picked up by name")
	_check(StaffMotions.resolve_clip(StaffMotions.COWER, fake) == fake["IDLE_LOOP"], "a missing clip falls back to idle")
	_check(StaffMotions.resolve_clip(&"not_a_motion") == Gaits.IDLE_LOOP, "an unknown motion falls back to idle")


func _audit_clip_shapes() -> void:
	var ok := true
	var bad := ""
	var n := 0
	var consts: Dictionary = (Gaits as Script).get_script_constant_map()
	for key: String in consts:
		if not key.ends_with("_LOOP"):
			continue
		n += 1
		var clip: Array = consts[key]
		var good := clip.size() == 32
		for row in clip:
			good = good and (row as Array).size() == 13
		if not good:
			ok = false
			bad += key + " "
	_check(n >= 5 and ok, "every clip in pedestrian_clips.gd has 32 samples of 13 channels (bad: %s)" % bad)


func _new_npc(role: StringName) -> StaffNPC:
	var npc := StaffNPC.new()
	npc.setup(role, {})
	add_child(npc)
	npc.place_at(Vector3(10.0, 0.0, 10.0), 0.0)
	return npc


func _run(npc: StaffNPC, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		npc.tick(0.1, Vector3(12.0, 0.0, 10.0))
		t += 0.1


func _audit_npc_timeline() -> void:
	var npc := _new_npc(&"counter_clerk")
	_check(npc.motion == StaffMotions.IDLE and npc.base_motion == StaffMotions.IDLE, "staff rest on idle by default")
	npc.on_voice_reaction("warn")
	_check(npc.motion == StaffMotions.TALK and npc.last_voice_reaction == "warn", "a warn reply plays the talk gesture")
	_run(npc, 3.0)
	_check(npc.motion == StaffMotions.TALK, "the talk gesture lasts a few seconds")
	_run(npc, 1.5)
	_check(npc.motion == StaffMotions.IDLE, "after talking they go back to resting")
	npc.on_voice_reaction("alarm")
	_check(npc.motion == StaffMotions.HANDS_UP, "an alarm reply puts the hands up")
	_run(npc, 3.2)
	_check(npc.motion == StaffMotions.COWER, "then they cower")
	npc.on_voice_reaction("none")
	_check(npc.motion == StaffMotions.COWER, "talking doesn't stop the cowering an alarm started")
	_run(npc, 8.2)
	_check(npc.motion == StaffMotions.IDLE, "cowering ends after a while")
	npc.on_voice_reaction("kick_out")
	_check(npc.motion == StaffMotions.POINT, "a kick-out points")
	npc.on_voice_reaction("alarm")
	_check(npc.motion == StaffMotions.HANDS_UP, "an alarm interrupts any other motion")
	npc.place_at(Vector3(20.0, 0.0, 20.0), 1.0)
	_check(npc.motion == StaffMotions.IDLE, "a pooled member moved to a new post starts at rest")

	var mech := _new_npc(&"mechanic")
	mech.set_base_motion(StaffMotions.CROUCH_WRENCH)
	_check(mech.motion == StaffMotions.CROUCH_WRENCH, "a role's resting motion plays at once")
	mech.on_voice_reaction("none")
	_run(mech, 4.5)
	_check(mech.motion == StaffMotions.CROUCH_WRENCH, "after a reply they go back to their own resting motion")

	var cargo := _new_npc(&"cargo_contact")
	cargo.on_hand_over()
	_check(cargo.motion == StaffMotions.HAND_OVER, "a job start plays the hand-over")
	_run(cargo, 3.0)
	_check(cargo.motion == StaffMotions.IDLE, "the hand-over plays once")
	_check(StaffManager.LOOKS[StaffManager.ROLE_MECHANIC].get("base_motion", &"idle") == StaffMotions.CROUCH_WRENCH,
		"mechanics rest crouched with the wrench (docs/NPC_LIST.md)")
	npc.free()
	mech.free()
	cargo.free()
