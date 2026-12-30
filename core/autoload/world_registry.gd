extends Node
## Dynamic registry for Districts, Points of Interest (PoiMarker3D), Interactables,
## Road Lanes, RoadGraph, Water Volumes, and Vehicles. Eliminates all hardcoded
## coordinate constants from gameplay, minimap, world map, and fast-travel UI.

signal pois_changed
signal districts_changed

const MAP_HALF_SIZE := 1200.0 # 2.4 km x 2.4 km island world (-1200 .. +1200)
const MAP_SIZE := 2400.0
const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const ROAD_VERTICAL_TOLERANCE_M := 2.5
## Downtown Plaza: where a new game starts and the player respawns.
const PLAYER_START_XZ := Vector2(0.0, 14.0)
const PLAYER_START_SEARCH_M: Array[float] = [0.0, 6.0, 12.0, 20.0, 30.0]
const PLAYER_START_ROAD_MARGIN_M := 1.0

var districts: Array[Dictionary] = [] # {id, name, center: Vector3, radius: float, color: Color, node: Node3D}
var pois: Array[Dictionary] = [] # {id, name, category, pos: Vector3, color: Color, fast_travel: bool, node: Node3D}
var road_lanes: Array[Dictionary] = [] # {id, points: PackedVector3Array, closed: bool, speed_limit: float, width: float}
var road_graph: RefCounted = null # Pure-data RoadGraph attached in Gate 2+
var intersection_controller: Node = null # IntersectionController attached in Gate 3+
var water_volumes: Array[Node3D] = []
var active_vehicles: Array[Node3D] = []
var terrain_node: Node3D = null
var lido_gate: Node3D = null
var lido_bounds := Rect2()


## Public walkers must route around the staffed pool. Only the gate places patrons inside.
func in_lido(pos: Vector3) -> bool:
	return is_instance_valid(lido_gate) and lido_bounds.has_point(Vector2(pos.x, pos.z))


func clear_all() -> void:
	lido_gate = null
	lido_bounds = Rect2()
	districts.clear()
	pois.clear()
	road_lanes.clear()
	road_graph = null
	intersection_controller = null
	water_volumes.clear()
	active_vehicles.clear()
	terrain_node = null


func register_district(info: Dictionary) -> void:
	for i in districts.size():
		if districts[i].get("id", "") == info.get("id", ""):
			districts[i] = info
			districts_changed.emit()
			return
	districts.append(info)
	districts_changed.emit()


func register_poi(info: Dictionary) -> void:
	for i in pois.size():
		if pois[i].get("id", "") == info.get("id", ""):
			pois[i] = info
			pois_changed.emit()
			return
	pois.append(info)
	pois_changed.emit()


func unregister_poi(poi_id: String) -> void:
	for i in range(pois.size() - 1, -1, -1):
		if pois[i].get("id", "") == poi_id:
			pois.remove_at(i)
			pois_changed.emit()


func register_road_lane(lane: Dictionary) -> void:
	var lane_id: String = str(lane.get("id", ""))
	if lane_id != "":
		for i in road_lanes.size():
			if str(road_lanes[i].get("id", "")) == lane_id:
				road_lanes[i] = lane
				return
	road_lanes.append(lane)


