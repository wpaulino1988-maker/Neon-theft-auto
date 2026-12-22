extends Node3D
## Demo plan, gameplay item 5 (Will's OK, 2026-12-22): the three ways out each bring the stars
## to 0, at two stars, in the demo's light and crowd:
## 1. Break sight: chased down the route from Crossroads Service Bay, the player slips away into
##    the Harbor streets (put 250 m on, out of every unit's sight) and waits: the evade timer
##    clears the stars.
## 2. The Salt-Spray wash: seen by a unit it takes nothing; unseen it takes a star off, and the
##    second star goes with the timer or a second wash.
## 3. The water: off the South Beach jetty in the speedboat, 300 m out, the stars clear.
## Each prints how long it took. Failures print "Assertion failed: ...".

const WAYPOINTS: Array[Vector2] = [Vector2(155.0, 340.0), Vector2(175.0, 548.0)]
const PACE_MPS := 18.0
const CLEAR_LIMIT_S := 120.0
const WASH := Vector2(175.0, 548.0)
const EXPECTED_CHECKS := 7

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
	var player := GameSession.player as PlayerController
	police.player_busted.connect(func(_fine: int) -> void: _busts += 1)

	# 1. Break sight in the Harbor streets.
	var path := _route()
	var car := await _car_at(main, player, path[0])
	police.report_crime(2, path[0])
	var t := 0.0
	var d := 0.0
	var total := _length(path)
	var seg := 0
	while d < total and t < 120.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		d += PACE_MPS * dt
		while seg < path.size() - 2 and _cum(path, seg + 1) < d:
			seg += 1
		var a := path[seg]
		var b := path[seg + 1]
		var pos := a.lerp(b, clampf((d - _cum(path, seg)) / maxf(0.01, a.distance_to(b)), 0.0, 1.0))
		var flat := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		car.global_transform = Transform3D(Basis.looking_at(-flat if flat.length_squared() > 0.5 else Vector3.BACK, Vector3.UP), pos + Vector3.UP * 0.5)
		car.linear_velocity = flat * PACE_MPS
		if police.wanted_stars < 2:
			police.report_crime(2 - police.wanted_stars, pos)
	var chased := police.wanted_stars == 2 and not police._cruisers.is_empty()
	var hide := _hidden_spot(path[path.size() - 1], 250.0)
	car.global_position = hide + Vector3.UP * 0.5
	car.linear_velocity = Vector3.ZERO
	var clear_t := await _wait_clear(police, func() -> void:
		car.global_position = hide + Vector3.UP * 0.5
		car.linear_velocity = Vector3.ZERO)
	print("demo escape, Harbor streets: chased %s, hid at %s, stars clear after %.0f s (%d left, %d busts)" % [chased, str(hide.snapped(Vector3.ONE)), clear_t, police.wanted_stars, _busts])
	_check(chased, "the chase down to Salt-Spray had two stars and a cruiser")
	_check(police.wanted_stars == 0 and _busts == 0, "out of sight in the Harbor streets, two stars clear without a bust (%.0f s, %d busts)" % [clear_t, _busts])

	# 2. The Salt-Spray wash.
	police.clear_wanted()
	var wash := _wash_interactable()
	var wash_pos := wash.global_position if wash != null else Vector3(WASH.x, 2.0, WASH.y)
	car.global_position = wash_pos + Vector3.UP * 0.3
	car.linear_velocity = Vector3.ZERO
	await get_tree().physics_frame
	police.report_crime(2, wash_pos)
	police.has_los = true
	police._rules.has_los = true
	if wash != null:
		wash.trigger(player)
	var seen_stars := police.wanted_stars
	police.has_los = false
	police._rules.has_los = false
	if wash != null:
		wash.trigger(player)
	var unseen_stars := police.wanted_stars
	# A second wash while still unseen takes the last star.
	police.has_los = false
	police._rules.has_los = false
	if wash != null:
		wash.trigger(player)
	var second_stars := police.wanted_stars
	# Hidden 12 s, the second star drops by itself (WantedRules.STAR_DROP_SEC); the wash then takes
	# the last one. The crime was
	# a way back up the road, and the first 12 s when callers still report a driving player
	# (police_module RESPONSE_SEC) are over by the time the car reaches the wash.
	var wash_hide := _hidden_spot(wash_pos, 250.0)
	police.report_crime(2, wash_pos + Vector3(0.0, 0.0, -300.0))
	car.global_position = wash_hide + Vector3.UP * 0.5
	for i in int(PoliceModule.RESPONSE_SEC * 60.0) + 60:
		car.global_position = wash_hide + Vector3.UP * 0.5
		car.linear_velocity = Vector3.ZERO
		await get_tree().physics_frame
	car.global_position = wash_pos + Vector3.UP * 0.3
	await get_tree().physics_frame
	police.has_los = false
	police._rules.has_los = false
	if wash != null:
		wash.trigger(player)
	var busts_before := _busts
	var wash_clear := await _wait_clear(police, func() -> void:
		car.global_position = wash_hide + Vector3.UP * 0.5
		car.linear_velocity = Vector3.ZERO)
	print("demo escape, Salt-Spray wash: found %s, seen %d star(s), unseen %d, second wash %d, washed and away clear after %.0f s (%d busts)" % [wash != null, seen_stars, unseen_stars, second_stars, wash_clear, _busts - busts_before])
	_check(wash != null and seen_stars == 2, "the wash takes nothing while a unit sees the car (%d stars)" % seen_stars)
	_check(unseen_stars == 1, "unseen, the wash takes a star off (%d left)" % unseen_stars)
	_check(second_stars == 0 and police.wanted_stars == 0 and _busts == busts_before, "a second unseen wash takes the last star (%d left), and so does driving off out of sight (%.0f s)" % [second_stars, wash_clear])

	# 3. The water.
	police.clear_wanted()
	player.exit_current_vehicle()
	car.queue_free()
	var berth := SouthBeachJetty.berth_position(0)
	player.global_position = Vector3(berth.x, 1.0, berth.z - 4.0)
	for _i in 30:
		await get_tree().physics_frame
	var boat := VehicleSpawner.spawn(main, "speedboat", berth, 0.0) as Node3D
	await get_tree().physics_frame
	player.enter_vehicle(boat)
	police.report_crime(2, boat.global_position)
	var out := Vector3(berth.x, 0.3, berth.z + 300.0)
	var busts_sea := _busts
	var sea_clear := await _wait_clear(police, func() -> void:
		boat.global_position = out)
	print("demo escape, water: stars clear %.0f s after the boat is 300 m out (%d left)" % [sea_clear, police.wanted_stars])
	_check(police.wanted_stars == 0 and _busts == busts_sea, "300 m out on the water, two stars clear without a bust (%.0f s)" % sea_clear)
	police.clear_wanted()
	_check(_checks == EXPECTED_CHECKS - 1, "only %d checks ran" % _checks)
	print("PASS demo_escape_audit: %d checks" % _checks if _failures == 0 else "FAIL demo_escape_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _car_at(main: Node, player: PlayerController, at: Vector3) -> CarVehicle:
	if player.is_in_vehicle:
		player.exit_current_vehicle()
	var car := VehicleSpawner.spawn(main, DemoDirector.CAR_KEY, at + Vector3.UP * 0.6, 0.0) as CarVehicle
	await get_tree().physics_frame
	player.global_position = at + Vector3.RIGHT * 2.0
	player.enter_vehicle(car)
	await get_tree().physics_frame
	return car


## Game seconds until the stars reach 0 (keeping the player where `hold` puts them), at most
## CLEAR_LIMIT_S, run at 4x.
func _wait_clear(police: PoliceModule, hold: Callable) -> float:
	var prev := Engine.time_scale
	Engine.time_scale = 4.0
	var t := 0.0
	while police.wanted_stars > 0 and t < CLEAR_LIMIT_S:
		hold.call()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	Engine.time_scale = prev
	return t


## A spot on a road edge about `away` metres from `from`, Harbor side (south and west of it).
func _hidden_spot(from: Vector3, away: float) -> Vector3:
	var graph := WorldRegistry.road_graph as RoadGraph
	var best := Vector3.INF
	var bd := INF
	for eid: Variant in graph.edges:
		var e := graph.edges[eid] as RoadGraph.RoadEdge
		for p in e.centerline:
			var d := absf(Vector2(p.x - from.x, p.z - from.z).length() - away)
			if d < bd and p.x < from.x + 50.0 and p.y > 0.6:
				bd = d
				best = p
	return best


func _wash_interactable() -> Interactable3D:
	var best: Interactable3D = null
	var bd := 80.0 * 80.0
	for n in get_tree().root.find_children("*", "Interactable3D", true, false):
		var it := n as Interactable3D
		if StringName(it.action_id) != Interactable3D.ACT_CAR_WASH:
			continue
		var d := Vector2(it.global_position.x - WASH.x, it.global_position.z - WASH.y).length_squared()
		if d < bd:
			bd = d
			best = it
	return best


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
