class_name VegetationBiomes
extends RefCounted
## Seeded biome scatter rules for VegetationScatter.
## Pilot covers a 120x120 m Highlands patch spanning plateau pines, road cutting banks,
## and the steep drop toward the river.

const PILOT := Rect2(-460.0, -600.0, 120.0, 120.0)
const SEED := 52001

const MIN_GROUND_Y := 0.85
const MIN_TREE_BASE_Y := 0.86
const TREE_SLOPE_MIN_NY := 0.80
const PLANT_SLOPE_MIN_NY := 0.60
const TREE_MAX_FOOTPRINT_DROP := 0.45
const TREE_MIN_SPACING := 2.35
const ROCK_MIN_SPACING := 3.20
const TREE_ROAD_MARGIN := 6.2
const ROCK_ROAD_MARGIN := 5.2
const PLANT_ROAD_MARGIN := 2.7
const PINE_ELEV_M := 18.0

const TREE_TARGET := 82
const TREE_MAX_ATTEMPTS := 1600
const ROCK_TARGET := 12
const ROCK_MAX_ATTEMPTS := 900
const PLANT_TARGET := 400
const PLANT_MAX_ATTEMPTS := 2600


static func covers(x: float, z: float) -> bool:
	return PILOT.has_point(Vector2(x, z))