## Height-aware query checking whether world_pos lies on a road carriageway.
## Delegates to RoadGraph spatial hash in Gate 2+; falls back to road_lanes in Gate 1.
func is_point_on_road(world_pos: Vector3, margin_m: float = 1.5) -> bool:
	if road_graph != null and road_graph.has_method("is_point_on_road"):
		return bool(road_graph.call("is_point_on_road", world_pos, margin_m))
	for lane: Dictionary in road_lanes:
		var pts_var: Variant = lane.get("points", null)
		if not (pts_var is PackedVector3Array):
			continue
		var pts: PackedVector3Array = pts_var as PackedVector3Array
		var count: int = pts.size()
		if count < 2:
			continue
		var half_w: float = float(lane.get("width", 7.0)) * 0.5 + margin_m
		var half_w_sq: float = half_w * half_w
		for i: int in range(count - 1):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var abx: float = b.x - a.x
			var abz: float = b.z - a.z
			var len_sq: float = abx * abx + abz * abz
			var t: float = 0.0
			if len_sq > 0.0001:
				t = clampf(((world_pos.x - a.x) * abx + (world_pos.z - a.z) * abz) / len_sq, 0.0, 1.0)
			var cx: float = lerpf(a.x, b.x, t)
			var cy: float = lerpf(a.y, b.y, t)
			var cz: float = lerpf(a.z, b.z, t)
			if absf(world_pos.y - cy) > ROAD_VERTICAL_TOLERANCE_M:
				continue
			var dx: float = world_pos.x - cx
			var dz: float = world_pos.z - cz
			if (dx * dx + dz * dz) <= half_w_sq:
				return true
	return false


func is_segment_crossing_road(a: Vector3, b: Vector3, margin_m: float = 1.5, samples: int = 4) -> bool:
	if road_graph != null and road_graph.has_method("is_segment_crossing_road"):
		return bool(road_graph.call("is_segment_crossing_road", a, b, margin_m, samples))
	var steps: int = maxi(2, samples)
	for i: int in range(1, steps):
		var t: float = float(i) / float(steps)
		if is_point_on_road(a.lerp(b, t), margin_m):
			return true
	return false


## Nearest point on any road-graph sidewalk line (RoadEdge left/right_sidewalk)
## within max_dist. Returns {} when none, else {"line", "seg", "point"}.
func nearest_sidewalk(world_pos: Vector3, max_dist: float = 50.0) -> Dictionary:
	var graph := road_graph as RoadGraph
	if graph == null:
		return {}
	var best: Dictionary = {}
	var best_d2 := max_dist * max_dist
	# Only the edges near this point, from the graph's spatial hash (this used to scan
	# every edge with dynamic property lookups, several times per pedestrian per pick).
	for district: Dictionary in districts:
		var chunk := district.get("node") as DistrictChunk3D
		if not is_instance_valid(chunk) or chunk.footpaths.is_empty():
			continue
		var local := chunk.to_local(world_pos).abs()
		var span := chunk.district_radius * (1.0 if chunk.free_footpaths else 0.74)
		if maxf(local.x, local.z) > span + max_dist:
			if not Waterfront.active or not chunk.near_waterfront(world_pos, max_dist):
				continue
		for path in chunk.footpaths:
			var point := Geometry3D.get_closest_point_to_segment(Vector3(world_pos.x, path[0].y, world_pos.z), path[0], path[1])
			var dist := Vector2(point.x - world_pos.x, point.z - world_pos.z).length_squared()
			if dist < best_d2:
				best_d2 = dist
				best = {"line": path, "seg": 0, "point": point}
	if not best.is_empty():
		return best
	var cand: Dictionary = graph._gather_candidate_edges(world_pos, max_dist + 16.0)
	var query := Vector2(world_pos.x, world_pos.z)
	for eid_var: Variant in cand.keys():
		var e := graph.edges.get(eid_var, null) as RoadGraph.RoadEdge
		if e == null:
			continue
		# Both sidewalks preserve centerline point order. Expand each bound by
		# the lateral offset, query reach and a centimeter for float rounding.
		var reach := absf(max_dist) + e.total_width * 0.5 + RoadGraph.SIDEWALK_MARGIN_M + 0.01
		for line: PackedVector3Array in [e.left_sidewalk, e.right_sidewalk]:
			var chunks := ceili(float(line.size() - 1) / RoadGraph.SEGMENTS_PER_CHUNK)
			var bounded := line.size() == e.centerline.size() and e.chunk_bounds.size() == chunks
			for chunk in range(chunks):
				if bounded and not e.chunk_bounds[chunk].grow(reach).has_point(query):
					continue
				var first := chunk * RoadGraph.SEGMENTS_PER_CHUNK
				for i: int in range(first, mini(first + RoadGraph.SEGMENTS_PER_CHUNK, line.size() - 1)):
					var a := line[i]
					var b := line[i + 1]
					var ab := Vector2(b.x - a.x, b.z - a.z)
					var ap := Vector2(world_pos.x - a.x, world_pos.z - a.z)
					var t := 0.0
					if ab.length_squared() > 0.0001:
						t = clampf(ap.dot(ab) / ab.length_squared(), 0.0, 1.0)
					var c := a.lerp(b, t)
					var d2 := Vector2(world_pos.x - c.x, world_pos.z - c.z).length_squared()
					if d2 < best_d2:
						best_d2 = d2
						best = {"line": line, "seg": i, "point": c}
	return best

