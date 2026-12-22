extends RefCounted
## P0.3 two-way drive of the repaired roads: a car follows each road's own traffic lane
## from end to end, forward and reverse, dry then wet, steering and braking like a driver
## through the shipped input map. Fails when the car leaves the asphalt, drops through or
## off a deck, flips, stalls, or never reaches the end. DRIVE_ROADS=a,b limits the roads;
## DRIVE_MODEL picks the car (default bmw_e34, a plain sedan).
const Report = preload("res://tests/demo/report.gd")
const ROADS := [
	"river_bridge_2", "west_canyon_rd", "highlands_scenic_road",
	"city_ave_340", "city_st_s200", "city_st_s360", "coastal_ring_highway",
]
const MAX_RUN_M := 2400.0 # the coastal ring is driven in a 2.4 km piece each way
const CRUISE_MPS := 22.0 # 80 km/h, or the road's limit if lower
const LAT_ACCEL_DRY := 4.0 # m/s^2 the autopilot plans corners for
const LAT_ACCEL_WET := 2.8
const OFF_ROAD_TICKS := 30
# A lane runs 0.48 x the road's half width right of centre, so its asphalt edges are
# 0.52 x half width to the right and 1.48 x half width to the left.
const OUTER_EDGE := 0.52
const INNER_EDGE := 1.48
const HALF_CAR_M := 0.9
const STALL_TICKS := 240
const KMH := 3.6
## What a player would call broken (Will, 2026-12-22: "The driving and roads"), measured every
## tick and reported per run as feel metrics. A run fails on a launch, a snag or a slide.
const LAUNCH_VY := 2.5        # m/s upward off a road that rises less than this
const SNAG_DROP_MPS := 4.0    # speed lost within SNAG_WINDOW ticks with no brake pressed
const SNAG_WINDOW := 15
const SLIDE_MPS := 3.0        # sideways speed with the wheel nearly straight
const SLIDE_STEER := 0.25
const SHAKE_RAD_S := 1.2      # roll or pitch rate with the wheel nearly straight

var _report: Report
var _main: MainBootstrapper
var _atmo: Node = null
var _wet := 0.0
var _trace := OS.get_environment("DRIVE_TRACE") == "1"
var _cruise := CRUISE_MPS
## Called every physics tick of a drive with the vehicle (the camera stage samples here).
var tick_hook: Callable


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
	report.check(_atmo != null and "wetness" in _atmo, "drive.atmosphere", "WorldAtmosphere with wetness needed for the wet runs")
	_check_parked_aircraft()
	await _check_flip("bmw_e34", PI) # on its roof
	await _check_flip("motorcycle_street", PI * 0.5, BikeVehicle.BIKE_DOWN_UP_Y) # on its side
	await _check_flip("scooter", -PI * 0.5, BikeVehicle.BIKE_DOWN_UP_Y)
	var only := OS.get_environment("DRIVE_ROADS").strip_edges()
	var roads: PackedStringArray = only.split(",", false) if only != "" else PackedStringArray(ROADS)
	if only == "all": # every road with a lane each way
		roads = PackedStringArray()
		for lane: Dictionary in WorldRegistry.road_lanes:
			var id := str(lane.get("id", ""))
			if id.ends_with("_fwd") and not _lane(id.trim_suffix("_fwd") + "_rev").is_empty():
				roads.append(id.trim_suffix("_fwd"))
	var model := OS.get_environment("DRIVE_MODEL").strip_edges()
	if model == "":
		model = "bmw_e34"
	var cruise_env := OS.get_environment("DRIVE_CRUISE").to_float()
	if cruise_env > 0.0:
		_cruise = cruise_env
	var wets: Array[float] = [0.0, 1.0]
	match OS.get_environment("DRIVE_WET"):
		"dry":
			wets = [0.0]
		"wet":
			wets = [1.0]
	for wet: float in wets:
		_wet = wet
		for road: String in roads:
			for suffix: String in ["_fwd", "_rev"]:
				var lane := _lane(road + suffix)
				if not report.check(not lane.is_empty(), "drive.lane", road + suffix + " is not registered"):
					continue
				await _drive(model, lane, "%s%s/%s" % [road, suffix, "wet" if wet > 0.5 else "dry"])
	_wet = 0.0
	_hold_wetness()


