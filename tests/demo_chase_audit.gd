extends Node3D
## Demo plan, gameplay item 4 (Will's OK, 2026-12-22): a scripted drive down the demo route
## (Downtown Plaza, past Southside Cash & Pawn, Crossroads Service Bay, Salt-Spray Auto Wash)
## with police after the player. The car follows the road graph's lanes at a steady pace, as a
## player holding the throttle would. Counted: cruisers stuck (still for 4 s, 30 m or more
## behind, while the chase goes on), roadblocks set ahead of the player, busts, and how much of
## the drive a cruiser kept within 120 m. Run at two stars (no roadblocks by the rules: they
## start at three) and at three stars. Failures print "Assertion failed: ...".

const WAYPOINTS: Array[Vector2] = [Vector2(0.0, 14.0), Vector2(-175.0, 175.0), Vector2(155.0, 340.0), Vector2(175.0, 548.0)]
const PACE_MPS := 18.0
const STUCK_S := 4.0
const STUCK_BEHIND_M := 30.0
const KEEP_UP_M := 120.0
const EXPECTED_CHECKS := 8

var _failures := 0
var _checks := 0
var _busts := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 30:
		await get_tree().physics_frame
	GameSession.started = true
	GameSession.paused = false
	GameSession.time_hours = DemoDirector.START_HOUR
	GameSession.day_speed_hours_per_min = 0.0
	SettingsManager.pedestrian_density = DemoDirector.PEOPLE_DENSITY
	var police := GameSession.get_module("police") as PoliceModule
	police.enabled = true
	police.player_busted.connect(func(_fine: int) -> void: _busts += 1)
	var path := _route()
	_check(path.size() > 20 and _length(path) > 600.0, "built the demo route from the road graph (%d points, %.0f m)" % [path.size(), _length(path)])
	for stars in [2, 3]:
		var r: Dictionary = await _drive(main, police, path, stars)
		print("demo chase at %d stars: %.0f s, stuck %d, roadblocks ahead %d (behind %d), busts %d, kept up %.0f%%, top cruisers %d, stars at end %d" % [
			stars, r["secs"], r["stuck"], r["blocks_ahead"], r["blocks_behind"], r["busts"], 100.0 * r["kept"], r["top"], r["end_stars"]])
		_check(int(r["stuck"]) == 0, "at %d stars no cruiser sticks on the route (%d stuck)" % [stars, r["stuck"]])
		_check(int(r["busts"]) == 0, "at %d stars nobody is busted at full speed (%d)" % [stars, r["busts"]])
		_check(float(r["kept"]) >= 0.5, "at %d stars a cruiser keeps within %.0f m for at least half the drive (%.0f%%)" % [stars, KEEP_UP_M, 100.0 * r["kept"]])
		if stars >= PoliceModule.ROADBLOCK_MIN_STARS:
			_check(int(r["blocks_ahead"]) >= 1, "at %d stars at least one roadblock lands ahead on the route (%d ahead, %d behind)" % [stars, r["blocks_ahead"], r["blocks_behind"]])
	police.clear_wanted()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran" % [_checks, EXPECTED_CHECKS])
	print("PASS demo_chase_audit: %d checks" % _checks if _failures == 0 else "FAIL demo_chase_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _drive(main: Node, police: PoliceModule, path: PackedVector3Array, stars: int) -> Dictionary:
	police.clear_wanted()
	var player := GameSession.player as PlayerController
	if player.is_in_vehicle:
		player.exit_current_vehicle()
	var start := path[0]
	var car := VehicleSpawner.spawn(main, DemoDirector.CAR_KEY, start + Vector3.UP * 0.6, 0.0) as CarVehicle
	await get_tree().physics_frame
	player.global_position = start + Vector3.RIGHT * 2.0
	player.enter_vehicle(car)
	await get_tree().physics_frame
	police.report_crime(stars, start)
	var busts0 := _busts
	var dist := 0.0
	var total := _length(path)
	var still_t := {}
	var stuck_ids := {}
	var block_ids := {}
	var ahead := 0
	var behind := 0
	var kept_t := 0.0
	var secs := 0.0
	var top := 0
	var seg := 0
	while dist < total and secs < 240.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		secs += dt
		dist += PACE_MPS * dt
		while seg < path.size() - 2 and _cum(path, seg + 1) < dist:
			seg += 1
		var a := path[seg]
		var b := path[seg + 1]
		var seg_len := maxf(0.01, a.distance_to(b))
		var f := clampf((dist - _cum(path, seg)) / seg_len, 0.0, 1.0)
		var pos := a.lerp(b, f)
		var dir := (b - a).normalized()
		var flat := Vector3(dir.x, 0.0, dir.z).normalized()
		if flat.length_squared() < 0.5:
			flat = Vector3.FORWARD
		car.global_transform = Transform3D(Basis.looking_at(-flat, Vector3.UP), pos + Vector3.UP * 0.5)
		car.linear_velocity = flat * PACE_MPS
		car.angular_velocity = Vector3.ZERO
		if police.wanted_stars < stars:
			police.report_crime(stars - police.wanted_stars, pos) # keep the chase at this level
		var near := false
		var live := 0
		for c: PoliceCruiserAgent in police._cruisers:
			if not is_instance_valid(c):
				continue
			live += 1
			var id := c.get_instance_id()
			var d := c.global_position.distance_to(pos)
			near = near or d <= KEEP_UP_M
			var spd := Vector2(c.velocity.x, c.velocity.z).length()
			if spd < 1.0 and d >= STUCK_BEHIND_M and c._ai_lod == 0:
				still_t[id] = float(still_t.get(id, 0.0)) + dt
				if float(still_t[id]) >= STUCK_S:
					stuck_ids[id] = c.global_position
			else:
				still_t[id] = 0.0
		top = maxi(top, live)
		if near:
			kept_t += dt
		if not police._roadblock.is_empty():
			var rb_pos: Vector3 = police._roadblock.get("pos", police._roadblock.get("center", Vector3.INF))
			var key := str(rb_pos.snapped(Vector3.ONE))
			if rb_pos.is_finite() and not block_ids.has(key):
				block_ids[key] = true
				if (rb_pos - pos).dot(flat) > 0.0:
					ahead += 1
				else:
					behind += 1
	var end_stars := police.wanted_stars
	for id: Variant in stuck_ids:
		print("demo chase: cruiser stuck at %s" % str(stuck_ids[id]))
	player.exit_current_vehicle()
	car.queue_free()
	return {"secs": secs, "stuck": stuck_ids.size(), "blocks_ahead": ahead, "blocks_behind": behind,
		"busts": _busts - busts0, "kept": kept_t / maxf(secs, 0.01), "top": top, "end_stars": end_stars}


## The lanes from waypoint to waypoint along the shortest road path (Dijkstra on the graph).
func _route() -> PackedVector3Array:
	var graph := WorldRegistry.road_graph as RoadGraph
	var out := PackedVector3Array()
	for i in WAYPOINTS.size() - 1:
		var a := _nearest_node(graph, WAYPOINTS[i])
		var b := _nearest_node(graph, WAYPOINTS[i + 1])
		var leg := _shortest(graph, a, b)
		for p in leg:
			if out.is_empty() or out[out.size() - 1].distance_to(p) > 0.5:
				out.append(p)
	return out


func _nearest_node(graph: RoadGraph, xz: Vector2) -> StringName:
	var best := &""
	var bd := INF
	for nid: Variant in graph.nodes:
		var n := graph.nodes[nid] as RoadGraph.RoadNode
		var d := Vector2(n.position.x, n.position.z).distance_squared_to(xz)
		if d < bd and not n.connected_edge_ids.is_empty():
			bd = d
			best = nid
	return best


func _shortest(graph: RoadGraph, from: StringName, to: StringName) -> PackedVector3Array:
	var dist := {from: 0.0}
	var prev := {}
	var open: Array[StringName] = [from]
	var done := {}
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if float(dist[open[i]]) < float(dist[open[bi]]):
				bi = i
		var u: StringName = open[bi]
		open.remove_at(bi)
		if done.has(u):
			continue
		done[u] = true
		if u == to:
			break
		var node := graph.nodes[u] as RoadGraph.RoadNode
		for eid: String in node.connected_edge_ids:
			var e := graph.edges.get(StringName(eid), null) as RoadGraph.RoadEdge
			if e == null:
				continue
			var fwd := e.start_node_id == u
			if not fwd and e.one_way:
				continue
			var v := e.end_node_id if fwd else e.start_node_id
			var nd := float(dist[u]) + e.length_m
			if nd < float(dist.get(v, INF)):
				dist[v] = nd
				prev[v] = [u, e, fwd]
				open.append(v)
	var legs: Array = []
	var cur := to
	while prev.has(cur):
		legs.push_front(prev[cur])
		cur = prev[cur][0]
	var pts := PackedVector3Array()
	for l: Array in legs:
		var e := l[1] as RoadGraph.RoadEdge
		var fwd := bool(l[2])
		var lane: PackedVector3Array
		if fwd:
			lane = e.fwd_lanes[0] if not e.fwd_lanes.is_empty() else e.centerline
		else:
			lane = e.rev_lanes[0] if not e.rev_lanes.is_empty() else e.centerline.duplicate()
			if e.rev_lanes.is_empty():
				lane.reverse()
		pts.append_array(lane)
	return pts


func _length(p: PackedVector3Array) -> float:
	return _cum(p, p.size() - 1)


var _cum_cache := PackedFloat32Array()
var _cum_for := 0
func _cum(p: PackedVector3Array, i: int) -> float:
	if _cum_for != p.size() or _cum_cache.size() != p.size():
		_cum_cache.resize(p.size())
		var acc := 0.0
		for k in p.size():
			if k > 0:
				acc += p[k - 1].distance_to(p[k])
			_cum_cache[k] = acc
		_cum_for = p.size()
	return _cum_cache[clampi(i, 0, p.size() - 1)]
