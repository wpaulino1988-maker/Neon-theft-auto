extends Node
## Fixed views of the actual game. See tools/look_review.ps1. No gameplay or save edits.
## Frames to wait after the hour jumps. The sky's light reaches the shade one step a frame; with 12
## frames, pictures taken at noon right after a night one had black walls and trunks (Low, 2026-12-23).
const SKY_SETTLES := 40
const VIEWS := [
	["avenue", Vector3(3, 3.28, 16), Vector3(3, 4, -24), 60.0],
	["pavement", Vector3(2, 2.25, 13), Vector3(1, 1.65, 8), 48.0],
	["bank", Vector3(-5, 3.25, 5), Vector3(-21, 5, -16), 55.0],
	["skyline", Vector3(9, 5, 22), Vector3(16, 20, -17), 63.0],
	["bridge", Vector3(-245, 26, -52), Vector3(-290, 5, 0), 54.0],
	["coast", Vector3(400, 14, 470), Vector3(440, 1, 520), 55.0],
]
const LIGHT := [
	["day", 11.5, "clear", 0.06],
	["dusk", 17.55, "sunset_haze", 0.06],
	["night", 22.5, "clear", 0.06],
	["rain", 22.5, "rain", 0.88],
]
## LOOK_SET=demo: the demo slice's route (docs/superpowers/plans/2026-12-22-demo-slice.md) at
## its own hours, in its clear weather and in sunset haze for comparison. Eye and target heights
## are metres above the ground under them.
const DEMO_VIEWS := [
	["plaza_start", Vector3(13, 2.2, 21), Vector3(1, 1.2, 4), 55.0],
	["avenue_south", Vector3(4, 3.0, 40), Vector3(3, 1.5, 130), 58.0],
	["boulevard_mid", Vector3(6, 3.0, 220), Vector3(5, 1.5, 320), 58.0],
	["crossroads", Vector3(140, 4.0, 322), Vector3(170, 0.5, 345), 58.0],
	["salt_spray_wash", Vector3(150, 4.0, 590), Vector3(175, 1.0, 548), 55.0],
	["coast_to_jetty", Vector3(390, 4.0, 670), Vector3(475, 0.5, 720), 55.0],
	["jetty_boats", Vector3(455, 3.0, 735), Vector3(480, 0.3, 752), 55.0],
	["sea_looking_back", Vector3(475, 3.0, 860), Vector3(470, 2.0, 690), 60.0],
]
const DEMO_LIGHT := [
	["start", 17.5, "clear", 0.0], # DemoDirector.START_HOUR; 17.9 is about 5 minutes in
	["sunset", 17.9, "clear", 0.0],
	["end", 18.3, "clear", 0.0],
	["sunset_haze", 17.9, "sunset_haze", 0.0],
]
## LOOK_SET=pilot: Highlands woodland pilot (Rect2(-460, -600, 120, 120)) looking across the
## clearing, road cutting, and eastern rock bank. Eye and target heights are metres above ground.
const PILOT_VIEWS := [
	["pilot_walk", Vector3(-405.0, 1.75, -548.0), Vector3(-372.0, 1.2, -508.0), 58.0],
	["pilot_chase", Vector3(-400.0, 22.0, -588.0), Vector3(-400.0, 1.0, -518.0), 60.0],
]
## Cross the spawn avenue facing the same patch, then look along the paved edge.
const GROUND_VIEWS := [
	["opposite", Vector3(-13, 3.0, 17), Vector3(25, 0.1, 23), 51.0],
	["median", Vector3(0, 3.0, 19), Vector3(25, 0.1, 23), 51.0],
	["near", Vector3(12, 3.0, 21), Vector3(25, 0.1, 23), 51.0],
	["forecourt", Vector3(18, 2.0, 22), Vector3(25, 0.1, 23), 51.0],
	["edge", Vector3(14, 2.0, 12), Vector3(14, 0.1, 36), 53.0],
]
const GROUND_PASSES := [
	["normal", 11.5, "clear", 0.06],
	["no_occlusion", 11.5, "clear", 0.06],
	["filter_16x", 11.5, "clear", 0.06],
	["paving_mask", 11.5, "clear", 0.06],
]
var results: Array[Dictionary] = []
var failed := false

