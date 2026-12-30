extends Node
## Fixed-hour observations. Never spawn test agents or alter the regular population budget.
const STOPS := {"highlands": Vector2(-400,-515), "airfield": Vector2(-480,440),
	"suburbs_east": Vector2(649,-71), "arts_neon": Vector2(349,-171)}
var main: MainBootstrapper
var failures := {}
var valid := true

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var moving := "--moving-smoke" in args
	var crowd := "--crowd-smoke" in args
	if moving == crowd:
		print("CITY INVALID select one smoke mode. CITY-002 is on hold.")
		get_tree().quit(1)
		return
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("city_test")
	SettingsManager.graphics_quality = "low"
	SettingsManager.window_mode = "windowed"
	SettingsManager.vsync_enabled = false
	SettingsManager.apply_all()
	DisplayServer.window_set_size(Vector2i(1600,900))
	Engine.max_fps = 0
	seed(41729)
	GameSession.godmode = true
	main = load("res://scenes/main.tscn").instantiate() as MainBootstrapper
	add_child(main)
	await get_tree().physics_frame
	GameSession.day_speed_hours_per_min = 0.0
	var police := GameSession.get_module("police")
	if police != null:
		police.call("clear_wanted")
		police.set("enabled", false)
	for node in main.find_children("*", "", true, false):
		if node is WeatherDirector:
			node.auto_cycle = false
	GameSession.set_weather("clear")
	main.ped_mgr.activity_unavailable.connect(func(reason: StringName) -> void:
		failures[reason] = int(failures.get(reason, 0)) + 1)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	print("CITY setup ", SettingsManager.pedestrian_density, " traffic ", SettingsManager.traffic_density, " ", DisplayServer.window_get_size(), " ", RenderingServer.get_video_adapter_name())
	if BeachLife.shore.is_empty():
		print("CITY missing beach shoreline")
		valid = false
		await _finish_smoke()
		return
	var s: Dictionary = BeachLife.shore[BeachLife.shore.size() / 2]
	var sand: Vector3 = s.wet - s.out * 12.0
	var stops := STOPS.duplicate()
	stops["beach"] = Vector2(sand.x,sand.z)
	if moving:
		var layer := main.ped_mgr.get_node("DistantCrowd") as MultiMeshInstance3D
		var caps := CapsuleShape3D.new()
		caps.radius = 0.28
		caps.height = 1.4
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = caps
		q.collision_mask = PhysicsLayers.STATIC
		var move_dirs := {
			"arts_neon": Vector3(1, 0, 0),
			"airfield": Vector3(1, 0, 0),
			"beach": (s.out as Vector3).cross(Vector3.UP).normalized(),
		}
		for site: String in ["arts_neon", "airfield", "beach"]:
			GameSession.time_hours = 23 if site == "arts_neon" else 11
			var start_pt := WorldRegistry.find_safe_ground_point(stops[site])
			main.player.global_position = start_pt
			main.player.velocity = Vector3.ZERO
			main.player.reset_physics_interpolation()
			var dir: Vector3 = move_dirs[site]
			var yaw := atan2(dir.x, dir.z) + PI
			main.player.rotation.y = yaw
			var rig := GameSession.camera_rig as CameraRig
			if rig != null:
				rig.set("yaw", yaw)
			await get_tree().create_timer(3.5).timeout
			var promo_before := main.ped_mgr.promoted_from_distant
			var wall_hits := 0
			var road_drift := 0
			var road_samples := 0
			var ped_samples := 0
			var sample_accum := 0.0
			var times := PackedFloat64Array()
			var start_u := Time.get_ticks_usec()
			var last_u := start_u
			while last_u - start_u < 4000000:
				await get_tree().process_frame
				var now_u := Time.get_ticks_usec()
				var dt_s := (now_u - last_u) / 1000000.0
				times.append(dt_s * 1000.0)
				last_u = now_u
				var next_xz := main.player.global_position + dir * (4.5 * dt_s)
				var ground_y := WorldRegistry.get_terrain_height(next_xz.x, next_xz.z)
				var fl := WorldRegistry.walk_floor(Vector3(next_xz.x, main.player.global_position.y, next_xz.z))
				var ny := fl.y if fl.is_finite() else maxf(ground_y, main.player.global_position.y)
				main.player.global_position = Vector3(next_xz.x, ny, next_xz.z)
				sample_accum += dt_s
				if sample_accum >= 0.5:
					sample_accum = 0.0
					var space := main.get_world_3d().direct_space_state
					for p in main.ped_mgr._peds:
						if not is_instance_valid(p) or not p.is_civilian or p._ai_lod != 0:
							continue
						ped_samples += 1
						q.transform = Transform3D(Basis.IDENTITY, p.global_position + Vector3.UP * 1.05)
						if not space.intersect_shape(q, 1).is_empty():
							wall_hits += 1
						if p._state == PedestrianAgent.PedState.PATROL and not p.on_crossing() and p._flee_timer <= 0.0:
							road_samples += 1
							if WorldRegistry.is_point_on_road(p.global_position, 0.35):
								road_drift += 1
			times.sort()
			var fps := times.size() * 1000000.0 / maxf(1.0, float(last_u - start_u))
			var p95 := times[int(times.size() * 0.95)] if not times.is_empty() else 0.0
			await capture("moving_" + site)
			var site_ok := ped_samples > 0 and road_samples > 0 and wall_hits == 0 and road_drift == 0
			valid = valid and site_ok
			var promo_delta := main.ped_mgr.promoted_from_distant - promo_before
			print("CITY moving ", site, " ok=", site_ok, " agents=", main.ped_mgr._peds.size(), " batch=", layer.multimesh.visible_instance_count, " promoted+=", promo_delta, " wall_hits=", wall_hits, "/", ped_samples, " road_drift=", road_drift, "/", road_samples, " fps/p95=%.1f/%.2fms" % [fps, p95])
	elif crowd:
		var layer := main.ped_mgr.get_node("DistantCrowd") as MultiMeshInstance3D
		for site: String in ["highlands", "airfield", "arts_neon", "beach"]:
			GameSession.time_hours = 23 if site == "arts_neon" else 11
			main.player.global_position = WorldRegistry.find_safe_ground_point(stops[site])
			main.player.velocity = Vector3.ZERO
			main.player.reset_physics_interpolation()
			await get_tree().create_timer(4.5).timeout
			var times := PackedFloat64Array()
			var start_u := Time.get_ticks_usec()
			var last_u := start_u
			while last_u - start_u < 1500000:
				await get_tree().process_frame
				var now_u := Time.get_ticks_usec()
				times.append((now_u - last_u) / 1000.0)
				last_u = now_u
			times.sort()
			var fps := times.size() * 1000000.0 / maxf(1.0, float(last_u - start_u))
			var p95 := times[int(times.size() * 0.95)] if not times.is_empty() else 0.0
			await capture(site)
			var count := layer.multimesh.visible_instance_count
			var in_view := 0
			var fg_view := 0
			var camera := get_viewport().get_camera_3d()
			for i in count:
				var pos := layer.multimesh.get_instance_transform(i).origin + Vector3.UP
				if camera.is_position_in_frustum(pos) and camera.global_position.distance_to(pos) > 28.0:
					var ray := PhysicsRayQueryParameters3D.create(camera.global_position, pos, PhysicsLayers.WORLD_SOLID)
					if camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
						in_view += 1
			for p in main.ped_mgr._peds:
				if is_instance_valid(p) and camera.is_position_in_frustum(p.global_position + Vector3.UP):
					fg_view += 1
			print("CITY smoke ", site, " agents=", main.ped_mgr._peds.size(), " fg_view=", fg_view, " batch=", count, " bg_view=", in_view, " promoted=", main.ped_mgr.promoted_from_distant, " fps/p95=%.1f/%.2fms" % [fps, p95])
			valid = valid and count > 0 and not main.ped_mgr._peds.is_empty()
			if site == "beach":
				# Face out toward the ocean to verify shoreline crowd distribution directly.
				var out_dir: Vector3 = s.out
				main.player.rotation.y = atan2(out_dir.x, out_dir.z) + PI
				var rig := GameSession.camera_rig as CameraRig
				if rig != null:
					rig.set("yaw", atan2(out_dir.x, out_dir.z) + PI)
				await get_tree().create_timer(1.2).timeout
				await capture("beach_sea")
				var sea_fg := 0
				for p in main.ped_mgr._peds:
					if is_instance_valid(p) and camera.is_position_in_frustum(p.global_position + Vector3.UP):
						sea_fg += 1
				print("CITY smoke beach_sea agents=", main.ped_mgr._peds.size(), " fg_view=", sea_fg, " batch=", layer.multimesh.visible_instance_count)
	await _finish_smoke()