## Parked helicopters and planes must sit clear of every road: the airfield helicopter
## stood on the west end of west_canyon_rd and stopped a westbound car (2026-12-20).
const AIRCRAFT_CLEARANCE_M := 9.0 # rotor or wing reach past the asphalt edge

const LANE_CLEAR_M := 2.0 # half a passing car plus half a parked one

func _check_parked_aircraft() -> void:
	# Parked cars and bikes keep out of the traffic lanes: the starter McLaren stood in
	# central_ns_boulevard's southbound lane and a car drove into it (2026-12-20).
	for child: Node in _main.vehicles_root.get_children():
		if not (child is CarVehicle or child is BikeVehicle):
			continue
		var cp := (child as Node3D).global_position
		var in_lane := ""
		for lane: Dictionary in WorldRegistry.road_lanes:
			var lpts: PackedVector3Array = lane["points"]
			for i in range(1, lpts.size()):
				if absf(_lateral(lpts, i, cp)) < LANE_CLEAR_M and absf(lpts[i].y - cp.y) < 4.0:
					in_lane = str(lane.get("id", ""))
					break
			if in_lane != "":
				break
		_report.check(in_lane == "", "drive.parked_in_lane", "%s at %s is parked in %s" % [str(child.get("model_id")), str(cp.round()), in_lane])
	for child: Node in _main.vehicles_root.get_children():
		if not (child is HelicopterVehicle or child is PlaneVehicle):
			continue
		var p := (child as Node3D).global_position
		var worst := ""
		for lane: Dictionary in WorldRegistry.road_lanes:
			var pts: PackedVector3Array = lane["points"]
			var reach := float(lane.get("width", 7.0)) * OUTER_EDGE + AIRCRAFT_CLEARANCE_M
			for i in range(1, pts.size()):
				if absf(_lateral(pts, i, p)) < reach:
					worst = str(lane.get("id", ""))
					break
			if worst != "":
				break
		_report.check(worst == "", "drive.parked_aircraft", "%s at %s is parked on %s" % [child.get_script().resource_path.get_file(), str(p.round()), worst])


## "[Hold R] Flip": a short tap leaves a tipped vehicle alone, holding the key sets it back
## on its wheels (cars: VehicleRecovery, onto the nearest lane point within 35 m; bikes:
## VehicleFlip, where they lie; bikes had no reset before 2026-12-20).
func _check_flip(model: String, roll: float, up_limit := VehicleFlip.TIPPED_UP_Y) -> void:
	var tree := _main.get_tree()
	var lane := _lane("river_bridge_2_fwd")
	if lane.is_empty():
		return
	var pts: PackedVector3Array = lane["points"]
	var at := pts[pts.size() / 2]
	var heading := (pts[pts.size() / 2 + 1] - at).slide(Vector3.UP).normalized()
	var pawn := VehicleSpawner.spawn(_main.vehicles_root, model, at + Vector3(0.0, 1.5, 0.0), atan2(heading.x, heading.z))
	var v := pawn as RigidBody3D
	if not _report.check(v != null, "drive.flip_spawn", model):
		return
	v.global_transform = Transform3D(Basis(v.global_basis.z.normalized(), roll) * v.global_basis, v.global_position)
	for t in 90:
		await tree.physics_frame
	_main.player.enter_vehicle(v)
	if v is BikeVehicle:
		# Mounting and trying to drive must leave the bike down until a full flip.
		Input.action_press("move_forward")
		var lo := INF
		var hi := -INF
		for t in 180:
			await tree.physics_frame
			if t >= 90:
				lo = minf(lo, v.global_basis.y.y)
				hi = maxf(hi, v.global_basis.y.y)
		print("[DRIVE] settle %s up range %.3f..%.3f" % [model, lo, hi])
		Input.action_release("move_forward")
		_report.check(maxf(absf(lo), absf(hi)) < 0.35 and is_zero_approx(v.engine_force),
			"drive.bike_down", "%s should stay on its side with engine disengaged" % model)
		_report.check(hi - lo < 0.05, "drive.bike_settle", "%s keeps rocking on its side (up.y %.2f..%.2f)" % [model, lo, hi])
	var tipped := VehicleFlip.is_tipped(v, up_limit)
	_report.check(tipped, "drive.flip_setup", "%s did not stay tipped (up.y %.2f)" % [model, v.global_basis.y.y])
	Input.action_press("vehicle_flip")
	for t in 18:
		await tree.physics_frame
	Input.action_release("vehicle_flip")
	for t in 10:
		await tree.physics_frame
	_report.check(not tipped or VehicleFlip.is_tipped(v, up_limit), "drive.flip_tap", "%s flipped on a 0.3 s tap" % model)
	Input.action_press("vehicle_flip")
	for t in 90:
		await tree.physics_frame
	Input.action_release("vehicle_flip")
	for t in 60:
		await tree.physics_frame
	var up := v.global_basis.y.y
	var moved := Vector2(v.global_position.x - at.x, v.global_position.z - at.z).length()
	print("[DRIVE] flip %s up=%.3f moved=%.2f y=%.2f deck=%.2f" % [model, up, moved, v.global_position.y, at.y])
	_report.check(up > 0.95 and moved < 8.0 and absf(v.global_position.y - at.y) < 1.5, "drive.flip",
		"%s not back on its wheels after holding flip (up.y %.2f, moved %.1f m)" % [model, up, moved])
	if v is BikeVehicle:
		_report.check(not v._fallen and v.center_of_mass_mode == RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
			and v.center_of_mass.is_equal_approx(BikeVehicle.RIDING_COM), "drive.bike_riding", model)
	if _main.player.current_vehicle == v:
		_main.player.exit_current_vehicle()
	v.queue_free()
	await tree.physics_frame
	await tree.physics_frame


