extends RefCounted
## Sprint 05 handling and real-world speed check.
## 1. Speed (every road model with real figures, dry): on a long flat test strip built
##    high above the island, full throttle from rest: time to the model's real target
##    (0-100 km/h, or 0-50 for the bus and scooter) and the top speed it settles at.
##    Checks: within 15% of the real 0-target time and 5% of the real top speed.
## 2. Handling (sports, sedan, pickup, bus, scooter; dry then fully wet) on the airfield
##    runway (x -750..-370, z 491..525): accel + full brake (distance, average g, heading
##    drift) and a 1 s full-right step steer at 50 km/h (lateral g, yaw).
## Run with: tools\demo_audit.cmd -Stage Handling -Seed 41729
## Env (optional): HANDLING_MODELS=id,id  limits both parts to those models.
##                 HANDLING_CALIBRATE=1  re-times each model's 0-target run, rescales
##                 its torque / engine force until it matches, prints the new
##                 TORQUE_CAL / ENGINE_CAL tables, and skips part 2.
## Metrics: handling/<model>/<dry|wet>, speed/<model>.

const Report = preload("res://tests/demo/report.gd")
const MODELS := [
	["mclaren_f1_1993", "car", "sports"],
	["bmw_e34", "car", "sedan"],
	["toyota_hilux", "car", "pickup"],
	["oldsmobile_cutlass_71", "car", "muscle"],
	["town_bus", "car", "heavy"],
	["scooter", "bike", "scooter"],
]
const START := Vector2(-735.0, 496.0) # accel/brake lane, clear of the parked jet at z ~508
const STEER_START := Vector2(-680.0, 498.0) # past the jet; right lock turns toward +Z
const BRAKE_AT_X := -500.0 # leaves ~130 m of runway to stop
const BRAKE_ENTRY_KMH := 160.0
const MAX_BRAKE_SWING_DEG := 7.0 # heading change allowed in a straight-line stop. Measured 1-5 deg after the 2026-12-20 brake balance fix (wet runs vary 1.8-5.2 with tiny start differences); 7.8-23 deg before it.
const RUNWAY_END_X := -372.0
const SETTLE := 60
const ACCEL_MAX_TICKS := 60 * 14
const KMH := 3.6
const G := 9.81
# Speed strip: 7 km of flat "road" 600 m up, clear of terrain and every building.
const STRIP_Y := 600.0
const STRIP_X0 := -3400.0
const STRIP_LEN := 7000.0
## Steady sideways grip in the 1 s step steer (mean of its last half second), dry, per car
## class (Milestone 1 Task 1.1). Real road cars on street tyres: sports ~1.0 g, sedans ~0.8,
## muscle ~0.85, pickups ~0.7, buses and motorhomes ~0.55. Before 2026-12-21 every car held
## 1.8-2.2 g because all classes shared one tyre grip of 3.2.
const CLASS_GRIP_G := {
	"sports": [0.92, 1.12], "sedan": [0.72, 0.88], "muscle": [0.76, 0.92],
	"pickup": [0.62, 0.78], "heavy": [0.45, 0.65],
}
const WET_GRIP_RATIO := [0.60, 0.80] # wet steady grip / dry steady grip
## Average braking from the brake marker to a stop, dry, per class. Real street cars with ABS:
## sports ~1.1 g, sedans ~0.95, muscle ~0.9, pickups ~0.85, buses and motorhomes ~0.6.
## Before 2026-12-21 every car braked at ~1.1 g and the bus at 1.37 g.
## Body roll in the steady part of the step steer, degrees per g of sideways grip, per class.
## Real cars: sports ~2-3 deg/g (stiff, low), sedans ~4, muscle ~5, pickups ~6, buses ~6.
const CLASS_ROLL_DEG_PER_G := {
	"sports": [1.2, 3.5], "sedan": [3.0, 5.5], "muscle": [3.5, 6.5],
	"pickup": [4.5, 8.0], "heavy": [4.0, 9.0],
}
const CLASS_BRAKE_G := {
	"sports": [1.02, 1.25], "sedan": [0.86, 1.02], "muscle": [0.80, 0.98],
	"pickup": [0.76, 0.92], "heavy": [0.50, 0.70],
}
var _dry_grip := {}
const ACCEL_TOL := 0.15
const TOP_TOL := 0.05

