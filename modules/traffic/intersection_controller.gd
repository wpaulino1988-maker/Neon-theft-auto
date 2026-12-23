class_name IntersectionController
extends Node3D

## Generic-phase signal controller with mandatory ALL_RED clearance (Gate 3B).
## Works identically for 3-way T-junctions, 4-way grids, and diagonal nodes by
## cycling each RoadNode's computed phase_groups without hardcoding NS/EW.

enum SignalState { GREEN, YELLOW, RED, ALL_RED }

const GREEN_DURATION_SEC: float = 14.0
const YELLOW_DURATION_SEC: float = 3.0
const ALL_RED_DURATION_SEC: float = 1.8
const PHASE_LEN_SEC: float = GREEN_DURATION_SEC + YELLOW_DURATION_SEC + ALL_RED_DURATION_SEC
const TICK_INTERVAL_SEC: float = 0.10
const SIGNAL_POLE_CULL_DIST_M: float = 190.0

var _graph: RoadGraph = null
var _controllers: Dictionary = {} # StringName (node_id) -> Dictionary
var _controller_list: Array[Dictionary] = [] # Zero-alloc iteration cache
var _signal_visuals: Dictionary = {} # StringName (node_id) -> Array[Dictionary]
var _tick_accum: float = 0.0

var _mat_green: StandardMaterial3D = null
var _mat_yellow: StandardMaterial3D = null
var _mat_red: StandardMaterial3D = null
var _mat_green_off: StandardMaterial3D = null
var _mat_yellow_off: StandardMaterial3D = null
var _mat_red_off: StandardMaterial3D = null
var _mat_pole: StandardMaterial3D = null
var _pole_mesh: CylinderMesh = null
var _arm_mesh: BoxMesh = null
var _housing_mesh: BoxMesh = null
var _lens_mesh: SphereMesh = null
var _use_coastal_signal: bool = false
var _sig_body_near: Dictionary = {}
var _sig_body_far: Dictionary = {}
var _sig_lens_defs: Dictionary = {} # "RedLens"|"AmberLens"|"GreenLens" -> {mesh, local_tf}


func _ready() -> void:
	_init_shared_visuals()


func setup_from_road_graph(graph: RoadGraph, spawn_visuals: bool = true) -> void:
	if _pole_mesh == null:
		_init_shared_visuals()
	_graph = graph
	_controllers.clear()
	_controller_list.clear()
	_tick_accum = 0.0
	_clear_visuals()
	if _graph == null:
		return

	for node_var: Variant in _graph.nodes.values():
		var node: RoadGraph.RoadNode = node_var as RoadGraph.RoadNode
		if node.control_type != RoadGraph.ControlType.TRAFFIC_LIGHT:
			continue
		if node.phase_groups.is_empty():
			continue
		var group_count: int = node.phase_groups.size()
		var cycle_len: float = PHASE_LEN_SEC * float(group_count)
		# Deterministic stagger per intersection for rolling green waves.
		var offset: float = fposmod(float(abs(node.node_id.hash()) % 997) * 0.37, cycle_len)
		var state_dict: Dictionary = {
			"node": node,
			"group_count": group_count,
			"cycle_len": cycle_len,
			"cycle_time": offset,
			"active_group": 0,
			"group_state": SignalState.GREEN,
			"time_in_state": 0.0,
			"last_phase_key": -1,
		}
		_controllers[node.node_id] = state_dict
		_controller_list.append(state_dict)
		if spawn_visuals:
			_spawn_node_signal_heads(node)
		_evaluate_node(state_dict, 0.0, true)


func _process(delta: float) -> void:
	if _controller_list.is_empty():
		return
	_tick_accum += delta
	if _tick_accum < TICK_INTERVAL_SEC:
		return
	var dt: float = _tick_accum
	_tick_accum = 0.0
	for state_dict: Dictionary in _controller_list:
		_evaluate_node(state_dict, dt, false)


