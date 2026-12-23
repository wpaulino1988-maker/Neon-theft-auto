extends Node3D
## NPC plan Task 7: what the new NPC behaviour costs. Around the Downtown light junction
## with 32 walkers and the traffic the game spawns, it times every script's work each frame
## with the behaviour on and switched off (PedestrianManager.behaviour_on), in many short
## pairs, and checks the added cost: at most 0.35 ms a frame on average (the middle pair) and
## 1.0 ms on the 99th-percentile frame (all frames). A round over a limit is measured again, up
## to three in all: real cost fails every round, a chance stall does not. Run it with nothing
## else going: on a busy PC the noise is bigger than the limits. The PC figure
## decides (tools\fps_gate.cmd -Police chase on Medium and Low).

const WALKERS := 32
const FRAMES := 200
const PAIRS := 12 # each pair times on and off back to back, in alternating order
const SETTLE_FRAMES := 40
const MAX_ROUNDS := 3
const LAST_ROUND_START_MS := 110000 # leaves time to finish inside tools\check.ps1's 240 s
const MAX_ADDED_AVG_MS := 0.35
const MAX_ADDED_P99_MS := 1.0

var _failures := 0
var _checks := 0
var _physics_ms := 0.0
var _process_ms := 0.0


## Runs first or last in every frame, so a pair of them times all the scripts in between.
class Marker extends Node:
	var on_tick: Callable

	func _init(tick: Callable, priority: int) -> void:
		on_tick = tick
		process_priority = priority
		process_physics_priority = priority

	func _physics_process(_delta: float) -> void:
		on_tick.call(true)

	func _process(_delta: float) -> void:
		on_tick.call(false)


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
	var start := [0]
	add_child(Marker.new(func(_physics: bool) -> void: start[0] = Time.get_ticks_usec(), -1000000))
	add_child(Marker.new(func(physics: bool) -> void:
		var ms := (Time.get_ticks_usec() - int(start[0])) / 1000.0
		if physics:
			_physics_ms += ms
		else:
			_process_ms += ms, 1000000))
	var began := Time.get_ticks_msec()
	var on: Array[float] = []
	var off: Array[float] = []
	var added_avg := INF
	var added_p99 := INF
	for attempt in MAX_ROUNDS:
		on.clear()
		off.clear()
		var added_avgs: Array[float] = []
		for r in PAIRS:
			var pair := {}
			for flag: bool in ([true, false] if r % 2 == 0 else [false, true]):
				PedestrianManager.behaviour_on = flag
				for _w in SETTLE_FRAMES:
					await get_tree().process_frame
				pair[flag] = await _sample()
				(on if flag else off).append_array(pair[flag])
			added_avgs.append(_avg(pair[true]) - _avg(pair[false]))
		added_avg = _pct(added_avgs, 0.5)
		added_p99 = _pct(on, 0.99) - _pct(off, 0.99)
		print("npc perf round %d: added avg %.3f p99 %.3f" % [attempt + 1, added_avg, added_p99])
		if (added_avg <= MAX_ADDED_AVG_MS and added_p99 <= MAX_ADDED_P99_MS) or Time.get_ticks_msec() - began > LAST_ROUND_START_MS:
			break
	PedestrianManager.behaviour_on = true
	print("npc perf at %s: %d walkers, on avg %.3f ms p99 %.3f ms, off avg %.3f ms p99 %.3f ms, added avg %.3f p99 %.3f" % [PedestrianManager.district_id_at(node.position), mgr._peds.size(), _avg(on), _pct(on, 0.99), _avg(off), _pct(off, 0.99), added_avg, added_p99])
	_check(mgr._peds.size() >= 24, "the crowd was there (%d walkers)" % mgr._peds.size())
	_check(added_avg <= MAX_ADDED_AVG_MS, "the new behaviour adds at most %.2f ms a frame on average (%.3f)" % [MAX_ADDED_AVG_MS, added_avg])
	_check(added_p99 <= MAX_ADDED_P99_MS, "and at most %.1f ms on the 99th-percentile frame (%.3f)" % [MAX_ADDED_P99_MS, added_p99])
	print("PASS npc_perf_audit: %d checks" % _checks if _failures == 0 else "FAIL npc_perf_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## Script time of each frame (ms): its _process plus the physics ticks that ran before it.
func _sample() -> Array[float]:
	var out: Array[float] = []
	for _f in FRAMES:
		await get_tree().process_frame
		out.append(_physics_ms + _process_ms)
		_physics_ms = 0.0
		_process_ms = 0.0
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
