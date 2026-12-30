@tool
class_name RoadSpline3D
extends Path3D
## Editor-editable 3D spline road, highway, bridge, or mountain road builder.
## Generates an indexed asphalt ribbon ArrayMesh + solid volumetric Jolt deck prisms on Layer 2,
## optional bridge guardrails, and registers 2 opposing traffic lanes with WorldRegistry.

@export var road_id := "highway"
@export var road_width := 14.0:
	set(v):
		road_width = maxf(4.0, v)
		if is_inside_tree():
			rebuild()

@export var sample_interval := 10.0:
	set(v):
		sample_interval = maxf(3.0, v)
		if is_inside_tree():
			rebuild()

@export var speed_limit_mps := 26.0
@export var closed_loop := false
@export var add_guardrails := false
## Leave this much of each end without a guardrail, so a junction mouth at a bridge
## end stays open (a side road met the rail there and pinned turning traffic).
@export var guardrail_end_trim_m: float = 0.0
@export var register_traffic_lanes := true
@export var surface_y_offset := 0.14
@export var conform_to_terrain := true
@export var trim_start_m := 0.0
@export var trim_end_m := 0.0

var baked_surface_pts: PackedVector3Array = PackedVector3Array()
var ref_splines: Array = []
var level_turns: Array[Vector3] = []
## Drop-off rails (Will, 2026-12-20: "Add gard rails"): where the ground beside an edge
## sits more than MAX_SHOULDER_DROP below the deck, the sloped shoulder cannot reach it,
## so build_drop_rails() puts a solid guard rail on that edge. Filled by rebuild().
const MAX_SHOULDER_DROP := 3.0
## Drop rails decide their openings this often along the edge (road plan 2026-12-22, Task 3).
const DROP_RAIL_STEP_M := 1.5
# Southern river-mouth span and the short approaches that meet its banks.
const SOUTH_RING_CROSSING := Rect2(-360.0, 580.0, 165.0, 105.0)
var _rail_pts: Array[Vector3] = []
var _rail_rights: Array[Vector3] = []
var _edge_drop_l := PackedFloat32Array()
var _edge_drop_r := PackedFloat32Array()
## [{side: -1.0 or 1.0, from, to: Vector3 (centreline), length: float, edge: PackedVector3Array
## (the rail's line along the asphalt edge)}] in world space (audits read this).
var drop_rail_runs: Array[Dictionary] = []

static func make_smooth_curve(pts: Array[Vector3], closed: bool, tension := 0.30) -> Curve3D:
	var c := Curve3D.new()
	var n := pts.size()
	if n < 2:
		for p in pts:
			c.add_point(p)
		return c
	for i in range(n):
		var prev := pts[(i - 1 + n) % n] if closed else pts[maxi(i - 1, 0)]
		var nxt := pts[(i + 1) % n] if closed else pts[mini(i + 1, n - 1)]
		var tangent := (nxt - prev) * tension
		tangent.y = clampf(tangent.y, -4.5, 4.5)
		c.add_point(pts[i], -tangent, tangent)
	if closed and pts[0].distance_to(pts[n - 1]) > 0.05:
		var t0 := (pts[1] - pts[n - 1]) * tension
		t0.y = clampf(t0.y, -4.5, 4.5)
		c.add_point(pts[0], -t0, t0)
	return c

func _ready() -> void:
	if curve != null and curve.point_count >= 2:
		rebuild()

