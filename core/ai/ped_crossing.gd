class_name PedCrossing
extends RefCounted
## One planned street crossing for a PedestrianAgent, plus the shared crosswalk claims
## traffic reads. People reach the other side of a street on the crosswalk of a junction
## with lights or an all-way stop, on their walk signal. Outside Downtown and Midtown a few
## cross mid-block on a quiet street with no car near (Will's pick, 2026-12-22).
## Look/feel numbers are named here; how they feel is Will's call.

enum Phase { NONE, TO_KERB, WAIT, CROSS }

const MAX_DETOUR_M := 45.0          # farthest crosswalk a walker will go to
const SEARCH_RADIUS_M := 30.0       # crosswalks considered around the walker
const CROSS_CHANCE := 0.35          # share of new targets that cross the street when one is near
const MIN_START_CLEARANCE_S := 4.0  # walk signal left needed to step off the kerb
const MAX_START_CLEARANCE_S := 14.0 # the shortest walk signal is 18.8 s: he always gets a turn
const CROSS_PACE := 1.15            # walk speed multiplier on a crossing
const CROSS_HURRY_PACE := 1.6       # under HURRY_CLEARANCE_S of walk left, or the light turned
const HURRY_CLEARANCE_S := 3.0
const CROSS_CLEAR_S := 6.0          # someone caught mid-crossing reaches the kerb within this
const WAIT_GIVE_UP_S := 60.0        # a full light cycle is 38-75 s
const BLOCKED_GIVE_UP_S := 6.0      # a car parked on the crosswalk: pick another target
const KERB_REACH_M := 1.0
const KERB_RINGS: Array[float] = [0.0, 1.0, 2.0, 3.0] # waiting spot searched around the crosswalk's end
const ALL_WAY_CAR_MPS := 1.0        # at an all-way stop, a car moving faster than this in the box blocks
const MIDBLOCK_SHARE := 0.1         # quiet streets outside the city: share of crossings mid-block
const MIDBLOCK_CAR_CLEAR_M := 40.0
const MIDBLOCK_MAX_WIDTH_M := 16.0
const NO_MIDBLOCK_DISTRICTS := ["downtown", "midtown"]

## "node_id#idx" -> claiming pedestrian instance ids. Traffic yields to any claim.
static var _claims: Dictionary = {}


static func key(node_id: StringName, cw_idx: int) -> String:
	return "%s#%d" % [node_id, cw_idx]


static func claim(ped: Object, node_id: StringName, cw_idx: int) -> void:
	var k := key(node_id, cw_idx)
	var ids: Array = _claims.get(k, [])
	var id := ped.get_instance_id()
	if not ids.has(id):
		ids.append(id)
	_claims[k] = ids


static func release(ped: Object, node_id: StringName, cw_idx: int) -> void:
	var k := key(node_id, cw_idx)
	if not _claims.has(k):
		return
	var ids: Array = _claims[k]
	ids.erase(ped.get_instance_id())
	if ids.is_empty():
		_claims.erase(k)


static func is_claimed(node_id: StringName, cw_idx: int) -> bool:
	var k := key(node_id, cw_idx)
	if not _claims.has(k):
		return false
	var ids: Array = _claims[k]
	for i in range(ids.size() - 1, -1, -1):
		var o := instance_from_id(int(ids[i]))
		if o == null or not is_instance_valid(o):
			ids.remove_at(i)
	if ids.is_empty():
		_claims.erase(k)
		return false
	return true


static func claim_count() -> int:
	var n := 0
	for k: String in _claims.keys():
		n += (_claims[k] as Array).size()
	return n


static func clear_all() -> void:
	_claims.clear()


## Index of the crosswalk across edge_id at node, or -1.
static func crosswalk_index_for_edge(node: RoadGraph.RoadNode, edge_id: StringName) -> int:
	for i in node.crosswalk_segments.size():
		if StringName(node.crosswalk_segments[i].get("edge_id", &"")) == edge_id:
			return i
	return -1


static func is_crossable_node(node: RoadGraph.RoadNode) -> bool:
	return node != null and (node.control_type == RoadGraph.ControlType.TRAFFIC_LIGHT or node.control_type == RoadGraph.ControlType.STOP_ALL)


