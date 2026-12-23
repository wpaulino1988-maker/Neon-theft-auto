extends Node
## Headless audit: sidewalks and road edges meet the ground the player really walks on. Every
## height comes from a physics ray (GroundProbe), never the terrain height function.
##
##  1 ARMS    each Downtown sidewalk stands 0.00-0.25 m above the asphalt beside it.
##  2 LEVEL   each painted footpath lies on solid ground (within 8 cm), so nobody wades in it.
##  3 WALKS   no wall over 0.25 m and no ditch over 0.25 m deep across or along any footpath,
##            from the asphalt over the walk to the ground behind it.
##    PAVING  the paving round the buildings is a floor (within 10 cm), and the dug-up street
##            Downtown stands on it.
##  4 ROADS   the same scan along both edges of every road on the island.
##
## A "wall" is a rise of more than 0.25 m within 0.1 m, which no slope the player or a car can
## climb reaches. Walls that must stay (guard rails, kerbs of a building) are filtered by collider.
## Known leftovers print as KNOWN and are capped by the *_KNOWN counts, so any new one fails:
## guard rails stay open on purpose at junctions and driveways, and quay decks end at the water.
## Lower a count when a spot is fixed; never raise one to get a pass.
## Run with "-- --list" to print every finding instead of the first few per group.

const MAX_STEP := 0.25
const LAT_STEP := 0.1
const EDGE_STEP := 0.15      # over a quarter of a metre: steeper than 3 in 5 is a step to a wheel
const GAP_REACH := 1.5       # a dip wider than this from rim to rim is a slope, not a gap
const LEVEL_TOL := 0.08      # 0.15 where a path's end runs under a junction's asphalt

const QUAY_KNOWN := 7         # Harbor quay ends (harbor_quay_builder.gd)
const OPENINGS_KNOWN := 21    # within OPENING_NODE_M of a junction or OPENING_DRIVE_M of a driveway
const EDGES_KNOWN := 49       # small cutting ditches and pairs of road shoulders, all under 1 m (2 where the Lookout gas forecourt cut meets the coast highway bank, 0.4-0.5 m)
const EDGE_WORST := 1.0
const OPENING_NODE_M := 25.0
const OPENING_DRIVE_M := 12.0

var _checks := 0
var _failures := 0
var _space: PhysicsDirectSpaceState3D
var _hit_name := ""
var _list := OS.get_cmdline_user_args().has("--list")
var _districts: Array[DistrictChunk3D] = []


func _ready() -> void:
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	for i in 12:
		await get_tree().physics_frame
	_space = world.get_world_3d().direct_space_state
	for d in world.get_node("Districts").get_children():
		if d is DistrictChunk3D:
			_districts.append(d as DistrictChunk3D)
	_check(_districts.size() == 10, "expected 10 districts, found %d" % _districts.size())
	for dc in _districts:
		if dc.district_id == "downtown":
			_check_arms(dc)
			if not dc._low_quality: # Low has no road works
				_check_worksite(dc)
		if not dc.paved.is_empty():
			_check_paving(dc)
			_check_edges(dc)
		if not dc.footpaths.is_empty():
			_check_level(dc)
			_check_walks(dc)
	_check_roads(world)
	print("%s %s: %s" % ["PASS" if _failures == 0 else "FAIL", scene_file_path.get_file().get_basename(),
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: sidewalk_level_audit: " + msg)


## One check per group: every finding is a [value, position, note] row.
func _report(group: String, found: Array[Array], samples: int, known := 0, worst := INF) -> void:
	found.sort_custom(func(a: Array, b: Array) -> bool: return absf(float(a[0])) > absf(float(b[0])))
	print("[LEVEL] %s: %d of %d samples%s" % [group, found.size(), samples, " (KNOWN limit %d)" % known if known > 0 else ""])
	for i in found.size() if _list else mini(found.size(), 4):
		print("[LEVEL]   %+.2f m at %s %s" % [found[i][0], str((found[i][1] as Vector3).snapped(Vector3.ONE * 0.1)), found[i][2]])
	_check(samples > 0, group + ": nothing was sampled")
	_check(found.size() <= known, "%s: %d of %d samples are bad, %d known" % [group, found.size(), samples, known])
	_check(found.is_empty() or absf(float(found[0][0])) <= worst, "%s: a step over %.2f m" % [group, worst])


# The paving round the buildings is a floor: the ground under it is cut away beside a road, and nobody wades there.
func _check_paving(dc: DistrictChunk3D) -> void:
	var zero := Vector2(dc.global_position.x, dc.global_position.z)
	var bad: Array[Array] = []
	var n := 0
	for r: Rect2 in dc.paved:
		for i: int in 5:
			var at := r.position + r.size * (Vector2(0.5, 0.5) if i == 4 else Vector2(0.06 + 0.88 * (i % 2), 0.06 + 0.88 * (i / 2)))
			var top := DistrictPaving.top_over(dc, at) + dc.global_position.y
			var from := Vector3(at.x + zero.x, top + 0.3, at.y + zero.y)
			var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0))
			n += 1
			var sunk: float = top - (hit["position"] as Vector3).y if not hit.is_empty() else 3.0
			if sunk > 0.10:
				bad.append([-sunk, from, "ground under the paving"])
	_report("PAVING " + dc.district_id, bad, n)


