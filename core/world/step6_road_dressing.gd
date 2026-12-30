class_name Step6RoadDressing
extends RefCounted
## Model Integration Step 6 — Road signs, intersection markings, shoulder accents,
## and service/parking dressing driven directly from WorldRegistry.road_graph.
##
## Rules & budgets:
## - Reads RoadGraph / RoadJunctionBuilder read-only; NEVER alters the road graph.
## - Adds ZERO duplicate road surfaces or duplicate road colliders.
## - Markings decals lift +0.024 m above centerline deck height (above STOP_LINE_Y_BIAS = 0.018 m)
##   with alpha-tested/blended depth_draw_disabled to eliminate z-fighting.
## - Sign posts batch into a single StaticBody3D (PhysicsLayers.PROP) using thin CylinderShape3D.
## - Low quality keeps only core traffic-control signs (stop/yield/critical ped crossing)
##   with reduced cull distances and skips decorative markings decals, winding/speed signs,
##   and service-road/parking dressing so Low never pays for what it doesn't show.

const TEX_ROOT := "res://assets/textures/road_step6/"
const GLB_ROOT := "res://assets/props_world/step6/"

const SIGN_ATLAS_PATH := TEX_ROOT + "road_signs_atlas.png"
const DECAL_ATLAS_PATH := TEX_ROOT + "road_markings_decals.png"
const DECAL_JSON_PATH := TEX_ROOT + "road_markings_decals.json"

const DECAL_Y_BIAS := 0.024 # strictly above RoadJunctionBuilder.STOP_LINE_Y_BIAS (0.018)
const STOP_LINE_BACK_M := 3.4
const TURN_ARROW_BACK_M := 6.4
const SIGN_SHOULDER_OUT_M := 1.25
const SIGN_SETBACK_EXTRA_M := 1.15
const MIN_WINDING_SPACING_M := 125.0
const MIN_SPEED_SPACING_M := 185.0
const DOWNTOWN_CENTER_SKIP_M := 18.0 # Downtown 4-way already has shader zebra crosswalk bars
const MAX_SIGNS_TOTAL := 140
const MAX_MARKING_DECALS := 160

const SIGN_GLBS := {
	"stop": GLB_ROOT + "sign_stop.glb",
	"yield": GLB_ROOT + "sign_yield.glb",
	"winding_road": GLB_ROOT + "sign_winding_road.glb",
	"ped_crossing": GLB_ROOT + "sign_ped_crossing.glb",
	"speed_limit_35": GLB_ROOT + "sign_speed_limit_35.glb",
	"palm_ave": GLB_ROOT + "sign_palm_ave.glb",
}

const SERVICE_GLBS := {
	"short": GLB_ROOT + "service_road_short.glb",
	"med": GLB_ROOT + "service_road_med.glb",
	"wide": GLB_ROOT + "service_road_wide.glb",
	"mod_straight": GLB_ROOT + "modular_service_straight.glb",
	"mod_l": GLB_ROOT + "modular_driveway_l.glb",
	"mod_t": GLB_ROOT + "modular_driveway_t.glb",
}

static var _pbr_cache: Dictionary = {}
static var _sign_atlas_mat: StandardMaterial3D = null
static var _decal_mats: Dictionary = {}
static var _decal_uv: Dictionary = {}
static var _sign_mesh_cache: Dictionary = {} # key -> Array[Dictionary] ({mesh, is_face, local_xf})


