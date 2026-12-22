extends Node
## Real-renderer (Vulkan Forward+) automated visual, vehicle-catalog, camera, and gameplay QA suite.
## Captures 7 live screenshots and enforces strict runtime assertions:
##   01_downtown_day.png       — Downtown Plaza midday (player, road, buildings, grass, trees, HUD)
##   02_downtown_night.png     — Downtown Plaza at 22:30 night + rain + wet asphalt + lit towers
##   03a_car_chase_cam.png     — Live gameplay chase camera while driving (verifies HUD & follow cam)
##   03_car_driving.png        — Starter McLaren F1 driving & steering (3/4 close-up of wheels)
##   04_carjack_traffic.png    — Carjacked live traffic car driving (wheels, no floating light boxes)
##   05_bike_riding.png        — Starter Street Motorcycle ridden at speed (rider pose, no fling)
##   06_hero_buildings.png     — Speed Shop + streamed & grounded Ferrari F40 showcase + Bank
## Plus:
##   - Live gameplay chase camera orientation/distance assertions (car & motorcycle)
##   - Real steering & heading yaw turn assertion (front wheels steer, rear fixed, car turns)
##   - Safe vehicle exit checks (player visible, collision restored, grounded, not flung)
##   - Showcase car world-AABB grounding check (no floating showroom cars)
##   - Live Downtown traffic grounding & no-floating-light-box check
##   - Aftermarket wheel-pack swap hub-centering audit
##   - Full vehicle catalog audit across ALL cars (GEVP) AND ALL motorcycles (BikeVehicle)
##   - On-foot walk + Job beacon grounding + Pursuit heat-1 activation checks

var _failures: Array[String] = []
var _warnings: Array[String] = []
var _shot_metrics: Dictionary = {}
var _shot_order: Array[String] = []
var _thumbnails: Array[Image] = []
var _perf_samples: Dictionary = {}
var _vehicle_grounding: Dictionary = {}
var _spawn_pose_info: Dictionary = {}
var _quick_mode: bool = false

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("[QA FAIL] " + msg)

func _warn(msg: String) -> void:
	_warnings.append(msg)
	print("[QA WARN] " + msg)

