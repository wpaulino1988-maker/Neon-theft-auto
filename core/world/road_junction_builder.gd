class_name RoadJunctionBuilder
extends Node3D

## Builds welded asphalt junction pads, Layer 2 STATIC asphalt colliders, and
## crisp white stop-line quads for every multi-branch RoadNode (Gate 3A).
## Uses exact cached trimmed (v_left, v_right) boundary vertices when supplied
## by RoadSpline3D so Jolt GEVP wheels never hit seam "ghost bumps".

const PAD_Y_BIAS: float = 0.008
const COLLIDER_Y_OFFSET: float = -PAD_Y_BIAS
const DECK_THICKNESS_M: float = 0.8
const FLANGE_WIDTH_M: float = 1.6
const FLANGE_DROP_M: float = 0.65
const STOP_LINE_WIDTH_M: float = 0.48
const STOP_LINE_Y_BIAS: float = 0.018
const STOP_LINE_PAD_OFFSET_M: float = 0.35
const STOP_LINE_CW_GAP_M: float = 0.75
const DOWNTOWN_CW_OUTER_M: float = 10.5 # road_half_w (7.5) + cw_off (1.8) + half bar (1.2)
const STOP_LINE_CURB_INSET_M: float = 0.35
const STOP_LINE_CENTER_INSET_M: float = 0.22
const MIN_APRON_NORMAL_Y: float = 0.85
## A corner edge whose ground lies further below than the flange reaches gets a wider, visible
## slope down to the ground instead (junction aprons above the next road's falling shoulder).
const DEEP_FLANGE_SLOPE: float = 0.5 # metres down per metre out
const DEEP_FLANGE_MAX_W: float = 4.0
const DEEP_FLANGE_SINK_M: float = 0.05 # the foot tucks just under the ground

var _stop_line_mat: StandardMaterial3D = null
## Outline of every pad (road plan 2026-12-22, Task 3): node id -> ring of {pos: Vector3,
## eid: StringName}, sorted around the node. Two neighbours with the same eid are that road's
## mouth; any other neighbour pair is a corner edge of the pad, which can need a drop rail.
var pad_rings: Dictionary = {}
## Inner-corner asphalt at sharp two-road joints (world-space triangles), so a turning car's
## path stays on asphalt. DropRailBuilder treats them as pad area.
var fillet_outlines: Array[PackedVector3Array] = []
const FILLET_MAX_TURN_DEG := 150.0 # joints that bend more than 30 degrees get a fillet
const OUTER_CORNER_MARGIN_M := 0.5 # the outer corner fan reaches this far past the road edge
const OUTER_CORNER_STEPS := 6


