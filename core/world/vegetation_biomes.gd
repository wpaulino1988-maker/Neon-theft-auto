class_name VegetationBiomes
extends RefCounted
## Seeded biome scatter rules for VegetationScatter.
## Covers the Highlands 240 m disc (plus standalone 120x120 m PILOT), former stone
## outcrops, Suburbs/Estates gardens and wall ivy, Marina drifts, Harbor Industrial
## wall weeds, and Downtown/Midtown/Neon/Civic planters and hedges.

const PILOT := Rect2(-460.0, -600.0, 120.0, 120.0)
const HIGHLANDS_CENTER := Vector2(-520.0, -540.0)
const HIGHLANDS_RADIUS := 240.0
const HIGHLANDS_LOOKOUT_R := 42.0
const HIGHLANDS_HOUSE_XZ := Vector2(-448.0, -444.0)
const HIGHLANDS_HOUSE_R := 10.5
const HIGHLANDS_BARN_XZ := Vector2(-635.0, -585.0)
const HIGHLANDS_BARN_R := 13.5
const HIGHLANDS_SHED_XZ := Vector2(-645.0, -600.0)
const HIGHLANDS_SHED_R := 7.0
const HIGHLANDS_BRIDGE_XZ := Vector2(-620.0, -570.0)
const HIGHLANDS_BRIDGE_R := 9.5
const HIGHLANDS_GULLY_RAMP_XZ := Vector2(-604.0, -577.0)
const HIGHLANDS_GULLY_RAMP_R := 10.5
const HIGHLANDS_CABIN_XZ := Vector2(-432.0, -622.0)
const HIGHLANDS_CABIN_R := 10.0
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
const POI_MARGIN := 3.0
const PINE_ELEV_M := 18.0

# Standalone 120x120 m PILOT targets (used by standalone budget audit).
const TREE_TARGET := 82
const TREE_MAX_ATTEMPTS := 1800
const ROCK_TARGET := 12
const ROCK_MAX_ATTEMPTS := 900
const PLANT_TARGET := 440
const PLANT_MAX_ATTEMPTS := 3000

# Full 240 m Highlands disc targets.
const DISC_TREE_TARGET := 310
const DISC_TREE_MAX_ATTEMPTS := 14000
const DISC_ROCK_TARGET := 46
const DISC_ROCK_MAX_ATTEMPTS := 6000
const DISC_PLANT_TARGET := 1950
const DISC_PLANT_MAX_ATTEMPTS := 18000

# Former env_stylized_stones sites (world XZ).
const STONE_OUTCROP_SITES: Array[Vector2] = [
	Vector2(-462.0, -585.0), # Highlands
	Vector2(-705.0, 580.0),  # Airfield
	Vector2(545.0, -185.0),  # Suburbs
]

const HEDGE_SEG_LEN := 2.0
const HEDGE_MIN_SIDE_LEN := 8.4
const HEDGE_WING_GAP_HALF := 1.75 # 3.5 m edge-to-edge gap (5.5 m center-to-center)

const HARBOR_CONTAINERS_LOCAL := Vector3(82.0, 0.0, -96.0)
const HARBOR_CONTAINERS_R := 12.0


static func covers(x: float, z: float) -> bool:
	var dx := x - HIGHLANDS_CENTER.x
	var dz := z - HIGHLANDS_CENTER.y
	return dx * dx + dz * dz <= HIGHLANDS_RADIUS * HIGHLANDS_RADIUS


static func build_highlands(scatter: VegetationScatter, terrain: IslandTerrain3D, area: Rect2 = PILOT) -> void:
	if scatter == null or terrain == null:
		return
	_populate_highlands(scatter, terrain, area, false, TREE_TARGET, TREE_MAX_ATTEMPTS, ROCK_TARGET, ROCK_MAX_ATTEMPTS, PLANT_TARGET, PLANT_MAX_ATTEMPTS, 1.10, 1.60, SEED)


static func build_highlands_disc(scatter: VegetationScatter, terrain: IslandTerrain3D) -> void:
	if scatter == null or terrain == null:
		return
	var disc_bounds := Rect2(
		HIGHLANDS_CENTER.x - HIGHLANDS_RADIUS,
		HIGHLANDS_CENTER.y - HIGHLANDS_RADIUS,
		HIGHLANDS_RADIUS * 2.0,
		HIGHLANDS_RADIUS * 2.0
	)
	_populate_highlands(scatter, terrain, disc_bounds, true, DISC_TREE_TARGET, DISC_TREE_MAX_ATTEMPTS, DISC_ROCK_TARGET, DISC_ROCK_MAX_ATTEMPTS, DISC_PLANT_TARGET, DISC_PLANT_MAX_ATTEMPTS, 1.15, 1.75, SEED + 300)