func _ready() -> void:
	_quick_mode = OS.get_environment("QUICK_QA") == "1"
	var out_dir := OS.get_environment("SNAP_DIR")
	if out_dir == "":
		out_dir = OS.get_user_data_dir().path_join("snapshots")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	if main_scene == null:
		printerr("VISUAL_TEST_FAIL: Failed to load scenes/main.tscn")
		get_tree().quit(1)
		return
	var inst := main_scene.instantiate()
	add_child(inst)

	# Let world, shaders, physics, traffic, and starter fleet settle
	for _i in 40:
		await get_tree().physics_frame
	for _i in 8:
		await get_tree().process_frame

	var gs: Node = get_node("/root/GameSession")
	var wr: Node = get_node("/root/WorldRegistry")
	var player: PlayerController = gs.player as PlayerController
	_check(player != null, "Player missing from GameSession")
	_check(wr.active_vehicles.size() >= 2, "Starter fleet missing (count=%d)" % wr.active_vehicles.size())
	if player == null or wr.active_vehicles.size() < 2:
		_finish(out_dir)
		return

	var game_cam := get_viewport().get_camera_3d()
	_check(game_cam != null, "Live gameplay Camera3D missing at boot")

	var snap_cam := Camera3D.new()
	snap_cam.fov = 62.0
	add_child(snap_cam)

	# ------------------------------------------------------------------
	# 1) Downtown Day Spawn + Pose Check + On-Foot Walk Verification
	# ------------------------------------------------------------------
	var walk_start := player.global_position
	_check_player_spawn_pose(player)
	await _save_shot(out_dir.path_join("01_downtown_day.png"), "01_downtown_day")
	print("[SNAP] 01_downtown_day saved (player=%s quick=%s)" % [str(walk_start), str(_quick_mode)])
	_record_perf("spawn_day")

	Input.action_press("move_forward")
	for _i in 20:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var walk_dist := Vector2(player.global_position.x - walk_start.x, player.global_position.z - walk_start.z).length()
	# 20 steps with a real start: 0.56 m at a 3.2 m/s jog.
	_check(walk_dist > 0.45, "Player failed to walk forward on foot (dist=%.2fm)" % walk_dist)
	_check(absf(player.global_position.y - walk_start.y) < 1.2, "Player fell/jumped unexpectedly while walking (dy=%.2fm)" % (player.global_position.y - walk_start.y))

	# ------------------------------------------------------------------
	# 2) Downtown Night + Rain Atmosphere & Lit Windows
	# ------------------------------------------------------------------
	var atmo: Node = get_tree().get_first_node_in_group(&"world_atmosphere")
	if atmo != null and atmo.has_method("apply_state"):
		gs.time_hours = 22.5
		gs.weather = "rain"
		atmo.call("apply_state", 22.5, "rain")
		if atmo.has_method("set_wetness"):
			atmo.call("set_wetness", 0.85)
		# Let the incremental sky finish filtering the previous daylight reflections.
		for _i in 16:
			await RenderingServer.frame_post_draw
		# The street lamp pool refreshes every 0.5 s: at 60 FPS 16 frames ended before it lit.
		await get_tree().create_timer(1.2).timeout
		await _save_shot(out_dir.path_join("02_downtown_night.png"), "02_downtown_night")
		print("[SNAP] 02_downtown_night saved")
		if _shot_metrics.has("01_downtown_day") and _shot_metrics.has("02_downtown_night"):
			var day_m: Dictionary = _shot_metrics["01_downtown_day"] as Dictionary
			var night_m: Dictionary = _shot_metrics["02_downtown_night"] as Dictionary
			var day_l := float(day_m.get("mean_luma", 0.5))
			var night_l := float(night_m.get("mean_luma", 0.5))
			var night_p95 := float(night_m.get("p95_luma", 0.0))
			print("[LUMA] day_mean=%.3f night_mean=%.3f night_p95=%.3f ratio=%.2f" % [day_l, night_l, night_p95, night_l / maxf(0.001, day_l)])
			_check(night_l < day_l * 0.72, "Night scene too bright/washed out! night_mean=%.3f day_mean=%.3f" % [night_l, day_l])
			_check(night_p95 > 0.22, "Night scene lacks bright neon/window highlights! night_p95=%.3f" % night_p95)
		# Restore crisp midday for vehicle & landmark inspections
		gs.time_hours = 11.5
		gs.weather = "clear"
		atmo.call("apply_state", 11.5, "clear")
		if atmo.has_method("set_wetness"):
			atmo.call("set_wetness", 0.15)
		for _i in 16:
			await RenderingServer.frame_post_draw

	# ------------------------------------------------------------------
	# 2b) Shot 19: Downtown 3-Car Wheel-Level Grounding + Perf Gate
	# ------------------------------------------------------------------
	var vehicles_node := inst.get_node_or_null("Vehicles")
	var dt_test_cars: Array[CarVehicle] = []
	if vehicles_node != null:
		var r8 := VehicleSpawner.spawn(vehicles_node, "audi_r8_v10", Vector3(3.8, 1.88, 22.5), PI) as CarVehicle
		var hilux := VehicleSpawner.spawn(vehicles_node, "toyota_hilux", Vector3(-3.8, 1.88, 22.5), PI) as CarVehicle
		if r8 != null:
			dt_test_cars.append(r8)
		if hilux != null:
			dt_test_cars.append(hilux)
		for _i in 30:
			await get_tree().physics_frame
		var space := player.get_world_3d().direct_space_state
		var dt_ground_list: Array[CarVehicle] = []
		if wr.active_vehicles[0] is CarVehicle:
			dt_ground_list.append(wr.active_vehicles[0] as CarVehicle)
		dt_ground_list.append_array(dt_test_cars)
		for gc: CarVehicle in dt_ground_list:
			var max_abs_dy := 0.0
			var worst_dy := 0.0
			var wheels_info: Dictionary = {}
			var road_ref_y := gc.global_position.y
			for w in gc.wheel_array:
				if w == null or w.wheel_node == null:
					continue
				var wp := (w.wheel_node as Node3D).global_position
				var rq := PhysicsRayQueryParameters3D.create(wp + Vector3(0.0, 1.5, 0.0), wp + Vector3(0.0, -2.0, 0.0), PhysicsLayers.WORLD_SOLID)
				var hit := space.intersect_ray(rq)
				if not hit.is_empty():
					var road_y := (hit["position"] as Vector3).y
					road_ref_y = road_y
					var tire_bottom_y := wp.y - float(w.tire_radius)
					var dy := tire_bottom_y - road_y
					wheels_info[str(w.name)] = snappedf(dy, 0.001)
					if absf(dy) > max_abs_dy:
						max_abs_dy = absf(dy)
						worst_dy = dy
					_check(absf(dy) < 0.08, "[downtown_ground:%s:%s] Wheel sunken/floating dy=%.3fm (tire_bot=%.3f road_y=%.3f)" % [gc.model_id, w.name, dy, tire_bottom_y, road_y])
			var body_aabb := _world_aabb(gc.get_node_or_null("BodyVisual") as Node3D) if gc.get_node_or_null("BodyVisual") != null else AABB()
			var body_min_y := body_aabb.position.y if body_aabb.size.length_squared() > 0.001 else road_ref_y
			_check(body_min_y >= road_ref_y - 0.05, "[downtown_ground:%s] Chassis sunk below road! body_min_y=%.3f road_y=%.3f" % [gc.model_id, body_min_y, road_ref_y])
			_vehicle_grounding[gc.model_id] = {
				"worst_dy_m": snappedf(worst_dy, 0.001),
				"body_clear_m": snappedf(body_min_y - road_ref_y, 0.001),
				"wheels_dy_m": wheels_info,
			}
		snap_cam.global_position = Vector3(8.5, 2.55, 28.5)
		snap_cam.look_at(Vector3(0.0, 2.1, 19.5), Vector3.UP)
		snap_cam.make_current()
		for _i in 4:
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("19_sandbox_grounding.png"), "19_sandbox_grounding")
		print("[SNAP] 19_sandbox_grounding saved")
		var p3 := _record_perf("downtown_3cars")
		_check(float(p3["video_mb"]) < 1050.0, "VRAM exceeded budget with 3 hero cars: %.1fMB >= 1050.0MB" % float(p3["video_mb"]))
		_check(int(p3["draw_calls"]) < 1600, "Draw calls exceeded budget with 3 hero cars: %d >= 1600" % int(p3["draw_calls"]))
		_check(int(p3["tris"]) < 950000, "Rendered tris exceeded budget with 3 hero cars: %d >= 950000" % int(p3["tris"]))
		for tc: CarVehicle in dt_test_cars:
			tc.queue_free()
		for _i in 3:
			await get_tree().process_frame
		if game_cam != null:
			game_cam.make_current()

	# ------------------------------------------------------------------
	# 3) Starter McLaren F1: Chase Cam, Drive, Real Left Turn, Wheel Audit, Exit
	# ------------------------------------------------------------------
	var saved_ped_density := SettingsManager.pedestrian_density
	SettingsManager.pedestrian_density = 0.0
	var ped_mgr := inst.find_child("PedestrianManager", true, false)
	if ped_mgr != null and ped_mgr.has_method("_sync_population"):
		ped_mgr.call("_sync_population")
	for _i in 4:
		await get_tree().process_frame

	var car: CarVehicle = wr.active_vehicles[0] as CarVehicle
	_check(car != null, "Starter vehicle[0] is not CarVehicle")
	if car != null:
		if game_cam != null:
			game_cam.make_current()
		player.enter_vehicle(car)
		for _i in 10:
			await get_tree().physics_frame
			await get_tree().process_frame
		var car_start := car.global_position
		Input.action_press("move_forward")
		for _i in 32:
			await get_tree().physics_frame

		# Verify & capture the REAL player gameplay chase camera before turning/switching
		var live_cam := get_viewport().get_camera_3d()
		var car_fwd_pre := (-car.global_transform.basis.z).normalized()
		if live_cam != null and live_cam != snap_cam:
			_verify_chase_camera(live_cam, car.global_position, car_fwd_pre, "car_chase_cam")
		await _save_shot(out_dir.path_join("03a_car_chase_cam.png"))
		print("[SNAP] 03a_car_chase_cam saved")

		# Now steer left and assert the wheels AND car heading genuinely turn left
		var yaw_before := atan2(car_fwd_pre.x, car_fwd_pre.z)
		Input.action_press("move_left")
		for _i in 28:
			await get_tree().physics_frame
		var car_fwd_post := (-car.global_transform.basis.z).normalized()
		var yaw_after := atan2(car_fwd_post.x, car_fwd_post.z)
		var yaw_delta := wrapf(yaw_after - yaw_before, -PI, PI)
		var fl_steer := float(car.front_left_wheel.rotation.y) if car.front_left_wheel != null else 0.0
		var rl_steer := float(car.rear_left_wheel.rotation.y) if car.rear_left_wheel != null else 0.0
		_check(absf(fl_steer) > 0.04, "Starter car front wheel did not visibly turn on steer input (fl_rot_y=%.3f)" % fl_steer)
		_check(absf(rl_steer) < 0.02, "Starter car rear wheel turned on steer input! (rl_rot_y=%.3f)" % rl_steer)
		_check(yaw_delta > 0.05, "Starter car failed to turn left (yaw_delta=%.3f rad)" % yaw_delta)

		var car_spd := car.linear_velocity.length()
		var car_moved := car.global_position.distance_to(car_start)
		print("[CAR] model=%s pos=%s speed=%.1fm/s moved=%.1fm yaw_turn=%.2frad" % [car.model_id, str(car.global_position), car_spd, car_moved, yaw_delta])
		_check(car_moved > 3.0 and car_spd > 4.0, "Starter car failed to drive smoothly (moved=%.2fm speed=%.2fm/s)" % [car_moved, car_spd])
		_check(car.global_position.y > 0.8 and car.global_position.y < 3.0, "Starter car floating or sunk (y=%.2fm)" % car.global_position.y)
		_audit_car_wheels(car, "starter_" + car.model_id)

		Input.action_release("move_forward")
		snap_cam.make_current()
		for _i in 2:
			var cr := car.global_transform.basis.x
			var cf := (-car.global_transform.basis.z).normalized()
			snap_cam.global_position = car.global_position - cr * 4.4 + cf * 2.2 + Vector3(0.0, 1.35, 0.0)
			snap_cam.look_at(car.global_position + Vector3(0.0, 0.55, 0.0), Vector3.UP)
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("03_car_driving.png"), "03_car_driving")
		print("[SNAP] 03_car_driving saved")

		Input.action_release("move_left")
		var car_exit_pos := car.global_position
		player.exit_current_vehicle()
		for _i in 8:
			await get_tree().physics_frame
		_verify_safe_exit(player, car_exit_pos, wr, "starter_car")

	if _quick_mode:
		snap_cam.global_position = Vector3(24.0, 18.0, 24.0)
		snap_cam.look_at(Vector3(0.0, 1.65, 0.0), Vector3.UP)
		snap_cam.make_current()
		for _i in 4:
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("17_junction_downtown.png"), "17_junction_downtown")
		print("[SNAP] 17_junction_downtown saved")
		inst.free()
		snap_cam.free()
		VehicleVisuals.clear_scene_cache()
		await get_tree().process_frame
		_finish(out_dir)
		return

	# ------------------------------------------------------------------
	# 4) Live Traffic Grounding Audit + Carjack Live Traffic Car
	# ------------------------------------------------------------------
	var traffic_dir := inst.get_node_or_null("TrafficDirector")
	var traffic_target: Node3D = null
	if traffic_dir != null:
		var pool_agents: Array = traffic_dir.call("get_pool_agents") as Array if traffic_dir.has_method("get_pool_agents") else []
		var eligible_ids: Dictionary = {}
		for ve: Dictionary in VehicleVisuals.list_all_vehicles():
			if TrafficDirector.classify_traffic_entry(ve) != "":
				eligible_ids[str(ve.get("id", ""))] = true
		var distinct_pool_ids: Dictionary = {}
		var cat_counts: Dictionary = {"passenger": 0, "civil_service": 0, "exotic": 0}
		var emergency_in_pool := 0
		var glb_floating_lamps := 0
		for pa_v: Variant in pool_agents:
			if pa_v is TrafficCar:
				var pa := pa_v as TrafficCar
				distinct_pool_ids[pa.model_id] = true
				cat_counts[pa.traffic_category] = int(cat_counts.get(pa.traffic_category, 0)) + 1
				if pa.model_id in TrafficDirector.EMERGENCY_IDS:
					emergency_in_pool += 1
				if pa._used_glb and (pa.get_node_or_null("ProcHeadlight") != null or pa.get_node_or_null("ProcTaillight") != null):
					glb_floating_lamps += 1
		print("[TRAFFIC_POOL] size=%d distinct=%d/%d passenger=%d civil=%d exotic=%d emergency=%d" % [
			pool_agents.size(), distinct_pool_ids.size(), eligible_ids.size(),
			int(cat_counts["passenger"]), int(cat_counts["civil_service"]), int(cat_counts["exotic"]), emergency_in_pool
		])
		_check(pool_agents.size() >= 24, "TrafficDirector pool_size below 24 (got %d)" % pool_agents.size())
		_check(emergency_in_pool == 0, "TrafficDirector pool contains emergency vehicles (%d)" % emergency_in_pool)
		_check(glb_floating_lamps == 0, "GLB TrafficAgent3D has floating procedural BoxMesh lamps (%d)" % glb_floating_lamps)
		_check(distinct_pool_ids.size() >= mini(15, eligible_ids.size()) and distinct_pool_ids.size() == eligible_ids.size(),
			"TrafficDirector pool missing eligible catalog cars (distinct=%d eligible=%d)" % [distinct_pool_ids.size(), eligible_ids.size()])
		_check(int(cat_counts["passenger"]) > 0 and int(cat_counts["civil_service"]) > 0 and int(cat_counts["exotic"]) > 0,
			"TrafficDirector pool missing passenger/civil/exotic category mix")

		var checked_traffic := 0
		for ch in traffic_dir.get_children():
			if ch is TrafficCar and (ch as Node3D).visible:
				var tc := ch as Node3D
				checked_traffic += 1
				# Pick a Downtown traffic car (avoid river bridge outskirts at x=-155m)
				if traffic_target == null and Vector2(tc.global_position.x, tc.global_position.z).length() < 125.0:
					traffic_target = tc
				# Real ground (road, bridge deck or terrain mesh) under the car, not the height function.
				var t_drop := GroundProbe.drop(tc, 1.0)
				if t_drop < -0.6 or t_drop > 1.5:
					_warn("Traffic car %s off the ground: %.2f m above the surface below, pos=%s" % [tc.name, t_drop, str(tc.global_position)])
		if traffic_target == null:
			for ch in traffic_dir.get_children():
				if ch is TrafficCar and (ch as Node3D).visible:
					traffic_target = ch as Node3D
					break
		print("[TRAFFIC] Audited %d visible live traffic cars" % checked_traffic)

	if traffic_target != null:
		var old_fwd := traffic_target.global_transform.basis.z
		traffic_target.call("enter_seat", player)
		for _i in 8:
			await get_tree().physics_frame
		var jacked := player.current_vehicle as CarVehicle
		_check(jacked != null, "Carjacking traffic car failed to seat player in CarVehicle")
		if jacked != null:
			var new_fwd := -jacked.global_transform.basis.z
			_check(old_fwd.normalized().dot(new_fwd.normalized()) > 0.85, "Carjacked car flipped backwards! dot=%.2f" % old_fwd.normalized().dot(new_fwd.normalized()))
			Input.action_press("move_forward")
			for _i in 35:
				await get_tree().physics_frame
			Input.action_press("move_right")
			for _i in 15:
				await get_tree().physics_frame
			print("[CARJACK] model=%s pos=%s speed=%.1fm/s" % [jacked.model_id, str(jacked.global_position), jacked.linear_velocity.length()])
			_check(jacked.linear_velocity.length() > 3.0, "Carjacked traffic car failed to drive (speed=%.2fm/s)" % jacked.linear_velocity.length())
			_audit_car_wheels(jacked, "carjack_" + jacked.model_id)

			var jf := -jacked.global_transform.basis.z
			var jr := jacked.global_transform.basis.x
			snap_cam.global_position = jacked.global_position + jr * 4.5 + jf * 2.0 + Vector3(0.0, 1.4, 0.0)
			snap_cam.look_at(jacked.global_position + Vector3(0.0, 0.6, 0.0), Vector3.UP)
			snap_cam.make_current()
			for _i in 4:
				await get_tree().process_frame
			await _save_shot(out_dir.path_join("04_carjack_traffic.png"))
			print("[SNAP] 04_carjack_traffic saved")

			Input.action_release("move_right")
			Input.action_release("move_forward")
			var jack_exit_pos := jacked.global_position
			player.exit_current_vehicle()
			for _i in 8:
				await get_tree().physics_frame
			_verify_safe_exit(player, jack_exit_pos, wr, "carjack_car")
			_teleport_rigid_body(jacked, Transform3D(Basis.IDENTITY, Vector3(-90.0, 1.8, 30.0)))
			var p_mod_step4: Node = gs.call("get_module", "police") as Node
			if p_mod_step4 != null and p_mod_step4.has_method("clear_wanted"):
				p_mod_step4.call("clear_wanted")
	else:
		_warn("No active traffic car found near Downtown during carjack test")

	# ------------------------------------------------------------------
	# 5) Starter Street Motorcycle: Chase Cam, Mount, Ride, Lean, Rider, Exit
	# ------------------------------------------------------------------
	var saved_traffic_density := SettingsManager.traffic_density
	SettingsManager.traffic_density = 0.0
	if traffic_dir != null and traffic_dir.has_method("_step_ring_recycle"):
		traffic_dir.call("_step_ring_recycle")

	var bike: BikeVehicle = wr.active_vehicles[1] as BikeVehicle
	_check(bike != null, "Starter vehicle[1] is not BikeVehicle")
	if bike != null:
		if game_cam != null:
			game_cam.make_current()
		var bike_before := bike.global_position
		player.enter_vehicle(bike)
		for _i in 10:
			await get_tree().physics_frame
			await get_tree().process_frame
		_check(player.visible, "Player became invisible on open-seat motorcycle")
		_check(bike.global_position.distance_to(bike_before) < 1.5, "Motorcycle jumped/flung on mount! dist=%.2fm" % bike.global_position.distance_to(bike_before))

		Input.action_press("move_forward")
		for _i in 45:
			await get_tree().physics_frame
		for _i in 2:
			await get_tree().process_frame
		if game_cam != null:
			_verify_chase_camera(game_cam, bike.global_position, bike.global_transform.basis.z.normalized(), "bike_chase_cam")
		Input.action_press("move_right")
		for _i in 12:
			await get_tree().physics_frame

		var bike_spd := bike.linear_velocity.length()
		var bike_moved := bike.global_position.distance_to(bike_before)
		print("[BIKE] pos=%s speed=%.1fm/s moved=%.1fm rot=%s" % [str(bike.global_position), bike_spd, bike_moved, str(bike.rotation_degrees)])
		_check(bike_moved > 2.5 and bike_spd > 3.5, "Motorcycle failed to ride smoothly (moved=%.2fm speed=%.2fm/s)" % [bike_moved, bike_spd])
		_check(absf(bike.global_position.y - bike_before.y) < 1.5, "Motorcycle flung vertically! dy=%.2fm" % (bike.global_position.y - bike_before.y))
		_check(absf(bike.rotation_degrees.z) < 55.0 and absf(bike.rotation_degrees.x) < 45.0, "Motorcycle flipped over! rot=%s" % str(bike.rotation_degrees))

		Input.action_release("move_forward")
		snap_cam.make_current()
		for _i in 2:
			var bf := bike.global_transform.basis.z
			var br := bike.global_transform.basis.x
			snap_cam.global_position = bike.global_position - bf * 3.2 + br * 2.2 + Vector3(0.0, 1.55, 0.0)
			snap_cam.look_at(bike.global_position + Vector3(0.0, 0.85, 0.0), Vector3.UP)
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("05_bike_riding.png"))
		print("[SNAP] 05_bike_riding saved")

		Input.action_release("move_right")
		var bike_exit_pos := bike.global_position
		player.exit_current_vehicle()
		for _i in 8:
			await get_tree().physics_frame
		_verify_safe_exit(player, bike_exit_pos, wr, "starter_bike")

	SettingsManager.traffic_density = saved_traffic_density
	if traffic_dir != null and traffic_dir.has_method("_step_ring_recycle"):
		traffic_dir.call("_step_ring_recycle")
	SettingsManager.pedestrian_density = saved_ped_density
	if ped_mgr != null and ped_mgr.has_method("_sync_population"):
		ped_mgr.call("_sync_population")

	# ------------------------------------------------------------------
	# 6) Hero Buildings + Grounded Ferrari F40 Showcase Verification
	# ------------------------------------------------------------------
	# Move player near APEXi Speed Shop (-38, 1.5, 28) and wait >0.6s for HeroLightCullTimer
	player.global_position = Vector3(-42.0, 1.7, 14.0)
	for _i in 45:
		await get_tree().physics_frame
		await get_tree().process_frame

	var speed_shop := _find_hero_speed_shop(inst, "speed_shop_volt")
	_check(speed_shop != null, "Downtown APEXi Speed Shop not found")
	if speed_shop != null:
		var near_root := speed_shop.find_child("_NearDetails", true, false) as Node3D
		_check(near_root != null, "Speed Shop _NearDetails failed to stream in when player approached")
		if near_root != null:
			var showcase_body := near_root.find_child("BodyVisual", true, false) as Node3D
			_check(showcase_body != null, "Speed Shop showcase car BodyVisual missing")
			if showcase_body != null:
				var sb_aabb := _world_aabb(showcase_body)
				var shop_ground_y := speed_shop.global_position.y
				var clearance := sb_aabb.position.y - shop_ground_y
				print("[HERO] Showcase F40 world_min_y=%.3f shop_y=%.3f clearance=%.3fm" % [sb_aabb.position.y, shop_ground_y, clearance])
				_check(absf(clearance) < 0.25, "Speed Shop showcase car floating or buried! clearance=%.3fm" % clearance)

	var parked_bikes: Array[Node3D] = []
	for pb_n in inst.find_children("ParkedBike_*", "Node3D", true, false):
		if pb_n is Node3D and (pb_n as Node3D).has_meta(&"parked_bike_id"):
			parked_bikes.append(pb_n as Node3D)
	_check(parked_bikes.size() >= 2, "Expected >= 2 streamed parked bikes near Downtown/SpeedShop (found %d)" % parked_bikes.size())
	var w3d: World3D = get_viewport().find_world_3d()
	for pb in parked_bikes:
		var bv := pb.get_node_or_null("BodyVisual") as Node3D
		_check(bv != null and bv.get_child_count() >= 3, "Parked bike %s missing BodyVisual or separated wheels (children=%d)" % [pb.name, bv.get_child_count() if bv != null else 0])
		var pb_aabb := _world_aabb(pb)
		_check(pb_aabb.size.length() > 1.2, "Parked bike %s has empty/tiny AABB: %s" % [pb.name, str(pb_aabb.size)])
		var local_ground_y := float(wr.call("get_terrain_height", pb.global_position.x, pb.global_position.z))
		if w3d != null and w3d.direct_space_state != null:
			var rq := PhysicsRayQueryParameters3D.create(
				Vector3(pb.global_position.x, pb_aabb.end.y + 0.5, pb.global_position.z),
				Vector3(pb.global_position.x, pb.global_position.y - 3.0, pb.global_position.z),
				PhysicsLayers.WORLD_SOLID
			)
			rq.collide_with_areas = false
			var own_sb := pb.get_node_or_null("BikeStaticCollider") as StaticBody3D
			if own_sb != null:
				rq.exclude = [own_sb.get_rid()]
			var rhit: Dictionary = w3d.direct_space_state.intersect_ray(rq)
			if not rhit.is_empty():
				local_ground_y = (rhit["position"] as Vector3).y
		var pb_clear := pb_aabb.position.y - local_ground_y
		print("[PARKED_BIKE] %s min_y=%.3f ground_y=%.3f clearance=%.3fm" % [pb.name, pb_aabb.position.y, local_ground_y, pb_clear])
		_check(absf(pb_clear) <= 0.20, "Parked bike %s not grounded within 0.20m! clearance=%.3fm" % [pb.name, pb_clear])

	snap_cam.global_position = Vector3(-52.0, 2.7, 10.5)
	snap_cam.look_at(Vector3(-42.5, 1.9, 20.5), Vector3.UP)
	snap_cam.make_current()
	for _i in 4:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("06_hero_buildings.png"))
	print("[SNAP] 06_hero_buildings saved")

	# ------------------------------------------------------------------
	# 7) Phase 3 Gameplay Loop: Job + Pursuit Grounding + HUD + Garage ECU Upgrade
	# ------------------------------------------------------------------
	var jd := inst.get_node_or_null("JobDirector")
	var pm := GameSession.get_module("police") as PoliceModule
	var gs_station: Node = GameSession.get_module("garage")
	var econ := inst.get_node_or_null("PlayerEconomy")
	if car != null:
		if game_cam != null:
			game_cam.make_current()
		player.enter_vehicle(car)
		for _i in 6:
			await get_tree().physics_frame

	if jd != null:
		jd.call("start_nearest_job")
		var bpos: Vector3 = jd.call("get_beacon_position") as Vector3
		var ground_y: float = GroundProbe.ground_y(get_viewport().find_world_3d(), bpos, [], 3.0)
		_check(bool(jd.call("is_beacon_active")), "Job beacon failed to activate on job start")
		_check(not is_nan(ground_y) and absf(bpos.y - ground_y) < 3.5, "Job beacon floating/buried (beacon_y=%.2f real ground_y=%.2f)" % [bpos.y, ground_y])

	if pm != null and pm.enabled:
		var chase_from: Vector3 = (GameSession.active_pawn as Node3D).global_position if is_instance_valid(GameSession.active_pawn) else player.global_position
		pm.report_crime(2, chase_from)
		pm._spawn_cruiser(chase_from)
		for _i in 25:
			await get_tree().physics_frame
			await get_tree().process_frame
		_check(pm.wanted_stars >= 2, "Police failed to reach 2 stars")
		var interceptors: Array[PoliceCruiserAgent] = pm.get_active_cruisers()
		_check(interceptors.size() >= 1, "Police 2 stars spawned 0 cruisers")
		for ic: PoliceCruiserAgent in interceptors:
			if is_instance_valid(ic):
				# Two checks, both on the real ground (ray): wheels on the surface below, and that
				# surface is not a building (bridges and raised decks are fine; roofs are not).
				var ic_drop := GroundProbe.drop(ic, 1.0)
				var ic_under := _solid_below(ic)
				print("[PURSUIT] interceptor pos=%s drop=%.2fm on=%s" % [str(ic.global_position), ic_drop, ic_under])
				_check(ic_drop > -0.6 and ic_drop < 1.5, "Pursuit interceptor floating or sunk: %.2f m above the real ground" % ic_drop)
				_check(not ic_under.contains("BuildingColliders"), "Pursuit interceptor spawned on a roof! y=%.2f on %s" % [ic.global_position.y, ic_under])

	await _save_shot(out_dir.path_join("07_job_and_pursuit.png"))
	print("[SNAP] 07_job_and_pursuit saved")

	if pm != null:
		pm.clear_wanted()
	if jd != null:
		jd.call("fail_active_job")

	# Verify Garage ECU Stage 1 upgrade actually increases live GEVP CarVehicle torque & speed
	if car != null and gs_station != null and econ != null:
		var base_torque := float(car.max_torque)
		var base_speed := float(car.max_speed_mps)
		econ.call("grant_upgrade", "ecu_stage_1")
		gs_station.call("apply_owned_upgrades_to_vehicle", car)
		print("[GARAGE] ECU upgrade torque: %.1f -> %.1f | max_speed: %.1f -> %.1f" % [base_torque, float(car.max_torque), base_speed, float(car.max_speed_mps)])
		_check(float(car.max_torque) > base_torque * 1.10, "ECU Stage 1 upgrade did not increase GEVP max_torque!")
		_check(float(car.max_speed_mps) > base_speed * 1.10, "ECU Stage 1 upgrade did not increase GEVP max_speed_mps!")

	if car != null and player.current_vehicle != null:
		player.exit_current_vehicle()
		for _i in 6:
			await get_tree().physics_frame

	# ------------------------------------------------------------------
	# 7b) Island-Wide Aerial Verification (River Bridge, Motorsport Park, Coastline)
	# ------------------------------------------------------------------
	snap_cam.global_position = Vector3(-245.0, 26.0, -52.0)
	snap_cam.look_at(Vector3(-290.0, 5.0, 0.0), Vector3.UP)
	snap_cam.make_current()
	for _i in 6:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("08_river_bridge_aerial.png"))
	print("[SNAP] 08_river_bridge_aerial saved")

	snap_cam.global_position = Vector3(-560.0, 48.0, 125.0)
	snap_cam.look_at(Vector3(-560.0, 2.0, 210.0), Vector3.UP)
	for _i in 6:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("09_motorsport_aerial.png"))
	print("[SNAP] 09_motorsport_aerial saved")

	# Highlands trees + Marina road aerials
	snap_cam.global_position = Vector3(-470.0, 75.0, -440.0)
	snap_cam.look_at(Vector3(-520.0, 44.0, -540.0), Vector3.UP)
	for _i in 6:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("10_highlands_aerial.png"))
	print("[SNAP] 10_highlands_aerial saved")

	snap_cam.global_position = Vector3(400.0, 14.0, 470.0)
	snap_cam.look_at(Vector3(440.0, 1.0, 520.0), Vector3.UP)
	for _i in 6:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("11_marina_roads.png"))
	print("[SNAP] 11_marina_roads saved")

	# ------------------------------------------------------------------
	# 7c) UH-60 Helicopter Blades & Valkyrie Jetpack Character Verification
	# ------------------------------------------------------------------
	var heli: HelicopterVehicle = null
	for v_v: Variant in wr.active_vehicles:
		if v_v is HelicopterVehicle:
			heli = v_v as HelicopterVehicle
			break
	_check(heli != null, "UH-60 Helicopter missing from starter fleet")
	if heli != null:
		# Spin up rotors briefly to confirm clean single-set centered hub rotation
		heli._rotor_speed = 12.0
		for _i in 12:
			await get_tree().physics_frame
			await get_tree().process_frame
		var hp := heli.global_position
		snap_cam.global_position = hp + Vector3(8.5, 5.2, 7.5)
		snap_cam.look_at(hp + Vector3(0.0, 2.1, 0.0), Vector3.UP)
		snap_cam.make_current()
		for _i in 4:
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("12_helicopter_uh60.png"))
		print("[SNAP] 12_helicopter_uh60 saved")

	var flight_mod := gs.call("get_module", "flight_suit") as FlightSuitModule
	_check(flight_mod != null, "FlightSuitModule missing from GameSession")
	if flight_mod != null:
		player.global_position = Vector3(0.0, 4.2, 24.0)
		player.velocity = Vector3.ZERO
		flight_mod.set_suit_active(true)
		flight_mod.is_flying = true
		player.flight_override = true
		for _i in 12:
			await get_tree().physics_frame
			await get_tree().process_frame
		var pp := player.global_position
		snap_cam.global_position = pp + Vector3(-1.7, 1.85, 2.3)
		snap_cam.look_at(pp + Vector3(0.0, 1.25, 0.0), Vector3.UP)
		snap_cam.make_current()
		for _i in 4:
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("13_jetpack_character.png"))
		print("[SNAP] 13_jetpack_character saved")
		flight_mod.set_suit_active(false)

	# ------------------------------------------------------------------
	# 7d) Gate 1 Dedicated Pedestrian Impact Tumble Verification
	# ------------------------------------------------------------------
	if car != null:
		SettingsManager.pedestrian_density = 0.0
		if ped_mgr != null and ped_mgr.has_method("_sync_population"):
			ped_mgr.call("_sync_population")
		SettingsManager.traffic_density = 0.0
		if traffic_dir != null and traffic_dir.has_method("_step_ring_recycle"):
			traffic_dir.call("_step_ring_recycle")
		_teleport_rigid_body(car, Transform3D(Basis.IDENTITY, Vector3(3.5, 1.72, -60.0)))
		car.steering_input = 0.0
		player.enter_vehicle(car)
		for _i in 6:
			await get_tree().physics_frame
		var car_fwd := (-car.global_transform.basis.z).normalized()
		var test_ped := PedestrianAgent.new()
		inst.add_child(test_ped)
		test_ped.reset_for_spawn(car.global_position + car_fwd * 5.5)
		test_ped._walk_speed = 0.0
		test_ped._threat_accum = -100.0
		Input.action_press("move_forward")
		car.linear_velocity = car_fwd * 16.0
		var hit_seen := false
		for _i in 22:
			await get_tree().physics_frame
			if test_ped._state == PedestrianAgent.PedState.LETHAL_TUMBLE:
				hit_seen = true
				for _j in 2:
					await get_tree().physics_frame
				break
		Input.action_release("move_forward")
		_check(hit_seen and test_ped.hp <= 0.0 and test_ped._state == PedestrianAgent.PedState.LETHAL_TUMBLE, "Shot 14: car failed to lethally launch pedestrian (hp=%.1f)" % test_ped.hp)
		_check(car.linear_velocity.length() >= 10.0, "Shot 14: car stopped on pedestrian impact (speed=%.2fm/s)" % car.linear_velocity.length())
		snap_cam.make_current()
		for _i in 3:
			snap_cam.global_position = test_ped.global_position + car.global_transform.basis.x * 4.8 - car_fwd * 2.5 + Vector3(0.0, 1.9, 0.0)
			snap_cam.look_at(test_ped.global_position + Vector3(0.0, 0.7, 0.0), Vector3.UP)
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("14_ped_impact.png"))
		print("[SNAP] 14_ped_impact saved")
		test_ped.queue_free()
		player.exit_current_vehicle()
		var p_mod: Node = gs.call("get_module", "police") as Node
		if p_mod != null and p_mod.has_method("clear_wanted"):
			p_mod.call("clear_wanted")
		SettingsManager.traffic_density = saved_traffic_density
		SettingsManager.pedestrian_density = saved_ped_density

	# ------------------------------------------------------------------
	# 7e) Gate 2 RoadGraph [F4] Debug Overlay Aerial Verification
	# ------------------------------------------------------------------
	var rg_overlay := inst.get_node_or_null("RoadGraphDebugOverlay")
	_check(rg_overlay != null, "RoadGraphDebugOverlay missing from MainBootstrapper")
	if rg_overlay != null:
		rg_overlay.call("set_overlay_visible", true)
		_check(bool(rg_overlay.call("is_overlay_visible")), "RoadGraphDebugOverlay failed to toggle visible")
		snap_cam.global_position = Vector3(65.0, 115.0, 95.0)
		snap_cam.look_at(Vector3(0.0, 2.0, 0.0), Vector3.UP)
		snap_cam.make_current()
		for _i in 4:
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("15_road_graph_downtown.png"))
		print("[SNAP] 15_road_graph_downtown saved")

		snap_cam.global_position = Vector3(-120.0, 260.0, 140.0)
		snap_cam.look_at(Vector3(-240.0, 5.0, -120.0), Vector3.UP)
		for _i in 4:
			await get_tree().process_frame
		await _save_shot(out_dir.path_join("16_road_graph_island.png"))
		print("[SNAP] 16_road_graph_island saved")
		rg_overlay.call("set_overlay_visible", false)

	# 7b) Gate 3 Welded Junction Pad & Traffic Signal Close-Ups
	snap_cam.global_position = Vector3(24.0, 18.0, 24.0)
	snap_cam.look_at(Vector3(0.0, 1.65, 0.0), Vector3.UP)
	for _i in 4:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("17_junction_downtown.png"))
	print("[SNAP] 17_junction_downtown saved")

	var ring_junc_node: RoadGraph.RoadNode = null
	var fallback_ring_node: RoadGraph.RoadNode = null
	var rg: RoadGraph = wr.get("road_graph") as RoadGraph
	if rg != null:
		for n_var: Variant in rg.nodes.values():
			var rn := n_var as RoadGraph.RoadNode
			if rn == null or rn.connected_edge_ids.size() < 3:
				continue
			var touches_ring := false
			for eid_s: String in rn.connected_edge_ids:
				var e := rg.edges.get(StringName(eid_s), null) as RoadGraph.RoadEdge
				if e != null and e.source_road_id == &"coastal_ring_highway":
					touches_ring = true
					break
			if not touches_ring:
				continue
			if fallback_ring_node == null:
				fallback_ring_node = rn
			if rn.position.z < -400.0:
				ring_junc_node = rn
				break
	if ring_junc_node == null:
		ring_junc_node = fallback_ring_node
	var ring_junc_pos: Vector3 = ring_junc_node.position if ring_junc_node != null else Vector3(725.0, 2.0, 0.0)
	if ring_junc_node != null:
		print("[SNAP] 18_junction_ring node=%s pos=%s deg=%d" % [String(ring_junc_node.node_id), str(ring_junc_pos), ring_junc_node.connected_edge_ids.size()])
	snap_cam.global_position = ring_junc_pos + Vector3(20.0, 18.0, 20.0)
	snap_cam.look_at(ring_junc_pos, Vector3.UP)
	for _i in 4:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("18_junction_ring.png"))
	print("[SNAP] 18_junction_ring saved")

	# Inspect the same gait on different skeletons in a fixed street-level view.
	var lineup := Node3D.new()
	inst.add_child(lineup)
	lineup.global_position = WorldRegistry.find_safe_ground_point(Vector2(0.0, -32.0))
	for i in Human.CIVILIAN_KINDS.size():
		var actor := Human.build_model(Human.CIVILIAN_KINDS[i], 0xc68642, 0x2563eb)
		Human.prepare_pedestrian(actor)
		var pivot := Node3D.new()
		lineup.add_child(pivot)
		pivot.position.x = (i - 1) * 1.5
		pivot.rotation.y = 0.95
		pivot.add_child(actor)
		_check(actor.has_meta("skel"), "Missing pedestrian skeleton")
		await get_tree().process_frame
		Human.animate_pedestrian(actor, 0.7 + i * 2.1, 1.8 if i < 2 else 4.9, i == 0, 1.0)
	snap_cam.global_position = lineup.global_position + Vector3(0.0, 1.25, 2.6)
	snap_cam.look_at(lineup.global_position + Vector3.UP * 0.95, Vector3.UP)
	snap_cam.make_current()
	for i in 3:
		await get_tree().process_frame
	await _save_shot(out_dir.path_join("20_pedestrian_gaits.png"))
	lineup.queue_free()

	# Audit all 10 Coastal Landmarks sit on real land (not detached in ocean)
	# Exempt intentional boat-accessible sea caves, sea arches, and shipwreck cove.
	var water_accessible_landmarks: Array[String] = [
		"coast_smuggler_cave",
		"coast_glowworm_cave",
		"coast_basalt_stacks",
		"coast_thunder_arch",
		"coast_shipwreck_cove",
	]
	var coast_node := inst.find_child("_CoastalLandmarks", true, false)
	if coast_node != null:
		var land_ok := 0
		var sea_ok := 0
		for lm in coast_node.get_children():
			if lm is Node3D:
				var lm_name := String(lm.name)
				var is_sea_cave := false
				for exempt_id: String in water_accessible_landmarks:
					if lm_name.ends_with(exempt_id):
						is_sea_cave = true
						break
				if is_sea_cave:
					sea_ok += 1
					continue
				var p := (lm as Node3D).global_position
				var ty: float = float(wr.call("get_terrain_height", p.x, p.z))
				_check(ty >= 0.4, "Coastal landmark %s sits in ocean! terrain_y=%.2f pos=%s" % [lm.name, ty, str(p)])
				land_ok += 1
		print("[COAST] Audited %d coastal landmarks for land grounding (%d sea caves/arches exempted)" % [land_ok, sea_ok])

	# ------------------------------------------------------------------
	# 8) Free Live World Before Full Catalog Audit (avoids iGPU Vulkan allocation limit)
	# ------------------------------------------------------------------
	inst.free()
	VehicleVisuals.clear_scene_cache()
	await get_tree().process_frame
	await get_tree().process_frame

	await _audit_all_catalog_vehicles()

	snap_cam.free()
	VehicleVisuals.clear_scene_cache()
	await get_tree().process_frame
	_finish(out_dir)

