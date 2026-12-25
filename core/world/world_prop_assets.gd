class_name WorldPropAssets
extends Object
## Shared cache & material binder for Blender-sculpted world assets in res://assets/props_world/.
## Automatically binds wind-sway alpha-cutout foliage shaders, night-aware luminaire lenses,
## and backlit billboard atlas shaders so MultiMesh batches stay draw-call & VRAM optimal.

const PROPS_DIR := "res://assets/props_world/"
const FOLIAGE_SHADER_PATH := "res://shaders/foliage_wind.gdshader"
const PALETTE_FOLIAGE_SHADER_PATH := "res://shaders/foliage_palette_wind.gdshader"
const VEGETATION_ATLAS_SHADER_PATH := "res://shaders/foliage_atlas.gdshader"
const VEGETATION_ATLAS_TEX_PATH := "res://assets/textures/foliage/veg_atlas.png"
## Will's own models (2026-12-24) that stand somewhere else, or in for an older one.
const OWN_MODELS := {"street_cone": "res://assets/immersion/cone.glb", "boxes": "res://assets/immersion/boxes.glb"}
const CITY_KIT_PATH := "res://assets/props_env/prop_city_collection_vol1.glb"
## Parts lifted out of the city kit: asset name -> [node prefixes, width in metres, flags].
## Widths come from the kit's measured X extents, corrected to real-world size where the kit
## runs large (shelter 0.75x, drain 0.55x, manhole 0.8x). Flags: "glow" keeps the emissive map
## (every other part's emissive map is black), "closed" turns back-face culling on.
const KIT_PARTS := {
	"city_hydrant": [["FireHydrant_"], 0.42, "closed"],
	"city_bus_stop": [["BusStop_"], 4.70, ""],
	"city_bench": [["ParkBenchShort_"], 1.10, "closed"],
	"city_bench_concrete": [["ConcreteBench_"], 1.15, "closed"],
	"city_bin_large": [["TrashCanLarge_"], 0.89, "closed"],
	"city_bin_commercial": [["TrashCommercial_"], 0.60, "closed"],
	"city_parking_meter": [["ParkingMeter_"], 0.21, "closed"],
	"city_drain": [["Drain_"], 0.72, ""],
	"city_manhole": [["Manhole_"], 0.80, ""],
	"city_post_box": [["PostBox_"], 0.73, "closed"],
	"city_atm": [["ATM_"], 0.76, "glow"],
	# Street telecom/signal cabinet: 1.5 m wide (about 1.4 m tall, 0.85 m deep), not the
	# kit's 2.3 m switchgear size. "cabinet" paints the white texture a weathered grey-green.
	"city_utility_box": [["Utility_"], 1.50, "closed,cabinet"],
	"city_crossing_sign": [["Crossing_"], 0.53, ""],
	# Front-loader with both lids; long axis along Z.
	"city_dumpster": [["Dumpster_", "LidLeft_", "LidRight_"], 1.44, "closed"],
}

static var _submesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _foliage_shader: Shader = null
static var _palette_foliage_shader: Shader = null
static var _lamp_shader: Shader = null
static var _billboard_shader: Shader = null