func _finish_smoke() -> void:
	# Release scene-owned emitters before draining the shared mixer.
	GameSession.started = false
	main.queue_free()
	await get_tree().process_frame
	print("CITY PASS" if valid else "CITY INVALID")
	await AuditRun.finish_after_audio(get_tree(), 0 if valid else 1)

## CITY-002 is on hold. Keep its route separate from both smoke modes.
func _run_matrix(stops: Dictionary) -> void:
	for hour in [8,17,23,2]:
		GameSession.time_hours = hour
		for site: String in stops:
			await observe(site, stops[site], hour)
			await capture(site + "_" + str(hour))
	print("CITY PASS" if valid else "CITY INVALID")
	get_tree().quit(0 if valid else 1)

func capture(label: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://build/city-review/")
	DirAccess.make_dir_recursive_absolute(dir)
	var image := get_viewport().get_texture().get_image()
	valid = image.save_png(dir + label + ".png") == OK and valid
	image.resize(640,360,Image.INTERPOLATE_LANCZOS)
	image.save_png(dir + label + "-preview.png")

func observe(site: String, xz: Vector2, hour: int) -> void:
	var focus := WorldRegistry.find_safe_ground_point(xz)
	var pawn := main.player
	pawn.velocity = Vector3.ZERO
	pawn.global_position = focus
	pawn.reset_physics_interpolation()
	var mgr := main.ped_mgr
	var traffic := main.get_node("TrafficDirector") as TrafficDirector
	await get_tree().create_timer(5.0).timeout
	var district := PedestrianManager.district_id_at(focus)
	var ok := BeachLife.near(focus,40.0) if site == "beach" else district == site
	var target := roundi(PedestrianManager.MAX_PEDS_LOW * SettingsManager.pedestrian_density * mgr.density_scale(focus))
	failures.clear()
	var people := {}
	var moving := {}
	var cars := {}
	var paths := {}
	var acts := {}
	var kinds := {}
	var roles := {}
	var samples := 0
	var total := 0
	var times := PackedFloat64Array()
	var gpu := 0.0
	var cpu := 0.0
	var draws := 0.0
	var rid := get_viewport().get_viewport_rid()
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < 10000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now-last)/1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		if now-start < samples*100000:
			continue
		samples += 1
		for p in mgr._peds:
			if not is_instance_valid(p) or not mgr._pool.is_active(p) or not p.is_civilian or p.global_position.distance_to(focus)>100:
				continue
			total += 1
			if not people.has(p):
				people[p] = p.global_position
				roles[p.role] = int(roles.get(p.role,0))+1
			if p.global_position.distance_to(people[p]) >= 1.0:
				moving[p] = true
			if p._beach != null:
				kinds[p._beach.kind] = true
			elif p._activity != null:
				acts[p._activity] = true
				if p._activity.arrived():
					kinds[p._activity.kind] = true
			elif p._target.is_finite() and p.global_position.distance_to(p._target) > 0.9 and p.global_position.distance_to(p._target) < 100:
				paths[p] = true
		for car in traffic._active:
			if is_instance_valid(car) and car is TrafficAgent3D and traffic._pool.is_active(car) and car.global_position.distance_to(focus)<=100:
				cars[car] = true
	var completed := []
	for act: PedActivity in acts:
		if act.done and act.arrived() and act._t >= act.dwell_s:
			completed.append(act.kind)
	times.sort()
	var n := times.size()
	ok = ok and pawn.global_position.distance_to(focus)<15 and GameSession.time_hours == hour and GameSession.weather == "clear" and samples >= 95
	valid = valid and ok
	print("CITY ",site," ",hour," ",focus," ok=",ok," target=",target," avg=%.1f" % (float(total)/samples)," unique/move/path/cars=", [people.size(),moving.size(),paths.size(),cars.size()]," roles=",roles," active=",kinds.keys()," completed=",completed," failed=",failures," fps/p95/gpu/renderCPU/draws=%.1f %.2f %.2f %.2f %.0f" % [n*1000000.0/(last-start),times[int(n*0.95)],gpu/n,cpu/n,draws/n])
