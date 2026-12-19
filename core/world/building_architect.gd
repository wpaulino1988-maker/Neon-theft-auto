@tool
class_name BuildingArchitect
extends Node3D
## Batched procedural building builder using cell-centered 64m x 64m MultiMesh chunks
## (visibility_range_end = 480m) + exact-height Jolt StaticBody3D colliders on Layer 2
## so helicopters, planes, and Exo-Suit players can land cleanly on every rooftop.

const CHUNK_SIZE := 64.0
const VISIBILITY_END := 1450.0

var _buckets: Dictionary = {}   # key -> {mesh, mat, transforms: Array[Transform3D], colors: Array[Color]}
var _prop_buckets: Dictionary = {} # key -> {cx, cz, mesh, mat, cast_shadow, transforms: Array[Transform3D]}
var _colliders: Array[Dictionary] = [] # {center: Vector3, size: Vector3, rot_y: float}
var _occluder_boxes: Array[Dictionary] = [] # {center: Vector3, size: Vector3, rot_y: float}

static var _unit_box: BoxMesh = null
static var _mat_cache: Dictionary = {}

static func get_world_cull_dist() -> float:
	if Engine.is_editor_hint():
		return VISIBILITY_END
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var sm := (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and sm.has_method("get_effective_quality"):
			match str(sm.call("get_effective_quality")):
				"low":
					return 680.0
				"high":
					return VISIBILITY_END
				_:
					return 1050.0
	return 1050.0

static func _get_unit_box() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return _unit_box

static func _apply_arch_pbr(sm: StandardMaterial3D, alb_path: String, nrm_path: String, rgh_path: String, scale_m: float, nrm_scale := 0.55) -> void:
	var alb := Build._load_tex(alb_path)
	if alb != null:
		sm.albedo_texture = alb
	var nrm := Build._load_tex(nrm_path)
	if nrm != null:
		sm.normal_enabled = true
		sm.normal_texture = nrm
		sm.normal_scale = nrm_scale
	var rgh := Build._load_tex(rgh_path)
	if rgh != null:
		sm.roughness_texture = rgh
		sm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	sm.uv1_triplanar = true
	sm.uv1_world_triplanar = true
	sm.uv1_scale = Vector3.ONE * scale_m
	sm.uv1_triplanar_sharpness = 4.0
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

static func _get_style_mat(style: String) -> Material:
	if _mat_cache.has(style):
		return _mat_cache[style] as Material
	var m: Material
	match style:
		"glass":
			m = Build.arch_glass(Color(0.14, 0.21, 0.30), Color(1.0, 0.78, 0.44), 2.1)
		"concrete":
			var sm := Build.matte(Color(0.95, 0.95, 0.96), 0.84).duplicate() as StandardMaterial3D
			_apply_arch_pbr(sm, "res://assets/textures/architecture/Concrete034_1K-JPG_Color.jpg",
				"res://assets/textures/architecture/Concrete034_1K-JPG_NormalGL.jpg",
				"res://assets/textures/architecture/Concrete034_1K-JPG_Roughness.jpg", 0.36, 0.72)
			m = sm
		"brick":
			var sm := Build.matte(Color(0.98, 0.94, 0.92), 0.88).duplicate() as StandardMaterial3D
			_apply_arch_pbr(sm, "res://assets/textures/architecture/Bricks051_1K-JPG_Color.jpg",
				"res://assets/textures/architecture/Bricks051_1K-JPG_NormalGL.jpg",
				"res://assets/textures/architecture/Bricks051_1K-JPG_Roughness.jpg", 0.52, 0.92)
			m = sm
		"stucco":
			var sm := Build.matte(Color(0.98, 0.95, 0.90), 0.84).duplicate() as StandardMaterial3D
			var has_stucco := Build._load_tex("res://assets/textures/architecture/stucco_plaster/albedo.png") != null
			if has_stucco:
				_apply_arch_pbr(sm, "res://assets/textures/architecture/stucco_plaster/albedo.png",
					"res://assets/textures/architecture/stucco_plaster/normal.png",
					"res://assets/textures/architecture/stucco_plaster/roughness.png", 0.36, 0.75)
			else:
				_apply_arch_pbr(sm, "res://assets/textures/architecture/Concrete034_1K-JPG_Color.jpg",
					"res://assets/textures/architecture/Concrete034_1K-JPG_NormalGL.jpg",
					"res://assets/textures/architecture/Concrete034_1K-JPG_Roughness.jpg", 0.36, 0.65)
			m = sm
		"industrial":
			var sm := Build.metal(Color(0.84, 0.86, 0.90), 0.50, 0.48).duplicate() as StandardMaterial3D
			_apply_arch_pbr(sm, "res://assets/textures/architecture/metal_corrugated/albedo.png",
				"res://assets/textures/architecture/metal_corrugated/normal.png",
				"res://assets/textures/architecture/metal_corrugated/roughness.png", 0.38, 0.90)
			m = sm
		"roof":
			var sm := Build.matte(Color(0.88, 0.89, 0.92), 0.90).duplicate() as StandardMaterial3D
			_apply_arch_pbr(sm, "res://assets/textures/architecture/RoofingTiles010_1K-JPG_Color.jpg",
				"res://assets/textures/architecture/RoofingTiles010_1K-JPG_NormalGL.jpg",
				"res://assets/textures/architecture/RoofingTiles010_1K-JPG_Roughness.jpg", 0.42, 0.85)
			m = sm
		"neon_trim":
			var sh := Shader.new()
			sh.code = """shader_type spatial;
render_mode unshaded, cull_back;
global uniform float world_night;
void fragment() {
	float k = mix(0.95, 2.85, clamp(world_night, 0.0, 1.0));
	ALBEDO = COLOR.rgb * k;
}
"""
			var sm_neon := ShaderMaterial.new()
			sm_neon.shader = sh
			m = sm_neon
		_:
			m = Build.matte(Color(0.62, 0.64, 0.68), 0.85)
	if m is StandardMaterial3D:
		var sm := (m as StandardMaterial3D)
		if style == "neon_trim" or not ["concrete", "brick", "stucco", "industrial", "roof"].has(style):
			sm = sm.duplicate() as StandardMaterial3D
		sm.vertex_color_use_as_albedo = true
		m = sm
	_mat_cache[style] = m
	return m

func clear() -> void:
	_buckets.clear()
	_prop_buckets.clear()
	_colliders.clear()
	_occluder_boxes.clear()
	for ch in get_children():
		ch.queue_free()

func add_building(pos: Vector3, width: float, depth: float, height: float,
		style: String, tint: Color, rot_y := 0.0, add_neon := false) -> void:
	var cx := int(floor(pos.x / CHUNK_SIZE))
	var cz := int(floor(pos.z / CHUNK_SIZE))

	# Main tower / volume
	var base_center := pos + Vector3(0.0, height * 0.5, 0.0)
	var base_tf := Transform3D(Basis(Vector3.UP, rot_y), base_center)
	base_tf = base_tf.scaled_local(Vector3(width, height, depth))
	_push_box(cx, cz, style, base_tf, tint)
	_occluder_boxes.append({
		"center": base_center,
		"size": Vector3(width, height, depth),
		"rot_y": rot_y,
	})

	# Architectural facade articulation: pilasters, rhythmic floor spandrel ledges, balconies & storefront cornice
	var base_basis_art := Basis(Vector3.UP, rot_y)
	if style in ["concrete", "brick", "stucco"] and height >= 8.0 and width >= 6.0 and depth >= 6.0:
		var win_bot := 4.2 if height >= 11.0 else 1.2
		var win_h := height - win_bot - 0.9
		if win_h >= 2.6:
			var win_y := pos.y + win_bot + win_h * 0.5
			var win_tint := tint.lerp(Color(0.76, 0.84, 0.92), 0.55)
			var pier := clampf(minf(width, depth) * 0.14, 1.1, 2.2)
			# North/South window bays framed by corner piers
			var ns_tf := Transform3D(base_basis_art, Vector3(pos.x, win_y, pos.z)).scaled_local(Vector3(width - pier * 2.0, win_h, depth + 0.12))
			_push_box(cx, cz, "glass", ns_tf, win_tint)
			# East/West window bays framed by corner piers
			var ew_tf := Transform3D(base_basis_art, Vector3(pos.x, win_y, pos.z)).scaled_local(Vector3(width + 0.12, win_h, depth - pier * 2.0))
			_push_box(cx, cz, "glass", ew_tf, win_tint)
		if height >= 11.0:
			# Ground-floor storefront glass + architectural cornice ledge
			var lobby_tf := Transform3D(base_basis_art, pos + Vector3(0.0, 1.9, 0.0)).scaled_local(Vector3(width - 1.6, 3.5, depth + 0.14))
			_push_box(cx, cz, "glass", lobby_tf, Color(0.72, 0.84, 0.92))
			var lobby_ew := Transform3D(base_basis_art, pos + Vector3(0.0, 1.9, 0.0)).scaled_local(Vector3(width + 0.14, 3.5, depth - 1.6))
			_push_box(cx, cz, "glass", lobby_ew, Color(0.72, 0.84, 0.92))
			var ledge_tf := Transform3D(base_basis_art, pos + Vector3(0.0, 4.0, 0.0)).scaled_local(Vector3(width + 0.55, 0.42, depth + 0.55))
			_push_box(cx, cz, "roof", ledge_tf, Color(0.72, 0.74, 0.78))
		# Rhythmic coastal/Art-Deco floor cornice ledges & projecting balcony slabs (zero flat Roblox boxes!)
		if style == "stucco" and height >= 8.0 and height <= 28.0:
			var floor_step := 3.6
			var fy := pos.y + floor_step * 2.0
			var f_idx := 0
			while fy < pos.y + height - 1.8 and f_idx < 5:
				var bal_tf := Transform3D(base_basis_art, Vector3(pos.x, fy, pos.z)).scaled_local(Vector3(width + 0.95, 0.28, depth + 0.95))
				_push_box(cx, cz, "concrete", bal_tf, Color(0.92, 0.90, 0.86))
				var rail_tf := Transform3D(base_basis_art, Vector3(pos.x, fy + 0.48, pos.z)).scaled_local(Vector3(width + 0.98, 0.58, depth + 0.98))
				_push_box(cx, cz, "glass", rail_tf, Color(0.62, 0.84, 0.92))
				fy += floor_step
				f_idx += 1
		elif height >= 18.0:
			# Mid-rise & high-rise horizontal stringcourses every 10.5m
			var sy := pos.y + 12.0
			var s_idx := 0
			while sy < pos.y + height - 5.0 and s_idx < 5:
				var band_tf := Transform3D(base_basis_art, Vector3(pos.x, sy, pos.z)).scaled_local(Vector3(width + 0.52, 0.42, depth + 0.52))
				_push_box(cx, cz, "concrete", band_tf, tint.lightened(0.08))
				sy += 10.5
				s_idx += 1
	elif style == "glass" and height >= 16.0:
		# Street-level podium cornice band for glass skyscrapers
		var podium_tf := Transform3D(base_basis_art, pos + Vector3(0.0, 4.2, 0.0)).scaled_local(Vector3(width + 0.5, 0.48, depth + 0.5))
		_push_box(cx, cz, "concrete", podium_tf, Color(0.55, 0.58, 0.62))

	# Vertical structural pilasters/fins on tall towers for crisp raking AgX shadow depth
	if height >= 20.0 and width >= 10.0 and depth >= 10.0 and style in ["glass", "concrete", "brick"]:
		var fin_h := height - 4.2
		var fin_y := pos.y + 4.2 + fin_h * 0.5
		var fin_col := Color(0.32, 0.36, 0.42) if style == "glass" else tint.darkened(0.14)
		for cs_x: float in [-1.0, 1.0]:
			for cs_z: float in [-1.0, 1.0]:
				var c_off := base_basis_art * Vector3(cs_x * (width * 0.5 + 0.10), 0.0, cs_z * (depth * 0.5 + 0.10))
				_push_box(cx, cz, "concrete", Transform3D(base_basis_art, Vector3(pos.x, fin_y, pos.z) + c_off).scaled_local(Vector3(0.85, fin_h, 0.85)), fin_col)
		# Center vertical mullion fin on wide facades
		if width >= 14.0:
			for sz: float in [-1.0, 1.0]:
				var m_off := base_basis_art * Vector3(0.0, 0.0, sz * (depth * 0.5 + 0.16))
				_push_box(cx, cz, "concrete", Transform3D(base_basis_art, Vector3(pos.x, fin_y, pos.z) + m_off).scaled_local(Vector3(0.75, fin_h, 0.55)), fin_col)
		if depth >= 14.0:
			for sx: float in [-1.0, 1.0]:
				var m_off := base_basis_art * Vector3(sx * (width * 0.5 + 0.16), 0.0, 0.0)
				_push_box(cx, cz, "concrete", Transform3D(base_basis_art, Vector3(pos.x, fin_y, pos.z) + m_off).scaled_local(Vector3(0.55, fin_h, 0.75)), fin_col)

	# Deterministic cyberpunk accent color palette per building
	var b_hash := int(absf(pos.x * 7.3 + pos.z * 13.7 + height * 3.1)) % 4
	var neon_palette: Array[Color] = [
		Color(0.08, 0.92, 1.0),   # electric cyan
		Color(1.0, 0.14, 0.68),   # hot magenta
		Color(1.0, 0.64, 0.12),   # warm amber
		Color(0.24, 0.52, 1.0),   # electric blue
	]
	var accent_col: Color = neon_palette[b_hash]
	var base_basis := Basis(Vector3.UP, rot_y)

	# Ground-floor storefront canopy & illuminated fascia band on neon-district urban buildings
	if height >= 10.0 and width >= 6.0 and depth >= 6.0 and style in ["glass", "concrete", "brick", "stucco"]:
		var canopy_y := pos.y + 4.1
		var canopy_tf := Transform3D(base_basis, Vector3(pos.x, canopy_y, pos.z)).scaled_local(Vector3(width + 0.9, 0.34, depth + 0.9))
		_push_box(cx, cz, "roof", canopy_tf, Color(0.26, 0.28, 0.32))
		if add_neon:
			var fascia_tf := Transform3D(base_basis, Vector3(pos.x, canopy_y - 0.12, pos.z)).scaled_local(Vector3(width + 1.02, 0.12, depth + 1.02))
			_push_box(cx, cz, "neon_trim", fascia_tf, accent_col)

	# Roof parapet cap (exact rooftop surface for landing)
	var cap_h := 0.5
	var cap_tf := Transform3D(base_basis, pos + Vector3(0.0, height + cap_h * 0.5, 0.0))
	cap_tf = cap_tf.scaled_local(Vector3(width + 0.42, cap_h, depth + 0.42))
	_push_box(cx, cz, "roof", cap_tf, Color(0.32, 0.34, 0.38))

	# Raised parapet rim strips around roofline
	var total_h := height + cap_h
	if width >= 8.0 and depth >= 8.0 and height >= 10.0:
		var rim_h := 0.65
		var rim_t := 0.38
		var rim_y := pos.y + total_h + rim_h * 0.5
		for sz: float in [-1.0, 1.0]:
			var r_ns := Transform3D(base_basis, Vector3(pos.x, rim_y, pos.z) + base_basis * Vector3(0.0, 0.0, sz * (depth * 0.5))).scaled_local(Vector3(width + 0.4, rim_h, rim_t))
			_push_box(cx, cz, "roof", r_ns, Color(0.28, 0.30, 0.35))
			var r_ew := Transform3D(base_basis, Vector3(pos.x, rim_y, pos.z) + base_basis * Vector3(sz * (width * 0.5), 0.0, 0.0)).scaled_local(Vector3(rim_t, rim_h, depth + 0.4))
			_push_box(cx, cz, "roof", r_ew, Color(0.28, 0.30, 0.35))

	# Stepped skyscraper setbacks, penthouses, HVAC units, and antenna spires
	var top_w := width
	var top_d := depth
	var top_y := pos.y + total_h
	if height >= 26.0:
		var crown_h := minf(height * 0.22, 12.0)
		var crown_center := pos + Vector3(0.0, total_h + crown_h * 0.5, 0.0)
		var crown_size := Vector3(width * 0.68, crown_h, depth * 0.68)
		var crown_tf := Transform3D(base_basis, crown_center).scaled_local(crown_size)
		_push_box(cx, cz, style, crown_tf, tint.lightened(0.06))
		_colliders.append({
			"center": crown_center,
			"size": crown_size,
			"rot_y": rot_y,
		})
		_occluder_boxes.append({
			"center": crown_center,
			"size": crown_size,
			"rot_y": rot_y,
		})
		top_w = crown_size.x
		top_d = crown_size.z
		top_y = pos.y + total_h + crown_h
		var crown_cap := Transform3D(base_basis, Vector3(pos.x, top_y + 0.22, pos.z)).scaled_local(Vector3(top_w + 0.32, 0.44, top_d + 0.32))
		_push_box(cx, cz, "roof", crown_cap, Color(0.28, 0.30, 0.34))
		top_y += 0.44

		# Second stepped setback tier on mega-towers
		if height >= 42.0:
			var tier_h := minf(height * 0.14, 8.5)
			var tier_sz := Vector3(top_w * 0.62, tier_h, top_d * 0.62)
			var tier_center := Vector3(pos.x, top_y + tier_h * 0.5, pos.z)
			_push_box(cx, cz, style, Transform3D(base_basis, tier_center).scaled_local(tier_sz), tint.darkened(0.08))
			_colliders.append({"center": tier_center, "size": tier_sz, "rot_y": rot_y})
			_occluder_boxes.append({"center": tier_center, "size": tier_sz, "rot_y": rot_y})
			top_w = tier_sz.x
			top_d = tier_sz.z
			top_y += tier_h

		# Mechanical penthouse on crown roof
		var ph_w := clampf(top_w * 0.38, 2.2, 4.6)
		var ph_d := clampf(top_d * 0.36, 2.0, 4.2)
		var ph_h := 2.2
		var ph_pos := Vector3(pos.x, top_y + ph_h * 0.5, pos.z) + base_basis * Vector3(top_w * 0.16, 0.0, -top_d * 0.16)
		_push_box(cx, cz, "industrial", Transform3D(base_basis, ph_pos).scaled_local(Vector3(ph_w, ph_h, ph_d)), Color(0.38, 0.42, 0.48))

		# Antenna spire + aviation beacon tip on tall towers
		if height >= 36.0 or b_hash == 0:
			var spire_h := clampf(height * 0.22, 6.0, 18.0)
			var spire_pos := Vector3(pos.x, top_y + spire_h * 0.5, pos.z) + base_basis * Vector3(-top_w * 0.12, 0.0, top_d * 0.12)
			_push_box(cx, cz, "industrial", Transform3D(base_basis, spire_pos).scaled_local(Vector3(0.32, spire_h, 0.32)), Color(0.55, 0.60, 0.68))
			var tip_pos := spire_pos + Vector3(0.0, spire_h * 0.5 + 0.24, 0.0)
			_push_box(cx, cz, "neon_trim", Transform3D(base_basis, tip_pos).scaled_local(Vector3(0.48, 0.48, 0.48)), Color(1.0, 0.12, 0.22))
	elif height >= 12.0:
		var hvac_tf := Transform3D(base_basis, pos + base_basis * Vector3(width * 0.16, total_h + 0.85, -depth * 0.14)).scaled_local(Vector3(minf(width * 0.28, 3.6), 1.7, minf(depth * 0.26, 3.2)))
		_push_box(cx, cz, "industrial", hvac_tf, Color(0.44, 0.48, 0.54))

	# Blender-sculpted rooftop details (HVAC units, classic cedar water towers, backlit billboards)
	if not Engine.is_editor_hint() and width >= 10.0 and depth >= 10.0 and height >= 12.0:
		if top_w >= 8.0 and top_d >= 8.0:
			var hvac_tf := Transform3D(base_basis, Vector3(pos.x, top_y, pos.z) + base_basis * Vector3(top_w * 0.20, 0.0, -top_d * 0.20))
			_push_prop(cx, cz, "rooftop_hvac_unit", hvac_tf, -1)
		if b_hash == 1 and style in ["brick", "concrete", "stucco"] and height < 38.0 and top_w >= 9.0 and top_d >= 9.0:
			var wt_tf := Transform3D(base_basis, Vector3(pos.x, top_y, pos.z) + base_basis * Vector3(-top_w * 0.20, 0.0, top_d * 0.18))
			_push_prop(cx, cz, "rooftop_water_tower", wt_tf, -1)
		if (add_neon or (height >= 16.0 and b_hash == 2)) and width >= 12.0:
			var bb_tf := Transform3D(base_basis * Basis(Vector3.UP, float(b_hash) * PI * 0.5), Vector3(pos.x, pos.y + total_h, pos.z) + base_basis * Vector3(0.0, 0.0, depth * 0.44))
			if height >= 26.0 and top_w >= 11.0:
				bb_tf = Transform3D(base_basis * Basis(Vector3.UP, float(b_hash) * PI * 0.5), Vector3(pos.x, top_y, pos.z) + base_basis * Vector3(0.0, 0.0, top_d * 0.36))
			_push_prop(cx, cz, "rooftop_billboard", bb_tf, b_hash)

	# Batched neon crown frames & vertical corner strips strictly on add_neon buildings (warm accents elsewhere)
	if add_neon:
		var strip_w := 0.26
		var crown_y := top_y - 0.18 if height >= 26.0 else pos.y + height - 0.22
		var nw := top_w + 0.38 if height >= 26.0 else width + 0.48
		var nd := top_d + 0.38 if height >= 26.0 else depth + 0.48
		for sz: float in [-1.0, 1.0]:
			var frame_ns := Transform3D(base_basis, Vector3(pos.x, crown_y, pos.z) + base_basis * Vector3(0.0, 0.0, sz * (nd * 0.5))).scaled_local(Vector3(nw, 0.28, strip_w))
			_push_box(cx, cz, "neon_trim", frame_ns, accent_col)
			var frame_ew := Transform3D(base_basis, Vector3(pos.x, crown_y, pos.z) + base_basis * Vector3(sz * (nw * 0.5), 0.0, 0.0)).scaled_local(Vector3(strip_w, 0.28, nd))
			_push_box(cx, cz, "neon_trim", frame_ew, accent_col)
		if height >= 24.0:
			var v_bot := pos.y + 4.4
			var v_h := maxf(2.0, height - 4.6)
			var v_y := v_bot + v_h * 0.5
			var hx := width * 0.5 + 0.14
			var hz := depth * 0.5 + 0.14
			for cs: Vector2 in [Vector2(1.0, 1.0), Vector2(-1.0, -1.0)]:
				var c_pos := Vector3(pos.x, v_y, pos.z) + base_basis * Vector3(cs.x * hx, 0.0, cs.y * hz)
				_push_box(cx, cz, "neon_trim", Transform3D(base_basis, c_pos).scaled_local(Vector3(0.22, v_h, 0.22)), accent_col)

	# Exact-height Jolt static collider matching the visual footprint + roof cap
	_colliders.append({
		"center": pos + Vector3(0.0, total_h * 0.5, 0.0),
		"size": Vector3(width, total_h, depth),
		"rot_y": rot_y,
	})

func _push_prop(cx: int, cz: int, asset_name: String, world_tf: Transform3D, billboard_quad: int) -> void:
	var submeshes := WorldPropAssets.get_submeshes(asset_name)
	for sm: Dictionary in submeshes:
		var mesh: Mesh = sm["mesh"] as Mesh
		var mat: Material = sm["material"] as Material
		if billboard_quad >= 0 and asset_name == "rooftop_billboard" and mat is ShaderMaterial:
			mat = WorldPropAssets.get_billboard_mat(billboard_quad)
		var mat_id := mat.get_instance_id() if mat != null else 0
		var key := "%d_%d_%s_%d_%d" % [cx, cz, asset_name, mesh.get_instance_id(), mat_id]
		if not _prop_buckets.has(key):
			_prop_buckets[key] = {
				"cx": cx,
				"cz": cz,
				"mesh": mesh,
				"mat": mat,
				"cast_shadow": bool(sm["cast_shadow"]),
				"transforms": [] as Array[Transform3D],
			}
		(_prop_buckets[key]["transforms"] as Array[Transform3D]).append(world_tf * (sm["local_tf"] as Transform3D))

func _push_box(cx: int, cz: int, style: String, world_tf: Transform3D, color: Color) -> void:
	var key := "%d_%d_%s" % [cx, cz, style]
	if not _buckets.has(key):
		_buckets[key] = {
			"cx": cx,
			"cz": cz,
			"style": style,
			"transforms": [] as Array[Transform3D],
			"colors": [] as Array[Color],
		}
	var b: Dictionary = _buckets[key]
	(b["transforms"] as Array[Transform3D]).append(world_tf)
	(b["colors"] as Array[Color]).append(color)

func commit() -> void:
	# 1) Create cell-centered MultiMeshInstance3D chunks for proper frustum culling
	var mesh_root := Node3D.new()
	mesh_root.name = "BuildingChunks"
	add_child(mesh_root)

	for key: String in _buckets.keys():
		var b: Dictionary = _buckets[key]
		var tfs: Array = b["transforms"]
		var cols: Array = b["colors"]
		if tfs.is_empty():
			continue
		var cell_origin := Vector3((float(b["cx"]) + 0.5) * CHUNK_SIZE, 0.0, (float(b["cz"]) + 0.5) * CHUNK_SIZE)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _get_unit_box()
		mm.instance_count = tfs.size()
		for i in tfs.size():
			var tf: Transform3D = tfs[i]
			tf.origin -= cell_origin
			mm.set_instance_transform(i, tf)
			mm.set_instance_color(i, cols[i])

		var cull_dist := get_world_cull_dist()
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + key
		mmi.multimesh = mm
		mmi.position = cell_origin
		mmi.material_override = _get_style_mat(str(b["style"]))
		mmi.visibility_range_end = cull_dist
		mmi.visibility_range_end_margin = 40.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mesh_root.add_child(mmi)

	for pkey: String in _prop_buckets.keys():
		var pb: Dictionary = _prop_buckets[pkey]
		var ptfs: Array = pb["transforms"]
		if ptfs.is_empty():
			continue
		var p_origin := Vector3((float(pb["cx"]) + 0.5) * CHUNK_SIZE, 0.0, (float(pb["cz"]) + 0.5) * CHUNK_SIZE)
		var pmm := MultiMesh.new()
		pmm.transform_format = MultiMesh.TRANSFORM_3D
		pmm.mesh = pb["mesh"] as Mesh
		pmm.instance_count = ptfs.size()
		for i in ptfs.size():
			var ptf: Transform3D = ptfs[i]
			ptf.origin -= p_origin
			pmm.set_instance_transform(i, ptf)
		var pmmi := MultiMeshInstance3D.new()
		pmmi.name = "RoofMM_" + pkey
		pmmi.multimesh = pmm
		pmmi.position = p_origin
		pmmi.material_override = pb["mat"] as Material
		pmmi.visibility_range_end = minf(get_world_cull_dist(), 720.0)
		pmmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(pb["cast_shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_root.add_child(pmmi)

	# 2) Combine all building shapes into one Jolt StaticBody3D on Layer 2
	if not _colliders.is_empty():
		var body := StaticBody3D.new()
		body.name = "BuildingColliders"
		body.collision_layer = PhysicsLayers.STATIC
		body.collision_mask = 0
		add_child(body)
		for c in _colliders:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = c["size"]
			cs.shape = box
			cs.transform = Transform3D(Basis(Vector3.UP, float(c["rot_y"])), c["center"])
			body.add_child(cs)

	# 3) Build ONE ArrayOccluder3D for the district skyline
	if not _occluder_boxes.is_empty():
		var verts := PackedVector3Array()
		var indices := PackedInt32Array()
		for ob in _occluder_boxes:
			var sz: Vector3 = ob["size"]
			var inset_sz := Vector3(sz.x - 0.4, sz.y - 0.2, sz.z - 0.4)
			if inset_sz.x < 1.0 or inset_sz.y < 1.0 or inset_sz.z < 1.0:
				continue
			var c: Vector3 = ob["center"] - Vector3(0.0, 0.1, 0.0)
			var ob_basis := Basis(Vector3.UP, float(ob["rot_y"]))
			var hx := inset_sz.x * 0.5
			var hy := inset_sz.y * 0.5
			var hz := inset_sz.z * 0.5
			var base_idx := verts.size()
			verts.append(c + ob_basis * Vector3(-hx, -hy, -hz))
			verts.append(c + ob_basis * Vector3(hx, -hy, -hz))
			verts.append(c + ob_basis * Vector3(hx, -hy, hz))
			verts.append(c + ob_basis * Vector3(-hx, -hy, hz))
			verts.append(c + ob_basis * Vector3(-hx, hy, -hz))
			verts.append(c + ob_basis * Vector3(hx, hy, -hz))
			verts.append(c + ob_basis * Vector3(hx, hy, hz))
			verts.append(c + ob_basis * Vector3(-hx, hy, hz))
			var box_tris := PackedInt32Array([
				3, 2, 6, 3, 6, 7,
				1, 0, 4, 1, 4, 5,
				2, 1, 5, 2, 5, 6,
				0, 3, 7, 0, 7, 4,
				7, 6, 5, 7, 5, 4,
				0, 1, 2, 0, 2, 3,
			])
			for idx in box_tris:
				indices.append(base_idx + idx)
		if verts.size() > 0:
			var occ := ArrayOccluder3D.new()
			occ.set_arrays(verts, indices)
			var occ_inst := OccluderInstance3D.new()
			occ_inst.name = "DistrictOccluder"
			occ_inst.occluder = occ
			add_child(occ_inst)