func _teleport_rigid_body(rb: RigidBody3D, tf: Transform3D) -> void:
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.global_transform = tf
	PhysicsServer3D.body_set_state(rb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, tf)
	PhysicsServer3D.body_set_state(rb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rb.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)

func _verify_chase_camera(cam: Camera3D, target_pos: Vector3, target_fwd: Vector3, tag: String) -> void:
	var to_target := target_pos - cam.global_position
	var dist := to_target.length()
	var horiz_to_target := Vector3(to_target.x, 0.0, to_target.z).normalized()
	var horiz_fwd := Vector3(target_fwd.x, 0.0, target_fwd.z).normalized()
	var behind_dot := horiz_to_target.dot(horiz_fwd)
	print("[CAM:%s] dist=%.2fm height_dy=%.2fm behind_dot=%.2f" % [tag, dist, cam.global_position.y - target_pos.y, behind_dot])
	_check(dist > 2.5 and dist < 18.0, "[%s] Chase camera follow distance out of range (%.2fm)" % [tag, dist])
	_check(cam.global_position.y > target_pos.y + 0.3, "[%s] Chase camera sunk below vehicle (dy=%.2fm)" % [tag, cam.global_position.y - target_pos.y])
	_check(behind_dot > 0.5, "[%s] Chase camera is not behind vehicle! dot=%.2f" % [tag, behind_dot])