static func _populate_highlands(
	scatter: VegetationScatter,
	terrain: IslandTerrain3D,
	area: Rect2,
	use_disc: bool,
	tree_target: int,
	tree_attempts: int,
	rock_target: int,
	rock_attempts: int,
	plant_target: int,
	plant_attempts: int,
	plant_scale_min: float,
	plant_scale_max: float,
	seed_val: int
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var grove_noise := FastNoiseLite.new()
	grove_noise.seed = seed_val
	grove_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grove_noise.frequency = 0.022

	var rock_noise := FastNoiseLite.new()
	rock_noise.seed = seed_val + 17
	rock_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rock_noise.frequency = 0.018

	var plant_noise := FastNoiseLite.new()
	plant_noise.seed = seed_val + 53
	plant_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	plant_noise.frequency = 0.026

	var ctx := _road_context(scatter, area.grow(36.0))
	var wr: Node = ctx["wr"] as Node
	var disc_r_sq := HIGHLANDS_RADIUS * HIGHLANDS_RADIUS

	var placed_trees: Array[Vector3] = [] # (x, z, trunk_r_scaled)
	var placed_rocks: Array[Vector2] = []
	var tree_min_sep_sq := TREE_MIN_SPACING * TREE_MIN_SPACING
	var rock_min_sep_sq := ROCK_MIN_SPACING * ROCK_MIN_SPACING

	# 1) Trees on dry ground with gentle slope (ny >= 0.80), seated at lowest perimeter height.
	var trees_placed := 0
	for _i in tree_attempts:
		var u1 := rng.randf()
		var u2 := rng.randf()
		var yaw := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(0.86, 1.30)
		var sy := sc * rng.randf_range(0.92, 1.08)
		var species_roll := rng.randf()
		var tint := rng.randf()
		if trees_placed >= tree_target:
			continue
		var x := 0.0
		var z := 0.0
		if use_disc:
			var ang := u1 * TAU
			var rad := HIGHLANDS_RADIUS * sqrt(u2)
			x = HIGHLANDS_CENTER.x + cos(ang) * rad
			z = HIGHLANDS_CENTER.y + sin(ang) * rad
		else:
			x = lerpf(area.position.x, area.end.x, u1)
			z = lerpf(area.position.y, area.end.y, u2)
			if not covers(x, z):
				continue
		if grove_noise.get_noise_2d(x, z) < -0.34:
			continue
		if not _is_clear_of_highlands_structures(x, z, 0.8):
			continue
		var center_y := terrain.sample_mesh_height(x, z)
		if center_y < MIN_TREE_BASE_Y:
			continue
		if _slope_ny(terrain, x, z) < TREE_SLOPE_MIN_NY:
			continue
		if not _is_clear_of_roads(ctx, x, center_y, z, TREE_ROAD_MARGIN):
			continue
		if RoadSigns.near_post(x, z):
			continue
		if not _is_clear_of_pois(wr, x, z, POI_MARGIN):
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
			asset = "alpine_pine_tree" if species_roll < 0.78 else "veg_tree_b"

		var spec: Dictionary = VegetationCatalog.ASSETS[asset]
		var trunk_r := float(spec.get("trunk_r", 0.28))
		var probe_r := trunk_r * maxf(1.0, sc)
		var min_y := _seat_tree_y(terrain, x, z, probe_r, MIN_TREE_BASE_Y, TREE_MAX_FOOTPRINT_DROP)
		if is_nan(min_y):
			continue

		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc))
		scatter.add(asset, Transform3D(basis, Vector3(x, min_y, z)), tint, "highlands")
		placed_trees.append(Vector3(x, z, probe_r))
		trees_placed += 1

	# 2) Rocks on steep banks (ny < 0.80); -0.8 m skirt anchors them into slopes.
	var rocks_placed := 0
	for _i in rock_attempts:
		var u1 := rng.randf()
		var u2 := rng.randf()
		var yaw := rng.randf_range(0.0, TAU)
		var pitch := rng.randf_range(-0.12, 0.12)
		var roll := rng.randf_range(-0.12, 0.12)
		var sc := rng.randf_range(0.95, 1.55)
		var sx_m := rng.randf_range(0.90, 1.16)
		var sy_m := rng.randf_range(0.76, 1.10)
		var tint := rng.randf()
		if rocks_placed >= rock_target:
			continue
		var x := 0.0
		var z := 0.0
		if use_disc:
			var ang := u1 * TAU
			var rad := HIGHLANDS_RADIUS * sqrt(u2)
			x = HIGHLANDS_CENTER.x + cos(ang) * rad
			z = HIGHLANDS_CENTER.y + sin(ang) * rad
		else:
			x = lerpf(area.position.x, area.end.x, u1)
			z = lerpf(area.position.y, area.end.y, u2)
			if not covers(x, z):
				continue
		if not _is_clear_of_highlands_structures(x, z, 0.4):
			continue
		var y := terrain.sample_mesh_height(x, z)
		if y < MIN_GROUND_Y:
			continue
		if _slope_ny(terrain, x, z) >= TREE_SLOPE_MIN_NY:
			continue
		if not _is_clear_of_roads(ctx, x, y, z, ROCK_ROAD_MARGIN):
			continue
		if RoadSigns.near_post(x, z):
			continue
		if not _is_clear_of_pois(wr, x, z, POI_MARGIN):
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
		scatter.add(r_asset, Transform3D(basis, Vector3(x, y, z)), tint, "highlands")
		placed_rocks.append(Vector2(x, z))
		rocks_placed += 1

	# 3) Undergrowth & grass clumps in lush natural drifts and around tree bases.
	var plants_placed := 0
	for _i in plant_attempts:
		var u1 := rng.randf()
		var u2 := rng.randf()
		var yaw := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(plant_scale_min, plant_scale_max)
		var sy := sc * rng.randf_range(0.88, 1.15)
		var species_roll := rng.randf()
		var tint := rng.randf()
		if plants_placed >= plant_target:
			continue
		var x := 0.0
		var z := 0.0
		if use_disc:
			var ang := u1 * TAU
			var rad := HIGHLANDS_RADIUS * sqrt(u2)
			x = HIGHLANDS_CENTER.x + cos(ang) * rad
			z = HIGHLANDS_CENTER.y + sin(ang) * rad
		else:
			x = lerpf(area.position.x, area.end.x, u1)
			z = lerpf(area.position.y, area.end.y, u2)
			var dx_c := x - HIGHLANDS_CENTER.x
			var dz_c := z - HIGHLANDS_CENTER.y
			if dx_c * dx_c + dz_c * dz_c > disc_r_sq:
				continue
		if plant_noise.get_noise_2d(x, z) < -0.32:
			continue
		if not _is_clear_of_highlands_structures(x, z, 0.4):
			continue
		var y := terrain.sample_mesh_height(x, z)
		if y < MIN_GROUND_Y:
			continue
		if _slope_ny(terrain, x, z) < PLANT_SLOPE_MIN_NY:
			continue
		if not _is_clear_of_roads(ctx, x, y, z, PLANT_ROAD_MARGIN):
			continue
		if RoadSigns.near_post(x, z):
			continue
		if not _is_clear_of_pois(wr, x, z, POI_MARGIN):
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
			if species_roll < 0.18:
				p_asset = "veg_undergrowth_a"
			elif species_roll < 0.48:
				p_asset = "veg_undergrowth_b"
			else:
				p_asset = "veg_grass_clump"

		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc))
		scatter.add(p_asset, Transform3D(basis, Vector3(x, y, z)), tint, "highlands")
		plants_placed += 1