func rebuild() -> void:
	for ch in get_children():
		ch.queue_free()
	if curve == null or curve.point_count < 2:
		return

	var total_len := curve.get_baked_length()
	if total_len < 4.0:
		return
	var d_start := clampf(trim_start_m, 0.0, maxf(0.0, total_len - 6.0))
	var d_end := maxf(d_start + 6.0, total_len - maxf(0.0, trim_end_m))
	var active_len := d_end - d_start
	var steps := maxi(4, int(ceil(active_len / sample_interval)))
	var pts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	var ups: Array[Vector3] = []
	baked_surface_pts.clear()

	var wr_terrain: Node = get_node_or_null("/root/WorldRegistry") if not Engine.is_editor_hint() else null
	var island_terrain: IslandTerrain3D = null
	var p_iter: Node = get_parent()
	while p_iter != null and island_terrain == null:
		island_terrain = p_iter.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
		p_iter = p_iter.get_parent()

	var half_w := road_width * 0.5
	# The ground under each sample and its banks (highest, as a road height), or -INF.
	var ground := PackedFloat32Array()
	for i in range(steps + 1):
		var d := minf(d_start + float(i) * (active_len / float(steps)), d_end)
		var raw_p := curve.sample_baked(d, true)
		var p_next := curve.sample_baked(minf(d + 1.0, total_len), true)
		var p_prev := curve.sample_baked(maxf(d - 1.0, 0.0), true)
		var fwd_3d := p_next - p_prev
		var fwd := Vector3(fwd_3d.x, 0.0, fwd_3d.z)
		if fwd.length_squared() < 0.0001:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up_n := Vector3.UP
		if fwd_3d.length_squared() >= 0.0001:
			up_n = right.cross(fwd_3d.normalized()).normalized()
			if up_n.y < 0.0:
				up_n = -up_n
		var p := raw_p + Vector3(0.0, surface_y_offset, 0.0)
		# Ease the elevated approaches toward the valley floor. Keep the shop
		# apron, junctions and bridge abutment fixed. The terrain clamp below
		# still protects the asphalt wherever the ground rises to meet it.
		if road_id == "central_west_stops_link":
			# Leave a full smoothing window either side of the S200 junction.
			var valley := smoothstep(225.0, 260.0, p.z) * (1.0 - smoothstep(268.0, 315.0, p.z))
			var north := smoothstep(30.0, 79.0, p.z) * (1.0 - smoothstep(113.0, 151.0, p.z))
			p.y -= 1.7 * (north + valley)
		var ty_seen := -999.0
		if conform_to_terrain:
			var gp := to_global(raw_p)
			var gp_l := to_global(raw_p - right * half_w)
			var gp_r := to_global(raw_p + right * half_w)
			var ty := -999.0
			if island_terrain != null:
				ty = maxf(
					island_terrain.sample_height(gp.x, gp.z),
					maxf(
						island_terrain.sample_height(gp_l.x, gp_l.z),
						island_terrain.sample_height(gp_r.x, gp_r.z)
					)
				)
			elif wr_terrain != null and wr_terrain.has_method("get_terrain_height"):
				ty = maxf(
					float(wr_terrain.call("get_terrain_height", gp.x, gp.z)),
					maxf(
						float(wr_terrain.call("get_terrain_height", gp_l.x, gp_l.z)),
						float(wr_terrain.call("get_terrain_height", gp_r.x, gp_r.z))
					)
				)
			ty_seen = ty
			if ty > -900.0:
				var local_ty := to_local(Vector3(gp.x, ty + surface_y_offset, gp.z)).y
				p.y = maxf(p.y, local_ty)
		var ground_y := -INF
		if conform_to_terrain and ty_seen > -900.0 and island_terrain != null:
			# The banks too: a cutting just past the shoulder would grow a wall if the road sank.
			for out_m: float in [2.5, 5.0]:
				var gb_l := to_global(raw_p - right * (half_w + out_m))
				var gb_r := to_global(raw_p + right * (half_w + out_m))
				ty_seen = maxf(ty_seen, maxf(island_terrain.sample_height(gb_l.x, gb_l.z), island_terrain.sample_height(gb_r.x, gb_r.z)))
		if conform_to_terrain and ty_seen > -900.0:
			ground_y = to_local(Vector3(0.0, ty_seen + surface_y_offset, 0.0) + to_global(raw_p) * Vector3(1, 0, 1)).y
		ground.append(ground_y)
		pts.append(p)
		rights.append(right)
		ups.append(up_n)

	# Smooth vertical profile so no road segment spikes into an undriveable cliff grade.
	# Uses a multi-pass moving average that respects closed loops and preserves endpoints.
	if conform_to_terrain and pts.size() >= 4:
		var smooth_passes := 8 if closed_loop else 4
		var n_pts := pts.size()
		var y_buf := PackedFloat32Array()
		y_buf.resize(n_pts)
		for _pass_i in range(smooth_passes):
			for i in range(n_pts):
				if not closed_loop and (i == 0 or i == n_pts - 1):
					y_buf[i] = pts[i].y
					continue
				var prev_i := (i - 1 + n_pts - 1) % (n_pts - 1) if closed_loop else i - 1
				var next_i := (i + 1) % (n_pts - 1) if closed_loop else i + 1
				y_buf[i] = pts[prev_i].y * 0.25 + pts[i].y * 0.5 + pts[next_i].y * 0.25
			for i in range(n_pts):
				pts[i].y = y_buf[i]
		# Enforce max longitudinal grade (~0.24 m/m, ~13.5 deg; comfortably above normal.y >= 0.80).
		const MAX_GRADE := 0.24
		var grade_iters := 36 if closed_loop else 32
		for _g in range(grade_iters):
			for i in range(1, n_pts):
				var dxz := Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
				var max_dy := maxf(0.15, dxz * MAX_GRADE)
				var dy := pts[i].y - pts[i - 1].y
				if absf(dy) > max_dy:
					var mid_y := (pts[i].y + pts[i - 1].y) * 0.5
					var half_allowed := max_dy * 0.5
					if dy > 0.0:
						pts[i - 1].y = mid_y - half_allowed
						pts[i].y = mid_y + half_allowed
					else:
						pts[i - 1].y = mid_y + half_allowed
						pts[i].y = mid_y - half_allowed
			if closed_loop:
				pts[n_pts - 1].y = pts[0].y
		# Ease into level intersections while preserving the longitudinal grade limit.
		for turn in level_turns:
			var nearest := 0
			for i in range(n_pts):
				var d := pts[i] - turn
				var prev := pts[nearest] - turn
				if d.x * d.x + d.z * d.z < prev.x * prev.x + prev.z * prev.z:
					nearest = i
			var deck_y := pts[nearest].y
			for i in range(n_pts):
				var delta := pts[i] - pts[nearest]
				var dist := Vector2(delta.x, delta.z).length()
				var rise := maxf(0.0, dist - 22.0) * MAX_GRADE
				pts[i].y = clampf(pts[i].y, deck_y - rise, deck_y + rise)
		# Harmonize junction/overlap heights to higher-priority splines so overlapping
		# RoadCollider ribbons stay within ~0.02m of each other (eliminates road.height seams).
		var pinned := PackedByteArray()
		pinned.resize(n_pts)
		if not ref_splines.is_empty():
			var snap_pad := half_w + 1.5 + trim_start_m
			var blend_pad := half_w + 14.0
			# Only the segments near this road can affect it: collect them once, in order.
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for p in pts:
				var g := to_global(p)
				lo = lo.min(Vector2(g.x, g.z))
				hi = hi.max(Vector2(g.x, g.z))
			var seg_a := PackedVector3Array()
			var seg_b := PackedVector3Array()
			var seg_hw := PackedFloat64Array()
			for ref_var: Variant in ref_splines:
				var rs := ref_var as RoadSpline3D
				if rs == null or rs == self or rs.baked_surface_pts.size() < 2:
					continue
				var rpts: PackedVector3Array = rs.baked_surface_pts
				var ref_hw := rs.road_width * 0.5
				var reach := ref_hw + blend_pad
				for j in range(rpts.size() - 1):
					var a := rpts[j]
					var b := rpts[j + 1]
					if maxf(a.x, b.x) + reach < lo.x or minf(a.x, b.x) - reach > hi.x or maxf(a.z, b.z) + reach < lo.y or minf(a.z, b.z) - reach > hi.y:
						continue
					seg_a.append(a)
					seg_b.append(b)
					seg_hw.append(ref_hw)
			for i in range(n_pts):
				var gp_i := to_global(pts[i])
				var best_d := 1e9
				var best_y := 0.0
				for k in seg_a.size():
					var a := seg_a[k]
					var b := seg_b[k]
					var r_hw := seg_hw[k]
					var eff_blend := r_hw + blend_pad
					var min_x := minf(a.x, b.x) - eff_blend
					var max_x := maxf(a.x, b.x) + eff_blend
					var min_z := minf(a.z, b.z) - eff_blend
					var max_z := maxf(a.z, b.z) + eff_blend
					if gp_i.x < min_x or gp_i.x > max_x or gp_i.z < min_z or gp_i.z > max_z:
						continue
					var abx := b.x - a.x
					var abz := b.z - a.z
					var denom := abx * abx + abz * abz
					var t := 0.0
					if denom > 0.0001:
						t = clampf(((gp_i.x - a.x) * abx + (gp_i.z - a.z) * abz) / denom, 0.0, 1.0)
					var dx := gp_i.x - (a.x + abx * t)
					var dz := gp_i.z - (a.z + abz * t)
					var d := sqrt(dx * dx + dz * dz) - r_hw
					if d < best_d:
						best_d = d
						best_y = lerpf(a.y, b.y, t)
				if best_d <= blend_pad:
					var local_ref_y := to_local(Vector3(gp_i.x, best_y, gp_i.z)).y
					if best_d <= snap_pad:
						pts[i].y = local_ref_y
						pinned[i] = 1
					else:
						var w := 1.0 - smoothstep(snap_pad, blend_pad, best_d)
						pts[i].y = lerpf(pts[i].y, local_ref_y, w)
			# Smooth transitions into pinned overlap points.
			for _sp in range(3):
				for i in range(n_pts):
					if pinned[i] == 1:
						y_buf[i] = pts[i].y
						continue
					if not closed_loop and (i == 0 or i == n_pts - 1):
						y_buf[i] = pts[i].y
						continue
					var prev_i := (i - 1 + n_pts - 1) % (n_pts - 1) if closed_loop else i - 1
					var next_i := (i + 1) % (n_pts - 1) if closed_loop else i + 1
					y_buf[i] = pts[prev_i].y * 0.25 + pts[i].y * 0.5 + pts[next_i].y * 0.25
				for i in range(n_pts):
					pts[i].y = y_buf[i]
		# Relaxation alone can leave short samples above the grade limit. Carry
		# summit heights down each approach, including across a loop seam.
		for direction: int in [1, -1]:
			var last := n_pts - 1
			for step in range(1, last * (2 if closed_loop else 1) + 1):
				var i := step if step <= last else step - last
				if direction < 0:
					i = last - i
				var prev_i := i - direction
				var delta := pts[i] - pts[prev_i]
				pts[i].y = maxf(pts[i].y, pts[prev_i].y - Vector2(delta.x, delta.z).length() * MAX_GRADE)
				if closed_loop and (i == 0 or i == last):
					pts[0].y = maxf(pts[0].y, pts[last].y)
					pts[last].y = pts[0].y
		_ease_grade_breaks(pts, pinned, closed_loop, ground)
		if road_id in ["river_bridge_0", "spur_smuggler_cave"]:
			_round_grade_transitions(pts, rights, ups)
			n_pts = pts.size()
		# Recompute surface normals after vertical smoothing.
		for i in range(n_pts):
			var p_p := pts[(i - 1 + n_pts - 1) % (n_pts - 1)] if closed_loop else pts[maxi(i - 1, 0)]
			var p_n := pts[(i + 1) % (n_pts - 1)] if closed_loop else pts[mini(i + 1, n_pts - 1)]
			var f3 := p_n - p_p
			if f3.length_squared() >= 0.0001:
				var un := rights[i].cross(f3.normalized()).normalized()
				ups[i] = -un if un.y < 0.0 else un

	if closed_loop and pts.size() >= 3:
		pts[pts.size() - 1] = pts[0]
		rights[rights.size() - 1] = rights[0]
		ups[ups.size() - 1] = ups[0]

	baked_surface_pts.resize(pts.size())
	for i in range(pts.size()):
		baked_surface_pts[i] = to_global(pts[i])

	# Sloped shoulders: one outer point per side per row, shared by the visual
	# embankment and the collider so the drivable/walkable surface matches what is
	# drawn. The shoulder reaches down to the (carved) grass instead of ending in
	# a vertical collider wall, so cars and people can roll off and back on.
	var shoulder_l: Array[Vector3] = []
	var shoulder_r: Array[Vector3] = []
	_rail_pts = pts.duplicate()
	_rail_rights = rights.duplicate()
	_edge_drop_l.resize(pts.size())
	_edge_drop_r.resize(pts.size())
	drop_rail_runs.clear()
	for i in pts.size():
		_edge_drop_l[i] = _edge_below(pts[i], -rights[i], half_w, island_terrain, wr_terrain)
		_edge_drop_r[i] = _edge_below(pts[i], rights[i], half_w, island_terrain, wr_terrain)
		shoulder_l.append(_shoulder_point(pts[i], -rights[i], half_w, _edge_drop_l[i], island_terrain))
		shoulder_r.append(_shoulder_point(pts[i], rights[i], half_w, _edge_drop_r[i], island_terrain))

	# Build indexed asphalt mesh with sloped side embankments (4 verts per row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist_m := 0.0

	for i in pts.size():
		if i > 0:
			dist_m += pts[i].distance_to(pts[i - 1])
		var p := pts[i]
		var r := rights[i]
		var u := ups[i]
		var n_left := (u - r * 0.42).normalized()
		var n_right := (u + r * 0.42).normalized()
		var v := dist_m / 8.0
		st.set_normal(n_left)
		st.set_uv(Vector2(-0.15, v))
		st.add_vertex(shoulder_l[i])
		st.set_normal(u)
		st.set_uv(Vector2(0.0, v))
		st.add_vertex(p - r * half_w)
		st.set_normal(u)
		st.set_uv(Vector2(1.0, v))
		st.add_vertex(p + r * half_w)
		st.set_normal(n_right)
		st.set_uv(Vector2(1.15, v))
		st.add_vertex(shoulder_r[i])

	for i in range(pts.size() - 1):
		var base := i * 4
		for q in range(3):
			var i0 := base + q
			var i1 := i0 + 1
			var i2 := i0 + 4
			var i3 := i0 + 5
			# Clockwise from above (+Y normal) so cull_back renders the top road surface cleanly
			st.add_index(i0)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i3)

	st.generate_tangents()
	var mesh := st.commit()

	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.mesh = mesh
	mi.material_override = Build.road_mat()
	# A shared material also paints wide roads. Suppress only the extra lane dividers here.
	if road_width < 14.0:
		mi.set_instance_shader_parameter(&"quarter_dashes", 0.0)
	# Clip road surfaces at the camera plane, never by distance to the batch centre.
	mi.visibility_range_end = 0.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Closed volumetric ConcavePolygonShape3D shell: exact top deck (+Y) out to the
	# asphalt edge, sloped shoulders that match the visual embankment down to the
	# grass, outer skirts 0.8m deep below the shoulder foot (buried under terrain),
	# and a bottom face. No internal walls between segments.
	const DECK_THICKNESS_M := 0.8
	var body := StaticBody3D.new()
	body.name = "RoadCollider"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var col_pts: Array[Vector3] = pts.duplicate()
	var col_sl: Array[Vector3] = shoulder_l.duplicate()
	var col_sr: Array[Vector3] = shoulder_r.duplicate()
	if not closed_loop and col_pts.size() >= 2:
		var fwd_s := (col_pts[1] - col_pts[0])
		fwd_s.y = 0.0
		if fwd_s.length_squared() > 0.0001:
			var ext_s := fwd_s.normalized() * 0.65
			col_pts[0] -= ext_s
			col_sl[0] -= ext_s
			col_sr[0] -= ext_s
		var last := col_pts.size() - 1
		var fwd_e := (col_pts[last] - col_pts[last - 1])
		fwd_e.y = 0.0
		# The cave ends inside its rail. A horizontal extension would flatten
		# its last collision span and leave a step beside the graded turn bays.
		if road_id != "spur_smuggler_cave" and fwd_e.length_squared() > 0.0001:
			var ext_e := fwd_e.normalized() * 0.65
			col_pts[last] += ext_e
			col_sl[last] += ext_e
			col_sr[last] += ext_e
	var deck_drop := Vector3(0.0, -DECK_THICKNESS_M, 0.0)
	var col_faces := PackedVector3Array()
	var bridge_shell := road_id in ["river_bridge_1", "river_bridge_2"]
	var show_shell := bridge_shell or road_id in ["spur_glowworm_cave", "spur_blacksand_spit", "east_bluffs_link",
			"highlands_scenic_road", "central_west_stops_link"]
	var ring_crossing := road_id == "coastal_ring_highway"
	var shell_faces := PackedVector3Array()
	var n_col := col_pts.size()
	for i in range(n_col - 1):
		var r0 := rights[i] * half_w
		var r1 := rights[i + 1] * half_w
		var l0 := col_pts[i] - r0
		var rr0 := col_pts[i] + r0
		var l1 := col_pts[i + 1] - r1
		var rr1 := col_pts[i + 1] + r1
		var sl0 := col_sl[i]
		var sl1 := col_sl[i + 1]
		var sr0 := col_sr[i]
		var sr1 := col_sr[i + 1]
		var sl0b := sl0 + deck_drop
		var sl1b := sl1 + deck_drop
		var sr0b := sr0 + deck_drop
		var sr1b := sr1 + deck_drop
		var out_l := -(rights[i] + rights[i + 1])
		var out_r := -out_l
		# Top deck (+Y outward)
		_append_oriented_tri(col_faces, l0, l1, rr0, Vector3.UP)
		_append_oriented_tri(col_faces, rr0, l1, rr1, Vector3.UP)
		# Sloped shoulders (up and outward)
		_append_oriented_tri(col_faces, sl0, sl1, l0, Vector3.UP + out_l)
		_append_oriented_tri(col_faces, l0, sl1, l1, Vector3.UP + out_l)
		_append_oriented_tri(col_faces, rr0, rr1, sr0, Vector3.UP + out_r)
		_append_oriented_tri(col_faces, sr0, rr1, sr1, Vector3.UP + out_r)
		# Only copy the exterior below the existing asphalt and shoulders.
		var shell_start := col_faces.size()
		_append_oriented_tri(col_faces, sl0, sl0b, sl1, out_l)
		_append_oriented_tri(col_faces, sl1, sl0b, sl1b, out_l)
		_append_oriented_tri(col_faces, sr0, sr1, sr0b, out_r)
		_append_oriented_tri(col_faces, sr1, sr1b, sr0b, out_r)
		# Bottom (-Y outward)
		_append_oriented_tri(col_faces, sl0b, sl1b, sr0b, Vector3.DOWN)
		_append_oriented_tri(col_faces, sr0b, sl1b, sr1b, Vector3.DOWN)
		var midpoint := (col_pts[i] + col_pts[i + 1]) * 0.5
		if show_shell or (ring_crossing and SOUTH_RING_CROSSING.has_point(Vector2(midpoint.x, midpoint.z))):
			shell_faces.append_array(col_faces.slice(shell_start))
	if not closed_loop and n_col >= 2:
		for cap: Array in [[0, col_pts[0] - col_pts[1]], [n_col - 1, col_pts[n_col - 1] - col_pts[n_col - 2]]]:
			var ci: int = cap[0]
			var out_c: Vector3 = cap[1]
			var rc := rights[ci] * half_w
			var ring: Array[Vector3] = [
				col_pts[ci] - rc, col_pts[ci] + rc, col_sr[ci],
				col_sr[ci] + deck_drop, col_sl[ci] + deck_drop, col_sl[ci],
			]
			var cap_start := col_faces.size()
			for k in range(1, ring.size() - 1):
				_append_oriented_tri(col_faces, ring[0], ring[k], ring[k + 1], out_c)
			if show_shell:
				shell_faces.append_array(col_faces.slice(cap_start))
			if show_shell and not bridge_shell:
				# The collider projects 0.65 m past the asphalt at each end.
				# Finish only that narrow lip, from each shoulder across the deck.
				var inner: Array[Vector3] = [shoulder_l[ci], pts[ci] - rc, pts[ci] + rc, shoulder_r[ci]]
				var outer: Array[Vector3] = [ring[5], ring[0], ring[1], ring[2]]
				for j in 3:
					_append_oriented_tri(shell_faces, inner[j], outer[j], inner[j + 1], Vector3.UP)
					_append_oriented_tri(shell_faces, inner[j + 1], outer[j], outer[j + 1], Vector3.UP)
	if not shell_faces.is_empty():
		_build_deck_shell(shell_faces)
	if road_id == "river_bridge_1" and not closed_loop and n_col >= 2:
		_build_west_abutment_skin(pts[0], col_pts[0], rights[0] * half_w)
	var col_shape := ConcavePolygonShape3D.new()
	col_shape.backface_collision = false
	col_shape.set_faces(col_faces)
	var cs := CollisionShape3D.new()
	cs.shape = col_shape
	body.add_child(cs)
	add_child(body)

	# Optional bridge guardrails (visual + solid curbs)
	if add_guardrails:
		_build_guardrails(pts, rights, half_w)

	# Register opposing traffic lanes with WorldRegistry at runtime
	if not Engine.is_editor_hint() and register_traffic_lanes:
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			var lane_offset := road_width * 0.24
			var fwd_lane := PackedVector3Array()
			var rev_lane := PackedVector3Array()
			for i in pts.size():
				fwd_lane.append(to_global(pts[i] + rights[i] * lane_offset))
			for i in range(pts.size() - 1, -1, -1):
				rev_lane.append(to_global(pts[i] - rights[i] * lane_offset))
			wr.call("register_road_lane", {
				"id": road_id + "_fwd",
				"points": fwd_lane,
				"closed": closed_loop,
				"speed_limit": speed_limit_mps,
				"width": road_width * 0.5,
			})
			wr.call("register_road_lane", {
				"id": road_id + "_rev",
				"points": rev_lane,
				"closed": closed_loop,
				"speed_limit": speed_limit_mps,
				"width": road_width * 0.5,
			})