## Graph offsets also run through grass and gaps cut for arterials.
## Use the built sidewalk colliders or the district's concrete plaza floor.
func walk_floor(pos: Vector3) -> Vector3:
	if in_lido(pos) or is_restricted_airfield(pos):
		return Vector3.INF
	if inland_walk_zone(Vector2(pos.x, pos.z)) and is_instance_valid(terrain_node):
		var ground := Vector3(pos.x, get_terrain_height(pos.x, pos.z), pos.z)
		if absf(ground.y - pos.y) > 1.5 or is_point_on_road(ground, 2.0):
			return Vector3.INF
		var space := terrain_node.get_world_3d().direct_space_state
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				ground + Vector3.UP * 1.5, ground - Vector3.UP, PhysicsLayers.WORLD_SOLID))
		if hit.is_empty() or (hit.normal as Vector3).y < 0.94:
			return Vector3.INF
		var body := hit.collider as CollisionObject3D
		if body == null or not (body.collision_layer & PhysicsLayers.TERRAIN) or not _is_safe_ground_candidate(hit.position):
			return Vector3.INF
		return hit.position
	for d: Dictionary in districts:
		var node := d.get("node") as DistrictChunk3D
		if not is_instance_valid(node) or node.architectural_style in ["airfield", "highlands"]:
			continue
		var local := node.to_local(pos).abs()
		var span := node.district_radius * 0.74
		var far := maxf(local.x, local.z)
		var quay := Waterfront.active and node.near_waterfront(pos)
		if (far > node.district_radius and not quay) or local.y > 1.5:
			continue
		var axis := minf(local.x, local.z)
		var curb := 7.5 if node.district_id == "downtown" else 7.0
		var plaza := node.architectural_style in ["midtown", "neon", "civic"] and axis > curb + 3.6 and far < span * 0.88
		var on_path := false
		if far > span - 0.4 or axis < curb + 0.35 or (not plaza and axis > curb + 3.25):
			# Off the centre-line sidewalks: only a footpath laid beside a real street or
			# along a quay (the Harbor's) counts here.
			plaza = false
			on_path = (node.free_footpaths or quay) and _near_footpath(node, pos, 0.8)
			if not on_path:
				continue
		var center := Vector3(pos.x, node.global_position.y, pos.z)
		var hit := node.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
				center + Vector3.UP, center - Vector3.UP, PhysicsLayers.WORLD_SOLID))
		if hit.is_empty():
			continue
		var body := hit["collider"] as CollisionObject3D
		var point: Vector3 = hit["position"]
		if node.district_id == "downtown" and not body.has_meta(&"sidewalk"):
			continue
		if not plaza and not on_path and not body.has_meta(&"sidewalk"):
			var paved := false
			for path in node.footpaths:
				if Geometry3D.get_closest_point_to_segment(point, path[0], path[1]).distance_squared_to(point) < 0.8 * 0.8:
					paved = true
					break
			if not paved:
				continue
		if body.get_meta(&"surface_type", -1) == SurfaceRegistry.SurfaceType.ASPHALT:
			continue
		if absf(point.y - center.y) <= 0.5 and point.y >= 0.7 and point.y > get_water_level_at(point):
			return point
	return Vector3.INF