# Where the paving stops, the ground goes on without a step: a car that rolls off or onto it meets a slope.
func _check_edges(dc: DistrictChunk3D) -> void:
	var zero := Vector2(dc.global_position.x, dc.global_position.z)
	var bad: Array[Array] = []
	var n := 0
	for r: Rect2 in dc.paved:
		var c := r.get_center()
		for side: Array in [[Vector2(r.position.x, c.y), Vector2.LEFT], [Vector2(r.end.x, c.y), Vector2.RIGHT], [Vector2(c.x, r.position.y), Vector2.UP], [Vector2(c.x, r.end.y), Vector2.DOWN]]:
			var edge: Vector2 = side[0]
			var out: Vector2 = side[1]
			var along := out.orthogonal() * (r.size.x if out.x == 0.0 else r.size.y) * 0.3
			for at: Vector2 in [edge, edge + along, edge - along]:
				if dc.paved.any(func(q: Rect2) -> bool: return q.grow(0.02).has_point(at + out * 0.35)):
					continue
				var y := NAN
				var worst := 0.0
				var top := DistrictPaving.top_over(dc, at - out * 0.15) + dc.global_position.y
				for i: int in 9: # from just inside to 2 m out
					var p := at + out * (0.25 * i - 0.15) + zero
					var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, top + 8.0, p.y), Vector3(p.x, top - 3.0, p.y), PhysicsLayers.WORLD_SOLID))
					var now := (hit["position"] as Vector3).y if not hit.is_empty() else NAN
					if is_nan(now) or (now > top + 0.6 and (is_nan(y) or now - y > 0.4)):
						break # a wall, a tree or an awning stands here
					if not is_nan(y) and absf(now - y) > absf(worst):
						worst = now - y
					y = now
				n += 1
				if absf(worst) > EDGE_STEP:
					bad.append([worst, Vector3(at.x + zero.x, y, at.y + zero.y), "at the paving's edge, road %.1f m away" % DistrictPaving.to_road(dc._road_segments, at + zero)])
	_report("EDGES of the paving, " + dc.district_id, bad, n)


# The dug trench beside the south arm: its earth heaps and steel plates stand on the paving, not in it.
func _check_worksite(dc: DistrictChunk3D) -> void:
	var bad: Array[Array] = []
	var seen := 0
	for n: Node in get_tree().get_nodes_in_group(&"phase1_dressing"):
		var mi := n as MeshInstance3D
		if mi == null or not dc.is_ancestor_of(mi):
			continue
		var at := dc.to_local(mi.global_position)
		if absf(at.x - 12.0) > 2.0 or absf(at.z + 33.0) > 4.0:
			continue
		seen += 1
		var foot := at.y if mi.mesh is ArrayMesh else at.y - 0.025
		var off := foot - DistrictPaving.top_over(dc, Vector2(at.x, at.z))
		if absf(off) > 0.05:
			bad.append([off, mi.global_position, "heap" if mi.mesh is ArrayMesh else "plate"])
	_report("WORKSITE on the paving", bad, seen)
	_check(seen >= 5, "three heaps and two plates at the trench, found %d" % seen)


# --- 1 ARMS ---------------------------------------------------------------------------