func rebuild_junctions(
	graph: RoadGraph,
	junction_material: Material,
	trimmed_edge_boundaries: Dictionary = {},
	terrain: IslandTerrain3D = null
) -> void:
	for child: Node in get_children():
		child.queue_free()
	pad_rings.clear()
	fillet_outlines.clear()
	if graph == null:
		return
	if _stop_line_mat == null:
		_stop_line_mat = StandardMaterial3D.new()
		_stop_line_mat.albedo_color = Color(0.76, 0.75, 0.71, 1.0)
		_stop_line_mat.roughness = 0.80

	var pad_st: SurfaceTool = SurfaceTool.new()
	pad_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var line_st: SurfaceTool = SurfaceTool.new()
	line_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var collider_faces: PackedVector3Array = PackedVector3Array()

	for node_var: Variant in graph.nodes.values():
		var node: RoadGraph.RoadNode = node_var as RoadGraph.RoadNode
		if node.connected_edge_ids.size() == 2:
			_emit_corner_fillet(graph, node, pad_st, collider_faces)
			continue
		if node.connected_edge_ids.size() < 3:
			continue
		_emit_node_apron(graph, node, trimmed_edge_boundaries, pad_st, line_st, collider_faces)

	if collider_faces.is_empty():
		return

	pad_st.generate_normals()
	pad_st.generate_tangents()

	var pad_mesh: ArrayMesh = pad_st.commit()
	var pad_mi: MeshInstance3D = MeshInstance3D.new()
	pad_mi.name = &"RoadJunctionPads"
	pad_mi.mesh = pad_mesh
	pad_mi.material_override = junction_material
	pad_mi.visibility_range_end = 0.0
	pad_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	pad_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pad_mi)

	line_st.generate_normals()
	var line_mi: MeshInstance3D = MeshInstance3D.new()
	line_mi.name = &"RoadJunctionStopLines"
	line_mi.mesh = line_st.commit()
	line_mi.material_override = _stop_line_mat
	line_mi.visibility_range_end = 0.0
	line_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	line_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line_mi)

	# Layer 2 STATIC asphalt collider matching SurfaceRegistry.SurfaceType.ASPHALT.
	var body: StaticBody3D = StaticBody3D.new()
	body.name = &"RoadJunctionAsphaltBody"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	body.add_to_group(&"asphalt_surface")

	# Closed volumetric 0.8m-thick ConcavePolygonShape3D shell:
	# exact top deck (+Y), bottom deck (-Y at -0.8m), and outer perimeter side skirts ONLY
	# (zero internal vertical walls between adjacent fan triangles).
	var deck_drop: Vector3 = Vector3(0.0, -DECK_THICKNESS_M, 0.0)
	var shell_faces: PackedVector3Array = PackedVector3Array()
	var edge_map: Dictionary = {}
	for i: int in range(0, collider_faces.size() - 2, 3):
		var a: Vector3 = collider_faces[i]
		var b: Vector3 = collider_faces[i + 1]
		var c: Vector3 = collider_faces[i + 2]
		if (c - a).cross(b - a).length_squared() < 0.0001:
			continue
		_append_oriented_tri(shell_faces, a, b, c, Vector3.UP)
		_append_oriented_tri(shell_faces, a + deck_drop, b + deck_drop, c + deck_drop, Vector3.DOWN)
		var tri_center: Vector3 = (a + b + c) / 3.0
		_register_edge(edge_map, a, b, tri_center)
		_register_edge(edge_map, b, c, tri_center)
		_register_edge(edge_map, c, a, tri_center)
	var corners := _corner_edge_keys()
	var slope_st := SurfaceTool.new()
	slope_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slopes := 0
	for key_var: Variant in edge_map.keys():
		var ed: Dictionary = edge_map[key_var] as Dictionary
		if int(ed["count"]) != 1:
			continue
		var ea: Vector3 = ed["a"] as Vector3
		var eb: Vector3 = ed["b"] as Vector3
		var out_dir: Vector3 = (ea.lerp(eb, 0.5) - (ed["center"] as Vector3))
		out_dir.y = 0.0
		if out_dir.length_squared() < 0.0001:
			continue
		# Sloped flange down to the carved grass (matches the road shoulders) instead
		# of a vertical wall, so cars and people can leave and rejoin the junction.
		var out_n: Vector3 = out_dir.normalized()
		var fa: Vector3 = ea + out_n * FLANGE_WIDTH_M + Vector3(0.0, -FLANGE_DROP_M, 0.0)
		var fb: Vector3 = eb + out_n * FLANGE_WIDTH_M + Vector3(0.0, -FLANGE_DROP_M, 0.0)
		if terrain != null and corners.has(key_var):
			var da := _deep_flange_foot(ea, out_n, terrain)
			var db := _deep_flange_foot(eb, out_n, terrain)
			if da.is_finite() or db.is_finite():
				fa = da if da.is_finite() else fa
				fb = db if db.is_finite() else fb
		# A shallow flange can sit above a descending lane too. Draw the
		# exact wheel contact faces with the same winding as the collider.
		var first := shell_faces.size()
		_append_oriented_tri(shell_faces, ea, eb, fa, Vector3.UP + out_n)
		_append_oriented_tri(shell_faces, fa, eb, fb, Vector3.UP + out_n)
		for i in range(first, shell_faces.size(), 3):
			_push_tri_world_uv(slope_st, shell_faces[i], shell_faces[i + 1], shell_faces[i + 2])
			slopes += 1
		_append_oriented_tri(shell_faces, fa, fb, fa + deck_drop, out_n)
		_append_oriented_tri(shell_faces, fb, fb + deck_drop, fa + deck_drop, out_n)
		_append_oriented_tri(shell_faces, ea + deck_drop, eb + deck_drop, fa + deck_drop, Vector3.DOWN)
		_append_oriented_tri(shell_faces, fa + deck_drop, eb + deck_drop, fb + deck_drop, Vector3.DOWN)
	if slopes > 0:
		slope_st.generate_normals()
		var slope_mi := MeshInstance3D.new()
		slope_mi.name = &"RoadJunctionSlopes"
		slope_mi.mesh = slope_st.commit()
		slope_mi.material_override = junction_material
		slope_mi.visibility_range_end = 0.0
		slope_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(slope_mi)
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.backface_collision = false
	shape.set_faces(shell_faces)
	var col: CollisionShape3D = CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _emit_node_apron(
	graph: RoadGraph,
	node: RoadGraph.RoadNode,
	trimmed_edge_boundaries: Dictionary,
	pad_st: SurfaceTool,
	line_st: SurfaceTool,
	collider_faces: PackedVector3Array
) -> void:
	var ring_verts: Array[Dictionary] = []
	var pad_lift: Vector3 = Vector3(0.0, PAD_Y_BIAS, 0.0)
	var center: Vector3 = node.position + pad_lift

	# Match the lowest connected road centerline height at this junction so the pad collider
	# never floats above crossing RoadSpline3D ribbons (eliminating road.height mismatches
	# while keeping solid collision coverage underneath every multi-branch intersection).
	var min_edge_y: float = 1e9
	var is_downtown_cw: bool = node.connected_edge_ids.size() >= 4 and Vector2(node.position.x, node.position.z).length() < 12.0
	for eid_str0: String in node.connected_edge_ids:
		var eid0: StringName = StringName(eid_str0)
		var e0: RoadGraph.RoadEdge = graph.edges.get(eid0, null) as RoadGraph.RoadEdge
		if e0 != null and e0.centerline.size() >= 2:
			min_edge_y = minf(min_edge_y, _nearest_centerline_y(e0.centerline, center))
	if min_edge_y < 1e8:
		center.y = min_edge_y + PAD_Y_BIAS

	for eid_str: String in node.connected_edge_ids:
		var eid: StringName = StringName(eid_str)
		var edge: RoadGraph.RoadEdge = graph.edges.get(eid, null) as RoadGraph.RoadEdge
		if edge == null:
			continue
		var in_dir: Vector3 = node.incoming_dirs.get(eid, Vector3.FORWARD) as Vector3
		var out_dir: Vector3 = -in_dir
		var right_v: Vector3 = in_dir.cross(Vector3.UP).normalized()
		var setback: float = float(node.stop_line_offsets.get(eid, node.radius))
		var half_w: float = edge.total_width * 0.5

		var v_left: Vector3 = center + out_dir * setback - right_v * half_w
		var v_right: Vector3 = center + out_dir * setback + right_v * half_w

		# Prefer exact cached trimmed ribbon vertices when provided by RoadSpline3D.
		var key: String = "%s|%s" % [String(node.node_id), String(eid)]
		if trimmed_edge_boundaries.has(key):
			var cached: Dictionary = trimmed_edge_boundaries[key] as Dictionary
			if cached.has("left") and cached.has("right"):
				v_left = (cached["left"] as Vector3) + pad_lift
				v_right = (cached["right"] as Vector3) + pad_lift
		elif edge.centerline.size() >= 2:
			# Match the actual sloped road height at the setback distance instead of floating flat.
			var sample_xz: Vector3 = center + out_dir * setback
			var edge_y: float = _nearest_centerline_y(edge.centerline, sample_xz)
			v_left.y = edge_y + PAD_Y_BIAS
			v_right.y = edge_y + PAD_Y_BIAS

		for v: Vector3 in [v_left, v_right]:
			var rel: Vector3 = v - center
			ring_verts.append({"pos": v, "angle": atan2(rel.z, rel.x), "eid": eid})

		# Emit crisp stop-line quad across incoming lane half (or full width if one-way).
		# Push outside the Downtown zebra bars (spanning to 10.5 m) with a clean asphalt gap,
		# and slightly past the apron seam elsewhere so stop lines never cut across crosswalks.
		var sl_dist: float = setback + STOP_LINE_PAD_OFFSET_M
		if is_downtown_cw:
			sl_dist = maxf(sl_dist, DOWNTOWN_CW_OUTER_M + STOP_LINE_CW_GAP_M)
		if edge.length_m > 1.0 and edge.length_m < sl_dist + 2.0:
			sl_dist = setback
		var sl_front_xz: Vector3 = center + out_dir * sl_dist
		var sl_back_xz: Vector3 = sl_front_xz + out_dir * STOP_LINE_WIDTH_M
		var sl_front_y: float = _nearest_centerline_y(edge.centerline, sl_front_xz) if edge.centerline.size() >= 2 else (v_left.y - PAD_Y_BIAS)
		var sl_back_y: float = _nearest_centerline_y(edge.centerline, sl_back_xz) if edge.centerline.size() >= 2 else sl_front_y
		var y_lift: float = (PAD_Y_BIAS if sl_dist < setback + 0.05 else 0.0) + STOP_LINE_Y_BIAS
		var half_in_start: float = -half_w + STOP_LINE_CURB_INSET_M if edge.one_way else STOP_LINE_CENTER_INSET_M
		var half_in_end: float = half_w - STOP_LINE_CURB_INSET_M
		var sl_fl: Vector3 = Vector3(sl_front_xz.x, sl_front_y + y_lift, sl_front_xz.z) + right_v * half_in_start
		var sl_fr: Vector3 = Vector3(sl_front_xz.x, sl_front_y + y_lift, sl_front_xz.z) + right_v * half_in_end
		var sl_br: Vector3 = Vector3(sl_back_xz.x, sl_back_y + y_lift, sl_back_xz.z) + right_v * half_in_end
		var sl_bl: Vector3 = Vector3(sl_back_xz.x, sl_back_y + y_lift, sl_back_xz.z) + right_v * half_in_start
		_push_quad(line_st, sl_fl, sl_fr, sl_br, sl_bl)

	if ring_verts.size() < 3:
		return

	ring_verts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["angle"]) < float(b["angle"])
	)
	var ring: Array[Dictionary] = []
	for rv: Dictionary in ring_verts:
		ring.append({"pos": (rv["pos"] as Vector3) - pad_lift, "eid": rv["eid"]})
	pad_rings[node.node_id] = ring

	# Fan triangulate around center (world-space XZ UVs align seamlessly with road_nfs.gdshader).
	# Skip sliver or overly steep triangles (fixes overlapping-edge road.incline artifacts).
	var count: int = ring_verts.size()
	for i: int in range(count):
		var v0: Vector3 = center
		var v1: Vector3 = ring_verts[i]["pos"] as Vector3
		var v2: Vector3 = ring_verts[(i + 1) % count]["pos"] as Vector3
		var n: Vector3 = (v1 - v0).cross(v2 - v0)
		if n.length_squared() < 0.0001:
			continue
		if absf(n.normalized().y) < MIN_APRON_NORMAL_Y:
			continue
		_push_tri_world_uv(pad_st, v0, v1, v2)
		var col_drop := Vector3(0.0, COLLIDER_Y_OFFSET, 0.0)
		collider_faces.append(v0 + col_drop)
		collider_faces.append(v1 + col_drop)
		collider_faces.append(v2 + col_drop)


