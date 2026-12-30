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
			# Keep the visible slabs and the registered route on the same qualifying runs.
			var tiles: Array[Transform3D] = []
			var limit := floori(half_span / 4.0)
			for i: int in range(-limit, limit + 1):
				var mid := offset + axis * (4.0 * i + 2.0)
				var y := chunk.sample_local_terrain_y(mid.x, mid.z)
				var clear := i < limit and absf(y) < 0.46 and chunk.global_position.y + y >= 0.7
				for step: float in [-2.0, 0.0, 2.0]:
					if not clear:
						break
					var p := mid + axis * step
					var gap := chunk._dist_to_road_edge(p)
					clear = gap >= 1.35 and gap <= 3.5 and absf(chunk.sample_local_terrain_y(p.x, p.z) - y) < 0.08
				if clear:
					mid.y = y
					var size := Vector3(4.0, 0.14, 2.2) if axis.x != 0.0 else Vector3(2.2, 0.14, 4.0)
					var tf := Transform3D(Basis.IDENTITY, mid - Vector3.UP * 0.035).scaled_local(size)
					tiles.append(tf)
					if not start.is_finite():
						start = mid - axis * 1.5
					finish = mid + axis * 1.5
				elif start.is_finite():
					if start.distance_to(finish) > 6.0:
						for tile: Transform3D in tiles:
							chunk._push_batch_mesh(unit_box, tile, empty, mat, 230.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
						chunk.footpaths.append(PackedVector3Array([chunk.to_global(start), chunk.to_global(finish)]))
					tiles.clear()
					start = Vector3.INF


## Downtown sidewalk profile, metres out from the street centreline.
## Street trees keep this far from a hero building's centre. They used the 36 m that keeps
## generated buildings away, which left the avenue east of the parking garage an empty field in
## the demo's first view (PC look review, 2026-12-22). tests/street_tree_audit checks that every
## tree still stands in the open.
const TREE_HERO_CLEAR_M := 20.0
const KERB_IN := 7.46
const KERB_OUT := 7.70
const WALK_BACK_EDGE := 11.1
const GUTTER_IN := 6.9           # under the asphalt, so a street that wanders leaves no groove
const GUTTER_BELOW_ROAD := 0.03
const VERGE_SLOPE := 0.5         # bank from a pavement's back edge down to the ground
## The footpaths outside Downtown stand up to 0.4 m over the grass; their ends and back banks
## slope this gently (rise per metre), so a car running onto or off one rolls instead of hopping
## (PC demo play, 2026-12-22: 0.4 m pavement ends by the lights at (-9, 289) and (-5, 349)).
const FOOTPATH_BANK_SLOPE := 0.2
const RAMP_M := 1.5              # dropped kerb where a walk meets a crossing street
const PED_MAX_RISE := 0.48       # WorldRegistry.walk_floor accepts walks up to 0.5 m above the district


## Height of the asphalt (chunk-local) of the street running along `axis`, nearest to local `p`.
## `streets` narrows the search to a preselected few; empty searches the whole district.
static func _street_top(chunk: DistrictChunk3D, axis: Vector3, p: Vector3, streets: Array[Dictionary] = []) -> float:
	var q := Vector2(chunk.global_position.x + p.x, chunk.global_position.z + p.z)
	var best := INF
	var y := 0.145
	for s: Dictionary in (chunk._road_segments if streets.is_empty() else streets):
		var a: Vector2 = s["a"]
		var ab: Vector2 = (s["b"] as Vector2) - a
		var l2 := ab.length_squared()
		if l2 < 0.0001 or (axis != Vector3.ZERO and absf(ab.x * axis.x + ab.y * axis.z) < 0.9 * sqrt(l2)):
			continue
		var f := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
		var d := q.distance_to(a + ab * f) - float(s["half_w"])
		if d < best:
			best = d
			y = lerpf(float(s.get("ya", s["y"])), float(s.get("yb", s["y"])), f) - chunk.global_position.y
	return y


## Top of the Downtown sidewalk (chunk-local) beside a street whose asphalt is at `road_y`. The
## slab stays at PAVED_TOP where the street is flat, and climbs with it (outer west arm).
static func _kerbed_top(road_y: float) -> float:
	if road_y <= PAVED_TOP - 0.05:
		return PAVED_TOP
	return road_y + lerpf(0.05, 0.10, clampf((road_y - PAVED_TOP + 0.05) / 0.16, 0.0, 1.0))


## Top of the Downtown sidewalk at local `p` on one of the two boulevards.
static func walk_top(chunk: DistrictChunk3D, p: Vector3) -> float:
	var axis := Vector3.RIGHT if absf(p.x) >= absf(p.z) else Vector3.BACK
	return _kerbed_top(_street_top(chunk, axis, p))


## The road segments that cross `axis` (not those running along it) near its sidewalk on the
## `out` side. Picked once per arm: scanning the whole district for every kerb point took seconds.
static func _crossing_streets(chunk: DistrictChunk3D, axis: Vector3, out: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var o := Vector2(out.x, out.z)
	var c := Vector2(chunk.global_position.x, chunk.global_position.z)
	for s: Dictionary in chunk._road_segments:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var ab := b - a
		if absf(ab.x * axis.x + ab.y * axis.z) >= 0.9 * ab.length():
			continue
		var r := float(s["half_w"])
		var la := (a - c).dot(o)
		var lb := (b - c).dot(o)
		if maxf(la, lb) + r > 0.0 and minf(la, lb) - r < WALK_BACK_EDGE + 2.0:
			found.append(s)
	return found


## True when one of `streets` covers local `p`.
static func _on_street(chunk: DistrictChunk3D, streets: Array[Dictionary], p: Vector3) -> bool:
	var q := Vector2(chunk.global_position.x + p.x, chunk.global_position.z + p.z)
	for s in streets:
		var r := float(s["half_w"])
		if q.distance_squared_to(Geometry2D.get_closest_point_to_segment(q, s["a"], s["b"])) < r * r:
			return true
	return false


## One raised Downtown sidewalk per side of an arm: kerb, slab and a bank down to the ground
## behind it. It follows the street's height, stops at each crossing street with a dropped kerb,
## and slopes to the ground where the district ends.
static func _emit_sidewalk_arm(chunk: DistrictChunk3D, strip: SidewalkStrip, u: Vector3, out: Vector3, from: float, to: float) -> void:
	const STEP := 0.25
	var lats: Array[float] = [KERB_IN, 9.3, WALK_BACK_EDGE]
	var crossing := _crossing_streets(chunk, u, out)
	var n := int((to - from) / STEP)
	var i := 0
	while i <= n:
		var free := false
		var start := i
		while i <= n:
			free = true
			for lat in lats:
				free = free and not _on_street(chunk, crossing, u * (from + i * STEP) + out * lat)
			if not free:
				break
			i += 1
		if i - start >= int(4.0 / STEP):
			_emit_sidewalk_run(chunk, strip, crossing, u, out, from + start * STEP, from + (i - 1) * STEP, start > 0, i <= n)
		i += 1


static func _emit_sidewalk_run(chunk: DistrictChunk3D, strip: SidewalkStrip, crossing: Array[Dictionary],
		u: Vector3, out: Vector3, t0: float, t1: float, start_at_street: bool, end_at_street: bool) -> void:
	var along := _streets_along(chunk, u, u * t0 + out * KERB_IN, u * t1 + out * KERB_IN)
	var rows: Array[PackedVector3Array] = []
	var line := PackedVector3Array()  # walking line for the pedestrians
	if start_at_street:
		rows.append(_street_end_row(chunk, crossing, u, out, t0, -1.0))
		t0 += RAMP_M
	var stop := t1 - (RAMP_M if end_at_street else 0.0)
	var n := maxi(1, int(ceil((stop - t0) / 4.0)))
	for k in n + 1:
		var row := _sidewalk_row(chunk, u, out, lerpf(t0, stop, float(k) / n), along)
		line.append(Vector3(0.0, row[4].y, 0.0) + u * lerpf(t0, stop, float(k) / n) + out * 9.3)
		rows.append(row)
	if end_at_street:
		rows.append(_street_end_row(chunk, crossing, u, out, t1, 1.0))
	strip.add(rows, out)
	if not end_at_street:
		var last := rows[rows.size() - 1]
		var drop := last[4].y - last[5].y
		var foot := PackedVector3Array()
		for v in last:
			foot.append(v * Vector3(1, 0, 1) + u * (drop / VERGE_SLOPE) + Vector3.UP * minf(v.y - drop, last[5].y))
		strip.add([last, foot], out, true)
	_register_walk(chunk, line)


## Kerb-to-verge points of the slab at `t` along the arm (chunk-local).
static func _sidewalk_row(chunk: DistrictChunk3D, u: Vector3, out: Vector3, t: float,
		streets: Array[Dictionary] = []) -> PackedVector3Array:
	var road_y := _street_top(chunk, u, u * t + out * KERB_IN, streets)
	var top := _kerbed_top(road_y)
	var back := u * t + out * (WALK_BACK_EDGE + 1.2)
	# The street's carve lowers this ground after the build, to CARVE_DEPTH below the asphalt.
	var ground := minf(chunk.sample_local_terrain_y(back.x, back.z), road_y - IslandTerrain3D.CARVE_DEPTH)
	var drop := clampf(top - ground + 0.15, 0.6, 2.0)
	var gutter := road_y - GUTTER_BELOW_ROAD
	var p := u * t
	return PackedVector3Array([
		p + out * GUTTER_IN + Vector3.UP * gutter, p + out * KERB_IN + Vector3.UP * gutter,
		p + out * KERB_IN + Vector3.UP * top, p + out * KERB_OUT + Vector3.UP * top,
		p + out * WALK_BACK_EDGE + Vector3.UP * top,
		p + out * (WALK_BACK_EDGE + drop / VERGE_SLOPE) + Vector3.UP * (top - drop)])


## The slab's last row, 0.3 m under the edge of the crossing street and level with it. Each point
## finds that edge for itself, so a slanting street leaves no wedge.
static func _street_end_row(chunk: DistrictChunk3D, crossing: Array[Dictionary], u: Vector3, out: Vector3, t: float, dir_s: float) -> PackedVector3Array:
	var row := _sidewalk_row(chunk, u, out, t - dir_s * RAMP_M)
	var drop := row[4].y - row[5].y
	for i in row.size():
		var lat := minf(row[i].dot(out), WALK_BACK_EDGE + 1.0)
		var at := t
		while absf(at - t) < 5.0 and not _on_street(chunk, crossing, u * at + out * lat):
			at += dir_s * 0.25
		if absf(at - t) >= 5.0:
			at = t
		var p := u * (at + dir_s * 0.3) + out * row[i].dot(out)
		p.y = _street_top(chunk, Vector3.ZERO, p) - GUTTER_BELOW_ROAD - (drop if i == 5 else 0.0)
		row[i] = p
	return row


## Registers the stretches of a walking line that pedestrians can use, split wherever it bends or
## climbs, because a footpath is one straight segment.
static func _register_walk(chunk: DistrictChunk3D, line: PackedVector3Array, trim_m := 0.55, max_off := 0.04) -> void:
	var i := 0
	while i < line.size() - 1:
		if line[i].y > PED_MAX_RISE:
			i += 1
			continue
		var j := i + 1
		while j + 1 < line.size() and line[j + 1].y <= PED_MAX_RISE:
			var fits := true
			for k in range(i + 1, j + 1):
				fits = fits and Geometry3D.get_closest_point_to_segment(line[k], line[i], line[j + 1]).distance_to(line[k]) < max_off
			if not fits:
				break
			j += 1
		if line[j].y <= PED_MAX_RISE and line[i].distance_to(line[j]) > 3.5:
			var trim := (line[j] - line[i]).normalized() * trim_m
			chunk.footpaths.append(PackedVector3Array([chunk.to_global(line[i] + trim), chunk.to_global(line[j] - trim)]))
		i = j


## The square slab where two arms meet, with a kerb on both street sides.
static func _emit_sidewalk_corner(chunk: DistrictChunk3D, strip: SidewalkStrip, u: Vector3, out: Vector3) -> void:
	var c := u * 9.3 + out * 9.3
	if _on_street(chunk, _crossing_streets(chunk, u, out), c) or _on_street(chunk, _crossing_streets(chunk, out, u), c):
		return
	var kerb := _sidewalk_row(chunk, u, out, WALK_BACK_EDGE)
	kerb.resize(5)
	var gutter := kerb.duplicate()
	for i in gutter.size():
		gutter[i].y = kerb[0].y
	var rows: Array[PackedVector3Array] = []
	for r: Array in [[gutter, GUTTER_IN], [gutter, KERB_IN], [kerb, KERB_IN], [kerb, WALK_BACK_EDGE]]:
		var row: PackedVector3Array = (r[0] as PackedVector3Array).duplicate()
		for i in row.size():
			row[i] += u * (float(r[1]) - WALK_BACK_EDGE)
		rows.append(row)
	strip.add(rows, out + u)


## Ground for the painted footpaths outside Downtown. They are laid at the height of the land
## before the road carve lowers it by up to 0.45 m, so they used to float 0.2-0.3 m above the
## ground people and cars were really on. Each path gets a solid bed at its own height: a level
## verge from the asphalt to the path, and a bank from the path down to the ground behind it.
static func _bed_footpaths(chunk: DistrictChunk3D) -> void:
	var strip := SidewalkStrip.new(chunk, [path_verge(chunk.architectural_style), null, strip_verge()])
	var laid: Array[PackedVector3Array] = chunk.footpaths.duplicate()
	chunk.footpaths.clear()
	for path: PackedVector3Array in laid:
		var line := _bed_footpath(chunk, strip, chunk.to_local(path[0]), chunk.to_local(path[1]))
		if line.is_empty():
			chunk.footpaths.append(path)
		else:
			_register_walk(chunk, line, 0.0)
	strip.commit(chunk._gen_root, "FootpathBed")


## What a raised pavement's bank is made of, on the side away from the street.
static func pavement_bank(district_id: String) -> Material:
	return Build.plaza_mat() if district_id == "downtown" else strip_verge()


## Between a footpath and the asphalt: paving where the city's paving lies behind it, else a verge.
static func path_verge(style: String) -> Material:
	return Build.plaza_mat() if DistrictPaving.reach_of(style) >= DistrictPaving.SURROUND else strip_verge()


static func strip_verge() -> Material:
	return Build.terrain_mat()


## Beds one footpath and returns its walking line (chunk-local), which follows the painted tiles.
## Empty for a quay walk, which already is a solid deck.
static func _bed_footpath(chunk: DistrictChunk3D, strip: SidewalkStrip, a: Vector3, b: Vector3) -> PackedVector3Array:
	const HALF_W := 1.1
	const TILE_TOP := 0.035
	var line := PackedVector3Array()
	var u := (b - a) * Vector3(1, 0, 1)
	var length := u.length()
	if length < 1.0:
		return line
	u /= length
	# The Harbor lays its tiles at a fixed distance from a street that may curve.
	var fixed_gap := HarborQuayBuilder.HARBOR_WALK_GAP if chunk.free_footpaths else 0.0
	var rows: Array[PackedVector3Array] = []
	var out := Vector3.ZERO
	var streets := _streets_along(chunk, u, a, b)
	var n := maxi(1, int(ceil(length / 4.0)))
	for i in n + 1:
		var p := a + u * (length * i / n)
		var street := _nearest_street(chunk, streets, u, p)
		if street.is_empty() or float(street["gap"]) > (8.0 if fixed_gap > 0.0 else 4.2):
			return PackedVector3Array()
		if out == Vector3.ZERO:
			out = street["out"]
		var gap := float(street["gap"])
		if fixed_gap > 0.0:
			p += out * (fixed_gap - gap)
			gap = fixed_gap
		var natural := chunk.sample_local_terrain_y(p.x, p.z)
		var road_y := float(street["y"])
		var top := natural + TILE_TOP
		var drop := clampf(top - minf(natural, road_y - IslandTerrain3D.CARVE_DEPTH) + 0.15, 0.5, 2.0)
		line.append(Vector3(p.x, natural, p.z))
		if i == 0:
			p -= u * 0.5  # the painted tiles reach past the walking line
		elif i == n:
			p += u * 0.5
		p.y = 0.0
		rows.append(PackedVector3Array([
			p - out * maxf(gap + 1.5, HALF_W + 0.05) + Vector3.UP * (road_y - GUTTER_BELOW_ROAD),
			p - out * HALF_W + Vector3.UP * top, p + out * HALF_W + Vector3.UP * top,
			p + out * (HALF_W + drop / FOOTPATH_BANK_SLOPE) + Vector3.UP * (top - drop)]))
	strip.add(rows, out)
	for e: Array in [[rows[0], -1.0], [rows[rows.size() - 1], 1.0]]:
		var row: PackedVector3Array = e[0]
		var foot := row.duplicate()
		for i in foot.size():
			foot[i] += u * (float(e[1]) * 0.6 / FOOTPATH_BANK_SLOPE) + Vector3.DOWN * 0.6
		strip.add([foot, row] if float(e[1]) < 0.0 else [row, foot], out, true)
	return line


## The road segments running along `u` within 20 m of the path from local `a` to `b`.
static func _streets_along(chunk: DistrictChunk3D, u: Vector3, a: Vector3, b: Vector3) -> Array[Dictionary]:
	var c := Vector2(chunk.global_position.x, chunk.global_position.z)
	var box := Rect2(c + Vector2(a.x, a.z), Vector2.ZERO).expand(c + Vector2(b.x, b.z)).grow(20.0)
	var found: Array[Dictionary] = []
	for s: Dictionary in chunk._road_segments:
		var sa: Vector2 = s["a"]
		var sb: Vector2 = s["b"]
		var ab := sb - sa
		if ab.length_squared() > 0.0001 and absf(ab.x * u.x + ab.y * u.z) >= 0.9 * ab.length() \
				and box.intersects(Rect2(sa, Vector2.ZERO).expand(sb), true):
			found.append(s)
	return found


## Nearest of `streets`: {gap: metres from its edge to local `p`, y: its asphalt height, out: unit
## vector from the street toward p}. Empty when there is none.
static func _nearest_street(chunk: DistrictChunk3D, streets: Array[Dictionary], u: Vector3, p: Vector3) -> Dictionary:
	var q := Vector2(chunk.global_position.x + p.x, chunk.global_position.z + p.z)
	var best := {}
	var best_d := INF
	for s in streets:
		var a: Vector2 = s["a"]
		var ab: Vector2 = (s["b"] as Vector2) - a
		var f := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var off := q - (a + ab * f)
		var d := off.length() - float(s["half_w"])
		if d < best_d:
			best_d = d
			var o := u.cross(Vector3.UP)
			best = {"gap": d, "y": lerpf(float(s.get("ya", s["y"])), float(s.get("yb", s["y"])), f) - chunk.global_position.y,
				"out": o if off.x * o.x + off.y * o.z > 0.0 else -o}
	return best


## The visible airstrip sits 4–8 cm above the apron. Keep the entire paved top
## and taper its collider into the ground so a wheel meets a slope on every side.
static func _slope_airstrip_edges(body: StaticBody3D) -> void:
	var collision := body.get_child(0) as CollisionShape3D
	var half := (collision.shape as BoxShape3D).size * 0.5
	var shoulder := half.y * 2.0 * 10.0 # 1:10 grade, including the buried part
	var corners := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			corners.append(Vector3(sx * half.x, half.y, sz * half.z))
			corners.append(Vector3(sx * (half.x + shoulder), -half.y, sz * (half.z + shoulder)))
	var hull := ConvexPolygonShape3D.new()
	hull.points = corners
	collision.shape = hull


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
		var runway_base_y := chunk.sample_local_terrain_y(0.0, 48.0)
		var taxi_base_y := chunk.sample_local_terrain_y(0.0, -12.0)
		var runway := Build.add_solid_box(chunk._gen_root, Vector3(380.0, 0.24, 34.0), Vector3(0.0, runway_base_y - 0.04, 48.0), road_mat)
		_slope_airstrip_edges(runway)
		runway.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
		apply_road_culling(runway)
		var taxiway := Build.add_solid_box(chunk._gen_root, Vector3(340.0, 0.20, 14.0), Vector3(0.0, taxi_base_y - 0.06, -12.0), walk_mat)
		_slope_airstrip_edges(taxiway)
		taxiway.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
		apply_road_culling(taxiway)
		# Runway centerline dashes (batched MultiMesh)
		var dash_mat := Build.matte(Color(0.72, 0.72, 0.70), 0.86)
		var unit_box := DistrictBatchHelper.get_unit_box_mesh()
		var dash_mats: Array[Material] = []
		for i: int in range(-8, 9):
			var dash_tf := Transform3D(Basis.IDENTITY, Vector3(float(i) * 20.0, runway_base_y + 0.1, 48.0)).scaled_local(Vector3(11.0, 0.04, 1.2))
			chunk._push_batch_mesh(unit_box, dash_tf, dash_mats, dash_mat, 0.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		return

	var is_downtown_spline := (chunk.district_id == "downtown")
	var road_half_w := 7.5 if is_downtown_spline else 7.0
	var walk_w := 3.6
	var walk_center := road_half_w + walk_w * 0.5  # 9.3 downtown, 8.8 others
	var inter_edge := walk_center + walk_w * 0.5   # 11.1 downtown, 10.6 others
	var half_span := span * 0.5

	# (The flat invisible collider slabs that used to sit under the district cross
	# streets are gone: they were the "invisible boxes". BaseIslandWorld now builds the
	# cross streets as real RoadSpline3D roads, outside downtown.)

	var unit_box := DistrictBatchHelper.get_unit_box_mesh()
	var empty_mats: Array[Material] = []

	# Paved urban concrete plaza tiles beneath building zones, clipped strictly away from
	# RoadSpline3D corridors, airfield runway/taxiway, beaches, and water.
	if chunk.architectural_style in ["downtown", "midtown", "neon", "civic"]:
		var plaza_mat := Build.plaza_mat()
		var plaza_outer := maxf(inter_edge + 12.0, half_span * (1.05 if is_downtown_spline else 0.88)) # Downtown is paved up to the ring road
		# Downtown's streets cross in its middle. Elsewhere they wander, and the slabs are cut to them.
		var plaza_edge := road_half_w + DistrictPaving.ROAD_GAP if is_downtown_spline else 0.0
		var tile_sz := 18.0
		var tile_half := tile_sz * 0.5
		var min_plaza_y := 1.15
		# Downtown can end with a partial tile. Test its inner edge against the minimum width.
		var min_remaining := 6.0 if is_downtown_spline else tile_sz - 1.0
		var t_x := plaza_edge + tile_half
		while plaza_outer - (t_x - tile_half) >= min_remaining:
			var cur_w := minf(tile_sz, plaza_outer - (t_x - tile_half))
			if cur_w >= 6.0:
				var cx := (t_x - tile_half) + cur_w * 0.5
				var t_z := plaza_edge + tile_half
				while plaza_outer - (t_z - tile_half) >= min_remaining:
					var cur_d := minf(tile_sz, plaza_outer - (t_z - tile_half))
					if cur_d >= 6.0:
						var cz := (t_z - tile_half) + cur_d * 0.5
						for qx: float in [-1.0, 1.0]:
							for qz: float in [-1.0, 1.0]:
								DistrictPaving.fill(chunk, Rect2(qx * cx - cur_w * 0.5, qz * cz - cur_d * 0.5, cur_w, cur_d), min_plaza_y, plaza_mat)
					t_z += tile_sz
			t_x += tile_sz

	if not is_downtown_spline and not chunk._road_segments.is_empty():
		build_footpaths(chunk, half_span, walk_mat)
	if chunk.district_id == "harbor_industrial" and not Engine.is_editor_hint():
		HarborQuayBuilder.build_harbor_walks(chunk, half_span, walk_mat)
	if not is_downtown_spline and not Engine.is_editor_hint():
		_bed_footpaths(chunk)

	# Downtown retains its raised sidewalks, granite curbs and zebra crossings.
	if is_downtown_spline:
		chunk._sidewalks_root = Node3D.new()
		chunk._sidewalks_root.name = "_Sidewalks"
		chunk._gen_root.add_child(chunk._sidewalks_root)
		var curb_mat := Build.kerb_mat()
		var strip := SidewalkStrip.new(chunk, [walk_mat, curb_mat, curb_mat, walk_mat, pavement_bank(chunk.district_id)])
		for u: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			for side: float in [-1.0, 1.0]:
				_emit_sidewalk_arm(chunk, strip, u, u.cross(Vector3.UP) * side, inter_edge, half_span)
			_emit_sidewalk_corner(chunk, strip, u, u.cross(Vector3.UP))

		# Zebra crosswalks at the Downtown junction (tucked into both road deck and pad)
		var white_mat := Build.matte(Color(0.76, 0.75, 0.71), 0.80)
		var line_y := 0.148
		var curb_cull := 115.0 if chunk._low_quality else 180.0
		for dir_s: float in [-1.0, 1.0]:
			var cw_off := road_half_w + 1.8
			for stripe_i: int in range(-5, 6):
				var s_off := float(stripe_i) * 1.15
				chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(dir_s * cw_off, line_y, s_off)).scaled_local(Vector3(2.4, 0.028, 0.46)), empty_mats, white_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(s_off, line_y, dir_s * cw_off)).scaled_local(Vector3(0.46, 0.028, 2.4)), empty_mats, white_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

		# Downtown boulevard planters, leafy trees, benches, modern streetlamps & bus shelters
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
		chunk.street_tree_spots.clear()
		chunk.downtown_veg_tree_spots.clear()
		while t_pos < max_t:
			for dir_s: float in [-1.0, 1.0]:
				for side: float in [-1.0, 1.0]:
					for p_idx: int in 2:
						var is_ew := (p_idx == 0)
						var tree_t: float = _door_clear_t(t_pos, dir_s, side) if is_ew else t_pos
						var p_tree := Vector3(dir_s * tree_t, 0.0, side * tree_offset) if is_ew else Vector3(side * tree_offset, 0.0, dir_s * t_pos)
						if chunk._is_prop_spot_valid(p_tree, 3.2, 1.0, chunk._exclusions, TREE_HERO_CLEAR_M):
							chunk.street_tree_spots.append(p_tree)
							var planter_num := chunk.street_tree_spots.size()
							var yaw_t := lamp_rng.randf_range(0.0, TAU)
							var sc_t := lamp_rng.randf_range(0.88, 1.18)
							# Planter keeps its 0.55 top but reaches 0.45 m down: the deferred road carve
							# lowers this verge by up to 0.31 m after the build, so a shallow box floated.
							chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, p_tree + Vector3(0.0, 0.05, 0.0)).scaled_local(Vector3(2.0, 1.0, 2.0)), empty_mats, planter_mat, 115.0 if chunk._low_quality else 180.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
							chunk._push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, p_tree + Vector3(0.0, 0.56, 0.0)).scaled_local(Vector3(1.62, 0.05, 1.62)), empty_mats, soil_mat, 80.0 if chunk._low_quality else 120.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
							# 2026-12-23: leafy trees, as Manhattan has them. The palms belong to South Beach and the Estates.
							if planter_num == 3 or planter_num == 10:
								chunk.downtown_veg_tree_spots.append(Vector3(p_tree.x, yaw_t, p_tree.z))
							else:
								chunk._push_world_prop("urban_tree_broadleaf", Transform3D(Basis(Vector3.UP, yaw_t), p_tree + Vector3(0.0, 0.48, 0.0)).scaled_local(Vector3.ONE * sc_t), 280.0)
							if t_idx % 2 == 1 and not (t_idx == 1 and is_ew):
								# On the walk's paved back strip (10.05-11.10), seat toward the road. They used to
								# stand at lateral 12.65 on bare ground, floating 0.3-0.5 m at the slab's height.
								# city_bench: long axis Z, seat faces local -X, 1.10 m deep.
								var b_lat := side * (WALK_BACK + 0.55)
								var b_along := dir_s * t_pos + 2.8
								if WorldRegistry.Waterfront.active and is_ew and dir_s > 0.0 and side < 0.0:
									b_along = t_pos - 2.8 # off the corner shop's door
								var bench_pos := Vector3(b_along, PAVED_TOP, b_lat) if is_ew else Vector3(b_lat, PAVED_TOP, b_along)
								bench_pos.y = walk_top(chunk, bench_pos)
								var bench_yaw := (-side * PI * 0.5) if is_ew else (0.0 if side > 0.0 else PI)
								if chunk._is_prop_spot_valid(bench_pos, 2.6, 1.0, chunk._exclusions):
									chunk._push_world_prop("city_bench", Transform3D(Basis(Vector3.UP, bench_yaw), bench_pos), 130.0)
					if t_idx == 0:
						var hydrant := Vector3(dir_s * (t_pos - 6.0), 0.24, side * lamp_offset)
						if chunk._is_prop_spot_valid(hydrant, 2.5, 1.0, chunk._exclusions):
							var pipe := LooseStreetProp.new()
							pipe.prop_type = "hydrant"
							hydrant.y = walk_top(chunk, hydrant)
							pipe.position = hydrant
							chunk._gen_root.add_child(pipe)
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
						var lp_ew := Vector3(dir_s * _door_clear_t(t_pos - 12.0, dir_s, side), 0.24, side * lamp_offset)
						lp_ew.y = walk_top(chunk, lp_ew)
						if chunk._is_prop_spot_valid(lp_ew, 2.5, 1.0, chunk._exclusions):
							var ew_yaw := PI if side > 0.0 else 0.0
							chunk._push_world_prop("streetlamp_modern", Transform3D(Basis(Vector3.UP, ew_yaw), lp_ew), 220.0, l_col)
						var lp_ns := Vector3(side * lamp_offset, 0.24, dir_s * (t_pos - 12.0))
						lp_ns.y = walk_top(chunk, lp_ns)
						if chunk._is_prop_spot_valid(lp_ns, 2.5, 1.0, chunk._exclusions):
							var ns_yaw := -PI * 0.5 if side > 0.0 else PI * 0.5
							chunk._push_world_prop("streetlamp_modern", Transform3D(Basis(Vector3.UP, ns_yaw), lp_ns), 220.0, l_col)
					if t_idx == 1:
						build_bus_stop(chunk, dir_s, side, strip)
			t_pos += d_step
			t_idx += 1

		strip.commit(chunk._sidewalks_root, "Sidewalks")
		build_pilot_block(chunk)


