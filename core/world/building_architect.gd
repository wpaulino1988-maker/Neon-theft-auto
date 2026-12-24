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

## The roads near these buildings ({a, b: Vector2} on the map) and where this node's zero is on the map:
## that's how a building knows its street side.
var roads: Array[Dictionary] = []
var map_zero := Vector2.ZERO
var _coats: Array[Dictionary] = [] # wall colours given out so far: {kind, pick, pos}

const BITS_PATH := "res://core/world/city_bits.gd"
static var _bits: GDScript = null
static var _bits_looked_for := false

static var _unit_box: BoxMesh = null
static var _mat_cache: Dictionary = {}
static var _paints := PackedColorArray()

## Building fronts (plan Stage 1, Task 1.4): the main boxes of plain buildings share one bucket and one
## shader that draws walls, windows and shops from the box's own size. Off = the boxes of before.
static var facade_enabled := true
const FACADE_KINDS := {"concrete": 0, "brick": 1, "stucco": 2, "industrial": 3}
const FACADE_AWNING := 4
const LETTERS_PATH := "res://assets/textures/signs/shop_letters.png"
const WALL_ART_PATH := "res://assets/textures/signs/wall_art.png" # murals, faded adverts, painted signs
const BOARD_BOTTOM := 3.07 # the sign board over a shop: 3.68 x 0.92 m, 4 : 1 like the shared picture
const BOARDS_PATH := "res://assets/textures/signs/shop_boards.png"
const BOARDS_LIST_PATH := "res://assets/textures/signs/shop_boards.json"
## What stands in the window for each kind of shop in shop_boards.json (facade.gdshaderinc, display()).
const GOODS := {"clothes": 0, "food": 5, "bar": 1, "garage": 2, "bank": 3, "office": 3, "any": 4}
## Shop front paint and awning cloth until the shared board picture is there.
const SHOP_COLOURS: Array[Color] = [
	Color(0.13, 0.27, 0.31), # deep teal
	Color(0.47, 0.13, 0.11), # oxblood
	Color(0.80, 0.75, 0.64), # old cream
	Color(0.12, 0.13, 0.15), # near black
	Color(0.16, 0.31, 0.20), # bottle green
	Color(0.67, 0.42, 0.13), # ochre
]

## Kind (4 bits), "upper box, no shops" and seed (0 to 63) in the colour's alpha. MultiMesh colours are
## 16-bit floats: whole steps of 1/1024 below 2 are exact.
static func facade_code(kind: int, s: int, upper: bool) -> float:
	return float(kind + (16 if upper else 0) + 32 * s) / 1024.0

## The other way round: x = kind, y = upper box, z = seed.
static func facade_read(alpha: float) -> Vector3i:
	var code := int(alpha * 1024.0 + 0.5)
	return Vector3i(code & 15, (code >> 4) & 1, code >> 5)

static func facade_seed(pos: Vector3, height: float) -> int:
	return int(absf(pos.x * 1.7 + pos.z * 2.9 + height * 5.3)) & 63

## One shop. Faces: 0 = +Z, 1 = -Z, 2 = +X, 3 = -X; bays count from the left as seen from the street.
## Same whole numbers as street_level() in facade.gdshaderinc.
static func shop_at(s: int, face: int, bay: int, bays: int, kind := 0) -> Dictionary:
	var id := s * 5 + face * 13 + bay * 7
	var h := (id * 73 + s * 31 + 17) % 97
	var entrance := bays >= 3 and bay == (s + face) % bays
	var painted := DistrictLook.mural(kind, s, face)
	if kind == DistrictLook.DECO: # a hotel: its door in the middle, on the street side
		entrance = face == (s & 3) and bay == bays / 2
	var shut := not entrance and not painted and h % 6 == 0 and kind not in [DistrictLook.DECO, DistrictLook.PALM, DistrictLook.PODIUM, DistrictLook.LIMESTONE]
	return {
		"board": DistrictLook.board_of(kind, id),
		"door": (h / 2) % 3,
		"entrance": entrance,
		"shut": shut,
		"awning": not entrance and not painted and not shut and (h / 7) % 5 < 2 and kind not in [DistrictLook.PODIUM, DistrictLook.LIMESTONE, DistrictLook.PALM],
		"id": id,
	}