const RoadGrade := preload("res://core/world/road_grade.gd")
const GRADE_EASE_MAX := RoadGrade.GRADE_EASE_MAX
const GRADE_EASE_PASSES := RoadGrade.GRADE_EASE_PASSES
const GRADE_EASE_MAX_SHIFT_M := RoadGrade.GRADE_EASE_MAX_SHIFT_M
const GRADE_EASE_MAX_DROP_M := RoadGrade.GRADE_EASE_MAX_DROP_M
const GRADE_EASE_CUT_BANK_M := RoadGrade.GRADE_EASE_CUT_BANK_M
const GRADE_EASE_MAX_DROP_FILL_M := RoadGrade.GRADE_EASE_MAX_DROP_FILL_M
const GRADE_EASE_FILL_CLEAR_M := RoadGrade.GRADE_EASE_FILL_CLEAR_M
const GRADE_EASE_HIGH_SHIFT_M := RoadGrade.GRADE_EASE_HIGH_SHIFT_M
const GRADE_EASE_HIGH_OVER_M := RoadGrade.GRADE_EASE_HIGH_OVER_M
const GRADE_BEND_MAX := RoadGrade.GRADE_BEND_MAX
const GRADE_BEND_PASSES := RoadGrade.GRADE_BEND_PASSES