var _report: Report
var _main: MainBootstrapper
var _atmo: Node = null
var _wet := 0.0
var _strip: StaticBody3D = null
var _trace := OS.get_environment("HANDLING_TRACE") == "1"
var _steer_kmh := float(OS.get_environment("HANDLING_STEER_KMH")) if OS.get_environment("HANDLING_STEER_KMH") != "" else 50.0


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
	var unmapped: PackedStringArray = []
	for id: String in CarVehicle.REAL_SPECS:
		if not CLASS_GRIP_G.has(CarSpecAndModHelper.class_of(id)):
			unmapped.append(id)
	report.check(unmapped.is_empty(), "handling.class_map", "Cars with no handling class", {"ids": unmapped})
	var only := OS.get_environment("HANDLING_MODELS").strip_edges()
	var filter: PackedStringArray = only.split(",", false) if only != "" else PackedStringArray()
	var calibrate := OS.get_environment("HANDLING_CALIBRATE") == "1"
	_build_strip()
	var speed_models: Array = []
	for id: String in CarVehicle.REAL_SPECS:
		speed_models.append([id, "car"])
	for id: String in BikeVehicle.REAL_SPECS:
		speed_models.append([id, "bike"])
	var cal_lines: PackedStringArray = []
	for sm: Array in speed_models:
		if not filter.is_empty() and str(sm[0]) not in filter:
			continue
		if calibrate:
			cal_lines.append(await _calibrate(str(sm[0]), str(sm[1])))
		else:
			await _speed_run(str(sm[0]), str(sm[1]))
	if calibrate:
		for line in cal_lines:
			print("[HANDLING] cal ", line)
		report.metric("speed/calibration", cal_lines)
		return
	var ground := WorldRegistry.find_safe_ground_point(START)
	report.metric("handling/runway_start", [ground.x, ground.y, ground.z])
	_scan_lane(START.x, START.y)
	_scan_lane(STEER_START.x, STEER_START.y + 10.0)
	for spec: Array in MODELS:
		if not filter.is_empty() and str(spec[0]) not in filter:
			continue
		for wet: float in [0.0, 1.0]:
			_wet = wet
			await _measure(str(spec[0]), str(spec[1]), str(spec[2]), wet)
	# Part 3 bikes: lean from the real cornering force, front+rear brakes on L2 stop harder
	# than the rear brake alone, and the rear brake slides the back without a fall.
	if filter.is_empty() or "bike" in filter:
		_wet = 0.0
		await _bike_feel("motorcycle_sport")
	# Part 2b drift package: a handbrake flick at 50 km/h then countersteer. With every drift
	# part the slide must open past 25 deg and be caught short of a spin; stock slides less.
	if filter.is_empty() or "drift" in filter:
		_wet = 0.0
		var stock := await _drift_run("bmw_e36_m3", {})
		var drift := await _drift_run("bmw_e36_m3", {"drift_tyres": true, "angle_kit": true, "hydro_handbrake": true, "welded_diff": true, "drift_coilovers": true})
		report.metric("handling/drift", {"stock": stock, "drift": drift})
		report.check(float(drift.get("peak_slide_deg", 0.0)) > 25.0, "handling.drift_slide", "drift car slide %.0f deg (needs > 25)" % float(drift.get("peak_slide_deg", 0.0)), drift)
		report.check(absf(float(drift.get("yaw_total_deg", 999.0))) < 180.0, "handling.drift_catch", "drift car spun %.0f deg (must stay under 180)" % float(drift.get("yaw_total_deg", 999.0)), drift)
		report.check(float(drift.get("peak_slide_deg", 0.0)) > float(stock.get("peak_slide_deg", 0.0)), "handling.drift_vs_stock", "drift parts should slide more than stock", {"stock": stock, "drift": drift})


func _bike_speed_up(v: RigidBody3D, kmh: float) -> void:
	var tree := _main.get_tree()
	var dir := _forward(v)
	Input.action_press("move_forward")
	var ticks := 0
	while ticks < 60 * 12 and is_instance_valid(v) and v.linear_velocity.dot(dir) * KMH < kmh:
		_hold_wetness()
		await tree.physics_frame
		ticks += 1
	Input.action_release("move_forward")


