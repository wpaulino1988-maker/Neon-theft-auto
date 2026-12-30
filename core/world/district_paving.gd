class_name DistrictPaving
extends RefCounted
## City ground from the back of the pavement to the walls. The plaza used to be 18 m tiles, left out
## whole where one corner came near a road, so shops stood in a lawn. Now such a tile is cut into four,
## and again, down to 2.25 m, and only the pieces that really touch a road, water or a slope stay open.

const SMALLEST := 2.25
const LOW_SMALLEST := 4.5
const ROAD_GAP := 1.2 # metres from a road's edge Downtown: a little way in under the raised pavement
const STREET_GAP := 0.7 # elsewhere the paving runs up to the gutter
const SURROUND := 14.0 # and this far round a building that stands beyond the plaza
const TOP := 0.06 # over the ground, like the plaza (DistrictServiceDressing.PLAZA_Y)
const THICK := 0.24
const FLOOR := 0.45 # how deep the solid floor under the slabs is: flat, so road_clearance_audit knows it for no obstacle
const SLOPE := 0.12 # metres per metre: the ground beside a road falls about 5%, a hill takes no slabs
const EDGE := 2.6 # how wide the strip along a road is: wider than the teeth it covers
const LOW_EDGE := 4.8
const PIECE := 3.6
const BITE := 0.12 # an edge strip starts this far in under the asphalt, level with it
const WALK_APRON := 0.3 # beside a footpath the strip is only this wide past the gutter: up to its tiles
const SKIRT := Vector2(1.9, 0.55) # any other open edge slopes down this far out and this far down, gentler than 1 in 3
const NOTCH := 1.7 # a gap to the next piece narrower than this is filled level
enum { OPEN_NOT, OPEN_NOTCH, OPEN_WIDE }
const DEEPEST := 0.45 # where the ground will be cut away deeper than this beside a road, no slab
const WALK := Vector2(2.2, 4.4) # the slab past the end of a footpath, up to where the next strip starts
const TERRACE := {"marina": 3.0, "estates": 2.6} # the coast: a terrace this far out from the walls


## Cuts a rectangle into the slabs that fit. `roads`: {a, b: Vector2, half_w}, in the same metres as the
## rectangle; `height` gives the ground at a Vector2. Slabs under `min_y` or on uneven ground stay out.
static func plan(tile: Rect2, roads: Array[Dictionary], height: Callable, min_y: float, smallest: float, gap := ROAD_GAP) -> Array[Rect2]:
	var near: Array[Dictionary] = []
	var cuts: Array[Dictionary] = []
	var mid := tile.get_center()
	var half := tile.size.length() * 0.5
	for s: Dictionary in roads:
		var off := mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, s["a"], s["b"])) - float(s["half_w"]) - half
		if off < gap:
			near.append(s)
		if off < IslandTerrain3D.CARVE_TRENCH_PAD + IslandTerrain3D.CARVE_BLEND_WIDTH:
			cuts.append(s)
	var out: Array[Rect2] = []
	_cut(tile, near, cuts, height, min_y, smallest, gap, out)
	return out