static func _round_grade_transitions(pts: Array[Vector3], rights: Array[Vector3], ups: Array[Vector3]) -> void:
	RoadGrade._round_grade_transitions(pts, rights, ups)

static func _ease_grade_breaks(pts: Array[Vector3], pinned: PackedByteArray, closed_loop: bool, ground := PackedFloat32Array()) -> void:
	RoadGrade._ease_grade_breaks(pts, pinned, closed_loop, ground)

## How far the ground at the outer foot of the default shoulder sits below the asphalt
## edge (metres, plus 0.08 m of slack), or -1.0 where no terrain answers.
func _edge_below(p: Vector3, out_dir: Vector3, half_w: float, island_terrain: IslandTerrain3D, wr_terrain: Node) -> float:
	if not conform_to_terrain:
		return -1.0
	var foot := to_global(p + out_dir * (half_w + 1.6))
	var ty := -999.0
	if island_terrain != null:
		ty = island_terrain.sample_height(foot.x, foot.z)
	elif wr_terrain != null and wr_terrain.has_method("get_terrain_height"):
		ty = float(wr_terrain.call("get_terrain_height", foot.x, foot.z))
	if ty <= -900.0:
		return -1.0
	return to_global(p).y - ty + 0.08

## Outer foot of the sloped shoulder beside one asphalt edge. Default is the
## original 1.6m-wide, 0.65m-drop embankment; where the grass sits lower it
## reaches down to the grass (capped at 3m, keeping the slope <= ~0.45).
## Past 3 m it keeps the default shoulder and build_drop_rails() adds a rail.
func _shoulder_point(p: Vector3, out_dir: Vector3, half_w: float, below: float, island_terrain: IslandTerrain3D = null) -> Vector3:
	const BASE_W := 1.6
	const BASE_DROP := 0.65
	# Let dry banks meet these shoulders at a gentler grade. Keep the
	# original footprint on steep spans, where the rails protect the drop.
	var max_slope := 0.38 if road_id in ["highlands_scenic_road", "central_west_stops_link"] and below > BASE_DROP and below <= MAX_SHOULDER_DROP else 0.45
	const TERRAIN_SLACK := 0.25
	var drop := BASE_DROP
	if below > BASE_DROP and below <= MAX_SHOULDER_DROP:
		drop = below
	var width := maxf(BASE_W, drop / max_slope)
	if island_terrain != null and below > BASE_DROP and below <= MAX_SHOULDER_DROP:
		# `below` was measured 1.6 m out, but this shoulder ends up to 6.7 m out, where a hillside
		# is lower still: follow the ground down to where the slope really meets it, plus
		# TERRAIN_SLACK for the coarse terrain mesh.
		for _step in 4:
			var foot := to_global(p + out_dir * (half_w + width))
			var need := minf(to_global(p).y - island_terrain.sample_height(foot.x, foot.z) + TERRAIN_SLACK, MAX_SHOULDER_DROP)
			if need <= drop + 0.02:
				break
			drop = need
			width = maxf(BASE_W, drop / max_slope)
	return p + out_dir * (half_w + width) + Vector3(0.0, -drop, 0.0)

