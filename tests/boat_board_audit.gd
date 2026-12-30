extends Node3D
## Getting into a boat from where a player really stands (Will, 2026-12-22: "also fix the
## boarding issue"). The 10 m speedboat's middle is 6 m from the dock behind its stern, and the
## prompt only looked 4.4 m from a vehicle's middle, so the boat could not be boarded from the dock.

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: boat_board_audit: " + msg)


func _ready() -> void:
	var made: Array[WatercraftVehicle] = []
	for i in SouthBeachJetty.BERTHS.size():
		var b := VehicleSpawner.spawn(self, str(SouthBeachJetty.BERTHS[i][0]), SouthBeachJetty.berth_position(i), SouthBeachJetty.BERTH_YAW) as WatercraftVehicle
		made.append(b)
	await get_tree().physics_frame
	for b in made:
		var dock := Vector3(b.global_position.x, SouthBeachJetty.DOCK_TOP, SouthBeachJetty.DOCK_Z1 - 0.8)
		var found := PlayerController.nearest_vehicle(dock)
		_check(found == b, "%s can be boarded from the dock behind it (found %s)" % [b.display_name, found])
	# Will, 2026-12-22: "We have boats you could have used" (not the block jetski and Mini-Sub).
	for b in made:
		_check(b.craft_kind == "speedboat", "%s at the dock is a real model, not a block" % b.display_name)
		if b.model_id == "boat_old_rowboat": # lies 52 degrees off its own axis in the file
			var sz: Vector3 = b.get("_size_m")
			_check(sz.z > 4.4 and sz.x < 2.1, "the rowboat points along its hull (%s)" % sz)
	var s := made[0]
	for off: Vector3 in [Vector3(2.4, 0, 0), Vector3(-2.4, 0, 3.5), Vector3(2.0, 0, -4.0), Vector3(0, 0, 6.2)]:
		_check(PlayerController.nearest_vehicle(s.to_global(off)) == s, "the speedboat can be boarded from beside it, %s from its middle" % off)
	_check(PlayerController.nearest_vehicle(s.to_global(Vector3(-6.0, 0, 0))) == null, "not from 4.8 m off its side")
	_check(PlayerController.nearest_vehicle(s.to_global(Vector3(0, 0, 9.0))) == null, "not from 4 m ahead of its bow")
	await _audit_drivers()
	print("%s boat_board_audit: %d checks, %d failed" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _audit_drivers() -> void:
	GameSession.started = true
	GameSession.paused = false
	var player := (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(player)
	GameSession.player = player
	GameSession.set_active_pawn(player)
	await get_tree().physics_frame
	var rig := player.get_human_rig()
	_check(rig.is_visible_in_tree(), "driver visible before boarding")
	for key: String in ["jetski", "speedboat", "boat_fishing", "boat_old_rowboat", "boat_fishing_ship", "submarine"]:
		var boat := VehicleSpawner.spawn(self, key, Vector3(100, 1, 100), 0.73) as WatercraftVehicle
		_check(key == (boat.craft_kind if boat.model_id.is_empty() else boat.model_id), key + " spawned")
		var open := key != "submarine"
		for attempt in 2:
			var label := "%s boarding %d: " % [key, attempt + 1]
			player.global_position = boat.to_global(Vector3(boat._size_m.x * 0.5 + 0.8, 0, 0))
			player.enter_vehicle(boat)
			_check(boat.driver == player and player.current_vehicle == boat and GameSession.active_pawn == boat, label + "control")
			_check(player._col_shape.disabled and rig.is_visible_in_tree() == open, label + "collision and driver visibility")
			if open:
				var local := boat.global_transform.affine_inverse() * rig.global_transform
				_check(local.basis.z.dot(Vector3.BACK) > 0.99, label + "faces bow")
				_check_pose(rig, key, label)
				# Move the hull deterministically, then let the controller follow on its normal tick.
				boat.freeze = true
				boat.global_position += Vector3(1.5, 0.2, -2.0)
				boat.rotation += Vector3(0.12, 0.41, -0.09)
				await get_tree().physics_frame
				var moved := boat.global_transform.affine_inverse() * rig.global_transform
				_check(local.origin.distance_to(moved.origin) < 0.001 and local.basis.is_equal_approx(moved.basis), label + "follows turning hull")
				var eye := boat.get_telemetry()["fpv_offset"] as Vector3
				_check(eye.distance_to(moved.origin + Vector3.UP * 1.7) < 0.35, label + "first person at helm")
			player.set_first_person_hidden(true)
			_check(not rig.is_visible_in_tree(), label + "hidden in first person")
			if attempt == 0:
				player.set_first_person_hidden(false)
				_check(rig.is_visible_in_tree() == open, label + "return to chase view")
			player.exit_current_vehicle()
			_check(boat.driver == null and not player.is_in_vehicle and GameSession.active_pawn == player, label + "control released")
			_check(rig.is_visible_in_tree() and not player._col_shape.disabled and player.collision_layer != 0 and player.collision_mask != 0, label + "visible with collision on exit")
		boat.free()


func _check_pose(rig: Node3D, key: String, label: String) -> void:
	var sk := rig.get_meta("skel") as Skeleton3D
	var bones := rig.get_meta("bonemap") as Dictionary
	if rig.has_meta("story_player"):
		# Kit sits in his own recorded pose (Human.sit), not at the angles set for the plain bodies.
		var model := Human.build_model(str(rig.get_meta("model_kind")))
		add_child(model)
		Human.sit(model, key == "jetski")
		var own := model.get_meta("skel") as Skeleton3D
		var worst := 0.0
		for part: String in ["thigh_r", "thigh_l", "knee_r", "knee_l"]:
			var bone := sk.find_bone(bones[part])
			worst = maxf(worst, sk.get_bone_pose_rotation(bone).angle_to(own.get_bone_pose_rotation(bone)))
			if part.begins_with("knee"):
				_check(sk.get_bone_rest(bone).basis.get_rotation_quaternion().angle_to(sk.get_bone_pose_rotation(bone)) > 0.5, label + part + " is bent")
		_check(worst < 0.01, label + "%.3f rad off Kit's own seated pose" % worst)
		model.free()
		return
	var knee := sk.find_bone(bones["knee_r"])
	var rest := sk.get_bone_rest(knee).basis.get_rotation_quaternion()
	var bend := rest.angle_to(sk.get_bone_pose_rotation(knee))
	_check(absf(bend - (1.35 if key == "jetski" else 1.25)) < 0.01, label + "seated knee bend %f" % bend)
