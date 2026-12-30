class_name RailOpenings
extends RefCounted
## Where a drop rail must stay open (road plan 2026-12-22, Task 3): only where something
## drivable really carries on past the edge, not in a whole circle round each junction.
## `areas` = {roads: Array[{node: Node, pts: PackedVector3Array, hw: float}], pads:
## Array[PackedVector3Array], drives: Array[PackedVector3Array]}, all in world space. Pads and
## driveways are closed outlines (their y is the deck height).

## A rail stops this far short of anything drivable beyond its edge (the mouth's flare).
const MOUTH_PAD_M := 1.5
## Probes this far out from the asphalt edge decide whether the edge is a mouth.
const PROBE_OUT_M: Array[float] = [1.0, 2.5]
## Another road counts only within this height of the edge (not a bridge overhead or below).
const SAME_LEVEL_M := 3.0
## A rail keeps this far from the centre line of any turn through a junction (half a bus plus
## a margin), so it never pinches turning traffic.
const LANE_CLEAR_M := 1.6
const TURN_REACH_M := 45.0 ## a junction's turns lie within this of its centre
## How far inside another road's asphalt a rail spot may lie before it counts as overlapping.
const OVERLAP_INSET_M := 0.3


## True when, seen from asphalt edge point `edge` looking out along `out_dir`, a road other
## than `skip_road`, a junction pad (when `with_pads`) or a driveway carries on beyond the edge.
## A road counts only where a probe lands on its asphalt: a road that merely continues this one
## end to end (same width, same line) never opens the rail beside it. Probes MOUTH_PAD_M either
## side along the edge give the mouth its flare.
static func is_open(edge: Vector3, out_dir: Vector3, areas: Dictionary, skip_road: Node = null, with_pads := true) -> bool:
	if near_turn(edge, areas):
		return true
	var along := out_dir.cross(Vector3.UP).normalized()
	# A rail spot more than OVERLAP_INSET_M inside another road's asphalt (where two roads
	# overlap at a joint) opens too; DropRailBuilder closes the joint with a short rail outside.
	if on_other_road(edge, edge.y, areas, skip_road, Vector3.ZERO, OVERLAP_INSET_M):
		return true
	for k: float in PROBE_OUT_M:
		for s: float in [0.0, -MOUTH_PAD_M, MOUTH_PAD_M]:
			var p := edge + out_dir * k + along * s
			if on_other_road(p, edge.y, areas, skip_road, along):
				return true
		var c := edge + out_dir * k
		if (with_pads and in_outline(c, edge.y, near_outlines(c, areas, "pads"))) \
				or in_outline(c, edge.y, near_outlines(c, areas, "drives")):
			return true
	return false


## A road running within this angle of the edge continues it (a bend or a joint), it does not
## branch off it, so it never opens the rail.
const CONTINUE_DOT := 0.7 # cos 45 degrees

## Pieces of road by square, so a spot asks only those that can reach it. In each square a flat
## [road, first point, ...] list, in the order of `roads`. Leaves out no piece whose box, grown by
## its half width, holds the spot. Pads, driveways and turns go by square the same way.
const CELL := 32.0
const CELL_SLACK := 1.0 # more than any negative `inset` widens a road, plus rounding

static func index_roads(areas: Dictionary) -> void:
	var cells := {}
	for r: Dictionary in areas.get("roads", []) as Array:
		var pts: PackedVector3Array = r["pts"]
		var reach := float(r["hw"]) + CELL_SLACK
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			for x in range(floori((minf(a.x, b.x) - reach) / CELL), floori((maxf(a.x, b.x) + reach) / CELL) + 1):
				for z in range(floori((minf(a.z, b.z) - reach) / CELL), floori((maxf(a.z, b.z) + reach) / CELL) + 1):
					(cells.get_or_add(Vector2i(x, z), []) as Array).append_array([r, i])
	areas["road_cells"] = cells
	for key: String in ["pads", "drives"]:
		var by_cell := {}
		for o: PackedVector3Array in areas.get(key, []) as Array:
			if not o.is_empty():
				var box := Rect2(o[0].x, o[0].z, 0.0, 0.0)
				for v in o:
					box = box.expand(Vector2(v.x, v.z))
				_note(by_cell, box.grow(MOUTH_PAD_M + CELL_SLACK), o)
		areas[key + "_cells"] = by_cell
	var turns := {}
	for t: Dictionary in areas.get("turns", []) as Array:
		var c: Vector3 = t["centre"]
		_note(turns, Rect2(c.x, c.z, 0.0, 0.0).grow(TURN_REACH_M + CELL_SLACK), t)
	areas["turns_cells"] = turns


static func _note(cells: Dictionary, box: Rect2, what: Variant) -> void:
	for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for z in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			(cells.get_or_add(Vector2i(x, z), []) as Array).append(what)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## The pads, driveways or turns (`key`) that can reach p: all of them when nothing is indexed.
static func near_outlines(p: Vector3, areas: Dictionary, key: String) -> Array:
	if areas.has(key + "_cells"):
		return (areas[key + "_cells"] as Dictionary).get(_cell(p), []) as Array
	return areas.get(key, []) as Array


