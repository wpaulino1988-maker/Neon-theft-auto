extends RefCounted
## Sprint 07 traffic flow: watch the real pooled traffic at busy city stops for 90 s each,
## at full traffic density, and flag a car that stays stopped with no red light ahead of it or
## of the queue it sits in (stuck), one that waits at a red light longer than any signal cycle
## (signal fault), and a stop where no car crosses a junction (gridlock). Observes only; no
## scripted cars. TRAFFIC_STOPS=a,b limits the stops; TRAFFIC_DENSITY sets the density; TRAFFIC_LEVEL
## the graphics level, which says how many cars there can be.
const Report = preload("res://tests/demo/report.gd")
const STOPS := ["downtown", "midtown", "civic_oldtown", "arts_neon", "suburbs_east"]
const STEP := 6 # 10 Hz
const WATCH_FRAMES := 5400 # 90 s at 60 ticks/s, longer than RED_WAIT_SEC so a stuck signal can fail
const SETTLE_FRAMES := 120
const STUCK_SEC := 20.0
const RED_WAIT_SEC := 60.0 # the longest red at a 4-way signal is about 56 s
const STOPPED_MPS := 0.3
const RESPAWN_JUMP_M := 15.0 # a pooled car that moves this far in 0.1 s was reused at a new spot

var _report: Report


func run(main: MainBootstrapper, report: Report) -> void:
	_report = report
	var director := main.get_node_or_null("TrafficDirector") as TrafficDirector
	if not report.check(director != null and director._pool != null, "traffic.setup", "Expected the traffic director and its pool"):
		return
	SettingsManager.module_police = false
	GameSession.godmode = true
	var env := OS.get_environment("TRAFFIC_DENSITY")
	SettingsManager.traffic_density = float(env) if env != "" else 1.0 # the busiest the setting allows
	var level := OS.get_environment("TRAFFIC_LEVEL") # low, medium, high or ultra_high
	if level != "":
		SettingsManager.graphics_quality = level
		SettingsManager.changed.emit()
	var centers := {}
	for entry: Dictionary in WorldRegistry.districts:
		var district := entry.get("node") as DistrictChunk3D
		if district != null:
			centers[district.district_id] = Vector2(district.global_position.x + 9.0, district.global_position.z + 9.0)
	var totals := {"cars": 0, "stuck": 0, "red_long": 0, "crossings": 0}
	var only := OS.get_environment("TRAFFIC_STOPS").strip_edges()
	var stops: PackedStringArray = only.split(",", false) if only != "" else PackedStringArray(STOPS)
	for stop: String in stops:
		if not report.check(centers.has(stop), "traffic.district", "Missing district " + stop):
			continue
		var focus := WorldRegistry.find_safe_ground_point(centers[stop] as Vector2)
		main.player.velocity = Vector3.ZERO
		main.player.global_position = focus
		main.player.reset_physics_interpolation()
		for _i in SETTLE_FRAMES:
			await main.get_tree().physics_frame
		var crossed_before := director.get_total_junctions_crossed()
		var retired: Array[Dictionary] = []
		var tracks := {} # id -> {stopped, red, max_stopped, max_red, flagged_stuck, flagged_red, samples, stopped_samples}
		for frame in range(1, WATCH_FRAMES + 1):
			await main.get_tree().physics_frame
			if frame % STEP != 0:
				continue
			var dt := float(STEP) / 60.0
			var seen := {}
			for node in director.get_pool_agents():
				if not (is_instance_valid(node) and node is TrafficAgent3D and director._pool.is_active(node)):
					continue
				var car := node as TrafficAgent3D
				var id := car.get_instance_id()
				seen[id] = true
				# The pool hands a released car straight back out at a new spawn point: a new car.
				if tracks.has(id) and ((tracks[id] as Dictionary).last as Vector3).distance_to(car.global_position) > RESPAWN_JUMP_M:
					retired.append(tracks[id])
					tracks.erase(id)
				if not tracks.has(id):
					tracks[id] = {"stopped": 0.0, "red": 0.0, "max_stopped": 0.0, "max_red": 0.0, "stuck": false, "red_long": false,
						"samples": 0, "stopped_samples": 0, "last": car.global_position}
				var t: Dictionary = tracks[id]
				t.last = car.global_position
				t.samples += 1
				var stopped: bool = car._speed < STOPPED_MPS
				if stopped:
					t.stopped_samples += 1
				if stopped and _queue_at_red(car):
					t.red += dt
					t.stopped = 0.0
				elif stopped:
					t.stopped += dt
					t.red = 0.0
				else:
					t.stopped = 0.0
					t.red = 0.0
				t.max_stopped = maxf(t.max_stopped, t.stopped)
				t.max_red = maxf(t.max_red, t.red)
				if t.stopped > STUCK_SEC and not t.stuck:
					t.stuck = true
					_report.check(false, "traffic.stuck", "A car has stood still for %d s with no red light ahead" % int(STUCK_SEC),
						_car_data(car, stop))
				if t.red > RED_WAIT_SEC and not t.red_long:
					t.red_long = true
					_report.check(false, "traffic.red_wait", "A car has waited at a red light longer than any signal cycle",
						_car_data(car, stop))
			# A car recycled mid-stop (out of sight) starts a new track if it comes back.
			for id in tracks.keys():
				if not seen.has(id):
					(tracks[id] as Dictionary).stopped = 0.0
					(tracks[id] as Dictionary).red = 0.0
		var crossings := director.get_total_junctions_crossed() - crossed_before
		var stuck := 0
		var red_long := 0
		var samples := 0
		var stopped_samples := 0
		var all_tracks: Array = tracks.values() + retired
		for t: Dictionary in all_tracks:
			stuck += 1 if t.stuck else 0
			red_long += 1 if t.red_long else 0
			samples += int(t.samples)
			stopped_samples += int(t.stopped_samples)
			if not t.stuck:
				_report.check(true, "traffic.stuck", "")
			if not t.red_long:
				_report.check(true, "traffic.red_wait", "")
		if SettingsManager.traffic_density >= 0.5:
			_report.check(all_tracks.size() >= 3, "traffic.cars", "Too few traffic cars at " + stop, {"cars": all_tracks.size()})
		_report.check(all_tracks.size() < 3 or crossings > 0, "traffic.gridlock", "No car crossed a junction in 90 s at " + stop,
			{"cars": all_tracks.size(), "crossings": crossings})
		var frac := float(stopped_samples) / maxf(1.0, float(samples))
		print("[TRAFFIC] %s cars=%d crossings=%d stuck=%d red_long=%d stopped=%.0f%%" % [stop, all_tracks.size(), crossings, stuck, red_long, frac * 100.0])
		_report.metric("traffic." + stop, {"cars": all_tracks.size(), "crossings": crossings, "stuck": stuck, "red_long": red_long, "stopped_pct": snappedf(frac * 100.0, 0.1)})
		totals.cars += all_tracks.size()
		totals.stuck += stuck
		totals.red_long += red_long
		totals.crossings += crossings
	_report.metric("traffic.total", totals)