## Drive one lane (for other stages): returns once the run is reported.
func drive_lane(main: MainBootstrapper, report: Report, model: String, lane_id: String, case: String, wet: float) -> void:
	_main = main
	_report = report
	_wet = wet
	if _atmo == null:
		_atmo = main.get_tree().get_first_node_in_group(&"world_atmosphere")
	var lane := _lane(lane_id)
	if report.check(not lane.is_empty(), "drive.lane", lane_id + " is not registered"):
		await _drive(model, lane, case)


func _lane(id: String) -> Dictionary:
	for lane: Dictionary in WorldRegistry.road_lanes:
		if str(lane.get("id", "")) == id:
			return lane
	return {}


func _hold_wetness() -> void:
	if _atmo != null and "wetness" in _atmo:
		_atmo.set("wetness", _wet)


func _forward(v: RigidBody3D) -> Vector3:
	var axis := v.global_basis.z.slide(Vector3.UP).normalized()
	return -axis if v is CarVehicle else axis


## Signed horizontal offset of p from the lane, + to the right of travel (outward: each
## lane runs 0.48 x half width right of the road centre), measured to the nearest of the
## segments around point i (idx runs up to 5 m ahead, so the car can be two segments back;
## three where a lane turns hard, as at south_haul_west's end, where idx skipped a point
## behind the bend and the car read 4.7 m off a lane it was on).
static func _lateral(pts: PackedVector3Array, i: int, p: Vector3) -> float:
	var best := INF
	var signed := 0.0
	for k: int in [i - 3, i - 2, i - 1, i]:
		if k < 0 or k + 1 >= pts.size():
			continue
		var a := Vector2(pts[k].x, pts[k].z)
		var b := Vector2(pts[k + 1].x, pts[k + 1].z)
		var q := Vector2(p.x, p.z)
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var off := q - (a + ab * t)
		var d := off.length()
		if d < best:
			best = d
			# Full distance, signed by side: past a segment's end the offset is not square to
			# it, and its dot with the side vector alone would read as near zero.
			signed = d if off.dot(Vector2(-ab.y, ab.x)) >= 0.0 else -d
	return signed