## Crosswalks of light and all-way-stop junctions near pos: [{node_id, cw_idx, a, b, dist}].
static func crosswalks_near(graph: RoadGraph, pos: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if graph == null:
		return out
	var cand: Dictionary = graph._gather_candidate_nodes(pos, radius + 12.0)
	for nid: Variant in cand.keys():
		var node := graph.nodes.get(nid, null) as RoadGraph.RoadNode
		if not is_crossable_node(node) or absf(pos.y - node.position.y) > RoadGraph.VERTICAL_TOLERANCE_M:
			continue
		for i in node.crosswalk_segments.size():
			var cw: Dictionary = node.crosswalk_segments[i]
			var a: Vector3 = cw.get("a", Vector3.ZERO)
			var b: Vector3 = cw.get("b", Vector3.ZERO)
			var d := minf(_xz(pos, a), _xz(pos, b))
			if d <= radius:
				out.append({"node_id": node.node_id, "cw_idx": i, "a": a, "b": b, "dist": d})
	return out


## Distance in XZ from p to the nearest light or all-way crosswalk segment (INF if none in range).
static func distance_to_crosswalk(graph: RoadGraph, p: Vector3, radius := 20.0) -> float:
	var best := INF
	for c: Dictionary in crosswalks_near(graph, p, radius + 15.0):
		var q := Geometry3D.get_closest_point_to_segment(Vector3(p.x, (c["a"] as Vector3).y, p.z), c["a"] as Vector3, c["b"] as Vector3)
		best = minf(best, _xz(p, q))
	return best


## Plans a crossing from `from`. Returns {node_id, cw_idx, kerb_a, kerb_b} or {} when no
## usable crosswalk is within MAX_DETOUR_M. kerb_a is the near waiting spot.
static func plan(from: Vector3, graph: RoadGraph, rng: RandomNumberGenerator) -> Dictionary:
	var near := crosswalks_near(graph, from, MAX_DETOUR_M)
	if near.is_empty():
		return {}
	near.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["dist"]) < float(y["dist"]))
	var tries := mini(3, near.size())
	for t in tries:
		var c: Dictionary = near[rng.randi() % tries] if t == 0 else near[t]
		var a: Vector3 = c["a"]
		var b: Vector3 = c["b"]
		if _xz(from, b) < _xz(from, a):
			var tmp := a
			a = b
			b = tmp
		var across := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var kerb_a := _kerb_spot(a, -across, from.y)
		var kerb_b := _kerb_spot(b, across, from.y)
		if not kerb_a.is_finite() or not kerb_b.is_finite():
			continue
		if WorldRegistry.is_segment_crossing_road(from, kerb_a, 0.6, 4):
			continue
		return {"node_id": c["node_id"], "cw_idx": int(c["cw_idx"]), "kerb_a": kerb_a, "kerb_b": kerb_b,
				"a": Vector3(a.x, from.y, a.z), "b": Vector3(b.x, from.y, b.z), "midblock": false}
	return {}


## A mid-block crossing straight over a quiet street to `target`, allowed only outside
## Downtown and Midtown, MIDBLOCK_SHARE of the time, with no vehicle within 40 m.
static func plan_midblock(from: Vector3, target: Vector3, district_id: String, rng: RandomNumberGenerator) -> Dictionary:
	if district_id in NO_MIDBLOCK_DISTRICTS or rng.randf() >= MIDBLOCK_SHARE:
		return {}
	if _xz(from, target) > MIDBLOCK_MAX_WIDTH_M:
		return {}
	for v: Node3D in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and v.global_position.distance_squared_to(from) < MIDBLOCK_CAR_CLEAR_M * MIDBLOCK_CAR_CLEAR_M:
			return {}
	return {"node_id": &"", "cw_idx": -1, "kerb_a": from, "kerb_b": target, "a": from, "b": target, "midblock": true}


## Seconds of walk signal left for this crosswalk (0 when not walkable; INF at an all-way stop).
static func clearance_left(node_id: StringName, cw_idx: int) -> float:
	var ctrl := WorldRegistry.intersection_controller
	if ctrl == null or not ctrl.has_method(&"ped_clearance_left"):
		return INF
	return float(ctrl.call(&"ped_clearance_left", node_id, cw_idx))


## At an all-way stop: no traffic car inside the junction box moving faster than ALL_WAY_CAR_MPS.
static func all_way_clear(graph: RoadGraph, node_id: StringName) -> bool:
	var node := graph.nodes.get(node_id, null) as RoadGraph.RoadNode
	if node == null:
		return true
	var r2 := (node.radius + 1.0) * (node.radius + 1.0)
	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v) or not (v is TrafficAgent3D):
			continue
		if Vector2(v.global_position.x - node.position.x, v.global_position.z - node.position.z).length_squared() > r2:
			continue
		if (v as TrafficAgent3D).velocity.length() > ALL_WAY_CAR_MPS:
			return false
	return true