static func build_stone_replacements(scatter: VegetationScatter, terrain: IslandTerrain3D, world: Node) -> void:
	if scatter == null or terrain == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1103

	var airfield_rects: Array[Rect2] = []
	var bldg_rects: Array[Rect2] = []
	if world != null:
		var districts := world.get_node_or_null("Districts")
		if districts != null:
			for ch in districts.get_children():
				var dc := ch as DistrictChunk3D
				if dc == null:
					continue
				for ar: Rect2 in dc._airfield_rects:
					airfield_rects.append(ar)
				var ox := dc.global_position.x
				var oz := dc.global_position.z
				for br: Rect2 in dc.building_rects:
					bldg_rects.append(Rect2(br.position + Vector2(ox, oz), br.size))

	var rock_assets: Array[String] = ["veg_rock_a", "veg_rock_b", "veg_rock_c"]
	var placed_rocks: Array[Vector2] = []

	for s_idx in STONE_OUTCROP_SITES.size():
		var site := STONE_OUTCROP_SITES[s_idx]
		var ctx := _road_context(scatter, Rect2(site - Vector2(40.0, 40.0), Vector2(80.0, 80.0)))
		var wr: Node = ctx["wr"] as Node
		var anchor := _find_outcrop_anchor(site, terrain, ctx, wr, airfield_rects, bldg_rects, s_idx == 0)
		if not anchor.is_finite():
			continue
		var count := 3 if (s_idx % 2 == 0) else 2
		for r_i in count:
			var ang := rng.randf_range(0.0, TAU) if r_i > 0 else 0.0
			var dist := rng.randf_range(1.6, 2.6) if r_i > 0 else 0.0
			var rx := anchor.x + cos(ang) * dist
			var rz := anchor.y + sin(ang) * dist
			if not _is_outcrop_spot_valid(rx, rz, terrain, ctx, wr, airfield_rects, bldg_rects, s_idx == 0):
				var alt := _find_outcrop_anchor(Vector2(rx, rz), terrain, ctx, wr, airfield_rects, bldg_rects, s_idx == 0)
				if not alt.is_finite():
					continue
				rx = alt.x
				rz = alt.y
			var too_close := false
			for prev: Vector2 in placed_rocks:
				if prev.distance_squared_to(Vector2(rx, rz)) < 1.35 * 1.35:
					too_close = true
					break
			if too_close:
				continue
			var ry := terrain.sample_mesh_height(rx, rz)
			var asset := rock_assets[(s_idx + r_i) % rock_assets.size()]
			var yaw := rng.randf_range(0.0, TAU)
			var pitch := rng.randf_range(-0.08, 0.08)
			var roll := rng.randf_range(-0.08, 0.08)
			var sc := rng.randf_range(0.75, 1.25)
			var sx_m := rng.randf_range(0.90, 1.15)
			var sy_m := rng.randf_range(0.78, 1.08)
			var basis := Basis(Vector3.UP, yaw).rotated(Vector3.RIGHT, pitch).rotated(Vector3.FORWARD, roll).scaled_local(Vector3(sc * sx_m, sc * sy_m, sc))
			scatter.add(asset, Transform3D(basis, Vector3(rx, ry, rz)), rng.randf(), "outcrop")
			placed_rocks.append(Vector2(rx, rz))


static func _find_outcrop_anchor(
	site: Vector2,
	terrain: IslandTerrain3D,
	ctx: Dictionary,
	wr: Node,
	airfield_rects: Array[Rect2],
	bldg_rects: Array[Rect2],
	check_highlands: bool
) -> Vector2:
	if _is_outcrop_spot_valid(site.x, site.y, terrain, ctx, wr, airfield_rects, bldg_rects, check_highlands):
		return site
	for step in range(1, 20):
		var rad := float(step) * 1.6
		var samples := maxi(8, step * 4)
		for k in samples:
			var a := float(k) / float(samples) * TAU
			var tx := site.x + cos(a) * rad
			var tz := site.y + sin(a) * rad
			if _is_outcrop_spot_valid(tx, tz, terrain, ctx, wr, airfield_rects, bldg_rects, check_highlands):
				return Vector2(tx, tz)
	return Vector2.INF


static func _is_outcrop_spot_valid(
	x: float,
	z: float,
	terrain: IslandTerrain3D,
	ctx: Dictionary,
	wr: Node,
	airfield_rects: Array[Rect2],
	bldg_rects: Array[Rect2],
	check_highlands: bool
) -> bool:
	var y := terrain.sample_mesh_height(x, z)
	if y < MIN_GROUND_Y:
		return false
	if not _is_clear_of_roads(ctx, x, y, z, ROCK_ROAD_MARGIN):
		return false
	if RoadSigns.near_post(x, z):
		return false
	if not _is_clear_of_pois(wr, x, z, POI_MARGIN):
		return false
	if check_highlands and not _is_clear_of_highlands_structures(x, z, 1.0):
		return false
	var p := Vector2(x, z)
	for ar: Rect2 in airfield_rects:
		if ar.grow(10.0).has_point(p):
			return false
	for br: Rect2 in bldg_rects:
		if br.grow(1.5).has_point(p):
			return false
	return true