func _verify_safe_exit(player: PlayerController, veh_pos: Vector3, wr: Node, tag: String) -> void:
	_check(player.current_vehicle == null, "[%s] Player still bound to vehicle after exit" % tag)
	_check(player.visible, "[%s] Player invisible after vehicle exit" % tag)
	_check(player.collision_layer != 0, "[%s] Player collision_layer stayed 0 after exit" % tag)
	var p_drop := GroundProbe.drop(player, 1.0)
	var dist_from_veh := player.global_position.distance_to(veh_pos)
	_check(p_drop > -0.6 and p_drop < 3.5, "[%s] Player fell/flung vertically on exit (%.2f m above the real ground)" % [tag, p_drop])
	_check(dist_from_veh < 10.0, "[%s] Player flung away on exit (dist=%.2fm)" % [tag, dist_from_veh])

func _find_hero_speed_shop(root: Node, target_shop_id: String) -> Node3D:
	for n in root.find_children("*", "HeroSpeedShop", true, false):
		if str(n.get("shop_id")) == target_shop_id:
			return n as Node3D
	return null

func _world_aabb(node: Node3D) -> AABB:
	var merged := AABB()
	var has_aabb := false
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var taabb := m.global_transform * m.get_aabb()
		merged = taabb if not has_aabb else merged.merge(taabb)
		has_aabb = true
	return merged

