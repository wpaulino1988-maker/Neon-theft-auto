class_name PlayerSwimHelper
extends RefCounted
## Pure RefCounted swimming helper driven directly from PlayerController._physics_process.

func step(player: PlayerController, dt: float, surface_y: float, cmd: PawnInput, move_dir: Vector3, mantle_helper: PlayerMantleHelper) -> void:
	var speed: float = PlayerController.SWIM_SPRINT_SPEED if cmd.sprint else PlayerController.SWIM_SPEED
	player.velocity.x = lerpf(player.velocity.x, move_dir.x * speed, minf(1.0, 5.5 * dt))
	player.velocity.z = lerpf(player.velocity.z, move_dir.z * speed, minf(1.0, 5.5 * dt))

	# Buoyancy toward surface_y - 1.25 (head above water); Space to climb out onto shore/docks
	var target_y: float = surface_y - 1.25
	var y_err: float = target_y - player.global_position.y
	player.velocity.y = clampf(y_err * 6.0, -3.5, 4.5)
	if cmd.jump_pressed:
		if mantle_helper != null and mantle_helper.try_start_mantle(player, player._facing_yaw):
			player.is_mantling = mantle_helper.is_mantling
			return
		player.velocity.y = 4.2
	elif cmd.crouch_pressed:
		player.velocity.y = -3.4

	if move_dir.length_squared() > 0.01:
		player._facing_yaw = lerp_angle(player._facing_yaw, atan2(move_dir.x, move_dir.z), minf(1.0, 8.0 * dt))
		if player._visual_root != null:
			player._visual_root.rotation.y = player._facing_yaw

	player.move_and_slide()
	if player._human_rig != null and player._human_rig.visible:
		player._walk_phase += (Vector2(player.velocity.x, player.velocity.z).length() + 1.2) * dt * 1.1
		Human.animate(player._human_rig, player._walk_phase, true)
