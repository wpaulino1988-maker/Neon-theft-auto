class_name DistrictStreetBuilder
extends RefCounted
## District street, airfield runway/taxiway, urban plaza, footpath, downtown raised
## sidewalk, curb, crosswalk, and boulevard furnishing builder extracted from DistrictChunk3D.


static func apply_road_culling(body: Node3D) -> void:
	for ch: Node in body.get_children():
		if ch is GeometryInstance3D:
			var gi := ch as GeometryInstance3D
			gi.visibility_range_end = 1450.0
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func apply_sidewalk_culling(chunk: DistrictChunk3D, body: Node3D) -> void:
	body.set_meta(&"sidewalk", true)
	# Downtown has real raised slabs. Register their continuous walkable runs,
	# excluding the gaps at junctions and driveways.
	if chunk.district_id == "downtown":
		var shape := body.get_child(0) as CollisionShape3D
		if shape != null and shape.shape is BoxShape3D:
			var size := (shape.shape as BoxShape3D).size
			var axis := Vector3.RIGHT if size.x > size.z else Vector3.BACK
			var half := maxf(size.x, size.z) * 0.5 - 0.55
			if half > 2.0:
				var centre := body.global_position + Vector3.UP * size.y * 0.5
				chunk.footpaths.append(PackedVector3Array([centre - axis * half, centre + axis * half]))
	var cull := 220.0 if chunk._low_quality else 420.0
	for ch: Node in body.get_children():
		if ch is GeometryInstance3D:
			var gi := ch as GeometryInstance3D
			gi.visibility_range_end = cull
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Lay flush pavement only alongside surviving street runs on dry, level ground.
# The same centerlines drive pedestrian spawning and patrols.
static func build_footpaths(chunk: DistrictChunk3D, half_span: float, mat: Material) -> void:
	var empty: Array[Material] = []
	var unit_box := DistrictBatchHelper.get_unit_box_mesh()
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		for side: float in [-1.0, 1.0]:
			var offset := axis.cross(Vector3.UP) * side * 8.8
			var start := Vector3.INF
			var finish := Vector3.ZERO
			var limit := floori(half_span / 4.0)
			for i: int in range(-limit, limit + 1):
				var mid := offset + axis * (4.0 * i + 2.0)
				var y := chunk._sample_local_terrain_y(mid.x, mid.z)
				var clear := i < limit and absf(y) < 0.46 and chunk.global_position.y + y >= 0.7
				for step: float in [-2.0, 0.0, 2.0]:
					if not clear:
						break
					var p := mid + axis * step
					var gap := chunk._dist_to_road_edge(p)
					clear = gap >= 1.35 and gap <= 3.5 and absf(chunk._sample_local_terrain_y(p.x, p.z) - y) < 0.08
				if clear:
					mid.y = y
					var size := Vector3(4.0, 0.14, 2.2) if axis.x != 0.0 else Vector3(2.2, 0.14, 4.0)
					var tf := Transform3D(Basis.IDENTITY, mid - Vector3.UP * 0.035).scaled_local(size)
					chunk._push_batch_mesh(unit_box, tf, empty, mat, 230.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
					if not start.is_finite():
						start = mid - axis * 1.5
					finish = mid + axis * 1.5
				elif start.is_finite():
					if start.distance_to(finish) > 6.0:
						chunk.footpaths.append(PackedVector3Array([chunk.to_global(start), chunk.to_global(finish)]))
					start = Vector3.INF


static func emit_trimmed_sidewalk_arm(chunk: DistrictChunk3D, is_ew: bool, dir_s: float, side: float, inter_edge: float, arm_len: float,
		walk_w: float, walk_center: float, step: float, segs: Array[Dictionary], walk_mat: Material) -> void:
	var n_steps := maxi(1, int(ceil(arm_len / step)))
	var dt := arm_len / float(n_steps)
	var run_start := -1.0
	for i: int in range(n_steps):
		var a := inter_edge + float(i) * dt
		var b := a + dt
		var mid := (a + b) * 0.5
		var p_local := Vector3(dir_s * mid, 0.08, side * walk_center) if is_ew else Vector3(side * walk_center, 0.08, dir_s * mid)
		var p_world := chunk.to_global(p_local)
		var blocked := DistrictRoadClearance.point_hits_arterials(Vector2(p_world.x, p_world.z), segs, 0.0)
		if not blocked:
			if run_start < 0.0:
				run_start = a
		else:
			if run_start >= 0.0:
				var r_len := a - run_start
				if r_len >= 1.5:
					var r_mid := run_start + r_len * 0.5
					var sz := Vector3(r_len, 0.32, walk_w) if is_ew else Vector3(walk_w, 0.32, r_len)
					var pos := Vector3(dir_s * r_mid, 0.08, side * walk_center) if is_ew else Vector3(side * walk_center, 0.08, dir_s * r_mid)
					apply_sidewalk_culling(chunk, Build.add_solid_box(chunk._sidewalks_root, sz, pos, walk_mat))
				run_start = -1.0
	if run_start >= 0.0:
		var r_end := inter_edge + arm_len
		var r_len := r_end - run_start
		if r_len >= 1.5:
			var r_mid := run_start + r_len * 0.5
			var sz := Vector3(r_len, 0.32, walk_w) if is_ew else Vector3(walk_w, 0.32, r_len)
			var pos := Vector3(dir_s * r_mid, 0.08, side * walk_center) if is_ew else Vector3(side * walk_center, 0.08, dir_s * r_mid)
			apply_sidewalk_culling(chunk, Build.add_solid_box(chunk._sidewalks_root, sz, pos, walk_mat))


static func build_district_streets(chunk: DistrictChunk3D) -> void:
	chunk.footpaths.clear()
	chunk.quay_spots.clear()
	chunk.free_footpaths = false
	if chunk.architectural_style == "highlands":
		return
	var road_mat := Build.district_road_mat()
	var walk_mat := Build.footpath_mat()
	var span := chunk.district_radius * 1.48

	if chunk.architectural_style == "airfield":
		# 380m paved runway + parallel taxiway seated cleanly at local terrain height
		var runway_base_y := chunk._sample_local_terrain_y(0.0, 48.0)
		var taxi_base_y := chunk._sample_local_terrain_y(0.0, -12.0)
		var runway := Build.add_solid_box(chunk._gen_root, Vector3(380.0, 0.24, 34.0), Vector3(0.0, runway_base_y - 0.04, 48.0), road_mat)
		runway.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
		apply_road_culling(runway)
		var taxiway := Build.add_solid_box(chunk._gen_root, Vector3(340.0, 0.20, 14.0), Vector3(0.0, taxi_base_y - 0.06, -12.0), walk_mat)
		taxiway.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
		apply_road_culling(taxiway)
		# Runway centerline dashes (batched MultiMesh)
		var dash_mat := Build.matte(Color(0.72, 0.72, 0.70), 0.86)
		var unit_box := DistrictBatchHelper.get_unit_box_mesh()
		var dash_mats: Array[Material] = []
		for i: int in range(-8, 9):
			var dash_tf := Transform3D(Basis.IDENTITY, Vector3(float(i) * 20.0, runway_base_y + 0.1, 48.0)).scaled_local(Vector3(11.0, 0.04, 1.2))
			chunk._push_batch_mesh(unit_box, dash_tf, dash_mats, dash_mat, 450.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		return

	var is_downtown_spline := (chunk.district_id == "downtown")
	var road_half_w := 7.5 if is_downtown_spline else 7.0
	var walk_w := 3.6
	var walk_center := road_half_w + walk_w * 0.5  # 9.3 downtown, 8.8 others
	var inter_edge := walk_center + walk_w * 0.5   # 11.1 downtown, 10.6 others
	var half_span := span * 0.5
	var arm_len := maxf(4.0, half_span - inter_edge)
	var arm_mid := inter_edge + arm_len * 0.5

	# (The flat invisible collider slabs that used to sit under the district cross
	# streets are gone: they were the "invisible boxes". BaseIslandWorld now builds the
	# cross streets as real RoadSpline3D roads, outside downtown.)

	var unit_box := DistrictBatchHelper.get_unit_box_mesh()
	var empty_mats: Array[Material] = []

	# Paved urban concrete plaza tiles beneath building zones, clipped strictly away from
	# RoadSpline3D corridors, airfield runway/taxiway, beaches, and water.
	if chunk.architectural_style in ["downtown", "midtown", "neon", "civic"]:
		var plaza_mat := Build.facade(Color(0.24, 0.26, 0.30), "sidewalk")
		var plaza_outer := maxf(inter_edge + 12.0, half_span * 0.88)
		var tile_sz := 18.0
		var tile_half := tile_sz * 0.5
		var min_plaza_y := 1.15
		var t_x := inter_edge + tile_half
		while t_x < plaza_outer - tile_half + 1.0:
			var cur_w := minf(tile_sz, plaza_outer - (t_x - tile_half))
			if cur_w >= 6.0:
				var cx := (t_x - tile_half) + cur_w * 0.5
				var t_z := inter_edge + tile_half
				while t_z < plaza_outer - tile_half + 1.0:
					var cur_d := minf(tile_sz, plaza_outer - (t_z - tile_half))
					if cur_d >= 6.0:
						var cz := (t_z - tile_half) + cur_d * 0.5
						var tile_r := sqrt((cur_w * 0.5) * (cur_w * 0.5) + (cur_d * 0.5) * (cur_d * 0.5))
						for qx: float in [-1.0, 1.0]:
							for qz: float in [-1.0, 1.0]:
								var p_tile := Vector3(qx * cx, 0.0, qz * cz)
								if (
									chunk._is_clear_of_roads(p_tile, tile_r + 1.5)
									and chunk._is_clear_of_airfield(p_tile, tile_r + 6.0)
									and chunk._is_building_site_valid(p_tile, cur_w, cur_d, min_plaza_y)
								):
									var local_y := chunk._sample_local_terrain_y(p_tile.x, p_tile.z)
									var plaza_tf := Transform3D(Basis.IDENTITY, Vector3(p_tile.x, local_y - 0.06, p_tile.z)).scaled_local(Vector3(cur_w, 0.24, cur_d))
									chunk._push_batch_mesh(unit_box, plaza_tf, empty_mats, plaza_mat, 240.0 if chunk._low_quality else 380.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
					t_z += tile_sz
			t_x += tile_sz

	if not is_downtown_spline and not chunk._road_segments.is_empty():
		build_footpaths(chunk, half_span, walk_mat)
	if chunk.district_id == "harbor_industrial" and not Engine.is_editor_hint():
		HarborQuayBuilder.build_harbor_walks(chunk, half_span, walk_mat)

	# Downtown retains its raised sidewalks, granite curbs and zebra crossings.
	if is_downtown_spline:
		chunk._sidewalks_root = Node3D.new()
		chunk._sidewalks_root.name = "_Sidewalks"
		chunk._gen_root.add_child(chunk._sidewalks_root)
		var trim_segs := chunk._build_sidewalk_trim_segs(0.4)
		for side: float in [-1.0, 1.0]:
			for dir_s: float in [-1.0, 1.0]:
				if trim_segs.is_empty():
					apply_sidewalk_culling(chunk, Build.add_solid_box(chunk._sidewalks_root, Vector3(arm_len, 0.32, walk_w), Vector3(dir_s * arm_mid, 0.08, side * walk_center), walk_mat))
					apply_sidewalk_culling(chunk, Build.add_solid_box(chunk._sidewalks_root, Vector3(walk_w, 0.32, arm_len), Vector3(side * walk_center, 0.08, dir_s * arm_mid), walk_mat))
					apply_sidewalk_culling(chunk, Build.add_solid_box(chunk._sidewalks_root, Vector3(walk_w, 0.32, walk_w), Vector3(dir_s * walk_center, 0.08, side * walk_center), walk_mat))
				else:
					emit_trimmed_sidewalk_arm(chunk, true, dir_s, side, inter_edge, arm_len, walk_w, walk_center, 4.0, trim_segs, walk_mat)
					emit_trimmed_sidewalk_arm(chunk, false, dir_s, side, inter_edge, arm_len, walk_w, walk_center, 4.0, trim_segs, walk_mat)
					var c_local := Vector3(dir_s * walk_center, 0.08, side * walk_center)
					var c_world := chunk.to_global(c_local)
					if not DistrictRoadClearance.point_hits_arterials(Vector2(c_world.x, c_world.z), trim_segs, 0.0):
						apply_sidewalk_culling(chunk, Build.add_solid_box(chunk._sidewalks_root, Vector3(walk_w, 0.32, walk_w), c_local, walk_mat))

		# Granite curbs & zebra crosswalks along Downtown's real arterial axes
		var white_mat := Build.matte(Color(0.70, 0.70, 0.68), 0.86)
		var curb_mat := Build.matte(Color(0.32, 0.34, 0.38), 0.78)
		var line_y := 0.152
		var curb_offset := road_half_w + 0.08
		var curb_cull := 115.0 if chunk._low_quality else 180.0
		for dir_s: float in [-1.0, 1.0]:
			for side: float in [-1.0, 1.0]:
				chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(dir_s * arm_mid, 0.11, side * curb_offset)).scaled_local(Vector3(arm_len, 0.26, 0.24)), empty_mats, curb_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(side * curb_offset, 0.11, dir_s * arm_mid)).scaled_local(Vector3(0.24, 0.26, arm_len)), empty_mats, curb_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			var cw_off := road_half_w + 1.8
			for stripe_i: int in range(-5, 6):
				var s_off := float(stripe_i) * 1.15
				chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(dir_s * cw_off, line_y, s_off)).scaled_local(Vector3(2.4, 0.018, 0.46)), empty_mats, white_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(s_off, line_y, dir_s * cw_off)).scaled_local(Vector3(0.46, 0.018, 2.4)), empty_mats, white_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

		# Downtown boulevard planters, palms/trees, benches, modern streetlamps & bus shelters
		# (all strictly cleared >= road_half_w + 2.5m from every RoadSpline3D edge)
		var soil_mat := Build.matte(Color(0.14, 0.11, 0.08), 0.96)
		var planter_mat := Build.facade(Color(0.46, 0.48, 0.52), "concrete")
		var tree_offset := inter_edge + 2.0
		var lamp_offset := road_half_w + 2.65
		var d_step := 30.0
		var max_t := half_span - 16.0
		var t_pos := 24.0
		var t_idx := 0
		var lamp_rng := RandomNumberGenerator.new()
		lamp_rng.seed = chunk.district_seed + 4099
		while t_pos < max_t:
			for dir_s: float in [-1.0, 1.0]:
				for side: float in [-1.0, 1.0]:
					for p_idx: int in 2:
						var is_ew := (p_idx == 0)
						var p_tree := Vector3(dir_s * t_pos, 0.0, side * tree_offset) if is_ew else Vector3(side * tree_offset, 0.0, dir_s * t_pos)
						if chunk._is_prop_spot_valid(p_tree, 3.2, 1.0, chunk._exclusions):
							var yaw_t := lamp_rng.randf_range(0.0, TAU)
							var sc_t := lamp_rng.randf_range(0.88, 1.18)
							# Planter keeps its 0.55 top but reaches 0.45 m down: the deferred road carve
							# lowers this verge by up to 0.31 m after the build, so a shallow box floated.
							chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, p_tree + Vector3(0.0, 0.05, 0.0)).scaled_local(Vector3(2.0, 1.0, 2.0)), empty_mats, planter_mat, 115.0 if chunk._low_quality else 180.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
							chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, p_tree + Vector3(0.0, 0.56, 0.0)).scaled_local(Vector3(1.62, 0.05, 1.62)), empty_mats, soil_mat, 80.0 if chunk._low_quality else 120.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
							chunk._push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, yaw_t), p_tree + Vector3(0.32, 0.54, 0.25)).scaled_local(Vector3.ONE * 0.68), 130.0)
							var palm_asset := "palm_tree_curved" if (t_idx + p_idx) % 3 == 0 else "palm_tree_tall"
							if (t_idx + p_idx) % 4 == 2:
								palm_asset = "urban_tree_broadleaf"
							chunk._push_world_prop(palm_asset, Transform3D(Basis(Vector3.UP, yaw_t), p_tree + Vector3(0.0, 0.48, 0.0)).scaled_local(Vector3.ONE * sc_t), 280.0)
							if t_idx % 2 == 1 and not (t_idx == 1 and is_ew):
								# On the walk's paved back strip (10.05-11.10), seat toward the road. They used to
								# stand at lateral 12.65 on bare ground, floating 0.3-0.5 m at the slab's height.
								# city_bench: long axis Z, seat faces local -X, 1.10 m deep.
								var b_lat := side * (WALK_BACK + 0.55)
								var b_along := dir_s * t_pos + 2.8
								var bench_pos := Vector3(b_along, PAVED_TOP, b_lat) if is_ew else Vector3(b_lat, PAVED_TOP, b_along)
								var bench_yaw := (-side * PI * 0.5) if is_ew else (0.0 if side > 0.0 else PI)
								if chunk._is_prop_spot_valid(bench_pos, 2.6, 1.0, chunk._exclusions):
									chunk._push_world_prop("city_bench", Transform3D(Basis(Vector3.UP, bench_yaw), bench_pos), 130.0)
					if t_idx == 0 and not chunk._low_quality:
						var hydrant := Vector3(dir_s * (t_pos - 6.0), 0.24, side * lamp_offset)
						if chunk._is_prop_spot_valid(hydrant, 2.5, 1.0, chunk._exclusions):
							chunk._push_world_prop("city_hydrant", Transform3D(Basis.IDENTITY, hydrant), 48.0)
					var is_cyan_lamp := (t_idx % 3 == 0)
					var l_col := Color(0.28, 0.90, 1.0) if is_cyan_lamp else Color(1.0, 0.80, 0.48)
					if t_idx == 0:
						# One pole per corner (the EW and NS loops used to land two 2.6 m apart),
						# set back past the crosswalk stripes, arm aimed over the junction. Lamps
						# only need the knockables' 14 m hero clearance, so all four corners light.
						var c_off := lamp_offset + 0.85
						var lp_c := Vector3(dir_s * c_off, 0.24, side * c_off)
						if chunk._is_prop_spot_valid(lp_c, 2.5, 1.0, chunk._exclusions, 14.0):
							chunk._push_world_prop("streetlamp_modern", Transform3D(Basis(Vector3.UP, atan2(-dir_s, -side)), lp_c), 220.0, l_col)
					else:
						var lp_ew := Vector3(dir_s * (t_pos - 12.0), 0.24, side * lamp_offset)
						if chunk._is_prop_spot_valid(lp_ew, 2.5, 1.0, chunk._exclusions):
							var ew_yaw := PI if side > 0.0 else 0.0
							chunk._push_world_prop("streetlamp_modern", Transform3D(Basis(Vector3.UP, ew_yaw), lp_ew), 220.0, l_col)
						var lp_ns := Vector3(side * lamp_offset, 0.24, dir_s * (t_pos - 12.0))
						if chunk._is_prop_spot_valid(lp_ns, 2.5, 1.0, chunk._exclusions):
							var ns_yaw := -PI * 0.5 if side > 0.0 else PI * 0.5
							chunk._push_world_prop("streetlamp_modern", Transform3D(Basis(Vector3.UP, ns_yaw), lp_ns), 220.0, l_col)
					if t_idx == 1:
						build_bus_stop(chunk, dir_s, side, walk_mat)
			t_pos += d_step
			t_idx += 1

		build_pilot_block(chunk)