## How far the ground at a spot (natural height `y`) will be cut away for the roads: the districts are
## built a moment before the terrain does it (IslandTerrain3D._apply_road_carve).
static func cut_depth(roads: Array[Dictionary], at: Vector2, y: float) -> float:
	var deep := 0.0
	for s: Dictionary in roads:
		if not s.has("ya"):
			continue
		var a: Vector2 = s["a"]
		var ab: Vector2 = (s["b"] as Vector2) - a
		var t := clampf((at - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var off := at.distance_to(a + ab * t) - float(s["half_w"]) - IslandTerrain3D.CARVE_TRENCH_PAD
		if off < IslandTerrain3D.CARVE_BLEND_WIDTH:
			var floor_y := lerpf(s["ya"], s["yb"], t) - IslandTerrain3D.CARVE_DEPTH
			deep = maxf(deep, (y - floor_y) * (1.0 - smoothstep(0.0, IslandTerrain3D.CARVE_BLEND_WIDTH, off)))
	return deep


static func _cut(tile: Rect2, near: Array[Dictionary], cuts: Array[Dictionary], height: Callable, min_y: float, smallest: float, gap: float, out: Array[Rect2]) -> void:
	var lie := _lie(tile, height)
	var level := absf(lie.y) <= SLOPE and absf(lie.z) <= SLOPE
	# Reading the ground is what costs here, so stop at the first spot that settles it: a slab needs all
	# nine spots good, a cut only one good and one bad.
	var good := false
	var bad := not level
	for i: int in 9 if level else 0:
		var ix := i / 3
		var iz := i % 3
		var at := tile.position + tile.size * Vector2(ix, iz) * 0.5
		var fits := to_road(near, at) >= gap - 0.001
		if fits:
			var y: float = height.call(at)
			var slab := lie.x + (ix - 1) * 0.5 * tile.size.x * lie.y + (iz - 1) * 0.5 * tile.size.y * lie.z
			fits = absf(y - slab) <= TOP and y >= min_y and cut_depth(cuts, at, y) <= DEEPEST
		if fits:
			good = true
		else:
			bad = true
		if good and bad:
			break
	if not bad:
		out.append(tile)
	elif (good or not level) and minf(tile.size.x, tile.size.y) * 0.5 >= smallest - 0.001:
		for q: Vector2 in [Vector2.ZERO, Vector2(0.5, 0.0), Vector2(0.0, 0.5), Vector2(0.5, 0.5)]:
			_cut(Rect2(tile.position + tile.size * q, tile.size * 0.5), near, cuts, height, min_y, smallest, gap, out)


## How the ground lies under a slab: its height in the middle, and its rise per metre along x and z.
static func _lie(r: Rect2, height: Callable) -> Vector3:
	var a: float = height.call(r.position)
	var b: float = height.call(Vector2(r.end.x, r.position.y))
	var c: float = height.call(Vector2(r.position.x, r.end.y))
	var d: float = height.call(r.end)
	return Vector3((a + b + c + d) * 0.25, (b + d - a - c) * 0.5 / r.size.x, (c + d - a - b) * 0.5 / r.size.y)


## Where a slab goes: a unit box laid on the ground, leaning with it.
static func seat(r: Rect2, height: Callable) -> Transform3D:
	var lie := _lie(r, height)
	return _slab(r.get_center(), lie.x, Vector3(r.size.x, lie.y * r.size.x, 0.0), Vector3(0.0, lie.z * r.size.y, r.size.y), TOP)


static func _slab(mid: Vector2, ground: float, x: Vector3, z: Vector3, top: float) -> Transform3D:
	var up := z.cross(x).normalized()
	return Transform3D(Basis(x, up * THICK, z), Vector3(mid.x, ground + top, mid.y) - up * THICK * 0.5)


## A straight kerb strip along both sides of the roads, wherever `is_paved` says that paving lies
## behind it: the square slabs end in teeth beside a road that doesn't run along them. It starts level
## with the asphalt and ends level with the slabs, so there's no ditch between the two.
static func edge_strips(roads: Array[Dictionary], is_paved: Callable, height: Callable, min_y: float, gap: float, width := EDGE) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var index := RoadsNear.new(roads)
	for s: Dictionary in roads:
		var whole: Vector2 = (s["b"] as Vector2) - (s["a"] as Vector2)
		if whole.length() < 0.5:
			continue
		var pieces := ceili(whole.length() / PIECE)
		var along := whole / pieces
		for side: float in [1.0, -1.0]:
			var away := along.normalized().orthogonal() * side
			for i: int in pieces:
				var from: Vector2 = (s["a"] as Vector2) + along * (i + 0.5) + away * (float(s["half_w"]) + gap)
				if is_paved.call(from + away * (width + 0.6)):
					var deep := width # and on to the slab, if that starts a little further back
					while deep < width + 0.6 and not is_paved.call(from + away * (deep + 0.05)):
						deep += 0.2
					_strip(s, index.at(from), from, along, away * deep, height, min_y, gap, out)
				elif is_paved.call(from + away * (width + 1.2)):
					_strip(s, index.at(from), from, along, away * (width + 1.2), height, min_y, gap, out)
	return out


static func _strip(own: Dictionary, roads: Array[Dictionary], from: Vector2, along: Vector2, deep: Vector2, height: Callable, min_y: float, gap: float, out: Array[Transform3D]) -> void:
	var near: Array[Dictionary] = []
	for o: Dictionary in roads:
		if o != own and to_road([o], from) < deep.length() + along.length():
			near.append(o)
	for p: Vector2 in [from, from + along * 0.5, from - along * 0.5]:
		for w: float in [0.02, 1.0]:
			if to_road(near, p + deep * w) < gap - 0.2 or float(height.call(p + deep * w)) < min_y:
				return
	var x := along * 1.03 # over the next one's end, so a bend leaves no gap
	var front: float = height.call(from)
	var rear: float = height.call(from + deep)
	if own.has("ya"):
		var a: Vector2 = own["a"]
		var ab: Vector2 = (own["b"] as Vector2) - a
		var road := lerpf(own["ya"], own["yb"], clampf((from - a).dot(ab) / ab.length_squared(), 0.0, 1.0))
		if absf(road - front) < DEEPEST:
			from -= deep.normalized() * (gap + BITE)
			deep += deep.normalized() * (gap + BITE)
			front = road - TOP - 0.027 # 12 mm under the asphalt
	var mid := from + deep * 0.5
	var right := Vector3(x.x, float(height.call(mid + x * 0.5)) - float(height.call(mid - x * 0.5)), x.y)
	if own.has("ya"): # along the road it climbs as the road does
		right.y = (float(own["yb"]) - float(own["ya"])) * x.length() / maxf((own["a"] as Vector2).distance_to(own["b"]), 0.01)
	var back := Vector3(deep.x, rear - front, deep.y)
	if back.cross(right).y < 0.0:
		right = -right
	out.append(_slab(mid, (front + rear) * 0.5, right, back, TOP + 0.015))


## Metres from a point to the nearest road's edge.
static func to_road(roads: Array[Dictionary], at: Vector2) -> float:
	var best := INF
	for s: Dictionary in roads:
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, s["a"], s["b"])) - float(s["half_w"]))
	return best


