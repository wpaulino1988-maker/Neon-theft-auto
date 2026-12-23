@tool
class_name BuildingArchitect
extends Node3D
## Batched procedural building builder using cell-centered 64m x 64m MultiMesh chunks
## (visibility_range_end = 480m) + exact-height Jolt StaticBody3D colliders on Layer 2
## so helicopters, planes, and Exo-Suit players can land cleanly on every rooftop.

const CHUNK_SIZE := 128.0
const LOW_QUALITY_CHUNK_SIZE := 384.0
const VISIBILITY_END := 1450.0

var _buckets: Dictionary = {}   # key -> {cx, cz, style, transforms: Array[Transform3D], colors: Array[Color]}
var _prop_buckets: Dictionary = {} # key -> {cx, cz, asset_name, mesh, mat, cast_shadow, transforms: Array[Transform3D]}
var _colliders: Array[Dictionary] = [] # {center: Vector3, size: Vector3, rot_y: float}
var _occluder_boxes: Array[Dictionary] = [] # {center: Vector3, size: Vector3, rot_y: float}
var _chunk_size: float = 0.0

static var _unit_box: BoxMesh = null
static var _mat_cache: Dictionary = {}

static func _get_quality_name() -> String:
	if Engine.is_editor_hint():
		return "high"
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var sm := (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and sm.has_method("get_effective_quality"):
			return str(sm.call("get_effective_quality"))
	return "medium"

static func _is_low_quality() -> bool:
	return _get_quality_name() == "low"

static func get_world_cull_dist() -> float:
	match _get_quality_name():
		"low":
			return 620.0
		"high", "ultra_high":
			return VISIBILITY_END
		_:
			return 980.0

static func _get_bucket_cull_dist(bucket_style: String, base_cull: float) -> float:
	var q := _get_quality_name()
	if bucket_style == "neon_trim":
		match q:
			"low":
				return minf(base_cull, 420.0)
			"high", "ultra_high":
				return minf(base_cull, 980.0)
			_:
				return minf(base_cull, 650.0)
	if bucket_style.ends_with(":win"):
		# Match primary massing cull range so distant skyline towers never render windowless
		return base_cull
	if bucket_style.ends_with(":trim"):
		match q:
			"low":
				return minf(base_cull, 280.0)
			"high", "ultra_high":
				return minf(base_cull, 620.0)
			_:
				return minf(base_cull, 420.0)
	return base_cull

static func _base_style(bucket_style: String) -> String:
	var sep := bucket_style.find(":")
	if sep != -1:
		return bucket_style.substr(0, sep)
	return bucket_style

static func _get_unit_box() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return _unit_box

static func _apply_arch_pbr(sm: StandardMaterial3D, alb_path: String, nrm_path: String, rgh_path: String, scale_m: float, nrm_scale := 0.55, low_q := false) -> void:
	var alb := Build._load_tex(alb_path)
	if alb != null:
		sm.albedo_texture = alb
	var nrm := Build._load_tex(nrm_path)
	if nrm != null:
		sm.normal_enabled = true
		sm.normal_texture = nrm
		sm.normal_scale = nrm_scale * (0.85 if low_q else 1.0)
	# On iGPU / low quality, skip extra triplanar roughness fetches (9 -> 6 fetches/px)
	# and drop anisotropic filtering to save substantial memory bandwidth.
	if not low_q:
		var rgh := Build._load_tex(rgh_path)
		if rgh != null:
			sm.roughness_texture = rgh
			sm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	sm.uv1_triplanar = true
	sm.uv1_world_triplanar = true
	sm.uv1_scale = Vector3.ONE * scale_m
	sm.uv1_triplanar_sharpness = 4.0
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if low_q else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

static func _get_style_mat(bucket_style: String) -> Material:
	var style := _base_style(bucket_style)
	var low_q := _is_low_quality()
	var cache_key := style if style == "glass" or style == "neon_trim" else (style + ("_low" if low_q else "_hi"))
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key] as Material
	var m: Material
	match style:
		"glass":
			m = Build.arch_glass(Color(0.30, 0.38, 0.46), Color(1.0, 0.80, 0.48), 1.45)
		"concrete":
			var sm := Build.matte(Color(0.98, 0.96, 0.92), 0.86).duplicate() as StandardMaterial3D
			_apply_arch_pbr(sm, "res://assets/textures/architecture/Concrete034_1K-JPG_Color.jpg",
				"res://assets/textures/architecture/Concrete034_1K-JPG_NormalGL.jpg",
				"res://assets/textures/architecture/Concrete034_1K-JPG_Roughness.jpg", 0.36, 0.72, low_q)
			m = sm
		"brick":
			var sm := Build.matte(Color(0.99, 0.93, 0.89), 0.88).duplicate() as StandardMaterial3D
			_apply_arch_pbr(sm, "res://assets/textures/architecture/Bricks051_1K-JPG_Color.jpg",
				"res://assets/textures/architecture/Bricks051_1K-JPG_NormalGL.jpg",
				"res://assets/textures/architecture/Bricks051_1K-JPG_Roughness.jpg", 0.52, 0.92, low_q)
			m = sm
		"stucco":
			var sm := Build.matte(Color(0.99, 0.96, 0.91), 0.84).duplicate() as StandardMaterial3D
			var has_stucco := Build._load_tex("res://assets/textures/architecture/stucco_plaster/albedo.png") != null
			if has_stucco:
				_apply_arch_pbr(sm, "res://assets/textures/architecture/stucco_plaster/albedo.png",
					"res://assets/textures/architecture/stucco_plaster/normal.png",
					"res://assets/textures/architecture/stucco_plaster/roughness.png", 0.36, 0.75, low_q)
			else:
				_apply_arch_pbr(sm, "res://assets/textures/architecture/Concrete034_1K-JPG_Color.jpg",
					"res://assets/textures/architecture/Concrete034_1K-JPG_NormalGL.jpg",
					"res://assets/textures/architecture/Concrete034_1K-JPG_Roughness.jpg", 0.36, 0.65, low_q)
			m = sm
		"industrial":
			# Painted corrugated metal: keep the corrugated ridges (normal + roughness)
			# with a bright neutral grain albedo instead of dark-green metal_corrugated/albedo.png
			# (sRGB 46,79,36), so per-building vertex tint reads as clean industrial cladding
			# while keeping a bound albedo_texture for visual_audit.gd.
			var sm := Build.metal(Color(1.0, 1.0, 1.0), 0.14, 0.62).duplicate() as StandardMaterial3D
			var ind_alb := "res://assets/textures/architecture/stucco_plaster/albedo.png"
			if Build._load_tex(ind_alb) == null:
				ind_alb = "res://assets/textures/architecture/Concrete034_1K-JPG_Color.jpg"
			_apply_arch_pbr(sm, ind_alb,
				"res://assets/textures/architecture/metal_corrugated/normal.png",
				"res://assets/textures/architecture/metal_corrugated/roughness.png", 0.38, 0.90, low_q)
			m = sm
		"roof":
			var sm := Build.matte(Color(0.92, 0.91, 0.89), 0.90).duplicate() as StandardMaterial3D
			_apply_arch_pbr(sm, "res://assets/textures/architecture/RoofingTiles010_1K-JPG_Color.jpg",
				"res://assets/textures/architecture/RoofingTiles010_1K-JPG_NormalGL.jpg",
				"res://assets/textures/architecture/RoofingTiles010_1K-JPG_Roughness.jpg", 0.42, 0.80, low_q)
			m = sm
		"neon_trim":
			var sh := Shader.new()
			sh.code = """shader_type spatial;
render_mode unshaded, cull_back;
global uniform float world_night;
void fragment() {
	float k = mix(0.95, 2.25, clamp(world_night, 0.0, 1.0));
	ALBEDO = COLOR.rgb * k;
}
"""
			var sm_neon := ShaderMaterial.new()
			sm_neon.shader = sh
			m = sm_neon
		_:
			m = Build.matte(Color(0.76, 0.72, 0.66), 0.85)
	if m is StandardMaterial3D:
		var sm := (m as StandardMaterial3D)
		if not ["concrete", "brick", "stucco", "industrial", "roof"].has(style):
			sm = sm.duplicate() as StandardMaterial3D
		sm.vertex_color_use_as_albedo = true
		m = sm
	_mat_cache[cache_key] = m
	return m