static func build_world(world: Node3D, ground: Callable) -> Node3D:
	if Engine.is_editor_hint() or world == null or not is_instance_valid(world):
		return null
	var existing := world.get_node_or_null("Step6_RoadDressing") as Node3D
	if existing != null:
		existing.free()

	var root := Node3D.new()
	root.name = "Step6_RoadDressing"
	world.add_child(root)

	var graph := WorldRegistry.road_graph as RoadGraph
	if graph == null or graph.nodes.is_empty():
		return root

	var is_low := _is_low_quality()
	var sign_cull := 135.0 if is_low else 220.0
	var decal_cull := 120.0

	var sign_buckets: Dictionary = {} # key -> Array[Transform3D]
	var decal_buckets: Dictionary = {} # key -> Array[Transform3D]
	var post_positions: Array[Vector3] = []
	var placed_winding: Array[Vector2] = []
	var placed_speed: Array[Vector2] = []
	var sign_count := 0
	var decal_count := 0

	# 1. Junction control signs & approach markings driven by actual RoadGraph rules.
	for node_var: Variant in graph.nodes.values():
		var node: RoadGraph.RoadNode = node_var as RoadGraph.RoadNode
		if node == null:
			continue
		var deg := node.connected_edge_ids.size()
		var n2 := Vector2(node.position.x, node.position.z)

		if deg >= 3:
			var is_downtown_cw := n2.length() < DOWNTOWN_CENTER_SKIP_M
			match node.control_type:
				RoadGraph.ControlType.STOP_ALL:
					for eid_str: String in node.connected_edge_ids:
						if sign_count >= MAX_SIGNS_TOTAL:
							break
						var eid := StringName(eid_str)
						var edge := graph.edges.get(eid, null) as RoadGraph.RoadEdge
						if edge == null or edge.centerline.size() < 2 or not node.incoming_dirs.has(eid):
							continue
						var in_dir := node.incoming_dirs[eid] as Vector3
						var out_dir := -in_dir
						var right_v := in_dir.cross(Vector3.UP).normalized()
						var setback := float(node.stop_line_offsets.get(eid, node.radius))
						var half_w := edge.total_width * 0.5
						var sign_xz := node.position + out_dir * (setback + SIGN_SETBACK_EXTRA_M) + right_v * (half_w + SIGN_SHOULDER_OUT_M)
						var sy := _sample_ground(ground, sign_xz.x, sign_xz.z, node.position.y)
						# Skip signs if shoulder drops steeply underwater or far below road deck.
						if sy < 0.35 or absf(sy - node.position.y) > 2.2:
							continue
						if _is_near_any_road_except(graph, Vector3(sign_xz.x, sy, sign_xz.z), eid, 0.8):
							continue
						var sign_pos := Vector3(sign_xz.x, sy, sign_xz.z)
						if graph.is_point_on_road(sign_pos, 0.65):
							continue
						var yaw := atan2(-in_dir.x, -in_dir.z) # +Z faces incoming drivers
						_append_bucket(sign_buckets, "stop", Transform3D(Basis(Vector3.UP, yaw), sign_pos))
						post_positions.append(sign_pos)
						sign_count += 1

						# Ground STOP stencil decal on incoming right-hand lane (skip on Low).
						if not is_low and decal_count < MAX_MARKING_DECALS and edge.length_m >= setback + 7.5:
							var lane_off := half_w * 0.5 if not edge.one_way else 0.0
							var d_xz := node.position + out_dir * (setback + STOP_LINE_BACK_M) + right_v * lane_off
							var dy := _nearest_centerline_y(edge.centerline, d_xz) + DECAL_Y_BIAS
							var d_yaw := atan2(-in_dir.x, -in_dir.z)
							var d_scale := Vector3(minf(2.4, edge.lane_width * 0.72), 1.0, 2.15)
							var d_xf := Transform3D(Basis(Vector3.UP, d_yaw).scaled(d_scale), Vector3(d_xz.x, dy, d_xz.z))
							_append_bucket(decal_buckets, "stop_text", d_xf)
							decal_count += 1

				RoadGraph.ControlType.YIELD:
					for eid_str: String in node.connected_edge_ids:
						if sign_count >= MAX_SIGNS_TOTAL:
							break
						var eid := StringName(eid_str)
						var edge := graph.edges.get(eid, null) as RoadGraph.RoadEdge
						if edge == null or edge.centerline.size() < 2 or not node.incoming_dirs.has(eid):
							continue
						var in_dir := node.incoming_dirs[eid] as Vector3
						var out_dir := -in_dir
						var right_v := in_dir.cross(Vector3.UP).normalized()
						var setback := float(node.stop_line_offsets.get(eid, node.radius))
						var half_w := edge.total_width * 0.5
						var sign_xz := node.position + out_dir * (setback + SIGN_SETBACK_EXTRA_M) + right_v * (half_w + SIGN_SHOULDER_OUT_M)
						var sy := _sample_ground(ground, sign_xz.x, sign_xz.z, node.position.y)
						if sy < 0.35 or absf(sy - node.position.y) > 2.2:
							continue
						if _is_near_any_road_except(graph, Vector3(sign_xz.x, sy, sign_xz.z), eid, 0.8):
							continue
						var sign_pos := Vector3(sign_xz.x, sy, sign_xz.z)
						if graph.is_point_on_road(sign_pos, 0.65):
							continue
						var yaw := atan2(-in_dir.x, -in_dir.z)
						_append_bucket(sign_buckets, "yield", Transform3D(Basis(Vector3.UP, yaw), sign_pos))
						post_positions.append(sign_pos)
						sign_count += 1

				RoadGraph.ControlType.TRAFFIC_LIGHT:
					# Place up to 2 pedestrian-crossing warning signs on opposite approaches,
					# plus 1 Palm Ave street blade near central intersections.
					var ped_placed := 0
					var preview_downtown: bool = WorldRegistry.Waterfront.active and WorldRegistry.district_info_at(node.position).get("id") == "downtown"
					for eid_str: String in node.connected_edge_ids:
						if sign_count >= MAX_SIGNS_TOTAL:
							break
						var eid := StringName(eid_str)
						var edge := graph.edges.get(eid, null) as RoadGraph.RoadEdge
						if edge == null or edge.centerline.size() < 2 or not node.incoming_dirs.has(eid):
							continue
						var in_dir := node.incoming_dirs[eid] as Vector3
						var out_dir := -in_dir
						var right_v := in_dir.cross(Vector3.UP).normalized()
						var setback := float(node.stop_line_offsets.get(eid, node.radius))
						var half_w := edge.total_width * 0.5

						if ped_placed < (1 if is_low else 2):
							var sign_xz := node.position + out_dir * (setback + SIGN_SETBACK_EXTRA_M) + right_v * (half_w + SIGN_SHOULDER_OUT_M)
							var sy := _sample_ground(ground, sign_xz.x, sign_xz.z, node.position.y)
							if sy >= 0.35 and absf(sy - node.position.y) <= 2.2 and not _is_near_any_road_except(graph, Vector3(sign_xz.x, sy, sign_xz.z), eid, 0.8) and not graph.is_point_on_road(Vector3(sign_xz.x, sy, sign_xz.z), 0.65):
								var sign_pos := Vector3(sign_xz.x, sy, sign_xz.z)
								var yaw := atan2(-in_dir.x, -in_dir.z)
								_append_bucket(sign_buckets, "ped_crossing", Transform3D(Basis(Vector3.UP, yaw), sign_pos))
								post_positions.append(sign_pos)
								sign_count += 1
								ped_placed += 1

						if not is_low:
							# Turn arrow marking decal in incoming right-hand lane.
							if decal_count < MAX_MARKING_DECALS and edge.length_m >= setback + 10.5:
								var lane_off := half_w * 0.5 if not edge.one_way else 0.0
								var a_xz := node.position + out_dir * (setback + TURN_ARROW_BACK_M) + right_v * lane_off
								var a_yaw := atan2(-in_dir.x, -in_dir.z)
								var a_scale := Vector3(minf(2.2, edge.lane_width * 0.65), 1.0, 3.6)
								var marking: Transform3D = _marking_transform(edge.centerline, a_xz, a_yaw, a_scale, preview_downtown)
								_append_bucket(decal_buckets, "turn_arrow", marking)
								decal_count += 1

							# Crosswalk bars decal at non-downtown 4-way intersections (Downtown already has shader zebra bars).
							if not is_downtown_cw and decal_count < MAX_MARKING_DECALS and edge.length_m >= setback + 4.0:
								var cw_xz := node.position + out_dir * maxf(2.0, setback - 1.1)
								var cw_yaw := atan2(-in_dir.x, -in_dir.z)
								var cw_scale := Vector3(edge.total_width - 0.8, 1.0, 2.35)
								var marking: Transform3D = _marking_transform(edge.centerline, cw_xz, cw_yaw, cw_scale, preview_downtown)
								_append_bucket(decal_buckets, "crosswalk_bars", marking)
								decal_count += 1

					# Central street-name blade sign (Medium+ only).
					if not is_low and absf(n2.x) < 420.0 and absf(n2.y) < 420.0 and sign_count < MAX_SIGNS_TOTAL:
						var blade_pos := Vector3(node.position.x + 11.2, 0.0, node.position.z - 11.2)
						blade_pos.y = _sample_ground(ground, blade_pos.x, blade_pos.z, node.position.y)
						if blade_pos.y >= 0.35 and absf(blade_pos.y - node.position.y) <= 2.2 and not graph.is_point_on_road(blade_pos, 0.9):
							_append_bucket(sign_buckets, "palm_ave", Transform3D(Basis(Vector3.UP, -PI * 0.25), blade_pos))
							post_positions.append(blade_pos)
							sign_count += 1

		# Winding-road warning signs on sharp 2-branch bends (Medium+ only).
		elif not is_low and deg == 2 and sign_count < MAX_SIGNS_TOTAL:
			if _far_enough(n2, placed_winding, MIN_WINDING_SPACING_M):
				var eid_a := StringName(node.connected_edge_ids[0])
				var eid_b := StringName(node.connected_edge_ids[1])
				var ea := graph.edges.get(eid_a, null) as RoadGraph.RoadEdge
				var eb := graph.edges.get(eid_b, null) as RoadGraph.RoadEdge
				if ea != null and eb != null and node.incoming_dirs.has(eid_a) and node.incoming_dirs.has(eid_b):
					var dir_a := -(node.incoming_dirs[eid_a] as Vector3)
					var dir_b := -(node.incoming_dirs[eid_b] as Vector3)
					if rad_to_deg(dir_a.angle_to(dir_b)) < 146.0:
						var in_dir := node.incoming_dirs[eid_a] as Vector3
						var right_v := in_dir.cross(Vector3.UP).normalized()
						var half_w := ea.total_width * 0.5
						var sign_xz := node.position + dir_a * 8.0 + right_v * (half_w + SIGN_SHOULDER_OUT_M)
						var sy := _sample_ground(ground, sign_xz.x, sign_xz.z, node.position.y)
						if sy >= 0.35 and absf(sy - node.position.y) <= 2.2 and not graph.is_point_on_road(Vector3(sign_xz.x, sy, sign_xz.z), 0.7):
							var sign_pos := Vector3(sign_xz.x, sy, sign_xz.z)
							var yaw := atan2(-in_dir.x, -in_dir.z)
							_append_bucket(sign_buckets, "winding_road", Transform3D(Basis(Vector3.UP, yaw), sign_pos))
							post_positions.append(sign_pos)
							placed_winding.append(n2)
							sign_count += 1

	# 2. Speed limit 35 signs spaced cleanly along mid-speed main corridors (Medium+ only).
	if not is_low:
		for edge_var: Variant in graph.edges.values():
			if sign_count >= MAX_SIGNS_TOTAL:
				break
			var edge := edge_var as RoadGraph.RoadEdge
			if edge == null or edge.length_m < 75.0 or edge.centerline.size() < 4:
				continue
			if edge.speed_limit_kph > 90.0:
				continue
			var mid_i := edge.centerline.size() / 2
			var p0 := edge.centerline[maxi(0, mid_i - 1)]
			var p1 := edge.centerline[mini(edge.centerline.size() - 1, mid_i + 1)]
			var mid := edge.centerline[mid_i]
			var m2 := Vector2(mid.x, mid.z)
			if not _far_enough(m2, placed_speed, MIN_SPEED_SPACING_M):
				continue
			var fwd := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			if fwd.length_squared() < 0.01:
				continue
			fwd = fwd.normalized()
			var right_v := fwd.cross(Vector3.UP).normalized()
			var sxz := mid + right_v * (edge.total_width * 0.5 + SIGN_SHOULDER_OUT_M)
			var sy := _sample_ground(ground, sxz.x, sxz.z, mid.y)
			if sy < 0.35 or absf(sy - mid.y) > 2.2:
				continue
			var sign_pos := Vector3(sxz.x, sy, sxz.z)
			if graph.is_point_on_road(sign_pos, 0.7):
				continue
			var yaw := atan2(-fwd.x, -fwd.z)
			_append_bucket(sign_buckets, "speed_limit_35", Transform3D(Basis(Vector3.UP, yaw), sign_pos))
			post_positions.append(sign_pos)
			placed_speed.append(m2)
			sign_count += 1

	# 3. Roadside stop parking-stall T markings (Medium+ only).
	# HeroRoadsideStop apron is 0.28 m thick centred at -0.02 m -> top surface at +0.12 m.
	# Zero duplicate surfaces or colliders — decals lift +0.022 m above apron top (+0.142 m).
	if not is_low:
		var stops_root := world.get_node_or_null("_RoadsideStops")
		if stops_root != null:
			for ch: Node in stops_root.get_children():
				var stop_node := ch as Node3D
				if stop_node == null or not stop_node.name.begins_with("Stop_"):
					continue
				if decal_count >= MAX_MARKING_DECALS:
					break
				var forward := stop_node.transform.basis * Vector3(0.0, 0.0, 1.0)
				var right := stop_node.transform.basis * Vector3(1.0, 0.0, 0.0)
				var deck_y := stop_node.position.y + 0.142
				var yaw := stop_node.rotation.y
				for side: float in [-6.2, 6.2]:
					var p := Vector3(stop_node.position.x, deck_y, stop_node.position.z) + forward * 6.9 + right * side
					var t_xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(2.4, 1.0, 2.4)), p)
					_append_bucket(decal_buckets, "parking_t", t_xf)
					decal_count += 1

	# 4. Emit batched MultiMesh instances for all signs (1 draw per mesh/material bucket).
	var signs_grp := _emit_sign_multimeshes(root, sign_buckets, sign_cull)

	# 5. Emit batched single-StaticBody3D thin post colliders (PhysicsLayers.PROP, matches RoadSigns).
	# Parent inside RoadControlSigns so headless road_clearance_audit groups SignPosts with its
	# sibling MultiMeshInstance3D batch (otherwise dummy renderer identity transforms trigger false INVISIBLE COLLIDER).
	if not post_positions.is_empty():
		var body := StaticBody3D.new()
		body.name = "SignPosts"
		body.collision_layer = PhysicsLayers.PROP
		body.collision_mask = 0
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.065
		cyl.height = 2.4
		for p: Vector3 in post_positions:
			var cs := CollisionShape3D.new()
			cs.shape = cyl
			cs.position = p + Vector3.UP * (cyl.height * 0.5)
			body.add_child(cs)
		(signs_grp if signs_grp != null else root).add_child(body)

	# 6. Emit batched MultiMesh road marking decals (zero colliders, depth_draw_disabled).
	if not is_low and not decal_buckets.is_empty():
		_emit_decal_multimeshes(root, decal_buckets, decal_cull)

	return root


