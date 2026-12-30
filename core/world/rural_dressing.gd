class_name RuralDressing
extends DressingProps
## Model Integration Step 3 — Rural buildings and neighborhoods.
## Builds weathered PBR Highlands barn & cedar cabin, Flightline Diner pad/sign/props,
## Shady Pines trailer cluster, Last Chance General shed, and wooden trail bridge marker
## using the shared Step 3 Banana 3 AI texture sets and rural_signs_atlas.png.

const BARN_LOCAL := Vector3(-115.0, 0.0, -45.0)
const CABIN_LOCAL := Vector3(88.0, 0.0, -82.0)
const HOUSE_LOCAL := Vector3(72.0, 0.0, 96.0)
const BRIDGE_LOCAL := Vector3(-100.0, 0.0, -30.0)
const SHED_LOCAL := Vector3(-125.0, 0.0, -60.0)
const DINER_LOCAL := Vector3(100.0, 0.0, 130.0)
const TRAILERS_LOCAL := Vector3(52.0, 0.0, 154.0)
const STORE_LOCAL := Vector3(-110.0, 0.0, 130.0)
const QUONSET_LOCAL := Vector3(140.0, 0.0, 150.0)


static func _add_collider(parent: Node3D, size: Vector3, pos: Vector3, rot_y := 0.0, rot_x := 0.0) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = PhysicsLayers.STATIC
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation = Vector3(rot_x, rot_y, 0.0)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)


static func _add_quad_panel(parent: Node3D, w: float, h: float, pos: Vector3, rot: Vector3, mat: Material, cast_shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	mi.mesh = qm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 220.0
	parent.add_child(mi)
	return mi


static func _add_gable_prism(parent: Node3D, width: float, height: float, depth: float, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.left_to_right = 0.5
	pm.size = Vector3(width, height, depth)
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = 260.0
	parent.add_child(mi)


static func _add_framed_window(parent: Node3D, w: float, h: float, pos: Vector3, rot: Vector3, win_mat: Material, trim_mat: Material) -> void:
	_add_box(parent, Vector3(w + 0.16, h + 0.16, 0.09), pos, trim_mat, rot, false)
	var b := Basis.from_euler(rot)
	_add_quad_panel(parent, w, h, pos + b * Vector3(0.0, 0.0, 0.055), rot, win_mat)


static func _add_pitched_roof(parent: Node3D, width: float, depth: float, eave_y: float, rise: float, overhang: float, mat: Material, fascia_mat: Material) -> void:
	var half_span := width * 0.5 + overhang
	var slope_len := sqrt(half_span * half_span + rise * rise)
	var pitch := atan2(rise, half_span)
	var mid_y := eave_y + rise * 0.5
	var full_d := depth + overhang * 2.0
	# Left & right corrugated tin roof planes
	_add_box(parent, Vector3(slope_len, 0.14, full_d), Vector3(-half_span * 0.5, mid_y, 0.0), mat, Vector3(0.0, 0.0, pitch))
	_add_box(parent, Vector3(slope_len, 0.14, full_d), Vector3(half_span * 0.5, mid_y, 0.0), mat, Vector3(0.0, 0.0, -pitch))
	# Ridge cap
	_add_box(parent, Vector3(0.32, 0.16, full_d + 0.08), Vector3(0.0, eave_y + rise + 0.04, 0.0), fascia_mat)


static func _add_split_rail_fence(parent: Node3D, start_xz: Vector2, end_xz: Vector2, chunk: DistrictChunk3D, wood_mat: Material, posts := 4) -> void:
	var dir := end_xz - start_xz
	var total_len := dir.length()
	if total_len < 1.5 or posts < 2:
		return
	var yaw := atan2(dir.x, dir.y)
	for i in posts:
		var t := float(i) / float(posts - 1)
		var p := start_xz.lerp(end_xz, t)
		var y := chunk.sample_local_terrain_y(p.x, p.y)
		var post := LooseStreetProp.piece("post", 36.0, Vector3(0.14, 1.09, 0.14), Vector3.UP * 0.545)
		post.position = Vector3(p.x, y, p.y)
		parent.add_child(post)
		_add_box(post, Vector3(0.14, 1.15, 0.14), Vector3.UP * 0.52, wood_mat, Vector3.ZERO, false)
		if i < posts - 1:
			var t2 := float(i + 1) / float(posts - 1)
			var p2 := start_xz.lerp(end_xz, t2)
			var y2 := chunk.sample_local_terrain_y(p2.x, p2.y)
			var mid := (p + p2) * 0.5
			var mid_y := (y + y2) * 0.5
			var seg_len := p.distance_to(p2)
			var pitch := -atan2(y2 - y, seg_len)
			for height: float in [0.92, 0.50]:
				var rail := LooseStreetProp.piece("rail", 12.0, Vector3(0.08, 0.10, seg_len - 0.25))
				rail.position = Vector3(mid.x, mid_y + height, mid.y)
				rail.rotation = Vector3(pitch, yaw, 0.0)
				parent.add_child(rail)
				_add_box(rail, Vector3(0.08, 0.10, seg_len), Vector3.ZERO, wood_mat, Vector3.ZERO, false)



static func _add_picnic_table(parent: Node3D, pos: Vector3, yaw: float, wood_mat: Material) -> void:
	var t := LooseStreetProp.piece("table", 65.0, Vector3(1.85, 0.80, 1.45), Vector3.UP * 0.40)
	t.position = pos
	t.rotation.y = yaw
	parent.add_child(t)
	_add_box(t, Vector3(1.80, 0.08, 0.80), Vector3(0.0, 0.74, 0.0), wood_mat)
	_add_box(t, Vector3(1.80, 0.06, 0.30), Vector3(0.0, 0.44, 0.58), wood_mat, Vector3.ZERO, false)
	_add_box(t, Vector3(1.80, 0.06, 0.30), Vector3(0.0, 0.44, -0.58), wood_mat, Vector3.ZERO, false)
	for lx: float in [-0.65, 0.65]:
		_add_box(t, Vector3(0.10, 0.76, 0.10), Vector3(lx, 0.36, 0.30), wood_mat, Vector3(0.28, 0.0, 0.0), false)
		_add_box(t, Vector3(0.10, 0.76, 0.10), Vector3(lx, 0.36, -0.30), wood_mat, Vector3(-0.28, 0.0, 0.0), false)



static func _add_firewood_stack(parent: Node3D, pos: Vector3, yaw: float, wood_mat: Material) -> void:
	var s := Node3D.new()
	s.position = pos
	s.rotation.y = yaw
	parent.add_child(s)
	_add_box(s, Vector3(1.9, 0.10, 0.52), Vector3(0.0, 0.05, 0.0), wood_mat, Vector3.ZERO, false)
	_add_box(s, Vector3(1.75, 0.68, 0.44), Vector3(0.0, 0.42, 0.0), wood_mat, Vector3.ZERO, false)
	_add_box(s, Vector3(0.10, 0.85, 0.48), Vector3(-0.92, 0.42, 0.0), wood_mat, Vector3.ZERO, false)
	_add_box(s, Vector3(0.10, 0.85, 0.48), Vector3(0.92, 0.42, 0.0), wood_mat, Vector3.ZERO, false)


static func _add_sign_post(parent: Node3D, sign_key: String, pos: Vector3, yaw: float, w: float, h: float, post_h := 1.85, twin_posts := false) -> void:
	var g: Node3D
	if twin_posts:
		g = Node3D.new()
	else:
		var sign := LooseStreetProp.piece("sign", 26.0, Vector3(0.1, post_h - 0.15, 0.1), Vector3(0, (post_h - 0.15) * 0.5, -0.05))
		sign.add_box(Vector3(w + 0.06, h + 0.06, 0.05), Vector3(0, post_h - h * 0.45 - 0.10, -0.01))
		g = sign
	g.position = pos
	g.rotation.y = yaw
	parent.add_child(g)
	var post_mat := Build.facade(Color(0.45, 0.36, 0.28), "bridge_wood")
	var steel_mat := Build.metal(Color(0.32, 0.34, 0.36), 0.70, 0.55)
	if twin_posts:
		for sx: float in [-w * 0.40, w * 0.40]:
			_add_box(g, Vector3(0.12, post_h, 0.12), Vector3(sx, post_h * 0.5 - 0.15, -0.05), post_mat)
	else:
		_add_box(g, Vector3(0.10, post_h, 0.10), Vector3(0.0, post_h * 0.5 - 0.15, -0.05), steel_mat)
	var board_y := post_h - h * 0.45 - 0.10
	_add_box(g, Vector3(w + 0.06, h + 0.06, 0.05), Vector3(0.0, board_y, -0.01), steel_mat, Vector3.ZERO, false)
	_add_quad_panel(g, w, h, Vector3(0.0, board_y, 0.025), Vector3.ZERO, Build.rural_sign_mat(sign_key))


static func _spawn_glb(parent: Node3D, res_path: String, pos: Vector3, yaw: float, fallback_size: Vector3, mat_tint := Color.WHITE) -> bool:
	if not ResourceLoader.exists(res_path):
		return false
	var vis := VehicleVisuals.instantiate_glb(res_path)
	if vis == null:
		return false
	vis.position = pos
	vis.rotation.y = yaw
	var low := SettingsManager.get_effective_quality() == "low" if not Engine.is_editor_hint() else false
	VehicleVisuals.apply_lod_culling(vis, 140.0 if low else 280.0, not low)
	parent.add_child(vis)
	if fallback_size.length_squared() > 0.1:
		_add_collider(parent, fallback_size, pos + Vector3(0.0, fallback_size.y * 0.5, 0.0), yaw)
	var _unused := mat_tint
	return true


static func _add_mailbox(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
	parent.add_child(g)
	var post_mat := Build.facade(Color(0.50, 0.42, 0.34), "bridge_wood")
	var box_mat := Build.metal(Color(0.38, 0.40, 0.42), 0.72, 0.52)
	_add_box(g, Vector3(0.09, 1.12, 0.09), Vector3(0.0, 0.52, 0.0), post_mat, Vector3.ZERO, false)
	_add_box(g, Vector3(0.20, 0.22, 0.46), Vector3(0.0, 1.12, 0.10), box_mat, Vector3.ZERO, false)


static func _spawn_shrub(parent: Node3D, pos: Vector3, yaw: float, scale_factor: float) -> void:
	var parts := WorldPropAssets.get_submeshes("coastal_bush")
	if parts.is_empty():
		return
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
	g.scale = Vector3.ONE * scale_factor
	for part: Dictionary in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = part["mesh"] as Mesh
		if part.has("material") and part["material"] != null:
			mi.material_override = part["material"] as Material
		if part.has("local_tf"):
			mi.transform = part["local_tf"] as Transform3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.visibility_range_end = 150.0
		g.add_child(mi)
	parent.add_child(g)


static func _sample_drawn_local_y(chunk: DistrictChunk3D, lx: float, lz: float) -> float:
	if Engine.is_editor_hint():
		return chunk.sample_local_terrain_y(lx, lz)
	var wx := chunk.global_position.x + lx
	var wz := chunk.global_position.z + lz
	var terr := WorldRegistry.terrain_node as IslandTerrain3D
	if terr != null and is_instance_valid(terr):
		return terr.drawn_height(wx, wz) - chunk.global_position.y
	return chunk.sample_local_terrain_y(lx, lz)


static func _add_multimesh_asset(parent: Node3D, asset_name: String, transforms: Array[Transform3D], vis_end := 170.0, cast_shadow := false, mat_override: Material = null, tint := Color.WHITE) -> void:
	if transforms.is_empty():
		return
	var parts := WorldPropAssets.get_submeshes(asset_name)
	if parts.is_empty():
		return
	for part: Dictionary in parts:
		var mesh := part.get("mesh") as Mesh
		if mesh == null:
			continue
		var local_tf: Transform3D = part.get("local_tf", Transform3D.IDENTITY) as Transform3D
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i] * local_tf)
			mm.set_instance_color(i, tint)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if mat_override != null:
			mmi.material_override = mat_override
		elif part.has("material") and part["material"] != null:
			mmi.material_override = part["material"] as Material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = vis_end
		parent.add_child(mmi)


static func _build_creek_bed_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.56, 0.51, 0.44)
	m.roughness = 0.94
	m.metallic = 0.0
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.32, 0.32, 0.32)
	var base := "res://assets/textures/terrain/gravel_dirt/"
	var alb := Build._load_tex(base + "albedo.png")
	var nrm := Build._load_tex(base + "normal.png")
	var rgh := Build._load_tex(base + "roughness.png")
	if alb != null:
		m.albedo_texture = alb
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.25
	if rgh != null:
		m.roughness_texture = rgh
	return m