func _drive(model: String, lane: Dictionary, case: String) -> void:
	var tree := _main.get_tree()
	var pts: PackedVector3Array = lane["points"]
	var width := float(lane.get("width", 7.0))
	var limit := float(lane.get("speed_limit", CRUISE_MPS))
	var cruise := _cruise if _cruise != CRUISE_MPS else minf(CRUISE_MPS, limit if limit > 1.0 else CRUISE_MPS)
	# Total length, cut at MAX_RUN_M.
	var end_i := pts.size() - 1
	var run_len := 0.0
	for i in range(1, pts.size()):
		run_len += pts[i - 1].distance_to(pts[i])
		if run_len >= MAX_RUN_M:
			end_i = i
			break
	var heading := (pts[1] - pts[0]).slide(Vector3.UP).normalized()
	var start := pts[0] + heading * 3.0 + Vector3(0.0, 0.7, 0.0)
	var pawn := VehicleSpawner.spawn(_main.vehicles_root, model, start, atan2(heading.x, heading.z))
	var v := pawn as RigidBody3D
	if not _report.check(v != null, "drive.spawn", case):
		return
	if v is CarVehicle and _forward(v).dot(heading) < 0.0:
		v.rotate_y(PI)
	for t in 45:
		_hold_wetness()
		await tree.physics_frame
	_main.player.enter_vehicle(v)
	v.contact_monitor = true
	v.max_contacts_reported = 6
	var idx := 1
	var off_t := 0
	var low_t := 0
	var stall_t := 0
	var worst_lat := 0.0
	var worst_at := ""
	var top := 0.0
	var bad := ""
	var ticks := 0
	var max_ticks := int((run_len / 8.0 + 40.0) * 60.0)
	var lat_a := LAT_ACCEL_WET if _wet > 0.5 else LAT_ACCEL_DRY
	var feel := {"launch_vy": 0.0, "snag_mps": 0.0, "slide_mps": 0.0, "shake_rad_s": 0.0, "air_ticks": 0}
	var feel_at := {}
	var spd_hist: Array[float] = []
	var braking := 0
	var last_steer := 0.0
	while ticks < max_ticks:
		_hold_wetness()
		await tree.physics_frame
		ticks += 1
		if not is_instance_valid(v) or not v.global_position.is_finite():
			bad = "car lost"
			break
		var p := v.global_position
		var fwd := _forward(v)
		var spd := v.linear_velocity.length()
		top = maxf(top, spd)
		# Progress along the lane.
		while idx < end_i and (p.distance_to(pts[idx]) < 5.0 or (pts[idx] - p).slide(Vector3.UP).dot((pts[mini(idx + 1, end_i)] - pts[idx]).slide(Vector3.UP)) < 0.0):
			idx += 1
		if idx >= end_i and p.distance_to(pts[end_i]) < 8.0:
			break
		# Faults.
		if tick_hook.is_valid():
			tick_hook.call(v)
		if _trace and ticks % 15 == 0:
			print("[DRIVE] trace %s t=%.2f idx=%d kmh=%.1f p=%s up=%.2f lat=%.2f touching=%s" % [case, ticks / 60.0, idx, spd * KMH, str(p.round()), v.global_basis.y.y, _lateral(pts, idx, p), _touching(v)])
		if ticks > 90:
			_feel_tick(v, pts, idx, spd, last_steer, braking > 0, spd_hist, feel, feel_at)
		var lat := _lateral(pts, idx, p)
		if absf(lat) > absf(worst_lat):
			worst_lat = lat
			worst_at = "point %d of %d, %.0f km/h" % [idx, end_i, spd * KMH]
		# The car's centre more than half a car past either asphalt edge.
		var past_edge := lat > width * OUTER_EDGE - HALF_CAR_M or -lat > width * INNER_EDGE - HALF_CAR_M
		off_t = off_t + 1 if past_edge else 0
		if off_t > OFF_ROAD_TICKS:
			bad = "left the asphalt (%.1f m %s of the lane, half width %.1f m; touching %s)" % [absf(lat), "right" if lat > 0.0 else "left", width, _touching(v)]
			break
		low_t = low_t + 1 if p.y < minf(pts[idx].y, pts[idx - 1].y) - 2.5 else 0
		if low_t > 30:
			bad = "dropped %.1f m below the deck" % (minf(pts[idx].y, pts[idx - 1].y) - p.y)
			break
		if v.global_basis.y.y < 0.5:
			bad = "flipped (touching %s)" % _touching(v)
			break
		stall_t = stall_t + 1 if (spd < 1.0 and ticks > 120) else 0
		if stall_t > STALL_TICKS:
			bad = "stalled against %s" % _touching(v)
			break
		# Steering: aim at a point ahead on the lane.
		var look := maxf(6.0, spd * 0.7)
		var j := idx
		var acc := p.distance_to(pts[j])
		while j < end_i and acc < look:
			acc += pts[j].distance_to(pts[j + 1])
			j += 1
		var to_t := (pts[j] - p).slide(Vector3.UP)
		var ang := fwd.signed_angle_to(to_t, Vector3.UP) # + = target to the left
		var steer := clampf(-ang * 2.2, -1.0, 1.0) # + = steer right
		_steer(steer)
		last_steer = steer
		# Speed: slow for the sharpest bend from just behind the car (it may still be in the
		# corner idx has run ahead of) to 50 m ahead.
		var k := maxi(idx - 2, 0)
		var dist := 0.0
		var max_turn := 0.0
		# Look as far ahead as it takes to brake for it: 50 m was too short at 120 km/h in the
		# wet, so the fast sports car reached city_ave_490's last bend at 80 km/h (2026-12-22).
		var brake_look := maxf(50.0, spd * spd / (2.0 * (4.0 if _wet > 0.5 else 6.0)) + 15.0)
		while k + 1 < end_i and dist < brake_look:
			var d0 := (pts[k + 1] - pts[k]).slide(Vector3.UP)
			var d1 := (pts[k + 2] - pts[k + 1]).slide(Vector3.UP) if k + 2 <= end_i else d0
			var seg := d0.length()
			if seg > 0.01 and d1.length() > 0.01:
				max_turn = maxf(max_turn, absf(d0.signed_angle_to(d1, Vector3.UP)) / seg)
			dist += seg
			k += 1
		var target := cruise
		if max_turn > 0.0001:
			target = minf(target, sqrt(lat_a / max_turn))
		target = maxf(target, 5.0)
		# Off the lane line (a start on a bend leaves the car up to 5 m off it): rejoin slowly.
		# At full throttle the aim-ahead steering crossed the lane and ran 4 m off the far side
		# (harbor_bayfront_rd, wet bike and sports car, 2026-12-22).
		if absf(lat) > 1.5:
			target = minf(target, 8.0)
		braking = 20 if spd > target + 2.5 else maxi(braking - 1, 0) # the brake's effect lingers a little
		_throttle(spd, target)
	_release_all()
	var reached := bad == "" and ticks < max_ticks
	if bad == "" and not reached:
		bad = "did not reach the end in %.0f s (got to point %d of %d)" % [max_ticks / 60.0, idx, end_i]
	print("[DRIVE] %s %s" % [case, JSON.stringify({"m": run_len, "s": ticks / 60.0, "top_kmh": top * KMH, "worst_lat_m": worst_lat, "worst_at": worst_at, "half_width_m": width, "fault": bad})])
	print("[FEEL] %s %s %s" % [case, JSON.stringify(feel), JSON.stringify(feel_at)])
	var feel_bad := ""
	if float(feel["launch_vy"]) > LAUNCH_VY:
		feel_bad += " launched %.1f m/s at %s;" % [feel["launch_vy"], feel_at.get("launch_vy", "")]
	if float(feel["snag_mps"]) > SNAG_DROP_MPS:
		feel_bad += " snagged, lost %.1f m/s at %s;" % [feel["snag_mps"], feel_at.get("snag_mps", "")]
	if float(feel["slide_mps"]) > SLIDE_MPS:
		feel_bad += " slid %.1f m/s sideways at %s;" % [feel["slide_mps"], feel_at.get("slide_mps", "")]
	if float(feel["shake_rad_s"]) > SHAKE_RAD_S:
		feel_bad += " shook %.1f rad/s at %s;" % [feel["shake_rad_s"], feel_at.get("shake_rad_s", "")]
	_report.check(feel_bad == "", "drive.feel", case + feel_bad)
	_report.check(bad == "", "drive.run", case + " " + bad, {"tick": ticks, "x": v.global_position.x if is_instance_valid(v) else 0.0, "z": v.global_position.z if is_instance_valid(v) else 0.0})
	if is_instance_valid(v):
		if _main.player.current_vehicle == v:
			_main.player.exit_current_vehicle()
		v.queue_free()
	elif _main.player.is_in_vehicle:
		# The car was freed mid-run: clear the seat so the next run's enter_vehicle works.
		_main.player.is_in_vehicle = false
		_main.player.current_vehicle = null
	await tree.physics_frame
	await tree.physics_frame