func _check_arms(dc: DistrictChunk3D) -> void:
	var found: Array[Array] = []
	var n := 0
	for arm: Array in [["west", Vector3.LEFT], ["east", Vector3.RIGHT], ["north", Vector3.FORWARD], ["south", Vector3.BACK]]:
		var u: Vector3 = arm[1]
		for side: float in [-1.0, 1.0]:
			var out := u.cross(Vector3.UP) * side
			for t in range(12, 156):
				var walk := _probe(dc.to_global(u * t + out * 9.3))
				if not _hit_name.begins_with("walk:"):
					continue
				n += 1
				var road := _probe(dc.to_global(u * t + out * 6.8))
				var d := walk - road
				if d < -0.005 or d > MAX_STEP:
					found.append([d, dc.to_global(u * t + out * 9.3) * Vector3(1, 0, 1) + Vector3.UP * walk, "%s arm: walk %.2f, road %.2f" % [arm[0], walk, road]])
	_report("ARMS downtown", found, n)


# --- 2 LEVEL --------------------------------------------------------------------------

func _check_level(dc: DistrictChunk3D) -> void:
	var found: Array[Array] = []
	var n := 0
	for path: PackedVector3Array in dc.footpaths:
		var length := path[0].distance_to(path[1])
		for i in range(int(length) + 1):
			var p := path[0].lerp(path[1], i / maxf(length, 0.01))
			var y := _probe(p, 1.0)
			n += 1
			if is_nan(y) or absf(p.y - y) > (LEVEL_TOL if not _hit_name.begins_with("road:") else 0.15):
				found.append([p.y - y, p, "path %.2f, ground %.2f (%s)" % [p.y, y, _hit_name]])
	_report("LEVEL " + dc.district_id, found, n)


# --- 3 WALKS and 4 ROADS --------------------------------------------------------------

func _check_walks(dc: DistrictChunk3D) -> void:
	var found: Array[Array] = []
	var n := 0
	for path: PackedVector3Array in dc.footpaths:
		var u := (path[1] - path[0]) * Vector3(1, 0, 1)
		var length := u.length()
		u /= length
		var out := u.cross(Vector3.UP)
		var s := 0.0
		while s <= length:
			n += 1
			_scan(path[0].lerp(path[1], s / length), out, 5.0, "across", found)
			s += 2.0
		# Along the walk, past both ends to the far side of a crossing.
		for e: Array in [[path[0], -u], [path[1], u]]:
			n += 1
			_scan((e[0] as Vector3) + (e[1] as Vector3) * 5.0, e[1] as Vector3, 6.0, "along the walk's end", found)
	_report("WALKS " + dc.district_id, found, n, QUAY_KNOWN if dc.district_id == "harbor_industrial" else 0)


func _near(p: Vector3, spots: Array[Vector3], reach: float) -> bool:
	for q in spots:
		if Vector2(q.x - p.x, q.z - p.z).length() <= reach:
			return true
	return false


func _check_roads(world: Node3D) -> void:
	var found: Array[Array] = []
	var poke: Array[Array] = []
	var n := 0
	for ch in world.get_node("_ArterialRoads").get_children():
		var rs := ch as RoadSpline3D
		if rs == null:
			continue
		var pts := rs.baked_surface_pts
		for i in range(pts.size() - 1):
			var u := ((pts[i + 1] - pts[i]) * Vector3(1, 0, 1)).normalized()
			var out := u.cross(Vector3.UP)
			for f: float in [0.1, 0.6]:  # off the joints, where a ray can slip between two triangles
				var c := pts[i].lerp(pts[i + 1], f)
				for lat: float in [-0.95, -0.5, 0.0, 0.5, 0.95]:
					var on := c + out * lat * rs.road_width * 0.5
					var y := _probe(on, 2.0)
					if (_hit_name == "terrain" and y > on.y - 0.05) or (_hit_name.begins_with("walk:") and absf(lat) < 0.9 and y > on.y + 0.05):
						poke.append([y - on.y, Vector3(on.x, y, on.z), rs.road_id + " " + _hit_name])
				for side: float in [-1.0, 1.0]:
					n += 1
					_scan(c + out * side * (rs.road_width * 0.5 + 2.0), out * side, 3.0, rs.road_id, found)
	var nodes: Array[Vector3] = []
	for nd: RoadGraph.RoadNode in (WorldRegistry.road_graph as RoadGraph).nodes.values():
		nodes.append(nd.position)
	var drives: Array[Vector3] = []
	for d in world.get_node("_RoadsideDriveways").get_children():
		drives.append((d as Node3D).global_position)
	var openings: Array[Array] = []
	var edges: Array[Array] = []
	for f in found:
		var at: Vector3 = f[1]
		(openings if _near(at, nodes, OPENING_NODE_M) or _near(at, drives, OPENING_DRIVE_M) else edges).append(f)
	_report("ROADS at junction and driveway openings", openings, n, OPENINGS_KNOWN)
	_report("ROADS along the edges", edges, n, EDGES_KNOWN, EDGE_WORST)
	_report("GRASS or WALK through the asphalt", poke, n)


