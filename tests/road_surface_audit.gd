extends Node3D
## Headless sweep of the drivable road surface on the whole island (Will, 2026-12-22: "the driving
## and roads" felt the most broken). Every height comes from a physics ray against the solid world
## (the surface tyres touch), never from the terrain height function.
##
## Along every lane of every road (0.5 m apart) and every turn path through every junction:
##  HOLE      no road or ground within 1 m of the lane's height: a hole or missing collision.
##  POKE      the ground (terrain) stands above the road's own surface: terrain through the road.
##  OFFROAD   the lane runs over bare ground, not asphalt: the road ends or narrows under it.
##  STEP      the surface jumps more than STEP_M in 0.5 m along the lane: a step or a lip.
##  BUMP      the slope changes more than BUMP_D2 within 1 m: a sharp ridge or dip a car hops on.
##  ACROSS    the surface 1.2 m to either side of the lane centre differs more than ACROSS_M:
##            a seam, ridge or rut across the lane.
##  GRADE     the road's own grade changes more than GRADE_CHANGE within GRADE_SPAN_M, as where a
##            climb runs straight into a flat junction or a bridge end: a crest that throws a
##            car or a dip that shakes it (lead dev's drive stage found these, 2026-12-22).
##  PATHEND   past the end of a footpath outside Downtown (raised over the grass), the ground falls
##            more than PATHEND_M in 0.5 m: a lip a car hops (PC demo play, 2026-12-22).
##  OBSTACLE  something solid that is not road or ground (rail, tree, rock, prop, wall) stands in
##            a car-sized box over the lane, 0.35 to 1.4 m above the surface.
##
## First run (2026-12-22): 14 spots. The four bent two-road joints (Highlands, Estates, Airfield,
## Marina) had open ground on the outside of the bend, 0.3-0.45 m below the road and a 5 m hole at
## the Highlands joint; RoadJunctionBuilder now closes it with asphalt.
## Each group is capped by its *_KNOWN count so any new fault fails; lower a count when spots are
## fixed, never raise one to get a pass. Run with "-- --list" to print every finding with its place.

const STEP_M := 0.10
const BUMP_D2 := 0.10
const ACROSS_M := 0.15
const SIDE_M := 1.2
const SAMPLE_M := 0.5
const BOX_EVERY_M := 2.0
const HOLE_M := 1.0
const POKE_M := 0.06
const PATHEND_M := 0.15
const GRADE_CHANGE := 0.12 # rise per metre: 0.12 is about 7 degrees
const GRADE_SPAN_M := 2.0

const HOLE_KNOWN := 0
const POKE_KNOWN := 0
const STEP_KNOWN := 0
const BUMP_KNOWN := 0
const ACROSS_KNOWN := 2 # the lane edge by the Runway Approach Pit Stop and on west_canyon_rd by the hangar (2026-12-22)
const OBSTACLE_KNOWN := 0
const OFFROAD_KNOWN := 0
const PATHEND_KNOWN := 0
const UNDER_KNOWN := 208 # roads standing high over low ground: see HANDOFF section 8, a look change (walls or fill under the road) for lead dev and Will
const UNDER_GAP_M := 1.2 # a car fits under a road edge this high over the ground (a cruiser wedged under central_west_stops_link, 2026-12-22)
const GRADE_KNOWN := 3 # crests and dips where a climb meets a flat junction or a bridge end, both directions (32 on 2026-12-22; RoadSpline3D eases dips and approaches)

var _failures := 0
var _checks := 0
var _list := false
var _space: PhysicsDirectSpaceState3D
var _graph: RoadGraph
var _box := BoxShape3D.new()
var _class_cache := {}
var _found := {"HOLE": [], "POKE": [], "STEP": [], "BUMP": [], "ACROSS": [], "OBSTACLE": [], "GRADE": [], "OFFROAD": [], "PATHEND": [], "UNDER": []}
var _samples := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: road_surface_audit: " + msg)