# Downtown sidewalk cross sections, in metres from a boulevard centreline (lateral).
# Curb face 7.46-7.70, kerb strip 7.70-8.55, walking lane 8.55-10.05 (pedestrians follow 9.3),
# back strip 10.05-11.10, then open ground. Keep upright props out of the walking lane.
const STOP_T := 59.5            # shelter centre along the EW arm, clear of the t=54 planter
## Downtown preview only: the red-door homes stand behind the north walk of the east arm.
## Usual metres along that arm -> metres clear of their doors (tree, shelter, lamp).
const DOOR_CLEAR_T: Dictionary = {54.0: 56.9, 59.5: 67.2, 72.0: 74.2}
const STOP_DEPTH := 2.96        # city_bus_stop at real scale (4.70 x 2.45 x 2.96)
const STOP_LEN := 4.70
const WALK_BACK := 10.05
const PAVED_TOP := 0.24
const BAY_START := 24.5
const BAY_LEN := 6.5
const PILOT_BAYS := 3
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


static func _door_clear_t(t: float, dir_s: float, side: float) -> float:
	if WorldRegistry.Waterfront.active and dir_s > 0.0 and side < 0.0:
		return float(DOOR_CLEAR_T.get(t, t))
	return t


# City-kit glass shelter at the back of the walk with its own paved pad, so the 2.35 m in
# front of it stays a clear walkway. Opening faces the road.
static func build_bus_stop(chunk: DistrictChunk3D, dir_s: float, side: float, strip: SidewalkStrip) -> void:
	var lateral := WALK_BACK + STOP_DEPTH * 0.5
	var pos := Vector3(dir_s * _door_clear_t(STOP_T, dir_s, side), PAVED_TOP, side * lateral)
	if not chunk._is_prop_spot_valid(pos, 2.5, 1.0, chunk._exclusions):
		return
	var yaw := 0.0 if side < 0.0 else PI  # kit opening faces +Z
	var basis := Basis(Vector3.UP, yaw)
	chunk._push_world_prop("city_bus_stop", Transform3D(basis, pos), 200.0)
	# Paved pad from the sidewalk's back edge to just behind the shelter.
	var pad_depth := (lateral + STOP_DEPTH * 0.5 + 0.35) - 11.1
	# Banked down to the verge behind and at both ends, like the walk it belongs to.
	var out := Vector3.BACK * side
	var pad := PackedVector3Array()
	for lat: float in [0.0, 0.0, 0.0, 0.0, pad_depth, pad_depth + 1.4]:
		pad.append(Vector3(pos.x, PAVED_TOP - (0.7 if lat > pad_depth else 0.0), 0.0) + out * (WALK_BACK_EDGE + lat))
	var rows: Array[PackedVector3Array] = []
	for along: float in [-STOP_LEN * 0.5 - 1.9, -STOP_LEN * 0.5 - 0.5, STOP_LEN * 0.5 + 0.5, STOP_LEN * 0.5 + 1.9]:
		var row := pad.duplicate()
		for i in row.size():
			row[i] += Vector3.RIGHT * along + Vector3.DOWN * (0.7 if absf(along) > STOP_LEN * 0.5 + 1.0 else 0.0)
		rows.append(row)
	# Inside the Downtown plaza the tapered ends are paved like the middle.
	var grass_ends: bool = not WorldRegistry.Waterfront.active
	strip.add([rows[0], rows[1]], out, grass_ends)
	strip.add([rows[1], rows[2]], out)
	strip.add([rows[2], rows[3]], out, grass_ends)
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
		["street_litter_bin", _door_clear_t(STOP_T, 1.0, side) + STOP_LEN * 0.5 + 1.1, 10.45, 0.0, 130.0, PAVED_TOP],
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
	for i: int in PILOT_BAYS + 1:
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