## Optional district-chunk hook for service-road/parking accents (lightweight; 0 draws on Low).
static func dress_chunk(chunk: DistrictChunk3D, exclusions: Array[Vector3] = []) -> void:
	if Engine.is_editor_hint() or chunk == null or not is_instance_valid(chunk):
		return
	if _is_low_quality():
		return
	if chunk.district_id not in ["harbor_industrial", "suburbs_east", "marina_beach"]:
		return
	var host: Node3D = chunk._gen_root if chunk._gen_root != null and is_instance_valid(chunk._gen_root) else chunk
	if host.get_node_or_null("Step6_DistrictRoadDetails") != null:
		return
	var candidates := _chunk_service_candidates(chunk.district_id)
	var chosen := Vector3.INF
	for cand: Vector3 in candidates:
		var ty := chunk.sample_local_terrain_y(cand.x, cand.z)
		var p := Vector3(cand.x, ty, cand.z)
		if not chunk._is_on_dry_land(p, 0.75):
			continue
		if chunk._is_excluded(p, exclusions):
			continue
		if not chunk._is_clear_of_roads(p, 6.5):
			continue
		if not chunk._is_clear_of_airfield(p, 12.0):
			continue
		var pad := 4.0
		var tr := Rect2(p.x - pad, p.z - pad, pad * 2.0, pad * 2.0)
		var hit_bldg := false
		for br: Rect2 in chunk.building_rects:
			if tr.intersects(br):
				hit_bldg = true
				break
		if hit_bldg:
			continue
		chosen = p
		break
	if not chosen.is_finite():
		return
	var group := Node3D.new()
	group.name = "Step6_DistrictRoadDetails"
	group.position = chosen
	host.add_child(group)
	# Subtle non-colliding weathered parking apron accent using Step 6 service road section.
	var glb_path := str(SERVICE_GLBS["short"])
	if ResourceLoader.exists(glb_path):
		var vis := VehicleVisuals.instantiate_glb(glb_path)
		if vis != null:
			vis.name = "ServiceApron"
			vis.position = Vector3(0.0, 0.015, 0.0)
			var mat := get_pbr_material("service_road_concrete", 0.84, 0.0)
			if mat != null:
				for n: Node in vis.find_children("*", "MeshInstance3D", true, false):
					var mi := n as MeshInstance3D
					if mi != null:
						mi.material_override = mat
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						mi.visibility_range_end = 175.0
			group.add_child(vis)