## Rays every 10 cm from -reach to +reach along `dir` through `c`; appends the worst wall and
## the worst ditch of the line.
func _scan(c: Vector3, dir: Vector3, reach: float, note: String, found: Array[Array]) -> void:
	var n := int(reach * 2.0 / LAT_STEP) + 1
	var ys := PackedFloat32Array()
	var solid := PackedByteArray()
	var names := PackedStringArray()
	for i in n:
		var y := _probe(c + dir * (i * LAT_STEP - reach), 1.6)
		ys.append(y)
		solid.append(0 if is_nan(y) or _hit_name.begins_with("prop:") else 1)
		names.append(_hit_name)
		if _hit_name.containsn("rail"):
			return  # a guard rail closes this edge: the drop behind it is the reason it is there
	var worst := 0.0
	var at := 0
	for i in range(1, n):
		if solid[i] == 1 and solid[i - 1] == 1 and absf(ys[i] - ys[i - 1]) > maxf(MAX_STEP, absf(worst)):
			worst = ys[i] - ys[i - 1]
			at = i
	if worst != 0.0:
		var w := c + dir * (at * LAT_STEP - reach)
		found.append([absf(worst), Vector3(w.x, ys[at], w.z), "wall, %s: %s -> %s" % [note, names[at - 1], names[at]]])
	worst = 0.0
	# A ditch counts when both rims lie within GAP_REACH of each other.
	var k := int(GAP_REACH / LAT_STEP)
	for i in range(1, n - 1):
		if solid[i] == 0:
			continue
		var r_max := PackedFloat32Array()  # r_max[m] = highest ground in the m+1 samples after i
		var hi := -INF
		for j in range(i + 1, mini(n, i + k)):
			hi = maxf(hi, ys[j] if solid[j] == 1 else -INF)
			r_max.append(hi)
		hi = -INF
		for m in range(1, k):
			if i - m < 0:
				break
			hi = maxf(hi, ys[i - m] if solid[i - m] == 1 else -INF)
			var depth := minf(hi, r_max[mini(k - m, r_max.size()) - 1]) - ys[i]
			if depth > maxf(MAX_STEP, worst):
				worst = depth
				at = i
	if worst > 0.0:
		var w := c + dir * (at * LAT_STEP - reach)
		found.append([worst, Vector3(w.x, ys[at], w.z), "ditch, %s: %s" % [note, names[at]]])


## Real ground under `p` (searching from `up` above it) and, in _hit_name, what it is.
func _probe(p: Vector3, up := 3.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * up, p + Vector3.DOWN * 12.0, PhysicsLayers.WORLD_SOLID)
	var hit := _space.intersect_ray(q)
	if hit.is_empty():
		_hit_name = "nothing"
		return NAN
	var body := hit["collider"] as CollisionObject3D
	_hit_name = _name_of(body)
	return (hit["position"] as Vector3).y


func _name_of(body: CollisionObject3D) -> String:
	if body.has_meta(&"sidewalk"):
		return "walk:" + str(body.name)
	if body.collision_layer & PhysicsLayers.TERRAIN:
		return "terrain"
	var nm := str(body.name)
	var parent := str(body.get_parent().name) if body.get_parent() != null else ""
	if nm == "RoadCollider" or nm.begins_with("RoadJunction"):
		return "road:" + parent
	if parent == "_RoadsideDriveways":
		return "driveway"
	return "prop:" + parent + "/" + nm
