extends Node
## Headless checks for the player's crouch pose (Will's demo note: Ctrl slows the player but
## the figure stays upright): the crouch idle and crouch walk clips, as PlayerGait blends them:
## knees bend at least 80 degrees and the body drops at least 0.2 m, crouch-walking stays low
## while the legs swing; at weight 0 nothing changes; and the player hands its
## crouch to the gait. Aiming raises both arms, follows the camera and leaves the legs alone.
## Failures print "Assertion failed: ...".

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
	PlayerGait.apply_crouch(still, 0.0, 0.0, 0.0, 1.0)
	_check(still[0] >= 1.4 and still[1] >= 1.4, "standing crouched, both knees bend at least 80 degrees (%.2f, %.2f rad)" % [still[0], still[1]])
	_check(idle[10] - still[10] >= 0.2, "standing crouched, the body drops at least 0.2 m (%.2f m)" % [idle[10] - still[10]])
	var low := true
	var swing := Vector2(INF, -INF)
	for i in 32:
		var p := _row(Clips.WALK_LOOP, i)
		PlayerGait.apply_crouch(p, 0.0, i / 32.0, 1.0, 1.0)
		low = low and p[10] < -0.3 and minf(p[0], p[1]) > 1.0
		swing = Vector2(minf(swing.x, p[4]), maxf(swing.y, p[4]))
	_check(low, "crouch-walking stays low with both knees bent all the way round")
	_check(swing.y - swing.x > 0.6, "crouch-walking swings the legs (%.2f rad)" % (swing.y - swing.x))
	var same := idle.duplicate()
	PlayerGait.apply_crouch(same, 0.3, 0.3, 0.5, 0.0)
	_check(same == idle, "at crouch weight 0 the pose is untouched")
	var src := FileAccess.get_file_as_string("res://core/player/player_controller.gd")
	_check("_gait.crouching = is_crouching" in src, "the player hands its crouch to the gait every tick")
	# Aiming (PC demo note: the arms stay down when aiming).
	var aimed := idle.duplicate()
	PlayerGait.apply_aim(aimed, 1.0, PlayerGait.CAMERA_LEVEL_PITCH)
	_check(aimed[6] <= -1.4 and aimed[7] <= -1.1, "aiming level, both arms come up forward (%.2f, %.2f rad)" % [aimed[6], aimed[7]])
	_check(absf(aimed[2]) < 0.3, "aiming, the gun arm is nearly straight (%.2f rad)" % aimed[2])
	_check(aimed[0] == idle[0] and aimed[10] == idle[10], "aiming leaves the legs and the height alone")
	var up := idle.duplicate()
	PlayerGait.apply_aim(up, 1.0, PlayerGait.CAMERA_LEVEL_PITCH + 0.4)
	var down := idle.duplicate()
	PlayerGait.apply_aim(down, 1.0, PlayerGait.CAMERA_LEVEL_PITCH - 0.4)
	_check(up[6] < aimed[6] and down[6] > aimed[6], "the arms follow the camera up and down")
	var unaimed := idle.duplicate()
	PlayerGait.apply_aim(unaimed, 0.0, 0.0)
	_check(unaimed == idle, "at aim weight 0 the pose is untouched")
	_check("_gait.aiming = rig != null and rig.aim_fov_override > 0.0" in src, "the player hands its aim to the gait every tick")
	var combat := FileAccess.get_file_as_string("res://modules/combat/combat_module.gd")
	_check("_orient_mount_for_aim()" in combat, "the gun points along the aim while the arm is up")
	print("PASS crouch_pose_audit: %d checks" % _checks if _failures == 0 else "FAIL crouch_pose_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