## True when p is on the asphalt of a road other than `skip_road`, at about `level_y`, and that
## road crosses the edge direction `along` (when given) rather than running with it.
static func on_other_road(p: Vector3, level_y: float, areas: Dictionary, skip_road: Node, along := Vector3.ZERO, inset := 0.0) -> bool:
	if areas.has("road_cells") and inset > -CELL_SLACK * 0.5:
		var near: Array = (areas["road_cells"] as Dictionary).get(_cell(p), [])
		for k in range(0, near.size(), 2):
			var r: Dictionary = near[k]
			if r["node"] != skip_road and _on_piece(p, level_y, r["pts"], near[k + 1], float(r["hw"]) - inset, along):
				return true
		return false
	for r: Dictionary in areas.get("roads", []) as Array:
		if r["node"] == skip_road:
			continue
		var pts: PackedVector3Array = r["pts"]
		var reach := float(r["hw"]) - inset
		var lo: Vector2 = r.get("lo", Vector2(-INF, -INF))
		var hi: Vector2 = r.get("hi", Vector2(INF, INF))
		if p.x < lo.x - reach or p.x > hi.x + reach or p.z < lo.y - reach or p.z > hi.y + reach:
			continue
		for i in range(pts.size() - 1):
			if _on_piece(p, level_y, pts, i, reach, along):
				return true
	return false


static func _on_piece(p: Vector3, level_y: float, pts: PackedVector3Array, i: int, reach: float, along: Vector3) -> bool:
	var a := pts[i]
	var b := pts[i + 1]
	# Cheap reject on the segment's box before the distance.
	if p.x < minf(a.x, b.x) - reach or p.x > maxf(a.x, b.x) + reach \
			or p.z < minf(a.z, b.z) - reach or p.z > maxf(a.z, b.z) + reach:
		return false
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var t := 0.0
	if ab.length_squared() > 0.0001:
		t = Vector2(p.x - a.x, p.z - a.z).dot(ab) / ab.length_squared()
	# Past a road's very ends its rounded cap is not asphalt: a road that continues
	# this one end to end must not open the rail beside the joint.
	if (i == 0 and t < 0.0) or (i == pts.size() - 2 and t > 1.0):
		return false
	t = clampf(t, 0.0, 1.0)
	if along != Vector3.ZERO and ab.length_squared() > 0.0001 \
			and absf(ab.normalized().dot(Vector2(along.x, along.z).normalized())) > CONTINUE_DOT:
		return false
	var q := a.lerp(b, t)
	return Vector2(p.x - q.x, p.z - q.z).length() <= reach and absf(q.y - level_y) <= SAME_LEVEL_M


## True when p lies inside one of the closed outlines, or within MOUTH_PAD_M of it, at about
## the same level.
static func in_outline(p: Vector3, level_y: float, outlines: Array) -> bool:
	var p2 := Vector2(p.x, p.z)
	for o: PackedVector3Array in outlines:
		if o.size() < 3 or absf(o[0].y - level_y) > SAME_LEVEL_M:
			continue
		var poly := PackedVector2Array()
		for v in o:
			poly.append(Vector2(v.x, v.z))
		if Geometry2D.is_point_in_polygon(p2, poly):
			return true
		for i in poly.size():
			var c := Geometry2D.get_closest_point_to_segment(p2, poly[i], poly[(i + 1) % poly.size()])
			if p2.distance_to(c) <= MOUTH_PAD_M:
				return true
	return false


## True when p is within LANE_CLEAR_M of a turn path through a nearby junction
## (`areas.turns` = Array[{centre: Vector3, paths: Array[PackedVector3Array]}]).
static func near_turn(p: Vector3, areas: Dictionary, key := "turns") -> bool:
	for t: Dictionary in near_outlines(p, areas, key):
		var c: Vector3 = t["centre"]
		if Vector2(c.x - p.x, c.z - p.z).length() > TURN_REACH_M or absf(c.y - p.y) > 8.0:
			continue
		for path: PackedVector3Array in t["paths"] as Array:
			for k in range(path.size() - 1):
				var q := Geometry3D.get_closest_point_to_segment(p, path[k], path[k + 1])
				if Vector2(q.x - p.x, q.z - p.z).length() < LANE_CLEAR_M:
					return true
	return false


## p moved out along `out_dir` until it is off every road's asphalt (a pad's straight corner edge
## can cut a little inside a curving road's edge at its ends).
static func push_off_roads(p: Vector3, out_dir: Vector3, areas: Dictionary) -> Vector3:
	var q := p
	var cells: Dictionary = areas.get("road_cells", {})
	var square := _cell(p)
	var near: Array = cells.get(square, [])
	if not cells.is_empty():
		for _pass in 3:
			var moved := false
			for k in range(0, near.size(), 2):
				var r: Dictionary = near[k]
				var to := _off_piece(q, out_dir, r["pts"], near[k + 1], float(r["hw"]))
				if to != q:
					q = to
					moved = true
					if _cell(q) != square: # other pieces count here: start again with every road
						return _push_off_all(p, out_dir, areas)
			if not moved:
				break
		return q
	return _push_off_all(p, out_dir, areas)


static func _push_off_all(p: Vector3, out_dir: Vector3, areas: Dictionary) -> Vector3:
	var q := p
	for _pass in 3:
		var from := q
		for r: Dictionary in areas.get("roads", []) as Array:
			var pts: PackedVector3Array = r["pts"]
			for i in range(pts.size() - 1):
				q = _off_piece(q, out_dir, pts, i, float(r["hw"]))
		if q == from:
			break
	return q


static func _off_piece(q: Vector3, out_dir: Vector3, pts: PackedVector3Array, i: int, hw: float) -> Vector3:
	var c := Geometry3D.get_closest_point_to_segment(q, pts[i], pts[i + 1])
	var d := Vector2(c.x - q.x, c.z - q.z).length()
	if d < hw and absf(c.y - q.y) <= SAME_LEVEL_M:
		return q + out_dir * (hw - d + 0.05)
	return q