static func _harmonize_facade_tint(style: String, tint: Color, h_idx: int) -> Color:
	match style:
		"glass":
			var glass_pal: Array[Color] = [
				Color(0.54, 0.78, 0.94), # smoked sky blue
				Color(0.86, 0.72, 0.54), # warm bronze-amber curtain wall
				Color(0.52, 0.76, 0.72), # deep emerald-slate glazing
				Color(0.74, 0.83, 0.92), # crisp silver-blue low-E
				Color(0.48, 0.55, 0.66), # charcoal architectural glass
			]
			return tint.lerp(glass_pal[h_idx % glass_pal.size()], 0.62)
		"concrete":
			var conc_pal: Array[Color] = [
				Color(0.86, 0.80, 0.71), # warm limestone / travertine
				Color(0.78, 0.74, 0.68), # sand-washed precast
				Color(0.58, 0.62, 0.67), # cool slate concrete
				Color(0.74, 0.68, 0.61), # warm modernist taupe
			]
			return tint.lerp(conc_pal[h_idx % conc_pal.size()], 0.65)
		"brick":
			var brick_pal: Array[Color] = [
				Color(0.78, 0.42, 0.30), # sunlit terracotta
				Color(0.66, 0.33, 0.26), # classic russet red brick
				Color(0.79, 0.56, 0.38), # warm ochre clinker
				Color(0.48, 0.40, 0.37), # charcoal loft brick
			]
			return tint.lerp(brick_pal[h_idx % brick_pal.size()], 0.55)
		"stucco":
			var stucco_pal: Array[Color] = [
				Color(0.95, 0.91, 0.83), # warm cream ivory
				Color(0.92, 0.78, 0.69), # muted coastal terracotta blush
				Color(0.89, 0.85, 0.75), # sunlit sandstone
				Color(0.78, 0.86, 0.81), # soft coastal sage
			]
			return tint.lerp(stucco_pal[h_idx % stucco_pal.size()], 0.35)
		"industrial":
			var ind_pal: Array[Color] = [
				Color(0.76, 0.79, 0.82), # painted zinc-slate steel
				Color(0.78, 0.72, 0.64), # weathered industrial tan
				Color(0.64, 0.72, 0.80), # warehouse steel blue-grey
				Color(0.86, 0.84, 0.78), # light painted warehouse cream
			]
			return tint.lerp(ind_pal[h_idx % ind_pal.size()], 0.68)
	return tint