## Public helper so other modules/tests can reuse Step 6 1K PBR sets cleanly.
static func get_pbr_material(tex_name: String, rough := 0.82, metal := 0.0) -> StandardMaterial3D:
	if _pbr_cache.has(tex_name):
		return _pbr_cache[tex_name] as StandardMaterial3D
	var dir := TEX_ROOT + tex_name + "/"
	var alb := Build._load_tex(dir + "albedo.png")
	if alb == null:
		return null
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	m.albedo_color = Color.WHITE
	m.roughness = rough
	m.metallic = metal
	var nrm := Build._load_tex(dir + "normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
	var is_low := _is_low_quality()
	if not is_low:
		var rgh := Build._load_tex(dir + "roughness.png")
		if rgh != null:
			m.roughness_texture = rgh
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if is_low else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_pbr_cache[tex_name] = m
	return m


# --- Internal MultiMesh & Geometry Builders -----------------------------------

const SIGN_CELL_M := 220.0
const DECAL_CELL_M := 160.0


static func _group_by_cell(xforms: Array[Transform3D], cell_m: float) -> Dictionary:
	var cells: Dictionary = {} # Vector2i -> Array[Transform3D]
	for xf: Transform3D in xforms:
		var cid := Vector2i(floori(xf.origin.x / cell_m), floori(xf.origin.z / cell_m))
		if not cells.has(cid):
			var arr: Array[Transform3D] = []
			cells[cid] = arr
		(cells[cid] as Array[Transform3D]).append(xf)
	return cells


static func _emit_sign_multimeshes(root: Node3D, buckets: Dictionary, cull_dist: float) -> Node3D:
	if buckets.is_empty():
		return null
	var signs_grp := Node3D.new()
	signs_grp.name = "RoadControlSigns"
	root.add_child(signs_grp)
	var pole_mat := get_pbr_material("galvanized_sign_pole", 0.44, 0.72)
	var face_mat := _get_sign_atlas_mat()
	var is_low := _is_low_quality()

	# Bucket per ~220 m spatial cell so Godot's AABB-center visibility_range_end never
	# culls distant signs/decals across the 2.4 km island (keeps Low draw counts low too).
	for key_var: Variant in buckets.keys():
		var key := str(key_var)
		var all_xforms: Array[Transform3D] = buckets[key]
		if all_xforms.is_empty():
			continue
		var parts := _load_sign_parts(key)
		if parts.is_empty():
			continue
		var cells := _group_by_cell(all_xforms, SIGN_CELL_M)
		for cid_var: Variant in cells.keys():
			var cid: Vector2i = cid_var
			var xforms: Array[Transform3D] = cells[cid]
			for part_idx in parts.size():
				var part: Dictionary = parts[part_idx]
				var mesh := part["mesh"] as Mesh
				var is_face := bool(part["is_face"])
				var local_xf := part["local_xf"] as Transform3D
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = mesh
				mm.instance_count = xforms.size()
				var mesh_aabb := mesh.get_aabb()
				var bounds := AABB()
				for i in xforms.size():
					var tf := xforms[i] * local_xf
					mm.set_instance_transform(i, tf)
					var ib := tf * mesh_aabb
					bounds = ib if i == 0 else bounds.merge(ib)
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "Sign_%s_%d_%d_%d" % [key, cid.x, cid.y, part_idx]
				mmi.multimesh = mm
				mmi.material_override = face_mat if is_face else pole_mat
				mmi.custom_aabb = bounds.grow(0.35)
				mmi.visibility_range_end = cull_dist + bounds.size.length() * 0.5
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				signs_grp.add_child(mmi)
	return signs_grp


static func _emit_decal_multimeshes(root: Node3D, buckets: Dictionary, cull_dist: float) -> void:
	var grp := Node3D.new()
	grp.name = "RoadMarkingDecals"
	root.add_child(grp)
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0) # lies in XZ plane with normal +Y

	for key_var: Variant in buckets.keys():
		var key := str(key_var)
		var all_xforms: Array[Transform3D] = buckets[key]
		if all_xforms.is_empty():
			continue
		var mat := _get_decal_mat(key)
		if mat == null:
			continue
		var cells := _group_by_cell(all_xforms, DECAL_CELL_M)
		for cid_var: Variant in cells.keys():
			var cid: Vector2i = cid_var
			var xforms: Array[Transform3D] = cells[cid]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = quad
			mm.instance_count = xforms.size()
			var base_aabb := quad.get_aabb()
			var bounds := AABB()
			for i in xforms.size():
				mm.set_instance_transform(i, xforms[i])
				var ib := xforms[i] * base_aabb
				bounds = ib if i == 0 else bounds.merge(ib)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Decal_%s_%d_%d" % [key, cid.x, cid.y]
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.custom_aabb = bounds.grow(0.25)
			mmi.visibility_range_end = cull_dist + bounds.size.length() * 0.5
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			grp.add_child(mmi)


