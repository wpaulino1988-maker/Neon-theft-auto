@tool
class_name RoadSpline3D
extends Path3D
## Editor-editable 3D spline road, highway, bridge, or mountain road builder.
## Generates an indexed asphalt ribbon ArrayMesh + Jolt ConcavePolygonShape3D on Layer 2,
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
@export var register_traffic_lanes := true
@export var surface_y_offset := 0.14
@export var conform_to_terrain := true
@export var trim_start_m := 0.0
@export var trim_end_m := 0.0

var baked_surface_pts: PackedVector3Array = PackedVector3Array()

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

	for i in range(steps + 1):
		var d := minf(d_start + float(i) * (active_len / float(steps)), d_end)
		var raw_p := curve.sample_baked(d, true)
		var p := raw_p + Vector3(0.0, surface_y_offset, 0.0)
		if conform_to_terrain:
			var gp := to_global(raw_p)
			var ty := -999.0
			if island_terrain != null:
				ty = island_terrain.sample_height(gp.x, gp.z)
			elif wr_terrain != null and wr_terrain.has_method("get_terrain_height"):
				ty = float(wr_terrain.call("get_terrain_height", gp.x, gp.z))
			if ty > -900.0:
				var local_ty := to_local(Vector3(gp.x, ty + surface_y_offset, gp.z)).y
				p.y = maxf(p.y, local_ty)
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
		pts.append(p)
		baked_surface_pts.append(to_global(p))
		rights.append(right)
		ups.append(up_n)

	# Build indexed asphalt mesh with sloped side embankments (4 verts per row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := road_width * 0.5
	var skirt_w := half_w + 1.6
	var skirt_drop := Vector3(0.0, -0.65, 0.0)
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
		st.add_vertex(p - r * skirt_w + skirt_drop)
		st.set_normal(u)
		st.set_uv(Vector2(0.0, v))
		st.add_vertex(p - r * half_w)
		st.set_normal(u)
		st.set_uv(Vector2(1.0, v))
		st.add_vertex(p + r * half_w)
		st.set_normal(n_right)
		st.set_uv(Vector2(1.15, v))
		st.add_vertex(p + r * skirt_w + skirt_drop)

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

	var cull_dist := BuildingArchitect.get_world_cull_dist()
	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.mesh = mesh
	mi.material_override = Build.road_mat()
	mi.visibility_range_end = cull_dist
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Solid thick per-segment BoxShape3D colliders on Layer 2 (prevents wheel raycast tunneling)
	var body := StaticBody3D.new()
	body.name = "RoadCollider"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	const COL_THICKNESS := 0.65
	var col_width := road_width + 1.2
	for i in range(pts.size() - 1):
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var seg_vec := p1 - p0
		var seg_len := seg_vec.length()
		if seg_len < 0.05:
			continue
		var fwd_3d := seg_vec / seg_len
		var seg_right := fwd_3d.cross(Vector3.UP)
		if seg_right.length_squared() < 0.0001:
			seg_right = (rights[i] + rights[i + 1]).normalized()
		else:
			seg_right = seg_right.normalized()
		var seg_up := seg_right.cross(fwd_3d).normalized()
		if seg_up.y < 0.0:
			seg_up = -seg_up
			seg_right = -seg_right
		var pad := 0.16 if (i > 0 and i < pts.size() - 2) else 0.08
		var box := BoxShape3D.new()
		box.size = Vector3(col_width, COL_THICKNESS, seg_len + pad)
		var cs := CollisionShape3D.new()
		cs.shape = box
		var mid := (p0 + p1) * 0.5
		cs.transform = Transform3D(Basis(seg_right, seg_up, -fwd_3d), mid - seg_up * (COL_THICKNESS * 0.5))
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

func _add_extruded_rail(st: SurfaceTool, pts: Array[Vector3], rights: Array[Vector3],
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

func _emit_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, flip: bool) -> void:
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

func _emit_post_box(st: SurfaceTool, center: Vector3, right: Vector3, fwd: Vector3, half_r: float, half_f: float, y_bot: float, y_top: float) -> void:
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

func _build_guardrails(pts: Array[Vector3], rights: Array[Vector3], half_w: float) -> void:
	var concrete_mat := Build.matte(Color(0.84, 0.86, 0.89), 0.78).duplicate() as StandardMaterial3D
	concrete_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var steel_mat := Build.metal(Color(0.24, 0.28, 0.34), 0.72, 0.32).duplicate() as StandardMaterial3D
	steel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cull_dist := BuildingArchitect.get_world_cull_dist()

	for side: float in [-1.0, 1.0]:
		# 1) Solid 3D concrete bridge parapet / Jersey curb (0.46m wide x 0.68m tall)
		var st_conc := SurfaceTool.new()
		st_conc.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_extruded_rail(st_conc, pts, rights, side, half_w - 0.04, half_w + 0.42, -0.08, 0.68)
		var conc_mesh := st_conc.commit()
		var cmi := MeshInstance3D.new()
		cmi.name = "GuardrailParapet_%s" % ("L" if side < 0.0 else "R")
		cmi.mesh = conc_mesh
		cmi.material_override = concrete_mat
		cmi.visibility_range_end = cull_dist
		cmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(cmi)

		# 2) 3D dark-steel top rail beam + vertical stanchion posts
		var st_steel := SurfaceTool.new()
		st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_extruded_rail(st_steel, pts, rights, side, half_w + 0.10, half_w + 0.28, 1.04, 1.22)
		for i in pts.size():
			var fwd := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
			var post_center := pts[i] + rights[i] * ((half_w + 0.19) * side)
			_emit_post_box(st_steel, post_center, rights[i], fwd, 0.075, 0.075, 0.64, 1.22)
		var steel_mesh := st_steel.commit()
		var smi := MeshInstance3D.new()
		smi.name = "GuardrailSteel_%s" % ("L" if side < 0.0 else "R")
		smi.mesh = steel_mesh
		smi.material_override = steel_mat
		smi.visibility_range_end = cull_dist
		smi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(smi)

		# 3) Solid full-height collision barrier
		var st_col := SurfaceTool.new()
		st_col.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_extruded_rail(st_col, pts, rights, side, half_w - 0.04, half_w + 0.42, -0.08, 1.22)
		var col_mesh := st_col.commit()
		var rbody := StaticBody3D.new()
		rbody.name = "GuardrailCollider_%s" % ("L" if side < 0.0 else "R")
		rbody.collision_layer = PhysicsLayers.STATIC
		rbody.collision_mask = 0
		rbody.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.METAL)
		var rcs := CollisionShape3D.new()
		rcs.shape = col_mesh.create_trimesh_shape()
		rbody.add_child(rcs)
		add_child(rbody)
