extends Node3D
## Where the parked cars stand (ParkedCarSpots, Task 2.4 of the look plan), in the real city: out of
## the way of traffic, on paved, level ground, touching nothing, clear of doors, shop counters and
## crossings. Failures print "Assertion failed: ...".

const WHEELS: Array[Vector2] = [Vector2(-0.78, -1.35), Vector2(0.78, -1.35), Vector2(-0.78, 1.35), Vector2(0.78, 1.35)]
const HALF := Vector2(0.98, 2.35)       # half a car, across and along
const LANE_M := 1.45                    # its side to the middle of a lane: 2.45 m from its own middle
const LEVEL_M := 0.12
const WALK_M := 0.4                     # its side to the line walkers follow
const KERB_M := 2.8                     # on a road only along the kerb: this much of its edge
const DOOR_M := 1.5
const CROSSING_M := 6.0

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
	for i in 20:
		await get_tree().physics_frame
	var rules := SpotRules.new(self)
	var spots := ParkedCarSpots.all(main.world)
	var areas := {}
	var bad := PackedStringArray()
	var own: Array[RID] = []
	for v: Node3D in WorldRegistry.active_vehicles:
		if v is CollisionObject3D:
			own.append((v as CollisionObject3D).get_rid())
	for i in spots.size():
		var s: Dictionary = spots[i]
		areas[s["area"]] = int(areas.get(s["area"], 0)) + 1
		var fault := rules.fault(s["pos"], float(s["yaw"]))
		if fault == "" and ParkedCarSpots.KERBS.has(s["area"]) and not rules.with_the_traffic(s["pos"], float(s["yaw"])):
			fault = "nose against the traffic"
		if fault != "":
			bad.append("%s %d %s: %s" % [s["area"], i, str((s["pos"] as Vector3).snappedf(0.1)), fault])
		for j in i:
			if (spots[j]["pos"] as Vector3).distance_to(s["pos"]) < 2.6:
				bad.append("%d and %d stand in each other" % [j, i])
	print("parked car spots: ", areas)
	_check(spots.size() >= 35 and spots.size() <= 45, "35 to 45 parked cars, got %d" % spots.size())
	_check(int(areas.get(&"downtown", 0)) == 17, "17 of Downtown's 20 bays are taken, got %d" % int(areas.get(&"downtown", 0)))
	_check(areas.size() >= 5, "they stand in five places along the route, got %d" % areas.size())
	for b in bad:
		print("  bad spot: ", b)
	_check(bad.is_empty(), "%d bad spots" % bad.size())
	var kinds := {}
	for s in spots:
		kinds[s["model"]] = int(kinds.get(s["model"], 0)) + 1
	print("models: ", kinds)
	_check(kinds.size() >= 6, "six kinds of car or more, got %d" % kinds.size())
	_check(kinds.values().max() <= spots.size() / 4, "no kind is more than a quarter of them")
	await _check_they_stay(spots)
	var low := ParkedCarSpots.for_quality(spots, true)
	var low_areas := {}
	for s in low:
		low_areas[s["area"]] = true
	_check(low.size() == ParkedCarSpots.LOW_COUNT and low_areas.size() == areas.size() and ParkedCarSpots.for_quality(spots, false).size() == spots.size(), "Low parks %d of them, some in every place" % ParkedCarSpots.LOW_COUNT)
	print("PASS parked_spots_audit: %d checks" % _checks if _failures == 0 else "FAIL parked_spots_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## With the game running for ten seconds, fifteen at most, every one of them is still where it was put, fast asleep.
func _check_they_stay(spots: Array[Dictionary]) -> void:
	GameSession.started = true
	GameSession.paused = false
	SettingsManager.traffic_density = 0.0
	var cars: Array[CarVehicle] = []
	for v: Node3D in WorldRegistry.active_vehicles:
		if v is CarVehicle:
			cars.append(v as CarVehicle)
	for i in 600:
		await get_tree().physics_frame
	for i in 300: # on a busy machine the last one may settle a moment later; one that creeps never does
		if cars.all(func(c: CarVehicle) -> bool: return c.sleeping and c._resting):
			break
		await get_tree().physics_frame
	var found := 0
	var awake := 0
	var off := PackedStringArray()
	for s in spots:
		var at: Vector3 = s["pos"]
		for c in cars:
			var d := Vector2(c.global_position.x - at.x, c.global_position.z - at.z).length()
			if d < 2.5 and c.model_id == s["model"]:
				found += 1
				if not (c.sleeping and c._resting):
					awake += 1
					print("  still moving: %s, %.2f m/s, springs %s" % [c.model_id, c.linear_velocity.length(), str(c.wheel_array.map(func(w: Wheel) -> float: return snappedf(w.spring_current_length, 0.001)))])
				if d > 0.3:
					off.append("%s %.2f m" % [s["area"], d])
				break
	_check(found == spots.size(), "all %d stand in the city, found %d" % [spots.size(), found])
	_check(awake == 0, "all are at rest after fifteen seconds at most, %d still moving" % awake)
	_check(off.is_empty(), "none crept off: %s" % ", ".join(off))


## The rules for one spot, with the city's lanes, crossings and doors looked up once.
class SpotRules:
	var space: PhysicsDirectSpaceState3D
	var lanes: Array[PackedVector3Array] = []
	var ways: Array[PackedVector3Array] = [] # the same lanes, each in the order it is driven
	var walks: Array[PackedVector3Array] = []
	var middles: Array[Array] = []          # a road's middle line and half its width
	var crossings: Array[Vector3] = []
	var doors: Array[Vector3] = []
	var vehicles: Array[RID] = []

	func _init(at: Node3D) -> void:
		space = at.get_world_3d().direct_space_state
		var g := WorldRegistry.road_graph as RoadGraph
		for e: RoadGraph.RoadEdge in g.edges.values():
			for side: Array[PackedVector3Array] in [e.fwd_lanes, e.rev_lanes]:
				if not side.is_empty():
					lanes.append(side[0]) # the lane traffic drives in (TrafficDirector.get_edge_lane)
			for dir: int in [1, -1]:
				ways.append(TrafficDirector.get_edge_lane(e, dir))
			middles.append([e.centerline, e.total_width * 0.5])
			for walk: PackedVector3Array in [e.left_sidewalk, e.right_sidewalk]:
				if WorldRegistry.is_urban_walk_area(walk[walk.size() / 2]) if walk.size() > 1 else false:
					walks.append(walk)
		for n: RoadGraph.RoadNode in g.nodes.values():
			for cw: Dictionary in n.crosswalk_segments:
				crossings.append(((cw["a"] as Vector3) + (cw["b"] as Vector3)) * 0.5)
				crossings.append(cw["a"])
				crossings.append(cw["b"])
		for n: Node in at.get_tree().root.find_children("*", "Interactable3D", true, false):
			doors.append((n as Node3D).global_position)

	func fault(pos: Vector3, yaw: float) -> String:
		var tf := Transform3D(Basis(Vector3.UP, yaw), pos)
		var inv := tf.affine_inverse()
		var lane := _nearest(inv, pos, lanes)
		if lane < LANE_M:
			return "%.2f m from a lane" % lane
		if _nearest(inv, pos, walks) < WALK_M:
			return "on the pavement people walk on"
		for m in middles:
			var one: Array[PackedVector3Array] = [m[0]]
			if _nearest(inv, pos, one) < float(m[1]) - KERB_M:
				return "in the middle of the road"
		for c in crossings:
			if _outside(inv * c) < CROSSING_M and absf(c.y - pos.y) < 4.0:
				return "%.1f m from a crossing" % _outside(inv * c)
		for d in doors:
			if absf(d.y - pos.y) < 3.0 and _outside(inv * d) < DOOR_M:
				return "%.1f m from a door or counter" % _outside(inv * d)
		var ys: Array[float] = []
		for w in WHEELS:
			var p := tf * Vector3(w.x, 1.2, w.y)
			var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 3.0, PhysicsLayers.WORLD_SOLID)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				return "no ground under a wheel"
			if (hit["collider"] as CollisionObject3D).collision_layer & PhysicsLayers.TERRAIN:
				return "a wheel on the grass"
			ys.append((hit["position"] as Vector3).y)
		if ys.max() - ys.min() > LEVEL_M:
			return "ground %.2f m uneven" % (ys.max() - ys.min())
		if absf(pos.y - ys.max()) > 0.35:
			return "%.2f m over the ground" % (pos.y - ys.max())
		var box := BoxShape3D.new()
		box.size = Vector3(HALF.x * 2.0, 1.1, HALF.y * 2.0)
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = box
		sq.transform = Transform3D(tf.basis, Vector3(pos.x, ys.max() + 0.3 + 0.55, pos.z))
		sq.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.PROP
		var hits := space.intersect_shape(sq, 2)
		if not hits.is_empty():
			return "stands in %s" % str((hits[0]["collider"] as Node).get_path()).get_slice("/Districts/", 1).right(60)
		return ""

	## At a kerb a car faces the way the nearest lane goes.
	func with_the_traffic(pos: Vector3, yaw: float) -> bool:
		var best := INF
		var way := Vector2.ZERO
		for line in ways:
			for i in line.size() - 1:
				var d := _flat(line[i], line[i + 1], pos)
				if absf(line[i].y - pos.y) < 4.0 and d < best:
					best = d
					way = Vector2(line[i + 1].x - line[i].x, line[i + 1].z - line[i].z).normalized()
		return way.dot(Vector2(sin(yaw), cos(yaw))) > 0.9

	## Metres from a point to the car's outline, 0 inside it.
	func _outside(local: Vector3) -> float:
		return Vector2(maxf(absf(local.x) - HALF.x, 0.0), maxf(absf(local.z) - HALF.y, 0.0)).length()

	func _nearest(inv: Transform3D, pos: Vector3, lines: Array[PackedVector3Array]) -> float:
		var best := INF
		for line in lines:
			for i in line.size() - 1:
				if absf(line[i].y - pos.y) > 4.0 or _flat(line[i], line[i + 1], pos) > 12.0:
					continue
				best = minf(best, _to_car(inv, line[i], line[i + 1]))
		return best

	func _flat(a: Vector3, b: Vector3, p: Vector3) -> float:
		return Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(p.x, p.z))

	func _to_car(inv: Transform3D, a: Vector3, b: Vector3) -> float:
		var best := INF
		var n := maxi(1, ceili(a.distance_to(b) / 0.5))
		for i in n + 1:
			best = minf(best, _outside(inv * a.lerp(b, float(i) / n)))
		return best