## Body pitch relative to the chassis, degrees, + nose up.
func _bike_body_pitch_deg(v: RigidBody3D) -> float:
	var body := v.get("_visual") as Node3D
	if body == null:
		return 0.0
	var bf: Vector3 = body.global_basis.orthonormalized().z
	var cf: Vector3 = v.global_basis.orthonormalized().z
	return -rad_to_deg(cf.signed_angle_to(bf, v.global_basis.x))


func _bike_body_lean_deg(v: RigidBody3D) -> float:
	var body := v.get("_visual") as Node3D
	var up: Vector3 = body.global_basis.orthonormalized().y if body != null else v.global_basis.y
	var side := _forward(v).cross(Vector3.UP).normalized() # roll only: pitch (dip, front lift) is checked apart
	return rad_to_deg(absf(asin(clampf(up.dot(side), -1.0, 1.0))))


func _bike_feel(model_id: String) -> void:
	var tree := _main.get_tree()
	var player := _main.player
	var out := {}
	# --- Lean in a steady right turn at 70 km/h ---
	var v := _spawn(model_id, "bike", STEER_START)
	if v == null:
		return
	if v.get("_visual") == null:
		var stub := Node3D.new()
		v.add_child(stub)
		v.set("_visual", stub)
	for t in SETTLE:
		_hold_wetness()
		await tree.physics_frame
	player.enter_vehicle(v)
	await _bike_speed_up(v, 70.0)
	var straight_lean := _bike_body_lean_deg(v)
	Input.action_press("move_forward")
	Input.action_press("move_right")
	var prev_vel := v.linear_velocity
	var lat_sum := 0.0
	var lean_sum := 0.0
	var lean_right_sum := 0.0 # in a right turn the bike must lean right (into the turn)
	var n := 0
	var fell := false
	for t in 150:
		_hold_wetness()
		await tree.physics_frame
		if not is_instance_valid(v):
			fell = true
			break
		var right := _forward(v).cross(Vector3.UP).normalized()
		var lat := (v.linear_velocity - prev_vel).dot(right) * 60.0 / G # signed: wobble averages out
		prev_vel = v.linear_velocity
		if t >= 90:
			lat_sum += lat
			lean_sum += _bike_body_lean_deg(v)
			var bb := v.get("_visual") as Node3D
			var bup: Vector3 = bb.global_basis.orthonormalized().y if bb != null else v.global_basis.y
			lean_right_sum += bup.dot(right)
			n += 1
		if v.get("_fallen") == true:
			fell = true
	Input.action_release("move_right")
	Input.action_release("move_forward")
	var lat_g := absf(lat_sum / maxf(1.0, float(n)))
	var lean := lean_sum / maxf(1.0, float(n))
	out["turn"] = {"lat_g": lat_g, "lean_deg": lean, "physics_expected_deg": rad_to_deg(atan(lat_g)), "straight_lean_deg": straight_lean, "fell": fell}
	await _finish(v)
	_report.check(lean_right_sum > 0.0, "handling.bike_lean_in", "%s leans out of the turn" % model_id, out["turn"])
	_report.check(not fell, "handling.bike_upright", "%s fell over in a steady turn" % model_id, out["turn"])
	_report.check(straight_lean < 2.0, "handling.bike_straight", "%s leans %.1f deg riding straight" % [model_id, straight_lean], out["turn"])
	_report.check(lean >= 20.0 and lean <= 46.0 and absf(lean - rad_to_deg(atan(lat_g))) < 10.0, "handling.bike_lean",
		"%s leans %.0f deg at %.2f g (a real bike leans %.0f)" % [model_id, lean, lat_g, rad_to_deg(atan(lat_g))], out["turn"])
	# --- Brakes from 80 km/h: L2 (front + rear) against the rear brake alone ---
	var dists := {}
	for mode: String in ["both", "rear"]:
		var b := _spawn(model_id, "bike", START)
		if b == null:
			return
		for t in SETTLE:
			_hold_wetness()
			await tree.physics_frame
		if b.get("_visual") == null:
			var bstub := Node3D.new()
			b.add_child(bstub)
			b.set("_visual", bstub)
		player.enter_vehicle(b)
		var lift := 0.0
		Input.action_press("move_forward")
		for t in 60:
			_hold_wetness()
			await tree.physics_frame
			lift = maxf(lift, _bike_body_pitch_deg(b))
		Input.action_release("move_forward")
		out["launch_lift_deg_" + mode] = lift
		await _bike_speed_up(b, 80.0)
		var dir := _forward(b)
		var dip := 0.0
		var from := b.global_position
		Input.action_press("move_back" if mode == "both" else "handbrake")
		var ticks := 0
		while ticks < 60 * 12 and is_instance_valid(b) and b.linear_velocity.dot(dir) > 0.5:
			_hold_wetness()
			await tree.physics_frame
			ticks += 1
			dip = minf(dip, _bike_body_pitch_deg(b))
		out["brake_dip_deg_" + mode] = dip
		Input.action_release("move_back")
		Input.action_release("handbrake")
		dists[mode] = (b.global_position - from).dot(dir) if is_instance_valid(b) else -1.0
		await _finish(b)
	out["brakes"] = dists
	_report.check(float(out.get("brake_dip_deg_both", 0.0)) < -2.0 and float(out.get("brake_dip_deg_both", 0.0)) > -9.0, "handling.bike_nose_dip",
		"%s nose dip under hard braking %.1f deg (needs 2-9 deg down)" % [model_id, float(out.get("brake_dip_deg_both", 0.0))], out)
	_report.check(float(out.get("launch_lift_deg_both", 0.0)) > 2.0 and float(out.get("launch_lift_deg_both", 0.0)) < 12.0, "handling.bike_front_lift",
		"%s front lift on a hard launch %.1f deg (needs 2-12 deg up)" % [model_id, float(out.get("launch_lift_deg_both", 0.0))], out)
	_report.check(float(dists.get("both", 999.0)) > 0.0 and float(dists["both"]) < float(dists.get("rear", 0.0)) * 0.8, "handling.bike_brakes",
		"%s L2 stop %.0f m should be well short of the rear-brake stop %.0f m" % [model_id, float(dists.get("both", -1.0)), float(dists.get("rear", -1.0))], dists)
	# --- Rear brake slide at 50 km/h ---
	var r := _spawn(model_id, "bike", STEER_START)
	if r == null:
		return
	for t in SETTLE:
		_hold_wetness()
		await tree.physics_frame
	player.enter_vehicle(r)
	await _bike_speed_up(r, 50.0)
	Input.action_press("handbrake")
	Input.action_press("move_right")
	var peak_slide := 0.0
	var slide_fell := false
	for t in 60:
		_hold_wetness()
		await tree.physics_frame
		if not is_instance_valid(r):
			slide_fell = true
			break
		var flat := Vector3(r.linear_velocity.x, 0.0, r.linear_velocity.z)
		if flat.length() > 3.0:
			peak_slide = maxf(peak_slide, rad_to_deg(_forward(r).angle_to(flat.normalized())))
		if r.get("_fallen") == true:
			slide_fell = true
	Input.action_release("handbrake")
	Input.action_release("move_right")
	out["rear_slide"] = {"peak_slide_deg": peak_slide, "fell": slide_fell}
	await _finish(r)
	_report.check(peak_slide > 6.0 and not slide_fell, "handling.bike_rear_slide", "%s rear brake slide %.0f deg (needs > 6, no fall)" % [model_id, peak_slide], out["rear_slide"])
	_report.metric("handling/bike_feel/" + model_id, out)