## Street and house doors of a face: x = middle in metres from its left corner, y = half the opening.
static func doors_of(s: int, width: float, height: float, kind: int, face: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if DistrictLook.mural(kind, s, face):
		return out
	if kind == DistrictLook.RANCH: # one, at the end of the street side: ranch() in facade_rest.gdshaderinc
		if face == (s & 3):
			out.append(Vector2(width * 0.5 + (1.0 if s & 4 == 0 else -1.0) * (width * 0.5 - 2.35), 0.5))
		return out
	var villa := kind == DistrictLook.PALM and is_villa(s)
	if DistrictLook.has_shops(kind, height) and not villa:
		var row := DistrictLook.shop_row(width, kind)
		for bay: int in int(row.x):
			var shop := shop_at(s, face, bay, int(row.x), kind)
			var mid := 0.6 + row.y * (float(bay) + 0.5)
			if shop["entrance"]:
				out.append(Vector2(mid, 1.15))
			elif kind == DistrictLook.PALM:
				out.append(Vector2(mid, 0.62)) # in the middle of its arch
			else:
				out.append(Vector2(mid + float(int(shop["door"]) - 1) * (shop_half(row.y, kind) - 0.72), 0.62))
	elif (height < 11.0 or villa) and (kind < DistrictLook.DECO or face == (s & 3)):
		var row := DistrictLook.window_row(kind, width)
		out.append(Vector2(0.9 + row.y * (floorf(row.x * 0.5) + 0.5), 0.6))
	return out

## One Palm Beach house in three stays a villa, with no shops, however tall it is.
static func is_villa(s: int) -> bool:
	return (s >> 2) % 3 == 0

## Shops in a front of this width: x = how many, y = metres each.
static func shop_row(width: float, kind := 0) -> Vector2:
	return DistrictLook.shop_row(width, kind)

## Upper windows across a front: x = how many, y = metres each, in the middle of the front.
static func window_row(kind: int, width: float) -> Vector2:
	return DistrictLook.window_row(kind, width)

## Half the width of a shop's opening.
static func shop_half(shop_width: float, kind: int) -> float:
	match kind:
		DistrictLook.PALM:
			return minf(shop_width * 0.5 - 0.45, 1.75)
		DistrictLook.PODIUM, DistrictLook.LIMESTONE:
			return shop_width * 0.5 - 0.55
	return shop_width * 0.5 - 0.24

## Woodwork and awning colour of each of the 64 shops: the ground colour of its own sign board, kept
## between dark and cream. Without the boards: six house colours, never the same next door.
static func board_paints(boards: Image) -> PackedColorArray:
	var out := PackedColorArray()
	var small := SurfaceTone.small_copy(boards, 64)
	for i: int in 64:
		if small == null:
			out.append(SHOP_COLOURS[(i + i / 5) % SHOP_COLOURS.size()])
			continue
		var bw := small.get_width() / 4.0
		var bh := small.get_height() / 16.0
		var sum := Color(0.0, 0.0, 0.0)
		for at: Vector2 in [Vector2(0.08, 0.3), Vector2(0.08, 0.7), Vector2(0.92, 0.3), Vector2(0.92, 0.7)]:
			var c := small.get_pixel(int((i % 4 + at.x) * bw), int((i / 4 + at.y) * bh)).srgb_to_linear()
			sum += Color(c.r, c.g, c.b) * 0.25
		var paint := sum.linear_to_srgb()
		paint *= minf(1.0, 0.52 / maxf(paint.get_luminance(), 0.001))
		out.append(Color(maxf(paint.r, 0.055), maxf(paint.g, 0.058), maxf(paint.b, 0.065)))
	return out

static func _shop_paints() -> PackedColorArray:
	if _paints.is_empty():
		var tex := Build._load_tex(BOARDS_PATH)
		_paints = board_paints(tex.get_image() if tex != null else null)
	return _paints

## Upper floors: x = metres where they start, y = metres each, z = how many. Same as upper_floors() there.
static func floors_of(kind: int, height: float, upper: bool) -> Vector3:
	if kind == DistrictLook.SHED or kind == DistrictLook.PODIUM:
		return Vector3(0.0, height - 0.9, 1.0)
	var base := DistrictLook.FORM[kind].x if not upper and DistrictLook.has_shops(kind, height) else 0.0
	var nominal := DistrictLook.FORM[kind].z
	var n := maxf(1.0, floorf((height - base - 0.9) / nominal + 0.45))
	return Vector3(base, (height - base - 0.9) / n, n)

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
		"facade":
			m = _facade_mat(low_q)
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
		m = SurfaceBox.from(sm)
	_mat_cache[cache_key] = m
	return m

static func _facade_mat(low_q: bool) -> ShaderMaterial:
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/facade_low.gdshader" if low_q else "res://shaders/facade.gdshader") as Shader
	var dir := "res://assets/textures/architecture/"
	var concrete := Build._load_tex(dir + "Concrete034_1K-JPG_Color.jpg")
	var concrete_n := Build._load_tex(dir + "Concrete034_1K-JPG_NormalGL.jpg")
	var brick := Build._load_tex(dir + "Bricks051_1K-JPG_Color.jpg")
	var stucco := Build._load_tex(dir + "stucco_plaster/albedo.png")
	var stucco_n := Build._load_tex(dir + "stucco_plaster/normal.png")
	if stucco == null:
		stucco = concrete
		stucco_n = concrete_n
	fm.set_shader_parameter("has_pictures", concrete != null and brick != null)
	fm.set_shader_parameter("wall_concrete", concrete)
	fm.set_shader_parameter("wall_brick", brick)
	fm.set_shader_parameter("wall_stucco", stucco)
	fm.set_shader_parameter("wall_metal", stucco)
	fm.set_shader_parameter("bump_metal", Build._load_tex(dir + "metal_corrugated/normal.png"))
	if not low_q:
		fm.set_shader_parameter("bump_concrete", concrete_n)
		fm.set_shader_parameter("bump_brick", Build._load_tex(dir + "Bricks051_1K-JPG_NormalGL.jpg"))
		fm.set_shader_parameter("bump_stucco", stucco_n)
	# The colours, repeats, bumps and shine of the materials above. From South Beach on, the picture only
	# gives the grain: its own colour is divided out, so a wall gets the colour DistrictLook says.
	var tints := PackedVector4Array()
	for t: Array in [[Color(0.98, 0.96, 0.92), 0.36], [Color(0.99, 0.93, 0.89), 0.50], [Color(0.99, 0.96, 0.91), 0.55], [Color(1.0, 1.0, 1.0), 0.38], [Color.WHITE, 1.0],
			[stucco, 0.30], [stucco, 0.44], [concrete, 0.30], [concrete, 0.40], [null, 1.0], [brick, 0.60], [concrete, 0.40],
			[brick, 0.56], [stucco, 0.36], [brick, 0.50], [stucco, 0.34]]:
		var c := (t[0] as Color).srgb_to_linear() if t[0] is Color else Color.WHITE
		if t[0] is Texture2D:
			var grey := SurfaceTone.average(t[0] as Texture2D)
			if grey.get_luminance() > 0.0001:
				c = Color(minf(1.0 / maxf(grey.r, 0.01), 12.0), minf(1.0 / maxf(grey.g, 0.01), 12.0), minf(1.0 / maxf(grey.b, 0.01), 12.0))
		tints.append(Vector4(c.r, c.g, c.b, t[1]))
	fm.set_shader_parameter("wall_tint", tints)
	fm.set_shader_parameter("wall_look", PackedVector4Array([Vector4(0.72, 0.86, 0.0, 0.0), Vector4(0.92, 0.88, 0.0, 0.0), Vector4(0.75, 0.84, 0.0, 0.0), Vector4(0.90, 0.62, 0.14, 0.0), Vector4(0.0, 0.9, 0.0, 0.0),
		Vector4(0.25, 0.70, 0.0, 0.0), Vector4(0.70, 0.86, 0.0, 0.0), Vector4(0.0, 0.16, 0.0, 0.0), Vector4(0.45, 0.80, 0.0, 0.0), Vector4(0.0, 0.42, 0.0, 0.0), Vector4(0.95, 0.88, 0.0, 0.0), Vector4(0.40, 0.80, 0.0, 0.0),
		Vector4(0.90, 0.88, 0.0, 0.0), Vector4(0.80, 0.86, 0.0, 0.0), Vector4(1.0, 0.90, 0.0, 0.0), Vector4(0.55, 0.84, 0.0, 0.0)]))
	var forms := PackedVector4Array()
	var picks := PackedVector4Array()
	for k: int in 16:
		var has_form := k < DistrictLook.FORM.size()
		forms.append(DistrictLook.FORM[k] if has_form else Vector4.ONE)
		forms.append(Vector4(DistrictLook.SHOPS_FROM[k] if has_form else 999.0, 0.0, 0.0, 0.0))
		for i: int in 4:
			picks.append(Vector4(DistrictLook.board_of(k, i * 4), DistrictLook.board_of(k, i * 4 + 1), DistrictLook.board_of(k, i * 4 + 2), DistrictLook.board_of(k, i * 4 + 3)))
	fm.set_shader_parameter("form", forms)
	fm.set_shader_parameter("board_pick", picks)
	for paint: Array in [["deco_accent", DistrictLook.DECO_ACCENTS], ["deco_neon", DistrictLook.DECO_NEON], ["palm_shutter", DistrictLook.PALM_SHUTTERS], ["havana_wood", DistrictLook.HAVANA_WOOD], ["ranch_door", DistrictLook.RANCH_DOORS]]:
		var row := PackedVector4Array()
		for c: Color in paint[1]:
			var l := c.srgb_to_linear()
			row.append(Vector4(l.r, l.g, l.b, 1.0))
		fm.set_shader_parameter(paint[0], row)
	var paints := PackedVector4Array()
	for c: Color in _shop_paints():
		var l := c.srgb_to_linear()
		paints.append(Vector4(l.r, l.g, l.b, 1.0))
	fm.set_shader_parameter("shop_paint", paints)
	var boards := Build._load_tex(Build.sign_sheet(BOARDS_PATH, _get_quality_name()))
	fm.set_shader_parameter("has_boards", boards != null)
	fm.set_shader_parameter("shop_boards", boards)
	var wall_art := Build._load_tex(Build.sign_sheet(WALL_ART_PATH, _get_quality_name()))
	fm.set_shader_parameter("has_wall_art", wall_art != null)
	fm.set_shader_parameter("wall_art", wall_art)
	var letters := Build._load_tex(LETTERS_PATH)
	fm.set_shader_parameter("has_letters", letters != null)
	fm.set_shader_parameter("shop_letters", letters)
	fm.set_shader_parameter("board_kinds", _board_goods())
	return fm

## The window display for each of the 64 boards: from shop_boards.json, or mixed when it isn't there.
static func _board_goods() -> PackedVector4Array:
	var goods := PackedFloat32Array()
	for i: int in 64:
		goods.append(float((i * 11 + i / 3) % 5))
	if FileAccess.file_exists(BOARDS_LIST_PATH):
		var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(BOARDS_LIST_PATH))
		if list is Array:
			for e: Variant in list:
				if e is Dictionary and int((e as Dictionary).get("board", -1)) in range(64):
					goods[int(e["board"])] = float(GOODS.get(str((e as Dictionary).get("kind", "any")), 4))
	var out := PackedVector4Array()
	for i: int in 16:
		out.append(Vector4(goods[i * 4], goods[i * 4 + 1], goods[i * 4 + 2], goods[i * 4 + 3]))
	return out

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
	_coats.clear()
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
		style: String, tint: Color, rot_y := 0.0, add_neon := false, shops := true, look := &"") -> void:
	var chunk_sz := _get_chunk_size()
	var cell := _get_chunk_cell(pos, chunk_sz, chunk_sz >= LOW_QUALITY_CHUNK_SIZE)
	var cx := cell.x
	var cz := cell.y
	var p_hash := int(absf(pos.x * 11.1 + pos.z * 17.3 + height * 2.7))
	var b_hash := int(absf(pos.x * 7.3 + pos.z * 13.7 + height * 3.1)) % 4

	var facade_tint := _harmonize_facade_tint(style, tint, p_hash)
	var look_kind := DistrictLook.kind_of(look, style, p_hash) if facade_enabled else -1
	if look_kind >= 0:
		height = DistrictLook.height_of(look_kind, height)
	if not facade_enabled:
		look = &""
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
	var fronts: bool = facade_enabled and FACADE_KINDS.has(style)
	var kind: int = look_kind if look_kind >= 0 else int(FACADE_KINDS.get(style, 0))
	var f_seed := facade_seed(pos, height)
	if look != &"": # the two lowest bits say which face looks at the street
		f_seed = (f_seed & 60) | front_of(pos, width, depth, rot_y)
	var has_shops: bool = fronts and shops and kind != 3 and DistrictLook.has_shops(kind, height) and width >= 6.0 and depth >= 6.0
	if kind == DistrictLook.PALM and is_villa(f_seed):
		has_shops = false
	if look_kind >= 0 and fronts:
		facade_tint = _coat_for(kind, pos, p_hash).srgb_to_linear()
	var dressed := look_kind >= 0 and _dresses(look)
	var round_ := dressed and fronts and kind == DistrictLook.DECO # CityBits fills its corners in
	if round_:
		# Room for the round corners: two crossed boxes, CityBits fills in the quarters.
		for slim: Vector3 in [Vector3(width - 2.0 * DistrictLook.CORNER, height, depth), Vector3(width, height, depth - 2.0 * DistrictLook.CORNER)]:
			_push_box(cx, cz, "facade", Transform3D(base_basis, base_center).scaled_local(slim), Color(facade_tint, facade_code(kind, f_seed, not has_shops)))
	elif fronts:
		_push_box(cx, cz, "facade", base_tf, Color(facade_tint, facade_code(kind, f_seed, not has_shops)))
	else:
		_push_box(cx, cz, style, base_tf, facade_tint)
	var nook := 1.06 if round_ else 0.0 # never hide what shows past a round corner
	_occluder_boxes.append({
		"center": base_center,
		"size": Vector3(width - nook, height, depth - nook),
		"rot_y": rot_y,
	})

	# Architectural facade articulation (window overlays & trim are non-shadow-casting!)
	if fronts:
		if look_kind >= 0:
			_add_look_trim(cx, cz, pos, width, depth, height, base_basis, kind, f_seed, has_shops, facade_tint, dressed)
		else:
			_add_front_trim(cx, cz, pos, width, depth, height, base_basis, kind, f_seed, has_shops, podium_col)
	elif style in ["concrete", "brick", "stucco"] and height >= 8.0 and width >= 6.0 and depth >= 6.0:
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
	elif look_kind == DistrictLook.PODIUM:
		# The foot of a glass tower: polished stone with tall shop windows, a hand's breadth proud of the glass.
		var stone := _coat_for(DistrictLook.PODIUM, pos, p_hash).srgb_to_linear()
		var foot := Vector3(width + 0.16, DistrictLook.PODIUM_HEIGHT, depth + 0.16)
		_push_box(cx, cz, "facade", Transform3D(base_basis, pos + Vector3(0.0, foot.y * 0.5, 0.0)).scaled_local(foot), Color(stone, facade_code(DistrictLook.PODIUM, f_seed, false)))
		_push_box(cx, cz, "facade", Transform3D(base_basis, pos + Vector3(0.0, foot.y - 0.16, 0.0)).scaled_local(Vector3(width + 0.76, 0.32, depth + 0.76)), Color(stone * 1.05, facade_code(DistrictLook.TRIM, 0, true)))
	elif style == "glass" and height >= 16.0:
		# Street-level podium cornice band cleanly crowning the storefront canopy (no overlap)
		var podium_tf := Transform3D(base_basis, pos + Vector3(0.0, 4.44, 0.0)).scaled_local(Vector3(width + 0.60, 0.38, depth + 0.60))
		_push_box(cx, cz, "concrete:trim", podium_tf, podium_col)

	# Vertical corner pilasters on tall towers (shadow OFF; center mullions only on very wide towers)
	if height >= 22.0 and width >= 10.0 and depth >= 10.0 and style in ["glass", "concrete", "brick"] and (look_kind < 0 or style == "glass"):
		var fin_from := 4.2 if look_kind < 0 else DistrictLook.PODIUM_HEIGHT
		var fin_h := height - fin_from
		var fin_y := pos.y + fin_from + fin_h * 0.5
		for cs_x: float in [-1.0, 1.0]:
			for cs_z: float in [-1.0, 1.0]:
				var c_off := base_basis * Vector3(cs_x * (width * 0.5 + 0.10), 0.0, cs_z * (depth * 0.5 + 0.10))
				_push_box(cx, cz, "concrete:trim", Transform3D(base_basis, Vector3(pos.x, fin_y, pos.z) + c_off).scaled_local(Vector3(0.85, fin_h, 0.85)), fin_col)
		if width >= 20.0 and not fronts:
			for sz: float in [-1.0, 1.0]:
				var m_off := base_basis * Vector3(0.0, 0.0, sz * (depth * 0.5 + 0.16))
				_push_box(cx, cz, "concrete:trim", Transform3D(base_basis, Vector3(pos.x, fin_y, pos.z) + m_off).scaled_local(Vector3(0.75, fin_h, 0.52)), fin_col)
		if depth >= 20.0 and not fronts:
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
	if DistrictLook.LIGHT_LINES.has(look):
		neon_palette.assign(DistrictLook.LIGHT_LINES[look])
		if neon_palette.is_empty():
			add_neon = false
			neon_palette.assign([Color.BLACK])
	var accent_col: Color = neon_palette[b_hash % neon_palette.size()]

	# Ground-floor storefront canopy & illuminated fascia band on neon-district urban buildings
	if height >= 10.0 and width >= 6.0 and depth >= 6.0 and style in ["glass", "concrete", "brick", "stucco"] and look_kind < DistrictLook.DECO:
		var canopy_y := pos.y + 4.02
		var fascia_out := 1.08
		if fronts:
			canopy_y = pos.y + 4.22 # the neon line runs round the stone band over the shops
			fascia_out = 0.56
		else:
			var canopy_tf := Transform3D(base_basis, Vector3(pos.x, canopy_y, pos.z)).scaled_local(Vector3(width + 1.02, 0.28, depth + 1.02))
			_push_box(cx, cz, "roof:trim", canopy_tf, canopy_col)
		if add_neon:
			var fascia_tf := Transform3D(base_basis, Vector3(pos.x, canopy_y - 0.02, pos.z)).scaled_local(Vector3(width + fascia_out, 0.12, depth + fascia_out))
			_push_box(cx, cz, "neon_trim", fascia_tf, accent_col)

	# Crisp sunlit parapet overhang cap with subtle per-building cornice variation (exact rooftop landing height)
	var cap_h := 0.42 + float(b_hash) * 0.08
	var cap_overhang := 0.48 + float((p_hash >> 1) % 3) * 0.16
	if look_kind >= 0 and fronts:
		coping_col = _coping_of(kind, facade_tint)
		cap_overhang = [0.16, 0.0, 0.0, 0.5, 0.9, 0.7, 0.0, 0.4, 0.4, 0.3, 0.0][kind - DistrictLook.DECO]
	if dressed:
		cap_overhang = 0.0 # CityBits hangs its cornices and eaves here
	var cap_tf := Transform3D(base_basis, pos + Vector3(0.0, height + cap_h * 0.5, 0.0)).scaled_local(Vector3(width + cap_overhang, cap_h, depth + cap_overhang))
	if round_:
		for slim: Vector3 in [Vector3(width - 2.0 * DistrictLook.CORNER, cap_h, depth), Vector3(width, cap_h, depth - 2.0 * DistrictLook.CORNER)]:
			_push_box(cx, cz, "facade", Transform3D(base_basis, cap_tf.origin).scaled_local(slim), Color(coping_col, facade_code(DistrictLook.TRIM, 0, true)))
	elif look_kind >= 0 and fronts and not DistrictLook.pitched(kind):
		_push_box(cx, cz, "facade", cap_tf, Color(coping_col, facade_code(DistrictLook.TRIM, 0, true)))
	elif not DistrictLook.pitched(kind) or not dressed:
		_push_box(cx, cz, "roof:trim", cap_tf, coping_col)
	var clay := dressed and DistrictLook.pitched(kind) # a hipped roof stands here: no flat one through it
	var total_h := height + (0.05 if clay else cap_h)
	if width >= 8.0 and depth >= 8.0 and height >= 10.0 and not clay:
		var deck_tf := Transform3D(base_basis, pos + Vector3(0.0, total_h + 0.02, 0.0)).scaled_local(Vector3(width - (1.1 if round_ else 0.5), 0.04, depth - (1.1 if round_ else 0.5)))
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
		if fronts:
			_push_box(cx, cz, "facade", crown_tf, Color(facade_tint.lightened(0.06) if look_kind < 0 else facade_tint, facade_code(kind, f_seed, true)))
		else:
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
		var crown_cap := Transform3D(base_basis, Vector3(pos.x, top_y + crown_cap_h * 0.5, pos.z)).scaled_local(Vector3(top_w + (0.0 if dressed else 0.44), crown_cap_h, top_d + (0.0 if dressed else 0.44)))
		if look_kind >= 0 and fronts:
			_push_box(cx, cz, "facade", crown_cap, Color(coping_col, facade_code(DistrictLook.TRIM, 0, true)))
		else:
			_push_box(cx, cz, "roof:trim", crown_cap, coping_col)
		top_y += crown_cap_h

		# Second stepped setback tier on mega-towers
		if height >= 42.0:
			var tier_h := minf(height * 0.14, 8.5)
			var tier_scale := 0.58 + float((p_hash >> 3) % 3) * 0.04
			var tier_sz := Vector3(top_w * tier_scale, tier_h, top_d * tier_scale)
			var tier_center := Vector3(pos.x, top_y + tier_h * 0.5, pos.z)
			var tier_tf := Transform3D(base_basis, tier_center).scaled_local(tier_sz)
			if fronts:
				_push_box(cx, cz, "facade", tier_tf, Color(facade_tint.darkened(0.08) if look_kind < 0 else facade_tint, facade_code(kind, f_seed, true)))
			else:
				_push_box(cx, cz, style, tier_tf, facade_tint.darkened(0.08))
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
		if not dressed: # everything on a dressed roof comes from CityBits
			_push_box(cx, cz, "industrial:trim", Transform3D(base_basis, ph_pos).scaled_local(Vector3(ph_w, ph_h, ph_d)), coping_col.darkened(0.20))

		# Antenna spire + aviation beacon tip on tall towers
		if not dressed and (height >= 36.0 or b_hash == 0):
			var spire_h := clampf(height * 0.22, 6.0, 18.0)
			var spire_pos := Vector3(pos.x, top_y + spire_h * 0.5, pos.z) + base_basis * Vector3(-ph_sx * top_w * 0.12, 0.0, -ph_sz * top_d * 0.12)
			_push_box(cx, cz, "industrial:trim", Transform3D(base_basis, spire_pos).scaled_local(Vector3(0.32, spire_h, 0.32)), Color(0.62, 0.65, 0.70))
			var tip_pos := spire_pos + Vector3(0.0, spire_h * 0.5 + 0.24, 0.0)
			_push_box(cx, cz, "neon_trim", Transform3D(base_basis, tip_pos).scaled_local(Vector3(0.48, 0.48, 0.48)), Color(1.0, 0.12, 0.22))
	elif height >= 12.0 and not dressed:
		var hvac_sx := 1.0 if (p_hash & 1) == 0 else -1.0
		var hvac_sz := -1.0 if ((p_hash >> 1) & 1) == 0 else 1.0
		var hvac_h := 1.5 + float(b_hash) * 0.35
		var hvac_tf := Transform3D(base_basis, pos + base_basis * Vector3(hvac_sx * width * 0.16, total_h + hvac_h * 0.5, hvac_sz * depth * 0.14)).scaled_local(Vector3(minf(width * 0.28, 3.8), hvac_h, minf(depth * 0.26, 3.4)))
		_push_box(cx, cz, "industrial:trim", hvac_tf, coping_col.darkened(0.22))

	# Blender-sculpted rooftop details (HVAC units, classic cedar water towers, backlit billboards)
	if not Engine.is_editor_hint() and width >= 10.0 and depth >= 10.0 and height >= 12.0 and not dressed:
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
	if add_neon and (not dressed or style == "glass"):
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
	for slim: Vector2 in ([Vector2(width - 2.0 * DistrictLook.CORNER, depth), Vector2(width, depth - 2.0 * DistrictLook.CORNER)] if round_ else [Vector2(width, depth)]):
		_colliders.append({
			"center": pos + Vector3(0.0, total_h * 0.5, 0.0),
			"size": Vector3(slim.x, total_h, slim.y),
			"rot_y": rot_y,
		})
	if dressed:
		_city_bits().call("dress", self, look, pos, width, depth, height, rot_y, f_seed)