func _ready() -> void:
	var out := OS.get_environment("SNAP_DIR")
	var quality := OS.get_environment("LOOK_QUALITY")
	if out.is_empty() or quality not in ["low", "medium", "high", "ultra_high"]:
		push_error("Use tools/look_review.ps1")
		get_tree().quit(1)
		return
	SettingsManager.graphics_quality = quality
	SettingsManager.window_mode = "windowed"
	SettingsManager.apply_all()
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	seed(41729)
	GameSession.godmode = true
	print("LOOK_REVIEW loading main")
	var world := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	print("LOOK_REVIEW attaching main")
	add_child(world)
	print("LOOK_REVIEW waiting for physics")
	for i in 40:
		await get_tree().physics_frame
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere")
	var lamps := world.find_children("*", "WorldBiomeDecorator", true, false)
	var cam := Camera3D.new()
	add_child(cam)
	var look_set := OS.get_environment("LOOK_SET")
	var demo_set := look_set == "demo"
	var pilot_set := look_set == "pilot"
	var courtyard := look_set == "courtyard"
	var aerial := look_set == "air_ground"
	var ground_set := look_set == "ground" or courtyard or aerial
	var paving: Array[MultiMeshInstance3D] = []
	var preset_filter := get_viewport().anisotropic_filtering_level
	var views: Array = DEMO_VIEWS if demo_set else (PILOT_VIEWS if pilot_set else VIEWS)
	var lights: Array = DEMO_LIGHT if demo_set else LIGHT
	if ground_set:
		views = GROUND_VIEWS
		lights = GROUND_PASSES
	if courtyard:
		# Between the two S3 offices. Approach the same spot across both slab seams.
		views = []
		for z in [3, 16, 26, 27, 34, 40, 44, 45]:
			views.append(["office_%02d" % z, Vector3(129.4, 1.8, z), Vector3(129.4, 0.1, 49), 58.0])
		lights = [GROUND_PASSES[0], GROUND_PASSES[-1]]
		_report_office_ground(world)
	if aerial:
		views = []
		for height in [45, 110, 185, 215, 260, 395]:
			views.append(["air_%03d" % height, Vector3(129.4, height, 16), Vector3(129.4, 0.1, 49), 58.0])
		lights = [GROUND_PASSES[0], ["old_range", 11.5, "clear", 0.06], GROUND_PASSES[-1]]
		var found_downtown := false
		for district: DistrictChunk3D in world.find_children("*", "DistrictChunk3D", true, false):
			if district.district_id == "downtown":
				var seam := district.to_local(Vector3(154, 0, 25))
				if not is_finite(DistrictPaving.top_over(district, Vector2(seam.x, seam.z))):
					push_error("Missing Downtown plaza edge at X154 Z25")
					failed = true
			var style := district.architectural_style
			var paving_mat := Build.terrace_mat(StringName(style)) if DistrictPaving.TERRACE.has(style) else Build.plaza_mat()
			for batch: MultiMeshInstance3D in district.find_children("*", "MultiMeshInstance3D", true, false):
				if batch.material_override == paving_mat and batch.multimesh != null and batch.multimesh.mesh == DistrictBatchHelper.get_unit_box_mesh():
					paving.append(batch)
					found_downtown = found_downtown or district.district_id == "downtown"
					if batch.visibility_range_end != 0.0:
						push_error("Paving has an aerial cutoff in " + district.district_id)
						failed = true
					print("AIR paving ", district.district_id, " ", batch.multimesh.instance_count, " at ", batch.to_global(batch.custom_aabb.get_center()), " range ", batch.visibility_range_end)
		if not found_downtown:
			push_error("Missing Downtown paving batches")
			failed = true
		GameSession.player.set_physics_process(false)
	var sheet := Image.create_empty(lights.size() * 448, views.size() * 252, false, Image.FORMAT_RGB8)
	for row in views.size():
		var view: Array = (views[row] as Array).duplicate()
		var eye: Vector3 = view[1]
		# Stream distant districts around the viewpoint before holding the simulation still.
		if aerial:
			world.process_mode = Node.PROCESS_MODE_INHERIT
			GameSession.player.global_position = eye + Vector3.UP * WorldRegistry.get_terrain_height(eye.x, eye.z)
			GameSession.player.reset_physics_interpolation()
			for frame in 30:
				await get_tree().physics_frame
		elif courtyard or (row >= 4 and not demo_set and not pilot_set and not ground_set) or ((demo_set or pilot_set) and Vector2(eye.x, eye.z).length() > 60.0):
			world.process_mode = Node.PROCESS_MODE_INHERIT
			var player_spot := WorldRegistry.find_safe_ground_point(Vector2(eye.x, eye.z))
			if courtyard:
				var base := Vector3(eye.x, WorldRegistry.get_terrain_height(eye.x, eye.z), eye.z)
				var space := cam.get_world_3d().direct_space_state
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(base + Vector3.UP * 1.5, base - Vector3.UP, PhysicsLayers.WORLD_SOLID))
				if hit.is_empty() or (hit.normal as Vector3).y < 0.9:
					push_error("No walk floor for " + str(view[0]))
					failed = true
					break
				player_spot = hit.position
				GameSession.player.velocity = Vector3.ZERO
			GameSession.player.global_position = player_spot + Vector3.UP * 0.2
			for frame in 30:
				await get_tree().physics_frame
			if courtyard:
				print("COURTYARD ", view[0], " pawn ", GameSession.player.global_position, " floor ", player_spot)
		if demo_set or pilot_set or ground_set: # heights above the ground (or the sea) under the eye and the target
			var tgt: Vector3 = view[2]
			var terrain := WorldRegistry.terrain_node as IslandTerrain3D if pilot_set else null
			eye.y += terrain.sample_mesh_height(eye.x, eye.z) if terrain != null else maxf(WorldRegistry.get_terrain_height(eye.x, eye.z), 0.0)
			tgt.y += terrain.sample_mesh_height(tgt.x, tgt.z) if terrain != null else maxf(WorldRegistry.get_terrain_height(tgt.x, tgt.z), 0.0)
			view[1] = eye
			view[2] = tgt
		world.process_mode = Node.PROCESS_MODE_DISABLED
		if (pilot_set or ground_set) and is_instance_valid(GameSession.player):
			GameSession.player.hide()
		for layer in world.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).hide()
		cam.far = CameraChaseMath.compute_far_clip(quality)
		cam.fov = view[3]
		cam.position = eye
		cam.look_at(view[2])
		cam.make_current()
		for col in lights.size():
			var light: Array = lights[col]
			GameSession.time_hours = light[1]
			GameSession.weather = light[2]
			sky.call("apply_state", light[1], light[2])
			sky.call("set_wetness", light[3])
			if ground_set:
				if light[0] == "old_range":
					for batch in paving:
						batch.visibility_range_end = 240.0 if quality == "low" else 380.0
				get_viewport().use_occlusion_culling = light[0] != "no_occlusion"
				get_viewport().anisotropic_filtering_level = Viewport.ANISOTROPY_16X if light[0] == "filter_16x" else preset_filter
				Build._apply_plaza_wetness(Build.plaza_mat(), light[3])
				if light[0] == "paving_mask":
					SurfaceBox.set_look(Build.plaza_mat(), Color(1, 0, 1), 1.0)
			# The lamp pool normally updates every half-second. Refresh it even when time is frozen.
			for rig in lamps:
				(rig as WorldBiomeDecorator)._process(0.51)
			if row == 0 and col == 2 and look_set == "standard":
				var lit := 0
				for lamp in world.find_children("StreetLampPool_*", "SpotLight3D", true, false):
					if (lamp as SpotLight3D).is_visible_in_tree():
						lit += 1
				print("Downtown active streetlights ", lit)
				if lit == 0:
					failed = true
			for frame in SKY_SETTLES:
				await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var key := "%s_%s" % [view[0], light[0]]
			if img.save_png(out.path_join(key + ".png")) != OK or img.get_size() != Vector2i(1920, 1080):
				failed = true
			_measure(img, key, cam)
			if aerial and light[0] == "old_range":
				for batch in paving:
					batch.visibility_range_end = 0.0
			img.convert(Image.FORMAT_RGB8)
			img.resize(448, 252, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(col * 448, row * 252))
	if sheet.save_png(out.path_join("overview.png")) != OK:
		failed = true
	var report := FileAccess.open(out.path_join("review.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"quality": quality, "scale": get_viewport().scaling_3d_scale,
		"gpu": RenderingServer.get_video_adapter_name(), "views": results}, "\t"))
	report.close()
	print("LOOK_REVIEW ", "FAIL" if failed else "PASS", " ", results.size())
	if ground_set:
		await AuditRun.finish_after_audio(get_tree(), 1 if failed else 0)
	else:
		get_tree().quit(1 if failed else 0)