## Ambient walks only. Aircraft, players and emergency responders retain access.
## The public side includes Z 438. The diner lies beyond the runway at Z 590.
func is_restricted_airfield(p: Vector3) -> bool:
	return (p.x >= -750.0 and p.x <= -370.0 and p.z > 438.0 and p.z <= 525.0) or (
			p.x >= -578.0 and p.x <= -542.0 and p.z >= 420.25 and p.z <= 440.0)


## Include routes with two public endpoints that cut across a restricted corner.
func crosses_restricted_airfield(a: Vector3, b: Vector3) -> bool:
	if maxf(a.z, b.z) < 420.25 or minf(a.z, b.z) > 525.0 or maxf(a.x, b.x) < -750.0 or minf(a.x, b.x) > -370.0:
		return false
	var p := Vector3(a.x, 0.0, a.z)
	var q := Vector3(b.x, 0.0, b.z)
	if maxf(a.z, b.z) > 438.0 and AABB(Vector3(-750, -1, 438), Vector3(380, 2, 87)).intersects_segment(p, q) != null:
		return true
	return AABB(Vector3(-578, -1, 420.25), Vector3(36, 2, 19.75)).intersects_segment(p, q) != null


## Scenic pass and the public side of South Haul. Taxiway begins at z=441.
func inland_walk_zone(xz: Vector2) -> bool:
	return Rect2(-467, -559, 131, 105).has_point(xz) or (
			xz.x >= -540.0 and xz.x <= -420.0 and xz.y >= 414.0 and xz.y <= 438.0)

## Within `radius` (ground plane) of one of the district's footpath centre lines.
static func _near_footpath(node: DistrictChunk3D, pos: Vector3, radius: float) -> bool:
	for path in node.footpaths:
		var c := Geometry3D.get_closest_point_to_segment(Vector3(pos.x, path[0].y, pos.z), path[0], path[1])
		if Vector2(c.x - pos.x, c.z - pos.z).length_squared() < radius * radius:
			return true
	return false

func is_paved_walk_spot(world_pos: Vector3) -> bool:
	return walk_floor(world_pos).is_finite()

## True inside a town district's built-up square, where DistrictChunk3D lays real
## sidewalks and plazas (not the airfield or highlands, and not open countryside,
## where a road's sidewalk line is only grass beside the asphalt).
func is_urban_walk_area(world_pos: Vector3) -> bool:
	for d: Dictionary in districts:
		var node := d.get("node", null) as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var style := str(node.get("architectural_style"))
		if style == "airfield" or style == "highlands":
			continue
		var local := node.to_local(world_pos).abs()
		if maxf(local.x, local.z) <= float(d.get("radius", 0.0)) * 0.74:
			return true
	return false

## A point along_m metres further along the nearest sidewalk (negative walks
## backwards), so pedestrians stroll the sidewalk instead of across lawns.
func sidewalk_walk_target(world_pos: Vector3, along_m: float, max_dist: float = 40.0) -> Dictionary:
	var hit := nearest_sidewalk(world_pos, max_dist)
	if hit.is_empty():
		return {}
	var line: PackedVector3Array = hit["line"]
	var i: int = hit["seg"]
	var cur: Vector3 = hit["point"]
	var remaining := absf(along_m)
	var step := 1 if along_m >= 0.0 else -1
	var idx := i + 1 if step > 0 else i
	while remaining > 0.0 and idx >= 0 and idx < line.size():
		var nxt := line[idx]
		var seg_len := Vector2(nxt.x - cur.x, nxt.z - cur.z).length()
		if seg_len >= remaining:
			cur = cur.lerp(nxt, remaining / maxf(seg_len, 0.001))
			remaining = 0.0
			break
		remaining -= seg_len
		cur = nxt
		idx += step
	return {"point": cur}


func register_water_volume(vol: Node3D) -> void:
	if not water_volumes.has(vol):
		water_volumes.append(vol)


func unregister_water_volume(vol: Node3D) -> void:
	water_volumes.erase(vol)


func register_vehicle(v: Node3D) -> void:
	if not active_vehicles.has(v):
		active_vehicles.append(v)


func unregister_vehicle(v: Node3D) -> void:
	active_vehicles.erase(v)


