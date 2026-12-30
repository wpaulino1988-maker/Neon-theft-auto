class_name PedUpkeep
extends RefCounted
## Getting out of the way and getting unstuck (NPC plan Task 6): personal space between
## walkers, stepping aside for the player, sheltering in storms, umbrellas in rain, crossings
## blocked by a parked car, walls, a knockdown onto the road, and fleeing towards water.
## Numbers are look-and-feel: Will's call.

const PERSONAL_SPACE_M := 0.8      # room kept between two walkers' shoulders
const BODY_M := 0.68                # two capsules touch at this centre distance
const SEPARATION_PUSH := 1.4
const PASS_LOOK_M := 3.0            # walkers closing inside this step to their right
const PASS_SIDE_PUSH := 1.1
const STEP_ASIDE_RANGE_M := 3.0
const STEP_ASIDE_MPS := 1.9
const STEP_ASIDE_S := 0.7
const STUCK_CHECK_S := 5.0
const STUCK_MOVE_M := 0.3
const KERB_SEARCH_M := 12.0
const KERB_FAR_SEARCH_M := 30.0
const DRY_CLAMP_Y := 0.70
const STORM_SHELTER := 0.6
const SHELTER_SEARCH_M := 30.0
const SHELTER_DWELL_S := 45.0
const UMBRELLA_SHARE := 0.5 # Will's pick 5: half the walkers in rain
const CROSSWALK_CAR_M := 1.6 # a car this close to a crosswalk line blocks it


## Neighbour push for every walker from one pass over the crowd (the senses scan).
static func update_separation(peds: Array[PedestrianAgent]) -> void:
	# Keep encounter order, but read each active walker's transform only once.
	var active: Array[PedestrianAgent] = []
	var positions := PackedVector3Array()
	for p in peds:
		if not is_instance_valid(p):
			continue
		p.separation_push = Vector3.ZERO
		if p._ai_lod == 0:
			active.append(p)
			positions.append(p.global_position)
	var space := BODY_M + PERSONAL_SPACE_M
	var r2 := PASS_LOOK_M * PASS_LOOK_M
	var n := active.size()
	for i in n:
		var a := active[i]
		var pos := positions[i]
		for j in range(i + 1, n):
			var d := pos - positions[j]
			d.y = 0.0
			var d2 := d.length_squared()
			if d2 >= r2 or d2 < 0.0001:
				continue
			var b := active[j]
			if (a._walk_trip != null or b._walk_trip != null) and absf(pos.y - positions[j].y) >= 1.8:
				continue
			if d2 < space * space:
				var dist := sqrt(d2)
				var push := d / dist * (space - dist) / space * SEPARATION_PUSH
				a.separation_push += push
				b.separation_push -= push
			# Closing on each other: both keep right, as people do.
			var rel := a.velocity - b.velocity
			rel.y = 0.0
			if rel.dot(d) < -0.3:
				a.separation_push += _right_of(a) * PASS_SIDE_PUSH
				b.separation_push += _right_of(b) * PASS_SIDE_PUSH


static func _right_of(p: Node3D) -> Vector3:
	return Vector3(-cos(p.rotation.y), 0.0, sin(p.rotation.y))


## The player walking straight at a walker: the walker steps to its right (left if that
## side is not pavement).
static func maybe_step_aside(p: PedestrianAgent, ppos: Vector3, pvel: Vector3) -> void:
	if p._dodge_timer > 0.0 or pvel.length() < 0.8:
		return
	var to := p.global_position - ppos
	if absf(to.y) >= 1.8 and DowntownTrip.in_site(p.global_position):
		return
	to.y = 0.0
	var d := to.length()
	if d > STEP_ASIDE_RANGE_M or d < 0.2 or (to / d).dot(pvel.normalized()) < 0.85:
		return
	var right := _right_of(p)
	if not p.soft_dodge(right, STEP_ASIDE_S, STEP_ASIDE_MPS):
		p.soft_dodge(-right, STEP_ASIDE_S, STEP_ASIDE_MPS)


## Called once a second by the walker: true when it has tried to move for STUCK_CHECK_S and
## covered under STUCK_MOVE_M.
static func check_stuck(p: PedestrianAgent, dt: float, trying: bool) -> bool:
	if not trying:
		p._stuck_t = 0.0
		p._stuck_from = p.global_position
		return false
	if p._stuck_t == 0.0:
		p._stuck_from = p.global_position
	p._stuck_t += dt
	if p._stuck_t < STUCK_CHECK_S:
		return false
	var moved := Vector2(p.global_position.x - p._stuck_from.x, p.global_position.z - p._stuck_from.z).length()
	p._stuck_t = 0.0
	p._stuck_from = p.global_position
	return moved < STUCK_MOVE_M