## True when the car waits at a red light itself or sits in a queue of stopped cars whose
## first car waits at a red light (a long queue can outlast STUCK_SEC behind a red).
func _queue_at_red(car: TrafficAgent3D) -> bool:
	var c: TrafficAgent3D = car
	for _i in 12:
		if c.waiting_at_red_light:
			return true
		if c._ray == null or not c._ray.is_colliding() or not (c._ray.get_collider() is TrafficAgent3D):
			return false
		c = c._ray.get_collider() as TrafficAgent3D
		if c == car:
			return false
	return false


func _queue_head(car: TrafficAgent3D) -> String:
	var c: TrafficAgent3D = car
	var n := 0
	for _i in 12:
		if c._ray == null or not c._ray.is_colliding() or not (c._ray.get_collider() is TrafficAgent3D):
			break
		var nxt := c._ray.get_collider() as TrafficAgent3D
		if nxt == car:
			return "loop of %d cars" % (n + 1)
		c = nxt
		n += 1
	var what := "nothing"
	if c._ray != null and c._ray.is_colliding():
		var o: Object = c._ray.get_collider()
		what = "player" if o == GameSession.active_pawn else ((o as Node).name if o is Node else str(o))
	return "%d cars ahead; first at %s speed=%.2f red=%s junction=%s edge=%s blocked_by=%s" % [n, str(c.global_position.snapped(Vector3.ONE * 0.1)),
		c._speed, c.waiting_at_red_light, c._in_junction, String(c._edge_id), what]


func _car_data(car: TrafficAgent3D, stop: String) -> Dictionary:
	var blocker := ""
	if car._ray != null and car._ray.is_colliding():
		var c: Object = car._ray.get_collider()
		blocker = (c as Node).name if c is Node else str(c)
		if c is PedestrianAgent:
			var ped := c as PedestrianAgent
			blocker = "pedestrian state=%d civ=%s pos=%s vel=%.2f flee=%.1f" % [ped._state, ped.is_civilian,
				str(ped.global_position.snapped(Vector3.ONE * 0.1)), ped.velocity.length(), ped._flee_timer]
		elif c is TrafficAgent3D:
			var b := c as TrafficAgent3D
			blocker = "car pos=%s speed=%.2f red=%s blocked=%s blocked_t=%.1f junction=%s edge=%s dir=%d stopwait=%.1f gap=%.1f" % [
				str(b.global_position.snapped(Vector3.ONE * 0.1)), b._speed, b.waiting_at_red_light, b._blocked, b._blocked_t,
				b._in_junction, String(b._edge_id), b._dir, b._stop_wait_t, b.global_position.distance_to(car.global_position)]
		elif c == GameSession.active_pawn:
			blocker = "player"
		elif c is Node3D:
			var n := c as Node3D
			var scr: Script = n.get_script() as Script
			blocker = "%s script=%s parent=%s pos=%s layer=%d" % [n.name, scr.resource_path if scr != null else "-",
				n.get_parent().name if n.get_parent() != null else "-", str(n.global_position.snapped(Vector3.ONE * 0.1)),
				(n as CollisionObject3D).collision_layer if n is CollisionObject3D else -1]
	return {"stop": stop, "pos": str(car.global_position.snapped(Vector3.ONE * 0.1)), "edge": String(car._edge_id),
		"in_junction": car._in_junction, "dir": car._dir, "queue": _queue_head(car), "blocked": car._blocked, "blocker": blocker, "speed_limit": car.speed_limit}
