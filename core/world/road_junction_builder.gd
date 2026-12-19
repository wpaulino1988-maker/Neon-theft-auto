class_name RoadJunctionBuilder
extends Node3D

## Builds welded asphalt junction pads, Layer 2 STATIC asphalt colliders, and
## crisp white stop-line quads for every multi-branch RoadNode (Gate 3A).
## Uses exact cached trimmed (v_left, v_right) boundary vertices when supplied
## by RoadSpline3D so Jolt GEVP wheels never hit seam "ghost bumps".

const PAD_Y_BIAS: float = 0.025
const STOP_LINE_WIDTH_M: float = 0.45
const STOP_LINE_Y_BIAS: float = 0.018

var _stop_line_mat: StandardMaterial3D = null


func rebuild_junctions(
	graph: RoadGraph,
	junction_material: Material,
	trimmed_edge_boundaries: Dictionary = {}
) -> void:
	for child: Node in get_children():
		child.queue_free()
	if graph == null:
		return
	if _stop_line_mat == null:
		_stop_line_mat = StandardMaterial3D.new()
		_stop_line_mat.albedo_color = Color(0.92, 0.92, 0.94, 1.0)
		_stop_line_mat.roughness = 0.72

	var pad_st: SurfaceTool = SurfaceTool.new()
	pad_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var line_st: SurfaceTool = SurfaceTool.new()
	line_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var collider_faces: PackedVector3Array = PackedVector3Array()

	for node_var: Variant in graph.nodes.values():
		var node: RoadGraph.RoadNode = node_var as RoadGraph.RoadNode
		if node.connected_edge_ids.size() < 3:
			continue
		_emit_node_apron(graph, node, trimmed_edge_boundaries, pad_st, line_st, collider_faces)

	if collider_faces.is_empty():
		return

	pad_st.generate_normals()
	pad_st.generate_tangents()
	var cull_dist: float = BuildingArchitect.get_world_cull_dist()
	var pad_mesh: ArrayMesh = pad_st.commit()
	var pad_mi: MeshInstance3D = MeshInstance3D.new()
	pad_mi.name = &"RoadJunctionPads"
	pad_mi.mesh = pad_mesh
	pad_mi.material_override = junction_material
	pad_mi.visibility_range_end = cull_dist
	pad_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	pad_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pad_mi)

	line_st.generate_normals()
	var line_mi: MeshInstance3D = MeshInstance3D.new()
	line_mi.name = &"RoadJunctionStopLines"
	line_mi.mesh = line_st.commit()
	line_mi.material_override = _stop_line_mat
	line_mi.visibility_range_end = cull_dist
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

	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(collider_faces)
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
	var wr: Node = get_node_or_null("/root/WorldRegistry")
	var has_terrain: bool = wr != null and wr.get("terrain_node") != null
	var center: Vector3 = node.position + pad_lift
	if has_terrain:
		center.y = maxf(center.y, float(wr.call("get_terrain_height", center.x, center.z)) + 0.165)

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

		if has_terrain:
			v_left.y = maxf(v_left.y, float(wr.call("get_terrain_height", v_left.x, v_left.z)) + 0.165)
			v_right.y = maxf(v_right.y, float(wr.call("get_terrain_height", v_right.x, v_right.z)) + 0.165)

		for v: Vector3 in [v_left, v_right]:
			var rel: Vector3 = v - center
			ring_verts.append({"pos": v, "angle": atan2(rel.z, rel.x)})

		# Emit crisp stop-line quad across incoming lane half (or full width if one-way).
		var sl_start: Vector3 = v_left if edge.one_way else v_left.lerp(v_right, 0.5)
		var sl_end: Vector3 = v_right
		var back_off: Vector3 = out_dir * STOP_LINE_WIDTH_M
		var bias: Vector3 = Vector3(0.0, STOP_LINE_Y_BIAS, 0.0)
		_push_quad(
			line_st,
			sl_start + bias,
			sl_end + bias,
			sl_end + back_off + bias,
			sl_start + back_off + bias
		)

	if ring_verts.size() < 3:
		return

	ring_verts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["angle"]) < float(b["angle"])
	)

	# Fan triangulate around center (world-space XZ UVs align seamlessly with road_nfs.gdshader).
	var count: int = ring_verts.size()
	for i: int in range(count):
		var v0: Vector3 = center
		var v1: Vector3 = ring_verts[i]["pos"] as Vector3
		var v2: Vector3 = ring_verts[(i + 1) % count]["pos"] as Vector3
		_push_tri_world_uv(pad_st, v0, v1, v2)
		collider_faces.append(v0)
		collider_faces.append(v1)
		collider_faces.append(v2)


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