const NO_WATER := {"in_water": false, "surface_y": -1000.0, "volume": null}


func district_at(world_pos: Vector3) -> String:
	var district := district_info_at(world_pos)
	return "Open Coast" if district.is_empty() else str(district.get("name", "District"))


func district_info_at(world_pos: Vector3) -> Dictionary:
	var best := {}
	var best_d2 := INF
	for d in districts:
		var c: Vector3 = d.get("center", Vector3.ZERO)
		var r: float = float(d.get("radius", 260.0))
		var dx := world_pos.x - c.x
		var dz := world_pos.z - c.z
		var d2 := dx * dx + dz * dz
		var quay: bool = Waterfront.active and d.get("id") == "downtown" and Waterfront.TERRACE.has_point(Vector2(world_pos.x, world_pos.z))
		if (d2 <= r * r or quay) and d2 < best_d2:
			best_d2 = d2
			best = d
	return best


## Query the terrain height directly (fallback if physics raycast isn't needed).
func get_terrain_height(x: float, z: float) -> float:
	if terrain_node is IslandTerrain3D:
		return (terrain_node as IslandTerrain3D).sample_height(x, z)
	if terrain_node != null and terrain_node.has_method("sample_height"):
		return float(terrain_node.call("sample_height", x, z))
	return 0.0


## Sea state 0..1 for the storm swell, pushed by WeatherDirector from its wind (Task 1.6a).
var sea_state: float = 0.0
## Wind over the map (m/s), pushed by WeatherDirector; aircraft drift with it (Task 1.15).
var wind_velocity := Vector3.ZERO


## Water surface with waves (for boats and floating things), or -INF outside water. Swimming,
## traffic and everything else keep the flat get_water_level_at.
func get_water_height_at(world_pos: Vector3) -> float:
	var flat := get_water_level_at(world_pos)
	if not is_finite(flat):
		return flat
	var depth := flat - get_terrain_height(world_pos.x, world_pos.z)
	# Physics time, not the wall clock: on a slow frame the two drift apart, and a boat then met
	# waves that jumped ahead of it (and the boat audits changed from run to run).
	var t := float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)
	return flat + WaterWaves.height_at(world_pos, t, sea_state, depth)


## Zero-allocation water surface query: returns surface_y if inside a WaterVolume3D, else -INF.
func get_water_level_at(world_pos: Vector3) -> float:
	for vol in water_volumes:
		if not is_instance_valid(vol):
			continue
		if vol is WaterVolume3D:
			var wv := vol as WaterVolume3D
			if wv.contains_point(world_pos):
				return wv.surface_y
		elif vol.has_method("contains_point") and bool(vol.call("contains_point", world_pos)):
			return float(vol.get("surface_y"))
	return -INF


## Query whether a world position is inside any registered WaterVolume3D.
func get_water_surface_at(world_pos: Vector3) -> Dictionary:
	for vol in water_volumes:
		if not is_instance_valid(vol):
			continue
		if vol is WaterVolume3D:
			var wv := vol as WaterVolume3D
			if wv.contains_point(world_pos):
				return {"in_water": true, "surface_y": wv.surface_y, "volume": wv}
		elif vol.has_method("contains_point") and bool(vol.call("contains_point", world_pos)):
			return {
				"in_water": true,
				"surface_y": float(vol.get("surface_y")),
				"volume": vol,
			}
	return NO_WATER


func _sample_ground_candidate(x: float, z: float, space: PhysicsDirectSpaceState3D) -> Vector3:
	var terrain_y: float = 1.5
	if terrain_node is IslandTerrain3D:
		terrain_y = (terrain_node as IslandTerrain3D).sample_height(x, z)
	elif terrain_node != null and terrain_node.has_method("sample_height"):
		terrain_y = float(terrain_node.call("sample_height", x, z))
	var ground_y: float = terrain_y
	if space != null:
		var from_y: float = maxf(terrain_y + 120.0, 160.0)
		var to_y: float = terrain_y - 10.0
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(x, from_y, z),
			Vector3(x, to_y, z),
			PhysicsLayers.WORLD_SOLID
		)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			ground_y = (hit["position"] as Vector3).y
	return Vector3(x, ground_y, z)


