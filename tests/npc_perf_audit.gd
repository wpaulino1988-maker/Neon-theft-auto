extends Node3D
## NPC plan Task 7: what the new NPC behaviour costs. Around the Downtown light junction
## with 32 walkers and the traffic the game spawns, it times script and physics work per
## frame with the behaviour on and switched off (PedestrianManager.behaviour_on), in
## alternating runs, and checks the added cost: at most 0.35 ms a frame on average and
## 1.0 ms on the 99th-percentile frame. Headless timing differs from the PC; the PC figure
## decides (tools\fps_gate.cmd -Police chase on Medium and Low).

const WALKERS := 32
const FRAMES := 600
const RUNS := 4 # alternating on/off runs: headless timing drifts by up to 1 ms between runs
const MAX_ADDED_AVG_MS := 0.35
const MAX_ADDED_P99_MS := 1.0

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 20:
		await get_tree().physics_frame
	GameSession.time_hours = 12.0
	GameSession.day_speed_hours_per_min = 0.0
	var mgr: PedestrianManager = main.ped_mgr
	var graph := WorldRegistry.road_graph as RoadGraph
	var node: RoadGraph.RoadNode = null
	var best := INF
	# Pass a district after "--" (for example midtown) to time that district's lights.
	var want := ""
	for arg: String in OS.get_cmdline_user_args():
		want = arg
	for n: Variant in graph.nodes.values():
		var rn := n as RoadGraph.RoadNode
		if want != "" and PedestrianManager.district_id_at(rn.position) != want:
			continue
		if rn.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT and rn.position.length() < best:
			best = rn.position.length()
			node = rn
	GameSession.player.global_position = WorldRegistry.find_safe_ground_point(Vector2(node.position.x + 12.0, node.position.z + 12.0))
	SettingsManager.pedestrian_density = 1.0
	# Fill the crowd around the junction (the manager keeps it topped up from here).
	for i in WALKERS:
		var sw := WorldRegistry.nearest_sidewalk(node.position + Vector3(cos(i * 0.7) * (10.0 + i), 0.0, sin(i * 0.7) * (10.0 + i)), 20.0)
		if sw.is_empty():
			continue
		var pt := WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.4)
		if not pt.is_finite() or mgr._peds.size() >= PedestrianManager.MAX_PEDS:
			continue
		var p := mgr._pool.acquire() as PedestrianAgent
		p.rng.seed = 900 + i
		p.reset_for_spawn(pt + Vector3.UP * 0.03)
		mgr._peds.append(p)
	for _i in 120:
		await get_tree().physics_frame
	var on: Array[float] = []
	var off: Array[float] = []
	for r in RUNS:
		for flag: bool in [true, false]:
			PedestrianManager.behaviour_on = flag
			for _w in 60:
				await get_tree().physics_frame
			var samples := await _sample()
			(on if flag else off).append_array(samples)
	PedestrianManager.behaviour_on = true
	var avg_on := _avg(on)
	var avg_off := _avg(off)
	var p99_on := _pct(on, 0.99)
	var p99_off := _pct(off, 0.99)
	print("npc perf at %s: %d walkers, on avg %.3f ms p99 %.3f ms, off avg %.3f ms p99 %.3f ms, added avg %.3f p99 %.3f" % [PedestrianManager.district_id_at(node.position), mgr._peds.size(), avg_on, p99_on, avg_off, p99_off, avg_on - avg_off, p99_on - p99_off])
	_check(mgr._peds.size() >= 24, "the crowd was there (%d walkers)" % mgr._peds.size())
	_check(avg_on - avg_off <= MAX_ADDED_AVG_MS, "the new behaviour adds at most %.2f ms a frame on average (%.3f)" % [MAX_ADDED_AVG_MS, avg_on - avg_off])
	_check(p99_on - p99_off <= MAX_ADDED_P99_MS, "and at most %.1f ms on the 99th-percentile frame (%.3f)" % [MAX_ADDED_P99_MS, p99_on - p99_off])
	print("PASS npc_perf_audit: %d checks" % _checks if _failures == 0 else "FAIL npc_perf_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## Script and physics time of each frame (ms), from the engine's own monitors.
func _sample() -> Array[float]:
	var out: Array[float] = []
	for _f in FRAMES:
		await get_tree().physics_frame
		var ms := (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
		out.append(ms)
	return out


func _avg(a: Array[float]) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(1.0, a.size())


func _pct(a: Array[float], q: float) -> float:
	var b := a.duplicate()
	b.sort()
	return b[clampi(int(q * b.size()), 0, b.size() - 1)] if not b.is_empty() else 0.0