## Edge keys (as _register_edge makes them) of every pad edge between two roads' mouths and
## every fillet's outer edge: the edges that face open ground rather than a road.
func _corner_edge_keys() -> Dictionary:
	var keys := {}
	var probe := {}
	for ring: Array in pad_rings.values():
		for i in ring.size():
			var va: Dictionary = ring[i]
			var vb: Dictionary = ring[(i + 1) % ring.size()]
			if va["eid"] != vb["eid"]:
				_register_edge(probe, va["pos"] as Vector3, vb["pos"] as Vector3, Vector3.ZERO)
	for tri: PackedVector3Array in fillet_outlines:
		_register_edge(probe, tri[1], tri[2], Vector3.ZERO)
	for k: Variant in probe.keys():
		keys[k] = true
	return keys


## Where a corner edge's slope should end when the ground lies deeper than the flange reaches:
## out at DEEP_FLANGE_SLOPE, just under the ground. Vector3.INF when the plain flange will do.
static func _deep_flange_foot(e: Vector3, out_n: Vector3, terrain: IslandTerrain3D) -> Vector3:
	var near := e + out_n * FLANGE_WIDTH_M
	var drop := e.y - terrain.sample_height(near.x, near.z)
	if drop <= FLANGE_DROP_M + 0.1:
		return Vector3.INF
	var w := clampf(drop / DEEP_FLANGE_SLOPE, FLANGE_WIDTH_M, DEEP_FLANGE_MAX_W)
	var foot := e + out_n * w
	foot.y = minf(terrain.sample_height(foot.x, foot.z) - DEEP_FLANGE_SINK_M, e.y - FLANGE_DROP_M)
	return foot