static func _load_sign_parts(key: String) -> Array:
	if _sign_mesh_cache.has(key):
		return _sign_mesh_cache[key] as Array
	var path := str(SIGN_GLBS.get(key, ""))
	var parts: Array = []
	if not path.is_empty() and ResourceLoader.exists(path):
		var glb := VehicleVisuals.instantiate_glb(path)
		if glb != null:
			for n: Node in glb.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				var xf := Transform3D.IDENTITY
				var cur: Node = mi
				while cur != null and cur != glb:
					if cur is Node3D:
						xf = (cur as Node3D).transform * xf
					cur = cur.get_parent()
				var is_face := mi.name.begins_with("PlateFront")
				parts.append({"mesh": mi.mesh, "is_face": is_face, "local_xf": xf})
			glb.free()
	_sign_mesh_cache[key] = parts
	return parts


static func _get_sign_atlas_mat() -> StandardMaterial3D:
	if _sign_atlas_mat != null:
		return _sign_atlas_mat
	var m := StandardMaterial3D.new()
	var tex := Build._load_tex(SIGN_ATLAS_PATH)
	if tex != null:
		m.albedo_texture = tex
	m.albedo_color = Color.WHITE
	m.roughness = 0.42
	m.metallic = 0.14
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if not _is_low_quality() else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sign_atlas_mat = m
	return m