static func _add_conforming_ribbon(parent: Node3D, chunk: DistrictChunk3D, pts: Array[Vector2], half_widths: Array[float], mat: Material, center_lift := 0.025, edge_sink := 0.24, vis_end := 220.0) -> MeshInstance3D:
	if pts.size() < 2 or pts.size() != half_widths.size():
		return null
	var u_stops: Array[float] = [-1.0, -0.76, -0.45, 0.0, 0.45, 0.76, 1.0]
	var y_offs: Array[float] = [-edge_sink, -0.02, center_lift, center_lift + 0.01, center_lift, -0.02, -edge_sink]
	var cols := u_stops.size()
	var rows := pts.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array[Vector3] = []
	grid.resize(rows * cols)
	for r in rows:
		var p := pts[r]
		var tang: Vector2
		if r == 0:
			tang = (pts[1] - pts[0]).normalized()
		elif r == rows - 1:
			tang = (pts[r] - pts[r - 1]).normalized()
		else:
			tang = (pts[r + 1] - pts[r - 1]).normalized()
		var right := Vector2(-tang.y, tang.x)
		var hw := half_widths[r]
		var end_fade := 1.0
		if r == 0 or r == rows - 1:
			end_fade = 0.0
		for c in cols:
			var wp := p + right * (u_stops[c] * hw)
			var gy := _sample_drawn_local_y(chunk, wp.x, wp.y)
			var yo := lerpf(-edge_sink, y_offs[c], end_fade)
			grid[r * cols + c] = Vector3(wp.x, gy + yo, wp.y)
	for r in rows - 1:
		for c in cols - 1:
			var v00 := grid[r * cols + c]
			var v10 := grid[r * cols + c + 1]
			var v01 := grid[(r + 1) * cols + c]
			var v11 := grid[(r + 1) * cols + c + 1]
			st.add_vertex(v00)
			st.add_vertex(v11)
			st.add_vertex(v10)
			st.add_vertex(v00)
			st.add_vertex(v01)
			st.add_vertex(v11)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	parent.add_child(mi)
	return mi