func _ready() -> void:
	_list = "--list" in OS.get_cmdline_user_args()
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	for i in 12:
		await get_tree().physics_frame
	_space = world.get_world_3d().direct_space_state
	_graph = WorldRegistry.road_graph as RoadGraph
	_check(_graph != null and _graph.edges.size() > 50, "the road graph is built")
	_box.size = Vector3(1.6, 1.05, 1.8)
	for eid: Variant in _graph.edges:
		var e := _graph.edges[eid] as RoadGraph.RoadEdge
		for lane in e.fwd_lanes:
			_sweep(lane, String(e.source_road_id))
		for lane in e.rev_lanes:
			_sweep(lane, String(e.source_road_id))
	for nid: Variant in _graph.nodes:
		_sweep_turns(_graph.nodes[nid] as RoadGraph.RoadNode)
	var paths := 0
	for d in world.get_node("Districts").get_children():
		if d is DistrictChunk3D and (d as DistrictChunk3D).district_id != "downtown" and not (d as DistrictChunk3D).free_footpaths:
			for fp: PackedVector3Array in (d as DistrictChunk3D).footpaths:
				paths += 1
				_path_end(fp[0], fp[1])
				_path_end(fp[1], fp[0])
	print("[SURFACE] %d footpaths checked at both ends" % paths)
	_under_edges(world)
	var known := {"HOLE": HOLE_KNOWN, "POKE": POKE_KNOWN, "STEP": STEP_KNOWN, "BUMP": BUMP_KNOWN, "ACROSS": ACROSS_KNOWN, "OBSTACLE": OBSTACLE_KNOWN, "GRADE": GRADE_KNOWN, "OFFROAD": OFFROAD_KNOWN, "PATHEND": PATHEND_KNOWN, "UNDER": UNDER_KNOWN}
	print("[SURFACE] %d lane samples on %d roads and %d junctions" % [_samples, _graph.edges.size(), _graph.nodes.size()])
	for g: String in _found:
		_report(g, _found[g], int(known[g]))
	print("%s road_surface_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)


## Findings near each other count once (the worst of them): a step is one fault, not ten samples.
func _report(group: String, found: Array, known: int) -> void:
	found.sort_custom(func(a: Array, b: Array) -> bool: return absf(float(a[0])) > absf(float(b[0])))
	var spots: Array = []
	for f: Array in found:
		var dup := false
		for s: Array in spots:
			if (s[1] as Vector3).distance_to(f[1] as Vector3) < 6.0:
				dup = true
				break
		if not dup:
			spots.append(f)
	print("[SURFACE] %s: %d spots (%d samples)%s" % [group, spots.size(), found.size(), " (KNOWN limit %d)" % known if known > 0 else ""])
	for i in spots.size() if _list else mini(spots.size(), 6):
		var s: Array = spots[i]
		print("[SURFACE]   %s %+.2f at %s on %s, %s" % [group, float(s[0]), str((s[1] as Vector3).snapped(Vector3.ONE * 0.1)), s[2], place_name(s[1] as Vector3)])
	_check(spots.size() <= known, "%s: %d spots, %d known" % [group, spots.size(), known])


static func place_name(p: Vector3) -> String:
	var best := ""
	var bd := 150.0 * 150.0
	for poi: Dictionary in WorldRegistry.pois:
		var q: Vector3 = poi.get("pos", Vector3.INF)
		var d := Vector2(q.x - p.x, q.z - p.z).length_squared()
		if d < bd:
			bd = d
			best = "near %s" % str(poi.get("name", "?"))
	if best == "":
		var d := PedestrianManager.district_id_at(p)
		best = "in %s" % (d if d != "" else "open country")
	return best


func _sweep(lane: PackedVector3Array, road: String) -> void:
	if lane.size() < 2:
		return
	var pts := _resample(lane, SAMPLE_M)
	var ys := PackedFloat32Array()
	ys.resize(pts.size())
	var box_acc := 0.0
	for i in pts.size():
		var p := pts[i]
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
		var side := dir.cross(Vector3.UP).normalized()
		var s := _surface(p)
		_samples += 1
		ys[i] = NAN
		if s.is_empty():
			_found["HOLE"].append([HOLE_M, p, road])
			continue
		var y := float(s["y"])
		ys[i] = y
		if not bool(s.get("road", false)):
			_found["OFFROAD"].append([y - p.y, p, road])
		if float(s.get("poke", 0.0)) > POKE_M:
			_found["POKE"].append([float(s["poke"]), p, road])
		for k: float in [-SIDE_M, SIDE_M]:
			var q := _surface(p + side * k)
			if not q.is_empty() and absf(float(q["y"]) - y) > ACROSS_M:
				_found["ACROSS"].append([float(q["y"]) - y, p + side * k, road])
		box_acc += SAMPLE_M
		if box_acc >= BOX_EVERY_M:
			box_acc = 0.0
			var hit := _obstacle(Vector3(p.x, y, p.z), dir)
			if hit != "":
				_found["OBSTACLE"].append([1.0, p, "%s (%s)" % [road, hit]])
	# Grade over 1 m, compared with the grade GRADE_SPAN_M further on.
	var n1 := int(round(1.0 / SAMPLE_M))
	var n2 := int(round(GRADE_SPAN_M / SAMPLE_M))
	for i in range(0, pts.size() - n1 - n2):
		var j := i + n2
		if is_nan(ys[i]) or is_nan(ys[i + n1]) or is_nan(ys[j]) or is_nan(ys[j + n1]):
			continue
		var g0 := (ys[i + n1] - ys[i]) / 1.0
		var g1 := (ys[j + n1] - ys[j]) / 1.0
		if absf(g1 - g0) > GRADE_CHANGE:
			_found["GRADE"].append([g1 - g0, pts[i + n1], road])
	for i in range(1, pts.size()):
		if is_nan(ys[i]) or is_nan(ys[i - 1]):
			continue
		var dy := ys[i] - ys[i - 1]
		# The lane's own climb is not a step: compare with the graph's slope here.
		var grade := pts[i].y - pts[i - 1].y
		if absf(dy - grade) > STEP_M:
			_found["STEP"].append([dy - grade, pts[i], road])
		elif i >= 2 and not is_nan(ys[i - 2]):
			var d2 := (ys[i] - 2.0 * ys[i - 1] + ys[i - 2]) - (pts[i].y - 2.0 * pts[i - 1].y + pts[i - 2].y)
			if absf(d2) > BUMP_D2:
				_found["BUMP"].append([d2, pts[i - 1], road])


## Walks out past the footpath end `e` (coming from `from`) and reports the worst fall in 0.5 m.
func _path_end(e: Vector3, from: Vector3) -> void:
	var u := (e - from) * Vector3(1, 0, 1)
	if u.length_squared() < 0.01:
		return
	u = u.normalized()
	var prev := NAN
	var worst := 0.0
	var at := e
	for k in 10:
		var p := e + u * (float(k) * 0.5 - 0.5)
		var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 3.0, PhysicsLayers.WORLD_SOLID))
		if hit.is_empty():
			prev = NAN
			continue
		var y := (hit["position"] as Vector3).y
		if not is_nan(prev) and prev - y > worst and _classify(hit["collider"] as Object) != "road":
			worst = prev - y
			at = p
		prev = y
	if worst > PATHEND_M:
		_found["PATHEND"].append([-worst, at, "footpath"])


