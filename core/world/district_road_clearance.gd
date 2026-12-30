class_name DistrictRoadClearance
extends RefCounted
## Road, junction, airfield, district-lane, dry-land, and building/prop placement
## clearance queries extracted from DistrictChunk3D.


## The road pieces of the district asked about last, in groups with a box round each, so a spot
## measures only the groups that can hold its nearest piece. Same answer as measuring them all.
const GROUP := 8
const SLACK_M := 0.01 # float rounding
static var _of: Array[Dictionary] = []
static var _first := {}
static var _last := {}
static var _count := 0
static var _from := PackedVector2Array()
static var _to := PackedVector2Array()
static var _half := PackedFloat64Array()
static var _boxes: Array[Rect2] = [] # each grown by its widest road


static func dist_to_road_edge(chunk: DistrictChunk3D, local_pos: Vector3) -> float:
	var segs := chunk._road_segments
	if segs.is_empty():
		return INF
	# A rebuilt district fills the same list with new pieces.
	if not is_same(segs, _of) or segs.size() != _count or not is_same(segs[0], _first) or not is_same(segs[-1], _last):
		_group(segs)
	var p := Vector2(chunk.global_position.x + local_pos.x, chunk.global_position.z + local_pos.z)
	var best := INF
	for g in _boxes.size():
		var box := _boxes[g]
		var end := box.end
		var dx := maxf(maxf(box.position.x - p.x, p.x - end.x), 0.0)
		var dy := maxf(maxf(box.position.y - p.y, p.y - end.y), 0.0)
		var far := best + SLACK_M
		if (dx > 0.0 or dy > 0.0) and (far <= 0.0 or dx * dx + dy * dy > far * far):
			continue
		for i in range(g * GROUP, mini((g + 1) * GROUP, _count)):
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, _from[i], _to[i])) - _half[i]
			if d < best:
				best = d
	return best


static func _group(segs: Array[Dictionary]) -> void:
	_of = segs
	_first = segs[0]
	_last = segs[-1]
	_count = segs.size()
	_from.clear()
	_to.clear()
	_half.clear()
	_boxes.clear()
	for i in _count:
		var a: Vector2 = segs[i]["a"]
		var b: Vector2 = segs[i]["b"]
		var half := float(segs[i]["half_w"])
		_from.append(a)
		_to.append(b)
		_half.append(half)
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(half)
		if i % GROUP == 0:
			_boxes.append(box)
		else:
			_boxes[-1] = _boxes[-1].merge(box)


static func is_clear_of_roads(chunk: DistrictChunk3D, local_pos: Vector3, margin_from_edge: float) -> bool:
	if not chunk._road_segments.is_empty():
		return dist_to_road_edge(chunk, local_pos) >= margin_from_edge
	if not Engine.is_editor_hint():
		var wr: Node = chunk.get_node_or_null("/root/WorldRegistry")
		if wr != null:
			var wpt := chunk.global_position + Vector3(local_pos.x, chunk.sample_local_terrain_y(local_pos.x, local_pos.z), local_pos.z)
			return not bool(wr.call("is_point_on_road", wpt, margin_from_edge))
	return true


static func is_clear_of_junctions(chunk: DistrictChunk3D, local_pos: Vector3, radius: float) -> bool:
	if chunk._junction_positions.is_empty():
		return true
	var p := Vector2(chunk.global_position.x + local_pos.x, chunk.global_position.z + local_pos.z)
	var r_sq := radius * radius
	for j2: Vector2 in chunk._junction_positions:
		if p.distance_squared_to(j2) < r_sq:
			return false
	return true


static func is_clear_of_airfield(chunk: DistrictChunk3D, local_pos: Vector3, pad: float) -> bool:
	if chunk._airfield_rects.is_empty():
		return true
	var p := Vector2(chunk.global_position.x + local_pos.x, chunk.global_position.z + local_pos.z)
	for rect: Rect2 in chunk._airfield_rects:
		if rect.grow(pad).has_point(p):
			return false
	return true


static func is_clear_of_district_lanes(chunk: DistrictChunk3D, local_pos: Vector3, half_extent: float) -> bool:
	if chunk.architectural_style == "highlands" or chunk.architectural_style == "airfield":
		return true
	# Keep district_descs backup traffic corridors (±6.5m) unobstructed by solid buildings/props.
	var clear := 6.5 + half_extent
	return absf(local_pos.x) >= clear and absf(local_pos.z) >= clear


static func is_building_site_valid(chunk: DistrictChunk3D, local_pos: Vector3, w: float, d: float, min_world_y: float) -> bool:
	var wx := chunk.global_position.x + local_pos.x
	var wz := chunk.global_position.z + local_pos.z
	var hw := w * 0.5
	var hd := d * 0.5
	var h_c := chunk.sample_world_terrain_y(wx, wz)
	if h_c < min_world_y:
		return false
	var h_min := h_c
	var h_max := h_c
	for sx: float in [-hw, hw]:
		for sz: float in [-hd, hd]:
			var h_corner := chunk.sample_world_terrain_y(wx + sx, wz + sz)
			if h_corner < min_world_y:
				return false
			h_min = minf(h_min, h_corner)
			h_max = maxf(h_max, h_corner)
	return (h_max - h_min) <= 2.2


static func is_prop_spot_valid(chunk: DistrictChunk3D, local_pos: Vector3, road_margin: float, min_world_y: float, exclusions: Array[Vector3], excl_override: float = -1.0) -> bool:
	if excl_override >= 0.0:
		for ex in exclusions:
			if local_pos.distance_to(ex) < excl_override:
				return false
	elif chunk._is_excluded(local_pos, exclusions):
		return false
	if not is_clear_of_roads(chunk, local_pos, road_margin):
		return false
	if not is_clear_of_airfield(chunk, local_pos, 10.0):
		return false
	if not chunk._is_on_dry_land(local_pos, min_world_y):
		return false
	return true


static func point_hits_arterials(p: Vector2, segs: Array[Dictionary], extra_r: float) -> bool:
	for s: Dictionary in segs:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		var rr := float(s["r"]) + extra_r
		if p.distance_squared_to(closest) <= rr * rr:
			return true
	return false
