extends Node3D

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)

func _ready() -> void:
	for kind in ["kit47", "dad_main"]:
		for tier in ["play", "dialogue", "far"]:
			var label: String = kind + "/" + tier
			var body := Human.build_model(kind) if tier == "play" else Human.build_story(kind, tier)
			check(body != null, label + " unavailable")
			if body == null:
				continue
			add_child(body)
			var sk := body.get_meta("skel") as Skeleton3D
			var ap := body.get_meta("story_player") as AnimationPlayer
			check(sk.get_bone_count() == 23, label + " skeleton")
			check(ap.has_animation("Mayday_Line" if kind == "kit47" else "Glasses_Off"), label + " identity")
			check(body.get_meta("limbs").armR.get_parent() is BoneAttachment3D, label + " hand")
			var thigh := sk.find_bone("thigh_l")
			Human.animate(body, 0.0, true)
			var start := sk.get_bone_pose_rotation(thigh)
			Human.animate(body, PI * 0.75, true)
			check(start.angle_to(sk.get_bone_pose_rotation(thigh)) > 0.01, label + " walk")
			Human.sit(body)
			check(ap.assigned_animation == &"Sit", label + " seat")
			Human.sit(body, true)
			check(ap.assigned_animation == &"Ride_Scooter", label + " straddle")
			Human.animate(body, 0.0, false)
			check(ap.assigned_animation == &"Idle_Look", label + " idle")
			body.free()
	check(Human.build_story("unknown") == null, "unknown identity")
	check(Human.build_story("kit47", "invalid") == null, "unknown tier")
	await _player_jetpack()
	print("PASS story_rig_audit" if failures == 0 else "FAIL story_rig_audit")
	get_tree().quit(0 if failures == 0 else 1)

func _player_jetpack() -> void:
	var p := (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(p)
	p.set_physics_process(false)
	var body := p.get_human_rig()
	check(body.get_meta("model_kind") == "kit47", "Kit is the playable character")
	check(p._gait.ready and p._foot_ik != null, "player gait and foot placement")
	var suit := FlightSuitModule.new()
	add_child(suit)
	suit.enabled = true
	GameSession.started = true
	GameSession.paused = false
	suit.set_suit_active(true)
	var pack := p.get_visual_root().get_node_or_null("ValkyrieExoSuit") as Node3D
	check(pack != null and pack.visible and body.visible, "Kit wearing Valkyrie")
	# Let the module consume the press on its own physics tick.
	p.position.y = 8.0
	var start_height := p.position.y
	Input.action_press("jump")
	for tick in 3:
		await get_tree().physics_frame
	Input.action_release("jump")
	print("Valkyrie flying=", suit.is_flying, " override=", p.flight_override, " rise=", p.position.y - start_height)
	check(suit.is_flying and p.flight_override and p.position.y > start_height, "airborne jetpack climb")
	suit.set_suit_active(false)
	check(not p.flight_override and not suit.is_flying and pack != null and not pack.visible, "jetpack stowed")
	check(p.get_human_rig() == body and body.visible, "stowing retains Kit")
	GameSession.started = false
	GameSession.player = null
	GameSession.set_active_pawn(null)