## Skin the existing west collider lip beneath both road surfaces. The two
## separately sampled road ends can leave an uncovered wedge at their join.
func _build_west_abutment_skin(deck_end: Vector3, collider_end: Vector3, edge: Vector3) -> void:
	var down := Vector3.DOWN * 0.015
	var a := deck_end - edge + down
	var b := deck_end + edge + down
	var c := collider_end - edge + down
	var d := collider_end + edge + down
	var faces := PackedVector3Array()
	_append_oriented_tri(faces, a, c, b, Vector3.UP)
	_append_oriented_tri(faces, b, c, d, Vector3.UP)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point: Vector3 in faces:
		surface.set_normal(Vector3.UP)
		surface.set_uv(Vector2(point.x, point.z) * 0.125)
		surface.add_vertex(point)
	var skin := MeshInstance3D.new()
	skin.name = "WestAbutmentSkin"
	skin.mesh = surface.commit()
	skin.material_override = Build.junction_road_mat()
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skin)


func _build_deck_shell(faces: PackedVector3Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		# Same clockwise outward winding as _append_oriented_tri.
		var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		surface.set_normal(normal)
		for j in 3:
			surface.add_vertex(faces[i + j])
	var shell := MeshInstance3D.new()
	shell.name = "DeckShell"
	shell.mesh = surface.commit()
	shell.material_override = Build.matte(Color(0.51, 0.53, 0.55), 0.92)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)


