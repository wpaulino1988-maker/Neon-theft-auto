class_name HarborQuayBuilder
extends RefCounted
## Harbor street walks, waterfront quay decks, edge stripes, mooring lamps, and fenders
## extracted from DistrictChunk3D (Will's decision #4).

const HARBOR_WALK_W := 2.2
const HARBOR_WALK_GAP := 2.45 # walk centre beyond the road edge, like the axis footpaths
const QUAY_ROW_M := 4.0
const QUAY_INLAND_M := 3.2 # walk centre inland of the last dry, level metre of shore


## The Harbor's streets miss its centre lines, so _build_footpaths finds nothing to walk
## beside there. Lay a walk beside both sides of each real street, and a straight quay walk
## along each waterfront with mooring lamps at the water's edge.
static func build_harbor_walks(chunk: DistrictChunk3D, half_span: float, mat: Material) -> void:
	chunk.quay_spots.clear()
	chunk.free_footpaths = true
	# Beside the streets: one strip per baked road segment, merged into straight runs.
	var runs: Array = [[], []] # per side: [start, end, dir] of the open run
	var prev_b := Vector2.INF
	for s: Dictionary in chunk._road_segments:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var seg := b - a
		var seg_len := seg.length()
		var joined := prev_b.is_finite() and prev_b.distance_to(a) < 0.05
		prev_b = b
		for si in 2:
			var run: Array = runs[si]
			var ok := seg_len >= 2.0 and seg_len <= 14.0
			var lo := Vector3.ZERO
			var hi := Vector3.ZERO
			var dir := Vector3.ZERO
			if ok:
				var d2 := seg / seg_len
				var n2 := Vector2(-d2.y, d2.x) * (1.0 if si == 0 else -1.0) * (float(s["half_w"]) + HARBOR_WALK_GAP)
				dir = Vector3(d2.x, 0.0, d2.y)
				lo = Vector3(a.x + n2.x - chunk.global_position.x, 0.0, a.y + n2.y - chunk.global_position.z)
				hi = Vector3(b.x + n2.x - chunk.global_position.x, 0.0, b.y + n2.y - chunk.global_position.z)
				var mid := (lo + hi) * 0.5
				ok = maxf(absf(mid.x), absf(mid.z)) <= half_span - 1.0
				if ok:
					var y := _harbor_walk_y(chunk, mid, [lo, mid, hi], 1.2, 3.8)
					ok = is_finite(y)
					lo.y = y
					hi.y = y
			if ok:
				_push_harbor_walk(chunk, lo, hi, mat)
			# A run carries on only along the same street, in the same direction.
			if not run.is_empty() and (not ok or not joined or (run[2] as Vector3).dot(dir) < 0.995):
				_close_harbor_run(chunk, run)
			if ok:
				if run.is_empty():
					run.append_array([lo, hi, dir])
				else:
					run[1] = hi
	for run: Array in runs:
		_close_harbor_run(chunk, run)
	build_quays(chunk, half_span)


## Local height for a flat walk across `pts`: dry, level ground, and each point between
## min_gap and max_gap metres from the nearest road edge. NAN when it does not fit.
static func _harbor_walk_y(chunk: DistrictChunk3D, mid: Vector3, pts: Array, min_gap: float, max_gap: float) -> float:
	var y := chunk._sample_local_terrain_y(mid.x, mid.z)
	if absf(y) >= 0.46 or chunk.global_position.y + y < 0.7:
		return NAN
	if _near_raised_road(chunk, mid, chunk.global_position.y + y, 8.0):
		return NAN
	for p: Vector3 in pts:
		var gap := chunk._dist_to_road_edge(p)
		if gap < min_gap or gap > max_gap:
			return NAN
		if absf(chunk._sample_local_terrain_y(p.x, p.z) - y) > 0.1:
			return NAN
	return y


## True when a road within `radius` metres of its edge runs more than 0.6 m above or below
## ground_y here: a bridge ramp or embankment whose collider overhangs the walk.
static func _near_raised_road(chunk: DistrictChunk3D, local_pos: Vector3, ground_y: float, radius: float) -> bool:
	var p := Vector2(chunk.global_position.x + local_pos.x, chunk.global_position.z + local_pos.z)
	for s: Dictionary in chunk._road_segments:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var c := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(c) - float(s["half_w"]) <= radius and absf(float(s.get("y", ground_y)) - ground_y) > 0.6:
			return true
	return false