static func _get_decal_mat(key: String) -> StandardMaterial3D:
	if _decal_mats.has(key):
		return _decal_mats[key] as StandardMaterial3D
	var atlas := Build._load_tex(DECAL_ATLAS_PATH)
	if atlas == null:
		return null
	if _decal_uv.is_empty():
		_decal_uv = Build._load_json_dict(DECAL_JSON_PATH)
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.albedo_color = Color(0.88, 0.87, 0.83, 0.90)
	m.roughness = 0.86
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if _decal_uv.has(key):
		var r: Dictionary = _decal_uv[key]
		var u0 := float(r.get("u0", 0.0))
		var v0 := float(r.get("v0", 0.0))
		var u1 := float(r.get("u1", 1.0))
		var v1 := float(r.get("v1", 1.0))
		m.uv1_scale = Vector3(u1 - u0, v1 - v0, 1.0)
		m.uv1_offset = Vector3(u0, v0, 0.0)
	_decal_mats[key] = m
	return m


static func _chunk_service_candidates(district_id: String) -> Array[Vector3]:
	match district_id:
		"harbor_industrial":
			return [Vector3(28.0, 0.0, 26.0), Vector3(-28.0, 0.0, 26.0), Vector3(36.0, 0.0, -24.0)]
		"suburbs_east":
			return [Vector3(34.0, 0.0, -28.0), Vector3(-34.0, 0.0, -28.0), Vector3(26.0, 0.0, 32.0)]
		"marina_beach":
			return [Vector3(-34.0, 0.0, 24.0), Vector3(34.0, 0.0, -24.0)]
		_:
			return []