static func build_highlands(scatter: VegetationScatter, terrain: IslandTerrain3D, area: Rect2 = PILOT) -> void:
	if scatter == null or terrain == null:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = SEED

	var grove_noise := FastNoiseLite.new()
	grove_noise.seed = SEED
	grove_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grove_noise.frequency = 0.024

	var rock_noise := FastNoiseLite.new()
	rock_noise.seed = SEED + 17
	rock_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rock_noise.frequency = 0.018

	var plant_noise := FastNoiseLite.new()
	plant_noise.seed = SEED + 53
	plant_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	plant_noise.frequency = 0.030

	var tree_ref: SceneTree = scatter.get_tree()
	var wr: Node = tree_ref.root.get_node_or_null("WorldRegistry") if (tree_ref != null and tree_ref.root != null) else null
	var graph: RoadGraph = wr.get("road_graph") as RoadGraph if wr != null else null
	var search_rect := area.grow(36.0)
	var near_edges: Array[RoadGraph.RoadEdge] = []
	var near_nodes: Array[RoadGraph.RoadNode] = []
	if graph != null:
		for edge_var: Variant in graph.edges.values():
			var edge := edge_var as RoadGraph.RoadEdge
			if edge == null:
				continue
			var er := Rect2(edge.aabb_min.x, edge.aabb_min.z, edge.aabb_max.x - edge.aabb_min.x, edge.aabb_max.z - edge.aabb_min.z).grow(edge.total_width * 0.5 + 1.0)
			if er.intersects(search_rect):
				near_edges.append(edge)
		for node_var: Variant in graph.nodes.values():
			var node := node_var as RoadGraph.RoadNode
			if node == null:
				continue
			if search_rect.has_point(Vector2(node.position.x, node.position.z)):
				near_nodes.append(node)

	var placed_trees: Array[Vector3] = [] # (x, z, trunk_r_scaled)
	var placed_rocks: Array[Vector2] = []
	var tree_min_sep_sq := TREE_MIN_SPACING * TREE_MIN_SPACING
	var rock_min_sep_sq := ROCK_MIN_SPACING * ROCK_MIN_SPACING

	# 1) Trees on dry ground with gentle slope (ny >= 0.80) and seated at lowest trunk-perimeter height.
	var trees_placed := 0
	for _i in TREE_MAX_ATTEMPTS:
		var x := rng.randf_range(area.position.x, area.end.x)
		var z := rng.randf_range(area.position.y, area.end.y)
		var yaw := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(0.86, 1.30)
		var sy := sc * rng.randf_range(0.92, 1.08)
		var species_roll := rng.randf()
		var tint := rng.randf()
		if trees_placed >= TREE_TARGET:
			continue
		if grove_noise.get_noise_2d(x, z) < -0.32:
			continue
		var center_y := terrain.sample_mesh_height(x, z)
		if center_y < MIN_TREE_BASE_Y:
			continue
		if _slope_ny(terrain, x, z) < TREE_SLOPE_MIN_NY:
			continue
		if not _is_clear_of_roads(wr, graph, near_edges, near_nodes, x, center_y, z, TREE_ROAD_MARGIN):
			continue
		if RoadSigns.near_post(x, z):
			continue
		var too_close := false
		for pt: Vector3 in placed_trees:
			var dx := x - pt.x
			var dz := z - pt.y
			if dx * dx + dz * dz < tree_min_sep_sq:
				too_close = true
				break
		if too_close:
			continue

		var asset := ""
		if center_y < PINE_ELEV_M:
			asset = "veg_tree_a" if species_roll < 0.55 else "veg_tree_b"
		else:
			asset = "alpine_pine_tree" if species_roll < 0.75 else "veg_tree_b"

		var spec: Dictionary = VegetationCatalog.ASSETS[asset]
		var trunk_r := float(spec.get("trunk_r", 0.28))
		var probe_r := trunk_r * maxf(1.0, sc)
		var min_y := center_y
		var max_y := center_y
		for off: Vector2 in [
			Vector2(probe_r, 0.0),
			Vector2(-probe_r, 0.0),
			Vector2(0.0, probe_r),
			Vector2(0.0, -probe_r),
		]:
			var py := terrain.sample_mesh_height(x + off.x, z + off.y)
			if py < min_y:
				min_y = py
			if py > max_y:
				max_y = py
		if min_y < MIN_TREE_BASE_Y or (max_y - min_y) > TREE_MAX_FOOTPRINT_DROP:
			continue

		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc))
		scatter.add(asset, Transform3D(basis, Vector3(x, min_y, z)), tint)
		placed_trees.append(Vector3(x, z, probe_r))
		trees_placed += 1

	# 2) Rocks on steep banks (ny < 0.80); -0.8 m Blender skirt anchors them into slopes.
	var rocks_placed := 0
	for _i in ROCK_MAX_ATTEMPTS:
		var x := rng.randf_range(area.position.x, area.end.x)
		var z := rng.randf_range(area.position.y, area.end.y)
		var yaw := rng.randf_range(0.0, TAU)
		var pitch := rng.randf_range(-0.12, 0.12)
		var roll := rng.randf_range(-0.12, 0.12)
		var sc := rng.randf_range(0.95, 1.55)
		var sx_m := rng.randf_range(0.90, 1.16)
		var sy_m := rng.randf_range(0.76, 1.10)
		var tint := rng.randf()
		if rocks_placed >= ROCK_TARGET:
			continue
		var y := terrain.sample_mesh_height(x, z)
		if y < MIN_GROUND_Y:
			continue
		if _slope_ny(terrain, x, z) >= TREE_SLOPE_MIN_NY:
			continue
		if not _is_clear_of_roads(wr, graph, near_edges, near_nodes, x, y, z, ROCK_ROAD_MARGIN):
			continue
		if RoadSigns.near_post(x, z):
			continue
		var too_close := false
		for rp: Vector2 in placed_rocks:
			var dx := x - rp.x
			var dz := z - rp.y
			if dx * dx + dz * dz < rock_min_sep_sq:
				too_close = true
				break
		if too_close:
			continue

		var rn := rock_noise.get_noise_2d(x, z)
		var r_asset := "veg_rock_b"
		if rn < -0.18:
			r_asset = "veg_rock_a"
		elif rn > 0.18:
			r_asset = "veg_rock_c"

		var basis := Basis(Vector3.UP, yaw).rotated(Vector3.RIGHT, pitch).rotated(Vector3.FORWARD, roll).scaled_local(Vector3(sc * sx_m, sc * sy_m, sc))
		scatter.add(r_asset, Transform3D(basis, Vector3(x, y, z)), tint)
		placed_rocks.append(Vector2(x, z))
		rocks_placed += 1

	# 3) Undergrowth & grass clumps across open pockets and around tree bases.
	var plants_placed := 0
	for _i in PLANT_MAX_ATTEMPTS:
		var x := rng.randf_range(area.position.x, area.end.x)
		var z := rng.randf_range(area.position.y, area.end.y)
		var yaw := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(0.85, 1.35)
		var sy := sc * rng.randf_range(0.88, 1.15)
		var species_roll := rng.randf()
		var tint := rng.randf()
		if plants_placed >= PLANT_TARGET:
			continue
		if plant_noise.get_noise_2d(x, z) < -0.35:
			continue
		var y := terrain.sample_mesh_height(x, z)
		if y < MIN_GROUND_Y:
			continue
		if _slope_ny(terrain, x, z) < PLANT_SLOPE_MIN_NY:
			continue
		if not _is_clear_of_roads(wr, graph, near_edges, near_nodes, x, y, z, PLANT_ROAD_MARGIN):
			continue
		if RoadSigns.near_post(x, z):
			continue

		var inside_trunk := false
		var near_tree := false
		for pt: Vector3 in placed_trees:
			var dx := x - pt.x
			var dz := z - pt.y
			var d2 := dx * dx + dz * dz
			var keep_r := pt.z + 0.25
			if d2 < keep_r * keep_r:
				inside_trunk = true
				break
			if d2 < 20.25: # 4.5 m canopy radius
				near_tree = true
		if inside_trunk:
			continue

		var p_asset := "veg_grass_clump"
		if near_tree:
			if species_roll < 0.55:
				p_asset = "veg_undergrowth_a"
			elif species_roll < 0.85:
				p_asset = "veg_undergrowth_b"
			else:
				p_asset = "veg_grass_clump"
		else:
			if species_roll < 0.15:
				p_asset = "veg_undergrowth_a"
			elif species_roll < 0.45:
				p_asset = "veg_undergrowth_b"
			else:
				p_asset = "veg_grass_clump"

		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc))
		scatter.add(p_asset, Transform3D(basis, Vector3(x, y, z)), tint)
		plants_placed += 1