func _drift_run(model_id: String, parts: Dictionary) -> Dictionary:
	var tree := _main.get_tree()
	var v := _spawn(model_id, "car", STEER_START)
	if v == null:
		return {}
	for t in SETTLE:
		_hold_wetness()
		await tree.physics_frame
	v.call("apply_mod_state", {"drift_parts": parts})
	var player := _main.player
	player.enter_vehicle(v)
	var dir := _forward(v)
	Input.action_press("move_forward")
	var ticks := 0
	while ticks < 60 * 10 and is_instance_valid(v) and v.linear_velocity.dot(dir) * KMH < 50.0:
		await tree.physics_frame
		ticks += 1
	var peak_slide := 0.0
	var yaw_total := 0.0
	var prev_heading := _forward(v)
	# 0.5 s handbrake + right lock, then 2 s of countersteer on part throttle.
	for t in 150:
		if t == 0:
			Input.action_press("handbrake")
			Input.action_press("move_right")
		elif t == 30:
			Input.action_release("handbrake")
			Input.action_release("move_right")
			Input.action_press("move_left")
		await tree.physics_frame
		if not is_instance_valid(v):
			break
		var h := _forward(v)
		yaw_total += prev_heading.signed_angle_to(h, Vector3.UP)
		prev_heading = h
		var flat := Vector3(v.linear_velocity.x, 0.0, v.linear_velocity.z)
		if flat.length() > 3.0:
			peak_slide = maxf(peak_slide, rad_to_deg(h.angle_to(flat.normalized())))
	Input.action_release("move_left")
	Input.action_release("handbrake")
	var out := {"peak_slide_deg": peak_slide, "yaw_total_deg": rad_to_deg(yaw_total), "parts": parts.size()}
	await _finish(v)
	return out