static func _append_oriented_tri(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, outward_dir: Vector3) -> void:
	var n := (c - a).cross(b - a)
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

static func _add_extruded_rail(st: SurfaceTool, pts: Array[Vector3], rights: Array[Vector3],
		side: float, inner_off: float, outer_off: float, y_bot: float, y_top: float) -> void:
	# 4-corner closed cross-section along the spline: inner-bot, inner-top, outer-top, outer-bot
	var off_a := inner_off * side
	var off_b := outer_off * side
	var n_in := -side
	var n_out := side
	for i in range(pts.size() - 1):
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var r0 := rights[i]
		var r1 := rights[i + 1]
		var ib0 := p0 + r0 * off_a + Vector3(0.0, y_bot, 0.0)
		var it0 := p0 + r0 * off_a + Vector3(0.0, y_top, 0.0)
		var ot0 := p0 + r0 * off_b + Vector3(0.0, y_top, 0.0)
		var ob0 := p0 + r0 * off_b + Vector3(0.0, y_bot, 0.0)
		var ib1 := p1 + r1 * off_a + Vector3(0.0, y_bot, 0.0)
		var it1 := p1 + r1 * off_a + Vector3(0.0, y_top, 0.0)
		var ot1 := p1 + r1 * off_b + Vector3(0.0, y_top, 0.0)
		var ob1 := p1 + r1 * off_b + Vector3(0.0, y_bot, 0.0)

		var n_inner := (r0 + r1).normalized() * n_in
		var n_outer := (r0 + r1).normalized() * n_out
		# Top cap (+Y normal)
		_emit_quad(st, it0, ot0, ot1, it1, Vector3.UP, side > 0.0)
		# Inner face (facing road center)
		_emit_quad(st, ib0, it0, it1, ib1, n_inner, side > 0.0)
		# Outer face (facing outside)
		_emit_quad(st, ot0, ob0, ob1, ot1, n_outer, side > 0.0)

static func _emit_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, flip: bool) -> void:
	st.set_normal(normal)
	if not flip:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(d)
	else:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(c)

static func _emit_post_box(st: SurfaceTool, center: Vector3, right: Vector3, fwd: Vector3, half_r: float, half_f: float, y_bot: float, y_top: float) -> void:
	var c00 := center - right * half_r - fwd * half_f
	var c10 := center + right * half_r - fwd * half_f
	var c11 := center + right * half_r + fwd * half_f
	var c01 := center - right * half_r + fwd * half_f
	var b00 := c00 + Vector3(0.0, y_bot, 0.0)
	var b10 := c10 + Vector3(0.0, y_bot, 0.0)
	var b11 := c11 + Vector3(0.0, y_bot, 0.0)
	var b01 := c01 + Vector3(0.0, y_bot, 0.0)
	var t00 := c00 + Vector3(0.0, y_top, 0.0)
	var t10 := c10 + Vector3(0.0, y_top, 0.0)
	var t11 := c11 + Vector3(0.0, y_top, 0.0)
	var t01 := c01 + Vector3(0.0, y_top, 0.0)
	_emit_quad(st, t00, t10, t11, t01, Vector3.UP, false)
	_emit_quad(st, b00, t00, t10, b10, -fwd, false)
	_emit_quad(st, b11, t11, t01, b01, fwd, false)
	_emit_quad(st, b10, t10, t11, b11, right, false)
	_emit_quad(st, b01, t01, t00, b00, -right, false)