func _audit_car_wheels(car: CarVehicle, tag: String) -> void:
	_check(car.front_left_wheel != null and car.front_right_wheel != null, "[%s] Missing front GEVP wheels" % tag)
	_check(car.rear_left_wheel != null and car.rear_right_wheel != null, "[%s] Missing rear GEVP wheels" % tag)
	if car.front_left_wheel == null or car.rear_left_wheel == null:
		return
	_check(car.front_left_wheel.position.z < 0.0 and car.front_right_wheel.position.z < 0.0, "[%s] Front wheels not at -Z" % tag)
	_check(car.rear_left_wheel.position.z > 0.0 and car.rear_right_wheel.position.z > 0.0, "[%s] Rear wheels not at +Z" % tag)
	_check(car.front_left_wheel.steering_ratio > 0.0 and car.front_right_wheel.steering_ratio > 0.0, "[%s] Front wheels not steering" % tag)
	_check(is_zero_approx(car.rear_left_wheel.steering_ratio) and is_zero_approx(car.rear_right_wheel.steering_ratio), "[%s] Rear wheels steering!" % tag)

	var fl_p := car.front_left_wheel.position
	var fr_p := car.front_right_wheel.position
	var rl_p := car.rear_left_wheel.position
	var rr_p := car.rear_right_wheel.position
	if absf(fl_p.x + fr_p.x) > 0.25 or absf(fl_p.z - fr_p.z) > 0.25:
		_warn("[%s] Asymmetric front axle sockets: FL=%s FR=%s" % [tag, str(fl_p), str(fr_p)])
	if absf(rl_p.x + rr_p.x) > 0.25 or absf(rl_p.z - rr_p.z) > 0.25:
		_warn("[%s] Asymmetric rear axle sockets: RL=%s RR=%s" % [tag, str(rl_p), str(rr_p)])

	for w in car.wheel_array:
		var hub: Node3D = w.wheel_node as Node3D
		_check(hub != null and hub.position.is_finite() and absf(hub.position.y) < 0.35, "[%s] Wheel %s hub out of range: %s" % [tag, w.name, str(hub.position if hub else Vector3.ZERO)])
		_check(is_finite(float(w.spin)) and absf(float(w.spin)) < 400.0, "[%s] Wheel %s spin invalid: %s" % [tag, w.name, str(w.spin)])
		var wm: Node3D = hub.get_node_or_null("WheelMesh") as Node3D if hub != null else null
		if wm != null:
			var c_hub := _local_mesh_center(wm, hub)
			if c_hub.is_finite():
				_check(c_hub.length() < 0.05, "[%s] Wheel %s mesh off-center on hub: %s" % [tag, w.name, str(c_hub)])

