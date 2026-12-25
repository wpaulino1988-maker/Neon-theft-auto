class_name RuralDressing
extends RefCounted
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


static func _make_root(chunk: DistrictChunk3D, node_name: String) -> Node3D:
	var host: Node3D = chunk._props_root if chunk._props_root != null and is_instance_valid(chunk._props_root) else chunk
	var existing := host.get_node_or_null(node_name) as Node3D
	if existing != null:
		return existing
	var root := Node3D.new()
	root.name = node_name
	host.add_child(root)
	return root


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, cast_shadow := true) -> MeshInstance3D:
	var mi := Build.box(size.x, size.y, size.z, mat)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	parent.add_child(mi)
	return mi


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
		var y := chunk._sample_local_terrain_y(p.x, p.y)
		_add_box(parent, Vector3(0.14, 1.15, 0.14), Vector3(p.x, y + 0.52, p.y), wood_mat, Vector3.ZERO, false)
		if i < posts - 1:
			var t2 := float(i + 1) / float(posts - 1)
			var p2 := start_xz.lerp(end_xz, t2)
			var y2 := chunk._sample_local_terrain_y(p2.x, p2.y)
			var mid := (p + p2) * 0.5
			var mid_y := (y + y2) * 0.5
			var seg_len := p.distance_to(p2)
			var pitch := -atan2(y2 - y, seg_len)
			_add_box(parent, Vector3(0.08, 0.10, seg_len), Vector3(mid.x, mid_y + 0.92, mid.y), wood_mat, Vector3(pitch, yaw, 0.0), false)
			_add_box(parent, Vector3(0.08, 0.10, seg_len), Vector3(mid.x, mid_y + 0.50, mid.y), wood_mat, Vector3(pitch, yaw, 0.0), false)


static func _add_picnic_table(parent: Node3D, pos: Vector3, yaw: float, wood_mat: Material) -> void:
	var t := Node3D.new()
	t.position = pos
	t.rotation.y = yaw
	parent.add_child(t)
	_add_box(t, Vector3(1.80, 0.08, 0.80), Vector3(0.0, 0.74, 0.0), wood_mat)
	_add_box(t, Vector3(1.80, 0.06, 0.30), Vector3(0.0, 0.44, 0.58), wood_mat, Vector3.ZERO, false)
	_add_box(t, Vector3(1.80, 0.06, 0.30), Vector3(0.0, 0.44, -0.58), wood_mat, Vector3.ZERO, false)
	for lx: float in [-0.65, 0.65]:
		_add_box(t, Vector3(0.10, 0.76, 0.10), Vector3(lx, 0.36, 0.30), wood_mat, Vector3(0.28, 0.0, 0.0), false)
		_add_box(t, Vector3(0.10, 0.76, 0.10), Vector3(lx, 0.36, -0.30), wood_mat, Vector3(-0.28, 0.0, 0.0), false)
	_add_collider(parent, Vector3(1.85, 0.80, 1.45), pos + Vector3(0.0, 0.40, 0.0), yaw)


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
	var g := Node3D.new()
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