static func build_gardens(scatter: VegetationScatter, terrain: IslandTerrain3D, chunk: DistrictChunk3D) -> void:
	if scatter == null or terrain == null or chunk == null:
		return
	var style := chunk.architectural_style
	var tag := style
	var grow_m := 3.2 if style == "suburbs" else 4.6
	var origin_xz := Vector2(chunk.global_position.x, chunk.global_position.z)

	var rng := RandomNumberGenerator.new()
	rng.seed = chunk.district_seed + 6101

	var search_rect := Rect2(origin_xz - Vector2.ONE * (chunk.district_radius + 40.0), Vector2.ONE * (chunk.district_radius + 40.0) * 2.0)
	var ctx := _road_context(scatter, search_rect)
	var wr: Node = ctx["wr"] as Node

	var world_bldg_rects: Array[Rect2] = []
	for lr: Rect2 in chunk.building_rects:
		world_bldg_rects.append(Rect2(lr.position + origin_xz, lr.size))

	# Track existing trees (including DistrictLandscaping urban trees) to enforce spacing.
	var existing_trees: Array[Vector2] = []
	for ut: Vector3 in chunk.urban_tree_spots:
		existing_trees.append(Vector2(origin_xz.x + ut.x, origin_xz.y + ut.z))
	for rec: Dictionary in scatter.records:
		var spec: Dictionary = VegetationCatalog.ASSETS.get(str(rec.get("asset", "")), {})
		if str(spec.get("kind", "")) == "tree":
			var o := (rec["tf"] as Transform3D).origin
			if Vector2(o.x, o.z).distance_squared_to(origin_xz) < (chunk.district_radius + 40.0) * (chunk.district_radius + 40.0):
				existing_trees.append(Vector2(o.x, o.z))

	var placed_hedges: Array[Vector2] = []
	var wall_counter := 0
	var dss: PhysicsDirectSpaceState3D = null
	if chunk.is_inside_tree() and chunk.get_world_3d() != null:
		dss = chunk.get_world_3d().direct_space_state

	for lot_idx in world_bldg_rects.size():
		var b_rect := world_bldg_rects[lot_idx]
		var lot_rect := b_rect.grow(grow_m)

		# 1) Hedges on up to 2 valid sides of lot_rect with >= 3.4 m middle edge-to-edge gap.
		var side_defs: Array[Dictionary] = [
			{"a": Vector2(lot_rect.position.x, lot_rect.position.y), "b": Vector2(lot_rect.end.x, lot_rect.position.y), "yaw": 0.0},
			{"a": Vector2(lot_rect.position.x, lot_rect.end.y), "b": Vector2(lot_rect.end.x, lot_rect.end.y), "yaw": 0.0},
			{"a": Vector2(lot_rect.position.x, lot_rect.position.y), "b": Vector2(lot_rect.position.x, lot_rect.end.y), "yaw": PI * 0.5},
			{"a": Vector2(lot_rect.end.x, lot_rect.position.y), "b": Vector2(lot_rect.end.x, lot_rect.end.y), "yaw": PI * 0.5},
		]
		# Shuffle side order deterministically per lot.
		for k in range(side_defs.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var tmp: Dictionary = side_defs[k]
			side_defs[k] = side_defs[j]
			side_defs[j] = tmp

		var sides_built := 0
		for sd: Dictionary in side_defs:
			if sides_built >= 2:
				break
			var p_a := sd["a"] as Vector2
			var p_b := sd["b"] as Vector2
			var yaw := float(sd["yaw"])
			var delta := p_b - p_a
			var side_len := delta.length()
			if side_len < HEDGE_MIN_SIDE_LEN:
				continue
			var dir := delta / side_len
			var mid := (p_a + p_b) * 0.5
			var half_len := side_len * 0.5

			var seg_positions: Array[Vector3] = []
			var seg_centers_2d: Array[Vector2] = []
			var side_ok := true
			for sgn: float in [-1.0, 1.0]:
				var s := HEDGE_WING_GAP_HALF + HEDGE_SEG_LEN * 0.5
				while s + HEDGE_SEG_LEN * 0.5 <= half_len + 0.001:
					var c2 := mid + dir * (sgn * s)
					var end0 := c2 - dir * (HEDGE_SEG_LEN * 0.45)
					var end1 := c2 + dir * (HEDGE_SEG_LEN * 0.45)
					var y_c := terrain.sample_mesh_height(c2.x, c2.y)
					var y_0 := terrain.sample_mesh_height(end0.x, end0.y)
					var y_1 := terrain.sample_mesh_height(end1.x, end1.y)
					var min_y := minf(y_c, minf(y_0, y_1))
					var max_y := maxf(y_c, maxf(y_0, y_1))
					if min_y < 1.2 or (max_y - min_y) > 0.65:
						side_ok = false
						break
					if not _is_clear_of_roads(ctx, c2.x, y_c, c2.y, 2.2):
						side_ok = false
						break
					if _dist_to_footpaths_xz(chunk, c2.x, c2.y) < 1.65:
						side_ok = false
						break
					if _inside_any_rect_grown(c2, world_bldg_rects, 0.7):
						side_ok = false
						break
					if _is_near_chunk_exclusion(chunk, c2.x, c2.y, 0.65):
						side_ok = false
						break
					if RoadSigns.near_post(c2.x, c2.y) or not _is_clear_of_pois(wr, c2.x, c2.y, POI_MARGIN):
						side_ok = false
						break
					var overlap_hedge := false
					for ph: Vector2 in placed_hedges:
						if ph.distance_squared_to(c2) < 1.6 * 1.6:
							overlap_hedge = true
							break
					if overlap_hedge:
						side_ok = false
						break
					seg_positions.append(Vector3(c2.x, min_y - 0.04, c2.y))
					seg_centers_2d.append(c2)
					s += HEDGE_SEG_LEN
				if not side_ok:
					break

			if not side_ok or seg_positions.size() < 2:
				continue
			var centers := PackedVector3Array()
			for k in seg_positions.size():
				var pos := seg_positions[k]
				scatter.add("veg_hedge_2m", Transform3D(Basis(Vector3.UP, yaw), pos), rng.randf(), tag)
				centers.append(pos)
				placed_hedges.append(seg_centers_2d[k])
			scatter.hedge_sides.append({
				"district": chunk.district_id,
				"lot_idx": lot_idx,
				"a": Vector3(p_a.x, terrain.sample_mesh_height(p_a.x, p_a.y), p_a.y),
				"b": Vector3(p_b.x, terrain.sample_mesh_height(p_b.x, p_b.y), p_b.y),
				"centers": centers,
				"seg_len": HEDGE_SEG_LEN,
			})
			sides_built += 1

		# 2) On half the lots, place 1 veg_tree_b strictly >= 4.1 m outside all building_rects.
		if rng.randf() < 0.5:
			var tree_search := b_rect.grow(maxf(grow_m + 3.0, 7.5))
			for _ti in 28:
				var tx := rng.randf_range(tree_search.position.x, tree_search.end.x)
				var tz := rng.randf_range(tree_search.position.y, tree_search.end.y)
				var sc := rng.randf_range(0.78, 0.96)
				var yaw := rng.randf_range(0.0, TAU)
				var tint := rng.randf()
				var p2 := Vector2(tx, tz)
				if _inside_any_rect_grown(p2, world_bldg_rects, 4.1):
					continue
				if _is_near_chunk_exclusion(chunk, tx, tz, 0.85):
					continue
				var ty := terrain.sample_mesh_height(tx, tz)
				if ty < 1.2:
					continue
				if not _is_clear_of_roads(ctx, tx, ty, tz, 3.3):
					continue
				if _dist_to_footpaths_xz(chunk, tx, tz) < 1.8:
					continue
				if RoadSigns.near_post(tx, tz) or not _is_clear_of_pois(wr, tx, tz, POI_MARGIN):
					continue
				var too_close := false
				for et: Vector2 in existing_trees:
					if et.distance_squared_to(p2) < 2.4 * 2.4:
						too_close = true
						break
				if too_close:
					continue
				for ph: Vector2 in placed_hedges:
					if ph.distance_squared_to(p2) < 1.3 * 1.3:
						too_close = true
						break
				if too_close:
					continue
				var probe_r := float(VegetationCatalog.ASSETS["veg_tree_b"]["trunk_r"]) * maxf(1.0, sc)
				var min_y := _seat_tree_y(terrain, tx, tz, probe_r, 1.2, TREE_MAX_FOOTPRINT_DROP)
				if is_nan(min_y):
					continue
				scatter.add("veg_tree_b", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(tx, min_y, tz)), tint, tag)
				existing_trees.append(p2)
				break

		# 3) Shrubs + lawn clumps (~120 per 1,000 m² free lot area).
		var free_area := maxf(0.0, lot_rect.get_area() - b_rect.get_area())
		var plant_goal := clampi(int(round(free_area * 0.12)), 4, 28)
		var shrubs_goal := clampi(2 + (lot_idx % 3), 2, 4)
		var plants_added := 0
		for _pi in plant_goal * 6:
			if plants_added >= plant_goal:
				break
			var px := rng.randf_range(lot_rect.position.x, lot_rect.end.x)
			var pz := rng.randf_range(lot_rect.position.y, lot_rect.end.y)
			var yaw := rng.randf_range(0.0, TAU)
			var is_shrub := plants_added < shrubs_goal
			var roll := rng.randf()
			var sc := rng.randf_range(0.72, 1.05) if is_shrub else rng.randf_range(0.85, 1.30)
			var sy := sc * rng.randf_range(0.90, 1.12)
			var tint := rng.randf()
			var p2 := Vector2(px, pz)
			if _inside_any_rect_grown(p2, world_bldg_rects, 0.35):
				continue
			if _is_near_chunk_exclusion(chunk, px, pz, 0.7):
				continue
			var py := terrain.sample_mesh_height(px, pz)
			if py < 1.0:
				continue
			if not _is_clear_of_roads(ctx, px, py, pz, 2.6):
				continue
			if _dist_to_footpaths_xz(chunk, px, pz) < 1.2:
				continue
			if RoadSigns.near_post(px, pz) or not _is_clear_of_pois(wr, px, pz, POI_MARGIN):
				continue
			var on_tree := false
			for et: Vector2 in existing_trees:
				if et.distance_squared_to(p2) < 0.55 * 0.55:
					on_tree = true
					break
			if on_tree:
				continue
			var p_asset := "veg_grass_clump"
			if is_shrub:
				p_asset = "veg_undergrowth_a" if roll < 0.5 else "veg_undergrowth_b"
			scatter.add(p_asset, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc)), Vector3(px, py, pz)), tint, tag)
			plants_added += 1

		# 4) Ivy panel on 1 wall in 6, snapped 0.02 m off exact STATIC wall ray hit.
		var walls: Array[Dictionary] = [
			{"c": Vector2((b_rect.position.x + b_rect.end.x) * 0.5, b_rect.position.y), "n": Vector3(0.0, 0.0, -1.0), "w": b_rect.size.x},
			{"c": Vector2((b_rect.position.x + b_rect.end.x) * 0.5, b_rect.end.y), "n": Vector3(0.0, 0.0, 1.0), "w": b_rect.size.x},
			{"c": Vector2(b_rect.position.x, (b_rect.position.y + b_rect.end.y) * 0.5), "n": Vector3(-1.0, 0.0, 0.0), "w": b_rect.size.y},
			{"c": Vector2(b_rect.end.x, (b_rect.position.y + b_rect.end.y) * 0.5), "n": Vector3(1.0, 0.0, 0.0), "w": b_rect.size.y},
		]
		for wdef: Dictionary in walls:
			var is_ivy_wall := (wall_counter % 6 == 2)
			wall_counter += 1
			if not is_ivy_wall:
				continue
			if float(wdef["w"]) < 2.6:
				continue
			var wc := wdef["c"] as Vector2
			var out_n := wdef["n"] as Vector3
			var base_y := terrain.sample_mesh_height(wc.x + out_n.x * 0.25, wc.y + out_n.z * 0.25)
			if base_y < MIN_GROUND_Y:
				continue
			var panel_pos := Vector3(wc.x + out_n.x * 0.02, base_y + 0.15, wc.y + out_n.z * 0.02)
			if dss != null:
				var hit_found := false
				for probe_h: float in [1.5, 0.9]:
					var ray_from := Vector3(wc.x + out_n.x * 0.35, base_y + probe_h, wc.y + out_n.z * 0.35)
					var ray_to := Vector3(wc.x - out_n.x * 0.65, base_y + probe_h, wc.y - out_n.z * 0.65)
					var qp := PhysicsRayQueryParameters3D.create(ray_from, ray_to, PhysicsLayers.STATIC)
					qp.hit_from_inside = false
					var hit := dss.intersect_ray(qp)
					if hit.is_empty():
						continue
					var hit_pos := hit["position"] as Vector3
					var hit_norm := hit["normal"] as Vector3
					if hit_norm.dot(out_n) < 0.7:
						continue
					var offset_along := (hit_pos - Vector3(wc.x, hit_pos.y, wc.y)).dot(out_n)
					if absf(offset_along) > 0.45:
						continue
					var ny := terrain.sample_mesh_height(hit_pos.x + out_n.x * 0.15, hit_pos.z + out_n.z * 0.15)
					panel_pos = Vector3(hit_pos.x + out_n.x * 0.02, maxf(ny + 0.15, MIN_GROUND_Y), hit_pos.z + out_n.z * 0.02)
					hit_found = true
					break
				if not hit_found:
					continue
			var ivy_yaw := atan2(out_n.x, out_n.z)
			scatter.add("veg_ivy_panel", Transform3D(Basis(Vector3.UP, ivy_yaw), panel_pos), rng.randf(), "ivy")