## A wall colour none of the neighbours of the same kind wears yet: from the building's own number on,
## the first one that is not seen within 75 m, or else the one farthest away.
func _coat_for(kind: int, pos: Vector3, start: int) -> Color:
	var best := 0
	var farthest := -1.0
	for i: int in (DistrictLook.COATS[kind] as Array).size():
		var pick := (start + i) % (DistrictLook.COATS[kind] as Array).size()
		var near := INF
		for worn: Dictionary in _coats:
			if worn["kind"] == kind and worn["pick"] == pick:
				near = minf(near, pos.distance_to(worn["pos"]))
		if near > farthest:
			best = pick
			farthest = near
		if near > 75.0:
			break
	_coats.append({"kind": kind, "pick": best, "pos": pos})
	return DistrictLook.coat(kind, best)

## Which face looks at the street: 0 = +Z, 1 = -Z, 2 = +X, 3 = -X, in the building's own directions.
func front_of(pos: Vector3, width: float, depth: float, rot_y := 0.0) -> int:
	var best := 0
	var least := INF
	for face: int in 4:
		var out: Vector3 = Basis(Vector3.UP, rot_y) * ([Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][face] as Vector3)
		var at := pos + out * ((depth if face < 2 else width) * 0.5 + 3.0)
		var here := Vector2(at.x, at.z) + map_zero
		for r: Dictionary in roads:
			var d := here.distance_to(Geometry2D.get_closest_point_to_segment(here, r["a"], r["b"]))
			if d < least - 0.01:
				least = d
				best = face
	return best

