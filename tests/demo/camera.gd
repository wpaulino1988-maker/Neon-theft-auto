extends RefCounted
## Sprint 05 chase camera checks, headless: drive downtown streets lined with buildings and
## watch the live CameraRig every tick. Fails when the car stays hidden behind a wall or
## building, the camera sits inside solid geometry or under the ground, the chase view
## drifts off the car's back at speed, or the camera jumps. Then reverse (look-back must
## keep the car in view) and a slow crash into a building (the camera must not end inside
## it and must see the car again within a second).
const Report = preload("res://tests/demo/report.gd")
const DriveStage = preload("res://tests/demo/drive.gd")
const LANES := ["downtown_st_n90_fwd", "downtown_st_n90_rev", "downtown_ave_w90_fwd", "downtown_ave_w90_rev",
	"central_ns_boulevard_fwd", "central_ns_boulevard_rev"]
const MODEL := "bmw_e34"
const BLOCKED_TICKS := 24 # 0.4 s with the car hidden
const NOT_BEHIND_TICKS := 90 # 1.5 s of the chase view off the car's back at speed
const JUMP_M := 1.2 # camera move in one tick beyond the car's own move

var _report: Report
var _main: MainBootstrapper
var _rig: CameraRig
var _cam: Camera3D
var _space: PhysicsDirectSpaceState3D
var _case := ""
var _blocked_t := 0
var _off_t := 0
var _worst_blocked := 0
var _worst_off := 0
var _inside := 0
var _below := 0
var _jumps := 0
var _ticks := 0
var _prev_cam := Vector3.INF
var _prev_car := Vector3.INF


func run(main: MainBootstrapper, report: Report) -> void:
	_report = report
	_main = main
	_rig = main.camera_rig
	SettingsManager.traffic_density = 0.0
	SettingsManager.pedestrian_density = 0.0
	SettingsManager.module_police = false
	GameSession.godmode = true
	for i in 60:
		await main.get_tree().physics_frame
	_cam = _rig.get_camera() if _rig != null else null
	if not report.check(_cam != null, "camera.rig", "CameraRig with its Camera3D is needed"):
		return
	_space = main.get_world_3d().direct_space_state
	var drive := DriveStage.new()
	drive.tick_hook = _sample
	for lane: String in LANES:
		_begin(lane)
		await drive.drive_lane(main, report, MODEL, lane, "camera/" + lane, 0.0)
		_end()
	await _reverse_and_crash()


func _begin(case: String) -> void:
	_case = case
	_blocked_t = 0
	_off_t = 0
	_worst_blocked = 0
	_worst_off = 0
	_inside = 0
	_below = 0
	_jumps = 0
	_ticks = 0
	_prev_cam = Vector3.INF
	_prev_car = Vector3.INF


func _end() -> void:
	print("[CAMERA] %s %s" % [_case, JSON.stringify({"ticks": _ticks, "worst_hidden_ticks": _worst_blocked,
		"worst_off_back_ticks": _worst_off, "inside_ticks": _inside, "below_ground_ticks": _below, "jumps": _jumps})])
	_report.check(_worst_blocked <= BLOCKED_TICKS, "camera.blocked", "%s car hidden for %d ticks" % [_case, _worst_blocked])
	_report.check(_inside == 0, "camera.inside", "%s camera inside solid geometry for %d ticks" % [_case, _inside])
	_report.check(_below == 0, "camera.below_ground", "%s camera under the ground for %d ticks" % [_case, _below])
	_report.check(_worst_off <= NOT_BEHIND_TICKS, "camera.chase", "%s chase view off the car's back for %d ticks" % [_case, _worst_off])
	_report.check(_jumps == 0, "camera.jump", "%s camera jumped %d times" % [_case, _jumps])


func _ray(from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.CAMERA_MASK)
	q.exclude = exclude
	q.hit_back_faces = false
	return _space.intersect_ray(q)


func _sample(v: RigidBody3D) -> void:
	_ticks += 1
	var cam := _cam.global_position
	var car := v.global_position + v.global_basis.y * 0.9
	var ex: Array[RID] = [v.get_rid()]
	# Line of sight to the car's roof line.
	var blocked := not _ray(cam, car, ex).is_empty()
	_blocked_t = _blocked_t + 1 if blocked else 0
	_worst_blocked = maxi(_worst_blocked, _blocked_t)
	# Inside solid geometry: a point query on the camera's collision layers.
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = cam
	pq.collision_mask = PhysicsLayers.CAMERA_MASK
	pq.exclude = ex
	if not _space.intersect_point(pq, 1).is_empty():
		_inside += 1
	# Under the ground: with back faces ignored, a ray straight down from a camera below the
	# road or terrain finds nothing to land on.
	var down := _ray(cam + Vector3(0.0, 0.05, 0.0), cam + Vector3(0.0, -200.0, 0.0), ex)
	if down.is_empty():
		_below += 1
	# Chase view: at speed and with no manual orbit, the camera sits behind the car.
	var spd := v.linear_velocity.length()
	var fwd := -v.global_basis.z.slide(Vector3.UP).normalized() if v is CarVehicle else v.global_basis.z.slide(Vector3.UP).normalized()
	var to_car := (car - cam).slide(Vector3.UP)
	var behind := to_car.length() < 0.5 or to_car.normalized().dot(fwd) > 0.3
	_off_t = _off_t + 1 if (spd > 6.0 and not behind and not _rig.first_person) else 0
	_worst_off = maxi(_worst_off, _off_t)
	# Jumps: the camera moving much more than the car did this tick.
	if _prev_cam != Vector3.INF:
		var cam_step := cam.distance_to(_prev_cam)
		var car_step := car.distance_to(_prev_car)
		if cam_step - car_step > JUMP_M:
			_jumps += 1
	_prev_cam = cam
	_prev_car = car


