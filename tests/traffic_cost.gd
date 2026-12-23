extends Node3D
## What each car really costs when it stands in the street, one by one.
## Run in a real window: godot --windowed --resolution 1600x900 --path . res://tests/traffic_cost.tscn
## Prints one line per car: draws and triangles added (sun shadow included), video memory added,
## first load time, and frame time added by eight of them. COST_OUT=<folder> also saves a picture of each.

const COPIES := 8
const MEASURE := 60


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_SKY
	we.environment.sky = Sky.new()
	we.environment.sky.sky_material = ProceduralSkyMaterial.new()
	we.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	add_child(we)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.3, 0.3)
	ground.material_override = gm
	add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.position = Vector3(0.0, 5.0, 19.0)
	cam.look_at(Vector3(0.0, 0.5, 0.0))
	cam.make_current()
	var out := OS.get_environment("COST_OUT")
	var done := 0
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		if str(entry.get("vehicle_class", "")) != "car":
			continue
		var id := str(entry.get("id", ""))
		var base := await _measure()
		var t0 := Time.get_ticks_usec()
		var first := _car(id, 0)
		var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		if first == null:
			print("CAR_COST %s: no model file" % id)
			continue
		var one := await _measure()
		var all: Array[Node3D] = [first]
		for i in range(1, COPIES):
			all.append(_car(id, i))
		var many := await _measure()
		print("CAR_COST %s: draws %d, tris %d, video %.1f MB, first load %.0f ms, %d cars: draws %d, frame +%.2f ms, traffic today %s" % [
			id, one.draws - base.draws, one.tris - base.tris, one.video - base.video, load_ms, COPIES,
			many.draws - base.draws, many.ms - base.ms,
			"yes" if TrafficDirector.classify_traffic_entry(entry) != "" else "no"])
		if out != "":
			DirAccess.make_dir_recursive_absolute(out)
			get_viewport().get_texture().get_image().save_png(out.path_join(id + ".png"))
		for c in all:
			c.queue_free()
		VehicleVisuals.clear_scene_cache()
		done += 1
	print("TRAFFIC_COST PASS: %d cars" % done if done > 0 else "TRAFFIC_COST FAIL: no car has a model file")
	get_tree().quit(0 if done > 0 else 1)


func _car(id: String, i: int) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	holder.position = Vector3((float(i % 4) - 1.5) * 4.2, 0.0, 2.0 if i < 4 else -5.0)
	holder.rotation.y = 0.6
	if VehicleVisuals.attach_static_visuals(holder, id) == null:
		holder.free()
		return null
	return holder


func _measure() -> Dictionary:
	for i in 20:
		await RenderingServer.frame_post_draw
	var t0 := Time.get_ticks_usec()
	for i in MEASURE:
		await RenderingServer.frame_post_draw
	return {
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0 / float(MEASURE),
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"tris": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"video": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
	}