## The set of pieces that stand out from the walls, when it is in the game.
static func _city_bits() -> GDScript:
	if not _bits_looked_for:
		_bits_looked_for = true
		_bits = load(BITS_PATH) as GDScript if ResourceLoader.exists(BITS_PATH) else null
	return _bits

static func _dresses(look: StringName) -> bool:
	var bits := _city_bits() if look != &"" else null
	return bits != null and bool(bits.call("dresses", look))

static func _coping_of(kind: int, wall: Color) -> Color:
	match kind:
		DistrictLook.DECO:
			return Color(0.78, 0.75, 0.69)
		DistrictLook.PALM:
			return Color(0.62, 0.27, 0.16)
		DistrictLook.TENEMENT:
			return Color(0.10, 0.085, 0.07)
		DistrictLook.LOFT:
			return Color(0.09, 0.09, 0.10)
		DistrictLook.HAVANA:
			return Color(0.56, 0.25, 0.15)
		DistrictLook.WAREHOUSE:
			return Color(0.30, 0.28, 0.25)
	return wall

## Round two's trim: only what the wall shader can't draw flat, and what CityBits doesn't hang there.
func _add_look_trim(cx: int, cz: int, pos: Vector3, width: float, depth: float, height: float, turn: Basis,
		kind: int, f_seed: int, has_shops: bool, wall: Color, dressed: bool) -> void:
	var fl := floors_of(kind, height, not has_shops)
	var stone := Color(wall * 1.06, facade_code(DistrictLook.TRIM, 0, true))
	if kind == DistrictLook.LIMESTONE:
		_push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, fl.x - 0.14, 0.0)).scaled_local(Vector3(width + 0.6, 0.28, depth + 0.6)), stone)
		_push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, height - 1.02 - 2.0 * fl.y, 0.0)).scaled_local(Vector3(width + 0.4, 0.24, depth + 0.4)), stone)
	elif kind == DistrictLook.IRON and has_shops:
		_push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, fl.x - 0.12, 0.0)).scaled_local(Vector3(width + 0.56, 0.24, depth + 0.56)), stone)
	if dressed:
		return
	if has_shops and kind in [DistrictLook.TENEMENT, DistrictLook.IRON, DistrictLook.DECO, DistrictLook.PALM]:
		for face: int in 4:
			_add_awnings(cx, cz, pos, width, depth, turn, face, f_seed, kind)
	if kind == DistrictLook.DECO: # eyebrows over the windows
		var plaster := Color(Color(0.94, 0.92, 0.88).srgb_to_linear(), facade_code(DistrictLook.TRIM, 0, true))
		for i: int in int(fl.z):
			var y := fl.x + fl.y * float(i) + 0.95 + minf(1.45, fl.y - 1.3) + 0.17
			_push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, y, 0.0)).scaled_local(Vector3(width + 1.1, 0.14, depth + 1.1)), plaster)
		if has_shops:
			_push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, fl.x - 0.07, 0.0)).scaled_local(Vector3(width + 1.5, 0.14, depth + 1.5)), plaster)

