extends RefCounted
## Sprint 05 handling baseline. Measures, never tunes: each class on the airfield
## runway (flat tarmac, x -750..-370, z 491..525), dry and then fully wet.
##   accel:  full throttle from rest, time to 60 and 100 km/h, speed reached
##   brake:  from the speed reached, full brake, stopping distance and average g
##   steer:  at 50 km/h, full right lock for 1 s, average and peak lateral g, yaw
## Run with: tools\demo_audit.cmd -Stage Handling -Seed 41729
## Numbers go to report metrics (handling/<model>/<dry|wet>) so two commits or
## two tunings can be compared side by side. Checks only catch broken runs
## (no motion, NaN, rolled over, left the runway), not "good" handling.

const Report = preload("res://tests/demo/report.gd")
const MODELS := [
	["mclaren_f1_1993", "car", "sports"],
	["bmw_e34", "car", "sedan"],
	["toyota_hilux", "car", "pickup"],
	["town_bus", "car", "bus"],
	["scooter", "bike", "scooter"],
]
const START := Vector2(-735.0, 496.0) # accel/brake lane, clear of the parked jet at z ~508
const STEER_START := Vector2(-680.0, 498.0) # past the jet; right lock turns toward +Z
const BRAKE_AT_X := -500.0 # leaves ~130 m of runway to stop
const RUNWAY_END_X := -372.0
const SETTLE := 60
const ACCEL_MAX_TICKS := 60 * 14
const KMH := 3.6
const G := 9.81

var _report: Report
var _main: MainBootstrapper
var _atmo: Node = null
var _wet := 0.0


func run(main: MainBootstrapper, report: Report) -> void:
	_report = report
	_main = main
	SettingsManager.traffic_density = 0.0
	SettingsManager.pedestrian_density = 0.0
	SettingsManager.module_police = false
	GameSession.godmode = true
	for i in 60:
		await main.get_tree().physics_frame
	_atmo = main.get_tree().get_first_node_in_group(&"world_atmosphere")
	report.check(_atmo != null and "wetness" in _atmo, "handling.atmosphere", "WorldAtmosphere with wetness needed for the wet runs")
	var ground := WorldRegistry.find_safe_ground_point(START)
	report.metric("handling/runway_start", [ground.x, ground.y, ground.z])
	_scan_lane(START.x, START.y)
	_scan_lane(STEER_START.x, STEER_START.y + 10.0)
	for spec: Array in MODELS:
		for wet: float in [0.0, 1.0]:
			_wet = wet
			await _measure(str(spec[0]), str(spec[1]), str(spec[2]), wet)


## The test lane must be clear: list anything solid a car would hit between the
## start and the runway end, and how much the ground rises or falls.
func _scan_lane(from_x: float, z: float) -> void:
	var space := _main.get_world_3d().direct_space_state
	var hits: Array = []
	var y_min := INF
	var y_max := -INF
	var x := from_x
	while x < RUNWAY_END_X:
		var g := WorldRegistry.find_safe_ground_point(Vector2(x, z))
		y_min = minf(y_min, g.y)
		y_max = maxf(y_max, g.y)
		for h: float in [0.9, 2.6]: # car and bus height
			var q := PhysicsRayQueryParameters3D.create(g + Vector3(0.0, h, 0.0), g + Vector3(4.0, h, 0.0))
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and hits.size() < 6:
				var col := hit["collider"] as Node
				hits.append("%s at x=%.0f y+%.1f" % [str(col.get_path()) if col != null else "?", (hit["position"] as Vector3).x, h])
		x += 4.0
	_report.metric("handling/lane_z%.0f" % z, {"ground_y_min": y_min, "ground_y_max": y_max, "obstacles": hits})
	_report.check(hits.is_empty(), "handling.lane", "Test lane z=%.0f is blocked" % z, {"obstacles": hits})
	print("[HANDLING] lane z=%.0f ground %.2f..%.2f obstacles %s" % [z, y_min, y_max, str(hits)])


func _hold_wetness() -> void:
	if _atmo != null and "wetness" in _atmo:
		_atmo.set("wetness", _wet)


func _forward(v: RigidBody3D) -> Vector3:
	var axis := v.global_basis.z.slide(Vector3.UP).normalized()
	return -axis if v is CarVehicle else axis


func _spawn(model_id: String, kind: String, at: Vector2) -> RigidBody3D:
	var pos := WorldRegistry.find_safe_ground_point(at) + Vector3(0.0, 0.6, 0.0)
	var pawn := VehicleSpawner.spawn(_main.vehicles_root, model_id, pos, PI * 0.5) # yaw +X
	var v := pawn as RigidBody3D
	var ok := v != null and ((v is BikeVehicle) if kind == "bike" else (v is CarVehicle))
	if not _report.check(ok, "handling.spawn", model_id):
		if is_instance_valid(pawn):
			pawn.queue_free()
		return null
	return v


func _release_all() -> void:
	for a: String in ["move_forward", "move_back", "move_right", "move_left"]:
		Input.action_release(a)


func _finish(v: RigidBody3D) -> void:
	_release_all()
	var player := _main.player
	if is_instance_valid(v):
		if player.current_vehicle == v:
			player.exit_current_vehicle()
		v.queue_free()
	await _main.get_tree().physics_frame
	await _main.get_tree().physics_frame