## Read-only query used by TrafficAgent3D and RoadGraph.did_cross_red_stop_line().
func get_signal_state(node_id: StringName, edge_id: StringName) -> Dictionary:
	var ctrl: Variant = _controllers.get(node_id, null)
	if not (ctrl is Dictionary):
		return {"state": SignalState.GREEN, "time_in_state": 0.0, "active_group": 0}
	var d: Dictionary = ctrl as Dictionary
	var node: RoadGraph.RoadNode = d["node"] as RoadGraph.RoadNode
	var active_g: int = int(d["active_group"])
	var g_state: int = int(d["group_state"])
	var t_in_state: float = float(d["time_in_state"])

	if g_state == SignalState.ALL_RED:
		return {"state": SignalState.ALL_RED, "time_in_state": t_in_state, "active_group": active_g}

	var active_edges: PackedStringArray = node.phase_groups[active_g]
	if active_edges.has(String(edge_id)):
		return {"state": g_state, "time_in_state": t_in_state, "active_group": active_g}

	# Non-active edges have been red since at least the previous ALL_RED transition.
	var phase_len: float = GREEN_DURATION_SEC + YELLOW_DURATION_SEC + ALL_RED_DURATION_SEC
	var local_t: float = fposmod(float(d["cycle_time"]), phase_len)
	return {"state": SignalState.RED, "time_in_state": local_t + ALL_RED_DURATION_SEC, "active_group": active_g}


## True when traffic crossing the given crosswalk is stopped (RED or ALL_RED).
func is_crosswalk_walkable(node_id: StringName, crosswalk_idx: int) -> bool:
	var ctrl: Variant = _controllers.get(node_id, null)
	if not (ctrl is Dictionary):
		return true
	var d: Dictionary = ctrl as Dictionary
	var node: RoadGraph.RoadNode = d["node"] as RoadGraph.RoadNode
	if crosswalk_idx < 0 or crosswalk_idx >= node.crosswalk_segments.size():
		return false
	var edge_id: StringName = StringName(node.crosswalk_segments[crosswalk_idx].get("edge_id", &""))
	var sig: Dictionary = get_signal_state(node_id, edge_id)
	var st: int = int(sig["state"])
	return st == SignalState.RED or st == SignalState.ALL_RED


## Seconds of walk signal left on a crosswalk: walkers cross an edge while its own traffic
## is held, so this is the time until that edge's phase group turns green. 0 when not
## walkable; INF for a node with no signals (an all-way stop decides by watching cars).
func ped_clearance_left(node_id: StringName, crosswalk_idx: int) -> float:
	var ctrl: Variant = _controllers.get(node_id, null)
	if not (ctrl is Dictionary):
		return INF
	if not is_crosswalk_walkable(node_id, crosswalk_idx):
		return 0.0
	var d: Dictionary = ctrl as Dictionary
	var node: RoadGraph.RoadNode = d["node"] as RoadGraph.RoadNode
	var edge_id := String(node.crosswalk_segments[crosswalk_idx].get("edge_id", &""))
	var group := -1
	for g in node.phase_groups.size():
		if node.phase_groups[g].has(edge_id):
			group = g
			break
	if group < 0:
		return INF
	var cycle_len: float = float(d["cycle_len"])
	var left := fposmod(float(group) * PHASE_LEN_SEC - float(d["cycle_time"]), cycle_len)
	if left <= 0.001:
		left = cycle_len
	return left