func _is_safe_ground_candidate(pt: Vector3) -> bool:
	if not pt.is_finite() or pt.y < 0.7:
		return false
	var water: Dictionary = get_water_surface_at(pt)
	if bool(water.get("in_water", false)):
		return false
	return true


## The dry floor right under a remembered spot, or Vector3.INF. Keeps a player saved indoors or
## under a bridge there; find_safe_ground_point looks from the sky and lands on the roof.
func find_floor_near(pos: Vector3) -> Vector3:
	if not pos.is_finite() or not is_instance_valid(terrain_node) or terrain_node.get_world_3d() == null:
		return Vector3.INF
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + Vector3.DOWN * 3.0, PhysicsLayers.WORLD_SOLID)
	var hit := terrain_node.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not _is_safe_ground_candidate(hit["position"] as Vector3):
		return Vector3.INF
	return (hit["position"] as Vector3) + Vector3(0.0, 0.1, 0.0)


## A dry sidewalk spot near xz, at least 1 m off every carriageway, so the player never starts
## or respawns in traffic (Will's demo play, 2026-12-22). Graph data only, so it works before the
## ground has colliders. Vector3.INF when no sidewalk is within about 60 m.
func find_player_start(xz: Vector2 = PLAYER_START_XZ) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for r: float in PLAYER_START_SEARCH_M:
		var steps := 1 if r <= 0.0 else 8
		for step in steps:
			var ang := TAU / 8.0 * float(step)
			var probe := Vector3(xz.x + cos(ang) * r, 0.0, xz.y + sin(ang) * r)
			var hit := nearest_sidewalk(probe, 30.0)
			if hit.is_empty():
				continue
			var pt: Vector3 = hit["point"]
			if not _is_safe_ground_candidate(pt) or is_point_on_road(pt, PLAYER_START_ROAD_MARGIN_M):
				continue
			var d := Vector2(pt.x, pt.z).distance_to(xz)
			if d < best_d:
				best_d = d
				best = pt
		if best.is_finite():
			return best
	return best


## Resolve a safe, non-underwater ground placement point near the requested (x, z).
func find_safe_ground_point(xz: Vector2, _clearance_radius: float = 1.5) -> Vector3:
	var sx: float = clampf(xz.x, -MAP_HALF_SIZE, MAP_HALF_SIZE) if is_finite(xz.x) else 0.0
	var sz: float = clampf(xz.y, -MAP_HALF_SIZE, MAP_HALF_SIZE) if is_finite(xz.y) else 14.0
	var space: PhysicsDirectSpaceState3D = null
	if is_instance_valid(terrain_node):
		var w3d: World3D = terrain_node.get_world_3d()
		if w3d != null:
			space = w3d.direct_space_state

	var base_pt: Vector3 = _sample_ground_candidate(sx, sz, space)
	if _is_safe_ground_candidate(base_pt):
		return base_pt + Vector3(0.0, 0.1, 0.0)

	var best_pt: Vector3 = base_pt
	var best_y: float = base_pt.y
	var radii: Array[float] = [4.0, 10.0, 20.0]
	for r in radii:
		for step in range(8):
			var ang: float = (TAU / 8.0) * float(step)
			var cx: float = clampf(sx + cos(ang) * r, -MAP_HALF_SIZE, MAP_HALF_SIZE)
			var cz: float = clampf(sz + sin(ang) * r, -MAP_HALF_SIZE, MAP_HALF_SIZE)
			var cand: Vector3 = _sample_ground_candidate(cx, cz, space)
			if _is_safe_ground_candidate(cand):
				return cand + Vector3(0.0, 0.1, 0.0)
			if cand.is_finite() and cand.y > best_y:
				best_y = cand.y
				best_pt = cand
	return Vector3(best_pt.x, maxf(best_pt.y, 1.5), best_pt.z)