func _measure(model_id: String, kind: String, label: String, wet: float) -> void:
	var tree := _main.get_tree()
	var case := "%s/%s" % [model_id, "wet" if wet > 0.5 else "dry"]
	var out := {"class": label, "wetness": wet}
	# --- Accel, then brake, on one straight run ---
	var v := _spawn(model_id, kind, START)
	if v == null:
		return
	for t in SETTLE:
		_hold_wetness()
		await tree.physics_frame
	var player := _main.player
	player.enter_vehicle(v)
	var dir := _forward(v)
	var t60 := -1.0
	var t100 := -1.0
	var start_pos := v.global_position
	var ticks := 0
	var bad := ""
	Input.action_press("move_forward")
	while ticks < ACCEL_MAX_TICKS:
		_hold_wetness()
		await tree.physics_frame
		ticks += 1
		if not is_instance_valid(v) or not v.global_position.is_finite():
			bad = "invalid"
			break
		var spd := v.linear_velocity.dot(dir)
		if t60 < 0.0 and spd * KMH >= 60.0:
			t60 = ticks / 60.0
		if t100 < 0.0 and spd * KMH >= 100.0:
			t100 = ticks / 60.0
		if v.global_basis.y.y < 0.5:
			bad = "rolled at %.1f s, %.0f km/h, x=%.0f" % [ticks / 60.0, spd * KMH, v.global_position.x]
			break
		if v.global_position.x >= BRAKE_AT_X:
			break
	if bad == "":
		var v0 := v.linear_velocity.dot(dir)
		out["accel"] = {"t_0_60_s": t60, "t_0_100_s": t100, "speed_reached_kmh": v0 * KMH,
			"distance_m": (v.global_position - start_pos).dot(dir), "seconds": ticks / 60.0}
		_report.check(v0 > 5.0, "handling.accel", case + " did not get moving", {"kmh": v0 * KMH})
		Input.action_release("move_forward")
		Input.action_press("move_back")
		var brake_from := v.global_position
		var bticks := 0
		var max_yaw_drift := 0.0
		while bticks < 60 * 12:
			_hold_wetness()
			await tree.physics_frame
			bticks += 1
			if not is_instance_valid(v):
				bad = "invalid"
				break
			max_yaw_drift = maxf(max_yaw_drift, absf(dir.signed_angle_to(_forward(v), Vector3.UP)))
			if v.linear_velocity.dot(dir) < 0.5:
				break
		Input.action_release("move_back")
		if bad == "":
			var d := (v.global_position - brake_from).dot(dir)
			out["brake"] = {"from_kmh": v0 * KMH, "distance_m": d, "seconds": bticks / 60.0,
				"avg_g": (v0 * v0) / maxf(2.0 * d, 0.01) / G, "heading_drift_deg": rad_to_deg(max_yaw_drift),
				"stopped_before_runway_end": v.global_position.x < RUNWAY_END_X}
			_report.check(v.global_position.x < RUNWAY_END_X, "handling.brake", case + " ran off the runway end",
				{"x": v.global_position.x})
	_report.check(bad == "", "handling.run", case + " " + bad)
	await _finish(v)
	# --- Step steer at 50 km/h ---
	v = _spawn(model_id, kind, STEER_START)
	if v == null:
		_report.metric("handling/" + case, out)
		return
	for t in SETTLE:
		_hold_wetness()
		await tree.physics_frame
	player.enter_vehicle(v)
	dir = _forward(v)
	Input.action_press("move_forward")
	ticks = 0
	while ticks < 60 * 10 and is_instance_valid(v) and v.linear_velocity.dot(dir) * KMH < 50.0:
		_hold_wetness()
		await tree.physics_frame
		ticks += 1
	Input.action_release("move_forward")
	if is_instance_valid(v) and v.linear_velocity.dot(dir) * KMH >= 45.0:
		var entry_kmh := v.linear_velocity.length() * KMH
		var heading0 := _forward(v)
		Input.action_press("move_right")
		var prev_vel := v.linear_velocity
		var sum_lat := 0.0
		var peak_lat := 0.0
		var rolled := false
		for t in 60:
			_hold_wetness()
			await tree.physics_frame
			if not is_instance_valid(v):
				rolled = true
				break
			var right := _forward(v).cross(Vector3.UP).normalized()
			var lat := absf((v.linear_velocity - prev_vel).dot(right) * 60.0) / G
			prev_vel = v.linear_velocity
			sum_lat += lat
			peak_lat = maxf(peak_lat, lat)
			if v.global_basis.y.y < 0.5:
				rolled = true
				break
		Input.action_release("move_right")
		if is_instance_valid(v):
			var yaw := heading0.signed_angle_to(_forward(v), Vector3.UP)
			out["steer"] = {"up_y_end": v.global_basis.y.y, "entry_kmh": entry_kmh, "avg_lat_g": sum_lat / 60.0, "peak_lat_g": peak_lat,
				"yaw_1s_deg": rad_to_deg(-yaw), "exit_kmh": v.linear_velocity.length() * KMH, "rolled": rolled}
			_report.check(not rolled, "handling.steer_roll", case + " rolled in the step steer")
			_report.check(-yaw > 0.05, "handling.steer", case + " right lock did not turn right", {"yaw_rad": yaw})
	else:
		_report.check(false, "handling.steer_speed", case + " could not reach 45 km/h for the step steer")
	await _finish(v)
	_report.metric("handling/" + case, out)
	print("[HANDLING] ", case, " ", JSON.stringify(out))