func _evaluate_node(d: Dictionary, delta: float, force_visual: bool) -> void:
	var group_count: int = int(d["group_count"])
	if group_count <= 0:
		return
	var cycle_len: float = float(d["cycle_len"])
	var cycle_t: float = fposmod(float(d["cycle_time"]) + delta, cycle_len)
	d["cycle_time"] = cycle_t

	var active_g: int = mini(group_count - 1, int(floor(cycle_t / PHASE_LEN_SEC)))
	var local_t: float = cycle_t - float(active_g) * PHASE_LEN_SEC

	var g_state: SignalState = SignalState.GREEN
	var time_in_state: float = local_t
	if local_t >= GREEN_DURATION_SEC + YELLOW_DURATION_SEC:
		g_state = SignalState.ALL_RED
		time_in_state = local_t - (GREEN_DURATION_SEC + YELLOW_DURATION_SEC)
	elif local_t >= GREEN_DURATION_SEC:
		g_state = SignalState.YELLOW
		time_in_state = local_t - GREEN_DURATION_SEC

	d["active_group"] = active_g
	d["group_state"] = g_state
	d["time_in_state"] = time_in_state

	var phase_key: int = active_g * 10 + int(g_state)
	if force_visual or phase_key != int(d["last_phase_key"]):
		d["last_phase_key"] = phase_key
		var node: RoadGraph.RoadNode = d["node"] as RoadGraph.RoadNode
		_sync_node_visuals(node, active_g, g_state)


func _sync_node_visuals(node: RoadGraph.RoadNode, active_g: int, g_state: SignalState) -> void:
	var arr: Variant = _signal_visuals.get(node.node_id, null)
	if not (arr is Array):
		return
	var active_edges: PackedStringArray = node.phase_groups[active_g]
	var is_all_red: bool = g_state == SignalState.ALL_RED
	for item_var: Variant in (arr as Array):
		var item: Dictionary = item_var as Dictionary
		var show_red := is_all_red or not active_edges.has(item["edge_str"] as String)
		var show_green := (not show_red) and g_state == SignalState.GREEN
		var show_amber := (not show_red) and (not show_green)
		if item.has("red"):
			var rmi := item["red"] as MeshInstance3D
			var ami := item["amber"] as MeshInstance3D
			var gmi := item["green"] as MeshInstance3D
			if is_instance_valid(rmi):
				rmi.material_override = _mat_red if show_red else _mat_red_off
			if is_instance_valid(ami):
				ami.material_override = _mat_yellow if show_amber else _mat_yellow_off
			if is_instance_valid(gmi):
				gmi.material_override = _mat_green if show_green else _mat_green_off
			continue
		var lamp: MeshInstance3D = item["lamp"] as MeshInstance3D
		if not is_instance_valid(lamp):
			continue
		if show_red:
			lamp.material_override = _mat_red
		elif show_green:
			lamp.material_override = _mat_green
		else:
			lamp.material_override = _mat_yellow