static func build_marina(scatter: VegetationScatter, terrain: IslandTerrain3D, chunk: DistrictChunk3D) -> void:
	if scatter == null or terrain == null or chunk == null:
		return
	var origin_xz := Vector2(chunk.global_position.x, chunk.global_position.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk.district_seed + 7103

	var search_rect := Rect2(origin_xz - Vector2.ONE * (chunk.district_radius + 40.0), Vector2.ONE * (chunk.district_radius + 40.0) * 2.0)
	var ctx := _road_context(scatter, search_rect)
	var wr: Node = ctx["wr"] as Node

	var world_bldg_rects: Array[Rect2] = []
	for lr: Rect2 in chunk.building_rects:
		world_bldg_rects.append(Rect2(lr.position + origin_xz, lr.size))

	var target := 160
	var placed := 0
	for _d in 90:
		if placed >= target:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(18.0, chunk.district_radius * 0.85)
		var lx := cos(ang) * r
		var lz := sin(ang) * r
		if absf(lx) < 14.5 or absf(lz) < 14.5:
			continue
		var cx := origin_xz.x + lx
		var cz := origin_xz.y + lz
		var drift_n := rng.randi_range(6, 10)
		for _i in drift_n:
			if placed >= target:
				break
			var oa := rng.randf_range(0.0, TAU)
			var od := rng.randf_range(0.4, 4.4)
			var px := cx + cos(oa) * od
			var pz := cz + sin(oa) * od
			var yaw := rng.randf_range(0.0, TAU)
			var sc := rng.randf_range(0.85, 1.40)
			var sy := sc * rng.randf_range(0.90, 1.15)
			var roll := rng.randf()
			var tint := rng.randf()
			var plx := px - origin_xz.x
			var plz := pz - origin_xz.y
			if absf(plx) < 14.0 or absf(plz) < 14.0:
				continue
			var p2 := Vector2(px, pz)
			if _inside_any_rect_grown(p2, world_bldg_rects, 0.5):
				continue
			if _is_near_chunk_exclusion(chunk, px, pz, 1.0):
				continue
			var py := terrain.sample_mesh_height(px, pz)
			if py < MIN_GROUND_Y:
				continue
			if not _is_clear_of_roads(ctx, px, py, pz, 2.6):
				continue
			if _dist_to_footpaths_xz(chunk, px, pz) < 2.6:
				continue
			if RoadSigns.near_post(px, pz) or not _is_clear_of_pois(wr, px, pz, POI_MARGIN):
				continue
			var p_asset := "veg_grass_clump"
			if roll < 0.22:
				p_asset = "veg_undergrowth_a"
			elif roll < 0.45:
				p_asset = "veg_undergrowth_b"
			scatter.add(p_asset, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc)), Vector3(px, py, pz)), tint, "marina")
			placed += 1