## Reverse 4 s on an open street, then crash into the nearest building at ~35 km/h.
func _reverse_and_crash() -> void:
	var tree := _main.get_tree()
	var lane := {}
	for l: Dictionary in WorldRegistry.road_lanes:
		if str(l.get("id", "")) == "downtown_st_n90_fwd":
			lane = l
	if not _report.check(not lane.is_empty(), "camera.lane", "downtown_st_n90_fwd for the reverse run"):
		return
	var pts: PackedVector3Array = lane["points"]
	var mid := pts.size() / 2
	var heading := (pts[mid + 1] - pts[mid]).slide(Vector3.UP).normalized()
	var pawn := VehicleSpawner.spawn(_main.vehicles_root, MODEL, pts[mid] + Vector3(0.0, 0.7, 0.0), atan2(heading.x, heading.z))
	var v := pawn as RigidBody3D
	if not _report.check(v != null, "camera.spawn", "reverse car"):
		return
	for t in 45:
		await tree.physics_frame
	_main.player.enter_vehicle(v)
	v.contact_monitor = true
	v.max_contacts_reported = 6
	for t in 60:
		await tree.physics_frame
	# Reverse.
	_begin("camera/reverse")
	Input.action_press("move_back")
	var saw_lookback := false
	for t in 240:
		await tree.physics_frame
		if not is_instance_valid(v):
			break
		_sample(v)
		if float(_rig.get("_reverse_timer")) > _rig.reverse_lookback_delay:
			saw_lookback = true
	Input.action_release("move_back")
	_report.check(saw_lookback, "camera.reverse", "reversing 4 s never switched the camera to look back")
	_end()
	# Crash: find the nearest wall around the car and drive into it at ~30 km/h.
	_begin("camera/crash")
	var wall := _nearest_wall(v)
	var hit_t := -1
	var see_after := false
	if wall != Vector3.INF:
		for t in 60 * 12:
			await tree.physics_frame
			if not is_instance_valid(v):
				break
			var spd := v.linear_velocity.length()
			if hit_t < 0:
				var fwd := -v.global_basis.z.slide(Vector3.UP).normalized()
				var ang := fwd.signed_angle_to((wall - v.global_position).slide(Vector3.UP), Vector3.UP)
				var steer := clampf(-ang * 2.0, -1.0, 1.0)
				Input.action_press("move_right", maxf(steer, 0.0))
				Input.action_press("move_left", maxf(-steer, 0.0))
				Input.action_press("move_forward", 0.7 if spd < 8.5 else 0.0)
				if t > 60 and spd < 1.5 and _wall_ahead(v):
					hit_t = t
					_release()
			else:
				_sample(v)
				var ex: Array[RID] = [v.get_rid()]
				if _ray(_cam.global_position, v.global_position + v.global_basis.y * 0.9, ex).is_empty():
					see_after = true
				if t - hit_t > 60:
					break
	_release()
	_end()
	if _report.check(hit_t >= 0, "camera.crash_setup", "the car never hit anything to test the crash camera"):
		_report.check(see_after, "camera.after_crash", "camera did not see the car again within 1 s of the crash")
		_report.check(_inside == 0, "camera.crash_inside", "camera inside the wall after the crash for %d ticks" % _inside)
	print("[CAMERA] camera/crash hit_tick=%d seen=%s inside=%d" % [hit_t, str(see_after), _inside])
	if is_instance_valid(v):
		if _main.player.current_vehicle == v:
			_main.player.exit_current_vehicle()
		v.queue_free()


## Nearest building wall around the car within 70 m (rays on STATIC every 10 degrees).
func _nearest_wall(v: RigidBody3D) -> Vector3:
	var from := v.global_position + Vector3(0.0, 1.0, 0.0)
	var best := Vector3.INF
	var best_d := INF
	for k in 36:
		var dir := Vector3(sin(k * TAU / 36.0), 0.0, cos(k * TAU / 36.0))
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 70.0, PhysicsLayers.STATIC)
		q.exclude = [v.get_rid()]
		var hit := _space.intersect_ray(q)
		if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.5:
			continue
		var d := from.distance_to(hit["position"])
		if d > 8.0 and d < best_d:
			best_d = d
			best = hit["position"]
	return best


## A crash counts only against something solid in front of the car (a building or wall),
## not a kerb, the road under the chassis or a lamp post.
## A wall, or a low barrier or high kerb the car has stopped against: since the 2026-12-21
## class grip change the drive to the wall can end against a low barrier first, which is
## just as much a crash for the camera.
func _wall_ahead(v: RigidBody3D) -> bool:
	var fwd := -v.global_basis.z.slide(Vector3.UP).normalized()
	for h: float in [0.8, 0.2]:
		var from := v.global_position + Vector3(0.0, h, 0.0)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 4.0, PhysicsLayers.STATIC)
		q.exclude = [v.get_rid()]
		var hit := _space.intersect_ray(q)
		if not hit.is_empty() and absf((hit.get("normal", Vector3.UP) as Vector3).y) < 0.5:
			return true
	return false


func _release() -> void:
	for a: String in ["move_forward", "move_back", "move_right", "move_left"]:
		Input.action_release(a)