## The top of the paving at a spot (the district's own metres), or -INF where none lies.
static func top_over(chunk: DistrictChunk3D, at: Vector2) -> float:
	for i: int in chunk.paved.size():
		var r := chunk.paved[i]
		if r.has_point(at):
			var lie := chunk.paved_lie[i]
			var off := at - r.get_center()
			return lie.x + lie.y * off.x + lie.z * off.y + TOP - chunk.global_position.y
	return -INF


## Paves a rectangle of a district (its own metres). Returns how many slabs it took.
static func fill(chunk: DistrictChunk3D, tile: Rect2, min_y: float, mat: Material) -> int:
	var zero := Vector2(chunk.global_position.x, chunk.global_position.z)
	var ground := _ground(chunk)
	var slabs := plan(Rect2(tile.position + zero, tile.size), chunk._road_segments, ground, min_y, LOW_SMALLEST if chunk._low_quality else SMALLEST, ROAD_GAP if chunk.district_id == "downtown" else STREET_GAP)
	var laid: Array[Rect2] = []
	var done := chunk.paved.filter(func(r: Rect2) -> bool: return r.intersects(tile))
	for s: Rect2 in slabs:
		var mid := s.get_center()
		if done.any(func(r: Rect2) -> bool: return r.has_point(mid - zero)):
			continue
		if not chunk._is_clear_of_airfield(Vector3(mid.x - zero.x, 0.0, mid.y - zero.y), s.size.length() * 0.5 + 6.0):
			continue
		var seat_ := seat(s, ground)
		_lay(chunk, seat_, mat)
		_floor(chunk, seat_)
		laid.append(Rect2(s.position - zero, s.size))
		chunk.paved_lie.append(_lie(s, ground))
	chunk.paved.append_array(laid)
	return laid.size()