# Downtown sidewalk cross sections, in metres from a boulevard centreline (lateral).
# Curb face 7.46-7.70, kerb strip 7.70-8.55, walking lane 8.55-10.05 (pedestrians follow 9.3),
# back strip 10.05-11.10, then open ground. Keep upright props out of the walking lane.
const STOP_T := 59.5            # shelter centre along the EW arm, clear of the t=54 planter
const STOP_DEPTH := 2.96        # city_bus_stop at real scale (4.70 x 2.45 x 2.96)
const STOP_LEN := 4.70
const WALK_BACK := 10.05
const PAVED_TOP := 0.24
const BAY_START := 24.5
const BAY_LEN := 6.5
## Stealable cars parked in the pilot bays: [preset, bay index]. One bay stays open so the
## street doesn't look staged. Traffic keeps right, so the -Z side faces -X.
const PILOT_PARKED := [["sedan", 0], ["suv", 2]]


## World-space [preset, position, yaw] for the pilot block's parked cars. main.gd spawns them
## with the starter fleet, so they are ordinary, stealable vehicles. Positions come from the
## chunk's real transform. Empty on Low, where build_pilot_block paints no bays or meters.
static func pilot_parked_cars(chunk: Node3D = null) -> Array[Array]:
	var out: Array[Array] = []
	if chunk == null or (chunk is DistrictChunk3D and (chunk as DistrictChunk3D)._low_quality):
		return out
	for entry: Array in PILOT_PARKED:
		var t := BAY_START + (float(entry[1]) + 0.5) * BAY_LEN
		# Traffic keeps right, so cars on the -Z side face -X with the kerb on their right.
		# Lateral 6.3 leaves ~0.2 m to the 7.46 kerb face, so no wheel settles on the 10 cm step.
		# VehicleSpawner adds PI for cars, so yaw -PI/2 faces -X, with the flow on this side.
		var pos := chunk.global_transform * Vector3(t, 0.25, -6.3)
		out.append([str(entry[0]), pos, -PI * 0.5 + chunk.global_rotation.y])
	return out