static func _trim_palette_for(style: String, facade_tint: Color, h_idx: int) -> Dictionary:
	match style:
		"glass":
			var is_bronze := (h_idx % 5) == 1
			return {
				"coping": Color(0.54, 0.47, 0.40) if is_bronze else Color(0.44, 0.48, 0.54),
				"podium": Color(0.68, 0.61, 0.52) if is_bronze else Color(0.58, 0.61, 0.66),
				"fin": Color(0.40, 0.36, 0.33) if is_bronze else Color(0.34, 0.38, 0.44),
				"canopy": Color(0.28, 0.26, 0.25) if is_bronze else Color(0.25, 0.28, 0.33),
				"deck": Color(0.24, 0.26, 0.29),
				"win_tint": facade_tint,
			}
		"stucco", "brick":
			return {
				"coping": Color(0.89, 0.84, 0.75), # sunlit limestone coping
				"podium": Color(0.84, 0.79, 0.70),
				"fin": facade_tint.darkened(0.16),
				"canopy": Color(0.30, 0.29, 0.28),
				"deck": Color(0.30, 0.29, 0.28),
				"win_tint": facade_tint.lerp(Color(0.64, 0.78, 0.90), 0.60),
			}
		"industrial":
			return {
				"coping": Color(0.52, 0.54, 0.56),
				"podium": Color(0.58, 0.56, 0.53),
				"fin": facade_tint.darkened(0.18),
				"canopy": Color(0.30, 0.32, 0.34),
				"deck": Color(0.27, 0.28, 0.30),
				"win_tint": Color(0.60, 0.72, 0.80),
			}
		_:
			return {
				"coping": facade_tint.lerp(Color(0.88, 0.84, 0.76), 0.55),
				"podium": facade_tint.lightened(0.08),
				"fin": facade_tint.darkened(0.15),
				"canopy": Color(0.28, 0.30, 0.33),
				"deck": Color(0.28, 0.29, 0.31),
				"win_tint": facade_tint.lerp(Color(0.62, 0.76, 0.89), 0.60),
			}