## Collects cross-section rows into one collider and one mesh per district (a surface per
## material), so a district's sidewalks cost a few draws however many stretches they have.
class SidewalkStrip extends RefCounted:
	const SKIRT := 0.8  # solid depth, like the road shells

	var _chunk: DistrictChunk3D
	var _mats: Array  # material per band between two row points; null = solid but not drawn
	var _faces := PackedVector3Array()
	var _tools := {}  # material -> SurfaceTool
	var _terrain: IslandTerrain3D
	var _tints := {}  # vertex -> terrain colour; neighbouring triangles share most of them

	func _init(chunk: DistrictChunk3D, mats: Array) -> void:
		_chunk = chunk
		_mats = mats
		_terrain = chunk.resolve_terrain()
		# The chunk sits under Districts/<district>, not beside the terrain, so its own lookup
		# finds nothing and the verge fell back to pure grass: a second green with a hard seam
		# where it meets the terrain (PC look review 2026-12-22, plaza corner (13, 15)).
		if _terrain == null and not Engine.is_editor_hint():
			_terrain = WorldRegistry.terrain_node as IslandTerrain3D

	## Joins consecutive rows (same point count, ordered from the street outward). `out` points
	## away from the street, so kerb faces turn toward it. `all_verge` draws every band as ground.
	func add(rows: Array, out: Vector3, all_verge := false) -> void:
		var up := Vector3.UP - out * 0.01
		var down := Vector3.DOWN * SKIRT
		var last := (rows[0] as PackedVector3Array).size() - 1
		for i in rows.size() - 1:
			var r0: PackedVector3Array = rows[i]
			var r1: PackedVector3Array = rows[i + 1]
			for k in last:
				var mat: Material = DistrictStreetBuilder.strip_verge() if all_verge else (_mats[k] as Material)
				_quad(r0[k], r1[k], r0[k + 1], r1[k + 1], up, mat)
			_quad(r0[0], r1[0], r0[0] + down, r1[0] + down, -out, null)
			_quad(r0[last], r1[last], r0[last] + down, r1[last] + down, out, null)
			for k in last:
				_quad(r0[k] + down, r1[k] + down, r0[k + 1] + down, r1[k + 1] + down, Vector3.DOWN, null)
		for e: Array in [[rows[0], rows[1]], [rows[-1], rows[-2]]]:
			var r: PackedVector3Array = e[0]
			var away := (r[0] - (e[1] as PackedVector3Array)[0]) * Vector3(1, 0, 1)
			for k in last:
				_quad(r[k], r[k + 1], r[k] + down, r[k + 1] + down, away, null)

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, mat: Material) -> void:
		var tris := PackedVector3Array()
		RoadSpline3D._append_oriented_tri(tris, a, b, c, outward)
		RoadSpline3D._append_oriented_tri(tris, c, b, d, outward)
		_faces.append_array(tris)
		if mat == null or tris.is_empty():
			return
		var ground := mat == DistrictStreetBuilder.strip_verge()
		if not _tools.has(mat):
			var fresh := SurfaceTool.new()
			fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[mat] = fresh
		var st: SurfaceTool = _tools[mat]
		for i in range(0, tris.size(), 3):
			st.set_normal((tris[i + 2] - tris[i]).cross(tris[i + 1] - tris[i]).normalized())
			for j in 3:
				var v := tris[i + j]
				if ground:
					if not _tints.has(v):
						var w := _chunk.to_global(v)
						_tints[v] = _terrain._vertex_color(w.x, w.y, w.z) if _terrain != null else Color(1.0, 0.0, 0.0, 0.0)
					st.set_color(_tints[v])
				st.set_uv(Vector2(v.x, v.z) * 0.1)
				st.add_vertex(v)

	func commit(parent: Node3D, node_name: String) -> void:
		if _faces.is_empty():
			return
		var body := StaticBody3D.new()
		body.name = node_name
		body.collision_layer = PhysicsLayers.STATIC
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(_faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		var mesh := ArrayMesh.new()
		for mat: Material in _tools:
			var st: SurfaceTool = _tools[mat]
			st.index()
			st.generate_tangents()
			st.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		body.add_child(mi)
		parent.add_child(body)
		DistrictStreetBuilder.apply_sidewalk_culling(_chunk, body)
		# The mesh spans the district, and Godot measures culling from its centre.
		mi.visibility_range_end += mesh.get_aabb().size.length() * 0.5
