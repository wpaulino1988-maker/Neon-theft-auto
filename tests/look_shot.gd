extends Node
## Any views of the real game, with the GPU cost of each. Run with a window, never headless.
## Env: SNAP_DIR, LOOK_QUALITY (low|medium|high|ultra_high), LOOK_SHOTS = shots split by ";", each
##   name|eye x,y,z|target x,y,z|fov|hour|weather|wetness
## Heights are metres above the ground (or the sea) below. The simulation is held still.
## No save or settings file is touched.

const GPU_FRAMES := 30


func _ready() -> void:
	var out := OS.get_environment("SNAP_DIR")
	var quality := OS.get_environment("LOOK_QUALITY")
	if quality.is_empty():
		quality = "medium"
	var shots := OS.get_environment("LOOK_SHOTS").split(";", false)
	if out.is_empty() or shots.is_empty():
		push_error("look_shot needs SNAP_DIR and LOOK_SHOTS")
		get_tree().quit(1)
		return
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("look_shot_saves")
	SettingsManager.graphics_quality = quality
	SettingsManager.window_mode = "windowed"
	SettingsManager.apply_all()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	seed(41729)
	GameSession.godmode = true
	var world := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 40:
		await get_tree().physics_frame
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere")
	var lamps := world.find_children("*", "WorldBiomeDecorator", true, false)
	var cam := Camera3D.new()
	add_child(cam)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var last_xz := Vector2.ZERO
	var failed := false
	for shot: String in shots:
		var f := shot.strip_edges().split("|")
		if f.size() < 7:
			push_error("Bad shot: " + shot)
			failed = true
			continue
		var eye_node := _resolve_node_vec(world, f[1])
		var tgt_node := _resolve_node_vec(world, f[2])
		var eye: Vector3 = eye_node["v"]
		var target: Vector3 = tgt_node["v"]
		var xz := Vector2(eye.x, eye.z)
		if xz.distance_to(last_xz) > 60.0: # stream the districts round the new spot
			world.process_mode = Node.PROCESS_MODE_INHERIT
			GameSession.player.global_position = WorldRegistry.find_safe_ground_point(xz) + Vector3.UP * 0.2
			for i in 30:
				await get_tree().physics_frame
			last_xz = xz
		world.process_mode = Node.PROCESS_MODE_DISABLED
		for layer in world.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).hide()
		if not eye_node["abs"]:
			eye.y += maxf(WorldRegistry.get_terrain_height(eye.x, eye.z), 0.0)
		if not tgt_node["abs"]:
			target.y += maxf(WorldRegistry.get_terrain_height(target.x, target.z), 0.0)
		cam.far = CameraChaseMath.compute_far_clip(quality)
		cam.fov = f[3].to_float()
		cam.position = eye
		cam.look_at(target)
		cam.make_current()
		for edge_node in get_tree().get_nodes_in_group(EdgeScenery.GROUP):
			edge_node.call("_process", 0.016)
		GameSession.time_hours = f[4].to_float()
		GameSession.weather = f[5]
		sky.call("apply_state", f[4].to_float(), f[5])
		sky.call("set_wetness", f[6].to_float())
		for rig in lamps:
			(rig as WorldBiomeDecorator)._process(0.51)
		for i in 40: # let the incremental sky and any temporal effect settle
			await RenderingServer.frame_post_draw
		var gpu := PackedFloat32Array()
		for i in GPU_FRAMES:
			await RenderingServer.frame_post_draw
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		gpu.sort()
		var img := get_viewport().get_texture().get_image()
		if img.save_png(out.path_join(f[0] + ".png")) != OK:
			failed = true
		print("LOOK_SHOT %s gpu_ms=%.2f draws=%d tris=%d" % [f[0], gpu[GPU_FRAMES >> 1],
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
	print("LOOK_SHOT ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func _resolve_node_vec(world: Node, s: String) -> Dictionary:
	if s.begins_with("@") and s.contains(":"):
		var parts := s.substr(1).split(":", false, 1)
		var node := world.find_child(parts[0], true, false) as Node3D
		if node != null:
			return {"v": node.global_transform * _vec(parts[1]), "abs": true}
	return {"v": _vec(s), "abs": false}


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float()) if p.size() == 3 else Vector3.ZERO
