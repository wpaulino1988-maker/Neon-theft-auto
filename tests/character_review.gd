extends Node3D

func _ready() -> void:
	SettingsManager.graphics_quality = "medium"
	SettingsManager.window_mode = "windowed"
	SettingsManager.apply_all()
	DisplayServer.window_set_size(Vector2i(960, 720))
	get_viewport().scaling_3d_scale = 1.0
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-36, 28, 0)
	add_child(light)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36,0.43,0.50)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.7
	var cam := Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.85
	add_child(cam)
	cam.make_current()
	var actor := Human.build_model("peter")
	add_child(actor)
	await get_tree().process_frame
	var sk := actor.get_meta("skel") as Skeleton3D
	for bone in ["spine_05_014","neck_01_0119","neck_02_0120","head_0121","upperarm_l_","upperarm_r_"]:
		var idx := Human._find_bone_like(sk, bone)
		if idx >= 0:
			print(bone, " ", sk.to_global(sk.get_bone_global_pose(idx).origin))
	var sheet := Image.create_empty(1440,720,false,Image.FORMAT_RGB8)
	for row in 2:
		Human.animate(actor, PI/2, row == 1, 0.7, 0.49, true)
		for i in 3:
			var center := Vector3(0,1.63,0)
			cam.position = center + Vector3.BACK.rotated(Vector3.UP, i * PI / 2) * 3
			cam.look_at(center)
			for frame in 3:
				await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(480,360,Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0,0,480,360), Vector2i(i * 480,row * 360))
	var out := OS.get_environment("SNAP_DIR")
	var ok := sheet.save_png(out.path_join("player.png")) == OK
	actor.queue_free()
	var poses := [Human.Gaits.HANDS_UP_LOOP, Human.Gaits.COWER_LOOP, Human.Gaits.LEAN_LOOP,
		Human.Gaits.DUCK, Human.Gaits.SIDESTEP, Human.Gaits.FLINCH, Human.Gaits.SPRINT_START, Human.Gaits.SPRINT_STOP]
	var lineup := Image.create_empty(8 * 228, 3 * 360, false, Image.FORMAT_RGB8)
	cam.size = 2.6
	for row in 3:
		var person := Human.build_model(["vip_suit", "ubc", "nathan"][row])
		add_child(person)
		await get_tree().process_frame
		Human.prepare_pedestrian(person)
		cam.position = Vector3(1.4, 1.15, 3.0)
		cam.look_at(Vector3(0, 1.1, 0))
		for col in poses.size():
			Human.animate_once(person, poses[col], 0.48, 1.0)
			for frame in 2:
				await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(480,360,Image.INTERPOLATE_LANCZOS)
			lineup.blit_rect(img, Rect2i(126,0,228,360), Vector2i(col * 228,row * 360))
		person.queue_free()
	ok = lineup.save_png(out.path_join("motions.png")) == OK and ok
	get_tree().quit(0 if ok else 1)