static func _marking_transform(centerline: PackedVector3Array, at: Vector3, yaw: float, dimensions: Vector3, preview_downtown: bool) -> Transform3D:
	var rotation := Basis(Vector3.UP, yaw)
	if not preview_downtown:
		at.y = _nearest_centerline_y(centerline, at) + DECAL_Y_BIAS
		return Transform3D(rotation.scaled(dimensions), at)
	var basis: Basis = rotation * Basis.from_scale(dimensions)
	var half_length: Vector3 = basis.z * 0.5
	var start_y: float = _nearest_centerline_y(centerline, at - half_length)
	var end_y: float = _nearest_centerline_y(centerline, at + half_length)
	# Preserve the footprint in XZ and put both ends of the unit plane above the road.
	basis.z.y = end_y - start_y
	basis.y = basis.z.cross(basis.x).normalized()
	at.y = (start_y + end_y) * 0.5 + DECAL_Y_BIAS
	return Transform3D(basis, at)


static func _append_bucket(buckets: Dictionary, key: String, xf: Transform3D) -> void:
	if not buckets.has(key):
		var arr: Array[Transform3D] = []
		buckets[key] = arr
	(buckets[key] as Array[Transform3D]).append(xf)


static func _far_enough(p: Vector2, existing: Array[Vector2], min_dist: float) -> bool:
	var min_sq := min_dist * min_dist
	for e: Vector2 in existing:
		if p.distance_squared_to(e) < min_sq:
			return false
	return true