func clear() -> void:
	_buckets.clear()
	_prop_buckets.clear()
	_colliders.clear()
	_occluder_boxes.clear()
	_chunk_size = 0.0
	for ch in get_children():
		ch.queue_free()

func _get_chunk_size() -> float:
	if _chunk_size <= 0.0:
		_chunk_size = LOW_QUALITY_CHUNK_SIZE if _is_low_quality() else CHUNK_SIZE
	return _chunk_size

func _get_chunk_cell(pos: Vector3, chunk_sz: float, low_q: bool) -> Vector2i:
	if low_q:
		return Vector2i(int(round(pos.x / chunk_sz)), int(round(pos.z / chunk_sz)))
	return Vector2i(int(floor(pos.x / chunk_sz)), int(floor(pos.z / chunk_sz)))

func _get_chunk_origin(cx: int, cz: int, chunk_sz: float, low_q: bool) -> Vector3:
	if low_q:
		return Vector3(float(cx) * chunk_sz, 0.0, float(cz) * chunk_sz)
	return Vector3((float(cx) + 0.5) * chunk_sz, 0.0, (float(cz) + 0.5) * chunk_sz)

func add_building(pos: Vector3, width: float, depth: float, height: float,
		style: String, tint: Color, rot_y := 0.0, add_neon := false) -> void:
	var chunk_sz := _get_chunk_size()
	var cell := _get_chunk_cell(pos, chunk_sz, chunk_sz >= LOW_QUALITY_CHUNK_SIZE)
	var cx := cell.x
	var cz := cell.y
	var p_hash := int(absf(pos.x * 11.1 + pos.z * 17.3 + height * 2.7))
	var b_hash := int(absf(pos.x * 7.3 + pos.z * 13.7 + height * 3.1)) % 4

	var facade_tint := _harmonize_facade_tint(style, tint, p_hash)
	var trim_pal := _trim_palette_for(style, facade_tint, p_hash)
	var coping_col: Color = trim_pal["coping"]
	var podium_col: Color = trim_pal["podium"]
	var fin_col: Color = trim_pal["fin"]
	var canopy_col: Color = trim_pal["canopy"]
	var deck_col: Color = trim_pal["deck"]
	var win_tint: Color = trim_pal["win_tint"]

	# Main tower / volume (primary shadow caster)
	var base_center := pos + Vector3(0.0, height * 0.5, 0.0)
	var base_basis := Basis(Vector3.UP, rot_y)
	var base_tf := Transform3D(base_basis, base_center).scaled_local(Vector3(width, height, depth))
	_push_box(cx, cz, style, base_tf, facade_tint)
	_occluder_boxes.append({
		"center": base_center,
		"size": Vector3(width, height, depth),
		"rot_y": rot_y,
	})

	# Architectural facade articulation (window overlays & trim are non-shadow-casting!)
	if style in ["concrete", "brick", "stucco"] and height >= 8.0 and width >= 6.0 and depth >= 6.0:
		var win_bot := 4.2 if height >= 11.0 else 1.2
		var win_h := height - win_bot - 0.9
		if win_h >= 2.6:
			var win_y := pos.y + win_bot + win_h * 0.5
			var pier := clampf(minf(width, depth) * 0.14, 1.1, 2.2)
			# North/South window bays framed by corner piers (shadow OFF — solid base casts exact silhouette)
			var ns_tf := Transform3D(base_basis, Vector3(pos.x, win_y, pos.z)).scaled_local(Vector3(width - pier * 2.0, win_h, depth + 0.12))
			_push_box(cx, cz, "glass:win", ns_tf, win_tint)
			# East/West window bays framed by corner piers
			var ew_tf := Transform3D(base_basis, Vector3(pos.x, win_y, pos.z)).scaled_local(Vector3(width + 0.12, win_h, depth - pier * 2.0))
			_push_box(cx, cz, "glass:win", ew_tf, win_tint)
		if height >= 11.0:
			# Single wrap-around storefront glazing band with style-contrasted retail tint
			var lobby_tint := Color(0.56, 0.70, 0.80)
			if style == "brick":
				lobby_tint = Color(0.52, 0.44, 0.36)
			elif style == "stucco":
				lobby_tint = Color(0.50, 0.56, 0.58)
			var lobby_tf := Transform3D(base_basis, pos + Vector3(0.0, 1.82, 0.0)).scaled_local(Vector3(width + 0.12, 3.44, depth + 0.12))
			_push_box(cx, cz, "glass:win", lobby_tf, lobby_tint)
			# Contrasting dark transom frieze band cleanly below the cantilevered canopy (no overlap)
			var ledge_tf := Transform3D(base_basis, pos + Vector3(0.0, 3.68, 0.0)).scaled_local(Vector3(width + 0.36, 0.24, depth + 0.36))
			_push_box(cx, cz, "roof:trim", ledge_tf, canopy_col.darkened(0.14))
		# Clean coastal balcony slabs (capped to 3 rhythmic tiers -> saves 4 boxes/building)
		if style == "stucco" and height >= 10.0 and height <= 28.0:
			var floor_step := 4.6
			var fy := pos.y + 8.0
			var f_idx := 0
			while fy < pos.y + height - 2.0 and f_idx < 3:
				var bal_tf := Transform3D(base_basis, Vector3(pos.x, fy, pos.z)).scaled_local(Vector3(width + 0.92, 0.28, depth + 0.92))
				_push_box(cx, cz, "concrete:trim", bal_tf, Color(0.93, 0.90, 0.84))
				var rail_tf := Transform3D(base_basis, Vector3(pos.x, fy + 0.46, pos.z)).scaled_local(Vector3(width + 0.95, 0.52, depth + 0.95))
				_push_box(cx, cz, "glass:win", rail_tf, Color(0.60, 0.82, 0.92))
				fy += floor_step
				f_idx += 1
		elif height >= 18.0:
			# Mid-rise & high-rise horizontal stringcourses every 14m (capped at 3)
			var sy := pos.y + 13.5
			var s_idx := 0
			while sy < pos.y + height - 5.0 and s_idx < 3:
				var band_tf := Transform3D(base_basis, Vector3(pos.x, sy, pos.z)).scaled_local(Vector3(width + 0.52, 0.44, depth + 0.52))
				_push_box(cx, cz, "concrete:trim", band_tf, podium_col)
				sy += 14.0
				s_idx += 1
	elif style == "glass" and height >= 16.0:
		# Street-level podium cornice band cleanly crowning the storefront canopy (no overlap)
		var podium_tf := Transform3D(base_basis, pos + Vector3(0.0, 4.44, 0.0)).scaled_local(Vector3(width + 0.60, 0.38, depth + 0.60))
		_push_box(cx, cz, "concrete:trim", podium_tf, podium_col)

	# Vertical corner pilasters on tall towers (shadow OFF; center mullions only on very wide towers)
	if height >= 22.0 and width >= 10.0 and depth >= 10.0 and style in ["glass", "concrete", "brick"]:
		var fin_h := height - 4.2
		var fin_y := pos.y + 4.2 + fin_h * 0.5
		for cs_x: float in [-1.0, 1.0]:
			for cs_z: float in [-1.0, 1.0]:
				var c_off := base_basis * Vector3(cs_x * (width * 0.5 + 0.10), 0.0, cs_z * (depth * 0.5 + 0.10))
				_push_box(cx, cz, "concrete:trim", Transform3D(base_basis, Vector3(pos.x, fin_y, pos.z) + c_off).scaled_local(Vector3(0.85, fin_h, 0.85)), fin_col)
		if width >= 20.0:
			for sz: float in [-1.0, 1.0]:
				var m_off := base_basis * Vector3(0.0, 0.0, sz * (depth * 0.5 + 0.16))
				_push_box(cx, cz, "concrete:trim", Transform3D(base_basis, Vector3(pos.x, fin_y, pos.z) + m_off).scaled_local(Vector3(0.75, fin_h, 0.52)), fin_col)
		if depth >= 20.0:
			for sx: float in [-1.0, 1.0]:
				var m_off := base_basis * Vector3(sx * (width * 0.5 + 0.16), 0.0, 0.0)
				_push_box(cx, cz, "concrete:trim", Transform3D(base_basis, Vector3(pos.x, fin_y, pos.z) + m_off).scaled_local(Vector3(0.52, fin_h, 0.75)), fin_col)

	# Deterministic neon accent color palette per building
	var neon_palette: Array[Color] = [
		Color(0.08, 0.92, 1.0),   # electric cyan
		Color(1.0, 0.14, 0.68),   # hot magenta
		Color(1.0, 0.64, 0.12),   # warm amber
		Color(0.24, 0.52, 1.0),   # electric blue
	]
	var accent_col: Color = neon_palette[b_hash]

	# Ground-floor storefront canopy & illuminated fascia band on neon-district urban buildings
	if height >= 10.0 and width >= 6.0 and depth >= 6.0 and style in ["glass", "concrete", "brick", "stucco"]:
		var canopy_y := pos.y + 4.02
		var canopy_tf := Transform3D(base_basis, Vector3(pos.x, canopy_y, pos.z)).scaled_local(Vector3(width + 1.02, 0.28, depth + 1.02))
		_push_box(cx, cz, "roof:trim", canopy_tf, canopy_col)
		if add_neon:
			var fascia_tf := Transform3D(base_basis, Vector3(pos.x, canopy_y - 0.02, pos.z)).scaled_local(Vector3(width + 1.08, 0.12, depth + 1.08))
			_push_box(cx, cz, "neon_trim", fascia_tf, accent_col)

	# Crisp sunlit parapet overhang cap with subtle per-building cornice variation (exact rooftop landing height)
	var cap_h := 0.42 + float(b_hash) * 0.08
	var cap_overhang := 0.48 + float((p_hash >> 1) % 3) * 0.16
	var cap_tf := Transform3D(base_basis, pos + Vector3(0.0, height + cap_h * 0.5, 0.0)).scaled_local(Vector3(width + cap_overhang, cap_h, depth + cap_overhang))
	_push_box(cx, cz, "roof:trim", cap_tf, coping_col)
	var total_h := height + cap_h
	if width >= 8.0 and depth >= 8.0 and height >= 10.0:
		var deck_tf := Transform3D(base_basis, pos + Vector3(0.0, total_h + 0.02, 0.0)).scaled_local(Vector3(width - 0.5, 0.04, depth - 0.5))
		_push_box(cx, cz, "roof:trim", deck_tf, deck_col)

	# Stepped skyscraper setbacks, penthouses, HVAC units, and antenna spires
	var top_w := width
	var top_d := depth
	var top_y := pos.y + total_h
	if height >= 26.0:
		var crown_h := minf(height * 0.22, 12.0)
		var crown_scale := 0.62 + float((p_hash >> 2) % 3) * 0.05
		var crown_center := pos + Vector3(0.0, total_h + crown_h * 0.5, 0.0)
		var crown_size := Vector3(width * crown_scale, crown_h, depth * crown_scale)
		var crown_tf := Transform3D(base_basis, crown_center).scaled_local(crown_size)
		_push_box(cx, cz, style, crown_tf, facade_tint.lightened(0.06))
		_colliders.append({
			"center": crown_center,
			"size": crown_size,
			"rot_y": rot_y,
		})
		# Extend occluder seam down through the solid parapet cap so no vertical gap leaks occluded geometry
		var crown_occ_h := crown_h + cap_h + 0.2
		_occluder_boxes.append({
			"center": Vector3(pos.x, pos.y + total_h + crown_h - crown_occ_h * 0.5, pos.z),
			"size": Vector3(crown_size.x, crown_occ_h, crown_size.z),
			"rot_y": rot_y,
		})
		top_w = crown_size.x
		top_d = crown_size.z
		top_y = pos.y + total_h + crown_h
		var crown_cap_h := 0.44
		var crown_cap := Transform3D(base_basis, Vector3(pos.x, top_y + crown_cap_h * 0.5, pos.z)).scaled_local(Vector3(top_w + 0.44, crown_cap_h, top_d + 0.44))
		_push_box(cx, cz, "roof:trim", crown_cap, coping_col)
		top_y += crown_cap_h

		# Second stepped setback tier on mega-towers
		if height >= 42.0:
			var tier_h := minf(height * 0.14, 8.5)
			var tier_scale := 0.58 + float((p_hash >> 3) % 3) * 0.04
			var tier_sz := Vector3(top_w * tier_scale, tier_h, top_d * tier_scale)
			var tier_center := Vector3(pos.x, top_y + tier_h * 0.5, pos.z)
			_push_box(cx, cz, style, Transform3D(base_basis, tier_center).scaled_local(tier_sz), facade_tint.darkened(0.08))
			_colliders.append({"center": tier_center, "size": tier_sz, "rot_y": rot_y})
			var tier_occ_h := tier_h + crown_cap_h + 0.2
			_occluder_boxes.append({
				"center": Vector3(pos.x, top_y + tier_h - tier_occ_h * 0.5, pos.z),
				"size": Vector3(tier_sz.x, tier_occ_h, tier_sz.z),
				"rot_y": rot_y,
			})
			top_w = tier_sz.x
			top_d = tier_sz.z
			top_y += tier_h

		# Mechanical penthouse on crown roof with subtle proportion/orientation variety (shadow OFF trim)
		var ph_w_f := 0.46 if b_hash == 1 else (0.30 if b_hash == 2 else 0.38)
		var ph_d_f := 0.30 if b_hash == 1 else (0.44 if b_hash == 2 else 0.36)
		var ph_w := clampf(top_w * ph_w_f, 2.2, 5.2)
		var ph_d := clampf(top_d * ph_d_f, 2.0, 4.8)
		var ph_h := 2.0 + float((p_hash >> 3) % 3) * 0.65
		var ph_sx := 1.0 if ((p_hash >> 2) & 1) == 0 else -1.0
		var ph_sz := -1.0 if ((p_hash >> 4) & 1) == 0 else 1.0
		var ph_pos := Vector3(pos.x, top_y + ph_h * 0.5, pos.z) + base_basis * Vector3(ph_sx * top_w * 0.14, 0.0, ph_sz * top_d * 0.14)
		_push_box(cx, cz, "industrial:trim", Transform3D(base_basis, ph_pos).scaled_local(Vector3(ph_w, ph_h, ph_d)), coping_col.darkened(0.20))

		# Antenna spire + aviation beacon tip on tall towers
		if height >= 36.0 or b_hash == 0:
			var spire_h := clampf(height * 0.22, 6.0, 18.0)
			var spire_pos := Vector3(pos.x, top_y + spire_h * 0.5, pos.z) + base_basis * Vector3(-ph_sx * top_w * 0.12, 0.0, -ph_sz * top_d * 0.12)
			_push_box(cx, cz, "industrial:trim", Transform3D(base_basis, spire_pos).scaled_local(Vector3(0.32, spire_h, 0.32)), Color(0.62, 0.65, 0.70))
			var tip_pos := spire_pos + Vector3(0.0, spire_h * 0.5 + 0.24, 0.0)
			_push_box(cx, cz, "neon_trim", Transform3D(base_basis, tip_pos).scaled_local(Vector3(0.48, 0.48, 0.48)), Color(1.0, 0.12, 0.22))
	elif height >= 12.0:
		var hvac_sx := 1.0 if (p_hash & 1) == 0 else -1.0
		var hvac_sz := -1.0 if ((p_hash >> 1) & 1) == 0 else 1.0
		var hvac_h := 1.5 + float(b_hash) * 0.35
		var hvac_tf := Transform3D(base_basis, pos + base_basis * Vector3(hvac_sx * width * 0.16, total_h + hvac_h * 0.5, hvac_sz * depth * 0.14)).scaled_local(Vector3(minf(width * 0.28, 3.8), hvac_h, minf(depth * 0.26, 3.4)))
		_push_box(cx, cz, "industrial:trim", hvac_tf, coping_col.darkened(0.22))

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

	# Batched neon crown band (1 wrap box instead of 4 strips -> saves 36 tris/neon building)
	if add_neon:
		var crown_y := top_y - 0.20 if height >= 26.0 else pos.y + height - 0.16
		var nw := top_w + 0.44 if height >= 26.0 else width + 0.58
		var nd := top_d + 0.44 if height >= 26.0 else depth + 0.58
		var crown_band := Transform3D(base_basis, Vector3(pos.x, crown_y, pos.z)).scaled_local(Vector3(nw, 0.26, nd))
		_push_box(cx, cz, "neon_trim", crown_band, accent_col)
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
				"asset_name": asset_name,
				"mesh": mesh,
				"mat": mat,
				"cast_shadow": bool(sm["cast_shadow"]) and asset_name != "rooftop_hvac_unit",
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

	var low_q := _is_low_quality()
	var base_cull := 520.0 if low_q else get_world_cull_dist()
	var prop_cull := minf(base_cull, 150.0 if low_q else (440.0 if _get_quality_name() == "medium" else 640.0))
	var chunk_sz := _get_chunk_size()
	var low_chunks := chunk_sz >= LOW_QUALITY_CHUNK_SIZE

	for key: String in _buckets.keys():
		var b: Dictionary = _buckets[key]
		var tfs: Array = b["transforms"]
		var cols: Array = b["colors"]
		if tfs.is_empty():
			continue
		var bucket_style := str(b["style"])
		var is_detail := bucket_style == "neon_trim" or bucket_style.ends_with(":win") or bucket_style.ends_with(":trim")
		var cell_origin := _get_chunk_origin(int(b["cx"]), int(b["cz"]), chunk_sz, low_chunks)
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

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + key.replace(":", "_")
		mmi.multimesh = mm
		mmi.position = cell_origin
		mmi.material_override = _get_style_mat(bucket_style)
		mmi.visibility_range_end = _get_bucket_cull_dist(bucket_style, base_cull)
		mmi.visibility_range_end_margin = 30.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_detail else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mesh_root.add_child(mmi)

	for pkey: String in _prop_buckets.keys():
		var pb: Dictionary = _prop_buckets[pkey]
		var ptfs: Array = pb["transforms"]
		if ptfs.is_empty():
			continue
		var p_origin := _get_chunk_origin(int(pb["cx"]), int(pb["cz"]), chunk_sz, low_chunks)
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
		pmmi.visibility_range_end = prop_cull
		pmmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (not low_q and bool(pb["cast_shadow"])) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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

	# 3) Build ONE ArrayOccluder3D for the district skyline (CW outward winding, 0.2m inset so walls never self-occlude)
	if not _occluder_boxes.is_empty():
		var verts := PackedVector3Array()
		var indices := PackedInt32Array()
		var box_tris := PackedInt32Array([
			3, 6, 2, 3, 7, 6, # +Z front (CW viewed from outside)
			1, 4, 0, 1, 5, 4, # -Z back
			2, 5, 1, 2, 6, 5, # +X right
			0, 7, 3, 0, 4, 7, # -X left
			7, 5, 6, 7, 4, 5, # +Y top
			0, 2, 1, 0, 3, 2, # -Y bottom
		])
		for ob in _occluder_boxes:
			var sz: Vector3 = ob["size"]
			var inset_sz := Vector3(sz.x - 0.4, sz.y - 0.2, sz.z - 0.4)
			if inset_sz.x < 3.5 or inset_sz.y < 4.0 or inset_sz.z < 3.5:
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
			for idx in box_tris:
				indices.append(base_idx + idx)
		if verts.size() > 0:
			var occ := ArrayOccluder3D.new()
			occ.set_arrays(verts, indices)
			var occ_inst := OccluderInstance3D.new()
			occ_inst.name = "DistrictOccluder"
			occ_inst.occluder = occ
			add_child(occ_inst)