func _audit_bike_wheels(bike: BikeVehicle, tag: String) -> void:
	_check(bike.has_open_seat(), "[%s] BikeVehicle has_open_seat() is false" % tag)
	var seat_tf := bike.get_rider_seat_transform()
	var local_seat_y := seat_tf.origin.y - bike.global_position.y
	_check(seat_tf.origin.is_finite() and local_seat_y > -0.15 and local_seat_y < 1.3, "[%s] Bike local seat height invalid: %.3fm" % [tag, local_seat_y])
	var front_w: VehicleWheel3D = null
	var rear_w: VehicleWheel3D = null
	for w in bike._wheels:
		if w.position.z > 0.0:
			front_w = w
		else:
			rear_w = w
		var c_hub := _local_mesh_center(w, w)
		if bike.model_id == "motorcycle_street" and bike.wheel_pack_glb.is_empty():
			_check_street_tread(w, tag)
		if c_hub.is_finite():
			_check(c_hub.length() < 0.08, "[%s] Bike wheel %s mesh off-center: %s" % [tag, w.name, str(c_hub)])
	_check(front_w != null and rear_w != null, "[%s] Bike missing front or rear wheel" % tag)
	if front_w != null and rear_w != null:
		_check(front_w.use_as_steering and not rear_w.use_as_steering, "[%s] Bike steering flags wrong (front=%s rear=%s)" % [tag, str(front_w.use_as_steering), str(rear_w.use_as_steering)])
		_check(rear_w.use_as_traction, "[%s] Bike rear wheel missing traction" % tag)