static func _slope_ny(terrain: IslandTerrain3D, x: float, z: float) -> float:
	var hl := terrain.sample_mesh_height(x - 1.5, z)
	var hr := terrain.sample_mesh_height(x + 1.5, z)
	var hd := terrain.sample_mesh_height(x, z - 1.5)
	var hu := terrain.sample_mesh_height(x, z + 1.5)
	return Vector3(hl - hr, 3.0, hd - hu).normalized().y


static func _is_clear_of_roads(
	wr: Node,
	graph: RoadGraph,
	near_edges: Array[RoadGraph.RoadEdge],
	near_nodes: Array[RoadGraph.RoadNode],
	x: float,
	y: float,
	z: float,
	margin: float
) -> bool:
	if wr != null and bool(wr.call("is_point_on_road", Vector3(x, y, z), margin)):
		return false
	if graph != null:
		# Horizontal XZ clearance ignoring RoadGraph.VERTICAL_TOLERANCE_M so steep cuttings stay clear.
		for edge: RoadGraph.RoadEdge in near_edges:
			var req := edge.total_width * 0.5 + margin
			var req_sq := req * req
			var pts: PackedVector3Array = edge.centerline
			for i in range(pts.size() - 1):
				var p0 := pts[i]
				var p1 := pts[i + 1]
				var abx := p1.x - p0.x
				var abz := p1.z - p0.z
				var len_sq := abx * abx + abz * abz
				var t := 0.0
				if len_sq > 0.00001:
					t = clampf(((x - p0.x) * abx + (z - p0.z) * abz) / len_sq, 0.0, 1.0)
				var cx := p0.x + abx * t
				var cz := p0.z + abz * t
				var dx := x - cx
				var dz := z - cz
				if dx * dx + dz * dz < req_sq:
					return false
		for node: RoadGraph.RoadNode in near_nodes:
			var nreq := node.radius + margin
			var dx := x - node.position.x
			var dz := z - node.position.z
			if dx * dx + dz * dz < nreq * nreq:
				return false
	elif wr != null:
		var lanes: Array = wr.get("road_lanes") as Array
		for lane_var: Variant in lanes:
			var lane := lane_var as Dictionary
			var pts_var: Variant = lane.get("points", null)
			if not (pts_var is PackedVector3Array):
				continue
			var pts := pts_var as PackedVector3Array
			var req := float(lane.get("width", 7.0)) * 0.5 + margin
			var req_sq := req * req
			for i in range(pts.size() - 1):
				var p0 := pts[i]
				var p1 := pts[i + 1]
				var abx := p1.x - p0.x
				var abz := p1.z - p0.z
				var len_sq := abx * abx + abz * abz
				var t := 0.0
				if len_sq > 0.00001:
					t = clampf(((x - p0.x) * abx + (z - p0.z) * abz) / len_sq, 0.0, 1.0)
				var cx := p0.x + abx * t
				var cz := p0.z + abz * t
				var dx := x - cx
				var dz := z - cz
				if dx * dx + dz * dz < req_sq:
					return false
	return true