func _spawn_node_signal_heads(node: RoadGraph.RoadNode) -> void:
	var spawned: Array[Dictionary] = []
	var placed_curbs: Array[Vector3] = []
	var local_poles: Array[Transform3D] = []
	var local_arms: Array[Transform3D] = []
	var local_housings: Array[Transform3D] = []
	var local_coastal_tfs: Array[Transform3D] = []
	for eid_var: Variant in node.stop_line_segments.keys():
		var eid: StringName = StringName(eid_var)
		var seg: Array = node.stop_line_segments[eid]
		if seg.size() < 2:
			continue
		# At skewed junctions the stop-line end can lie inside another lane.
		# Keep the mast on a clear shoulder without moving the stop line.
		var side := ((seg[1] as Vector3) - (seg[0] as Vector3)).normalized()
		var approach: Vector3 = -node.incoming_dirs[eid]
		var curb_pt: Vector3 = (seg[1] as Vector3) + side * 1.25
		for step in range(1, 10):
			if not _graph.is_point_on_road(curb_pt, 0.75):
				break
			curb_pt = (seg[1] as Vector3) + side * 1.25 + approach * (step * 1.5)
		if _graph.is_point_on_road(curb_pt, 0.75):
			continue
		var near_existing := false
		for prev_pt: Vector3 in placed_curbs:
			if curb_pt.distance_squared_to(prev_pt) < 3.5 * 3.5:
				near_existing = true
				break
		if near_existing:
			continue
		placed_curbs.append(curb_pt)

		var rel_curb: Vector3 = curb_pt - node.position
		if _use_coastal_signal:
			# Traffic-light.glb: mast at origin, arm along +X, lenses face +Z toward oncoming traffic.
			var face_dir := approach
			face_dir.y = 0.0
			face_dir = face_dir.normalized() if face_dir.length_squared() > 0.01 else Vector3.BACK
			var sig_yaw := atan2(face_dir.x, face_dir.z)
			var sig_tf := Transform3D(Basis(Vector3.UP, sig_yaw), rel_curb)
			local_coastal_tfs.append(sig_tf)
			var world_sig_tf := Transform3D(Basis(Vector3.UP, sig_yaw), curb_pt)
			var lens_nodes := {}
			for lkey: String in ["RedLens", "AmberLens", "GreenLens"]:
				var ld: Dictionary = _sig_lens_defs[lkey]
				var lmi := MeshInstance3D.new()
				lmi.name = StringName("%s_%s" % [String(eid), lkey])
				lmi.mesh = ld["mesh"] as Mesh
				lmi.transform = world_sig_tf * (ld["local_tf"] as Transform3D)
				lmi.material_override = _mat_red if lkey == "RedLens" else (_mat_yellow_off if lkey == "AmberLens" else _mat_green_off)
				lmi.visibility_range_end = SIGNAL_POLE_CULL_DIST_M
				lmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(lmi)
				lens_nodes[lkey] = lmi
			spawned.append({
				"edge_id": eid,
				"edge_str": String(eid),
				"red": lens_nodes["RedLens"],
				"amber": lens_nodes["AmberLens"],
				"green": lens_nodes["GreenLens"],
			})
			continue

		# Orient gantry mast arm cleanly inward toward the center of the intersection
		var to_center: Vector3 = node.position - curb_pt
		to_center.y = 0.0
		var inward: Vector3 = to_center.normalized() if to_center.length_squared() > 0.01 else Vector3.FORWARD
		var yaw: float = atan2(inward.x, inward.z)
		var arm_basis: Basis = Basis(Vector3.UP, yaw)

		# Vertical dark-steel mast pole + horizontal cantilevered arm + matte signal housing
		local_poles.append(Transform3D(Basis.IDENTITY, rel_curb + Vector3(0.0, 2.9, 0.0)))
		var arm_offset: Vector3 = inward * 1.45
		local_arms.append(Transform3D(arm_basis, rel_curb + Vector3(0.0, 5.55, 0.0) + arm_offset))
		var head_pos_local: Vector3 = rel_curb + Vector3(0.0, 5.25, 0.0) + inward * 2.55
		local_housings.append(Transform3D(arm_basis, head_pos_local))

		# Compact glowing LED signal lens nested cleanly inside the dark matte housing
		var lamp: MeshInstance3D = MeshInstance3D.new()
		lamp.mesh = _lens_mesh
		lamp.material_override = _mat_red
		lamp.position = node.position + head_pos_local + Vector3(0.0, 0.02, 0.0)
		lamp.visibility_range_end = SIGNAL_POLE_CULL_DIST_M
		lamp.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lamp)
		spawned.append({"edge_id": eid, "edge_str": String(eid), "lamp": lamp})

	if _use_coastal_signal and not local_coastal_tfs.is_empty():
		var near_split := 55.0
		var margin := 4.0
		for sp: Dictionary in (_sig_body_near["static_parts"] as Array):
			_add_signal_batch_ranged("SignalNear_" + String(node.node_id), sp["mesh"] as Mesh, sp["material"] as Material, local_coastal_tfs, node.position, 0.0, near_split, margin)
		for sp: Dictionary in (_sig_body_far["static_parts"] as Array):
			_add_signal_batch_ranged("SignalFar_" + String(node.node_id), sp["mesh"] as Mesh, sp["material"] as Material, local_coastal_tfs, node.position, near_split, SIGNAL_POLE_CULL_DIST_M, margin)
	elif not local_poles.is_empty():
		_add_signal_batch("Poles_" + String(node.node_id), _pole_mesh, local_poles, node.position)
		_add_signal_batch("Arms_" + String(node.node_id), _arm_mesh, local_arms, node.position)
		_add_signal_batch("Housings_" + String(node.node_id), _housing_mesh, local_housings, node.position)
	_signal_visuals[node.node_id] = spawned