# A centred box can still conceal a tilted tire. Inspect the outside tread
# in spinning hub space, excluding the brake disc and sprocket.
func _check_street_tread(wheel: VehicleWheel3D, tag: String) -> void:
	var width := 0.065 if wheel.use_as_steering else 0.10
	var samples := 0
	var worst := 0.0
	for part: MeshInstance3D in wheel.find_children("*", "MeshInstance3D", true, false):
		var local := wheel.global_transform.affine_inverse() * part.global_transform
		for surface in part.mesh.get_surface_count():
			var vertices: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var p := local * vertex
				if Vector2(p.y, p.z).length() >= 0.305:
					samples += 1
					worst = maxf(worst, absf(p.x))
	_check(samples > 20 and worst < width, "[%s] %s tire wobbles (%.3f m from centre, %d samples)" % [tag, wheel.name, worst, samples])

func _local_mesh_center(root: Node3D, ref_node: Node3D) -> Vector3:
	var merged := AABB()
	var has_aabb := false
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var aabb: AABB = (mi as MeshInstance3D).get_aabb()
		var rel_tf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != ref_node:
			if cur is Node3D:
				rel_tf = (cur as Node3D).transform * rel_tf
			cur = cur.get_parent()
		var taabb := rel_tf * aabb
		merged = taabb if not has_aabb else merged.merge(taabb)
		has_aabb = true
	return merged.get_center() if has_aabb else Vector3(INF, INF, INF)

func _audit_all_catalog_vehicles() -> void:
	var all_v := VehicleVisuals.list_all_vehicles()
	var wheel_packs := VehicleVisuals.list_wheel_pack()
	var test_root := Node3D.new()
	test_root.name = "_CatalogWheelAudit"
	add_child(test_root)
	var car_count := 0
	var bike_count := 0
	var tested_pack := false
	for entry: Dictionary in all_v:
		var vclass := str(entry.get("vehicle_class", ""))
		var mid := str(entry.get("id", ""))
		if mid == "":
			continue
		if vclass == "car":
			car_count += 1
			var c := VehicleSpawner.spawn(test_root, mid, Vector3(0.0, 80.0 + float(car_count) * 4.0, 0.0), 0.0) as CarVehicle
			if c != null:
				c.freeze = true
				_audit_car_wheels(c, "catalog_" + mid)
				# Also verify aftermarket wheel pack swapping stays hub-centered on GEVP
				if not tested_pack and not wheel_packs.is_empty():
					var pack_glb := str(wheel_packs[0].get("glb", ""))
					if pack_glb != "":
						VehicleVisuals.apply_wheel_pack(c, mid, pack_glb)
						_audit_car_wheels(c, "wheelpack_" + mid)
						tested_pack = true
				c.free()
			VehicleVisuals.clear_scene_cache()
			await get_tree().process_frame
		elif vclass == "bike":
			bike_count += 1
			var b := VehicleSpawner.spawn(test_root, mid, Vector3(12.0, 80.0 + float(bike_count) * 4.0, 0.0), 0.0) as BikeVehicle
			if b != null:
				b.freeze = true
				_audit_bike_wheels(b, "catalog_" + mid)
				b.free()
			VehicleVisuals.clear_scene_cache()
			await get_tree().process_frame
	VehicleVisuals.clear_scene_cache()
	test_root.free()
	await get_tree().process_frame
	print("[CATALOG] Audited %d cars + %d bikes + wheel_pack_swap=%s" % [car_count, bike_count, str(tested_pack)])