static func _sample_ground(ground: Callable, x: float, z: float, fallback_y: float) -> float:
	if ground.is_valid():
		return float(ground.call(x, z))
	return fallback_y


static func _is_near_any_road_except(graph: RoadGraph, pos: Vector3, ignore_eid: StringName, margin_m: float) -> bool:
	var nearby := graph.get_nearby_edge_ids(pos, 24.0)
	for eid: StringName in nearby:
		if eid == ignore_eid:
			continue
		var edge := graph.edges.get(eid, null) as RoadGraph.RoadEdge
		if edge == null or edge.centerline.size() < 2:
			continue
		for i in edge.centerline.size() - 1:
			var a := edge.centerline[i]
			var b := edge.centerline[i + 1]
			var abx := b.x - a.x
			var abz := b.z - a.z
			var denom := abx * abx + abz * abz
			var t := clampf(((pos.x - a.x) * abx + (pos.z - a.z) * abz) / denom, 0.0, 1.0) if denom > 0.0001 else 0.0
			var cp := a.lerp(b, t)
			if absf(pos.y - cp.y) > RoadGraph.VERTICAL_TOLERANCE_M:
				continue
			var dx := pos.x - cp.x
			var dz := pos.z - cp.z
			var rr := edge.total_width * 0.5 + margin_m
			if dx * dx + dz * dz <= rr * rr:
				return true
	return false


static func _nearest_centerline_y(cl: PackedVector3Array, target: Vector3) -> float:
	var best_y := cl[0].y
	var best_d2 := 1e12
	for i in cl.size() - 1:
		var a := cl[i]
		var b := cl[i + 1]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var denom := abx * abx + abz * abz
		var t := clampf(((target.x - a.x) * abx + (target.z - a.z) * abz) / denom, 0.0, 1.0) if denom > 0.0001 else 0.0
		var px := a.x + abx * t
		var pz := a.z + abz * t
		var dx := target.x - px
		var dz := target.z - pz
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_y = lerpf(a.y, b.y, t)
	return best_y


static func _is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var sm: Node = (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and sm.has_method("get_effective_quality"):
			return str(sm.call("get_effective_quality")) == "low"
	return false