## What stands out from a new front: the stone band over the shops, awnings, balconies and ledges.
## Ledges and balconies sit on floor lines, so none of them cuts a window.
func _add_front_trim(cx: int, cz: int, pos: Vector3, width: float, depth: float, height: float, turn: Basis,
		kind: int, f_seed: int, has_shops: bool, band_col: Color) -> void:
	var fl := floors_of(kind, height, not has_shops)
	if has_shops:
		var band := Transform3D(turn, pos + Vector3(0.0, 4.2, 0.0)).scaled_local(Vector3(width + 0.5, 0.26, depth + 0.5))
		_push_box(cx, cz, "concrete:trim", band, band_col)
		for face: int in 4:
			_add_awnings(cx, cz, pos, width, depth, turn, face, f_seed)
	if kind == 2 and height >= 10.0 and height <= 28.0:
		for k: int in [1, 2, 3]:
			var y := pos.y + fl.x + float(k) * fl.y
			if k >= int(fl.z) or y >= pos.y + height - 2.0:
				break
			_push_box(cx, cz, "concrete:trim", Transform3D(turn, Vector3(pos.x, y, pos.z)).scaled_local(Vector3(width + 0.92, 0.28, depth + 0.92)), Color(0.93, 0.90, 0.84))
			_push_box(cx, cz, "glass:win", Transform3D(turn, Vector3(pos.x, y + 0.46, pos.z)).scaled_local(Vector3(width + 0.95, 0.52, depth + 0.95)), Color(0.60, 0.82, 0.92))
	elif kind < 2 and height >= 18.0:
		for i: int in 3:
			var k := roundf((13.5 + 14.0 * float(i) - fl.x) / fl.y)
			var y := fl.x + k * fl.y
			if y >= height - 5.0:
				break
			_push_box(cx, cz, "concrete:trim", Transform3D(turn, Vector3(pos.x, pos.y + y, pos.z)).scaled_local(Vector3(width + 0.52, 0.40, depth + 0.52)), band_col)

