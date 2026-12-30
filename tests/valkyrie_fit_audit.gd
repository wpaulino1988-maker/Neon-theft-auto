extends Node3D
## Isolated verification audit for ART-006 (Valkyrie pack torso tracking on Kit47):
## - Preserves standing fit (ValkyrieExoSuit remains child of visual_root, ~0 offset at rest)
## - Pack follows Kit47's spine bone through Run and Crouch animations
## - Preserves equip and stow (pack hidden and reset on stow, Kit retained)

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var p := (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(p)
	p.set_physics_process(false)
	var rig := p.get_human_rig()
	var sk := rig.get_meta("skel") as Skeleton3D
	var ap := rig.get_meta("story_player") as AnimationPlayer
	var spine := sk.find_bone("spine")
	_check(spine >= 0, "Kit47 has spine bone")

	var suit := FlightSuitModule.new()
	add_child(suit)
	suit.enabled = true
	GameSession.started = true
	GameSession.paused = false
	suit.set_suit_active(true)
	var pack := p.get_visual_root().get_node_or_null("ValkyrieExoSuit") as Node3D
	_check(pack != null and pack.visible, "ValkyrieExoSuit equipped under visual_root")

	# 1. Standing Idle_Look: pack stays near standing reference.
	ap.play("Idle_Look")
	ap.advance(0.1)
	await get_tree().process_frame
	var stand_y := pack.position.y
	_check(absf(stand_y) < 0.08, "standing fit preserved (pack.position.y=%.3f)" % stand_y)

	# 2. Crouch: spine drops and pack follows downward with it.
	var vr_inv := p.get_visual_root().global_transform.affine_inverse()
	var stand_spine_y := (vr_inv * sk.global_transform * sk.get_bone_global_pose(spine)).origin.y
	ap.play("Crouch")
	ap.advance(0.25)
	await get_tree().process_frame
	var crouch_spine_y := (vr_inv * sk.global_transform * sk.get_bone_global_pose(spine)).origin.y
	var expected_drop := stand_spine_y - crouch_spine_y
	var pack_drop := stand_y - pack.position.y
	_check(expected_drop > 0.10 and absf(pack_drop - expected_drop) < 0.12,
		"pack drops with crouched spine (spine_drop=%.3f, pack_drop=%.3f)" % [expected_drop, pack_drop])

	# 3. Run: pack tracks animated spine offset/tilt.
	ap.play("Run")
	ap.advance(0.2)
	await get_tree().process_frame
	var run_spine := vr_inv * sk.global_transform * sk.get_bone_global_pose(spine)
	var pack_to_spine := (pack.transform * Vector3(0.0, 1.24, -0.20)).distance_to(run_spine.origin)
	_check(pack_to_spine < 0.55, "pack stays locked near Kit spine during Run (dist=%.3f)" % pack_to_spine)

	# 4. Stow cleanly.
	suit.set_suit_active(false)
	_check(not pack.visible and pack.transform.is_equal_approx(Transform3D.IDENTITY) and rig.visible,
		"stowing hides and resets pack while retaining Kit")

	GameSession.started = false
	GameSession.player = null
	GameSession.set_active_pawn(null)
	print("PASS valkyrie_fit_audit: %d checks" % _checks if _failures == 0 else "FAIL valkyrie_fit_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