static func _add_prism_ramp(parent: Node3D, w: float, l: float, rise: float, pos: Vector3, yaw: float, mat: Material, cast_shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.left_to_right = 1.0 # vertical face at +X, slopes down toward -X
	pm.size = Vector3(l, rise, w)
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	# Rotate so vertical face sits at +Z (high end) and tapers smoothly to -Z (low end)
	mi.rotation = Vector3(0.0, yaw - PI * 0.5, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 240.0
	parent.add_child(mi)
	return mi


static func _build_wooden_bridge(root: Node3D, chunk: DistrictChunk3D, pos: Vector3, yaw: float) -> void:
	var br := Node3D.new()
	br.name = "HighlandsWoodenBridge"
	br.position = pos
	br.rotation.y = yaw
	root.add_child(br)

	var planks := Build.facade(Color(0.76, 0.66, 0.56), "bridge_wood")
	var dark_wood := Build.facade(Color(0.48, 0.40, 0.32), "bridge_wood")
	var stone := Build.facade(Color(0.52, 0.50, 0.46), "rural_concrete")
	var gravel := Build.facade(Color(0.58, 0.52, 0.43), "gravel_drive")
	var creek_mat := _build_creek_bed_mat()
	var iron := Build.metal(Color(0.24, 0.23, 0.22), 0.78, 0.58)
	var low := SettingsManager.get_effective_quality() == "low" if not Engine.is_editor_hint() else false

	var length := 9.2
	var width := 3.8
	var deck_y := 0.62
	var b := Basis(Vector3.UP, yaw)

	# Concrete abutments with overhanging cap ledges + deep stems + flared wing walls + solid colliders
	for side: float in [-1.0, 1.0]:
		var az := side * (length * 0.5 + 0.35)
		_add_box(br, Vector3(width + 0.85, deck_y + 5.4, 1.15), Vector3(0.0, deck_y * 0.5 - 2.70, az), stone)
		_add_box(br, Vector3(width + 1.10, 0.24, 1.38), Vector3(0.0, deck_y - 0.06, az), stone)
		_add_collider(br, Vector3(width + 0.50, 1.60, 1.40), Vector3(0.0, deck_y + 0.06 - 0.80, az), 0.0)
		for sx: float in [-1.0, 1.0]:
			var wx := sx * (width * 0.5 + 0.52)
			var wz := side * (length * 0.5 + 1.48)
			var wyaw := -sx * side * 0.40
			_add_box(br, Vector3(0.44, 4.90, 2.85), Vector3(wx, deck_y * 0.5 - 2.25, wz), stone, Vector3(0.0, wyaw, 0.0))
			_add_box(br, Vector3(0.56, 0.18, 2.95), Vector3(wx, deck_y - 0.12, wz), stone, Vector3(0.0, wyaw, 0.0), false)

	# Adaptive packed-gravel approach ramps extending past the widened gully rim to real drawn terrain height
	var ramp_z_in := length * 0.5 + 0.72
	var ramp_z_out := 15.2
	var ramp_len := ramp_z_out - ramp_z_in
	var ramp_top_in := deck_y + 0.06
	for side: float in [-1.0, 1.0]:
		var ground_out := INF
		for sx: float in [-1.5, 0.0, 1.5]:
			var wp_out := pos + b * Vector3(sx, 0.0, side * ramp_z_out)
			ground_out = minf(ground_out, _sample_drawn_local_y(chunk, wp_out.x, wp_out.z) - pos.y)
		var toe_y := ground_out - 0.18
		var r_drop := maxf(0.25, ramp_top_in - toe_y)
		var r_pitch := atan2(r_drop, ramp_len)
		var rz_center := side * (ramp_z_in + ramp_len * 0.5)
		# Visual tapered wedge: high end meets abutment cap, feather-thin toe sinks cleanly into ground
		var r_yaw := PI if side > 0.0 else 0.0
		_add_prism_ramp(br, width + 0.36, ramp_len, r_drop, Vector3(0.0, toe_y + r_drop * 0.5, rz_center), r_yaw, gravel, false)
		# Exact sloped solid collider whose top face connects (ramp_z_in, ramp_top_in) to (ramp_z_out, toe_y)
		var slope_len := sqrt(ramp_len * ramp_len + r_drop * r_drop) + 0.24
		var col_thick := 0.40
		var y_mid_top := (ramp_top_in + toe_y) * 0.5
		var local_ramp := Vector3(0.0, y_mid_top - col_thick * 0.5 * cos(r_pitch), rz_center - side * col_thick * 0.5 * sin(r_pitch))
		var ramp_sb := StaticBody3D.new()
		ramp_sb.collision_layer = PhysicsLayers.STATIC
		ramp_sb.collision_mask = 0
		ramp_sb.position = local_ramp
		ramp_sb.basis = Basis(Vector3.RIGHT, side * r_pitch)
		var ramp_cs := CollisionShape3D.new()
		var ramp_sh := BoxShape3D.new()
		ramp_sh.size = Vector3(width + 0.40, col_thick, slope_len)
		ramp_cs.shape = ramp_sh
		ramp_sb.add_child(ramp_cs)
		br.add_child(ramp_sb)

	# Horizontal plank deck + worn darker tire-rut runner planks + heavy wheel-guard curbs
	_add_box(br, Vector3(width, 0.22, length), Vector3(0.0, deck_y - 0.05, 0.0), planks)
	for tx: float in [-0.88, 0.88]:
		_add_box(br, Vector3(0.58, 0.04, length + 0.08), Vector3(tx, deck_y + 0.065, 0.0), dark_wood, Vector3.ZERO, false)
	for cx: float in [-width * 0.5 + 0.30, width * 0.5 - 0.30]:
		_add_box(br, Vector3(0.18, 0.16, length + 0.2), Vector3(cx, deck_y + 0.12, 0.0), dark_wood, Vector3.ZERO, false)
	# Heavy longitudinal underside stringers
	for bx: float in [-1.42, 0.0, 1.42]:
		_add_box(br, Vector3(0.28, 0.34, length + 0.5), Vector3(bx, deck_y - 0.29, 0.0), dark_wood, Vector3.ZERO, false)

	# 2 flanking heavy-timber trestle bents (pz = +-2.85 -> 5.4 m clear center bike span over creek bed!)
	for pz: float in [-2.85, 2.85]:
		_add_box(br, Vector3(width - 0.12, 0.28, 0.32), Vector3(0.0, deck_y - 0.54, pz), dark_wood, Vector3.ZERO, false)
		for px: float in [-1.55, 1.55]:
			_add_box(br, Vector3(0.28, deck_y + 5.2, 0.28), Vector3(px, deck_y * 0.5 - 2.68, pz), dark_wood)
			_add_collider(br, Vector3(0.30, 4.8, 0.30), Vector3(px, deck_y - 2.75, pz), 0.0)
			_add_box(br, Vector3(0.34, 0.18, 0.34), Vector3(px, deck_y - 0.62, pz), iron, Vector3.ZERO, false)
			var fp := pos + b * Vector3(px, 0.0, pz)
			var fy := minf(_sample_drawn_local_y(chunk, fp.x, fp.z), chunk.sample_local_terrain_y(fp.x, fp.z))
			_add_box(br, Vector3(0.64, 1.15, 0.64), Vector3(px, fy - pos.y - 0.12, pz), stone, Vector3.ZERO, false)
		# Angled timber knee-brace corbels supporting the 5.7 m center span stringers
		var c_dir := -1.0 if pz > 0.0 else 1.0
		for bx: float in [-1.42, 0.0, 1.42]:
			_add_box(br, Vector3(0.18, 0.18, 1.35), Vector3(bx, deck_y - 0.86, pz + c_dir * 0.52), dark_wood, Vector3(-c_dir * 0.68, 0.0, 0.0), false)
		# Double-tier transverse X-brace timbers framing each tall bent
		for by_off: float in [deck_y - 1.50, deck_y - 2.85]:
			_add_box(br, Vector3(3.55, 0.12, 0.10), Vector3(0.0, by_off, pz + 0.15), planks, Vector3(0.0, 0.0, 0.48), false)
			_add_box(br, Vector3(3.55, 0.12, 0.10), Vector3(0.0, by_off, pz - 0.15), planks, Vector3(0.0, 0.0, -0.48), false)

	# Heavy timber guardrails with capped taller corner newel posts & angled end-rails
	for sx: float in [-width * 0.5 + 0.12, width * 0.5 - 0.12]:
		_add_box(br, Vector3(0.15, 0.15, length), Vector3(sx, deck_y + 0.98, 0.0), planks)
		_add_box(br, Vector3(0.12, 0.12, length), Vector3(sx, deck_y + 0.52, 0.0), dark_wood, Vector3.ZERO, false)
		for pz: float in [-4.2, -2.1, 0.0, 2.1, 4.2]:
			var is_end := absf(pz) > 4.0
			var ph := 1.24 if is_end else 1.12
			_add_box(br, Vector3(0.20 if is_end else 0.16, ph, 0.20 if is_end else 0.16), Vector3(sx, deck_y + ph * 0.5 - 0.04, pz), dark_wood if is_end else planks, Vector3.ZERO, false)
			if is_end:
				_add_box(br, Vector3(0.26, 0.07, 0.26), Vector3(sx, deck_y + ph - 0.02, pz), planks, Vector3.ZERO, false)
		# Short angled approach wing rails seated cleanly onto the wing wall caps
		for side: float in [-1.0, 1.0]:
			_add_box(br, Vector3(0.12, 0.12, 1.45), Vector3(sx, deck_y + 0.68, side * (length * 0.5 + 0.72)), dark_wood, Vector3(side * 0.30, 0.0, 0.0), false)

	# Solid deck collider + rail colliders (ramps & abutments added above)
	_add_collider(br, Vector3(width, 0.26, length), Vector3(0.0, deck_y - 0.06, 0.0), 0.0)
	for sx: float in [-width * 0.5 + 0.12, width * 0.5 - 0.12]:
		_add_collider(br, Vector3(0.22, 1.05, length), Vector3(sx, deck_y + 0.52, 0.0), 0.0)

	# Smooth terrain-conforming gravel approach tracks leading naturally onto both bridge ends
	var n_pts: Array[Vector2] = []
	var n_hw: Array[float] = []
	for step_i in 7:
		var t := float(step_i) / 6.0
		var lx := lerpf(0.0, -4.4, t * t)
		var lz := lerpf(-14.4, -20.5, t)
		var wp := pos + b * Vector3(lx, 0.0, lz)
		if chunk._is_clear_of_roads(wp, 3.6):
			n_pts.append(Vector2(wp.x, wp.z))
			n_hw.append(lerpf(2.1, 1.7, t))
	_add_conforming_ribbon(root, chunk, n_pts, n_hw, gravel, 0.025, 0.16, 220.0)

	var s_pts: Array[Vector2] = []
	var s_hw: Array[float] = []
	for step_i in 8:
		var t := float(step_i) / 7.0
		var lx := lerpf(0.0, 4.8, t * t)
		var lz := lerpf(14.4, 24.2, t)
		var wp := pos + b * Vector3(lx, 0.0, lz)
		if chunk._is_clear_of_roads(wp, 3.8):
			s_pts.append(Vector2(wp.x, wp.z))
			s_hw.append(lerpf(2.1, 1.75, t))
	_add_conforming_ribbon(root, chunk, s_pts, s_hw, gravel, 0.025, 0.16, 220.0)

	# Short split-rail wing fences leading the eye onto the bridge (clear of road)
	var f_barn_a := pos + b * Vector3(-2.8, 0.0, -14.0)
	var f_barn_b := pos + b * Vector3(-6.2, 0.0, -15.8)
	if chunk._is_clear_of_roads(f_barn_a, 3.5) and chunk._is_clear_of_roads(f_barn_b, 3.5):
		_add_split_rail_fence(root, Vector2(f_barn_a.x, f_barn_a.z), Vector2(f_barn_b.x, f_barn_b.z), chunk, dark_wood, 3)

	# Organic terrain-conforming dry rocky creek bed (single curved ArrayMesh, feathered edges buried under banks)
	var creek_pts: Array[Vector2] = []
	var creek_hw: Array[float] = []
	var creek_samples := 36
	for i in creek_samples:
		var t := float(i) / float(creek_samples - 1)
		var ax := lerpf(-27.0, 27.0, t)
		var wobble := sin(ax * 0.11) * 2.2
		var wp := pos + b * Vector3(ax, 0.0, wobble)
		creek_pts.append(Vector2(wp.x, wp.z))
		var pinch := 1.0 - 0.35 * pow(absf(t * 2.0 - 1.0), 2.2)
		var hw := (3.6 + 0.75 * sin(ax * 0.27) + 0.35 * cos(ax * 0.53)) * pinch
		creek_hw.append(hw)
	_add_conforming_ribbon(root, chunk, creek_pts, creek_hw, creek_mat, 0.03, 0.26, 220.0)

	# Real angular 3D rock meshes (batched MultiMesh) for braided gravel-bar clusters, riprap abutments & bank outcrops
	var rock_a_tfs: Array[Transform3D] = []
	var rock_b_tfs: Array[Transform3D] = []
	var rock_c_tfs: Array[Transform3D] = []
	var rock_buckets: Array[Array] = [rock_a_tfs, rock_b_tfs, rock_c_tfs]

	# 1) Exposed water-washed river cobble & pebble clusters along the side gravel bars
	#    (keeps the central 3.2 m creek wash smooth & open so a bike rides straight through!)
	var cluster_count := 18 if low else 36
	for ci in cluster_count:
		var t := float(ci) / float(cluster_count - 1)
		var base_ax := lerpf(-25.0, 25.0, t)
		var bar_side := (1.0 if (ci % 2 == 0) else -1.0) * (1.75 + float((ci * 7) % 5) * 0.42)
		var base_wob := sin(base_ax * 0.11) * 2.2 + bar_side
		var stones_in_cluster := 3 if low else (3 + (ci % 3))
		for si in stones_in_cluster:
			var idx := ci * 7 + si
			var ang := float(idx) * 2.39996
			var rad := 0.22 + float((idx * 13) % 7) * 0.12
			var ax := base_ax + cos(ang) * rad * 1.35
			var az := base_wob + sin(ang) * rad * 0.85
			var cp := pos + b * Vector3(ax, 0.0, az)
			var cy := _sample_drawn_local_y(chunk, cp.x, cp.z)
			var sc := 0.085 + float((idx * 29) % 11) * 0.016
			var rb := Basis.from_euler(Vector3(0.22 * float(idx % 4), float(idx) * 1.73, 0.18 * float((idx + 2) % 3)))
			rb = rb.scaled(Vector3(sc * (1.15 + 0.30 * float(idx % 2)), sc * (0.48 + 0.20 * float((idx + 1) % 3)), sc * (0.95 + 0.25 * float((idx + 2) % 2))))
			rock_buckets[idx % 3].append(Transform3D(rb, Vector3(cp.x, cy - sc * 0.18, cp.z)))

	# 2) Riprap boulders tightly anchoring both concrete abutments & wing walls into the creek banks
	var riprap_spots: Array = [
		[-2.8, -5.2, 0.40], [2.9, -5.0, 0.38], [-3.5, -6.4, 0.34], [3.6, -6.2, 0.36],
		[-2.7, 5.1, 0.42], [2.8, 5.3, 0.38], [-3.6, 6.5, 0.35], [3.5, 6.3, 0.33],
		[-3.2, -3.9, 0.30], [3.1, -4.1, 0.32], [-3.1, 4.0, 0.31], [3.3, 4.2, 0.29],
	]
	for i in riprap_spots.size():
		var rs: Array = riprap_spots[i]
		var rp := pos + b * Vector3(float(rs[0]), 0.0, float(rs[1]))
		var ry := minf(_sample_drawn_local_y(chunk, rp.x, rp.z), chunk.sample_local_terrain_y(rp.x, rp.z))
		var sc := float(rs[2])
		var rb := Basis.from_euler(Vector3(0.12 * float(i % 3), float(i) * 1.29, 0.10 * float((i + 1) % 3)))
		rb = rb.scaled(Vector3(sc * 1.15, sc * 0.78, sc * 1.05))
		rock_buckets[(i + 1) % 3].append(Transform3D(rb, Vector3(rp.x, ry - sc * 0.40, rp.z)))

	# 3) Larger bank boulders & bedrock outcrops framing the gully rims + screening the hidden jump ramp
	var rock_spots: Array = [
		[-25.5, 0.2, 0.62, 1.3, 0.75, 1.1],
		[-22.0, -5.8, 0.50, 1.25, 0.80, 1.0],
		[-18.5, 6.2, 0.55, 1.4, 0.72, 1.05],
		[-14.5, -5.4, 0.46, 1.2, 0.75, 0.95],
		[-10.2, 6.4, 0.52, 1.35, 0.68, 1.1],
		[-7.2, -5.6, 0.42, 1.15, 0.76, 1.0],
		[6.8, 5.8, 0.45, 1.25, 0.72, 1.0],
		[9.5, 6.5, 0.48, 1.3, 0.68, 1.1],
		[11.8, -5.9, 0.54, 1.3, 0.78, 1.05],
		[14.2, -6.8, 0.45, 1.15, 0.74, 0.95],
		[22.5, 5.8, 0.52, 1.35, 0.72, 1.05],
		[25.5, -0.5, 0.60, 1.35, 0.78, 1.15],
		# Screening boulders partially tucking away the hidden jump ramp from the bridge/barn view
		[13.6, -2.4, 0.50, 1.25, 0.82, 1.0],
		[14.8, 0.6, 0.42, 1.2, 0.72, 1.05],
		[21.6, -1.8, 0.48, 1.25, 0.76, 1.0],
	]
	for i in rock_spots.size():
		var rs: Array = rock_spots[i]
		var rp := pos + b * Vector3(float(rs[0]), 0.0, float(rs[1]))
		if chunk._is_clear_of_roads(rp, 4.0):
			var ry := _sample_drawn_local_y(chunk, rp.x, rp.z)
			var sc := float(rs[2])
			var rb := Basis.from_euler(Vector3(0.16 * float(i % 3), float(i) * 1.37, 0.14 * float((i + 1) % 3)))
			rb = rb.scaled(Vector3(float(rs[3]), float(rs[4]), float(rs[5])) * sc)
			rock_buckets[(i + 2) % 3].append(Transform3D(rb, Vector3(rp.x, ry - sc * 0.28, rp.z)))

	var cliff_mat := Build.landmark_mat("rock", Color(0.56, 0.52, 0.46))
	var basalt_mat := Build.landmark_mat("basalt", Color(0.44, 0.44, 0.42))
	var moss_mat := Build.landmark_mat("moss", Color(0.46, 0.48, 0.42))
	_add_multimesh_asset(root, "veg_rock_a_near", rock_a_tfs, 210.0, not low, cliff_mat)
	_add_multimesh_asset(root, "veg_rock_b_near", rock_b_tfs, 210.0, not low, basalt_mat)
	_add_multimesh_asset(root, "veg_rock_c_near", rock_c_tfs, 210.0, not low, moss_mat)

	# Fallen weathered driftwood logs tucked onto outer side gravel bars (clear of bike channel!)
	for log_spec: Array in [[-13.5, -2.55, 4.2, 0.24, 0.23], [9.6, 2.65, 3.2, -0.28, 0.18]]:
		var lax := float(log_spec[0])
		var laz := sin(lax * 0.11) * 2.2 + float(log_spec[1])
		var log_pos := pos + b * Vector3(lax, 0.0, laz)
		var log_y := _sample_drawn_local_y(chunk, log_pos.x, log_pos.z)
		var r_log := float(log_spec[4])
		var log_mi := Build.cyl(r_log * 0.85, r_log, float(log_spec[2]), 8, dark_wood)
		log_mi.position = Vector3(log_pos.x, log_y + r_log * 0.48, log_pos.z)
		log_mi.rotation = Vector3(0.06, yaw + float(log_spec[3]), PI * 0.5)
		log_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		log_mi.visibility_range_end = 180.0
		root.add_child(log_mi)

	# Natural creek-bank grass clumps & dry undergrowth (batched MultiMesh, 3 draw calls total)
	var grass_tfs: Array[Transform3D] = []
	var under_a_tfs: Array[Transform3D] = []
	var under_b_tfs: Array[Transform3D] = []
	var bank_plant_count := 32 if low else 68
	for i in bank_plant_count:
		var t := float(i) / float(bank_plant_count - 1)
		var ax := lerpf(-25.0, 25.0, t)
		var bank_side := 1.0 if (i % 2 == 0) else -1.0
		var wobble := sin(ax * 0.11) * 2.2
		var offset := bank_side * (3.2 + float((i * 19) % 7) * 0.55)
		# Keep plants off the bridge deck & gravel ramp corridor (|ax| < 2.8)
		if absf(ax) < 2.9:
			continue
		var gp := pos + b * Vector3(ax, 0.0, wobble + offset)
		if not chunk._is_clear_of_roads(gp, 3.6):
			continue
		var gy := _sample_drawn_local_y(chunk, gp.x, gp.z)
		var sc := 0.85 + float((i * 13) % 7) * 0.11
		var gb := Basis(Vector3.UP, float(i) * 1.91).scaled(Vector3(sc, sc * (0.85 + 0.25 * float(i % 2)), sc))
		var tf := Transform3D(gb, Vector3(gp.x, gy - 0.05, gp.z))
		var mod := i % 5
		if mod <= 2:
			grass_tfs.append(tf)
		elif mod == 3:
			under_a_tfs.append(tf)
		else:
			under_b_tfs.append(tf)
	# Also tuft grass along the outer edges of both gravel approach ramps & tracks
	for side: float in [-1.0, 1.0]:
		for step_i in 6:
			var tz := side * (8.5 + float(step_i) * 2.2)
			for sx: float in [-2.35, 2.35]:
				var gp := pos + b * Vector3(sx, 0.0, tz)
				if chunk._is_clear_of_roads(gp, 3.4):
					var gy := _sample_drawn_local_y(chunk, gp.x, gp.z)
					var sc := 0.78 + float((step_i * 7 + (1 if sx > 0.0 else 0)) % 5) * 0.10
					var gb := Basis(Vector3.UP, float(step_i) * 1.3 + sx).scaled(Vector3.ONE * sc)
					grass_tfs.append(Transform3D(gb, Vector3(gp.x, gy - 0.04, gp.z)))
	var veg_mat := WorldPropAssets.get_vegetation_mat()
	_add_multimesh_asset(root, "veg_grass_clump", grass_tfs, 130.0, false, veg_mat, Color(0.84, 0.88, 0.68))
	_add_multimesh_asset(root, "veg_undergrowth_a", under_a_tfs, 140.0, false, veg_mat, Color(0.76, 0.86, 0.66))
	_add_multimesh_asset(root, "veg_undergrowth_b", under_b_tfs, 140.0, false, veg_mat, Color(0.74, 0.82, 0.64))

	# Real wind-swaying shrubs framing the gully rims, abutment wing walls, and boulders
	var shrub_spots: Array = [
		[-22.5, -5.0, 1.05], [-19.2, 5.2, 0.92], [-15.2, -4.6, 0.85], [-11.5, 5.4, 1.00],
		[-6.2, 5.6, 0.88], [-4.8, -5.2, 0.95], [4.6, 5.2, 0.86], [5.8, -5.2, 0.92],
		[8.6, 5.6, 1.02], [11.2, -5.0, 0.95], [16.4, 6.2, 0.90], [23.2, 4.8, 1.05],
		# Framing corners of the concrete wing walls
		[-3.6, 6.8, 0.85], [3.6, 6.6, 0.78], [-3.8, -6.6, 0.88], [3.8, -6.4, 0.82],
		# Screening shrubs hugging the sides & bridge-facing edge of the hidden jump ramp
		[14.2, -3.6, 1.15], [14.8, -1.2, 0.98], [15.4, 0.2, 0.86], [21.2, -3.8, 1.08], [21.4, -0.8, 0.94],
	]
	for i in shrub_spots.size():
		var ss: Array = shrub_spots[i]
		var sp := pos + b * Vector3(float(ss[0]), 0.0, float(ss[1]))
		if chunk._is_clear_of_roads(sp, 3.8):
			var sy := _sample_drawn_local_y(chunk, sp.x, sp.z)
			_spawn_shrub(root, Vector3(sp.x, sy - 0.08, sp.z), float(i) * 1.61, float(ss[2]))

	# Hidden weathered timber-and-earth jump ramp tucked ~18 m down-gully (launches across wash clear of bridge)
	var ramp_world_local := pos + b * Vector3(18.0, 0.0, -3.4)
	if chunk._is_clear_of_roads(ramp_world_local, 6.5):
		# Start on the near bank. A launch deck anchored to the gully floor
		# buried the first half in the descent and caught the nose of the car.
		var bank_z := -14.0
		var bank_y := INF
		for x: float in [-1.7, 0.0, 1.7]:
			var bank := ramp_world_local + b * Vector3(x, 0.0, bank_z)
			bank_y = minf(bank_y, _sample_drawn_local_y(chunk, bank.x, bank.z))
		bank_y -= 0.14
		var ramp_pitch := -0.20
		var ramp_w := 3.4
		var ramp_l := 5.2
		var ramp_h_len := ramp_l * cos(-ramp_pitch)
		var j_rise := ramp_l * sin(-ramp_pitch)
		# Join the top faces, accounting for half the thickness of the planks.
		var join_z := -ramp_h_len * 0.5 + 0.11 * sin(ramp_pitch)
		var run := join_z - bank_z
		var rise := run * 0.065
		var center_y := bank_y + rise + j_rise * 0.5 - 0.11 * cos(ramp_pitch)
		var ramp_center := Vector3(ramp_world_local.x, center_y, ramp_world_local.z)
		var ramp_g := Node3D.new()
		ramp_g.name = "HiddenGullyJumpRamp"
		ramp_g.position = ramp_center
		ramp_g.rotation.y = yaw
		root.add_child(ramp_g)
		var run_pitch := -atan2(rise, run)
		var run_size := Vector3(ramp_w, 0.22, Vector2(run, rise).length())
		var run_mid := Vector3(0.0, bank_y - center_y + rise * 0.5, bank_z + run * 0.5)
		var run_center := run_mid - Basis(Vector3.RIGHT, run_pitch).y * 0.11
		_add_box(ramp_g, run_size, run_center, gravel, Vector3(run_pitch, 0, 0))
		_add_collider(ramp_g, run_size, run_center, 0.0, run_pitch)
		# Weathered plank launch deck + darker worn tire-track runners + side wheel bumper rails
		_add_box(ramp_g, Vector3(ramp_w, 0.22, ramp_l), Vector3.ZERO, planks, Vector3(ramp_pitch, 0.0, 0.0))
		for tx: float in [-0.82, 0.82]:
			_add_box(ramp_g, Vector3(0.54, 0.04, ramp_l), Vector3(tx, 0.115, 0.0), dark_wood, Vector3(ramp_pitch, 0.0, 0.0), false)
		for sx: float in [-ramp_w * 0.5 + 0.12, ramp_w * 0.5 - 0.12]:
			_add_box(ramp_g, Vector3(0.14, 0.18, ramp_l), Vector3(sx, 0.12, 0.0), dark_wood, Vector3(ramp_pitch, 0.0, 0.0), false)
		# Solid warmer gravel berm wedge flush underneath the deck + buried skirt
		_add_prism_ramp(ramp_g, ramp_w - 0.18, ramp_h_len, j_rise, Vector3(0.0, -0.11, 0.0), 0.0, gravel, true)
		# Carry both surfaces down to the wash. Keep the fill below the tyre faces.
		_add_prism_ramp(ramp_g, ramp_w - 0.18, run, rise, run_mid - Vector3.UP * 0.11, 0.0, gravel, false)
		_add_box(ramp_g, Vector3(ramp_w - 0.18, rise, ramp_h_len), Vector3(0.0, bank_y - center_y - 0.11 + rise * 0.5, 0.0), gravel, Vector3.ZERO, false)
		var fill_size := Vector3(ramp_w - 0.18, 4.5, ramp_h_len * 0.5 - bank_z)
		var fill_mid := Vector3(0.0, bank_y - center_y - 0.11 - fill_size.y * 0.5, bank_z + fill_size.z * 0.5)
		_add_box(ramp_g, fill_size, fill_mid, gravel, Vector3.ZERO, false)
		_add_collider(ramp_g, fill_size, fill_mid, 0.0)
		# Timber retaining posts & rear lip bulkhead framing the wedge so it reads hand-built
		for sx: float in [-ramp_w * 0.5 + 0.06, ramp_w * 0.5 - 0.06]:
			for tz: float in [-0.2, 1.05, 2.28]:
				var top_y := tz * tan(-ramp_pitch) - 0.05
				_add_box(ramp_g, Vector3(0.20, top_y + 1.85, 0.20), Vector3(sx, (top_y - 1.85) * 0.5, tz), dark_wood, Vector3.ZERO, false)
		# Rear cross-beam bulkhead under the high +Z launch lip
		var lip_z := ramp_h_len * 0.5 - 0.06
		_add_box(ramp_g, Vector3(ramp_w + 0.04, 0.28, 0.22), Vector3(0.0, j_rise * 0.5 - 0.22, lip_z), dark_wood, Vector3.ZERO, false)
		_add_box(ramp_g, Vector3(ramp_w + 0.04, 0.24, 0.22), Vector3(0.0, j_rise * 0.5 - 0.78, lip_z), dark_wood, Vector3.ZERO, false)
		# Exact matching solid sloped jump collider
		var j_sb := StaticBody3D.new()
		j_sb.collision_layer = PhysicsLayers.STATIC
		j_sb.collision_mask = 0
		j_sb.position = ramp_center
		j_sb.basis = b * Basis(Vector3.RIGHT, ramp_pitch)
		var j_cs := CollisionShape3D.new()
		var j_sh := BoxShape3D.new()
		j_sh.size = Vector3(ramp_w, 0.22, ramp_l)
		j_cs.shape = j_sh
		j_sb.add_child(j_cs)
		root.add_child(j_sb)


static func _build_highlands_barn(root: Node3D, chunk: DistrictChunk3D, pos: Vector3, yaw: float) -> void:
	var barn := Node3D.new()
	barn.name = "HighlandsBarnPBR"
	barn.position = pos
	barn.rotation.y = yaw
	root.add_child(barn)

	var siding := Build.facade(Color(0.95, 0.88, 0.85), "barn_red")
	var roof := Build.facade(Color(0.92, 0.90, 0.86), "rusted_tin")
	var trim := Build.facade(Color(0.60, 0.52, 0.44), "bridge_wood")
	var dark_door := Build.matte(Color(0.10, 0.08, 0.07), 0.94)
	var gravel := Build.facade(Color.WHITE, "gravel_drive")
	var rust_drum := Build.metal(Color(0.42, 0.24, 0.16), 0.45, 0.78)

	var w := 11.2
	var d := 10.4
	var h := 4.4
	var rise := 3.1

	# Gravel foundation apron sunk 0.35 m so slopes never expose an air gap
	_add_box(barn, Vector3(15.6, 0.70, 14.8), Vector3(0.0, -0.32, 0.6), gravel, Vector3.ZERO, false)
	# Main timber walls + foundation plinth
	_add_box(barn, Vector3(w, h + 0.8, d), Vector3(0.0, h * 0.5 - 0.4, 0.0), siding)
	# Smooth triangular gable prism meeting the pitched roof cleanly
	_add_gable_prism(barn, w, rise, d - 0.04, Vector3(0.0, h + rise * 0.5, 0.0), siding)
	# Pitched rusted corrugated tin roof
	_add_pitched_roof(barn, w, d, h, rise, 0.65, roof, trim)

	# Double sliding barn door opening + X-braced wood frame + hayloft hatch (front +Z)
	_add_box(barn, Vector3(3.4, 3.1, 0.18), Vector3(0.0, 1.55, d * 0.5 + 0.03), dark_door, Vector3.ZERO, false)
	_add_box(barn, Vector3(3.65, 0.18, 0.28), Vector3(0.0, 3.15, d * 0.5 + 0.06), trim, Vector3.ZERO, false)
	for sx: float in [-1.75, 1.75]:
		_add_box(barn, Vector3(0.18, 3.15, 0.26), Vector3(sx, 1.57, d * 0.5 + 0.06), trim, Vector3.ZERO, false)
	# Open sliding door panel shifted right
	_add_box(barn, Vector3(1.85, 3.05, 0.10), Vector3(2.55, 1.52, d * 0.5 + 0.14), trim, Vector3.ZERO, false)
	# Loft hatch
	_add_box(barn, Vector3(1.45, 1.45, 0.18), Vector3(0.0, h + 1.15, d * 0.5 + 0.03), dark_door, Vector3.ZERO, false)
	_add_box(barn, Vector3(1.62, 0.14, 0.24), Vector3(0.0, h + 1.90, d * 0.5 + 0.06), trim, Vector3.ZERO, false)
	# NO TRESPASSING metal sign beside the front door
	_add_quad_panel(barn, 0.85, 0.56, Vector3(-2.65, 2.05, d * 0.5 + 0.05), Vector3.ZERO, Build.rural_sign_mat("no_trespassing"))

	# Left lean-to firewood shelter
	_add_box(barn, Vector3(2.6, 0.12, 6.2), Vector3(-w * 0.5 - 1.25, 2.55, 0.0), roof, Vector3(0.0, 0.0, 0.28))
	for pz: float in [-2.6, 0.0, 2.6]:
		_add_box(barn, Vector3(0.18, 2.9, 0.18), Vector3(-w * 0.5 - 2.35, 1.05, pz), trim)
	_add_firewood_stack(barn, Vector3(-w * 0.5 - 1.25, 0.02, -1.2), PI * 0.5, trim)
	_add_firewood_stack(barn, Vector3(-w * 0.5 - 1.25, 0.02, 1.1), PI * 0.5, trim)

	# Weathered barrel
	var drum := Build.cyl(0.29, 0.29, 0.88, 10, rust_drum)
	drum.position = Vector3(-3.3, 0.44, d * 0.5 + 1.15)
	barn.add_child(drum)

	# Solid barn collider
	_add_collider(root, Vector3(w, h + 0.8, d), pos + Vector3(0.0, h * 0.5, 0.0), yaw)
	_add_collider(root, Vector3(2.4, 2.6, 6.0), pos + Basis(Vector3.UP, yaw) * Vector3(-w * 0.5 - 1.25, 1.3, 0.0), yaw)

	# Split-rail fence framing the yard corner (outside road clearance)
	var f0 := Vector2(pos.x - 8.2, pos.z + 7.2)
	var f1 := Vector2(pos.x - 2.8, pos.z + 9.2)
	if chunk._is_clear_of_roads(Vector3(f0.x, 0.0, f0.y), 4.5) and chunk._is_clear_of_roads(Vector3(f1.x, 0.0, f1.y), 4.5):
		_add_split_rail_fence(root, f0, f1, chunk, trim, 3)


static func _build_highlands_cabin(root: Node3D, pos: Vector3, yaw: float) -> void:
	var cabin := Node3D.new()
	cabin.name = "HighlandsCabinPBR"
	cabin.position = pos
	cabin.rotation.y = yaw
	root.add_child(cabin)

	var wood := Build.facade(Color(0.95, 0.90, 0.84), "cabin_wood")
	var deck := Build.facade(Color(0.86, 0.82, 0.78), "bridge_wood")
	var roof := Build.facade(Color(0.92, 0.88, 0.84), "rusted_tin")
	var stone := Build.facade(Color(0.54, 0.52, 0.50), "rural_concrete")
	var gravel := Build.facade(Color.WHITE, "gravel_drive")
	var win_mat := Build.rural_window_mat("cabin_curtain", true)
	var door_mat := Build.matte(Color(0.22, 0.14, 0.10), 0.82)

	var w := 7.8
	var d := 6.0
	var h := 3.2
	var rise := 2.1

	_add_box(cabin, Vector3(11.4, 0.70, 10.6), Vector3(0.0, -0.32, 0.8), gravel, Vector3.ZERO, false)
	# Main cabin body sunk into ground so zero floating on hills
	_add_box(cabin, Vector3(w, h + 0.8, d), Vector3(0.0, h * 0.5 - 0.4, 0.0), wood)
	_add_gable_prism(cabin, w, rise, d - 0.04, Vector3(0.0, h + rise * 0.5, 0.0), wood)
	_add_pitched_roof(cabin, w, d, h, rise, 0.55, roof, deck)

	# Front covered timber porch + deck + steps (+Z)
	_add_box(cabin, Vector3(w, 0.22, 2.0), Vector3(0.0, 0.11, d * 0.5 + 1.0), deck)
	_add_box(cabin, Vector3(w + 0.4, 0.12, 2.25), Vector3(0.0, h - 0.22, d * 0.5 + 1.05), roof, Vector3(0.18, 0.0, 0.0))
	for px: float in [-3.5, -1.2, 1.2, 3.5]:
		_add_box(cabin, Vector3(0.16, h - 0.30, 0.16), Vector3(px, (h - 0.30) * 0.5 + 0.12, d * 0.5 + 1.85), deck)
	# Entry door & framed warm curtain windows
	var trim_dark := Build.matte(Color(0.18, 0.13, 0.10), 0.85)
	_add_box(cabin, Vector3(1.05, 2.15, 0.12), Vector3(0.0, 1.18, d * 0.5 + 0.03), door_mat, Vector3.ZERO, false)
	_add_framed_window(cabin, 1.32, 1.22, Vector3(-2.15, 1.65, d * 0.5 + 0.02), Vector3.ZERO, win_mat, trim_dark)
	_add_framed_window(cabin, 1.32, 1.22, Vector3(2.15, 1.65, d * 0.5 + 0.02), Vector3.ZERO, win_mat, trim_dark)
	_add_framed_window(cabin, 1.22, 1.12, Vector3(w * 0.5 + 0.02, 1.65, 0.0), Vector3(0.0, PI * 0.5, 0.0), win_mat, trim_dark)
	# Stone chimney
	_add_box(cabin, Vector3(0.95, h + rise + 0.9, 0.95), Vector3(-w * 0.5 + 0.35, (h + rise + 0.5) * 0.5, -0.6), stone)
	# Stacked firewood next to porch
	_add_firewood_stack(cabin, Vector3(w * 0.5 + 0.65, 0.0, 0.4), PI * 0.5, deck)

	# Cabin wall collider + walkable front porch deck collider
	var cb := Basis(Vector3.UP, yaw)
	_add_collider(root, Vector3(w, h + 0.8, d), pos + Vector3(0.0, h * 0.5 - 0.4, 0.0), yaw)
	_add_collider(root, Vector3(w, 0.22, 2.0), pos + cb * Vector3(0.0, 0.11, d * 0.5 + 1.0), yaw)


static func _build_trailer(parent: Node3D, pos: Vector3, yaw: float, tint: Color, has_awning: bool) -> void:
	var tr := Node3D.new()
	tr.position = pos
	tr.rotation.y = yaw
	parent.add_child(tr)

	var siding := Build.facade(tint, "trailer")
	var roof := Build.facade(Color(0.90, 0.88, 0.84), "rusted_tin")
	var skirt := Build.facade(Color(0.55, 0.56, 0.54), "rusted_tin")
	var wood := Build.facade(Color(0.75, 0.68, 0.60), "bridge_wood")
	var win_mat := Build.rural_window_mat("cabin_curtain", false)
	var steel := Build.metal(Color(0.32, 0.34, 0.36), 0.65, 0.52)
	var propane_mat := Build.matte(Color(0.86, 0.86, 0.84), 0.52)

	var w := 11.2
	var d := 3.4
	var h := 2.65
	# Skirting resting solidly in ground
	_add_box(tr, Vector3(w - 0.15, 1.15, d - 0.15), Vector3(0.0, 0.05, 0.0), skirt)
	# Main trailer body
	_add_box(tr, Vector3(w, h, d), Vector3(0.0, 0.60 + h * 0.5, 0.0), siding)
	# Slight bowed metal roof cap
	_add_box(tr, Vector3(w + 0.18, 0.18, d + 0.22), Vector3(0.0, 0.60 + h + 0.06, 0.0), roof)
	# Front door + windows (+Z)
	_add_box(tr, Vector3(0.88, 2.02, 0.10), Vector3(-1.3, 1.62, d * 0.5 + 0.03), Build.matte(Color(0.78, 0.78, 0.76), 0.65), Vector3.ZERO, false)
	_add_quad_panel(tr, 1.55, 0.95, Vector3(1.85, 1.95, d * 0.5 + 0.04), Vector3.ZERO, win_mat)
	_add_quad_panel(tr, 1.15, 0.85, Vector3(-3.8, 1.95, d * 0.5 + 0.04), Vector3.ZERO, win_mat)
	# Wooden entry steps + handrail
	_add_box(tr, Vector3(1.35, 0.62, 1.15), Vector3(-1.3, 0.30, d * 0.5 + 0.58), wood)
	_add_box(tr, Vector3(0.06, 0.88, 0.06), Vector3(-1.90, 0.95, d * 0.5 + 1.08), steel, Vector3.ZERO, false)
	_add_box(tr, Vector3(0.06, 0.88, 0.06), Vector3(-0.70, 0.95, d * 0.5 + 1.08), steel, Vector3.ZERO, false)
	_add_box(tr, Vector3(1.26, 0.06, 0.06), Vector3(-1.30, 1.38, d * 0.5 + 1.08), steel, Vector3.ZERO, false)
	if has_awning:
		_add_box(tr, Vector3(1.85, 0.08, 1.25), Vector3(-1.3, 2.86, d * 0.5 + 0.55), Build.matte(Color(0.74, 0.68, 0.58), 0.85), Vector3(0.28, 0.0, 0.0), false)
	# Pair of horizontal propane tanks on the end
	var tank := Build.cyl(0.22, 0.22, 0.95, 10, propane_mat)
	tank.rotation.z = PI * 0.5
	tank.position = Vector3(w * 0.5 + 0.52, 0.42, 0.65)
	tr.add_child(tank)

	_add_collider(parent, Vector3(w, h + 0.65, d + 0.4), pos + Vector3(0.0, (h + 0.65) * 0.5, 0.0), yaw)


static func dress_highlands(chunk: DistrictChunk3D, exclusions: Array[Vector3] = []) -> void:
	if Engine.is_editor_hint():
		return
	var root := _make_root(chunk, "Step3_Highlands")

	# 1. Replace placeholder brick barn with weathered red PBR barn
	var barn_pos := Vector3(BARN_LOCAL.x, chunk.sample_local_terrain_y(BARN_LOCAL.x, BARN_LOCAL.z), BARN_LOCAL.z)
	if not chunk._is_excluded(barn_pos, exclusions) and chunk._is_clear_of_roads(barn_pos, 11.0):
		_build_highlands_barn(root, chunk, barn_pos, 0.30)

	# 2. Replace placeholder stucco cabin with warm cedar PBR cabin
	var cabin_pos := Vector3(CABIN_LOCAL.x, chunk.sample_local_terrain_y(CABIN_LOCAL.x, CABIN_LOCAL.z), CABIN_LOCAL.z)
	if not chunk._is_excluded(cabin_pos, exclusions) and chunk._is_clear_of_roads(cabin_pos, 9.0):
		_build_highlands_cabin(root, cabin_pos, -0.60)

	# 3. Dress existing HighlandsHouse site with gravel approach pad + fence stub
	var house_pos := Vector3(HOUSE_LOCAL.x, chunk.sample_local_terrain_y(HOUSE_LOCAL.x, HOUSE_LOCAL.z), HOUSE_LOCAL.z)
	if not chunk._is_excluded(house_pos, exclusions) and chunk._is_clear_of_roads(house_pos, 7.0):
		_add_box(root, Vector3(11.0, 0.60, 10.5), house_pos + Vector3(0.0, -0.27, 0.0), Build.facade(Color.WHITE, "gravel_drive"), Vector3(0.0, 1.2, 0.0), false)

	# 4. Real wooden trail bridge crossing deep dry creek gully + ONE LANE BRIDGE sign + hidden jump ramp
	var br_yaw := 0.42
	var br_fwd := Vector2(sin(br_yaw), cos(br_yaw))
	var rim_a := chunk.sample_local_terrain_y(BRIDGE_LOCAL.x - br_fwd.x * 14.2, BRIDGE_LOCAL.z - br_fwd.y * 14.2)
	var rim_b := chunk.sample_local_terrain_y(BRIDGE_LOCAL.x + br_fwd.x * 14.2, BRIDGE_LOCAL.z + br_fwd.y * 14.2)
	var br_pos := Vector3(BRIDGE_LOCAL.x, (rim_a + rim_b) * 0.5, BRIDGE_LOCAL.z)
	if chunk._is_clear_of_roads(br_pos, 9.5) and chunk._is_on_dry_land(br_pos, 0.85):
		_build_wooden_bridge(root, chunk, br_pos, br_yaw)
		var bs := br_pos + Basis(Vector3.UP, br_yaw) * Vector3(3.15, 0.0, 13.6)
		bs.y = _sample_drawn_local_y(chunk, bs.x, bs.z)
		if chunk._is_clear_of_roads(bs, 4.0):
			_add_sign_post(root, "one_lane_bridge", bs, br_yaw, 1.15, 0.76, 1.75, false)

	# 5. Extracted wooden shed behind the barn clearing (from building_rural_set.glb)
	var sh_pos := Vector3(SHED_LOCAL.x, chunk.sample_local_terrain_y(SHED_LOCAL.x, SHED_LOCAL.z), SHED_LOCAL.z)
	if not chunk._is_excluded(sh_pos, exclusions) and chunk._is_clear_of_roads(sh_pos, 8.0) and chunk._is_on_dry_land(sh_pos, 0.85):
		_add_box(root, Vector3(8.0, 0.60, 8.4), sh_pos + Vector3(0.0, -0.28, 0.0), Build.facade(Color.WHITE, "gravel_drive"), Vector3(0.0, 0.30, 0.0), false)
		_spawn_glb(root, "res://assets/buildings/step3/rural_wooden_shed_2.glb", sh_pos, 0.30, Vector3(6.0, 3.6, 6.5))


static func dress_airfield(chunk: DistrictChunk3D, exclusions: Array[Vector3] = []) -> void:
	if Engine.is_editor_hint():
		return
	var root := _make_root(chunk, "Step3_AirfieldRural")
	var pad_mat := Build.facade(Color.WHITE, "rural_concrete")
	var gravel := Build.facade(Color.WHITE, "gravel_drive")
	var wood := Build.facade(Color.WHITE, "bridge_wood")

	# 1. Flightline Diner apron, sign & picnic tables around Rural_Diner_1_
	var diner_pos := Vector3(DINER_LOCAL.x, chunk.sample_local_terrain_y(DINER_LOCAL.x, DINER_LOCAL.z), DINER_LOCAL.z)
	if chunk._is_prop_spot_valid(diner_pos, 7.0, 0.65, exclusions):
		var d_yaw := 0.40
		var d_basis := Basis(Vector3.UP, d_yaw)
		_add_box(root, Vector3(19.5, 0.68, 13.5), diner_pos + Vector3(0.0, -0.31, 0.0), pad_mat, Vector3(0.0, d_yaw, 0.0), false)
		# Prominent roof/fascia sign mounted on steel struts
		var sign_pos := diner_pos + d_basis * Vector3(0.0, 4.95, 2.2)
		_add_sign_post(root, "flightline_diner", sign_pos - Vector3(0.0, 1.45, 0.0), d_yaw, 4.2, 2.1, 2.2, true)
		# Diner picnic tables in the lot
		var t1 := diner_pos + d_basis * Vector3(-5.8, 0.0, 4.8)
		var t2 := diner_pos + d_basis * Vector3(-2.6, 0.0, 5.4)
		if chunk._is_clear_of_roads(t1, 4.0) and chunk._is_clear_of_airfield(t1, 10.0):
			_add_picnic_table(root, Vector3(t1.x, chunk.sample_local_terrain_y(t1.x, t1.z), t1.z), d_yaw + 0.08, wood)
		if chunk._is_clear_of_roads(t2, 4.0) and chunk._is_clear_of_airfield(t2, 10.0):
			_add_picnic_table(root, Vector3(t2.x, chunk.sample_local_terrain_y(t2.x, t2.z), t2.z), d_yaw - 0.12, wood)
		# Subtle oil puddle decal on concrete apron
		_add_quad_panel(root, 2.4, 2.4, diner_pos + d_basis * Vector3(5.6, 0.05, 4.2), Vector3(-PI * 0.5, d_yaw + 0.4, 0.0), Build.rural_decal_mat("oil_stain"))

	# 2. Shady Pines Estates trailer park cluster (clear of runway, roads & exclusions)
	var tp_origin := Vector3(TRAILERS_LOCAL.x, chunk.sample_local_terrain_y(TRAILERS_LOCAL.x, TRAILERS_LOCAL.z), TRAILERS_LOCAL.z)
	if not chunk._is_excluded(tp_origin, exclusions) and chunk._is_clear_of_roads(tp_origin, 12.0) and chunk._is_clear_of_airfield(tp_origin, 16.0) and chunk._is_on_dry_land(tp_origin, 0.85):
		_add_box(root, Vector3(26.0, 0.62, 22.0), tp_origin + Vector3(0.0, -0.29, 0.0), gravel, Vector3(0.0, 0.15, 0.0), false)
		var specs: Array = [
			[Vector3(-5.5, 0.0, -4.5), 0.15, Color(0.96, 0.94, 0.88), true],
			[Vector3(5.5, 0.0, 3.8), -0.25, Color(0.84, 0.92, 0.88), false],
		]
		for sp: Array in specs:
			var lp: Vector3 = tp_origin + (sp[0] as Vector3)
			lp.y = chunk.sample_local_terrain_y(lp.x, lp.z)
			if chunk._is_clear_of_roads(lp, 7.5) and chunk._is_clear_of_airfield(lp, 12.0) and chunk._is_building_site_valid(lp, 11.4, 3.8, 0.85):
				_build_trailer(root, lp, float(sp[1]), sp[2] as Color, bool(sp[3]))
		var tp_sign := tp_origin + Vector3(-10.0, 0.0, 7.0)
		tp_sign.y = chunk.sample_local_terrain_y(tp_sign.x, tp_sign.z)
		if chunk._is_clear_of_roads(tp_sign, 4.0):
			_add_sign_post(root, "shady_pines", tp_sign, 0.35, 2.2, 1.35, 2.1, true)
		_add_mailbox(root, tp_origin + Vector3(-7.0, 0.0, 8.2), 0.25)
		_add_mailbox(root, tp_origin + Vector3(-6.2, 0.0, 8.4), 0.25)

	# 3. Last Chance General rural store (extracted from building_rural_set.glb + custom sign & dressing)
	var st_pos := Vector3(STORE_LOCAL.x, chunk.sample_local_terrain_y(STORE_LOCAL.x, STORE_LOCAL.z), STORE_LOCAL.z)
	if not chunk._is_excluded(st_pos, exclusions) and chunk._is_clear_of_roads(st_pos, 10.0) and chunk._is_clear_of_airfield(st_pos, 14.0) and chunk._is_on_dry_land(st_pos, 0.85):
		var s_yaw := -0.22
		var s_basis := Basis(Vector3.UP, s_yaw)
		_add_box(root, Vector3(13.5, 0.62, 12.5), st_pos + Vector3(0.0, -0.29, 0.0), gravel, Vector3(0.0, s_yaw, 0.0), false)
		var spawned := _spawn_glb(root, "res://assets/buildings/step3/rural_store_small_1.glb", st_pos, s_yaw, Vector3(8.5, 4.4, 7.5))
		if not spawned:
			_add_box(root, Vector3(8.2, 3.6, 6.4), st_pos + Vector3(0.0, 1.8, 0.0), Build.facade(Color.WHITE, "cabin_wood"), Vector3(0.0, s_yaw, 0.0))
			_add_collider(root, Vector3(8.2, 3.6, 6.4), st_pos + Vector3(0.0, 1.8, 0.0), s_yaw)
		_add_sign_post(root, "last_chance_general", st_pos + s_basis * Vector3(-4.8, 0.0, 4.6), s_yaw + 0.12, 2.3, 1.5, 2.35, true)
		_add_picnic_table(root, st_pos + s_basis * Vector3(4.2, 0.0, 4.4), s_yaw, wood)

	# 4. Airfield Quonset Hut maintenance shed (extracted from building_rural_set.glb + CAUTION sign + oil stain)
	var q_pos := Vector3(QUONSET_LOCAL.x, chunk.sample_local_terrain_y(QUONSET_LOCAL.x, QUONSET_LOCAL.z), QUONSET_LOCAL.z)
	if not chunk._is_excluded(q_pos, exclusions) and chunk._is_clear_of_roads(q_pos, 10.5) and chunk._is_clear_of_airfield(q_pos, 14.0) and chunk._is_on_dry_land(q_pos, 0.85):
		var q_yaw := 0.28
		var q_basis := Basis(Vector3.UP, q_yaw)
		_add_box(root, Vector3(16.5, 0.62, 13.5), q_pos + Vector3(0.0, -0.29, 0.0), pad_mat, Vector3(0.0, q_yaw, 0.0), false)
		_spawn_glb(root, "res://assets/buildings/step3/rural_quonset_hut.glb", q_pos, q_yaw, Vector3(13.5, 5.2, 9.5))
		_add_quad_panel(root, 2.8, 2.8, q_pos + q_basis * Vector3(3.2, 0.05, 4.6), Vector3(-PI * 0.5, q_yaw, 0.0), Build.rural_decal_mat("oil_stain"))
		_add_sign_post(root, "caution_high_voltage", q_pos + q_basis * Vector3(-6.4, 0.0, 5.2), q_yaw, 1.25, 0.85, 1.80, false)