static func _get_foliage_mat(kind: String) -> Material:
	var key := "fol:" + kind
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	if _foliage_shader == null and ResourceLoader.exists(FOLIAGE_SHADER_PATH):
		_foliage_shader = load(FOLIAGE_SHADER_PATH) as Shader
	var tex_path := ""
	var sway_amp := 0.28
	var sway_freq := 1.45
	var backlight := Color(0.32, 0.44, 0.14)
	match kind:
		"palm":
			tex_path = "res://assets/textures/foliage/palm_frond_albedo.png"
			sway_amp = 0.36
			sway_freq = 1.25
			backlight = Color(0.38, 0.52, 0.14)
		"leaf":
			tex_path = "res://assets/textures/foliage/leaf_cluster_albedo.png"
			sway_amp = 0.20
			sway_freq = 1.55
			backlight = Color(0.30, 0.46, 0.14)
		"pine":
			tex_path = "res://assets/textures/foliage/pine_bough_albedo.png"
			sway_amp = 0.18
			sway_freq = 1.15
			backlight = Color(0.18, 0.34, 0.12)
		"grass":
			tex_path = "res://assets/textures/foliage/beach_grass_albedo.png"
			sway_amp = 0.26
			sway_freq = 2.05
			backlight = Color(0.45, 0.50, 0.18)
	if _foliage_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _foliage_shader
		var tex := Build._load_tex(tex_path)
		sm.set_shader_parameter("has_albedo", tex != null)
		if tex != null:
			sm.set_shader_parameter("albedo_tex", tex)
		sm.set_shader_parameter("sway_amp", sway_amp)
		sm.set_shader_parameter("sway_freq", sway_freq)
		sm.set_shader_parameter("backlight_color", backlight)
		sm.set_shader_parameter("alpha_scissor", 0.56 if kind == "pine" else 0.48)
		sm.set_shader_parameter("tint_color", Color(0.68, 1.02, 0.64) if kind == "pine" else Color(0.84, 1.04, 0.78))
		_mat_cache[key] = sm
		return sm
	var fb := Build.matte(Color(0.16, 0.36, 0.16), 0.72)
	_mat_cache[key] = fb
	return fb

static func _get_palette_wind_mat(src_mat: Material, asset_name: String, use_alpha_scissor: bool = false) -> Material:
	var key := "pal_fol:%s:%d" % [asset_name, 1 if use_alpha_scissor else 0]
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	if _palette_foliage_shader == null and ResourceLoader.exists(PALETTE_FOLIAGE_SHADER_PATH):
		_palette_foliage_shader = load(PALETTE_FOLIAGE_SHADER_PATH) as Shader
	if _palette_foliage_shader == null:
		return src_mat
	var crown_base_y := 2.0
	var crown_top_y := 12.0
	var sway_amp := 0.24
	var sway_freq := 1.35
	var backlight := Color(0.28, 0.44, 0.14)
	var alpha_scissor := 0.40
	var roughness_val := 0.64 if use_alpha_scissor else 0.78
	var specular_val := 0.28
	var ao_strength := 0.56
	match asset_name:
		"alpine_pine_tree":
			crown_base_y = 1.5
			crown_top_y = 13.2
			sway_amp = 0.18
			sway_freq = 1.15
			backlight = Color(0.22, 0.38, 0.14)
			alpha_scissor = 0.42
			roughness_val = 0.68 if use_alpha_scissor else 0.78
			specular_val = 0.26
			ao_strength = 0.58
		"urban_tree_broadleaf":
			crown_base_y = 2.2
			crown_top_y = 7.2
			sway_amp = 0.24
			sway_freq = 1.45
			backlight = Color(0.32, 0.48, 0.15)
			alpha_scissor = 0.40
			roughness_val = 0.62 if use_alpha_scissor else 0.78
			specular_val = 0.30
			ao_strength = 0.58
		"palm_tree_curved":
			crown_base_y = 6.2
			crown_top_y = 10.6
			sway_amp = 0.36
			sway_freq = 1.25
			backlight = Color(0.38, 0.54, 0.15)
			alpha_scissor = 0.38
			roughness_val = 0.60 if use_alpha_scissor else 0.78
			specular_val = 0.32
			ao_strength = 0.52
		"palm_tree_tall":
			crown_base_y = 8.4
			crown_top_y = 12.8
			sway_amp = 0.38
			sway_freq = 1.20
			backlight = Color(0.38, 0.54, 0.15)
			alpha_scissor = 0.38
			roughness_val = 0.60 if use_alpha_scissor else 0.78
			specular_val = 0.32
			ao_strength = 0.52
		"coastal_bush":
			crown_base_y = 0.0
			crown_top_y = 0.9
			sway_amp = 0.12
			sway_freq = 1.65
			backlight = Color(0.30, 0.46, 0.14)
			alpha_scissor = 0.40
			roughness_val = 0.64
			specular_val = 0.28
			ao_strength = 0.55
		"beach_grass_tuft":
			crown_base_y = 0.0
			crown_top_y = 0.95
			sway_amp = 0.20
			sway_freq = 2.05
			backlight = Color(0.42, 0.50, 0.18)
			alpha_scissor = 0.38
			roughness_val = 0.66
			specular_val = 0.26
			ao_strength = 0.48
	var sm := ShaderMaterial.new()
	sm.shader = _palette_foliage_shader
	var tex: Texture2D = (src_mat as BaseMaterial3D).albedo_texture if src_mat is BaseMaterial3D else null
	sm.set_shader_parameter("has_albedo", tex != null)
	if tex != null:
		sm.set_shader_parameter("albedo_tex", tex)
	sm.set_shader_parameter("use_alpha_scissor", use_alpha_scissor)
	sm.set_shader_parameter("leaf_cards", use_alpha_scissor and asset_name in ["urban_tree_broadleaf", "alpine_pine_tree", "coastal_bush"])
	sm.set_shader_parameter("alpha_scissor", alpha_scissor)
	sm.set_shader_parameter("crown_base_y", crown_base_y)
	sm.set_shader_parameter("crown_top_y", crown_top_y)
	sm.set_shader_parameter("sway_amp", sway_amp)
	sm.set_shader_parameter("sway_freq", sway_freq)
	sm.set_shader_parameter("backlight_color", backlight)
	sm.set_shader_parameter("roughness_val", roughness_val)
	sm.set_shader_parameter("specular_val", specular_val)
	sm.set_shader_parameter("ao_strength", ao_strength)
	_mat_cache[key] = sm
	return sm