## Nearest paved spot off the road within KERB_SEARCH_M (INF when none).
static func nearest_kerb(from: Vector3) -> Vector3:
	var sw := WorldRegistry.nearest_sidewalk(from, KERB_SEARCH_M)
	if not sw.is_empty():
		var p := WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.4)
		if p.is_finite() and not WorldRegistry.is_point_on_road(p, 0.2):
			return p
	for r: float in [2.0, 4.0, 6.0, 9.0, 12.0]:
		for k in 8:
			var q := from + Vector3(cos(TAU * k / 8.0), 0.0, sin(TAU * k / 8.0)) * r
			var f := WorldRegistry.walk_floor(q + Vector3.UP * 0.4)
			if f.is_finite() and not WorldRegistry.is_point_on_road(f, 0.2):
				return f
	# In the middle of a big junction the pavement can be further: its corner sidewalk.
	sw = WorldRegistry.nearest_sidewalk(from, KERB_FAR_SEARCH_M)
	if not sw.is_empty():
		var p := WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.4)
		if p.is_finite() and not WorldRegistry.is_point_on_road(p, 0.2):
			return p
	return Vector3.INF


## Nearest pavement this walker can go straight to: no wall in between and no road (INF when none).
static func nearest_open_pavement(p: PedestrianAgent) -> Vector3:
	var from := p.global_position
	if WorldRegistry.nearest_sidewalk(from, KERB_FAR_SEARCH_M).is_empty():
		return Vector3.INF
	for r: float in [2.0, 4.0, 6.0, 9.0, 12.0, 16.0, 20.0]:
		for k in 12:
			var q := from + Vector3(cos(TAU * k / 12.0), 0.0, sin(TAU * k / 12.0)) * r
			var f := WorldRegistry.walk_floor(q + Vector3.UP * 0.4)
			if f.is_finite() and not WorldRegistry.is_segment_crossing_road(from, f, 0.2, maxi(4, ceili(r / 1.5))) \
					and PedestrianAgent.has_patrol_clearance(p.get_world_3d(), from, f, 0.30):
				return f
	return Vector3.INF


## A flee direction that does not lead into water or off a quay: dir itself, or turned up
## to 135 degrees towards dry ground.
static func dry_flee_dir(p: PedestrianAgent, dir: Vector3) -> Vector3:
	if dir.length_squared() < 0.01:
		return dir
	var base := dir.normalized()
	for ang: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.57, -1.57, 2.3, -2.3]:
		var d := base.rotated(Vector3.UP, ang)
		if _dry(p, p.global_position + d * 1.5):
			return d
	return Vector3.ZERO # nowhere dry ahead: stand still rather than walk into the sea


## Solid ground under q, above the dry-land clamp and the water (a physics ray, so quay
## decks and bridges count and the sea under a quay's edge does not).
static func _dry(p: PedestrianAgent, q: Vector3) -> bool:
	var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		q + Vector3.UP * 1.0, q - Vector3.UP * 3.0, PhysicsLayers.WORLD_SOLID))
	if hit.is_empty():
		return false
	var top := (hit["position"] as Vector3).y
	# On the low beach by the water nothing near is above the line: there, any way that doesn't go
	# down will do, and whoever is wading goes where it gets shallower.
	var own := p.global_position.y
	if own < 0.1:
		return top > own + 0.02
	return top >= minf(DRY_CLAMP_Y, own - 0.03) and top > WorldRegistry.get_water_level_at(Vector3(q.x, top, q.z))


## A car stopped on (or across) the crosswalk the walker wants.
static func crosswalk_blocked(p: PedestrianAgent) -> bool:
	var graph := WorldRegistry.road_graph as RoadGraph
	if graph == null or p._cross.is_empty() or bool(p._cross.get("midblock", false)):
		return false
	var node := graph.nodes.get(p._cross["node_id"], null) as RoadGraph.RoadNode
	if node == null:
		return false
	var cw: Dictionary = node.crosswalk_segments[int(p._cross["cw_idx"])]
	var a: Vector3 = cw["a"]
	var b: Vector3 = cw["b"]
	var mid := a.lerp(b, 0.5)
	var reach := a.distance_to(b) * 0.5 + 4.0
	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v) or v.global_position.distance_squared_to(mid) > reach * reach:
			continue
		if PedestrianAgent._read_vehicle_velocity(v).length() > 1.0:
			continue
		var q := Geometry3D.get_closest_point_to_segment(Vector3(v.global_position.x, a.y, v.global_position.z), a, b)
		if Vector2(q.x - v.global_position.x, q.z - v.global_position.z).length() < CROSSWALK_CAR_M + PedestrianAgent._estimate_vehicle_radius(v) * 0.5:
			return true
	return false


## Storm: walkers with a shelter within reach on their side of the street go and stand under it for a while.
static func shelter_activity(p: PedestrianAgent) -> PedActivity:
	var spots := PedPoi.spots_near(&"bus_shelter", p.global_position, SHELTER_SEARCH_M)
	if spots.is_empty():
		return null
	spots.sort_custom(func(x: Array, y: Array) -> bool:
		return (x[0] as Vector3).distance_squared_to(p.global_position) < (y[0] as Vector3).distance_squared_to(p.global_position))
	for s: Array in spots:
		if not PedestrianManager._crosses_road(p.global_position, s[0] as Vector3):
			return PedActivity.make(&"shelter", s[0] as Vector3, s[1] as Vector3, SHELTER_DWELL_S)
	return null


## Umbrella in the rain for about half the walkers, when the PC has the model.
static func set_umbrella(p: PedestrianAgent, raining: bool) -> void:
	var want := raining and fposmod(float(p.get_instance_id()) * 0.618, 1.0) < UMBRELLA_SHARE
	p.hold.show_umbrella(p, want)