func _add_signal_batch_ranged(batch_name: String, mesh: Mesh, mat: Material, transforms: Array[Transform3D], origin: Vector3, vis_begin: float, vis_end: float, margin: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = StringName(batch_name)
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.position = origin
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	if vis_begin > 0.0:
		mmi.visibility_range_begin_margin = margin
	mmi.visibility_range_end_margin = margin
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _add_signal_batch(batch_name: String, mesh: Mesh, transforms: Array[Transform3D], origin: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = StringName(batch_name)
	mmi.multimesh = mm
	mmi.material_override = _mat_pole
	mmi.position = origin
	mmi.visibility_range_end = SIGNAL_POLE_CULL_DIST_M
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _clear_visuals() -> void:
	for child: Node in get_children():
		child.queue_free()
	_signal_visuals.clear()


func _init_shared_visuals() -> void:
	_mat_pole = StandardMaterial3D.new()
	_mat_pole.albedo_color = Color(0.09, 0.10, 0.12, 1.0)
	_mat_pole.metallic = 0.72
	_mat_pole.roughness = 0.38

	_mat_green = _make_lamp_mat(Color(0.08, 1.0, 0.42, 1.0))
	_mat_yellow = _make_lamp_mat(Color(1.0, 0.76, 0.08, 1.0))
	_mat_red = _make_lamp_mat(Color(1.0, 0.14, 0.14, 1.0))
	_mat_green_off = _make_lamp_mat(Color(0.04, 0.16, 0.08, 1.0), 0.08)
	_mat_yellow_off = _make_lamp_mat(Color(0.18, 0.13, 0.03, 1.0), 0.08)
	_mat_red_off = _make_lamp_mat(Color(0.18, 0.04, 0.04, 1.0), 0.08)

	_use_coastal_signal = false
	_sig_lens_defs.clear()
	if CoastalModelLibrary.has_model("coastal", "Traffic-light"):
		var sep := {"RedLens": ["Red lens"], "AmberLens": ["Amber lens"], "GreenLens": ["Green lens"]}
		_sig_body_near = CoastalModelLibrary.get_bundle("coastal", "Traffic-light", false, sep)
		_sig_body_far = CoastalModelLibrary.get_bundle("coastal", "Traffic-light", true, sep)
		if not _sig_body_near.is_empty() and not _sig_body_far.is_empty():
			var gf: Dictionary = _sig_body_far["groups"]
			if gf.has("RedLens") and gf.has("AmberLens") and gf.has("GreenLens"):
				for lkey: String in ["RedLens", "AmberLens", "GreenLens"]:
					var larr: Array = gf[lkey]
					if larr.size() > 0:
						_sig_lens_defs[lkey] = larr[0]
				_use_coastal_signal = _sig_lens_defs.size() == 3

	_pole_mesh = CylinderMesh.new()
	_pole_mesh.top_radius = 0.09
	_pole_mesh.bottom_radius = 0.14
	_pole_mesh.height = 5.8
	_pole_mesh.radial_segments = 6

	_arm_mesh = BoxMesh.new()
	_arm_mesh.size = Vector3(0.14, 0.14, 3.0)

	_housing_mesh = BoxMesh.new()
	_housing_mesh.size = Vector3(0.32, 0.78, 0.28)

	_lens_mesh = SphereMesh.new()
	_lens_mesh.radius = 0.19
	_lens_mesh.height = 0.38
	_lens_mesh.radial_segments = 8
	_lens_mesh.rings = 4


static func _make_lamp_mat(col: Color, energy: float = 2.8) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m