## A lamp's glass. `lit_from` and `lit_full` are the world_night hours of the light behind it.
static func get_lamp_lens_mat(color: Color, lit_from := WorldBiomeDecorator.LAMP_ON, lit_full := WorldBiomeDecorator.LAMP_FULL) -> Material:
	var key := "lamp:%d:%.2f:%.2f" % [color.to_rgba32(), lit_from, lit_full]
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	if _lamp_shader == null:
		_lamp_shader = Shader.new()
		_lamp_shader.code = """shader_type spatial;
render_mode cull_back;
global uniform float world_night;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.78, 0.42);
uniform float lit_from = 0.50;
uniform float lit_full = 0.80;
void fragment() {
	float n = smoothstep(lit_from, lit_full, world_night);
	ALBEDO = mix(vec3(0.68, 0.72, 0.76), lamp_color, n);
	ROUGHNESS = 0.15;
	EMISSION = lamp_color * (n * 5.8);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _lamp_shader
	sm.set_shader_parameter("lamp_color", color)
	sm.set_shader_parameter("lit_from", lit_from)
	sm.set_shader_parameter("lit_full", lit_full)
	_mat_cache[key] = sm
	return sm

static func get_billboard_mat(quad := -1) -> Material:
	var key := "billboard:%d" % quad
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	if _billboard_shader == null:
		_billboard_shader = Shader.new()
		_billboard_shader.code = """shader_type spatial;