static func _push_harbor_walk(chunk: DistrictChunk3D, lo: Vector3, hi: Vector3, mat: Material) -> void:
	var along := hi - lo
	var mid := (lo + hi) * 0.5
	var tf := Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)), mid - Vector3.UP * 0.035)
	var empty: Array[Material] = []
	chunk._push_batch_mesh(DistrictBatchHelper.get_unit_box_mesh(), tf.scaled_local(Vector3(HARBOR_WALK_W, 0.14, along.length() + 0.4)), empty, mat, 230.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


static func _close_harbor_run(chunk: DistrictChunk3D, run: Array) -> void:
	if run.is_empty():
		return
	var lo: Vector3 = run[0]
	var hi: Vector3 = run[1]
	if lo.distance_to(hi) >= 4.0:
		chunk.footpaths.append(PackedVector3Array([chunk.to_global(lo), chunk.to_global(hi)]))
	run.clear()


# Group rows by the actual waterline. On the shallow east inlet the dry-land
# cutoff (0.7 m) can sit twenty metres inland from the water.
static func build_quays(chunk: DistrictChunk3D, half_span: float) -> void:
	var mat := Build.facade(Color(0.46, 0.45, 0.42), "sidewalk")
	var limit := floori((half_span + 12.0) / QUAY_ROW_M)
	for side: float in [-1.0, 1.0]:
		var rows: Array[Vector3] = []
		for i in range(-limit, limit + 1):
			var row := _shore_row(chunk, side, i * QUAY_ROW_M)
			if not rows.is_empty() and (not row.is_finite() or absf(row.y - rows[0].y) > 5.0):
				_lay_quay(chunk, side, rows, mat)
				rows.clear()
			if row.is_finite():
				rows.append(row)
		_lay_quay(chunk, side, rows, mat)


# Distances from the district centre to firm ground and submerged terrain, plus local z.
static func _shore_row(chunk: DistrictChunk3D, side: float, z: float) -> Vector3:
	var dry := INF
	var x := 60.0
	while x <= chunk.district_radius - 2.0:
		var height := chunk._sample_world_terrain_y(chunk.global_position.x + side * x, chunk.global_position.z + z)
		if height < 0.7 and not is_finite(dry):
			dry = x - 1.0
		if x > dry + 25.0:
			break
		if height < 0.0:
			return Vector3(dry, x, z)
		x += 1.0
	return Vector3.INF


# One level, solid deck per stretch. Keep the walking lane behind the workers,
# with clear space for rods and mooring posts along the water.
static func _lay_quay(chunk: DistrictChunk3D, side: float, rows: Array[Vector3], mat: Material) -> void:
	if rows.size() < 3:
		return
	var land := rows[0].x
	var water := rows[0].y
	for row in rows:
		land = minf(land, row.x)
		water = maxf(water, row.y)
	var inner := side * (land - QUAY_INLAND_M)
	var outer := side * (water + 2.0)
	var width := absf(outer - inner)
	var first := -1
	for i in range(rows.size() + 1):
		var clear := i < rows.size()
		if clear:
			var p := Vector3(inner, 0.0, rows[i].z)
			var lip := p + Vector3(side * width, 0.0, 0.0)
			var y := chunk._sample_local_terrain_y(inner, p.z)
			clear = absf(y) < 0.2 and chunk._dist_to_road_edge(p) > 4.0 and chunk._dist_to_road_edge(lip) > 4.0 \
				and not _near_raised_road(chunk, p, chunk.global_position.y, 8.0)
		if clear:
			if first < 0:
				first = i
			continue
		if first >= 0 and i - first >= 3:
			_build_quay_edge(chunk, side, inner, outer, rows[first].z, rows[i - 1].z, mat)
		first = -1


static func _build_quay_edge(chunk: DistrictChunk3D, side: float, inner: float, outer: float, start: float, end: float, mat: Material) -> void:
	var length := end - start + QUAY_ROW_M
	var mid := (start + end) * 0.5
	var top := 0.055
	var size := Vector3(absf(outer - inner), 3.0, length)
	var centre := Vector3((inner + outer) * 0.5, top - size.y * 0.5, mid)
	var body := Build.add_solid_box(chunk._gen_root, size, centre, mat)
	body.name = "QuayEdge"
	chunk._apply_sidewalk_culling(body)
	body.set_meta(&"harbor_quay", true)

	var face := Vector3(side, 0.0, 0.0)
	var walk_x := outer - side * 5.5
	chunk.footpaths.append(PackedVector3Array([chunk.to_global(Vector3(walk_x, top, start)), chunk.to_global(Vector3(walk_x, top, end))]))
	var empty: Array[Material] = []
	var stripe := Build.matte(Color(0.86, 0.55, 0.12), 0.8)
	var rubber := Build.matte(Color(0.085, 0.095, 0.105), 0.9)
	var tf := Transform3D(Basis.IDENTITY, Vector3(outer - side * 1.55, top, mid))
	chunk._push_batch_mesh(DistrictBatchHelper.get_unit_box_mesh(), tf.scaled_local(Vector3(0.12, 0.018, length)), empty, stripe, 140.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var use_fender_glb := CoastalModelLibrary.has_model("second_set", "Dock-fender")
	var fender_tfs: Array[Transform3D] = []
	var z := start
	while z <= end:
		var edge := Vector3(outer - side * 0.9, top, z)
		var post := edge + face * 0.5 + Vector3.FORWARD * 1.5
		chunk._push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, post), 150.0)
		if use_fender_glb:
			var f_yaw := atan2(face.x, face.z)
			fender_tfs.append(Transform3D(Basis(Vector3.UP, f_yaw), Vector3(outer + face.x * 0.02, top - 0.26, post.z)))
		else:
			var bumper := Transform3D(Basis.IDENTITY, post + face * 0.42 - Vector3.UP * 0.78)
			chunk._push_batch_mesh(DistrictBatchHelper.get_unit_box_mesh(), bumper.scaled_local(Vector3(0.32, 1.32, 0.55)), empty, rubber, 150.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		z += 16.0
	if use_fender_glb and not fender_tfs.is_empty():
		CoastalModelLibrary.add_multimesh_lod_pair(chunk._gen_root, "second_set", "Dock-fender", fender_tfs, 50.0, 150.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# Hold-to-dock berths along the quay face, between the bollard lamps (Will, 2026-12-21).
	z = start + 8.0
	while z <= end - 4.0:
		BoatBerth.place_local(chunk._gen_root, Vector3(outer, top, z), face, 12.0) # _gen_root sits at the chunk origin
		z += 16.0
	z = start
	while z <= end:
		var edge := chunk.to_global(Vector3(outer - side * 0.9, top, z))
		chunk.quay_spots.append({"pos": edge - face * 2.2, "edge": edge, "face": face})
		z += QUAY_ROW_M
