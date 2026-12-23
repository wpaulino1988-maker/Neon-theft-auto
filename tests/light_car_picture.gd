extends Node3D
## Picture tool, not a check: today's car on the left, its light copy (TrafficCarLibrary) on the
## right, from the same spot, at three distances, front and back, saved as PNG files. Run it in a window:
##   godot --path . res://tests/light_car_picture.tscn
## Settings from the environment: LC_CARS (comma list, default every car with a light copy),
## LC_OUT (folder, default user://light_cars), LC_NIGHT=1, LC_PAINT=9c1a1c (both in this colour). Prints the draw calls of each side.

const DISTANCES := [3.0, 8.0, 25.0]
const VIEWS := {"front": 0.62, "back": PI - 0.62}

var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment


func _ready() -> void:
	get_window().size = Vector2i(1600, 700)
	_stage(OS.get_environment("LC_NIGHT") == "1")
	var out := OS.get_environment("LC_OUT")
	if out == "":
		out = "user://light_cars"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var ids: Array[String] = []
	for s in OS.get_environment("LC_CARS").split(",", false):
		ids.append(s)
	if ids.is_empty():
		for entry: Dictionary in VehicleVisuals.list_all_vehicles():
			if TrafficCarLibrary.has(str(entry.get("id", ""))):
				ids.append(str(entry["id"]))
	for id in ids:
		await _shoot(id, out)
	print("LIGHT_CAR_PICTURE: %d cars, files in %s" % [ids.size(), ProjectSettings.globalize_path(out)])
	get_tree().quit()


func _shoot(id: String, out: String) -> void:
	var base := await _draws()
	var full := Node3D.new()
	add_child(full)
	VehicleVisuals.attach_static_visuals(full, id)
	if OS.get_environment("LC_PAINT") != "" and TrafficCarLibrary.takes_paint(id):
		CarSpecAndModHelper.apply_paint_tint(full, _own_paint(id), id)
	var today := await _draws() - base
	var copy := Node3D.new()
	add_child(copy)
	var light := TrafficCarLibrary.build(id, _own_paint(id))
	if light == null:
		print("LIGHT_CAR_PICTURE: %s has no light copy" % id)
		full.queue_free()
		copy.queue_free()
		return
	copy.add_child(light)
	if OS.get_environment("LC_NIGHT") == "1":
		TrafficCarLibrary.set_lights(light, 2.4, 0.9)
	full.visible = false
	var after := await _draws() - base
	print("LIGHT_CAR_PICTURE: %s today %d draws, light copy %d (with their shadows)" % [id, today, after])
	var size := VehicleVisuals.load_vehicle_entry(id).get("godot_size_m", [2.0, 1.3, 4.5]) as Array
	var long := float(size[2])
	for side: String in VIEWS:
		for d: float in DISTANCES:
			var turn: float = VIEWS[side]
			var back := d + long * 0.5
			_cam.position = Vector3(0.0, 1.55 + d * 0.03, back)
			_cam.fov = clampf(rad_to_deg(2.0 * atan(long * 0.40 / back)), 5.0, 60.0)
			_cam.look_at(Vector3(0.0, float(size[1]) * 0.45, 0.0))
			var pair := Image.create_empty(1600, 700, false, Image.FORMAT_RGB8)
			for car: Node3D in [full, copy]:
				full.visible = car == full
				copy.visible = car == copy
				car.rotation.y = turn
				await _draws()
				var shot := get_viewport().get_texture().get_image()
				shot.convert(Image.FORMAT_RGB8)
				pair.blit_rect(shot, Rect2i(400, 0, 798, 700), Vector2i(0 if car == full else 802, 0))
			pair.save_png("%s/%s_%s_%dm.png" % [out, id, side, roundi(d)])
	full.queue_free()
	copy.queue_free()


## The colour the full model has now, so both sides wear the same paint.
func _own_paint(id: String) -> int:
	var given := OS.get_environment("LC_PAINT")
	return given.hex_to_int() if given != "" else int(TrafficCarLibrary.FACTORY_PAINT.get(id, 0xb8bcc2))


func _draws() -> int:
	for i in 5:
		await RenderingServer.frame_post_draw
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


func _stage(night: bool) -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	_sun.shadow_enabled = true
	_sun.light_energy = 0.25 if night else 1.6
	_sun.light_color = Color(0.6, 0.7, 1.0) if night else Color(1.0, 0.9, 0.76)
	add_child(_sun)
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_horizon_color = Color(0.75, 0.75, 0.75)
	mat.ground_horizon_color = Color(0.6, 0.56, 0.5)
	mat.ground_bottom_color = Color(0.25, 0.23, 0.2)
	sky.sky_material = mat
	_env.sky = sky
	_env.background_energy_multiplier = 0.06 if night else 1.0
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.25
	_env.glow_enabled = night
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.3, 0.3)
	gm.roughness = 0.85
	ground.material_override = gm
	add_child(ground)
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.position = Vector3(0.0, 1.6, 9.0)
	_cam.look_at(Vector3(0.0, 0.6, 0.0))
	_cam.make_current()