render_mode cull_back;
global uniform float world_night;
uniform sampler2D atlas_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_atlas = false;
uniform vec2 uv_offset = vec2(0.0, 0.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
void fragment() {
	vec2 q_uv = clamp(UV, vec2(0.004), vec2(0.996)) * uv_scale + uv_offset;
	vec3 col = has_atlas ? texture(atlas_tex, q_uv).rgb : vec3(0.18, 0.42, 0.68);
	float n = smoothstep(0.16, 0.52, world_night);
	float seed = dot(uv_offset, vec2(17.3, 31.7)) + 1.1;
	float hum = 0.96 + 0.04 * sin(TIME * 22.0 + seed * 6.28);
	float glitch_wave = sin(TIME * 3.7 + seed * 11.3) * sin(TIME * 19.3 + seed * 5.1);
	float dip = mix(1.0, 0.58, smoothstep(0.92, 0.99, glitch_wave) * n);
	ALBEDO = col;
	ROUGHNESS = 0.42;
	EMISSION = col * mix(0.08, 1.38, n) * mix(1.0, hum * dip, n);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _billboard_shader
	var tex := Build._load_tex("res://assets/textures/props/billboard_atlas.png")
	sm.set_shader_parameter("has_atlas", tex != null)
	if tex != null:
		sm.set_shader_parameter("atlas_tex", tex)
	if quad >= 0 and quad < 4:
		var qx := float(quad % 2) * 0.5
		var qy := float(int(quad / 2)) * 0.5
		sm.set_shader_parameter("uv_offset", Vector2(qx, qy))
		sm.set_shader_parameter("uv_scale", Vector2(0.5, 0.5))
	_mat_cache[key] = sm
	return sm

static func get_umbrella_fabric_mat() -> Material:
	if _mat_cache.has("umbrella_fabric"):
		return _mat_cache["umbrella_fabric"] as Material
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.86
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache["umbrella_fabric"] = m
	return m

static func get_vegetation_mat() -> Material:
	if _mat_cache.has("veg_atlas"):
		return _mat_cache["veg_atlas"] as Material
	var shader: Shader = load(VEGETATION_ATLAS_SHADER_PATH) as Shader if ResourceLoader.exists(VEGETATION_ATLAS_SHADER_PATH) else null
	if shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = shader
		var tex := Build._load_tex(VEGETATION_ATLAS_TEX_PATH)
		sm.set_shader_parameter("has_albedo", tex != null)
		if tex != null:
			sm.set_shader_parameter("albedo_tex", tex)
		_mat_cache["veg_atlas"] = sm
		return sm
	var fb := Build.matte(Color(0.18, 0.36, 0.16), 0.72)
	_mat_cache["veg_atlas"] = fb
	return fb

static func get_boulder_mat() -> Material:
	if _mat_cache.has("boulder"):
		return _mat_cache["boulder"] as Material
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.41, 0.39)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.90
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.32, 0.32, 0.32)
	var alb := Build._load_tex("res://assets/textures/terrain/cliff_rock/albedo.png")
	if alb != null:
		m.albedo_texture = alb
	var nrm := Build._load_tex("res://assets/textures/terrain/cliff_rock/normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.25
	var rgh := Build._load_tex("res://assets/textures/terrain/cliff_rock/roughness.png")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_cache["boulder"] = m
	return m

static func _resolve_override_mat(mesh_name: String, base_mat: Material, lamp_color: Color, asset_name := "") -> Material:
	var n := mesh_name.to_lower()
	var mname := base_mat.resource_name.to_lower() if base_mat != null else ""
	var aname := asset_name.to_lower()
	if aname == "coastal_boulder_a" or aname == "coastal_boulder_b" or n.contains("boulder") or mname.contains("boulder"):
		return get_boulder_mat()
	if n.contains("palmfrond") or mname.contains("foliage_palm"):
		return _get_foliage_mat("palm")
	if n.contains("oakleave") or n.contains("coastalbush") or mname.contains("foliage_leaf"):
		return _get_foliage_mat("leaf")
	if n.contains("pinebough") or mname.contains("foliage_pine"):
		return _get_foliage_mat("pine")
	if n.contains("beachgrass") or mname.contains("foliage_grass"):
		return _get_foliage_mat("grass")
	if n.contains("lamplens") or mname.contains("lamplens"):
		return get_lamp_lens_mat(lamp_color)
	if n.contains("billboardsign") or n.contains("shelterad") or mname.contains("signpanel"):
		return get_billboard_mat()
	if n.contains("umbrellacanopy") or mname.contains("fabric_tintable"):
		return get_umbrella_fabric_mat()
	return base_mat

# Kit exports store multiple props in one scene, offset from its origin.
# Keep shared meshes and their material slots, then center the chosen part at ground level.
# Kit materials arrive double-sided with an all-black emissive map on most parts.
# Shared per source material so MultiMesh batches still merge.
static func _tune_kit_material(src: Material, flags: String) -> Material:
	if not (src is StandardMaterial3D):
		return src
	var key := "kit:%d:%s" % [src.get_instance_id(), flags]
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
	if not flags.contains("glow"):
		m.emission_enabled = false
	if flags.contains("closed") and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
		m.cull_mode = BaseMaterial3D.CULL_BACK
	if flags.contains("cabinet"):
		# Pure white albedo read as a glowing block at noon; real cabinets are painted metal.
		m.albedo_color = Color(0.56, 0.60, 0.56)
		m.roughness = 0.7
	_mat_cache[key] = m
	return m

static func extract_kit_part(root: Node3D, prefix: Variant, width: float, flags := "") -> Node3D:
	var prefixes: Array = prefix if prefix is Array else [prefix]
	var result := Node3D.new()
	result.name = str(prefixes[0]).trim_suffix("_")
	var bounds := AABB()
	var found: Array[Node] = []
	for pre in prefixes:
		found.append_array(root.find_children(str(pre) + "*", "MeshInstance3D", true, false))
	for node in found:
		var source := node as MeshInstance3D
		if source.mesh == null:
			continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = source.mesh
		mesh.material_override = source.material_override
		for surface in source.mesh.get_surface_count():
			var mat := source.get_active_material(surface)
			if mat != null:
				mesh.set_surface_override_material(surface, _tune_kit_material(mat, flags))
		var tf := source.transform
		var parent := source.get_parent()
		while parent != root:
			if parent is Node3D:
				tf = (parent as Node3D).transform * tf
			parent = parent.get_parent()
		mesh.transform = tf
		var box := tf * mesh.get_aabb()
		bounds = box if result.get_child_count() == 0 else bounds.merge(box)
		result.add_child(mesh)
	if bounds.size.x < 0.001:
		result.free()
		return null
	var base := bounds.get_center()
	base.y = bounds.position.y
	var scale_factor := width / bounds.size.x
	for child in result.get_children():
		var piece := child as MeshInstance3D
		piece.position -= base
		piece.transform = piece.transform.scaled(Vector3.ONE * scale_factor)
	result.set_meta("part_size", bounds.size * scale_factor)
	return result


## Optional Coastal replacements mapped from existing prop asset names.
## Values: [collection, model_name, yaw_rad, separate_groups, near_dist]
const COASTAL_PROP_MAP := {
	"city_hydrant": ["coastal", "Fire-hydrant", 0.0, {}, 35.0],
	"street_litter_bin": ["coastal", "Litter-bin", 0.0, {}, 35.0],
	"city_bin_commercial": ["coastal", "Litter-bin", 0.0, {}, 35.0],
	"city_bin_large": ["coastal", "Litter-bin", 0.0, {}, 35.0],
	"street_bench": ["coastal", "Teak-bench", PI, {}, 40.0],
	"city_bench": ["coastal", "Teak-bench", -PI * 0.5, {}, 40.0],
	"city_bench_concrete": ["coastal", "Teak-bench", -PI * 0.5, {}, 40.0],
	"streetlamp_modern": ["coastal", "Street-lamp", PI, {"LampHead": ["Luminaire | cast housing"], "LampLens": ["Lamp lens"]}, 50.0],
	"beach_umbrella": ["coastal", "Beach-umbrella", 0.0, {"UmbrellaCanopy": ["UmbrellaCanopy"]}, 45.0],
	"beach_lounger": ["coastal", "Lounger", 0.0, {}, 0.0], # people lie on them: never the 71-triangle far one, whose distance counts from the batch's middle
	"lifeguard_tower": ["coastal", "Lifeguard-tower", 0.0, {}, 75.0],
	"alpine_pine_tree": ["vegetation", "Alpine-pine", 0.0, {"Foliage": ["Alpine-pineFoliage"], "Trunk": ["Alpine-pineTrunk"]}, 45.0],
	"urban_tree_broadleaf": ["vegetation", "Broadleaf-oak", 0.0, {"Foliage": ["Broadleaf-oakFoliage"], "Trunk": ["Broadleaf-oakTrunk"]}, 45.0],
	"palm_tree_curved": ["vegetation", "Curved-palm", 0.0, {"Foliage": ["Curved-palmFoliage"], "Trunk": ["Curved-palmTrunk"]}, 45.0],
	"palm_tree_tall": ["vegetation", "Tall-palm", 0.0, {"Foliage": ["Tall-palmFoliage"], "Trunk": ["Tall-palmTrunk"]}, 45.0],
	"coastal_bush": ["vegetation", "Coastal-shrub", 0.0, {"Foliage": ["Coastal-shrubFoliage"]}, 28.0],
	"beach_grass_tuft": ["vegetation", "Grass-tuft", 0.0, {"Foliage": ["Grass-tuftFoliage"]}, 20.0],
}


static func get_submeshes(asset_name: String, lamp_color := Color(1.0, 0.78, 0.42)) -> Array[Dictionary]:
	var q_tag := 1 if CoastalModelLibrary.is_low_quality() else 0
	var cache_key := "%s|%d|%d" % [asset_name, lamp_color.to_rgba32(), q_tag]
	if _submesh_cache.has(cache_key):
		return _submesh_cache[cache_key] as Array[Dictionary]
	var out: Array[Dictionary] = []
	if COASTAL_PROP_MAP.has(asset_name):
		var cfg: Array = COASTAL_PROP_MAP[asset_name]
		var col_name := str(cfg[0])
		var model_name := str(cfg[1])
		if CoastalModelLibrary.has_model(col_name, model_name):
			var yaw := float(cfg[2])
			var sep: Dictionary = cfg[3] as Dictionary
			var near_d := float(cfg[4])
			var base_tf := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
			var use_far_only := CoastalModelLibrary.is_low_quality()
			# Keep foliage/tree parts unshifted in GLB space so foliage_palette_wind.gdshader
			# reads true crown heights (VERTEX.y) and trunk-relative sway radii (VERTEX.xz).
			var is_foliage_asset := sep.has("Foliage")
			var is_photo_veg := (col_name == "vegetation")
			var no_shadow_asset := asset_name == "streetlamp_modern" or asset_name == "coastal_bush" or asset_name == "beach_grass_tuft"
			var b := CoastalModelLibrary.get_bundle(col_name, model_name, use_far_only, sep, [], base_tf, not is_foliage_asset)
			if not b.is_empty():
				var bf := {} if use_far_only else CoastalModelLibrary.get_bundle(col_name, model_name, true, sep, [], base_tf, not is_foliage_asset)
				var far_by_name := {}
				if not bf.is_empty():
					for fsp: Dictionary in (bf["static_parts"] as Array):
						far_by_name[String(fsp["name"])] = fsp
					var fgroups: Dictionary = bf["groups"]
					for fgk: String in fgroups.keys():
						var far_arr: Array = fgroups[fgk]
						if far_arr.size() > 0:
							far_by_name[fgk] = far_arr[0]
				for sp: Dictionary in (b["static_parts"] as Array):
					var sname := String(sp["name"])
					var fentry: Variant = far_by_name.get(sname, null)
					out.append({
						"name": sname,
						"mesh": sp["mesh"] as Mesh,
						"material": sp["material"] as Material,
						"local_tf": Transform3D.IDENTITY,
						"cast_shadow": not no_shadow_asset,
						"tintable": false,
						"near_dist": 0.0 if use_far_only else near_d,
						"far_mesh": (fentry["mesh"] as Mesh) if fentry is Dictionary else null,
						"far_material": (fentry["material"] as Material) if fentry is Dictionary else null,
						"far_local_tf": Transform3D.IDENTITY,
					})
				var groups: Dictionary = b["groups"]
				for gk: String in groups.keys():
					for gd: Dictionary in (groups[gk] as Array):
						var is_lens := gk.to_lower().contains("lamplens")
						var is_canopy := gk.to_lower().contains("umbrellacanopy")
						var is_foliage := is_foliage_asset and gk == "Foliage"
						var mat: Material = gd["material"] as Material
						if is_lens:
							mat = get_lamp_lens_mat(lamp_color)
						elif is_canopy:
							mat = get_umbrella_fabric_mat()
						elif is_foliage:
							mat = _get_palette_wind_mat(mat, asset_name, is_photo_veg)
						var fentry: Variant = far_by_name.get(gk, null)
						out.append({
							"name": String(gd["name"]),
							"mesh": gd["mesh"] as Mesh,
							"material": mat,
							"local_tf": gd["local_tf"] as Transform3D,
							"cast_shadow": (not is_lens) and (not no_shadow_asset),
							"tintable": is_canopy,
							"near_dist": 0.0 if use_far_only else near_d,
							"far_mesh": (fentry["mesh"] as Mesh) if fentry is Dictionary else null,
							"far_material": mat if (is_lens or is_canopy or is_foliage) else ((fentry["material"] as Material) if fentry is Dictionary else null),
							"far_local_tf": (fentry["local_tf"] as Transform3D) if fentry is Dictionary else (gd["local_tf"] as Transform3D),
						})
				_submesh_cache[cache_key] = out
				return out
	var path := PROPS_DIR + asset_name + ".glb"
	if OWN_MODELS.has(asset_name) and ResourceLoader.exists(OWN_MODELS[asset_name]):
		path = OWN_MODELS[asset_name]
	var kit_part: Array = KIT_PARTS.get(asset_name, [])
	if not kit_part.is_empty():
		path = CITY_KIT_PATH
	if not ResourceLoader.exists(path):
		_submesh_cache[cache_key] = out
		return out
	# Do not keep the city kit loaded between parts to save time: on an integrated GPU that ran the
	# driver out of memory slots (VkResult -10), and police and traffic cars lost their models.
	var packed := load(path) as PackedScene
	if packed == null:
		_submesh_cache[cache_key] = out
		return out
	var inst := packed.instantiate()
	if not kit_part.is_empty() and inst is Node3D:
		var part := extract_kit_part(inst as Node3D, kit_part[0], float(kit_part[1]), str(kit_part[2]))
		inst.free()
		inst = part
	if inst != null:
		_collect(inst, Transform3D.IDENTITY, true, lamp_color, out, asset_name)
		inst.free()
	_submesh_cache[cache_key] = out
	return out

static func _collect(node: Node, parent_tf: Transform3D, is_root: bool, lamp_color: Color, out: Array[Dictionary], asset_name := "") -> void:
	var tf := parent_tf
	if not is_root and node is Node3D:
		tf = parent_tf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var sc := mi.mesh.get_surface_count()
			var base_m: Material = mi.get_active_material(0) if sc > 0 else null
			var ovr := _resolve_override_mat(str(mi.name), base_m, lamp_color, asset_name)
			# One override would paint every surface; a multi-material mesh keeps its own materials.
			if sc > 1 and ovr == base_m and base_m == mi.mesh.surface_get_material(0):
				ovr = null
			var is_transparent := str(mi.name).to_lower().contains("glass")
			var is_lens := str(mi.name).to_lower().contains("lamplens") or str(mi.name).to_lower().contains("billboardsign")
			out.append({
				"mesh": mi.mesh,
				"material": ovr,
				"local_tf": tf,
				"cast_shadow": not is_transparent and not is_lens,
				"tintable": str(mi.name).to_lower().contains("umbrellacanopy"),
			})
	for ch in node.get_children():
		_collect(ch, tf, false, lamp_color, out)

static func apply_materials_to_node(root: Node, lamp_color := Color(1.0, 0.78, 0.42)) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		var sc := mi.mesh.get_surface_count() if mi.mesh != null else 0
		var base_m: Material = mi.get_active_material(0) if sc > 0 else null
		var ovr := _resolve_override_mat(str(mi.name), base_m, lamp_color)
		if ovr != null and ovr != base_m:
			mi.material_override = ovr
	for ch in root.get_children():
		apply_materials_to_node(ch, lamp_color)