## The ground of a district, each spot worked out once: neighbouring slabs share corners. Only for one
## call, as the terrain is cut for the roads later.
static func _ground(chunk: DistrictChunk3D) -> Callable:
	var seen := {}
	# The game's one terrain, asked straight away: sample_world_terrain_y looks it up for every spot.
	var terrain: IslandTerrain3D = null
	if not Engine.is_editor_hint() and WorldRegistry.terrain_node is IslandTerrain3D:
		terrain = WorldRegistry.terrain_node
	return func(at: Vector2) -> float:
		var y: Variant = seen.get(at)
		if y == null:
			y = terrain.sample_height(at.x, at.y) if terrain != null else chunk.sample_world_terrain_y(at.x, at.y)
			seen[at] = y
		return y


## Solid ground under a slab. The districts are built before the terrain is cut away beside the roads,
## and its mesh is coarse, so the ground you'd stand on is up to 0.4 m lower than the paving.
static func _floor(chunk: DistrictChunk3D, seat_: Transform3D) -> void:
	var size := seat_.basis.get_scale()
	var flat := seat_.basis.orthonormalized()
	var top := seat_.origin + flat.y * size.y * 0.5
	chunk._push_batch_box_collider(Transform3D(flat, top - flat.y * FLOOR * 0.5 - chunk.global_position), Vector3(size.x, FLOOR, size.z))