## A sloping cloth plate and its front flap over some of the open shops, in the same bucket as the wall.
func _add_awnings(cx: int, cz: int, pos: Vector3, width: float, depth: float, turn: Basis, face: int, f_seed: int, kind := 0) -> void:
	const OUT := 1.2
	const DROP := 0.39
	var out_dir: Vector3 = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][face]
	var along := Vector3.UP.cross(out_dir)
	var wide := width if face < 2 else depth
	var to_wall := (depth if face < 2 else width) * 0.5
	var row := shop_row(wide, kind)
	var slope := (out_dir * OUT - Vector3.UP * DROP).normalized()
	for bay: int in int(row.x):
		var shop := shop_at(f_seed, face, bay, int(row.x), kind)
		if not shop["awning"]:
			continue
		var c: Color = _shop_paints()[shop["board"]].srgb_to_linear()
		c.a = facade_code(FACADE_AWNING, int(shop["id"]) % 64, false)
		var at := along * (-wide * 0.5 + 0.6 + row.y * (float(bay) + 0.5)) + out_dir * to_wall
		var cloth := row.y - 0.5
		var plate := Transform3D(Basis(along, slope.cross(along), slope), at + out_dir * OUT * 0.5 + Vector3.UP * (3.02 - DROP * 0.5))
		var flap := Transform3D(Basis(along, Vector3.UP, out_dir), at + out_dir * (OUT - 0.01) + Vector3.UP * (3.02 - DROP - 0.09))
		var home := Transform3D(turn, pos)
		_push_box(cx, cz, "facade", (home * plate).scaled_local(Vector3(cloth, 0.03, Vector2(OUT, DROP).length())), c)
		_push_box(cx, cz, "facade", (home * flap).scaled_local(Vector3(cloth, 0.20, 0.025)), c)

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
	if _city_bits() != null:
		_city_bits().call("commit", self)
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