func _build_strip() -> void:
	_strip = StaticBody3D.new()
	_strip.name = "HandlingSpeedStrip"
	_strip.collision_layer = PhysicsLayers.STATIC
	_strip.collision_mask = 0
	_strip.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(STRIP_LEN, 1.0, 24.0)
	shape.shape = box
	_strip.add_child(shape)
	_main.add_child(_strip)
	_strip.global_position = Vector3(STRIP_X0 + STRIP_LEN * 0.5, STRIP_Y - 0.5, 0.0)


func _target(id: String, kind: String) -> Dictionary:
	return BikeVehicle.real_accel_target(id) if kind == "bike" else CarVehicle.real_accel_target(id)


## Full throttle from rest on the strip. Returns {t_target, top_kmh, dist_m} (t_target
## -1 if the target speed was never reached). stop_at_target ends the run at the target.
func _strip_run(v: RigidBody3D, target_kmh: float, stop_at_target: bool, top_stop_kmh := 0.0) -> Dictionary:
	var tree := _main.get_tree()
	var player := _main.player
	for t in SETTLE:
		await tree.physics_frame
	player.enter_vehicle(v)
	if _trace:
		v.contact_monitor = true
		v.max_contacts_reported = 8
	var dir := _forward(v)
	var start := v.global_position
	var t_target := -1.0
	var top := 0.0
	var plateau_t := 0
	var last_top := 0.0
	var ticks := 0
	Input.action_press("move_forward")
	while ticks < 60 * 150:
		await tree.physics_frame
		ticks += 1
		if not is_instance_valid(v) or not v.global_position.is_finite():
			break
		var spd := v.linear_velocity.dot(dir) * KMH
		top = maxf(top, spd)
		if _trace and ticks % 30 == 0 and v is CarVehicle:
			var slips: PackedStringArray = []
			for w: Variant in v.get("wheel_array"):
				slips.append("%s y%.2f F%.0f c%s" % [str((w as Node).name), float(w.get("slip_vector").y), float(w.get("force_vector").y), str(w.get("is_colliding").call())])
			print("[HANDLING] trace t=%.1f kmh=%.1f gear=%s rpm=%.0f thr=%.2f clutch=%.2f tcs=%s torque=%.0f clutchT=%.0f body_contacts=%d %s" % [
				ticks / 60.0, spd, str(v.get("current_gear")), float(v.get("motor_rpm")), float(v.get("throttle_amount")),
				float(v.get("clutch_amount")), str(v.get("tcs_active")), float(v.get("torque_output")), float(v.get("clutch_torque")), v.get_contact_count(), " ".join(slips)])
		if t_target < 0.0 and spd >= target_kmh:
			t_target = ticks / 60.0
			if stop_at_target:
				break
		# Lane keeping: hold the strip's centre line (z = 0) and heading +X, as a driver
		# would; without it fast cars drifted off the 24 m strip and fell.
		var z_err := v.global_position.z
		var yaw_err := dir.signed_angle_to(_forward(v), Vector3.UP) # + = nose turned left (toward -Z)
		var steer := clampf(-z_err * 0.08 + yaw_err * 2.5, -1.0, 1.0) # + = steer right
		if steer > 0.02:
			Input.action_release("move_left")
			Input.action_press("move_right", steer)
		elif steer < -0.02:
			Input.action_release("move_right")
			Input.action_press("move_left", -steer)
		else:
			Input.action_release("move_left")
			Input.action_release("move_right")
		# Settled: under 0.3 km/h gained in the last 6 s, or at the real top speed.
		if top_stop_kmh > 0.0 and top >= top_stop_kmh:
			break
		if ticks % 360 == 0:
			if top - last_top < 0.3 and ticks > 720:
				break
			last_top = top
		if v.global_position.x > STRIP_X0 + STRIP_LEN - 150.0 or v.global_position.y < STRIP_Y - 5.0:
			break
	_release_all()
	var dist := (v.global_position - start).dot(dir) if is_instance_valid(v) else 0.0
	return {"t_target": t_target, "top_kmh": top, "dist_m": dist}


