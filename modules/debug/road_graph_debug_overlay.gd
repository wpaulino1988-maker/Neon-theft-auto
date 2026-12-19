class_name RoadGraphDebugOverlay
extends Node3D

## Toggleable [F4] debug visualizer for RoadGraph (Gate 2D).
## Zero per-frame allocation: builds one ImmediateMesh on toggle/rebuild.
## Safe with AGENTS.md hotkeys (F3 Perf HUD, F6-F11 weather/pursuit/bottleneck).

const Y_BIAS: float = 0.25
const PHASE_COLORS: Array[Color] = [
	Color(0.15, 0.95, 0.55, 1.0),
	Color(0.20, 0.72, 1.00, 1.0),
	Color(1.00, 0.78, 0.18, 1.0),
	Color(0.95, 0.35, 0.95, 1.0),
]

var _mesh_instance: MeshInstance3D = null
var _imm_mesh: ImmediateMesh = null
var _mat: StandardMaterial3D = null
var _overlay_visible: bool = false


func _ready() -> void:
	_imm_mesh = ImmediateMesh.new()
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = &"RoadGraphDebugMesh"
	_mesh_instance.mesh = _imm_mesh
	_mesh_instance.material_override = _mat
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.visible = false
	add_child(_mesh_instance)


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_F4:
			set_overlay_visible(not _overlay_visible)
			get_viewport().set_input_as_handled()


func set_overlay_visible(enabled: bool) -> void:
	_overlay_visible = enabled
	if _mesh_instance == null:
		return
	_mesh_instance.visible = enabled
	if enabled:
		rebuild_overlay()


func is_overlay_visible() -> bool:
	return _overlay_visible


func rebuild_overlay(graph_override: RoadGraph = null) -> void:
	if _imm_mesh == null:
		return
	_imm_mesh.clear_surfaces()
	var graph: RoadGraph = graph_override
	if graph == null:
		var reg_graph: Variant = WorldRegistry.get(&"road_graph")
		if reg_graph is RoadGraph:
			graph = reg_graph as RoadGraph
	if graph == null or graph.edges.is_empty():
		return

	_imm_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _mat)

	# Draw lanes, direction arrows, sidewalks, and elevated bridge pillars.
	for edge_var: Variant in graph.edges.values():
		var edge: RoadGraph.RoadEdge = edge_var as RoadGraph.RoadEdge
		for lane: PackedVector3Array in edge.fwd_lanes:
			_draw_polyline_with_arrows(lane, Color(0.15, 0.90, 1.0, 1.0))
		for lane: PackedVector3Array in edge.rev_lanes:
			_draw_polyline_with_arrows(lane, Color(1.0, 0.55, 0.2, 1.0))
		_draw_polyline(edge.left_sidewalk, Color(0.7, 0.7, 0.75, 1.0))
		_draw_polyline(edge.right_sidewalk, Color(0.7, 0.7, 0.75, 1.0))
		for p: Vector3 in edge.centerline:
			if p.y > 5.5:
				_add_line(p, Vector3(p.x, 1.0, p.z), Color(0.45, 0.85, 1.0, 1.0))

	# Draw RoadNode rings, phase-group spokes, stop-line bars, crosswalks, and dead-ends.
	for node_var: Variant in graph.nodes.values():
		var node: RoadGraph.RoadNode = node_var as RoadGraph.RoadNode
		var ring_col: Color = _color_for_control(node.control_type)
		_draw_ring(node.position + Vector3(0.0, Y_BIAS, 0.0), node.radius, ring_col, 20)

		if node.connected_edge_ids.size() <= 1:
			# Bright magenta vertical beacon on dead-end nodes.
			var base_p: Vector3 = node.position + Vector3(0.0, Y_BIAS, 0.0)
			_add_line(base_p, base_p + Vector3(0.0, 9.0, 0.0), Color(1.0, 0.05, 0.85, 1.0))

		for g_idx: int in range(node.phase_groups.size()):
			var g_col: Color = PHASE_COLORS[g_idx % PHASE_COLORS.size()]
			for eid_str: String in node.phase_groups[g_idx]:
				var eid: StringName = StringName(eid_str)
				var in_dir: Vector3 = node.incoming_dirs.get(eid, Vector3.ZERO) as Vector3
				var setback: float = float(node.stop_line_offsets.get(eid, node.radius))
				if in_dir.length_squared() > 0.01:
					var p0: Vector3 = node.position + Vector3(0.0, Y_BIAS + 0.15, 0.0)
					var p1: Vector3 = p0 - in_dir * setback
					_add_line(p0, p1, g_col)

		for seg_var: Variant in node.stop_line_segments.values():
			if seg_var is Array:
				var seg_arr: Array = seg_var as Array
				if seg_arr.size() >= 2:
					var s0: Vector3 = (seg_arr[0] as Vector3) + Vector3(0.0, Y_BIAS + 0.1, 0.0)
					var s1: Vector3 = (seg_arr[1] as Vector3) + Vector3(0.0, Y_BIAS + 0.1, 0.0)
					_add_line(s0, s1, Color(1.0, 0.15, 0.15, 1.0))

		for cw: Dictionary in node.crosswalk_segments:
			var a: Vector3 = (cw["a"] as Vector3) + Vector3(0.0, Y_BIAS + 0.05, 0.0)
			var b: Vector3 = (cw["b"] as Vector3) + Vector3(0.0, Y_BIAS + 0.05, 0.0)
			_add_line(a, b, Color(1.0, 1.0, 0.85, 1.0))

	_imm_mesh.surface_end()