static func build_industrial_weeds(scatter: VegetationScatter, terrain: IslandTerrain3D, chunk: DistrictChunk3D) -> void:
	if scatter == null or terrain == null or chunk == null:
		return
	var origin_xz := Vector2(chunk.global_position.x, chunk.global_position.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk.district_seed + 8107

	var search_rect := Rect2(origin_xz - Vector2.ONE * (chunk.district_radius + 40.0), Vector2.ONE * (chunk.district_radius + 40.0) * 2.0)
	var ctx := _road_context(scatter, search_rect)
	var wr: Node = ctx["wr"] as Node

	var world_bldg_rects: Array[Rect2] = []
	for lr: Rect2 in chunk.building_rects:
		world_bldg_rects.append(Rect2(lr.position + origin_xz, lr.size))
	if world_bldg_rects.is_empty():
		return

	var containers_w := chunk.to_global(HARBOR_CONTAINERS_LOCAL)
	var containers_xz := Vector2(containers_w.x, containers_w.z)
	var containers_r_sq := HARBOR_CONTAINERS_R * HARBOR_CONTAINERS_R

	var quay_pts: Array[Vector2] = []
	for q: Dictionary in chunk.quay_spots:
		var qpos_var: Variant = q.get("pos", null)
		if qpos_var is Vector3:
			var qp := qpos_var as Vector3
			quay_pts.append(Vector2(qp.x, qp.z))
		var qedge_var: Variant = q.get("edge", null)
		if qedge_var is Vector3:
			var qe := qedge_var as Vector3
			quay_pts.append(Vector2(qe.x, qe.z))

	var target := 180
	var placed := 0
	for _attempt in 160:
		if placed >= target:
			break
		var b_idx := rng.randi_range(0, world_bldg_rects.size() - 1)
		var br := world_bldg_rects[b_idx]
		var side := rng.randi_range(0, 3)
		var cluster_n := rng.randi_range(3, 7)
		var base_t := rng.randf_range(0.08, 0.92)
		var side_len := br.size.x if (side == 0 or side == 1) else br.size.y
		var start_along := base_t * side_len
		for k in cluster_n:
			if placed >= target:
				break
			var along := clampf(start_along + rng.randf_range(-1.8, 1.8), 0.3, maxf(0.3, side_len - 0.3))
			var out_off := rng.randf_range(0.35, 0.55)
			var wx := 0.0
			var wz := 0.0
			match side:
				0: # North (-Z)
					wx = br.position.x + along
					wz = br.position.y - out_off
				1: # South (+Z)
					wx = br.position.x + along
					wz = br.end.y + out_off
				2: # West (-X)
					wx = br.position.x - out_off
					wz = br.position.y + along
				_: # East (+X)
					wx = br.end.x + out_off
					wz = br.position.y + along
			var yaw := rng.randf_range(0.0, TAU)
			var sc := rng.randf_range(0.75, 1.25)
			var sy := sc * rng.randf_range(0.88, 1.15)
			var roll := rng.randf()
			var tint := rng.randf()
			var p2 := Vector2(wx, wz)
			if p2.distance_squared_to(containers_xz) < containers_r_sq:
				continue
			# Verify distance to nearest building wall across ALL buildings is strictly in [0.32, 0.58].
			var min_wall_d := INF
			for ob: Rect2 in world_bldg_rects:
				var d := _dist_to_rect_edge_xz(p2, ob)
				if d < min_wall_d:
					min_wall_d = d
			if min_wall_d < 0.32 or min_wall_d > 0.58:
				continue
			var near_quay := false
			for qp: Vector2 in quay_pts:
				if qp.distance_squared_to(p2) < 6.0 * 6.0:
					near_quay = true
					break
			if near_quay:
				continue
			var wy := terrain.sample_mesh_height(wx, wz)
			if wy < MIN_GROUND_Y:
				continue
			if not _is_clear_of_roads(ctx, wx, wy, wz, 1.65):
				continue
			if _dist_to_footpaths_xz(chunk, wx, wz) < 1.65:
				continue
			if RoadSigns.near_post(wx, wz) or not _is_clear_of_pois(wr, wx, wz, POI_MARGIN):
				continue
			var w_asset := "veg_weed_a" if roll < 0.5 else "veg_weed_b"
			scatter.add(w_asset, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc)), Vector3(wx, wy, wz)), tint, "industrial")
			placed += 1