# City-kit glass shelter at the back of the walk with its own paved pad, so the 2.35 m in
# front of it stays a clear walkway. Opening faces the road.
static func build_bus_stop(chunk: DistrictChunk3D, dir_s: float, side: float, walk_mat: Material) -> void:
	var lateral := WALK_BACK + STOP_DEPTH * 0.5
	var pos := Vector3(dir_s * STOP_T, PAVED_TOP, side * lateral)
	if not chunk._is_prop_spot_valid(pos, 2.5, 1.0, chunk._exclusions):
		return
	var yaw := 0.0 if side < 0.0 else PI  # kit opening faces +Z
	var basis := Basis(Vector3.UP, yaw)
	chunk._push_world_prop("city_bus_stop", Transform3D(basis, pos), 200.0)
	# Paved pad from the sidewalk's back edge to just behind the shelter.
	var pad_depth := (lateral + STOP_DEPTH * 0.5 + 0.35) - 11.1
	# 0.8 m deep (top 0.24, bottom -0.56) so the later road carve never opens a gap under it.
	var pad := Build.add_solid_box(chunk._sidewalks_root, Vector3(STOP_LEN + 1.0, 0.8, pad_depth),
			Vector3(pos.x, -0.16, side * (11.1 + pad_depth * 0.5)), walk_mat)
	pad.set_meta(&"sidewalk", true)
	for ch: Node in pad.get_children():
		if ch is GeometryInstance3D:
			(ch as GeometryInstance3D).visibility_range_end = 220.0 if chunk._low_quality else 420.0
			(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Glass back and end walls block walkers; the open front stays free.
	var back := side * (lateral + STOP_DEPTH * 0.5 - 0.12)
	chunk._push_batch_box_collider(Transform3D(Basis.IDENTITY, Vector3(pos.x, PAVED_TOP + 1.2, back)), Vector3(STOP_LEN - 0.2, 2.4, 0.12))
	for end_s: float in [-1.0, 1.0]:
		var ex := pos.x + end_s * (STOP_LEN * 0.5 - 0.15)
		chunk._push_batch_box_collider(Transform3D(Basis.IDENTITY, Vector3(ex, PAVED_TOP + 1.2, side * lateral - side * 0.2)), Vector3(0.12, 2.4, STOP_DEPTH - 0.6))


# Phase 1 pilot: one fully dressed block on the north walk of the east avenue (+X arm, -Z side),
# the only inner block clear of the hero exclusions. Review it before repeating elsewhere.
static func build_pilot_block(chunk: DistrictChunk3D) -> void:
	if chunk._low_quality:
		return
	var side := -1.0
	var road_y := 0.145  # asphalt top under the zebra stripes
	var spots: Array[Array] = [
		# Litter bin just past the shelter, in the back strip where waiting riders stand.
		["street_litter_bin", STOP_T + STOP_LEN * 0.5 + 1.1, 10.45, 0.0, 130.0, PAVED_TOP],
		# Second bin by the crossing approach.
		["city_bin_commercial", 21.5, 10.40, 0.0, 130.0, PAVED_TOP],
		# Post box mid-block, back strip, slot toward the walk.
		["city_post_box", 33.0, 10.45, 0.0, 130.0, PAVED_TOP],
		# Signal/telecom cabinet near the junction it serves, behind the walking lane and out of
		# the bus shelter's sightline. Off the slab, so it stands on its own buried concrete
		# plinth (built below) at paved height.
		["city_utility_box", 16.5, 11.65, 0.0, 160.0, PAVED_TOP],
		# Gutter drains just upstream of the crossing and between trees and lamps.
		["city_drain", 15.5, 7.12, 0.0, 70.0, road_y],
		["city_drain", 27.0, 7.12, 0.0, 70.0, road_y],
		["city_drain", 57.0, 7.12, 0.0, 70.0, road_y],
		# Sewer cover on the outer travel-lane centre, clear of the parking bays.
		["city_manhole", 38.0, 1.9, 0.0, 90.0, road_y],
	]
	# Metered kerbside parking: three 6.5 m bays, 2.2 m deep, kept 6.5 m clear of the hydrant
	# (t=18). US-style T ticks mark each bay end; one meter per bay, dial toward the walk.
	var paint := Build.matte(Color(0.70, 0.70, 0.68), 0.86)
	var unit_box := DistrictBatchHelper.get_unit_box_mesh()
	var no_mats: Array[Material] = []
	var bay_out := 5.3
	var bay_mid := (bay_out + 7.46) * 0.5
	for i: int in 4:
		var t := BAY_START + float(i) * BAY_LEN
		chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(t, 0.152, side * bay_mid)).scaled_local(Vector3(0.12, 0.018, 7.46 - bay_out)), no_mats, paint, 120.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(t, 0.152, side * (bay_out + 0.06))).scaled_local(Vector3(0.9, 0.018, 0.12)), no_mats, paint, 120.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if i > 0:
			var meter := Vector3(t - 0.4, PAVED_TOP, side * 8.0)
			if chunk._is_prop_spot_valid(meter, 0.3, 1.0, chunk._exclusions, 14.0):
				chunk._push_world_prop("city_parking_meter", Transform3D(Basis(Vector3.UP, PI if side < 0.0 else 0.0), meter), 90.0)
	for spot: Array in spots:
		var p := Vector3(float(spot[1]), float(spot[5]), side * float(spot[2]))
		var on_road := float(spot[5]) < 0.2
		var margin := -9.0 if on_road else 0.3
		if not chunk._is_prop_spot_valid(p, margin, 1.0, chunk._exclusions, 14.0):
			continue
		chunk._push_world_prop(str(spot[0]), Transform3D(Basis(Vector3.UP, float(spot[3])), p), float(spot[4]))
		if str(spot[0]) in ["street_litter_bin", "city_bin_commercial", "city_post_box"]:
			chunk._push_batch_box_collider(Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.5), Vector3(0.6, 1.0, 0.6))
		elif str(spot[0]) == "city_utility_box":
			chunk._push_batch_box_collider(Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.7), Vector3(1.5, 1.4, 0.85))
			# Solid plinth: top flush with the walk, reaching below the carved verge.
			# Starts at the slab's back edge (11.1), so the two flush tops never overlap and z-fight.
			var pl_out := absf(p.z) + 0.6
			var pl_depth := pl_out - 11.1
			var pl_z := signf(p.z) * (11.1 + pl_depth * 0.5)
			var plinth := Build.add_solid_box(chunk._sidewalks_root, Vector3(1.9, 0.8, pl_depth), Vector3(p.x, PAVED_TOP - 0.4, pl_z),
					Build.facade(Color(0.46, 0.48, 0.52), "concrete"))
			for ch: Node in plinth.get_children():
				if ch is GeometryInstance3D:
					(ch as GeometryInstance3D).visibility_range_end = 160.0
					(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