static func _build_wooden_bridge(root: Node3D, pos: Vector3, yaw: float) -> void:
	var br := Node3D.new()
	br.name = "HighlandsWoodenBridge"
	br.position = pos
	br.rotation.y = yaw
	root.add_child(br)

	var planks := Build.facade(Color(0.92, 0.88, 0.82), "bridge_wood")
	var stone := Build.facade(Color(0.68, 0.66, 0.62), "rural_concrete")
	var gravel := Build.facade(Color.WHITE, "gravel_drive")
	var length := 9.2
	var width := 3.8
	var deck_y := 0.62

	# Stone-concrete abutments anchored firmly into the ground
	for az: float in [-length * 0.5 - 0.35, length * 0.5 + 0.35]:
		_add_box(br, Vector3(width + 0.8, deck_y + 0.9, 1.15), Vector3(0.0, deck_y * 0.5 - 0.45, az), stone)
	# Smooth packed-gravel ramp approaches on both ends
	for side: float in [-1.0, 1.0]:
		var rz := side * (length * 0.5 + 2.35)
		_add_box(br, Vector3(width + 0.4, 0.26, 3.8), Vector3(0.0, deck_y * 0.5 - 0.08, rz), gravel, Vector3(side * 0.16, 0.0, 0.0), false)
	# Horizontal plank deck + underside beams
	_add_box(br, Vector3(width, 0.22, length), Vector3(0.0, deck_y - 0.05, 0.0), planks)
	for bx: float in [-1.25, 0.0, 1.25]:
		_add_box(br, Vector3(0.24, 0.32, length + 0.4), Vector3(bx, deck_y - 0.28, 0.0), planks, Vector3.ZERO, false)
	# Trestle support posts
	for pz: float in [-2.6, 0.0, 2.6]:
		for px: float in [-1.55, 1.55]:
			_add_box(br, Vector3(0.24, deck_y + 0.95, 0.24), Vector3(px, deck_y * 0.5 - 0.45, pz), planks, Vector3.ZERO, false)
	# Heavy timber guardrails
	for sx: float in [-width * 0.5 + 0.12, width * 0.5 - 0.12]:
		_add_box(br, Vector3(0.14, 0.14, length), Vector3(sx, deck_y + 0.96, 0.0), planks, Vector3.ZERO, false)
		_add_box(br, Vector3(0.12, 0.12, length), Vector3(sx, deck_y + 0.52, 0.0), planks, Vector3.ZERO, false)
		for pz: float in [-4.2, -2.1, 0.0, 2.1, 4.2]:
			_add_box(br, Vector3(0.16, 1.12, 0.16), Vector3(sx, deck_y + 0.52, pz), planks, Vector3.ZERO, false)

	# Solid deck collider + sloped ramp colliders + rail colliders (walkable & drivable)
	var b := Basis(Vector3.UP, yaw)
	_add_collider(root, Vector3(width, 0.26, length), pos + Vector3(0.0, deck_y - 0.06, 0.0), yaw)
	for side: float in [-1.0, 1.0]:
		var rz := side * (length * 0.5 + 2.35)
		var local_ramp := Vector3(0.0, deck_y * 0.5 - 0.08, rz)
		var ramp_sb := StaticBody3D.new()
		ramp_sb.collision_layer = PhysicsLayers.STATIC
		ramp_sb.collision_mask = 0
		ramp_sb.position = pos + b * local_ramp
		ramp_sb.basis = b * Basis(Vector3.RIGHT, side * 0.16)
		var ramp_cs := CollisionShape3D.new()
		var ramp_sh := BoxShape3D.new()
		ramp_sh.size = Vector3(width + 0.4, 0.26, 3.8)
		ramp_cs.shape = ramp_sh
		ramp_sb.add_child(ramp_cs)
		root.add_child(ramp_sb)
	for sx: float in [-width * 0.5 + 0.12, width * 0.5 - 0.12]:
		_add_collider(root, Vector3(0.22, 1.05, length), pos + b * Vector3(sx, deck_y + 0.52, 0.0), yaw)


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
	var barn_pos := Vector3(BARN_LOCAL.x, chunk._sample_local_terrain_y(BARN_LOCAL.x, BARN_LOCAL.z), BARN_LOCAL.z)
	if not chunk._is_excluded(barn_pos, exclusions) and chunk._is_clear_of_roads(barn_pos, 11.0):
		_build_highlands_barn(root, chunk, barn_pos, 0.30)

	# 2. Replace placeholder stucco cabin with warm cedar PBR cabin
	var cabin_pos := Vector3(CABIN_LOCAL.x, chunk._sample_local_terrain_y(CABIN_LOCAL.x, CABIN_LOCAL.z), CABIN_LOCAL.z)
	if not chunk._is_excluded(cabin_pos, exclusions) and chunk._is_clear_of_roads(cabin_pos, 9.0):
		_build_highlands_cabin(root, cabin_pos, -0.60)

	# 3. Dress existing HighlandsHouse site with gravel approach pad + fence stub
	var house_pos := Vector3(HOUSE_LOCAL.x, chunk._sample_local_terrain_y(HOUSE_LOCAL.x, HOUSE_LOCAL.z), HOUSE_LOCAL.z)
	if not chunk._is_excluded(house_pos, exclusions) and chunk._is_clear_of_roads(house_pos, 7.0):
		_add_box(root, Vector3(11.0, 0.60, 10.5), house_pos + Vector3(0.0, -0.27, 0.0), Build.facade(Color.WHITE, "gravel_drive"), Vector3(0.0, 1.2, 0.0), false)

	# 4. Real wooden trail bridge crossing + ONE LANE BRIDGE warning sign south-east of the barn
	var br_pos := Vector3(BRIDGE_LOCAL.x, chunk._sample_local_terrain_y(BRIDGE_LOCAL.x, BRIDGE_LOCAL.z), BRIDGE_LOCAL.z)
	if chunk._is_clear_of_roads(br_pos, 9.5) and chunk._is_on_dry_land(br_pos, 0.85):
		_build_wooden_bridge(root, br_pos, 0.42)
		var bs := br_pos + Basis(Vector3.UP, 0.42) * Vector3(2.45, 0.0, 5.4)
		bs.y = chunk._sample_local_terrain_y(bs.x, bs.z)
		if chunk._is_clear_of_roads(bs, 4.0):
			_add_sign_post(root, "one_lane_bridge", bs, 0.42, 1.15, 0.76, 1.75, false)

	# 5. Extracted wooden shed behind the barn clearing (from building_rural_set.glb)
	var sh_pos := Vector3(SHED_LOCAL.x, chunk._sample_local_terrain_y(SHED_LOCAL.x, SHED_LOCAL.z), SHED_LOCAL.z)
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
	var diner_pos := Vector3(DINER_LOCAL.x, chunk._sample_local_terrain_y(DINER_LOCAL.x, DINER_LOCAL.z), DINER_LOCAL.z)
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
			_add_picnic_table(root, Vector3(t1.x, chunk._sample_local_terrain_y(t1.x, t1.z), t1.z), d_yaw + 0.08, wood)
		if chunk._is_clear_of_roads(t2, 4.0) and chunk._is_clear_of_airfield(t2, 10.0):
			_add_picnic_table(root, Vector3(t2.x, chunk._sample_local_terrain_y(t2.x, t2.z), t2.z), d_yaw - 0.12, wood)
		# Subtle oil puddle decal on concrete apron
		_add_quad_panel(root, 2.4, 2.4, diner_pos + d_basis * Vector3(5.6, 0.05, 4.2), Vector3(-PI * 0.5, d_yaw + 0.4, 0.0), Build.rural_decal_mat("oil_stain"))

	# 2. Shady Pines Estates trailer park cluster (clear of runway, roads & exclusions)
	var tp_origin := Vector3(TRAILERS_LOCAL.x, chunk._sample_local_terrain_y(TRAILERS_LOCAL.x, TRAILERS_LOCAL.z), TRAILERS_LOCAL.z)
	if not chunk._is_excluded(tp_origin, exclusions) and chunk._is_clear_of_roads(tp_origin, 12.0) and chunk._is_clear_of_airfield(tp_origin, 16.0) and chunk._is_on_dry_land(tp_origin, 0.85):
		_add_box(root, Vector3(26.0, 0.62, 22.0), tp_origin + Vector3(0.0, -0.29, 0.0), gravel, Vector3(0.0, 0.15, 0.0), false)
		var specs: Array = [
			[Vector3(-5.5, 0.0, -4.5), 0.15, Color(0.96, 0.94, 0.88), true],
			[Vector3(5.5, 0.0, 3.8), -0.25, Color(0.84, 0.92, 0.88), false],
		]
		for sp: Array in specs:
			var lp: Vector3 = tp_origin + (sp[0] as Vector3)
			lp.y = chunk._sample_local_terrain_y(lp.x, lp.z)
			if chunk._is_clear_of_roads(lp, 7.5) and chunk._is_clear_of_airfield(lp, 12.0) and chunk._is_building_site_valid(lp, 11.4, 3.8, 0.85):
				_build_trailer(root, lp, float(sp[1]), sp[2] as Color, bool(sp[3]))
		var tp_sign := tp_origin + Vector3(-10.0, 0.0, 7.0)
		tp_sign.y = chunk._sample_local_terrain_y(tp_sign.x, tp_sign.z)
		if chunk._is_clear_of_roads(tp_sign, 4.0):
			_add_sign_post(root, "shady_pines", tp_sign, 0.35, 2.2, 1.35, 2.1, true)
		_add_mailbox(root, tp_origin + Vector3(-7.0, 0.0, 8.2), 0.25)
		_add_mailbox(root, tp_origin + Vector3(-6.2, 0.0, 8.4), 0.25)

	# 3. Last Chance General rural store (extracted from building_rural_set.glb + custom sign & dressing)
	var st_pos := Vector3(STORE_LOCAL.x, chunk._sample_local_terrain_y(STORE_LOCAL.x, STORE_LOCAL.z), STORE_LOCAL.z)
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
	var q_pos := Vector3(QUONSET_LOCAL.x, chunk._sample_local_terrain_y(QUONSET_LOCAL.x, QUONSET_LOCAL.z), QUONSET_LOCAL.z)
	if not chunk._is_excluded(q_pos, exclusions) and chunk._is_clear_of_roads(q_pos, 10.5) and chunk._is_clear_of_airfield(q_pos, 14.0) and chunk._is_on_dry_land(q_pos, 0.85):
		var q_yaw := 0.28
		var q_basis := Basis(Vector3.UP, q_yaw)
		_add_box(root, Vector3(16.5, 0.62, 13.5), q_pos + Vector3(0.0, -0.29, 0.0), pad_mat, Vector3(0.0, q_yaw, 0.0), false)
		_spawn_glb(root, "res://assets/buildings/step3/rural_quonset_hut.glb", q_pos, q_yaw, Vector3(13.5, 5.2, 9.5))
		_add_quad_panel(root, 2.8, 2.8, q_pos + q_basis * Vector3(3.2, 0.05, 4.6), Vector3(-PI * 0.5, q_yaw, 0.0), Build.rural_decal_mat("oil_stain"))
		_add_sign_post(root, "caution_high_voltage", q_pos + q_basis * Vector3(-6.4, 0.0, 5.2), q_yaw, 1.25, 0.85, 1.80, false)