static func build_city_hedges(scatter: VegetationScatter, terrain: IslandTerrain3D, chunk: DistrictChunk3D) -> void:
	if scatter == null or terrain == null or chunk == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk.district_seed + 9109

	if chunk.architectural_style == "downtown":
		for p_tree: Vector3 in chunk.street_tree_spots:
			var yaw := 0.0 if absf(p_tree.x) > absf(p_tree.z) else PI * 0.5
			var w_pos := chunk.to_global(p_tree + Vector3(0.0, 0.55, 0.0))
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(0.70, 0.52, 0.80))
			scatter.add("veg_hedge_2m", Transform3D(basis, w_pos), rng.randf(), "downtown_planter")
		for spot: Vector3 in chunk.downtown_veg_tree_spots:
			var w_pos := chunk.to_global(Vector3(spot.x, 0.48, spot.z))
			var basis := Basis(Vector3.UP, spot.y).scaled(Vector3.ONE * 0.79)
			scatter.add("veg_tree_b", Transform3D(basis, w_pos), rng.randf(), "downtown_planter")
		return

	if not (chunk.architectural_style in ["midtown", "neon", "civic"]):
		return

	var origin_xz := Vector2(chunk.global_position.x, chunk.global_position.z)
	var search_rect := Rect2(origin_xz - Vector2.ONE * (chunk.district_radius + 40.0), Vector2.ONE * (chunk.district_radius + 40.0) * 2.0)
	var ctx := _road_context(scatter, search_rect)
	var wr: Node = ctx["wr"] as Node

	var world_bldg_rects: Array[Rect2] = []
	for lr: Rect2 in chunk.building_rects:
		world_bldg_rects.append(Rect2(lr.position + origin_xz, lr.size))

	var placed_city_hedges: Array[Vector2] = []
	for t_local: Vector3 in chunk.urban_tree_spots:
		var twx := origin_xz.x + t_local.x
		var twz := origin_xz.y + t_local.z
		for _hi in 16:
			var ang := rng.randf_range(0.0, TAU)
			var dist := rng.randf_range(2.2, 3.6)
			var hx := twx + cos(ang) * dist
			var hz := twz + sin(ang) * dist
			var yaw := rng.randf_range(0.0, TAU)
			var sc := rng.randf_range(0.90, 1.05)
			var tint := rng.randf()
			var dir2 := Vector2(cos(yaw), -sin(yaw))
			var end0 := Vector2(hx, hz) - dir2 * (0.95 * sc)
			var end1 := Vector2(hx, hz) + dir2 * (0.95 * sc)
			var hy_c := terrain.sample_mesh_height(hx, hz)
			var hy_0 := terrain.sample_mesh_height(end0.x, end0.y)
			var hy_1 := terrain.sample_mesh_height(end1.x, end1.y)
			var min_y := minf(hy_c, minf(hy_0, hy_1))
			var max_y := maxf(hy_c, maxf(hy_0, hy_1))
			if min_y < 1.0 or (max_y - min_y) > 0.55:
				continue
			if not _is_clear_of_roads(ctx, hx, hy_c, hz, 2.5):
				continue
			if _dist_to_footpaths_xz(chunk, hx, hz) < 1.6:
				continue
			var p2 := Vector2(hx, hz)
			if _inside_any_rect_grown(p2, world_bldg_rects, 0.8):
				continue
			if _is_near_chunk_exclusion(chunk, hx, hz, 1.0):
				continue
			if RoadSigns.near_post(hx, hz) or not _is_clear_of_pois(wr, hx, hz, POI_MARGIN):
				continue
			var overlap := false
			for prev: Vector2 in placed_city_hedges:
				if prev.distance_squared_to(p2) < 2.4 * 2.4:
					overlap = true
					break
			if overlap:
				continue
			scatter.add("veg_hedge_2m", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(hx, min_y - 0.04, hz)), tint, "city_hedge")
			placed_city_hedges.append(p2)
			break