func _build_guardrails(pts_in: Array[Vector3], rights_in: Array[Vector3], half_w: float) -> void:
	var pts := pts_in
	var rights := rights_in
	if guardrail_end_trim_m > 0.0 and pts_in.size() > 2:
		var total := 0.0
		for i in range(1, pts_in.size()):
			total += pts_in[i].distance_to(pts_in[i - 1])
		pts = []
		rights = []
		var d := 0.0
		for i in pts_in.size():
			if i > 0:
				d += pts_in[i].distance_to(pts_in[i - 1])
			if d >= guardrail_end_trim_m and d <= total - guardrail_end_trim_m:
				pts.append(pts_in[i])
				rights.append(rights_in[i])
		if pts.size() < 2:
			return
	_emit_rail_runs([
		{"pts": pts, "rights": rights, "side": -1.0},
		{"pts": pts, "rights": rights, "side": 1.0},
	], half_w, "Guardrail")
	if road_id in ["river_bridge_0", "river_bridge_1", "river_bridge_2"]:
		preload("res://core/world/bridge_fascia.gd").build(self, pts, rights, half_w)


## Rails on the edges that drop more than MAX_SHOULDER_DROP, open only where a road, junction
## pad or driveway really carries on past the edge (RailOpenings; road plan 2026-12-22, Task 3).
## Before, every edge inside a circle round each junction stayed open, drops of 6 m included.
## Call once every road, junction and driveway exists (base_island_world does); bridges with
## add_guardrails already have rails and are skipped.
func build_drop_rails(open_areas: Dictionary, terrain: IslandTerrain3D = null, probes: RailProbeCache = null) -> void:
	for ch in get_children():
		if String(ch.name).begins_with("DropRail"):
			ch.free()
	drop_rail_runs.clear()
	if add_guardrails or _rail_pts.size() < 2:
		return
	var n := _rail_pts.size()
	var half_w := road_width * 0.5
	var runs: Array[Dictionary] = []
	for side: float in [-1.0, 1.0]:
		var drops := _edge_drop_l if side < 0.0 else _edge_drop_r
		var mark: Array[bool] = []
		mark.resize(n)
		mark.fill(false)
		# A drop sample rails the segments on both sides of it, so the rail runs past the edge.
		for i in n:
			if drops[i] > MAX_SHOULDER_DROP:
				for j in range(maxi(i - 1, 0), mini(i + 2, n)):
					mark[j] = true
		# Openings are decided every DROP_RAIL_STEP_M, not only at the mesh rows (7.5-10 m
		# apart), so a rail stops right at a mouth instead of up to a row short of it.
		var pts: Array[Vector3] = []
		var rights: Array[Vector3] = []
		var dmark: Array[bool] = []
		for i in n:
			if i > 0:
				var seg := mark[i - 1] and mark[i]
				var m := maxi(1, ceili(_rail_pts[i - 1].distance_to(_rail_pts[i]) / DROP_RAIL_STEP_M))
				for k in range(1, m):
					var t := float(k) / float(m)
					pts.append(_rail_pts[i - 1].lerp(_rail_pts[i], t))
					rights.append(_rail_rights[i - 1].lerp(_rail_rights[i], t).normalized())
					dmark.append(seg)
			pts.append(_rail_pts[i])
			rights.append(_rail_rights[i])
			dmark.append(mark[i])
		var dn := pts.size()
		# Preserve the original shoulder protection. A carved triangle can fall
		# away between two unmarked rows. Test only unprotected segments, before
		# applying the same turn, driveway and road exclusions to every mark.
		if terrain != null and conform_to_terrain and (probes == null or not probes.restore(dmark)):
			for k in range(1, dn):
				if dmark[k - 1] and dmark[k]:
					continue
				var a := to_global(pts[k - 1] + rights[k - 1] * (side * half_w))
				var b := to_global(pts[k] + rights[k] * (side * half_w))
				var count := maxi(1, ceili(a.distance_to(b) / 0.2))
				for j in range(count + 1):
					var t := float(j) / count
					var edge_pt := a.lerp(b, t)
					var dir := global_basis * rights[k - 1].lerp(rights[k], t) * side
					dir.y = 0.0
					var foot := edge_pt + dir.normalized() * 1.6
					if edge_pt.y - terrain.sample_mesh_height(foot.x, foot.z) > MAX_SHOULDER_DROP:
						dmark[k - 1] = true
						dmark[k] = true
						break
			if probes != null:
				probes.remember(dmark)
		var openings := PackedByteArray()
		openings.resize(dn)
		for i in dn:
			if not dmark[i]:
				continue
			var g := to_global(pts[i] + rights[i] * (half_w * side))
			var out := (global_transform.basis * (rights[i] * side)) * Vector3(1.0, 0.0, 1.0)
			if RailOpenings.is_open(g, out.normalized(), open_areas, self):
				dmark[i] = false
				openings[i] = 1
		var i := 0
		while i < dn:
			if not dmark[i]:
				i += 1
				continue
			var run_pts: Array[Vector3] = []
			var run_rights: Array[Vector3] = []
			while i < dn and dmark[i]:
				run_pts.append(pts[i])
				run_rights.append(rights[i])
				i += 1
			# Refine only ends truncated by the coarse opening test. Never extend
			# past a drop boundary, through a mouth or across an intentional break.
			var first := i - run_pts.size()
			if first > 0 and openings[first - 1] != 0:
				_refine_rail_end(run_pts, run_rights, true, pts[first - 1], rights[first - 1], side, open_areas)
			if i < dn and openings[i] != 0:
				_refine_rail_end(run_pts, run_rights, false, pts[i], rights[i], side, open_areas)
			if run_pts.size() < 2:
				continue
			var length := 0.0
			var edge := PackedVector3Array()
			for k in run_pts.size():
				if k > 0:
					length += run_pts[k].distance_to(run_pts[k - 1])
				edge.append(to_global(run_pts[k] + run_rights[k] * (half_w * side)))
			runs.append({"pts": run_pts, "rights": run_rights, "side": side})
			drop_rail_runs.append({"side": side, "from": to_global(run_pts[0]),
				"to": to_global(run_pts[-1]), "length": length, "edge": edge})
	if not runs.is_empty():
		_emit_rail_runs(runs, half_w, "DropRail")