## One tick of the feel metrics: the worst launch, snag, slide and shake of the run, with where.
func _feel_tick(v: RigidBody3D, pts: PackedVector3Array, idx: int, spd: float, steer: float, braking: bool,
		spd_hist: Array[float], feel: Dictionary, feel_at: Dictionary) -> void:
	var where := "point %d (%s) %.0f km/h, touching %s" % [idx, str(v.global_position.round()), spd * KMH, _touching(v)]
	var seg := pts[idx] - pts[idx - 1]
	var rise := absf(seg.y) / maxf(Vector2(seg.x, seg.z).length(), 0.1) * spd # the road's own climb rate
	var vy := v.linear_velocity.y - rise
	if vy > float(feel["launch_vy"]):
		feel["launch_vy"] = vy
		feel_at["launch_vy"] = where
	spd_hist.append(spd)
	if spd_hist.size() > SNAG_WINDOW:
		spd_hist.pop_front()
	if not braking and spd_hist.size() == SNAG_WINDOW:
		var drop := spd_hist[0] - spd
		if drop > float(feel["snag_mps"]):
			feel["snag_mps"] = drop
			feel_at["snag_mps"] = where
	var right := v.global_basis.x.slide(Vector3.UP).normalized()
	if absf(steer) < SLIDE_STEER:
		var side := absf(v.linear_velocity.dot(right))
		if side > float(feel["slide_mps"]):
			feel["slide_mps"] = side
			feel_at["slide_mps"] = where
		var fwd_axis := v.global_basis.z.normalized()
		var rate := maxf(absf(v.angular_velocity.dot(fwd_axis)), absf(v.angular_velocity.dot(v.global_basis.x.normalized())))
		if rate > float(feel["shake_rad_s"]):
			feel["shake_rad_s"] = rate
			feel_at["shake_rad_s"] = where