func _record_perf(tag: String) -> Dictionary:
	var sample := {
		"fps": int(Performance.get_monitor(Performance.TIME_FPS)),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"tris": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
	}
	_perf_samples[tag] = sample
	print("[PERF] tag=%s FPS=%d static_mb=%.1f video_mb=%.1f draw_calls=%d tris=%d orphans=%d" % [
		tag, int(sample["fps"]), float(sample["static_mb"]), float(sample["video_mb"]),
		int(sample["draw_calls"]), int(sample["tris"]), int(sample["orphan_nodes"])
	])
	return sample

func _check_player_spawn_pose(player: PlayerController) -> void:
	var rig := player.get_human_rig()
	if rig == null:
		return
	var sk := rig.get_meta("skel", null) as Skeleton3D
	var bm: Dictionary = rig.get_meta("bonemap", {}) as Dictionary
	if sk == null:
		return
	var head := sk.find_bone("head_0121")
	var neck := sk.find_bone("neck_02_0120")
	if head >= 0 and neck >= 0:
		var delta := sk.get_bone_global_pose(head).origin - sk.get_bone_global_pose(neck).origin
		var lateral := (Human._skel_to_model_basis(sk, rig) * delta).x
		_check(absf(lateral) < 0.01, "Player head is off the neck centerline by %.3f m" % lateral)
	var angles: Dictionary = {}
	for side_key: String in ["upperarm_l", "upperarm_r"]:
		var bname := str(bm.get(side_key, ""))
		var b_idx := sk.find_bone(bname) if bname != "" else -1
		if b_idx < 0:
			continue
		var elbow_key := "elbow_l" if side_key == "upperarm_l" else "elbow_r"
		var elbow_name := str(bm.get(elbow_key, ""))
		var child_idx := sk.find_bone(elbow_name) if elbow_name != "" else -1
		if child_idx < 0:
			var child_idxs := sk.get_bone_children(b_idx)
			if child_idxs.is_empty():
				continue
			child_idx = child_idxs[0]
		var p0 := sk.global_transform * sk.get_bone_global_pose(b_idx).origin
		var p1 := sk.global_transform * sk.get_bone_global_pose(child_idx).origin
		var dir := (p1 - p0).normalized()
		var deg := rad_to_deg(dir.angle_to(Vector3.DOWN))
		angles[side_key] = snappedf(deg, 0.1)
		_check(deg < 42.0, # the standing pose holds the right arm at 35 to 38
			"Player spawn %s splayed out %.1f deg (T/A-pose!)" % [side_key, deg])
	_spawn_pose_info = angles
	print("[POSE] player_spawn_arms=%s" % str(angles))

func _compute_image_metrics(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var gx := 64
	var gy := 36
	var lumas: PackedFloat32Array = PackedFloat32Array()
	var sum_l := 0.0
	var sum_sat := 0.0
	var dark_n := 0
	var bright_n := 0
	var total := gx * gy
	for iy in gy:
		var py := mini(h - 1, int((float(iy) + 0.5) * float(h) / float(gy)))
		for ix in gx:
			var px := mini(w - 1, int((float(ix) + 0.5) * float(w) / float(gx)))
			var c := img.get_pixel(px, py)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			lumas.append(l)
			sum_l += l
			sum_sat += c.s
			if l < 0.08:
				dark_n += 1
			elif l > 0.75:
				bright_n += 1
	lumas.sort()
	var p10 := lumas[int(total * 0.10)]
	var p95 := lumas[mini(total - 1, int(total * 0.95))]
	return {
		"mean_luma": snappedf(sum_l / float(total), 0.001),
		"p10_luma": snappedf(p10, 0.001),
		"p95_luma": snappedf(p95, 0.001),
		"dark_pct": snappedf(100.0 * float(dark_n) / float(total), 0.1),
		"bright_pct": snappedf(100.0 * float(bright_n) / float(total), 0.1),
		"mean_sat": snappedf(sum_sat / float(total), 0.001),
	}

func _save_shot(path: String, shot_id: String = "") -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
		var sid := shot_id if shot_id != "" else path.get_file().get_basename()
		var metrics := _compute_image_metrics(img)
		_shot_metrics[sid] = metrics
		_shot_order.append(sid)
		var contrast := float(metrics["p95_luma"]) - float(metrics["p10_luma"])
		_check(contrast > 0.04, "Shot %s appears blank/solid (p95-p10=%.3f)" % [sid, contrast])
		var thumb := img.duplicate() as Image
		thumb.resize(384, 216, Image.INTERPOLATE_BILINEAR)
		_thumbnails.append(thumb)

func _build_contact_sheet(out_dir: String) -> void:
	if _thumbnails.is_empty():
		return
	var cols := 4
	var tile_w := 384
	var tile_h := 216
	var pad := 8
	var rows := int(ceil(float(_thumbnails.size()) / float(cols)))
	var sheet_w := cols * tile_w + (cols + 1) * pad
	var sheet_h := rows * tile_h + (rows + 1) * pad
	var sheet := Image.create_empty(sheet_w, sheet_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.06, 0.07, 0.09, 1.0))
	for i in _thumbnails.size():
		var t := _thumbnails[i]
		if t.get_format() != Image.FORMAT_RGBA8:
			t.convert(Image.FORMAT_RGBA8)
		var cx := i % cols
		var cy := int(i / cols)
		var ox := pad + cx * (tile_w + pad)
		var oy := pad + cy * (tile_h + pad)
		sheet.fill_rect(Rect2i(ox - 2, oy - 2, tile_w + 4, tile_h + 4), Color(0.22, 0.28, 0.36, 1.0))
		sheet.blit_rect(t, Rect2i(0, 0, tile_w, tile_h), Vector2i(ox, oy))
	sheet.save_png(out_dir.path_join("00_contact_sheet.png"))

func _finish(out_dir: String) -> void:
	_build_contact_sheet(out_dir)
	var summary := {
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"gpu_adapter": RenderingServer.get_video_adapter_name(),
		"effective_quality": SettingsManager.get_effective_quality(),
		"quick_mode": _quick_mode,
		"shots_captured": _shot_order,
		"perf_samples": _perf_samples,
		"shot_metrics": _shot_metrics,
		"vehicle_grounding": _vehicle_grounding,
		"player_spawn_pose": _spawn_pose_info,
		"failures": _failures,
		"warnings": _warnings,
	}
	var jf := FileAccess.open(out_dir.path_join("qa_summary.json"), FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(summary, "\t") + "\n")
		jf.close()

	var report_lines := PackedStringArray([
		"Visual QA Suite Report (%s)" % ("QUICK" if _quick_mode else "FULL"),
		"Shots: %d | Failures: %d | Warnings: %d" % [_shot_order.size(), _failures.size(), _warnings.size()],
	])
	for f in _failures:
		report_lines.append("FAIL: " + f)
	for w in _warnings:
		report_lines.append("WARN: " + w)
	var rf := FileAccess.open(out_dir.path_join("report.txt"), FileAccess.WRITE)
	if rf != null:
		rf.store_string("\n".join(report_lines) + "\n")
		rf.close()

	if not _failures.is_empty():
		printerr("FAIL visual_snapshot_test: %d failures, %d warnings" % [_failures.size(), _warnings.size()])
		get_tree().quit(1)
	else:
		print("PASS visual_snapshot_test: %d shots + contact sheet + qa_summary.json verified (%d warnings) in %s" % [_shot_order.size(), _warnings.size(), out_dir])
		get_tree().quit(0)


## Path of the first solid collider below `node` (its own collider excluded), or "" if none.
func _solid_below(node: Node3D) -> String:
	var exclude: Array[RID] = []
	if node is CollisionObject3D:
		exclude.append((node as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(node.global_position + Vector3.UP, node.global_position + Vector3.DOWN * 40.0, PhysicsLayers.WORLD_SOLID, exclude)
	var hit := node.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit["collider"] == null:
		return ""
	return str((hit["collider"] as Node).get_path())
