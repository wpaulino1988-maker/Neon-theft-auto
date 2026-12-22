extends Node
## Headless checks for the player's crouch pose (Will's demo note: Ctrl slows the player but
## the figure stays upright). The model is not in the cloud copy, so this checks the pose
## maths PlayerGait applies: standing crouched, knees bend at least 80 degrees and the body
## drops at least 0.2 m with the feet under the hips; crouch-walking adds the bend on top of
## the stride, so the legs still swing; at weight 0 nothing changes; and the player hands its
## crouch to the gait. Failures print "Assertion failed: ...".

const Clips := preload("res://scripts/pedestrian_clips.gd")

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _row(clip: Array, i: int) -> Array[float]:
	var out: Array[float] = []
	for v: Variant in clip[i]:
		out.append(float(v))
	return out


func _ready() -> void:
	var idle := _row(Clips.IDLE_LOOP, 0)
	var still := idle.duplicate()
	PlayerGait.apply_crouch(still, 0.0, 1.0)
	_check(still[0] >= 1.4 and still[1] >= 1.4, "standing crouched, both knees bend at least 80 degrees (%.2f, %.2f rad)" % [still[0], still[1]])
	_check(idle[10] - still[10] >= 0.2, "standing crouched, the body drops at least 0.2 m (%.2f m)" % [idle[10] - still[10]])
	_check(is_equal_approx(still[4], still[5]) and is_equal_approx(still[8], still[9]), "standing crouched, both feet sit under the hips")
	var swing_ok := true
	for i in [0, 8, 16, 24]:
		var walk := _row(Clips.WALK_LOOP, i)
		var crouched := walk.duplicate()
		PlayerGait.apply_crouch(crouched, 1.0, 1.0)
		swing_ok = swing_ok and is_equal_approx(crouched[0] - walk[0], PlayerGait.CROUCH_BEND_MOVING) and is_equal_approx(crouched[1] - walk[1], PlayerGait.CROUCH_BEND_MOVING) and crouched[10] < walk[10] - 0.1
	_check(swing_ok, "crouch-walking keeps the stride and adds the bend and the drop on top")
	var same := idle.duplicate()
	PlayerGait.apply_crouch(same, 0.5, 0.0)
	_check(same == idle, "at crouch weight 0 the pose is untouched")
	var src := FileAccess.get_file_as_string("res://core/player/player_controller.gd")
	_check("_gait.crouching = is_crouching" in src, "the player hands its crouch to the gait every tick")
	print("PASS crouch_pose_audit: %d checks" % _checks if _failures == 0 else "FAIL crouch_pose_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