func _color_for_control(ctrl: RoadGraph.ControlType) -> Color:
	match ctrl:
		RoadGraph.ControlType.TRAFFIC_LIGHT:
			return Color(0.1, 1.0, 0.45, 1.0)
		RoadGraph.ControlType.STOP_ALL:
			return Color(1.0, 0.22, 0.22, 1.0)
		RoadGraph.ControlType.YIELD:
			return Color(1.0, 0.88, 0.15, 1.0)
		_:
			return Color(0.85, 0.85, 0.85, 1.0)


func _draw_polyline(pts: PackedVector3Array, col: Color) -> void:
	for i: int in range(pts.size() - 1):
		_add_line(pts[i] + Vector3(0.0, Y_BIAS, 0.0), pts[i + 1] + Vector3(0.0, Y_BIAS, 0.0), col)


func _draw_polyline_with_arrows(pts: PackedVector3Array, col: Color) -> void:
	var accum: float = 0.0
	for i: int in range(pts.size() - 1):
		var a: Vector3 = pts[i] + Vector3(0.0, Y_BIAS, 0.0)
		var b: Vector3 = pts[i + 1] + Vector3(0.0, Y_BIAS, 0.0)
		_add_line(a, b, col)
		accum += a.distance_to(b)
		if accum >= 22.0:
			accum = 0.0
			var dir: Vector3 = (b - a).normalized()
			var right_v: Vector3 = dir.cross(Vector3.UP).normalized()
			var tip: Vector3 = a.lerp(b, 0.5)
			_add_line(tip, tip - dir * 1.6 + right_v * 0.8, col)
			_add_line(tip, tip - dir * 1.6 - right_v * 0.8, col)


func _draw_ring(center: Vector3, radius: float, col: Color, segments: int) -> void:
	for i: int in range(segments):
		var a0: float = TAU * float(i) / float(segments)
		var a1: float = TAU * float(i + 1) / float(segments)
		var p0: Vector3 = center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1: Vector3 = center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		_add_line(p0, p1, col)


func _add_line(a: Vector3, b: Vector3, col: Color) -> void:
	_imm_mesh.surface_set_color(col)
	_imm_mesh.surface_add_vertex(a)
	_imm_mesh.surface_set_color(col)
	_imm_mesh.surface_add_vertex(b)