func _emit_corner_fillet(graph: RoadGraph, node: RoadGraph.RoadNode, pad_st: SurfaceTool, collider_faces: PackedVector3Array) -> void:
	var dirs: Array[Vector3] = []
	var edges: Array[RoadGraph.RoadEdge] = []
	for eid_str: String in node.connected_edge_ids:
		var eid := StringName(eid_str)
		var e := graph.edges.get(eid, null) as RoadGraph.RoadEdge
		if e == null or e.centerline.size() < 2 or not node.incoming_dirs.has(eid):
			return
		dirs.append(-(node.incoming_dirs[eid] as Vector3))
		edges.append(e)
	if dirs.size() != 2 or rad_to_deg(dirs[0].angle_to(dirs[1])) >= FILLET_MAX_TURN_DEG:
		return
	var center := node.position
	center.y = minf(_nearest_centerline_y(edges[0].centerline, center), _nearest_centerline_y(edges[1].centerline, center))
	var tri := PackedVector3Array([center])
	for k in 2:
		var d := dirs[k]
		var other := dirs[1 - k]
		var side := d.cross(Vector3.UP).normalized()
		if side.dot(other) < 0.0:
			side = -side
		var setback := float(node.stop_line_offsets.get(StringName(node.connected_edge_ids[k]), node.radius))
		var v := center + d * setback + side * edges[k].total_width * 0.5
		v.y = _nearest_centerline_y(edges[k].centerline, v)
		tri.append(v)
	# Same winding as the pad fans (ascending atan2(z, x) around the centre).
	if (tri[1] - tri[0]).cross(tri[2] - tri[0]).y > 0.0:
		tri = PackedVector3Array([tri[0], tri[2], tri[1]])
	if absf((tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized().y) < MIN_APRON_NORMAL_Y:
		return
	var lift := Vector3(0.0, PAD_Y_BIAS, 0.0)
	_push_tri_world_uv(pad_st, tri[0] + lift, tri[1] + lift, tri[2] + lift)
	for v in tri:
		collider_faces.append(v + lift + Vector3(0.0, COLLIDER_Y_OFFSET, 0.0))
	fillet_outlines.append(tri)
	_emit_outer_corner(edges, dirs, center, pad_st, collider_faces)


## The outside of a bent two-road joint: both roads end square at the node, which leaves a
## wedge of open ground between their ends on the outer side of the bend. Turning cars drove
## over its 0.3-0.45 m lip (road_surface_audit, 2026-12-22). A fan of asphalt round the node
## closes it, as wide as the wider road.
func _emit_outer_corner(edges: Array[RoadGraph.RoadEdge], dirs: Array[Vector3], center: Vector3, pad_st: SurfaceTool, collider_faces: PackedVector3Array) -> void:
	var outs: Array[Vector3] = []
	for k in 2:
		var side := dirs[k].cross(Vector3.UP).normalized()
		if side.dot(dirs[1 - k]) > 0.0:
			side = -side
		outs.append(side)
	var reach := maxf(edges[0].total_width, edges[1].total_width) * 0.5 + OUTER_CORNER_MARGIN_M
	var a0 := atan2(outs[0].z, outs[0].x)
	var sweep := wrapf(atan2(outs[1].z, outs[1].x) - a0, -PI, PI)
	var lift := Vector3(0.0, PAD_Y_BIAS, 0.0)
	var ring := PackedVector3Array()
	for i in OUTER_CORNER_STEPS + 1:
		var ang := a0 + sweep * float(i) / float(OUTER_CORNER_STEPS)
		var v := center + Vector3(cos(ang), 0.0, sin(ang)) * reach
		v.y = minf(_nearest_centerline_y(edges[0].centerline, v), _nearest_centerline_y(edges[1].centerline, v))
		ring.append(v)
	for i in OUTER_CORNER_STEPS:
		var tri := PackedVector3Array([center, ring[i], ring[i + 1]])
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).y > 0.0:
			tri = PackedVector3Array([tri[0], tri[2], tri[1]])
		_push_tri_world_uv(pad_st, tri[0] + lift, tri[1] + lift, tri[2] + lift)
		for v in tri:
			collider_faces.append(v + lift + Vector3(0.0, COLLIDER_Y_OFFSET, 0.0))