static func _road_context(scatter: VegetationScatter, search_rect: Rect2) -> Dictionary:
	var tree_ref: SceneTree = scatter.get_tree()
	var wr: Node = tree_ref.root.get_node_or_null("WorldRegistry") if (tree_ref != null and tree_ref.root != null) else null
	var graph: RoadGraph = wr.get("road_graph") as RoadGraph if wr != null else null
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
	return {
		"wr": wr,
		"graph": graph,
		"edges": near_edges,
		"nodes": near_nodes,
	}


static func _is_clear_of_highlands_structures(x: float, z: float, pad: float) -> bool:
	var p := Vector2(x, z)
	var r0 := HIGHLANDS_LOOKOUT_R + pad
	if p.distance_squared_to(HIGHLANDS_CENTER) < r0 * r0:
		return false
	var r1 := HIGHLANDS_HOUSE_R + pad
	if p.distance_squared_to(HIGHLANDS_HOUSE_XZ) < r1 * r1:
		return false
	var r2 := HIGHLANDS_BARN_R + pad
	if p.distance_squared_to(HIGHLANDS_BARN_XZ) < r2 * r2:
		return false
	var r2b := HIGHLANDS_SHED_R + pad
	if p.distance_squared_to(HIGHLANDS_SHED_XZ) < r2b * r2b:
		return false
	var r2c := HIGHLANDS_BRIDGE_R + pad
	if p.distance_squared_to(HIGHLANDS_BRIDGE_XZ) < r2c * r2c:
		return false
	var r2d := HIGHLANDS_GULLY_RAMP_R + pad
	if p.distance_squared_to(HIGHLANDS_GULLY_RAMP_XZ) < r2d * r2d:
		return false
	var r3 := HIGHLANDS_CABIN_R + pad
	if p.distance_squared_to(HIGHLANDS_CABIN_XZ) < r3 * r3:
		return false
	if not is_clear_of_step10(x, z, pad):
		return false
	return true


static func is_clear_of_step10(x: float, z: float, pad: float = 0.0) -> bool:
	var p := Vector2(x, z)
	for cl: Dictionary in Step10HiddenLocations.CLEARINGS:
		var c := cl["pos"] as Vector2
		var r := float(cl["r"]) + pad
		if p.distance_squared_to(c) < r * r:
			return false
	return true


static func _is_clear_of_pois(wr: Node, x: float, z: float, margin: float) -> bool:
	if not is_clear_of_step10(x, z, 0.0):
		return false
	if wr == null:
		return true
	var pois_var: Variant = wr.get("pois")
	if not (pois_var is Array):
		return true
	var m_sq := margin * margin
	for pv: Variant in pois_var as Array:
		if not (pv is Dictionary):
			continue
		var pos_var: Variant = (pv as Dictionary).get("pos", null)
		if pos_var is Vector3:
			var pos := pos_var as Vector3
			var dx := x - pos.x
			var dz := z - pos.z
			if dx * dx + dz * dz < m_sq:
				return false
	return true


static func _seat_tree_y(terrain: IslandTerrain3D, x: float, z: float, probe_r: float, min_floor: float, max_drop: float) -> float:
	var center_y := terrain.sample_mesh_height(x, z)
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
	if min_y < min_floor or (max_y - min_y) > max_drop:
		return NAN
	return min_y


static func _dist_to_footpaths_xz(chunk: DistrictChunk3D, wx: float, wz: float) -> float:
	var p := Vector2(wx, wz)
	var best := INF
	for fp: PackedVector3Array in chunk.footpaths:
		for i in range(fp.size() - 1):
			var a := Vector2(fp[i].x, fp[i].z)
			var b := Vector2(fp[i + 1].x, fp[i + 1].z)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < best:
				best = d
	return best


static func _dist_to_rect_edge_xz(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	if dx > 0.0 or dy > 0.0:
		return sqrt(dx * dx + dy * dy)
	return -minf(minf(p.x - r.position.x, r.end.x - p.x), minf(p.y - r.position.y, r.end.y - p.y))


static func _inside_any_rect_grown(p: Vector2, rects: Array[Rect2], grow_m: float) -> bool:
	for r: Rect2 in rects:
		if r.grow(grow_m).has_point(p):
			return true
	return false


static func _is_near_chunk_exclusion(chunk: DistrictChunk3D, wx: float, wz: float, scale_factor: float) -> bool:
	var excl_r := chunk.hero_exclusion_radius * scale_factor
	var excl_r_sq := excl_r * excl_r
	var ox := chunk.global_position.x
	var oz := chunk.global_position.z
	for ex: Vector3 in chunk._exclusions:
		var dx := wx - (ox + ex.x)
		var dz := wz - (oz + ex.z)
		if dx * dx + dz * dz < excl_r_sq:
			return true
	return false


static func _slope_ny(terrain: IslandTerrain3D, x: float, z: float) -> float:
	var hl := terrain.sample_mesh_height(x - 1.5, z)
	var hr := terrain.sample_mesh_height(x + 1.5, z)
	var hd := terrain.sample_mesh_height(x, z - 1.5)
	var hu := terrain.sample_mesh_height(x, z + 1.5)
	return Vector3(hl - hr, 3.0, hd - hu).normalized().y


static func _is_clear_of_roads(ctx: Dictionary, x: float, y: float, z: float, margin: float) -> bool:
	var wr: Node = ctx["wr"] as Node
	var graph: RoadGraph = ctx["graph"] as RoadGraph
	var near_edges: Array[RoadGraph.RoadEdge] = ctx["edges"]
	var near_nodes: Array[RoadGraph.RoadNode] = ctx["nodes"]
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