func _refine_rail_end(pts: Array[Vector3], rights: Array[Vector3], start: bool, next_pt: Vector3, next_right: Vector3, side: float, areas: Dictionary) -> void:
	var idx := 0 if start else pts.size() - 1
	var w := road_width * 0.5 * side
	var edge := pts[idx] + rights[idx] * w
	var length := edge.distance_to(next_pt + next_right * w)
	var steps := maxi(2, ceili(length / 0.025))
	var last := 0
	for k in range(1, steps):
		var t := float(k) / steps
		var p := pts[idx].lerp(next_pt, t)
		var r := rights[idx].lerp(next_right, t).normalized()
		var g := to_global(p + r * w)
		var out := (global_basis * r * side * Vector3(1, 0, 1)).normalized()
		if RailOpenings.is_open(g, out, areas, self):
			break
		last = k
	# A sample identifies a bracket, not the mouth itself. Fit the rail up to
	# the last safe point without ever using a point inside the opening.
	var fraction := float(last) / steps
	var limit := float(last + 1) / steps
	for iteration in 8:
		var mid := (fraction + limit) * 0.5
		var axis_mid := rights[idx].lerp(next_right, mid).normalized()
		var edge_mid := to_global(pts[idx].lerp(next_pt, mid) + axis_mid * w)
		var outward := (global_basis * axis_mid * side * Vector3(1, 0, 1)).normalized()
		if RailOpenings.is_open(edge_mid, outward, areas, self):
			limit = mid
		else:
			fraction = mid
	if length * fraction < 0.001:
		return
	var target := pts[idx].lerp(next_pt, fraction)
	var axis := rights[idx].lerp(next_right, fraction).normalized()
	var insert_at := 0 if start else pts.size()
	pts.insert(insert_at, target)
	rights.insert(insert_at, axis)


func _emit_rail_runs(runs: Array, half_w: float, prefix: String) -> void:
	emit_rail_runs(self, runs, half_w, prefix)


## Concrete parapet + steel rail + posts + solid collider for each run
## ({pts, rights, side}, in `parent`'s space), as one parapet mesh and one steel mesh.
## Static so junction pads can use it too (BaseIslandWorld._build_pad_rails).
static func emit_rail_runs(parent: Node3D, runs: Array, half_w: float, prefix: String) -> void:
	var concrete_mat := Build.matte(Color(0.84, 0.86, 0.89), 0.78).duplicate() as StandardMaterial3D
	concrete_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var steel_mat := Build.metal(Color(0.24, 0.28, 0.34), 0.72, 0.32).duplicate() as StandardMaterial3D
	steel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var st_conc := SurfaceTool.new()
	st_conc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)

	var run_idx := 0
	for run: Dictionary in runs:
		var pts: Array[Vector3] = run["pts"]
		var rights: Array[Vector3] = run["rights"]
		var side := float(run["side"])
		# 1) Solid 3D concrete bridge parapet / Jersey curb (0.46m wide x 0.68m tall)
		_add_extruded_rail(st_conc, pts, rights, side, half_w - 0.04, half_w + 0.42, -0.08, 0.68)

		# 2) 3D dark-steel top rail beam + vertical stanchion posts
		_add_extruded_rail(st_steel, pts, rights, side, half_w + 0.10, half_w + 0.28, 1.04, 1.22)
		for i in pts.size():
			var fwd := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
			var post_center := pts[i] + rights[i] * ((half_w + 0.19) * side)
			_emit_post_box(st_steel, post_center, rights[i], fwd, 0.075, 0.075, 0.64, 1.22)

		# 3) Solid full-height collision barrier
		var st_col := SurfaceTool.new()
		st_col.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_extruded_rail(st_col, pts, rights, side, half_w - 0.04, half_w + 0.42, -0.08, 1.22)
		var col_mesh := st_col.commit()
		var rbody := StaticBody3D.new()
		if prefix == "Guardrail":
			rbody.name = "GuardrailCollider_%s" % ("L" if side < 0.0 else "R")
		else:
			rbody.name = "%sCollider_%s_%d" % [prefix, "L" if side < 0.0 else "R", run_idx]
		rbody.collision_layer = PhysicsLayers.STATIC
		rbody.collision_mask = 0
		rbody.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.METAL)
		var rcs := CollisionShape3D.new()
		var trimesh := col_mesh.create_trimesh_shape()
		# Both sides solid: a pad or joint rail's run may wind either way round.
		trimesh.backface_collision = true
		rcs.shape = trimesh
		rbody.add_child(rcs)
		parent.add_child(rbody)
		run_idx += 1

	var conc_mesh := st_conc.commit()
	var cmi := MeshInstance3D.new()
	cmi.name = "GuardrailParapet" if prefix == "Guardrail" else prefix + "Parapet"
	cmi.mesh = conc_mesh
	cmi.material_override = concrete_mat
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cmi.visibility_range_end = 0.0
	cmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	parent.add_child(cmi)

	var steel_mesh := st_steel.commit()
	var smi := MeshInstance3D.new()
	smi.name = "GuardrailSteel" if prefix == "Guardrail" else prefix + "Steel"
	smi.mesh = steel_mesh
	smi.material_override = steel_mat
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smi.visibility_range_end = 0.0
	smi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	parent.add_child(smi)