## Under each asphalt edge, 0.5 m in: the gap between the ground and the road collider above it.
## Over a car's height, a car on the grass can drive in under the road. Bridges and water are
## left out: boats and rivers pass under them.
func _under_edges(world: Node) -> void:
	var terr := world.find_child("IslandTerrain3D", true, false) as IslandTerrain3D
	if terr == null:
		return
	for r: Node in world.find_children("Road_*", "RoadSpline3D", true, false):
		var rs := r as RoadSpline3D
		if "bridge" in String(rs.name):
			continue
		var pts: PackedVector3Array = rs.baked_surface_pts
		var hw := rs.road_width * 0.5 - 0.5
		for i in range(pts.size() - 1):
			var a := rs.to_global(pts[i])
			var b := rs.to_global(pts[i + 1])
			var f := (b - a) * Vector3(1, 0, 1)
			if f.length_squared() < 0.01:
				continue
			var right := f.normalized().cross(Vector3.UP)
			for t: float in [0.0, 0.5]:
				var c := a.lerp(b, t)
				for side: float in [-1.0, 1.0]:
					var p := c + right * side * hw
					var g := terr.sample_height(p.x, p.z)
					if g < 0.5 or c.y - g < UNDER_GAP_M:
						continue
					var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, g + 0.05, p.z), Vector3(p.x, c.y + 0.5, p.z), PhysicsLayers.WORLD_SOLID))
					if hit.is_empty():
						continue
					var gap := (hit["position"] as Vector3).y - g
					if gap > UNDER_GAP_M:
						_found["UNDER"].append([gap, Vector3(p.x, g, p.z), String(rs.name).trim_prefix("Road_")])