func _spawn_on_strip(model_id: String, kind: String) -> RigidBody3D:
	var pawn := VehicleSpawner.spawn(_main.vehicles_root, model_id,
			Vector3(STRIP_X0 + 40.0, STRIP_Y + 0.6, 0.0), PI * 0.5)
	var v := pawn as RigidBody3D
	var ok := v != null and ((v is BikeVehicle) if kind == "bike" else (v is CarVehicle))
	if not _report.check(ok, "speed.spawn", model_id):
		if is_instance_valid(pawn):
			pawn.queue_free()
		return null
	return v


func _speed_run(model_id: String, kind: String) -> void:
	var target := _target(model_id, kind)
	var v := _spawn_on_strip(model_id, kind)
	if v == null or target.is_empty():
		return
	var r: Dictionary = await _strip_run(v, float(target["kmh"]), false, float(target["top_kmh"]) * 0.995)
	await _finish(v)
	var t: float = r["t_target"]
	var real_t: float = target["seconds"]
	var real_top: float = target["top_kmh"]
	var top: float = r["top_kmh"]
	var out := {"t_0_%d_s" % int(target["kmh"]): t, "real_s": real_t, "top_kmh": top,
		"real_top_kmh": real_top, "dist_m": r["dist_m"]}
	_report.metric("speed/" + model_id, out)
	print("[HANDLING] speed ", model_id, " ", JSON.stringify(out))
	_report.check(t > 0.0 and absf(t - real_t) <= real_t * ACCEL_TOL, "speed.accel",
			"%s 0-%d km/h %.2f s, real %.1f s" % [model_id, int(target["kmh"]), t, real_t], out)
	_report.check(absf(top - real_top) <= real_top * TOP_TOL, "speed.top",
			"%s top %.0f km/h, real %.0f" % [model_id, top, real_top], out)