## Names of what the car is pressed against, for the fault message.
func _touching(v: RigidBody3D) -> String:
	var names: PackedStringArray = []
	for b: Node in v.get_colliding_bodies():
		var label := str(b.name)
		if b.get_parent() != null:
			label = str(b.get_parent().name) + "/" + label
		var scr: Script = b.get_script() as Script
		if scr != null:
			label += " (%s)" % scr.resource_path.get_file()
		if b.has_meta(&"parked") or "parked" in b:
			label += " parked"
		if b is Node3D:
			label += " at %s" % str((b as Node3D).global_position.round())
		names.append(label)
	return ", ".join(names) if not names.is_empty() else "nothing (no wheel grip or no drive)"


func _steer(steer: float) -> void:
	if steer > 0.02:
		Input.action_release("move_left")
		Input.action_press("move_right", steer)
	elif steer < -0.02:
		Input.action_release("move_right")
		Input.action_press("move_left", -steer)
	else:
		Input.action_release("move_left")
		Input.action_release("move_right")


func _throttle(spd: float, target: float) -> void:
	if spd < target - 0.5:
		Input.action_release("move_back")
		Input.action_press("move_forward", clampf((target - spd) * 0.4, 0.3, 1.0))
	elif spd > target + 2.5:
		Input.action_release("move_forward")
		Input.action_press("move_back", clampf((spd - target) * 0.25, 0.2, 1.0))
	else:
		Input.action_release("move_forward")
		Input.action_release("move_back")


func _release_all() -> void:
	for a: String in ["move_forward", "move_back", "move_right", "move_left"]:
		Input.action_release(a)