## Turn paths through a junction: each lane arriving at the node to each lane leaving it on
## another road, as traffic drives them.
func _sweep_turns(node: RoadGraph.RoadNode) -> void:
	var arrive: Array = []
	var leave: Array = []
	for eid: String in node.connected_edge_ids:
		var e := _graph.edges.get(StringName(eid), null) as RoadGraph.RoadEdge
		if e == null:
			continue
		var at_end := e.end_node_id == node.node_id
		var ins: Array = e.fwd_lanes if at_end else e.rev_lanes
		var outs: Array = e.rev_lanes if at_end else e.fwd_lanes
		for l: PackedVector3Array in ins:
			if l.size() >= 2:
				arrive.append([eid, l[l.size() - 1], (l[l.size() - 1] - l[l.size() - 2]).normalized()])
		for l: PackedVector3Array in outs:
			if l.size() >= 2:
				leave.append([eid, l[0], (l[1] - l[0]).normalized()])
	for a: Array in arrive:
		for b: Array in leave:
			if a[0] == b[0]:
				continue
			var turn := RoadGraph.build_turn_polyline(a[1], a[2], b[1], b[2], 12)
			_sweep(turn, "junction %s" % String(node.node_id))


## The drivable surface at p: {y, poke}, or {} when there is none within HOLE_M of p's height.
## Obstacles over the road are skipped here (OBSTACLE reports them).
func _surface(p: Vector3) -> Dictionary:
	var exclude: Array[RID] = []
	var road_y := NAN
	var ground_y := NAN
	for _k in 4:
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.5, p + Vector3.DOWN * (HOLE_M + 1.5), PhysicsLayers.WORLD_SOLID, exclude)
		var hit := _space.intersect_ray(q)
		if hit.is_empty():
			break
		var c := _classify(hit["collider"] as Object)
		var y := (hit["position"] as Vector3).y
		if c == "road":
			road_y = y
			break
		if c == "ground":
			if is_nan(ground_y):
				ground_y = y
		exclude.append(hit["rid"] as RID)
	if not is_nan(road_y):
		if absf(road_y - p.y) > HOLE_M:
			return {}
		return {"y": road_y if is_nan(ground_y) else maxf(road_y, ground_y), "poke": 0.0 if is_nan(ground_y) else ground_y - road_y, "road": true}
	if not is_nan(ground_y) and absf(ground_y - p.y) <= HOLE_M:
		return {"y": ground_y, "poke": 0.0, "road": false}
	return {}


## The kind of solid in the lane box above the surface, or "".
func _obstacle(at: Vector3, dir: Vector3) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.collision_mask = PhysicsLayers.WORLD_SOLID
	q.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), at + Vector3.UP * (0.35 + _box.size.y * 0.5))
	for hit: Dictionary in _space.intersect_shape(q, 8):
		var c := _classify(hit["collider"] as Object)
		if c == "other":
			var nm := _name_of(hit["collider"] as Node)
			if nm.contains("_SpurEndBarriers"):
				continue # the barrier across a coast road's dead end closes the road on purpose
			return nm
	return ""


func _name_of(n: Node) -> String:
	var a := n
	var parts: Array[String] = []
	while a != null and parts.size() < 3:
		parts.push_front(String(a.name))
		a = a.get_parent()
	return "/".join(parts)


## "road" (roads, junction pads, driveways, bridges), "ground" (terrain), "water" or "other".
func _classify(o: Object) -> String:
	if o == null:
		return "other"
	var id := o.get_instance_id()
	if _class_cache.has(id):
		return _class_cache[id]
	var out := "other"
	var body := o as CollisionObject3D
	if body != null and body.has_meta(&"surface_type") and int(body.get_meta(&"surface_type")) == SurfaceRegistry.SurfaceType.ASPHALT:
		out = "road"
	elif body != null and (body.collision_layer & PhysicsLayers.WATER) != 0 and (body.collision_layer & PhysicsLayers.STATIC) == 0:
		out = "water"
	elif body != null and (body.collision_layer & PhysicsLayers.TERRAIN) != 0 and (body.collision_layer & PhysicsLayers.STATIC) == 0:
		out = "ground"
	else:
		var a := o as Node
		while a != null and a != self:
			if a is RoadSpline3D or a is RoadJunctionBuilder:
				out = "road"
				break
			var nm := String(a.name)
			if nm.begins_with("Road") or nm.begins_with("_RoadsideDriveways") or nm.begins_with("_JunctionPads"):
				out = "road"
				break
			if nm.begins_with("IslandTerrain"):
				out = "ground"
				break
			a = a.get_parent()
	_class_cache[id] = out
	return out


static func _resample(pts: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.append(pts[0])
	var carry := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		var t := step - carry
		while t <= seg:
			out.append(a.lerp(b, t / seg))
			t += step
		carry = seg - (t - step)
	return out