static func _lay(chunk: DistrictChunk3D, seat_: Transform3D, mat: Material) -> void:
	# Clip the ground at the camera far plane. A range from the batch centre
	# exposes several blocks of grass at once in flight, even directly below us.
	chunk._push_batch_mesh(DistrictBatchHelper.get_unit_box_mesh(), seat_.translated(-chunk.global_position), [] as Array[Material], mat, 0.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


## How far paving reaches round the buildings of an area: the city's own for towers and blocks that
## stand beyond the plaza, a terrace on the coast, nothing where houses have lawns.
static func reach_of(style: String) -> float:
	return float(TERRACE.get(style, SURROUND if style in ["downtown", "midtown", "neon", "civic"] else 0.0))


## Paving round the buildings themselves, once they stand.
static func surround(chunk: DistrictChunk3D) -> void:
	var style := chunk.architectural_style
	var reach := reach_of(style)
	if reach <= 0.0:
		return
	var coast := TERRACE.has(style)
	for r: Rect2 in chunk.building_rects:
		fill(chunk, r.grow(reach), 0.85 if coast else 1.15, Build.terrace_mat(StringName(style)) if coast else Build.plaza_mat())
	_edge(chunk, coast)


## The roads near a spot, quick to ask: a district knows several hundred pieces of road.
class RoadsNear:
	const CELL := 16.0
	const REACH := 24.0 # a road whose edge is further off isn't in the answer
	var _cells := {}
	var _none: Array[Dictionary] = []

	func _init(roads: Array[Dictionary]) -> void:
		for s: Dictionary in roads:
			var r := Rect2(s["a"], Vector2.ZERO).expand(s["b"]).grow(float(s["half_w"]) + REACH)
			for x: int in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
				for y: int in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
					if not _cells.has(Vector2i(x, y)):
						_cells[Vector2i(x, y)] = [] as Array[Dictionary]
					(_cells[Vector2i(x, y)] as Array[Dictionary]).append(s)

	func at(spot: Vector2) -> Array[Dictionary]:
		return _cells.get(Vector2i((spot / CELL).floor()), _none)


## A district's own footpaths, quick to ask: does one run near this spot? It is the paving's edge there.
class Walks:
	const CELL := 8.0
	var _cells := {}

	func _init(paths: Array[PackedVector3Array]) -> void:
		for path: PackedVector3Array in paths:
			for i: int in path.size() - 1:
				var a := Vector2(path[i].x, path[i].z)
				var b := Vector2(path[i + 1].x, path[i + 1].z)
				var r := Rect2(a, Vector2.ZERO).expand(b).grow(LOW_EDGE + 1.0)
				for x: int in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
					for y: int in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
						(_cells.get_or_add(Vector2i(x, y), []) as Array).append([a, b - a])

	## `past_end`: also just beyond its end.
	func near(at: Vector2, reach: float, past_end := true) -> bool:
		for w: Array in _cells.get(Vector2i((at / CELL).floor()), []):
			var ab: Vector2 = w[1]
			var t := (at - (w[0] as Vector2)).dot(ab) / maxf(ab.length_squared(), 0.0001)
			if (past_end or (t >= 0.0 and t <= 1.0)) and at.distance_to((w[0] as Vector2) + ab * clampf(t, 0.0, 1.0)) < reach:
				return true
		return false


## Everything the paving lies on, quick to ask: which spots does it cover?
class Cover:
	const CELL := 4.0
	var _rects := {}
	var _pieces := {}

	func add(r: Rect2) -> void:
		_put(_rects, r, r)

	func add_piece(t: Transform3D) -> void:
		var half := Vector2(absf(t.basis.x.x) + absf(t.basis.z.x), absf(t.basis.x.z) + absf(t.basis.z.z)) * 0.5
		_put(_pieces, Rect2(Vector2(t.origin.x, t.origin.z) - half, half * 2.0), t.affine_inverse())

	func _put(cells: Dictionary, r: Rect2, what: Variant) -> void:
		for x: int in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			for y: int in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
				(cells.get_or_add(Vector2i(x, y), []) as Array).append(what)

	func slab_at(at: Vector2) -> bool:
		for r: Rect2 in _rects.get(Vector2i((at / CELL).floor()), []):
			if r.has_point(at):
				return true
		return false

	func has(at: Vector2) -> bool:
		if slab_at(at):
			return true
		for inv: Transform3D in _pieces.get(Vector2i((at / CELL).floor()), []):
			var p := inv * Vector3(at.x, 0.0, at.y)
			var up := inv.basis.y # straight up through the piece, however it leans
			p -= up * (p.y / up.y)
			if absf(p.x) <= 0.5 and absf(p.z) <= 0.5:
				return true
		return false


## The paving's rim: strips up to the roads, and a slope down wherever else the ground will lie lower.
static func _edge(chunk: DistrictChunk3D, coast: bool) -> void:
	var zero := Vector2(chunk.global_position.x, chunk.global_position.z)
	var roads := chunk._road_segments
	var ground := _ground(chunk)
	var mat: Material = Build.terrace_mat(StringName(chunk.architectural_style)) if coast else Build.plaza_mat()
	var index := RoadsNear.new(roads)
	var walks := Walks.new(chunk.footpaths)
	var cover := Cover.new()
	for r: Rect2 in chunk.paved:
		cover.add(Rect2(r.position + zero, r.size))
	var pieces: Array[Transform3D] = []
	var raised := chunk.district_id == "downtown"
	if not coast:
		var wide := LOW_EDGE if chunk._low_quality else EDGE
		# Beyond the raised kerb's end ramp the plaza continues. Bring its
		# edge strip all the way to the asphalt beside the narrower walk filler.
		pieces = edge_strips(roads, func(at: Vector2) -> bool: return cover.slab_at(at) and not walks.near(at, wide + 1.0, not raised), ground, 1.15, STREET_GAP, wide)
		if chunk._low_quality: # nearer to a footpath than its wide strip fits
			pieces.append_array(edge_strips(roads, func(at: Vector2) -> bool: return cover.slab_at(at) and walks.near(at, wide + 1.0, not raised) and not walks.near(at, EDGE + 1.0, not raised), ground, 1.15, STREET_GAP, EDGE))
		pieces.append_array(walk_ends(chunk.footpaths, pieces, roads, ground, 1.15))
		if not raised:
			pieces.append_array(edge_strips(roads, func(at: Vector2) -> bool: return cover.slab_at(at) and walks.near(at, 1.2), ground, 1.15, STREET_GAP, WALK_APRON))
		for t: Transform3D in pieces:
			cover.add_piece(t)
	var open := func(at: Vector2) -> bool: return not cover.has(at) and not walks.near(at, 1.2, false)
	var cut_to := IslandTerrain3D.CARVE_TRENCH_PAD + IslandTerrain3D.CARVE_BLEND_WIDTH + 8.0 # and one cell of the terrain's mesh
	var lower := func(at: Vector2, top: float) -> bool:
		if to_road(index.at(at), at) < cut_to or absf(float(ground.call(at)) - top) > 0.02: # the ground last, it costs most
			return true
		for way: Vector2 in [Vector2(7.0, 0.0), Vector2(-7.0, 0.0), Vector2(0.0, 7.0), Vector2(0.0, -7.0)]:
			if absf(float(ground.call(at + way)) - top) > 0.08:
				return true
		return false
	for t: Transform3D in pieces.duplicate():
		pieces.append_array(end_skirts(t, open, lower))
	for kind: int in [OPEN_NOTCH, OPEN_WIDE]: # the narrow gaps first: what is filled needs no slope
		for i: int in chunk.paved.size():
			var slab := chunk.paved[i]
			# Past the sidewalk arms, the outer plaza meets slanted kerb strips.
			# Run a gentler bank under those strips so a wheel crosses the seam
			# without dropping into a narrow groove first.
			var far_corner := slab.get_center().abs() + slab.size * 0.5
			var rim := raised and maxf(far_corner.x, far_corner.y) > chunk.district_radius * 0.74
			var reach := Vector2(2.5, SKIRT.y) if rim else SKIRT
			var more := skirts(Rect2(slab.position + zero, slab.size), chunk.paved_lie[i], open, lower, kind, reach)
			pieces.append_array(more)
			if kind == OPEN_NOTCH:
				for t: Transform3D in more:
					cover.add_piece(t)
				for t: Transform3D in more:
					pieces.append_array(end_skirts(t, open, lower))
					var front := t * Vector3(0.0, 0.5, 0.5)
					var way := Vector2(t.basis.z.x, t.basis.z.z).normalized()
					for w: float in [-0.35, 0.0, 0.35]: # it may meet the next piece for a part of its width only
						var at := Vector2(front.x, front.z) + Vector2(t.basis.x.x, t.basis.x.z) * w + way * 0.3
						if open.call(at) and lower.call(at, front.y - TOP):
							pieces.append(_skirt(front, t.basis.x, way, SKIRT))
							break
	for t: Transform3D in pieces:
		_lay(chunk, t, mat)
		_floor(chunk, t)


## Sloping pieces along the open sides of a slab, where the ground beside it will be lower: cut away for
## a road, or on a hillside, which the terrain's coarse mesh rounds off.
static func skirts(r: Rect2, lie: Vector3, open: Callable, lower: Callable, kind: int, reach := SKIRT) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var hill := maxf(absf(lie.y), absf(lie.z)) > 0.02
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var along := Vector2(absf(way.y), absf(way.x))
		var side := r.size.dot(along)
		var from := way * r.size * 0.5 - along * side * 0.5 # from the slab's middle
		var n := maxi(2, roundi(side / 1.2))
		var over := 0.15 * n / side # past the slab's corner; inside it a run goes on to the next sample
		var run := 0
		var was := OPEN_NOT
		for i: int in n + 1:
			var at := from + along * side * (i + 0.5) / n
			var is_ := OPEN_NOT
			if i < n:
				var spot := r.get_center() + at
				if open.call(spot + way * 0.3):
					is_ = OPEN_WIDE if open.call(spot + way * NOTCH) else OPEN_NOTCH
				elif open.call(spot + way * 0.08): # a crack
					is_ = OPEN_NOTCH
				if is_ == kind and not hill and not lower.call(spot + way * 0.9, lie.x + lie.y * at.x + lie.z * at.y):
					is_ = OPEN_NOT
			if is_ != kind:
				is_ = OPEN_NOT
			if is_ != was and run > 0:
				var first := i - run - (0.5 if i > run else over)
				var last := i + (0.5 if i < n else over)
				var mid := from + along * side * (first + last) * 0.5 / n
				var top := Vector3(r.get_center().x + mid.x, lie.x + lie.y * mid.x + lie.z * mid.y + TOP, r.get_center().y + mid.y)
				out.append(_skirt(top, Vector3(along.x, lie.y * along.x + lie.z * along.y, along.y) * side * (last - first) / n, way, reach if was == OPEN_WIDE else Vector2(NOTCH, 0.0)))
				run = 0
			run = run + 1 if is_ != OPEN_NOT else 0
			was = is_
	if kind != OPEN_WIDE:
		return out
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: # a fan where two slopes leave a gap
		var off := r.size * corner * 0.5
		var spot := r.get_center() + off
		var a := Vector2(corner.x, 0.0)
		var b := Vector2(0.0, corner.y)
		var y := lie.x + lie.y * off.x + lie.z * off.y
		if open.call(spot + a * 0.3 - b * 0.2) and open.call(spot + b * 0.3 - a * 0.2) and open.call(spot + corner * 0.25) and open.call(spot + corner * 0.9) and lower.call(spot + corner * 0.6, y):
			for turn: float in [PI / 6.0, PI / 3.0]:
				var way := a * cos(turn) + b * sin(turn)
				out.append(_skirt(Vector3(spot.x, y + TOP, spot.y), Vector3(-way.y, 0.0, way.x), way, reach))
	return out


## The same past both ends of a kerb strip.
static func end_skirts(strip: Transform3D, open: Callable, lower: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for end: float in [-0.5, 0.5]:
		var top := strip * Vector3(end, 0.5, 0.0)
		var way := Vector2(strip.basis.x.x, strip.basis.x.z).normalized() * signf(end)
		var at := Vector2(top.x, top.z)
		if lower.call(at + way * 0.9, top.y - TOP) and open.call(at + way * 0.3):
			out.append(_skirt(top, strip.basis.z, way, SKIRT))
	return out


static func _skirt(edge: Vector3, along: Vector3, way: Vector2, reach: Vector2) -> Transform3D:
	var down := Vector3(way.x * reach.x, -reach.y, way.y * reach.x)
	return _slab(Vector2(edge.x, edge.z) + way * reach.x * 0.5, edge.y - reach.y * 0.5, -along if down.cross(along).y < 0.0 else along, down, 0.0)


## The strips keep clear of the footpaths, so between a path's end and a strip that goes on from there
## (one of `strips`) there was a pit: a slab fills it.
static func walk_ends(paths: Array[PackedVector3Array], strips: Array[Transform3D], roads: Array[Dictionary], height: Callable, min_y: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for path: PackedVector3Array in paths:
		for e: Array in [[path[0], path[1]], [path[-1], path[-2]]]:
			var end := Vector2((e[0] as Vector3).x, (e[0] as Vector3).z)
			var on := (end - Vector2((e[1] as Vector3).x, (e[1] as Vector3).z)).normalized() * WALK.y
			var across := on.normalized().orthogonal() * WALK.x
			var far := Vector3(end.x + on.x, 0.0, end.y + on.y)
			var free := strips.any(func(t: Transform3D) -> bool:
				var at := t.affine_inverse() * Vector3(far.x, t.origin.y, far.z)
				return absf(at.x) <= 0.5 and absf(at.z) <= 0.5)
			for p: Vector2 in [end + on, end + on + across * 0.5, end + on - across * 0.5, end + on * 0.5]:
				free = free and to_road(roads, p) > STREET_GAP - 0.2 and float(height.call(p)) > min_y
			if free:
				_strip({}, [] as Array[Dictionary], end, across, on, height, min_y, STREET_GAP, out)
	return out