## Re-time the 0-target run and rescale torque (cars) or engine force (bikes) until it
## lands within 3% of the real time. Returns the table line for the new value.
func _calibrate(model_id: String, kind: String) -> String:
	var target := _target(model_id, kind)
	var real_t: float = target["seconds"]
	var scale := float(CarVehicle.TORQUE_CAL.get(model_id, 1.0)) if kind == "car" else 1.0
	var force := 0.0
	var t := -1.0
	for attempt in 6:
		var v := _spawn_on_strip(model_id, kind)
		if v == null:
			return "\t# %s: spawn failed" % model_id
		if kind == "car":
			var base_torque: float = float(CarVehicle.REAL_SPECS[model_id][4]) * scale
			v.set("_base_torque", base_torque)
			v.call("apply_mod_state", v.call("get_mod_state"))
		else:
			if force <= 0.0:
				force = float(v.get("engine_power"))
			v.set("_base_power", force)
			v.call("apply_mod_state", v.call("get_mod_state"))
		var r: Dictionary = await _strip_run(v, float(target["kmh"]), true)
		await _finish(v)
		t = r["t_target"]
		print("[HANDLING] calibrate %s attempt %d: %.3f s (real %.1f) at %s" % [
			model_id, attempt, t, real_t, ("torque x%.3f" % scale) if kind == "car" else ("force %.0f N" % force)])
		if t > 0.0 and absf(t - real_t) <= real_t * 0.03:
			break
		if attempt == 5:
			break # report the value that was measured, not an untried next guess
		var ratio := clampf((t / real_t) if t > 0.0 else 2.0, 0.6, 1.6)
		if kind == "car":
			scale *= ratio
		else:
			force *= ratio
	if kind == "car":
		return "\t\"%s\": %.3f, # 0-%d %.2f s (real %.1f)" % [model_id, scale, int(target["kmh"]), t, real_t]
	return "\t\"%s\": %.0f, # 0-%d %.2f s (real %.1f)" % [model_id, force, int(target["kmh"]), t, real_t]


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
		# Brake at the marker, or once at BRAKE_ENTRY_KMH: the fastest cars reached ~180 km/h
		# at the marker, and no tyre stops that in the wet in the ~130 m left.
		if v.global_position.x >= BRAKE_AT_X or spd * KMH >= BRAKE_ENTRY_KMH:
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
			var bg: float = (v0 * v0) / maxf(2.0 * d, 0.01) / G
			if wet < 0.5 and CLASS_BRAKE_G.has(label):
				var bb: Array = CLASS_BRAKE_G[label]
				_report.check(bg >= float(bb[0]) and bg <= float(bb[1]), "handling.class_brake",
					"%s brakes at %.2f g, outside the %s band %.2f-%.2f" % [case, bg, label, float(bb[0]), float(bb[1])], {"avg_g": bg})
			_report.check(v.global_position.x < RUNWAY_END_X, "handling.brake", case + " ran off the runway end",
				{"x": v.global_position.x})
			_report.check(rad_to_deg(max_yaw_drift) < MAX_BRAKE_SWING_DEG, "handling.brake_swing",
				case + " swung sideways under hard braking", {"heading_drift_deg": rad_to_deg(max_yaw_drift)})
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
	while ticks < 60 * 10 and is_instance_valid(v) and v.linear_velocity.dot(dir) * KMH < _steer_kmh:
		_hold_wetness()
		await tree.physics_frame
		ticks += 1
	Input.action_release("move_forward")
	if is_instance_valid(v) and v.linear_velocity.dot(dir) * KMH >= _steer_kmh * 0.9:
		var entry_kmh := v.linear_velocity.length() * KMH
		var heading0 := _forward(v)
		# Car models are not in Git: give a body-less cloud car a stand-in body so the
		# class body lean can be measured (on the PC the real BodyVisual is used).
		if v is CarVehicle and v.get("_visual") == null:
			var stub := Node3D.new()
			stub.name = "LeanStubBody"
			v.add_child(stub)
			v.set("_visual", stub)
		Input.action_press("move_right")
		var prev_vel := v.linear_velocity
		var sum_lat := 0.0
		var peak_lat := 0.0
		var rolled := false
		# Heading summed frame by frame: a spin of more than half a turn wraps the end-to-end
		# angle and used to read as a turn the wrong way (scooter, 2026-12-20).
		var yaw_total := 0.0
		var prev_heading := heading0
		var peak_slide := 0.0
		var steady_sum := 0.0
		var steady_n := 0
		var roll_sum := 0.0
		var body_roll_signed := 0.0 # body lean must go the same way as the chassis lean (outward)
		var chassis_roll_signed := 0.0
		for t in 60:
			_hold_wetness()
			await tree.physics_frame
			if not is_instance_valid(v):
				rolled = true
				break
			var cur_heading := _forward(v)
			yaw_total += prev_heading.signed_angle_to(cur_heading, Vector3.UP)
			prev_heading = cur_heading
			peak_slide = maxf(peak_slide, absf(v.linear_velocity.dot(cur_heading.cross(Vector3.UP).normalized())))
			var right := _forward(v).cross(Vector3.UP).normalized()
			var lat := absf((v.linear_velocity - prev_vel).dot(right) * 60.0) / G
			prev_vel = v.linear_velocity
			sum_lat += lat
			if t >= 30:
				steady_sum += lat
				steady_n += 1
				var body := v.get("_visual") as Node3D
				var body_up: Vector3 = body.global_basis.orthonormalized().y if body != null else v.global_basis.y
				roll_sum += rad_to_deg(absf(asin(clampf(body_up.dot(right), -1.0, 1.0))))
				body_roll_signed += body_up.dot(right)
				chassis_roll_signed += v.global_basis.y.dot(right)
			peak_lat = maxf(peak_lat, lat)
			if v.global_basis.y.y < 0.5:
				rolled = true
				break
		Input.action_release("move_right")
		if is_instance_valid(v):
			var yaw := heading0.signed_angle_to(_forward(v), Vector3.UP)
			out["steer"] = {"up_y_end": v.global_basis.y.y, "entry_kmh": entry_kmh, "avg_lat_g": sum_lat / 60.0, "peak_lat_g": peak_lat,
				"yaw_1s_deg": rad_to_deg(-yaw), "exit_kmh": v.linear_velocity.length() * KMH, "rolled": rolled}
			out["steer"]["yaw_total_deg"] = rad_to_deg(-yaw_total)
			out["steer"]["peak_slide_mps"] = peak_slide
			var steady := steady_sum / maxf(1.0, float(steady_n))
			out["steer"]["steady_lat_g"] = steady
			var roll_per_g := (roll_sum / maxf(1.0, float(steady_n))) / maxf(0.05, steady)
			out["steer"]["roll_deg_per_g"] = roll_per_g
			if CLASS_ROLL_DEG_PER_G.has(label) and not rolled:
				_report.check(signf(body_roll_signed) == signf(chassis_roll_signed), "handling.roll_outward",
					case + " body leans into the turn instead of away from it", {"body": body_roll_signed, "chassis": chassis_roll_signed})
			if wet < 0.5 and CLASS_ROLL_DEG_PER_G.has(label) and not rolled:
				var rb: Array = CLASS_ROLL_DEG_PER_G[label]
				_report.check(roll_per_g >= float(rb[0]) and roll_per_g <= float(rb[1]), "handling.class_roll",
					"%s leans %.1f deg per g, outside the %s band %.1f-%.1f" % [case, roll_per_g, label, float(rb[0]), float(rb[1])], {"roll_deg_per_g": roll_per_g})
			if CLASS_GRIP_G.has(label) and not rolled:
				if wet < 0.5:
					var band: Array = CLASS_GRIP_G[label]
					_dry_grip[model_id] = steady
					_report.check(steady >= float(band[0]) and steady <= float(band[1]), "handling.class_grip",
						"%s steady grip %.2f g outside the %s band %.2f-%.2f" % [case, steady, label, float(band[0]), float(band[1])],
						{"steady_lat_g": steady})
				elif _dry_grip.has(model_id):
					var ratio := steady / maxf(0.01, float(_dry_grip[model_id]))
					_report.check(ratio >= float(WET_GRIP_RATIO[0]) and ratio <= float(WET_GRIP_RATIO[1]), "handling.wet_grip",
						"%s wet grip is %.0f%% of dry" % [case, ratio * 100.0], {"ratio": ratio})
			_report.check(not rolled, "handling.steer_roll", case + " rolled in the step steer")
			_report.check(-yaw_total > 0.05, "handling.steer", case + " right lock did not turn right", {"yaw_rad": yaw, "yaw_total_rad": yaw_total})
			# A full-lock step at 50 km/h should turn hard, not spin: under 120 degrees in the
			# second and the tyres sliding sideways less than 4 m/s.
			_report.check(absf(yaw_total) < deg_to_rad(120.0) and peak_slide < 4.0, "handling.steer_spin",
				case + " spun out in the step steer", {"yaw_total_deg": rad_to_deg(-yaw_total), "peak_slide_mps": peak_slide})
	else:
		_report.check(false, "handling.steer_speed", case + " could not reach 45 km/h for the step steer")
	await _finish(v)
	_report.metric("handling/" + case, out)
	print("[HANDLING] ", case, " ", JSON.stringify(out))