## The paved spot off the road nearest a crosswalk's end (corners next to a junction are
## often its asphalt pad), searched in rings up to KERB_SEARCH_M. INF vector when none.
static func _kerb_spot(end: Vector3, outward: Vector3, y: float) -> Vector3:
	var side := outward.cross(Vector3.UP)
	for r: float in KERB_RINGS:
		var best := Vector3.INF
		for k in 8:
			var ang := TAU * float(k) / 8.0
			var p := end + (outward * cos(ang) + side * sin(ang)) * r if r > 0.0 else end
			p.y = y
			if WorldRegistry.is_paved_walk_spot(p) and not WorldRegistry.is_point_on_road(p, 0.2):
				if not best.is_finite() or p.distance_squared_to(end + outward * r) < best.distance_squared_to(end + outward * r):
					best = p
			if r == 0.0:
				break
		if best.is_finite():
			return best
	return Vector3.INF


## May this walker step off the kerb now? Light: enough walk left to be over before the cars get green.
## All-way stop: no car moving in the junction box.
static func may_start(a: PedestrianAgent) -> bool:
	var graph := WorldRegistry.road_graph as RoadGraph
	if graph == null:
		return true
	var nid: StringName = a._cross["node_id"]
	var node := graph.nodes.get(nid, null) as RoadGraph.RoadNode
	if node == null:
		return false
	if node.control_type == RoadGraph.ControlType.STOP_ALL:
		return all_way_clear(graph, nid)
	var over_s := _xz(a.global_position, a._cross["kerb_b"] as Vector3) / maxf(0.5, a._walk_speed * a.hurry * CROSS_PACE)
	return clearance_left(nid, int(a._cross["cw_idx"])) >= clampf(over_s, MIN_START_CLEARANCE_S, MAX_START_CLEARANCE_S)


## Crossing sub-state of the patrol branch: walk to the kerb, wait for the light, cross.
## Writes a._m_dir/a._m_spd; false when the walker stands still this tick.
static func step(a: PedestrianAgent, dt: float, near: bool) -> bool:
	match a._cross_phase:
		Phase.TO_KERB, Phase.WAIT:
			if not near: # far walkers never start a crossing
				a._end_crossing()
				a._pick_next_target()
				return false
			var kerb: Vector3 = a._cross["kerb_a"]
			if a._cross_phase == Phase.TO_KERB:
				a._m_dir = Vector3(kerb.x - a.global_position.x, 0.0, kerb.z - a.global_position.z)
				if a._m_dir.length() < KERB_REACH_M:
					a._cross_phase = Phase.WAIT
					a._cross_wait_t = 0.0
					a._cross_check_t = MIN_START_CLEARANCE_S # check at once
				return true
			a._m_dir = Vector3.ZERO
			a._m_spd = 0.0
			var across: Vector3 = (a._cross["kerb_b"] as Vector3) - a.global_position
			if Vector2(across.x, across.z).length_squared() > 0.04:
				a.rotation.y = lerp_angle(a.rotation.y, atan2(across.x, across.z), minf(1.0, 6.0 * dt))
			a._cross_wait_t += dt
			a._cross_check_t += dt
			if a._cross_check_t >= 0.25:
				a._cross_check_t = 0.0
				# A car parked on the crosswalk: wait a little, then go somewhere else.
				if PedUpkeep.crosswalk_blocked(a):
					a._cross_blocked_t += 0.25
					if a._cross_blocked_t >= BLOCKED_GIVE_UP_S:
						a.reroutes += 1
						a._end_crossing()
						a._pick_next_target()
					return true
				a._cross_blocked_t = 0.0
				if may_start(a):
					claim(a, a._cross["node_id"] as StringName, int(a._cross["cw_idx"]))
					a._cross_claimed = true
					a._cross_phase = Phase.CROSS
					a._cross_check_t = 0.0
			if a._cross_wait_t > WAIT_GIVE_UP_S:
				a._end_crossing()
				a._pick_next_target()
			return true
		Phase.CROSS:
			var leg_to: Vector3 = a._cross["kerb_b"]
			if a._cross_leg == 0:
				leg_to = a._cross["a"]
			elif a._cross_leg == 1:
				leg_to = a._cross["b"]
			a._m_dir = Vector3(leg_to.x - a.global_position.x, 0.0, leg_to.z - a.global_position.z)
			if a._cross_leg < 2 and a._m_dir.length() < 0.6:
				a._cross_leg += 1
			elif a._cross_leg >= 2 and a._m_dir.length() < 0.8:
				a._end_crossing()
				a.crossings_done += 1
				a._home = a.global_position
				a._pick_next_target()
				return true
			a._cross_check_t += dt
			if a._cross_claimed and not a._cross_hurry and a._cross_check_t >= 0.25:
				a._cross_check_t = 0.0
				var left := clearance_left(a._cross["node_id"] as StringName, int(a._cross["cw_idx"]))
				a._cross_hurry = left < HURRY_CLEARANCE_S
			a._m_spd = a._walk_speed * a.hurry * (CROSS_HURRY_PACE if a._cross_hurry else CROSS_PACE)
			return true
	return true


static func _xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
