extends RefCounted
## Side-by-side review of the actual GLBs can catch a swapped source mesh even
## when all the controller, socket and orientation metadata agree with each other.
const Fleet = preload("res://tests/demo/vehicles.gd")
const Report = preload("res://tests/demo/report.gd")
const SIZE := Vector2i(960, 480)


func run(main: MainBootstrapper, report: Report) -> void:
	if not report.check(DisplayServer.get_name() != "headless", "profiles.gpu", "A GPU window is required"):
		return
	SettingsManager.graphics_quality = "medium"
	var studio := SubViewport.new()
	studio.size = SIZE
	studio.own_world_3d = true
	studio.transparent_bg = true
	studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	main.add_child(studio)
	var stage := Node3D.new()
	studio.add_child(stage)
	# Invisible support makes the silhouette measurable all the way to the tires.
	var floor_body := Build.static_box_body(Vector3(80, 1, 80), Vector3(0, -0.5, 0))
	floor_body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	stage.add_child(floor_body)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	stage.add_child(camera)
	camera.make_current()
	for side: int in [-1, 1]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-35, side * 50, 0)
		light.light_energy = 1.8 if side > 0 else 0.9
		stage.add_child(light)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	studio.find_world_3d().environment = env
	var ids := Fleet.indexed_models()
	var captured: Array[String] = []
	for id: String in ids:
		var entry := VehicleVisuals.load_vehicle_entry(id)
		var dims: Array = entry.get("godot_size_m", [])
		if not report.check(dims.size() == 3 and id.is_valid_filename(), "profiles.entry", id):
			continue
		# +X is screen right. Do not derive the view from the body's own basis.
		var vehicle := VehicleSpawner.spawn(stage, id, Vector3(0, 0.20, 0), PI * 0.5)
		if not report.check(vehicle != null and vehicle.has_node("BodyVisual"), "profiles.body", id):
			if vehicle != null:
				vehicle.queue_free()
			continue
		for tick: int in 65:
			await main.get_tree().physics_frame
		camera.size = maxf(float(dims[1]) * 1.4, float(dims[2]) * 0.65)
		camera.position = Vector3(0, float(dims[1]) * 0.5, 12)
		studio.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := studio.get_texture().get_image()
		if report.check(image != null and image.get_size() == SIZE, "profiles.readback", id):
			var filename := id + ".png"
			if report.check(image.save_png(report.out_dir.path_join(filename)) == OK, "profiles.output", id):
				captured.append(filename)
			_measure(id, image, camera, report)
		vehicle.queue_free()
		await main.get_tree().physics_frame
		VehicleVisuals.clear_scene_cache()
	studio.queue_free()
	report.metric("profiles", captured)
	report.check(captured.size() == ids.size() and captured.size() >= 25 and "scooter.png" in captured,
		"profiles.coverage", "Need every indexed car and bike facing screen right")


func _measure(id: String, image: Image, camera: Camera3D, report: Report) -> void:
	# Ignore very faint blended edges. Measure each end separately to catch one
	# axle floating, even when the other axle still touches the road.
	var bounds := Rect2i()
	var lowest: Array[int] = [-1, -1]
	for y: int in range(0, SIZE.y, 2):
		for x: int in range(0, SIZE.x, 2):
			if image.get_pixel(x, y).a < 0.5:
				continue
			var point := Vector2i(x, y)
			bounds = bounds.expand(point) if bounds.has_area() else Rect2i(point, Vector2i.ONE)
			lowest[1 if x >= SIZE.x / 2 else 0] = y
	var deck_y := camera.unproject_position(Vector3.ZERO).y
	var data := {"bounds": str(bounds), "floor_px": deck_y, "lowest_px": lowest}
	report.metric("profile." + id, data)
	report.check(bounds.size.x > SIZE.x * 0.35 and bounds.size.y > SIZE.y * 0.16
		and Rect2i(Vector2i.ZERO, SIZE).grow(-4).encloses(bounds), "profiles.crop", id, data)
	for y: int in lowest:
		var clearance := (deck_y - float(y)) * camera.size / SIZE.y
		report.check(y >= 0 and absf(clearance) <= 0.10, "profiles.ground", id,
			{"clearance_m": clearance, "floor_px": deck_y, "lowest_px": lowest})