static func _nearest_centerline_y(cl: PackedVector3Array, target: Vector3) -> float:
	var best_y: float = cl[0].y
	var best_d2: float = 1e12
	for i: int in range(cl.size() - 1):
		var a: Vector3 = cl[i]
		var b: Vector3 = cl[i + 1]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var denom: float = abx * abx + abz * abz
		var t: float = 0.0
		if denom > 0.0001:
			t = clampf(((target.x - a.x) * abx + (target.z - a.z) * abz) / denom, 0.0, 1.0)
		var px: float = a.x + abx * t
		var pz: float = a.z + abz * t
		var dx: float = target.x - px
		var dz: float = target.z - pz
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_y = lerpf(a.y, b.y, t)
	return best_y


static func _register_edge(edge_map: Dictionary, a: Vector3, b: Vector3, tri_center: Vector3) -> void:
	var ka: String = "%d,%d,%d" % [roundi(a.x * 100.0), roundi(a.y * 100.0), roundi(a.z * 100.0)]
	var kb: String = "%d,%d,%d" % [roundi(b.x * 100.0), roundi(b.y * 100.0), roundi(b.z * 100.0)]
	var key: String = (ka + "|" + kb) if ka < kb else (kb + "|" + ka)
	if edge_map.has(key):
		var existing: Dictionary = edge_map[key] as Dictionary
		existing["count"] = int(existing["count"]) + 1
	else:
		edge_map[key] = {"count": 1, "a": a, "b": b, "center": tri_center}


static func _append_oriented_tri(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, outward_dir: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.length_squared() < 0.0001:
		return
	if n.dot(outward_dir) >= 0.0:
		faces.append(a)
		faces.append(b)
		faces.append(c)
	else:
		faces.append(a)
		faces.append(c)
		faces.append(b)


static func _push_tri_world_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(a.x * 0.125, a.z * 0.125))
	st.add_vertex(a)
	st.set_uv(Vector2(b.x * 0.125, b.z * 0.125))
	st.add_vertex(b)
	st.set_uv(Vector2(c.x * 0.125, c.z * 0.125))
	st.add_vertex(c)


static func _push_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(d)