func _report_office_ground(world: Node) -> void:
	var terrain := WorldRegistry.terrain_node as IslandTerrain3D
	for district: DistrictChunk3D in world.find_children("*", "DistrictChunk3D", true, false):
		if district.district_id != "downtown":
			continue
		for z in range(12, 61):
			var at := Vector2(129.4, z) - Vector2(district.global_position.x, district.global_position.z)
			var top := DistrictPaving.top_over(district, at) + district.global_position.y
			print("GROUND z=", z, " plaza=", top, " mesh=", terrain.sample_mesh_height(129.4, z))
		return
	push_error("Missing Downtown district")
	failed = true


func _measure(img: Image, key: String, cam: Camera3D) -> void:
	var values := PackedFloat32Array()
	var dark := 0
	var white := 0
	for y in range(0, img.get_height(), 6):
		for x in range(0, img.get_width(), 6):
			var l := img.get_pixel(x, y).get_luminance()
			values.append(l)
			dark += int(l < 0.02)
			white += int(l > 0.98)
	values.sort()
	var n := values.size()
	if values[n - 1] - values[0] < 0.03:
		failed = true
	results.append({"shot": key, "eye": str(cam.position), "fov": cam.fov,
		"p05": values[int(n * 0.05)], "median": values[n >> 1], "p95": values[int(n * 0.95)],
		"near_black_pct": dark * 100.0 / n, "near_white_pct": white * 100.0 / n,
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)})
	print("VIEW ", key)
